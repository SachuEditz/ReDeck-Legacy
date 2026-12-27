"""PC Deck 3.5 OBS alpha; preserves verified v3.4.5 APIs."""
import asyncio
import argparse
from getpass import getpass
from pcdeck_obs import ObsDeck, ROUTES
from pcdeck_apps361 import AppDeck
from pcdeck_tasks import WindowsTasks
from pcdeck_stats371 import HybridStatsDeck
import hashlib
import json
import math
import threading
from pcdeck_lyrics import Catalog, response
from pcdeck_paths import DATA
import pc_deck344
from redeck_auth import load_key
from contextlib import nullcontext
from pc_deck344 import Bridge, make_server, read_token, qget, API, foreground

VERSION="4.3.2-companion"
CONTROLS=API+"/controls"

async def spotify_controls(method,q,manager_type,repeat_type):
    manager=await manager_type.request_async()
    sessions=[s for s in manager.get_sessions() if s.source_app_user_model_id.casefold()=="spotify.exe"]
    if len(sessions)!=1:
        if method=="GET":return {"available":False}
        raise ValueError("Open exactly one Spotify desktop media session")
    s=sessions[0]
    async def state():
        m=await s.try_get_media_properties_async()
        info=s.get_playback_info()
        t=s.get_timeline_properties()
        start=t.start_time.total_seconds()
        end=t.end_time.total_seconds()
        duration=max(0,end-start)
        p=max(0,min(duration,t.position.total_seconds()-start))
        key=hashlib.sha256(json.dumps([m.title,m.artist,m.album_title,start,end],ensure_ascii=True).encode()).hexdigest()
        shuffle=info.is_shuffle_active
        repeat=info.auto_repeat_mode
        c=info.controls
        return {"available":True,"track_key":key,"position":p,"duration":duration,
                "shuffle":None if shuffle is None else bool(shuffle),
                "repeat":None if repeat is None else int(repeat),
                "seek_enabled":bool(c.is_playback_position_enabled and duration>0),
                "shuffle_enabled":bool(c.is_shuffle_enabled and shuffle is not None),
                "repeat_enabled":bool(c.is_repeat_enabled and repeat is not None),
                "_start":start}
    r=await state()
    if method=="GET":
        r.pop("_start");return r
    if qget(q,"track_key")!=r["track_key"]:
        raise ValueError("Spotify track changed. Refresh controls.")
    action=qget(q,"action")
    value=qget(q,"value")
    if action not in ("seek","shuffle","repeat") or not r[action+"_enabled"]:
        raise ValueError("Spotify does not currently support this action")
    if action=="seek":
        try:v=float(value)
        except (TypeError,ValueError):raise ValueError("Invalid seek position") from None
        if not math.isfinite(v) or not 0<=v<=r["duration"]:raise ValueError("Seek outside current song")
        accepted=await s.try_change_playback_position_async(round((v+r["_start"])*10_000_000))
    elif action=="shuffle":
        if value not in ("0","1"):raise ValueError("Invalid shuffle state")
        v=value=="1"
        accepted=await s.try_change_shuffle_active_async(v)
    else:
        if value not in ("0","1","2"):raise ValueError("Invalid repeat mode")
        v=int(value)
        accepted=await s.try_change_auto_repeat_mode_async(repeat_type(v))
    if not accepted:raise ValueError("Spotify rejected the command")
    # Windows sometimes publishes a delayed playback-state update. Never retry the write.
    verified=False
    for _ in range(10):
        await asyncio.sleep(.25)
        r=await state()
        if qget(q,"track_key")!=r["track_key"]:break
        verified=abs(r["position"]-v)<=3 if action=="seek" else r[action]==v
        if verified:break
    r.pop("_start")
    return {**r,"ok":True,"verified":verified,"action":action}

def main(notify=None, options=None):
    import pc_deck343 as stable
    stable.base.PIN=load_key()
    from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager as Manager
    from winrt.windows.media import MediaPlaybackAutoRepeatMode
    parser=argparse.ArgumentParser()
    parser.add_argument("--no-obs",action="store_true")
    parser.add_argument("--obs-ipv6",action="store_true")
    parser.add_argument("--obs-port",type=int,default=4455)
    if options is None:
        args=parser.parse_args()
        password=None if args.no_obs else getpass("OBS WebSocket password (not saved): ")
    else:
        args=argparse.Namespace(no_obs=not options.get("obs_enabled",False),
            obs_ipv6=bool(options.get("obs_ipv6")),obs_port=int(options.get("obs_port",4455)))
        if not 1<=args.obs_port<=65535:raise ValueError("Invalid OBS port")
        password=None if args.no_obs else options.get("obs_password","")
    obs=ObsDeck(password=password,host="[::1]" if args.obs_ipv6 else "127.0.0.1",port=args.obs_port)
    stats=HybridStatsDeck()
    tasks=WindowsTasks()
    apps=AppDeck(config=DATA/"pcdeck_apps_local.json",tasks=tasks)
    bridge=Bridge()
    pc_deck344.SECRET_PATH=DATA/"pcdeck_spotify_local.json"
    lyrics=DATA/"Lyrics"
    lyrics.mkdir(parents=True,exist_ok=True)
    catalog=Catalog(folder=lyrics)
    print("Local timed lyrics folder:",lyrics,flush=True)
    def dispatch_impl(method,path,q):
        if method=="GET" and path=="/api/stats":
            return stats.sample(qget(q,"gpu_mode") or "auto")
        if path=="/api/tasks":
            return tasks.dispatch(method,q)
        if path=="/api/apps":
            return apps.dispatch(method,q)
        if path in ROUTES:
            if args.no_obs:
                return {"available":False,"message":"OBS integration disabled"}
            return obs.dispatch(method,path,q)
        if method=="GET" and path=="/api/health":
            return {"ok":True,"version":VERSION}
        if path=="/api/music/lyrics" and method=="GET":
            media=stable.music.dispatch("GET","/api/music",{})
            return response(media,catalog,qget(q,"known"))
        if path in (API,API+"/queue"):
            return bridge.dispatch(method,path,q)
        if path==CONTROLS:
            if method not in ("GET","POST"):raise ValueError("Unsupported method")
            before=foreground()
            with stable.music.lock:
                try:r=asyncio.run(asyncio.wait_for(spotify_controls(method,q,Manager,MediaPlaybackAutoRepeatMode),timeout=9))
                except TimeoutError:raise ValueError("Spotify control request timed out. Refresh before retrying.") from None
            if method=="POST":r["focus_unchanged"]=None if before is None else before==foreground()
            return r
        return stable.dispatch(method,path,q)
    def dispatch(method,path,q):
        result=dispatch_impl(method,path,q)
        if notify is not None and method=="POST":
            try:notify(path,q,result)
            except Exception:pass  # Notification must never break a verified action.
        return result
    stable.base.dispatch=dispatch
    token=None
    if pc_deck344.SECRET_PATH.is_file():
        try:token=read_token()
        except (OSError,ValueError,KeyError,TypeError):print("Spotify bridge configuration invalid; queue integration disabled.",flush=True)
    else:print("Spotify queue integration not configured; other controls remain available.",flush=True)
    # An optional integration must not prevent native controls from starting.
    context=nullcontext()
    if token:
        try:context=make_server(bridge,token)
        except OSError:print("Spotify bridge port unavailable; queue integration disabled.",flush=True)
    with context as server:
        thread=None
        if server:
            thread=threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()
        print("ReDeck Legacy "+VERSION+" | USB + Spotify + OBS + Apps + Stats",flush=True)
        try:stable.base.main()
        finally:
            if server:
                server.shutdown()
                thread.join()
            obs.close()
            stats.close()

if __name__=="__main__":
    try:main()
    except (OSError,ValueError,ImportError,KeyError) as e:raise SystemExit("PC Deck: "+str(e))
