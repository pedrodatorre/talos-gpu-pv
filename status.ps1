#Requires -RunAsAdministrator
param([guid]$Id)
$ErrorActionPreference='Stop'
$vm=Get-VM -Id $Id
if($vm.Name -ne 'talos-gpu-pv-lab'){throw 'Wrong VM'}
$vm | Get-VMNetworkAdapter | Format-List SwitchName,MacAddress,IPAddresses,Status | Out-File "$PSScriptRoot/out/status.txt"
$ns='root/virtualization/v2'
$svc=Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService
$sys=Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "Name='$Id'"
$s=Get-CimAssociatedInstance -InputObject $sys -ResultClassName Msvm_VirtualSystemSettingData | Select-Object -First 1
$r=Invoke-CimMethod -InputObject $svc -MethodName GetVirtualSystemThumbnailImage -Arguments @{TargetSystem=$s;WidthPixels=[uint16]1024;HeightPixels=[uint16]768}
Add-Type -AssemblyName System.Drawing
$b=[Drawing.Bitmap]::new(1024,768,[Drawing.Imaging.PixelFormat]::Format16bppRgb565)
$d=$b.LockBits([Drawing.Rectangle]::new(0,0,1024,768),'WriteOnly',$b.PixelFormat)
[Runtime.InteropServices.Marshal]::Copy([byte[]]$r.ImageData,0,$d.Scan0,1572864)
$b.UnlockBits($d)
$b.Save("$PSScriptRoot/out/console.png",[Drawing.Imaging.ImageFormat]::Png)
