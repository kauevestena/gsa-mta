#!/usr/bin/env python3
"""Build the optional visual-only Park Sprint DFF from the authored layout."""
from argparse import ArgumentParser
import hashlib
import json
from math import dist
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

from build_rain_course_models import DRAGONFF_REVISION, PINNED
from export_park_markings import FACES, MATERIALS, authored_boxes, export

NAME = "gsa_park_markings"


def bake(layout, replay, output, dff):
    boxes, _ = authored_boxes(layout, replay)
    # Centre the RenderWare bound without changing the ENU source positions.
    offset = (100, 0, 0)
    points = [tuple(v-a for v,a in zip(c,offset)) for q in boxes for c in q.corners()]
    visual = dff.Geometry()
    visual.vertices = [dff.Vector(*p) for p in points]
    visual.bounding_sphere = dff.Sphere(0.,0.,0.,max(dist((0,0,0),p) for p in points))
    visual.export_flags["light"] = False
    visual.prelit_colors = [dff.RGBA(255,255,255,255)]*len(points)
    for color in MATERIALS.values():
        m=dff.Material()
        m.flags=0
        m.color=dff.RGBA(*(int(color[i:i+2],16) for i in (0,2,4)),255)
        m.is_textured=0
        m.surface_properties=dff.GeomSurfPro(1.,0.,1.)
        visual.materials.append(m)
    material_ids={k:i for i,k in enumerate(MATERIALS)}
    for i,box in enumerate(boxes):
        visual.triangles.extend(dff.Triangle(i*8+b,i*8+a,material_ids[box.material],i*8+c) for a,b,c in FACES)
    frame=dff.Frame()
    frame.rotation_matrix=dff.Matrix(dff.Vector(1.,0.,0.),dff.Vector(0.,1.,0.),dff.Vector(0.,0.,1.))
    frame.position,frame.name=dff.Vector(0.,0.,0.),NAME
    atom=dff.Atomic(); atom.flags=4
    clump=dff.Clump()
    clump.frame_list,clump.geometry_list,clump.atomic_list=[frame],[visual],[atom]
    clump.light_list,clump.collisions=[],[]
    container=dff.dff()
    container.clumps,container.uvanim_dict=[clump],[]
    output.mkdir(parents=True,exist_ok=True)
    dest=output/(NAME+".dff")
    container.write_file(dest,0x36003)
    read=dff.dff();read.load_file(dest)
    (part,)=read.clumps
    (actual,)=part.geometry_list
    if (list(actual.triangles)!=list(visual.triangles) or len(actual.vertices)!=len(points)
            or any(dist(a,b)>0.00001 for a,b in zip(actual.vertices,points)) or part.collisions
            or [m.color for m in actual.materials]!=[m.color for m in visual.materials]):
        raise ValueError("The native visual model did not round-trip without collision")
    facts=export(layout,replay,output/"source")
    facts["model_origin_enu_m"]=list(offset)
    facts["native_model"]=NAME+".dff"
    facts["native_placements_verified"]=False
    (output/(NAME+".json")).write_text(json.dumps(facts,indent=2)+"\n")
    return facts


if __name__=="__main__":
    parser=ArgumentParser(description=__doc__)
    for key in ("dragonff","layout","replay","output"):
        parser.add_argument("--"+key,type=Path,required=True)
    args=parser.parse_args()
    with TemporaryDirectory() as work:
        root=Path(work)
        for name,expected in PINNED.items():
            data=(args.dragonff/name).read_bytes()
            if hashlib.sha256(data).hexdigest()!=expected:
                raise ValueError(f"Expected DragonFF {DRAGONFF_REVISION}: {name}")
            dest=root/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(data)
        sys.path.insert(0,str(root))
        from gtaLib import dff
        result=bake(json.loads(args.layout.read_text()),json.loads(args.replay.read_text()),args.output,dff)
        print("GSA_MTA_PARK_NATIVE_VISUAL_SOURCE",result["vertices"],result["faces"])
