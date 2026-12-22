param([Parameter(Mandatory)][ipaddress]$IP,[Parameter(Mandatory)][guid]$UUID)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$t="$PSScriptRoot\.cache\talosctl.exe"
$lab="$PSScriptRoot\.cache\node"
$env:TALOSCONFIG="$lab\talosconfig"
if(!((& $t -n $IP get systeminformation --insecure | Out-String).Contains($UUID.ToString()))){throw 'Wrong target'}
New-Item -ItemType Directory $lab | Out-Null
& $t gen config talos-gpu-pv-lab "https://${IP}:6443" --with-cluster-discovery=false -o $lab
& $t config endpoint $IP
& $t config node $IP
& $t apply-config -n $IP --insecure -f "$lab\controlplane.yaml"

