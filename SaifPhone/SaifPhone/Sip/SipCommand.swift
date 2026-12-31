import Foundation

/// Builds and parses the gateway's SIP MESSAGE remote-command protocol.
/// Authority: ~/workspace/saif-gateway/HANDOFF.md ("Remote-command protocol").
/// One command per message, keyword case-insensitive. The gateway answers
/// every command back as a SIP MESSAGE; unknown input gets the usage hint.
/// Pure logic — no I/O — so it is unit-tested (see SaifPhoneTests).
enum SipCommand {
    static let defaultUssdCode = "*124#"
    static let usageHint = "Commands: SMS <number> <text> | USSD [code] | RESTART | FIND [STOP]"

    /// "SMS <number> <text>". nil when the number or the text is empty.
    static func sms(number: String, text: String) -> String? {
        let n = number.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !t.isEmpty else { return nil }
        return "SMS \(n) \(t)"
    }

    /// "USSD [code]". Empty code means the default (*124#).
    /// nil when the code fails the gateway's format rule.
    static func ussd(code: String?) -> String? {
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let c = raw.isEmpty ? defaultUssdCode : raw
        guard isValidUssdCode(c) else { return nil }
        return "USSD \(c)"
    }

    /// Gateway rule: ^[*#][0-9*#]*#$
    static func isValidUssdCode(_ code: String) -> Bool {
        guard let first = code.first, first == "*" || first == "#" else { return false }
        guard code.hasSuffix("#") else { return false }
        let allowed = CharacterSet(charactersIn: "*#0123456789")
        return code.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    static let restart = "RESTART"

    static func find(stop: Bool) -> String { stop ? "FIND STOP" : "FIND" }

    // MARK: - Replies

    enum Reply: Equatable {
        case smsSent(number: String)
        case smsFailed(reason: String)
        case ussdResult(code: String, body: String)
        case ussdFailed(code: String, reason: String)
        case restarted
        case usageHint
        case other(String)
    }

    static func parseReply(_ text: String) -> Reply {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t == "Gateway restarted." { return .restarted }
        if t == usageHint { return .usageHint }
        if t.hasPrefix("SMS sent to ") {
            var number = String(t.dropFirst("SMS sent to ".count))
            if number.hasSuffix(".") { number.removeLast() }
            return .smsSent(number: number)
        }
        if t.hasPrefix("SMS failed: ") {
            return .smsFailed(reason: String(t.dropFirst("SMS failed: ".count)))
        }
        if t.hasPrefix("USSD ") {
            let rest = String(t.dropFirst("USSD ".count))
            if let range = rest.range(of: " failed: ") {
                return .ussdFailed(
                    code: String(rest[..<range.lowerBound]),
                    reason: String(rest[range.upperBound...])
                )
            }
            if let colon = rest.firstIndex(of: ":") {
                let code = String(rest[..<colon])
                let body = String(rest[rest.index(after: colon)...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return .ussdResult(code: code, body: body)
            }
        }
        return .other(t)
    }

    // MARK: - Numbers

    /// Keep only digits and a leading "+".
    static func normalizeNumber(_ raw: String) -> String {
        raw.filter { $0.isNumber || $0 == "+" }
    }

    /// Gateway blocklist rule: suffix match on >= 7 digits.
    static func numbersMatch(_ a: String, _ b: String) -> Bool {
        let x = normalizeNumber(a)
        let y = normalizeNumber(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x.count >= 7, y.count >= 7 {
            return x.suffix(7) == y.suffix(7)
        }
        return x == y
    }
}
