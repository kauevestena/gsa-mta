"""Check the authored meshes independently of the Lua exporter."""
from collections import Counter
from decimal import Decimal as D
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]


def parse_mesh(path):
    points, parts, materials = [], {}, {}
    for row in path.read_text(encoding="utf-8").splitlines():
        t = row.split()
        if t[0] == "o":
            part = t[1]
            assert part not in parts
            parts[part] = ([], [])
        elif t[0] == "usemtl":
            materials[part] = t[1]
        elif t[0] == "v":
            p = tuple(map(D, t[1:]))
            assert len(p) == 3 and all(v.is_finite() for v in p)
            points.append(p)
            parts[part][0].append(len(points))
        elif t[0] == "f":
            parts[part][1].append(tuple(map(int, t[1:])))
        else:
            assert t[0] in {"#", "mtllib"}
    mesh = {}
    for part, (vertex_ids, faces) in parts.items():
        assert len(vertex_ids) == 8 and len(faces) == 12
        vertices = {i: points[i - 1] for i in vertex_ids}
        lo = tuple(map(min, zip(*vertices.values())))
        hi = tuple(map(max, zip(*vertices.values())))
        center = [(a+b)/2 for a,b in zip(lo, hi)]
        edges = Counter()
        for face in faces:
            assert len(face) == 3 and len(set(face)) == 3
            a, b, c = (vertices[i] for i in face)
            u = [y-x for x,y in zip(a,b)]
            v = [y-x for x,y in zip(a,c)]
            n = [u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0]]
            assert sum(x*(y-z) for x,y,z in zip(n,a,center)) > 0
            for i,j in zip(face, face[1:]+face[:1]):
                edges[tuple(sorted((i,j)))] += 1
        assert set(edges.values()) == {2}
        mesh[part] = (lo, hi)
    return mesh, materials


def main(lua):
    filenames = {"port-tunnel.mtl", "port-tunnel-visual.obj", "port-tunnel-vehicle-collision.obj"}
    with TemporaryDirectory(prefix="gsa-tunnel-mesh-") as parent:
        runs = [Path(parent)/name for name in ("first", "second")]
        for directory in runs:
            directory.mkdir()
            subprocess.run([lua, ROOT/"tools/export_tunnel_course.lua", ROOT/"resources/gsa", directory],
                           check=True)
            assert {f.name for f in directory.iterdir()} == filenames
        for name in filenames:
            assert (runs[0]/name).read_bytes() == (runs[1]/name).read_bytes()
        visual, materials = parse_mesh(runs[0]/"port-tunnel-visual.obj")
        solid, solid_material = parse_mesh(runs[0]/"port-tunnel-vehicle-collision.obj")
        assert set(solid) == {"CourseDeck", "TunnelWall0", "TunnelWall2", "TunnelRoof"}
        assert all(visual[k] == bounds for k,bounds in solid.items()) and not solid_material
        assert len(visual) == 24 and len(materials) == len(visual)
        assert set(materials.values()) == {"road", "concrete", "survey_plate", "orange_stop",
                                           "blue_offload", "ceiling_strip"}
        assert solid["TunnelRoof"] == ((24,D("-5.3"),D("5.10")),(224,D("5.3"),D("5.60")))
        assert solid["CourseDeck"] == ((-12,D("-5.3"),D("-0.675")),(260,D("5.3"),D("-0.425")))
        assert solid["TunnelWall0"][1][1] == D("-4.7")
        assert solid["TunnelWall2"][0][1] == D("4.7")
        assert solid["TunnelWall0"][0][2] == solid["TunnelWall2"][0][2] == D("-0.5")
        for i,(offset,material) in enumerate(((0,"orange_stop"),(124,"blue_offload"),(248,"orange_stop"))):
            k = f"TunnelPad{i}"
            (lo, hi) = visual[k]
            assert lo[0] == D(offset)-D("1.5") and hi[0] == D(offset)+D("1.5")
            assert materials[k] == material
        for i,(offset,height) in enumerate(((54,".04"),(124,".08"),(194,".12"))):
            k = f"TunnelCheck{i}"
            (lo, hi) = visual[k]
            assert lo[0] == offset-1 and hi[0] == offset+1
            assert hi[2] == D("-0.425")+D(height) and materials[k] == "survey_plate"
        lamps = [k for k in visual if k.startswith("CeilingStrip")]
        assert lamps == [f"CeilingStrip{n}" for n in range(8,200,16)]
    print("GSA_MTA_TUNNEL_COURSE_EXPORT_PASS")


if __name__ == "__main__":
    main(sys.argv[1])
