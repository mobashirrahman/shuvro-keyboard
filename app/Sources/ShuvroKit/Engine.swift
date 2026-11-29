// SPDX-License-Identifier: MPL-2.0
import CShuvro
import Foundation

/// What to show and do after a key.
public struct KeyResult: Decodable, Equatable, Sendable {
    public var handled = false
    public var commit: String?
    public var text = ""
    public var candidates: [String] = []
    public var selected = 0
    public var panel = false
    public var beep = false

    public init() {}
}

public struct Words: Decodable, Equatable, Sendable {
    public var choices: [String: String] = [:]
    public var counts: [String: Int] = [:]
    public var replacements: [String: String] = [:]

    public init() {}
}

public struct ImportResult: Decodable, Equatable, Sendable {
    public var ok: Bool
    public var replacements: Int?
    public var learned: Int?
}

/// The Rust engine. Use it from one thread at a time.
public final class Engine {
    private let raw: OpaquePointer?

    /// Without a folder nothing is saved.
    public init(folder: URL?) {
        raw = folder.map { shuvro_new($0.path) } ?? shuvro_new(nil)
    }

    deinit {
        shuvro_free(raw)
    }

    // Keys

    public func type(_ text: String, in session: UInt64) -> KeyResult {
        key(TextRequest(do: "type", session: session, text: text))
    }

    public func space(in session: UInt64) -> KeyResult { key(Request(do: "space", session: session)) }
    public func enter(in session: UInt64) -> KeyResult { key(Request(do: "enter", session: session)) }
    public func escape(in session: UInt64) -> KeyResult { key(Request(do: "escape", session: session)) }
    public func finish(in session: UInt64) -> KeyResult { key(Request(do: "finish", session: session)) }
    public func clear(_ session: UInt64) { _ = key(Request(do: "clear", session: session)) }
    public func close(_ session: UInt64) { _ = key(Request(do: "close", session: session)) }

    public func tab(back: Bool, in session: UInt64) -> KeyResult {
        key(TabRequest(session: session, back: back))
    }

    public func backspace(wholeWord: Bool, in session: UInt64) -> KeyResult {
        key(BackspaceRequest(session: session, whole_word: wholeWord))
    }

    public func step(by: Int, in session: UInt64) -> KeyResult {
        key(StepRequest(session: session, by: by))
    }

    public func pick(_ index: Int, in session: UInt64) -> KeyResult {
        key(PickRequest(session: session, index: index))
    }

    public func apply(_ settings: TypingSettings) {
        _ = call(SettingsRequest(settings: settings), as: Ok.self)
    }

    // Words

    /// Saves changes and reads those of the other program. Returns whether
    /// there were any of the latter.
    @discardableResult
    public func sync() -> Bool {
        call(Request(do: "sync"), as: Sync.self)?.changed ?? false
    }

    public var words: Words {
        call(Request(do: "words"), as: WordsReply.self)?.words ?? Words()
    }

    public func convert(_ text: String) -> String {
        call(TextRequest(do: "convert", text: text), as: TextReply.self)?.text ?? text
    }

    public func replace(_ term: String, with word: String) {
        _ = call(ReplaceRequest(term: term, word: word), as: Ok.self)
    }

    public func removeReplacement(_ term: String) {
        _ = call(TermRequest(term: term), as: Ok.self)
    }

    public func forget(_ word: String) {
        _ = call(ForgetRequest(word: word), as: Ok.self)
    }

    public func forgetAll() {
        _ = call(Request(do: "forget_all"), as: Ok.self)
    }

    public func export() -> String {
        call(Request(do: "export"), as: TextReply.self)?.text ?? ""
    }

    public func importWords(_ text: String) -> ImportResult {
        call(TextRequest(do: "import", text: text), as: ImportResult.self) ?? ImportResult(ok: false)
    }

    // Calls

    private func key(_ request: some Encodable) -> KeyResult {
        call(request, as: KeyResult.self) ?? KeyResult()
    }

    private func call<Reply: Decodable>(_ request: some Encodable, as: Reply.Type) -> Reply? {
        guard let raw, let json = try? JSONEncoder().encode(request) else { return nil }
        guard let reply = String(decoding: json, as: UTF8.self).withCString({ shuvro_call(raw, $0) }) else {
            return nil
        }
        defer { shuvro_release(reply) }
        return try? JSONDecoder().decode(Reply.self, from: Data(bytes: reply, count: strlen(reply)))
    }
}

private struct Request: Encodable {
    var `do`: String
    var session: UInt64 = 0
}

private struct TextRequest: Encodable {
    var `do`: String
    var session: UInt64 = 0
    var text: String
}

private struct TabRequest: Encodable {
    var `do` = "tab"
    var session: UInt64
    var back: Bool
}

private struct BackspaceRequest: Encodable {
    var `do` = "backspace"
    var session: UInt64
    var whole_word: Bool
}

private struct StepRequest: Encodable {
    var `do` = "step"
    var session: UInt64
    var by: Int
}

private struct PickRequest: Encodable {
    var `do` = "pick"
    var session: UInt64
    var index: Int
}

private struct SettingsRequest: Encodable {
    var `do` = "settings"
    var settings: TypingSettings
}

private struct ReplaceRequest: Encodable {
    var `do` = "replace"
    var term: String
    var word: String
}

private struct TermRequest: Encodable {
    var `do` = "remove_replacement"
    var term: String
}

private struct ForgetRequest: Encodable {
    var `do` = "forget"
    var word: String
}

private struct Ok: Decodable { var ok: Bool }
private struct Sync: Decodable { var ok: Bool; var changed: Bool? }
private struct TextReply: Decodable { var text: String }
private struct WordsReply: Decodable { var words: Words }
