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

//! What happens on each key: the text being composed, its candidates, and
//! what is committed to the document.

use crate::emoji::Emoji;
use crate::split::split;
use crate::store::Store;
use crate::suggest::{Sources, Suggester};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::PathBuf;

/// Candidates shown at a time, one for each number key.
pub const PAGE: usize = 9;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    /// Offer a list of words. Off means plain letter by letter typing.
    pub suggestions: bool,
    pub dictionary: bool,
    pub autocorrect: bool,
    /// Remember which word was chosen for what was typed.
    pub learn: bool,
    /// Offer the typed letters themselves as the last candidate.
    pub offer_english: bool,
    /// Start on the exact spelling instead of the closest dictionary word.
    pub prefer_exact: bool,
    /// Show Bangla, not the typed letters, while composing.
    pub inline_bangla: bool,
    pub number_keys: bool,
    pub tab_browses: bool,
    pub enter_adds_line: bool,
    pub pipe_is_dot: bool,
    pub smart_quotes: bool,
    pub emoji: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Settings {
            suggestions: true,
            dictionary: true,
            autocorrect: true,
            learn: true,
            offer_english: true,
            prefer_exact: false,
            inline_bangla: true,
            number_keys: true,
            tab_browses: false,
            enter_adds_line: false,
            pipe_is_dot: false,
            smart_quotes: false,
            emoji: false,
        }
    }
}

/// What the keyboard should show and do after a key.
#[derive(Debug, Default, Clone, PartialEq, Serialize)]
pub struct View {
    /// Whether the key was used. If not, the application gets it.
    pub handled: bool,
    /// Text to put in the document in place of the composition.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub commit: Option<String>,
    /// The composition, shown underlined in the document.
    pub text: String,
    pub candidates: Vec<String>,
    pub selected: usize,
    pub panel: bool,
    pub beep: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    Word,
    English,
    Emoji,
}

#[derive(Debug, Clone)]
struct Candidate {
    /// What is inserted: the word with the marks around it.
    text: String,
    word: String,
    kind: Kind,
}

#[derive(Debug, Default)]
struct Composition {
    buffer: String,
    prefix: String,
    term: String,
    suffix: String,
    candidates: Vec<Candidate>,
    selected: usize,
    learned: bool,
    bases: HashMap<String, (String, String)>,
    /// The last thing in the document is a word, so a quote closes.
    after_word: bool,
}

#[derive(Default)]
pub struct Engine {
    pub settings: Settings,
    pub store: Store,
    pub suggester: Suggester,
    emoji: Option<Emoji>,
    sessions: HashMap<u64, Composition>,
}

impl Engine {
    pub fn new(folder: Option<PathBuf>) -> Engine {
        Engine { store: Store::open(folder), ..Engine::default() }
    }

    /// Writes learned words and reads what the other program wrote.
    pub fn sync(&mut self) -> std::io::Result<bool> {
        let changed = self.store.sync()?;
        if changed {
            self.suggester.forget_cached();
        }
        Ok(changed)
    }

    pub fn replace(&mut self, term: &str, word: &str) {
        self.store.replace(term, word);
        self.suggester.forget_cached();
    }

    pub fn remove_replacement(&mut self, term: &str) {
        self.store.remove_replacement(term);
        self.suggester.forget_cached();
    }

    // Keys

    pub fn type_text(&mut self, session: u64, text: &str) -> View {
        let settings = &self.settings;
        let c = self.sessions.entry(session).or_default();
        if let Some(digit @ 1..) = single(text).and_then(|c| c.to_digit(10))
            && settings.number_keys
            && settings.suggestions
            && c.can_pick_by_number()
        {
            let page = c.selected / PAGE * PAGE;
            return self.pick(session, page + digit as usize - 1);
        }
        let text = if text == "|" && settings.pipe_is_dot { ".`" } else { text };
        c.buffer.push_str(text);
        self.refresh(session);
        self.view(session, true)
    }

    /// Commits the selection. The application still gets the space itself.
    pub fn space(&mut self, session: u64) -> View {
        let mut view = self.commit_selected(session, "");
        view.handled = false;
        self.sessions.entry(session).or_default().after_word = false;
        view
    }

    pub fn enter(&mut self, session: u64) -> View {
        let end = if self.settings.enter_adds_line { "\n" } else { "" };
        self.commit_selected(session, end)
    }

    pub fn tab(&mut self, session: u64, back: bool) -> View {
        if !self.composing(session) {
            return self.view(session, false);
        }
        let browses = self.settings.tab_browses && self.sessions[&session].candidates.len() > 1;
        match (browses, back) {
            (true, _) => self.step(session, if back { -1 } else { 1 }),
            (false, false) => self.commit_selected(session, "\t"),
            (false, true) => {
                let mut view = self.finish(session);
                view.handled = false;
                view
            }
        }
    }

    /// Puts back exactly what was typed, for a word meant as English.
    pub fn escape(&mut self, session: u64) -> View {
        if !self.composing(session) {
            return self.view(session, false);
        }
        let typed = self.sessions[&session].buffer.clone();
        self.committed(session, typed)
    }

    pub fn backspace(&mut self, session: u64, whole_word: bool) -> View {
        if !self.composing(session) {
            return self.view(session, false);
        }
        let c = self.sessions.entry(session).or_default();
        if whole_word {
            c.buffer.clear();
        } else {
            c.buffer.pop();
        }
        self.refresh(session);
        self.view(session, true)
    }

    /// Moves the selection.
    pub fn step(&mut self, session: u64, by: i64) -> View {
        if !self.composing(session) || !self.settings.suggestions {
            return self.view(session, false);
        }
        let c = self.sessions.entry(session).or_default();
        let last = c.candidates.len().saturating_sub(1) as i64;
        c.selected = (c.selected as i64).saturating_add(by).clamp(0, last) as usize;
        self.view(session, true)
    }

    /// Commits the candidate at `index`.
    pub fn pick(&mut self, session: u64, index: usize) -> View {
        let c = self.sessions.entry(session).or_default();
        if index < c.candidates.len() {
            c.selected = index;
            return self.commit_selected(session, "");
        }
        let mut view = self.view(session, true);
        view.beep = true;
        view
    }

    /// Commits the composition as it is shown, because the user moved on.
    pub fn finish(&mut self, session: u64) -> View {
        if !self.composing(session) {
            return self.view(session, false);
        }
        let shown = self.shown(session);
        self.committed(session, shown)
    }

    /// Forgets the composition without committing it.
    pub fn clear(&mut self, session: u64) -> View {
        self.sessions.insert(session, Composition::default());
        self.view(session, true)
    }

    pub fn close(&mut self, session: u64) {
        self.sessions.remove(&session);
    }

    // State

    fn composing(&self, session: u64) -> bool {
        self.sessions.get(&session).is_some_and(|c| !c.buffer.is_empty())
    }

    pub fn view(&self, session: u64, handled: bool) -> View {
        let mut view = View { handled, ..View::default() };
        if let Some(c) = self.sessions.get(&session).filter(|c| !c.buffer.is_empty()) {
            view.text = self.shown(session);
            if self.settings.suggestions {
                view.candidates = c.candidates.iter().map(|c| c.text.clone()).collect();
                view.selected = c.selected;
                view.panel = !view.candidates.is_empty();
            }
        }
        view
    }

    /// Never empty while composing: a lone backtick converts to nothing, and
    /// the user must still see that there is something to delete.
    fn shown(&self, session: u64) -> String {
        let Some(c) = self.sessions.get(&session) else { return String::new() };
        let text = if !self.settings.suggestions {
            c.candidates.first().map_or_else(String::new, |c| c.text.clone())
        } else if self.settings.inline_bangla {
            format!("{}{}{}", c.prefix, self.suggester.translit.convert(&c.term), c.suffix)
        } else {
            String::new()
        };
        if text.is_empty() { c.buffer.clone() } else { text }
    }

    fn committed(&mut self, session: u64, text: String) -> View {
        let after_word = text.chars().next_back().is_some_and(|c| !c.is_whitespace());
        self.sessions.insert(session, Composition { after_word, ..Composition::default() });
        View { handled: true, commit: Some(text), ..View::default() }
    }

    fn commit_selected(&mut self, session: u64, end: &str) -> View {
        let Some(c) = self.sessions.get(&session).filter(|c| !c.candidates.is_empty()) else {
            return self.view(session, false);
        };
        let first = c.selected == 0;
        let chosen = c.candidates[c.selected.min(c.candidates.len() - 1)].clone();
        if self.settings.learn && self.settings.suggestions && self.settings.dictionary {
            // Taking the first offer teaches nothing unless it replaces an
            // earlier choice.
            if !c.term.is_empty() && chosen.kind != Kind::Emoji && (!first || c.learned) {
                self.store.choose(&c.term, &chosen.word);
                if let Some((base, word)) = c.bases.get(&chosen.word) {
                    self.store.choose(base, word);
                }
            }
            if chosen.kind == Kind::Word {
                self.store.add_count(&chosen.word, 1);
            }
        }
        self.committed(session, chosen.text + end)
    }

    /// Works out the candidates for the current buffer.
    fn refresh(&mut self, session: u64) {
        let c = self.sessions.entry(session).or_default();
        *c = Composition {
            buffer: std::mem::take(&mut c.buffer),
            after_word: c.after_word,
            ..Composition::default()
        };
        if c.buffer.is_empty() {
            return;
        }
        let (prefix, term, suffix) = parts(&c.buffer);
        let translit = &self.suggester.translit;
        c.prefix = translit.convert(prefix);
        c.suffix = translit.convert(suffix);
        if self.settings.smart_quotes {
            let closes = term.is_empty() && c.after_word;
            c.prefix = curl(&c.prefix, closes);
            c.suffix = curl(&c.suffix, true);
        }
        c.term = term.to_owned();

        if self.settings.suggestions {
            self.add_candidates(session);
        } else {
            let text = self.plain(session);
            let c = self.sessions.entry(session).or_default();
            c.candidates.push(Candidate { word: text.clone(), text, kind: Kind::Word });
        }
    }

    /// Letter by letter typing, with only the replacements applied.
    fn plain(&self, session: u64) -> String {
        let c = &self.sessions[&session];
        let replaced =
            |s: &str| self.settings.autocorrect.then(|| self.suggester.replacement(s, &self.store)).flatten();
        if c.buffer != c.term
            && let Some(whole) = replaced(&c.buffer)
        {
            return whole;
        }
        let word = replaced(&c.term).unwrap_or_else(|| self.suggester.translit.convert(&c.term));
        format!("{}{word}{}", c.prefix, c.suffix)
    }

    fn add_candidates(&mut self, session: u64) {
        let settings = &self.settings;
        let sources = Sources { dictionary: settings.dictionary, autocorrect: settings.autocorrect };
        let c = self.sessions.entry(session).or_default();
        let list = self.suggester.list(&c.term, sources, &self.store);
        let wrap = |word: &str| format!("{}{word}{}", c.prefix, c.suffix);
        let mut found: Vec<Candidate> = list
            .words
            .iter()
            .map(|w| Candidate { text: wrap(w), word: w.clone(), kind: Kind::Word })
            .collect();
        if found.is_empty() {
            found.push(Candidate { text: c.prefix.clone(), word: String::new(), kind: Kind::Word });
        }
        let learned = list.learned.filter(|_| settings.learn && settings.dictionary);
        let mut wanted =
            learned.as_ref().and_then(|l| found.iter().find(|f| f.word == *l)).map(|f| f.text.clone());

        // A whole-buffer entry, such as an emoticon, goes first.
        if settings.autocorrect
            && c.buffer != c.term
            && let Some(whole) = self.suggester.replacement(&c.buffer, &self.store)
        {
            found.retain(|f| f.text != whole);
            found.insert(0, Candidate { text: whole, word: String::new(), kind: Kind::Emoji });
        }
        if settings.emoji {
            let emoji = self.emoji.get_or_insert_with(Emoji::default);
            let word = list.words.first().map_or("", String::as_str);
            for (at, e) in (found.len().min(2)..).zip(emoji.find(&c.term, word)) {
                found.insert(at, Candidate { text: wrap(&e), word: e, kind: Kind::Emoji });
            }
            if let Some(e) = emoji.emoticon(&c.buffer) {
                found.insert(0, Candidate { text: e.clone(), word: e, kind: Kind::Emoji });
            }
        }
        if settings.offer_english {
            let english = c.buffer.replace(".`", ".");
            if !found.iter().any(|f| f.text == english) {
                if wanted.is_none() && learned.as_deref() == Some(c.term.as_str()) {
                    wanted = Some(english.clone());
                }
                let word = c.term.clone();
                found.push(Candidate { text: english, word, kind: Kind::English });
            }
        }
        c.learned = wanted.is_some();
        if wanted.is_none()
            && settings.prefer_exact
            && settings.dictionary
            && c.term.chars().count() > 1
            && !(settings.autocorrect && self.suggester.replacement(&c.term, &self.store).is_some())
        {
            wanted = Some(wrap(&self.suggester.translit.convert(&c.term)));
        }
        c.selected = wanted.and_then(|w| found.iter().position(|f| f.text == w)).unwrap_or(0);
        c.candidates = found;
        c.bases = list.bases;
    }
}

impl Composition {
    /// A digit picks a candidate right after a letter, and is typed otherwise:
    /// covid-19, 3.14 and 11th all contain digits.
    fn can_pick_by_number(&self) -> bool {
        !self.candidates.is_empty()
            && !self.buffer.contains(|c: char| c.is_ascii_digit())
            && !self.buffer.ends_with(['-', '.', ',', ':', '/', '+', '#', '$', '(', '='])
    }
}

fn single(text: &str) -> Option<char> {
    let mut chars = text.chars();
    chars.next().filter(|_| chars.next().is_none())
}

/// Like `split`, but a number after a hyphen is not part of the word, so
/// covid-19 still finds the word for covid.
fn parts(buffer: &str) -> (&str, &str, &str) {
    let (prefix, term, suffix) = split(buffer);
    if let Some((word, number)) = term.split_once('-')
        && word.chars().next().is_some_and(char::is_alphabetic)
        && !number.is_empty()
        && number.bytes().all(|b| b.is_ascii_digit())
    {
        return (prefix, word, &buffer[prefix.len() + word.len()..]);
    }
    (prefix, term, suffix)
}

fn curl(marks: &str, closes: bool) -> String {
    let (double, single) = if closes { ('”', '’') } else { ('“', '‘') };
    let swap = |c| match c {
        '"' => double,
        '\'' => single,
        c => c,
    };
    marks.chars().map(swap).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const S: u64 = 1;

    fn engine() -> Engine {
        Engine::new(None)
    }

    fn typed(e: &mut Engine, text: &str) -> View {
        let mut view = View::default();
        for c in text.chars() {
            view = e.type_text(S, &c.to_string());
        }
        view
    }

    #[test]
    fn a_word_is_composed_and_committed_by_space() {
        let mut e = engine();
        let view = typed(&mut e, "ami");
        assert!(view.handled && view.panel);
        assert_eq!(view.text, "আমি");
        assert_eq!(view.candidates[0], "আমি");
        let view = e.space(S);
        assert_eq!(view.commit.as_deref(), Some("আমি"));
        assert!(!view.handled, "the application types the space");
        assert!(!view.panel);
        assert!(!e.space(S).handled);
        assert_eq!(e.space(S).commit, None);
    }

    #[test]
    fn enter_and_tab() {
        let mut e = engine();
        assert!(!e.enter(S).handled, "nothing to commit, so the key passes through");
        assert!(!e.tab(S, false).handled);
        typed(&mut e, "ami");
        assert_eq!(e.enter(S).commit.as_deref(), Some("আমি"));
        e.settings.enter_adds_line = true;
        typed(&mut e, "ami");
        assert_eq!(e.enter(S).commit.as_deref(), Some("আমি\n"));
        typed(&mut e, "ami");
        assert_eq!(e.tab(S, false).commit.as_deref(), Some("আমি\t"));
        e.settings.tab_browses = true;
        typed(&mut e, "ami");
        assert_eq!(e.tab(S, false).selected, 1);
        assert_eq!(e.tab(S, true).selected, 0);
        assert_eq!(e.tab(S, true).selected, 0, "stays at the end");
    }

    #[test]
    fn escape_gives_back_the_letters() {
        let mut e = engine();
        typed(&mut e, "hello");
        assert_eq!(e.escape(S).commit.as_deref(), Some("hello"));
        assert!(!e.escape(S).handled);
    }

    #[test]
    fn number_keys_pick() {
        let mut e = engine();
        let second = typed(&mut e, "ami").candidates[1].clone();
        assert_eq!(e.type_text(S, "2").commit, Some(second));
        let n = typed(&mut e, "bhalObasha").candidates.len();
        if n < 9 {
            let view = e.type_text(S, "9");
            assert!(view.beep && view.handled && view.commit.is_none());
        }
        e.clear(S);
        typed(&mut e, "ami");
        assert_eq!(e.type_text(S, "0").commit, None, "zero never picks");
        e.clear(S);
        e.settings.number_keys = false;
        assert_eq!(typed(&mut e, "ami1").text, "আমি১");
    }

    #[test]
    fn number_keys_pick_from_the_page_in_view() {
        let mut e = engine();
        let view = typed(&mut e, "boro");
        assert!(view.candidates.len() > PAGE + 2, "{}", view.candidates.len());
        e.step(S, PAGE as i64);
        assert_eq!(e.type_text(S, "2").commit.as_deref(), Some(view.candidates[PAGE + 1].as_str()));
    }

    #[test]
    fn digits_are_typed_where_a_number_is_meant() {
        let mut e = engine();
        for (keys, bangla) in [("3.14", "৩.১৪"), ("10:30", "১০:৩০"), ("11", "১১"), ("1,000", "১,০০০")]
        {
            let view = typed(&mut e, keys);
            assert_eq!(view.commit, None, "{keys}");
            assert_eq!(e.space(S).commit.as_deref(), Some(bangla), "{keys}");
        }
        let view = typed(&mut e, "covid-19");
        assert!(view.candidates.iter().all(|c| c.ends_with("-১৯") || c == "covid-19"), "{view:?}");
        assert!(view.candidates.len() > 1);
    }

    #[test]
    fn plain_typing_has_no_list_and_types_digits() {
        let mut e = engine();
        e.settings.suggestions = false;
        let view = typed(&mut e, "ami1");
        assert!(!view.panel && view.candidates.is_empty());
        assert_eq!(view.text, "আমি১");
        assert_eq!(e.space(S).commit.as_deref(), Some("আমি১"));
        assert!(!e.step(S, 1).handled);
    }

    #[test]
    fn marks_stay_around_the_word() {
        let mut e = engine();
        let view = typed(&mut e, "\"ami\".");
        assert!(view.candidates.iter().take(2).all(|c| c.starts_with('"') && c.ends_with("\"।")));
        assert_eq!(view.candidates.last().map(String::as_str), Some("\"ami\"."));
        e.settings.smart_quotes = true;
        e.clear(S);
        assert_eq!(typed(&mut e, "\"ami\"").candidates[0], "“আমি”");
        e.clear(S);
        assert_eq!(typed(&mut e, "\"").candidates[0], "“");
        e.clear(S);
        typed(&mut e, "ami");
        e.pick(S, 0);
        assert_eq!(typed(&mut e, "\"").candidates[0], "”");
    }

    #[test]
    fn pipe_can_type_a_full_stop() {
        let mut e = engine();
        e.settings.pipe_is_dot = true;
        assert_eq!(typed(&mut e, "|").candidates[0], ".");
        e.clear(S);
        assert_eq!(typed(&mut e, "ami|").candidates[0], "আমি.");
    }

    #[test]
    fn backspace_edits_and_can_drop_the_word() {
        let mut e = engine();
        typed(&mut e, "ami");
        assert_eq!(e.backspace(S, false).text, "আম");
        let view = e.backspace(S, true);
        assert!(view.handled && view.text.is_empty() && !view.panel);
        assert!(!e.backspace(S, false).handled);
    }

    #[test]
    fn a_choice_is_remembered() {
        let mut e = engine();
        let second = typed(&mut e, "kotha").candidates[1].clone();
        e.pick(S, 1);
        let view = typed(&mut e, "kotha");
        assert_eq!((view.selected, &view.candidates[0]), (0, &second));
        let third = view.candidates[2].clone();
        e.pick(S, 2);
        assert_eq!(typed(&mut e, "kotha").candidates[0], third);
        assert_eq!(e.store.words().counts.len(), 2);
    }

    #[test]
    fn a_choice_carries_over_to_suffixes() {
        let mut e = engine();
        let choice = typed(&mut e, "boi").candidates[1].clone();
        e.pick(S, 1);
        let view = typed(&mut e, "boigulo");
        assert!(view.candidates[0].starts_with(&choice), "{view:?}");
    }

    #[test]
    fn choosing_a_suffixed_word_teaches_its_base() {
        let mut e = engine();
        let view = typed(&mut e, "boigulo");
        let at = view.candidates.iter().position(|c| c.starts_with("বৈ")).unwrap();
        e.pick(S, at);
        assert_eq!(typed(&mut e, "boi").candidates[0], "বৈ");
    }

    #[test]
    fn english_can_be_chosen_and_is_remembered() {
        let mut e = engine();
        let view = typed(&mut e, "hello");
        let last = view.candidates.len() - 1;
        assert_eq!(view.candidates[last], "hello");
        e.pick(S, last);
        let view = typed(&mut e, "hello");
        assert_eq!(view.candidates[view.selected], "hello");
        assert!(e.store.words().counts.is_empty(), "English words are not counted");
    }

    #[test]
    fn nothing_is_remembered_when_learning_is_off() {
        let mut e = engine();
        e.settings.learn = false;
        typed(&mut e, "kotha");
        e.pick(S, 1);
        assert_eq!(e.store.words(), &Default::default());
    }

    #[test]
    fn exact_spelling_can_be_preferred() {
        let mut e = engine();
        e.settings.prefer_exact = true;
        let view = typed(&mut e, "kothha");
        assert_eq!(view.candidates[view.selected], "কথহা");
    }

    #[test]
    fn own_replacements() {
        let mut e = engine();
        e.replace("btw", "ভালো কথা");
        assert_eq!(typed(&mut e, "btw").candidates[0], "ভালো কথা");
        e.clear(S);
        e.remove_replacement("btw");
        assert_ne!(typed(&mut e, "btw").candidates[0], "ভালো কথা");
    }

    #[test]
    fn emoji_only_when_asked() {
        let mut e = engine();
        let has = |v: &View| {
            v.candidates.iter().any(|c| c.contains('\u{1F600}') || c.chars().any(|c| c as u32 > 0x1F000))
        };
        assert!(!has(&typed(&mut e, "smile")));
        e.clear(S);
        e.settings.emoji = true;
        let view = typed(&mut e, "smile");
        assert!(has(&view), "{view:?}");
        assert!(view.candidates[0].chars().all(|c| (c as u32) < 0x1F000), "words come first");
    }

    #[test]
    fn leaving_commits_what_is_shown() {
        let mut e = engine();
        typed(&mut e, "kothha");
        assert_eq!(e.finish(S).commit.as_deref(), Some("কথহা"));
        e.settings.inline_bangla = false;
        typed(&mut e, "ami");
        assert_eq!(e.finish(S).commit.as_deref(), Some("ami"));
        assert_eq!(e.finish(S).commit, None);
    }

    #[test]
    fn something_is_shown_while_composing() {
        let mut e = engine();
        for suggestions in [true, false] {
            e.settings.suggestions = suggestions;
            e.clear(S);
            assert_eq!(typed(&mut e, "`").text, "`");
            assert!(e.backspace(S, false).handled);
        }
    }

    #[test]
    fn sessions_do_not_mix() {
        let mut e = engine();
        typed(&mut e, "ami");
        e.type_text(2, "t");
        assert_eq!(e.view(S, true).text, "আমি");
        e.close(2);
        assert_eq!(e.view(2, true).text, "");
    }

    #[test]
    fn strange_input_is_harmless() {
        let mut e = engine();
        for text in
            ["", "\0", "é", "ক", "🙂", "\u{200d}", "((((", "[a-z]*", "\\", "a\tb\nc", "````", ",,,,,,"]
        {
            e.type_text(S, text);
            e.step(S, 5);
            e.step(S, i64::MIN);
            e.backspace(S, false);
            e.type_text(S, text);
            e.space(S);
        }
        let start = std::time::Instant::now();
        typed(&mut e, &"bangladesh".repeat(20));
        typed(&mut e, &"a".repeat(200));
        assert!(start.elapsed().as_secs() < 5, "{:?}", start.elapsed());
    }
}
