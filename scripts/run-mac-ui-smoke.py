#!/usr/bin/env python3
"""Keep AX automation in the invoking terminal's trust context, outside the test app."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
import subprocess
import os
import signal
import plistlib
import sys
import time

work, app = map(Path, sys.argv[1:])
if not str(work).startswith('/tmp/seqra-ui-smoke.') or not app.is_relative_to(work):
    raise SystemExit('Refused nonisolated UI smoke paths')
commands = work / 'commands'
commands.mkdir(exist_ok=True)
previous_requests = set(commands.glob('*.json'))
with (app / 'Contents/Info.plist').open('rb') as handle:
    bundle_id = plistlib.load(handle)['CFBundleIdentifier']
if not bundle_id.startswith('com.seqra.audit.ui.'):
    raise SystemExit('Refused product preferences domain')

launch = subprocess.Popen([
    'open', '-n', '-W', str(app),
    '--env', f'CFFIXED_USER_HOME={work}/home', '--env', f'SEQRA_DATA_DIR={work}/data',
    '--env', f'SEQRA_SMOKE_OUTPUT={work}',
    '--stdout', str(work / 'smoke.log'), '--stderr', str(work / 'errors.log'),
    '--args', '--seqra-glass-qa',
])


def act(path):
    try:
        request = json.loads(path.read_text())
        if request['action'] == 'screenshot':
            result = subprocess.run([str(work / 'audit-ax'), str(request['pid']), 'window-id'], capture_output=True, text=True, timeout=15)
            if result.returncode:
                raise RuntimeError(result.stdout + result.stderr)
            name = request['name']
            if '/' in name or name in ('.', '..'):
                raise ValueError('Invalid screenshot name')
            result = subprocess.run(['/usr/sbin/screencapture', '-x', '-l', result.stdout.strip(), str(work / (name + '.png'))], capture_output=True, text=True, timeout=15)
        else:
            result = subprocess.run([str(work / 'audit-ax'), str(request['pid']), request['action'], request['name']], capture_output=True, text=True, timeout=15)
        response = {'status': result.returncode, 'output': result.stdout + result.stderr}
    except Exception as error:
        response = {'status': 99, 'output': f'{type(error).__name__}: {error}'}
    reply = path.with_suffix('.reply')
    temporary = reply.with_suffix('.writing')
    temporary.write_text(json.dumps(response))
    temporary.replace(reply)

seen = set(previous_requests)
try:
    with ThreadPoolExecutor(max_workers=3) as pool:
        futures = []
        deadline = time.monotonic() + 120
        while launch.poll() is None:
            for path in commands.glob('*.json'):
                if path not in seen:
                    seen.add(path)
                    futures.append(pool.submit(act, path))
            if time.monotonic() > deadline:
                raise RuntimeError('UI smoke exceeded 120 seconds')
            time.sleep(0.05)
        for future in futures:
            future.result()
finally:
    if launch.poll() is None:
        for path in seen - previous_requests:
            pid = json.loads(path.read_text())['pid']
            command = subprocess.run(['ps', '-p', str(pid), '-o', 'command='], capture_output=True, text=True).stdout.strip()
            executable = str(app / 'Contents/MacOS/Seqra')
            if command == executable or command.startswith(executable + ' '):
                os.kill(pid, signal.SIGTERM)
        launch.terminate()
raise SystemExit(launch.returncode)
