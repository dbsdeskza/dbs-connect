# DBS Connect

New remote-support app built from the open-source RustDesk client. It is separate from the existing RustDesk free and premium options, and from the paid RustDesk server.

## Layout

- client/ — RustDesk client source 1.5.5, with the DBS Connect changes
- server/ — RustDesk open-source server source 1.1.16
- server-release/ — official open-source server binaries 1.1.16 for Windows and Linux
- branding/ — placeholder DBS Connect icons for the end-user and technician builds
- apply_branding.py — applies the display name, executable name, bundle id and icons for one role
- build-windows.ps1, build-macos.sh — build one role
- BUILD.md — toolchain and build steps
- HYPER-V-TEST-VM.md — instructions for the test VM
- VERSIONS.md — versions downloaded

## Two builds

| Role | App name | Windows exe | macOS app | Behaviour |
| --- | --- | --- | --- | --- |
| End user | DBS Connect | DBSConnect.exe | DBS Connect.app | Incoming connections only. The person at the computer must click Accept. |
| Technician | DBS Connect Technician | DBSConnectTechnician.exe | DBS Connect Technician.app | Outgoing connections only. Can start a session to an end-user ID. |

The role is fixed at compile time with a cargo feature, so the end-user build cannot be switched to outgoing by a setting.

The two apps use different names, so they keep separate settings and can be installed side by side. They also use their own bundle ids and URL scheme, so they do not take over an installed RustDesk.

## Server address

No DBS Connect server address or key is baked in. Until the test VM exists, the compiled default ID server is the placeholder dbs-connect-server.invalid, which does not resolve. This stops a build from falling back to the public RustDesk servers.

When the VM is ready, replace that placeholder in client/libs/hbb_common/src/config.rs (PROD_RENDEZVOUS_SERVER) with the VM address, and set the server public key. See BUILD.md.

## Licence

RustDesk is AGPL-3.0. If a modified DBS Connect client is distributed, the people who receive it can ask for the source of that modified client. Keep this source with the builds.
