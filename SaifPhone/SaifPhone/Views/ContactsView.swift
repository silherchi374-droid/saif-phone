import SwiftUI

struct ContactsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var search = ""

    private var filtered: [ContactStore.PhoneContact] {
        let list = appState.contacts.contacts
        guard !search.isEmpty else { return list }
        return list.filter {
            $0.name.localizedCaseInsensitiveContains(search)
                || $0.numbers.contains { $0.contains(search) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !appState.contacts.accessGranted {
                    VStack(spacing: 16) {
                        Text("لإظهار أسماء جهات الاتصال، اسمح بالوصول إليها.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                        Button("السماح بالوصول") {
                            appState.contacts.requestAccess()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else if filtered.isEmpty {
                    Text("لا توجد جهات اتصال.")
                        .foregroundColor(.secondary)
                } else {
                    List(filtered) { contact in
                        Section(header: Text(contact.name)) {
                            ForEach(contact.numbers, id: \.self) { number in
                                Button(number) { appState.call(number: number) }
                            }
                        }
                    }
                    .searchable(text: $search, prompt: "بحث")
                }
            }
            .navigationTitle("جهات الاتصال")
            .onAppear {
                if appState.contacts.accessGranted {
                    appState.contacts.loadContacts()
                }
            }
        }
    }
}
