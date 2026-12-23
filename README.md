# talos-gpu-pv

A community Talos Linux installer for Hyper-V GPU partitioning (amd64, Generation 2).
It bundles Microsoft's [dxgkrnl](https://github.com/microsoft/WSL2-Linux-Kernel/tree/a989171929bed4ea681be8d77333845ce1c1732a/drivers/hv/dxgkrnl)
as an external module with the original Talos kernel. Windows retains access to the GPU.

**Experimental.** Use an isolated VM. Disable Secure Boot for this guest only.
The installer sets `module.sig_enforce=0`, allowing any unsigned kernel module.
GPU workloads can affect host stability. Stop if Windows reports display driver resets.

## Install

1. Attach a GPU-P adapter to a fresh Hyper-V VM with a blank disk and network access to GHCR.
2. Boot the matching official **metal amd64** ISO from [Image Factory](https://factory.talos.dev/).
   The ISO is only used for provisioning. Extensions selected there do not carry over to disk.
3. Check the target disk with `talosctl get disks --insecure -n <vm-ip>`.
   Installation overwrites that disk. For a new cluster, generate configuration in a private directory.
   Replace the example endpoint and disk before use.

```sh
talosctl gen config gpu-lab https://192.0.2.10:6443 \
  --install-disk /dev/sda \
  --install-image ghcr.io/pedrodatorre/talos-gpu-pv-installer:v1.14.9
```

4. Follow the [Talos installation guide](https://docs.siderolabs.com/talos/v1.14/getting-started/getting-started)
   to apply the configuration and bootstrap. Boot from disk and check the node.

```sh
talosctl get extensions -n <vm-ip>
talosctl ls /dev/dxg -n <vm-ip>
```

The device exposes GPU-PV to the guest. Workloads must provide compatible user-space
libraries and device access. No proprietary libraries, graphics stack or inference runtime are included.

## Upgrades and builds

Check the [published tags](https://github.com/pedrodatorre/talos-gpu-pv/pkgs/container/talos-gpu-pv-installer)
and use `talosctl upgrade -n <vm-ip> --image ghcr.io/pedrodatorre/talos-gpu-pv-installer:<tag>`.
Pin a digest for repeatable deployments. A stock upgrade removes the module.

Run `make build TALOS_VERSION=v1.14.9` on Linux amd64 with Docker.
The output is `out/installer-amd64.tar`. The build resolves Talos package pins,
checks Linux and Microsoft sources, compares module versions and exported symbol CRCs,
then verifies the embedded kernel, initramfs and module. See [COPYING.dxgkrnl](COPYING.dxgkrnl).

CI builds the baseline on push and checks the latest stable Talos release daily.
Use **Actions → Installer → Run workflow** for a specific stable tag.
Only the installer is pushed to GHCR. A successful build verifies packaging, not hardware compatibility.
