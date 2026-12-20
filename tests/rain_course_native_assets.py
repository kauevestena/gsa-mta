"""Read the packaged native geometry without the optional authoring dependency."""
import hashlib
import json
import math
from pathlib import Path
import struct
import sys


asset = Path("resources/gsa_rain_course/assets")
fixture = json.loads(Path(sys.argv[1]).read_text())
pivot = (150, 0, 0)
relative = [(tuple(a-p for a,p in zip(b["min_offset_m"], pivot)),
             tuple(x-p for x,p in zip(b["max_offset_m"], pivot))) for b in fixture["boxes"]]


def near(left, right, tolerance=1e-6):
    return len(left) == len(right) and all(abs(a-b) <= tolerance for a,b in zip(left,right))


data = (asset/"gsa_rain_course.col").read_bytes()
magic, length, name, _ = struct.unpack_from("<4sI22sH", data)
assert magic == b"COL3" and length + 8 == len(data) and name.rstrip(b"\0") == b"gsa_rain_course"
bounds = struct.unpack_from("<10f", data, 32)
limits = [min(p[i] for p,_ in relative) for i in range(3)] + [max(q[i] for _,q in relative) for i in range(3)]
centre = [(a+b)/2 for a,b in zip(limits[:3],limits[3:])]
assert near(bounds[:6], limits) and near(bounds[6:9], centre)
assert abs(bounds[9] - math.dist(limits[:3],centre)) < 1e-5
spheres, boxes, faces, lines, flags, soff, boff, loff, voff, foff, planes = struct.unpack_from("<HHHBx7I", data, 72)
assert (spheres, boxes, faces, lines, flags, loff, planes) == (0, 4, 0, 0, 2, 0, 0)
assert soff == boff and foff == voff and boff + 4 + 28 * boxes == len(data)
assert struct.unpack_from("<I", data, 108)[0] == 0  # no optional shadow mesh
for i,(expected_min,expected_max) in enumerate(relative):
    decoded = struct.unpack_from("<6f4B", data, boff+4+28*i)
    assert near(decoded[:3],expected_min) and near(decoded[3:6],expected_max)
    assert decoded[6:] == (0,0,0,0)


data = (asset/"gsa_rain_course.dff").read_bytes()


def sections(start,end):
    while start < end:
        assert start+12 <= end
        tag,size,_ = struct.unpack_from("<III",data,start)
        p = start + 12
        assert p+size <= end
        yield tag,p,p+size
        start = p+size
    assert start == end


def payload(rows,tag):
    (_,start,end), = [row for row in rows if row[0]==tag]
    return start,end


c = list(sections(*payload(sections(0,len(data)),0x10)))
assert struct.unpack_from("<I",data,payload(c,0x01)[0])[0] == 1
geo = list(sections(*payload(c,0x1a)))
assert struct.unpack_from("<I",data,payload(geo,0x01)[0])[0] == 1
g = list(sections(*payload(geo,0x0f)))
start,end = payload(g,0x01)
flags, faces, verts, morph = struct.unpack_from("<4I",data,start)
assert (flags,faces,verts,morph) == (0x4a,48,32,1)
index_start = start + 16 + 4*verts
morph_start = index_start + 8*faces
assert struct.unpack_from("<II",data,morph_start+16) == (1,0)
points = [struct.unpack_from("<3f",data,morph_start+24+i*12) for i in range(verts)]
assert morph_start+24+verts*12 == end
for i,(expected_min,expected_max) in enumerate(relative):
    vertices = points[i*8:i*8+8]
    assert near(list(map(min,zip(*vertices))),expected_min)
    assert near(list(map(max,zip(*vertices))),expected_max)
for index in range(faces):
    b,a,material,c = struct.unpack_from("<4H",data,index_start+index*8)
    assert len({a,b,c}) == 3 and all(index//12*8 <= k < (index//12+1)*8 for k in (a,b,c))
    assert material == (0 if index<12 else 1)

manifest = json.loads((asset/"native-sha256.json").read_text())
for name,digest in manifest.items():
    assert hashlib.sha256((asset/name).read_bytes()).hexdigest() == digest
print("GSA_MTA_RAIN_COURSE_NATIVE_ASSETS_PASS 4")
