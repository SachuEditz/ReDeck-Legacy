import unittest
from pathlib import Path
from unittest.mock import patch
from pcdeck_companion_core import notice,ssh_command,usb_retryable,auth_block,Supervisor,PREFIX

class Child:
    def __init__(self,code=None):self.code=code;self.stopped=False
    def poll(self):return self.code
    def terminate(self):self.stopped=True;self.code=0
    def wait(self,*a):return self.code

class Tests(unittest.TestCase):
    def test_master(self):
        self.assertEqual(notice("/api/master",{"value":["42"]},{"volume":42,"muted":False})["value"],42)
    def test_mute(self):
        n=notice("/api/microphone",{"mute":["toggle"]},{"volume":83,"muted":True})
        self.assertTrue(n["muted"] and n["mute_action"])
    def test_no_false_notice(self):
        for r in ({},{"error":"failed","volume":30,"muted":False},{"volume":200,"muted":False},{"volume":True,"muted":False}):
            self.assertIsNone(notice("/api/master",{"value":["30"]},r))
        self.assertIsNone(notice("/api/master",{},{"volume":30,"muted":False}))
        self.assertIsNone(notice("/api/lock",{},{"ok":True}))
    def test_brightness(self):
        self.assertEqual(notice("/api/brightness",{"value":["30"]},{"value":30})["title"],"Brightness")
    def test_ssh(self):
        cmd=ssh_command(Path("a key"),"ssh.exe")
        self.assertIn("StrictHostKeyChecking=yes",cmd)
        self.assertIn("BatchMode=yes",cmd)
        self.assertIn("127.0.0.1:18780:127.0.0.1:18780",cmd)
        self.assertNotIn("StrictHostKeyChecking=no",cmd)
    def test_errors(self):
        self.assertTrue(usb_retryable("Expected exactly one matching USB Apple device; found 0"))
        self.assertTrue(usb_retryable("[WinError 10061]"))
        self.assertFalse(usb_retryable("No module named xyz"))
        self.assertTrue(auth_block("Permission denied (publickey)."))
        self.assertTrue(auth_block("Warning: remote port forwarding failed"))
    def supervisor(self):
        s=Supervisor("pcdeck_companion.py",lambda k,v:None)
        s.running=True;s.options={"auto_tunnel":True};return s
    def test_conflict(self):
        s=self.supervisor()
        with patch("pcdeck_companion_core.port_conflict",return_value=18781),patch("pcdeck_companion_core.subprocess.Popen") as p:
            s.spawn_backend(0);self.assertFalse(p.called);self.assertTrue(s.backend_hold)
    def test_disconnect_retry(self):
        s=self.supervisor();s.backend=Child();s.ready=True;s.tunnel=Child(255)
        s.tick(5);self.assertEqual(s.tunnel_due,9);self.assertEqual(s.failures,1)
    def test_auth_block(self):
        s=self.supervisor();s.backend=Child();s.ready=True;s.tunnel=Child(255);s.ssh_errors=["Permission denied"]
        s.tick(5);self.assertTrue(s.auth_blocked)
    def test_usb_absent(self):
        s=self.supervisor();s.backend=Child(1);s.backend_errors=["Startup failed: Expected exactly one matching USB Apple device"]
        s.tick(5);self.assertEqual(s.backend_due,10);self.assertFalse(s.backend_hold)
    def test_unknown_error_not_loop(self):
        s=self.supervisor();s.backend=Child(1);s.backend_errors=["Backend error: ImportError"]
        s.tick(5);self.assertTrue(s.backend_hold)
    def test_own_children_only(self):
        s=self.supervisor();a=Child();b=Child();s.backend=a;s.tunnel=b;s.stop_pair()
        self.assertTrue(a.stopped and b.stopped)
    def test_tunnel_success(self):
        s=self.supervisor();s.failures=2;s.ssh_lines.put("debug1: remote forward success for: listen 127.0.0.1:18780")
        s.drain();self.assertTrue(s.forwarded);self.assertEqual(s.failures,0)
if __name__=="__main__":unittest.main()
