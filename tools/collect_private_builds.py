"""Collect the owner's already tested artifacts locally. No upload or secret access."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import shutil
import zipfile

EXPECTED_SETUP_HASH="b66a586d9c2b1d9b7d5d926646dd77095136907e299901bcf80174fb7012dc2b"
EXPECTED_SETUP_SIZE=28480509
APP="Payload/ReDeckLegacy43.app/"
EXPECTED={APP+n for n in ("Icon.png","Icon@2x.png","Info.plist","ReDeckLegacy43","ReDeckMark.png")}

def digest(path):
    with path.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()

def validate_setup(path):
    if path.stat().st_size!=EXPECTED_SETUP_SIZE or digest(path)!=EXPECTED_SETUP_HASH:
        raise ValueError("Setup differs from the owner-reported verified build. Stop and check the file.")
    with path.open("rb") as f:
        if f.read(2)!=b"MZ":raise ValueError("Expected a Windows executable.")

def validate_ipa(path):
    with zipfile.ZipFile(path) as z:
        files=[i.filename for i in z.infolist() if not i.is_dir()]
        if len(files)!=len(EXPECTED) or set(files)!=EXPECTED:
            raise ValueError("Unexpected IPA archive contents.")
        if z.testzip() is not None:raise ValueError("IPA archive integrity failed.")
        p=plistlib.loads(z.read(APP+"Info.plist"))
        if p.get("CFBundleIdentifier")!="com.pcdeck.redecklegacy43" or p.get("CFBundleExecutable")!="ReDeckLegacy43" or p.get("CFBundleShortVersionString")!="4.3":
            raise ValueError("Wrong IPA identity/version.")
        if z.getinfo(APP+"ReDeckLegacy43").file_size!=493952:
            raise ValueError("Native executable size differs from the owner-reported 4.3 build.")
    # No existing IPA checksum was reported; structure/size are checks, not byte identity.

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--setup",type=Path,required=True)
    p.add_argument("--ipa",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        validate_setup(a.setup);validate_ipa(a.ipa)
        a.out.mkdir(parents=True,exist_ok=False)
        targets=[(a.setup,a.out/"ReDeckLegacy43-Setup-test.exe"),(a.ipa,a.out/"ReDeckLegacy-v4.3-test.ipa")]
        for src,dst in targets:
            shutil.copy2(src,dst)
            if digest(src)!=digest(dst):raise ValueError("Copy verification failed.")
        manifest="".join(digest(dst)+"  "+dst.name+"\n" for _,dst in targets)
        (a.out/"SHA256SUMS.txt").write_text(manifest,encoding="ascii")
        (a.out/"PRIVATE-TEST.txt").write_text("Owner-tested personal development artifacts. Unsigned Windows installer. Not cleared for public distribution. Setup hash matched the reported verified build; IPA structure and reported executable size checked, not an earlier checksum. No private settings included.\n",encoding="utf-8")
        print("PRIVATE BACKUP COMPLETE:",a.out.resolve())
        print(manifest,end="")
    except (OSError,ValueError,zipfile.BadZipFile) as e:
        raise SystemExit("Collection stopped: "+str(e)) from None
if __name__=="__main__":main()
