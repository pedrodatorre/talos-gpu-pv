#!/bin/bash
set -euo pipefail
repo=$PWD
cd "${WORK:?Set WORK to the absolute Linux build directory}"
root=$PWD/tool/rootfs
mount --make-rprivate /
for d in dev sys proc; do mount --rbind "/$d" "$root/$d"; done
ext="$root/$(cat extension-path)/index.json"
sed -e "s|/extension|/$(basename "$(dirname "$ext")")|" -e '/^output:/,$d' "$repo/iso.yaml" > disk.yaml
cat >>disk.yaml <<EOF
output:
  kind: image
  imageOptions:
    diskSize: 5368709120
    diskFormat: raw
    bootloader: dual-boot
  outFormat: raw
EOF
chroot "$root" /usr/bin/imager - <disk.yaml
file=$(find "$root/out" -name '*.raw' -printf '%f')
test -n "$file"
qemu-img convert -f raw -O vhdx "$root/out/$file" "$root/out/lab.vhdx"
cp --no-clobber "$root/out/lab.vhdx" "$repo/out/lab.vhdx"
