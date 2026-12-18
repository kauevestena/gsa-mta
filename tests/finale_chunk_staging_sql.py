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


if __name__ == "__main__":
    unittest.main()
