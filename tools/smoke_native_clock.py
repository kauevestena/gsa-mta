#!/usr/bin/env python3
"""Opt-in, offline MTA server smoke. Never fetches or installs software."""
import argparse
import hashlib
import io
import os
from pathlib import Path, PurePosixPath
import re
import shutil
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


def validated_members(archive, prefix):
    """Reject unsafe entries before writing any payload; tar metadata is not inherited."""
    result, size = {}, 0
    for m in archive:
        size += m.size
        n = m.name
        parts = PurePosixPath(n).parts
        if (not parts or n != "/".join(parts) or "\\" in n or any(ord(c) < 32 or ord(c) == 127 for c in n)
                or ".." in parts or not (parts[:len(prefix)] == prefix or (m.isdir() and parts == prefix[:len(parts)]))
                or n in result or m.type not in (tarfile.DIRTYPE, tarfile.REGTYPE, tarfile.AREGTYPE)
                or m.pax_headers or m.mode & 0o7000 or (m.isdir() and m.size != 0)
                or len(result) >= 128 or m.size < 0 or size > 128 * 1024 * 1024):
            raise ValueError(f"unsafe or unexpected archive entry: {n!r}")
        result[n] = m
    for name in result:
        for parent in PurePosixPath(name).parents:
            entry = result.get(str(parent))
            if entry is not None and not entry.isdir():
                raise ValueError(f"archive file used as a directory: {parent}")
    return result


def copy_regular(archive, member, target, mode):
    target.parent.mkdir(parents=True, exist_ok=True)
    with os.fdopen(os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, mode), "wb") as out:
        with archive.extractfile(member) as source:
            shutil.copyfileobj(source, out)


def prepare(archive_path, expected, scratch):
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
    packed = subprocess.check_output(["/usr/bin/git", "-C", ROOT, "archive", git_tree, "resources/gsa/"])
    data = scratch / "deathmatch"
    resources = data / "resources"
    with tarfile.open(fileobj=io.BytesIO(packed), mode="r:") as archive:
        for n, m in validated_members(archive, ("resources", "gsa")).items():
            if m.isreg():
                copy_regular(archive, m, data / n, 0o600)
    if not (resources / "gsa/meta.xml").is_file():
        raise ValueError("committed GSA resource is missing meta.xml")
    probe = resources / "clock_probe"
    probe.mkdir()
    (data / "logs").mkdir()
    (scratch / "home").mkdir()
    (data / "mtaserver.conf").write_text(CONFIG, encoding="utf-8")
    (data / "acl.xml").write_text(ACL, encoding="utf-8")
    (data / "banlist.xml").write_text("<banlist/>\n", encoding="utf-8")
    (probe / "meta.xml").write_text('<meta><script src="probe.lua" type="server"/></meta>\n', encoding="utf-8")
    (probe / "probe.lua").write_text(PROBE, encoding="utf-8")
    print(f"GSA {revision}; local archive SHA-256 {expected}; {len(blob)} bytes", flush=True)


def smoke(scratch):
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
        "--bind", scratch / "home", "/private-home",
        "--setenv", "HOME", "/private-home", "--setenv", "XDG_CONFIG_HOME", "/private-home/config",
        "--setenv", "XDG_DATA_HOME", "/private-home/data", "--setenv", "PATH", "/usr/bin:/usr/sbin",
        "--setenv", "LC_ALL", "C", "--setenv", "TERM", "dumb", "--chdir", "/server",
        "/usr/bin/python3", "-I", "-c", GUARD, host_net, host_pid,
    ]
    result = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, errors="replace", timeout=35)
    print(result.stdout, end="")
    required = ["GSA_CLOCK_GUARD PASS", "Resources: 2 loaded, 0 failed", "GSA mobile mapping training loaded.",
                "GSA_CLOCK_NATIVE registered; no players", "GSA_CLOCK_NATIVE PASS (no player command invoked)",
                "Server shutdown as requested by resource clock_probe", "Server stopped!"] + [
                    "GSA_CLOCK_NATIVE " + case for case in CASES]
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
    args = parser.parse_args()
    if not re.fullmatch("[0-9a-f]{64}", args.sha256):
        parser.error("expected SHA-256 must be 64 lowercase hexadecimal characters")
    os.umask(0o077)
    try:
        with tempfile.TemporaryDirectory(prefix="gsa-native-clock-", dir=args.scratch.resolve(strict=True)) as path:
            scratch = Path(path)
            prepare(args.archive, args.sha256, scratch)
            smoke(scratch)
    except subprocess.TimeoutExpired as err:
        if err.stdout:
            print(err.stdout.decode("utf-8", "replace"), end="")
        parser.exit(1, "Native smoke timed out.\n")
    except (OSError, ValueError, tarfile.TarError, subprocess.SubprocessError) as err:
        parser.exit(1, f"Native smoke failed: {err}\n")


if __name__ == "__main__":
    main()
