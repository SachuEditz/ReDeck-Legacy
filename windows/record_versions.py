"""Print versions of declared direct dependencies; no paths, tokens or config."""
from importlib.metadata import version, PackageNotFoundError
from pathlib import Path
import sys

ROOT=Path(__file__).resolve().parent
def main():
    print("Python",sys.version.split()[0])
    packages=set()
    for filename in ("requirements.txt","requirements-build.txt"):
        for line in (ROOT/filename).read_text().splitlines():
            name=line.strip()
            if name and not name.startswith(("#","-")):packages.add(name)
    for name in sorted(packages,key=str.casefold):
        try:print(f"{name}=={version(name)}")
        except PackageNotFoundError:print(f"{name}: NOT INSTALLED")

if __name__=="__main__":main()
