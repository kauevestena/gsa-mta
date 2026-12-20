#!/usr/bin/env python3
"""Build original, optional GTA DFF/COL from the Night of Rain course fixture."""
from argparse import ArgumentParser
from collections import defaultdict
import hashlib
import json
from math import dist
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

from export_rain_course import export


# Same upstream revision as the Harbor converter. Copy only these exact
# library files to an isolated import root; never import from an arbitrary
# caller's checkout. The project does not vendor DragonFF source.
DRAGONFF_REVISION = "d17450e7b694044b3c23232f3d5300f9d5e2732a"
PINNED = {
    "gtaLib/__init__.py": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    "gtaLib/col.py": "aba846b000507b11107e93c711e199b3867cccc466d1c363874cb0886ef23c3f",
    "gtaLib/dff.py": "7e706cf1ca9549623f10c6c3cf4b8fd2c123b0f544c0cb16d1a542645ccfe118",
    "gtaLib/pyffi/utils/trianglemesh.py": "541b0bb01b72a316c792460721da1385b81cef675321ac4890b336e70e2f11d8",
    "gtaLib/pyffi/utils/trianglestripifier.py": "0da39432421a888e344f4bf11ec2a295c1082f83816ece32072a9ed436f9d460",
    "gtaLib/pyffi/utils/tristrip.py": "ad0832771af02df12da05b1dd2c53053a042c00a40ba91bac9dfbd7b30e44483",
}
NAME = "gsa_rain_course"


def read_visual(source):
    verts, faces, colors = [], defaultdict(list), {}
    for line in (source / "night-of-rain-course.obj").read_text().splitlines():
        token, *values = line.split()
        if token == "v":
            verts.append(tuple(map(float, values)))
        elif token == "usemtl":
            material = values[0]
        elif token == "f":
            faces[material].append([int(k) - 1 for k in values])
    for line in (source / "night-of-rain-course.mtl").read_text().splitlines():
        values = line.split()
        if values and values[0] == "newmtl":
            name = values[1]
        if values and values[0] == "Kd":
            colors[name] = tuple(round(float(x)*255) for x in values[1:])
    return verts, faces, colors


def convert(source, out, dff, col):
    verts, faces, colors = read_visual(source)
    visual = dff.Geometry()
    visual.vertices = [dff.Vector(*p) for p in verts]
    visual.bounding_sphere = dff.Sphere(0., 0., 0., max(dist((0, 0, 0), p) for p in verts))
    visual.export_flags["light"] = False
    visual.prelit_colors = [dff.RGBA(255, 255, 255, 255)] * len(verts)
    for i, (material, triangles) in enumerate(faces.items()):
        m = dff.Material()
        m.flags = 0
        m.color = dff.RGBA(*colors[material], 255)
        m.is_textured = 0
        m.surface_properties = dff.GeomSurfPro(1., 0., 1.)
        visual.materials.append(m)
        visual.triangles.extend(dff.Triangle(b, a, i, c) for a, b, c in triangles)
    frame = dff.Frame()
    frame.rotation_matrix = dff.Matrix(dff.Vector(1., 0., 0.), dff.Vector(0., 1., 0.), dff.Vector(0., 0., 1.))
    frame.position, frame.name = dff.Vector(0., 0., 0.), NAME
    atom = dff.Atomic()
    atom.flags = 4
    clump = dff.Clump()
    clump.frame_list, clump.geometry_list, clump.atomic_list = [frame], [visual], [atom]
    clump.light_list, clump.collisions = [], []
    container = dff.dff()
    container.clumps, container.uvanim_dict = [clump], []
    container.write_file(out / (NAME + ".dff"), 0x36003)

    manifest = json.loads((source / "night-of-rain-collision-boxes.json").read_text())
    col.Sections.init_sections(3)
    model = col.ColModel()
    model.version, model.model_name = 3, NAME
    for box in manifest["collision_boxes"]:
        # Use full-size boxes (a compressed triangle mesh cannot span
        # the original 330 m slab without quantization or subdividing).
        model.boxes.append(col.TBox(tuple(box["min_model_m"]), tuple(box["max_model_m"]), col.TSurface(0, 0, 0, 0)))
    low = tuple(map(min, zip(*(b.min for b in model.boxes))))
    high = tuple(map(max, zip(*(b.max for b in model.boxes))))
    centre = tuple((a + b) / 2 for a, b in zip(low, high))
    model.bounds = col.TBounds(low, high, centre, dist(low, centre))
    col.coll(model).write_file(out / (NAME + ".col"))

    reread = dff.dff()
    reread.load_file(out / (NAME + ".dff"))
    (actual,) = reread.clumps[0].geometry_list
    if list(actual.triangles) != list(visual.triangles) or len(actual.vertices) != len(visual.vertices) or any(
            dist(a, b) > 0.00001 for a, b in zip(actual.vertices, visual.vertices)):
        raise ValueError("Native DFF round trip did not retain the original surface")
    decoder = col.coll()
    decoder.load_memory((out / (NAME + ".col")).read_bytes())
    (read_model,) = decoder.models
    if len(read_model.boxes) != len(model.boxes) or read_model.mesh_faces or any(
            dist(a.min, b.min) > 1e-6 or dist(a.max, b.max) > 1e-6 for a, b in zip(model.boxes, read_model.boxes)):
        raise ValueError("Native COL round trip did not retain the four original solids")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--dragonff", type=Path, required=True)
    parser.add_argument("--fixture", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    a = parser.parse_args()
    try:
        with TemporaryDirectory() as workspace:
            root = Path(workspace)
            for name, digest in PINNED.items():
                data = (a.dragonff / name).read_bytes()
                if hashlib.sha256(data).hexdigest() != digest:
                    raise ValueError(f"Expected DragonFF {DRAGONFF_REVISION}: {name}")
                dest = root / "library" / name
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(data)
            sys.path.insert(0, str(root / "library"))
            from gtaLib import col, dff
            source, staging = root / "source", root / "converted"
            export(a.fixture, source)
            staging.mkdir()
            convert(source, staging, dff, col)
            a.output.mkdir(parents=True, exist_ok=True)
            for path in staging.iterdir():
                (a.output / path.name).write_bytes(path.read_bytes())
    except (OSError, ValueError) as err:
        parser.error(str(err))


if __name__ == "__main__":
    main()
