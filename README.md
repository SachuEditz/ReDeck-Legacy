# ReDeck Legacy

<img src="artwork/ReDeck_Transparent.png" alt="ReDeck Legacy brand mark" width="140">

**Give an old iPod a useful second life.** ReDeck Legacy is a wired Windows control panel and offline desk clock created for the fourth-generation iPod touch.

**4.3.1 private Windows test update — not a public release.** The unchanged 4.3 native app and prior Windows version are owner-tested. This update is source-tested, with packaged Windows and device regression pending. The companion and native application are implemented, the owner built and installed both, and the Windows installer was compiled and tested on the existing paired PC. This is a source snapshot; no private credentials, SDKs, executables, installed streaming extensions, or copyrighted lyrics are included.

## Features

- USB connection with secure six-digit initial pairing and remembered credential.
- Master and per-app audio mixing, microphone, display brightness and supported media controls.
- Apple Music and Spotify playback, application-dependent advanced controls and queue features.
- OBS control, application launcher, task manager and PC performance dashboard with NVIDIA/AMD GPU monitoring.
- Offline 12-hour full-screen clock with multiple themes and fonts.
- Aurora animated timed-lyrics display for matching locally supplied LRC files. No automatic lyrics retrieval.
- Windows companion, system tray, notifications, automatic reconnect and locally built per-user installer.

## Compatibility

| Component | Verified configuration |
|---|---|
| Device | iPod touch 4, iOS 6.1.6, armv7, already configured for native app installation and SSH |
| Host | Windows 11, existing compatible Apple USB support and Windows OpenSSH client |
| Development | Python 3.14, PyInstaller, Inno Setup; Ubuntu VM with Theos and iPhoneOS 9.2 SDK |
| Connectivity | USB, local loopback HTTP through an existing authenticated SSH tunnel; offline clock does not require PC |

No claim of compatibility with other devices or a fresh Windows profile. Internet-dependent media streaming remains dependent on the music service. The application is not affiliated with Apple, Spotify, OBS or Lenovo.

## Start here

- [4.3.1 update and rollback checklist](docs/UPDATE_431.md)
- [Quick start for a previously paired machine](docs/QUICK_START.md)
- [First-time setup requirements and diagnostics](docs/FIRST_TIME_SETUP.md)
- [Build from source](docs/BUILD.md)
- [Installer builder](installer/README.md)
- [Verified milestone and release checklist](docs/REVIEW.md)
- [Security boundaries and limitations](SECURITY.md)

## Repository structure

- `ios/`: Objective-C app, app-specific signing entitlement, Theos build and IPA packaging.
- `windows/`: Python companion, backend, USB relay, optional Spotify bridge template, tests and dependencies.
- `installer/`: per-user Inno Setup script, builder and staging tests.
- `artwork/`: original project branding.
- `tools/`: local private build collection script; never uploads anything.
- `docs/`: installation and development notes.

## Release policy

The owner has not chosen a license or authorized public distribution. Keep this source and local binaries private. Before publication, complete the remaining security and clean-device setup checks, verify distribution rights and decide on a software license.
