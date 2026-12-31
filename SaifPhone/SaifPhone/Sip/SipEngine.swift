import Foundation

/// SIP account the app registers with on the Infinix gateway.
/// The gateway is the registrar; the phone registers as extension 101.
struct SIPAccount: Equatable {
    var username: String      // "101"
    var password: String      // gateway "Softphone password" (same as in Linphone)
    var host: String          // gateway IP, e.g. 100.97.107.24 (CGNAT — it changes)
    var port: Int             // 5062
    var displayName: String   // shown in the From header, e.g. "Saif"

    var sipURI: String { "sip:\(username)@\(host):\(port)" }
}

enum RegistrationState: Equatable {
    case unregistered
    case registering
    case registered
    case failed(String)
}

enum CallState: Equatable {
    case idle
    case dialing
    case ringing
    case connected
    case held
    case ended
}

struct IncomingCall {
    let uuid: UUID
    let number: String
    let displayName: String?
}

/// Engine callbacks. The engine MUST deliver every callback on the main
/// thread (AppState is @MainActor).
protocol SipEngineDelegate: AnyObject {
    func sipEngine(_ engine: SipEngine, didChangeRegistration state: RegistrationState)
    func sipEngine(_ engine: SipEngine, didReceiveIncomingCall call: IncomingCall)
    func sipEngine(_ engine: SipEngine, callStateChanged state: CallState, for uuid: UUID?)
    func sipEngine(_ engine: SipEngine, didReceiveCommandReply text: String)
    func sipEngine(_ engine: SipEngine, didFailWithError message: String)
}

/// The only interface the UI and CallKit ever touch.
/// Phase 1: StubSipEngine (simulated, no network).
/// Phase 2: PjsipEngine (real pjsua2 engine) — same protocol, no UI changes.
protocol SipEngine: AnyObject {
    var delegate: SipEngineDelegate? { get set }
    var registrationState: RegistrationState { get }
    var callState: CallState { get }

    func register(account: SIPAccount)
    func unregister()
    func makeCall(to number: String, uuid: UUID)
    func answerCall(uuid: UUID)
    func endCall(uuid: UUID)
    func setMuted(_ muted: Bool, for uuid: UUID)
    func setHeld(_ held: Bool, for uuid: UUID)
    func sendDTMF(_ digits: String, for uuid: UUID)
    func setSpeakerOn(_ on: Bool)

    /// Send a SIP MESSAGE to the gateway (remote commands: SMS / USSD /
    /// RESTART / FIND). Replies arrive via delegate.didReceiveCommandReply.
    /// Only valid while registered — the gateway rejects anything else.
    func sendCommand(_ text: String)
}
