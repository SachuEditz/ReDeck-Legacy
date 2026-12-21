"""Hybrid GPU telemetry: DXGI identity + Windows performance counters."""
import ctypes as C
import re
import uuid
from collections import defaultdict
from pcdeck_stats import StatsDeck, GIB, finite, cpu_delta

VENDORS={0x1002:"amd",0x10de:"nvidia",0x8086:"intel"}
INSTANCE=re.compile(r"luid_0x([0-9a-f]+)_0x([0-9a-f]+)_phys_(\d+)",re.I)
ENGINE=re.compile(r"_eng_(\d+)(?:_|$)",re.I)

class LUID(C.Structure):
    _fields_=[("low",C.c_uint32),("high",C.c_int32)]

class DESC(C.Structure):
    _fields_=[("description",C.c_wchar*128),("vendor",C.c_uint32),
              ("device",C.c_uint32),("subsys",C.c_uint32),("revision",C.c_uint32),
              ("dedicated",C.c_size_t),("system",C.c_size_t),("shared",C.c_size_t),
              ("luid",LUID),("flags",C.c_uint32)]

def com_method(obj,index,restype,*args):
    table=C.cast(obj,C.POINTER(C.POINTER(C.c_void_p))).contents
    return C.WINFUNCTYPE(restype,C.c_void_p,*args)(table[index])

def release(obj):
    if obj:com_method(obj,2,C.c_uint32)(obj)

def adapters():
    create=C.WinDLL("dxgi").CreateDXGIFactory1
    create.argtypes=[C.c_void_p,C.POINTER(C.c_void_p)]
    create.restype=C.c_long
    iid=C.create_string_buffer(uuid.UUID("770aae78-f26f-4dba-a829-253c83d1b387").bytes_le)
    factory=C.c_void_p()
    if create(iid,C.byref(factory))<0:raise OSError("CreateDXGIFactory1 failed")
    out=[]
    try:
        enum=com_method(factory,12,C.c_long,C.c_uint32,C.POINTER(C.c_void_p))
        for i in range(64):
            adapter=C.c_void_p()
            hr=enum(factory,i,C.byref(adapter))
            if hr & 0xffffffff == 0x887a0002:break
            if hr<0:raise OSError("EnumAdapters1 failed")
            try:
                d=DESC()
                if com_method(adapter,10,C.c_long,C.POINTER(DESC))(adapter,C.byref(d))<0:continue
                if d.flags & 2:continue
                out.append(dict(name=d.description,vendor=VENDORS.get(d.vendor,"other"),
                    luid=(d.luid.high & 0xffffffff,d.luid.low),
                    dedicated=d.dedicated,shared=d.shared))
            finally:release(adapter)
    finally:release(factory)
    return out

def instance(name):
    m=INSTANCE.search(str(name))
    return ((int(m[1],16),int(m[2],16)),int(m[3])) if m else None

def aggregate(adapters, engines, memory):
    loads=defaultdict(lambda:defaultdict(float))
    mem=defaultdict(dict)
    for name,value in engines:
        parsed=instance(name);eng=ENGINE.search(str(name));v=finite(value)
        if parsed and eng and v is not None and v>=0:
            luid,phys=parsed
            loads[luid][(phys,int(eng[1]))]+=v
    for name,ded,shared in memory:
        parsed=instance(name)
        if parsed:
            luid,phys=parsed
            mem[luid][phys]=(finite(ded),finite(shared))
    result=[]
    for a in adapters:
        luid=a["luid"];vendor=a["vendor"]
        def used(index):
            vals=[v[index] for v in mem[luid].values()]
            return finite(sum(vals)/GIB) if vals and all(v is not None and v>=0 for v in vals) else None
        # NVIDIA uses dedicated memory; AMD integrated graphics uses shared capacity.
        is_shared=vendor=="amd" and a["shared"]>a["dedicated"]
        result.append(dict(name=a["name"],vendor=vendor,available=True,
            load=finite(min(100,max(loads[luid].values()))) if loads[luid] else None,
            vram_used_gib=used(0),vram_total_gib=finite(a["dedicated"]/GIB),
            shared_used_gib=used(1),shared_total_gib=finite(a["shared"]/GIB),
            memory_kind="shared" if is_shared else "dedicated",
            temp_c=None,source="windows_counters"))
    return result

def wmi_counters():
    import pythoncom
    import win32com.client
    pythoncom.CoInitialize()
    service=None
    try:
        service=win32com.client.GetObject(r"winmgmts:{impersonationLevel=impersonate}!\\.\root\cimv2")
        errors=[]
        def rows(query,fields):
            try:return [tuple(getattr(r,f) for f in fields) for r in service.ExecQuery(query)]
            except Exception:
                errors.append(fields[0]+":"+query.split("FROM ")[-1]);return []
        e=rows("SELECT Name,UtilizationPercentage FROM Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine",
               ("Name","UtilizationPercentage"))
        m=rows("SELECT Name,DedicatedUsage,SharedUsage FROM Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory",
               ("Name","DedicatedUsage","SharedUsage"))
        return e,m,errors
    finally:
        service=None
        pythoncom.CoUninitialize()

def choose(gpus,mode):
    if mode in ("amd","nvidia"):
        return next((g for g in gpus if g["vendor"]==mode),None)
    # Prefer AMD in ties/idle, but follow actual activity when known.
    return max(gpus,key=lambda g:(g["load"] if g["load"] is not None else -1,g["vendor"]=="amd"),default=None)

class HybridStatsDeck(StatsDeck):
    def __init__(self, *args, enumerate_gpu=adapters, counters=wmi_counters, **kwargs):
        super().__init__(*args,**kwargs)
        self.enumerate_gpu=enumerate_gpu;self.counters=counters
        self.adapter_due=0;self.adapter_rows=[];self.adapter_ok=False
        self.passive_due=0;self.passive=[];self.errors=[]
        self.system_due=0;self.system={}
        self.nvidia_due=0;self.nvidia_cache=None

    def sample(self,mode="auto"):
        if mode not in ("auto","amd","nvidia","both","cpu"):raise ValueError("Invalid GPU mode")
        with self.lock:
            now=self.clock()
            if not self.system or now>=self.system_due:
                cur=self.ps.cpu_times()
                cpu=cpu_delta(self.previous,cur);self.previous=cur
                ram=self.ps.virtual_memory()
                self.system={"available":True,"cpu":{"load":cpu,"temp_c":None},
                    "ram":{"load":finite(ram.percent),"used_gib":finite((ram.total-ram.available)/GIB),"total_gib":finite(ram.total/GIB)}}
                self.system_due=now+1.5
            if mode=="cpu":
                # No GPU queries from home. Release a previously requested NVML handle.
                if self.nv_ready:self.close();self.nv_retry=0
                self.nvidia_cache=None
                return {**self.system,"gpu_mode":mode,"gpu":None,"gpus":[]}
            if now>=self.adapter_due or not self.adapter_due:
                try:self.adapter_rows=self.enumerate_gpu();self.adapter_ok=True
                except Exception:self.adapter_rows=[];self.adapter_ok=False
                self.adapter_due=now+20;self.passive_due=0
            vendors={a["vendor"] for a in self.adapter_rows}
            # NVML only for explicit NVIDIA mode or positively identified NVIDIA-only system.
            active_nv=mode=="nvidia" or (mode=="auto" and self.adapter_ok and vendors=={"nvidia"})
            if active_nv:
                if self.nvidia_cache is None or now>=self.nvidia_due:
                    g=self.gpu_sample(now)
                    self.nvidia_cache={**g,"vendor":"nvidia","memory_kind":"dedicated","source":"nvml"}
                    self.nvidia_due=now+1.5
                if self.nvidia_cache["available"]:
                    return {**self.system,"gpu_mode":mode,"gpu":self.nvidia_cache,"gpus":[self.nvidia_cache],"diagnostic":[]}
            if self.nv_ready:self.close();self.nv_retry=0
            self.nvidia_cache=None
            if now>=self.passive_due or not self.passive_due:
                try:
                    e,m,errors=self.counters()
                    self.passive=aggregate(self.adapter_rows,e,m)
                    self.errors=errors
                except Exception:
                    self.passive=aggregate(self.adapter_rows,[],[])
                    self.errors=["Windows GPU counters unavailable"]
                self.passive_due=self.clock()+1.5
            selected=choose(self.passive,mode)
            return {**self.system,"gpu_mode":mode,"gpu":selected,"gpus":self.passive,
                    "diagnostic":([] if self.adapter_ok else ["DXGI enumeration failed"])+self.errors}
