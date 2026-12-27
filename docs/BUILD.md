# 4.3.2 local development build and test

Keep working 4.2/4.3 builds. 4.3.2 uses the same USB ports and mutex, so exit the old companion before launching the test EXE. Only one companion may run at once.

## Windows
From PowerShell, in this package's windows directory:
```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-lock.txt
.\.venv\Scripts\python.exe -m pip check
.\.venv\Scripts\python.exe -m unittest discover -v
.\.venv\Scripts\python.exe .\build_pcdeck.py --project .
```

Expect 81 Windows source tests, with one possible Windows symlink privilege skip. The builder creates ReDeck432-builds with the ReDeckLegacy43 executable and its _internal directory. Keep the two together. Use the owner-tested lock in a fresh virtual environment and verify on your machine. Existing OBS and Spotify config, SSH key, 4.3 DPAPI token and companion settings are reused. No native rebuild is needed for the Windows-only update. Startup registration is optional in the local installer.

## Native
Transfer the ios directory into the existing Theos Ubuntu build environment. Build in a new local folder:
```bash
export THEOS="$HOME/theos"
make
python3 package_ipa.py
```

The package check requires the signing entitlement application-identifier and Keychain access group to be com.pcdeck.redecklegacy43. The app package is ReDeckLegacy43.app, distinct from 4.2. IPA filename: ReDeckLegacy-v4.3-test.ipa. Install on the owner's personal device as a separate app using the established workflow. No new USB/SSH pairing is required on the existing device.

## Pairing
1. Start the 4.3 companion and wait for confirmed automatic USB tunnel.
2. Tap Pair iPod on the PC. A private six-digit code appears; keep the dialog open.
3. On the 4.3 iPod dashboard, tap Pair iPod, enter the code, and tap Pair.
4. Upon success the one-use code is consumed. The iPod saves the full random credential in its Keychain. Close the PC dialog to cancel any outstanding code.
5. Restart the iPod app and reconnect USB to confirm persistence.

A failed claim never performs a normal PC action. A wrong, expired or used code is rejected; five failed claims exhaust the window. Open a new code for another attempt. Do not share screenshots of the code. Test 4.2 and 4.1 are rejected by the new backend (their keys differ). Use harmless actions and return to the stable companion by exiting the test one.

## Known limitations
New-user drivers, initial SSH setup and independent security audit remain undone. The owner-built installer worked on the already paired development PC. The underlying app uses loopback HTTP over the existing SSH transport, not TLS. The owner verified the 4.3 build and six-digit pair UI; full clean-device regression remains pending. Lyrics demo works on 4.2; real lyrics need matching lawfully obtained LRC files. No download of copyrighted lyrics is included.
