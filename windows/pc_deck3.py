from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from redeck_limits import BoundedConnections
from urllib.parse import urlparse, parse_qs
import base64
import ctypes
import gc
import hmac
import json
import os
import socket
import subprocess
import threading

HOST = "127.0.0.1"
PORT = 18780
VERSION = "v3.0-alpha"
PIN = None  # Set by the authenticated companion before listening.
from redeck_auth import validate_transport, validate_headers, valid_token, PairingWindow
PAIRING = PairingWindow()

# ---------------------------------------------------------------------------
# Web page. Written for iOS 6 Safari: ES5 JavaScript only, no flexbox, no fetch,
# -webkit- prefixes where needed. Every request carries a timestamp because
# iOS 6 caches AJAX POST requests, which would silently swallow repeated taps.
# ---------------------------------------------------------------------------
PAGE = r"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black">
<title>PC Deck 3.0</title>
<style>
* { -webkit-box-sizing:border-box; box-sizing:border-box; -webkit-tap-highlight-color:rgba(0,0,0,0); }
body { margin:0; padding:10px; background:#111019; color:#eef1f5; font-family:Helvetica,Arial,sans-serif;
       -webkit-user-select:none; -webkit-text-size-adjust:100%; }
h1 { font-size:22px; text-align:center; margin:6px 0 4px; font-weight:bold; }
#status { text-align:center; font-size:13px; min-height:18px; margin-bottom:10px; }
#status.ok { color:#8fd49b; }
#status.bad { color:#ffb36b; }
.card { background:#252033; border:1px solid #2c3541; border-radius:12px; padding:10px; margin:0 0 12px; }
h2 { font-size:15px; color:#a9b6c6; margin:0 0 8px; font-weight:bold; }
.val { float:right; color:#eef1f5; }
.note { font-size:12px; line-height:1.4; color:#8996a6; margin:6px 0 0; }
table.row { width:100%; border-collapse:separate; border-spacing:6px 0; table-layout:fixed; }
table.row2 { width:100%; border-collapse:collapse; table-layout:fixed; }
table.row2 td.sl { padding-right:10px; }
table.row2 td.mc { width:78px; }
button { -webkit-appearance:none; width:100%; height:54px; border:0; border-radius:10px; color:#fff;
         font-size:16px; font-weight:bold; background:#493467; background:-webkit-linear-gradient(#594080,#35264f); }
button.mini { height:40px; font-size:14px; }
button:active { background:#5b7498; }
button.on { background:#a84a32; }
input[type=range] { width:100%; margin:8px 0; }
.app { border-top:1px solid #2c3541; padding-top:8px; margin-top:8px; }
.app:first-child { border-top:0; margin-top:0; padding-top:0; }
.apphead { font-size:15px; margin-bottom:2px; overflow:hidden; white-space:nowrap; }
.appname { display:inline-block; max-width:70%; overflow:hidden; text-overflow:ellipsis; vertical-align:bottom; }
.dot { display:inline-block; width:9px; height:9px; border-radius:5px; background:#3a4350; margin-right:7px; }
.dot.live { background:#5fd17a; }
</style>
</head>
<body>
<h1>PC Deck 3.0</h1>
<div id="status" class="ok">Connecting...</div>

<div class="card">
  <h2>Master volume <span id="mvol" class="val">-</span></h2>
  <input type="range" id="mslider" min="0" max="100" value="0">
  <table class="row"><tr>
    <td><button onclick="key('vol_down')">- Vol</button></td>
    <td><button id="mmute" onclick="masterMute()">Mute</button></td>
    <td><button onclick="key('vol_up')">+ Vol</button></td>
  </tr></table>
</div>

<div class="card">
  <h2>App volume</h2>
  <div id="apps" class="note">Loading...</div>
  <div class="note">Apps appear here after they first play sound. Each slider controls only that app.</div>
</div>

<div class="card">
  <h2>Screen brightness <span id="bval" class="val">-</span></h2>
  <input type="range" id="bslider" min="5" max="100" value="50">
  <table class="row"><tr>
    <td><button onclick="bright(-10)">- Dim</button></td>
    <td><button onclick="bright(10)">+ Bright</button></td>
  </tr></table>
  <div id="bnote" class="note"></div>
</div>

<div class="card">
  <h2>Media</h2>
  <table class="row"><tr>
    <td><button onclick="key('previous')">Previous</button></td>
    <td><button onclick="key('play_pause')">Play / Pause</button></td>
    <td><button onclick="key('next')">Next</button></td>
  </tr></table>
</div>

<div class="card">
  <h2>Windows</h2>
  <table class="row"><tr>
    <td><button onclick="lockPc()">Lock PC</button></td>
  </tr></table>
</div>

<script type="text/javascript">
var lastAction = 0;
var lastSent = {};
var pin = "";
try { pin = window.localStorage.getItem("deckpin") || ""; } catch (e) {}

function $(id) { return document.getElementById(id); }
function now() { return new Date().getTime(); }

function setStatus(text, bad) {
  var s = $("status");
  s.innerHTML = "";
  s.appendChild(document.createTextNode(text));
  s.className = bad ? "bad" : "ok";
}

function askPin() {
  var p = window.prompt("Enter the PIN shown on your PC setup", "");
  if (p !== null) {
    pin = p;
    try { window.localStorage.setItem("deckpin", p); } catch (e) {}
    loadAudio();
    loadBrightness();
  }
}

function api(method, path, cb) {
  var x = new XMLHttpRequest();
  x.open(method, path + (path.indexOf("?") < 0 ? "?" : "&") + "_=" + now(), true);
  x.setRequestHeader("X-Deck", "1");
  if (pin) { x.setRequestHeader("X-Deck-Pin", pin); }
  x.onreadystatechange = function () {
    if (x.readyState != 4) { return; }
    if (x.status == 401) { askPin(); return; }
    var data = null;
    try { data = JSON.parse(x.responseText); } catch (e) {}
    if (cb) { cb(x.status, data); }
  };
  x.send(method == "POST" ? "" : null);
}

function errText(st, d) {
  if (st === 0) { return "Cannot reach the PC. Is PC Deck still running?"; }
  return (d && d.error) ? d.error : ("Error " + st);
}

function act(path, label, after) {
  lastAction = now();
  api("POST", path, function (st, d) {
    if (st == 200) { setStatus("Sent: " + label, false); }
    else { setStatus(errText(st, d), true); }
    if (after) { after(st, d); }
  });
}

function sendNow(id, path, label) { lastSent[id] = now(); act(path, label); }
function sendThrottled(id, path, label) {
  if (lastSent[id] && now() - lastSent[id] < 250) { return; }
  sendNow(id, path, label);
}

function bindSlider(el, label, id, pathFn, text, live) {
  var touch = function () { lastAction = now(); };
  el.addEventListener("touchstart", touch, false);
  el.addEventListener("touchmove", touch, false);
  el.addEventListener("touchend", touch, false);
  el.addEventListener("input", function () {
    lastAction = now();
    label.innerHTML = el.value + "%";
    if (live) { sendThrottled(id, pathFn(el.value), text); }
  }, false);
  el.addEventListener("change", function () {
    label.innerHTML = el.value + "%";
    sendNow(id, pathFn(el.value), text);
  }, false);
}

/* ---------- media keys, lock ---------- */
function key(name) {
  act("/api/key/" + name, name, function () { setTimeout(loadAudio, 500); });
}
function lockPc() {
  if (window.confirm("Lock this PC?")) { act("/api/lock", "lock"); }
}

/* ---------- master volume ---------- */
function renderMaster(m) {
  $("mslider").value = m.volume;
  $("mvol").innerHTML = m.volume + "%";
  $("mmute").className = m.muted ? "on" : "";
  $("mmute").innerHTML = m.muted ? "Muted" : "Mute";
}
function masterMute() {
  act("/api/master?mute=toggle", "mute", function () { loadAudio(); });
}

/* ---------- per-app volume ---------- */
var rows = {};
var rowSig = null;

function makeRow(a) {
  var el = document.createElement("div");
  el.className = "app";
  el.innerHTML =
    '<div class="apphead"><span class="dot"></span><span class="appname"></span><span class="val"></span></div>' +
    '<table class="row2"><tr><td class="sl"><input type="range" min="0" max="100" value="0"></td>' +
    '<td class="mc"><button class="mini">Mute</button></td></tr></table>';
  var r = {
    el: el,
    dot: el.querySelector(".dot"),
    val: el.querySelector(".val"),
    slider: el.querySelector("input"),
    mute: el.querySelector("button")
  };
  el.querySelector(".appname").textContent = a.name;
  var base = "/api/app?id=" + encodeURIComponent(a.id);
  bindSlider(r.slider, r.val, "app:" + a.id, function (v) { return base + "&value=" + v; }, a.name, true);
  r.mute.onclick = function () {
    act(base + "&mute=toggle", a.name + " mute", function () { loadAudio(); });
  };
  rows[a.id] = r;
  return el;
}

function updateRow(r, a) {
  r.slider.value = a.volume;
  r.val.innerHTML = a.volume + "%";
  r.mute.className = a.muted ? "mini on" : "mini";
  r.mute.innerHTML = a.muted ? "Muted" : "Mute";
  r.dot.className = a.active ? "dot live" : "dot";
}

function renderApps(apps) {
  var box = $("apps");
  var ids = [], i;
  for (i = 0; i < apps.length; i++) { ids.push(apps[i].id); }
  var sig = ids.join("|");
  if (sig !== rowSig) {
    rowSig = sig;
    rows = {};
    box.innerHTML = "";
    box.className = "";
    if (apps.length === 0) {
      box.className = "note";
      box.innerHTML = "No apps have played sound yet. Start playing something on the PC.";
      return;
    }
    for (i = 0; i < apps.length; i++) { box.appendChild(makeRow(apps[i])); }
  }
  for (i = 0; i < apps.length; i++) {
    if (rows[apps[i].id]) { updateRow(rows[apps[i].id], apps[i]); }
  }
}

function loadAudio() {
  api("GET", "/api/audio", function (st, d) {
    if (st != 200 || !d) { setStatus(errText(st, d), true); return; }
    if (!d.available) {
      $("mslider").disabled = true;
      rowSig = null;
      $("apps").className = "note";
      $("apps").innerHTML = "Per-app volume is off. On the PC run: pip install pycaw, then restart PC Deck. (" +
        String(d.error || "").replace(/</g, "&lt;") + ")";
      return;
    }
    $("mslider").disabled = false;
    renderMaster(d.master);
    renderApps(d.apps);
  });
}

/* ---------- brightness ---------- */
function setBright(v) { $("bslider").value = v; $("bval").innerHTML = v + "%"; }
function bright(step) {
  var v = parseInt($("bslider").value, 10) + step;
  if (v < 5) { v = 5; }
  if (v > 100) { v = 100; }
  setBright(v);
  sendNow("bright", "/api/brightness?value=" + v, "brightness " + v + "%");
  $("bnote").innerHTML = "";
}
function loadBrightness() {
  api("GET", "/api/brightness", function (st, d) {
    if (st == 200 && d) {
      setBright(d.value);
      $("bnote").innerHTML = "";
    } else {
      $("bnote").innerHTML = errText(st, d).replace(/</g, "&lt;");
    }
  });
}

/* ---------- start ---------- */
bindSlider($("mslider"), $("mvol"), "master",
  function (v) { return "/api/master?value=" + v; }, "master volume", true);
bindSlider($("bslider"), $("bval"), "bright",
  function (v) { return "/api/brightness?value=" + v; }, "brightness", false);

function poll() {
  if (now() - lastAction > 2000) { loadAudio(); }
  setTimeout(poll, 3000);
}
loadAudio();
loadBrightness();
setTimeout(poll, 3000);
</script>
</body>
</html>
"""
PAGE_BYTES = PAGE.encode("utf-8")

# ---------------------------------------------------------------------------
# Keys and lock
# ---------------------------------------------------------------------------
# Windows multimedia virtual-key codes
KEYS = {
    "vol_up": 0xAF, "vol_down": 0xAE, "mute": 0xAD,
    "play_pause": 0xB3, "previous": 0xB1, "next": 0xB0,
}
KEYEVENTF_KEYUP = 0x0002


def press_key(vk):
    user32 = ctypes.windll.user32
    user32.keybd_event(vk, 0, 0, 0)
    user32.keybd_event(vk, 0, KEYEVENTF_KEYUP, 0)


# ---------------------------------------------------------------------------
# Brightness: laptop panel (WMI) first, then external monitors (DDC/CI)
# ---------------------------------------------------------------------------
CREATE_NO_WINDOW = 0x08000000
BRIGHT_LOCK = threading.Lock()
_bright_pref = 0  # index of the backend that worked last time


def _run_ps(body):
    script = (
        "$ProgressPreference='SilentlyContinue'\n"
        "try {\n" + body + "\n} catch { [Console]::Error.Write($_.Exception.Message); exit 2 }\n"
    )
    enc = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
    p = subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
         "-EncodedCommand", enc],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20,
        creationflags=CREATE_NO_WINDOW,
    )
    out = p.stdout.decode("utf-8", "replace").strip()
    err = p.stderr.decode("utf-8", "replace").strip()
    if p.returncode != 0:
        raise RuntimeError((err or out or "PowerShell failed")[-250:])
    return out


def wmi_get():
    out = _run_ps(
        "$b = @(Get-WmiObject -Namespace root\\wmi -Class WmiMonitorBrightness)\n"
        "if ($b.Count -eq 0) { throw 'Windows reports no controllable laptop panel' }\n"
        "[Console]::Out.Write([int]$b[0].CurrentBrightness)"
    )
    return int(out)


def wmi_set(pct):
    _run_ps(
        "$m = @(Get-WmiObject -Namespace root\\wmi -Class WmiMonitorBrightnessMethods)\n"
        "if ($m.Count -eq 0) { throw 'Windows reports no controllable laptop panel' }\n"
        "foreach ($i in $m) { [void]$i.WmiSetBrightness(1, %d) }" % int(pct)
    )


def _physical_monitors():
    """Return a list of (array, count) of PHYSICAL_MONITOR structures for all displays."""
    from ctypes import wintypes

    class PHYSICAL_MONITOR(ctypes.Structure):
        _pack_ = 1
        _fields_ = [("hPhysicalMonitor", wintypes.HANDLE),
                    ("szPhysicalMonitorDescription", ctypes.c_wchar * 128)]

    user32 = ctypes.windll.user32
    dxva2 = ctypes.windll.dxva2
    proc_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HANDLE, wintypes.HDC,
                                   ctypes.POINTER(wintypes.RECT), wintypes.LPARAM)
    user32.EnumDisplayMonitors.argtypes = [wintypes.HDC, ctypes.POINTER(wintypes.RECT),
                                           proc_type, wintypes.LPARAM]
    user32.EnumDisplayMonitors.restype = wintypes.BOOL
    dxva2.GetNumberOfPhysicalMonitorsFromHMONITOR.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
    dxva2.GetPhysicalMonitorsFromHMONITOR.argtypes = [wintypes.HANDLE, wintypes.DWORD,
                                                      ctypes.POINTER(PHYSICAL_MONITOR)]
    dxva2.GetMonitorBrightness.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.DWORD)] * 3
    dxva2.SetMonitorBrightness.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    dxva2.DestroyPhysicalMonitors.argtypes = [wintypes.DWORD, ctypes.POINTER(PHYSICAL_MONITOR)]

    handles = []

    def cb(hmon, hdc, rect, lparam):
        handles.append(hmon)
        return True

    proc = proc_type(cb)  # keep a reference alive during the call
    user32.EnumDisplayMonitors(None, None, proc, 0)

    found = []
    for h in handles:
        n = wintypes.DWORD()
        if not dxva2.GetNumberOfPhysicalMonitorsFromHMONITOR(h, ctypes.byref(n)) or n.value == 0:
            continue
        arr = (PHYSICAL_MONITOR * n.value)()
        if not dxva2.GetPhysicalMonitorsFromHMONITOR(h, n.value, arr):
            continue
        found.append((arr, n.value))
    return found, dxva2, wintypes


def _ddc_each(fn):
    """Call fn(handle, dxva2, wintypes) for every physical monitor; always release handles."""
    found, dxva2, wintypes = _physical_monitors()
    try:
        for arr, count in found:
            for i in range(count):
                fn(arr[i].hPhysicalMonitor, dxva2, wintypes)
    finally:
        for arr, count in found:
            dxva2.DestroyPhysicalMonitors(count, arr)


def ddc_get():
    result = []

    def fn(handle, dxva2, wintypes):
        if result:
            return
        lo, cur, hi = wintypes.DWORD(), wintypes.DWORD(), wintypes.DWORD()
        if dxva2.GetMonitorBrightness(handle, ctypes.byref(lo), ctypes.byref(cur), ctypes.byref(hi)):
            span = max(1, hi.value - lo.value)
            result.append(int(round((cur.value - lo.value) * 100.0 / span)))

    _ddc_each(fn)
    if not result:
        raise RuntimeError("No monitor answered DDC/CI. Turn DDC/CI on in the monitor's on-screen menu")
    return result[0]


def ddc_set(pct):
    done = []

    def fn(handle, dxva2, wintypes):
        lo, cur, hi = wintypes.DWORD(), wintypes.DWORD(), wintypes.DWORD()
        if not dxva2.GetMonitorBrightness(handle, ctypes.byref(lo), ctypes.byref(cur), ctypes.byref(hi)):
            return
        target = lo.value + int(round((hi.value - lo.value) * pct / 100.0))
        if dxva2.SetMonitorBrightness(handle, target):
            done.append(1)

    _ddc_each(fn)
    if not done:
        raise RuntimeError("No monitor accepted DDC/CI brightness. Turn DDC/CI on in the monitor's on-screen menu")


BACKENDS = [
    ("Laptop panel", wmi_get, wmi_set),
    ("External monitor", ddc_get, ddc_set),
]


def _try_backends(op):
    """op is 1 (get) or 2 (set) index into BACKENDS tuples. Tries the last working one first."""
    global _bright_pref
    order = [_bright_pref] + [i for i in range(len(BACKENDS)) if i != _bright_pref]
    errors = []
    for i in order:
        try:
            result = op(BACKENDS[i])
            _bright_pref = i
            return result
        except Exception as exc:
            errors.append("%s: %s" % (BACKENDS[i][0], str(exc) or exc.__class__.__name__))
    raise RuntimeError("Brightness is not supported here. " + " | ".join(errors))


def brightness_get():
    with BRIGHT_LOCK:
        return _try_backends(lambda b: b[1]())


def brightness_set(pct):
    with BRIGHT_LOCK:
        _try_backends(lambda b: b[2](pct))
    return pct


# ---------------------------------------------------------------------------
# Audio: master volume and per-app volume through Windows Core Audio (pycaw)
# ---------------------------------------------------------------------------
AUDIO_LOCK = threading.Lock()
try:
    import comtypes
    import psutil
    from comtypes import CLSCTX_ALL
    from pycaw.pycaw import AudioUtilities, IAudioEndpointVolume
    AUDIO_OK = True
    AUDIO_IMPORT_ERROR = ""
except Exception as _exc:  # missing package
    AUDIO_OK = False
    AUDIO_IMPORT_ERROR = "%s: %s" % (_exc.__class__.__name__, _exc)

FRIENDLY = {
    "msedge": "Microsoft Edge", "chrome": "Google Chrome", "firefox": "Firefox",
    "vlc": "VLC", "spotify": "Spotify", "discord": "Discord", "brave": "Brave",
    "opera": "Opera", "teams": "Microsoft Teams", "ms-teams": "Microsoft Teams",
    "zoom": "Zoom", "wmplayer": "Windows Media Player", "steam": "Steam",
}


def com_call(fn):
    """Run fn on this thread with COM initialised. Return plain Python data only."""
    def wrapper(*args, **kwargs):
        with AUDIO_LOCK:
            comtypes.CoInitialize()
            try:
                return fn(*args, **kwargs)
            finally:
                gc.collect()
                comtypes.CoUninitialize()
    return wrapper


def _endpoint():
    dev = AudioUtilities.GetSpeakers()
    ev = getattr(dev, "EndpointVolume", None)  # newer pycaw
    if ev is not None:
        return ev
    iface = dev.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)  # older pycaw
    return ctypes.cast(iface, ctypes.POINTER(IAudioEndpointVolume))


def _master_state(ev):
    return {"volume": int(round(ev.GetMasterVolumeLevelScalar() * 100)), "muted": bool(ev.GetMute())}


def _sessions():
    """Yield (key, display_name, simple_volume, is_active) for each live audio session."""
    out = []
    for s in AudioUtilities.GetAllSessions():
        try:
            state = s._ctl.GetState()  # 0 inactive, 1 active, 2 expired
        except Exception:
            state = 1
        if state == 2:
            continue
        try:
            pid = int(s.ProcessId)
        except Exception:
            pid = 0
        if pid == 0:
            key, name = "system sounds", "System sounds"
        else:
            try:
                exe = psutil.Process(pid).name()
            except Exception:
                continue
            key = exe.lower()
            if key.endswith(".exe"):
                key = key[:-4]
            name = FRIENDLY.get(key, key[:1].upper() + key[1:])
        try:
            vol = s.SimpleAudioVolume
        except Exception:
            continue
        out.append((key, name, vol, state == 1))
    return out


@com_call
def audio_state():
    master = _master_state(_endpoint())
    groups = {}
    for key, name, vol, active in _sessions():
        g = groups.setdefault(key, {"id": key, "name": name, "volume": None, "muted": False, "active": False})
        if g["volume"] is None:
            g["volume"] = int(round(vol.GetMasterVolume() * 100))
            g["muted"] = bool(vol.GetMute())
        g["active"] = g["active"] or active
    apps = sorted(groups.values(), key=lambda g: g["name"].lower())
    return {"available": True, "master": master, "apps": apps}


@com_call
def master_set(value, mute):
    ev = _endpoint()
    if value is not None:
        ev.SetMasterVolumeLevelScalar(value / 100.0, None)
        if value > 0 and ev.GetMute():
            ev.SetMute(0, None)
    if mute == "toggle":
        ev.SetMute(0 if ev.GetMute() else 1, None)
    elif mute is not None:
        ev.SetMute(1 if mute else 0, None)
    return _master_state(ev)


@com_call
def app_set(app_id, value, mute):
    matched = [vol for key, name, vol, active in _sessions() if key == app_id]
    if not matched:
        raise LookupError("That app is no longer playing audio")
    if mute == "toggle":
        mute = not bool(matched[0].GetMute())
    for vol in matched:
        if value is not None:
            vol.SetMasterVolume(value / 100.0, None)
            if value > 0 and mute is None and vol.GetMute():
                vol.SetMute(0, None)
        if mute is not None:
            vol.SetMute(1 if mute else 0, None)
    return {"volume": int(round(matched[0].GetMasterVolume() * 100)), "muted": bool(matched[0].GetMute())}


def audio_state_safe():
    if not AUDIO_OK:
        return {"available": False, "error": AUDIO_IMPORT_ERROR}
    try:
        return audio_state()
    except Exception as exc:
        return {"available": False, "error": "%s: %s" % (exc.__class__.__name__, exc)}


# ---------------------------------------------------------------------------
# HTTP handling
# ---------------------------------------------------------------------------
class NotFound(Exception):
    pass


def qget(q, name, default=None):
    v = q.get(name)
    return v[0] if v else default


def qpct(q):
    raw = qget(q, "value")
    if raw is None:
        return None
    return max(0, min(100, int(raw)))


def qmute(q):
    m = qget(q, "mute")
    if m is None:
        return None
    if m == "toggle":
        return "toggle"
    if m in ("1", "0"):
        return m == "1"
    raise ValueError("Bad mute value")


def need_audio():
    if not AUDIO_OK:
        raise RuntimeError("Audio control needs: pip install pycaw (%s)" % AUDIO_IMPORT_ERROR)


def dispatch(method, path, q):
    if method == "GET":
        if path == "/api/health":
            return {"ok": True, "version": VERSION}
        if path == "/api/audio":
            return audio_state_safe()
        if path == "/api/brightness":
            return {"value": brightness_get()}
        raise NotFound()
    if path.startswith("/api/key/"):
        name = path[len("/api/key/"):]
        if name not in KEYS:
            raise NotFound()
        press_key(KEYS[name])
        return {"ok": True}
    if path == "/api/lock":
        if not ctypes.windll.user32.LockWorkStation():
            raise RuntimeError("Windows refused to lock the workstation")
        return {"ok": True}
    if path == "/api/brightness":
        value = qpct(q)
        if value is None:
            raise ValueError("Missing value")
        return {"value": brightness_set(value)}
    if path == "/api/master":
        need_audio()
        return master_set(qpct(q), qmute(q))
    if path == "/api/app":
        need_audio()
        app_id = qget(q, "id")
        if not app_id:
            raise ValueError("Missing app id")
        return app_set(app_id, qpct(q), qmute(q))
    raise NotFound()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def handle(self):
        try:
            super().handle()
        except (ConnectionError, TimeoutError):
            pass  # iOS often drops connections; ignore

    def _send(self, code, body, ctype):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        self.end_headers()
        self.wfile.write(body)

    def _json(self, code, obj):
        self._send(code, json.dumps(obj).encode("utf-8"), "application/json; charset=utf-8")

    def setup(self):
        super().setup()
        self.connection.settimeout(15)

    def _authorized(self):
        status = validate_headers(self.headers, PIN, self.server.server_port)
        if status != 200:
            self._json(status, {"error": "Pairing required" if status == 401 else "Request rejected"})
            return False
        return True

    def _api(self, method, parsed):
        if not self._authorized():
            return
        try:
            q = parse_qs(parsed.query, keep_blank_values=True, max_num_fields=32, strict_parsing=True)
            if any(len(v) != 1 for v in q.values()):
                raise ValueError("Repeated request parameter")
            result = dispatch(method, parsed.path, q)
        except NotFound:
            self._json(404, {"error": "Unknown action"})
        except LookupError as exc:
            self._json(404, {"error": str(exc)})
        except ValueError as exc:
            self._json(400, {"error": str(exc)})
        except Exception as exc:
            self._json(500, {"error": "Control unavailable; check the companion"})
        else:
            self._json(200, result)

    def _pair(self, method, parsed):
        if method != "POST" or parsed.query or parsed.fragment or self.path != parsed.path:
            self._json(400, {"error": "Invalid pairing request"})
            return
        if parsed.path in ("/api/pair/start", "/api/pair/cancel"):
            if not self._authorized():
                return
            if parsed.path.endswith("/start"):
                self._json(200, PAIRING.start())
            else:
                PAIRING.cancel()
                self._json(200, {"ok": True})
            return
        if parsed.path != "/api/pair/claim":
            self._json(404, {"error": "Not found"})
            return
        status = validate_transport(self.headers, self.server.server_port)
        if status != 200 or not valid_token(PIN):
            self._json(status if status != 200 else 401, {"error": "Pairing unavailable"})
            return
        values = self.headers.get_all("X-ReDeck-Pair-Code", [])
        code = values[0] if len(values) == 1 else None
        if not PAIRING.claim(code):
            self._json(401, {"error": "Code incorrect, expired or used"})
            return
        self._json(200, {"key": PIN})

    def _route(self, method):
        if len(self.path) > 8192 or not self.path.startswith("/api/"):
            self._json(404, {"error": "Not found"})
            return
        try:
            parsed = urlparse(self.path)
        except ValueError:
            self._json(400, {"error": "Invalid request"})
            return
        if parsed.path.startswith("/api/pair/"):
            self._pair(method, parsed)
        else:
            self._api(method, parsed)

    def do_GET(self):
        self._route("GET")

    def do_POST(self):
        self._route("POST")

    def log_message(self, fmt, *args):
        pass  # Avoid request metadata and credential logging.


class DeckServer(BoundedConnections, ThreadingHTTPServer):
    max_connections = 16
    # On Windows, SO_REUSEADDR lets a second server share a port with an old one,
    # and the old one keeps answering. Bind exclusively so a clash is an error.
    allow_reuse_address = False

    def server_bind(self):
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()



# Use the already verified USB transport without altering its protocol.
import pc_deck_usb_test as usb

def main():
    if os.name != "nt":
        raise SystemExit("Run on Windows, not Ubuntu.")
    if not valid_token(PIN):
        raise SystemExit("Start via the paired ReDeck 4.3 companion.")
    try:
        device = usb.choose_device()
        serial = device.get("Properties", {}).get("SerialNumber")
        if not serial:
            raise RuntimeError("No USB device serial reported")
        with usb.Proxy((HOST, usb.SSH_PROXY_PORT), usb.SSHRelay) as proxy:
            proxy.device_serial = serial
            with DeckServer((HOST, PORT), Handler) as server:
                thread = threading.Thread(target=proxy.serve_forever, daemon=True)
                thread.start()
                print("PC Deck 3.0 alpha | USB relay: 127.0.0.1:2222", flush=True)
                print("Authenticated native API ready", flush=True)
                print("Start the reverse SSH tunnel in a second terminal.", flush=True)
                if not AUDIO_OK:
                    print("Audio unavailable: " + AUDIO_IMPORT_ERROR, flush=True)
                try:
                    server.serve_forever()
                finally:
                    proxy.shutdown()
                    thread.join()
    except KeyboardInterrupt:
        print("Stopped.")
    except (OSError, RuntimeError, ValueError) as exc:
        raise SystemExit("Startup failed: " + str(exc))

if __name__ == "__main__":
    main()
