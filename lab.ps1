#Requires -RunAsAdministrator
param([string]$Iso)
$ErrorActionPreference='Stop'
Start-Transcript -Path "$PSScriptRoot\out\hyperv.log" -Append
try {
 $name='talos-gpu-pv-lab'
 $gpu=@(Get-VMHostPartitionableGpu | Where-Object Name -Match 'VEN_1002&DEV_73BF')
 $gpu | Format-List Name,PartitionCount,ValidPartitionCounts | Out-Host
 if($gpu.Count -ne 1){throw 'Expected exactly one RX 6900 XT'}
 if(Get-VM | Where-Object Name -eq $name){throw 'VM name already in use'}
 $disk="$PSScriptRoot\out\$name.vhdx"
 if(Test-Path $disk){throw 'Disk already exists'}
 $switch=Get-VMSwitch -Id "c08cb7b8-9b3c-408e-8e30-5e16a3aeb444"
 $vm=New-VM -SwitchName $switch.Name -Name $name -Generation 2 -MemoryStartupBytes 8GB -NewVHDPath $disk -NewVHDSizeBytes 48GB
 Set-VM -VM $vm -ProcessorCount 4 -StaticMemory -GuestControlledCacheTypes $true -LowMemoryMappedIoSpace 1GB -HighMemoryMappedIoSpace 32GB -AutomaticStopAction TurnOff -AutomaticStartAction Nothing -AutomaticCheckpointsEnabled $false
 Set-VMFirmware -VM $vm -EnableSecureBoot Off
 Add-VMGpuPartitionAdapter -VMName $name -InstancePath $gpu[0].Name
 Get-VMGpuPartitionAdapter -VMName $name | Format-List InstancePath,Id | Out-Host
 if($Iso){
  $dvd=Add-VMDvdDrive -VMName $name -Path (Resolve-Path $Iso).Path -Passthru
  Set-VMFirmware -VM $vm -FirstBootDevice $dvd
  Start-VM -VM $vm
 }
 Get-VM -Name $name | Format-List Name,State,Id | Out-Host
} finally { Stop-Transcript }

