<#
  CHRISMA CHRIS build runner  (start it yourself; close the window to stop it)

  Claude drops small job files into D:\CHRISMA_CHRIS\jobs\  (for example {"action":"analyze"}).
  This script runs ONLY the fixed actions listed in $Actions below, inside D:\CHRISMA_CHRIS,
  and writes each job's full output to D:\CHRISMA_CHRIS\reports\jobs\<id>.log so Claude can read it.

  It never: signs a release, touches your keystore or passwords, installs or uninstalls software,
  changes environment variables, or works outside D:\CHRISMA_CHRIS (except running the Android
  emulator/adb that are already installed). Building an app does run the project's own Gradle/Dart
  code, which Claude writes; you can read every file in D:\CHRISMA_CHRIS\app before or after.

  Start:  powershell -ExecutionPolicy Bypass -File D:\CHRISMA_CHRIS\scripts\build-runner.ps1
#>
$ErrorActionPreference = 'Continue'
$Root  = 'D:\CHRISMA_CHRIS'
$App   = Join-Path $Root 'app'
$Jobs  = Join-Path $Root 'jobs'
$Out   = Join-Path $Root 'reports\jobs'
$Inbox = Join-Path $Root 'inbox'
$Shots = Join-Path $Root 'reports\screenshots'
$Avd   = 'Medium_Phone_API_37.0'
$Sdk   = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { 'C:\Android\Sdk' }
$Adb   = Join-Path $Sdk 'platform-tools\adb.exe'
$Emu   = Join-Path $Sdk 'emulator\emulator.exe'
New-Item -ItemType Directory -Force -Path $Jobs, $Out, $Inbox, $Shots | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Log($msg) { $script:LogLines.Add(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $msg)) | Out-Null }

function Exec([string]$exe, [string[]]$argv, [string]$cwd = $App, [int]$timeoutMin = 30) {
  Log ("> $exe " + ($argv -join ' '))
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = 'cmd.exe'
  $quoted = ($argv | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
  $psi.Arguments = "/d /c `"`"$exe`" $quoted 2>&1`""
  $psi.WorkingDirectory = $cwd
  $psi.RedirectStandardOutput = $true
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
  $p = [System.Diagnostics.Process]::Start($psi)
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while (-not $p.StandardOutput.EndOfStream) {
    $line = $p.StandardOutput.ReadLine()
    $script:LogLines.Add($line) | Out-Null
    if ($sw.Elapsed.TotalMinutes -gt $timeoutMin) { Log "TIMEOUT after $timeoutMin min"; try { $p.Kill() } catch {}; break }
  }
  $p.WaitForExit()
  Log ("exit code {0} ({1:n1}s)" -f $p.ExitCode, $sw.Elapsed.TotalSeconds)
  return $p.ExitCode
}

function SafeName([string]$s) { if ($s -match '^[A-Za-z0-9_.-]{1,80}$') { $s } else { throw "unsafe name: $s" } }

function DefineArgs {
  $dev = Join-Path $App 'env\dev.json'
  if (Test-Path $dev) { return @("--dart-define-from-file=env\dev.json") } else { return @() }
}

function SyncOne([string]$zip) {
  $allowed = '^(app|supabase|documentation|design|firebase|releases|scripts)/'
  $z = [System.IO.Compression.ZipFile]::OpenRead($zip)
  try {
    $n = 0
    foreach ($e in $z.Entries) {
      $name = $e.FullName -replace '\\', '/'
      if ($name.EndsWith('/')) { continue }
      if ($name -match '\.\.' -or $name -notmatch $allowed -or $name -match '^scripts/build-runner\.ps1$') { Log "REJECTED $name"; continue }
      $dest = Join-Path $Root ($name -replace '/', '\')
      New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
      [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
      $n++
    }
    Log ("extracted {0} files from {1}" -f $n, (Split-Path $zip -Leaf))
  } finally { $z.Dispose() }
  Remove-Item $zip
}

function Sync {
  $zips = @(Get-ChildItem $Inbox -Filter '*.zip' | Sort-Object Name)
  if ($zips.Count -eq 0) { Log 'no zips in inbox'; return 1 }
  foreach ($zf in $zips) { SyncOne $zf.FullName }
  $del = Join-Path $Root 'app\.sync-delete.txt'
  if (Test-Path $del) {
    foreach ($rel in Get-Content $del) {
      if ($rel -match '^(app)/[A-Za-z0-9_./-]+$' -and $rel -notmatch '\.\.') {
        $p = Join-Path $Root ($rel -replace '/', '\')
        if (Test-Path $p) { Remove-Item -Recurse -Force $p; Log "deleted $rel" }
      }
    }
    Remove-Item $del
  }
  return 0
}

function BootEmulator {
  $devs = & $Adb devices 2>&1 | Out-String
  if ($devs -match 'emulator-\d+\s+device') { Log 'emulator already running'; return 0 }
  Log "starting emulator $Avd"
  Start-Process -FilePath $Emu -ArgumentList @('-avd', $Avd, '-no-snapshot-save', '-no-boot-anim', '-gpu', 'auto') -WindowStyle Minimized
  $deadline = (Get-Date).AddMinutes(6)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep 5
    $b = (& $Adb shell getprop sys.boot_completed 2>$null) -join ''
    if ($b.Trim() -eq '1') { Log 'emulator booted'; Start-Sleep 5; return 0 }
  }
  Log 'emulator did not finish booting in 6 minutes'
  return 1
}

$Actions = [ordered]@{
  'ping'            = { Log 'runner alive'; Log ("flutter at " + (Get-Command flutter).Source); 0 }
  'sync'            = { Sync }
  'flutter-create'  = { Exec 'C:\flutter\bin\flutter.bat' @('create', '--org', 'com.chrismachris', '--project-name', 'chrisma_chris', '--platforms', 'android', '--no-pub', '.') }
  'pub-get'         = { Exec 'C:\flutter\bin\flutter.bat' @('pub', 'get') }
  'pub-outdated'    = { Exec 'C:\flutter\bin\flutter.bat' @('pub', 'outdated') }
  'analyze'         = { Exec 'C:\flutter\bin\flutter.bat' @('analyze', '--no-fatal-infos', '--no-fatal-warnings') }
  'test'            = { Exec 'C:\flutter\bin\flutter.bat' @('test', '--reporter', 'expanded') 'D:\CHRISMA_CHRIS\app' 40 }
  'test-goldens'    = { Exec 'C:\flutter\bin\flutter.bat' @('test', '--update-goldens', '--tags', 'golden') }
  'build-debug'     = { Exec 'C:\flutter\bin\flutter.bat' (@('build', 'apk', '--debug') + (DefineArgs)) $App 45 }
  'build-profile'   = { Exec 'C:\flutter\bin\flutter.bat' (@('build', 'apk', '--profile') + (DefineArgs)) $App 45 }
  'devices'         = { Exec 'C:\flutter\bin\flutter.bat' @('devices'); Exec $Adb @('devices', '-l') $Root }
  'emulator-accel'  = { Exec $Emu @('-accel-check') $Root 2 }
  'emulator-start'  = { BootEmulator }
  'install-debug'   = { if ((BootEmulator) -ne 0) { return 1 }; Exec $Adb @('install', '-r', 'build\app\outputs\flutter-apk\app-debug.apk') }
  'launch'          = { Exec $Adb @('shell', 'am', 'start', '-n', 'com.chrismachris.game/com.chrismachris.chrisma_chris.MainActivity') $Root }
  'logcat'          = { Exec $Adb @('logcat', '-d', '-t', '1500', '-v', 'time', 'flutter:V', 'AndroidRuntime:E', 'chrisma:V', '*:W') $Root 2 }
  'screenshots'     = { if ((BootEmulator) -ne 0) { return 1 }
                        Exec 'C:\flutter\bin\flutter.bat' (@('drive', '--driver=test_driver/integration_test.dart', '--target=integration_test/screens_test.dart', '-d', 'emulator-5554', '--no-dds') + (DefineArgs)) $App 60 }
  'perf'            = { if ((BootEmulator) -ne 0) { return 1 }
                        Exec 'C:\flutter\bin\flutter.bat' (@('drive', '--profile', '--driver=test_driver/perf_driver.dart', '--target=integration_test/perf_test.dart', '-d', 'emulator-5554', '--no-dds') + (DefineArgs)) $App 60 }
  'git-status'      = { Exec 'git' @('status', '--short') $Root }
  'clean'           = { Exec 'C:\flutter\bin\flutter.bat' @('clean') }
}

Write-Host ''
Write-Host '  CHRISMA CHRIS build runner is running. Close this window to stop it.' -ForegroundColor Yellow
Write-Host "  Watching $Jobs" -ForegroundColor DarkGray
Write-Host ''
while ($true) {
  $job = Get-ChildItem $Jobs -Filter '*.job' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -First 1
  if (-not $job) { Start-Sleep -Seconds 2; continue }
  $id = [IO.Path]::GetFileNameWithoutExtension($job.Name)
  $script:LogLines = New-Object System.Collections.ArrayList
  $code = 1
  try {
    $spec = Get-Content $job.FullName -Raw | ConvertFrom-Json
    $steps = @($spec.actions) + @($spec.action) | Where-Object { $_ }
    Write-Host ("[{0:HH:mm:ss}] job {1}: {2}" -f (Get-Date), $id, ($steps -join ', ')) -ForegroundColor Cyan
    foreach ($a in $steps) {
      if (-not $Actions.Contains($a)) { Log "unknown action '$a' (ignored)"; $code = 1; break }
      Log "=== $a ==="
      $code = & $Actions[$a]
      if ($code -is [array]) { $code = $code[-1] }
      if ($code -ne 0 -and -not $spec.continueOnError) { break }
    }
  } catch { Log ("ERROR: " + $_.Exception.Message); $code = 1 }
  Remove-Item $job.FullName -Force -ErrorAction SilentlyContinue
  $script:LogLines | Out-File -FilePath (Join-Path $Out "$id.log") -Encoding utf8
  "$code" | Out-File -FilePath (Join-Path $Out "$id.done") -Encoding ascii
  $color = if ($code -eq 0) { 'Green' } else { 'Red' }
  Write-Host ("[{0:HH:mm:ss}] job {1} finished with code {2}" -f (Get-Date), $id, $code) -ForegroundColor $color
}

