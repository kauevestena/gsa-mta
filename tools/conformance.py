#!/usr/bin/env python3
"""Run the pinned shared inputs against the actual resource Lua services."""
import argparse
from hashlib import sha256
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def run(*cmd, **kwargs):
    return subprocess.run(cmd, check=True, text=True, **kwargs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", type=Path, required=True)
    parser.add_argument("--lua", default="lua5.1")
    parser.add_argument("--output", type=Path, default=Path("results.json"))
    parser.add_argument("--camera-output", type=Path, default=Path("camera-results.json"))
    args = parser.parse_args()
    if args.camera_output.resolve() == args.output.resolve():
        parser.error("Control and camera evidence require distinct output paths")
    spec = args.spec.resolve()
    pinned = (ROOT / "SPEC_REVISION").read_text().strip()
    sha = run("git", "-C", str(spec), "rev-parse", "HEAD", capture_output=True).stdout.strip()
    if sha != pinned or run("git", "-C", str(spec), "status", "--porcelain", "--untracked-files=no", capture_output=True).stdout.strip():
        raise SystemExit("Shared spec checkout must be clean and pinned to " + pinned)
    checker = str(spec / "tools/check.py")
    run(sys.executable, checker)
    digest = run(sys.executable, checker, "--input-digest", capture_output=True).stdout.strip()
    rev = run("git", "-C", str(ROOT), "rev-parse", "HEAD", capture_output=True).stdout.strip()
    resource = ROOT / "resources/gsa"
    for script in ET.parse(resource / "meta.xml").getroot().findall("script"):
        path = resource / script.attrib["src"]
        # Parse without invoking engine functions.
        run(args.lua, "-e", "assert(loadfile(" + repr(str(path)) + "))")
    # Every global each script touches must be a known name for its side.
    run(sys.executable, str(ROOT / "tools/mta_api_check.py"), "--luac", args.lua.replace("lua", "luac", 1))
    run(args.lua, str(ROOT / "tests/runner.lua"), str(resource), str(spec),
        str(args.output.resolve()), rev, digest)
    run(sys.executable, checker, "--results", str(args.output.resolve()))
    camera_input = spec / "fixtures/mms-camera/0.2.0/inputs.json"
    camera_output = str(args.camera_output.resolve())
    run(args.lua, str(ROOT / "tests/camera_conformance.lua"), str(resource),
        str(camera_input), camera_output, rev, sha256(camera_input.read_bytes()).hexdigest())
    run(sys.executable, str(spec / "tools/check_camera.py"), "--results", camera_output)
    run(args.lua, str(ROOT / "tests/camera.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/facades.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/hud_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/platform.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/quality.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/career.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/navigation.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/lidar.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/calibration.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/underpass.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/hazard.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/pavement.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/fog.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/ppk.lua"), str(resource))


if __name__ == "__main__":
    main()
