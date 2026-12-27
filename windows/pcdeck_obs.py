"""Local, password-authenticated OBS WebSocket v5 adapter for PC Deck."""
import threading

ROUTES = {"/api/obs", "/api/obs/sources", "/api/obs/audio", "/api/obs/hotkeys"}


class ObsValidationError(ValueError):
    pass


def get(q, name):
    values = q.get(name, [""])
    if len(values) != 1:
        raise ObsValidationError("Duplicate OBS argument")
    return values[0]


def flag(q, name):
    v = get(q, name)
    if v not in ("0", "1"):
        raise ObsValidationError("Expected 0 or 1: " + name)
    return v == "1"


class ObsDeck:
    def __init__(self, password=None, factory=None, host="127.0.0.1", port=4455):
        if host not in ("127.0.0.1", "[::1]"):
            raise ObsValidationError("OBS must be local")
        self.password = password
        self.host, self.port = host, port
        self.factory = factory
        self.client = None
        self.lock = threading.Lock()
        self.requests = set()
        self.version = ""

    def close(self):
        client, self.client = self.client, None
        self.requests.clear()
        if client:
            try:
                client.disconnect()
            except Exception:
                pass

    def _connect(self):
        if self.client is not None:
            return
        if self.password is None:
            raise ObsValidationError("OBS integration disabled")
        factory = self.factory
        if factory is None:
            from redeck_obs_ws import LocalObsClient
            factory = LocalObsClient
        self.client = factory(host=self.host, port=self.port, password=self.password, timeout=3)
        version = self.client.send("GetVersion", raw=True)
        self.requests = set(version["availableRequests"])
        self.version = version["obsVersion"]

    def _send(self, name, data=None):
        if name not in self.requests:
            raise ObsValidationError("Unsupported OBS request: " + name)
        if data is None:
            return self.client.send(name, raw=True) or {}
        return self.client.send(name, data, raw=True) or {}

    def _scene_state(self):
        r = self._send("GetSceneList")
        return {"scene": r.get("currentProgramSceneName", ""),
                "scenes": [s["sceneName"] for s in reversed(r["scenes"])]}

    def overview(self):
        scenes = self._scene_state()
        stream = self._send("GetStreamStatus")
        record = self._send("GetRecordStatus")
        replay = self._send("GetReplayBufferStatus")
        stats = self._send("GetStats")
        def output(d):
            return {"active": bool(d.get("outputActive")), "duration_ms": d.get("outputDuration", 0),
                    "timecode": d.get("outputTimecode", "")}
        return {"available": True, "version": self.version, **scenes,
                "stream": {**output(stream), "congestion": stream.get("outputCongestion", 0),
                           "skipped_frames": stream.get("outputSkippedFrames", 0),
                           "total_frames": stream.get("outputTotalFrames", 0),
                           "bytes": stream.get("outputBytes", 0)},
                "record": {**output(record), "paused": bool(record.get("outputPaused"))},
                "replay": {"active": bool(replay.get("outputActive"))},
                "stats": {k: stats.get(k) for k in ("cpuUsage", "memoryUsage", "activeFps",
                    "renderSkippedFrames", "renderTotalFrames", "outputSkippedFrames", "outputTotalFrames")}}

    def sources(self, scene):
        scenes = self._scene_state()
        scene = scene or scenes["scene"]
        if scene not in scenes["scenes"]:
            raise ObsValidationError("Scene not found; refresh")
        rows = self._send("GetSceneItemList", {"sceneName": scene})["sceneItems"]
        return {"available": True, "scene": scene, "sources": [
            {"id": r["sceneItemId"], "name": r["sourceName"], "enabled": bool(r["sceneItemEnabled"]),
             "group": bool(r.get("isGroup"))} for r in reversed(rows)]}

    def audio(self):
        # Special inputs are known audio sources. Other scene audio inputs can be
        # discovered separately later; do not probe dozens of video-only inputs.
        d = self._send("GetSpecialInputs")
        names = list(dict.fromkeys(v for v in d.values() if isinstance(v, str) and v))
        rows = []
        for name in names:
            m = self._send("GetInputMute", {"inputName": name})
            rows.append({"name": name, "muted": bool(m["inputMuted"])})
        return {"available": True, "inputs": rows}

    def hotkeys(self):
        return {"available": True, "hotkeys": self._send("GetHotkeyList")["hotkeys"]}

    def action(self, path, q):
        action = get(q, "action")
        if path == "/api/obs":
            if action == "scene":
                name = get(q, "name")
                if name not in self._scene_state()["scenes"]:
                    raise ObsValidationError("Scene changed; refresh")
                self._send("SetCurrentProgramScene", {"sceneName": name})
                return {"ok": True, "verified": self._scene_state()["scene"] == name}
            outputs = {"stream": ("GetStreamStatus", "StartStream", "StopStream"),
                       "record": ("GetRecordStatus", "StartRecord", "StopRecord"),
                       "replay": ("GetReplayBufferStatus", "StartReplayBuffer", "StopReplayBuffer")}
            if action in outputs:
                desired = flag(q, "enabled")
                if get(q, "confirm") != "1":
                    raise ObsValidationError("Confirm output change explicitly")
                status, start, stop = outputs[action]
                if bool(self._send(status)["outputActive"]) != desired:
                    self._send(start if desired else stop)
                return {"ok": True, "active": bool(self._send(status)["outputActive"])}
            if action == "save_replay":
                if not self._send("GetReplayBufferStatus")["outputActive"]:
                    raise ObsValidationError("Replay buffer is not running")
                self._send("SaveReplayBuffer")
                return {"ok": True}
        elif path == "/api/obs/sources" and action == "enabled":
            scene, name = get(q, "scene"), get(q, "name")
            try:
                item_id = int(get(q, "id"))
            except ValueError:
                raise ObsValidationError("Invalid source ID") from None
            desired = flag(q, "enabled")
            if not scene:
                raise ObsValidationError("Scene required")
            rows = self.sources(scene)["sources"]
            if not any(r["id"] == item_id and r["name"] == name for r in rows):
                raise ObsValidationError("Source changed; refresh")
            data = {"sceneName": scene, "sceneItemId": item_id}
            self._send("SetSceneItemEnabled", {**data, "sceneItemEnabled": desired})
            return {"ok": True, "verified": self._send("GetSceneItemEnabled", data)["sceneItemEnabled"] == desired}
        elif path == "/api/obs/audio" and action == "mute":
            name, desired = get(q, "name"), flag(q, "muted")
            if name not in [r["name"] for r in self.audio()["inputs"]]:
                raise ObsValidationError("Audio input changed; refresh")
            self._send("SetInputMute", {"inputName": name, "inputMuted": desired})
            return {"ok": True, "verified": self._send("GetInputMute", {"inputName": name})["inputMuted"] == desired}
        elif path == "/api/obs/hotkeys" and action == "trigger":
            name = get(q, "name")
            if get(q, "confirm") != "1":
                raise ObsValidationError("Confirm the selected OBS hotkey")
            if name not in self.hotkeys()["hotkeys"]:
                raise ObsValidationError("Hotkey not found; refresh")
            self._send("TriggerHotkeyByName", {"hotkeyName": name})
            return {"ok": True}
        raise ObsValidationError("Unknown OBS action")

    def dispatch(self, method, path, q):
        if method not in ("GET", "POST") or path not in ROUTES:
            raise ObsValidationError("Unsupported OBS request")
        if not self.lock.acquire(timeout=2):
            return {"available": False, "message": "OBS request busy; refresh"}
        try:
            self._connect()
            if method == "POST":
                return self.action(path, q)
            if path == "/api/obs":
                return self.overview()
            if path == "/api/obs/sources":
                return self.sources(get(q, "scene"))
            if path == "/api/obs/audio":
                return self.audio()
            return self.hotkeys()
        except ObsValidationError:
            raise
        except Exception:
            # Never automatically repeat an action after a timeout: it might
            # already have executed. A later GET can reconnect and verify state.
            self.close()
            if method == "POST":
                raise ObsValidationError("OBS command not verified. Refresh before retrying.") from None
            return {"available": False, "message": "OBS unavailable; check OBS and WebSocket settings"}
        finally:
            self.lock.release()
