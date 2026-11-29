// SPDX-License-Identifier: MPL-2.0
//! Compares the engine with recorded output of the engine it replaces.

use shuvro_engine::suggest::{Memory, Sources, Suggester};
use shuvro_engine::translit::Translit;

struct Blank;

impl Memory for Blank {
    fn choice(&self, _: &str) -> Option<&str> {
        None
    }
    fn count(&self, _: &str) -> u64 {
        0
    }
    fn replacement(&self, _: &str) -> Option<&str> {
        None
    }
}

#[test]
fn candidate_lists_match_the_recording() {
    let mut s = Suggester::default();
    let sources = Sources { dictionary: true, autocorrect: true };
    let (mut total, mut wrong) = (0, Vec::new());
    for line in include_str!("golden.tsv").lines() {
        let cells: Vec<&str> = line.split('\t').collect();
        let (term, exact, words) = (cells[0], cells[1], cells[2]);
        total += 1;
        if s.translit.convert(term) != exact {
            wrong.push(format!("{term}: converts to {} not {exact}", s.translit.convert(term)));
        }
        let got = s.list(term, sources, &Blank).words.join("|");
        if got != words {
            wrong.push(format!("{term}: {got}\n      expected {words}"));
        }
    }
    assert!(total > 5000);
    assert!(
        wrong.is_empty(),
        "{} of {total} differ:\n{}",
        wrong.len(),
        wrong.iter().take(25).cloned().collect::<Vec<_>>().join("\n")
    );
}

#[test]
fn punctuation_matches_the_recording() {
    let t = Translit::default();
    let wrong: Vec<String> = include_str!("punctuation.tsv")
        .lines()
        .filter_map(|l| l.split_once('\t'))
        .filter(|(typed, expected)| t.convert(typed) != *expected)
        .map(|(typed, expected)| format!("{typed}: {:?} not {expected:?}", t.convert(typed)))
        .collect();
    assert!(wrong.is_empty(), "{wrong:#?}");
}
