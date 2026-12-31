# SaifPhone — iOS SIP client (replaces Linphone)

Native iOS app for Saif's calling setup. The Infinix Android gateway is the
SIP registrar (port 5062, extension 101); this app is the iPhone client.

**Status (2026-12-31): real PJSIP engine integrated.** CI builds an
**unsigned .ipa**; auto gateway discovery, weak-internet audio settings,
Arabic UI. Incoming calls ring only while the app is open or freshly
backgrounded (no PushKit without a paid Apple account).
See [DESIGN.md](DESIGN.md) for the architecture, the stack choice, and the
honest limits (no push notifications without a paid Apple account; incoming
calls ring only while the app is open, same as Linphone today).

## Layout

```
SaifPhone/            XcodeGen project (project.yml) + Swift sources + tests
SaifPhone/Phase2/     PjsipEngine skeleton + wiring notes (not compiled yet)
.github/workflows/    ios.yml — cloud-Mac CI: build + tests + unsigned .ipa
scripts/              build-pjsip.sh — fallback PJSIP source build
DESIGN.md             architecture, stack choice, limits, phase-2 plan
```

## 1. Create the repo (parent only — no repo exists yet)

1. Create an empty public repo, e.g. `silherchi374-droid/saifphone`.
2. Push this whole directory as the repo root (`main` branch).
3. The first CI run is the first real compile — no Mac was available while
   writing this. Expect a fix-up round after run #1.

No secrets are needed in the repo: no Apple ID, no certificate, no token.
CI builds unsigned.

## 2. CI

Workflow `.github/workflows/ios.yml` (runs on `push` to `main`):

- `build-app`: installs XcodeGen, generates the project, builds for a
  generic iOS device with signing off, runs unit tests on an iPhone 16
  simulator, packages `SaifPhone-unsigned.ipa`, uploads it as an artifact
  (30 days).
- `build-pjsip-xcframework`: informational (non-blocking) — builds the
  PJSIP 2.18.0 XCFramework for Phase 2 and uploads it.

## 3. Install on Saif's iPhone (eSign, free Apple ID)

1. Download `SaifPhone-unsigned.ipa` from the CI run (Actions → Artifacts).
2. In eSign: import the .ipa → sign with his free Apple ID → install.
3. First launch → Settings: gateway host (current Infinix IP — it changes,
   CGNAT), port `5062`, extension `101`, password (the Linphone softphone
   password, saved to the Keychain) → Register.
4. **Re-sign every 7 days** in eSign (free-account rule). If the app stops
   opening, it is the 7-day expiry — re-sign, do not delete (deleting loses
   settings).

## 4. Troubleshooting

- **Registration fails:** check the gateway IP first (it changes) — then the
  password (must match the Infinix "Softphone password") and port 5062.
  The gateway must be running with "device-in-itself" mode on.
- **Incoming call does not ring:** the app must be open or freshly
  backgrounded — without a paid Apple account there is no push. Same limit
  as Linphone. Reopen the app to re-register.
- **App won't open:** 7-day free signing expired — re-sign in eSign.
- **USSD fails:** some codes need the default-dialer role on the gateway
  side; the reply explains the failure instead of crashing.
