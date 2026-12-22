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
        assert f.isfile() and f.uid == f.gid == 0
        assert not f.uname and not f.gname
        assert f.name in {"COPYING", "Makefile", "source-version.json"} or (
            f.name.startswith("src/") and ".." not in f.name
            and f.name.endswith((".h", ".c", "COPYING", "Kbuild", "Kconfig", "dkms.conf")))
    assert b"VM_NORESERVE" in source.extractfile("src/dxgvmbus.c").read()
print("Verified OCI digests, exact payload, source paths and ownership.")
