// SPDX-License-Identifier: MPL-2.0
import Foundation

public enum Shared {
    public static let appID = "io.github.mobashirrahman.Shuvro"
    public static let keyboardID = "io.github.mobashirrahman.inputmethod.Shuvro"
    public static let repository = URL(string: "https://github.com/mobashirrahman/shuvro-keyboard")!

    /// Where settings and words are kept. Tests set SHUVRO_HOME.
    public static var folder: URL {
        if let home = ProcessInfo.processInfo.environment["SHUVRO_HOME"], !home.isEmpty {
            return URL(filePath: home, directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory.appending(path: "Shuvro", directoryHint: .isDirectory)
    }

    /// Told to the other program when settings or words were saved.
    public static let changed = Notification.Name("io.github.mobashirrahman.Shuvro.changed")

    public static func announceChange() {
        DistributedNotificationCenter.default()
            .postNotificationName(changed, object: nil, userInfo: nil, deliverImmediately: true)
    }
}
