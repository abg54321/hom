param(
  [Parameter(Mandatory = $true)]
  [string]$BackendUrl
)

if (-not ($BackendUrl -match '^https://')) {
  Write-Error "BACKEND_URL must start with https://"
  exit 1
}

if (-not (Test-Path "e:\h\android\key.properties")) {
  Write-Error "android/key.properties is missing. See android/KEYSTORE_SETUP.md."
  exit 1
}

if (Test-Path "C:\Program Files\Android\Android Studio\jbr") {
  $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
}

New-Item -ItemType Directory -Force -Path "e:\h\build\symbols" | Out-Null

Set-Location "e:\h"
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --dart-define="BACKEND_URL=$BackendUrl"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define="BACKEND_URL=$BackendUrl"
exit $LASTEXITCODE
