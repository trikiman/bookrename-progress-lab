"""Build only in macOS CI; all installs target a newly created SIMULATOR, never USB."""
import importlib.util
import json
import os
import platform
import plistlib
import statistics
import subprocess
import time
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = 'org.bookrename.progresslab'
APP_SOURCE = ROOT / 'ios/ProgressLabApp.swift'


def run(*args, timeout=240):
    p = subprocess.run(list(args), cwd=ROOT, text=True, capture_output=True, timeout=timeout)
    if p.returncode:
        raise RuntimeError(f'{args[0]} failed: {p.stdout}\n{p.stderr}')
    return p.stdout.strip()


def main():
    assert APP_SOURCE.is_file(), 'iOS test application is not implemented yet'
    assert platform.system() == 'Darwin', 'Xcode macOS SDK required; no Windows pseudo-build'
    reader_spec = importlib.util.spec_from_file_location('reader', ROOT / 'host/progress_reader.py')
    assert reader_spec is not None and reader_spec.loader is not None
    reader = importlib.util.module_from_spec(reader_spec)
    reader_spec.loader.exec_module(reader)
    core = ROOT / 'Sources/ProgressCore/ProgressExporter.swift'
    builds = {}
    for sdk, target in [('iphoneos', 'arm64-apple-ios16.0'),
                        ('iphonesimulator', 'arm64-apple-ios16.0-simulator')]:
        app = ROOT / 'build' / sdk / 'ProgressLab.app'
        app.mkdir(parents=True, exist_ok=True)
        sdk_path = run('xcrun', '--sdk', sdk, '--show-sdk-path')
        run('xcrun', '--sdk', sdk, 'swiftc', '-sdk', sdk_path, '-target', target,
            '-swift-version', '5', '-parse-as-library', str(core), str(APP_SOURCE),
            '-o', str(app / 'ProgressLab'), '-framework', 'SwiftUI', '-framework', 'AVFoundation')
        info = {'CFBundleIdentifier': BUNDLE, 'CFBundleName': 'ProgressLab',
                'CFBundleDisplayName': 'BookRename Progress Lab', 'CFBundleExecutable': 'ProgressLab',
                'CFBundlePackageType': 'APPL', 'CFBundleShortVersionString': '0.1.0',
                'CFBundleVersion': '1', 'MinimumOSVersion': '16.0',
                'CFBundleSupportedPlatforms': ['iPhoneOS' if sdk == 'iphoneos' else 'iPhoneSimulator'],
                'LSRequiresIPhoneOS': True, 'UIDeviceFamily': [1, 2],
                'UIFileSharingEnabled': True, 'LSSupportsOpeningDocumentsInPlace': True,
                'UILaunchScreen': {}, 'UISupportedInterfaceOrientations': ['UIInterfaceOrientationPortrait']}
        (app / 'Info.plist').write_bytes(plistlib.dumps(info))
        assert not list(app.glob('*.mobileprovision')) and not list(app.glob('*.entitlements'))
        if sdk == 'iphonesimulator':
            run('codesign', '--force', '--sign', '-', str(app))  # Simulator ad-hoc only, no identity/account.
        builds[sdk] = {'binary_bytes': (app / 'ProgressLab').stat().st_size,
                       'bundle_id': info['CFBundleIdentifier'],
                       'signing': 'ad-hoc simulator only' if sdk == 'iphonesimulator' else 'no provisioning; not installable'}
    runtimes = json.loads(run('xcrun', 'simctl', 'list', 'runtimes', '-j'))['runtimes']
    ios = [r for r in runtimes if r.get('isAvailable') and '.iOS-' in r['identifier']]
    assert ios, 'No iOS simulator runtime installed'
    runtime = next((r for r in ios if r.get('version') == '18.5'), ios[-1])
    device_types = json.loads(run('xcrun', 'simctl', 'list', 'devicetypes', '-j'))['devicetypes']
    dtype = next(d for d in device_types if d['name'] == 'iPhone 16')
    sim = run('xcrun', 'simctl', 'create', 'BookRename-Isolated-CI', dtype['identifier'], runtime['identifier'])
    samples = []
    try:
        run('xcrun', 'simctl', 'boot', sim)
        run('xcrun', 'simctl', 'bootstatus', sim, '-b', timeout=300)
        run('xcrun', 'simctl', 'install', sim, str(ROOT / 'build/iphonesimulator/ProgressLab.app'))
        run('xcrun', 'simctl', 'launch', sim, BUNDLE, '--ci-autoplay')
        data_root = Path(run('xcrun', 'simctl', 'get_app_container', sim, BUNDLE, 'data'))
        exchange = data_root / 'Documents/ProgressExchange'
        deadline = time.monotonic() + 30
        while not exchange.is_dir() and time.monotonic() < deadline:
            time.sleep(0.1)
        assert exchange.is_dir(), 'App failed to create isolated exchange folder'
        instance = None

        def request(timeout=5):
            nonlocal instance
            request_id, requested_at = str(uuid.uuid4()), time.time()
            start = time.monotonic()
            req = {'schema': 'bookrename.progress-request/v1', 'requestID': request_id, 'requestedAt': requested_at}
            temp = exchange / 'request.part'
            temp.write_text(json.dumps(req), encoding='utf-8')
            temp.replace(exchange / 'request.json')
            last_error = ''
            while time.monotonic() - start < timeout:
                try:
                    payload = (exchange / 'progress.json').read_bytes()
                    response = reader.validate_response(payload, request_id, requested_at, time.time(), instance)
                    instance = response['instanceID']
                    samples.append({'seconds': time.monotonic() - start, 'bytes': len(payload),
                                    'position': response['book']['positionSeconds']})
                    return response
                except (OSError, ValueError) as exc:
                    last_error = str(exc)
                time.sleep(0.05)
            raise TimeoutError('No fresh response: ' + last_error)

        first = request()
        time.sleep(1.0)
        second = request()
        assert second['book']['positionSeconds'] > first['book']['positionSeconds'] + 0.4, 'Real AVAudioPlayer time did not advance'
        for _ in range(3):
            request()
        before_bad = (exchange / 'progress.json').read_bytes()
        stale = {'schema': 'bookrename.progress-request/v1', 'requestID': str(uuid.uuid4()), 'requestedAt': time.time() - 90}
        (exchange / 'request.json').write_text(json.dumps(stale))
        time.sleep(0.7)
        assert (exchange / 'progress.json').read_bytes() == before_bad, 'Stale request overwrote valid export'
        run('xcrun', 'simctl', 'terminate', sim, BUNDLE)
        try:
            request(timeout=0.8)
        except TimeoutError:
            stopped_app_rejected = True
        else:
            raise AssertionError('Old JSON was accepted after app termination')
        run('xcrun', 'simctl', 'launch', sim, BUNDLE)
        paused1 = request()
        time.sleep(0.5)
        paused2 = request()
        assert abs(paused2['book']['positionSeconds'] - paused1['book']['positionSeconds']) < 0.1
        assert paused1['instanceID'] == first['instanceID'], 'Instance identity changed on relaunch'
        # CI-only start position exercises the real AVAudioPlayer completion callback.
        run('xcrun', 'simctl', 'terminate', sim, BUNDLE)
        run('xcrun', 'simctl', 'launch', sim, BUNDLE, '--ci-autoplay', '--ci-near-end')
        time.sleep(2.0)
        completed = request()
        assert completed['book']['finished'] is True, 'Natural playback completion was not exported'
        assert completed['book']['positionSeconds'] == completed['book']['durationSeconds'], 'Finished position was reset/lost'
        result = {'schema': 'progress-lab-simulator-probe/v1', 'builds': builds,
                  'runtime': runtime['name'], 'samples': samples,
                  'median_seconds': statistics.median(x['seconds'] for x in samples),
                  'max_seconds': max(x['seconds'] for x in samples),
                  'playing_advances': True, 'paused_stable': True,
                  'stale_request_preserves_output': True, 'stopped_app_rejected': stopped_app_rejected,
                  'finished_exports_exact_end': True,
                  'phone_contact': False, 'limits': 'SIMULATOR file exchange only; not USB/device latency or full BookPlayer integration'}
        (ROOT / 'build/simulator-result.json').write_text(json.dumps(result, indent=2))
        print('SIMULATOR_RESULT=' + json.dumps(result), flush=True)
    finally:
        run('xcrun', 'simctl', 'shutdown', sim)
        run('xcrun', 'simctl', 'delete', sim)


if __name__ == '__main__':
    main()
