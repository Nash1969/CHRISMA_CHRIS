<#
  CHRISMA CHRIS: build the signed RELEASE APK (run this yourself).

  Requires:
    - D:\CHRISMA_CHRIS_SIGNING\chrisma-release.jks   (from create-keystore.ps1)
    - D:\CHRISMA_CHRIS\app\env\prod.json             (Supabase URL + ANON key [+ Firebase client values])
  The password is read with a hidden prompt and given ONLY to this build process through environment variables
  that are removed afterwards. It is never written to disk, the log, git or any package.

  Output: D:\CHRISMA_CHRIS\releases\CHRISMA_CHRIS_v1.0.0.apk  + .sha256 + release-build.log + signature check.

  Run:  powershell -ExecutionPolicy Bypass -File D:\CHRISMA_CHRIS\scripts\build-release.ps1
#>
$ErrorActionPreference = 'Stop'
$Root = 'D:\CHRISMA_CHRIS'; $App = Join-Path $Root 'app'; $Rel = Join-Path $Root 'releases'
$jks = 'D:\CHRISMA_CHRIS_SIGNING\chrisma-release.jks'
$prod = Join-Path $App 'env\prod.json'
$version = '1.0.0'
New-Item -ItemType Directory -Force -Path $Rel | Out-Null
$log = Join-Path $Rel 'release-build.log'

if (-not (Test-Path $jks)) { Write-Host "Missing keystore $jks. Run create-keystore.ps1 first." -ForegroundColor Red; exit 1 }
if (-not (Test-Path $prod)) { Write-Host "Missing $prod (production Supabase URL + anon key). A release build must not run without a backend." -ForegroundColor Red; exit 1 }
$cfg = Get-Content $prod -Raw | ConvertFrom-Json
if (-not $cfg.SUPABASE_URL -or -not ($cfg.SUPABASE_PUBLISHABLE_KEY -or $cfg.SUPABASE_ANON_KEY)) { Write-Host 'prod.json needs SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY.' -ForegroundColor Red; exit 1 }
if ((Get-Content $prod -Raw) -match 'service_role|sb_secret_') { Write-Host 'prod.json appears to contain a SECRET key. Use the publishable key only.' -ForegroundColor Red; exit 1 }

$secure = Read-Host -AsSecureString 'Keystore password (hidden)'
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $env:CHRISMA_KEYSTORE = $jks
  $env:CHRISMA_KEY_ALIAS = 'chrisma'
  $env:CHRISMA_KEYSTORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
  "Release build started $(Get-Date -Format o)" | Out-File $log -Encoding utf8
  Push-Location $App
  & flutter build apk --release --dart-define-from-file=env\prod.json 2>&1 | Tee-Object -FilePath $log -Append
  $code = $LASTEXITCODE
  Pop-Location
} finally {
  Remove-Item Env:\CHRISMA_KEYSTORE_PASSWORD -ErrorAction SilentlyContinue
  Remove-Item Env:\CHRISMA_KEYSTORE -ErrorAction SilentlyContinue
  Remove-Item Env:\CHRISMA_KEY_ALIAS -ErrorAction SilentlyContinue
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}
if ($code -ne 0) { Write-Host 'Build failed. See releases\release-build.log' -ForegroundColor Red; exit 1 }

$apk = Join-Path $App 'build\app\outputs\flutter-apk\app-release.apk'
$dest = Join-Path $Rel "CHRISMA_CHRIS_v$version.apk"
Copy-Item $apk $dest -Force
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { 'C:\Android\Sdk' }
$apksigner = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory | Sort-Object Name -Descending | Select-Object -First 1 | ForEach-Object { Join-Path $_.FullName 'apksigner.bat' }
"`n=== apksigner verify ===" | Out-File $log -Append -Encoding utf8
& $apksigner verify --verbose --print-certs $dest 2>&1 | Tee-Object -FilePath $log -Append
$hash = (Get-FileHash $dest -Algorithm SHA256).Hash.ToLower()
"$hash  CHRISMA_CHRIS_v$version.apk" | Out-File (Join-Path $Rel "CHRISMA_CHRIS_v$version.apk.sha256") -Encoding ascii
"`nSHA-256 $hash" | Out-File $log -Append -Encoding utf8
Write-Host ''
Write-Host "Signed release: $dest" -ForegroundColor Green
Write-Host "SHA-256: $hash" -ForegroundColor Green
