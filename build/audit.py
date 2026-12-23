"""Validate the public extension payload and its corresponding source."""
import hashlib
import io
import json
from pathlib import Path
import re
import tarfile

out = Path("out")
module = (out / "dxgkrnl.ko").read_bytes()
assert module.startswith(b"\x7fELF") and b"6.18.70-talos" in module
assert not re.search(rb"/home/|/mnt/[a-z]/|[A-Za-z]:\\Users\\|\.debug_info", module)
with tarfile.open(out / "talos-gpu-pv.tar") as archive:
    def read(name):
        return archive.extractfile(name).read()

    def blob(descriptor):
        algo, digest = descriptor["digest"].split(":")
        data = read("blobs/" + algo + "/" + digest)
        assert algo == "sha256" and hashlib.sha256(data).hexdigest() == digest
        return data

    entry, = json.loads(read("index.json"))["manifests"]
    assert entry["platform"] == {"os": "linux", "architecture": "amd64"}
    manifest = json.loads(blob(entry))
    config = json.loads(blob(manifest["config"]))
    assert (config["os"], config["architecture"]) == ("linux", "amd64")
    layer, = manifest["layers"]
    with tarfile.open(fileobj=io.BytesIO(blob(layer))) as fs:
        contents = {f.name: fs.extractfile(f).read() for f in fs if f.isfile()}
        assert all(f.isdir() or f.isfile() for f in fs)
        assert contents == {
            "manifest.yaml": Path("manifest.yaml").read_bytes(),
            "rootfs/usr/lib/modules/6.18.70-talos/extras/dxgkrnl.ko": module,
        }
with tarfile.open(out / "source.tar.gz") as source:
    for f in source:
        assert f.uid == f.gid == 0 and ".." not in f.name
        assert not f.uname and not f.gname
        if f.isdir():
            assert f.name.split("/")[0] in {"src", "LICENSES"}
            continue
        assert f.isfile()
        assert f.name in {"REVISION", "LICENSES/preferred/GPL-2.0",
                          "LICENSES/exceptions/Linux-syscall-note"} or (
            f.name.startswith("src/") and f.name.endswith((".h", ".c", "Makefile", "Kbuild", "Kconfig")))
    assert b'MODULE_VERSION("2.0.3")' in source.extractfile("src/dxgmodule.c").read()
    assert b"version=2.0.3\0" in module
print("Verified OCI digests, exact payload, source paths and ownership.")
