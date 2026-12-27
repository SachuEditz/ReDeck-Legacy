# 4.3 pairing test security boundaries
The main API still requires a random 128-bit credential for every action, protected by Windows DPAPI and stored by the native app in Keychain. The only exception is POST /api/pair/claim, which can issue the credential only after matching an explicitly opened, short-lived pairing window. Start and cancel require the existing API credential. Pairing uses strong randomness, monotonic expiry, a global five-attempt cap per window and lock-protected one-use consumption. A short code submitted to a normal PC action is not accepted. There is no generated credential in source. Pairing and request secrets are not logged.

This mechanism assumes the already trusted SSH connection, PC and jailbroken iPod. It is not TLS, mutual authentication or a proof of possession of a device key. Same-account malware, a malicious local listener, compromised SSH endpoints, eavesdroppers on local loopback, or a stolen code during the short window may still be risks; attackers may exhaust the attempts and require a fresh user-initiated window. The code is short-lived but not a substitute for full authentication. Keep all ports loopback-only. Do not expose them to the LAN or internet.

Public source publication still requires security review and validation of legacy SSH forwarding permissions, credential revocation, proper onboarding, connection/resource limits, authorization and error handling for all actions, private log review, dependency licensing and distribution rights. The standalone historical diagnostic modules are not the supported 4.3 runtime.

Reference: NIST SP 800-63B https://pages.nist.gov/800-63-4/sp800-63b.html (general rationale for short-lived, limited-attempt one-time authentication secrets; no compliance claim).

## 4.3.1 hardening preview

The companion can explicitly reset the shared 4.3 application credential. It stops its own backend and tunnel, checks for occupied control/relay ports, and replaces the DPAPI blob atomically. It does not alter the separate SSH private key or other preferences. Previously paired native clients must obtain a fresh code after reset. There is no backup of the revoked API token, and rolling back the executable does not restore it. The maintainer reported successful DPAPI rotation, re-pairing and real-device persistence on their existing PC.

The main API permits up to 16 active accepted connections; the Spotify bridge and SSH relay each permit 8. Excess accepted connections close without starting a worker. These bounds reduce worker growth, but are not a complete denial-of-service defense or a transport upgrade. Duplicate empty query arguments are now rejected, along with malformed query fields. Local HTTP and legacy SSH limitations remain. This is not a security certification.
