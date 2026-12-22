#!/bin/bash
set -euo pipefail
cd /lab
mkdir -p rootfs/{dev,sys,proc,tmp,root,models,run,var} models
cp -a /usr /bin /lib /lib64 /etc rootfs/
cp infer.sh rootfs/test.sh
crun --cgroup-manager=disabled run gpupv
