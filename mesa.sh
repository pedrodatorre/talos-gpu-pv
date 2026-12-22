#!/bin/bash
set -euo pipefail
cd "${WORK:-$HOME/talos-gpu-pv-build}"
test -f mesa.tar.xz || curl -fsSL https://archive.mesa3d.org/mesa-26.2.4.tar.xz -o mesa.tar.xz
echo "bce5f7fbebb934373b86c999a064d52fb5065878dc57f287f95346648ec832e9  mesa.tar.xz" | sha256sum -c
test -d mesa-26.2.4 || tar xf mesa.tar.xz
meson setup dzn mesa-26.2.4 -Dbuildtype=release -Dplatforms= -Dgallium-drivers= -Dvulkan-drivers=microsoft-experimental -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dllvm=disabled -Dopengl=false
ninja -C dzn -j12 src/microsoft/vulkan/libvulkan_dzn.so
