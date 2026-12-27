# ReDeck Legacy 4.3.2 — Windows installer candidate

Builds a branded, unsigned, per-user setup executable using the owner's locally tested Windows 4.3.2 portable EXE and its _internal directory. It does not rebuild the companion, change the iPod or distribute any personalized data.

## Build
1. Install the official Inno Setup 6 or 7 compiler from https://jrsoftware.org/inno-setup/downloads .
2. On Windows PowerShell, from this extracted folder:
   `py -m unittest discover -v`
3. Build with a verified portable output directory (the path ending in ReDeckLegacy43, not the EXE itself):
   `py .\build_installer.py --bundle "C:\path\to\tested\ReDeck432-builds\BUILD_TIMESTAMP\ReDeckLegacy43"`

If the compiler is installed outside usual paths, specify `--iscc "C:\path\to\ISCC.exe"` explicitly. The build prints the setup path and SHA256. Do not distribute this unsigned private installer yet.

## Intended installation behavior
- Per-user install under LOCALAPPDATA/Programs/ReDeck Legacy 4.3; existing companion must be exited normally.
- Start menu, optional desktop shortcut and optional sign-in startup shortcut (hidden when an older PCDeck Run entry exists).
- No modifications to the old PCDeck Run entry and no attempts to install machine-wide drivers, OpenSSH or a native app.
- Uninstaller removes installed program files and installer-owned shortcuts, not user data/credentials or the original development builds.
- Existing paired Windows account can reuse its existing DPAPI credentials and SSH key; new-device setup remains a separate task.

## Checks
Seven synthetic Python staging tests passed in the review environment; one symlink test may skip on Windows. Inno script was reviewed against official documentation but not compiled here. The maintainer verified the 4.3.2 setup and login behavior on the existing paired PC. Clean-machine behavior remains unverified. Original project code is MIT; the installer is still private pending binary distribution review.

References:
- https://jrsoftware.org/inno-setup/documentation/topic_setup_privilegesrequired.htm
- https://jrsoftware.org/inno-setup/documentation/topic_setup_appmutex.htm
- https://jrsoftware.org/inno-setup/documentation/topic_compilercmdline.htm

The 4.3.2 installer retains the original 4.3 AppId and installation location for in-place updates. Its output is ReDeckLegacy432-Setup-test.exe. Test the new portable application before running Setup; the old installed application will be updated by Setup. Retain the original 4.3 setup separately.
