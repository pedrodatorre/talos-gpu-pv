#!/bin/bash
set -euo pipefail
out=$PWD/.cache
mkdir -p "$out"
cd "${WORK:-$HOME/talos-gpu-pv-build}"
test -f ollama.zst || curl -fsSL --retry 2 https://github.com/ollama/ollama/releases/download/v0.40.25/ollama-linux-amd64.tar.zst -o ollama.zst
echo "48dae470e2cf4a5d42d36dcf8a9364facef4bd277bf2a7a5e7518a9991d4ef99  ollama.zst" | sha256sum -c
mkdir -p oll
tar --zstd -xf ollama.zst -C oll --exclude='lib/ollama/cuda*' --exclude='lib/ollama/mlx*'
tar czf "$out/ollama.tgz" -C oll bin lib
