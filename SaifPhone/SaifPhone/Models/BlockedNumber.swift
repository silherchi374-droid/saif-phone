import Foundation

/// Client-side blocklist. Numbers the app ignores on incoming calls.
/// The gateway has its own blocklist (managed on the Infinix) — this list is
/// a second layer on the iPhone. Matching rule: suffix on >= 7 digits
/// (see SipCommand.numbersMatch).
struct BlockedNumber: Identifiable, Codable, Equatable {
    let id: UUID
    let number: String
    let addedDate: Date

    init(id: UUID = UUID(), number: String, addedDate: Date = Date()) {
        self.id = id
        self.number = number
        self.addedDate = addedDate
    }
}
