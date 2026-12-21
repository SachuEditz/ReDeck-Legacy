"""Real loopback HTTP requests with a mocked dispatch (no actual PC actions)."""
import http.client
import threading
import unittest
from unittest.mock import patch
import pc_deck3 as base
from redeck_auth import valid_token

class AuthTests(unittest.TestCase):
    def setUp(self):
        self.key="a"*32
        self.p=patch.object(base,"PIN",self.key);self.p.start()
        self.d=patch.object(base,"dispatch",return_value={"ok":True});self.dispatch=self.d.start()
        self.server=base.DeckServer(("127.0.0.1",0),base.Handler)
        self.thread=threading.Thread(target=self.server.serve_forever,daemon=True)
        self.thread.start()
        self.headers={"X-Deck":"1","X-Deck-Pin":self.key}
    def tearDown(self):
        self.server.shutdown();self.thread.join();self.server.server_close()
        self.d.stop();self.p.stop()
    def call(self, headers=None, method="GET", path="/api/health", body=None):
        c=http.client.HTTPConnection("127.0.0.1",self.server.server_port,timeout=2)
        try:
            c.request(method,path,body=body,headers=headers or {})
            r=c.getresponse();r.read();return r.status
        finally:c.close()
    def test_valid_read(self):
        self.assertEqual(self.call(self.headers),200)
        self.dispatch.assert_called_once()
    def test_valid_mutation(self):
        self.assertEqual(self.call(self.headers,"POST","/api/master?value=50",b""),200)
        self.dispatch.assert_called_once_with("POST","/api/master",{"value":["50"]})
    def test_legacy_header_rejected(self):
        self.assertEqual(self.call({"X-Deck":"1"},"POST","/api/lock"),401)
        self.dispatch.assert_not_called()
    def test_wrong_key(self):
        self.assertEqual(self.call({**self.headers,"X-Deck-Pin":"b"*32}),401)
        self.dispatch.assert_not_called()
    def test_no_key_configured(self):
        with patch.object(base,"PIN",None):
            self.assertEqual(self.call(self.headers),401)
        self.dispatch.assert_not_called()
    def test_origin_rejected(self):
        self.assertEqual(self.call({**self.headers,"Origin":"https://example.com"}),403)
        self.dispatch.assert_not_called()
    def test_host_rejected(self):
        self.assertEqual(self.call({**self.headers,"Host":"example.com"}),403)
        self.dispatch.assert_not_called()
    def test_body_rejected(self):
        self.assertEqual(self.call(self.headers,"POST","/api/lock",b"test"),400)
        self.dispatch.assert_not_called()
    def test_ambiguous_query(self):
        self.assertEqual(self.call(self.headers,"POST","/api/master?value=1&value=2"),400)
        self.dispatch.assert_not_called()
    def test_web_dashboard_disabled(self):
        self.assertEqual(self.call(path="/"),404)
        self.dispatch.assert_not_called()
    def test_key_format(self):
        self.assertTrue(valid_token(self.key))
        self.assertFalse(valid_token("1234"))
        self.assertFalse(valid_token(None))

if __name__=="__main__":unittest.main()
