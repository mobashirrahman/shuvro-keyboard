// SPDX-License-Identifier: MPL-2.0
import AppKit
import InputMethodKit
import ShuvroKit

/// Typing in one text field: sends keys to the engine, and puts the results in
/// the field and the candidate list.
public final class TypingSession {
    public typealias Marks = (NSRange) -> [NSAttributedString.Key: Any]?

    private let keyboard: Keyboard
    private let session: UInt64
    private let marks: Marks
    private var shown = KeyResult()

    /// `marks` says how text being composed looks.
    public init(keyboard: Keyboard = .shared, marks: @escaping Marks) {
        self.keyboard = keyboard
        self.marks = marks
        session = keyboard.newSession()
    }

    deinit {
        keyboard.engine.close(session)
    }

    public var text: String { shown.text }
    private var composing: Bool { !shown.text.isEmpty }

    // MARK: Keys

    /// Returns whether the key was used. If not, the application gets it.
    public func type(_ string: String, in client: IMKTextInput) -> Bool {
        // Letters of other scripts, and English applications, get their keys
        // unchanged. Whatever was being typed is committed first.
        let plain = !string.isEmpty && string.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
        if !plain || keyboard.settings.typesEnglish(in: client.bundleIdentifier()) {
            apply(keyboard.engine.finish(in: session), to: client)
            return false
        }
        let result = string == " "
            ? keyboard.engine.space(in: session)
            : keyboard.engine.type(string, in: session)
        return apply(result, to: client)
    }

    public func perform(_ selector: Selector, in client: IMKTextInput) -> Bool {
        guard composing else { return false }
        let engine = keyboard.engine
        let result: KeyResult
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): result = engine.enter(in: session)
        case #selector(NSResponder.insertTab(_:)): result = engine.tab(back: false, in: session)
        case #selector(NSResponder.insertBacktab(_:)): result = engine.tab(back: true, in: session)
        case #selector(NSResponder.cancelOperation(_:)): result = engine.escape(in: session)
        case #selector(NSResponder.deleteBackward(_:)): result = engine.backspace(wholeWord: false, in: session)
        case #selector(NSResponder.deleteWordBackward(_:)): result = engine.backspace(wholeWord: true, in: session)
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveLeft(_:)):
            result = engine.step(by: -1, in: session)
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveRight(_:)):
            result = engine.step(by: 1, in: session)
        case #selector(NSResponder.pageUp(_:)), #selector(NSResponder.scrollPageUp(_:)):
            result = engine.step(by: -CandidateLayout.page, in: session)
        case #selector(NSResponder.pageDown(_:)), #selector(NSResponder.scrollPageDown(_:)):
            result = engine.step(by: CandidateLayout.page, in: session)
        default: result = KeyResult()
        }
        if result.handled {
            return apply(result, to: client)
        }
        // A shortcut or an unused key: commit, then let the application have it.
        apply(result.commit == nil ? engine.finish(in: session) : result, to: client)
        return false
    }

    @discardableResult
    private func apply(_ result: KeyResult, to client: IMKTextInput) -> Bool {
        let anywhere = NSRange(location: NSNotFound, length: 0)
        if let commit = result.commit {
            client.insertText(commit, replacementRange: anywhere)
            keyboard.saveSoon()
        } else if result.text != shown.text {
            let end = (result.text as NSString).length
            let text = NSAttributedString(string: result.text, attributes: marks(NSRange(location: 0, length: end)))
            client.setMarkedText(text, selectionRange: NSRange(location: end, length: 0), replacementRange: anywhere)
        }
        shown = result
        if result.beep { NSSound.beep() }
        updatePanel(for: client)
        return result.handled
    }

    private func updatePanel(for client: IMKTextInput) {
        guard shown.panel else {
            keyboard.panel.hide(for: session)
            return
        }
        var caret = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &caret)
        keyboard.panel.show(shown, at: caret, above: Int(client.windowLevel()), for: session) { [weak self] index in
            guard let self else { return }
            self.apply(self.keyboard.engine.pick(index, in: self.session), to: client)
        }
    }

    // MARK: Focus

    /// Nothing can be in progress in a field that only now becomes active.
    public func begin() {
        reset()
        keyboard.reload()
        keyboard.engine.sync()
    }

    public func commit(in client: IMKTextInput) {
        apply(keyboard.engine.finish(in: session), to: client)
    }

    public func end(in client: IMKTextInput?) {
        if let client {
            commit(in: client)
        } else {
            reset()
        }
        keyboard.save()
    }

    public func reset() {
        keyboard.engine.clear(session)
        shown = KeyResult()
        hidePanel()
    }

    public func hidePanel() {
        keyboard.panel.hide(for: session)
    }
}
