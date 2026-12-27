"""Local process supervisor. No device credentials in arguments or logs."""
import json
import os
from pathlib import Path
import queue
import shutil
import socket
import subprocess
import sys
import threading
import time
from http.client import HTTPConnection
from redeck_auth import load_key, rotate_key

PORTS=(2222,18780)  # 18781 is optional; bridge handles its own bind failure
PREFIX="@@PCDECK@@"
VERSION="4.3.1-companion"

def notice(path,q,result):
    """Report only acknowledged, read-back changes (no extra control writes)."""
    if path not in ("/api/master","/api/microphone","/api/app","/api/brightness") or not isinstance(result,dict):return None
    if result.get("error") or result.get("ok") is False:return None
    if path=="/api/brightness":
        value=result.get("value")
        if type(value) not in (int,float) or not 0<=value<=100:return None
        return {"title":"Brightness","value":round(value),"muted":False,"mute_action":False}
    if not any(k in q for k in ("value","mute")):return None
    value=result.get("volume");muted=result.get("muted")
    if type(value) not in (int,float) or not 0<=value<=100 or type(muted) is not bool:return None
    title={"/api/master":"Master volume","/api/microphone":"Microphone","/api/app":"App volume"}[path]
    if path=="/api/app":
        ident=q.get("id",[""])[0]
        if isinstance(ident,str) and ident:title=ident[:60]
    return {"title":title,"value":round(value),"muted":muted,"mute_action":"mute" in q}

def worker():
    """Internal child entry; stdin is private JSON, stdout has bounded status records."""
    output_lock=threading.Lock()
    opts=json.loads(sys.stdin.readline())
    if not isinstance(opts,dict):raise ValueError("Invalid startup options")
    def notify(path,q,result):
        n=notice(path,q,result)
        if n:
            with output_lock:print(PREFIX+json.dumps(n,ensure_ascii=True),flush=True)
    try:
        import pc_deck400
        pc_deck400.main(notify=notify,options=opts)
    except SystemExit as e:
        if e.code not in (None,0):
            print("Backend stopped:",str(e.code),flush=True)
        raise
    except Exception as e:
        print("Backend error:",type(e).__name__,str(e),flush=True)
        raise SystemExit(1)

def ssh_command(key,ssh=None):
    exe=ssh or shutil.which("ssh.exe")
    if not exe:raise ValueError("Windows OpenSSH Client not found")
    return [exe,"-v","-p","2222","-i",str(key),"-o","IdentitiesOnly=yes",
            "-o","BatchMode=yes","-o","StrictHostKeyChecking=yes","-o","HostKeyAlgorithms=+ssh-rsa",
            "-o","PubkeyAcceptedAlgorithms=ssh-rsa","-o","ConnectTimeout=6",
            "-o","ServerAliveInterval=10","-o","ServerAliveCountMax=2",
            "-o","ExitOnForwardFailure=yes","-N","-T","-R","127.0.0.1:18780:127.0.0.1:18780","mobile@127.0.0.1"]

def worker_command(entry):
    if getattr(sys,"frozen",False):return [sys.executable,"--worker"]
    exe=Path(sys.executable)
    if exe.name.lower()=="pythonw.exe" and exe.with_name("python.exe").is_file():exe=exe.with_name("python.exe")
    return [str(exe),"-u",str(entry),"--worker"]

def port_conflict():
    # Check only for a bind clash; don't open an SSH connection merely to test a port.
    for port in PORTS:
        try:
            with socket.socket() as s:
                if hasattr(socket,"SO_EXCLUSIVEADDRUSE"):
                    s.setsockopt(socket.SOL_SOCKET,socket.SO_EXCLUSIVEADDRUSE,1)
                s.bind(("127.0.0.1",port))
        except OSError:return port
    return None

def backend_ready():
    conn=None
    try:
        conn=HTTPConnection("127.0.0.1",18780,timeout=.8)
        conn.request("GET","/api/health",headers={"X-Deck":"1","X-Deck-Pin":load_key()})
        r=conn.getresponse()
        if r.status!=200:return False
        d=json.loads(r.read(4096))
        return d.get("ok") is True and d.get("version")==VERSION
    except Exception:return False
    finally:
        if conn:conn.close()

def pairing_request(action):
    if action not in ("start","cancel"):
        raise ValueError("Invalid pairing action")
    conn=HTTPConnection("127.0.0.1",18780,timeout=2)
    try:
        conn.request("POST","/api/pair/"+action,body=b"",headers={"X-Deck":"1","X-Deck-Pin":load_key()})
        r=conn.getresponse()
        if r.status!=200:
            raise ValueError("Pairing unavailable. Start the 4.3 companion first.")
        data=json.loads(r.read(4096))
        if action=="start":
            code=data.get("code")
            if not isinstance(code,str) or len(code)!=6 or not code.isascii() or not code.isdigit():
                raise ValueError("Invalid pairing response")
        return data
    finally:
        conn.close()

def usb_retryable(log):
    l=log.casefold()
    return any(s in l for s in ("matching usb apple device","no usb device","winerror 10061","usb device not found","no matching apple device","apple mobile device service","connecting to usbmux","no apple device"))

def auth_block(log):
    l=log.casefold()
    return any(s in l for s in ("host key verification failed","remote host identification has changed","permission denied","bad permissions","unprotected private key","no such identity","no matching host key type","invalid key length","remote port forwarding failed","administratively prohibited"))

class JobGuard:
    """Windows closes the job and kills its explicitly assigned workers."""
    def __init__(self):
        self.handle=None
        if os.name=="nt":
            import win32job
            h=win32job.CreateJobObject(None, "PCDeck-" + __import__("uuid").uuid4().hex)
            try:
                info=win32job.QueryInformationJobObject(h,win32job.JobObjectExtendedLimitInformation)
                # User-launched applications must never inherit our kill-on-close job.
                # Only the explicitly assigned backend and SSH tunnel are managed.
                info["BasicLimitInformation"]["LimitFlags"] |= (win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE |
                                                                   win32job.JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK)
                win32job.SetInformationJobObject(h,win32job.JobObjectExtendedLimitInformation,info)
            except Exception:
                h.Close()
                raise
            self.handle=h
    def add(self,p):
        if self.handle is not None:
            import win32api,win32con,win32job
            ph=win32api.OpenProcess(win32con.PROCESS_SET_QUOTA|win32con.PROCESS_TERMINATE,False,p.pid)
            try:win32job.AssignProcessToJobObject(self.handle,ph)
            finally:ph.Close()
    def close(self):
        if self.handle is not None:
            self.handle.Close();self.handle=None

class Supervisor:
    """Owns only its own child processes. Never kills a pre-existing backend."""
    def __init__(self,entry,emit):
        self.entry=Path(entry).resolve();self.emit=emit;self.commands=queue.Queue();self.stop_event=threading.Event()
        self.thread=None;self.backend_reader=None;self.ssh_reader=None;self.backend=None;self.tunnel=None;self.backend_lines=queue.Queue();self.ssh_lines=queue.Queue()
        self.running=False;self.options={};self.backend_due=0;self.tunnel_due=0;self.ready_due=0
        self.ready=False;self.forwarded=False;self.failures=0;self.ssh_errors=[];self.backend_errors=[];self.started_at=0
        self.auth_blocked=False;self.backend_hold=False;self.backend_retry_reason="";self.job=None

    def start_thread(self):
        self.thread=threading.Thread(target=self.run,daemon=True);self.thread.start()
    def submit(self,command,options=None):
        self.commands.put((command,options))
    def status(self,s):
        if s!=getattr(self,"last_status",None):self.last_status=s;self.emit("status",s)
    def log(self,s):
        # Don't forward arbitrary SSH verbose logs or request payloads.
        self.emit("log",str(s)[:230])
    def reader(self,stream,dest):
        if stream is None:return
        try:
            for line in stream:
                line=line.strip()
                if line:dest.put(line[:4000])
        except (OSError,ValueError):pass
        finally:
            try:stream.close()
            except Exception:pass

    def spawn_backend(self,now):
        conflict=port_conflict()
        if conflict:
            self.backend_hold=True;self.status(f"Port {conflict} already occupied");self.log("Stop the old PC Deck terminal, then press Retry. No other process was stopped.");return
        self.backend_lines=queue.Queue();self.backend_errors=[];self.ready=False;self.started_at=now
        kw={"cwd":str(self.entry.parent),"stdin":subprocess.PIPE,"stdout":subprocess.PIPE,"stderr":subprocess.STDOUT,
            "text":True,"encoding":"utf-8","errors":"replace","creationflags":getattr(subprocess,"CREATE_NO_WINDOW",0)}
        env=dict(os.environ);env["PYTHONIOENCODING"]="utf-8:replace";env["PYTHONUNBUFFERED"]="1";kw["env"]=env
        self.job=JobGuard()
        self.backend=subprocess.Popen(worker_command(self.entry),**kw)
        self.job.add(self.backend)
        self.backend_reader=threading.Thread(target=self.reader,args=(self.backend.stdout,self.backend_lines),daemon=True);self.backend_reader.start()
        try:
            self.backend.stdin.write(json.dumps(self.options,ensure_ascii=True)+"\n");self.backend.stdin.close()
        except (BrokenPipeError,OSError):pass
        self.status("Starting ReDeck backend")

    def spawn_tunnel(self,now):
        key=Path(self.options.get("key",""))
        if not key.is_file():
            self.auth_blocked=True;self.status("Backend ready · pair SSH key first");return
        self.ssh_lines=queue.Queue();self.ssh_errors=[];self.forwarded=False
        self.tunnel=subprocess.Popen(ssh_command(key),stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,
            text=True,encoding="utf-8",errors="replace",creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        if self.job:self.job.add(self.tunnel)
        self.ssh_reader=threading.Thread(target=self.reader,args=(self.tunnel.stderr,self.ssh_lines),daemon=True);self.ssh_reader.start()
        self.tunnel_started=now;self.status("Connecting USB tunnel")

    @staticmethod
    def stop_child(p):
        if p is None:return
        if p.poll() is None:
            try:p.terminate()
            except OSError:
                if p.poll() is None:raise
            try:p.wait(3)
            except subprocess.TimeoutExpired:p.kill();p.wait(3)

    def stop_pair(self):
        if self.job is not None:
            self.job.close();self.job=None
        self.stop_child(self.tunnel);self.tunnel=None;self.forwarded=False
        self.stop_child(self.backend);self.backend=None;self.ready=False
    def reset_pairing(self):
        # Do not issue the old key while rotating: stop and wait for our children.
        self.running=False
        try:
            self.stop_pair()
            if port_conflict():
                raise ValueError("Control or relay port still occupied")
            rotate_key()
        except Exception:
            self.status("Pairing reset failed · stopped")
            self.emit("pair_reset", False)
            return
        self.status("Pairing reset · press Start to pair again")
        self.emit("pair_reset", True)

    def drain(self):
        while True:
            try:line=self.backend_lines.get_nowait()
            except queue.Empty:break
            if line.startswith(PREFIX):
                try:
                    event=json.loads(line[len(PREFIX):])
                    if isinstance(event,dict):self.emit("notice",event)
                except ValueError:pass
            elif ("failed:" in line.lower() or "backend error" in line.lower() or "backend stopped" in line.lower()):
                self.backend_errors.append(line);self.backend_errors=self.backend_errors[-8:];self.log(line)
        while True:
            try:line=self.ssh_lines.get_nowait()
            except queue.Empty:break
            if "remote forward success" in line.lower():
                self.forwarded=True;self.failures=0;self.status("USB connected · tunnel confirmed")
            if not line.startswith("debug"):
                self.ssh_errors.append(line);self.ssh_errors=self.ssh_errors[-8:]

    def tick(self,now):
        self.drain()
        if not self.running:return
        if self.backend is not None and self.backend.poll() is not None:
            if self.backend_reader:self.backend_reader.join(.3)
            self.drain();log=" ".join(self.backend_errors)
            self.stop_pair()
            if usb_retryable(log):
                self.backend_due=now+5;self.status("Waiting for iPod · reconnecting")
            else:
                self.backend_hold=True;self.status("Backend stopped · check log, then Retry")
        if self.backend is None:
            if not self.backend_hold and now>=self.backend_due:
                self.spawn_backend(now)
            return
        if not self.ready and now>=self.ready_due:
            self.ready_due=now+1
            self.ready=backend_ready()
            if self.ready:self.status("Backend ready");self.tunnel_due=now
        if not self.ready:
            if now-self.started_at>30:
                self.stop_pair();self.backend_hold=True;self.status("Backend startup timed out · Retry")
            return
        if not self.options.get("auto_tunnel",True):
            self.status("Backend ready · manual tunnel");return
        if self.tunnel is not None and self.tunnel.poll() is not None:
            if self.ssh_reader:self.ssh_reader.join(.3)
            self.drain();self.tunnel=None;self.forwarded=False;self.failures+=1
            errors=" ".join(self.ssh_errors)
            if auth_block(errors):
                self.auth_blocked=True;self.status("SSH authentication or forwarding blocked · check pairing")
                for e in self.ssh_errors:self.log(e)
            else:
                self.tunnel_due=now+4;self.status("USB disconnected · retrying")
                if self.failures>=3:
                    self.stop_pair();self.failures=0;self.backend_due=now+3;self.status("Reinitializing USB relay")
                    return
        if self.tunnel is not None and not self.forwarded and now-self.tunnel_started>18:
            self.stop_child(self.tunnel);self.tunnel=None;self.failures+=1;self.tunnel_due=now+4
            if self.failures>=3:
                self.stop_pair();self.failures=0;self.backend_due=now+3
            self.status("Tunnel timed out · retrying");return
        if self.tunnel is None and not self.auth_blocked and now>=self.tunnel_due:self.spawn_tunnel(now)

    def run(self):
        try:
            while not self.stop_event.is_set():
                try:
                    cmd,opts=self.commands.get(timeout=.4)
                    if cmd=="start":
                        self.stop_pair();self.options=dict(opts or {});self.running=True;self.backend_due=time.monotonic();self.backend_hold=False;self.auth_blocked=False;self.failures=0
                    elif cmd=="retry":
                        self.auth_blocked=False;self.backend_hold=False;self.backend_due=self.tunnel_due=time.monotonic()
                    elif cmd=="stop":
                        self.running=False;self.stop_pair();self.status("Stopped")
                    elif cmd=="reset_pairing":self.reset_pairing()
                    elif cmd=="exit":break
                except queue.Empty:pass
                try:self.tick(time.monotonic())
                except Exception as e:
                    self.log(type(e).__name__+": "+str(e));self.stop_pair();self.backend_hold=True;self.status("Companion error · Retry")
        finally:
            self.running=False;self.stop_pair();self.emit("closed",None)
