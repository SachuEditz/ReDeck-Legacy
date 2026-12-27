# ReDeck Legacy 4.3.1 — private test update

This is a Windows-only update to the reviewed v4.3.0-beta.1 code. Native iPod sources and protocol remain unchanged; use the installed 4.3 iPod app. The executable filename remains ReDeckLegacy43.exe, but the title and backend version report 4.3.1. The build output is separate from the 4.3 build.

## Test portable first
1. Keep the previous Git tag, installed app, portable build and original installer. Extract this source into a new folder; never overwrite the old source or copy local credential files into it.
2. On the Windows development PC, exit the old companion through its tray Exit command. In PowerShell, enter this update's windows directory.
3. Run `py -m unittest discover -v` (69 tests; the Windows symlink permission test may skip).
4. Run `py .\record_versions.py` to record only declared dependency versions, then `py .\build_pcdeck.py --project .`. Use the known working Windows Python environment. Do not upgrade working dependencies blindly.
5. Start the EXE printed by the builder, keeping the _internal directory next to it. Check the title says 4.3.1. Start the USB connection using the existing key and configurations.
6. Confirm the previously paired iPod works without a new code. Test normal volume, mic, media, OBS, task and stats controls, notifications, offline clock and reconnect.
7. Only after those checks, optionally test Reset app pairing. Save your work, confirm the reset, wait for the stopped status, and press Start. Verify that the old iPod authorization fails. Open Pair iPod on Windows and enter the new six-digit code via Pair iPod on the native app. Never share the code. Confirm controls, restart and reconnect.
8. Exit the portable build. Test the installer separately after all portable checks pass; it updates the installed 4.3 app in place. Unchanged native app does not need reinstalling.

## Rollback
Exit the test companion normally and start the previous 4.3 executable, not both at once. All app settings and SSH key remain in their original local location. If Reset app pairing was used, the new credential is shared with 4.3, so re-pair if necessary. No previous API key is restored. Do not restore a deliberately revoked credential. The old installer can be kept for rollback after uninstalling a newer installed version.

## Remaining release gates
- Windows DPAPI rotation, real USB/SSH reconnect, packaged EXE, installer compilation and clean Windows onboarding have not been tested by the source reviewer.
- SSH pairing still requires verified legacy device setup. No automated driver install, SSH server change, or host-verification bypass is introduced.
- Runtime and build dependencies remain unpinned until the known-working Windows versions are collected. The version inventory helper reports direct dependency versions, not a complete lockfile.
- Verify distribution rights for Python, PyInstaller bootloader, all redistributed packages and native/tooling dependencies, branding, fonts and integrations; add exact notices for the actual packed versions. No software license has been chosen.
- No public publication or signed installer is implied.
