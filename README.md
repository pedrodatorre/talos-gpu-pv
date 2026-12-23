# talos-gpu-pv

[![Build](https://github.com/pedrodatorre/talos-gpu-pv/actions/workflows/build.yaml/badge.svg)](https://github.com/pedrodatorre/talos-gpu-pv/actions/workflows/build.yaml)

Share a Windows GPU with a Hyper-V VM running **Talos v1.14.9, amd64**. The extension adds [Microsoft dxgkrnl 2.0.3](https://github.com/microsoft/WSL2-Linux-Kernel/tree/a989171929bed4ea681be8d77333845ce1c1732a/drivers/hv/dxgkrnl) to the stock `6.18.70-talos` kernel. Hyper-V provides the virtual adapter. The guest driver exposes `/dev/dxg` to containers.

> **Lab use only.** Disable Secure Boot in the test VM. The unsigned module requires `module.sig_enforce=0`, which allows other unsigned modules too. The supplied ISO and installer include this setting. The extension alone cannot change boot arguments.

## Get the extension

```text
ghcr.io/pedrodatorre/talos-gpu-pv:v0.1.0-alpha.2
```

Use this reference with the Talos imager's `--system-extension-image` option. For a local OCI layout, unpack `talos-gpu-pv.tar` at the imager's `/extension` path as shown in [the profile](build/iso.yaml). The older alpha.1 release uses a different driver.

## Boot and install

Download and extract `talos-gpu-pv-amd64` from a successful [Actions run](https://github.com/pedrodatorre/talos-gpu-pv/actions/workflows/build.yaml), or run `make build` on Linux amd64 with Docker and GNU Make. From the extracted directory or `out/`, run `sha256sum -c SHA256SUMS`.

1. Attach a GPU partition to a Generation 2 Hyper-V VM. The test used 8 GiB fixed RAM, guest-controlled cache types and 1 GiB low / 32 GiB high MMIO.
2. Boot `metal-amd64.iso`. Check for `talos-gpu-pv` with `talosctl -n <guest-ip> get extensions --insecure`.
3. For a persistent install, push `installer-amd64.tar` to a registry the guest can pull from. Use that image for installation and subsequent upgrades. Booting the ISO alone does not preserve the extension.

```sh
# Replace the example registry and address for a new, isolated cluster.
IMAGE=registry.example.org/lab/talos-gpu-pv-installer:v1.14.9-alpha.2
crane push installer-amd64.tar "$IMAGE"
talosctl gen config --install-image "$IMAGE" gpu-lab https://192.0.2.10:6443
```

Follow the [Talos installation guide](https://docs.siderolabs.com/talos/v1.14/build-and-extend-talos/custom-images-and-development/building-a-system-extension#test-the-installer-with-fresh-install) to apply the configuration. The module normally loads through VMBus. To load it explicitly, append this document to the machine configuration.

```yaml
---
apiVersion: v1alpha1
kind: KernelModuleConfig
name: dxgkrnl
```

On the configured node, check `talosctl get lkm dxgkrnl` and `talosctl ls -l /dev/dxg`.

## Workload checks

Pass `/dev/dxg` and matching DXCore, D3D12 and vendor libraries to the workload. The extension ships only the [GPLv2 driver](COPYING.dxgkrnl). Its corresponding source is in `source.tar.gz`.

| Windows 11 / Radeon RX 6900 XT | Lab result |
| --- | --- |
| Ollama 0.40.25 | Qwen2.5 0.5B Q4_K_M offloaded 25/25 layers with `OLLAMA_VULKAN=1` and Mesa Dozen 26.2.4. |
| Steam Headless Debian 1.0.3 | Xorg dummy display, X11-enabled Dozen, vkcube and vkmark on the AMD GPU. |
| SuperTuxKart 1.4 | 111.8 FPS average in a 20-second Lighthouse profile at 1280×720 with four karts, launched directly in the container. |

For OpenGL, use `GALLIUM_DRIVER=d3d12` and `MESA_LOADER_DRIVER_OVERRIDE=d3d12`. Check `glxinfo -B` for hardware acceleration. For Vulkan, point `VK_DRIVER_FILES` at the Dozen ICD and check `vulkaninfo --summary`.

Dozen is experimental. Some adapter queries failed. Steam Headless latest failed to start, the Steam client required user namespaces and VA-API initialization failed. Proton and streaming remain unverified.

## Build checks

CI builds both images from the exported OCI archive and checks the stock kernel and module inside each. A manual workflow run on `main` also publishes the extension to GHCR using the version in [manifest.yaml](manifest.yaml).
