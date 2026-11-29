// SPDX-License-Identifier: MPL-2.0
import Foundation

/// How typing works. The names match the engine's.
public struct TypingSettings: Codable, Equatable, Sendable {
    public var suggestions = true
    public var dictionary = true
    public var autocorrect = true
    public var learn = true
    public var offerEnglish = true
    public var preferExact = false
    public var inlineBangla = true
    public var numberKeys = true
    public var tabBrowses = false
    public var enterAddsLine = false
    public var pipeIsDot = false
    public var smartQuotes = false
    public var emoji = false

    enum CodingKeys: String, CodingKey {
        case suggestions, dictionary, autocorrect, learn, emoji
        case offerEnglish = "offer_english"
        case preferExact = "prefer_exact"
        case inlineBangla = "inline_bangla"
        case numberKeys = "number_keys"
        case tabBrowses = "tab_browses"
        case enterAddsLine = "enter_adds_line"
        case pipeIsDot = "pipe_is_dot"
        case smartQuotes = "smart_quotes"
    }

    public init() {}

    /// A missing or unreadable value keeps its default, so a settings file from
    /// another version still works.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read(_ key: CodingKeys, _ value: inout Bool) {
            value = ((try? c.decodeIfPresent(Bool.self, forKey: key)) ?? nil) ?? value
        }
        read(.suggestions, &suggestions)
        read(.dictionary, &dictionary)
        read(.autocorrect, &autocorrect)
        read(.learn, &learn)
        read(.offerEnglish, &offerEnglish)
        read(.preferExact, &preferExact)
        read(.inlineBangla, &inlineBangla)
        read(.numberKeys, &numberKeys)
        read(.tabBrowses, &tabBrowses)
        read(.enterAddsLine, &enterAddsLine)
        read(.pipeIsDot, &pipeIsDot)
        read(.smartQuotes, &smartQuotes)
        read(.emoji, &emoji)
    }
}

/// How the candidate list looks.
public struct ListSettings: Codable, Equatable, Sendable {
    public static let sizes: ClosedRange<Double> = 13...32

    public var horizontal = false
    public var fontSize = 18.0
    /// Empty means the system font.
    public var fontName = ""

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        horizontal = (try? c.decode(Bool.self, forKey: .horizontal)) ?? false
        let size = (try? c.decode(Double.self, forKey: .fontSize)) ?? 18
        fontSize = min(max(size, Self.sizes.lowerBound), Self.sizes.upperBound)
        fontName = (try? c.decode(String.self, forKey: .fontName)) ?? ""
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var typing = TypingSettings()
    public var list = ListSettings()
    /// The user's choice for an application: true types English there.
    public var english: [String: Bool] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        typing = (try? c.decode(TypingSettings.self, forKey: .typing)) ?? TypingSettings()
        list = (try? c.decode(ListSettings.self, forKey: .list)) ?? ListSettings()
        english = (try? c.decode([String: Bool].self, forKey: .english)) ?? [:]
    }

    public func typesEnglish(in app: String?) -> Bool {
        guard let app, !app.isEmpty else { return false }
        return english[app] ?? Apps.englishByDefault.contains(app)
    }

    // The file, shared by the keyboard and the app

    public static func load(from folder: URL = Shared.folder) -> Settings {
        guard let data = try? Data(contentsOf: folder.appending(path: "settings.json")),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings
    }

    public func save(to folder: URL = Shared.folder) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: folder.appending(path: "settings.json"), options: .atomic)
    }
}
