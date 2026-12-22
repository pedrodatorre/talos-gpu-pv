param([switch]$VerifyOnly)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-Location $PSScriptRoot
$env:KUBECONFIG="$PSScriptRoot\.cache\node\kubeconfig"
$k="$PSScriptRoot\.cache\kubectl.exe"
if(!$VerifyOnly){
 $ctx=& $k config current-context
 if($ctx -ne 'admin@talos-gpu-pv-lab'){throw "Unexpected context $ctx"}
 $nodes=(& $k get nodes -o json | ConvertFrom-Json).items
 if(@($nodes).Count -ne 1){throw 'Expected one node'}
 & $k apply -f probe.yaml
 & $k wait -n gpu-pv-lab --for=condition=Ready pod/probe --timeout=300s
 $a=@('-n','gpu-pv-lab','exec','probe','--')
 & $k @a bash -ec 'test -c /dev/dxg; apt-get update; DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends vulkan-tools libdrm2 libexpat1 ca-certificates curl crun strace'
 foreach($file in 'private.tgz','ollama.tgz'){
  & $k -n gpu-pv-lab cp ".cache/$file" "probe:/lab/$file"
 }
 & $k @a bash -ec 'tar xzf /lab/private.tgz -C /; tar xzf /lab/ollama.tgz -C /usr/local'
 & $k @a vulkaninfo --summary > out/vulkan.txt
 & $k -n gpu-pv-lab cp oci.json probe:/lab/config.json
 foreach($file in 'infer.sh','standalone.sh'){
  & $k -n gpu-pv-lab cp $file "probe:/lab/$file"
 }
 foreach($mode in 'standalone','pod'){
  $script=if($mode -eq 'standalone'){'standalone'}else{'infer'}
  $dir=if($mode -eq 'standalone'){'/lab/rootfs'}else{''}
  & $k @a bash "/lab/$script.sh" > "out/$mode.log" 2>&1
  & $k @a cat "$dir/tmp/server.log" > "out/$mode-server.log"
 }
}
$v=Get-Content out/vulkan.txt -Raw
foreach($pattern in '0x1002','0x73bf','DRIVER_ID_MESA_DOZEN','DISCRETE_GPU'){
 if($v -notmatch $pattern){throw "Missing $pattern"}
}
foreach($mode in 'standalone','pod'){
 $server=Get-Content "out/$mode-server.log" -Raw
 $log=Get-Content "out/$mode.log" -Raw
 if($server -notmatch 'library=Vulkan.*RX 6900 XT' -or $server -notmatch 'offloaded 25/25 layers to GPU' -or $log -notmatch '100% GPU' -or $log -notmatch '"response":"42","done":true'){throw "Failed $mode"}
 Write-Output "$mode OK"
}
