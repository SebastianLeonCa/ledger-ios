import Foundation
import Testing
@testable import Ledger

struct AppConfigTests {
    @Test func buildsEndpointURLsOverHTTPS() {
        let url = AppConfig.apiBaseURL.appending(path: "api/v1/accounts")

        #expect(url.absoluteString == "https://sebastianleon-ledger-api.onrender.com/api/v1/accounts")
    }
}
