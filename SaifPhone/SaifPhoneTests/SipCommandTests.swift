import XCTest
@testable import SaifPhone

final class SipCommandTests: XCTestCase {
    func testSmsCommand() {
        XCTAssertEqual(
            SipCommand.sms(number: "+216 29 154 710", text: "hello"),
            "SMS +216 29 154 710 hello"
        )
        XCTAssertNil(SipCommand.sms(number: "", text: "hello"))
        XCTAssertNil(SipCommand.sms(number: "123", text: "   "))
    }

    func testUssdDefaultCode() {
        XCTAssertEqual(SipCommand.ussd(code: nil), "USSD *124#")
        XCTAssertEqual(SipCommand.ussd(code: ""), "USSD *124#")
        XCTAssertEqual(SipCommand.ussd(code: "*100#"), "USSD *100#")
    }

    func testUssdInvalidCodesRejected() {
        XCTAssertNil(SipCommand.ussd(code: "124"))
        XCTAssertNil(SipCommand.ussd(code: "*124"))
        XCTAssertNil(SipCommand.ussd(code: "abc#"))
        XCTAssertNil(SipCommand.ussd(code: "*12a4#"))
    }

    func testUssdValidation() {
        XCTAssertTrue(SipCommand.isValidUssdCode("*124#"))
        XCTAssertTrue(SipCommand.isValidUssdCode("#21#"))
        XCTAssertFalse(SipCommand.isValidUssdCode("124#"))
        XCTAssertFalse(SipCommand.isValidUssdCode("*124"))
    }

    func testFindCommand() {
        XCTAssertEqual(SipCommand.find(stop: false), "FIND")
        XCTAssertEqual(SipCommand.find(stop: true), "FIND STOP")
        XCTAssertEqual(SipCommand.restart, "RESTART")
    }

    func testParseReplySmsSent() {
        XCTAssertEqual(
            SipCommand.parseReply("SMS sent to +21629154710."),
            .smsSent(number: "+21629154710")
        )
    }

    func testParseReplySmsFailed() {
        XCTAssertEqual(
            SipCommand.parseReply("SMS failed: no radio"),
            .smsFailed(reason: "no radio")
        )
    }

    func testParseReplyUssdResult() {
        XCTAssertEqual(
            SipCommand.parseReply("USSD *124#:\nSolde: 5 DT"),
            .ussdResult(code: "*124#", body: "Solde: 5 DT")
        )
    }

    func testParseReplyUssdFailed() {
        XCTAssertEqual(
            SipCommand.parseReply("USSD *124# failed: timeout"),
            .ussdFailed(code: "*124#", reason: "timeout")
        )
    }

    func testParseReplyRestartedAndHint() {
        XCTAssertEqual(
            SipCommand.parseReply("Gateway restarted."),
            .restarted
        )
        XCTAssertEqual(
            SipCommand.parseReply(SipCommand.usageHint),
            .usageHint
        )
    }

    func testParseReplyOther() {
        XCTAssertEqual(
            SipCommand.parseReply("something unexpected"),
            .other("something unexpected")
        )
    }

    func testNormalizeNumber() {
        XCTAssertEqual(SipCommand.normalizeNumber("+216 29 154 710"), "+21629154710")
        XCTAssertEqual(SipCommand.normalizeNumber("(29) 154-710"), "29154710")
    }

    func testNumbersMatchSuffixRule() {
        XCTAssertTrue(SipCommand.numbersMatch("+216 29 154 710", "29154710"))
        XCTAssertTrue(SipCommand.numbersMatch("29154710", "+21629154710"))
        XCTAssertFalse(SipCommand.numbersMatch("29154710", "29154711"))
        XCTAssertFalse(SipCommand.numbersMatch("", "29154710"))
        XCTAssertTrue(SipCommand.numbersMatch("123", "123"))
        XCTAssertFalse(SipCommand.numbersMatch("123", "1234"))
    }
}
