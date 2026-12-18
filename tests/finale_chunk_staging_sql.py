#!/usr/bin/env python3
"""Run the native adapter's literal SQL against an isolated disk database."""
from pathlib import Path
from contextlib import closing
from hashlib import sha256
import re
import sqlite3
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / "resources/gsa/server/finale_chunk_staging.lua"
SQL = dict(re.findall(r"local (\w+)=\[\[(.*?)\]\]", SOURCE.read_text(), re.S))


class FinaleStagingSQL(unittest.TestCase):
    def test_partial_restart_and_conflicting_identity(self):
        with tempfile.TemporaryDirectory(prefix="gsa-finale-staging-") as directory:
            path = Path(directory) / "field.sqlite"
            a = "career-a/finale-1"
            b = "career-b/finale-1"
            c = "career-a/finale-2"
            dig = sha256(b"package-a").hexdigest()
            wrong = sha256(b"wrong-package").hexdigest()
            batch = "sample-7"

            def reserve(db, scope, fingerprint):
                return db.execute(SQL["reserve"], (scope, batch, fingerprint)).rowcount

            def stage(db, scope, i, data, fingerprint):
                return db.execute(SQL["stage"], (scope, batch, i, data, scope, batch, fingerprint)).rowcount

            def staged(db, scope, i, fingerprint):
                return db.execute(SQL["staged"], (scope, batch, i, fingerprint)).fetchone()

            with closing(sqlite3.connect(path)) as db:
                db.execute(SQL["create_packages"])
                db.execute(SQL["create_chunks"])
                self.assertEqual(stage(db, a, 1, "no reserve", dig), 0)
                self.assertEqual(reserve(db, a, dig), 1)
                self.assertEqual(stage(db, a, 1, "first package row", dig), 1)
                self.assertEqual(stage(db, a, 1, "changed", dig), 0)
                self.assertEqual(staged(db, a, 1, dig), ("first package row",))
                db.commit()

            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(reserve(db, a, wrong), 0)
                self.assertEqual(db.execute(SQL["reserved"], (a, batch)).fetchone(), (dig,))
                self.assertIsNone(staged(db, a, 1, wrong))
                self.assertEqual(stage(db, a, 2, "different seal", wrong), 0)
                self.assertEqual(reserve(db, a, dig), 0)
                self.assertEqual(stage(db, a, 1, "first package row", dig), 0)
                self.assertEqual(stage(db, a, 2, "second package row", dig), 1)
                for scope in (b, c):
                    self.assertIsNone(staged(db, scope, 1, dig))
                    self.assertEqual(reserve(db, scope, wrong), 1)
                    self.assertEqual(stage(db, scope, 1, scope, wrong), 1)
                self.assertEqual(staged(db, a, 1, dig), ("first package row",))
                self.assertEqual(staged(db, a, 2, dig), ("second package row",))
                self.assertEqual(staged(db, b, 1, wrong), (b,))
                self.assertEqual(staged(db, c, 1, wrong), (c,))
                db.commit()


    def test_only_complete_matching_package_gets_first_durable_instant(self):
        with tempfile.TemporaryDirectory(prefix="gsa-finale-publication-") as directory:
            path = Path(directory) / "qa.sqlite"
            scope, batch = "career-a/finale-1", "batch-2"
            body = "ordered manifest witness"
            digest = sha256(body.encode()).hexdigest()
            foreign = sha256(b"foreign manifest").hexdigest()

            def publish(db, stamp, seal=digest, scope_name=scope, count=2):
                return db.execute(SQL["publish"], (scope_name, batch, seal, body, stamp,
                    scope_name, batch, seal, scope_name, batch, count)).rowcount

            with closing(sqlite3.connect(path)) as db:
                for statement in ("create_packages", "create_chunks", "create_publications"):
                    db.execute(SQL[statement])
                db.execute(SQL["reserve"], (scope, batch, digest))
                for i, data in enumerate(("first", "second"), 1):
                    if i == 2:
                        self.assertEqual(publish(db, 11), 0)
                        self.assertIsNone(db.execute(SQL["published"], (scope, batch)).fetchone())
                    db.execute(SQL["stage"], (scope, batch, i, data, scope, batch, digest))
                self.assertEqual(publish(db, 20, foreign), 0)
                self.assertEqual(publish(db, 20, scope_name="career-b/finale-1"), 0)
                self.assertEqual(publish(db, 20, count=1), 0)
                self.assertEqual(publish(db, 20, count=3), 0)
                self.assertEqual(publish(db, 23), 1)
                self.assertEqual(publish(db, 90), 0)
                db.commit()

            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(db.execute(SQL["published"], (scope, batch)).fetchone(), (digest, body, 23))
                self.assertIsNone(db.execute(SQL["published"], ("career-b/finale-1", batch)).fetchone())
                self.assertEqual(publish(db, 100), 0)
                self.assertEqual(db.execute(SQL["published"], (scope, batch)).fetchone(), (digest, body, 23))


if __name__ == "__main__":
    unittest.main()
