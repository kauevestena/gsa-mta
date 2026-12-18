#!/usr/bin/env python3
"""Build optional GTA SA models from the original Harbor Tunnel mesh export.

Use a trusted local DragonFF checkout at the revision below. No network
fetch or Blender installation is performed by this utility.
"""
from argparse import ArgumentParser
from collections import defaultdict
from math import dist
from pathlib import Path
import json
import subprocess
import sys

DRAGONFF_REVISION = "d17450e7b694044b3c23232f3d5300f9d5e2732a"
parser = ArgumentParser(description=__doc__)
parser.add_argument("--dragonff", required=True, type=Path)
parser.add_argument("--obj-directory", required=True, type=Path)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args()
tool = args.dragonff.resolve()
rev = subprocess.check_output(["git", "-C", str(tool), "rev-parse", "HEAD"], text=True).strip()
changes = subprocess.check_output(["git", "-C", str(tool), "status", "--porcelain",
                                   "--untracked-files=no"], text=True)
if rev != DRAGONFF_REVISION or changes:
    parser.error(f"use a clean DragonFF checkout at {DRAGONFF_REVISION}")
sys.path.insert(0, str(tool))
from gtaLib import dff, col
obj = args.obj_directory
out = args.output
out.mkdir(parents=True, exist_ok=True)

origin=(124.,0.,0.)
name='gsa_port_tunnel'

def read_obj(path):
    vertices=[]; faces=defaultdict(list); parts=defaultdict(list)
    for row in path.read_text().splitlines():
        op,*v=row.split()
        if op=='o': part=v[0]
        if op=='usemtl': material=v[0]
        if op=='v':
            p=tuple(float(c)-o for c,o in zip(v,origin))
            vertices.append(p); parts[part].append(p)
        if op=='f': faces[material].append([int(i)-1 for i in v])
    return vertices,faces,parts

colors={}
for row in (obj/'port-tunnel.mtl').read_text().splitlines():
    v=row.split()
    if v and v[0]=='newmtl': mat=v[1]
    if v and v[0]=='Kd': colors[mat]=tuple(round(float(x)*255) for x in v[1:])

vertices,faces,_=read_obj(obj/'port-tunnel-visual.obj')
g=dff.Geometry()
g.vertices=[dff.Vector(*p) for p in vertices]
g.bounding_sphere=dff.Sphere(0.,0.,0.,max(dist((0,0,0),p) for p in vertices))
g.export_flags["light"]=False
g.prelit_colors=[dff.RGBA(255,255,255,255)]*len(vertices)
for j,(material,triangles) in enumerate(faces.items()):
    m=dff.Material(); m.flags=0; m.color=dff.RGBA(*colors[material],255)
    m.is_textured=0; m.surface_properties=dff.GeomSurfPro(1.,0.,1.)
    g.materials.append(m)
    g.triangles.extend(dff.Triangle(b,a,j,c) for a,b,c in triangles)
cl=dff.Clump()
fr=dff.Frame()
fr.rotation_matrix=dff.Matrix(dff.Vector(1.,0.,0.),dff.Vector(0.,1.,0.),dff.Vector(0.,0.,1.))
fr.position=dff.Vector(0.,0.,0.);fr.name=name
cl.frame_list=[fr];cl.geometry_list=[g];cl.collisions=[];cl.light_list=[]
a=dff.Atomic();a.flags=4
cl.atomic_list=[a]
rd=dff.dff();rd.clumps=[cl];rd.uvanim_dict=[]
rd.write_file(out/(name+'.dff'),0x36003)
reread=dff.dff()
reread.load_file(out/(name+'.dff'))
(g2,)=reread.clumps[0].geometry_list
assert list(g2.triangles)==list(g.triangles)
assert all(dist(p,q)<.00001 for p,q in zip(g.vertices,g2.vertices))
assert [m.color for m in g2.materials]==[m.color for m in g.materials]

# Use native axis-aligned boxes, not compressed triangle faces on the deck.
# The anchor shift is explicitly reversed when placing the model.
parts={}
part=None
for row in (obj/'port-tunnel-vehicle-collision.obj').read_text().splitlines():
    op,*v=row.split()
    if op=='o': part=v[0];parts[part]=[]
    if op=='v':parts[part].append(tuple(float(c)-o for c,o in zip(v,origin)))
col.Sections.init_sections(3)
model=col.ColModel();model.version=3;model.model_name=name
all_verts=[]
for pts in parts.values():
    all_verts+=pts
    lo,hi=tuple(map(min,zip(*pts))),tuple(map(max,zip(*pts)))
    model.boxes.append(col.TBox(lo,hi,col.TSurface(0,0,0,0)))
lo,hi=tuple(map(min,zip(*all_verts))),tuple(map(max,zip(*all_verts)))
cent=tuple((a+b)/2 for a,b in zip(lo,hi))
model.bounds=col.TBounds(lo,hi,cent,max(dist(cent,p) for p in all_verts))
col.coll(model).write_file(out/(name+'.col'))
decoder=col.coll()
decoder.load_memory((out/(name+'.col')).read_bytes())
assert len(decoder.models)==1 and decoder.models[0].model_name==name
assert len(decoder.models[0].boxes)==4 and not decoder.models[0].mesh_faces
for a,b in zip(model.boxes,decoder.models[0].boxes):
    assert dist(a.min,b.min)<1e-6 and dist(a.max,b.max)<1e-6
print(json.dumps({"vertices":len(g2.vertices),"faces":len(g2.triangles),"materials":len(g2.materials),"collision_boxes":len(model.boxes),"anchor_local_enu_m":origin}))
