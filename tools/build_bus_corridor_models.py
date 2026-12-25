#!/usr/bin/env python3
"""Build original optional Bus Corridor DFF/COL using pinned DragonFF."""
from argparse import ArgumentParser
import hashlib
import json
from math import dist
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

from build_rain_course_models import PINNED, DRAGONFF_REVISION
from export_bus_corridor import export, FACES, vertices


def convert(name, model, palette, output, dff, col):
    visual = dff.Geometry()
    points = []
    pivot = model["pivot_m"]
    collision = []
    col.Sections.init_sections(3)
    visual.export_flags["light"] = False
    for i, box in enumerate(model["boxes"]):
        low = [a-p for a,p in zip(box["min_m"],pivot)]
        high = [a-p for a,p in zip(box["max_m"],pivot)]
        start = len(points)
        points.extend(vertices(low,high))
        material = dff.Material()
        material.flags = 0
        material.color = dff.RGBA(*(round(v*255) for v in palette[box["material"]]),255)
        material.is_textured = 0
        material.surface_properties = dff.GeomSurfPro(1.,0.,1.)
        visual.materials.append(material)
        visual.triangles.extend(dff.Triangle(b-1+start,a-1+start,i,c-1+start) for a,b,c in FACES)
        if box["solid"]:
            collision.append(col.TBox(tuple(low),tuple(high),col.TSurface(0,0,0,0)))
    visual.vertices = [dff.Vector(*p) for p in points]
    visual.bounding_sphere = dff.Sphere(0.,0.,0.,max(dist((0,0,0),p) for p in points))
    visual.prelit_colors = [dff.RGBA(255,255,255,255)]*len(points)
    frame=dff.Frame()
    frame.rotation_matrix=dff.Matrix(dff.Vector(1.,0.,0.),dff.Vector(0.,1.,0.),dff.Vector(0.,0.,1.))
    frame.position,frame.name=dff.Vector(0.,0.,0.),name
    atom=dff.Atomic()
    atom.flags=4
    clump=dff.Clump()
    clump.frame_list,clump.geometry_list,clump.atomic_list=[frame],[visual],[atom]
    clump.light_list,clump.collisions=[],[]
    container=dff.dff()
    container.clumps,container.uvanim_dict=[clump],[]
    container.write_file(output/f"{name}.dff",0x36003)
    col.Sections.init_sections(3)
    cm=col.ColModel()
    cm.version,cm.model_name=3,name
    cm.boxes.extend(collision)
    low=tuple(map(min,zip(*(b.min for b in collision))))
    high=tuple(map(max,zip(*(b.max for b in collision))))
    center=tuple((a+b)/2 for a,b in zip(low,high))
    cm.bounds=col.TBounds(low,high,center,dist(low,center))
    col.coll(cm).write_file(output/f"{name}.col")

    reread=dff.dff()
    reread.load_file(output/f"{name}.dff")
    (actual,)=reread.clumps[0].geometry_list
    assert actual.triangles==visual.triangles and len(actual.vertices)==len(visual.vertices)
    assert all(dist(a,b)<.00001 for a,b in zip(actual.vertices,visual.vertices))
    decoder=col.coll()
    decoder.load_memory((output/f"{name}.col").read_bytes())
    (actual_col,)=decoder.models
    assert len(actual_col.boxes)==len(collision) and not actual_col.mesh_faces
    assert all(dist(a.min,b.min)<.00001 and dist(a.max,b.max)<.00001 for a,b in zip(actual_col.boxes,collision))


def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--dragonff",type=Path,required=True)
    p.add_argument("--fixture",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    args=p.parse_args()
    with TemporaryDirectory() as tmp:
        root=Path(tmp)
        for name,digest in PINNED.items():
            source=(args.dragonff/name).read_bytes()
            if hashlib.sha256(source).hexdigest()!=digest:
                raise ValueError(f"Expected DragonFF {DRAGONFF_REVISION}: {name}")
            dest=root/"library"/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(source)
        sys.path.insert(0,str(root/"library"))
        from gtaLib import col,dff
        source=root/"source"
        manifest=export(args.fixture,source)
        out=root/"native"
        out.mkdir()
        for name,model in manifest["models"].items():
            convert(name,model,manifest["palette"],out,dff,col)
        (out/"course-layout.json").write_bytes((source/"course-layout.json").read_bytes())
        sums={path.name:hashlib.sha256(path.read_bytes()).hexdigest() for path in sorted(out.iterdir())}
        (out/"native-sha256.json").write_text(json.dumps(sums,indent=2)+"\n",encoding="utf-8",newline="\n")
        args.output.mkdir(parents=True,exist_ok=True)
        for path in out.iterdir():
            (args.output/path.name).write_bytes(path.read_bytes())


if __name__=="__main__":
    main()
