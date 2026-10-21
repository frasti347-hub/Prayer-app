"""Read-only health and build check for a Prayer verification emulator instance."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

PACKAGE = 'com.example.prayer_app'


def doctor(serial, user, apk):
    def adb(*args):
        result = subprocess.run(['adb', '-s', serial, *map(str, args)],
                                capture_output=True, text=True, timeout=30)
        if result.returncode:
            raise RuntimeError(result.stderr.strip() or result.stdout.strip())
        return result.stdout.strip()

    if not serial.startswith('emulator-') or adb('shell', 'getprop', 'ro.kernel.qemu') != '1':
        raise RuntimeError('Expected an Android emulator, never a phone.')
    if adb('shell', 'getprop', 'sys.boot_completed') != '1':
        raise RuntimeError('Emulator boot is incomplete.')
    api = int(adb('shell', 'getprop', 'ro.build.version.sdk'))
    if api < 33:
        raise RuntimeError('The permission journey needs API 33 or later.')
    current = int(adb('shell', 'am', 'get-current-user'))
    if current != user:
        raise RuntimeError(f'Current user is {current}, expected {user}. Do not drive this instance.')
    paths = adb('shell', 'pm', 'path', '--user', user, PACKAGE).splitlines()
    if len(paths) != 1 or not paths[0].startswith('package:'):
        raise RuntimeError('Expected one installed monolithic Prayer APK for this user.')
    installed = adb('shell', 'sha256sum', paths[0][8:]).split()[0].lower()
    expected = hashlib.sha256(apk.read_bytes()).hexdigest()
    if installed != expected:
        raise RuntimeError(f'Installed APK {installed} differs from local APK {expected}.')
    return {'status': 'PASS', 'serial': serial, 'api': api, 'current_user': current,
            'package': PACKAGE, 'apk': str(apk.resolve()), 'apk_sha256': expected,
            'boot_completed': True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', required=True, metavar='EMULATOR_SERIAL')
    parser.add_argument('--user', required=True, type=int, help='Expected current user. Read-only; grants no drive ownership.')
    parser.add_argument('--apk', type=Path, default=Path(__file__).resolve().parents[1] / 'build/app/outputs/flutter-apk/app-debug.apk')
    args = parser.parse_args()
    try:
        result = doctor(args.android, args.user, args.apk)
    except Exception as error:
        print(json.dumps({'status': 'FAIL', 'error': str(error)}, indent=2))
        return 1
    print(json.dumps(result, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
