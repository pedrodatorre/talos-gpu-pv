#!/bin/bash
set -euo pipefail
export PATH=/usr/lib/llvm-22/bin:$PATH
repo=$PWD
work=${WORK:-$HOME/talos-gpu-pv-build}
mkdir -p "$work" "$repo/out"
cd "$work"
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
test -d asb || git clone -q --depth 1 -b 2026-12-12 https://github.com/jamesstringer90/asb-dxgkrnl asb
test "$(git -C asb rev-parse HEAD)" = afca5ac974e173f70b0ccdac5504928aa78c8bbc
sed -i 's/mk_vma_flags(VMA_NORESERVE_BIT)/VM_NORESERVE/' asb/src/dxgvmbus.c
python3 "$repo/symbols.py" > "$k/Module.symvers"
make -C "$k" LLVM=1 KCFLAGS="-ffile-prefix-map=$work=/build" M="$work/asb/src" -j8 modules
modinfo asb/src/dxgkrnl.ko
