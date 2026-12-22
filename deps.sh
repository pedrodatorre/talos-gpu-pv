#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends ca-certificates curl git patch file   clang-22 llvm-22 lld-22 build-essential libelf-dev libssl-dev flex bison bc   zstd xz-utils skopeo umoci kmod python3-pyelftools cpio dwarves util-linux   qemu-utils meson ninja-build python3-mako python3-yaml python3-packaging   python3-ply libdrm-dev libexpat1-dev libzstd-dev zlib1g-dev directx-headers-dev   libvulkan-dev vulkan-tools libwayland-dev pkg-config glslang-tools
