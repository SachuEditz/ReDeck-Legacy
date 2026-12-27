"""Local deterministic tests. No actual Windows controls or credentials."""
import http.client
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import pc_deck3 as base
from redeck_limits import BoundedConnections
from pcdeck_companion_core import Supervisor
import redeck_auth


class RotationTests(unittest.TestCase):
    def test_replaces_only_api_key(self):
        with tempfile.TemporaryDirectory() as td:
            key = Path(td)/"key.dpapi"
            key.write_bytes(b"old mock blob")
            ssh = Path(td)/"ssh-test"
            ssh.write_bytes(b"unchanged")
            mock = Mock()
            mock.CryptProtectData.return_value = b"new mock blob"
            with patch.object(redeck_auth,"KEY_FILE",key), patch.dict(sys.modules,{"win32crypt":mock}):
                redeck_auth.rotate_key()
            self.assertEqual(key.read_bytes(),b"new mock blob")
            self.assertEqual(ssh.read_bytes(),b"unchanged")
            self.assertEqual(set(Path(td).iterdir()),{key,ssh})
            self.assertTrue(redeck_auth.valid_token(mock.CryptProtectData.call_args.args[0].decode()))

    def test_failed_replace_keeps_previous_file(self):
        with tempfile.TemporaryDirectory() as td:
            key=Path(td)/"key.dpapi"
            key.write_bytes(b"original")
            mock=Mock()
            mock.CryptProtectData.return_value=b"replacement"
            with patch.object(redeck_auth,"KEY_FILE",key), patch.dict(sys.modules,{"win32crypt":mock}), patch("redeck_auth.os.replace",side_effect=OSError):
                with self.assertRaises(OSError):redeck_auth.rotate_key()
            self.assertEqual(key.read_bytes(),b"original")
            self.assertEqual(list(Path(td).iterdir()),[key])

    def test_supervisor_stops_before_rotation(self):
        events=[]
        s=Supervisor("unused",lambda k,v:events.append((k,v)))
        s.running=True
        order=[]
        with patch.object(s,"stop_pair",side_effect=lambda:order.append("stop")), patch("pcdeck_companion_core.port_conflict",return_value=None), patch("pcdeck_companion_core.rotate_key",side_effect=lambda:order.append("rotate")):
            s.reset_pairing()
        self.assertEqual(order,["stop","rotate"])
        self.assertFalse(s.running)
        self.assertIn(("pair_reset",True),events)

    def test_occupied_port_refuses_rotation(self):
        events=[]
        s=Supervisor("unused",lambda k,v:events.append((k,v)))
        with patch.object(s,"stop_pair"), patch("pcdeck_companion_core.port_conflict",return_value=18780), patch("pcdeck_companion_core.rotate_key") as rot:
            s.reset_pairing()
        rot.assert_not_called()
        self.assertIn(("pair_reset",False),events)


class LimitTests(unittest.TestCase):
    def test_capacity_and_release(self):
        # Simulate the thread boundary deterministically.
        class Parent:
            def __init__(self):self.handled=[];self.closed=[]
            def process_request(self,req,addr):self.handled.append(req)
            def process_request_thread(self,req,addr):pass
            def shutdown_request(self,req):self.closed.append(req)
        class Limited(BoundedConnections,Parent):
            max_connections=2
        s=Limited()
        s.process_request(1,None);s.process_request(2,None);s.process_request(3,None)
        self.assertEqual(s.handled,[1,2])
        self.assertEqual(s.closed,[3])
        s.process_request_thread(1,None)
        s.process_request(4,None)
        self.assertEqual(s.handled,[1,2,4])

    def test_thread_failure_releases_slot(self):
        class Parent:
            def process_request(self,*a):raise RuntimeError()
            def process_request_thread(self,*a):raise RuntimeError()
        class Limited(BoundedConnections,Parent):
            max_connections=1
        s=Limited()
        with self.assertRaises(RuntimeError):s.process_request(None,None)
        self.assertTrue(s._slots.acquire(False))
        with self.assertRaises(RuntimeError):s.process_request_thread(None,None)
        self.assertTrue(s._slots.acquire(False))
        s._slots.release()


class StrictHTTPTests(unittest.TestCase):
    def test_duplicate_empty_value_rejected(self):
        with patch.object(base,"PIN","a"*32), patch.object(base,"dispatch",return_value={"ok":True}) as dispatch:
            server=base.DeckServer(("127.0.0.1",0),base.Handler)
            t=threading.Thread(target=server.serve_forever,daemon=True);t.start()
            try:
                with_connection=http.client.HTTPConnection("127.0.0.1",server.server_port,timeout=2)
                try:
                    with_connection.request("POST","/api/master?value=1&value=",headers={"X-Deck":"1","X-Deck-Pin":"a"*32},body=b"")
                    response=with_connection.getresponse();response.read()
                    self.assertEqual(response.status,400)
                    dispatch.assert_not_called()
                finally:with_connection.close()
            finally:
                server.shutdown();t.join();server.server_close()
