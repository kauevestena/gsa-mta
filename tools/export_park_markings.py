#!/usr/bin/env python3
"""Export the original Park Sprint gate furniture and paint, without collision."""
from argparse import ArgumentParser
from dataclasses import dataclass
import json
from math import atan2, cos, sin, hypot, isfinite, radians
from pathlib import Path

REVISION = "bb4b6fc15fde66c893e6b1059a47b3425388e0f4"
MATERIALS = {"ink": "193c41", "track": "426465", "mint": "71efcb", "yellow": "ffc255", "white": "fff0d5"}
SIDES = (-1, 1)
# Normals face out; native conversion may reverse winding for the engine.
FACES = ((0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4),
         (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7))


@dataclass(frozen=True)
class Box:
    kind: str
    center: tuple
    size: tuple
    material: str
    yaw: float = 0.0

    def corners(self):
        e, n, u = self.center
        h, w, z = (x/2 for x in self.size)
        c, s = cos(self.yaw), sin(self.yaw)
        for k in (-z, z):
            for x, y in ((-h, -w), (h, -w), (h, w), (-h, w)):
                yield e+c*x-s*y, n+s*x+c*y, u+k


def authored_boxes(layout, replay):
    if (layout["suite"], replay["suite"]) != ("park-sprint-layout/0.1.0", "park-sprint-replay/0.1.0"):
        raise ValueError("Wrong Park Sprint layout or replay")
    if layout["source_revision"] != REVISION or replay["source_revision"] != REVISION:
        raise ValueError("Unexpected original revision")
    if layout["course_markings_collide"] is not False:
        raise ValueError("The authoring marks cannot be collision")
    gates = replay["gates"]
    half, span = replay["gate_half_width_m"], layout["gate_post_half_span_m"]
    width = layout["course_paint_width_m"]
    heights = layout["gate_height_m_by_role"]
    def finite(v):
        return isinstance(v, (int, float)) and not isinstance(v, bool) and isfinite(v)

    if (not all(finite(v) for v in (half, span, width)) or
            not 0 < half < span <= 5 or not half*2 < width <= 10 or
            set(heights) != {"start", "intermediate", "finish"} or
            not all(finite(h) and 1 < h <= 8 for h in heights.values())):
        raise ValueError("Invalid gate footprint")
    # Input is the pinned local course, not a projected map or an unbounded route.
    # Keep generation and the eventual model extent bounded even for bad inputs.
    if (len(gates) != 5 or gates[0] != [0, 0] or
            not all(isinstance(p, list) and len(p) == 2 and finite(p[0]) and finite(p[1]) and abs(p[1]) <= 13
                    for p in gates) or gates[-1][0] != 200 or
            not all(3 <= b[0]-a[0] <= 100 for a, b in zip(gates, gates[1:]))):
        raise ValueError("Invalid local course coordinates")
    boxes, labels = [], []
    for a, b in zip(gates, gates[1:]):
        dx, dy = b[0]-a[0], b[1]-a[1]
        length, heading = hypot(dx, dy), atan2(dy, dx)
        e, n = (a[0]+b[0])*0.5, (a[1]+b[1])*0.5
        boxes.append(Box("track", (e,n,-0.19), (length+0.02,width,0.04), "track", heading))
        for side in SIDES:
            cross = (half+0.25)*side
            boxes.append(Box("edge", (e-sin(heading)*cross,n+cos(heading)*cross,-0.155),
                             (length,0.095,0.018), "mint", heading))
        distance = 6
        while distance < length-2:
            for side in SIDES:
                cross = 0.20*side
                at = (a[0]+cos(heading)*distance+sin(heading)*cross,
                      a[1]+sin(heading)*distance-cos(heading)*cross,-0.135)
                boxes.append(Box("chevron", at, (0.85,0.11,0.02), "white", heading+radians(31*side)))
            distance += 8

    for i, (e, n) in enumerate(gates):
        role = "start" if i == 0 else ("finish" if i == len(gates)-1 else "intermediate")
        arch = role != "intermediate"
        height = layout["gate_height_m_by_role"][role]
        accent = "yellow" if arch else "mint"
        for side in SIDES:
            near = n + side*span
            boxes.extend((
                Box("post", (e,near,0.5*height), (0.24,0.23,height), "ink"),
                Box("post-accent", (e,near,height-0.62), (0.29,0.28,1.18), accent),
                Box("post-base-mark", (e,near,0.56), (0.26,0.26,0.22), "white"),
            ))
            if not arch:
                boxes.append(Box("post-blade", (e,near+0.44*side,height-0.04), (0.12,1.0,0.56), accent))
        if arch:
            boxes.append(Box("arch", (e,n,height), (0.32,2*half+0.65,0.68), "ink"))
        for col in range(10):
            for row in range(2 if arch else 1):
                center = (e+0.43*row,n-half+(col+0.5)*2*half/10,-0.095)
                boxes.append(Box("check", center, (0.44,2*half/10,0.025),
                                 "white" if (col+row)%2 == 0 else "ink"))
        labels.append({"role":role,"gate_index":i,"text":role.upper() if arch else str(i),
                       "position_enu_m":[e-(0.20 if arch else 0),n,height+(0 if arch else 0.40)]})
    return boxes, labels


def export(layout, replay, out):
    boxes, labels = authored_boxes(layout,replay)
    # Keep real-world/UTM coordinates, scenery and collision out of this asset.
    obj = ["mtllib park-markings.mtl"]
    for i, box in enumerate(boxes):
        obj.extend((f"g {box.kind}-{i}", f"usemtl {box.material}"))
        obj.extend("v %.6f %.6f %.6f" % p for p in box.corners())
        start = i*8+1
        obj.extend("f %d %d %d" % tuple(start+x for x in face) for face in FACES)
    mtl, meta = [], {"units":"m","axes":"local east,north,up","source_revision":REVISION,
        "purpose":"Prepared visual model only; no native placement or collision.",
        "collision":False,"gate_labels":labels,"visual_boxes":len(boxes),"vertices":8*len(boxes),"faces":12*len(boxes)}
    for key, color in MATERIALS.items():
        mtl.extend((f"newmtl {key}", "Kd "+" ".join(f"{int(color[i:i+2],16)/255:.6f}" for i in range(0,6,2))))
    out.mkdir(parents=True,exist_ok=True)
    (out/"park-markings.obj").write_text("\n".join(obj)+"\n")
    (out/"park-markings.mtl").write_text("\n".join(mtl)+"\n")
    (out/"park-markings.json").write_text(json.dumps(meta,ensure_ascii=False,indent=2)+"\n")
    return meta


if __name__ == "__main__":
    parser=ArgumentParser(description=__doc__)
    for key in ("layout","replay","output"):
        parser.add_argument("--"+key,type=Path,required=True)
    args=parser.parse_args()
    print(export(json.loads(args.layout.read_text()),json.loads(args.replay.read_text()),args.output))
