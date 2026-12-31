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


    def test_office_uses_registration_order_not_durable_write_order(self):
        a, foreign, other = "career-a/assignment-1", "career-b/assignment-1", "career-a/assignment-2"
        digest = sha256(b"sealed").hexdigest()

        def store(db, scope, batch, registered_at, stored_at):
            if registered_at is not None:
                self.assertEqual(db.execute(SQL["remember_registration"], (scope, batch, registered_at)).rowcount, 1)
            if stored_at is not None:
                db.execute(SQL["reserve"], (scope, batch, digest))
                db.execute(SQL["stage"], (scope, batch, 1, "chunk", scope, batch, digest))
                self.assertEqual(db.execute(SQL["publish"], (scope, batch, digest, "manifest", stored_at,
                    scope, batch, digest, scope, batch, 1)).rowcount, 1)

        with tempfile.TemporaryDirectory(prefix="gsa-office-order-") as directory:
            path = Path(directory) / "order.sqlite"
            with closing(sqlite3.connect(path)) as db:
                for q in ("create_packages", "create_chunks", "create_publications",
                          "create_registrations", "create_registration_order"):
                    db.execute(SQL[q])
                store(db, a, "last", 4, 10)          # Published first, registered last.
                store(db, a, "z-tie", 2, 20)         # Same registration time, different byte-order ID.
                store(db, a, "A-tie", 2, 20)
                store(db, a, "first", 0, 30)         # Registered first, published last.
                store(db, a, "pending", 1, None)     # Registration alone is not durable.
                store(db, a, "unregistered", None, 5)
                store(db, foreign, "alien", 0, 5)
                store(db, other, "foreign-assignment", 0, 5)
                self.assertEqual(db.execute(SQL["remember_registration"], (a, "first", 99)).rowcount, 0)
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(db.execute(SQL["registration"], (a, "first")).fetchone(), (0,))
                seen, cursor = [], (-1, "")
                while row := db.execute(SQL["next_registered_publication"], (a, *cursor)).fetchone():
                    seen.append(row)
                    cursor = (row[1], row[0])
                self.assertEqual(seen, [
                    ("first", 0, digest, 30), ("A-tie", 2, digest, 20),
                    ("z-tie", 2, digest, 20), ("last", 4, digest, 10),
                ])


    def test_snapshot_reports_scope_generation_and_unregistered_durable_rows(self):
        a, b = "account-a/assignment", "account-b/assignment"
        seal = sha256(b"snapshot").hexdigest()
        with closing(sqlite3.connect(":memory:")) as db:
            for q in ("create_packages", "create_chunks", "create_publications",
                      "create_registrations", "create_registration_order", "create_office_revision",
                      "trigger_registration_revision", "trigger_publication_revision"):
                db.execute(SQL[q])

            def get(scope, cursor=(-1, "")):
                return db.execute(SQL["next_office_snapshot"], (scope, int(cursor == (-1, "")), *cursor)).fetchone()

            def register(scope, batch, when):
                db.execute(SQL["remember_registration"], (scope, batch, when))

            def publish(scope, batch):
                db.execute(SQL["reserve"], (scope, batch, seal))
                db.execute(SQL["stage"], (scope, batch, 1, "one", scope, batch, seal))
                db.execute(SQL["publish"], (scope, batch, seal, "manifest", 9, scope, batch, seal, scope, batch, 1))

            def revision(scope):
                return db.execute(SQL["read_office_revision"], (scope,)).fetchone()

            self.assertEqual(get(a), (0, 0, None, None, None, None))
            self.assertEqual(revision(a), (0, 0))
            register(a, "z", 3)
            publish(a, "z")
            register(a, "a", 3)
            publish(a, "a")
            register(a, "pending", 0)
            publish(b, "newer")
            self.assertEqual(get(a), (5, 0, "a", 3, seal, 9))
            self.assertEqual(get(a, (3, "a")), (5, 0, "z", 3, seal, 9))
            self.assertEqual(get(a, (3, "z")), (5, 0, None, None, None, None))
            self.assertEqual(revision(a), (5, 0))
            self.assertEqual(revision(b), (1, 1))
            self.assertEqual(get(b), (1, 1, None, None, None, None))
            register(b, "newer", 1)
            self.assertEqual(get(a), (5, 0, "a", 3, seal, 9))
            register(a, "z", 40)                 # Same key retains first registration.
            publish(a, "z")                       # Duplicate durable receipt does not advance the revision.
            self.assertEqual(get(a, (3, "a")), (5, 0, "z", 3, seal, 9))
            publish(a, "pending")                # Appears before the old cursor.
            self.assertEqual(get(a, (3, "a")), (6, 0, "z", 3, seal, 9))
            self.assertEqual(revision(a), (6, 0))
            self.assertEqual(get(a), (6, 0, "pending", 0, seal, 9))
            publish(a, "legacy_unregistered")
            self.assertEqual(get(a), (7, 1, "pending", 0, seal, 9))
            self.assertEqual(revision(a), (7, 1))


if __name__ == "__main__":
    unittest.main()
