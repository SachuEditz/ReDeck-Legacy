"""PC Deck 3.4.4 Spotify bridge alpha; extends the verified 3.4.3 backend."""
from pathlib import Path
import argparse
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from redeck_limits import BoundedConnections
import json
import os
import re
import secrets
import threading
import time
from urllib.parse import urlsplit, parse_qs

ROOT = Path(__file__).resolve().parent
HOST, PORT = "127.0.0.1", 18781
ORIGINS = {"https://xpui.app.spotify.com", "https://open.spotify.com"}
API = "/api/music/spotify"
URI = re.compile(r"spotify:track:[A-Za-z0-9]{22}\Z")
TOKEN = re.compile(r"[0-9a-f]{64}\Z")
SECRET_PATH = ROOT / "pcdeck_spotify_local.json"
VERSION = "3.4.4-spotify-bridge-alpha"

def prepare():
    if not os.environ.get("APPDATA"):
        raise ValueError("Run --prepare on Windows")
    folder = Path(os.environ["APPDATA"]) / "spicetify" / "Extensions"
    if not folder.parent.is_dir():
        raise ValueError("Spicetify configuration folder not found; run spicetify config-dir")
    folder.mkdir(exist_ok=True)
    if SECRET_PATH.exists():
        token = read_token()
    else:
        token = secrets.token_hex(32)
        with SECRET_PATH.open("x", encoding="utf-8") as f:
            json.dump({"token": token}, f)
    template = (ROOT / "pcdeck-spotify344.template.js").read_text(encoding="utf-8")
    if template.count("__PCDECK_LOCAL_TOKEN__") != 1:
        raise ValueError("Extension template has an invalid token marker")
    path = folder / "pcdeck-spotify344.js"
    content = template.replace("__PCDECK_LOCAL_TOKEN__", token)
    if path.exists() and path.read_text(encoding="utf-8") != content:
        # This filename belongs to this project. Keep the prior revision.
        backup = path.with_name(path.name + ".backup-" + secrets.token_hex(4))
        backup.write_bytes(path.read_bytes())
        print("Previous PC Deck extension backed up:", backup.name)
    path.write_text(content, encoding="utf-8")
    print("PC Deck extension prepared:", path)
    print("Run: spicetify config extensions pcdeck-spotify344.js")
    print("Then: spicetify apply")
    print("Do not share pcdeck_spotify_local.json or the installed extension file.")

def read_token():
    if not SECRET_PATH.is_file():
        raise ValueError("Run py pc_deck344.py --prepare first")
    token = json.loads(SECRET_PATH.read_text(encoding="utf-8"))["token"]
    if not isinstance(token, str) or not TOKEN.fullmatch(token):
        raise ValueError("Invalid local bridge key")
    return token

def qget(q, name):
    return q.get(name, [""])[0]

def strfield(v, limit):
    if not isinstance(v, str) or len(v) > limit:
        raise ValueError("Malformed bridge snapshot")
    return v

def snapshot(value):
    if not isinstance(value, dict):
        raise ValueError("Invalid bridge snapshot")
    session = strfield(value.get("session"), 64)
    if not value.get("available"):
        return {"available": False, "session": session}
    if not isinstance(value.get("rows"), list) or len(value["rows"]) > 120:
        raise ValueError("Invalid queue length")
    rows = []
    for row in value["rows"]:
        if not isinstance(row, dict):
            raise ValueError("Malformed queue row")
        rows.append({**{k: strfield(row.get(k), n) for k,n in (
            ("uri",200),("uid",200),("title",250),("artist",250),("album",250),
            ("duration",30),("provider",40))},
            "queued": row.get("queued") is True, "manual": row.get("manual") is True,
            "editable": row.get("editable") is True})
    now = value["now"]
    if not isinstance(now, dict):
        raise ValueError("Invalid current song")
    now = {k:strfield(now.get(k),200) for k in ("uri","uid")}
    counts = {}
    for row in rows:
        counts[row["uid"]] = counts.get(row["uid"],0) + 1
    for row in rows:
        row["editable"] = (row["editable"] and row["manual"] and bool(row["uid"])
            and counts[row["uid"]] == 1 and row["uid"] != now["uid"] and bool(URI.fullmatch(row["uri"])))
    supports = value.get("supports", {})
    if not isinstance(supports, dict):
        raise ValueError("Malformed capabilities")
    return {"available":True,"session":session,"stamp":strfield(value.get("stamp"),100),
            "revision":strfield(value.get("revision"),200),"now":now,"rows":rows,
            "supports":{k:supports.get(k) is True for k in ("add","remove")}}

def foreground():
    if os.name != "nt":
        return None
    try:
        import ctypes
        return ctypes.windll.user32.GetForegroundWindow()
    except Exception:
        return None

class Bridge:
    def __init__(self):
        self.cv = threading.Condition()
        self.snap = {"available": False}
        self.seen = 0.0
        self.pending = None

    def fresh(self):
        return self.snap.get("available") and time.monotonic() - self.seen < 12

    def exchange(self, payload):
        if not isinstance(payload,dict):
            raise ValueError("Expected JSON object")
        s = snapshot(payload.get("snapshot"))
        result = payload.get("result")
        with self.cv:
            p = self.pending
            old_session = self.snap.get("session")
            if p is not None and p.get("result") is None and old_session != s["session"]:
                p["result"] = {"ok":False,"error":"Spotify restarted; refresh. Outcome may be unknown."}
                self.cv.notify_all()
            self.snap, self.seen = s, time.monotonic()
            if p and p["result"] is None and p["sent"] and isinstance(result,dict) and result.get("id")==p["command"]["id"]:
                p["result"] = {"ok":result.get("ok") is True and result.get("verified") is True,
                    "verified":result.get("verified") is True,
                    **{k:strfield(result.get(k,""),250) for k in ("error","action","uri","uid")},
                    "outcome_unknown":result.get("outcome_unknown") is True}
                self.cv.notify_all()
            if p and not p["sent"] and p["result"] is None and time.monotonic() < p["send_by"]:
                if s.get("stamp")!=p["command"]["stamp"]:
                    p["result"]={"ok":False,"error":"Queue changed; refresh before editing"}
                    self.cv.notify_all()
                else:
                    p["sent"]=True
                    return {"command":p["command"]}
            return {"command":None}

    def read(self, queue):
        with self.cv:
            if not self.fresh():
                return {"available":False,"message":"Open Spotify with the PC Deck extension; wait for connection"}
            s=self.snap
            result={"available":True,"connected":True,"stamp":s["stamp"],"revision":s["revision"],
                    "count":sum(r["uri"]!="spotify:delimiter" for r in s["rows"]),
                    "raw_count":len(s["rows"]), "supports":s["supports"],"partial":True,
                    "busy":self.pending is not None,"now":s["now"]}
            if queue:
                result["rows"]=[r for r in s["rows"] if r["uri"]!="spotify:delimiter"]
                # Keep raw queue order, including duplicate playlist IDs; never silently de-duplicate.
                result["manual_count"]=sum(r["manual"] for r in result["rows"])
                result["editable_count"]=sum(r["editable"] for r in result["rows"])
            return result

    def edit(self,q):
        action, uri, uid, stamp=(qget(q,k) for k in ("action","uri","uid","stamp"))
        if action not in ("add","remove") or not URI.fullmatch(uri):
            raise ValueError("Unknown action or invalid Spotify song URI")
        with self.cv:
            if not self.fresh():
                raise ValueError("Spotify bridge disconnected")
            if self.pending is not None:
                raise ValueError("Spotify command busy; refresh later")
            s=self.snap
            if not stamp or stamp!=s["stamp"]:
                raise ValueError("Queue changed; refresh before editing")
            if not s["supports"][action]:
                raise ValueError("Spotify action unavailable")
            if action=="remove":
                matches=[r for r in s["rows"] if r["uri"]==uri and r["uid"]==uid and r["editable"]]
                if len(matches)!=1:
                    raise ValueError("Remove requires a uniquely identified manual queue song")
            p={"command":{"id":secrets.token_hex(16),"action":action,"uri":uri,"uid":uid,
                          "stamp":stamp,"expires":int((time.time()+5)*1000)},
               "sent":False,"result":None,"send_by":time.monotonic()+5}
            self.pending=p
            start_focus=foreground()
            deadline=time.monotonic()+17
            try:
                while p["result"] is None:
                    remaining=(deadline if p["sent"] else p["send_by"])-time.monotonic()
                    if remaining<=0:
                        if p["sent"]:
                            # Don't reuse a stale snapshot if a command might have executed.
                            self.seen=0
                            raise ValueError("Spotify command timed out; outcome unknown. Refresh queue, do not retry blindly.")
                        raise ValueError("Spotify did not receive the command; refresh and check connection")
                    self.cv.wait(min(remaining,0.3))
                result=p["result"]
                if not result.get("ok"):
                    err=result.get("error") or "Spotify rejected the action"
                    if result.get("outcome_unknown"):
                        err += " Outcome may be unknown; refresh before retrying."
                    raise ValueError(err)
                result={**result,"focus_unchanged": None if start_focus is None else start_focus==foreground()}
                return result
            finally:
                self.pending=None
                self.cv.notify_all()

    def dispatch(self, method, path, q):
        if method=="GET" and path in (API,API+"/queue"):
            return self.read(path.endswith("/queue"))
        if method=="POST" and path==API+"/queue":
            return self.edit(q)
        raise ValueError("Unsupported Spotify endpoint")

class Server(BoundedConnections, ThreadingHTTPServer):
    max_connections = 8
    daemon_threads=True
    allow_reuse_address=False
    def server_bind(self):
        import socket
        if hasattr(socket,"SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET,socket.SO_EXCLUSIVEADDRUSE,1)
        super().server_bind()

class Handler(BaseHTTPRequestHandler):
    def setup(self):
        super().setup()
        self.connection.settimeout(20)

    def log_message(self,*args):
        pass  # avoid log output on each heartbeat

    def send_json(self, code, body, cors=False, preflight=False):
        data=json.dumps(body,ensure_ascii=True).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(data)))
        self.send_header("Connection","close")
        if cors:
            self.send_header("Access-Control-Allow-Origin",self.headers["Origin"])
            self.send_header("Vary","Origin")
            if preflight:
                self.send_header("Access-Control-Allow-Methods","POST")
                self.send_header("Access-Control-Allow-Headers","Content-Type, X-PCDeck-Bridge")
                self.send_header("Access-Control-Max-Age","600")
                if self.headers.get("Access-Control-Request-Private-Network")=="true":
                    self.send_header("Access-Control-Allow-Private-Network","true")
        self.end_headers()
        try:
            self.wfile.write(data)
        except (OSError,ConnectionError):
            pass

    def local_host(self):
        return self.headers.get("Host")==f"{HOST}:{self.server.server_port}"

    def cors_ok(self):
        return self.local_host() and self.path=="/exchange" and self.headers.get("Origin") in ORIGINS

    def do_OPTIONS(self):
        if self.cors_ok() and self.headers.get("Access-Control-Request-Method")=="POST":
            self.send_json(200,{},cors=True,preflight=True)
        else:
            self.send_json(403,{"error":"Forbidden"})

    def do_POST(self):
        if self.path=="/exchange":
            if not self.cors_ok():
                self.send_json(403,{"error":"Forbidden"}); return
            given=self.headers.get("X-PCDeck-Bridge","")
            if not hmac.compare_digest(given.encode(),self.server.token.encode()):
                self.send_json(403,{"error":"Invalid bridge key"},cors=True); return
            try:
                n=int(self.headers.get("Content-Length","0"))
                if not 1<=n<=160000: raise ValueError("Invalid request length")
                if self.headers.get_content_type()!="application/json": raise ValueError("Expected JSON")
                payload=json.loads(self.rfile.read(n))
                result=self.server.bridge.exchange(payload)
                self.send_json(200,result,cors=True)
            except (ValueError,KeyError,TypeError,TimeoutError) as e:
                self.send_json(400,{"error":str(e)},cors=True)
        else:
            self.test_api("POST")

    def do_GET(self):
        self.test_api("GET")

    def test_api(self, method):
        # Only the standalone diagnostic server exposes this local PowerShell API.
        if (not self.server.test_mode or not self.local_host() or self.headers.get("Origin") is not None
            or self.headers.get("X-Deck")!="1"):
            self.send_json(403,{"error":"Forbidden"});return
        pin=os.environ.get("DECK_PIN","")
        if pin and not hmac.compare_digest(pin.encode(),self.headers.get("X-Deck-Pin","").encode()):
            self.send_json(401,{"error":"PIN required"});return
        try:
            path=urlsplit(self.path)
            result=self.server.bridge.dispatch(method,path.path,parse_qs(path.query))
            self.send_json(200,result)
        except ValueError as e:
            self.send_json(400,{"error":str(e)})

def make_server(bridge,token,test_mode=False,port=PORT):
    server=Server((HOST,port),Handler)
    server.bridge,server.token,server.test_mode=bridge,token,test_mode
    return server

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument("--prepare",action="store_true")
    modes.add_argument("--bridge-only",action="store_true")
    args=parser.parse_args()
    if args.prepare:
        prepare();return
    b=Bridge()
    with make_server(b,read_token(),args.bridge_only) as server:
        print(f"PC Deck {VERSION} | Spotify bridge: {HOST}:{PORT}",flush=True)
        if args.bridge_only:
            print("Standalone test mode. No USB device or previous PC Deck modules required.",flush=True)
            server.serve_forever()
        else:
            # Import only when running the full USB backend.
            import pc_deck343 as stable
            def dispatch(method,path,q):
                if path=="/api/health" and method=="GET":
                    return {"ok":True,"version":VERSION}
                if path in (API,API+"/queue"):
                    return b.dispatch(method,path,q)
                # Preserve the old iPod API, including Apple Music Gaming Mode.
                return stable.dispatch(method,path,q)
            stable.base.dispatch=dispatch
            thread=threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()
            try:
                stable.base.main()
            finally:
                server.shutdown()
                thread.join()

if __name__=="__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("Stopped.")
    except (OSError,ValueError,KeyError) as e:
        raise SystemExit("PC Deck: "+str(e))
