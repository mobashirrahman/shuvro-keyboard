// SPDX-License-Identifier: MPL-2.0
import AppKit
import InputMethodKit
import ShuvroKit

/// What the system talks to: one for each text field.
@objc(ShuvroInputController)
public final class InputController: IMKInputController {
    private let keyboard = Keyboard.shared
    private lazy var typing = TypingSession { [unowned self] range in
        self.mark(forStyle: kTSMHiliteSelectedRawText, at: range) as? [NSAttributedString.Key: Any]
    }

    public override func inputText(_ string: String!, client sender: Any!) -> Bool {
        guard let string, let client = sender as? IMKTextInput else { return false }
        return typing.type(string, in: client)
    }

    public override func didCommand(by selector: Selector!, client sender: Any!) -> Bool {
        guard let selector, let client = sender as? IMKTextInput else { return false }
        return typing.perform(selector, in: client)
    }

    public override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        typing.begin()
    }

    public override func deactivateServer(_ sender: Any!) {
        typing.end(in: sender as? IMKTextInput)
        super.deactivateServer(sender)
    }

    public override func commitComposition(_ sender: Any!) {
        if let client = sender as? IMKTextInput {
            typing.commit(in: client)
        } else {
            typing.reset()
        }
    }

    public override func composedString(_ sender: Any!) -> Any! {
        typing.text
    }

    public override func hidePalettes() {
        typing.hidePanel()
        super.hidePalettes()
    }

    // MARK: Menu

    public override func menu() -> NSMenu! {
        let menu = NSMenu()
        let settings = keyboard.settings
        add("Show Suggestions", #selector(toggleSuggestions(_:)), checked: settings.typing.suggestions, to: menu)
        if let id = client()?.bundleIdentifier(), let name = Self.name(of: id) {
            add("Type English in \(name)", #selector(toggleEnglish(_:)), checked: settings.typesEnglish(in: id), to: menu)
        }
        menu.addItem(.separator())
        add("Open Shuvro…", #selector(openApp(_:)), checked: false, to: menu)
        return menu
    }

    private func add(_ title: String, _ action: Selector, checked: Bool, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        menu.addItem(item)
    }

    private static func name(of id: String) -> String? {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName
    }

    @objc func toggleSuggestions(_ sender: Any?) {
        keyboard.change { $0.typing.suggestions.toggle() }
    }

    @objc func toggleEnglish(_ sender: Any?) {
        guard let id = client()?.bundleIdentifier() else { return }
        keyboard.change { $0.english[id] = !$0.typesEnglish(in: id) }
    }

    @objc func openApp(_ sender: Any?) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Shared.appID) else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    public override func showPreferences(_ sender: Any!) {
        openApp(sender)
    }
}
