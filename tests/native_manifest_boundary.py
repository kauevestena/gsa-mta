"""Exact committed path/type/length, without widening the runtime tar allowlist."""
import io
from pathlib import Path
import subprocess
import sys
import tarfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from smoke_native_clock import resource_manifest, validated_members  # noqa: E402


def archive(entries):
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w") as out:
        for name, payload in entries:
            member = tarfile.TarInfo(name)
            if payload is None:
                member.type = tarfile.DIRTYPE
                out.addfile(member)
            else:
                member.size = len(payload)
                out.addfile(member, io.BytesIO(payload))
    data.seek(0)
    return tarfile.open(fileobj=data, mode="r:")


def validate(entries, manifest=None):
    with archive(entries) as content:
        return validated_members(content, ("resources", "gsa"), manifest)


def rejected(entries, manifest=None):
    try:
        validate(entries, manifest)
    except ValueError:
        return
    raise AssertionError("mismatched archive accepted")


entries = [("resources", None), ("resources/gsa", None)] + [
    (f"resources/gsa/test_{i}", b"test") for i in range(128)
]
test_manifest = {name: (data is None, 0 if data is None else len(data)) for name, data in entries}
rejected(entries)  # The original external archive entry cap is unchanged.
assert len(validate(entries, test_manifest)) == 130
rejected(entries[:-1], test_manifest)
rejected(entries[:-1] + [("resources/gsa/unlisted", b"test")], test_manifest)
rejected(entries[:-1] + [(entries[-1][0], b"longer")], test_manifest)
rejected(entries[:-1] + [(entries[-1][0], None)], test_manifest)

root = Path(__file__).resolve().parents[1]
tree = subprocess.check_output(["/usr/bin/git", "-C", root, "rev-parse", "HEAD^{tree}"], text=True).strip()
manifest = resource_manifest(tree, "resources/gsa")
payload = subprocess.check_output(["/usr/bin/git", "-C", root, "archive", tree, "resources/gsa/"])
with tarfile.open(fileobj=io.BytesIO(payload), mode="r:") as content:
    assert validated_members(content, ("resources", "gsa"), manifest).keys() == manifest.keys()
print("GSA_MTA_NATIVE_EXACT_RESOURCE_MANIFEST_PASS")
