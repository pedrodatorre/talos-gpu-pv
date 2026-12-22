$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
New-Item -ItemType Directory -Force "$PSScriptRoot\.cache" | Out-Null
$u='https://github.com/siderolabs/talos/releases/download/v1.14.9/talosctl-windows-amd64.exe'
$k='https://dl.k8s.io/release/v1.36.2/bin/windows/amd64/kubectl.exe'
foreach($item in @(@($u,'talosctl','9183a76b38de98e0c21e40149571a5f43a27d55e06c44e5a2ae2180ff6f84681'),@($k,'kubectl',(curl.exe -fsSL "$k.sha256")))){
 $path="$PSScriptRoot\.cache\$($item[1]).exe"
 curl.exe -fsSL $item[0] -o "$path.download"
 if((Get-FileHash "$path.download").Hash -ne $item[2]){throw 'SHA256 mismatch'}
 Move-Item -LiteralPath "$path.download" -Destination $path -Force
}
