#!/bin/bash
set -euo pipefail
# Run inside the disposable Ubuntu container started by make.
export DEBIAN_FRONTEND=noninteractive
# Ubuntu's minimal image excludes the man pages used by update-alternatives.
echo 'path-include=/usr/share/man/*' > /etc/dpkg/dpkg.cfg.d/zz-manpages
apt-get update -qq
apt-get install -y --no-install-recommends ca-certificates curl git patch file \
  clang-22 llvm-22 lld-22 build-essential libelf-dev libssl-dev flex bison bc \
  zstd xz-utils skopeo umoci kmod python3-pyelftools cpio dwarves binutils golang-go

export PATH=/usr/lib/llvm-22/bin:$PATH
repo=$PWD
work=/work
mkdir -p "$work" "$repo/out"
cd "$work"
talos=${TALOS_VERSION:?}
[[ $talos =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
curl -fsSL --retry 3 "https://raw.githubusercontent.com/siderolabs/talos/$talos/Makefile" -o Makefile.talos
pkg=$(awk '/^PKGS [?]= / {print $3}' Makefile.talos)
[[ $pkg =~ ^v[0-9a-z.-]+$ ]]
curl -fsSL --retry 3 "https://codeload.github.com/siderolabs/pkgs/tar.gz/$pkg" -o pkg.tar.gz
mkdir pkgs
tar xf pkg.tar.gz --strip-components=1 -C pkgs
linux=$(awk '/^  linux_version:/ {print $2}' pkgs/Pkgfile)
hash=$(awk '/^  linux_sha256:/ {print $2}' pkgs/Pkgfile)
[[ $linux =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $hash =~ ^[0-9a-f]{64}$ ]]
echo "Building $talos with $pkg and Linux $linux"
k=$work/linux-$linux
skopeo copy --retry-times 3 docker://ghcr.io/siderolabs/kernel:$pkg dir:stock
blob=$(python3 -c 'import json; print(max(json.load(open("stock/manifest.json"))["layers"],key=lambda l:l["size"])["digest"].split(":")[1])')
tar xf "stock/$blob" boot usr/lib/modules
curl -fLsS --retry 3 "https://cdn.kernel.org/pub/linux/kernel/v${linux%%.*}.x/linux-$linux.tar.xz" -o linux.tar.xz
echo "$hash  linux.tar.xz" | sha256sum -c
tar xf linux.tar.xz
for patchfile in pkgs/kernel/build/patches/*.patch; do patch -d "$k" -p1 < "$patchfile"; done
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
printf '%s\n' "$talos" "$pkg" "$linux" "$hash" "${GITHUB_SHA:-local}" > BUILD
cp -r "$repo"/{Makefile,build,service,manifest.yaml,COPYING.dxgkrnl} .
tar --owner=0 --group=0 --numeric-owner -czf "$repo/out/source.tar.gz" \
  BUILD REVISION LICENSES src include/linux/hyperv.h pkgs/kernel/build/{config-amd64,patches} \
  Makefile build service manifest.yaml COPYING.dxgkrnl
python3 "$repo/build/symbols.py" > "$k/Module.symvers"
make -C "$k" LLVM=1 KCFLAGS="-ffile-prefix-map=$work=/build" M="$work/src" -j8 modules
modinfo src/dxgkrnl.ko

# Package the driver and verify the extension.
ko=src/dxgkrnl.ko
ref=usr/lib/modules/${linux}-talos/kernel/drivers/net/hyperv/hv_netvsc.ko
test "$(modinfo -F vermagic "$ko")" = "$(modinfo -F vermagic "$ref")"
for f in "$ref" "$ko"; do
 modprobe --show-modversions "$f" > "$repo/out/$(basename "$f").crc"
 awk 'NR==FNR {crc[$2]=$1;next} $2 in crc {n++; if(crc[$2]!=$1)exit 1} !($2 in crc){print "missing",$2;exit 1} END{print n,"checked";if(n<10)exit 1}' "$k/Module.symvers" "$repo/out/$(basename "$f").crc"
done
llvm-strip-22 --strip-debug -o "$repo/out/dxgkrnl.ko" "$ko"
ko="$repo/out/dxgkrnl.ko"
stage=$(mktemp -d)
install -m 0644 -D "$ko" "$stage/rootfs/usr/lib/modules/${linux}-talos/extras/dxgkrnl.ko"

export GO111MODULE=off CGO_ENABLED=0
(
  cd "$repo/service"
  go test .
  go build -trimpath -buildvcs=false -ldflags="-s -w" -o "$work/installer" .
)
install -D "$work/installer" "$stage/rootfs/usr/local/lib/containers/gpu-pv/installer"
install -Dm644 "$repo/service/gpu-pv.yaml" "$stage/rootfs/usr/local/etc/containers/gpu-pv.yaml"
for lib in libdxcore.so libd3d12.so libd3d12core.so; do
  ln -s "/var/lib/gpu-pv/current/$lib" "$stage/rootfs/usr/lib/$lib"
done

sed "s/@TALOS@/$talos/g" "$repo/manifest.yaml" > "$stage/manifest.yaml"
tar -C "$stage" --owner=0 --group=0 -cf "$stage.tar" manifest.yaml rootfs
umoci init --layout "$stage.oci"
umoci new --image "$stage.oci:lab"
umoci raw add-layer --image "$stage.oci:lab" "$stage.tar"
umoci config --image "$stage.oci:lab" \
  --config.label org.opencontainers.image.revision="${GITHUB_SHA:-local}" \
  --config.label org.opencontainers.image.licenses=GPL-2.0-only \
  --config.label org.opencontainers.image.source=https://github.com/pedrodatorre/talos-gpu-pv
skopeo copy --preserve-digests "oci:$stage.oci:lab" "oci-archive:$repo/out/talos-gpu-pv.tar:extension"
skopeo copy "oci-archive:$repo/out/talos-gpu-pv.tar" oci:check:extension
umoci unpack --rootless --image check:extension verified
diff -r --no-dereference "$stage" verified/rootfs
test "$(find verified/rootfs -type f | wc -l)" = 4
