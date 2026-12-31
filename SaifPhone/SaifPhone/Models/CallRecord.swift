import Foundation

enum CallDirection: String, Codable {
    case incoming
    case outgoing
    case missed
}

struct CallRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let number: String
    let displayName: String?
    let direction: CallDirection
    let date: Date
    /// Seconds the call was connected; 0 for missed / unanswered.
    let durationSeconds: Int

    init(
        id: UUID = UUID(),
        number: String,
        displayName: String?,
        direction: CallDirection,
        date: Date = Date(),
        durationSeconds: Int = 0
    ) {
        self.id = id
        self.number = number
        self.displayName = displayName
        self.direction = direction
        self.date = date
        self.durationSeconds = durationSeconds
    }
}
