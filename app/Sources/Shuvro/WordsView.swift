// SPDX-License-Identifier: MPL-2.0
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct WordsView: View {
    private enum Kind: String, CaseIterable {
        case replacements = "Replacements"
        case learned = "Learned"
    }

    private struct Row: Identifiable {
        var id: String
        var value: String
        var count = 0
    }

    @Environment(AppModel.self) private var model
    @State private var kind = Kind.replacements
    @State private var search = ""
    @State private var selection: Set<String> = []
    @State private var term = ""
    @State private var word = ""
    @State private var forgetting = false
    @State private var message: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $kind) {
                ForEach(Kind.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(12)
            table
            if kind == .replacements { addBar }
        }
        .searchable(text: $search, prompt: "Search")
        .onChange(of: kind) { selection = [] }
        .toolbar {
            Menu("More", systemImage: "ellipsis") {
                Button("Import…", systemImage: "square.and.arrow.down", action: importWords)
                Button("Export…", systemImage: "square.and.arrow.up", action: exportWords)
                Divider()
                Button("Forget All Learned Words…", systemImage: "trash", role: .destructive) { forgetting = true }
                    .disabled(model.words.counts.isEmpty && model.words.choices.isEmpty)
            }
        }
        .confirmationDialog("Forget every learned word?", isPresented: $forgetting) {
            Button("Forget All", role: .destructive) { model.edit { $0.forgetAll() } }
        } message: {
            Text("Your replacements are kept. This cannot be undone.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        }
    }

    private var rows: [Row] {
        let all: [Row] = switch kind {
        case .replacements:
            model.words.replacements.map { Row(id: $0.key, value: $0.value) }.sorted { $0.id < $1.id }
        case .learned:
            model.words.counts.map { Row(id: $0.key, value: "\($0.value)", count: $0.value) }
                .sorted { ($1.count, $0.id) < ($0.count, $1.id) }
        }
        guard !search.isEmpty else { return all }
        return all.filter { $0.id.localizedCaseInsensitiveContains(search) || $0.value.contains(search) }
    }

    @ViewBuilder private var table: some View {
        let rows = rows
        Table(rows, selection: $selection) {
            TableColumn(kind == .replacements ? "When you type" : "Word", value: \.id)
            TableColumn(kind == .replacements ? "Offer" : "Times used") { row in
                Text(row.value.isEmpty ? "Nothing" : row.value)
                    .foregroundStyle(row.value.isEmpty ? .secondary : .primary)
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty {
                Button("Delete", role: .destructive) { delete(ids) }
            }
        }
        .onDeleteCommand { delete(selection) }
        .overlay {
            if rows.isEmpty, search.isEmpty {
                ContentUnavailableView(
                    kind == .replacements ? "No replacements yet" : "Nothing learned yet",
                    systemImage: "character.book.closed",
                    description: Text(kind == .replacements
                        ? "Add one below. They come before the built-in ones."
                        : "The words you choose while typing appear here."))
            } else if rows.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private var addBar: some View {
        HStack(spacing: 10) {
            TextField("When you type", text: $term).autocorrectionDisabled()
            TextField("Offer", text: $word).onSubmit(add)
            Button("Add", action: add)
                .buttonStyle(.glassProminent)
                .disabled(!canAdd)
        }
        .textFieldStyle(.roundedBorder)
        .padding(12)
    }

    private var canAdd: Bool {
        let clean = term.trimmingCharacters(in: .whitespaces)
        return !clean.isEmpty && !clean.contains(" ") && !word.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func add() {
        guard canAdd else { return }
        model.replace(term, with: word)
        (term, word) = ("", "")
    }

    private func delete(_ ids: Set<String>) {
        model.edit { engine in
            for id in ids {
                kind == .replacements ? engine.removeReplacement(id) : engine.forget(id)
            }
        }
        selection = []
    }

    private func importWords() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .tabSeparatedText]
        panel.message = "Choose a file of words to add to yours."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let result = model.importWords(from: url)
        message = result?.ok == true
            ? "Added \(result?.replacements ?? 0) replacements and \(result?.learned ?? 0) learned words."
            : "No words were found in that file, so nothing was changed."
    }

    private func exportWords() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Shuvro Words.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.export().write(to: url, atomically: true, encoding: .utf8)
        } catch {
            model.problem = "The words could not be saved. \(error.localizedDescription)"
        }
    }
}
