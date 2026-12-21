"""PC Deck local approved shortcut launcher, no remote paths or arguments."""
import base64
import hashlib
import json
import os
from pathlib import Path
import struct
import threading
import zlib

CONFIG = Path(__file__).with_name("pcdeck_apps_local.json")
MAX_APPS = 40


def allowed(path):
    p = Path(path)
    if not p.is_absolute() or str(p).startswith(("\\\\", "//")):
        raise ValueError("Choose a local absolute Windows path")
    if not (p.is_dir() or (p.is_file() and p.suffix.casefold() in (".exe", ".lnk"))):
        raise ValueError("Choose an existing application, shortcut or folder")
    return p


def read_config(path=CONFIG):
    if not path.exists():
        return []
    rows = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(rows, list) or len(rows) > MAX_APPS:
        raise ValueError("Invalid shortcut configuration")
    result = []
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get("name"), str) or not isinstance(row.get("path"), str):
            raise ValueError("Invalid shortcut configuration")
        result.append({"name": row["name"][:80], "path": row["path"]})
    return result


def app_id(path):
    return hashlib.sha256(os.path.normcase(os.path.normpath(path)).encode("utf-8")).hexdigest()[:24]


def png_from_bgra(raw, n):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
    scan = bytearray()
    for y in range(n):
        scan.append(0)
        for x in range(n):
            p = (y*n+x)*4
            scan.extend((raw[p+2], raw[p+1], raw[p]))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", n,n,8,2,0,0,0)) + chunk(b"IDAT", zlib.compress(scan)) + chunk(b"IEND", b"")


def windows_icon(path):
    # Extract a real Shell icon, draw into a top-down 48px DIB, release every handle.
    import ctypes as c
    from ctypes import wintypes as w
    user, gdi, shell = c.WinDLL("user32"), c.WinDLL("gdi32"), c.WinDLL("shell32")
    handle = w.HANDLE
    class SHFILEINFO(c.Structure):
        _fields_=[("hIcon",handle),("iIcon",c.c_int),("dwAttributes",w.DWORD),
                  ("szDisplayName",w.WCHAR*260),("szTypeName",w.WCHAR*80)]
    shell.SHGetFileInfoW.argtypes=[w.LPCWSTR,w.DWORD,c.POINTER(SHFILEINFO),w.UINT,w.UINT]
    shell.SHGetFileInfoW.restype=c.c_size_t
    user.DestroyIcon.argtypes=[handle]; user.DestroyIcon.restype=w.BOOL
    user.DrawIconEx.argtypes=[handle,c.c_int,c.c_int,handle,c.c_int,c.c_int,w.UINT,handle,w.UINT]; user.DrawIconEx.restype=w.BOOL
    gdi.CreateCompatibleDC.argtypes=[handle];gdi.CreateCompatibleDC.restype=handle
    gdi.CreateDIBSection.argtypes=[handle,c.c_void_p,w.UINT,c.POINTER(c.c_void_p),handle,w.DWORD];gdi.CreateDIBSection.restype=handle
    gdi.SelectObject.argtypes=[handle,handle];gdi.SelectObject.restype=handle
    gdi.DeleteObject.argtypes=[handle];gdi.DeleteObject.restype=w.BOOL
    gdi.DeleteDC.argtypes=[handle];gdi.DeleteDC.restype=w.BOOL
    info=SHFILEINFO()
    if not shell.SHGetFileInfoW(str(path),0,c.byref(info),c.sizeof(info),0x100) or not info.hIcon:
        return ""
    dc=bmp=old=None
    try:
        n=48
        dc=gdi.CreateCompatibleDC(None)
        if not dc:return ""
        header=c.create_string_buffer(struct.pack("<IiiHHIIiiII",40,n,-n,1,32,0,n*n*4,0,0,0,0))
        bits=c.c_void_p()
        bmp=gdi.CreateDIBSection(dc,header,0,c.byref(bits),None,0)
        if not bmp or not bits.value:return ""
        old=gdi.SelectObject(dc,bmp)
        if not old or old==c.c_void_p(-1).value:
            old=None;return ""
        c.memmove(bits,bytes((64,46,33,255))*n*n,n*n*4)
        if not user.DrawIconEx(dc,0,0,info.hIcon,n,n,0,None,3):return ""
        return base64.b64encode(png_from_bgra(c.string_at(bits,n*n*4),n)).decode("ascii")
    finally:
        if old:gdi.SelectObject(dc,old)
        if bmp:gdi.DeleteObject(bmp)
        if dc:gdi.DeleteDC(dc)
        user.DestroyIcon(info.hIcon)


class AppDeck:
    def __init__(self, config=CONFIG, start=None, icon=windows_icon, validator=allowed, tasks=None):
        self.config=config
        self.tasks=tasks
        self.start=start or (lambda p: os.startfile(str(p)))
        self.icon=icon
        self.validator=validator
        self.cache={}
        self.lock=threading.Lock()

    def dispatch(self, method, q):
        with self.lock:
            rows=read_config(self.config)
            if method=="GET":
                out=[]
                current=set()
                for r in rows:
                    try:p=self.validator(r["path"])
                    except ValueError:continue
                    key=app_id(r["path"]);current.add(key)
                    if key not in self.cache:
                        try:self.cache[key]=self.icon(p)
                        except Exception:self.cache[key]=""
                    out.append({"id":key,"name":r["name"],"icon":self.cache[key]})
                self.cache={k:v for k,v in self.cache.items() if k in current}
                return {"available":True,"apps":out}
            if method!="POST" or set(q)!={"action","id"} or q["action"]!=["launch"] or len(q["id"])!=1:
                raise ValueError("Only configured shortcut IDs can be launched")
            matches=[r for r in rows if app_id(r["path"])==q["id"][0]]
            if len(matches)!=1:raise ValueError("Shortcut not found; refresh")
            p=self.validator(matches[0]["path"])
            try:
                if self.tasks is not None:return self.tasks.open_app(p,matches[0]["name"],self.start)
                self.start(p)
            except OSError:raise ValueError("Windows could not open the shortcut") from None
            return {"ok":True}


def configure():
    import tkinter as tk
    from tkinter import filedialog, messagebox, simpledialog
    rows=read_config()
    root=tk.Tk();root.title("PC Deck — approved apps");root.geometry("580x410")
    tk.Label(root,text="Choose apps, shortcuts or folders you allow the iPod to open.",wraplength=540).pack(pady=10)
    box=tk.Listbox(root,selectmode=tk.EXTENDED);box.pack(fill="both",expand=True,padx=12,pady=5)
    def redraw():
        box.delete(0,tk.END)
        for r in rows:box.insert(tk.END,r["name"]+"  —  "+r["path"])
    def save():
        tmp=CONFIG.with_suffix(".tmp")
        tmp.write_text(json.dumps(rows,ensure_ascii=False,indent=2),encoding="utf-8")
        tmp.replace(CONFIG);redraw()
    def add(paths):
        for path in paths:
            if len(rows)>=MAX_APPS:messagebox.showinfo("Limit","Maximum 40 shortcuts");break
            try:p=allowed(path)
            except ValueError as error:messagebox.showerror("Invalid shortcut",str(error));continue
            if any(app_id(r["path"])==app_id(str(p)) for r in rows):continue
            name=simpledialog.askstring("Shortcut name","Name on the iPod:",initialvalue=p.stem or p.name,parent=root)
            if name:rows.append({"name":name[:80],"path":str(p)})
        save()
    def folder():
        p=filedialog.askdirectory(parent=root)
        if p:add([p])
    def remove():
        for i in reversed(box.curselection()):rows.pop(i)
        save()
    bar=tk.Frame(root);bar.pack(pady=10)
    tk.Button(bar,text="Add apps / shortcuts",command=lambda:add(filedialog.askopenfilenames(parent=root,filetypes=[("Applications and shortcuts","*.exe *.lnk")]))).pack(side="left",padx=4)
    tk.Button(bar,text="Add folder",command=folder).pack(side="left",padx=4)
    tk.Button(bar,text="Remove selected",command=remove).pack(side="left",padx=4)
    tk.Button(bar,text="Done",command=root.destroy).pack(side="left",padx=4)
    redraw(); root.mainloop()

if __name__=="__main__":
    configure()
