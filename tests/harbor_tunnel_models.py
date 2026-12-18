"""Validate the packaged original assets without installing model tools or GTA."""
from hashlib import sha256
from pathlib import Path
from struct import unpack_from
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1] / "resources" / "gsa_harbor_tunnel"
COL = "ead73303471a4fe8aeab5fb3b5463a87c33c1efc0ebdac3b666c3f85566550a1"
DFF = "05f4a491a7d732ccb3de1405019f60234e0e71f10ee32637b2256db5779778f6"

meta = ET.parse(ROOT/"meta.xml").getroot()
expected = {"assets/gsa_port_tunnel.col":COL, "assets/gsa_port_tunnel.dff":DFF}
assert {x.get("src") for x in meta.findall("file")} == expected.keys()
assert [x.attrib for x in meta.findall("script")] == [{"src":"client.lua","type":"client"}]
assert {x.get("function") for x in meta.findall("export")} == {"mountHarborTunnel","unmountHarborTunnel"}
assert all(x.get("type") == "client" for x in meta.findall("export"))
for name,digest in expected.items():
    subprocess.run(["git", "ls-files", "--error-unmatch", "--", name],
                   cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    data=(ROOT/name).read_bytes()
    assert sha256(data).hexdigest() == digest
    if name.endswith(".col"):
        magic,size,model,_=unpack_from("<4sI22sH", data)
        assert magic==b"COL3" and size+8==len(data) and model.rstrip(b"\0")==b"gsa_port_tunnel"
        # Float bounds use the shared local anchor: x=-136..136 and deck at -0.675 m.
        lowx,_,lowz,highx,_,_=unpack_from("<6f",data,32)
        assert lowx==-136.0 and highx==136.0 and abs(lowz+0.675)<1e-6
    else:
        kind,size,version=unpack_from("<III",data)
        assert kind==0x10 and size+12==len(data) and version==0x1803FFFF
print("GSA_MTA_HARBOR_TUNNEL_ASSET_FILES_PASS")
