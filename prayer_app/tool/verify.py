"""Run host checks and optional isolated Android journeys. No hosted credentials."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET

from verify_doctor import doctor

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = 'app.praymate'


def require(condition, message):
    if not condition:
        raise AssertionError(message)


class Device:
    def __init__(self, serial, user, event=lambda message: None):
        self.serial, self.user = serial, user
        self.event = event

    def adb(self, *args, binary=False, timeout=45):
        result = subprocess.run(['adb', '-s', self.serial, *map(str, args)],
                                capture_output=True, timeout=timeout)
        if result.returncode:
            raise RuntimeError(result.stderr.decode(errors='replace'))
        return result.stdout if binary else result.stdout.decode(errors='replace').strip()

    def guard(self):
        require(self.serial.startswith('emulator-'), 'Use an Android emulator, never a phone.')
        require(self.adb('shell', 'getprop', 'ro.kernel.qemu') == '1', 'Target is not an emulator.')
        require(self.user > 0, 'A disposable non-owner user is required.')
        require(self.adb('shell', 'am', 'get-current-user') == str(self.user),
                'Current Android user changed. Refusing to drive it.')

    def shell(self, *args):
        self.guard()
        return self.adb('shell', *args)

    def nodes(self):
        self.guard()
        remote = f'/sdcard/prayer-verify-{uuid.uuid4().hex}.xml'
        try:
            output = self.adb('shell', 'uiautomator', 'dump', remote)
            require('dumped to:' in output, f'Accessibility dump failed: {output}')
            raw = self.adb('shell', 'cat', remote)
            return ET.fromstring(raw)
        finally:
            self.adb('shell', 'rm', '-f', remote)

    @staticmethod
    def matches(root, label):
        matches = [n for n in root.iter('node')
                   if label in (n.get('text'), n.get('content-desc')) and n.get('enabled') == 'true']
        clickable = [n for n in matches if n.get('clickable') == 'true']
        return clickable or matches

    def dismiss_location_accuracy(self, root):
        """Declines Google's Location Accuracy prompt, which can cover the app
        whenever location services are on. Returns whether it was showing."""
        if not any('Location Accuracy' in (n.get('text') or '') for n in root.iter('node')):
            return False
        declines = self.matches(root, 'No thanks')
        if len(declines) != 1:
            return False
        self.tap_node(declines[0])
        self.event('Declined the Location Accuracy prompt')
        return True

    def wait(self, label, timeout=25):
        deadline = time.monotonic() + timeout
        last = ''
        while time.monotonic() < deadline:
            try:
                root = self.nodes()
                nodes = self.matches(root, label)
                if len(nodes) == 1:
                    return nodes[0]
                if self.dismiss_location_accuracy(root):
                    time.sleep(.8)
                    continue
                last = f'{len(nodes)} matching controls'
            except (AssertionError, RuntimeError) as error:
                last = str(error)
            time.sleep(.3)
        raise AssertionError(f'Expected one visible {label!r}: {last}')

    def tap_node(self, node):
        left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds')))
        require(right > left and bottom > top, 'Control has no visible bounds.')
        self.shell('input', 'tap', (left + right) // 2, (top + bottom) // 2)

    def tap(self, label):
        self.tap_node(self.wait(label))
        self.event(f'Tapped {label}')

    def unlock_tools(self):
        self.wait('Unlock')
        fields = [n for n in self.nodes().iter('node') if n.get('class') == 'android.widget.EditText']
        require(len(fields) == 1, 'Expected one test-password field.')
        self.tap_node(fields[0])
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            fields = [n for n in self.nodes().iter('node') if n.get('class') == 'android.widget.EditText']
            if len(fields) == 1 and fields[0].get('focused') == 'true':
                break
        require(len(fields) == 1 and fields[0].get('focused') == 'true', 'Password field did not gain focus.')
        self.shell('input', 'text', os.environ.get('PRAYER_TEST_PASSWORD', 'prayer-test-2026'))
        self.tap('Unlock')
        self.wait('Test your prayer flow')

    def scroll_to(self, label):
        for _ in range(10):
            root = self.nodes()
            matches = self.matches(root, label)
            if len(matches) == 1:
                return self.tap_node(matches[0])
            scroll = next((n for n in root.iter('node') if n.get('scrollable') == 'true'), None)
            require(scroll is not None, f'Cannot scroll to {label!r}')
            left, top, right, bottom = map(int, re.findall(r'\d+', scroll.get('bounds')))
            self.shell('input', 'swipe', (left + right) // 2, bottom - 100,
                       (left + right) // 2, top + 120, 350)
        raise AssertionError(f'Could not find {label!r} after scrolling.')

    def capture(self, directory, name):
        self.guard()
        (directory / f'{name}.png').write_bytes(self.adb('exec-out', 'screencap', '-p', binary=True))
        root = self.nodes()
        for node in root.iter('node'):
            if node.get('password') == 'true':
                node.set('text', '[redacted]')
        ET.ElementTree(root).write(directory / f'{name}.xml', encoding='utf-8')

    def playing(self):
        dump = self.adb('shell', 'dumpsys', 'audio')
        return [line.strip() for line in dump.splitlines()
                if 'AudioPlaybackConfiguration piid:' in line and 'USAGE_ALARM' in line
                and (uid := re.search(r'u/pid:(\d+)/', line))
                and int(uid[1]) // 100000 == self.user
                and 'state:started ' in line and 'mutedState:none' in line]


def device_journey(serial, directory, record, checkpoint):
    def event(message):
        record.setdefault('actions', []).append({'time': datetime.now(timezone.utc).isoformat(), 'action': message})
        checkpoint()

    device = Device(serial, 0, event)
    require(serial.startswith('emulator-') and device.adb('shell', 'getprop', 'ro.kernel.qemu') == '1',
            'Android journeys require an emulator.')
    original = int(device.adb('shell', 'am', 'get-current-user'))
    created = None
    apk = ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'
    record['apk_sha256'] = hashlib.sha256(apk.read_bytes()).hexdigest()
    record['android'] = {'serial': serial, 'original_user': original,
                         'api': device.adb('shell', 'getprop', 'ro.build.version.sdk')}
    require(int(record['android']['api']) >= 33, 'The automated permission journey requires API 33 or later.')
    checkpoint()
    try:
        for path in [apk, ROOT / 'build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk']:
            require('Success' in device.adb('install', '-r', path, timeout=120), 'APK installation failed.')
        response = device.adb('shell', 'pm', 'create-user', f'PrayerVerify-{uuid.uuid4().hex[:8]}')
        match = re.search(r'created user id (\d+)', response)
        require(match is not None, f'Could not create isolated user: {response}')
        created = int(match[1])
        require(created > 0 and created != original, 'Invalid disposable user.')
        device.user = created
        record['android']['test_user'] = created
        checkpoint()
        for package in [PACKAGE, PACKAGE + '.test']:
            require('installed for user' in device.adb('shell', 'cmd', 'package', 'install-existing',
                    '--user', created, package), 'Cannot install package for test user.')
        device.adb('shell', 'am', 'switch-user', created)
        deadline = time.monotonic() + 45
        while time.monotonic() < deadline:
            states = device.adb('shell', 'dumpsys', 'user')
            if f'{created}=RUNNING_UNLOCKED' in states:
                break
            time.sleep(1)
        require(f'{created}=RUNNING_UNLOCKED' in states, 'Disposable user did not unlock.')
        device.shell('input', 'keyevent', 224)
        device.shell('wm', 'dismiss-keyguard')
        device.shell('input', 'swipe', 540, 1800, 540, 400, 300)
        # Startup setup asks for every prayer permission, location included, and
        # has no skip, so the test user gets them all here. Battery access is
        # already allowed on a new user.
        for permission in ['POST_NOTIFICATIONS', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION']:
            device.shell('pm', 'grant', '--user', created, PACKAGE, f'android.permission.{permission}')
        for operation in ['SCHEDULE_EXACT_ALARM', 'USE_FULL_SCREEN_INTENT', 'SYSTEM_ALERT_WINDOW']:
            device.shell('appops', 'set', '--user', created, PACKAGE, operation, 'allow')
        device.shell('cmd', 'location', 'set-location-enabled', 'true', '--user', created)
        output = device.adb('shell', 'am', 'instrument', '--user', created, '-w',
                            PACKAGE + '.test/' + PACKAGE + '.alarm.AlarmInstrumentation', timeout=180)
        (directory / 'native.log').write_text(output, encoding='utf-8')
        require('native alarm integration checks passed.' in output and
                not re.search(r'failed|crashed|INSTRUMENTATION_CODE: 0', output, re.I),
                'Native instrumentation failed. See native.log.')
        record['checks'].append({'name': 'native alarm integration', 'status': 'PASS'})
        checkpoint()
        output = device.adb('shell', 'am', 'instrument', '--user', created, '-w', '-e', 'socialOnly', 'true',
                            PACKAGE + '.test/' + PACKAGE + '.alarm.AlarmInstrumentation', timeout=180)
        (directory / 'social.log').write_text(output, encoding='utf-8')
        require('Social blocker checks passed' in output and
                not re.search(r'Exception|crashed|INSTRUMENTATION_CODE: 0', output, re.I),
                'Social blocker checks failed. See social.log.')
        record['checks'].append({'name': 'social blocker checks', 'status': 'PASS'})
        checkpoint()
        device.shell('pm', 'revoke', '--user', created, PACKAGE, 'android.permission.POST_NOTIFICATIONS')
        # The native checks take minutes, long enough for the screen to lock again.
        device.shell('input', 'keyevent', 224)
        device.shell('wm', 'dismiss-keyguard')
        device.shell('input', 'swipe', 540, 1800, 540, 400, 300)
        device.shell('am', 'start', '--user', created, '-n', PACKAGE + '/.MainActivity')
        # Every page has the same Next label, so a tap sent mid-slide is lost.
        # Wait for each page's counter and let the slide finish first.
        for page in range(1, 4):
            device.wait(f'{page} / 3')
            time.sleep(.8)
            device.tap('Next')
        # Without notifications, startup setup stops on that step and has no
        # skip. Revoking kills the app, so denial is only reachable here.
        device.wait('Set up Praymate')
        device.wait('Notifications')
        require(not device.matches(device.nodes(), 'Continue with Google'),
                'Startup setup let the app continue without notifications.')
        require(not device.playing(), 'Alarm playback started while notifications were denied.')
        device.capture(directory, 'notification-denied')
        device.shell('pm', 'grant', '--user', created, PACKAGE, 'android.permission.POST_NOTIFICATIONS')
        event('Granted notifications')
        # Setup rechecks access when the app returns to the foreground.
        device.shell('input', 'keyevent', 3)
        time.sleep(1)
        device.shell('am', 'start', '--user', created, '-n', PACKAGE + '/.MainActivity')
        device.wait('Continue with Google')
        record['doctor'] = doctor(serial, created, apk)
        checkpoint()
        device.capture(directory, 'onboarding-complete')
        device.tap('Alarm test tools')
        device.unlock_tools()
        device.tap('Ring test alarm in 10 seconds')
        device.shell('input', 'keyevent', 3)
        device.shell('input', 'keyevent', 223)
        device.wait("I'm praying", timeout=35)
        record['audio'] = {'first_ring': device.playing()}
        require(record['audio']['first_ring'], 'Alarm UI appeared without started, unmuted alarm playback.')
        checkpoint()
        device.capture(directory, 'locked-alarm-ringing')
        device.tap('Delay')
        device.wait('Delay alarm')
        device.tap('Cancel')
        device.wait("I'm praying")
        require(device.playing(), 'Cancelling the delay silenced the ringing alarm.')
        device.tap('Delay')
        device.wait('10 min')
        # The picker starts at 10 minutes; step it down to 1 by tapping the row above.
        for minutes in range(9, 0, -1):
            device.tap(f'{minutes} min')
            time.sleep(.4)
        device.tap('Delay alarm')
        device.wait('Delayed 1 minute')
        device.capture(directory, 'alarm-delayed')
        deadline = time.monotonic() + 15
        while device.playing() and time.monotonic() < deadline:
            time.sleep(.3)
        require(not device.playing(), 'Accepted delay did not stop playback.')
        device.shell('input', 'keyevent', 3)
        device.shell('input', 'keyevent', 223)
        device.wait("I'm praying", timeout=85)
        record['audio']['delayed_ring'] = device.playing()
        require(record['audio']['delayed_ring'], 'The saved one-minute delay did not ring again.')
        checkpoint()
        device.capture(directory, 'delayed-alarm-ringing')
        device.tap('Delay')
        device.tap('Cancel')
        device.tap("I'm praying")
        device.wait('Logged')
        device.capture(directory, 'alarm-logged')
        deadline = time.monotonic() + 15
        while device.playing() and time.monotonic() < deadline:
            time.sleep(.3)
        require(not device.playing(), 'Playback continued after confirmation.')
        record['audio']['after_confirmation'] = device.playing()
        checkpoint()
        device.shell('input', 'keyevent', 224)
        device.shell('wm', 'dismiss-keyguard')
        device.shell('am', 'start', '--user', created, '-n', PACKAGE + '/.MainActivity')
        device.scroll_to('View test history')
        device.wait('Local test entries only. Your account history is unchanged.')
        device.capture(directory, 'test-history')
        device.shell('am', 'force-stop', '--user', created, PACKAGE)
        data = device.adb('exec-out', 'run-as', PACKAGE, '--user', created,
                          'cat', 'databases/prayer_app.db', binary=True)
        snapshot = directory / 'saved-data.db'
        snapshot.write_bytes(data)
        with sqlite3.connect(f'{snapshot.as_uri()}?mode=ro', uri=True) as database:
            rows = database.execute('SELECT prayer_name,response_bucket,confirmed_at FROM prayer_test_records').fetchall()
            require(len(rows) == 1 and rows[0][0:2] == ('Fajr', 'green_yellow') and rows[0][2] is not None,
                    f'Confirmation was not persisted correctly: {rows}')
            require(database.execute('SELECT COUNT(*) FROM prayer_instances').fetchone()[0] == 0,
                    'Debug responses changed real prayer instances.')
            record['persisted_test_response'] = rows[0]
            checkpoint()
        record['checks'].append({'name': 'onboarding, denied notifications, locked test alarm, invalid and saved delay, confirmation and durable isolated history', 'status': 'PASS'})
    except Exception as failure:
        record['journey_error'] = str(failure)
        if created is not None:
            try:
                device.capture(directory, 'failure')
            except Exception as error:
                record['capture_error'] = str(error)
        raise
    finally:
        if created is not None:
            errors = []
            def cleanup_step(name, action):
                try:
                    action()
                except Exception as error:
                    errors.append(f'{name}: {error}')
                record['android']['cleanup_errors'] = errors
                checkpoint()

            cleanup_step('stop app', lambda: device.adb('shell', 'am', 'force-stop', '--user', created, PACKAGE))
            cleanup_step('restore user', lambda: device.adb('shell', 'am', 'switch-user', original))
            restored = device.adb('shell', 'am', 'get-current-user') == str(original)
            if restored:
                cleanup_step('stop test user', lambda: device.adb('shell', 'am', 'stop-user', '-w', '-f', created))
                def remove_user():
                    deadline = time.monotonic() + 20
                    while True:
                        result = subprocess.run(['adb', '-s', serial, 'shell', 'pm', 'remove-user', str(created)],
                                                capture_output=True, timeout=30)
                        if result.returncode == 0 and b'Success' in result.stdout:
                            return
                        require(time.monotonic() < deadline, 'Could not remove owned test user.')
                        time.sleep(1)
                cleanup_step('remove test user', remove_user)
            else:
                errors.append('Original Android user was not restored; test user retained.')
            record['android']['cleanup'] = 'FAIL' if errors else 'PASS'
            checkpoint()
            require(not errors, '; '.join(errors))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', metavar='EMULATOR_SERIAL')
    parser.add_argument('--device-only', action='store_true', help='Reuse APKs built by a prior full run.')
    args = parser.parse_args()
    parser.error('--device-only requires --android') if args.device_only and not args.android else None
    directory = ROOT / 'build/verification' / datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    directory.mkdir(parents=True)
    record = {'started': datetime.now(timezone.utc).isoformat(), 'checks': [], 'status': 'FAIL'}
    def checkpoint():
        temporary = directory / 'results.tmp'
        temporary.write_text(json.dumps(record, indent=2), encoding='utf-8')
        temporary.replace(directory / 'results.json')
    checkpoint()
    os.environ['FLUTTER_WINDOWS'] = 'false'
    os.environ['FLUTTER_LINUX'] = 'false'
    if 'ANDROID_USER_HOME' not in os.environ and 'USERPROFILE' in os.environ:
        os.environ['ANDROID_USER_HOME'] = str(Path(os.environ['USERPROFILE']) / '.android')

    def check(name, command, cwd=ROOT):
        print(f'RUN {name}', flush=True)
        executable = shutil.which(command[0])
        require(executable is not None, f'Missing command {command[0]}')
        with (directory / f'{name}.log').open('w', encoding='utf-8') as log:
            result = subprocess.run([executable, *command[1:]], cwd=cwd, stdout=log, stderr=subprocess.STDOUT, timeout=1200)
        record['checks'].append({'name': name, 'command': command, 'exit_code': result.returncode,
                                 'status': 'PASS' if result.returncode == 0 else 'FAIL'})
        checkpoint()
        require(result.returncode == 0, f'{name} failed. See {directory / (name + ".log")}')

    try:
        if not args.device_only:
            check('analyze', ['flutter', 'analyze', '--no-pub'])
            check('flutter-tests', ['flutter', 'test', '--no-pub', '--reporter', 'expanded'])
            check('postgres-policies', ['npm', 'test'], ROOT / 'supabase/tests')
            if args.android:
                check('debug-apk', ['flutter', 'build', 'apk', '--debug', '--no-pub', '--android-project-arg=kotlin.incremental=false'])
                check('native-test-apk', [str(ROOT / 'android/gradlew.bat'), '-p', 'android', ':app:assembleDebugAndroidTest', '-Pkotlin.incremental=false'])
        if args.android:
            device_journey(args.android, directory, record, checkpoint)
        record['status'] = 'PASS'
    except Exception as error:
        record['error'] = str(error)
        print(f'FAIL {error}', file=sys.stderr)
    finally:
        record['finished'] = datetime.now(timezone.utc).isoformat()
        checkpoint()
        print(f'{record["status"]}: {directory}', flush=True)
    return 0 if record['status'] == 'PASS' else 1


if __name__ == '__main__':
    sys.exit(main())
