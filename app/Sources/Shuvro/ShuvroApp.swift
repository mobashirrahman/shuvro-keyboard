// SPDX-License-Identifier: MPL-2.0
import ShuvroKit
import SwiftUI

@main
struct ShuvroApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Shuvro", id: "main") {
            MainView()
                .environment(model)
                .tint(.shuvro)
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 900, height: 640)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Link("Shuvro on GitHub", destination: Shared.repository)
            }
        }
    }
}

extension Color {
    /// Deep green by day, brighter at night so that it stays readable.
    static let shuvro = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.27, green: 0.78, blue: 0.61, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.45, blue: 0.35, alpha: 1)
    })
}

enum Page: String, CaseIterable, Identifiable {
    case home, typing, suggestions, words, apps, layout, about

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .typing: "Typing"
        case .suggestions: "Suggestions"
        case .words: "My Words"
        case .apps: "Apps"
        case .layout: "Layout Guide"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .typing: "keyboard"
        case .suggestions: "list.bullet.rectangle"
        case .words: "character.book.closed"
        case .apps: "square.grid.2x2"
        case .layout: "character.magnify"
        case .about: "info.circle"
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("page") private var page = Page.home

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { page }, set: { page = $0 ?? page })) {
                row(.home)
                Section("Keyboard") {
                    row(.typing)
                    row(.suggestions)
                    row(.words)
                    row(.apps)
                }
                Section("Help") {
                    row(.layout)
                    row(.about)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            Group {
                switch page {
                case .home: HomeView()
                case .typing: TypingView()
                case .suggestions: SuggestionsView()
                case .words: WordsView()
                case .apps: AppsView()
                case .layout: LayoutView()
                case .about: AboutView()
                }
            }
            .navigationTitle(page.title)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.problem != nil }, set: { if !$0 { model.problem = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(model.problem ?? "")
        }
    }

    private func row(_ page: Page) -> some View {
        Label(page.title, systemImage: page.symbol).tag(page)
    }
}
