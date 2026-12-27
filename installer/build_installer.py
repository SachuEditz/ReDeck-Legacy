"""Build an unsigned private installer using an existing verified EXE bundle."""
from __future__ import annotations
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
from datetime import datetime

HERE=Path(__file__).resolve().parent
EXE="ReDeckLegacy43.exe"
OUTPUT="ReDeckLegacy431-Setup-test.exe"

def validate_bundle(bundle: Path):
    """Refuse input outside the intended portable layout or private data."""
    bundle=bundle.resolve(strict=True)
    exe=bundle/EXE
    internal=bundle/"_internal"
    if not exe.is_file() or not internal.is_dir() or not any(internal.iterdir()):
        raise ValueError("Select the folder containing ReDeckLegacy43.exe AND _internal.")
    with exe.open("rb") as f:
        if f.read(2)!=b"MZ":
            raise ValueError("The selected executable is not a Windows PE file.")
    def inspect(p):
        name=p.name.casefold()
        st=p.lstat()
        if p.is_symlink() or getattr(st,"st_file_attributes",0)&getattr(stat,"FILE_ATTRIBUTE_REPARSE_POINT",0x400):
            raise ValueError("Bundle contains a link or reparse point; review it before packaging.")
        if (name.endswith(("_local.json",".dpapi",".lrc",".ppk")) or
            name.startswith(("ipod_rsa","companion_settings","known_hosts",".env")) or
            name in ("authorized_keys","pcdeck-spotify344.js","lyrics") or
            name.startswith("pcdeck-spotify344.js.backup-")):
            raise ValueError("Private configuration or personal media detected in bundle: "+p.name)
        if p.is_file() and p.suffix.casefold() in (".key",".pem"):
            with p.open("rb") as f:
                if b"PRIVATE KEY-----" in f.read(65536):
                    raise ValueError("Private key detected in bundle: "+p.name)
    inspect(exe)
    inspect(internal)
    for root,dirs,files in os.walk(internal,followlinks=False):
        for n in dirs+files:inspect(Path(root)/n)
    return bundle

def stage_bundle(bundle: Path, stage: Path):
    bundle=validate_bundle(bundle)
    stage.mkdir(parents=True,exist_ok=False)
    shutil.copy2(bundle/EXE,stage/EXE)
    shutil.copytree(bundle/"_internal",stage/"_internal")

def find_compiler(explicit: str|None):
    if explicit:
        p=Path(explicit).resolve()
        if p.is_file() and p.name.casefold()=="iscc.exe":return p
        raise ValueError("Provide a valid ISCC.exe path.")
    candidates=[]
    # Inno Setup 6/7 support the directives used by this project.
    if shutil.which("ISCC.exe"):candidates.append(Path(shutil.which("ISCC.exe")))
    for env in ("ProgramFiles","ProgramFiles(x86)","LOCALAPPDATA"):
        root=os.environ.get(env)
        if root:
            for version in (7,6):
                candidates.extend((Path(root)/f"Inno Setup {version}"/"ISCC.exe",
                                   Path(root)/"Programs"/f"Inno Setup {version}"/"ISCC.exe"))
    for p in candidates:
        if p.is_file():return p.resolve()
    raise ValueError("Inno Setup 6 or 7 compiler not found. Install from jrsoftware.org, or pass --iscc with the exact path.")

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--bundle",type=Path,required=True)
    p.add_argument("--iscc",help="Optional exact path to official Inno Setup ISCC.exe")
    args=p.parse_args()
    if os.name!="nt":raise SystemExit("Build on Windows, not Ubuntu.")
    try:
        compiler=find_compiler(args.iscc)
        source=validate_bundle(args.bundle)
        dest=HERE/"installer-builds"/datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        with tempfile.TemporaryDirectory(prefix="redeck43-installer-") as tmp:
            work=Path(tmp)
            for name in ("ReDeckLegacy43.iss","redeck.ico","INSTALL-NOTES.txt"):
                shutil.copy2(HERE/name,work/name)
            stage_bundle(source,work/"bundle")
            print("Building from verified companion folder. Personal data is not copied.",flush=True)
            subprocess.run([str(compiler),str(work/"ReDeckLegacy43.iss")],cwd=work,check=True)
            artifact=work/"out"/OUTPUT
            if not artifact.is_file() or artifact.stat().st_size<1024:
                raise ValueError("Compiler did not produce the expected installer.")
            dest.mkdir(parents=True,exist_ok=False)
            target=dest/OUTPUT
            shutil.copy2(artifact,target)
            with target.open("rb") as f:digest=hashlib.file_digest(f,"sha256").hexdigest()
            print("INSTALLER BUILD COMPLETE:",target)
            print("SHA256:",digest)
            print("Size:",target.stat().st_size,"bytes")
            print("Unsigned private test; do not distribute until release review is complete.")
    except (OSError,ValueError,subprocess.CalledProcessError) as e:
        raise SystemExit("Installer build stopped: "+str(e)) from None

if __name__=="__main__":main()
