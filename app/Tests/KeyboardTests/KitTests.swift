// SPDX-License-Identifier: MPL-2.0
import XCTest
@testable import KeyboardCore
@testable import ShuvroKit

final class KitTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appending(path: "shuvro-kit-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func testEngineWordsAreShared() {
        let keyboard = Engine(folder: folder), app = Engine(folder: folder)
        app.replace("btw", with: "ভালো কথা")
        app.sync()
        XCTAssertTrue(keyboard.sync())
        XCTAssertEqual(keyboard.type("btw", in: 1).candidates.first, "ভালো কথা")
        XCTAssertEqual(keyboard.words.replacements, ["btw": "ভালো কথা"])
        let copy = Engine(folder: nil)
        XCTAssertEqual(copy.importWords(keyboard.export()).replacements, 1)
        XCTAssertFalse(copy.importWords("nothing here").ok)
    }

    func testTextWithQuotesAndControlCharacters() {
        let engine = Engine(folder: nil)
        for text in ["\"", "\\", "\u{0}", "\n", "🙂", "ক"] {
            XCTAssertTrue(engine.type(text, in: 1).handled, text.debugDescription)
        }
    }

    func testSettingsRoundTrip() throws {
        var settings = Settings()
        settings.typing.emoji = true
        settings.list.fontSize = 24
        settings.english["com.example"] = true
        try settings.save(to: folder)
        XCTAssertEqual(Settings.load(from: folder), settings)
    }

    func testDamagedSettingsFallBack() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "settings.json")
        try Data("not json".utf8).write(to: file)
        XCTAssertEqual(Settings.load(from: folder), Settings())
        try Data(#"{"typing":{"emoji":true,"learn":"x","new":1},"list":{"fontSize":900}}"#.utf8).write(to: file)
        let settings = Settings.load(from: folder)
        XCTAssertTrue(settings.typing.emoji)
        XCTAssertTrue(settings.typing.learn)
        XCTAssertEqual(settings.list.fontSize, ListSettings.sizes.upperBound)
    }

    func testEnglishByApplication() {
        var settings = Settings()
        XCTAssertTrue(settings.typesEnglish(in: "com.apple.Terminal"))
        XCTAssertFalse(settings.typesEnglish(in: "com.apple.Notes"))
        XCTAssertFalse(settings.typesEnglish(in: nil))
        settings.english = ["com.apple.Terminal": false, "com.apple.Notes": true]
        XCTAssertFalse(settings.typesEnglish(in: "com.apple.Terminal"))
        XCTAssertTrue(settings.typesEnglish(in: "com.apple.Notes"))
    }

    func testPagesOfCandidates() {
        let words = (0..<20).map { "শব্দ\($0)" }
        let first = CandidateLayout(candidates: words, selected: 0, settings: .init(), numbers: true)
        XCTAssertEqual(first.cells.map(\.index), Array(0..<9))
        XCTAssertEqual(first.footer?.text.string, "1 / 3")
        let last = CandidateLayout(candidates: words, selected: 19, settings: .init(), numbers: true)
        XCTAssertEqual(last.cells.map(\.index), [18, 19])
        XCTAssertNil(CandidateLayout(candidates: ["ক"], selected: 5, settings: .init(), numbers: true).footer)
        XCTAssertEqual(CandidateLayout(candidates: [], selected: 0, settings: .init(), numbers: true).size, .zero)
    }

    func testCandidatesNeverOverlap() {
        for horizontal in [true, false] {
            var settings = ListSettings()
            settings.horizontal = horizontal
            let words = ["ক", "বিশ্ববিদ্যালয়", String(repeating: "দীর্ঘ", count: 60), "খ", "মুক্তিযুদ্ধ", "সংস্কৃতি"]
            let layout = CandidateLayout(candidates: words, selected: 0, settings: settings, numbers: true)
            let all = NSRect(origin: .zero, size: layout.size)
            for (i, a) in layout.cells.enumerated() {
                XCTAssertTrue(all.contains(a.frame))
                for b in layout.cells[(i + 1)...] {
                    XCTAssertFalse(a.frame.intersects(b.frame))
                }
            }
        }
    }

    func testThePanelStaysOnTheScreen() {
        let screen = NSRect(x: 0, y: 0, width: 1000, height: 800), size = NSSize(width: 200, height: 300)
        for caret in [NSPoint(x: 500, y: 500), .init(x: 990, y: 10), .init(x: -50, y: 900), .init(x: 5, y: 795)] {
            let rect = NSRect(origin: caret, size: NSSize(width: 1, height: 20))
            let origin = CandidateLayout.origin(for: size, caret: rect, in: screen)
            XCTAssertTrue(screen.contains(NSRect(origin: origin, size: size)), "\(caret) \(origin)")
        }
        let caret = NSRect(x: 500, y: 100, width: 1, height: 20)
        XCTAssertGreaterThan(CandidateLayout.origin(for: size, caret: caret, in: screen).y, caret.maxY)
    }
}
