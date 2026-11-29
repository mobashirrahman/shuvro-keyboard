// SPDX-License-Identifier: MPL-2.0
import AppKit
import InputMethodKit
import KeyboardCore

// The name must match InputMethodConnectionName in Info.plist.
guard let name = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
      let server = IMKServer(name: name, bundleIdentifier: Bundle.main.bundleIdentifier)
else {
    NSLog("Shuvro: the keyboard could not start")
    exit(1)
}

_ = Keyboard.shared
NSApplication.shared.setActivationPolicy(.accessory)
withExtendedLifetime(server) {
    NSApplication.shared.run()
}
