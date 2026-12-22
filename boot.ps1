#Requires -RunAsAdministrator
param([guid]$Id)
$ErrorActionPreference='Stop'
Start-Transcript -Path "$PSScriptRoot/out/hyperv.log" -Append
try {
 $vm=Get-VM -Id $Id
 if($vm.Name -ne 'talos-gpu-pv-lab'){throw 'Wrong VM'}
 $disk=$vm | Get-VMHardDiskDrive
 $path="$PSScriptRoot\out\lab.vhdx"
 $disk.Path | Out-Host; Get-VHD $path | Format-List Size,Path | Out-Host
 if($disk.Path -ne "$PSScriptRoot\out\talos-gpu-pv-lab.vhdx"){throw 'Unexpected boot disk'}
 if((Get-VHD $path).Size -ne 8515485696){throw 'Unexpected size'}
 Resize-VHD -Path $path -SizeBytes 48GB
 Stop-VM -VM $vm -TurnOff -Force
 Set-VMHardDiskDrive -VMHardDiskDrive $disk -Path $path
 $vm | Get-VMDvdDrive | Set-VMDvdDrive -Path $null
 Set-VMFirmware -VM $vm -FirstBootDevice ($vm | Get-VMHardDiskDrive)
 Start-VM -VM $vm
} catch { $_ | Out-String | Out-Host; throw } finally { Stop-Transcript }


