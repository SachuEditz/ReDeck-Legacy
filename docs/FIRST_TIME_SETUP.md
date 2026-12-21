# First-time setup — development checklist, not a verified turnkey procedure

The Windows installer installs the companion and its bundled runtime only. It deliberately does not install drivers, modify system SSH settings, jailbreak a device, or install the iPod application. The owner verified it on an already configured PC and device. Do not advertise the following as a tested clean-machine installation.

## Requirements

- An owned, authorized iPod touch 4 with iOS 6.1.6, already configured for native app installation and SSH access; a known device password and independently verified SSH host identity.
- Windows 11 and compatible Apple USB support; a USB data cable, not a charge-only cable. Obtain drivers from official Apple sources. Current Apple Devices instructions concern newer iPhones/iPads and do not establish iPod touch 4 compatibility.
- Windows OpenSSH Client (not a Windows SSH server). Use the official Microsoft Windows optional-feature documentation for installation.
- A separate legitimate Theos/SDK build environment if building the iPod app yourself. The source bundle does not distribute the Apple SDK.
- Optional OBS WebSocket settings and optional Spotify bridge preparation. Apple Music does not require Spotify pairing to start ReDeck.

## Verification before pairing

Use PowerShell on Windows:
```powershell
Get-Command ssh.exe,scp.exe
Get-PnpDevice -PresentOnly | Where-Object {
    $_.FriendlyName -match "Apple|iPod|iPhone"
} | Format-Table Status,FriendlyName -AutoSize
Get-NetTCPConnection -LocalPort 27015 -State Listen -ErrorAction SilentlyContinue
```

ReDeck's existing relay expects the compatible Apple USB service on local port 27015 and exactly one connected Apple USB device. Do not open any ports on the network, disable security settings or use unofficial driver downloads to force compatibility. If the device is not recognized, stop and troubleshoot USB support separately.

## Existing initial SSH development workflow

Start the companion with automatic USB tunneling disabled, which allows the relay to run without a dedicated key. Only proceed when the local relay is ready and the host key identity has been independently verified. The existing owner workflow used the dedicated key helper at `windows/pair_pcdeck.ps1` through authorized access to their own iPod; it requires Windows OpenSSH and the existing device SSH password. The helper appends a public key after verifying the SSH host, restricts the private file permissions and disables interactive/agent/X11/PTY use for that key, but it does not fully restrict TCP forwarding destinations. Its legacy RSA compatibility exception is confined to the dedicated loopback connection. Never discard host-key warnings, share the private key, weaken global SSH configuration or bypass an execution-policy restriction without an authorized administrator reviewing it.

The first-time helper is included as source for development review, not automatically invoked by the installer. After authorized SSH pairing is verified, stop the relay, re-enable automatic tunnel, start again and confirm the connection. Build/install the separate native 4.3 app using docs/BUILD.md, then perform the six-digit application-level pairing in docs/QUICK_START.md. The SSH key and six-digit application pairing serve different functions.

## Diagnostics

| Symptom | Check |
|---|---|
| No USB Apple device | Cable, unlocked device, official compatible USB drivers, exactly one Apple USB device |
| Port occupied | Exit older ReDeck/PC Deck companions via tray; do not terminate unknown processes |
| SSH host identity changed | Stop and independently verify device identity; do not bypass host checking |
| USB connected, Pair iPod still showing | Open a new six-digit code, keep the Windows dialog open; confirm app is 4.3 |
| Pairing not saved | Native Keychain entitlement identity must match the 4.3 bundle; do not fall back to plaintext storage |
| Reconnect delay | Wait for the companion to report tunnel confirmation; note whether manual Retry is required |
| No real lyrics | Matching local LRC is required; demo is animations only |
| OBS disconnected | Check authorized local OBS WebSocket configuration and credentials |
| Spotify queue unavailable | Check optional locally configured bridge; use media session controls where supported |

Useful read-only connection check:
```powershell
Get-NetTCPConnection -LocalPort 2222,18780,18781 -State Listen -ErrorAction SilentlyContinue |
Select-Object LocalAddress,LocalPort,OwningProcess
```

Never include pairing codes, installed extension files, private keys, credentials or private diagnostic logs in a public issue or repository.

Official references:
- Apple device recognition troubleshooting: https://support.apple.com/en-in/108643
- Windows OpenSSH setup: https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse
