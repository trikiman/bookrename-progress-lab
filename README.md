# BookRename Progress Lab

An isolated iOS feasibility experiment for app-owned, nonce-correlated progress JSON.

This is **not BookPlayer**, not a fork release, not a migration tool, and does not
read or replace another app's data. Bundle ID: `org.bookrename.progresslab`.
No shared App Group, cloud, accounts, external audio or signing credentials.
The application generates its own 120-second WAV and reads real AVAudioPlayer time.

## Observed verification

Code revision `d2274bf0b0b057d956b085949848dbe68127ab83` passed
[GitHub Actions run 48968543719](https://github.com/trikiman/bookrename-progress-lab/actions/runs/48968543719):

- 3 Swift XCTest methods and 4 Python unittest methods passed.
- iPhoneOS binary compiled without provisioning; this is not an installable release.
- A separate simulator app ran on iOS 18.5 with real synthetic-audio playback.
- Playback advanced; a launch without autoplay exported stable paused state.
- Expired requests did not replace the previous answer; a terminated app timed out
  instead of making old JSON look fresh.
- Natural playback completion exported `finished=true` and the exact duration.
- The eight valid request/response samples in that sequence were 363–371 bytes,
  0.182–0.549 seconds; median 0.241 seconds.

These measurements cover **simulator filesystem exchange only**. They exclude
USB, phone unlock/startup/signing and full BookPlayer integration. One sequence
does not establish a general latency SLA. An independent reviewer has not signed
off this experimental code; compiler/tests and self-review are not that review.

## Run

```text
swift test
python3 -m unittest discover -s host -p 'test_*.py' -v
python3 ci/build_and_probe.py
```

The last command requires macOS/Xcode and creates/uses/deletes **only a new CI
simulator**. It never selects a physical device. The GitHub workflow uses the
free standard public-repository macOS runner with a bounded timeout, no caches,
no signing credentials and no artifact uploads. Compiled binaries in the runner
are ephemeral; no signed or install-ready IPA is delivered here.

## Limits and safety

The foreground app watches `Documents/ProgressExchange/request.json` and samples
current playback to atomically publish `progress.json`. See [PROTOCOL.md](PROTOCOL.md).
The host reader is a local validator, **not a USB transport implementation**.
An instance ID survives relaunch; this demo does not persist the listening position
or completion across process termination. It is not yet a practical audiobook player.
Background/suspended delivery, physical UI controls and real-device latency are
unverified. No Apple Account, signing profile or phone settings are used.