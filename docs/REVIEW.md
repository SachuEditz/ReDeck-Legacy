# Maintainer test record — 2026-12-27

## 4.3.2 owner-tested Windows candidate

- Clean project virtual environment: Python 3.14.10, dependency check passed, obsws-python absent.
- Source tests: 81 discovered, 80 passed, one skipped due to Windows symlink permission. Earlier independent Linux source run: all 81 passed; seven installer staging tests passed on Linux.
- Portable Windows build: completed on the maintainer's Windows 11 laptop.
- All 13 owner-reported live checks passed: version display, automatic USB, existing pairing, OBS connection, scenes, microphone, sources, hotkeys, local recording start/stop, OBS reconnect, volume, music and USB reconnect.
- All nine owner-reported installed checks passed: installation, version, pairing, USB, OBS, music/audio, reconnect, desktop shortcut and startup if enabled.
- The owner supplied archive module and bundle file inventories: no obsws_python entries found, new redeck_obs_ws and websocket modules present.
- Private unsigned setup size 19,564,840 bytes; reported SHA256 812e6c61315a1981055c3e4c5ada41e1edd6deba73d9da47f6a324e290a379dc. Not included; no independent binary hash verification.
- Native client unchanged from tested 4.3. Existing 4.3.1 credential rotation and re-pairing were reported working.

## Not independently verified or not tested

- Fresh Windows machine and unpaired-device setup; drivers, onboarding and toolchain versions outside maintainer environment.
- Independent security audit and full negative/integration test coverage. Historical standalone backend entry points are unsupported.
- Runtime resource use of 4.3.2 (installer size is not RAM usage).
- Full binary redistribution compliance, executable signing, and name/trademark clearance.
- Automatic lyrics retrieval is not a feature; matching locally provided lyrics required.

The MIT license covers original code, documentation and artwork under the owner's confirmed rights. The current archive is a source-only candidate. See PUBLICATION_CHECKLIST.md before sharing and THIRD_PARTY_NOTICES.md for the distinct binary-distribution gate.
