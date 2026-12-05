import XCTest
@testable import MailyUI

final class ICloudIMAPProtocolTests: XCTestCase {
    func testEncodesBasicCommandsWithTaggedCRLF() throws {
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.capability, tag: "A001"), "A001 CAPABILITY\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.selectInbox, tag: "A002"), "A002 SELECT INBOX\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidSearchAll, tag: "A003"), "A003 UID SEARCH ALL\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidFetchFlagsAll, tag: "A008"), "A008 UID FETCH 1:* (UID FLAGS)\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.logout, tag: "A004"), "A004 LOGOUT\r\n")
    }

    func testEncodesTargetedFlagFetchAndRejectsInvalidUIDs() throws {
        XCTAssertEqual(
            try ICloudIMAPProtocol.encode(.uidFetchFlags(uids: ["12", "34", "56"]), tag: "A015"),
            "A015 UID FETCH 12,34,56 (UID FLAGS)\r\n"
        )
        XCTAssertThrowsError(
            try ICloudIMAPProtocol.encode(.uidFetchFlags(uids: ["12", "34; LOGOUT"]), tag: "A016")
        )
        XCTAssertThrowsError(
            try ICloudIMAPProtocol.encode(.uidFetchFlags(uids: []), tag: "A017")
        )
    }

    func testQuotesAndEscapesLoginCredentials() throws {
        let line = try ICloudIMAPProtocol.encode(
            .login(username: "user@icloud.com", password: #"p\"ass\\word"#),
            tag: "A005"
        )
        XCTAssertTrue(line.contains(#""user@icloud.com" "#))
        XCTAssertTrue(line.contains(#""p\\\"ass\\\\word""#))
        XCTAssertTrue(line.hasSuffix("\r\n"))
    }

    func testRejectsLineBreaksAndInvalidTags() {
        XCTAssertThrowsError(try ICloudIMAPProtocol.encode(.login(username: "user", password: "pass\r\nA999 LOGOUT"), tag: "A006"))
        XCTAssertThrowsError(try ICloudIMAPProtocol.encode(.capability, tag: "A001\r\nLOGOUT"))
        XCTAssertThrowsError(try ICloudIMAPProtocol.encode(.uidFetchEnvelopeAndBody(uid: "1; LOGOUT"), tag: "A007"))
    }

    func testParsesUIDSearchResultsAndEmptyInbox() {
        XCTAssertEqual(ICloudIMAPProtocol.searchResults(in: "* SEARCH 2 7 19"), ["2", "7", "19"])
        XCTAssertEqual(ICloudIMAPProtocol.searchResults(in: "* SEARCH"), [])
        XCTAssertNil(ICloudIMAPProtocol.searchResults(in: "* SEARCH 2 nope"))
        XCTAssertNil(ICloudIMAPProtocol.searchResults(in: "A005 OK search complete"))
    }

    func testParsesServerReadAndFlagState() {
        XCTAssertEqual(ICloudIMAPProtocol.flagResult(in: #"* 23 FETCH (UID 42 FLAGS (\Seen \Flagged \\Answered))"#), ICloudMessageFlags(uid: "42", isUnread: false, isFlagged: true))
        XCTAssertEqual(ICloudIMAPProtocol.flagResult(in: #"* 24 FETCH (UID 43 FLAGS ())"#), ICloudMessageFlags(uid: "43", isUnread: true, isFlagged: false))
        XCTAssertNil(ICloudIMAPProtocol.flagResult(in: "* 24 EXISTS"))
    }

    func testEncodesServerFlagUpdatesSafely() throws {
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidStoreFlag(uid: "42", flag: .seen, enabled: true), tag: "A009"), "A009 UID STORE 42 +FLAGS.SILENT (\\Seen)\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidStoreFlag(uid: "42", flag: .flagged, enabled: false), tag: "A010"), "A010 UID STORE 42 -FLAGS.SILENT (\\Flagged)\r\n")
        XCTAssertThrowsError(try ICloudIMAPProtocol.encode(.uidStoreFlag(uid: "42; LOGOUT", flag: .seen, enabled: true), tag: "A011"))
    }


    func testEncodesArchiveAndTrashMovesSafely() throws {
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidMove(uid: "42", destination: .archive), tag: "A012"), "A012 UID MOVE 42 \"Archive\"\r\n")
        XCTAssertEqual(try ICloudIMAPProtocol.encode(.uidMove(uid: "42", destination: .trash), tag: "A013"), "A013 UID MOVE 42 \"Deleted Messages\"\r\n")
        XCTAssertThrowsError(try ICloudIMAPProtocol.encode(.uidMove(uid: "42; LOGOUT", destination: .trash), tag: "A014"))
    }

    func testParsesBoundedIMAPLiteralByteCounts() {
        XCTAssertEqual(ICloudIMAPProtocol.literalByteCount(in: "* 1 FETCH (BODY[TEXT] {42}"), 42)
        XCTAssertEqual(ICloudIMAPProtocol.literalByteCount(in: "* 1 FETCH (BODY[TEXT] {0}"), 0)
        XCTAssertNil(ICloudIMAPProtocol.literalByteCount(in: "* 1 FETCH (BODY[TEXT] {4+}"))
        XCTAssertNil(ICloudIMAPProtocol.literalByteCount(in: "* 1 FETCH (BODY[TEXT] {-1}"))
        XCTAssertNil(ICloudIMAPProtocol.literalByteCount(in: "* 1 FETCH (BODY[TEXT] {999999999}"))
    }

    func testRecognizesOnlyMatchingTaggedCompletion() {
        XCTAssertEqual(ICloudIMAPProtocol.completionStatus(in: "A001 OK LOGIN completed", tag: "A001"), .ok)
        XCTAssertEqual(ICloudIMAPProtocol.completionStatus(in: "A002 NO authentication failed", tag: "A002"), .no)
        XCTAssertEqual(ICloudIMAPProtocol.completionStatus(in: "A003 BAD invalid command", tag: "A003"), .bad)
        XCTAssertNil(ICloudIMAPProtocol.completionStatus(in: "* OK server ready", tag: "A001"))
        XCTAssertNil(ICloudIMAPProtocol.completionStatus(in: "A009 OK unrelated", tag: "A001"))
    }

    func testEncodesIncrementalUIDSearchAndRejectsInvalidUID() throws {
        XCTAssertEqual(
            try ICloudIMAPProtocol.encode(.uidSearchFrom(uid: "501"), tag: "A018"),
            "A018 UID SEARCH UID 501:*\r\n"
        )
        XCTAssertThrowsError(
            try ICloudIMAPProtocol.encode(.uidSearchFrom(uid: "501; LOGOUT"), tag: "A019")
        )
    }
}
