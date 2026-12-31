import Contacts
import Foundation

/// Reads the iPhone's contacts: caller-name lookup for incoming calls and
/// the tap-to-call list. Lookup uses the same suffix rule as the gateway
/// blocklist (>= 7 digits) so numbers match despite different formatting.
final class ContactStore: ObservableObject {
    struct PhoneContact: Identifiable {
        let id: String
        let name: String
        let numbers: [String]
    }

    @Published var contacts: [PhoneContact] = []
    @Published var accessGranted = false

    private let store = CNContactStore()

    func requestAccess() {
        store.requestAccess(for: .contacts) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.accessGranted = granted
                if granted { self?.loadContacts() }
            }
        }
    }

    func loadContacts() {
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var found: [PhoneContact] = []
        do {
            try store.enumerateContacts(with: request) { contact, _ in
                let name = [contact.givenName, contact.familyName]
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                let numbers = contact.phoneNumbers.map { $0.value.stringValue }
                guard !name.isEmpty, !numbers.isEmpty else { return }
                found.append(PhoneContact(id: contact.identifier, name: name, numbers: numbers))
            }
        } catch {
            print("Contacts: fetch failed: \(error.localizedDescription)")
        }
        DispatchQueue.main.async {
            self.contacts = found.sorted { $0.name < $1.name }
        }
    }

    /// Caller name for a number, or nil when unknown / access not granted.
    func name(for number: String) -> String? {
        guard accessGranted else { return nil }
        for contact in contacts {
            if contact.numbers.contains(where: { SipCommand.numbersMatch($0, number) }) {
                return contact.name
            }
        }
        return nil
    }
}
