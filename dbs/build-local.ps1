# Builds DBS Connect for Windows locally, both roles or one.
# Usage (from repo root):
#   powershell -ExecutionPolicy Bypass -File dbs\build-local.ps1 [-Role end-user|technician|both] [-SkipBridge]
# Prerequisites (one-time): Rust 1.75, Flutter 3.24.5 at C:\dev\flutter,
# Flutter 3.22.3 at C:\dev\flutter-3.22, LLVM 15 at C:\dev\LLVM,
# vcpkg at C:\dev\vcpkg with codecs installed. See dbs\BUILD.md.
param(
    [ValidateSet("end-user", "technician", "both")]
    [string]$Role = "both",
    [switch]$SkipBridge
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$client = Split-Path -Parent $root
if (-not (Test-Path (Join-Path $client "build.py"))) { throw "Run from the dbs-connect repo checkout." }

$flutter324 = "C:\dev\flutter\bin"
$flutter322 = "C:\dev\flutter-3.22\bin"
$env:LIBCLANG_PATH = "C:\dev\LLVM\bin"
$env:VCPKG_ROOT = "C:\dev\vcpkg"
$env:VCPKG_DEFAULT_HOST_TRIPLET = "x64-windows-static"
$env:PATH = "$env:USERPROFILE\.cargo\bin;$flutter324;$env:PATH"
if (-not (Test-Path "$env:VCPKG_ROOT\installed\x64-windows-static\lib")) {
    throw "vcpkg codecs not installed. Run: vcpkg install libvpx:x64-windows-static libyuv:x64-windows-static opus:x64-windows-static aom:x64-windows-static"
}

function Invoke-Step($name, [scriptblock]$block) {
    Write-Host ""
    Write-Host "=== $name ===" -ForegroundColor Cyan
    & $block
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "$name failed (exit $LASTEXITCODE)" }
}

# ---------- one-time prep: flutter rust bridge codegen ----------
if (-not $SkipBridge) {
    Invoke-Step "flutter_rust_bridge codegen" {
        Push-Location $client
        try {
            # Flutter 3.22.3: extended_text 14 needs newer Dart, downgrade for resolution.
            (Get-Content flutter\pubspec.yaml -Raw) -replace 'extended_text: 14\.0\.0', 'extended_text: 13.0.0' | Set-Content flutter\pubspec.yaml -NoNewline
            git apply .github/patches/flutter_3.22_bridge_pubspec.lock.diff
            $env:PATH = "$flutter322;$env:USERPROFILE\.cargo\bin;$env:PATH"
            Push-Location flutter
            flutter pub get --enforce-lockfile
            if ($LASTEXITCODE -ne 0) { Pop-Location; throw "pub get (3.22) failed" }
            Pop-Location
            flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs --dart-output ./flutter/lib/generated_bridge.dart --c-output ./flutter/macos/Runner/bridge_generated.h
            if ($LASTEXITCODE -ne 0) { throw "codegen failed" }
            Copy-Item ./flutter/macos/Runner/bridge_generated.h ./flutter/ios/Runner/bridge_generated.h -Force
            git checkout -- flutter/pubspec.yaml flutter/pubspec.lock
            $env:PATH = "$flutter324;$env:USERPROFILE\.cargo\bin;" + (($env:PATH -split ';' | Where-Object { $_ -notmatch 'flutter' }) -join ';')
        } finally { Pop-Location }
    }
}

# ---------- one-time prep: custom engine + dropdown patch ----------
$engineStamp = "C:\dev\tools\.engine-installed"
if (-not (Test-Path $engineStamp)) {
    Invoke-Step "custom flutter engine" {
        if (-not (Test-Path C:\dev\tools\windows-x64-release.zip)) {
            Invoke-WebRequest -Uri https://github.com/rustdesk/engine/releases/download/main/windows-x64-release.zip -OutFile C:\dev\tools\windows-x64-release.zip
        }
        if ((Get-FileHash C:\dev\tools\windows-x64-release.zip -Algorithm SHA256).Hash -ne 'ec8cabf36ee4ff24c8d98de25b00e70781eb03876265aee84d0fe554a110036e') { throw 'engine zip SHA-256 mismatch' }
        Expand-Archive -Path C:\dev\tools\windows-x64-release.zip -DestinationPath C:\dev\tools\engine-x -Force
        Copy-Item -Force -Recurse C:\dev\tools\engine-x\* "C:\dev\flutter\bin\cache\artifacts\engine\windows-x64-release\"
        New-Item -ItemType File -Force $engineStamp | Out-Null
    }
}
$patchStamp = "C:\dev\tools\.dropdown-patched"
if (-not (Test-Path $patchStamp)) {
    Invoke-Step "flutter dropdown patch" {
        Copy-Item (Join-Path $client ".github\patches\flutter_3.24.4_dropdown_menu_enableFilter.diff") C:\dev\flutter\
        Push-Location C:\dev\flutter
        try {
            git apply flutter_3.24.4_dropdown_menu_enableFilter.diff
            if ($LASTEXITCODE -ne 0) { throw "git apply dropdown patch failed" }
        } finally { Pop-Location }
        New-Item -ItemType File -Force $patchStamp | Out-Null
    }
}

# ---------- pub get for build ----------
Invoke-Step "flutter pub get" {
    Push-Location (Join-Path $client "flutter")
    try {
        flutter pub get --enforce-lockfile
        if ($LASTEXITCODE -ne 0) { throw "pub get failed" }
    } finally { Pop-Location }
}

# ---------- usbmmidd driver files ----------
Invoke-Step "usbmmidd drivers" {
    Push-Location $client
    try {
        if (-not (Test-Path C:\dev\tools\usbmmidd_v2.zip)) {
            Invoke-WebRequest -Uri https://github.com/rustdesk-org/rdev/releases/download/usbmmidd_v2/usbmmidd_v2.zip -OutFile C:\dev\tools\usbmmidd_v2.zip
        }
        if ((Get-FileHash C:\dev\tools\usbmmidd_v2.zip -Algorithm SHA256).Hash -ne '629b51e9944762bae73948171c65d09a79595cf4c771a82ebc003fbba5b24f51') { throw 'usbmmidd zip SHA-256 mismatch' }
    } finally { Pop-Location }
}

$roles = if ($Role -eq "both") { @("end-user", "technician") } else { @($Role) }
foreach ($r in $roles) {
    $feature = if ($r -eq "technician") { "dbs-connect-technician" } else { "dbs-connect-end-user" }
    $outName = if ($r -eq "technician") { "DBSConnectTechnician" } else { "DBSConnect" }

    Invoke-Step "branding ($r)" {
        python (Join-Path $root "apply_branding.py") $r
        if ($LASTEXITCODE -ne 0) { throw "branding failed" }
    }

    Invoke-Step "rustdesk build ($r)" {
        Push-Location $client
        try {
            if (Test-Path ./flutter/build/windows) { Remove-Item -Recurse -Force ./flutter/build/windows }
            $env:DBS_CONNECT_FEATURE = $feature
            python ./build.py --portable --flutter --skip-portable-pack --hwcodec --vram
            if ($LASTEXITCODE -ne 0) { throw "build.py failed" }
            if (Test-Path ./dbsconnect-build) { Remove-Item -Recurse -Force ./dbsconnect-build }
            Move-Item ./flutter/build/windows/x64/runner/Release ./dbsconnect-build
            # virtual display driver files, as upstream
            Expand-Archive -Path C:\dev\tools\usbmmidd_v2.zip -DestinationPath . -Force
            Remove-Item -Path usbmmidd_v2\Win32 -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path "usbmmidd_v2\deviceinstaller64.exe", "usbmmidd_v2\deviceinstaller.exe", "usbmmidd_v2\usbmmidd.bat" -Force -ErrorAction SilentlyContinue
            if (Test-Path ./dbsconnect-build/usbmmidd_v2) { Remove-Item -Recurse -Force ./dbsconnect-build/usbmmidd_v2 }
            Move-Item ./usbmmidd_v2 ./dbsconnect-build
        } finally { Pop-Location }
    }

    Invoke-Step "portable packer ($r)" {
        Push-Location $client
        try {
            $runnerRes = Get-ChildItem -Recurse -Filter Runner.res -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($runnerRes) { Copy-Item $runnerRes.FullName ./libs/portable/Runner.res -Force }
            git checkout -- res/manifest.xml
            (Get-Content res/manifest.xml) | Where-Object { $_ -notmatch 'dpiAware' } | Set-Content res/manifest.xml
            Push-Location ./libs/portable
            try {
                pip3 install -q -r requirements.txt
                $exeName = (Get-ChildItem ../../dbsconnect-build/*.exe | Select-Object -First 1).Name
                Write-Host "packing with entry exe: $exeName"
                python ./generate.py -f ../../dbsconnect-build/ -o . -e "../../dbsconnect-build/$exeName"
                if ($LASTEXITCODE -ne 0) { throw "generate.py failed" }
            } finally { Pop-Location }
            New-Item -ItemType Directory -Force ./dist | Out-Null
            Move-Item ./target/release/rustdesk-portable-packer.exe "./dist/${outName}-unsigned-x86_64.exe" -Force
            Write-Host "output: dist/${outName}-unsigned-x86_64.exe"
        } finally { Pop-Location }
    }
}
Write-Host ""
Write-Host "Build complete. Executables in $client\dist" -ForegroundColor Green
