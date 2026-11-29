// SPDX-License-Identifier: MPL-2.0
import AppKit
import KeyboardCore
import ShuvroKit
import SwiftUI

struct Option: View {
    let title: String
    let detail: String
    @Binding var on: Bool

    init(_ title: String, _ detail: String, _ on: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _on = on
    }

    var body: some View {
        Toggle(isOn: $on) {
            Text(title)
            Text(detail)
        }
    }
}

struct TypingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("While typing") {
                Option("Show Bangla in the text", "Off shows the letters you type until the word is finished.", $model.settings.typing.inlineBangla)
                    .disabled(!model.settings.typing.suggestions)
                Option("Replace as you type", "Uses the built-in replacements and the ones in My Words.", $model.settings.typing.autocorrect)
                Option("Curly quotes", "Types “ ” and ‘ ’ instead of straight quotes.", $model.settings.typing.smartQuotes)
                Option("Vertical bar types a full stop", "Types . with the | key, since the . key types ।", $model.settings.typing.pipeIsDot)
            }
            Section("Keys") {
                Option("Return adds a line", "Off only finishes the word.", $model.settings.typing.enterAddsLine)
                Option("Tab moves through suggestions", "Off finishes the word and types a tab.", $model.settings.typing.tabBrowses)
                    .disabled(!model.settings.typing.suggestions)
                Option("Number keys choose suggestions", "Numbers inside a word or number are still typed.", $model.settings.typing.numberKeys)
                    .disabled(!model.settings.typing.suggestions)
            }
            Section("Always available") {
                LabeledContent("Space", value: "Finish the word")
                LabeledContent("Esc", value: "Keep the letters as you typed them")
                LabeledContent("Option-Delete", value: "Delete the whole word being typed")
                LabeledContent("Arrow keys", value: "Move through suggestions")
            }
        }
        .formStyle(.grouped)
    }
}

struct SuggestionsView: View {
    @Environment(AppModel.self) private var model

    private static let fonts: [String] = {
        let bangla = CharacterSet(charactersIn: "কখগঙ")
        return NSFontManager.shared.availableFontFamilies.filter { family in
            !family.hasPrefix(".") && (NSFont(name: family, size: 12)?.coveredCharacterSet.isSuperset(of: bangla) ?? false)
        }
    }()

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Option("Show suggestions", "Off types letter by letter, with no list.", $model.settings.typing.suggestions)
            }
            Section("What to suggest") {
                Option("Dictionary words", "More than 160,000 words, matched to how they sound.", $model.settings.typing.dictionary)
                Option("Remember my choices", "Offers first what you chose before. This stays on your Mac.", $model.settings.typing.learn)
                    .disabled(!model.settings.typing.dictionary)
                Option("The letters as typed", "Offered last, for a word in English.", $model.settings.typing.offerEnglish)
                Option("Emoji", "For words such as smile, and for :)", $model.settings.typing.emoji)
                Option("Start on the exact spelling", "Instead of the closest dictionary word.", $model.settings.typing.preferExact)
                    .disabled(!model.settings.typing.dictionary)
            }
            .disabled(!model.settings.typing.suggestions)
            Section("List") {
                Picker("Direction", selection: $model.settings.list.horizontal) {
                    Text("Down").tag(false)
                    Text("Across").tag(true)
                }
                .pickerStyle(.segmented)
                Picker("Font", selection: $model.settings.list.fontName) {
                    Text("System").tag("")
                    Divider()
                    ForEach(Self.fonts, id: \.self) { Text($0).tag($0) }
                }
                Slider(value: $model.settings.list.fontSize, in: ListSettings.sizes, step: 1) {
                    Text("Size")
                }
                HStack {
                    Spacer()
                    ListPreview(
                        result: model.candidates(for: "kotha"), settings: model.settings.list,
                        numbers: model.settings.typing.numberKeys)
                    Spacer()
                }
                .padding(.vertical, 10)
            }
            .disabled(!model.settings.typing.suggestions)
        }
        .formStyle(.grouped)
    }
}

/// The keyboard's own list, shown in the settings.
private struct ListPreview: NSViewRepresentable {
    var result: KeyResult
    var settings: ListSettings
    var numbers: Bool

    func makeNSView(context: Context) -> NSGlassEffectView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = 15
        glass.contentView = CandidateView()
        glass.setAccessibilityElement(false)
        return glass
    }

    func updateNSView(_ glass: NSGlassEffectView, context: Context) {
        (glass.contentView as? CandidateView)?.show(
            Array(result.candidates.prefix(5)), selected: min(result.selected, 4), settings: settings, numbers: numbers)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSGlassEffectView, context: Context) -> CGSize? {
        (nsView.contentView as? CandidateView)?.layout.size
    }
}
