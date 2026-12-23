#!/bin/bash
set -euo pipefail
# Run inside the disposable Ubuntu container started by make.
export DEBIAN_FRONTEND=noninteractive
# Ubuntu's minimal image excludes the man pages used by update-alternatives.
echo 'path-include=/usr/share/man/*' > /etc/dpkg/dpkg.cfg.d/zz-manpages
apt-get update -qq
apt-get install -y --no-install-recommends ca-certificates curl git patch file \
  clang-22 llvm-22 lld-22 build-essential libelf-dev libssl-dev flex bison bc \
  zstd xz-utils skopeo umoci kmod python3-pyelftools cpio dwarves binutils

export PATH=/usr/lib/llvm-22/bin:$PATH
repo=$PWD
work=/work
mkdir -p "$work" "$repo/out"
cd "$work"
# Match the package pin in the Talos v1.14.9 Makefile.
pkg=v1.14.0-74-g0d77e64
k=$work/linux-6.18.70
if [[ ! -f stock/manifest.json ]]; then
 skopeo copy docker://ghcr.io/siderolabs/kernel:$pkg dir:stock
fi
blob=stock/634cd131c0397fd68d938518ae16c88f1e6b660fb0b5d3ba47f0841e2ef05b19
echo "${blob#*/}  $blob" | sha256sum -c
tar xf "$blob" boot usr/lib/modules
test -f linux.tar.xz || curl -fLsS https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.70.tar.xz -o linux.tar.xz
echo "92226180b2aebb92a50e71842f84d94d032ac5bbca38adbb9fd975ddeba4c31c  linux.tar.xz" | sha256sum -c
test -d "$k" || tar xf linux.tar.xz
if [[ ! -d pkgs ]]; then
 curl -fsSL "https://codeload.github.com/siderolabs/pkgs/tar.gz/$pkg" -o pkg.tar.gz
 echo "94c4ed1297731ff495c4dbf7d6dcd45ad9c8324d30dd3e022347f457140e2918  pkg.tar.gz" | sha256sum -c
 mkdir pkgs
 tar xf pkg.tar.gz --strip-components=1 -C pkgs
fi
if [[ ! -f "$k/.patched" ]]; then
 for patchfile in pkgs/kernel/build/patches/*.patch; do patch -d "$k" -p1 < "$patchfile"; done
 touch "$k/.patched"
fi
cp pkgs/kernel/build/config-amd64 "$k/.config"
make -C "$k" LLVM=1 olddefconfig
make -C "$k" LLVM=1 -j8 modules_prepare
diff -u --label stock --label prepared pkgs/kernel/build/config-amd64 "$k/.config" > "$repo/out/config.diff" || true
"$k/scripts/extract-vmlinux" boot/vmlinuz > stock.elf
readelf -SW stock.elf | grep -E 'ksym|kcrc'
# Microsoft linux-msft-wsl-6.18.58.1. Only the external module is built.
driver=a989171929bed4ea681be8d77333845ce1c1732a
test -f microsoft.tar.gz || curl -fsSL --retry 3 "https://codeload.github.com/microsoft/WSL2-Linux-Kernel/tar.gz/$driver" -o microsoft.tar.gz
echo "eb3c8d6157de4ac843b35f79f6043cb82583325a635bd19428af3de5b0641ad7  microsoft.tar.gz" | sha256sum -c
prefix=WSL2-Linux-Kernel-$driver
tar xf microsoft.tar.gz --strip-components=1 "$prefix/drivers/hv/dxgkrnl" \
  "$prefix/include/uapi/misc/d3dkmthk.h" "$prefix/include/linux/hyperv.h" \
  "$prefix/LICENSES/preferred/GPL-2.0" "$prefix/LICENSES/exceptions/Linux-syscall-note"
mkdir -p src/include/uapi/misc
cp drivers/hv/dxgkrnl/* src/
cp include/uapi/misc/d3dkmthk.h src/include/uapi/misc/
# Supply the two VMBus IDs absent from stock Linux and build out of tree.
grep -A2 --no-group-separator '^#define HV_GPUP_DXGK_' include/linux/hyperv.h > src/gpu.h
sed 's/$(CONFIG_DXGKRNL)/m/' src/Makefile > src/Kbuild
echo 'ccflags-y += -I$(src)/include -include $(src)/gpu.h' >> src/Kbuild
echo "$driver" > REVISION
tar --owner=0 --group=0 --numeric-owner -czf "$repo/out/source.tar.gz" REVISION LICENSES src
python3 "$repo/build/symbols.py" > "$k/Module.symvers"
make -C "$k" LLVM=1 KCFLAGS="-ffile-prefix-map=$work=/build" M="$work/src" -j8 modules
modinfo src/dxgkrnl.ko

# Package the driver and generate the ISO.
ko=src/dxgkrnl.ko
ref=usr/lib/modules/6.18.70-talos/kernel/drivers/net/hyperv/hv_netvsc.ko
test "$(modinfo -F vermagic "$ko")" = "$(modinfo -F vermagic "$ref")"
for f in "$ref" "$ko"; do
 modprobe --show-modversions "$f" > "$repo/out/$(basename "$f").crc"
 awk 'NR==FNR {crc[$2]=$1;next} $2 in crc {n++; if(crc[$2]!=$1)exit 1} !($2 in crc){print "missing",$2;exit 1} END{print n,"checked";if(n<10)exit 1}' linux-6.18.70/Module.symvers "$repo/out/$(basename "$f").crc"
done
llvm-strip-22 --strip-debug -o "$repo/out/dxgkrnl.ko" "$ko"
ko="$repo/out/dxgkrnl.ko"
stage=$(mktemp -d)
install -m 0644 -D "$ko" "$stage/rootfs/usr/lib/modules/6.18.70-talos/extras/dxgkrnl.ko"
cp "$repo/manifest.yaml" "$stage/"
tar -C "$stage" --owner=0 --group=0 -cf "$stage.tar" manifest.yaml rootfs
umoci init --layout "$stage.oci"
umoci new --image "$stage.oci:lab"
umoci raw add-layer --image "$stage.oci:lab" "$stage.tar"
umoci config --image "$stage.oci:lab" --config.label org.opencontainers.image.source=https://github.com/pedrodatorre/talos-gpu-pv
skopeo copy docker://ghcr.io/siderolabs/installer-base:v1.14.9 oci:base:stable
# Talos selects local OCI layouts by descriptor platform, including installer-base.
python3 - "$stage.oci/index.json" base/index.json <<'PY'
import json
import sys
from pathlib import Path
for path in map(Path, sys.argv[1:]):
    index = json.loads(path.read_text())
    entry, = index["manifests"]
    entry["platform"] = {"os": "linux", "architecture": "amd64"}
    path.write_text(json.dumps(index))
PY
tar --owner=0 --group=0 --numeric-owner -cf "$repo/out/talos-gpu-pv.tar" -C "$stage.oci" oci-layout index.json blobs
if [[ ! -d tool/rootfs ]]; then
 skopeo copy docker://ghcr.io/siderolabs/imager:v1.14.9 oci:imager:stable
 umoci unpack --rootless --image imager:stable tool
fi
root=tool/rootfs
cmp boot/vmlinuz "$root/usr/install/amd64/vmlinuz"
mkdir -p "$root/out" "$root/tmp" "$root/extension"
tar xf "$repo/out/talos-gpu-pv.tar" -C "$root/extension"
cp -R base "$root/installer-base"
: > "$root/dev/null"
chroot "$root" /usr/bin/imager - < "$repo/build/iso.yaml"
# Share the ISO's inputs and kernel arguments with the persistent installer.
sed '/^output:/,$d' "$repo/build/iso.yaml" > installer.yaml
cat >> installer.yaml <<'YAML'
  baseInstaller:
    imageRef: talos-gpu-pv-installer:v1.14.9-alpha.2
    ociPath: /installer-base
output:
  kind: installer
  outFormat: raw
YAML
chroot "$root" /usr/bin/imager - < installer.yaml
cp "$root/out/"{metal-amd64.iso,installer-amd64.tar} "$repo/out/"

cd "$repo/out"
sha256sum dxgkrnl.ko talos-gpu-pv.tar metal-amd64.iso installer-amd64.tar source.tar.gz > SHA256SUMS

# Verify the archive and the ISO boot payload.
cd "$repo"
python3 build/audit.py
skopeo copy docker-archive:out/installer-amd64.tar oci:"$work/installer":test
umoci unpack --rootless --image "$work/installer:test" "$work/installed"
uki="$work/installed/rootfs/usr/install/amd64/vmlinuz.efi"
chmod u+r "$uki"
cd "$work/tool/rootfs"
cmp out/metal-amd64.iso "$repo/out/metal-amd64.iso"
check=$(mktemp -d tmp/verify.XXXXXXXX)
chroot . /usr/bin/xorriso -osirrox on -indev /out/metal-amd64.iso \
  -extract /boot/initramfs.xz "/$check/initramfs" -extract /boot/vmlinuz "/$check/kernel"
verify_boot() {
  cmp "$check/kernel" ../../boot/vmlinuz
  base=usr/install/amd64/initramfs.xz
  bytes=$(stat -c%s "$base")
  cmp -n "$bytes" "$base" "$check/initramfs"
  tail -c "+$((bytes+1))" "$check/initramfs" | zstd -dc > "$check/extensions.cpio"
  cpio -it < "$check/extensions.cpio" | sort > "$check/files"
  printf '%s\n' 0.sqsh extensions.yaml modules.dep.sqsh | diff - "$check/files"
  cpio -i --to-stdout 0.sqsh < "$check/extensions.cpio" > "$check/ext.sqsh"
  chroot . /usr/bin/unsquashfs -cat "/$check/ext.sqsh" usr/lib/modules/6.18.70-talos/extras/dxgkrnl.ko | cmp - "$repo/out/dxgkrnl.ko"
}
verify_boot
objcopy --dump-section .linux="$check/kernel" --dump-section .initrd="$check/initramfs" \
  --dump-section .cmdline="$check/cmdline" "$uki" "$check/copy.efi"
test "$(strings "$check/cmdline" | tr ' ' '\n' | grep '^module.sig_enforce=')" = module.sig_enforce=0
verify_boot
echo "Verified stock kernel, original initramfs prefix and extension module in ISO and installer."
