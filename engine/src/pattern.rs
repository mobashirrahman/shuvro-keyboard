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

//! Turns a typed roman term into a query over Bangla words.
//!
//! Each roman chunk stands for every Bangla spelling it could mean. Those
//! spellings are compiled once into small position automata; a query is the
//! chunks chained together.

use crate::symbol::{self, SYMBOLS};
use std::collections::HashMap;
use std::sync::OnceLock;

/// Optional marks that may follow any chunk.
const TAIL: &str = "(্[যবম])?(্?)([ঃঁ]?)";
const METACHARACTERS: &str = "|()[]{}^$*+?.~!@#%&-_='\";<>/\\,:`";

/// A position automaton: every state is one character position.
#[derive(Default, Clone)]
pub struct Fragment {
    classes: Vec<Vec<u8>>,
    first: Vec<u32>,
    last: Vec<u32>,
    follow: Vec<Vec<u32>>,
    nullable: bool,
}

#[derive(Default)]
struct Part {
    first: Vec<u32>,
    last: Vec<u32>,
    nullable: bool,
}

struct Compiler<'a> {
    chars: std::iter::Peekable<std::str::Chars<'a>>,
    out: Fragment,
}

impl Compiler<'_> {
    fn alternatives(&mut self) -> Part {
        let mut part = self.sequence();
        while self.chars.next_if_eq(&'|').is_some() {
            let other = self.sequence();
            part.first.extend(other.first);
            part.last.extend(other.last);
            part.nullable |= other.nullable;
        }
        part
    }

    fn sequence(&mut self) -> Part {
        let mut part = Part { nullable: true, ..Part::default() };
        while let Some(&c) = self.chars.peek() {
            if c == '|' || c == ')' {
                break;
            }
            let next = self.item();
            self.out.join(&mut part, next);
        }
        part
    }

    fn item(&mut self) -> Part {
        let mut part = match self.chars.next() {
            Some('(') => {
                let inner = self.alternatives();
                self.chars.next_if_eq(&')');
                inner
            }
            Some('[') => {
                let mut class = Vec::new();
                for c in self.chars.by_ref().take_while(|c| *c != ']') {
                    class.extend(symbol::encode(c));
                }
                self.position(class)
            }
            Some(c) => self.position(symbol::encode(c).into_iter().collect()),
            None => Part::default(),
        };
        if self.chars.next_if_eq(&'?').is_some() {
            part.nullable = true;
        }
        part
    }

    fn position(&mut self, class: Vec<u8>) -> Part {
        let id = self.out.classes.len() as u32;
        self.out.classes.push(class);
        self.out.follow.push(Vec::new());
        Part { first: vec![id], last: vec![id], nullable: false }
    }
}

impl Fragment {
    fn compile(pattern: &str) -> Fragment {
        let mut compiler = Compiler { chars: pattern.chars().peekable(), out: Fragment::default() };
        let part = compiler.alternatives();
        let mut out = compiler.out;
        (out.first, out.last, out.nullable) = (part.first, part.last, part.nullable);
        out
    }

    fn literal(c: char) -> Fragment {
        Fragment {
            classes: vec![symbol::encode(c).into_iter().collect()],
            first: vec![0],
            last: vec![0],
            follow: vec![vec![]],
            nullable: false,
        }
    }

    fn join(&mut self, left: &mut Part, right: Part) {
        for &l in &left.last {
            self.follow[l as usize].extend(&right.first);
        }
        if left.nullable {
            left.first.extend(&right.first);
        }
        if right.nullable {
            left.last.extend(right.last);
        } else {
            left.last = right.last;
        }
        left.nullable &= right.nullable;
    }
}

struct Pattern {
    replace: &'static str,
    initial: &'static str,
    compiled: OnceLock<Fragment>,
    compiled_initial: OnceLock<Fragment>,
}

impl Pattern {
    fn fragment(&self, at_start: bool) -> &Fragment {
        if at_start && !self.initial.is_empty() {
            self.compiled_initial.get_or_init(|| Fragment::compile(&format!("{}{TAIL}", self.initial)))
        } else {
            self.compiled.get_or_init(|| Fragment::compile(&format!("{}{TAIL}", self.replace)))
        }
    }
}

pub struct Patterns {
    table: HashMap<&'static str, Pattern>,
    longest: usize,
}

impl Default for Patterns {
    fn default() -> Self {
        let mut table = HashMap::new();
        for line in include_str!("../data/patterns.tsv").lines() {
            let mut cells = line.split('\t');
            let (Some(find), Some(replace)) = (cells.next(), cells.next()) else { continue };
            let initial = cells.next().unwrap_or("");
            let (compiled, compiled_initial) = (OnceLock::new(), OnceLock::new());
            table.insert(find, Pattern { replace, initial, compiled, compiled_initial });
        }
        let longest = table.keys().map(|k| k.len()).max().unwrap_or(0);
        Patterns { table, longest }
    }
}

impl Patterns {
    pub fn query(&self, term: &str) -> Query {
        // Characters with a meaning in patterns never match a word.
        let fixed: Vec<char> =
            term.chars().map(|c| c.to_ascii_lowercase()).filter(|c| !METACHARACTERS.contains(*c)).collect();
        let mut query = Query::default();
        let mut at = 0;
        'next: while at < fixed.len() {
            for len in (1..=self.longest.min(fixed.len() - at)).rev() {
                let chunk: String = fixed[at..at + len].iter().collect();
                if let Some(pattern) = self.table.get(chunk.as_str()) {
                    let at_start = at == 0 || !fixed[at - 1].is_ascii_lowercase();
                    query.push(pattern.fragment(at_start));
                    at += len;
                    continue 'next;
                }
            }
            query.push(&Fragment::literal(fixed[at]));
            at += 1;
        }
        query.finish();
        query
    }
}

/// State sets are bit sets over positions; bit 0 of `accept` style data lives
/// in `last`. Sets are turned into numbered states on demand, so walking the
/// word index is a table lookup per character once a state has been seen.
#[derive(Default)]
pub struct Query {
    classes: Vec<Vec<u8>>,
    follow: Vec<Vec<u32>>,
    first: Vec<u32>,
    last: Vec<u32>,
    nullable: bool,
    started: bool,

    blocks: usize,
    matching: Vec<Vec<u64>>,
    accepting: Vec<u64>,
    states: Vec<State>,
    known: HashMap<Vec<u64>, u32>,
}

struct State {
    set: Vec<u64>,
    accepts: bool,
    next: Vec<u32>,
}

const UNSEEN: u32 = u32::MAX;
pub const DEAD: u32 = u32::MAX - 1;

impl Query {
    fn push(&mut self, f: &Fragment) {
        let base = self.classes.len() as u32;
        let shift = |v: &Vec<u32>| v.iter().map(|p| p + base).collect::<Vec<_>>();
        self.classes.extend(f.classes.iter().cloned());
        self.follow.extend(f.follow.iter().map(shift));
        let first = shift(&f.first);
        for &l in &self.last {
            self.follow[l as usize].extend(&first);
        }
        if !self.started {
            (self.started, self.nullable) = (true, true);
        }
        if self.nullable {
            self.first.extend(&first);
        }
        if f.nullable {
            self.last.extend(shift(&f.last));
        } else {
            self.last = shift(&f.last);
        }
        self.nullable &= f.nullable;
    }

    fn finish(&mut self) {
        let n = self.classes.len();
        self.blocks = n.div_ceil(64).max(1);
        self.matching = vec![Vec::new(); SYMBOLS];
        for (p, class) in self.classes.iter().enumerate() {
            for &s in class {
                let row = &mut self.matching[s as usize];
                if row.is_empty() {
                    *row = vec![0; self.blocks];
                }
                row[p / 64] |= 1 << (p % 64);
            }
        }
        self.accepting = self.bits(&self.last.clone());
        let mut start = self.bits(&self.first.clone());
        start.push(self.nullable as u64); // marks the start state apart
        self.states.push(State { set: start, accepts: false, next: vec![UNSEEN; SYMBOLS] });
    }

    fn bits(&self, positions: &[u32]) -> Vec<u64> {
        let mut set = vec![0; self.blocks];
        for &p in positions {
            set[p as usize / 64] |= 1 << (p % 64);
        }
        set
    }

    /// State 0 is the start. A state's set holds the positions that may come
    /// next (start) or the positions just matched (all others).
    pub fn step(&mut self, state: u32, symbol: u8) -> u32 {
        let seen = self.states[state as usize].next[symbol as usize];
        if seen != UNSEEN {
            return seen;
        }
        let next = self.compute(state, symbol);
        self.states[state as usize].next[symbol as usize] = next;
        next
    }

    fn compute(&mut self, state: u32, symbol: u8) -> u32 {
        let row = &self.matching[symbol as usize];
        if row.is_empty() {
            return DEAD;
        }
        let mut set = vec![0u64; self.blocks];
        let from = &self.states[state as usize].set;
        if state == 0 {
            set.copy_from_slice(&from[..self.blocks]);
        } else {
            for (b, &word) in from.iter().enumerate() {
                let mut word = word;
                while word != 0 {
                    let p = b * 64 + word.trailing_zeros() as usize;
                    for &f in &self.follow[p] {
                        set[f as usize / 64] |= 1 << (f % 64);
                    }
                    word &= word - 1;
                }
            }
        }
        for (s, m) in set.iter_mut().zip(row) {
            *s &= m;
        }
        if set.iter().all(|w| *w == 0) {
            return DEAD;
        }
        if let Some(&id) = self.known.get(&set) {
            return id;
        }
        let id = self.states.len() as u32;
        let accepts = set.iter().zip(&self.accepting).any(|(a, b)| a & b != 0);
        self.known.insert(set.clone(), id);
        self.states.push(State { set, accepts, next: vec![UNSEEN; SYMBOLS] });
        id
    }

    pub fn accepts(&self, state: u32) -> bool {
        self.states[state as usize].accepts
    }
}
