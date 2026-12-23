"""Verify the raw RGB bytes emitted by the real Lua server reference module."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root=Path(__file__).resolve().parents[1]
fixture=json.loads((root/"tests/fixtures/hist-05-reference-thumbnail.json").read_text())
with tempfile.TemporaryDirectory() as out:
    subprocess.run([sys.argv[1],str(root/"tests/hist05_reference_thumbnail.lua"),out],cwd=root,check=True)
    for case in fixture["cases"]:
        raw=(Path(out)/(case["id"]+".rgb")).read_bytes()
        assert len(raw)==256*144*3
        assert hashlib.sha256(raw).hexdigest()==case["expected"]["sha256"]
        assert sum(raw[i:i+3]==bytes((110,165,130)) for i in range(0,len(raw),3))==case["expected"]["box_pixel_count"]
print("GSA_MTA_BUS_REFERENCE_THUMBNAIL_SHA_PASS 5")
