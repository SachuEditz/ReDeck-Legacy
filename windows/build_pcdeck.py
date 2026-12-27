"""Build locally on the verified Windows PC. Never bundle private config or keys."""
import argparse
import ast
from datetime import datetime
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE=Path(__file__).resolve().parent
MODULES=("pc_deck3.py","pc_deck_usb_test.py","pc_deck32.py","pc_deck33.py","pc_deck343.py",
         "pc_deck344.py","pcdeck_obs.py","pcdeck_tasks.py","pcdeck_apps361.py",
         "pcdeck_stats.py","pcdeck_stats371.py","pcdeck_lyrics.py")
NEW=("pcdeck_companion.py","pcdeck_companion_core.py","pc_deck400.py","pcdeck_paths.py","redeck_auth.py","redeck_limits.py","redeck_obs_ws.py")
GUARD="if __name__ == '__main__' and sys.argv[1:] == ['--uia-worker']:"
OLD="[sys.executable, '-u', str(Path(__file__).resolve()), '--uia-worker']"
FROZEN="([sys.executable, '--uia-worker'] if getattr(sys, 'frozen', False) else "+OLD+")"

def patch_uia(source):
    if source.count(GUARD)!=1 or source.count(OLD)!=1:
        raise ValueError("Unrecognized pc_deck343.py; send the version to review (no changes made).")
    isolated=source.split(GUARD,1)[0]
    if not any(isinstance(n,ast.FunctionDef) and n.name=="worker_main" for n in ast.parse(isolated).body):
        raise ValueError("Apple Music worker missing")
    return source.replace(OLD,FROZEN),isolated

def stage_sources(project,stage):
    missing=[n for n in MODULES if not (project/n).is_file()]
    if missing:raise ValueError("Missing source files in project: "+", ".join(missing))
    for n in MODULES:shutil.copy2(project/n,stage/n)
    for n in NEW:shutil.copy2(HERE/n,stage/n)
    p=stage/"pc_deck343.py"
    patched,isolated=patch_uia(p.read_text(encoding="utf-8-sig"))
    p.write_text(patched,encoding="utf-8")
    (stage/"pcdeck_uia_frozen.py").write_text(isolated,encoding="utf-8")
    p=stage/"pcdeck_apps361.py"
    s=p.read_text(encoding="utf-8-sig")
    if s.count("rows=read_config()")!=1:raise ValueError("Unrecognized app shortcut editor")
    p.write_text(s.replace("rows=read_config()","rows=read_config(CONFIG)"),encoding="utf-8")
    for p in stage.glob("*.py"):ast.parse(p.read_text(encoding="utf-8-sig"),filename=str(p))

def copy_new(src,dst):
    if src.is_file() and not dst.exists():
        with src.open("rb") as r,dst.open("xb") as w:shutil.copyfileobj(r,w)
        return True
    return False

def migrate(project,data):
    data.mkdir(parents=True,exist_ok=True)
    # Never silently change a paired Spotify token.
    src=project/"pcdeck_spotify_local.json";dst=data/src.name
    if src.exists() and dst.exists() and src.read_bytes()!=dst.read_bytes():
        raise ValueError("Spotify bridge config differs from an existing migrated copy. Review locally before building; neither was overwritten.")
    for n in ("pcdeck_spotify_local.json","pcdeck_apps_local.json"):
        if copy_new(project/n,data/n):print("Preserved",n)
    lyrics=data/"Lyrics";lyrics.mkdir(exist_ok=True)
    for p in (project/"Lyrics").glob("*"):
        if p.is_file() and not p.is_symlink() and p.suffix.lower()==".lrc" and not p.name.startswith("PCDeck-Timing-Test"):
            copy_new(p,lyrics/p.name)

def create_icon(project,target):
    # The approved artwork is bundled with this build source.
    for name in ("redeck.ico","redeck_tray.ico","redeck_mark.png"):
        src=HERE/"assets"/name
        if not src.is_file():raise ValueError("Missing branding asset: "+name)
        shutil.copy2(src,target.parent/name)

def main():
    p=argparse.ArgumentParser();p.add_argument("--project",type=Path,default=Path.cwd());args=p.parse_args()
    if os.name!="nt":raise SystemExit("Run on Windows, not Ubuntu.")
    project=args.project.resolve()
    if not project.is_dir():raise SystemExit("Project folder not found")
    for dep in ("PyInstaller","PIL","psutil","win32job","websocket"):
        if importlib.util.find_spec(dep) is None:raise SystemExit("Missing module "+dep+"; install it using your Windows Python.")
    buildroot=project/"ReDeck432-builds"/datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    buildroot.mkdir(parents=True)
    try:
        with tempfile.TemporaryDirectory(prefix="redeck41-") as tmp:
            tmp=Path(tmp);stage=tmp/"source";stage.mkdir()
            stage_sources(project,stage)
            create_icon(project,stage/"redeck.ico")
            data=Path(os.environ["LOCALAPPDATA"])/"PCDeck"/"data"
            migrate(project,data)
            cmd=[sys.executable,"-m","PyInstaller","--noconfirm","--clean","--onedir",
                 "--console","--noupx","--name","ReDeckLegacy43","--icon",str(stage/"redeck.ico"),
                 "--add-data",str(stage/"redeck.ico")+";.","--add-data",str(stage/"redeck_tray.ico")+";.","--add-data",str(stage/"redeck_mark.png")+";.","--paths",str(stage),
                 "--distpath",str(buildroot),"--workpath",str(tmp/"work"),"--specpath",str(tmp),
                 "--collect-all","winrt","--collect-submodules","pycaw","--collect-submodules","comtypes",
                 "--collect-submodules","pywinauto","--exclude-module","obsws_python",
                 "--exclude-module","comtypes.test"]
            for n in ("win32api","win32gui","win32crypt","win32job","win32con","pythoncom","win32com.client",
                      "pynvml","winrt.windows.media.control","winrt.windows.storage.streams","winrt.windows.media",
                      "winrt.windows.foundation","winrt.windows.foundation.collections"):
                cmd+=["--hidden-import",n]
            cmd+=[str(stage/"pcdeck_companion.py")]
            print("Building Windows EXE; this may take several minutes.",flush=True)
            subprocess.run(cmd,check=True,cwd=stage)
        exe=buildroot/"ReDeckLegacy43"/"ReDeckLegacy43.exe"
        if not exe.is_file() or not (exe.parent/"_internal").is_dir():raise ValueError("Incomplete bundle")
        print("\nBUILD COMPLETE:",exe)
        print("Keep the entire ReDeckLegacy folder together. Data:",data)
    except (OSError,ValueError,subprocess.CalledProcessError) as e:
        raise SystemExit("Build stopped: "+str(e))

if __name__=="__main__":main()
