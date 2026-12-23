"""Offline tests of the isolated three-process orchestration, not an MTA run."""
import hashlib
import io
from contextlib import redirect_stdout
import importlib.util
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("native_clock", ROOT / "tools/smoke_native_clock.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

PAYLOAD = json.dumps({"photos":[{"sample_id":"q1","sensor_id":"cam_front","timestamp_s":1.25,
    "quality_pass":False,"thumbnail_rgb_base64":"AAE="}]},sort_keys=True,separators=(",",":"))
DIGEST = hashlib.sha256(PAYLOAD.encode()).hexdigest()
def fresh(scratch):
    d=scratch / "deathmatch"
    (d/"resources/gsa").mkdir(parents=True)
    (d/"resources/clock_probe").mkdir()
    (d/"resources/gsa/meta.xml").write_text("<meta/>".replace("/>","></meta>"))
    (d/"resources/clock_probe/probe.lua").write_text(runner.PROBE)
    (d/"acl.xml").write_text(runner.ACL)
    return d
def seed(path,phase):
    path.parent.mkdir(parents=True,exist_ok=True)
    with sqlite3.connect(path) as db:
        db.execute("CREATE TABLE photo_payloads(career,batch,contract,payload,digest,octets,staged_at)")
        db.execute("CREATE TABLE photo_manifest(career,batch,contract,digest,saved_at)")
        db.execute("INSERT INTO photo_payloads VALUES(?,?,?,?,?,?,?)",("qa_photo_a","photo-batch-qa","HIST-05",PAYLOAD,DIGEST,len(PAYLOAD),10))
        if phase!="stage":
            db.execute("INSERT INTO photo_manifest VALUES(?,?,?,?,?)",("qa_photo_a","photo-batch-qa","HIST-05",DIGEST,23))
    # Close the connection explicitly to simulate closed native DB.
    db.close()

class NativePhotoRunnerTests(unittest.TestCase):
    def test_three_fresh_processes_and_only_database_handoff(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            calls=[]
            def prepare(_archive,_sha,scratch):
                fresh(scratch)
                return "pinned"
            def smoke(scratch,*,photo_phase):
                calls.append(photo_phase)
                data=scratch/"deathmatch"
                dbpath=data/runner.PHOTO_DB
                self.assertFalse((data/"internal.db").exists())
                self.assertFalse((data/"accounts.xml").exists())
                self.assertIn("qa-photo-native.lua",(data/"resources/gsa/meta.xml").read_text())
                if photo_phase=="stage":
                    self.assertFalse(dbpath.exists());seed(dbpath,"stage")
                elif photo_phase=="commit":
                    self.assertTrue(dbpath.exists())
                    self.assertEqual(runner.checked_photo_blob(scratch,"stage"),dbpath.read_bytes())
                    with sqlite3.connect(dbpath) as db:
                        db.execute("INSERT INTO photo_manifest VALUES(?,?,?,?,?)",("qa_photo_a","photo-batch-qa","HIST-05",DIGEST,23))
                    db.close()
                else:
                    self.assertEqual(runner.checked_photo_blob(scratch,"commit"),dbpath.read_bytes())
                # These files must never survive into the next phase.
                (data/"internal.db").write_bytes(b"private")
                (data/"accounts.xml").write_text("private")
            with patch.object(runner,"prepare",side_effect=prepare),patch.object(runner,"smoke",side_effect=smoke),patch.object(runner.subprocess,"check_output",return_value=(ROOT/"tests/bus_photo_store_native.lua").read_bytes()):
                with redirect_stdout(io.StringIO()) as out:
                    runner.smoke_photo_store(Path("not-executed.tar.gz"),"a"*64,root)
                self.assertIn("GSA_MTA_NATIVE_PHOTO_STORE_THREE_PROCESSES_PASS",out.getvalue())
            self.assertEqual(calls,["stage","commit","restore"])
            for phase,marker in runner.PHOTO_PHASE_MARKERS.items():
                d=root/phase/"deathmatch"
                script=(d/"resources/gsa/qa-photo-native.lua").read_text()
                self.assertIn("local phase='"+phase+"'",script)
                self.assertNotIn("local phase='__PHASE__'",script)
                self.assertIn("outputServerLog('"+marker+"')",script)
                self.assertNotIn("shutdown('Disposable GSA native clock smoke complete')",(d/"resources/clock_probe/probe.lua").read_text())
                acl=ET.parse(d/"acl.xml").getroot()
                self.assertEqual(acl.find("./group[@name='PhotoQA']/object").attrib["name"],"resource.gsa")
                self.assertEqual([x.attrib["name"] for x in acl.findall("./acl[@name='PhotoQA']/right")],["function.shutdown"])
    def test_bad_database_fails_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);fresh(root);path=root/"deathmatch"/runner.PHOTO_DB
            seed(path,"stage")
            with self.assertRaises(ValueError):runner.checked_photo_blob(root,"commit")
            path.with_name(path.name+"-wal").write_bytes(b"unexpected")
            with self.assertRaises(ValueError):runner.checked_photo_blob(root,"stage")
            path.with_name(path.name+"-wal").unlink()
            with sqlite3.connect(path) as db:db.execute("UPDATE photo_payloads SET digest='bad'")
            db.close()
            with self.assertRaises(ValueError):runner.checked_photo_blob(root,"stage")
    def test_symlink_database_parent_fails_before_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);data=fresh(root);other=root/"outside";other.mkdir()
            (data/"databases").symlink_to(other,target_is_directory=True)
            with self.assertRaises(ValueError):runner.checked_photo_blob(root,"stage")

if __name__=="__main__":
    result=unittest.main(verbosity=2,exit=False)
    if not result.result.wasSuccessful():raise SystemExit(1)
    print("GSA_MTA_NATIVE_PHOTO_RUNNER_OFFLINE_PASS 3")
