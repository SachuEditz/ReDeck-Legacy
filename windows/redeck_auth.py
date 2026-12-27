"""Mandatory per-install credential; DPAPI on Windows, never in logs or CLI."""
import hmac
import os
import re
import secrets
import threading
import time
import tempfile
from pathlib import Path
from pcdeck_paths import HOME

KEY_FILE = HOME / "redeck43_api_key.dpapi"
TOKEN = re.compile(r"[0-9a-f]{32}\Z")

def valid_token(value):
    return isinstance(value, str) and TOKEN.fullmatch(value) is not None

def load_key():
    import win32crypt
    try:
        blob = KEY_FILE.read_bytes()
        if not 1 <= len(blob) <= 4096:
            raise ValueError()
        key = win32crypt.CryptUnprotectData(blob, None, None, None, 1)[1].decode("ascii")
        if not valid_token(key):
            raise ValueError()
        return key
    except Exception:
        raise ValueError("API pairing key missing or unreadable. Open the companion and choose Pair iPod.") from None

def ensure_key():
    import win32crypt
    if KEY_FILE.exists():
        return load_key()
    KEY_FILE.parent.mkdir(parents=True, exist_ok=True)
    key = secrets.token_hex(16)
    blob = win32crypt.CryptProtectData(key.encode("ascii"), "ReDeck 4.3 pairing", None, None, None, 1)
    try:
        with KEY_FILE.open("xb") as f:
            f.write(blob)
            f.flush()
            os.fsync(f.fileno())
    except FileExistsError:
        return load_key()
    return key

def rotate_key():
    """Replace the API credential atomically; caller must stop its backend first."""
    import win32crypt
    KEY_FILE.parent.mkdir(parents=True, exist_ok=True)
    key = secrets.token_hex(16)
    blob = win32crypt.CryptProtectData(key.encode("ascii"), "ReDeck 4.3 pairing", None, None, None, 1)
    fd, path = tempfile.mkstemp(prefix=".redeck-key-", suffix=".dpapi", dir=KEY_FILE.parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(blob)
            f.flush()
            os.fsync(f.fileno())
        os.replace(path, KEY_FILE)
    finally:
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass


def validate_transport(headers, port):
    """Return HTTP rejection status or 200. HTTP is restricted to loopback."""
    def values(name):
        return headers.get_all(name, [])
    if values("Host") != [f"127.0.0.1:{port}"] or values("Origin") or values("Transfer-Encoding"):
        return 403
    if values("Content-Length") not in ([], ["0"]):
        return 400
    if values("X-Deck") != ["1"]:
        return 403
    return 200

def validate_headers(headers, expected, port):
    status = validate_transport(headers, port)
    if status != 200:
        return status
    given = headers.get_all("X-Deck-Pin", [])
    if not valid_token(expected) or len(given) != 1 or not valid_token(given[0]):
        return 401
    return 200 if hmac.compare_digest(given[0], expected) else 401

class PairingWindow:
    """Explicitly opened, short-lived, one successful claim, global attempt limit."""
    TTL = 90
    MAX_ATTEMPTS = 5

    def __init__(self, clock=time.monotonic):
        self.clock = clock
        self.lock = threading.Lock()
        self.code = None
        self.deadline = 0
        self.remaining = 0

    def _clear(self):
        self.code = None
        self.deadline = 0
        self.remaining = 0

    def start(self):
        with self.lock:
            self.code = f"{secrets.randbelow(1000000):06d}"
            self.deadline = self.clock() + self.TTL
            self.remaining = self.MAX_ATTEMPTS
            return {"code": self.code, "expires_in": self.TTL}

    def cancel(self):
        with self.lock:
            self._clear()

    def claim(self, supplied):
        with self.lock:
            if self.code is None or self.clock() >= self.deadline or self.remaining <= 0:
                self._clear()
                return False
            self.remaining -= 1
            if isinstance(supplied, str) and re.fullmatch(r"[0-9]{6}", supplied) and hmac.compare_digest(supplied, self.code):
                self._clear()
                return True
            if self.remaining == 0:
                self._clear()
            return False
