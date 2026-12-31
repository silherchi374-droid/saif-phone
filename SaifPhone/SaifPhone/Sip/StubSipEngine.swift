import Foundation

/// Simulated SIP engine for Phase 1: no network, no gateway needed.
/// Drives the whole UI + CallKit flow with realistic delays so every screen
/// can be exercised in the simulator and in CI. Every simulated reply is
/// marked [تجريبي] so it can never be mistaken for a real gateway reply.
///
/// Phase 2 deletes this class (or keeps it behind a Settings toggle for
/// UI testing) and AppState uses PjsipEngine instead.
final class StubSipEngine: SipEngine {
    weak var delegate: SipEngineDelegate?
    private(set) var registrationState: RegistrationState = .unregistered
    private(set) var callState: CallState = .idle

    private var currentCallUUID: UUID?
    private var registeredAccount: SIPAccount?

    func register(account: SIPAccount) {
        registeredAccount = account
        setRegistration(.registering)
        // Simulate a digest-auth round trip.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            self.setRegistration(.registered)
        }
    }

    func unregister() {
        registeredAccount = nil
        setRegistration(.unregistered)
    }

    func makeCall(to number: String, uuid: UUID) {
        currentCallUUID = uuid
        setCallState(.dialing, uuid: uuid)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self, self.currentCallUUID == uuid else { return }
            self.setCallState(.ringing, uuid: uuid)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self = self, self.currentCallUUID == uuid else { return }
            self.setCallState(.connected, uuid: uuid)
        }
    }

    func answerCall(uuid: UUID) {
        guard currentCallUUID == uuid else { return }
        setCallState(.connected, uuid: uuid)
    }

    func endCall(uuid: UUID) {
        guard currentCallUUID == uuid else { return }
        currentCallUUID = nil
        setCallState(.ended, uuid: uuid)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.setCallState(.idle, uuid: nil)
        }
    }

    func setMuted(_ muted: Bool, for uuid: UUID) {
        // No audio in the stub; state is mirrored by AppState.
    }

    func setHeld(_ held: Bool, for uuid: UUID) {
        guard currentCallUUID == uuid else { return }
        setCallState(held ? .held : .connected, uuid: uuid)
    }

    func sendDTMF(_ digits: String, for uuid: UUID) {
        // No audio in the stub.
    }

    func setSpeakerOn(_ on: Bool) {
        // No audio in the stub.
    }

    func sendCommand(_ text: String) {
        // Simulated replies, clearly marked as stub data.
        let reply: String
        let upper = text.uppercased()
        if upper.hasPrefix("SMS ") {
            let number = text.split(separator: " ").dropFirst().first.map(String.init) ?? "?"
            reply = "[تجريبي] SMS sent to \(number)."
        } else if upper.hasPrefix("USSD") {
            let code = text.split(separator: " ").dropFirst().first.map(String.init)
                ?? SipCommand.defaultUssdCode
            reply = "[تجريبي] USSD \(code):\n(لا يوجد اتصال بالبوابة — هذا رد تجريبي)"
        } else if upper == "RESTART" {
            reply = "[تجريبي] Gateway restarted."
        } else if upper.hasPrefix("FIND") {
            reply = "[تجريبي] FIND received — no gateway connected."
        } else {
            reply = SipCommand.usageHint
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self else { return }
            self.delegate?.sipEngine(self, didReceiveCommandReply: reply)
        }
    }

    /// Debug helper (Settings → "محاكاة مكالمة واردة"). Not part of the
    /// SipEngine protocol; AppState calls it only when the engine is a stub.
    func simulateIncomingCall(number: String) {
        let call = IncomingCall(uuid: UUID(), number: number, displayName: "متصل تجريبي")
        currentCallUUID = call.uuid
        setCallState(.ringing, uuid: call.uuid)
        delegate?.sipEngine(self, didReceiveIncomingCall: call)
    }

    // MARK: - Private

    private func setRegistration(_ state: RegistrationState) {
        registrationState = state
        delegate?.sipEngine(self, didChangeRegistration: state)
    }

    private func setCallState(_ state: CallState, uuid: UUID?) {
        callState = state
        delegate?.sipEngine(self, callStateChanged: state, for: uuid)
    }
}
