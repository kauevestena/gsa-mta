"""Independent read of original Bus Corridor authored native model bytes."""
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

asset=Path("resources/gsa_bus_course/assets")
fixture=json.loads(Path(sys.argv[1]).read_text())
manifest=json.loads((asset/"course-layout.json").read_text())
origin=fixture["legs_enu_m"][0]["end"]
assert origin==manifest["reference_origin_enu_m"]
assert hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest()==manifest["fixture_sha256"]
assert manifest["lane_half_width_m"]==fixture["lane_half_width_m"]==2.25
assert [r["id"] for r in manifest["stops"]]==[r["id"] for r in fixture["stop_signs"]]
for s,t in zip(manifest["stops"],fixture["stop_signs"]):
    assert s["center_m"]==[a-b for a,b in zip(t["center_enu_m"],origin)]
models=manifest["models"]
paint=[b for name,model in models.items() if name!="gsa_bus_stop" for b in model["boxes"] if b["material"]=="survey_lane"]
decks=[b for name,model in models.items() if name!="gsa_bus_stop" for b in model["boxes"] if b["solid"]]
assert len(decks)==2 and decks[0]["max_m"][0]==decks[1]["min_m"][0]==8
assert all(b["solid"] is False for b in paint)
def contains(box,p):return all(a<=x<=b for x,a,b in zip(p,box["min_m"][:2],box["max_m"][:2]))
for row in fixture["horizontal_probes"]:
    ref=[a-b for a,b in zip(row["point_enu_m"],origin)]
    assert any(contains(b,ref[:2]) for b in paint)==row["in_lane"],row["id"]
for x in range(-8,239):
    for y in (-8,-3,0,3,8):
        if x>=-8:assert any(contains(b,[x,y]) for b in decks)
assert models["gsa_bus_stop"]["boxes"][0]["min_m"]==[-.4,-.4,-.6]
assert models["gsa_bus_stop"]["boxes"][0]["max_m"]==[.4,.4,.6]

def near(a,b,tol=.00001):return len(a)==len(b) and all(abs(x-y)<=tol for x,y in zip(a,b))
def sections(data,start,end):
    while start<end:
        tag,size,_=struct.unpack_from("<III",data,start)
        pos=start+12
        assert pos+size<=end
        yield tag,pos,pos+size
        start=pos+size
    assert start==end
def payload(rows,tag):
    (_,start,end),=[row for row in rows if row[0]==tag]
    return start,end
for name,model in models.items():
    boxes=[([x-p for x,p in zip(b["min_m"],model["pivot_m"])],
            [x-p for x,p in zip(b["max_m"],model["pivot_m"])],b["solid"]) for b in model["boxes"]]
    collision=[(lo,hi) for lo,hi,solid in boxes if solid]
    c=(asset/f"{name}.col").read_bytes()
    magic,length,actual_name,_=struct.unpack_from("<4sI22sH",c)
    assert magic==b"COL3" and length+8==len(c) and actual_name.rstrip(b"\0").decode()==name
    bounds=struct.unpack_from("<10f",c,32)
    limits=[min(lo[i] for lo,_ in collision) for i in range(3)]+[max(hi[i] for _,hi in collision) for i in range(3)]
    center=[(a+b)/2 for a,b in zip(limits[:3],limits[3:])]
    assert near(bounds[:6],limits) and near(bounds[6:9],center)
    assert abs(bounds[9]-math.dist(limits[:3],center))<.00002
    spheres,n,faces,lines,flags,soff,boff,loff,voff,foff,planes=struct.unpack_from("<HHHBx7I",c,72)
    assert (spheres,n,faces,lines,flags,loff,planes)==(0,len(collision),0,0,2,0,0)
    assert soff==boff and foff==voff and boff+4+28*n==len(c)
    for i,(low,high) in enumerate(collision):
        item=struct.unpack_from("<6f4B",c,boff+4+28*i)
        assert near(item[:3],low) and near(item[3:6],high) and item[6:]==(0,0,0,0)
    d=(asset/f"{name}.dff").read_bytes()
    clump=list(sections(d,*payload(sections(d,0,len(d)),0x10)))
    geo=list(sections(d,*payload(clump,0x1a)))
    geometry=list(sections(d,*payload(geo,0x0f)))
    start,end=payload(geometry,0x01)
    flags,faces,verts,morph=struct.unpack_from("<4I",d,start)
    assert (flags,faces,verts,morph)==(0x4a,len(boxes)*12,len(boxes)*8,1)
    idx=start+16+4*verts
    morph_start=idx+8*faces
    assert struct.unpack_from("<II",d,morph_start+16)==(1,0)
    points=[struct.unpack_from("<3f",d,morph_start+24+i*12) for i in range(verts)]
    assert morph_start+24+verts*12==end
    for i,(low,high,_) in enumerate(boxes):
        xyz=points[i*8:i*8+8]
        assert near(list(map(min,zip(*xyz))),low) and near(list(map(max,zip(*xyz))),high)
    for i in range(faces):
        b,a,material,c=struct.unpack_from("<4H",d,idx+8*i)
        assert len({a,b,c})==3 and material==i//12 and all(i//12*8<=k<(i//12+1)*8 for k in (a,b,c))
sums=json.loads((asset/"native-sha256.json").read_text())
assert set(sums)=={"course-layout.json",*(f"{name}.{ext}" for name in models for ext in ("dff","col"))}
for name,sha in sums.items():assert hashlib.sha256((asset/name).read_bytes()).hexdigest()==sha
print("GSA_MTA_BUS_COURSE_NATIVE_ASSETS_PASS 3 6 12")
