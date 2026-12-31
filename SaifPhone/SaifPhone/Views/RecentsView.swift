import SwiftUI

struct RecentsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            Group {
                if appState.history.isEmpty {
                    Text("لا توجد مكالمات بعد.")
                        .foregroundColor(.secondary)
                } else {
                    List {
                        ForEach(appState.history) { record in
                            Button(action: { appState.call(number: record.number) }) {
                                HStack {
                                    Image(systemName: icon(for: record.direction))
                                        .foregroundColor(
                                            record.direction == .missed ? .red : .primary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(record.displayName ?? record.number)
                                            .foregroundColor(.primary)
                                        Text(subtitle(for: record))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text(record.date, style: .time)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .onDelete(perform: appState.deleteHistory)
                    }
                }
            }
            .navigationTitle("الأخيرة")
        }
    }

    private func icon(for direction: CallDirection) -> String {
        switch direction {
        case .incoming: return "phone.arrow.down.left.fill"
        case .outgoing: return "phone.arrow.up.right.fill"
        case .missed: return "phone.down.fill"
        }
    }

    private func subtitle(for record: CallRecord) -> String {
        var parts: [String] = []
        switch record.direction {
        case .incoming: parts.append("واردة")
        case .outgoing: parts.append("صادرة")
        case .missed: parts.append("فائتة")
        }
        if record.direction != .missed {
            parts.append(formattedDuration(record.durationSeconds))
        }
        if record.displayName != nil {
            parts.append(record.number)
        }
        return parts.joined(separator: " · ")
    }

    private func formattedDuration(_ seconds: Int) -> String {
        if seconds <= 0 { return "لم يرد" }
        let m = seconds / 60
        let s = seconds % 60
        if m == 0 { return "\(s) ث" }
        return "\(m) د \(s) ث"
    }
}
