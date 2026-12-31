import SwiftUI

/// Client-side blocklist. The gateway has its own blocklist (managed on the
/// Infinix) — this list is a second layer on the iPhone: incoming calls
/// from these numbers never ring and are logged as missed.
struct BlocklistView: View {
    @EnvironmentObject private var appState: AppState
    @State private var newNumber = ""

    var body: some View {
        Form {
            Section {
                Toggle(
                    "حظر الأرقام المخفية",
                    isOn: $appState.settings.blockHiddenNumbers
                )
                Text("الأرقام المخفية (بدون رقم ظاهر) تُرفض ولا ترن.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Section("إضافة رقم") {
                HStack {
                    TextField("الرقم", text: $newNumber)
                        .keyboardType(.phonePad)
                    Button("إضافة") {
                        appState.addBlocked(number: newNumber)
                        newNumber = ""
                    }
                    .disabled(SipCommand.normalizeNumber(newNumber).isEmpty)
                }
            }
            Section("الأرقام المحظورة") {
                if appState.blockedNumbers.isEmpty {
                    Text("القائمة فارغة.").foregroundColor(.secondary)
                } else {
                    ForEach(appState.blockedNumbers) { entry in
                        Text(entry.number)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            appState.removeBlocked(appState.blockedNumbers[index])
                        }
                    }
                }
            }
        }
        .navigationTitle("قائمة الحظر")
    }
}
