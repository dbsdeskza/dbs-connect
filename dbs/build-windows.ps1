# Builds one DBS Connect role for Windows.
# Usage, from C:\code\beta\dbs-connect:
#   powershell -ExecutionPolicy Bypass -File .\build-windows.ps1 -Role end-user
#   powershell -ExecutionPolicy Bypass -File .\build-windows.ps1 -Role technician
# Prerequisites are listed in BUILD.md. This script does not install them.
param(
    [ValidateSet("end-user", "technician")]
    [string]$Role = "end-user"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$client = Split-Path -Parent $root
$feature = if ($Role -eq "technician") { "dbs-connect-technician" } else { "dbs-connect-end-user" }
$outName = if ($Role -eq "technician") { "DBSConnectTechnician" } else { "DBSConnect" }

foreach ($tool in @("cargo", "flutter", "python")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "$tool is not installed. See BUILD.md."
    }
}
if (-not $env:VCPKG_ROOT) { throw "VCPKG_ROOT is not set. See BUILD.md." }

python (Join-Path $root "apply_branding.py") $Role
if ($LASTEXITCODE -ne 0) { throw "Branding failed." }

Push-Location $client
try {
    cargo build --locked --features "flutter,$feature" --lib --release
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed." }
    Push-Location flutter
    try {
        flutter build windows --release
        if ($LASTEXITCODE -ne 0) { throw "flutter build windows failed." }
    } finally { Pop-Location }
} finally { Pop-Location }

$bundle = Join-Path $client "flutter\build\windows\x64\runner\Release"
if (-not (Test-Path $bundle)) {
    $bundle = Join-Path $client "flutter\build\windows\arm64\runner\Release"
}
$dest = Join-Path $root "output\windows-$Role"
if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item -Recurse -Force (Join-Path $bundle "*") $dest
Write-Host "Built $outName ($Role) into $dest"
