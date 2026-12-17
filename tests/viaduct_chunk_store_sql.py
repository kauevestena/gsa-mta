#!/usr/bin/env python3
"""Disk-backed checks for the exact SQL statements used by the native adapter."""
from pathlib import Path
import re
import sqlite3
import tempfile
import unittest
from contextlib import closing
from hashlib import sha256

SOURCE = Path(__file__).resolve().parents[1] / "resources/gsa/server/viaduct_chunk_store.lua"
SQL = dict(re.findall(r"local (\w+)=\[\[(.*?)\]\]", SOURCE.read_text(), re.S))


def checksum(value):
    return sha256(value.encode()).hexdigest()


class ChunkStoreSQL(unittest.TestCase):
    def test_stage_atomic_publish_and_reopen(self):
        with tempfile.TemporaryDirectory(prefix="gsa-viaduct-custody-") as directory:
            path = Path(directory) / "qa.sqlite"
            blobs = ["raw packet one", "raw packet two"]
            checksums = [checksum(blob) for blob in blobs]
            params = ["career-a/viaduct-a", "batch-7"]
            manifest = "ordered exact sizes and SHA-256"
            fingerprint = checksum(manifest)
            inspect = lambda db: db.execute(SQL["inspect"], params).fetchall()
            mark = lambda db, stamp: db.execute(SQL["mark"], [*params, manifest, fingerprint, stamp, *params, 2])
            visible = lambda db, career: db.execute(SQL["visible_chunk"], [career, params[1], 1, fingerprint]).fetchone()
            stage = lambda db, i, blob: db.execute(
                SQL["stage"], [*params, i, blob, checksum(blob), len(blob), *params])
            with closing(sqlite3.connect(path)) as db:
                db.execute(SQL["create_chunks"])
                db.execute(SQL["create_manifest"])
                self.assertEqual(stage(db, 1, blobs[0]).rowcount, 1)
                self.assertEqual(stage(db, 1, "must not replace").rowcount, 0)
                self.assertIsNone(visible(db, params[0]))
                self.assertEqual(inspect(db), [(1, checksums[0], len(blobs[0]))])
                self.assertEqual(mark(db, 1).rowcount, 0)
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(stage(db, 2, blobs[1]).rowcount, 1)
                self.assertEqual(inspect(db), [(i + 1, checksums[i], len(blob)) for i, blob in enumerate(blobs)])
                self.assertEqual(mark(db, 4).rowcount, 1)
                self.assertEqual(mark(db, 99).rowcount, 0)
                self.assertEqual(stage(db, 3, "must not append").rowcount, 0)
                self.assertIsNone(visible(db, "other-career/viaduct-a"))
                self.assertIsNone(visible(db, "career-a/viaduct-b"))
                sibling = ["career-a/viaduct-b", params[1]]
                db.execute(SQL["stage"], [*sibling, 1, "independent", checksum("independent"), 11, *sibling])
                self.assertEqual(db.execute(SQL["inspect"], sibling).fetchall(), [(1, checksum("independent"), 11)])
                self.assertIsNone(db.execute(SQL["visible_manifest"], sibling).fetchone())
                db.commit()
            with closing(sqlite3.connect(path)) as db:
                self.assertEqual(db.execute(SQL["visible_manifest"], params).fetchone(), (manifest, fingerprint, 4))
                self.assertEqual(visible(db, params[0]), (blobs[0], checksums[0]))
                self.assertIsNone(visible(db, "career-a/viaduct-b"))
                self.assertEqual(db.execute(SQL["inspect"], params).fetchall(),
                                 [(1, checksums[0], len(blobs[0])), (2, checksums[1], len(blobs[1]))])


if __name__ == "__main__":
    unittest.main()
