// PHASE 2 — NOT COMPILED in Phase 1.
// This file lives in SaifPhone/Phase2/, which is NOT in the XcodeGen
// target's sources. It documents exactly how the real engine plugs in,
// so Phase 2 is wiring work, not new design.
//
// Wiring steps (see Phase2/README.md):
//   1. Add the PJSIP 2.18.0 XCFramework via SPM in project.yml.
//   2. Add PjsipBridge.h/.mm (Objective-C++ over PJSUA2) to the target.
//   3. Replace the bodies below with calls into the bridge.
//   4. In AppState.init, replace StubSipEngine() with PjsipEngine().

import Foundation

/// Real SIP engine backed by PJSIP (PJSUA2). Same `SipEngine` protocol as
/// the stub, so no UI or CallKit file changes when it lands.
final class PjsipEngine: SipEngine {
    weak var delegate: SipEngineDelegate?
    private(set) var registrationState: RegistrationState = .unregistered
    private(set) var callState: CallState = .idle

    // The Objective-C++ bridge (Phase 2, file PjsipBridge.mm). It owns the
    // pjsua2 Endpoint/Account/Call objects and calls back into this class
    // on the main thread. Declared here as an unimplemented stub so this
    // file reads as the real implementation plan.
    private let bridge: PjsipBridge

    init() {
        // Phase 2: bridge = PjsipBridge(delegate: self)
        fatalError("Phase 2: PjsipEngine is not wired yet — see Phase2/README.md")
    }

    func register(account: SIPAccount) {
        // Bridge: endpoint.create() once; transport UDP; account config:
        //   idUri = "Saif <sip:101@<host>:5062>", registrarUri same,
        //   cred: realm "*", username 101, password, digest scheme.
        //   account.create() → onRegState callback → delegate.
        fatalError("Phase 2")
    }

    func unregister() {
        // Bridge: account.shutdown() / endpoint.libDestroy() on last use.
        fatalError("Phase 2")
    }

    func makeCall(to number: String, uuid: UUID) {
        // Bridge: account.makeCall("sip:<number>@<host>:5062", callOpParam
        // with audio only). onCallState: EARLY → .ringing, CONFIRMED →
        // .connected, DISCONNECTED → .ended.
        fatalError("Phase 2")
    }

    func answerCall(uuid: UUID) {
        // Bridge: call.answer(200 OK, audio).
        fatalError("Phase 2")
    }

    func endCall(uuid: UUID) {
        // Bridge: call.hangup().
        fatalError("Phase 2")
    }

    func setMuted(_ muted: Bool, for uuid: UUID) {
        // Bridge: call media — mute microphone via conference bridge
        // (audDevManager / call.getAudioMedia().adjustTxLevel(0) or
        //  mute via pjsua2 Call audio media).
        fatalError("Phase 2")
    }

    func setHeld(_ held: Bool, for uuid: UUID) {
        // Bridge: call.setHold() → re-INVITE with sendonly.
        fatalError("Phase 2")
    }

    func sendDTMF(_ digits: String, for uuid: UUID) {
        // Bridge: call.dialDtmf(digits) — RFC 2833.
        fatalError("Phase 2")
    }

    func setSpeakerOn(_ on: Bool) {
        // Bridge: AVAudioSession overrideOutputAudioPort(.speaker) /
        // .none. PJSIP owns the audio session; coordinate with it.
        fatalError("Phase 2")
    }

    func sendCommand(_ text: String) {
        // Bridge: account's Buddy / instant messaging:
        //   sendInstantMessage to the gateway AoR (sip:100@host? — the
        //   gateway itself; exact target URI confirmed in Phase 2 testing
        //   against the live gateway: the MESSAGE goes to the registrar,
        //   which routes it to the command handler).
        // Reply arrives in onInstantMessage → delegate.
        fatalError("Phase 2")
    }
}

/// Placeholder so this file is syntactically complete Swift.
/// The real PjsipBridge is Objective-C++ (PjsipBridge.h/.mm) added in Phase 2.
private final class PjsipBridge {}
