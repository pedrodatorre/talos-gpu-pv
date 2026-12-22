#!/bin/bash
set -euo pipefail
out=$PWD/.cache
cd "${WORK:-$HOME/talos-gpu-pv-build}"
mkdir -p private/usr/lib/wsl/lib
cp /usr/lib/wsl/lib/lib{dxcore,d3d12,d3d12core}.so dzn/src/microsoft/vulkan/libvulkan_dzn.so private/usr/lib/wsl/lib/

cat >private/usr/lib/wsl/lib/dzn.json <<EOF
{"file_format_version":"1.0.0","ICD":{"library_path":"/usr/lib/wsl/lib/libvulkan_dzn.so","api_version":"1.3.0"}}
EOF
tar czf "$out/private.tgz" -C private usr -C / /usr/lib/wsl/drivers/*/*/amdxc64.so
