// SPDX-License-Identifier: MPL-2.0
import XCTest
@testable import KeyboardCore
@testable import ShuvroKit

/// Shows the real panel for a moment. It needs a screen, so it runs only when
/// SHUVRO_LIVE names a folder for the pictures.
final class LivePanelTests: XCTestCase {
    func testThePanelOnScreen() throws {
        guard let folder = ProcessInfo.processInfo.environment["SHUVRO_LIVE"] else { throw XCTSkip("not asked for") }
        NSApplication.shared.setActivationPolicy(.accessory)
        let front = NSWorkspace.shared.frontmostApplication
        let engine = Engine(folder: nil)
        let result = engine.type("boro", in: 1)
        for horizontal in [false, true] {
            let panel = CandidatePanel()
            panel.settings.horizontal = horizontal
            panel.show(result, at: NSRect(x: 500, y: 700, width: 1, height: 20), above: 0, for: 1) { _ in }
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            let window = try XCTUnwrap(NSApp.windows.first { $0.isVisible && $0.frame.width > 50 })
            XCTAssertFalse(window.canBecomeKey && window.isKeyWindow)
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", "\(folder)/panel-\(horizontal).png"]
            try shot.run()
            shot.waitUntilExit()
            panel.hide(for: 1)
            XCTAssertFalse(window.isVisible)
        }
        XCTAssertEqual(NSWorkspace.shared.frontmostApplication, front, "typing must stay where it was")
    }
}
