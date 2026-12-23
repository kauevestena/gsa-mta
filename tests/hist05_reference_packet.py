import base64
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as out:
    subprocess.run([sys.argv[1],str(root/"tests/hist05_reference_packet.lua"),out],cwd=root,check=True)
    packets=json.loads((Path(out)/"packets.json").read_text())
    assert len(packets)==4
    for i,row in enumerate(packets,1):
        raw=base64.b64decode(row["camera_packet"]["thumbnail_rgb_base64"],validate=True)
        assert len(raw)==110592
        assert raw==(Path(out)/f"face-{i}.rgb").read_bytes()
print("GSA_MTA_BUS_REFERENCE_PACKET_BYTES_PASS 4")
