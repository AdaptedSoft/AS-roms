import Foundation
import Testing
@testable import RomCore

@Suite("Trousseau", .serialized)
struct KeychainStoreTests {
    @Test("Écrire, relire, remplacer puis supprimer un identifiant")
    func roundTrip() throws {
        let store = KeychainStore(service: "GestionnaireROMS.tests")
        let account = "test-\(UUID().uuidString)"
        defer { try? store.delete(account: account) }

        #expect(try store.get(account: account) == nil)
        try store.set("secret-1", account: account)
        #expect(try store.get(account: account) == "secret-1")
        try store.set("secret-2", account: account)
        #expect(try store.get(account: account) == "secret-2")
        try store.delete(account: account)
        #expect(try store.get(account: account) == nil)
        try store.delete(account: account) // idempotent
    }
}
