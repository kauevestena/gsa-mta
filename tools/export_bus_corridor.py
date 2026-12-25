#!/usr/bin/env python3
"""Author original HIST-05 native-course source; no placement or capture."""
from argparse import ArgumentParser
import hashlib
import json
from pathlib import Path

from export_rain_course import FACES, vertices

SPEC = "beb096d0e7163810bf01b3eee4f1dcf394ab038a"
FIXTURE_SHA256 = "2466fff98e2a9d83971caed283d97c12f6e6b1fb513bc9b8c72780ffc83b5fd2"
COLORS = {
    "road": (0.19, 0.20, 0.20),
    "survey_lane": (0.22, 0.40, 0.53),   # original CityBusCorridor.cs
    "edge_stripe": (0.94, 0.85, 0.47), # original 0.13 m stripe
    "sign": (0.22, 0.40, 0.53),
    "post": (0.51, 0.52, 0.49),
}


def box(name, material, low, high, solid):
    if any(a >= b for a, b in zip(low, high)):
        raise ValueError(name)
    return {"id": name, "material": material, "min_m": low, "max_m": high, "solid": solid}


def author(fixture):
    raw = fixture.read_bytes()
    if hashlib.sha256(raw).hexdigest() != FIXTURE_SHA256:
        raise ValueError("use the exact pinned HIST-05 layout fixture")
    src = json.loads(raw)
    origin = src["legs_enu_m"][0]["end"]
    offset = lambda p: [a-b for a,b in zip(p, origin)]
    legs = [{**leg, "start": offset(leg["start"]), "end": offset(leg["end"])} for leg in src["legs_enu_m"]]
    stops = [{"id": row["id"], "region": row["region"], "center_m": offset(row["center_enu_m"])}
             for row in src["stop_signs"]]
    if legs != [{"id":"port","start":[0,230,0],"end":[0,0,0]},
                {"id":"waterfront","start":[0,0,0],"end":[230,0,0]}]:
        raise ValueError("unexpected original reference layout")
    # Road support is a port-specific optional authoring choice, not the
    # original eligibility polygon. Adjacent deck permits entry/exit.
    # Nonoverlapping solids meet exactly at E=8 m; paint is not collision.
    port = [
        box("port_deck","road",[-8,-8,-.3],[8,238,0],True),
        box("port_blue","survey_lane",[-2.25,-2.25,0],[2.25,232.25,.004],False),
        box("corner_blue","survey_lane",[2.25,-2.25,0],[8,2.25,.004],False),
        box("port_west_stripe","edge_stripe",[-2.315,-2.25,.004],[-2.185,232.25,.008],False),
        box("port_east_stripe","edge_stripe",[2.185,2.25,.004],[2.315,232.25,.008],False),
        box("corner_south_stripe","edge_stripe",[2.25,-2.315,.004],[8,-2.185,.008],False),
        box("corner_north_stripe","edge_stripe",[2.315,2.185,.004],[8,2.315,.008],False),
    ]
    waterfront = [
        box("waterfront_deck","road",[8,-8,-.3],[238,8,0],True),
        box("waterfront_blue","survey_lane",[8,-2.25,0],[232.25,2.25,.004],False),
        box("waterfront_south_stripe","edge_stripe",[8,-2.315,.004],[232.25,-2.185,.008],False),
        box("waterfront_north_stripe","edge_stripe",[8,2.185,.004],[232.25,2.315,.008],False),
    ]
    # Panel geometry has the original .8 x .8 x 1.2 m target extent,
    # centered at the six reference U=2 m offsets. The post is support.
    sign = [
        box("stop_panel","sign",[-.4,-.4,-.6],[.4,.4,.6],True),
        box("stop_support","post",[-.045,-.045,-2],[.045,.045,-.6],True),
    ]
    models = {"gsa_bus_port": {"pivot_m":[0,115,0],"boxes":port},
              "gsa_bus_waterfront":{"pivot_m":[123,0,0],"boxes":waterfront},
              "gsa_bus_stop":{"pivot_m":[0,0,0],"boxes":sign}}
    return {"suite":src["suite"],"spec_revision":SPEC,"fixture_sha256":FIXTURE_SHA256,
            "reference_origin_enu_m":origin,"lane_half_width_m":src["lane_half_width_m"],
            "legs":legs,"stops":stops,"models":models,"palette":COLORS}


def export(fixture, output):
    manifest = author(fixture)
    output.mkdir(parents=True, exist_ok=True)
    for name, model in manifest["models"].items():
        pivot = model["pivot_m"]
        lines = [f"# {name}, original authored local metres", f"mtllib {name}.mtl"]
        for index, b in enumerate(model["boxes"]):
            low = [a-p for a,p in zip(b["min_m"], pivot)]
            high = [a-p for a,p in zip(b["max_m"], pivot)]
            lines.extend((f'o {b["id"]}', f'usemtl {b["material"]}'))
            lines.extend("v " + " ".join(f"{v:.6f}" for v in p) for p in vertices(low,high))
            lines.extend("f " + " ".join(str(v+index*8) for v in face) for face in FACES)
        (output/f"{name}.obj").write_text("\n".join(lines)+"\n", encoding="utf-8", newline="\n")
        (output/f"{name}.mtl").write_text("\n".join(f"newmtl {k}\nKd " + " ".join(map(str,v)) for k,v in COLORS.items())+"\n",
                                         encoding="utf-8", newline="\n")
    (output/"course-layout.json").write_text(json.dumps(manifest,indent=2)+"\n", encoding="utf-8", newline="\n")
    return manifest


if __name__ == "__main__":
    parser=ArgumentParser(description=__doc__)
    parser.add_argument("--fixture", type=Path,required=True)
    parser.add_argument("--output", type=Path,required=True)
    args=parser.parse_args()
    export(args.fixture,args.output)
