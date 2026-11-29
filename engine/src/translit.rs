// SPDX-License-Identifier: MPL-2.0

//! Letter by letter conversion from roman to Bangla.

use okkhor::parser::Parser;

pub struct Translit(Parser);

impl Default for Translit {
    fn default() -> Self {
        Translit(Parser::new_phonetic())
    }
}

/// Letters whose capital means something else. Others are lowercased.
const CASE_MATTERS: &str = "oiudgjnrstyzh";

/// Normalises a term so that equal sounding spellings look up the same entry.
pub fn fix(term: &str) -> String {
    let small = |c: char| c.to_ascii_lowercase();
    term.chars().map(|c| if CASE_MATTERS.contains(small(c)) { c } else { small(c) }).collect()
}

impl Translit {
    pub fn convert(&self, text: &str) -> String {
        match text {
            "H" => "ঃ".to_owned(),
            "TH" => "ৎ".to_owned(),
            _ if text.is_ascii() => self.ascii(text),
            _ => {
                // The converter only accepts ASCII; the rest stays as it is.
                let mut out = String::with_capacity(text.len() * 3);
                for run in runs(text) {
                    if run.is_ascii() { out.push_str(&self.ascii(run)) } else { out.push_str(run) }
                }
                out
            }
        }
    }

    fn ascii(&self, text: &str) -> String {
        if text.contains(['H', 'q', ':']) { self.0.convert(&expand(text)) } else { self.0.convert(text) }
    }
}

/// Splits text where it changes between ASCII and other characters.
fn runs(text: &str) -> impl Iterator<Item = &str> {
    let mut rest = text;
    std::iter::from_fn(move || {
        let ascii = rest.chars().next()?.is_ascii();
        let end = rest.find(|c: char| c.is_ascii() != ascii).unwrap_or(rest.len());
        let (run, after) = rest.split_at(end);
        rest = after;
        Some(run)
    })
}

/// Rewrites three shorthands: `TH` for ৎ, `H` for ঃ and `qq` for ঁ, and keeps
/// the colon of a time. The first two never start a syllable, so before a vowel, or at the start of a word,
/// they keep their plain meaning: `Hasan` is হাসান.
fn expand(text: &str) -> String {
    let chars: Vec<char> = text.chars().collect();
    let letter = |i: usize| chars.get(i).is_some_and(char::is_ascii_alphabetic);
    let vowel = |i: usize| chars.get(i).is_some_and(|c| "aeiouAEIOU".contains(*c));
    let mut out = String::with_capacity(text.len() + 4);
    let mut i = 0;
    while i < chars.len() {
        let closes = |end: usize| i > 0 && letter(i - 1) && !vowel(end);
        match (chars[i], chars.get(i + 1)) {
            ('T', Some('H')) if closes(i + 2) => {
                out.push_str("t``");
                i += 2;
            }
            ('q', Some('q')) => {
                out.push('^');
                i += 2;
            }
            ('H', _) if closes(i + 1) => {
                out.push(':');
                i += 1;
            }
            (':', Some(next)) if next.is_ascii_digit() && i > 0 && chars[i - 1].is_ascii_digit() => {
                out.push_str(":`"); // a time, 10:30
                i += 1;
            }
            (c, _) => {
                out.push(c);
                i += 1;
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shorthands() {
        let t = Translit::default();
        for (typed, bangla) in [
            ("H", "ঃ"),
            ("TH", "ৎ"),
            ("qq", "ঁ"),
            ("duHkho", "দুঃখ"),
            ("kaH", "কাঃ"),
            ("bidyuTH", "বিদ্যুৎ"),
            ("caqqd", "চাঁদ"),
            ("haqqsi", "হাঁসি"),
        ] {
            assert_eq!(t.convert(typed), bangla, "{typed}");
        }
    }

    #[test]
    fn other_scripts_pass_through() {
        let t = Translit::default();
        assert_eq!(t.convert("é"), "é");
        assert_eq!(t.convert("ক"), "ক");
        assert_eq!(t.convert("ami🙂tumi"), "আমি🙂তুমি");
    }

    #[test]
    fn a_word_never_starts_with_visarga_or_khanda_ta() {
        let t = Translit::default();
        assert_eq!(t.convert("Hasan"), "হাসান");
        assert!(!t.convert("kHa").contains('ঃ'));
        assert!(!t.convert("THa").contains('ৎ'));
    }

    #[test]
    fn fix_keeps_meaningful_capitals() {
        assert_eq!(fix("BaNGlaH"), "baNGlaH");
        assert_eq!(fix("KOTHA"), "kOTHa");
    }
}
