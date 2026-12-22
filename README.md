# talos-gpu-pv

[![Build](https://github.com/pedrodatorre/talos-gpu-pv/actions/workflows/build.yaml/badge.svg)](https://github.com/pedrodatorre/talos-gpu-pv/actions/workflows/build.yaml)

Run GPU compute in a Talos Linux VM while Windows keeps using the same GPU. This experimental amd64 system extension adds the external dxgkrnl module to **Talos v1.14.9** with the original **6.18.70-talos** kernel.

[Download v0.1.0-alpha.1](https://github.com/pedrodatorre/talos-gpu-pv/releases/tag/v0.1.0-alpha.1) · [Build workflow](.github/workflows/build.yaml)

> **Lab use only.** The ISO boots with module signature enforcement disabled. Use a disposable Generation 2 VM with Secure Boot off. This permits unsigned kernel modules and taints the kernel. Keep these settings confined to the guest. The privileged diagnostic pod can access host devices. Never apply it to a shared cluster.

## What was tested

| Component | Result |
|---|---|
| Host | Windows 11 Pro build 26300, Hyper-V, RX 6900 XT (1002:73bf), AMD 32.0.21045.29003, 32 reported partitions |
| Guest | 4 vCPU, 8 GiB fixed RAM, 48 GiB VHDX, GPU-P, PCI 1414:008e bound to dxgkrnl, /dev/dxg present |
| Compute | Mesa Dozen 26.2.4 exposed Vulkan 1.2.354 through D3D12 and identified the AMD discrete GPU |
| Inference | Ollama 0.40.25, qwen2.5:0.5b Q4_K_M, 1024-token context, 25/25 layers on Vulkan, 296243690 bytes of VRAM |
| Kubernetes | One isolated Talos control plane running Kubernetes v1.37.1 |

Two runs produced the expected answer 42 to 6 × 7 in both environments. First, crun launched a nested OCI container with its own PID, IPC, UTS and mount namespaces inside a diagnostic pod. Then Ollama ran directly in the pod. No independent pre-Kubernetes container host was tested. The Ollama GPU percentage describes model placement, not instantaneous utilization. Windows kept the GPU active.

The lab validated the driver before release packaging. The public build strips debug data and remaps build paths. The packaged kernel and module were checked offline. The rebuilt ISO has not been boot-tested separately.

## Choose a download

- **metal-amd64.iso** boots the extension in a fresh Hyper-V VM. It contains no cluster configuration.
- **talos-gpu-pv.tar** is an OCI archive for custom image builds. It contains the extension manifest and kernel module only.
- **dxgkrnl.ko** and **source.tar.gz** provide the module and corresponding adapted source, including its GPLv2 license.
- **SHA256SUMS** covers these four files. Download all four for the complete check.

~~~bash
sha256sum -c SHA256SUMS
skopeo inspect oci-archive:talos-gpu-pv.tar
~~~

GPU applications also need the host-matched AMD and Microsoft libraries and a Vulkan ICD. These private libraries are excluded from all downloads. A standard Talos installer or upgrade can drop the extension. Use the disk build below for a persistent test node.

## Build from source

Use a clean Ubuntu 26.04 amd64 environment. Native Linux storage is required for the work directory. User and mount namespaces must be available. The lab used WSL for compilation and local access to driver files only. Talos runs directly on Hyper-V.

~~~bash
sudo bash deps.sh
export WORK="$(mktemp -d)"
bash build.sh
bash package.sh
python3 audit.py
bash verify-iso.sh
(cd out && sha256sum -c SHA256SUMS)
bash mesa.sh
~~~

The build uses the [Talos package pin](https://github.com/siderolabs/talos/blob/v1.14.9/Makefile) and the matching [kernel configuration and patches](https://github.com/siderolabs/pkgs/tree/0d77e64/kernel/build). It prepares headers and build tools only. The imager kernel must match the official kernel package byte for byte. OCI timestamps and ISO metadata can vary.

The [AppSandbox driver](https://github.com/jamesstringer90/asb-dxgkrnl/tree/afca5ac974e173f70b0ccdac5504928aa78c8bbc) derives from [Microsoft 6.18.58.1](https://github.com/microsoft/WSL2-Linux-Kernel/tree/linux-msft-wsl-6.18.58.1/drivers/hv/dxgkrnl). The external driver uses VM_NORESERVE for shmem_file_setup because mk_vma_flags and VMA_NORESERVE_BIT are unavailable in these headers. HYPERV, HYPERV_VMBUS, 64BIT, DMA_SHARED_BUFFER, SYNC_FILE and MODVERSIONS are enabled. PCI_HYPERV is modular.

The symbols.py helper reads PREL32 exports, namespaces and CRCs from the original kernel ELF. MODPOST found no unresolved imports. The lab matched 236 CRCs from the official hv_netvsc module and checked 116 driver imports against the extracted table. The guest load and inference tests independently confirmed compatibility. The lab used Clang 22.1.2 with ThinLTO against a kernel built with 22.1.8. Optional module BTF was skipped.

## Reproduce the isolated lab

Run from the repository root. In the same Ubuntu shell, build a fresh disk in a trusted, disposable environment. The imager needs root access to loop devices. Keep the disk, host libraries and credentials private.

~~~bash
sudo env WORK="$WORK" unshare -m bash disk.sh
bash private.sh
bash ollama.sh
~~~

The private step expects libdxcore.so, libd3d12.so and libd3d12core.so in /usr/lib/wsl/lib and amdxc64.so under /usr/lib/wsl/drivers. Refresh them after a Windows driver update. The included scripts target the tested GPU and Windows Default Switch.

In an elevated PowerShell 7 session, create a new VM. Wait for the ISO maintenance screen before running boot.ps1. That script powers off only the named lab VM, retains the blank disk and switches to the generated VHDX.

~~~powershell
.\clients.ps1
.\lab.ps1 -Iso .\out\metal-amd64.iso
$idLab = (Get-VM -Name talos-gpu-pv-lab).Id
.\status.ps1 -Id $idLab
.\boot.ps1 -Id $idLab
~~~

After the second boot, read the guest IP and hardware UUID from the Talos dashboard. The guest UUID differs from the Hyper-V VM ID. Use a dedicated PowerShell session. Bootstrap only once.

~~~powershell
$ipLab = Read-Host 'Guest IP'
$uuidLab = Read-Host 'Talos hardware UUID'
.\node.ps1 -IP $ipLab -UUID $uuidLab
$env:TALOSCONFIG="$PWD\.cache\node\talosconfig"
$env:KUBECONFIG="$PWD\.cache\node\kubeconfig"
.\.cache\talosctl.exe ls /dev/dxg -l
.\.cache\talosctl.exe bootstrap
.\.cache\talosctl.exe kubeconfig .cache/node/kubeconfig --merge=false
.\.cache\kubectl.exe get nodes
~~~

Once the single node is Ready, run the tests and remove the temporary privileged pod. The server listens on loopback and stops after inference. Deleting the pod removes its model cache.

~~~powershell
.\test.ps1
.\test.ps1 -VerifyOnly
.\.cache\kubectl.exe --kubeconfig .cache/node/kubeconfig --context admin@talos-gpu-pv-lab -n gpu-pv-lab delete pod probe
~~~

## Known limitations

Mesa warns that Dozen is non-conformant. The lab observed dxgkio_is_feature_enabled returning -22 and dxgkio_query_adapter_info returning -22 and -2. Inference completed despite these messages. The cause remains open. Larger models, other GPUs, long-running workloads, Secure Boot and live migration remain unverified. No device plugin or per-pod quota management is included.

When filing an issue, include the Talos release, GPU PCI ID, Windows driver and redacted errors. Do not upload disk images, driver libraries, complete logs, credentials or machine configurations. The external driver license is in [COPYING.dxgkrnl](COPYING.dxgkrnl).

