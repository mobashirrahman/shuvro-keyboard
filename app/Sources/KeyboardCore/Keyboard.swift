// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit

/// What all sessions of the keyboard share.
public final class Keyboard {
    public static let shared = Keyboard()

    public let engine: Engine
    public let panel = CandidatePanel()
    public private(set) var settings = Settings()
    private var lastSession: UInt64 = 0
    private var saving: Timer?

    init() {
        engine = Engine(folder: Shared.folder)
        reload()
        DistributedNotificationCenter.default().addObserver(
            forName: Shared.changed, object: nil, queue: .main
        ) { [weak self] _ in
            self?.reload()
            self?.engine.sync()
        }
    }

    func newSession() -> UInt64 {
        lastSession += 1
        return lastSession
    }

    public func reload() {
        settings = Settings.load()
        engine.apply(settings.typing)
        panel.settings = settings.list
    }

    func change(_ edit: (inout Settings) -> Void) {
        var new = Settings.load()
        edit(&new)
        do {
            try new.save()
        } catch {
            NSLog("Shuvro: settings were not saved: %@", error.localizedDescription)
        }
        settings = new
        engine.apply(new.typing)
        Shared.announceChange()
    }

    /// Saves learned words once typing pauses.
    func saveSoon() {
        saving?.invalidate()
        saving = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            self?.save()
        }
    }

    func save() {
        saving?.invalidate()
        saving = nil
        engine.sync()
    }
}
