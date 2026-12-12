# Progress exchange contract (prototype v1)

This is an isolated **test-app** protocol, not a stock BookPlayer endpoint.

## Storage and authority

The test application owns `Documents/ProgressExchange`. The main app's container
and any App Group are inaccessible and never referenced. Only two well-known
files participate: `request.json` written by the host and `progress.json` written
atomically by the app. No path in a request selects an arbitrary input or output.
Only one requester at a time is supported; concurrent requesters may time out.
There is no deletion, repack, backup, cloud request, account or audio import.

## Request

- `schema`: `bookrename.progress-request/v1`
- `requestID`: newly generated UUID nonce, exact echo required
- `requestedAt`: UTC Unix seconds from host at this invocation
- Limit: 4096 bytes; malformed or expired request does not replace response.
- Expiry: 10 seconds; clock skew allowance: 2 seconds into the future.

A new nonce is required on each invocation. A timestamp alone is not freshness.
The foreground app samples AVAudioPlayer.currentTime when answering the request;
it does not copy an old database row or merely update an old file's timestamp.

## Response

- `schema`: `bookrename.progress/v1`
- `appBundleID`: `org.bookrename.progresslab`
- `instanceID`: UUID persisted in the test app's own preferences
- `requestID`: exactly the request nonce
- `capturedAt`: UTC Unix seconds sampled for this answer
- `book`: `bookID` UUID, `relativePath`, `positionSeconds`, `durationSeconds`,
  Boolean `finished`

The only current test book is a locally generated 120-second sine wave. This
schema is deliberately not yet a complete multi-volume BookPlayer manifest.
The host validates app/instance/request identity, bounded timestamps and numeric
position, canonical relative path, finite numbers, proper Boolean and UUIDs.
Duplicate keys, oversized responses and malformed JSON are rejected.

## Non-guarantees

- Nonce correlation is freshness checking, not cryptographic authentication;
  access to the paired device/container is the trust boundary in any later USB
  implementation. This probe does not implement a network service.
- While suspended/stopped, the app cannot serve requests. The host must time out;
  old progress.json must never be treated as a new success. The prototype requires
  its foreground screen to be open; background operation is not implemented.
- A response is a snapshot at capture, not live telemetry forever.
- The demo retains app/book identities across relaunch, but not the playback
  position or completion flag. A new process without autoplay starts paused at
  zero. No resume/persistence guarantee follows from the paused-state probe.
- Simulator file exchange excludes USB, trust prompts, hardware power states,
  installation/signing, screen unlock and starting the application.
- Tests of this app do not prove compatibility with a full BookPlayer fork or
  preservation/migration of the working library.
- The Python reader is a payload validator; physical USB request/response
  transport is not implemented in this repository.

## Signing and installation boundary

CI compiles an iPhoneOS binary without provisioning, and ad-hoc signs only the
simulator variant using `codesign --sign -`. It cannot install the iPhoneOS
variant on a phone. No Apple identity, certificate or profile is used. The only
`simctl install` target is the UUID of a **new CI simulator** created by the same
script; no connected physical device or local user simulator is selected.
