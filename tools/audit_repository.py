"""Local, read-only heuristic for a small Git repository. Never prints secret values."""
import re
import subprocess
import sys
from pathlib import PurePosixPath

MAX_BLOB = 4 * 1024 * 1024
PATTERNS = {
    "private-key marker": re.compile(rb"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----"),
    "GitHub token shape": re.compile(rb"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})\b"),
    "potential API token shape": re.compile(rb"\bsk-(?:proj-)?[A-Za-z0-9_-]{24,}\b"),
    "personal email shape": re.compile(rb"[A-Za-z0-9._%+-]+@(?:gmail|outlook|hotmail|yahoo)\.(?:com|in)\b", re.I),
}
PRIVATE_EXT = {".dpapi", ".lrc", ".ppk", ".key", ".pem", ".exe", ".ipa", ".dll", ".pyd", ".zip", ".deb", ".log"}

def git(*args):
    return subprocess.check_output(["git", *args], stderr=subprocess.PIPE)

def suspect_path(path):
    p=PurePosixPath(path.lower())
    name=p.name
    return (p.suffix in PRIVATE_EXT or name.endswith("_local.json")
            or name.startswith(("ipod_rsa", "known_hosts", "companion_settings", ".env"))
            or name in {"authorized_keys", "pcdeck-spotify344.js"}
            or any(x in {"lyrics", ".venv", "venv", "_internal", ".theos"} for x in p.parts))

def main():
    findings=set()
    skipped=set()
    blobs={}
    commits=git("rev-list", "--all").decode().splitlines()
    for rev in commits:
        tree=git("ls-tree","-r","-z",rev)
        for entry in tree.split(b"\0"):
            if not entry: continue
            head,path=entry.split(b"\t",1)
            mode,kind,obj=head.decode().split()
            path=path.decode("utf-8","replace")
            if suspect_path(path):findings.add(("private/build filename",path))
            if kind=="blob":blobs.setdefault(obj,set()).add(path)
            elif kind=="commit":findings.add(("submodule; review separately",path))
    for entry in git("ls-files","-s","-z").split(b"\0"):
        if not entry:continue
        head,path=entry.split(b"\t",1)
        mode,obj,stage=head.decode().split()
        path=path.decode("utf-8","replace")
        if stage!="0":findings.add(("unmerged index entry",path))
        if suspect_path(path):findings.add(("private/build filename",path))
        if mode!="160000":blobs.setdefault(obj,set()).add(path)
        else:findings.add(("submodule; review separately",path))
    for obj,paths in blobs.items():
        size=int(git("cat-file","-s",obj))
        if size>MAX_BLOB:
            skipped.update(paths);continue
        data=git("cat-file","blob",obj)
        if b"\0" in data[:8192]:
            continue
        for label,pattern in PATTERNS.items():
            if pattern.search(data):
                findings.update((label,p) for p in paths)
    emails=git("log","--all","--format=%ae%n%ce").decode("utf-8","replace").splitlines()
    other={e for e in emails if e and not e.lower().endswith("@users.noreply.github.com")}
    print(f"Reachable commits: {len(commits)}; unique indexed/history blobs: {len(blobs)}")
    print(f"Distinct non-GitHub-noreply historical author/committer addresses: {len(other)} (values withheld)")
    print("Potential findings (review locally; no contents printed):",len(findings))
    for reason,path in sorted(findings):print(f"  {reason}: {path!r}")
    print("Oversize blobs requiring manual review:",len(skipped))
    for path in sorted(skipped):print(f"  {path!r}")
    print("Heuristic only: working-tree changes must be staged first; binary/encoded secrets, remote-only refs, release assets and security defects are not ruled out.")
    return 1 if findings or other or skipped else 0

if __name__=="__main__":
    try:sys.exit(main())
    except (OSError, subprocess.SubprocessError, ValueError) as e:
        print("Repository audit could not complete; review Git state locally.",file=sys.stderr)
        sys.exit(2)
