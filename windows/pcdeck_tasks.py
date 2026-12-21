"""Window management restricted to the interactive user's ordinary application windows."""
import hashlib
import os
import re
import threading
import time
from pathlib import Path


def norm_name(s):
    return re.sub(r"[^a-z0-9]", "", str(s).casefold())


def normalized_path(p):
    return os.path.normcase(os.path.normpath(str(p)))


def window_id(hwnd, pid, created):
    return hashlib.sha256(f"{hwnd}:{pid}:{created:.6f}".encode()).hexdigest()[:28]


# Avoid the PC Deck host, Windows shell, security and management windows.
PROTECTED = {"explorer.exe", "taskmgr.exe", "securityhealthsystray.exe", "securityhealthservice.exe",
             "msmpeng.exe", "winlogon.exe", "csrss.exe", "services.exe", "lsass.exe", "systemsettings.exe",
             "applicationframehost.exe", "shellexperiencehost.exe", "startmenuexperiencehost.exe",
             "searchhost.exe", "searchapp.exe", "dwm.exe", "runtimebroker.exe", "conhost.exe",
             "windowsterminal.exe", "powershell.exe", "cmd.exe", "python.exe", "pythonw.exe", "py.exe"}


class WindowsTasks:
    def __init__(self, scan=None, focus=None, close=None, background=None):
        self.scan = scan or self.scan_windows
        self.focus = focus or self.focus_window
        self.close = close or self.close_window
        self.lock = threading.Lock()
        self.background=background or self.scan_background

    @staticmethod
    def scan_windows():
        import psutil
        import win32gui as g, win32process as wp, win32con as c
        owner=psutil.Process().username().casefold()
        rows=[]
        def callback(hwnd, unused):
            try:
                if not g.IsWindowVisible(hwnd) or g.GetWindow(hwnd,c.GW_OWNER) or g.GetWindowLong(hwnd,c.GWL_EXSTYLE)&c.WS_EX_TOOLWINDOW:
                    return True
                title=g.GetWindowText(hwnd)
                if not title:return True
                _,pid=wp.GetWindowThreadProcessId(hwnd)
                if pid==os.getpid():return True
                p=psutil.Process(pid)
                if p.username().casefold()!=owner or p.name().casefold() in PROTECTED:return True
                name=p.name(); created=p.create_time()
                try:exe=p.exe()
                except (psutil.Error,OSError):exe=""
                rows.append({"id":window_id(hwnd,pid,created),"hwnd":hwnd,"pid":pid,"created":created,
                    "title":title[:180],"name":name,"exe":exe,"minimized":bool(g.IsIconic(hwnd)),
                    "memory_mb":round(p.memory_info().rss/1048576,1)})
            except Exception:
                pass
            return True
        g.EnumWindows(callback,None)
        return rows[:100]

    @staticmethod
    def scan_background(rows):
        import psutil
        owner=psutil.Process().username().casefold()
        visible={r["pid"] for r in rows}
        grouped={}
        for p in psutil.process_iter(["pid","name","username","memory_info"]):
            try:
                info=p.info
                if info["pid"] in visible or info["pid"]==os.getpid():continue
                name=info["name"] or ""
                if not name or name.casefold() in PROTECTED or (info["username"] or "").casefold()!=owner:continue
                mem=info["memory_info"]
                if mem is None:continue
                row=grouped.setdefault(name.casefold(),{"name":name,"count":0,"memory_mb":0})
                row["count"]+=1;row["memory_mb"]+=mem.rss/1048576
            except (psutil.Error,OSError):continue
        result=sorted(grouped.values(),key=lambda r:r["memory_mb"],reverse=True)[:40]
        for r in result:r["memory_mb"]=round(r["memory_mb"],1)
        return result

    @staticmethod
    def checked(row):
        import psutil,win32gui as g,win32process as wp
        hwnd=row["hwnd"]
        if not g.IsWindow(hwnd):raise ValueError("Window closed; refresh")
        _,pid=wp.GetWindowThreadProcessId(hwnd)
        try:p=psutil.Process(pid)
        except psutil.Error:raise ValueError("Window closed; refresh") from None
        if pid!=row["pid"] or abs(p.create_time()-row["created"])>.001 or p.name().casefold() in PROTECTED:
            raise ValueError("Window changed; refresh")
        if p.username().casefold()!=psutil.Process().username().casefold():
            raise ValueError("Window does not belong to the current user")
        return hwnd

    @classmethod
    def focus_window(cls,row):
        import win32gui as g,win32con as c
        hwnd=cls.checked(row)
        if g.IsIconic(hwnd):
            g.ShowWindow(hwnd,c.SW_RESTORE)
        try:g.SetForegroundWindow(hwnd)
        except Exception:pass
        active=g.GetForegroundWindow()==hwnd
        if not active:
            try:g.FlashWindow(hwnd,True)
            except Exception:pass
        return active

    @classmethod
    def close_window(cls,row):
        import win32gui as g,win32con as c
        hwnd=cls.checked(row)
        g.PostMessage(hwnd,c.WM_CLOSE,0,0)

    @staticmethod
    def shortcut_target(path):
        p=Path(path)
        if p.suffix.casefold()==".exe":return str(p)
        if p.suffix.casefold()!=".lnk":return ""
        try:
            import pythoncom,win32com.client
            pythoncom.CoInitialize()
            try:
                s=win32com.client.Dispatch("WScript.Shell").CreateShortcut(str(p))
                target=s.TargetPath
                if target and Path(target).suffix.casefold()==".exe" and Path(target).name.casefold() not in PROTECTED:return target
            finally:pythoncom.CoUninitialize()
        except Exception:pass
        return ""

    def matching(self,path,name):
        if Path(path).is_dir():return []
        target=self.shortcut_target(path)
        if target and Path(target).name.casefold() in PROTECTED:return []
        # Exact executable path first, and exact normalized executable stem as
        # fallback for packaged apps whose Windows shortcut exposes no executable.
        rows=self.scan()
        if target:
            exact=[r for r in rows if r.get("exe") and normalized_path(r["exe"])==normalized_path(target)]
            if exact:return exact
            stem=norm_name(Path(target).stem)
        else:
            stem=norm_name(name)
        if len(stem)<3:return []
        return [r for r in rows if norm_name(Path(r["name"]).stem)==stem]

    def open_app(self,path,name,start):
        before=self.matching(path,name)
        if before:
            try:return {"ok":True,"focused":self.focus(before[0]),"existing":True}
            except (ValueError,OSError):pass
        start(path)
        # Wait briefly only for the explicitly selected application's window.
        for _ in range(10):
            time.sleep(.25)
            rows=self.matching(path,name)
            if rows:
                try:return {"ok":True,"focused":self.focus(rows[0]),"existing":False}
                except (ValueError,OSError):continue
        return {"ok":True,"focused":False,"existing":False}

    def dispatch(self,method,q):
        with self.lock:
            rows=self.scan()
            if method=="GET":
                return {"available":True,"windows":[{k:r[k] for k in ("id","title","name","minimized","memory_mb")} for r in rows],"background":self.background(rows)}
            if method!="POST" or set(q) - {"id","action","confirm"} or len(q.get("id",[]))!=1 or len(q.get("action",[]))!=1:
                raise ValueError("Invalid window request")
            row=next((r for r in rows if r["id"]==q["id"][0]),None)
            if not row:raise ValueError("Window changed; refresh")
            action=q["action"][0]
            if action=="focus":
                return {"ok":True,"focused":self.focus(row)}
            if action=="close" and q.get("confirm")==["1"]:
                self.close(row)
                return {"ok":True,"requested":True}
            raise ValueError("Confirm window close explicitly")
