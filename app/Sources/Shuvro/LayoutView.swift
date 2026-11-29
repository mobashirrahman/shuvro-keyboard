// SPDX-License-Identifier: MPL-2.0
import SwiftUI

/// What to type for each letter. Only the keys are listed: the letters come
/// from the engine, so the guide is always right.
struct LayoutView: View {
    private struct Group: Identifiable {
        var id: String
        var keys: [String]
    }

    private static let groups = [
        Group(id: "Vowels", keys: "o a i I u U rri e OI O OU".split(separator: " ").map(String.init)),
        Group(id: "Vowel signs, after a consonant", keys: "ka ki kI ku kU krri ke kOI kO kOU".split(separator: " ").map(String.init)),
        Group(
            id: "Consonants",
            keys: "k kh g gh Ng c ch j jh NG T Th D Dh N t th d dh n p ph b bh m z r l sh S s h R Rh y".split(separator: " ").map(String.init)),
        Group(id: "Signs", keys: ["t``", "ng", ":", "^", "k,,", "$", ".", ".`"]),
        Group(
            id: "Joined letters",
            keys: "kk kt kr kl kw kSh ks gdh Nk Ngg cch jj jNG NGc NGj TT NT ND tt tth tm tr dd ddh dw nt nth nd ndh pr pl bd br mp mb lp lk shc shr ST Sp Sk st sth sn sp sm hm hn".split(separator: " ").map(String.init)),
        Group(id: "Numbers", keys: (0...9).map(String.init)),
    ]

    @Environment(AppModel.self) private var model
    @State private var search = ""

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 10)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                ForEach(Self.groups) { group in
                    let cells = cells(of: group)
                    if !cells.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.id).font(.headline)
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(cells, id: \.keys) { cell(bangla: $0.bangla, keys: $0.keys) }
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .searchable(text: $search, prompt: "Bangla letter or keys")
    }

    private func cells(of group: Group) -> [(keys: String, bangla: String)] {
        group.keys
            .map { ($0, model.practice.convert($0)) }
            .filter { search.isEmpty || $0.0.hasPrefix(search) || $0.1.contains(search) }
    }

    private func cell(bangla: String, keys: String) -> some View {
        VStack(spacing: 4) {
            Text(bangla).font(.system(size: 28)).frame(height: 42)
            Text(keys).font(.callout.monospaced()).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(bangla), type \(keys)")
    }
}
