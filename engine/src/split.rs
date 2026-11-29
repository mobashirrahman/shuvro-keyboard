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

//! Splits what was typed into leading marks, the word, and trailing marks.

const MARKS: &str = "-]\\~!@#&*()_=+[{}'\";<>/?|.,";

/// Length of the mark at the start of `text`, or 0. A mark may carry a
/// backtick, which makes it literal.
fn mark(text: &str) -> usize {
    if text.starts_with(":`") || text.starts_with(".`") {
        return 2;
    }
    match text.chars().next() {
        Some(c) if MARKS.contains(c) => 1,
        _ => 0,
    }
}

fn marks_only(mut text: &str) -> bool {
    while !text.is_empty() {
        match mark(text) {
            0 => return false,
            n => text = &text[n..],
        }
    }
    true
}

/// Two commas are the joiner sign and belong to the word.
pub fn split(text: &str) -> (&str, &str, &str) {
    let mut start = 0;
    let mut first_joiner = None;
    loop {
        if first_joiner.is_none() && text[start..].starts_with(",,") {
            first_joiner = Some(start);
        }
        match mark(&text[start..]) {
            0 => break,
            n => start += n,
        }
    }
    let start = first_joiner.unwrap_or(start);
    let rest = &text[start..];
    for (i, _) in rest.char_indices().chain([(rest.len(), ' ')]) {
        let mut end = i;
        while rest[end..].starts_with(",,") {
            end += 2;
        }
        if marks_only(&rest[end..]) {
            return (&text[..start], &rest[..end], &rest[end..]);
        }
    }
    (&text[..start], rest, "")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn marks_around_a_word() {
        for (text, parts) in [
            ("ami", ("", "ami", "")),
            ("\"ami\"", ("\"", "ami", "\"")),
            ("(kotha).", ("(", "kotha", ").")),
            ("3.14", ("", "3.14", "")),
            ("covid-19", ("", "covid-19", "")),
            ("ami.`", ("", "ami", ".`")),
            ("...", ("...", "", "")),
            ("k,,kha", ("", "k,,kha", "")),
            ("k,,", ("", "k,,", "")),
            (",,k", ("", ",,k", "")),
            (":)", ("", ":", ")")),
            ("", ("", "", "")),
            ("über!", ("", "über", "!")),
        ] {
            assert_eq!(split(text), parts, "{text}");
        }
    }
}
