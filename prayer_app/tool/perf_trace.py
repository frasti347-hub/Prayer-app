"""Time cold starts and tab switches of an installed PERF_TRACE build on an emulator.

Build and install first:
  flutter build apk --profile --no-pub --dart-define-from-file=.env --dart-define=PERF_TRACE=true
The app must already be past onboarding and permission setup, signed in or not.
"""
import argparse
import json
from pathlib import Path
import re
import statistics
import subprocess
import time
import xml.etree.ElementTree as ET

PACKAGE = 'com.example.prayer_app'
ROOT = Path(__file__).resolve().parents[1]
# Tab label -> (nav mark, marks awaited after the tap; the last one ends the wait).
TABS = [
    ('Alarms', 'alarms', ['alarms_first_frame', 'alarms_ready']),
    ('Settings', 'settings', ['settings_first_frame', 'settings_ready', 'settings_reminders_ready']),
    ('Prayer grid', 'grid', ['history_first_frame', 'history_ready', 'history_loaded']),
    ('Home', 'home', ['home_resumed']),
]
STARTUP = ['main_start', 'backend_ready', 'run_app', 'home_mounted', 'home_times', 'home_artwork', 'home_idle']


def adb(serial, *args, timeout=60):
    result = subprocess.run(['adb', '-s', serial, *map(str, args)], capture_output=True, timeout=timeout)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors='replace'))
    return result.stdout.decode(errors='replace')


def marks(serial):
    """All marks since the last logcat clear, as (name, epoch seconds), oldest first."""
    found = []
    for line in adb(serial, 'logcat', '-d', '-v', 'epoch', '-s', 'flutter:I').splitlines():
        match = re.search(r'PRAYER_PERF (\w+) (\d+)', line)
        if match:
            found.append((match[1], int(match[2]) / 1e6))
    return found


def wait_for(serial, name, after=0.0, timeout=60):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        found = marks(serial)
        if any(mark == name and at >= after for mark, at in found):
            return found
        time.sleep(.25)
    raise AssertionError(f'No {name} mark within {timeout} seconds.')


def tab_centres(serial):
    adb(serial, 'shell', 'uiautomator', 'dump', '/sdcard/prayer-perf.xml')
    root = ET.fromstring(adb(serial, 'shell', 'cat', '/sdcard/prayer-perf.xml'))
    adb(serial, 'shell', 'rm', '-f', '/sdcard/prayer-perf.xml')
    centres = {}
    for node in root.iter('node'):
        label = node.get('content-desc')
        if label in {tab[0] for tab in TABS}:
            left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds')))
            centres[label] = ((left + right) // 2, (top + bottom) // 2)
    missing = {tab[0] for tab in TABS} - centres.keys()
    if missing:
        raise AssertionError(f'Home is not showing its tabs: missing {sorted(missing)}')
    return centres


def run_once(serial, cycles):
    adb(serial, 'shell', 'am', 'force-stop', PACKAGE)
    time.sleep(1)
    adb(serial, 'logcat', '-c')
    started = float(adb(serial, 'shell', 'date', '+%s.%N'))
    launch = adb(serial, 'shell', 'am', 'start', '-W', '-n', f'{PACKAGE}/.MainActivity')
    total = re.search(r'TotalTime: (\d+)', launch)
    found = wait_for(serial, 'home_idle')
    first = {}
    for name, at in found:
        first.setdefault(name, at)
    # `date` runs just before `am start`, so these include process creation.
    result = {'first_frame_ms': int(total[1]) if total else None}
    result.update({name: round((first[name] - started) * 1000, 1) for name in STARTUP if name in first})
    centres = tab_centres(serial)
    for cycle in range(cycles):
        for label, tab, awaited in TABS:
            x, y = centres[label]
            adb(serial, 'shell', 'input', 'tap', x, y)
            tapped = [at for name, at in wait_for(serial, f'nav_tap_{tab}', timeout=15) if name == f'nav_tap_{tab}'][-1]
            found = wait_for(serial, awaited[-1], after=tapped)
            for name in awaited:
                times = [at for mark, at in found if mark == name and at >= tapped]
                if times:
                    result[f'{"cold" if cycle == 0 else "warm"}_{name}'] = round(
                        (times[0] - tapped) * 1000, 1)
            time.sleep(.6)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', required=True, metavar='EMULATOR_SERIAL')
    parser.add_argument('--runs', type=int, default=8)
    parser.add_argument('--cycles', type=int, default=2, help='Tab round trips per run.')
    parser.add_argument('--name', default='trace')
    args = parser.parse_args()
    if not args.android.startswith('emulator-') or adb(args.android, 'shell', 'getprop', 'ro.kernel.qemu').strip() != '1':
        raise SystemExit('Use an Android emulator, never a phone.')
    runs = []
    for index in range(args.runs):
        runs.append(run_once(args.android, args.cycles))
        print(f'run {index + 1}: {json.dumps(runs[-1])}', flush=True)
    keys = sorted({key for run in runs for key in run})
    summary = {}
    for key in keys:
        values = [run[key] for run in runs if run.get(key) is not None]
        summary[key] = {'median': round(statistics.median(values), 1), 'min': min(values),
                        'max': max(values), 'count': len(values)}
    output = ROOT / 'build' / 'perf' / f'{args.name}.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps({'runs': runs, 'median_ms': {k: v['median'] for k, v in summary.items()},
                                  'summary': summary}, indent=2))
    print(json.dumps({k: v['median'] for k, v in summary.items()}, indent=2))
    print(output)


if __name__ == '__main__':
    main()
