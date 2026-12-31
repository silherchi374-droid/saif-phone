import Foundation

/// Thin wrapper around the engine for gateway remote commands.
/// Builds the exact command strings from SipCommand, sends them as
/// SIP MESSAGE via the engine, and reports whether the input was valid.
/// Replies arrive asynchronously through SipEngineDelegate and are logged
/// by AppState — this class never blocks waiting for one.
final class GatewayClient {
    private let engine: SipEngine

    init(engine: SipEngine) {
        self.engine = engine
    }

    /// Returns false when the number or the text is empty (nothing sent).
    @discardableResult
    func sendSms(number: String, text: String) -> Bool {
        guard let command = SipCommand.sms(number: number, text: text) else { return false }
        engine.sendCommand(command)
        return true
    }

    /// Returns false when the code fails the gateway format rule.
    /// Empty code means the default (*124#).
    @discardableResult
    func runUssd(code: String?) -> Bool {
        guard let command = SipCommand.ussd(code: code) else { return false }
        engine.sendCommand(command)
        return true
    }

    func restartGateway() {
        engine.sendCommand(SipCommand.restart)
    }

    func findPhone(stop: Bool) {
        engine.sendCommand(SipCommand.find(stop: stop))
    }
}
