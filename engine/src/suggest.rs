// The contents of this file are subject to the Mozilla Public License Version
// 1.1 (the "License"); you may not use this file except in compliance with the
// License. You may obtain a copy of the License at http://www.mozilla.org/MPL/
//
// Software distributed under the License is distributed on an "AS IS" basis,
// WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
// the specific language governing rights and limitations under the License.
//
// The Original Code is iAvro (https://github.com/torifat/iAvro).
// The Initial Developer of the Original Code is OmicronLab.
// Portions created by the Initial Developer are Copyright (C) 2012
// OmicronLab. All Rights Reserved.
// Contributor(s): Rifat Nabi, Mehdi Hasan, Md Mobashir Rahman (Rust port, 2026).

//! Candidate lists for a typed term.

use crate::lexicon::Lexicon;
use crate::translit::{Translit, fix};
use crate::typo;
use std::collections::HashMap;
use std::rc::Rc;

const CACHE_LIMIT: usize = 2000;

/// What the user has taught the keyboard.
pub trait Memory {
    /// The word last chosen for a term.
    fn choice(&self, term: &str) -> Option<&str>;
    /// How often a word has been committed.
    fn count(&self, word: &str) -> u64;
    /// The user's own replacement. An empty one hides a built-in entry.
    fn replacement(&self, term: &str) -> Option<&str>;
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct List {
    pub words: Vec<String>,
    /// The word to offer first, when one has been learned for this term.
    pub learned: Option<String>,
    /// Suffixed words with the base term and base word they came from.
    pub bases: HashMap<String, (String, String)>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Sources {
    pub dictionary: bool,
    pub autocorrect: bool,
}

pub struct Suggester {
    pub lexicon: Lexicon,
    pub translit: Translit,
    autocorrect: HashMap<&'static str, &'static str>,
    suffixes: HashMap<&'static str, &'static str>,
    cache: HashMap<String, Rc<Vec<String>>>,
    cached_for: Option<Sources>,
}

impl Default for Suggester {
    fn default() -> Self {
        let pairs = |text: &'static str| text.lines().filter_map(|l| l.split_once('\t')).collect();
        Suggester {
            lexicon: Lexicon::default(),
            translit: Translit::default(),
            autocorrect: pairs(include_str!("../data/autocorrect.tsv")),
            suffixes: pairs(include_str!("../data/suffixes.tsv")),
            cache: HashMap::new(),
            cached_for: None,
        }
    }
}

impl Suggester {
    /// Must be called when the user's replacements change.
    pub fn forget_cached(&mut self) {
        self.cache.clear();
    }

    pub fn built_in_replacements(&self) -> impl Iterator<Item = (&str, &str)> {
        self.autocorrect.iter().map(|(k, v)| (*k, *v))
    }

    pub fn replacement(&self, term: &str, memory: &dyn Memory) -> Option<String> {
        let key = fix(term);
        match memory.replacement(&key) {
            Some("") => None,
            Some(own) => Some(own.to_owned()),
            None => self.autocorrect.get(key.as_str()).map(|v| (*v).to_owned()),
        }
    }

    /// The replacement and dictionary words for a term, closest first.
    fn words(&mut self, term: &str, sources: Sources, memory: &dyn Memory) -> Rc<Vec<String>> {
        if self.cached_for != Some(sources) || self.cache.len() > CACHE_LIMIT {
            self.cache.clear();
            self.cached_for = Some(sources);
        }
        if let Some(hit) = self.cache.get(term) {
            return hit.clone();
        }
        let mut words = Vec::new();
        if sources.dictionary {
            let exact = self.translit.convert(term);
            words = self.lexicon.find(term);
            words.sort_by_cached_key(|w| (typo::distance(&exact, w), decomposed(w)));
        }
        if sources.autocorrect
            && let Some(own) = self.replacement(term, memory)
            && !words.contains(&own)
        {
            words.insert(0, own);
        }
        let words = Rc::new(words);
        self.cache.insert(term.to_owned(), words.clone());
        words
    }

    pub fn list(&mut self, term: &str, sources: Sources, memory: &dyn Memory) -> List {
        let mut list = List::default();
        if term.is_empty() {
            return list;
        }
        list.words = self.words(term, sources, memory).to_vec();
        list.learned = memory.choice(term).filter(|w| !w.is_empty()).map(str::to_owned);
        if sources.dictionary {
            self.add_suffixed(term, sources, memory, &mut list);
        }
        if let Some(spelled) = spell_out(term)
            && !list.words.contains(&spelled)
        {
            list.words.push(spelled);
        }
        let exact = self.translit.convert(term);
        if !list.words.contains(&exact) {
            list.words.push(exact);
        }
        promote(&mut list, memory);
        list
    }

    /// Words made of a shorter term's words plus a suffix: boi + er.
    fn add_suffixed(&mut self, term: &str, sources: Sources, memory: &dyn Memory, list: &mut List) {
        let mut implied = false;
        let cuts: Vec<usize> = term.char_indices().map(|(i, _)| i).skip(1).collect();
        for cut in cuts.into_iter().rev() {
            let (base, rest) = term.split_at(cut);
            let Some(&suffix) = self.suffixes.get(rest.to_lowercase().as_str()) else { continue };
            let chosen = if implied { None } else { memory.choice(base) };
            for item in self.words(base, sources, memory).iter() {
                if item.is_empty() || item == base {
                    continue;
                }
                let word = attach(item, suffix);
                list.bases.insert(word.clone(), (base.to_owned(), item.clone()));
                if list.words.contains(&word) {
                    continue;
                }
                // Choosing a base word carries over to its suffixed forms.
                if !implied && chosen == Some(item) {
                    list.learned.get_or_insert_with(|| word.clone());
                    implied = true;
                }
                list.words.push(word);
            }
        }
    }
}

/// Alphabetical order treats য় as য with a dot, right after য.
fn decomposed(word: &str) -> String {
    let mut out = String::with_capacity(word.len() + 6);
    for c in word.chars() {
        match c {
            '\u{09dc}' => out.push_str("\u{09a1}\u{09bc}"),
            '\u{09dd}' => out.push_str("\u{09a2}\u{09bc}"),
            '\u{09df}' => out.push_str("\u{09af}\u{09bc}"),
            '\u{09cb}' => out.push_str("\u{09c7}\u{09be}"),
            '\u{09cc}' => out.push_str("\u{09c7}\u{09d7}"),
            _ => out.push(c),
        }
    }
    out
}

fn attach(word: &str, suffix: &str) -> String {
    let (Some(end), Some(start)) = (word.chars().next_back(), suffix.chars().next()) else {
        return format!("{word}{suffix}");
    };
    let stem = &word[..word.len() - end.len_utf8()];
    match end {
        _ if is_vowel(end) && is_kar(start) => format!("{word}\u{09df}{suffix}"),
        '\u{09ce}' => format!("{stem}\u{09a4}{suffix}"),
        '\u{0982}' => format!("{stem}\u{0999}{suffix}"),
        _ => format!("{word}{suffix}"),
    }
}

fn is_kar(c: char) -> bool {
    "\u{09be}\u{09bf}\u{09c0}\u{09c1}\u{09c2}\u{09c3}\u{09c7}\u{09c8}\u{09cb}\u{09cc}\u{09c4}".contains(c)
}

fn is_vowel(c: char) -> bool {
    ('\u{0985}'..='\u{098c}').contains(&c)
        || "\u{098f}\u{0990}\u{0993}\u{0994}\u{09e1}".contains(c)
        || (is_kar(c) && c != '\u{09c4}')
}

/// Moves the learned word to the front and orders the rest by how often the
/// user has committed each. Terms with nothing learned are left alone.
fn promote(list: &mut List, memory: &dyn Memory) {
    let Some(at) = list.learned.as_ref().and_then(|l| list.words.iter().position(|w| w == l)) else {
        return;
    };
    let head = list.words.remove(at);
    list.words.sort_by_key(|w| std::cmp::Reverse(memory.count(w)));
    list.words.insert(0, head);
}

/// All-caps input also offers the letters spelled out: ABC is এবিসি.
fn spell_out(term: &str) -> Option<String> {
    if term.chars().any(char::is_lowercase) || !term.chars().any(char::is_uppercase) {
        return None;
    }
    const NAMES: [&str; 26] = [
        "এ",
        "বি",
        "সি",
        "ডি",
        "ই",
        "এফ",
        "জি",
        "এইচ",
        "আই",
        "জে",
        "কে",
        "এল",
        "এম",
        "এন",
        "ও",
        "পি",
        "কিউ",
        "আর",
        "এস",
        "টি",
        "ইউ",
        "ভি",
        "ডব্লিউ",
        "এক্স",
        "ওয়াই",
        "জেড",
    ];
    let mut out = String::new();
    for c in term.chars() {
        match c {
            'A'..='Z' => out.push_str(NAMES[c as usize - 'A' as usize]),
            '0'..='9' => out.extend(char::from_u32('০' as u32 + (c as u32 - '0' as u32))),
            _ => out.push(c),
        }
    }
    Some(out)
}
