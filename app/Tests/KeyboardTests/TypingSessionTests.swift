// SPDX-License-Identifier: MPL-2.0
import XCTest
@testable import KeyboardCore
@testable import ShuvroKit

final class TypingSessionTests: XCTestCase {
    private static let folder = FileManager.default.temporaryDirectory
        .appending(path: "shuvro-tests-\(ProcessInfo.processInfo.processIdentifier)")

    private var session: TypingSession!
    private var client: MockClient!

    override class func setUp() {
        // Before the shared keyboard exists, so the user's own files are not touched.
        setenv("SHUVRO_HOME", folder.path, 1)
    }

    override class func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    override func setUp() {
        XCTAssertEqual(Shared.folder.path, Self.folder.path)
        Keyboard.shared.engine.forgetAll()
        Keyboard.shared.change { $0 = Settings() }
        client = MockClient()
        session = TypingSession { _ in nil }
        session.begin()
    }

    override func tearDown() {
        session.end(in: client)
    }

    @discardableResult
    private func type(_ text: String) -> Bool {
        var handled = false
        for c in text {
            handled = session.type(String(c), in: client)
            // As an application does with keys the keyboard does not use.
            if !handled { client.document.append(c) }
        }
        return handled
    }

    @discardableResult
    private func press(_ name: String) -> Bool {
        session.perform(Selector(name), in: client)
    }

    private func set(_ edit: (inout TypingSettings) -> Void) {
        Keyboard.shared.change { edit(&$0.typing) }
    }

    private var panelShown: Bool { Keyboard.shared.panel.isVisible }

    func testTypingASentence() {
        type("ami")
        XCTAssertEqual(client.marked, "আমি")
        XCTAssertTrue(panelShown)
        type(" bangla ")
        XCTAssertEqual(client.document, "আমি বাংলা ")
        XCTAssertEqual(client.marked, "")
        XCTAssertFalse(panelShown)
    }

    func testEnterTabAndEscape() {
        type("ami")
        XCTAssertTrue(press("insertNewline:"))
        XCTAssertEqual(client.document, "আমি")
        XCTAssertFalse(press("insertNewline:"), "with nothing typed the key is the application's")
        type("ami")
        XCTAssertTrue(press("insertTab:"))
        XCTAssertEqual(client.document, "আমিআমি\t")
        type("hello")
        XCTAssertTrue(press("cancelOperation:"))
        XCTAssertEqual(client.document, "আমিআমি\thello")
        XCTAssertFalse(panelShown)
    }

    func testBackspace() {
        type("ami")
        XCTAssertTrue(press("deleteBackward:"))
        XCTAssertEqual(client.marked, "আম")
        XCTAssertTrue(press("deleteWordBackward:"))
        XCTAssertEqual(client.marked, "")
        XCTAssertFalse(panelShown)
        XCTAssertFalse(press("deleteBackward:"))
        XCTAssertEqual(client.document, "")
    }

    func testArrowsThenSpace() {
        type("kotha")
        press("moveDown:")
        press("moveDown:")
        press("moveUp:")
        let second = Keyboard.shared.panelSelection
        type(" ")
        XCTAssertEqual(client.document, second + " ")
        type("kotha ")
        XCTAssertEqual(client.document, "\(second) \(second) ", "the choice is remembered")
    }

    func testNumberKeys() {
        type("ami")
        XCTAssertTrue(type("2"))
        XCTAssertFalse(client.document.isEmpty)
        XCTAssertNotEqual(client.document, "আমি")
        client.document = ""
        type("3.14 ")
        XCTAssertEqual(client.document, "৩.১৪ ")
    }

    func testPlainTyping() {
        set { $0.suggestions = false }
        type("ami1")
        XCTAssertEqual(client.marked, "আমি১")
        XCTAssertFalse(panelShown)
        XCTAssertFalse(press("moveLeft:"), "arrows move the caret")
        XCTAssertEqual(client.document, "আমি১")
    }

    func testShortcutsCommitAndPassThrough() {
        type("ami")
        XCTAssertFalse(press("noop:"))
        XCTAssertEqual(client.document, "আমি")
        XCTAssertEqual(client.marked, "")
        type("tumi")
        XCTAssertEqual(client.marked, "তুমি")
    }

    func testOtherLettersCommitAndPassThrough() {
        type("ami")
        XCTAssertFalse(type("é"))
        XCTAssertEqual(client.document, "আমিé")
    }

    func testEnglishApplications() {
        client.app = "com.apple.Terminal"
        XCTAssertFalse(type("ls"))
        XCTAssertEqual(client.document, "ls")
        Keyboard.shared.change { $0.english["com.apple.Terminal"] = false }
        XCTAssertTrue(type("ami"))
        XCTAssertEqual(client.marked, "আমি")
    }

    func testLeavingAFieldCommits() {
        type("ami")
        session.end(in: client)
        XCTAssertEqual(client.document, "আমি")
        XCTAssertFalse(panelShown)
    }

    func testActivationDropsAnInterruptedWord() {
        type("ami")
        client.marked = ""
        session.begin()
        type("tumi")
        XCTAssertEqual(client.marked, "তুমি")
    }

    func testSessionsAreSeparate() {
        let otherClient = MockClient()
        let other = TypingSession { _ in nil }
        other.begin()
        type("ami")
        _ = other.type("t", in: otherClient)
        XCTAssertEqual(client.marked, "আমি")
        XCTAssertEqual(otherClient.marked, "ত")
        other.end(in: otherClient)
        XCTAssertEqual(client.marked, "আমি")
    }

    func testSettingsChangedByTheAppArrive() throws {
        var settings = Settings()
        settings.typing.suggestions = false
        try settings.save()
        session.begin()
        type("ami")
        XCTAssertFalse(panelShown)
    }

    func testEachKeyIsQuick() {
        let start = ContinuousClock.now
        var keys = 0
        for word in ["bangladesh", "muktijuddho", "shongskriti", "bishwobidyaloy", "poriborton"] {
            type(word)
            type(" ")
            keys += word.count + 1
        }
        let each = (ContinuousClock.now - start) / keys
        print("keyboard: \(each) per key, including the panel")
        XCTAssertLessThan(each, .milliseconds(16))
    }
}

private extension Keyboard {
    /// The word highlighted in the panel.
    var panelSelection: String { panel.selectedWord }
}
