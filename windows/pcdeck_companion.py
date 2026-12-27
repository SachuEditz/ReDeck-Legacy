"""ReDeck Legacy 4.1 companion. Retains PC Deck connection and settings compatibility."""
import os
import sys
from pathlib import Path
import json
import queue
import time
import ctypes
import subprocess
from pcdeck_companion_core import Supervisor,worker,pairing_request
from redeck_auth import ensure_key

if sys.argv[1:] == ["--uia-worker"]:
    from pcdeck_uia_frozen import worker_main
    worker_main()
    raise SystemExit(0)

if sys.argv[1:] == ["--worker"]:
    worker()
    raise SystemExit(0)

if os.name!="nt":raise SystemExit("Run this companion on Windows.")
if getattr(sys,"frozen",False):
    ctypes.windll.kernel32.FreeConsole()

import tkinter as tk
from tkinter import ttk,messagebox
import win32api,win32con,win32gui
import win32crypt
import base64
import winreg
from pcdeck_paths import HOME,DATA as USER_DATA

ROOT=Path(__file__).resolve().parent
DATA=HOME
DATA.mkdir(exist_ok=True)
SETTINGS=DATA/"companion_settings43.json"
STABLE_SETTINGS=DATA/"companion_settings42.json"
if not STABLE_SETTINGS.exists():STABLE_SETTINGS=DATA/"companion_settings.json"
KEY=DATA/"ipod_rsa"
ICON=ROOT/"redeck.ico"
TRAY_ICON=ROOT/"redeck_tray.ico"
LOGO=ROOT/"redeck_mark.png"
RUN_KEY=r"Software\Microsoft\Windows\CurrentVersion\Run"
RUN_NAME="PCDeck"

def startup_command():
    return f'"{sys.executable}" --autostart'

def startup_enabled():
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER,RUN_KEY) as key:
            return winreg.QueryValueEx(key,RUN_NAME)[0]==startup_command()
    except OSError:return False

def set_startup(enabled):
    if not getattr(sys,"frozen",False):raise ValueError("Build the EXE first.")
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER,RUN_KEY) as key:
        if enabled:winreg.SetValueEx(key,RUN_NAME,0,winreg.REG_SZ,startup_command())
        else:
            try:winreg.DeleteValue(key,RUN_NAME)
            except FileNotFoundError:pass

def load_settings():
    try:
        d=json.loads((SETTINGS if SETTINGS.exists() else STABLE_SETTINGS).read_text(encoding="utf-8"))
        return d if isinstance(d,dict) else {}
    except (OSError,ValueError):return {}

def secret_load(d):
    try:return win32crypt.CryptUnprotectData(base64.b64decode(d["obs_dpapi"]),None,None,None,0)[1].decode("utf-8")
    except Exception:return ""

def protect(s):
    return base64.b64encode(win32crypt.CryptProtectData(s.encode("utf-8"),"PC Deck OBS",None,None,None,0)).decode("ascii")

def save_settings(d):
    tmp=SETTINGS.with_suffix(".tmp")
    tmp.write_text(json.dumps(d,indent=2),encoding="utf-8");os.replace(tmp,SETTINGS)

class NativeWindows:
    TRAY=win32con.WM_USER+22
    def __init__(self,root,show,quit_app):
        self.root=root;self.show_callback=show;self.quit_callback=quit_app;self.data=None;self.hide_job=None
        self.hinst=win32api.GetModuleHandle(None)
        self.owned_icon=False
        try:
            self.icon=win32gui.LoadImage(0,str(TRAY_ICON if TRAY_ICON.is_file() else ICON),win32con.IMAGE_ICON,0,0,win32con.LR_LOADFROMFILE|win32con.LR_DEFAULTSIZE)
            self.owned_icon=True
        except Exception:self.icon=win32gui.LoadIcon(0,win32con.IDI_APPLICATION)
        self.tray_hwnd=self.make_window("PCDeckCompanionTray",self.tray_proc,0,0)
        self.add_tray()
        self.taskbar_message=win32gui.RegisterWindowMessage("TaskbarCreated")
        self.osd_hwnd=self.make_window("PCDeckCompanionOSD",self.osd_proc,
            0x08000000|win32con.WS_EX_TOOLWINDOW|win32con.WS_EX_TOPMOST|win32con.WS_EX_TRANSPARENT,win32con.WS_POPUP)
        self.fonts=[]
        for height,weight in ((-15,400),(-22,600)):
            try:
                lf=win32gui.LOGFONT();lf.lfFaceName="Segoe UI";lf.lfHeight=height;lf.lfWeight=weight
                self.fonts.append(win32gui.CreateFontIndirect(lf))
            except Exception:self.fonts.append(None)
    def make_window(self,name,proc,ex,style):
        wc=win32gui.WNDCLASS();wc.hInstance=self.hinst;wc.lpszClassName=name;wc.lpfnWndProc=proc
        wc.hCursor=win32gui.LoadCursor(0,win32con.IDC_ARROW)
        atom=win32gui.RegisterClass(wc)
        return win32gui.CreateWindowEx(ex,atom,name,style,0,0,330,100,0,0,self.hinst,None)
    def add_tray(self):
        nid=(self.tray_hwnd,1,win32gui.NIF_ICON|win32gui.NIF_MESSAGE|win32gui.NIF_TIP,self.TRAY,self.icon,"ReDeck Legacy")
        win32gui.Shell_NotifyIcon(win32gui.NIM_ADD,nid)
    def tray_proc(self,hwnd,msg,wparam,lparam):
        if msg==getattr(self,"taskbar_message",0):
            try:self.add_tray()
            except Exception:pass
            return 0
        if msg==self.TRAY:
            if lparam in (win32con.WM_LBUTTONUP,win32con.WM_LBUTTONDBLCLK):
                self.root.after_idle(self.show_callback)
            elif lparam==win32con.WM_RBUTTONUP:
                menu=win32gui.CreatePopupMenu()
                try:
                    win32gui.AppendMenu(menu,win32con.MF_STRING,1,"Open ReDeck Legacy")
                    win32gui.AppendMenu(menu,win32con.MF_STRING,2,"Exit")
                    x,y=win32gui.GetCursorPos()
                    try:win32gui.SetForegroundWindow(hwnd)
                    except Exception:pass
                    win32gui.TrackPopupMenu(menu,win32con.TPM_LEFTALIGN,x,y,0,hwnd,None)
                    win32gui.PostMessage(hwnd,win32con.WM_NULL,0,0)
                finally:win32gui.DestroyMenu(menu)
            return 0
        if msg==win32con.WM_COMMAND:
            chosen=win32api.LOWORD(wparam)
            if chosen==1:self.root.after_idle(self.show_callback)
            if chosen==2:self.root.after_idle(self.quit_callback)
            return 0
        return win32gui.DefWindowProc(hwnd,msg,wparam,lparam)
    def paint_box(self,dc,rect,r,g,b):
        brush=win32gui.CreateSolidBrush(win32api.RGB(r,g,b))
        try:win32gui.FillRect(dc,rect,brush)
        finally:win32gui.DeleteObject(brush)
    def osd_proc(self,hwnd,msg,wparam,lparam):
        if msg==win32con.WM_MOUSEACTIVATE:return 3 # MA_NOACTIVATE
        if msg==win32con.WM_ERASEBKGND:return 1
        if msg==win32con.WM_PAINT:
            dc,ps=win32gui.BeginPaint(hwnd)
            try:
                rect=win32gui.GetClientRect(hwnd);w,h=rect[2],rect[3]
                self.paint_box(dc,(0,0,w,h),16,16,19)
                self.paint_box(dc,(0,0,4,h),241,60,70)
                d=self.data or {"title":"ReDeck Legacy","value":0,"muted":False}
                win32gui.SetBkMode(dc,win32con.TRANSPARENT)
                win32gui.SetTextColor(dc,win32api.RGB(178,177,185))
                flags=win32con.DT_SINGLELINE|win32con.DT_END_ELLIPSIS|win32con.DT_VCENTER
                fonts=getattr(self,"fonts",[])
                old_font=win32gui.SelectObject(dc,fonts[0]) if len(fonts)>0 and fonts[0] else None
                try:
                    win32gui.DrawTextW(dc,str(d["title"])[:60],-1,(16,9,w-16,31),flags)
                    if len(fonts)>1 and fonts[1]:
                        previous=win32gui.SelectObject(dc,fonts[1])
                        if old_font is None:old_font=previous
                    win32gui.SetTextColor(dc,win32api.RGB(244,244,245))
                    label="Muted" if d["muted"] else f'{d["value"]}%'
                    win32gui.DrawTextW(dc,label,-1,(16,34,w-16,60),flags)
                finally:
                    if old_font:win32gui.SelectObject(dc,old_font)
                self.paint_box(dc,(16,h-21,w-16,h-15),52,50,56)
                if not d["muted"]:
                    n=max(0,min(100,int(d["value"])));self.paint_box(dc,(16,h-21,16+int((w-32)*n/100),h-15),241,60,70)
            finally:win32gui.EndPaint(hwnd,ps)
            return 0
        return win32gui.DefWindowProc(hwnd,msg,wparam,lparam)
    def display(self,d):
        self.data=d
        # Native popup is shown without activation (no SendInput or focus changes).
        try:
            from ctypes import wintypes
            area=wintypes.RECT()
            if not ctypes.windll.user32.SystemParametersInfoW(0x0030,0,ctypes.byref(area),0):return
            left,top,right,bottom=area.left,area.top,area.right,area.bottom
            w,h=320,88
            win32gui.SetWindowPos(self.osd_hwnd,win32con.HWND_TOPMOST,right-w-16,bottom-h-16,w,h,win32con.SWP_NOACTIVATE|win32con.SWP_SHOWWINDOW)
            win32gui.InvalidateRect(self.osd_hwnd,None,True)
            if self.hide_job is not None:self.root.after_cancel(self.hide_job)
            self.hide_job=self.root.after(1800,self.hide)
        except Exception:pass
    def hide(self):
        self.hide_job=None
        try:win32gui.ShowWindow(self.osd_hwnd,win32con.SW_HIDE)
        except Exception:pass
    def close(self):
        try:win32gui.Shell_NotifyIcon(win32gui.NIM_DELETE,(self.tray_hwnd,1))
        except Exception:pass
        for h in (self.osd_hwnd,self.tray_hwnd):
            try:win32gui.DestroyWindow(h)
            except Exception:pass
        if self.owned_icon:
            try:win32gui.DestroyIcon(self.icon)
            except Exception:pass
        for font in getattr(self,"fonts",[]):
            if font:
                try:win32gui.DeleteObject(font)
                except Exception:pass

class App:
    def __init__(self,root):
        self.root=root;self.events=queue.Queue();self.closing=False
        d=load_settings();self.obs=tk.BooleanVar(value=d.get("obs_enabled",False));self.ipv6=tk.BooleanVar(value=d.get("obs_ipv6",True))
        self.pwd=tk.StringVar(value=secret_load(d));self.remember=tk.BooleanVar(value=bool(d.get("obs_dpapi")))
        self.port=tk.StringVar(value=str(d.get("obs_port",4455)));self.auto=tk.BooleanVar(value=d.get("auto_tunnel",False))
        self.mode=tk.StringVar(value=d.get("notifications","All changes") if d.get("notifications") in ("All changes","Mute only","Off") else "All changes")
        self.status_text=tk.StringVar(value="Stopped");self.key_status=tk.StringVar(value="")
        root.title("ReDeck Legacy · Windows companion");root.geometry("530x710");root.minsize(500,680);root.configure(bg="#101013")
        try:root.iconbitmap(str(ICON))
        except Exception:pass
        st=ttk.Style(root);st.theme_use("clam");st.configure(".",background="#101013",foreground="#f4f4f5",fieldbackground="#1d1d22",font=("Segoe UI",10));st.configure("TButton",background="#25252b",foreground="#f4f4f5",padding=7);st.map("TButton",background=[("active","#3a3034")]);st.configure("TCheckbutton",background="#101013",foreground="#f4f4f5");st.configure("TLabel",background="#101013",foreground="#f4f4f5")
        frame=ttk.Frame(root,padding=18);frame.pack(fill="both",expand=True)
        st.configure("Primary.TButton",background="#b62a38",foreground="#ffffff")
        st.map("Primary.TButton",background=[("active","#d13745"),("pressed","#8f2030")])
        st.map("TCombobox",fieldbackground=[("readonly","#25252b")],foreground=[("readonly","#f4f4f5")])
        header=ttk.Frame(frame);header.pack(fill="x")
        try:
            self.brand_image=tk.PhotoImage(file=str(LOGO))
            ttk.Label(header,image=self.brand_image).pack(side="left",padx=(0,10))
        except tk.TclError:pass
        headings=ttk.Frame(header);headings.pack(side="left",fill="x",expand=True)
        ttk.Label(headings,text="ReDeck Legacy",font=("Segoe UI Semibold",23)).pack(anchor="w")
        ttk.Label(headings,text="Windows companion · 4.3.2 TEST",foreground="#b2b1b9").pack(anchor="w")
        self.status_label=ttk.Label(frame,textvariable=self.status_text,wraplength=420,font=("Segoe UI Semibold",13),foreground="#b2b1b9")
        self.status_label.pack(anchor="w",pady=(12,7))
        ttk.Checkbutton(frame,text="Automatic USB tunnel (after key pairing)",variable=self.auto).pack(anchor="w")
        ttk.Label(frame,textvariable=self.key_status,foreground="#b2b1b9").pack(anchor="w")
        ttk.Separator(frame).pack(fill="x",pady=9)
        ttk.Checkbutton(frame,text="OBS integration",variable=self.obs).pack(anchor="w")
        pr=ttk.Frame(frame);pr.pack(fill="x",pady=3);ttk.Label(pr,text="Password").pack(side="left");ttk.Entry(pr,textvariable=self.pwd,show="•").pack(side="left",fill="x",expand=True,padx=(10,0))
        row=ttk.Frame(frame);row.pack(fill="x")
        ttk.Checkbutton(row,text="IPv6",variable=self.ipv6).pack(side="left");ttk.Label(row,text="Port").pack(side="left",padx=(12,4));ttk.Entry(row,textvariable=self.port,width=6).pack(side="left")
        ttk.Checkbutton(frame,text="Remember OBS password securely on this Windows account",variable=self.remember).pack(anchor="w")
        ttk.Separator(frame).pack(fill="x",pady=9)
        row=ttk.Frame(frame);row.pack(fill="x")
        ttk.Label(row,text="On-screen notifications").pack(side="left")
        ttk.Combobox(row,textvariable=self.mode,values=("All changes","Mute only","Off"),state="readonly",width=14).pack(side="right")
        self.mode.trace_add("write",self.mode_changed)
        self.startup=tk.BooleanVar(value=startup_enabled())
        ttk.Checkbutton(frame,text="Start ReDeck Legacy when I sign in to Windows",variable=self.startup,
                        command=self.change_startup,state="disabled").pack(anchor="w",pady=(9,0))
        row=ttk.Frame(frame);row.pack(fill="x",pady=(7,0))
        ttk.Button(row,text="Data folder",command=self.open_data).pack(side="left",padx=(0,5))
        ttk.Button(row,text="Edit shortcuts",command=self.edit_apps).pack(side="left",padx=5)
        ttk.Button(row,text="Measure RAM",command=self.measure_ram).pack(side="left",padx=5)
        ttk.Button(row,text="Pair iPod",command=self.show_pairing).pack(side="left",padx=5)
        ttk.Button(frame,text="Reset app pairing…",command=self.reset_pairing).pack(anchor="w",pady=(6,0))
        row=ttk.Frame(frame);row.pack(fill="x",pady=12)
        ttk.Button(row,text="Start",command=self.start,style="Primary.TButton").pack(side="left",fill="x",expand=True,padx=(0,4))
        ttk.Button(row,text="Retry",command=lambda:self.supervisor.submit("retry")).pack(side="left",fill="x",expand=True,padx=4)
        ttk.Button(row,text="Stop",command=lambda:self.supervisor.submit("stop")).pack(side="left",fill="x",expand=True,padx=4)
        ttk.Button(row,text="Exit",command=self.quit).pack(side="left",fill="x",expand=True,padx=(4,0))
        self.logbox=tk.Text(frame,height=6,wrap="word",bg="#1d1d22",fg="#d4d3da",borderwidth=0,font=("Consolas",9));self.logbox.pack(fill="both",expand=True);self.logbox.configure(state="disabled")
        self.native=None
        try:self.native=NativeWindows(root,self.show,self.quit)
        except Exception as e:self.log("Tray/OSD unavailable: "+type(e).__name__+" "+str(e))
        root.protocol("WM_DELETE_WINDOW",self.on_close)
        self.supervisor=Supervisor(Path(__file__).resolve(),lambda k,v:self.events.put((k,v)));self.supervisor.start_thread()
        self.refresh_key();root.after(100,self.tick)
    def change_startup(self):
        try:
            if self.startup.get():
                if not messagebox.askyesno("Start with Windows","Launch ReDeck Legacy and restore saved connection options when you sign in?"):
                    self.startup.set(startup_enabled());return
            set_startup(self.startup.get())
        except Exception as e:
            self.startup.set(startup_enabled());messagebox.showerror("Startup",str(e))
    def open_data(self):
        USER_DATA.mkdir(parents=True,exist_ok=True);os.startfile(str(USER_DATA))
    def edit_apps(self):
        try:
            if getattr(sys,"frozen",False):
                subprocess.Popen([sys.executable,"--apps"],creationflags=subprocess.CREATE_NO_WINDOW)
            else:subprocess.Popen([sys.executable,str(Path(__file__)),"--apps"],creationflags=subprocess.CREATE_NO_WINDOW)
        except OSError as e:messagebox.showerror("Shortcuts",str(e))
    def measure_ram(self):
        try:
            import psutil
            me=psutil.Process()
            total=0;count=0
            for p in [me]+me.children(recursive=True):
                try:
                    if p.pid!=me.pid:
                        argv=p.cmdline()
                        if not (Path(p.exe()).name.casefold() in ("pcdeck.exe","redecklegacy.exe","ssh.exe") or
                                any(a in ("--worker","--uia-worker","--apps") for a in argv)):
                            continue
                    total+=p.memory_info().rss;count+=1
                except (psutil.NoSuchProcess,psutil.AccessDenied):pass
            self.log(f"RAM: {total/1048576:.1f} MiB summed working set ({count} processes; shared pages may be counted twice)")
        except Exception as e:self.log("RAM measurement failed: "+str(e))
    def auto_start(self):
        if self.obs.get() and not self.pwd.get():
            self.log("OBS password not saved. Enter it and press Start.");return
        self.start()
        if self.native:self.root.withdraw()
    def refresh_key(self):self.key_status.set("Dedicated SSH key exists" if KEY.is_file() else "SSH key not paired yet")
    def mode_changed(self,*args):
        if getattr(self,"native",None) and self.mode.get()=="Off":self.native.hide()
        try:
            settings=load_settings();settings["notifications"]=self.mode.get();save_settings(settings)
        except OSError:pass
    def log(self,line):
        self.logbox.configure(state="normal");self.logbox.insert("end",str(line)+"\n")
        if int(self.logbox.index("end-1c").split(".")[0])>100:self.logbox.delete("1.0","20.0")
        self.logbox.see("end");self.logbox.configure(state="disabled")
    def show_pairing(self):
        if not self.supervisor.ready or not self.supervisor.forwarded:
            messagebox.showinfo("Pair iPod","Start the 4.3 companion and wait for the USB tunnel to be confirmed first.")
            return
        try:data=pairing_request("start")
        except Exception:
            messagebox.showerror("Pairing","Pairing unavailable. Check that ReDeck 4.3 is connected.")
            return
        try:
            messagebox.showinfo("Pair your iPod","On your own iPod, tap Pair iPod and enter this one-time code.\n\n"+data["code"]+"\n\nExpires in 90 seconds; five attempts allowed. Keep this window open while pairing. Closing it cancels the code. Do not share the code.")
        finally:
            try:pairing_request("cancel")
            except Exception:pass  # Code still expires server-side.

    def reset_pairing(self):
        if not messagebox.askyesno("Reset app pairing",
                "Stop ReDeck and replace its control credential? All previously paired 4.3 iPods must pair again. Your USB SSH key, shortcuts, OBS settings and lyrics will stay unchanged.",
                default="no"):
            return
        self.supervisor.submit("reset_pairing")

    def start(self):
        try:ensure_key()
        except Exception:
            messagebox.showerror("Pairing","Cannot create or read the Windows pairing key. No key was replaced.")
            return
        try:
            port=int(self.port.get())
            if not 1<=port<=65535:raise ValueError()
        except ValueError:messagebox.showerror("OBS","Enter a valid port number.");return
        if self.auto.get() and not KEY.is_file():
            messagebox.showinfo("Pair iPod","Run pair_pcdeck.ps1 once while the backend is running in manual tunnel mode. Then enable automatic USB tunnel and press Start.");return
        opts={"obs_enabled":self.obs.get(),"obs_ipv6":self.ipv6.get(),"obs_port":port,
            "auto_tunnel":self.auto.get(),"key":str(KEY),"obs_password":self.pwd.get()}
        settings={k:v for k,v in opts.items() if k not in ("obs_password","key")}
        settings["notifications"]=self.mode.get()
        if self.remember.get() and self.pwd.get():
            try:settings["obs_dpapi"]=protect(self.pwd.get())
            except Exception as e:messagebox.showerror("Password","Windows could not encrypt the password: "+str(e));return
        try:save_settings(settings)
        except OSError as e:messagebox.showerror("Settings",str(e));return
        self.supervisor.submit("start",opts);self.refresh_key()
    def show(self):
        self.root.deiconify();self.root.lift()
        self.refresh_key()
    def on_close(self):
        if self.native:self.root.withdraw()
        else:self.quit()
    def quit(self):
        if self.closing:return
        self.closing=True;self.status_text.set("Stopping companion…");self.supervisor.submit("exit")
    def tick(self):
        if self.native:
            try:win32gui.PumpWaitingMessages()
            except Exception:pass
        last_notice=None
        while True:
            try:kind,value=self.events.get_nowait()
            except queue.Empty:break
            if kind=="status":
                self.status_text.set(value)
                color="#73dca0" if value=="USB connected · tunnel confirmed" else ("#b2b1b9" if value=="Stopped" else "#ffc477")
                self.status_label.configure(foreground=color)
                self.log(value)
            elif kind=="log":self.log(value)
            elif kind=="notice":last_notice=value
            elif kind=="pair_reset":
                if value:
                    messagebox.showinfo("Pairing reset","Click Start, wait for USB, then use Pair iPod on Windows and the iPod. The old app credential is no longer valid.")
                else:
                    messagebox.showerror("Pairing reset failed","No successful reset was confirmed. Exit other ReDeck instances normally and retry. Do not delete key files manually.")
            elif kind=="closed":
                if self.native:self.native.close()
                self.root.destroy();return
        if last_notice and self.native and not self.closing:
            mode=self.mode.get()
            if mode=="All changes" or (mode=="Mute only" and last_notice.get("mute_action")):self.native.display(last_notice)
        self.root.after(100,self.tick)

def main():
    # Per-login-session mutex: prevents duplicate companions, not unrelated Python apps.
    kernel=ctypes.WinDLL("kernel32",use_last_error=True);kernel.CreateMutexW.restype=ctypes.c_void_p;kernel.CreateMutexW.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_wchar_p];kernel.CloseHandle.argtypes=[ctypes.c_void_p]
    h=kernel.CreateMutexW(None,0,"Local\\PCDeckCompanion390")
    if not h or ctypes.get_last_error()==183:
        root=tk.Tk();root.withdraw();messagebox.showinfo("ReDeck Legacy","PC Deck or ReDeck is already running. Check the system tray.");root.destroy()
        if h:kernel.CloseHandle(h)
        return
    try:
        root=tk.Tk();app=App(root)
        if sys.argv[1:]==["--autostart"]:root.after(250,app.auto_start)
        root.mainloop()
    finally:kernel.CloseHandle(h)

if __name__=="__main__":
    if sys.argv[1:]==["--apps"]:
        import pcdeck_apps361 as apps
        USER_DATA.mkdir(parents=True,exist_ok=True)
        apps.CONFIG=USER_DATA/"pcdeck_apps_local.json"
        apps.configure()
    else:main()
