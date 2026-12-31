import Foundation
import AVFoundation

/// Real SIP engine backed by PJSIP 2.18 (PJSUA2 via PjsipBridge).
/// Registers as extension 101 to the Infinix gateway, UDP 5062.
final class PjsipEngine: NSObject, SipEngine {
    weak var delegate: SipEngineDelegate?
    private(set) var registrationState: RegistrationState = .unregistered
    private(set) var callState: CallState = .idle

    private let bridge = PjsipBridge()
    private var activeUUID: UUID?
    private var incomingUUID: UUID?

    override init() {
        super.init()
        bridge.delegate = self
    }

    func register(account: SIPAccount) {
        registrationState = .registering
        delegate?.sipEngine(self, didChangeRegistration: .registering)
        bridge.register(withUsername: account.username,
                        password: account.password,
                        host: account.host,
                        port: account.port,
                        displayName: account.displayName)
    }

    func unregister() {
        bridge.unregister()
        registrationState = .unregistered
        delegate?.sipEngine(self, didChangeRegistration: .unregistered)
    }

    func makeCall(to number: String, uuid: UUID) {
        activeUUID = uuid
        callState = .dialing
        delegate?.sipEngine(self, callStateChanged: .dialing, for: uuid)
        bridge.makeCall(toNumber: number)
    }

    func answerCall(uuid: UUID) {
        activeUUID = uuid
        bridge.answerCall()
    }

    func endCall(uuid: UUID) {
        bridge.hangupCall()
        callState = .ended
        delegate?.sipEngine(self, callStateChanged: .ended, for: uuid)
        activeUUID = nil
        incomingUUID = nil
    }

    func setMuted(_ muted: Bool, for uuid: UUID) { bridge.setMuted(muted) }
    func setHeld(_ held: Bool, for uuid: UUID) { bridge.setHeld(held) }
    func sendDTMF(_ digits: String, for uuid: UUID) { bridge.sendDTMF(digits) }

    func setSpeakerOn(_ on: Bool) {
        let session = AVAudioSession.sharedInstance()
        try? session.overrideOutputAudioPort(on ? .speaker : .none)
    }

    func sendCommand(_ text: String) { bridge.sendMessage(text) }
}

extension PjsipEngine: PjsipBridgeDelegate {
    func bridgeRegistrationChanged(_ statusCode: Int, active: Bool) {
        if active && (200...299).contains(statusCode) {
            registrationState = .registered
            delegate?.sipEngine(self, didChangeRegistration: .registered)
        } else if statusCode >= 300 {
            let message = "فشل التسجيل في البوابة (\(statusCode)). تأكد من العنوان وكلمة السر."
            registrationState = .failed(message)
            delegate?.sipEngine(self, didChangeRegistration: .failed(message))
        }
    }

    func bridgeIncomingCall(from number: String) {
        let uuid = UUID()
        incomingUUID = uuid
        activeUUID = uuid
        callState = .ringing
        delegate?.sipEngine(self, didReceiveIncomingCall:
            IncomingCall(uuid: uuid, number: number, displayName: nil))
    }

    func bridgeCallStateChanged(_ state: Int) {
        // pjsip_inv_state: NULL=0 CALLING=1 INCOMING=2 EARLY=3 CONNECTING=4
        // CONFIRMED=5 DISCONNECTED=6
        let mapped: CallState
        switch state {
        case 1: mapped = .dialing
        case 2, 3: mapped = .ringing
        case 4, 5: mapped = .connected
        case 6: mapped = .ended
        default: return
        }
        callState = mapped
        delegate?.sipEngine(self, callStateChanged: mapped, for: activeUUID)
        if mapped == .ended { activeUUID = nil; incomingUUID = nil }
    }

    func bridgeReceivedMessage(_ text: String) {
        delegate?.sipEngine(self, didReceiveCommandReply: text)
    }

    func bridgeError(_ message: String) {
        delegate?.sipEngine(self, didFailWithError: message)
    }
}
