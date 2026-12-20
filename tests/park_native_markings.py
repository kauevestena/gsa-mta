from collections import Counter
from copy import deepcopy
import json
from math import atan2, cos, radians, sin
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"tools"))
from export_park_markings import authored_boxes, export

layout, replay = [json.loads(Path(p).read_text()) for p in sys.argv[1:3]]
for fixture, path, bad in (
    (0, ("course_paint_width_m",), float("inf")),
    (0, ("gate_post_half_span_m",), 2),
    (0, ("course_markings_collide",), True),
    (0, ("gate_height_m_by_role", "finish"), 0),
    (1, ("gates", 1, 0), 500288),
    (1, ("gates", 2, 1), float("nan")),
    (1, ("gates", 2, 0), 44),
    (1, ("gates", 4, 0), 199),
):
    modified = deepcopy([layout, replay])
    node = modified[fixture]
    for part in path[:-1]:
        node = node[part]
    node[path[-1]] = bad
    try:
        authored_boxes(*modified)
    except ValueError:
        continue
    raise AssertionError((path, bad))

boxes, labels = authored_boxes(layout, replay)
kinds = Counter(q.kind for q in boxes)
assert kinds == {"track": 4, "edge": 8, "chevron": 46, "post": 10,
                 "post-accent": 10, "post-base-mark": 10,
                 "post-blade": 6, "arch": 2, "check": 70}
assert len(labels) == 5 and [q["gate_index"] for q in labels] == list(range(5))
for i, (e,n) in enumerate(replay["gates"]):
    posts = [q for q in boxes if q.kind == "post" and q.center[0] == e]
    assert sorted(q.center[1] for q in posts) == [
        n-layout["gate_post_half_span_m"], n+layout["gate_post_half_span_m"]
    ]
    assert all(q.center[2]-q.size[2]/2==0 for q in posts)
    assert len([q for q in boxes if q.kind == "check" and e<=q.center[0]<=e+0.43]) == (20 if i in [0,4] else 10)
    assert all(abs(q.center[1]-n)+q.size[1]/2 <= replay["gate_half_width_m"]+1e-9
               for q in boxes if q.kind == "check" and e<=q.center[0]<=e+0.43)

# Independent Godot→ENU handoff for the first paired arrow: original across
# vector (-Z, X) reverses its North component in the native east/north frame.
end = replay["gates"][1]
head = atan2(end[1],end[0])
arrow = [b for b in boxes if b.kind=="chevron"][:2]
for point, side in zip(arrow,[-1,1]):
    assert abs(point.center[0]-(cos(head)*6+sin(head)*0.2*side))<1e-9
    assert abs(point.center[1]-(sin(head)*6-cos(head)*0.2*side))<1e-9
    assert abs(point.yaw-(head+radians(31*side)))<1e-9

assert all(q.size[0]>0 and q.size[1]>0 and q.size[2]>0 for q in boxes)
with TemporaryDirectory() as a, TemporaryDirectory() as b:
    left,right = Path(a), Path(b)
    m = export(layout,replay,left)
    assert export(layout,replay,right)==m and m["collision"] is False
    for f in left.iterdir():
        assert f.name in {"park-markings.obj","park-markings.mtl","park-markings.json"}
        assert f.read_bytes() == (right/f.name).read_bytes()
    lines = (left/"park-markings.obj").read_text().splitlines()
    verts=[tuple(map(float,v.split()[1:])) for v in lines if v.startswith("v ")]
    faces=[tuple(map(int,v.split()[1:])) for v in lines if v.startswith("f ")]
    assert len(verts)==m["vertices"] and len(faces)==m["faces"]
    assert all(len(set(face))==3 and min(face)>0 and max(face)<=len(verts) for face in faces)
    assert max(abs(n) for _,n,_ in verts)<20 and min(e for e,_,_ in verts)>-2
print("GSA_MTA_PARK_MARKINGS_SOURCE_PASS",len(boxes))
