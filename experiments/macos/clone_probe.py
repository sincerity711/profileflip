"""Compare Chrome's original signature and an isolated, rebranded APFS clone."""
import argparse
import ctypes
import os
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess as sp
import tempfile
import time
from uuid import uuid4

from probe import CHROME, ICONS

libc = ctypes.CDLL(None, use_errno=True)
FRAMEWORK = Path('Contents/Frameworks/Google Chrome Framework.framework/Versions/Current/Google Chrome Framework')
EXEC = Path('Contents/MacOS/Google Chrome')


def attributes(path):
    # Darwin attrlist, ATTR_CMNEXT_PRIVATESIZE | ATTR_CMNEXT_CLONEID.
    query = struct.pack('=HHIIIII', 5, 0, 0, 0, 0, 0, 0x108)
    buf = ctypes.create_string_buffer(20)
    if libc.getattrlist(os.fsencode(path), query, buf, len(buf), 0x20):
        raise OSError(ctypes.get_errno(), 'getattrlist')
    size, private, clone_id = struct.unpack('=IqQ', buf.raw)
    if size != len(buf):
        raise RuntimeError('Unexpected filesystem attributes')
    return private, clone_id


def measure(app, stage):
    logical = private = 0
    seen = set()
    for folder, _, files in os.walk(app):
        for file in files:
            path = Path(folder) / file
            if path.is_symlink():
                continue
            st = path.stat()
            if st.st_ino not in seen:
                seen.add(st.st_ino)
                logical += st.st_size
                private += attributes(path)[0]
    shared = attributes(CHROME / FRAMEWORK)[1] == attributes(app / FRAMEWORK)[1]
    print(stage, 'logical=', logical, 'private=', private, 'framework shares clone ID=', shared, flush=True)


def verify(app, deep=False):
    args = ['codesign', '--verify', '--strict'] + (['--deep'] if deep else [])
    result = sp.run([*args, app], capture_output=True, text=True)
    print(app.name, 'verified=' + str(result.returncode == 0),
          result.stderr.strip().replace(str(app), app.name)[:280], flush=True)
    return result.returncode == 0


def details(app):
    output = sp.run(['codesign', '-dvv', app], capture_output=True, text=True, check=True).stderr
    for line in output.splitlines():
        if line.startswith(('Identifier=', 'TeamIdentifier=', 'CodeDirectory ', 'Signature=', 'Notarization Ticket=')):
            print(line, flush=True)
    return output


def prepare(root, i, icon, nested):
    name = 'Profile Clone ' + str(i)
    app = root / (name + '.app')
    if libc.clonefile(os.fsencode(CHROME), os.fsencode(app), 0):
        raise OSError(ctypes.get_errno(), 'clonefile failed')
    info = Path('Contents/Info.plist')
    for path in [EXEC, info, Path('Contents/_CodeSignature/CodeResources')]:
        if (app / path).samefile(CHROME / path) or not (app / path).resolve().is_relative_to(app.resolve()):
            raise RuntimeError('Unsafe clone destination')
    measure(app, 'pristine')
    if not verify(app):
        raise RuntimeError('Pristine clone signature failed')
    config = plistlib.loads((app / info).read_bytes())
    identity = 'local.my-profiles.clone.' + uuid4().hex
    config.update(CFBundleIdentifier=identity, CFBundleName=name, CFBundleDisplayName=name,
                  CFBundleIconFile='Probe.icns', KSProductID=identity)
    config.pop('CFBundleIconName', None)
    (app / info).write_bytes(plistlib.dumps(config))
    shutil.copyfile(ICONS / (icon + '.icns'), app / 'Contents/Resources/Probe.icns')
    measure(app, 'customized')
    if verify(app):
        raise RuntimeError('Unexpectedly valid original signature after modifying sealed files')
    # Keep the existing code-signing flags and runtime. Do not transfer Google entitlements.
    sign = ['codesign', '--force', '--sign', '-', '--preserve-metadata=flags,runtime']
    if nested:
        # Chrome puts libraries outside the nested code directories scanned by codesign.
        framework = (app / FRAMEWORK).parent.resolve()
        if not framework.is_relative_to(app.resolve()):
            raise RuntimeError('Framework points outside the clone')
        for lib in sorted((framework / 'Libraries').glob('*.dylib')):
            if lib.is_symlink() or lib.samefile(CHROME / FRAMEWORK.parent / 'Libraries' / lib.name):
                raise RuntimeError('Unsafe library path')
            sp.run([*sign, lib], check=True)
        sp.run([*sign, '--deep', framework], check=True)
    sp.run([*sign, *(['--deep'] if nested else []), app], check=True)
    if nested:
        framework = (app / FRAMEWORK).parent
        for binary in [framework / 'Libraries/libaperitif.dylib', app / FRAMEWORK,
                       framework / 'Helpers/Google Chrome Helper (Renderer).app']:
            nested_info = details(binary)
            if 'Signature=adhoc' not in nested_info:
                raise RuntimeError('Nested code still has a different signer')
            if binary.suffix == '.app' and 'kill,restrict,runtime' not in nested_info:
                raise RuntimeError('Helper flags changed')
    output = details(app)
    if not all(flag in output for flag in ('kill,restrict,library-validation,runtime', 'Identifier=' + identity)):
        raise RuntimeError('Unexpected hardened runtime flags or signing identifier')
    measure(app, 'signed')
    if not verify(app, deep=True):
        raise SystemExit('Static signature verification failed. The clone was not launched.')
    data = root / ('profile-' + str(i))
    data.mkdir()
    return app, data


def launch(root, app, data):
    log = root / (data.name + '.log')
    cmd = [app / EXEC, f'--user-data-dir={data}', '--profile-directory=Default',
           '--no-first-run', '--no-default-browser-check', '--disable-background-networking',
           '--use-mock-keychain', 'about:blank']
    with log.open('wb') as stderr:
        process = sp.Popen(cmd, stdout=sp.DEVNULL, stderr=stderr)
    return process, log


def inspect(root, nested):
    observer = root / 'observer'
    sp.run(['swiftc', str(Path(__file__).with_name('observe.swift')), '-o', observer], check=True)
    runs = []
    try:
        for i, icon in enumerate(['ToolbarInfo', 'AlertStopIcon', 'ToolbarCustomizeIcon'], 1):
            app, data = prepare(root, i, icon, nested)
            process, log = launch(root, app, data)
            runs.append((process, app))
            for _ in range(100):
                if process.poll() is not None or (data / 'Default').is_dir():
                    break
                time.sleep(.1)
            time.sleep(1.5)
            print(app.name, 'exit=', process.poll(), 'Default=', (data / 'Default').is_dir(), flush=True)
            if process.returncode is not None:
                print(log.read_text(errors='replace').replace(str(root), '<tmp>')[:1400], flush=True)
                raise SystemExit('Clone failed to start. See the loader output above.')
            if not (data / 'Default').is_dir():
                raise SystemExit('No isolated Default profile appeared before timeout.')
            sp.run([observer, str(process.pid), app], check=True)
        args = [a for process, app in runs for a in (str(process.pid), str(app))]
        sp.run([observer, *args], env=dict(os.environ, PROBE_ACTIVATE='1'), check=True)
        runs[1][0].terminate()
        runs[1][0].wait(timeout=8)
        print('After SIGTERM to second instance:', [p.poll() for p, _ in runs], flush=True)
        sp.run([observer, *args[:2], *args[4:]], check=True)
    finally:
        for process, app in runs:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=8)
        time.sleep(.5)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--nested', action='store_true', help='Also locally sign nested code in the clone')
    options = parser.parse_args()
    details(CHROME)
    if not verify(CHROME, deep=True):
        raise RuntimeError('Original Chrome signature failed')
    try:
        with tempfile.TemporaryDirectory(prefix='my-profiles-clone-') as temp:
            inspect(Path(temp), options.nested)
    finally:
        if not verify(CHROME, deep=True):
            raise RuntimeError('Recheck of original Chrome signature failed')
