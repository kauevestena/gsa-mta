#!/usr/bin/env python3
"""Export original Night of Rain course source assets; no native model or runtime placement."""
from argparse import ArgumentParser
from decimal import Decimal
import hashlib
import json
from pathlib import Path


SOURCE_SPEC = "33ea9fc8ef921db0e41cac6600bd4eba869a9f45"
FIXTURE_DIGEST = "d794dab65ec6d95d49a20f926185c209880002f419386c15482eef9b360c52a0"
SUITE = "hist-08-original-course-surface/0.1.0"
# Faces of a box with each normal pointing outwards. No panel has a
# second collision representation, and the whole deck is one solid.
FACES = ((1, 4, 3), (1, 3, 2), (5, 6, 7), (5, 7, 8),
         (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6),
         (3, 4, 8), (3, 8, 7), (4, 1, 5), (4, 5, 8))


def vertices(low, high):
    x, y, z = low
    X, Y, Z = high
    return [(x, y, z), (X, y, z), (X, Y, z), (x, Y, z),
            (x, y, Z), (X, y, Z), (X, Y, Z), (x, Y, Z)]


def export(fixture: Path, output: Path):
    raw = fixture.read_bytes()
    if hashlib.sha256(raw).hexdigest() != FIXTURE_DIGEST:
        raise ValueError(f"use the exact {SUITE} fixture from gsa-spec {SOURCE_SPEC}")
    course = json.loads(raw, parse_float=Decimal)
    # Make the pivot explicit: centre the 330 m build, not the survey
    # origin. Translation only, so even small panel heights stay exact.
    pivot = (150, 0, 0)
    collision = []
    obj = ["# Original HIST-08 modeled geometry. X=east, Y=north, Z=up; units metres.",
           "mtllib night-of-rain-course.mtl"]
    for index, box in enumerate(course["boxes"]):
        low = tuple(p - shift for p, shift in zip(box["min_offset_m"], pivot))
        high = tuple(p - shift for p, shift in zip(box["max_offset_m"], pivot))
        obj.extend((f'o {box["id"]}', f'usemtl {"asphalt" if index == 0 else "check_panel"}'))
        obj.extend("v " + " ".join(f"{value:f}" for value in p) for p in vertices(low, high))
        obj.extend("f " + " ".join(str(v + 8*index) for v in face) for face in FACES)
        collision.append({"id": box["id"], "min_model_m": [float(x) for x in low],
                          "max_model_m": [float(x) for x in high]})
    witness = {"suite": SUITE, "spec_revision": SOURCE_SPEC, "fixture_sha256": FIXTURE_DIGEST,
               "nominal_west_enu_m": [float(x) for x in course["frame_origin_enu_m"]],
               "model_pivot_east_north_up_from_west_m": pivot, "collision_boxes": collision}
    output.mkdir(parents=True, exist_ok=True)
    (output / "night-of-rain-course.obj").write_text("\n".join(obj) + "\n", encoding="utf-8", newline="\n")
    (output / "night-of-rain-course.mtl").write_text(
        "newmtl asphalt\nKd 0.19 0.20 0.20\n\nnewmtl check_panel\nKd 0.29 0.30 0.28\n",
        encoding="utf-8", newline="\n")
    (output / "night-of-rain-collision-boxes.json").write_text(
        json.dumps(witness, indent=2) + "\n", encoding="utf-8", newline="\n")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--fixture", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        export(args.fixture, args.output)
    except (ValueError, OSError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
