import Foundation

/// User settings for the gateway connection. Stored as JSON in UserDefaults.
/// The SIP password is NOT here — it lives in the Keychain (KeychainHelper).
struct GatewaySettings: Codable, Equatable {
    /// Gateway IP. CGNAT address — it changes; Saif updates it in Settings
    /// when registration stops working. Last known values: 100.97.107.24,
    /// 100.110.189.161. A Tailscale/ZeroTier IP works too once set up.
    var host: String = ""
    var port: Int = 5062
    var username: String = "101"
    var displayName: String = "Saif"

    /// Client-side blocklist for hidden/private numbers. The gateway also
    /// blocks them (its own feature, default ON) — this is a second layer.
    var blockHiddenNumbers: Bool = true
    /// Show the caller's name from iOS Contacts when available.
    var callerNameLookup: Bool = true

    static let defaults = GatewaySettings()

    /// Arabic error message, or nil when the settings are usable.
    func validate() -> String? {
        if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "أدخل عنوان البوابة (IP) في الإعدادات."
        }
        if port < 1 || port > 65535 {
            return "المنفذ يجب أن يكون بين 1 و 65535."
        }
        if username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "أدخل رقم الامتداد (101)."
        }
        return nil
    }

    func makeAccount(password: String) -> SIPAccount {
        SIPAccount(
            username: username,
            password: password,
            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
            port: port,
            displayName: displayName
        )
    }

    // MARK: - Persistence

    private static let key = "saifphone.gatewaySettings"

    static func load() -> GatewaySettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(GatewaySettings.self, from: data)
        else { return .defaults }
        return decoded
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}
