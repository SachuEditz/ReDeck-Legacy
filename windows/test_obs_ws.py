"""Protocol tests use synthetic frames only, never a real OBS instance."""
import json
import sys
import types
import unittest
from unittest.mock import Mock, patch

from redeck_obs_ws import LocalObsClient, ObsProtocolError
from pcdeck_obs import ObsDeck, ObsValidationError


class FakeWire:
    def __init__(self, auth=False, status=101, rpc=1):
        hello = {"rpcVersion": rpc}
        if auth:
            hello["authentication"] = {"salt": "salt", "challenge": "challenge"}
        self.frames = [{"op": 0, "d": hello}, {"op": 2, "d": {"negotiatedRpcVersion": 1}}]
        self.sent = []
        self.status = status
        self.closed = False
        self.response = {"requestStatus": {"result": True, "code": 100}, "responseData": {"x": 1}}
    def getstatus(self):
        return self.status
    def settimeout(self, _):
        pass
    def send(self, frame):
        self.sent.append(json.loads(frame))
    def recv(self):
        if self.frames:
            return json.dumps(self.frames.pop(0))
        if isinstance(self.response, Exception):
            raise self.response
        request = self.sent[-1]["d"]
        return json.dumps({"op": 7, "d": {"requestId": request["requestId"],
            "requestType": request["requestType"], **self.response}})
    def shutdown(self):
        self.closed = True


class ProtocolTests(unittest.TestCase):
    def connect(self, wire, **kwargs):
        raw = Mock()
        factory = Mock(return_value=wire)
        with patch.dict(sys.modules, {"websocket": types.SimpleNamespace(create_connection=factory)}):
            with patch("redeck_obs_ws.socket.create_connection", return_value=raw) as sock:
                try:
                    client = LocalObsClient(**kwargs)
                finally:
                    self.raw, self.factory, self.sock = raw, factory, sock
        self.addCleanup(client.disconnect)
        return client
    def test_authentication(self):
        wire = FakeWire(auth=True)
        self.connect(wire, password="password")
        self.assertEqual(wire.sent[0], {"op": 1, "d": {"rpcVersion": 1,
            "eventSubscriptions": 0, "authentication": "zTM5ki6L2vVvBQiTG9ckH1Lh64AbnCf6XZ226UmnkIA="}})
    def test_no_auth_and_request(self):
        wire = FakeWire()
        client = self.connect(wire)
        self.assertNotIn("authentication", wire.sent[0]["d"])
        self.assertEqual(client.send("GetStats"), {"x": 1})
        self.assertEqual(wire.sent[-1]["op"], 6)
        self.assertNotIn("requestData", wire.sent[-1]["d"])
    def test_loopback_ipv6(self):
        self.connect(FakeWire(), host="[::1]")
        self.sock.assert_called_once_with(("::1", 4455), timeout=3)
        self.assertEqual(self.factory.call_args.args[0], "ws://[::1]:4455")
        self.assertEqual(self.factory.call_args.kwargs["redirect_limit"], 0)
        self.assertIs(self.factory.call_args.kwargs["socket"], self.raw)
    def test_nonlocal_rejected(self):
        with self.assertRaises(ValueError):
            LocalObsClient(host="example.com")
    def test_invalid_upgrade(self):
        wire = FakeWire(status=302)
        with self.assertRaises(ObsProtocolError):
            self.connect(wire)
        self.assertTrue(wire.closed)
        self.raw.close.assert_called_once()
    def test_rpc_incompatible(self):
        wire = FakeWire(rpc=0)
        with self.assertRaises(ObsProtocolError):
            self.connect(wire)
        self.assertTrue(wire.closed)
    def test_response_mismatch(self):
        wire = FakeWire()
        client = self.connect(wire)
        wire.response["requestId"] = "other"
        with self.assertRaises(ObsProtocolError):
            client.send("GetStats")
        self.assertTrue(wire.closed)
    def test_request_rejected(self):
        wire = FakeWire()
        client = self.connect(wire)
        wire.response["requestStatus"]["result"] = False
        with self.assertRaises(ObsProtocolError):
            client.send("StopRecord")
        self.assertTrue(wire.closed)
    def test_timeout_no_retry(self):
        wire = FakeWire()
        client = self.connect(wire)
        wire.response = TimeoutError()
        with self.assertRaises(TimeoutError):
            client.send("StartRecord")
        self.assertEqual(len(wire.sent), 2)
        self.assertTrue(wire.closed)
        with self.assertRaises(ObsProtocolError):
            client.send("StartRecord")
        self.assertEqual(len(wire.sent), 2)
    def test_events_and_empty_response(self):
        wire = FakeWire()
        client = self.connect(wire)
        wire.frames.append({"op": 5, "d": {}})
        del wire.response["responseData"]
        self.assertEqual(client.send("SetInputMute", {"inputMuted": True}), {})
        self.assertEqual(wire.sent[-1]["d"]["requestData"], {"inputMuted": True})
    def test_wrong_identified(self):
        wire = FakeWire()
        wire.frames[-1]["d"]["negotiatedRpcVersion"] = 9
        with self.assertRaises(ObsProtocolError):
            self.connect(wire)


class AdapterTests(unittest.TestCase):
    def test_record_confirmation_and_readback(self):
        client = Mock()
        client.send.side_effect = [
            {"availableRequests": ["GetRecordStatus", "StartRecord"], "obsVersion": "test"},
            {"outputActive": False}, {}, {"outputActive": True}]
        deck = ObsDeck(password="test", factory=Mock(return_value=client))
        with self.assertRaises(ObsValidationError):
            deck.dispatch("POST", "/api/obs", {"action": ["record"], "enabled": ["1"]})
        self.assertEqual(client.send.call_count, 1)
        self.assertEqual(deck.dispatch("POST", "/api/obs", {
            "action": ["record"], "enabled": ["1"], "confirm": ["1"]}),
            {"ok": True, "active": True})
        self.assertEqual([c.args[0] for c in client.send.call_args_list],
                         ["GetVersion", "GetRecordStatus", "StartRecord", "GetRecordStatus"])
