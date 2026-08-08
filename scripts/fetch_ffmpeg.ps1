# Downloads the Windows FFmpeg/FFprobe binaries this app bundles at build time.
#
# Not committed to source control (large third-party binaries); run this once
# per machine/CI job before `flutter build windows`. See
# docs/MEDIASPLIT_PRO_MASTER_SPEC.md §4.1 for why this is a full GPL build
# (direct-download distribution, not an app store) and §11.1 for how
# windows/CMakeLists.txt bundles the result next to the built exe.

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$destDir = Join-Path $root "windows\ffmpeg"
$zipPath = Join-Path $env:TEMP "ffmpeg-essentials.zip"
$extractDir = Join-Path $env:TEMP "ffmpeg-essentials-extract"
$url = "https://www.gyan.dev/ffmpeg/builds/packages/ffmpeg-9.0-essentials_build.zip"

New-Item -ItemType Directory -Force -Path $destDir | Out-Null

Write-Host "Downloading FFmpeg essentials build from $url ..."
Invoke-WebRequest -Uri $url -OutFile $zipPath

if (Test-Path $extractDir) { Remove-Item -Recurse -Force $extractDir }
Write-Host "Extracting..."
Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force

$binDir = Get-ChildItem -Path $extractDir -Directory | Select-Object -First 1
Copy-Item -Path (Join-Path $binDir.FullName "bin\ffmpeg.exe") -Destination $destDir -Force
Copy-Item -Path (Join-Path $binDir.FullName "bin\ffprobe.exe") -Destination $destDir -Force

Remove-Item -Force $zipPath
Remove-Item -Recurse -Force $extractDir

Write-Host "FFmpeg/FFprobe installed to $destDir"
