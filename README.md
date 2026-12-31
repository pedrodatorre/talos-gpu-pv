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
can affect the Windows display driver.

Add this document to your Talos machine configuration:

```yaml
apiVersion: v1alpha1
kind: KernelModuleConfig
name: dxgkrnl
```

## Runtime libraries (alpha.4)

After installation, once `/var/lib` is available, the [extension service](service/main.go) downloads DXCore and
D3D12 from Microsoft's Azure NuGet feed over HTTPS. It waits in maintenance mode. Check the package terms
before use. The OCI contains no Microsoft user-space libraries. Allow DNS and
HTTPS to the feed and its storage redirects. A failed download is retried.
The service verifies each SHA-256 before switching the active directory and
rechecks the persistent cache on subsequent boots, including offline boots.

```sh
talosctl get extensions
talosctl ls /dev/dxg
talosctl logs ext-gpu-pv
talosctl ls /var/lib/gpu-pv/current/
```

The three links under /usr/lib resolve only after installation. Wait for the
files before starting GPU workloads. Mount /var/lib/gpu-pv read-only into the
container and add /var/lib/gpu-pv/current to LD_LIBRARY_PATH. Provide /dev/dxg
and the appropriate vendor runtime separately.

## Build

Run `make build TALOS_VERSION=v1.14.9` on Linux amd64 with Docker.
The build checks kernel identity, symbol CRCs and the unpacked OCI payload.
Outputs include `out/talos-gpu-pv.tar` and the matching module source archive.
Find [published source](https://github.com/pedrodatorre/talos-gpu-pv/releases/tag/v0.1.0-alpha.4)
by Talos tag and OCI label `org.opencontainers.image.revision`. Verify with
`sha256sum -c dxgkrnl-*.sha256` alongside the extracted dxgkrnl.ko and archive.
The archive includes the Microsoft sources, generated Kbuild and VMBus IDs,
kernel configuration, patches and build scripts. See [GPL v2](COPYING.dxgkrnl).

CI checks the latest stable Talos release daily. Use **Actions → Extension →
Run workflow** for a specific version. Only the extension goes to GHCR.
