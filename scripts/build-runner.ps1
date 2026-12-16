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
$Flutter = 'C:\flutter\bin\flutter.bat'
New-Item -ItemType Directory -Force -Path $Jobs, $Out, $Inbox, $Shots | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem

# A file lock prevents a second runner from starting a competing Gradle/Flutter build.
try {
  $script:RunnerLock = [IO.File]::Open((Join-Path $Jobs '.runner.lock'), [IO.FileMode]::OpenOrCreate,
    [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
} catch { Write-Error 'Another CHRISMA CHRIS build runner already owns the job queue.'; exit 2 }

function Log($msg) { $script:LogLines.Add(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $msg)) | Out-Null }

function Exec([string]$exe, [string[]]$argv, [string]$cwd = $App, [int]$timeoutMin = 30) {
  Log ("> $exe " + ($argv -join ' '))
  $quote = { param([string]$s) '"' + ($s -replace '"', '""') + '"' }
  $quotedExe = & $quote $exe
  $quotedArgs = (@($argv | ForEach-Object { & $quote ([string]$_) })) -join ' '
  # Flutter is a .bat file, so invoke it through cmd.exe. Redirect streams to separate files;
  # this avoids pipe deadlocks and PowerShell 5.1's lack of a runspace on async event threads.
  $safeId = SafeName $script:CurrentJobId
  $stdoutPath = Join-Path $Out "$safeId-$PID.stdout.tmp"
  $stderrPath = Join-Path $Out "$safeId-$PID.stderr.tmp"
  $command = "$quotedExe $quotedArgs 1> `"$stdoutPath`" 2> `"$stderrPath`""
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = '/d /s /c "' + $command + '"'
  $psi.WorkingDirectory = $cwd
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $p = New-Object System.Diagnostics.Process
  $p.StartInfo = $psi
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try {
    if (-not $p.Start()) { throw 'Process failed to start' }
    $completed = $p.WaitForExit($timeoutMin * 60 * 1000)
    if (-not $completed) {
      Log "TIMEOUT after $timeoutMin minutes; terminating process tree PID $($p.Id)"
      try { & taskkill.exe /PID $p.Id /T /F 2>&1 | ForEach-Object { Log "[kill] $_" } } catch {}
      if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch {} }
      $p.WaitForExit()
      $exit = 124
    } else {
      $exit = $p.ExitCode
    }
    if (Test-Path $stdoutPath) { Get-Content -LiteralPath $stdoutPath | ForEach-Object { $script:LogLines.Add("[stdout] $_") | Out-Null } }
    if (Test-Path $stderrPath) { Get-Content -LiteralPath $stderrPath | ForEach-Object { $script:LogLines.Add("[stderr] $_") | Out-Null } }
    Log ("exit code {0} ({1:n1}s)" -f $exit, $sw.Elapsed.TotalSeconds)
    return $exit
  } finally {
    $p.Dispose()
    Remove-Item -LiteralPath $stdoutPath, $stderrPath -Force -ErrorAction SilentlyContinue
  }
}

function ResolveDevice {
  $listed = @(& $Adb devices 2>&1)
  foreach ($line in $listed) { Log "adb: $line" }
  $online = @($listed | ForEach-Object { if ($_ -match '^(\S+)\s+device$') { $Matches[1] } })
  if ($env:CHRISMA_ANDROID_DEVICE) {
    if ($online -notcontains $env:CHRISMA_ANDROID_DEVICE) { throw "Configured device '$env:CHRISMA_ANDROID_DEVICE' is not online in adb." }
    return $env:CHRISMA_ANDROID_DEVICE
  }
  if ($online.Count -gt 1) { throw "Multiple Android devices are online ($($online -join ', ')); set CHRISMA_ANDROID_DEVICE to select one." }
  if ($online.Count -eq 1) { return $online[0] }
  return $null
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
  $device = ResolveDevice
  if ($device) { $script:DeviceId = $device; Log "using Android device $device"; return 0 }
  if (-not (Test-Path $Emu)) { Log "emulator executable not found: $Emu"; return 1 }
  Log "starting emulator $Avd"
  Start-Process -FilePath $Emu -ArgumentList @('-avd', $Avd, '-no-snapshot-save', '-no-boot-anim', '-gpu', 'auto') -WindowStyle Minimized
  $deadline = (Get-Date).AddMinutes(6)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep 5
    $device = ResolveDevice
    if ($device) {
      $script:DeviceId = $device
      $b = (& $Adb -s $device shell getprop sys.boot_completed 2>$null) -join ''
      if ($b.Trim() -eq '1') { Log "emulator/device $device booted"; Start-Sleep 3; return 0 }
    }
  }
  Log 'emulator did not finish booting in 6 minutes'
  return 1
}

function DeviceArgs([string[]]$commandArgs) { return @('-s', $script:DeviceId) + $commandArgs }

$Actions = [ordered]@{
  'ping'            = { Log 'runner alive'; Log ("flutter at " + $Flutter); if (-not (Test-Path $Flutter)) { Log 'Flutter executable missing'; 1 } else { 0 } }
  'sync'            = { Sync }
  'flutter-create'  = { Exec $Flutter @('create', '--org', 'com.chrismachris', '--project-name', 'chrisma_chris', '--platforms', 'android', '--no-pub', '.') }
  'pub-get'         = { Exec $Flutter @('pub', 'get') }
  'pub-outdated'    = { Exec $Flutter @('pub', 'outdated') }
  'analyze'         = { Exec $Flutter @('analyze', '--no-fatal-infos', '--no-fatal-warnings') }
  'test'            = { Exec $Flutter @('test', '--reporter', 'expanded') 'D:\CHRISMA_CHRIS\app' 40 }
  'test-goldens'    = { Exec $Flutter @('test', '--update-goldens', '--tags', 'golden') }
  'build-debug'     = { Exec $Flutter (@('build', 'apk', '--debug') + (DefineArgs)) $App 45 }
  'build-profile'   = { Exec $Flutter (@('build', 'apk', '--profile') + (DefineArgs)) $App 45 }
  'devices'         = { Exec $Flutter @('devices'); Exec $Adb @('devices', '-l') $Root }
  'emulator-accel'  = { Exec $Emu @('-accel-check') $Root 2 }
  'emulator-start'  = { BootEmulator }
  'install-debug'   = { if ((BootEmulator) -ne 0) { return 1 }; Exec $Adb (DeviceArgs @('install', '-r', 'build\app\outputs\flutter-apk\app-debug.apk')) $Root }
  'launch'          = { if ((BootEmulator) -ne 0) { return 1 }; Exec $Adb (DeviceArgs @('shell', 'am', 'start', '-n', 'com.chrismachris.game/com.chrismachris.chrisma_chris.MainActivity')) $Root }
  'logcat'          = { if ((BootEmulator) -ne 0) { return 1 }; Exec $Adb (DeviceArgs @('logcat', '-d', '-t', '1500', '-v', 'time', 'flutter:V', 'AndroidRuntime:E', 'chrisma:V', '*:W')) $Root 2 }
  'screenshots'     = { if ((BootEmulator) -ne 0) { return 1 }
                        Exec $Flutter (@('drive', '--driver=test_driver/integration_test.dart', '--target=integration_test/screens_test.dart', '-d', $script:DeviceId, '--no-dds') + (DefineArgs)) $App 12 }
  'responsive-smoke'= { if ((BootEmulator) -ne 0) { return 1 }
                        Exec $Flutter (@('drive', '--driver=test_driver/integration_test.dart', '--target=integration_test/responsive_test.dart', '--dart-define=CHRISMA_RESPONSIVE_SMOKE=true', '-d', $script:DeviceId, '--no-dds') + (DefineArgs)) $App 5 }
  'responsive'      = { if ((BootEmulator) -ne 0) { return 1 }
                        Exec $Flutter (@('drive', '--driver=test_driver/integration_test.dart', '--target=integration_test/responsive_test.dart', '-d', $script:DeviceId, '--no-dds') + (DefineArgs)) $App 35 }
  'perf'            = { if ((BootEmulator) -ne 0) { return 1 }
                        Exec $Flutter (@('drive', '--profile', '--driver=test_driver/perf_driver.dart', '--target=integration_test/perf_test.dart', '-d', $script:DeviceId, '--no-dds') + (DefineArgs)) $App 20 }
  'git-status'      = { Exec 'git' @('-c', 'safe.directory=D:/CHRISMA_CHRIS', 'status', '--short') $Root }
  'clean'           = { Exec $Flutter @('clean') }
}

Write-Host ''
Write-Host '  CHRISMA CHRIS build runner is running. Close this window to stop it.' -ForegroundColor Yellow
Write-Host "  Watching $Jobs" -ForegroundColor DarkGray
Write-Host ''
while ($true) {
  $job = Get-ChildItem $Jobs -Filter '*.job' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -First 1
  if (-not $job) { Start-Sleep -Seconds 2; continue }
  $id = [IO.Path]::GetFileNameWithoutExtension($job.Name)
  $script:CurrentJobId = $id
  $script:LogLines = New-Object System.Collections.ArrayList
  $code = 1
  try {
    $spec = Get-Content $job.FullName -Raw | ConvertFrom-Json
    $steps = @($spec.actions) + @($spec.action) | Where-Object { $_ }
    Write-Host ("[{0:HH:mm:ss}] job {1}: {2}" -f (Get-Date), $id, ($steps -join ', ')) -ForegroundColor Cyan
    foreach ($a in $steps) {
      $actionName = ([string]$a).Trim()
      $actionKey = $null
      foreach ($knownAction in $Actions.Keys) {
        if ([string]::Equals([string]$knownAction, $actionName, [StringComparison]::OrdinalIgnoreCase)) { $actionKey = [string]$knownAction; break }
      }
      if (-not $actionKey) { Log "unknown action '$actionName' (known: $($Actions.Keys -join ', '))"; $code = 1; break }
      Log "=== $actionKey ==="
      $code = & $Actions[$actionKey]
      if ($code -is [array]) { $code = $code[-1] }
      if ($actionKey -in @('test', 'screenshots', 'responsive-smoke', 'responsive', 'perf')) {
        $bad = @($script:LogLines | Where-Object { $_ -match '(?i)Some tests failed|\[E\]|TimeoutException|Test timed out|RESPONSIVE_ISSUE|\bBuild failed\b|\bFailed to load\b' })
        if ($bad.Count -gt 0) { Log "TEST FAILURE DETECTED in '$a' output ($($bad.Count) matching lines)"; $code = 1 }
      }
      if ($code -ne 0 -and -not $spec.continueOnError) { break }
    }
  } catch { Log ("ERROR: " + $_.Exception.Message); $code = 1 }
  Log ("JOB RESULT: {0}" -f $(if ($code -eq 0) { 'SUCCEEDED' } else { 'FAILED' }))
  $script:LogLines | Out-File -FilePath (Join-Path $Out "$id.log") -Encoding utf8
  "$code" | Out-File -FilePath (Join-Path $Out "$id.done") -Encoding ascii
  Remove-Item $job.FullName -Force -ErrorAction SilentlyContinue
  $color = if ($code -eq 0) { 'Green' } else { 'Red' }
  Write-Host ("[{0:HH:mm:ss}] job {1} finished with code {2}" -f (Get-Date), $id, $code) -ForegroundColor $color
}

