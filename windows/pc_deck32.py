"""PC Deck 3.2 audio extension. Keep alongside the unchanged v3.1 backend."""
import pc_deck3 as base

original_dispatch = base.dispatch


def microphone():
    a = base.AudioUtilities
    return a.CreateDevice(a.GetMicrophone())


@base.com_call
def mic_state(value=None, mute=None):
    d = microphone()
    v = d.EndpointVolume
    if value is not None:
        v.SetMasterVolumeLevelScalar(value / 100.0, None)
    if mute is not None:
        v.SetMute(int(not bool(v.GetMute()) if mute == 'toggle' else mute), None)
    return dict(base._master_state(v), name=d.FriendlyName, id=d.id)


def devices_unlocked():
    a = base.AudioUtilities
    result = {}
    for direction, name in [(0, 'output'), (1, 'input')]:
        rows = a.GetAllDevices(data_flow=direction, device_state=1)
        try:
            current = a.GetSpeakers() if direction == 0 else microphone()
            default = current.id
        except Exception:
            default = None
        result[name] = {'default': default, 'devices': [
            {'id': d.id, 'name': d.FriendlyName} for d in rows]}
    return result


@base.com_call
def devices_state():
    return devices_unlocked()


@base.com_call
def switch_device(direction, device_id):
    from pycaw.constants import ERole
    before = devices_unlocked()
    if device_id not in {d['id'] for d in before[direction]['devices']}:
        raise ValueError('Device is not an active endpoint of the requested direction')
    base.AudioUtilities.SetDefaultDevice(device_id, roles=[ERole.eConsole, ERole.eMultimedia, ERole.eCommunications])
    return devices_unlocked()


def dispatch(method, path, q):
    if path == '/api/health' and method == 'GET':
        return {'ok': True, 'version': '3.2-audio-alpha'}
    if path == '/api/microphone':
        base.need_audio()
        if method == 'GET':
            return mic_state()
        if method == 'POST':
            value, mute = base.qpct(q), base.qmute(q)
            if value is None and mute is None:
                raise ValueError('Missing microphone action')
            return mic_state(value, mute)
    if path == '/api/devices':
        base.need_audio()
        if method == 'GET':
            return devices_state()
        if method == 'POST':
            direction, device_id = base.qget(q, 'direction'), base.qget(q, 'id')
            if direction not in ('input', 'output') or not device_id:
                raise ValueError('Specify direction and device id')
            return switch_device(direction, device_id)
    return original_dispatch(method, path, q)


if __name__ == '__main__':
    base.dispatch = dispatch
    print('PC Deck 3.2 audio extension (original server banner follows)', flush=True)
    base.main()
