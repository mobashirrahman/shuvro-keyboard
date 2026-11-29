// SPDX-License-Identifier: MPL-2.0
import SwiftUI

struct HomeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                StatusCard()
                PracticeView()
            }
            .padding(28)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct StatusCard: View {
    @Environment(AppModel.self) private var model
    @State private var working = false

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(good ? AnyShapeStyle(.tint) : AnyShapeStyle(.orange))
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.title3.weight(.semibold))
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if working {
                ProgressView().controlSize(.small)
            } else if let action {
                Button(action.title) {
                    working = true
                    Task {
                        await model.perform(action.run)
                        working = false
                    }
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .padding(20)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
        .task { await model.watchKeyboard() }
    }

    private var good: Bool { model.keyboard == .ready || model.keyboard == .inUse }

    private var symbol: String {
        switch model.keyboard {
        case .missing: "keyboard.badge.ellipsis"
        case .different: "arrow.triangle.2.circlepath"
        case .off: "hand.tap"
        case .ready, .inUse: "checkmark.circle.fill"
        }
    }

    private var title: String {
        switch model.keyboard {
        case .missing: "Set up the keyboard"
        case .different: "Update the keyboard"
        case .off: "One step left: add the keyboard"
        case .ready: "Shuvro is ready"
        case .inUse: "You are typing with Shuvro"
        }
    }

    private var detail: String {
        switch model.keyboard {
        case .missing: "Installs Shuvro, then opens System Settings for you to add it. Your other keyboards stay as they are."
        case .different: "This app contains a different version than the one you are using."
        case .off: """
            macOS asks you to add it yourself. In System Settings, next to Input Sources, press Edit, then +. \
            Choose Bangla, then Shuvro, and press Add.
            """
        case .ready: "Press Control-Space or the globe key to switch to it."
        case .inUse: "Press Control-Space or the globe key to switch to another keyboard."
        }
    }

    private var action: (title: String, run: () async throws -> Void)? {
        switch model.keyboard {
        case .missing: ("Set Up", Installer.install)
        case .different: ("Update", Installer.install)
        case .off: ("Open Settings", Installer.enable)
        case .ready: ("Use Now", { try Installer.select() })
        case .inUse: nil
        }
    }
}

/// Typing with the real engine, without the keyboard being installed.
private struct PracticeView: View {
    @Environment(AppModel.self) private var model
    @State private var typed = UserDefaults.standard.string(forKey: "practice") ?? ""
    @State private var chosen: [Int: String] = [:]
    @FocusState private var focused: Bool

    private var tokens: [String] { typed.components(separatedBy: " ") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try it").font(.title2.weight(.semibold))
            TextField("ami banglay likhi", text: $typed)
                .textFieldStyle(.plain)
                .font(.title3)
                .autocorrectionDisabled()
                .focused($focused)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.background.secondary, in: .capsule)
                .overlay(Capsule().strokeBorder(focused ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator)))
                .accessibilityLabel("Type in roman letters")
                .onChange(of: typed) { old, new in
                    // A choice belongs to a word, so editing the word drops it.
                    let (before, after) = (old.components(separatedBy: " "), new.components(separatedBy: " "))
                    chosen = chosen.filter { i, _ in
                        i < before.count && i < after.count && before[i] == after[i]
                    }
                }
            Text(result.isEmpty ? "আমি বাংলায় লিখি" : result)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(result.isEmpty ? .tertiary : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            suggestions.frame(minHeight: 40, alignment: .leading)
        }
    }

    private var result: String {
        tokens.enumerated().map { i, token in
            if let word = chosen[i] { return word }
            if token.isEmpty { return "" }
            let offer = model.candidates(for: token)
            return offer.candidates.indices.contains(offer.selected) ? offer.candidates[offer.selected] : offer.text
        }
        .joined(separator: " ")
    }

    @ViewBuilder private var suggestions: some View {
        if let last = tokens.last, !last.isEmpty {
            let offers = Array(model.candidates(for: last).candidates.prefix(7).enumerated())
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(offers, id: \.offset) { _, word in
                        Button(word) { chosen[tokens.count - 1] = word }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.capsule)
                            .font(.title3)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}
