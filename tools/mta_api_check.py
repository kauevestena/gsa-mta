#!/usr/bin/env python3
"""Check that every global a resource script reads or writes is known.

Each script listed in meta.xml is compiled with luac (not run). Its global
reads and writes are compared with the Lua base library, the GSA namespace
and the MTA:SA functions and variables available on that script's side
(server or client). The lists name only the MTA API this resource relies on;
a new engine call must be added deliberately, on the correct side. This
catches misspelt names, client-only calls on the server (and vice versa)
and accidental globals.
"""
import argparse
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]

LUA = {
    "assert", "error", "ipairs", "next", "pairs", "pcall", "select", "tonumber",
    "tostring", "type", "unpack", "setmetatable", "getmetatable", "rawget", "rawset",
    "math", "string", "table",
}
# MTA:SA 1.6 API used by this resource, by side.
SHARED = {
    "addCommandHandler", "addEvent", "addEventHandler", "outputChatBox", "outputDebugString",
    "getElementPosition", "getElementRotation", "getElementVelocity", "getElementType",
    "getElementDimension", "getElementInterior", "isElement", "destroyElement", "setTimer",
    "getTickCount", "getPedOccupiedVehicle", "getVehicleOccupant", "getVehicleType", "isPedDead",
    "createBlip", "isLineOfSightClear",
    "root", "resourceRoot", "source",
}
SERVER = SHARED | {
    "getAccountData", "setAccountData", "getPlayerAccount", "isGuestAccount", "getAccountName",
    "triggerClientEvent", "fileCreate", "fileWrite", "fileClose",
    "client",
}
CLIENT = SHARED | {
    "bindKey", "unbindKey", "getKeyBoundToCommand", "dxDrawLine3D", "dxDrawRectangle", "dxDrawText",
    "getCameraMatrix", "getScreenFromWorldPosition", "guiGetScreenSize", "tocolor",
    "setFogDistance", "resetFogDistance",
    "triggerServerEvent", "localPlayer",
}
# The resource's own namespace; core modules create it.
OWN_WRITES = {"GSA"}

PATTERNS = (
    re.compile(r"\b(GETGLOBAL|SETGLOBAL)\b.*;\s*([A-Za-z_][A-Za-z0-9_]*)\s*$"),  # Lua 5.1
    re.compile(r"\b(GETTABUP|SETTABUP)\b.*;\s*_ENV\s+\"([A-Za-z_][A-Za-z0-9_]*)\""),  # Lua 5.2+
)


def globals_of(luac, path):
    listing = subprocess.run([luac, "-p", "-l", str(path)], check=True, text=True,
                             capture_output=True).stdout
    reads, writes = set(), set()
    for line in listing.splitlines():
        for pattern in PATTERNS:
            m = pattern.search(line)
            if m:
                (writes if m.group(1).startswith("SET") else reads).add(m.group(2))
    return reads, writes


def check(luac):
    resource = ROOT / "resources/gsa"
    problems = []
    for script in ET.parse(resource / "meta.xml").getroot().findall("script"):
        side = script.attrib.get("type", "server")
        allowed = {"server": SERVER, "client": CLIENT, "shared": SERVER & CLIENT}[side] | LUA | OWN_WRITES
        path = resource / script.attrib["src"]
        reads, writes = globals_of(luac, path)
        for name in sorted(reads - allowed):
            problems.append(f"{script.attrib['src']} ({side}): unknown global read '{name}'")
        for name in sorted(writes - OWN_WRITES):
            problems.append(f"{script.attrib['src']} ({side}): writes global '{name}'")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luac", default="luac5.1")
    args = parser.parse_args()
    problems = check(args.luac)
    for p in problems:
        print(p)
    if problems:
        raise SystemExit(1)
    print("PASS MTA API surface: every script global is a known Lua, GSA or MTA name for its side")


if __name__ == "__main__":
    main()
