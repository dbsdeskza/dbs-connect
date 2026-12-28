# Building DBS Connect

No DBS Connect executable has been built yet. This PC has Visual Studio Community 2026, Python and Git, but not Rust, Flutter, LLVM or vcpkg. A Mac is needed for the macOS builds.

## Toolchain used by RustDesk 1.5.5

From the upstream GitHub workflow for 1.5.5:

- Rust 1.75 for Windows. Rust 1.81 or newer for macOS.
- Flutter 3.24.5 for Windows x64 and macOS Intel.
- Flutter 3.44.9 for Windows ARM64 and macOS Apple Silicon.
- LLVM 15.0.6
- vcpkg commit 9e593bb18ea69cc5095e012465dcd675a822ed0d (baseline 2026.07.29)
- Visual Studio with the C++ desktop workload, on Windows
- Xcode, on macOS

vcpkg packages:

Windows x64:
    vcpkg install libvpx:x64-windows-static libyuv:x64-windows-static opus:x64-windows-static aom:x64-windows-static

macOS:
    vcpkg install libvpx libyuv opus aom

Set VCPKG_ROOT to the vcpkg folder.

## Windows

From C:\code\beta\dbs-connect:

    powershell -ExecutionPolicy Bypass -File .\build-windows.ps1 -Role end-user
    powershell -ExecutionPolicy Bypass -File .\build-windows.ps1 -Role technician

Output goes to output\windows-end-user and output\windows-technician.

The script applies the role branding, then runs:

    cargo build --locked --features flutter,dbs-connect-end-user --lib --release
    flutter build windows --release

Use dbs-connect-technician for the technician build. Build one role at a time, because the branding step writes that role's name and icons into the source tree.

## macOS, Intel and Apple Silicon

On the Mac, from the dbs-connect folder:

    ./build-macos.sh end-user
    ./build-macos.sh technician

Build on an Intel Mac for the Intel app and on Apple Silicon for the arm64 app. To cross-build, set MAC_ARCH=x86_64 or MAC_ARCH=arm64.

Output goes to output/macos-<arch>-<role>.

## After the test VM exists

1. Start hbbs and hbbr on the VM. hbbs creates id_ed25519 and id_ed25519.pub in its working folder on first start.
2. In client/libs/hbb_common/src/config.rs, replace dbs-connect-server.invalid in PROD_RENDEZVOUS_SERVER with the VM address or DNS name.
3. Set the server public key from id_ed25519.pub. The key option is "key". It can be set as an override in src/dbs_connect.rs, next to the role settings, so users cannot point the app at another server. Do not put the private key id_ed25519 anywhere in the client.
4. Rebuild both roles.

## Server

The Windows server binaries are in server-release/rustdesk-server-windows-x86_64-unsigned.zip. The Linux ones are in server-release/rustdesk-server-linux-amd64.zip. Source is in server/ if you prefer to build it.
