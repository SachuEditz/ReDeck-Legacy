"""One-time pairing window and real loopback tests, with mocked PC dispatch."""
import http.client
import json
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch
import pc_deck3 as base
from redeck_auth import PairingWindow

class WindowTests(unittest.TestCase):
    def setUp(self):
        self.now=10
        self.p=PairingWindow(clock=lambda:self.now)
    def test_closed(self):
        self.assertFalse(self.p.claim("123456"))
    def test_single_claim_and_leading_zero(self):
        with patch("redeck_auth.secrets.randbelow",return_value=42):
            code=self.p.start()["code"]
        self.assertEqual(code,"000042")
        self.assertTrue(self.p.claim(code))
        self.assertFalse(self.p.claim(code))
    def test_expiring(self):
        code=self.p.start()["code"]
        self.now+=90
        self.assertFalse(self.p.claim(code))
    def test_attempt_limit(self):
        code=self.p.start()["code"]
        wrong="000000" if code!="000000" else "000001"
        for _ in range(5):
            self.assertFalse(self.p.claim(wrong))
        self.assertFalse(self.p.claim(code))
    def test_cancel(self):
        code=self.p.start()["code"]
        self.p.cancel()
        self.assertFalse(self.p.claim(code))
    def test_concurrent_claim(self):
        code=self.p.start()["code"]
        with ThreadPoolExecutor(max_workers=8) as pool:
            result=list(pool.map(self.p.claim,[code]*8))
        self.assertEqual(sum(result),1)

class PairHTTPTests(unittest.TestCase):
    def setUp(self):
        self.key="a"*32
        self.auth={"X-Deck":"1","X-Deck-Pin":self.key}
        self.local={"X-Deck":"1"}
        self.patches=[patch.object(base,"PIN",self.key),patch.object(base,"PAIRING",PairingWindow()),patch.object(base,"dispatch",return_value={"ok":True})]
        for p in self.patches:p.start()
        self.server=base.DeckServer(("127.0.0.1",0),base.Handler)
        self.thread=threading.Thread(target=self.server.serve_forever,daemon=True)
        self.thread.start()
    def tearDown(self):
        self.server.shutdown();self.thread.join();self.server.server_close()
        for p in reversed(self.patches):p.stop()
    def req(self,path,headers,method="POST",body=b""):
        c=http.client.HTTPConnection("127.0.0.1",self.server.server_port,timeout=2)
        try:
            c.request(method,path,body=body,headers=headers)
            r=c.getresponse()
            return r.status,json.loads(r.read())
        finally:c.close()
    def start(self):
        status,data=self.req("/api/pair/start",self.auth)
        self.assertEqual(status,200)
        self.assertEqual(data["expires_in"],90)
        return data["code"]
    def test_start_requires_full_key(self):
        status,data=self.req("/api/pair/start",self.local)
        self.assertEqual(status,401)
        self.assertNotIn("code",data)
    def test_short_code_does_not_authorize_pc_control(self):
        code=self.start()
        status,data=self.req("/api/master?value=50",{**self.local,"X-ReDeck-Pair-Code":code})
        self.assertEqual(status,401)
        base.dispatch.assert_not_called()
    def test_claim_then_regular_access(self):
        code=self.start()
        status,data=self.req("/api/pair/claim",{**self.local,"X-ReDeck-Pair-Code":code})
        self.assertEqual(status,200);self.assertEqual(data["key"],self.key)
        self.assertEqual(self.req("/api/pair/claim",{**self.local,"X-ReDeck-Pair-Code":code})[0],401)
        self.assertEqual(self.req("/api/health",self.auth,"GET",None)[0],200)
    def test_origin_host_body_and_query(self):
        code=self.start()
        h={**self.local,"X-ReDeck-Pair-Code":code}
        for headers,status in [({**h,"Origin":"https://example.com"},403),({**h,"Host":"other.test"},403)]:
            self.assertEqual(self.req("/api/pair/claim",headers)[0],status)
        self.assertEqual(self.req("/api/pair/claim",h,body=b"x")[0],400)
        self.assertEqual(self.req("/api/pair/claim?code="+code,h)[0],400)
        self.assertEqual(self.req("/api/pair/claim",h)[0],200)
    def test_cancel_requires_full_key(self):
        code=self.start()
        self.assertEqual(self.req("/api/pair/cancel",self.local)[0],401)
        self.assertEqual(self.req("/api/pair/cancel",self.auth)[0],200)
        status,data=self.req("/api/pair/claim",{**self.local,"X-ReDeck-Pair-Code":code})
        self.assertEqual(status,401);self.assertNotIn("key",data)
    def test_no_configured_key(self):
        code=self.start()
        with patch.object(base,"PIN",None):
            self.assertEqual(self.req("/api/pair/claim",{**self.local,"X-ReDeck-Pair-Code":code})[0],401)

if __name__=="__main__":unittest.main()
