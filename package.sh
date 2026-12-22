#!/bin/bash
set -euo pipefail
repo=$PWD
cd "${WORK:-$HOME/talos-gpu-pv-build}"
ko=asb/src/dxgkrnl.ko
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
python3 "$repo/platform_index.py" "$stage.oci/index.json"
skopeo copy "oci:$stage.oci:lab" "oci-archive:$repo/out/talos-gpu-pv.tar:lab"
if [[ ! -d tool/rootfs ]]; then
 skopeo copy docker://ghcr.io/siderolabs/imager:v1.14.9 oci:imager:stable
 umoci unpack --rootless --image imager:stable tool
fi
root=tool/rootfs
cmp boot/vmlinuz "$root/usr/install/amd64/vmlinuz"
cp -R "$stage.oci" "$root/$(basename "$stage")"
basename "$stage" > extension-path
mkdir -p "$root/out" "$root/tmp"
touch "$root/dev/null"
sed "s|/extension|/$(basename "$stage")|" "$repo/iso.yaml" | unshare -Urm bash -ec 'mount --bind /dev/null "$1/dev/null"; exec chroot "$1" /usr/bin/imager -' sh "$root"
cp "$root"/out/*.iso "$repo/out/"




tar --owner=0 --group=0 --numeric-owner -czf "$repo/out/source.tar.gz" -C asb COPYING Makefile source-version.json $(git -C asb ls-files src)
cd "$repo/out"
sha256sum dxgkrnl.ko talos-gpu-pv.tar metal-amd64.iso source.tar.gz > SHA256SUMS
