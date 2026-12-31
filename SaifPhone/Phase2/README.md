# Phase 2 — wiring the real PJSIP engine

Phase 1 ships `StubSipEngine` so the UI + CallKit compile and run with no
gateway. Phase 2 replaces it with the real engine. The work is wiring, not
new design: `PjsipEngine` already implements the same `SipEngine` protocol.

## 1. Add PJSIP via SPM (no pjsip build needed)

PJSIP 2.18.0 ships a prebuilt `PJSIP.xcframework` (iOS arm64 + simulator,
min iOS 15.0). In `project.yml`, under the `SaifPhone` target:

```yaml
packages:
  PJSIP:
    url: https://github.com/pjsip/pjproject
    version: 2.18.0
# …and in the target:
dependencies:
  - package: PJSIP
```

XcodeGen supports `packages:` at project level and `package:` target
dependencies. The `build-pjsip-xcframework` CI job already proves the
framework builds from the same source tree; if SPM ever fails, fall back to
`scripts/build-pjsip.sh` (classic `configure-iphone` build) and link the
static libraries manually.

## 2. Write the ObjC++ bridge (`PjsipBridge.h` / `PjsipBridge.mm`)

A thin wrapper over PJSUA2 (see `pjsip-apps/src/pjsua2/ios-swift-pjsua2`
in the pjproject repo — the reference sample):

- `Endpoint::libCreate / libInit / libStart`, UDP transport on the default
  port (ephemeral; the gateway does not care about the client port).
- `Account` subclass: `onRegState` → registration state; `onIncomingCall`
  → create `Call` object, hand it to Swift with a UUID.
- `Call` subclass: `onCallState` (EARLY/CONFIRMED/DISCONNECTED),
  `onCallMediaState` (connect audio), `onInstantMessage` (command replies),
  `onDtmfDigit` (incoming DTMF, if ever needed).
- Audio: let PJSIP own `AVAudioSession` (category playAndRecord, mode
  voiceChat); coordinate speaker override with it.
- All callbacks must hop to the main thread before touching Swift state
  (`dispatch_async(dispatch_get_main_queue(), …)`).

## 3. Fill in `PjsipEngine.swift`

Replace each `fatalError("Phase 2")` body with the bridge call described in
its comment. Keep the method signatures — they are the `SipEngine`
protocol, and nothing else in the app changes.

One open question to settle against the live gateway in Phase 2 testing:
the exact target URI for SIP MESSAGE commands (the registrar itself, i.e.
the gateway AoR). Linphone today sends commands as MESSAGE to the
registered peer; test both the gateway AoR and the 101 AoR and keep the
one the gateway answers.

## 4. Flip the engine in `AppState.init`

```swift
let engine = PjsipEngine()   // was StubSipEngine()
```

Keep `StubSipEngine` in the tree behind a Settings toggle for UI testing
without a gateway (one extra line in Phase 2, not now).

## 5. Live test with Saif (same checklist as Linphone today)

Register → outgoing call → incoming call → hangup both ways → mute / hold /
DTMF → SMS + USSD commands → restart + find-phone. Only when all of those
pass on the real gateway is this app a Linphone replacement.
