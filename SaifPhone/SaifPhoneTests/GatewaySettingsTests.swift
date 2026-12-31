import XCTest
@testable import SaifPhone

final class GatewaySettingsTests: XCTestCase {
    func testDefaults() {
        let settings = GatewaySettings.defaults
        XCTAssertEqual(settings.port, 5062)
        XCTAssertEqual(settings.username, "101")
        XCTAssertEqual(settings.displayName, "Saif")
        XCTAssertTrue(settings.blockHiddenNumbers)
        XCTAssertTrue(settings.callerNameLookup)
    }

    func testValidateRequiresHost() {
        var settings = GatewaySettings.defaults
        settings.host = "   "
        XCTAssertNotNil(settings.validate())

        settings.host = "100.97.107.24"
        XCTAssertNil(settings.validate())
    }

    func testValidatePortRange() {
        var settings = GatewaySettings.defaults
        settings.host = "100.97.107.24"
        settings.port = 0
        XCTAssertNotNil(settings.validate())
        settings.port = 65536
        XCTAssertNotNil(settings.validate())
        settings.port = 5062
        XCTAssertNil(settings.validate())
    }

    func testValidateUsername() {
        var settings = GatewaySettings.defaults
        settings.host = "100.97.107.24"
        settings.username = ""
        XCTAssertNotNil(settings.validate())
    }

    func testJsonRoundTrip() throws {
        var settings = GatewaySettings.defaults
        settings.host = "100.110.189.161"
        settings.port = 5062
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(GatewaySettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testMakeAccount() {
        var settings = GatewaySettings.defaults
        settings.host = "100.97.107.24"
        let account = settings.makeAccount(password: "secret-16-chars")
        XCTAssertEqual(account.sipURI, "sip:101@100.97.107.24:5062")
        XCTAssertEqual(account.password, "secret-16-chars")
    }
}
