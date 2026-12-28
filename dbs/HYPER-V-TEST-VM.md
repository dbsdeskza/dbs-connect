# Hyper-V test VM for the DBS Connect server

This VM only needs to run the open-source RustDesk server (hbbs and hbbr). It does not need the paid RustDesk server, and it should not be the paid server.

## Suggested VM

- Generation 2
- Windows Server 2022, Windows 11, or Ubuntu Server 22.04/24.04. Windows is fine for a test.
- 2 vCPU
- 4 GB RAM
- 40 GB disk
- Network: an External virtual switch if other computers, such as a Mac, must reach it. The Default Switch works if only this PC connects, but its address can change after a reboot.

Give the VM a fixed IP address, or note its address, because the clients will be pointed at it.

## Ports

Allow these on the VM firewall, inbound:

| Port | Protocol | Service |
| --- | --- | --- |
| 21115 | TCP | hbbs NAT type test |
| 21116 | TCP and UDP | hbbs ID registration and heartbeat |
| 21117 | TCP | hbbr relay |
| 21118 | TCP | hbbs websocket, optional |
| 21119 | TCP | hbbr websocket, optional |

## Windows VM setup

1. Copy server-release\rustdesk-server-windows-x86_64-unsigned.zip to the VM and extract it, for example to C:\dbs-connect-server.
2. Open a Command Prompt in that folder.
3. Start the ID server, replacing VM-ADDRESS with the VM IP or name:

       hbbs.exe -r VM-ADDRESS:21117

4. In a second Command Prompt in the same folder, start the relay:

       hbbr.exe

5. On first start, hbbs creates id_ed25519 and id_ed25519.pub in that folder. id_ed25519.pub is the public key the clients need. Keep id_ed25519 private on the VM.
6. Optional: install both as services with RustDeskServer.Setup.exe, or with NSSM, so they start with the VM.

To restrict the server to clients that have the same key, start both with -k _. That uses the key in id_ed25519.pub. It is one shared key for every DBS Connect client. It does not separate partners from each other.

## Linux VM setup

Extract rustdesk-server-linux-amd64.zip, then:

    ./hbbs -r VM-ADDRESS:21117
    ./hbbr

The key files are created in the working folder.

## What to send back

- The VM IP address or DNS name
- Confirmation that hbbs and hbbr are running
- The contents of id_ed25519.pub (the public key only, not id_ed25519)

After that, the placeholder server address in the client can be replaced and both roles can be built and tested.
