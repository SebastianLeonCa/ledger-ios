import Foundation
import Testing
@testable import Ledger

struct KeychainTokenStoreTests {
    @Test func savesReplacesAndDeletes() throws {
        let store = KeychainTokenStore(service: "test-\(UUID().uuidString)")
        defer { try? store.delete() }

        #expect(try store.load() == nil)
        try store.save("first")
        try store.save("second")
        #expect(try store.load() == "second")
        try store.delete()
        #expect(try store.load() == nil)
    }
}
