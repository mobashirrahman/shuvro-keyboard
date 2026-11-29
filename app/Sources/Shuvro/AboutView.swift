// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit
import SwiftUI

struct AboutView: View {
    private enum Update: Equatable {
        case unknown, checking, current, none, failed
        case available(String)
    }

    @Environment(AppModel.self) private var model
    @State private var update = Update.unknown
    @State private var showingNotices = false
    @State private var removing = false

    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 18) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 76, height: 76).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Shuvro Keyboard").font(.title2.weight(.semibold))
                        Text("Version \(Self.version) (\(Self.build))").foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                LabeledContent("Updates") {
                    HStack(spacing: 10) {
                        Text(updateText).foregroundStyle(.secondary)
                        if update == .checking { ProgressView().controlSize(.small) }
                        if case .available = update {
                            Link("Download", destination: Shared.repository.appending(path: "releases/latest"))
                        } else {
                            Button("Check Now") { Task { await check() } }.disabled(update == .checking)
                        }
                    }
                }
            } footer: {
                Text("Shuvro goes online only when you press this button. What you type never leaves your Mac.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Source code") { Link("GitHub", destination: Shared.repository) }
                LabeledContent("Licences") { Button("Show…") { showingNotices = true } }
            }
            if model.keyboard != .missing {
                Section {
                    LabeledContent("Keyboard") {
                        Button("Remove…", role: .destructive) { removing = true }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showingNotices) { NoticesView() }
        .confirmationDialog("Remove the keyboard?", isPresented: $removing) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.perform { try Installer.remove() } }
            }
        } message: {
            Text("Your words and settings are kept.")
        }
    }

    private var updateText: String {
        switch update {
        case .unknown, .checking: ""
        case .current: "You have the latest version."
        case .none: "Nothing has been released yet."
        case .failed: "Could not check."
        case .available(let version): "Version \(version) is available."
        }
    }

    private func check() async {
        struct Release: Decodable { var tag_name: String }
        update = .checking
        let url = URL(string: "https://api.github.com/repos/mobashirrahman/shuvro-keyboard/releases/latest")!
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200:
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                update = version.compare(Self.version, options: .numeric) == .orderedDescending
                    ? .available(version) : .current
            case 404: update = .none
            default: update = .failed
            }
        } catch {
            update = .failed
        }
    }
}

private struct NoticesView: View {
    @Environment(\.dismiss) private var dismiss

    private static let text = Bundle.main.url(forResource: "Notices", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        ?? "The licences are in the source code, at \(Shared.repository.absoluteString)"

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(Self.text)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 620, height: 480)
    }
}
