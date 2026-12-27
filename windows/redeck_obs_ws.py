"""Minimal local OBS WebSocket v5 JSON request client.

Implemented from the public protocol.md in obsproject/obs-websocket.
No OBS events are subscribed; callers serialize requests and verify state.
"""
import base64
import hashlib
import json
import socket
import time
import uuid


class ObsProtocolError(RuntimeError):
    pass


def _digest(value):
    return base64.b64encode(hashlib.sha256(value.encode("utf-8")).digest()).decode("ascii")


class LocalObsClient:
    def __init__(self, host="127.0.0.1", port=4455, password="", timeout=3):
        if host not in ("127.0.0.1", "[::1]"):
            raise ValueError("OBS must be local")
        if type(port) is not int or not 1 <= port <= 65535:
            raise ValueError("Invalid OBS port")
        if not isinstance(password, str) or not 0 < timeout <= 10:
            raise ValueError("Invalid OBS connection settings")
        self.timeout = timeout
        self.ws = None
        self.raw = None
        try:
            import websocket
            # Connect directly to loopback, never through an environment proxy.
            self.raw = socket.create_connection((host.strip("[]"), port), timeout=timeout)
            self.ws = websocket.create_connection(
                f"ws://{host}:{port}", socket=self.raw, timeout=timeout,
                redirect_limit=0, suppress_origin=True,
                subprotocols=["obswebsocket.json"])
            if self.ws.getstatus() != 101:
                raise ObsProtocolError("OBS handshake rejected")
            deadline = time.monotonic() + timeout
            hello = self._receive(0, deadline)
            if type(hello.get("rpcVersion")) is not int or hello["rpcVersion"] < 1:
                raise ObsProtocolError("Incompatible OBS protocol")
            identify = {"rpcVersion": 1, "eventSubscriptions": 0}
            if "authentication" in hello:
                auth = hello["authentication"]
                if (not isinstance(auth, dict) or not isinstance(auth.get("salt"), str)
                        or not isinstance(auth.get("challenge"), str)):
                    raise ObsProtocolError("Invalid OBS authentication challenge")
                identify["authentication"] = _digest(_digest(password + auth["salt"]) + auth["challenge"])
            self._send(1, identify, deadline)
            identified = self._receive(2, deadline)
            if identified.get("negotiatedRpcVersion") != 1:
                raise ObsProtocolError("Incompatible OBS negotiated protocol")
        except Exception:
            self.disconnect()
            raise

    def _remaining(self, deadline):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("OBS request deadline exceeded")
        self.ws.settimeout(remaining)

    def _send(self, opcode, data, deadline):
        self._remaining(deadline)
        self.ws.send(json.dumps({"op": opcode, "d": data}, ensure_ascii=True, allow_nan=False))

    def _receive(self, opcode, deadline):
        for _ in range(33):
            self._remaining(deadline)
            message = self.ws.recv()
            if not isinstance(message, str) or not message or len(message) > 2_000_000:
                raise ObsProtocolError("Invalid OBS message")
            envelope = json.loads(message)
            if (not isinstance(envelope, dict) or type(envelope.get("op")) is not int
                    or not isinstance(envelope.get("d"), dict)):
                raise ObsProtocolError("Invalid OBS envelope")
            if opcode == 7 and envelope["op"] == 5:
                continue
            if envelope["op"] != opcode:
                raise ObsProtocolError("Unexpected OBS opcode")
            return envelope["d"]
        raise ObsProtocolError("Too many unexpected OBS events")

    def send(self, name, data=None, raw=True):
        """Return response data; do not retry any failed or ambiguous request."""
        if self.ws is None:
            raise ObsProtocolError("OBS disconnected")
        request_id = uuid.uuid4().hex
        request = {"requestType": name, "requestId": request_id}
        if data is not None:
            request["requestData"] = data
        deadline = time.monotonic() + self.timeout
        try:
            self._send(6, request, deadline)
            response = self._receive(7, deadline)
            if response.get("requestId") != request_id or response.get("requestType") != name:
                raise ObsProtocolError("Mismatched OBS response")
            status = response.get("requestStatus")
            if not isinstance(status, dict) or status.get("result") is not True:
                raise ObsProtocolError("OBS rejected request")
            result = response.get("responseData", {})
            if not isinstance(result, dict):
                raise ObsProtocolError("Invalid OBS response data")
            return result
        except Exception:
            self.disconnect()
            raise

    def disconnect(self):
        ws, self.ws = self.ws, None
        raw, self.raw = self.raw, None
        if ws is not None:
            try:
                ws.shutdown()
            except Exception:
                pass
        if raw is not None:
            try:
                raw.close()
            except OSError:
                pass
