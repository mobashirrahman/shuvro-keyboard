// SPDX-License-Identifier: MPL-2.0

use emojicon::{BengaliEmoji, Emojicon};

/// More than this would push the words the user wants off the list.
const MOST: usize = 3;

pub struct Emoji {
    english: Emojicon,
    bangla: BengaliEmoji,
}

impl Default for Emoji {
    fn default() -> Self {
        Emoji { english: Emojicon::new(), bangla: BengaliEmoji::new() }
    }
}

impl Emoji {
    /// Emoji named by the typed English word or by its closest Bangla word.
    pub fn find(&self, term: &str, word: &str) -> Vec<String> {
        let mut found: Vec<String> = Vec::new();
        let english = self.english.get_by_name(term).into_iter().flatten();
        let bangla = self.bangla.get(word).into_iter().flatten();
        for e in english.chain(bangla) {
            if found.len() < MOST && !found.iter().any(|f| f == e) {
                found.push(e.to_owned());
            }
        }
        found
    }

    pub fn emoticon(&self, typed: &str) -> Option<String> {
        self.english.get_by_emoticon(typed).map(str::to_owned)
    }
}
