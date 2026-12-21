"""Package the locally built, signed ARMv7 app without modifying the old PCDeck3 project."""
import argparse
from pathlib import Path
import plistlib
import shutil
import struct
import tempfile
import zipfile
import os
import subprocess

HERE=Path(__file__).resolve().parent
APP="ReDeckLegacy43"
def package(output):
    candidates=[HERE/".theos/obj/debug"/f"{APP}.app"/APP,
                HERE/".theos/obj/debug/armv7"/f"{APP}.app"/APP,
                HERE/".theos/obj"/f"{APP}.app"/APP]
    binary=next((p for p in candidates if p.is_file()),None)
    if binary is None:raise SystemExit("Build the app with make first; no executable found.")
    with binary.open("rb") as f:header=f.read(12)
    if len(header)!=12 or struct.unpack("<III",header)[:2]!=(0xfeedface,12):
        raise SystemExit("Expected a 32-bit ARM Mach-O executable.")
    if struct.unpack("<III",header)[2]&0x00ffffff!=9:
        raise SystemExit("Expected ARMv7 CPU subtype.")
    ldid=shutil.which("ldid") or str(Path(os.environ.get("THEOS",str(Path.home()/"theos")))/"toolchain/linux/iphone/bin/ldid")
    try:
        ent=plistlib.loads(subprocess.check_output([ldid,"-e",str(binary)]))
    except (OSError,subprocess.CalledProcessError,ValueError,plistlib.InvalidFileException):
        raise SystemExit("Could not verify signing entitlements; rebuild with Entitlements.plist.") from None
    group="com.pcdeck.redecklegacy43"
    if ent.get("application-identifier")!=group or ent.get("keychain-access-groups")!=[group]:
        raise SystemExit("Unexpected Keychain entitlements. Do not install.")
    p=plistlib.loads((HERE/"Resources/Info.plist").read_bytes())
    if p["CFBundleExecutable"]!=APP or p["CFBundleIdentifier"]!="com.pcdeck.redecklegacy43":
        raise SystemExit("Incorrect app identity; refusing to package.")
    output=Path(output).resolve()
    if output.exists():raise SystemExit("Output already exists; choose a new filename.")
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="redeck-ipa-") as t:
        root=Path(t);app=root/"Payload"/f"{APP}.app";app.mkdir(parents=True)
        shutil.copy2(binary,app/APP);(app/APP).chmod(0o755)
        for name in ("Info.plist","Icon.png","Icon@2x.png","ReDeckMark.png"):
            shutil.copy2(HERE/"Resources"/name,app/name)
        with zipfile.ZipFile(output,"x",compression=zipfile.ZIP_DEFLATED) as z:
            for path in sorted(app.iterdir()):z.write(path,path.relative_to(root).as_posix())
        with zipfile.ZipFile(output) as z:
            if z.testzip() is not None:raise SystemExit("ZIP integrity failure.")
            for name in z.namelist():print(name)
    print("IPA COMPLETE:",output)
if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("output",nargs="?",default=str(HERE/"ReDeckLegacy-v4.3-test.ipa"))
    package(ap.parse_args().output)
