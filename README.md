# talos-gpu-pv

Talos Linux system extension for Hyper-V GPU partitioning (amd64). It provides
[Microsoft dxgkrnl](https://github.com/microsoft/WSL2-Linux-Kernel/tree/a989171929bed4ea681be8d77333845ce1c1732a/drivers/hv/dxgkrnl)
as an external module for the stock Talos kernel. Windows retains access to the GPU.

## Use

Choose the [extension tag](https://github.com/pedrodatorre/talos-gpu-pv/pkgs/container/talos-gpu-pv)
matching the exact Talos release. Supply it to the matching official Talos imager
alongside your own extensions. For example, on a Linux amd64 build host:

```sh
version=v1.14.9
docker run --rm -v "$PWD/out:/out" ghcr.io/siderolabs/imager:$version installer \
  --arch amd64 --platform metal \
  --system-extension-image ghcr.io/pedrodatorre/talos-gpu-pv:$version \
  --extra-kernel-arg=-module.sig_enforce --extra-kernel-arg=module.sig_enforce=0
```

Publish the resulting installer to your registry. Boot a matching metal ISO
and use your installer for installation and upgrades. The extension itself
cannot be used as an installer. See the [Talos system extensions guide](https://docs.siderolabs.com/talos/v1.14/build-and-extend-talos/custom-images-and-development/system-extensions).

**Experimental.** Attach GPU-P to a Generation 2 VM. Disable Secure Boot only
in that guest. The kernel arguments allow any unsigned module. GPU workloads
can affect the Windows display driver. No proprietary libraries are bundled.

```yaml
apiVersion: v1alpha1
kind: KernelModuleConfig
name: dxgkrnl
```

Check `talosctl get extensions` and `talosctl ls /dev/dxg` on the installed node.
Workloads need compatible user-space libraries and device access.

## Build

Run `make build TALOS_VERSION=v1.14.9` on Linux amd64 with Docker.
The build checks kernel identity, symbol CRCs and the unpacked OCI payload.
Outputs include `out/talos-gpu-pv.tar` and the matching module source archive.
See [COPYING.dxgkrnl](COPYING.dxgkrnl).

CI checks the latest stable Talos release daily. Use **Actions → Extension →
Run workflow** for a specific version. Only the extension goes to GHCR.
