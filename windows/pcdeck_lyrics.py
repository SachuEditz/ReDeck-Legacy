"""Local timed lyrics for PC Deck. Reads only user-provided, authorized .lrc files."""
from pathlib import Path
import hashlib
import re
import threading
import time
import unicodedata

ROOT=Path(__file__).resolve().parent/"Lyrics"
MAX_FILES=500
MAX_BYTES=131072
MAX_LINES=600
TIME=re.compile(r"\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]")
TAG=re.compile(r"^\[(ti|ar|al|offset):([^\]]*)\]\s*$",re.I)
WORD=re.compile(r"<\d{1,3}:[0-5]\d(?:[.:]\d{1,3})?>")

DEMO_MARKERS={"Timing demo • original text","This is a sync test, not song lyrics"}

def is_timing_demo(path,rows=()):
    return path.name.casefold().startswith("pcdeck-timing-test-") or any(
        row.get("text") in DEMO_MARKERS for row in rows)

def norm(s):
    return " ".join(unicodedata.normalize("NFKC",s or "").casefold().split())

def parse(data):
    if len(data)>MAX_BYTES:raise ValueError("Lyrics file too large")
    if data.startswith((b"\xff\xfe",b"\xfe\xff")):
        text=data.decode("utf-16")
    else:
        text=data.decode("utf-8-sig")
    tags={}
    rows=[]
    for line in text.splitlines():
        t=TAG.fullmatch(line.strip())
        if t:
            tags[t[1].lower()]=t[2].strip()[:250];continue
        pos=0; stamps=[]
        while True:
            m=TIME.match(line,pos)
            if not m:break
            minutes,seconds=int(m[1]),int(m[2])
            frac=int((m[3] or "").ljust(3,"0") or "0")
            stamps.append(minutes*60000+seconds*1000+frac)
            pos=m.end()
        if not stamps:continue
        lyric=WORD.sub("",line[pos:]).strip()
        if len(lyric)>350:raise ValueError("Lyric line too long")
        rows.extend((ms,lyric) for ms in stamps)
        if len(rows)>MAX_LINES:raise ValueError("Too many timed lines")
    try:offset=int(tags.get("offset","0"))
    except ValueError:raise ValueError("Invalid LRC offset") from None
    if abs(offset)>600000:raise ValueError("LRC offset outside supported range")
    # LRC convention used here: a positive offset makes lines appear earlier.
    merged={}
    for t,line in sorted(rows,key=lambda r:r[0]):
        t=max(0,t-offset)
        if t in merged and line and merged[t]!=line:
            merged[t]=(merged[t]+"\n"+line).strip()
        else:merged.setdefault(t,line)
        if len(merged[t])>700:raise ValueError("Combined lyric line too long")
    return tags,[{"ms":ms,"text":line} for ms,line in sorted(merged.items())]

class Catalog:
    def __init__(self,folder=ROOT):
        self.folder=Path(folder)
        self.lock=threading.Lock()
        self.cache={}
        self.last_scan=0
    def scan(self):
        now=time.monotonic()
        if now-self.last_scan<3 and self.last_scan:return
        self.last_scan=now
        folder=self.folder
        if not folder.exists():self.cache={};return
        entries={}
        base=folder.resolve()
        for path in sorted(folder.glob("*"),key=lambda p:p.name.casefold()):
            if path.suffix.casefold()!=".lrc" or not path.is_file() or path.is_symlink() or is_timing_demo(path):continue
            if len(entries)>=MAX_FILES:break
            try:
                if path.resolve().parent!=base:continue
                st=path.stat()
                k=(st.st_mtime_ns,st.st_size)
                old=self.cache.get(path)
                if old and old[0]==k:
                    entries[path]=old;continue
                if st.st_size>MAX_BYTES:continue
                raw=path.read_bytes()
                tags,rows=parse(raw)
                if is_timing_demo(path,rows):continue
                entries[path]=(k,tags,rows,hashlib.sha256(raw).hexdigest())
            except (OSError,UnicodeError,ValueError):continue
        self.cache=entries
    def lookup(self,title,artist,album=""):
        ti=norm(title); artists={norm(artist)}; album_norm=norm(album)
        if " — " in artist:
            a, suffix=artist.split(" — ",1)
            artists.add(norm(a))
            if not album_norm:album_norm=norm(suffix)
        if album and artist.endswith(" - "+album):artists.add(norm(artist[:-(len(album)+3)]))
        if not ti or not any(artists):return None,"No song metadata"
        with self.lock:
            self.scan()
            matches=[]
            for path,(_,tags,rows,digest) in self.cache.items():
                tag_title=norm(tags.get("ti",""));tag_artist=norm(tags.get("ar",""))
                if tag_title and tag_artist:
                    match=tag_title==ti and tag_artist in artists
                else:
                    filename=norm(path.stem)
                    match=any(filename in (f"{a} - {ti}",f"{ti} - {a}") for a in artists if a)
                    if tag_title and tag_title!=ti:match=False
                    if tag_artist and tag_artist not in artists:match=False
                if album_norm and tags.get("al") and norm(tags["al"])!=album_norm:match=False
                if match and rows:matches.append((rows,digest))
            if len(matches)>1:return None,"Multiple matching LRC files"
            if not matches:return None,"No matching timed lyrics file"
            return matches[0],None

def response(music,catalog,known=""):
    if not music.get("available"):return {"available":False,"message":"No active Windows music session"}
    title=str(music.get("title") or "")
    artist=str(music.get("artist") or "")
    album=str(music.get("album") or "")
    result,error=catalog.lookup(title,artist,album)
    track=hashlib.sha256(repr((music.get("id"),title,artist,album)).encode()).hexdigest()
    out={"available":True,"title":title,"artist":artist,"album":album,"track":track,
         "position":max(0,float(music.get("position") or 0)),
         "duration":max(0,float(music.get("duration") or 0)),
         "playing":music.get("status")==4,"has_lyrics":bool(result)}
    if not result:return {**out,"message":error,"source":"none","revision":"","lines":[]}
    rows,digest=result
    rev=hashlib.sha256((track+digest).encode()).hexdigest()
    out["revision"]=rev
    out["source"]="local_lrc"
    if known!=rev:out["lines"]=rows
    return out
