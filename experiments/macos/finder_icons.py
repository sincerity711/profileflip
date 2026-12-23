"""Control group: rename exact Chrome clones and change only Finder icons."""
import ctypes
import os
from pathlib import Path
import subprocess as sp
import tempfile
import time

from probe import CHROME, ICONS, own_pid, stop


def verify(app, strict=False):
    command = ['codesign', '--verify', '--verbose=1']
    if strict:
        command.append('--strict')
    result = sp.run([*command, app], capture_output=True, text=True)
    print(app.name, 'strict' if strict else 'standard', result.returncode,
          result.stderr.replace(str(app), app.name).strip(), flush=True)
    return result.returncode == 0


def launch(app, data, jobs):
    proc = sp.Popen([app / 'Contents/MacOS/Google Chrome', f'--user-data-dir={data}',
                     '--profile-directory=Default', '--no-first-run',
                     '--no-default-browser-check', '--disable-background-networking',
                     '--use-mock-keychain', 'about:blank'],
                    stdout=sp.DEVNULL, stderr=sp.DEVNULL)
    jobs.append((app, data, proc))
    (data / 'launch.pid').write_text(str(proc.pid))


def inspect(observer, jobs, terminate_middle=False):
    for _ in range(600):
        if all((d / 'SingletonLock').is_symlink() for _, d, _ in jobs):
            break
        time.sleep(.1)
    time.sleep(2)
    args = []
    for app, data, proc in jobs:
        if proc.poll() is not None or own_pid(data) != proc.pid:
            raise RuntimeError('Test Chrome did not start')
        if not (data / 'SingletonLock').is_symlink() or not os.readlink(data / 'SingletonLock').endswith('-' + str(proc.pid)):
            raise RuntimeError('Unexpected Chrome directory lock')
        print(app.name, 'lock matches PID:', proc.pid, flush=True)
        args.extend([str(proc.pid), app])
    env = {**os.environ, 'PROBE_ACTIVATE': '1'}
    env.pop('PROBE_TERMINATE', None)
    if terminate_middle:
        env['PROBE_TERMINATE'] = args[2]
    sp.run([observer, *args], env=env, check=True)


def main(root):
    observer = root / "observe"
    sp.run(['swiftc', Path(__file__).with_name('observe.swift'), '-o', observer], check=True)
    setter = root / "seticon.swift"
    setter.write_text("""
import AppKit
let image = NSImage(contentsOfFile: CommandLine.arguments[1])!
guard NSWorkspace.shared.setIcon(image, forFile: CommandLine.arguments[2], options: []) else { exit(1) }
""")
    sp.run(['swiftc', setter, '-o', root / 'seticon'], check=True)
    clone = ctypes.CDLL(None, use_errno=True).clonefile
    clone.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    clone.restype = ctypes.c_int
    if not verify(CHROME, True):
        raise RuntimeError('Original failed verification')
    jobs = []
    prepared = []
    try:
        for i, icon in enumerate(['ToolbarInfo', 'AlertStopIcon', 'ToolbarCustomizeIcon'], 1):
            app = root / f"Finder Test {i}.app"
            data = root / f"data-{i}"
            data.mkdir()
            if clone(os.fsencode(CHROME), os.fsencode(app), 0):
                raise OSError(ctypes.get_errno(), 'clonefile failed')
            if not verify(app, True):
                raise RuntimeError('Unmodified clone failed verification')
            sp.run([root / 'seticon', ICONS / (icon + '.icns'), app], check=True)
            standard = verify(app)
            verify(app, True)  # Report Finder metadata independently of execution policy.
            policy = sp.run(['spctl', '--assess', '--type', 'execute', '--verbose=2', app],
                            capture_output=True, text=True)
            print(policy.stderr.replace(str(app), app.name).strip(), flush=True)
            if not standard or policy.returncode != 0:
                print('Signature or execution assessment failed. Skipping launch.')
                continue
            prepared.append((app, data))
            launch(app, data, jobs)
        if len(prepared) != 3:
            raise RuntimeError('Expected three approved clones')
        inspect(observer, jobs, terminate_middle=True)
        middle = jobs[1]
        middle[2].wait(timeout=15)
        print('Middle instance exited. Remaining windows:', flush=True)
        inspect(observer, [jobs[0], jobs[2]])
        print('Restarting the same clone with its original test directory:', flush=True)
        launch(middle[0], middle[1], jobs)
        jobs[1] = jobs.pop()
        inspect(observer, jobs)
    finally:
        for app, data, proc in jobs:
            if proc.poll() is None:
                stop(data)
            proc.wait(timeout=10)
        if not verify(CHROME, True):
            raise RuntimeError('Check original Chrome signature')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='my-profiles-finder-') as d:
        main(Path(d))
