"""Launch three temporary Chrome profiles, inspect app identity, and clean up."""
import argparse
import json
import os
import shutil
from pathlib import Path
import plistlib
import shlex
import signal
import subprocess as sp
import tempfile
import time
from uuid import uuid4

CHROME = next(p / "Google Chrome.app" for p in (Path.home() / "Applications", Path("/Applications"))
              if (p / "Google Chrome.app").is_dir())
ICONS = Path("/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources")


def setup(root, index, icon, wrapper):
    name = f"Profile Probe {index}"
    app = root / f"{name}.app"
    contents = app / 'Contents'
    for directory in ('Resources', 'MacOS'):
        (contents / directory).mkdir(parents=True)
    (contents / 'Resources/Icon.icns').write_bytes((ICONS / f"{icon}.icns").read_bytes())
    info = dict(CFBundleName=name, CFBundleDisplayName=name, CFBundlePackageType='APPL',
                CFBundleExecutable='Launch', CFBundleIdentifier='local.my-profiles.test.'+uuid4().hex,
                CFBundleIconFile='Icon.icns', CFBundleVersion='1')
    (contents / 'Info.plist').write_bytes(plistlib.dumps(info))
    data = root / f"data-{index}"
    data.mkdir()
    args = [str(CHROME / "Contents/MacOS/Google Chrome"), f"--user-data-dir={data}",
            "--profile-directory=Default", "--no-first-run", "--no-default-browser-check",
            "--disable-background-networking", "--use-mock-keychain", "about:blank"]
    launch = contents / 'MacOS/Launch'
    if wrapper:
        shutil.copy2(root / 'wrapper', launch)
        (contents / 'Resources/launch.json').write_text(json.dumps(args))
        return app, data
    launch.write_text('#!/bin/bash\necho $$ > ' + shlex.quote(str(data / "launch.pid")) +
                      '\nexec ' + shlex.join(args) + '\n')
    launch.chmod(0o700)
    return app, data


def own_pid(data):
    try:
        pid = int((data / 'launch.pid').read_text().strip())
        cmd = sp.run(['ps', '-ww', '-o', 'command=', '-p', str(pid)], capture_output=True, text=True).stdout
        if pid > 1 and f'--user-data-dir={data} ' in cmd:
            return pid
    except (ValueError, FileNotFoundError):
        pass
    return None


def stop(data):
    pid = own_pid(data)
    if pid:
        os.kill(pid, signal.SIGTERM)
        for _ in range(80):
            if not own_pid(data):
                return
            time.sleep(0.1)
        raise RuntimeError(f"Test process still running: {pid}")


def main(root, wrapper):
    observer = root / 'observer'
    sp.run(['swiftc', str(Path(__file__).with_name('observe.swift')), '-o', observer], check=True)
    if wrapper:
        sp.run(['swiftc', str(Path(__file__).with_name('wrapper.swift')), '-o', root / 'wrapper'], check=True)
    profiles = [setup(root, i, icon, wrapper) for i, icon in enumerate(
        ('ToolbarInfo', 'AlertStopIcon', 'ToolbarCustomizeIcon'), 1)]
    try:
        for app, data in profiles:
            sp.run(['open','-n', app], check=True)
        for _ in range(100):
            if all((data / "SingletonLock").is_symlink() and (data / 'Default').is_dir()
                   for _, data in profiles):
                break
            time.sleep(0.1)
        time.sleep(2)
        args = []
        for app, data in profiles:
            pid = own_pid(data)
            assert pid, f"Missing Chrome PID for {app.name}"
            lock = os.readlink(data / 'SingletonLock')
            print(app.name, pid, 'owns lock:', lock.endswith('-'+str(pid)),
                  'Default directory:', (data / 'Default').is_dir(), flush=True)
            args.extend([str(pid), str(app)])
        if wrapper:
            parents = []
            for app, data in profiles:
                parents.extend([(data / 'parent.pid').read_text(), str(app)])
            print("Native wrapper processes:", flush=True)
            sp.run([observer] + parents, check=True)
        print("Browser processes:", flush=True)
        target = profiles[1][1]
        assert str(own_pid(target)) == args[2]
        sp.run([observer] + args, env=dict(os.environ, PROBE_ACTIVATE='1', PROBE_TERMINATE=args[2]), check=True)
        for _ in range(50):
            if not own_pid(target):
                break
            time.sleep(0.1)
        print('After requesting normal termination of test 2:', [own_pid(d) for _,d in profiles], flush=True)
        sp.run([observer] + args[0:2] + args[4:6], check=True)
    finally:
        for _,data in profiles:
            stop(data)
        time.sleep(0.6)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--wrapper', action='store_true', help='Test a resident native wrapper')
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='my-profiles-') as tmp:
        main(Path(tmp), options.wrapper)
