// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit

/// The floating list of candidates. There is one, used by the active session.
public final class CandidatePanel {
    public var settings = ListSettings()
    private let view = CandidateView()
    private lazy var panel = makePanel()
    private var owner: UInt64?
    private var lastAnnounced = ""

    public init() {}

    var isVisible: Bool { owner != nil }
    private(set) var selectedWord = ""

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let glass = NSGlassEffectView()
        glass.cornerRadius = 15
        glass.contentView = view
        panel.contentView = glass
        return panel
    }

    func show(
        _ result: KeyResult, at caret: NSRect, above level: Int, for session: UInt64,
        onPick: @escaping (Int) -> Void
    ) {
        owner = session
        selectedWord = result.candidates.indices.contains(result.selected) ? result.candidates[result.selected] : ""
        view.onPick = onPick
        view.show(
            result.candidates, selected: result.selected, settings: settings,
            numbers: Keyboard.shared.settings.typing.numberKeys)
        let size = view.layout.size
        let screen = NSScreen.screens.first { $0.frame.contains(caret.origin) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(origin: .zero, size: size)
        // Some applications do not say where the caret is.
        let caret = caret == .zero ? NSRect(origin: NSEvent.mouseLocation, size: .zero) : caret
        panel.level = NSWindow.Level(max(NSWindow.Level.popUpMenu.rawValue, level + 1))
        panel.setFrame(NSRect(origin: CandidateLayout.origin(for: size, caret: caret, in: area), size: size), display: true)
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        announce(result)
    }

    func hide(for session: UInt64) {
        guard owner == session else { return }
        owner = nil
        lastAnnounced = ""
        view.onPick = nil
        panel.orderOut(nil)
    }

    private func announce(_ result: KeyResult) {
        guard NSWorkspace.shared.isVoiceOverEnabled, result.candidates.indices.contains(result.selected) else { return }
        let word = result.candidates[result.selected]
        guard word != lastAnnounced else { return }
        lastAnnounced = word
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: word, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}
