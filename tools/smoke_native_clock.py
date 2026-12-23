#!/usr/bin/env python3
"""Opt-in, offline MTA server smoke. Never fetches or installs software."""
import argparse
from contextlib import closing
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sqlite3
import stat
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PLATFORM_ROOT = "multitheftauto_linux_x64"
LIBRARIES = {"core.so", "deathmatch.so", "net.so", "xmll.so"}
RUNTIME_FILES = {"mta-server64"} | {"x64/" + lib for lib in LIBRARIES}
RUNTIME_UNUSED = {"LICENSE", "NOTICE", "README", "x64/dbconmy.so"}

CONFIG = """<config>
 <servername>Disposable GSA Clock Smoke</servername>
 <serverip>127.0.0.1</serverip><serverport>23003</serverport><maxplayers>1</maxplayers>
 <ase>0</ase><httpserver>0</httpserver><httpport>23005</httpport><donotbroadcastlan>1</donotbroadcastlan>
 <voice>0</voice><minclientversion_auto_update>0</minclientversion_auto_update>
 <logfile>logs/server.log</logfile><authfile>logs/server_auth.log</authfile>
 <scriptdebuglogfile>logs/scripts.log</scriptdebuglogfile><scriptdebugloglevel>3</scriptdebugloglevel>
 <acl>acl.xml</acl>
 <resource src="gsa" startup="1" protected="0"/>
 <resource src="clock_probe" startup="1" protected="0"/>
</config>
"""

ACL = """<acl>
 <group name="Everyone"><acl name="Default"/><object name="user.*"/><object name="resource.*"/></group>
 <group name="ClockProbe"><acl name="ClockProbe"/><object name="resource.clock_probe"/></group>
 <acl name="Default"/>
 <acl name="ClockProbe"><right name="function.shutdown" access="true"/><right name="function.setTime" access="true"/></acl>
</acl>
"""

CASES = ("09:59 false", "10:00 true", "15:59 true", "16:00 false", "00:00 false")
PROBE = """addEventHandler('onResourceStart', resourceRoot, function()
    setTimer(function()
        local gsa = assert(getResourceFromName('gsa'))
        assert(getResourceState(gsa) == 'running')
        local registered = false
        for _, name in pairs(getCommandHandlers(gsa)) do
            if name == 'gsasurveywindow' then registered = true end
        end
        assert(registered and #getElementsByType('player') == 0)
        outputServerLog('GSA_CLOCK_NATIVE registered; no players')
        for _, t in ipairs({{9,59,false}, {10,0,true}, {15,59,true}, {16,0,false}, {0,0,false}}) do
            assert(setTime(t[1], t[2]))
            local h,m = getTime()
            assert(h == t[1] and m == t[2])
            local within = h >= 10 and h < 16
            assert(within == t[3])
            outputServerLog(string.format('GSA_CLOCK_NATIVE %02d:%02d %s', h, m, tostring(within)))
        end
        outputServerLog('GSA_CLOCK_NATIVE PASS (no player command invoked)')
        shutdown('Disposable GSA native clock smoke complete')
    end, 500, 1)
end)
"""

HARBOR_RESOURCES = ("gsa_harbor_tunnel", "gsa_harbor_preview")
HARBOR_PROBE = """        for _, name in ipairs({'gsa_harbor_tunnel','gsa_harbor_preview'}) do
            local resource = assert(getResourceFromName(name))
            assert(getResourceState(resource) == 'running')
        end
        local preview = assert(getResourceFromName('gsa_harbor_preview'))
        local registered = false
        for _, name in pairs(getCommandHandlers(preview)) do
            if name == 'gsaharborpreview' then registered = true end
        end
        assert(registered and #getElementsByType('player') == 0)
        local vehicle = assert(createVehicle(482, 0, 0, 450.5))
        assert(setElementDimension(vehicle, 60000))
        assert(type(isVehicleOnGround(vehicle)) == 'boolean')
        assert(type(getTickCount()) == 'number')
        assert(destroyElement(vehicle))
        outputServerLog('GSA_HARBOR_NATIVE_SERVER PASS (no client or road contact)')
"""

PARK_RESOURCES = ("gsa_park_course",)
PARK_PROBE = """        local park = assert(getResourceFromName('gsa_park_course'))
        assert(getResourceState(park) == 'running')
        local parkroot = assert(getResourceRootElement(park))
        assert(#getElementsByType('object', parkroot) == 0 and #getElementsByType('player') == 0)
        outputServerLog('GSA_PARK_NATIVE_SERVER_REGISTRATION_PASS (no player or model mount)')
"""


# Executed with trusted system Python inside bwrap, before the binary. The
# outer unshare creates the network namespace; bwrap mounts a fresh /proc.
GUARD = """import fcntl, os, pathlib, socket, struct, sys

def need(ok, reason):
    if not ok:
        raise SystemExit('Isolation check failed: ' + reason)

need(os.readlink('/proc/self/ns/net') != sys.argv[1], 'network namespace')
need(os.readlink('/proc/self/ns/pid') != sys.argv[2], 'PID namespace')
need(not pathlib.Path('/proc/net/route').read_text().splitlines()[1:], 'strong network isolation')
interfaces = pathlib.Path('/proc/net/dev').read_text().splitlines()[2:]
need([line.split(':')[0].strip() for line in interfaces] == ['lo'], 'non-loopback interface')
need(not any(pathlib.Path(p).exists() for p in ('/home','/root','/workspace','/run/user','/etc')), 'host paths')
need(set(os.environ) <= {'HOME','XDG_CONFIG_HOME','XDG_DATA_HOME','PATH','PWD','LC_ALL','TERM'}, 'environment')
need(pathlib.Path.cwd() == pathlib.Path('/server') and os.environ.get('PWD', '/server') == '/server', 'working directory')
need(os.environ['HOME'] == '/private-home' and not list(pathlib.Path('/private-home').iterdir()), 'private home')
mounts = {p[4]: p[5].split(',') for p in (s.split() for s in pathlib.Path('/proc/self/mountinfo').read_text().splitlines())}
need(all('ro' in mounts.get(p, []) for p in ('/usr', '/server', '/server/mods/deathmatch/resources/gsa')), 'read-only mounts')
data = pathlib.Path('/server/mods/deathmatch')
need(not any((data / n).exists() for n in ('internal.db', 'accounts.xml')), 'fresh account store')
config = (data / 'mtaserver.conf').read_text()
need(all(s in config for s in ('<ase>0</ase>','<httpserver>0</httpserver>', '<serverip>127.0.0.1</serverip>')), 'local-only configuration')
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    req = struct.pack('16sH14x', b'lo', 0)
    flags = struct.unpack('16sH14x', fcntl.ioctl(sock, 0x8913, req))[1]
    fcntl.ioctl(sock, 0x8914, struct.pack('16sH14x', b'lo', flags | 1))
    sock.bind(('127.0.0.1', 0))
print('GSA_CLOCK_GUARD PASS', flush=True)
os.execv('/usr/bin/timeout', ['timeout', '-k', '2s', '25s', './mta-server64', '-n', '-u', '--ip', '127.0.0.1'])
"""


def validated_members(archive, prefix, manifest=None):
    """Reject unsafe entries before writing any payload; tar metadata is not inherited."""
    result, size = {}, 0
    entry_limit = 128 if manifest is None else len(manifest)
    for m in archive:
        size += m.size
        n = m.name
        parts = PurePosixPath(n).parts
        if (not parts or n != "/".join(parts) or "\\" in n or any(ord(c) < 32 or ord(c) == 127 for c in n)
                or ".." in parts or not (parts[:len(prefix)] == prefix or (m.isdir() and parts == prefix[:len(parts)]))
                or n in result or m.type not in (tarfile.DIRTYPE, tarfile.REGTYPE, tarfile.AREGTYPE)
                or m.pax_headers or m.mode & 0o7000 or (m.isdir() and m.size != 0)
                or len(result) >= entry_limit or m.size < 0 or size > 128 * 1024 * 1024
                or (manifest is not None and manifest.get(n) != (m.isdir(), m.size))):
            raise ValueError(f"unsafe or unexpected archive entry: {n!r}")
        result[n] = m
    if manifest is not None and result.keys() != manifest.keys():
        raise ValueError("Git archive is missing committed resource paths")
    for name in result:
        for parent in PurePosixPath(name).parents:
            entry = result.get(str(parent))
            if entry is not None and not entry.isdir():
                raise ValueError(f"archive file used as a directory: {parent}")
    return result


def resource_manifest(git_tree, resource):
    """Pin the locally archived resource to its committed paths, types, and sizes."""
    listing = subprocess.check_output(
        ["/usr/bin/git", "-C", ROOT, "ls-tree", "-r", "-t", "-l", "-z", git_tree, "--", resource])
    manifest = {}
    for entry in listing.split(b"\0"):
        if not entry:
            continue
        header, name = entry.split(b"\t", 1)
        mode, kind, _, length = header.split()
        filename = os.fsdecode(name)
        if mode == b"040000" and kind == b"tree":
            manifest[filename] = (True, 0)
        elif mode in (b"100644", b"100755") and kind == b"blob":
            manifest[filename] = (False, int(length))
        else:
            raise ValueError("unsupported committed resource entry: " + filename)
    if not manifest or len(manifest) > 4096 or sum(n for _, n in manifest.values()) > 128 * 1024 * 1024:
        raise ValueError("committed resource manifest is empty or too large")
    return manifest


def copy_regular(archive, member, target, mode):
    target.parent.mkdir(parents=True, exist_ok=True)
    with os.fdopen(os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, mode), "wb") as out:
        with archive.extractfile(member) as source:
            shutil.copyfileobj(source, out)


def prepare(archive_path, expected, scratch, *, harbor=False, park=False):
    # Pin the same bytes that are inspected and copied (no second path read).
    with archive_path.open("rb") as source:
        blob = source.read(64 * 1024 * 1024 + 1)
    if len(blob) > 64 * 1024 * 1024:
        raise ValueError("server archive exceeds 64 MiB")
    if hashlib.sha256(blob).hexdigest() != expected:
        raise ValueError("server archive SHA-256 mismatch")
    if not blob.startswith(b"\x1f\x8b"):
        raise ValueError("expected a gzip MTA Linux x86-64 server tarball")
    engine = scratch / "engine"
    (engine / "mods/deathmatch").mkdir(parents=True)
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as archive:
        members = validated_members(archive, (PLATFORM_ROOT,))
        relative = {str(PurePosixPath(n).relative_to(PLATFORM_ROOT)): m for n, m in members.items()}
        dirs = {".", "x64", "mods", "mods/deathmatch"}
        if any(name not in (dirs if m.isdir() else RUNTIME_FILES | RUNTIME_UNUSED) for name, m in relative.items()):
            raise ValueError("archive layout differs from the supported MTA Linux x86-64 server bundle")
        if not RUNTIME_FILES <= relative.keys():
            raise ValueError("server archive lacks required launcher or libraries")
        for name in sorted(RUNTIME_FILES):
            with archive.extractfile(relative[name]) as obj:
                header = obj.read(20)
            if len(header) != 20 or header[:6] != b"\x7fELF\x02\x01" or header[18:20] != b"\x3e\x00":
                raise ValueError(f"expected x86-64 ELF runtime file: {name}")
            copy_regular(archive, relative[name], engine / name, 0o700 if name == "mta-server64" else 0o400)
    # Git archive avoids staging edits, untracked files, links to the worktree,
    # Git metadata, or credentials into the native server filesystem.
    revision = subprocess.check_output(["/usr/bin/git", "-C", ROOT, "rev-parse", "HEAD"], text=True).strip()
    git_tree = subprocess.check_output(["/usr/bin/git", "-C", ROOT, "rev-parse", revision + "^{tree}"], text=True).strip()
    data = scratch / "deathmatch"
    resources = data / "resources"
    extra = HARBOR_RESOURCES if harbor else (PARK_RESOURCES if park else ())
    source_names = ("gsa",) + extra
    for name in source_names:
        resource_path = f"resources/{name}"
        manifest = resource_manifest(git_tree, resource_path)
        packed = subprocess.check_output(
            ["/usr/bin/git", "-C", ROOT, "archive", git_tree, resource_path + "/"])
        with tarfile.open(fileobj=io.BytesIO(packed), mode="r:") as archive:
            for n, m in validated_members(archive, ("resources", name), manifest).items():
                if m.isreg():
                    copy_regular(archive, m, data / n, 0o600 if name == "gsa" else 0o400)
        if not (resources / name / "meta.xml").is_file():
            raise ValueError("committed resource missing meta.xml: " + name)
    probe = resources / "clock_probe"
    probe.mkdir()
    (data / "logs").mkdir()
    (scratch / "home").mkdir()
    config = CONFIG
    if extra:
        entries = "".join(f' <resource src="{name}" startup="1" protected="0"/>\n'
                          for name in extra)
        config = CONFIG.replace(' <resource src="clock_probe"', entries + ' <resource src="clock_probe"')
    (data / "mtaserver.conf").write_text(config, encoding="utf-8")
    (data / "acl.xml").write_text(ACL, encoding="utf-8")
    (data / "banlist.xml").write_text("<banlist/>\n", encoding="utf-8")
    (probe / "meta.xml").write_text('<meta><script src="probe.lua" type="server"/></meta>\n', encoding="utf-8")
    probe_check = PROBE
    if extra:
        anchor = "        local gsa = assert(getResourceFromName('gsa'))"
        probe_check = PROBE.replace(anchor, (HARBOR_PROBE if harbor else PARK_PROBE) + anchor, 1)
    (probe / "probe.lua").write_text(probe_check, encoding="utf-8")
    print(f"GSA {revision}; local archive SHA-256 {expected}; {len(blob)} bytes", flush=True)
    return revision


def prepare_viaduct(scratch, spec, revision):
    """Extend only the disposable resource with committed fixtures and code."""
    pin = "37290f938c5739dbeb6516455595b16559c3914b"
    rev = subprocess.check_output(["/usr/bin/git", "-C", spec, "rev-parse", "HEAD"], text=True).strip()
    if rev != pin:
        raise ValueError("native viaduct smoke requires gsa-spec " + pin)
    data = scratch / "deathmatch"
    resource = data / "resources/gsa"
    # Read from Git objects, never from uncommitted scripts or the live server.
    assets = {
        "qa-viaduct-ranges.json": (spec, pin + ":fixtures/hist-07-viaduct-range/0.1.0/expected.json"),
        "qa-viaduct-heights.json": (spec, pin + ":fixtures/hist-07-height-form/0.1.0/inputs.json"),
        "qa-viaduct-fixture.lua": (ROOT, revision + ":tests/viaduct_office_fixture.lua"),
        "qa-viaduct-probe.lua": (ROOT, revision + ":tests/viaduct_office_native.lua"),
    }
    for name, (checkout, blob) in assets.items():
        contents = subprocess.check_output(["/usr/bin/git", "-C", checkout, "show", blob])
        if not contents or len(contents) > 64 * 1024:
            raise ValueError("unexpected native viaduct fixture size: " + name)
        (resource / name).write_bytes(contents)
    meta = resource / "meta.xml"
    content = meta.read_text(encoding="utf-8")
    if content.count("</meta>") != 1:
        raise ValueError("invalid GSA resource metadata")
    entries = "".join(f'<script src="{name}" type="server"/>\n'
                      for name in ("qa-viaduct-fixture.lua", "qa-viaduct-probe.lua"))
    meta.write_text(content.replace("</meta>", entries + "</meta>"), encoding="utf-8")
    (data / "acl.xml").write_text(ACL.replace(
        '<object name="resource.clock_probe"/>',
        '<object name="resource.clock_probe"/><object name="resource.gsa"/>'), encoding="utf-8")
    (data / "resources/clock_probe/probe.lua").write_text(PROBE.replace(
        "shutdown('Disposable GSA native clock smoke complete')",
        "-- Wait for the separate Office replay to finish."), encoding="utf-8")


PHOTO_PHASE_MARKERS = {
    "stage": "NATIVE_BUS_PHOTO_STORE_STAGED_HIDDEN",
    "commit": "NATIVE_BUS_PHOTO_STORE_ONE_COMMIT",
    "restore": "NATIVE_BUS_PHOTO_STORE_RESTART_EXACT",
}
PHOTO_DB = Path("databases/global/gsa-hist05-photo-batches-v1.sqlite")
PHOTO_DB_LIMIT = 1024 * 1024


def prepare_photo_phase(scratch, revision, phase):
    """Use only committed probe code in a fresh disposable GSA resource."""
    marker = PHOTO_PHASE_MARKERS[phase]
    data = scratch / "deathmatch"
    resource = data / "resources/gsa"
    blob = subprocess.check_output(["/usr/bin/git", "-C", ROOT, "show",
                                    revision + ":tests/bus_photo_store_native.lua"])
    if not blob or len(blob) > 64 * 1024:
        raise ValueError("unexpected native photo probe size")
    script = blob.decode("utf-8")
    success = "print('" + marker + "')"
    phase_anchor = "local phase='__PHASE__'"
    if script.count(phase_anchor) != 1 or script.count(success) != 1:
        raise ValueError("native photo probe phase or success anchor changed")
    script = script.replace(phase_anchor, "local phase='" + phase + "'").replace(
        success, "outputServerLog('" + marker + "')\n"
        "setTimer(function() shutdown('Disposable photo QA phase complete') end, 250, 1)")
    # Run after resource registration and the independent clock probe. No
    # player, command invocation or live career participates.
    wrapped = "addEventHandler('onResourceStart', resourceRoot, function()\n" \
              "setTimer(function()\n" + script + "\nend, 1000, 1)\nend)\n"
    (resource / "qa-photo-native.lua").write_text(wrapped, encoding="utf-8")
    meta = resource / "meta.xml"
    content = meta.read_text(encoding="utf-8")
    if content.count("</meta>") != 1:
        raise ValueError("invalid GSA resource metadata")
    meta.write_text(content.replace("</meta>", '<script src="qa-photo-native.lua" type="server"/>\n</meta>'),
                    encoding="utf-8")
    # Give this disposable resource only shutdown permission. The clock
    # resource retains its original time-setting ACL.
    acl = ACL.replace(' <acl name="Default"/>',
        '<group name="PhotoQA"><acl name="PhotoQA"/><object name="resource.gsa"/></group>\n'
        ' <acl name="PhotoQA"><right name="function.shutdown" access="true"/></acl>\n <acl name="Default"/>', 1)
    (data / "acl.xml").write_text(acl, encoding="utf-8")
    (data / "resources/clock_probe/probe.lua").write_text(PROBE.replace(
        "shutdown('Disposable GSA native clock smoke complete')",
        "-- Wait for the photo QA phase to finish."), encoding="utf-8")


def checked_photo_blob(scratch, phase):
    """Read only a clean, bounded SQLite QA database; never carry accounts."""
    data = scratch / "deathmatch"
    folder = data
    if not stat.S_ISDIR(folder.lstat().st_mode):
        raise ValueError("photo data root is not an ordinary isolated directory")
    for part in PHOTO_DB.parts[:-1]:
        folder = folder / part
        if not stat.S_ISDIR(folder.lstat().st_mode):
            raise ValueError("photo database path is not an ordinary isolated directory")
    path = folder / PHOTO_DB.name
    for suffix in ("-wal", "-shm", "-journal"):
        if os.path.lexists(str(path) + suffix):
            raise ValueError("photo database retained an incomplete journal")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(source.fileno())
        if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= PHOTO_DB_LIMIT:
            raise ValueError("invalid isolated photo database size or type")
        blob = source.read(PHOTO_DB_LIMIT + 1)
    if len(blob) != info.st_size or not blob.startswith(b"SQLite format 3\x00"):
        raise ValueError("invalid isolated photo database")
    # Deserialize a bounded copy, not an untrusted file path or sidecar.
    try:
        with closing(sqlite3.connect(":memory:")) as db:
            db.deserialize(blob)
            db.execute("PRAGMA trusted_schema=OFF")
            db.execute("PRAGMA query_only=ON")
            if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise ValueError("photo QA SQLite integrity check failed")
            tables = set(db.execute("SELECT name,type FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'"))
            if tables != {("photo_payloads", "table"), ("photo_manifest", "table")}:
                raise ValueError("unexpected photo QA database schema")
            payload = json.dumps({"photos": [{"sample_id": "q1", "sensor_id": "cam_front",
                "timestamp_s": 1.25, "quality_pass": False, "thumbnail_rgb_base64": "AAE="}]},
                sort_keys=True, separators=(",", ":"))
            sha = hashlib.sha256(payload.encode("utf-8")).hexdigest()
            rows = db.execute("SELECT career,batch,contract,payload,digest,octets,staged_at FROM photo_payloads").fetchall()
            expected = [("qa_photo_a", "photo-batch-qa", "HIST-05", payload, sha, len(payload), 10.0)]
            manifest = db.execute("SELECT career,batch,contract,digest,saved_at FROM photo_manifest").fetchall()
            expected_manifest = [] if phase == "stage" else [("qa_photo_a", "photo-batch-qa", "HIST-05", sha, 23.0)]
            if rows != expected or manifest != expected_manifest:
                raise ValueError("photo QA database payload or manifest differs from expected phase")
    except sqlite3.Error as err:
        raise ValueError("invalid isolated photo SQLite database") from err
    return blob


def carry_photo_blob(scratch, blob):
    """Populate exactly one file in a newly prepared private data directory."""
    path = scratch / "deathmatch" / PHOTO_DB
    path.parent.mkdir(parents=True, exist_ok=False)
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600), "wb") as out:
        out.write(blob)


def smoke_photo_store(archive, expected, scratch):
    previous = None
    pinned_revision = None
    for phase in PHOTO_PHASE_MARKERS:
        isolated = scratch / phase
        isolated.mkdir(mode=0o700)
        revision = prepare(archive, expected, isolated)
        if pinned_revision is not None and revision != pinned_revision:
            raise ValueError("GSA commit changed between native photo QA phases")
        pinned_revision = revision
        if previous is not None:
            carry_photo_blob(isolated, previous)
        prepare_photo_phase(isolated, revision, phase)
        smoke(isolated, photo_phase=phase)
        previous = checked_photo_blob(isolated, phase)
    print("GSA_MTA_NATIVE_PHOTO_STORE_THREE_PROCESSES_PASS", flush=True)


def smoke(scratch, *, viaduct=False, harbor=False, park=False, photo_phase=None):
    extra = HARBOR_RESOURCES if harbor else (PARK_RESOURCES if park else ())
    budget = 70 if viaduct or photo_phase else 25
    guard = GUARD.replace("'25s'", f"'{budget}s'")
    if extra:
        # Independently verify additional resources are mounted read-only.
        checks = "\n".join(
            f"need('ro' in mounts.get('/server/mods/deathmatch/resources/{name}', []), "
            f"'{name} read-only mount')" for name in extra)
        guard = guard.replace("data = pathlib.Path", checks + "\ndata = pathlib.Path", 1)
    host_net, host_pid = [os.readlink("/proc/self/ns/" + ns) for ns in ("net", "pid")]
    engine, data = scratch / "engine", scratch / "deathmatch"
    cmd = [
        "/usr/bin/unshare", "--user", "--map-root-user", "--net",
        "/usr/bin/bwrap", "--unshare-pid", "--die-with-parent", "--new-session", "--clearenv",
        "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin",
        "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib64", "/lib64",
        "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
        "--ro-bind", engine, "/server", "--bind", data, "/server/mods/deathmatch",
        "--ro-bind", data / "resources/gsa", "/server/mods/deathmatch/resources/gsa",
        *[part for name in extra
          for part in ("--ro-bind", data / "resources" / name, f"/server/mods/deathmatch/resources/{name}")],
        "--bind", scratch / "home", "/private-home",
        "--setenv", "HOME", "/private-home", "--setenv", "XDG_CONFIG_HOME", "/private-home/config",
        "--setenv", "XDG_DATA_HOME", "/private-home/data", "--setenv", "PATH", "/usr/bin:/usr/sbin",
        "--setenv", "LC_ALL", "C", "--setenv", "TERM", "dumb", "--chdir", "/server",
        "/usr/bin/python3", "-I", "-c", guard, host_net, host_pid,
    ]
    result = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, errors="replace", timeout=budget + 10)
    print(result.stdout, end="")
    required = ["GSA_CLOCK_GUARD PASS", f"Resources: {2 + len(extra)} loaded, 0 failed", "GSA mobile mapping training loaded.",
                "GSA_CLOCK_NATIVE registered; no players", "GSA_CLOCK_NATIVE PASS (no player command invoked)",
                "Server shutdown as requested by resource " + ("gsa" if viaduct or photo_phase else "clock_probe"),
                "Server stopped!"] + [
                    "GSA_CLOCK_NATIVE " + case for case in CASES]
    if harbor:
        required.append("GSA_HARBOR_NATIVE_SERVER PASS (no client or road contact)")
    if park:
        required.append("GSA_PARK_NATIVE_SERVER_REGISTRATION_PASS (no player or model mount)")
    if viaduct:
        required += ["gsaviaductpractice registered on native server", "gsatunnelreview registered on native server", "gsatunnelstop registered on native server", "gsatunnelwalk registered on native server", "NATIVE_REVIEW_PENDING_1980",
                     "NATIVE_REVIEW_PROTECTED_2000", "NATIVE_REVIEW_SAME_CLOUD_CORRECTED"]
    if photo_phase:
        required.append(PHOTO_PHASE_MARKERS[photo_phase])
    debug = data / "logs/scripts.log"
    if (result.returncode or not all(s in result.stdout for s in required)
            or not re.search(r"HTTP port\s*:\s*0\b", result.stdout)
            or re.search(r"\bERROR:", result.stdout)
            or (debug.is_file() and debug.stat().st_size)):
        raise ValueError(f"native smoke did not pass (server exit {result.returncode})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="existing locally trusted MTA Linux x86-64 server .tar.gz")
    parser.add_argument("--sha256", required=True, help="expected local archive pin, not a publisher signature")
    parser.add_argument("--scratch", required=True, type=Path, help="existing writable parent for private disposable data")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--harbor-preview", action="store_true",
                      help="also verify the committed Harbor asset kit, preview command and ground API")
    mode.add_argument("--park-art-registration", action="store_true",
                      help="load the optional art resource without any player or model mount")
    mode.add_argument("--viaduct-spec", type=Path,
                        help="run the separate native viaduct replay using this pinned gsa-spec checkout")
    mode.add_argument("--bus-photo-store", action="store_true",
                      help="run three isolated native HIST-05 photo-store processes")
    args = parser.parse_args()
    if not re.fullmatch("[0-9a-f]{64}", args.sha256):
        parser.error("expected SHA-256 must be 64 lowercase hexadecimal characters")
    os.umask(0o077)
    try:
        with tempfile.TemporaryDirectory(prefix="gsa-native-clock-", dir=args.scratch.resolve(strict=True)) as path:
            scratch = Path(path)
            if args.bus_photo_store:
                smoke_photo_store(args.archive, args.sha256, scratch)
                return
            revision = prepare(args.archive, args.sha256, scratch, harbor=args.harbor_preview, park=args.park_art_registration)
            if args.viaduct_spec:
                prepare_viaduct(scratch, args.viaduct_spec, revision)
            smoke(scratch, viaduct=args.viaduct_spec is not None, harbor=args.harbor_preview, park=args.park_art_registration)
    except subprocess.TimeoutExpired as err:
        if err.stdout:
            print(err.stdout.decode("utf-8", "replace"), end="")
        parser.exit(1, "Native smoke timed out.\n")
    except (OSError, ValueError, tarfile.TarError, subprocess.SubprocessError) as err:
        parser.exit(1, f"Native smoke failed: {err}\n")


if __name__ == "__main__":
    main()

