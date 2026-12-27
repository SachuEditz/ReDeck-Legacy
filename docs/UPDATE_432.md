# 4.3.2 OBS dependency replacement and local update

Do not overwrite the installed 4.3.1 companion or re-pair the iPod. No native rebuild is required. The Windows companion executable name, mutex, settings and installer AppId are unchanged.

1. Extract this archive into a fresh folder. In its windows directory run:
   ```powershell
   py -m venv .venv
   .\.venv\Scripts\python.exe -m pip install -r requirements-lock.txt
   .\.venv\Scripts\python.exe -m pip check
   .\.venv\Scripts\python.exe -m unittest discover -v
   .\.venv\Scripts\python.exe -m pip show obsws-python
   ```
   Expect 81 tests, possibly one symlink skip. The last command should report package not found.
2. Only after tests pass, build using `.\.venv\Scripts\python.exe .\build_pcdeck.py --project .`. Do not build from the old environment.
3. Exit the installed companion completely. Open the new portable executable under ReDeck432-builds with its _internal folder intact. Existing pairing and settings should persist.
4. Test OBS closed/open, scene switches, source visibility, microphone mute, readback, stats, hotkeys (only a known safe hotkey), and reconnect after OBS restarts. Test record start/stop only if desired; do not start a live stream for a test. Confirm that failed commands are not automatically repeated.
5. Test audio, music, task manager, notifications, GPU stats and USB reconnect. Exit the new companion and start the previous installed companion to roll back.
6. After owner verification, build and privately test the installer. Do not publish before licensing, security and clean-install review.

The native app remains version 4.3. The new Windows client implements the public OBS WebSocket v5 JSON protocol using websocket-client; the existing OBS control and confirmation rules are retained. The maintainer verified installation from the new lock and passed source, live and installation checks. This is not an independent clean-machine test.
