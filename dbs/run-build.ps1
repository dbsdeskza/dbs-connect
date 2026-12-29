$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$logDir = Join-Path $repoRoot "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir "build-local.log"

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " DBS Connect - Local Windows Build (end-user + technician)" -ForegroundColor Cyan
Write-Host " Log file: $logFile" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

Start-Transcript -Path $logFile -Force | Out-Null
$exitCode = 0

try {
    $env:VCPKG_ROOT = "C:\dev\vcpkg"
    $env:VCPKG_DEFAULT_HOST_TRIPLET = "x64-windows-static"
    $env:LIBCLANG_PATH = "C:\dev\LLVM\bin"

    $ffmpegHeader = "C:\dev\vcpkg\installed\x64-windows-static\include\libavutil\attributes.h"
    if (-not (Test-Path $ffmpegHeader)) {
        Write-Host "=== Step 1/2: Installing static FFmpeg via vcpkg (one-time, ~20-35 min) ===" -ForegroundColor Cyan
        & "C:\dev\vcpkg\vcpkg.exe" install --triplet x64-windows-static --x-install-root="C:\dev\vcpkg\installed"
        if ($LASTEXITCODE -ne 0) {
            throw "vcpkg install failed with exit code $LASTEXITCODE"
        }
    } else {
        Write-Host "=== Step 1/2: Static FFmpeg already installed (skipping vcpkg) ===" -ForegroundColor Green
    }

    $buildArgs = @{ Role = "both" }
    if (Test-Path (Join-Path $repoRoot "flutter\lib\generated_bridge.dart")) {
        $buildArgs.SkipBridge = $true
    }

    Write-Host ""
    Write-Host "=== Step 2/2: Building DBS Connect (end-user + technician) ===" -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "build-local.ps1") @buildArgs
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
        throw "build-local.ps1 failed with exit code $LASTEXITCODE"
    }

    Write-Host ""
    Write-Host "=== BUILD SUCCEEDED ===" -ForegroundColor Green
    Get-ChildItem (Join-Path $repoRoot "dist\*.exe") | Format-Table Name, Length, LastWriteTime -AutoSize
} catch {
    $exitCode = 1
    Write-Host ""
    Write-Host "=== BUILD FAILED: $($_.Exception.Message) ===" -ForegroundColor Red
    Write-Host "Full log saved to: $logFile" -ForegroundColor Yellow
} finally {
    Stop-Transcript | Out-Null
}

exit $exitCode
