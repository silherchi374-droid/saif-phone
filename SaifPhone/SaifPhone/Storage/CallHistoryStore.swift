import Foundation

/// Call history persistence (UserDefaults, JSON, newest first, max 100).
final class CallHistoryStore {
    private let key = "saifphone.callHistory"
    private let maxEntries = 100

    func load() -> [CallRecord] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([CallRecord].self, from: data)
        else { return [] }
        return decoded
    }

    func save(_ records: [CallRecord]) {
        let trimmed = Array(records.prefix(maxEntries))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
