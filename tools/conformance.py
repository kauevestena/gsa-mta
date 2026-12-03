#!/usr/bin/env python3
"""Run the pinned shared inputs against the actual resource Lua services."""
import argparse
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
    args = parser.parse_args()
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
    run(args.lua, str(ROOT / "tests/runner.lua"), str(resource), str(spec),
        str(args.output.resolve()), rev, digest)
    run(sys.executable, checker, "--results", str(args.output.resolve()))
    run(args.lua, str(ROOT / "tests/camera.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/facades.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/hud_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/platform.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/quality.lua"), str(resource))


if __name__ == "__main__":
    main()
