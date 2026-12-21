"""PC Deck 3.3 music extension; uses unchanged 3.2 and 3.1 modules."""
import asyncio
import base64
import hashlib
import threading
import time
import pc_deck32 as audio
from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager as Manager
from winrt.windows.storage.streams import DataReader

base = audio.base
lock = threading.Lock()
art_cache = None

async def artwork(media, key):
    global art_cache
    if art_cache and art_cache[0] == key and time.monotonic()-art_cache[1] < 60:
        return art_cache[2]
    result = {'artwork': None, 'mime': None}
    if media.thumbnail is not None:
        stream = await media.thumbnail.open_read_async()
        try:
            size = stream.size
            if not 0 < size <= 2_000_000:
                raise ValueError('Artwork exceeds size limit or is empty')
            reader = DataReader(stream)
            try:
                if await reader.load_async(size) != size:
                    raise RuntimeError('Incomplete artwork')
                buf = bytearray(size)
                reader.read_bytes(buf)
                mime = 'image/jpeg' if buf.startswith(b'\xff\xd8') else 'image/png' if buf.startswith(b'\x89PNG\r\n\x1a\n') else None
                if not mime:
                    raise ValueError('Unsupported artwork format')
                result = {'artwork': base64.b64encode(buf).decode('ascii'), 'mime': mime, 'hash': hashlib.sha256(buf).hexdigest()}
            finally:
                reader.close()
        finally:
            stream.close()
    art_cache = (key, time.monotonic(), result)
    return result

async def music(method, path, q):
    manager = await Manager.request_async()
    sessions = list(manager.get_sessions())
    current = manager.get_current_session()
    if path == '/api/music/sessions':
        return {'sessions': [s.source_app_user_model_id for s in sessions], 'current': current.source_app_user_model_id if current else None}
    wanted = base.qget(q, 'id')
    session = next((s for s in sessions if s.source_app_user_model_id == wanted), None) if wanted else current
    if session is None:
        if method == 'GET':
            return {'available': False}
        raise ValueError('No matching media session')
    info = session.get_playback_info()
    controls = info.controls
    if method == 'POST':
        action = base.qget(q, 'action')
        actions = {'toggle': ('is_play_pause_toggle_enabled', session.try_toggle_play_pause_async), 'next': ('is_next_enabled', session.try_skip_next_async), 'previous': ('is_previous_enabled', session.try_skip_previous_async)}
        if action not in actions:
            raise ValueError('Unknown music action')
        flag, fn = actions[action]
        if not getattr(controls, flag):
            raise ValueError('Action not currently supported')
        if not await fn():
            raise RuntimeError('Media application rejected the action')
        return {'ok': True}
    media = await session.try_get_media_properties_async()
    key = (session.source_app_user_model_id, media.title, media.artist, media.album_title)
    if path == '/api/music/artwork':
        return await artwork(media, key)
    timeline = session.get_timeline_properties()
    return {'available': True, 'id': key[0], 'title': key[1], 'artist': key[2], 'album': key[3], 'has_artwork': media.thumbnail is not None, 'status': int(info.playback_status), 'position': timeline.position.total_seconds(), 'duration': max(0, (timeline.end_time-timeline.start_time).total_seconds()), 'controls': {k: bool(getattr(controls, v)) for k,v in {'toggle':'is_play_pause_toggle_enabled','next':'is_next_enabled','previous':'is_previous_enabled','seek':'is_playback_position_enabled','shuffle':'is_shuffle_enabled','repeat':'is_repeat_enabled'}.items()}}

def dispatch(method, path, q):
    if method == 'GET' and path == '/api/health':
        return {'ok': True, 'version': '3.3-music-alpha'}
    if (method == 'GET' and path in ('/api/music','/api/music/sessions','/api/music/artwork')) or (method == 'POST' and path == '/api/music'):
        with lock:
            return asyncio.run(asyncio.wait_for(music(method,path,q), timeout=10))
    return audio.dispatch(method,path,q)

if __name__ == '__main__':
    base.dispatch = dispatch
    base.main()
