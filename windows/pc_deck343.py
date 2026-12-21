"""PC Deck 3.4.3 alpha: verified-target Apple Music queue actions in an isolated worker."""
import json
import math
import re
import subprocess
import sys
import threading
import time
from pathlib import Path


def qget(q, name, default=None):
    return q.get(name, [default])[0]

QUEUE_IDS = {'PlayQueueListViewManual': 'manual', 'PlayQueueListView': 'regular', 'PlayQueueListViewAutoplay': 'autoplay'}


def window():
    matches = [w for w in Desktop(backend='uia').windows(visible_only=False)
               if w.window_text().strip().casefold() == 'apple music']
    if len(matches) != 1:
        raise ValueError('Expected one Apple Music window; open the desktop app')
    return matches[0]


def find(w, aid):
    matches = [c for c in w.descendants() if c.element_info.automation_id == aid]
    if len(matches) != 1:
        raise ValueError('Control unavailable or ambiguous: ' + aid)
    return matches[0]


def read_queue(w):
    rows = {}
    controls = w.descendants()
    queue_controls = [{'id': c.element_info.automation_id, 'type': c.element_info.control_type} for c in controls if 'PlayQueue' in (c.element_info.automation_id or '')]
    panel = [c for c in controls if c.element_info.automation_id == 'PlayQueueToggleButton']
    panel_open = None
    if len(panel) == 1:
        try:
            panel_open = panel[0].iface_toggle.CurrentToggleState == 1
        except Exception:
            pass
    for c in controls:
        kind = QUEUE_IDS.get(c.element_info.automation_id)
        if kind is None:
            continue
        entries = []
        for item in [x for x in c.descendants() if x.element_info.control_type == 'ListItem'][:100]:
            parts = [x.element_info.name for x in item.descendants() if x.element_info.control_type == 'Text']
            if len(parts) >= 3 and re.fullmatch(r'\d+:\d{2}(?::\d{2})?', parts[-1]):
                entries.append({'title': parts[0], 'artist_album': parts[1], 'duration': parts[-1], 'label': item.element_info.name})
            else:
                entries.append({'title': item.element_info.name, 'artist_album': '', 'duration': None, 'label': item.element_info.name})
        rows[kind] = entries
    return {'available': bool(rows), 'minimized': bool(IsIconic(w.handle)), 'queues': rows, 'partial': True, 'diagnostic': {'panel_open': panel_open, 'window_handle': w.handle, 'control_count': len(controls), 'queue_controls': queue_controls, 'playing_next_visible': any(c.element_info.name == 'Playing Next' for c in controls)}}



def queue_items(w, kind):
    ids = {v: k for k, v in QUEUE_IDS.items()}
    if kind not in ids:
        raise ValueError('Unknown queue section')
    c = find(w, ids[kind])
    return [x for x in c.descendants() if x.element_info.control_type == 'ListItem'][:100]


def labels(items):
    return [x.element_info.name for x in items]


def checked_target(items, q):
    try:
        index = int(qget(q, 'index', '-1'))
    except (TypeError, ValueError):
        raise ValueError('Invalid queue index') from None
    label = qget(q, 'label')
    names = labels(items)
    if not 0 <= index < len(names) or not label or names[index] != label:
        raise ValueError('Queue changed; refresh before editing')
    if names.count(label) != 1:
        raise ValueError('Duplicate queue label; cannot safely identify target')
    return index, names


def normalized(text):
    return ' '.join(text.replace('\u201c', '"').replace('\u201d', '"').split()).casefold()


def edit_queue(w, q):
    from pywinauto import mouse
    from win32gui import GetCursorPos
    action = qget(q, 'action')
    if action not in ('open', 'remove', 'play'):
        raise ValueError('Unknown or unimplemented queue action')
    if IsIconic(w.handle):
        raise ValueError('Restore Apple Music before editing the queue')
    if action == 'open':
        button = find(w, 'PlayQueueToggleButton').iface_toggle
        state = button.CurrentToggleState
        if state == 0:
            button.Toggle()
            time.sleep(1.5)
        elif state != 1:
            raise ValueError('Unknown queue panel state')
        if find(w, 'PlayQueueToggleButton').iface_toggle.CurrentToggleState != 1:
            raise ValueError('Queue panel did not open')
        return {'ok': True, 'action': action, 'panel_open': True}
    if qget(q, 'section') != 'manual':
        raise ValueError('Only manual queue editing is enabled in this alpha')
    if find(w, 'PlayQueueToggleButton').iface_toggle.CurrentToggleState != 1:
        raise ValueError('Open the Playing Next queue first')
    w.set_focus()
    time.sleep(0.4)
    if GetForegroundWindow() != w.handle:
        raise ValueError('Apple Music is not foreground; action aborted')
    items = queue_items(w, 'manual')
    index, before = checked_target(items, q)
    item = items[index]
    parts = [x.element_info.name for x in item.descendants() if x.element_info.control_type == 'Text']
    if not parts or not parts[0] or not item.is_visible():
        raise ValueError('Target title or visible row unavailable')
    title = parts[0]
    r = item.rectangle()
    point = ((r.left+r.right)//2, (r.top+r.bottom)//2)
    if r.right <= r.left or r.bottom <= r.top:
        raise ValueError('Target rectangle invalid')
    mouse.move(coords=point)
    time.sleep(0.3)
    if GetCursorPos() != point or GetForegroundWindow() != w.handle:
        raise ValueError('Cursor or foreground changed; action aborted')
    hit = Desktop(backend='uia').from_point(*point)
    correct = False
    for _ in range(8):
        if hit is None:
            break
        info = hit.element_info
        if info.control_type == 'ListItem':
            if info.name != before[index]:
                break
            parent = hit.parent()
            for _ in range(8):
                if parent is None:
                    break
                if parent.element_info.automation_id == 'PlayQueueListViewManual':
                    correct = True
                    break
                parent = parent.parent()
            break
        hit = hit.parent()
    if not correct or labels(queue_items(w, 'manual')) != before:
        raise ValueError('Queue target or order changed; action aborted')
    # Do not operate a previously opened context menu.
    old_menus = [m for m in w.descendants(control_type='MenuItem') if m.is_visible()]
    if any(m.element_info.name.strip() == 'Remove from Playing Next' for m in old_menus):
        raise ValueError('Close the existing context menu before editing')
    if GetCursorPos() != point or GetForegroundWindow() != w.handle:
        raise ValueError('Cursor or foreground changed; action aborted')
    mouse.right_click(coords=point)
    time.sleep(0.8)
    menus = [m for m in w.descendants(control_type='MenuItem') if m.is_visible()]
    play_name = normalized('Play "' + title + '"')
    play = [m for m in menus if normalized(m.element_info.name) == play_name]
    remove = [m for m in menus if m.element_info.name.strip() == 'Remove from Playing Next']
    if len(play) != 1 or len(remove) != 1:
        raise ValueError('Context menu target not verified; no action attempted')
    if GetForegroundWindow() != w.handle:
        raise ValueError('Foreground changed; action aborted')
    target = remove[0] if action == 'remove' else play[0]
    if not target.is_enabled():
        raise ValueError('Queue menu command is disabled')
    if action == 'play':
        previous = find(w, 'LCD').element_info.name
        expected_now = normalized(title + ' ' + parts[1]) if len(parts) > 1 else None
        if not expected_now or normalized(previous) == expected_now:
            raise ValueError('Cannot verify a distinct playback change for this song')
        if GetForegroundWindow() != w.handle:
            raise ValueError('Foreground changed; action aborted')
    target.iface_invoke.Invoke()
    time.sleep(1.5)
    if action == 'remove':
        expected = before[:index] + before[index+1:]
        try:
            after = labels(queue_items(w, 'manual'))
        except ValueError:
            # A disappearing manual list may be normal after the last item,
            # but cannot prove it was removed. Report an unverified outcome.
            after = None
        if after != expected:
            raise ValueError('Removal outcome unverified; refresh queue before retrying')
        return {'ok': True, 'action': action, 'verified': True, 'title': title, 'remaining': len(after)}
    now = find(w, 'LCD').element_info.name
    # The LCD name combines title and artist. Check both known fields.
    expected_now = normalized(title + ' ' + parts[1]) if len(parts) > 1 else None
    if not expected_now or normalized(now) != expected_now:
        raise ValueError('Playback outcome unverified; check current song before retrying')
    return {'ok': True, 'action': action, 'verified': True, 'title': title, 'now_playing': now}


def advanced(method, path, q):
    before = GetForegroundWindow()
    w = window()
    if path == '/api/music/queue' and method == 'GET':
        result = read_queue(w)
    elif path == '/api/music/queue' and method == 'POST':
        result = edit_queue(w, q)
    elif path == '/api/music/apple' and method == 'GET':
        slider = find(w, 'LCDScrubber').iface_range_value
        result = {'shuffle': bool(find(w, 'ShuffleButton').iface_toggle.CurrentToggleState),
                  'repeat': find(w, 'RepeatButton').element_info.name,
                  'position': slider.CurrentValue, 'minimum': slider.CurrentMinimum,
                  'maximum': slider.CurrentMaximum, 'gaming': True}
    elif path == '/api/music/apple' and method == 'POST':
        action = qget(q, 'action')
        if IsIconic(w.handle):
            raise ValueError('Restore Apple Music before using advanced controls')
        if action == 'seek':
            slider = find(w, 'LCDScrubber').iface_range_value
            value = float(qget(q, 'value', 'nan'))
            if not math.isfinite(value) or not slider.CurrentMinimum <= value <= slider.CurrentMaximum:
                raise ValueError('Seek outside current track range')
            if slider.CurrentIsReadOnly:
                raise ValueError('Seek is read-only')
            slider.SetValue(value)
        elif action == 'shuffle':
            find(w, 'ShuffleButton').iface_toggle.Toggle()
        elif action == 'repeat':
            find(w, 'RepeatButton').iface_invoke.Invoke()
        else:
            raise ValueError('Unknown advanced action')
        result = {'ok': True, 'action': action}
    else:
        raise ValueError('Unsupported advanced endpoint')
    result['focus_unchanged'] = before == GetForegroundWindow()
    return result



def worker_main():
    global Desktop, IsIconic, GetForegroundWindow
    try:
        sys.coinit_flags = 0
        from pywinauto import Desktop
        from win32gui import IsIconic, GetForegroundWindow
        method, path, q = json.load(sys.stdin)
        result = advanced(method, path, q)
        print(json.dumps({'result': result}, ensure_ascii=True), flush=True)
    except Exception as exc:
        print(json.dumps({'error': str(exc)}, ensure_ascii=True), flush=True)


if __name__ == '__main__' and sys.argv[1:] == ['--uia-worker']:
    worker_main()
    sys.exit(0)

import pc_deck33 as music
base = music.base
lock = threading.Lock()
gaming = True


def dispatch(method, path, q):
    global gaming
    if method == 'GET' and path == '/api/health':
        return {'ok': True, 'version': '3.4.3-queue-alpha'}
    if path not in ('/api/music/gaming', '/api/music/queue', '/api/music/apple'):
        return music.dispatch(method, path, q)
    if not lock.acquire(blocking=False):
        raise ValueError('Apple Music request busy; retry later')
    try:
        if path == '/api/music/gaming':
            if method == 'POST':
                value = qget(q, 'enabled')
                if value not in ('0', '1'):
                    raise ValueError('enabled must be 0 or 1')
                gaming = value == '1'
            return {'enabled': gaming}
        if method == 'POST' and gaming:
            raise ValueError('Gaming Mode blocks focus-stealing Apple Music actions')
        try:
            proc = subprocess.run([sys.executable, '-u', str(Path(__file__).resolve()), '--uia-worker'],
                input=json.dumps([method, path, q]), capture_output=True, encoding='utf-8',
                timeout=25 if path == '/api/music/queue' and method == 'POST' else 12, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
        except subprocess.TimeoutExpired:
            raise ValueError('Apple Music UI Automation timed out; action outcome unknown; do not automatically retry') from None
        if proc.returncode != 0:
            raise ValueError('Apple Music worker failed: ' + proc.stderr.strip()[-500:])
        try:
            payload = json.loads(proc.stdout)
        except ValueError:
            raise ValueError('Invalid Apple Music worker response: ' + proc.stderr.strip()[-500:]) from None
        if 'error' in payload:
            raise ValueError(payload['error'])
        result = payload['result']
        if path == '/api/music/apple' and method == 'GET':
            result['gaming'] = gaming
        return result
    finally:
        lock.release()


if __name__ == '__main__':
    base.dispatch = dispatch
    print('PC Deck 3.4.3 queue alpha | Gaming Mode enabled', flush=True)
    base.main()
