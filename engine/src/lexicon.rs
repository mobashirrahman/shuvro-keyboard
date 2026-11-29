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

//! The word index and the search over it.

use crate::pattern::{DEAD, Patterns, Query};
use crate::{symbol, tables, typo};
use fst::raw::{Fst, Node, Output};

static WORDS: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words.fst"));

/// A term with this many matches is trusted as typed. With fewer it is either
/// a typo or an unusual spelling, so a cheap correction is looked up as well.
const ENOUGH: usize = 3;

pub struct Lexicon {
    index: Option<Fst<&'static [u8]>>,
    patterns: Patterns,
}

impl Default for Lexicon {
    fn default() -> Self {
        Lexicon { index: Fst::new(WORDS).ok(), patterns: Patterns::default() }
    }
}

impl Lexicon {
    /// Words `term` could mean, including those a simple typo fix finds.
    pub fn find(&self, term: &str) -> Vec<String> {
        let mut found = self.search(term);
        if found.len() < ENOUGH
            && let Some(fixed) = typo::correction(term)
        {
            for word in self.search(&fixed) {
                if !found.contains(&word) {
                    found.push(word);
                }
            }
        }
        found
    }

    fn search(&self, term: &str) -> Vec<String> {
        let (Some(index), Some(initial)) = (&self.index, term.chars().next()) else {
            return Vec::new();
        };
        let mut walk = Walk {
            index,
            query: self.patterns.query(term),
            tables: tables_for(initial.to_ascii_lowercase()),
            path: Vec::new(),
            found: Vec::new(),
        };
        walk.visit(index.root(), 0, Output::zero());
        walk.found
    }

    pub fn contains(&self, word: &str) -> bool {
        let key: Option<Vec<u8>> = word.chars().map(symbol::encode).collect();
        self.index.as_ref().zip(key).is_some_and(|(index, key)| index.get(key).is_some())
    }
}

struct Walk<'a> {
    index: &'a Fst<&'static [u8]>,
    query: Query,
    tables: u64,
    path: Vec<u8>,
    found: Vec<String>,
}

impl Walk<'_> {
    fn visit(&mut self, node: Node<'_>, state: u32, out: Output) {
        if node.is_final()
            && self.query.accepts(state)
            && out.cat(node.final_output()).value() & self.tables != 0
        {
            self.found.push(self.path.iter().map(|b| symbol::decode(*b)).collect());
        }
        for t in node.transitions() {
            let next = self.query.step(state, t.inp);
            if next != DEAD {
                self.path.push(t.inp);
                self.visit(self.index.node(t.addr), next, out.cat(t.out));
                self.path.pop();
            }
        }
    }
}

/// Which word groups a term starting with `initial` is searched in.
fn tables_for(initial: char) -> u64 {
    let names: &[&str] = match initial {
        'a' => &["a", "aa", "e", "oi", "o", "nya", "y"],
        'b' => &["b", "bh"],
        'c' => &["c", "ch", "k"],
        'd' => &["d", "dh", "dd", "ddh"],
        'e' => &["i", "ii", "e", "y"],
        'f' => &["ph"],
        'g' => &["g", "gh", "j"],
        'h' => &["h"],
        'i' => &["i", "ii", "y"],
        'j' => &["j", "jh", "z"],
        'k' => &["k", "kh"],
        'l' => &["l"],
        'm' => &["h", "m"],
        'n' => &["n", "nya", "nga", "nn"],
        'o' => &["a", "u", "uu", "oi", "o", "ou", "y"],
        'p' => &["p", "ph"],
        'q' => &["k"],
        'r' => &["rri", "h", "r", "rr", "rrh"],
        's' => &["s", "sh", "ss"],
        't' => &["t", "th", "tt", "tth", "khandatta"],
        'u' => &["u", "uu", "y"],
        'v' => &["bh"],
        'w' => &["o"],
        'x' => &["e", "k"],
        'y' => &["i", "y"],
        'z' => &["h", "j", "jh", "z"],
        _ => &[],
    };
    tables::mask(names) | tables::mask(&["extra"])
}
