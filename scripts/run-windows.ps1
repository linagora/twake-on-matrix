# Builds and runs Twake Chat on Windows.
#
# Usage (from the repository root, in PowerShell):
#   .\scripts\run-windows.ps1            # debug, with hot reload
#   .\scripts\run-windows.ps1 -Release   # release build, then launch it
#
# Requirements (see README, "Windows"):
#   - Flutter of the version in .fvmrc, on the PATH or installed with fvm
#   - Visual Studio 2022 with "Desktop development with C++"
#   - Rust (vodozemac): https://rustup.rs
#   - NASM (BoringSSL of package:webcrypto): winget install NASM.NASM
param(
  [switch]$Release
)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$wanted = (Get-Content .fvmrc | ConvertFrom-Json).flutter

# Flutter: the fvm copy of the pinned version first, then the PATH.
$fvmFlutter = Join-Path $env:USERPROFILE "fvm\versions\$wanted\bin"
if (Test-Path (Join-Path $fvmFlutter 'flutter.bat')) {
  $env:PATH = "$fvmFlutter;$env:PATH"
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw "Flutter $wanted not found. Install it (fvm install $wanted) or add it to the PATH."
}

# NASM: the winget package installs it without adding it to the PATH.
if (-not (Get-Command nasm -ErrorAction SilentlyContinue)) {
  foreach ($dir in @("$env:LOCALAPPDATA\bin\NASM", "$env:ProgramFiles\NASM")) {
    if (Test-Path (Join-Path $dir 'nasm.exe')) { $env:PATH = "$dir;$env:PATH"; break }
  }
}
if (-not (Get-Command nasm -ErrorAction SilentlyContinue)) {
  throw 'NASM not found: install it with "winget install NASM.NASM".'
}

# Rust: flutter_vodozemac builds its library with cargo.
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
  $cargoBin = Join-Path $env:USERPROFILE '.cargo\bin'
  if (Test-Path (Join-Path $cargoBin 'cargo.exe')) { $env:PATH = "$cargoBin;$env:PATH" }
  else { throw 'Rust not found: install it from https://rustup.rs.' }
}

if (-not (Test-Path config.json)) {
  Copy-Item config.sample.json config.json
}

flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The generated sources (*.g.dart, *.freezed.dart, ...) are not committed: run
# every time, the build is incremental and a pull may have made them stale.
dart run build_runner build --delete-conflicting-outputs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Sentry is configured at build time, as on the mobile builds.
$defines = @()
foreach ($name in 'SENTRY_DSN', 'SENTRY_ENVIRONMENT') {
  $value = [Environment]::GetEnvironmentVariable($name)
  if ($value) { $defines += "--dart-define=$name=$value" }
}

if ($Release) {
  flutter build windows --release @defines
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  $arch = if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') { 'arm64' } else { 'x64' }
  & ".\build\windows\$arch\runner\Release\Twake Chat.exe"
} else {
  flutter run -d windows @defines
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
