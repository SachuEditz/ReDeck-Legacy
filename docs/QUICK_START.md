# Quick start — already paired PC and iPod

This route was tested by the owner on the existing system. For a fresh machine, read FIRST_TIME_SETUP.md first.

1. Keep the original 4.2 and portable 4.3 builds as backups.
2. Exit every running PC Deck/ReDeck companion through Exit (not just close the window, which may hide it in the tray).
3. Run your locally built ReDeckLegacy432-Setup-test.exe. Choose a desktop shortcut, if desired.
4. Open the locally built ReDeck Legacy 4.3.2 companion. Keep the iPod connected and unlocked. Enable automatic USB tunnel and press Start. Verify the status says the tunnel is confirmed.
5. If the 4.3 iPod has already been paired with this Windows account, it should reconnect without a new code.
6. If it is not paired, click Pair iPod on Windows, keep the dialog open, tap Pair iPod on the 4.3 native dashboard and enter the six digits before expiration. Never share the code. The iPod retains a separate strong key in Keychain.
7. Close the PC pairing dialog after success. Test a harmless volume change. The clock still functions while disconnected.

The code expires after 90 seconds, supports five failed attempts per window, and can be used once.

## Uninstall or update

Exit the companion, then use Windows Settings > Apps > Installed apps > ReDeck Legacy 4.3 > Uninstall. The installer removes its program files and shortcuts, not the existing PCDeck user data. Reinstall the same Setup EXE. The owner reported that installation and reinstallation worked on the same paired PC, retaining connection.

The optional startup task is deliberately unavailable when the old PCDeck Run entry exists. That entry is left unchanged. If an older companion starts after reboot, exit it before launching 4.3. Never run two companions at once. The maintainer reported startup working when enabled; clean-machine startup remains unverified.

## Local lyrics

Aurora's demo verifies rendering and animations, not actual song data. Real synced lyrics require lawfully obtained matching LRC files in the existing user's LOCALAPPDATA/PCDeck/data/Lyrics folder. This release does not extract or download lyrics from streaming apps.
