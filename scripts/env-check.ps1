# CHRISMA CHRIS - environment readiness check (read-only: installs nothing, changes nothing)
# Run:  powershell -ExecutionPolicy Bypass -File D:\CHRISMA_CHRIS\scripts\env-check.ps1
$ErrorActionPreference = 'Continue'
$root = 'D:\CHRISMA_CHRIS'
New-Item -ItemType Directory -Force -Path "$root\reports" | Out-Null
$log = "$root\reports\environment-check.log"
"CHRISMA CHRIS environment check - $(Get-Date -Format o)" | Out-File $log -Encoding utf8
function Run($label, [scriptblock]$cmd) {
  "`n===== $label =====" | Out-File $log -Append -Encoding utf8
  try { & $cmd 2>&1 | Out-String -Width 220 | Out-File $log -Append -Encoding utf8 }
  catch { "NOT AVAILABLE: $($_.Exception.Message)" | Out-File $log -Append -Encoding utf8 }
}
Run 'Windows' { (Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture | Format-List | Out-String); "RAM GB: " + [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory/1GB,1) }
Run 'Disk' { Get-PSDrive -PSProvider FileSystem | Select-Object Name, @{n='FreeGB';e={[math]::Round($_.Free/1GB,1)}} }
Run 'Virtualization (emulator acceleration)' { (Get-CimInstance Win32_Processor | Select-Object Name, VirtualizationFirmwareEnabled | Format-List | Out-String); systeminfo | Select-String 'Hyper-V|Virtualization' }
Run 'PATH entries (flutter/android/java/supabase)' { $env:Path -split ';' | Where-Object { $_ -match 'flutter|android|java|jdk|supabase|scoop|node|git' } }
Run 'where flutter/dart/adb/java/supabase/docker' { foreach ($c in 'flutter','dart','adb','java','supabase','docker','git','node','npm') { "$c -> " + ((Get-Command $c -ErrorAction SilentlyContinue).Source) } }
Run 'flutter --version' { flutter --version }
Run 'dart --version' { dart --version }
Run 'flutter doctor -v' { flutter doctor -v }
Run 'flutter devices' { flutter devices }
Run 'flutter emulators' { flutter emulators }
Run 'flutter config' { flutter config --list }
Run 'adb version' { adb version }
Run 'adb devices' { adb devices -l }
Run 'java -version' { java -version }
Run 'JAVA_HOME / ANDROID_HOME' { "JAVA_HOME=$env:JAVA_HOME"; "ANDROID_HOME=$env:ANDROID_HOME"; "ANDROID_SDK_ROOT=$env:ANDROID_SDK_ROOT" }
$sdk = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
Run 'Android SDK contents' { "SDK: $sdk"; if ($sdk) { foreach ($d in 'platforms','build-tools','system-images','cmdline-tools','ndk','platform-tools','emulator') { "--- $d"; if (Test-Path "$sdk\$d") { Get-ChildItem "$sdk\$d" -Recurse -Depth 2 -Directory | Select-Object -ExpandProperty FullName } } } }
Run 'AVDs' { if ($sdk -and (Test-Path "$sdk\emulator\emulator.exe")) { & "$sdk\emulator\emulator.exe" -list-avds } }
Run 'git --version' { git --version }
Run 'node / npm' { node --version; npm --version }
Run 'supabase --version' { supabase --version }
Run 'docker --version' { docker --version; docker info --format '{{.ServerVersion}}' }
Run 'D:\Flutter and FlutterProjects (names only)' { Get-ChildItem D:\Flutter -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name; Get-ChildItem "$env:USERPROFILE\FlutterProjects" -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name }
Run 'Pub cache location' { "PUB_CACHE=$env:PUB_CACHE"; Test-Path "$env:LOCALAPPDATA\Pub\Cache" }
"`nDONE $(Get-Date -Format o)" | Out-File $log -Append -Encoding utf8
Write-Host "Saved: $log" -ForegroundColor Green
