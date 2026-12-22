#!/bin/bash
# Compare the boot payload against the official imager and the audited module.
set -euo pipefail
repo=$PWD
cd "${WORK:-$HOME/talos-gpu-pv-build}/tool/rootfs"
cmp out/metal-amd64.iso "$repo/out/metal-amd64.iso"
check=$(mktemp -d tmp/verify.XXXXXXXX)
unshare -Urm bash -ec '
  mount --bind /dev/null dev/null
  chroot . /usr/bin/xorriso -osirrox on -indev /out/metal-amd64.iso     -extract /boot/initramfs.xz "/$1/initramfs" -extract /boot/vmlinuz "/$1/kernel"
' sh "$check"
cmp "$check/kernel" ../../boot/vmlinuz
base=usr/install/amd64/initramfs.xz
bytes=$(stat -c%s "$base")
cmp -n "$bytes" "$base" "$check/initramfs"
tail -c "+$((bytes+1))" "$check/initramfs" | zstd -dc > "$check/extensions.cpio"
cpio -it < "$check/extensions.cpio" | sort > "$check/files"
printf '%s\n' 0.sqsh extensions.yaml modules.dep.sqsh | diff - "$check/files"
cpio -i --to-stdout 0.sqsh < "$check/extensions.cpio" > "$check/ext.sqsh"
unshare -Ur chroot . /usr/bin/unsquashfs -cat "/$check/ext.sqsh" usr/lib/modules/6.18.70-talos/extras/dxgkrnl.ko | cmp - "$repo/out/dxgkrnl.ko"
echo "Verified stock kernel, original initramfs prefix and extension module in ISO."