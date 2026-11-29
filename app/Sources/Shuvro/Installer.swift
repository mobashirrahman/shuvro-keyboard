// SPDX-License-Identifier: MPL-2.0
import AppKit
import Carbon
import ShuvroKit

/// Puts the keyboard where macOS looks for it and turns it on.
enum Installer {
    enum Status: Equatable {
        case missing
        /// Another version is installed.
        case different
        case off
        case ready
        case inUse
    }

    enum Problem: LocalizedError {
        case notBundled, notRegistered, notSelected

        var errorDescription: String? {
            switch self {
            case .notBundled: "This copy of Shuvro does not contain the keyboard. Download or build the app again."
            case .notRegistered: "macOS did not accept the keyboard. Log out and in again, then try once more."
            case .notSelected: "macOS did not switch to Shuvro. Choose it from the input menu."
            }
        }
    }

    static let destination = URL.libraryDirectory
        .appending(path: "Input Methods/Shuvro Keyboard.app", directoryHint: .isDirectory)

    static var bundled: URL? {
        Bundle.main.url(forResource: "Shuvro Keyboard", withExtension: "app")
    }

    static func status() -> Status {
        guard FileManager.default.fileExists(atPath: destination.path) else { return .missing }
        if let bundled, build(at: bundled) != build(at: destination) { return .different }
        guard let source = source(), flag(source, kTISPropertyInputSourceIsEnabled) else { return .off }
        return flag(source, kTISPropertyInputSourceIsSelected) ? .inUse : .ready
    }

    static func install() async throws {
        guard let bundled else { throw Problem.notBundled }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Shared.keyboardID) {
            app.terminate()
        }
        let files = FileManager.default
        let folder = destination.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Copied aside first, so a failed copy never leaves half a keyboard.
        let copy = folder.appending(path: ".Shuvro Keyboard \(UUID().uuidString).app", directoryHint: .isDirectory)
        defer { try? files.removeItem(at: copy) }
        try files.copyItem(at: bundled, to: copy)
        if files.fileExists(atPath: destination.path) {
            _ = try files.replaceItemAt(destination, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: destination)
        }
        try await enable()
    }

    /// The first time, macOS does not turn the keyboard on. It answers that all
    /// went well and opens System Settings, where only the user can add it. So
    /// the answer is not relied on; `status` says what really happened.
    static func enable() async throws {
        guard TISRegisterInputSource(destination as CFURL) == noErr else { throw Problem.notRegistered }
        // macOS notices a new keyboard after a moment.
        var found: TISInputSource?
        for _ in 0..<20 {
            found = source()
            if found != nil { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        guard let found else { throw Problem.notRegistered }
        TISEnableInputSource(found)
    }

    static func select() throws {
        guard let source = source(), TISSelectInputSource(source) == noErr else { throw Problem.notSelected }
    }

    static func remove() throws {
        if let source = source() {
            TISDisableInputSource(source)
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Shared.keyboardID) {
            app.terminate()
        }
        try FileManager.default.trashItem(at: destination, resultingItemURL: nil)
    }

    private static func source() -> TISInputSource? {
        let filter = [kTISPropertyBundleID as String: Shared.keyboardID] as CFDictionary
        let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return list?.first
    }

    private static func flag(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }

    /// Read from the file, since a bundle's contents are remembered after it
    /// is replaced.
    private static func build(at url: URL) -> String? {
        let plist = url.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleVersion"] as? String
    }
}
