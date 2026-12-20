"""Verify the generated model and box manifest independently of the exporter."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def vector(a, b):
    return tuple(x-y for x, y in zip(a, b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


source = Path(sys.argv[1])
generator = Path("tools/export_rain_course.py")
fixture = json.loads(source.read_text())
with tempfile.TemporaryDirectory() as scratch:
    root = Path(scratch)
    bad = root / "modified.json"
    bad.write_bytes(source.read_bytes()+b" ")
    rejection = subprocess.run([sys.executable, generator, "--fixture", bad, "--output", root/"bad"],
                               text=True, capture_output=True)
    assert rejection.returncode != 0 and not (root/"bad").exists()
    for run in ("a", "b"):
        subprocess.run([sys.executable, generator, "--fixture", source, "--output", root/run], check=True)
    first, second = root/"a", root/"b"
    assert len(tuple(first.iterdir())) == 3
    assert all(p.read_bytes() == (second/p.name).read_bytes() for p in first.iterdir())
    doc = json.loads((first/"night-of-rain-collision-boxes.json").read_text())
    assert doc["fixture_sha256"] == hashlib.sha256(source.read_bytes()).hexdigest()
    assert doc["nominal_west_enu_m"] == fixture["frame_origin_enu_m"]
    pivot = doc["model_pivot_east_north_up_from_west_m"]
    assert pivot == [150, 0, 0]
    rendered, faces, names, materials = [], [], [], []
    for line in (first/"night-of-rain-course.obj").read_text().splitlines():
        token, *values = line.split()
        if token == "v":
            rendered.append(tuple(map(float, values)))
        if token == "f":
            faces.append(tuple(int(x)-1 for x in values))
        if token == "o":
            names.append(values[0])
        if token == "usemtl":
            materials.append(values[0])
    assert len(rendered) == 32 and len(faces) == 48
    assert materials == ["asphalt"] + ["check_panel"]*3
    assert names == [record["id"] for record in fixture["boxes"]]
    for i, (actual, expected) in enumerate(zip(doc["collision_boxes"], fixture["boxes"], strict=True)):
        low, high = actual["min_model_m"], actual["max_model_m"]
        assert actual["id"] == expected["id"]
        assert [x+y for x, y in zip(low, pivot)] == expected["min_offset_m"]
        assert [x+y for x, y in zip(high, pivot)] == expected["max_offset_m"]
        corners = rendered[i*8:i*8+8]
        assert list(map(min, zip(*corners))) == low and list(map(max, zip(*corners))) == high
        midpoint = [(x+y)/2 for x,y in zip(low, high)]
        for face in faces[i*12:i*12+12]:
            assert len(set(face)) == 3 and all(i*8 <= j < (i+1)*8 for j in face)
            a, b, c = (rendered[j] for j in face)
            normal = cross(vector(b,a), vector(c,a))
            assert sum(s*t for s,t in zip(normal,vector(a,midpoint))) > 0
    # Physical top is separate from the permit to survey here.
    for probe in fixture["top_projection_probes"]:
        x, y = [c - p for c,p in zip(probe["east_north_offset_m"], pivot)]
        candidates = [b for b in doc["collision_boxes"] if b["min_model_m"][0] <= x <= b["max_model_m"][0]
                      and b["min_model_m"][1] <= y <= b["max_model_m"][1]]
        top = max(candidates, key=lambda b: b["max_model_m"][2], default=None)
        assert (top["id"] if top else None) == probe["top_surface"], probe
        assert (round(top["max_model_m"][2]+doc["nominal_west_enu_m"][2], 8) if top else None) == probe["top_up_m"], probe
print("GSA_MTA_RAIN_COURSE_ASSET_SOURCE_PASS 12")
