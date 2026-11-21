"""Check real emulator playback, optionally during a competing-audio probe.

Run only with a deliberately ringing test alarm in a disposable Android user:
python tool/check_alarm_audio.py --user 13 --seconds 90
"""
import argparse
import re
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument('--user', required=True, type=int)
parser.add_argument('--seconds', type=int, default=0)
args = parser.parse_args()
if args.user <= 0 or not 0 <= args.seconds <= 600:
    parser.error('Use a disposable user and a duration from 0 to 600 seconds.')
emulator = subprocess.check_output(
    ['adb', '-s', 'emulator-5554', 'shell', 'getprop', 'ro.kernel.qemu'], text=True,
).strip()
if emulator != '1':
    raise SystemExit('emulator-5554 is not an emulator. Refusing to read it.')
started = time.monotonic()
while True:
    dump = subprocess.check_output(
        ['adb', '-s', 'emulator-5554', 'shell', 'dumpsys', 'audio'], text=True,
    )
    players = []
    for line in dump.splitlines():
        if 'AudioPlaybackConfiguration piid:' not in line or 'USAGE_ALARM' not in line:
            continue
        uid = re.search(r'u/pid:(\d+)/', line)
        if uid and int(uid[1]) // 100000 == args.user:
            players.append(line.strip())
    active = [p for p in players if 'state:started ' in p and 'mutedState:none' in p]
    elapsed = int(time.monotonic() - started)
    if not active:
        print(f'FAIL after {elapsed}s: no unmuted, started alarm player.')
        for player in players:
            print(player)
        raise SystemExit(1)
    print(f'PASS {elapsed}s: alarm playback is started and unmuted.', flush=True)
    if elapsed >= args.seconds:
        break
    time.sleep(min(5, args.seconds - elapsed))
