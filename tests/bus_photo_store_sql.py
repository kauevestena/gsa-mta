#!/usr/bin/env python3
"""Disk-SQL witnesses for the exact statements from the native adapter."""
from pathlib import Path
import re
import sqlite3
import tempfile
import unittest
from contextlib import closing
from hashlib import sha256

SOURCE = Path(__file__).resolve().parents[1] / "resources/gsa/server/bus_photo_store.lua"
SQL = dict(re.findall(r"local (\w+)=\[\[(.*?)\]\]", SOURCE.read_text(), re.S))


def digest(text):
    return sha256(text.encode("utf-8")).hexdigest()


def stage(db, career, batch, payload, time):
    return db.execute(SQL["stage"], [career, batch, "HIST-05", payload, digest(payload),
                                    len(payload.encode("utf-8")), time, career, batch])


def commit(db, career, batch, payload, time):
    return db.execute(SQL["mark"], [time, career, batch, digest(payload),
                                   len(payload.encode("utf-8")), payload])


class PhotoStoreSQL(unittest.TestCase):
    def test_staging_identity_manifest_and_restart(self):
        body = '{"sample":"São Datum","quality":false,"raw":"AAE="}'
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "photo.sqlite"
            with closing(sqlite3.connect(path)) as db:
                db.execute(SQL["create_payloads"])
                db.execute(SQL["create_manifest"])
                self.assertEqual(commit(db, "career-a", "batch-1", body, 1).rowcount, 0)
                self.assertEqual(stage(db, "career-a", "batch-1", body, 2).rowcount, 1)
                self.assertEqual(stage(db, "career-a", "batch-1", "wrong", 3).rowcount, 0)
                self.assertIsNone(db.execute(SQL["visible"], ["career-a", "batch-1"]).fetchone())
                self.assertIsNone(db.execute(SQL["read_manifest"], ["career-a", "batch-1"]).fetchone())
                self.assertEqual(commit(db, "career-a", "batch-1", "wrong", 4).rowcount, 0)
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(db.execute(SQL["read_payload"], ["career-a", "batch-1"]).fetchone(),
                                 ("HIST-05", "p:"+body, "h:"+digest(body), len(body.encode("utf-8")), 2, 0, None, None, None))
                self.assertEqual(commit(db, "career-a", "batch-1", body, 5).rowcount, 1)
                self.assertEqual(commit(db, "career-a", "batch-1", body, 9).rowcount, 0)
                self.assertEqual(stage(db, "career-a", "batch-1", "wrong", 10).rowcount, 0)
                self.assertIsNone(db.execute(SQL["visible"], ["career-b", "batch-1"]).fetchone())
                self.assertEqual(stage(db, "career-b", "batch-1", "other", 11).rowcount, 1)
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(db.execute(SQL["read_manifest"], ["career-a", "batch-1"]).fetchone(),
                                 ("HIST-05", "h:"+digest(body), 5))
                self.assertEqual(db.execute(SQL["visible"], ["career-a", "batch-1"]).fetchone(),
                                 ("p:"+body, "h:"+digest(body), len(body.encode("utf-8")), 2, 5))
                self.assertIsNone(db.execute(SQL["visible"], ["career-b", "batch-1"]).fetchone())
                self.assertEqual(commit(db, "career-b", "batch-1", "other", 12).rowcount, 1)
                db.execute("UPDATE photo_payloads SET digest='bad' WHERE career='career-a'")
                self.assertIsNone(db.execute(SQL["visible"], ["career-a", "batch-1"]).fetchone())


    def test_assignment_inventory_scopes_both_tables_without_wildcards(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "photo.sqlite"
            with closing(sqlite3.connect(path)) as db:
                db.execute(SQL["create_payloads"])
                db.execute(SQL["create_manifest"])
                for career, batch in [("career-a", "3-a_b-01"), ("career-a", "3-a_b-02"),
                                      ("career-a", "3-axb-01"), ("career-a", "4-a_bx-01"),
                                      ("career-b", "3-a_b-01")]:
                    self.assertEqual(stage(db, career, batch, "payload", 1).rowcount, 1)
                self.assertEqual(commit(db, "career-a", "3-a_b-01", "payload", 2).rowcount, 1)
                db.execute("INSERT INTO photo_manifest VALUES (?,?,?,?,?)",
                           ("career-a", "3-a_b-03", "HIST-05", digest("orphan"), 3))
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                prefix = "3-a_b-"
                def inventory(career, prefix):
                    return db.execute(SQL["assignment_inventory"],
                                      [career, len(prefix), prefix] * 2).fetchall()
                self.assertEqual(inventory("career-a", prefix),
                                 [("b:3-a_b-01", 1, 1), ("b:3-a_b-02", 1, 0), ("b:3-a_b-03", 0, 1)])
                self.assertEqual(inventory("career-b", prefix), [("b:3-a_b-01", 1, 0)])
                self.assertEqual(inventory("career-a", "3-axb-"), [("b:3-axb-01", 1, 0)])
                self.assertEqual(inventory("career-a", "4-a_bx-"), [("b:4-a_bx-01", 1, 0)])
                self.assertEqual(inventory("career-a", "4-none-"), [])
                db.executemany("INSERT INTO photo_payloads VALUES (?,?,?,?,?,?,?)",
                               [("career-a", f"4-many-{i:04}", "HIST-05", "x", digest("x"), 1, 1)
                                for i in range(4098)])
                self.assertEqual(len(inventory("career-a", "4-many-")), 4097)


if __name__ == "__main__":
    unittest.main()
