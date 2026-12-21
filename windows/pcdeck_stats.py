"""Cached local Windows performance metrics. No GPU subprocess polling."""
import math
import threading
import time

GIB=1024**3

def finite(value):
    try:
        x=float(value)
        return round(x,2) if math.isfinite(x) else None
    except (ValueError,TypeError):return None


def cpu_delta(previous,current):
    if previous is None:return None
    # psutil CPU times include idle, and some platforms expose guest time
    # already included in user/nice; Windows exposes neither guest field.
    old=previous._asdict();new=current._asdict()
    keys=[k for k in new if k not in ("guest","guest_nice")]
    d={k:max(0,new[k]-old[k]) for k in keys}
    total=sum(d.values())
    idle=d.get("idle",0)+d.get("iowait",0)
    return finite(100*max(0,total-idle)/total) if total>0 else None


class StatsDeck:
    def __init__(self,ps=None,nv=None,clock=time.monotonic):
        if ps is None:
            import psutil as ps
        self.ps=ps;self.nv=nv;self.clock=clock
        self.lock=threading.Lock()
        self.previous=None;self.cached=None;self.due=0
        self.nv_ready=False;self.nv_retry=0;self.gpu=None

    def gpu_sample(self,now):
        if not self.nv_ready and now>=self.nv_retry:
            self.nv_retry=now+30
            try:
                if self.nv is None:
                    import pynvml as nv
                    self.nv=nv
                self.nv.nvmlInit()
                self.nv_ready=True
                devices=[self.nv.nvmlDeviceGetHandleByIndex(i) for i in range(self.nv.nvmlDeviceGetCount())]
                # Prefer the RTX 5060 in this machine if multiple NVIDIA GPUs exist.
                def name(h):
                    v=self.nv.nvmlDeviceGetName(h)
                    return v.decode(errors="replace") if isinstance(v,bytes) else str(v)
                self.gpu=next((h for h in devices if "5060" in name(h)),devices[0] if devices else None)
            except Exception:
                self.close()
        result={"available":False,"name":None,"load":None,"vram_used_gib":None,"vram_total_gib":None,"temp_c":None}
        if not self.nv_ready or self.gpu is None:return result
        n=self.nv;h=self.gpu
        try:
            name=n.nvmlDeviceGetName(h)
            result["name"]=name.decode(errors="replace") if isinstance(name,bytes) else str(name)
            result["available"]=True
        except Exception:
            self.close();self.nv_retry=now+30;return result
        try:result["load"]=finite(n.nvmlDeviceGetUtilizationRates(h).gpu)
        except Exception:pass
        try:
            m=n.nvmlDeviceGetMemoryInfo(h)
            result["vram_used_gib"]=finite(m.used/GIB);result["vram_total_gib"]=finite(m.total/GIB)
        except Exception:pass
        try:result["temp_c"]=finite(n.nvmlDeviceGetTemperature(h,n.NVML_TEMPERATURE_GPU))
        except Exception:pass
        return result

    def sample(self):
        with self.lock:
            now=self.clock()
            if self.cached is not None and now<self.due:return self.cached
            cur=self.ps.cpu_times()
            cpu=cpu_delta(self.previous,cur);self.previous=cur
            ram=self.ps.virtual_memory()
            self.cached={"available":True,"cpu":{"load":cpu,"temp_c":None},
                "ram":{"load":finite(ram.percent),"used_gib":finite((ram.total-ram.available)/GIB),"total_gib":finite(ram.total/GIB)},
                "gpu":self.gpu_sample(now)}
            self.due=now+1.5
            return self.cached

    def close(self):
        if self.nv_ready:
            try:self.nv.nvmlShutdown()
            except Exception:pass
        self.nv_ready=False;self.gpu=None
