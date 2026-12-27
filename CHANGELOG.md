# Changelog

## 4.3.2 beta — 2026-12-27 (source-release candidate)

- Replaced obsws-python with independently implemented local OBS WebSocket v5 JSON request handling using websocket-client.
- Existing OBS actions, confirmation checks, iPod protocol, Windows app identity and pairing remain unchanged.
- Added authentication, protocol incompatibility, response correlation, timeout/no-retry and record confirmation tests.
- Updated Windows build and installer metadata; explicitly excluded the replaced library from the build.
- Maintainer verified 80 passing source tests and one Windows symlink-permission skip, all 13 live checks, and all nine installation checks (including enabled startup behavior). Same-PC testing only.
- Added MIT project license, collected license references, and source-only release documentation. Public downloadable binaries are deferred.

## 4.3.1 beta — December 2026

- Explicit application credential reset, rotation and re-pairing.
- Bounded local API and relay connections, stricter duplicate query validation.
- Verified existing pairing, reconnect, installer update and reset on the maintainer's PC.

## 4.3.0 beta — December 2026

- Six-digit, time-limited app pairing replacing manual long-key entry.
- Branded Windows companion, native iPod app, local installer and source review.
- Features retained from earlier PC Deck milestones: audio, streaming-app controls, OBS, app launcher, hybrid GPU monitoring, animated local lyrics and offline desk clock.

Older builds are historical development milestones, not recommended standalone releases.
