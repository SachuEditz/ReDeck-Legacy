# Contributing to ReDeck Legacy

This is a hobby project for experienced developers maintaining legacy hardware. Please start with a small reproducible issue or change.

- Use a separate branch; keep changes narrow and explain the motivation.
- Run the existing unit tests in a fresh Windows virtual environment (see docs/BUILD.md). Add a synthetic test for any changed control or authentication behavior.
- If you change native UI code, verify iOS 6.1 / armv7 compatibility and portrait/landscape layout on an authorized test device.
- Do not weaken SSH host verification, application pairing, loopback binding, confirmation for sensitive actions or secret storage.
- Never commit private keys, pairing codes, OBS credentials, installed Spotify extensions, music or lyrics, SDKs, compiled binaries, personal logs or build outputs.
- Document dependency additions and their licenses. Use only material you are authorized to contribute under the project's license.
- Do not open public issues containing vulnerability details that could put users at risk; see SECURITY.md.

No clean-machine compatibility, support response SLA or production security guarantee is implied.
