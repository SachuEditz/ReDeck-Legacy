# 4.3 owner-tested milestone — 21 December 2026

## Recorded verification

- 4.2 regression: owner confirmed mixer, microphone, Apple Music/Spotify, OBS, launcher/tasks, hybrid GPU stats, clock, UI orientation and Windows notifications. Aurora demo confirmed; matching real-song lyrics were not verified in that regression.
- 4.3: 62 Python unit tests passed in the review environment, including one-time pairing, expiry, attempt limit, concurrent claims, and control rejection. Windows build completed and native armv7 build/IPA packaging succeeded. Owner confirmed six-digit pairing and later USB reconnection; whether the latter required manual Retry was not reported.
- Windows installer: seven staging tests passed in the review environment. Owner compiled and installed the Setup EXE and reported successful connection after installation, then confirmed the requested uninstall/reinstall check. This was an existing paired PC, not a clean machine.
- Artifact size as reported: Setup EXE 28,480,509 bytes; SHA256 b66a586d9c2b1d9b7d5d926646dd77095136907e299901bcf80174fb7012dc2b. IPA reported five package files including the 493,952-byte armv7 executable. No independent copy of those compiled binaries is present in this source snapshot.
- The installer is unsigned. No public publication or license decision.

## Release blockers

- [ ] Run full 4.3 feature regression including persistence after reboot, optional startup and stop/reconnect without manual retry.
- [ ] Test first-time setup on a clean Windows profile/machine and unpaired owned device. Confirm compatible Apple drivers, SSH identity and key setup. Test no-Spotify/no-OBS scenarios.
- [ ] Complete an independent security review of pairing/authentication, credential revocation, transport and SSH forwarding scope, request validation and resource limits.
- [ ] Measure packaged companion CPU/RAM while idle and gaming.
- [ ] Verify licenses and distribution notices for code, assets, bundled dependencies and installer tooling. Do not ship Apple SDKs or private user data.
- [ ] Confirm name clearance; no trademark conclusion.
- [ ] Choose the project license or keep it private. No license file is provided.
- [ ] Decide whether to publish an explicitly labeled public beta.

Owner-tested personal use can continue. Public release remains a separate decision.

## 4.3.1 test update — 22 December 2026

The 4.3 milestone above is historical. Source checks for the new update: 69 Windows-side unit tests and seven synthetic installer tests passed in the review environment. Windows platform APIs in new rotation tests are mocked. Added connection worker limits, stricter query parsing, local app credential reset, optional OBS default-off for new profiles, restored installer tests and dependency inventory helper. No changes to the native app. Clean Windows installation, actual DPAPI behavior, reconnect and complete licensing review remain outstanding. See UPDATE_431.md.
