// SPDX-License-Identifier: MPL-2.0

//! Export and import of the user's words as a text file.

use crate::store::{Store, Words};

pub fn export(words: &Words) -> String {
    let mut out = String::from(
        "# Shuvro Keyboard words\n\
         # Format: kind<TAB>key<TAB>value\n\
         #   autocorrect<TAB>roman-term<TAB>replacement\n\
         #   learned<TAB>word<TAB>times-committed\n\
         #   choice<TAB>roman-term<TAB>word\n\
         # Lines starting with # are comments.\n",
    );
    let mut row = |kind: &str, key: &str, value: &str| {
        if !key.is_empty() && !value.is_empty() {
            let clean = |s: &str| s.replace(['\t', '\n', '\r'], " ");
            out.push_str(&format!("{kind}\t{}\t{}\n", clean(key), clean(value)));
        }
    };
    words.replacements.iter().for_each(|(k, v)| row("autocorrect", k, v));
    words.counts.iter().for_each(|(k, v)| row("learned", k, &v.to_string()));
    words.choices.iter().for_each(|(k, v)| row("choice", k, v));
    out
}

#[derive(Debug, Default, PartialEq)]
pub struct Imported {
    pub replacements: usize,
    pub learned: usize,
}

/// Adds the rows of a file to the store. Also reads plain "term value" lines.
/// `None` means the text has no usable row, and nothing was changed.
pub fn import(text: &str, store: &mut Store) -> Option<Imported> {
    let mut done = Imported::default();
    for line in text.lines().map(str::trim) {
        if line.is_empty() || line.starts_with('#') || line.starts_with("//") {
            continue;
        }
        let cells: Vec<&str> = line.splitn(3, '\t').map(str::trim).collect();
        match cells[..] {
            [_, "", _] | [_, _, ""] => {}
            ["autocorrect", term, word] => {
                store.replace(term, word);
                done.replacements += 1;
            }
            ["learned", word, n] => {
                if let Some(n) = n.parse().ok().filter(|n| *n > 0) {
                    store.add_count(word, n);
                    done.learned += 1;
                }
            }
            ["choice", term, word] => {
                store.choose(term, word);
                done.learned += 1;
            }
            [_, _, _] => {}
            _ => {
                if let Some((term, word)) = line.split_once(char::is_whitespace)
                    && is_bangla(word)
                {
                    store.replace(term, word);
                    done.replacements += 1;
                }
            }
        }
    }
    (done != Imported::default()).then_some(done)
}

fn is_bangla(text: &str) -> bool {
    text.chars().any(|c| ('\u{0980}'..='\u{09ff}').contains(&c))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn export_then_import_gives_the_same_words() {
        let mut store = Store::default();
        store.replace("testx", "পরীক্ষা");
        store.add_count("আমি", 3);
        store.choose("kotha", "কোথা");
        let mut copy = Store::default();
        let done = import(&export(store.words()), &mut copy);
        assert_eq!(done, Some(Imported { replacements: 1, learned: 2 }));
        assert_eq!(copy.words(), store.words());
    }

    #[test]
    fn plain_two_column_files_work() {
        let mut store = Store::default();
        assert!(import("// old file\nami আমি\n", &mut store).is_some());
        assert_eq!(store.words().replacements["ami"], "আমি");
    }

    #[test]
    fn nonsense_is_refused() {
        let mut store = Store::default();
        for text in ["", "\u{89}PNG\r\n\u{1a}", "learned\tআমি\tmany\n", "two words\n"] {
            assert_eq!(import(text, &mut store), None, "{text:?}");
        }
        assert_eq!(store.words(), &Words::default());
    }
}
