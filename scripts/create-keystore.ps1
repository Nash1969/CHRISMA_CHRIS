<#
  CHRISMA CHRIS: create the RELEASE signing key (run this yourself, once).

  - The keystore is created OUTSIDE the project:  D:\CHRISMA_CHRIS_SIGNING\chrisma-release.jks
    so it is never committed, zipped or synced.
  - keytool asks for the password itself (typing is hidden). Nothing here stores or logs it.
  - Keep a backup of the .jks file and the password somewhere safe (password manager). If either is lost,
    future updates of the app cannot be signed with the same key.

  Run:  powershell -ExecutionPolicy Bypass -File D:\CHRISMA_CHRIS\scripts\create-keystore.ps1
#>
$ErrorActionPreference = 'Stop'
$dir = 'D:\CHRISMA_CHRIS_SIGNING'
$jks = Join-Path $dir 'chrisma-release.jks'
if (Test-Path $jks) { Write-Host "A keystore already exists at $jks. Not overwriting it." -ForegroundColor Yellow; exit 1 }
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
if (-not (Test-Path $keytool)) { $keytool = 'keytool' }

Write-Host ''
Write-Host 'You will be asked to choose a keystore password (at least 8 characters) and type it twice.' -ForegroundColor Cyan
Write-Host 'The same password protects the key. Write it down safely; it is not saved anywhere by this script.' -ForegroundColor Cyan
Write-Host ''
& $keytool -genkeypair -v -storetype PKCS12 -keystore $jks -alias chrisma -keyalg RSA -keysize 4096 -validity 10000 `
  -dname 'CN=CHRISMA CHRIS, OU=Mobile, O=CHRISMA CHRIS, L=Chennai, ST=Tamil Nadu, C=IN'
if ($LASTEXITCODE -ne 0) { Write-Host 'keytool failed; nothing was created.' -ForegroundColor Red; exit 1 }

Write-Host ''
Write-Host 'Certificate fingerprint (safe to share; needed later for app links / Play):' -ForegroundColor Green
& $keytool -list -v -keystore $jks -alias chrisma | Select-String 'SHA256:' | ForEach-Object { $_.Line.Trim() } |
  Tee-Object -FilePath (Join-Path $dir 'certificate-sha256.txt')
Write-Host ''
Write-Host "Done. Keystore: $jks" -ForegroundColor Green
Write-Host 'Back it up now (USB drive or password manager attachment).'
