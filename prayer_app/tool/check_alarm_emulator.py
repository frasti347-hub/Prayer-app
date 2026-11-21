"""Small emulator UI helper. Uses observed accessibility bounds, no account credentials.

Example: python tool/check_alarm_emulator.py --user 10 Next Next Next "Alarm test tools"
Use --list, --password, --scroll, --back, --capture=NAME, or a visible label.
Only the emulator is accepted; run under a separate Android test user.
"""
import os
import argparse
from pathlib import Path
import re
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET

SERIAL = "emulator-5554"
parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
parser.add_argument('--user', type=int, required=True)
arguments, actions = parser.parse_known_args()
if arguments.user <= 0:
    parser.error('Use a disposable Android user, never user 0.')


def adb(*args):
    emulator = subprocess.check_output(
        ["adb", "-s", SERIAL, "shell", "getprop", "ro.kernel.qemu"], text=True,
    ).strip()
    if emulator != '1':
        raise RuntimeError(f'{SERIAL} is not an emulator. Refusing to drive it.')
    current = subprocess.check_output(
        ["adb", "-s", SERIAL, "shell", "am", "get-current-user"], text=True,
    ).strip()
    if current != str(arguments.user):
        raise RuntimeError('Current Android user differs from --user. Refusing to drive it.')
    return subprocess.check_output(["adb", "-s", SERIAL, *args], text=True).strip()


def nodes():
    path = f'/sdcard/prayer-alarm-ui-{uuid.uuid4().hex}.xml'
    try:
        output = adb("shell", "uiautomator", "dump", path)
        if 'dumped to:' not in output:
            raise RuntimeError(f'Accessibility dump failed: {output}')
        raw = adb("shell", "cat", path)
        return list(ET.fromstring(raw).iter("node"))
    finally:
        adb("shell", "rm", "-f", path)


def tap(node):
    left, top, right, bottom = map(int, re.findall(r"\d+", node.attrib["bounds"]))
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


for action in actions:
    if action == "--back":
        adb("shell", "input", "keyevent", "4")
    elif action in ("--scroll", "--scroll-up", "--scroll-small", "--scroll-up-small"):
        scroll = next(n for n in nodes() if n.get("scrollable") == "true")
        left, top, right, bottom = map(int, re.findall(r"\d+", scroll.get("bounds")))
        if action.endswith("small"):
            middle = (top + bottom) // 2
            start_y, end_y = (middle + 200, middle - 200) if action == "--scroll-small" else (middle - 200, middle + 200)
        else:
            start_y, end_y = (bottom - 120, top + 150) if action == "--scroll" else (top + 150, bottom - 120)
        adb("shell", "input", "swipe", str((left + right) // 2), str(start_y),
            str((left + right) // 2), str(end_y), "400")
    elif action == "--password":
        field = next(n for n in nodes() if n.get("class") == "android.widget.EditText")
        tap(field)
        adb("shell", "input", "text", os.environ.get("PRAYER_TEST_PASSWORD", "prayer-test-2026"))
        adb("shell", "input", "keyevent", "4")
    elif action.startswith("--capture="):
        name = action.split("=", 1)[1]
        if not re.fullmatch(r"[a-z0-9_-]+", name):
            raise ValueError("Use a simple screenshot name")
        directory = Path("build/alarm-preview")
        directory.mkdir(parents=True, exist_ok=True)
        adb("shell", "screencap", "-p", "/sdcard/prayer-alarm-screen.png")
        adb("pull", "/sdcard/prayer-alarm-screen.png", str(directory / f"{name}.png"))
    elif action == "--list":
        for node in nodes():
            label = node.get("text") or node.get("content-desc")
            if label and node.get("password") != "true":
                print(label.replace("\n", " / "))
    else:
        matches = [n for n in nodes() if (n.get("text") == action or n.get("content-desc") == action)]
        clickable = [n for n in matches if n.get("clickable") == "true"]
        if len(clickable) == 1:
            matches = clickable
        if len(matches) != 1:
            raise RuntimeError(f"Expected one visible control named {action!r}, found {len(matches)}")
        tap(matches[0])
    time.sleep(0.4)
