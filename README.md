# ReDeck Legacy

<img src="artwork/ReDeck_Transparent.png" width="140" alt="ReDeck Legacy logo">

**Give an old iPod a useful second life.**

A wired Windows control deck and offline desk clock for the fourth-generation iPod touch. ReDeck Legacy is an independent hobby project by SachuEditz.

**Version 4.3.2 beta · Source-only release candidate · MIT**

The Windows companion and iPod app were built and tested together by the maintainer. This is an early development release for experienced users, not a verified turnkey installation. No Windows EXE, installer, IPA, Apple SDK, private configuration, or music files are included. A public binary release is not yet cleared.

## What it does

- USB-connected PC controls through an existing authenticated local SSH tunnel, plus six-digit app pairing.
- Master and per-app audio mixer, microphone and brightness controls.
- Now playing, artwork and application-dependent playback and queue controls for Apple Music and Spotify.
- OBS Studio scene switching, audio, sources, hotkeys, recording and output controls.
- Windows application shortcuts, window management and PC performance monitoring, including AMD and NVIDIA GPUs.
- Animated Aurora lyrics for matching local LRC files supplied by the user; no lyrics retrieval.
- Offline 12-hour desk clock, themes and fonts, portrait and landscape layouts.
- Windows tray companion, notifications and automatic USB reconnection.

## Supported test configuration

| Component | Maintainer-tested configuration |
|---|---|
| iPod | iPod touch 4, iOS 6.1.6, armv7; existing authorized native app installation and SSH setup |
| Windows | Windows 11, Python 3.14.10, compatible Apple USB support and Windows OpenSSH client |
| Native build | Theos with iPhoneOS 9.2 SDK in Ubuntu; minimum deployment iOS 6.1 |
| Connection | Local loopback HTTP over an authenticated USB SSH tunnel; no LAN exposure |
| OBS | OBS Studio WebSocket v5, optional local integration |

Other devices, clean machines and fresh-device onboarding are not verified. Streaming services may still need their own internet connection and account.

## Get started

1. Read [first-time setup and prerequisites](docs/FIRST_TIME_SETUP.md) and [security limitations](SECURITY.md).
2. Follow [build from source](docs/BUILD.md) for the Windows companion and the separate native client.
3. See [quick start for an already paired setup](docs/QUICK_START.md) and the [4.3.2 update/rollback guide](docs/UPDATE_432.md).
4. The [local installer builder](installer/README.md) is provided for development testing, not a downloadable public installer.

Do not run historical backend files as standalone services: they are retained as implementation dependencies and diagnostics, not supported entry points. Use the documented companion only.

## Project layout

| Directory | Purpose |
|---|---|
| `ios/` | Native Objective-C application |
| `windows/` | Companion, USB relay, PC controls, integration adapters and tests |
| `installer/` | Local Inno Setup builder and tests |
| `artwork/` | Original ReDeck branding |
| `docs/` | Setup, development, release and dependency information |
| `third_party/` | Collected license reference texts, not dependency binaries |
| `tools/` | Local development and review helpers |

## Status and contributions

Read the [changelog](CHANGELOG.md), [test record](docs/REVIEW.md), and [contributing guide](CONTRIBUTING.md). Bugs are welcome once the repository is public; do not post credentials, private keys, pairing codes, personal logs or media. For security concerns follow [SECURITY.md](SECURITY.md).

The code remains experimental. Use only on devices and computers you own or are authorized to control. The legacy transport requires special care. Keep it local; never expose control endpoints to the LAN or internet.

## License

Original ReDeck source, documentation and project artwork are licensed under [MIT](LICENSE), copyright 2026 SachuEditz. Third-party material retains its own terms; see [third-party notices](THIRD_PARTY_NOTICES.md). No third-party trademarks, SDKs, apps, service access or music rights are granted. ReDeck is not affiliated with Apple, Spotify, OBS, Microsoft or hardware vendors.
