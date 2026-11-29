// SPDX-License-Identifier: MPL-2.0
import AppKit
import Observation
import ShuvroKit

@MainActor
@Observable
final class AppModel {
    var settings = Settings.load() {
        didSet {
            guard settings != oldValue, !reading else { return }
            do {
                try settings.save()
                Shared.announceChange()
            } catch {
                problem = "The settings could not be saved. \(error.localizedDescription)"
            }
            practice.apply(settings.typing)
        }
    }
    private(set) var words = Words()
    private(set) var keyboard = Installer.status()
    var problem: String?

    @ObservationIgnored private let engine = Engine(folder: Shared.folder)
    /// Used for trying things out. It keeps nothing.
    @ObservationIgnored let practice = Engine(folder: nil)
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        practice.apply(settings.typing)
        words = engine.words
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Shared.changed, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// Picks up what the keyboard changed.
    func refresh() {
        let current = Settings.load()
        if current != settings {
            reading = true
            settings = current
            reading = false
            practice.apply(current.typing)
        }
        engine.sync()
        show(engine.words)
        refreshKeyboard()
    }

    func refreshKeyboard() {
        let status = Installer.status()
        if status != keyboard { keyboard = status }
    }

    private func show(_ new: Words) {
        if new != words { words = new }
    }

    // Words

    func edit(_ change: (Engine) -> Void) {
        change(engine)
        engine.sync()
        show(engine.words)
        Shared.announceChange()
    }

    func replace(_ term: String, with word: String) {
        edit { $0.replace(term, with: word) }
    }

    func export() -> String {
        engine.sync()
        return engine.export()
    }

    func importWords(from url: URL) -> ImportResult? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var result: ImportResult?
        edit { result = $0.importWords(text) }
        return result
    }

    // Keyboard

    /// Keeps the status right while the user adds the keyboard in System
    /// Settings, which is in front of this app at the time.
    func watchKeyboard() async {
        while !Task.isCancelled {
            refreshKeyboard()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func perform(_ action: () async throws -> Void) async {
        do {
            try await action()
        } catch {
            problem = error.localizedDescription
        }
        refreshKeyboard()
    }

    /// The candidates for one word, as the keyboard would offer them.
    func candidates(for word: String) -> KeyResult {
        practice.clear(1)
        return practice.type(word, in: 1)
    }
}
