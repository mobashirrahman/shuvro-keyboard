// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit
import SwiftUI

struct AppsView: View {
    private struct Item: Identifiable {
        var id: String
        var name: String
        var icon: NSImage
    }

    @Environment(AppModel.self) private var model
    @State private var items: [Item] = []

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                ForEach(items) { item in
                    Toggle(isOn: Binding(
                        get: { model.settings.typesEnglish(in: item.id) },
                        set: { model.settings.english[item.id] = $0 }
                    )) {
                        HStack(spacing: 10) {
                            Image(nsImage: item.icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                            Text(item.name)
                        }
                    }
                }
            } header: {
                Text("Type English in")
            } footer: {
                HStack {
                    Text("In these apps Shuvro leaves your keys alone. Terminals and code editors are on to begin with.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add App…", action: add).buttonStyle(.glass)
                }
                .padding(.top, 6)
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: reload)
        .onChange(of: model.settings.english.keys.sorted()) { reload() }
    }

    private func reload() {
        let ids = Apps.englishByDefault.union(model.settings.english.keys)
        items = ids.compactMap { id in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            let name = FileManager.default.displayName(atPath: url.path)
            return Item(
                id: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name,
                icon: NSWorkspace.shared.icon(forFile: url.path))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier else {
            model.problem = "That app has no identifier, so it cannot be added."
            return
        }
        model.settings.english[id] = true
    }
}
