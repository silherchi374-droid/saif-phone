# SaifPhone — iOS SIP client to replace Linphone

**Date:** 2026-11-28 (Phase 1: design + compilable skeleton)
**Owner:** Saif (phone-only, no computer, no bank card, no paid Apple Developer account)
**Status:** Phase 1 — design + skeleton that compiles in CI and produces an UNSIGNED .ipa.
No push notifications, no full SIP engine yet (see §7 Honest limits, §8 Phase 2).

## 1. What this is

A native iOS app that replaces Linphone as the iPhone side of Saif's calling setup:

- **The server is the Infinix gateway** — an Android app running a built-in SIP
  registrar ("device-in-itself" mode), UDP port **5062**, G.711, extension **101**.
  The iPhone registers as 101 to the gateway's current IP (CGNAT address — it
  changes; the app stores the last-known host and lets Saif edit it).
- The app makes/receives voice calls through the gateway's SIM, and sends the
  gateway's remote commands (SMS / USSD / restart / find-phone) over SIP MESSAGE.
- UI in Arabic (RTL), simple, one job per screen.

Full gateway protocol: `~/workspace/saif-gateway/HANDOFF.md`
("Remote-command protocol (SIP MESSAGE…)", "Email-subject contract").

## 2. Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│ SwiftUI views (Arabic)                                          │
│ Keypad · Recents · Contacts · Commands · Blocklist · Settings    │
└──────────────────────────────┬──────────────────────────────────┘
                               │  @MainActor AppState (ObservableObject)
┌──────────────────────────────┴──────────────────────────────────┐
│ AppState: settings · registration state · active call · history │
│   · blocklist · command replies                                 │
└──────┬───────────────┬───────────────────────┬──────────────────┘
       │               │                       │
┌──────┴───────┐ ┌─────┴────────┐    ┌─────────┴────────┐
│ CallManager  │ │ GatewayClient│    │ ContactStore     │
│ (CallKit)    │ │ (commands)   │    │ (iOS Contacts)   │
└──────┬───────┘ └─────┬────────┘    └──────────────────┘
       │               │
┌──────┴───────────────┴──────────────────────────────────────────┐
│ SipEngine (protocol)                                            │
│   Phase 1: StubSipEngine — simulated register/call, no network  │
│   Phase 2: PjsipEngine — real pjsua2 engine (see §3)            │
└─────────────────────────────────────────────────────────────────┘
       │  SIP REGISTER / INVITE / MESSAGE (digest auth)  UDP 5062
       ▼
┌─────────────────────────────────────────────────────────────────┐
│ Infinix gateway (SIP registrar, ext 101) → GSM SIM              │
└─────────────────────────────────────────────────────────────────┘
```

Design rules:

- **One protocol, two engines.** All UI and CallKit code talks only to the
  `SipEngine` protocol. Phase 1 ships `StubSipEngine` (simulated, so every
  screen and the CallKit flow can be exercised with no gateway and no network).
  Phase 2 swaps in `PjsipEngine` without touching UI or CallKit code.
- **Gateway is the authority.** The gateway enforces: server mode only,
  registrar password set, digest auth (401 first), commands accepted only from
  the currently registered phone, brute-force ban. The app never tries to work
  around any of that; it registers properly and sends commands only while
  registered.
- **No secrets in code or logs.** The SIP password lives in the iOS Keychain
  (`KeychainHelper`). The gateway host/extension are settings, not secrets.
  Nothing sensitive is ever logged.
- **Offline-first UI.** Registration state is always visible. Every command
  shows its reply (or a timeout) — nothing silently fails.

## 3. SIP stack choice — PJSIP (pjsua2), via the prebuilt 2.18.0 XCFramework

**Chosen: PJSIP 2.18.0, PJSUA2 high-level API, delivered as the prebuilt
`PJSIP.xcframework` via Swift Package Manager.**

Why PJSIP:

- The standard, proven SIP stack for iOS softphones (used by countless
  production apps). Full SIP + SDP + RTP + STUN/TURN/ICE, UDP/TCP/TLS,
  digest auth, SIP MESSAGE, G.711 (PCMA/PCMU — exactly what the gateway
  speaks), and iOS audio-session handling.
- **Since release 2.18.0 it ships a prebuilt `PJSIP.xcframework`**
  (iOS arm64 + simulator arm64/x86_64, min iOS 15.0), installable with SPM
  from `https://github.com/pjsip/pjproject`, version 2.18.0. Verified on the
  releases page 2026-11-27. This removes the entire "build PJSIP" step from
  CI — the historical pain point.
- PJSUA2 (C++) is wrapped by a thin Objective-C++ bridge (`PjsipEngine.mm`),
  exposing a small Swift-friendly API. This is the documented pattern
  (pjsip-apps/src/pjsua2/ios-swift-pjsua2 sample).
- License: GPL v2 (dual-licensed). Fine for a free, personal, non-commercial
  app. (If it were ever sold, the commercial licence would apply.)

Alternatives considered and rejected:

| Option | Verdict | Why |
|---|---|---|
| **linphone-sdk (liblinphone)** | Rejected | The real Linphone stack — most proven for this exact gateway, but an enormous CMake build (many deps, very long CI), and it would make this app "Linphone with a different UI". No advantage over PJSIP for a UDP/G.711 registrar client. |
| **baresip** | Rejected | Lighter and modular, but a smaller community, thinner iOS docs, and no prebuilt XCFramework — CI would have to build it from source. |
| **Hand-written SIP in Swift** | Rejected | SIP transactions, SDP, RTP/RTCP, NAT traversal and digest auth are a large, bug-prone surface. Reimplementing them to save a dependency is the wrong trade. |
| **WebRTC** | Rejected | Not SIP. The gateway speaks SIP, not WebRTC. |
| **PJSIP via CocoaPods** | Fallback only | The pod is not in the CocoaPods index; the podspec URL works, but SPM is the cleaner path. |
| **PJSIP built from source (`configure-iphone`)** | Fallback only | The established way (`./configure-iphone && make dep && make`). Kept as `scripts/build-pjsip.sh` in case the XCFramework route ever breaks. |

Phase-2 wiring (see §8): add the SPM package to `project.yml`
(`packages:` + target dependency), write `PjsipEngine` (ObjC++ bridge +
Swift adapter implementing `SipEngine`), then flip one line in `AppState`
from `StubSipEngine()` to `PjsipEngine()`.

## 4. Gateway protocol (summary — authority is HANDOFF.md)

- **Transport:** SIP over UDP, gateway host configurable, port **5062**.
- **Account:** username `101`, password = the gateway's "Softphone password"
  (same value as in Linphone today), registrar = the gateway host. Digest auth.
- **Calls:** standard SIP INVITE; gateway bridges to GSM. G.711 (PCMA/PCMU).
  Incoming calls arrive as INVITE from the gateway; caller number in From.
- **Commands (one per SIP MESSAGE, keyword case-insensitive, only while
  registered and authenticated):**

| Command | Effect | Gateway reply (as SIP MESSAGE) |
|---|---|---|
| `SMS <number> <text>` | Send SMS via the default SIM | `SMS sent to <number>.` / `SMS failed: <reason>` |
| `USSD [code]` | Run USSD (default `*124#`) | `USSD <code>:\n<response>` / `USSD <code> failed: <reason>` |
| `RESTART` | Restart the SIP stack | `Gateway restarted.` (on re-register) |
| `FIND [STOP]` | Ring the Infinix at full volume (30 s max) | (ringing; `FIND STOP` silences) |
| anything else | — | `Commands: SMS <number> <text> \| USSD [code] \| RESTART \| FIND [STOP]` |

- USSD codes must match `^[*#][0-9*#]*#$` (gateway enforces; the app
  validates first and shows an error instead of sending junk).
- **Email is gateway-side, not app-side.** Missed calls / SMS / IP changes /
  low battery / low balance emails come from the gateway to Saif's Gmail with
  the fixed subjects (`[VSA Gateway] …`). The app does not send email; it only
  shows the same events in its own history when it sees them over SIP.

## 5. CallKit integration plan

- `CXProvider` with `CXProviderConfiguration`: localized name "SaifPhone",
  `supportsVideo = false`, `maximumCallGroups = 1`, `maximumCallsPerCallGroup = 1`,
  `supportedHandleTypes = [.phoneNumber]`, ringtone = default.
- **Outgoing:** `CXCallController.request(CXStartCallAction)` → engine dials →
  provider reports `.startedConnecting` / `.connected` on state changes.
- **Incoming (app running):** engine delegate `onIncomingCall` → provider
  `reportNewIncomingCall(with:uuid, update:)` → user answers in the native
  incoming-call UI → `CXAnswerCallAction` → engine answers → audio session
  activates → `provider(_:didActivate:)`.
- **Controls:** `CXSetMutedCallAction` → engine mute; `CXSetHeldCallAction` →
  engine hold; `CXPlayDTMFCallAction` → engine DTMF; `CXEndCallAction` →
  engine hangup. All mirrored in the in-app call screen.
- **Audio session:** phase 2 (PJSIP owns the audio session; `AVAudioSession`
  category `.playAndRecord`, mode `.voiceChat`). Phase 1 stub does not touch
  audio.
- **Background modes:** `UIBackgroundModes = ["audio"]` only — keeps the app
  alive during an active call. `voip` is intentionally NOT declared: since
  iOS 13 it requires PushKit, and without push it gets the app killed. See §7.

## 6. v1 feature list

| # | Feature | Phase |
|---|---|---|
| 1 | Voice calls via the gateway (outgoing + incoming while app is open/freshly backgrounded), G.711 | 1 UI + CallKit; 2 real audio |
| 2 | Registration to the gateway (101, digest auth, status shown) | 1 stub; 2 real |
| 3 | Gateway commands: SMS, USSD, RESTART, FIND — with replies shown | 1 UI + protocol; 2 real transport |
| 4 | Arabic UI (RTL), simple one-job-per-screen | 1 |
| 5 | Call history (local, 100 entries, missed highlighted) | 1 |
| 6 | Contacts (read iOS contacts, caller-name lookup, tap-to-call) | 1 |
| 7 | Blocklist view (client-side; gateway-side blocking stays on the Infinix) | 1 |
| 8 | In-call controls: mute / hold / DTMF / speaker / end | 1 UI; 2 real |
| 9 | Settings: gateway host, port, extension, password (Keychain) | 1 |
| 10 | Simulated incoming call (debug, Settings) — tests the CallKit flow with no gateway | 1 |

Not in v1: push notifications (impossible without a paid account, §7),
video calls, voicemail, multi-account, any server of our own.

## 7. Honest limits (do not pretend otherwise)

1. **NO push notifications.** APNs/PushKit require a paid Apple Developer
   account ($99/year). Saif has none, no card, does not want to pay.
   **Incoming calls ring only while the app is open or freshly backgrounded
   — exactly the same limitation Linphone has today.** Nothing in this app
   changes that. If a paid account ever exists, the design for push is: the
   Infinix gateway acts as the push server (it sees the INVITE first, sends
   an APNs VoIP push, the app wakes via PushKit and registers). That is a
   Phase-3 design, not a Phase-1 promise.
2. **Background SIP dies.** Without PushKit, iOS suspends the app and the SIP
   registration lapses. Mitigations are the same as for Linphone: keep the app
   foregrounded when expecting a call, reopen often to re-register, Background
   App Refresh on, Low Power Mode off, never swipe-kill.
3. **Unsigned .ipa, re-sign weekly.** The CI build is unsigned
   (`CODE_SIGNING_ALLOWED=NO`). Saif installs it with eSign using his free
   Apple ID; free signing lasts **7 days**, max **3 apps**, then the app stops
   opening until re-signed in eSign. This is Apple's free-account rule, not a
   bug in the app.
4. **No Mac anywhere in this pipeline.** The project is generated with
   XcodeGen and built on GitHub Actions macOS runners. Nobody on this side has
   ever run Xcode on this code. The first CI run (after the parent creates the
   repo and pushes) is the first real compile — expect a fix-up round.
5. **The gateway IP changes.** The gateway sits behind CGNAT; its address
   (e.g. 100.97.107.24, later 100.110.189.161) can change. The app stores the
   last-known host; Saif updates it in Settings when calls stop registering.
   A stable address needs Tailscale/ZeroTier (separate setup, not part of
   this app).
6. **PJSIP is GPL.** The app is free and personal, so GPL is fine. It must
   not be sold or distributed as a closed product without the commercial
   licence.
7. **The app is a client, not a gateway.** It cannot replace the Infinix
   gateway. iOS forbids apps from touching cellular call audio; the tower
   stays Android.

## 8. Phase 2 plan (after the skeleton compiles in CI)

1. **Wire PJSIP:** add the SPM package (`https://github.com/pjsip/pjproject`,
   2.18.0, product `PJSIP`) in `project.yml`; implement `Phase2/PjsipEngine`
   (ObjC++ bridge over PJSUA2 + Swift adapter); flip `AppState` to use it.
   Keep `StubSipEngine` behind a Settings toggle for UI testing.
2. **Real registration + calls:** PJSUA2 `Endpoint` + `Account` (UDP transport,
   digest auth, `reg` refresh), `Call` (INVITE, G.711 only, no video),
   audio session via PJSIP, CallKit state mapping (already written in phase 1).
3. **Real commands:** SIP MESSAGE via PJSUA2 `Buddy`/instant-message API to
   the gateway AoR; reply handling via `onInstantMessage`; 30 s timeout.
4. **Polish:** DTMF (RFC 2833), hold (re-INVITE sendonly), speaker route,
   in-call audio interruptions, registration retry with backoff, "gateway IP
   changed?" hint when registration fails repeatedly.
5. **Live test with Saif:** install via eSign → register → outgoing call →
   incoming call → SMS/USSD commands → compare against Linphone behaviour.
   Only then consider the app a Linphone replacement.
6. **Phase 3 (only with a paid Apple account):** PushKit + APNs, gateway as
   push server. Not started before that.

## 9. Build → IPA → eSign flow (for Saif, after CI is green)

1. CI builds the app on a cloud Mac and uploads `SaifPhone-unsigned.ipa`
   (Actions artifact, 30-day retention).
2. Saif downloads the .ipa to the iPhone (Files app).
3. In eSign: import the .ipa → sign with his free Apple ID → install.
4. On first launch: Settings → gateway host (current Infinix IP) → port 5062
   → extension 101 → password (the Linphone softphone password) → Register.
5. Every 7 days: open eSign → re-sign the app (same steps, ~1 minute).
6. If the app stops opening: it is the 7-day expiry — re-sign, do not delete
   (deleting loses settings; re-signing keeps them).

## 10. File map

```
iphone-sip-app/
  DESIGN.md                 this file
  README.md                 how to create the repo, run CI, install via eSign
  .github/workflows/ios.yml CI: XcodeGen + unsigned build + tests + .ipa
  scripts/build-pjsip.sh    fallback: build PJSIP from source (option B)
  SaifPhone/
    project.yml             XcodeGen project (app + unit tests)
    SaifPhone/              app sources (SwiftUI + CallKit + SipEngine)
      SaifPhoneApp.swift    entry point
      AppState.swift        state + engine wiring
      Models/               GatewaySettings, CallRecord, BlockedNumber
      Sip/                  SipEngine protocol, StubSipEngine, SipCommand,
                            GatewayClient
      CallKit/              CallManager (CXProvider/CXCallController)
      Contacts/             ContactStore (iOS Contacts, name lookup)
      Storage/              KeychainHelper, CallHistoryStore
      Views/                ContentView, Keypad, Call, Recents, Contacts,
                            Commands, Blocklist, Settings
      Info.plist
    SaifPhoneTests/         SipCommandTests, GatewaySettingsTests
    Phase2/
      PjsipEngine.swift     documented skeleton (NOT compiled in phase 1)
      README.md             wiring notes
```
