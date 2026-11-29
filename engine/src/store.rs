// SPDX-License-Identifier: MPL-2.0

//! The user's words, kept in one file shared by the keyboard and the app.
//!
//! Both programs may have it open. Each change is kept as an operation and
//! replayed onto the current file contents under a lock, so neither overwrites
//! what the other saved.

use crate::suggest::Memory;
use crate::translit::fix;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

const FILE: &str = "words.json";
const LOCK: &str = "words.lock";

#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Words {
    /// Term to the word last chosen for it.
    pub choices: BTreeMap<String, String>,
    /// Word to the number of times it was committed.
    pub counts: BTreeMap<String, u64>,
    /// Term to the user's replacement. Empty hides a built-in entry.
    pub replacements: BTreeMap<String, String>,
}

#[derive(Debug, Clone)]
enum Change {
    Choose(String, String),
    Count(String, u64),
    Replace(String, String),
    RemoveReplacement(String),
    Forget(String),
    ForgetAll,
}

impl Words {
    fn apply(&mut self, change: &Change) {
        match change {
            Change::Choose(term, word) => {
                self.choices.insert(term.clone(), word.clone());
            }
            Change::Count(word, n) => *self.counts.entry(word.clone()).or_insert(0) += n,
            Change::Replace(term, word) => {
                self.replacements.insert(term.clone(), word.clone());
            }
            Change::RemoveReplacement(term) => {
                self.replacements.remove(term);
            }
            Change::Forget(word) => {
                self.counts.remove(word);
                self.choices.retain(|_, w| w != word);
            }
            Change::ForgetAll => {
                self.counts.clear();
                self.choices.clear();
            }
        }
    }
}

#[derive(Default)]
pub struct Store {
    folder: Option<PathBuf>,
    words: Words,
    pending: Vec<Change>,
    loaded: Option<SystemTime>,
}

impl Store {
    /// Without a folder nothing is kept on disk.
    pub fn open(folder: Option<PathBuf>) -> Store {
        let mut store = Store { folder, ..Store::default() };
        let _ = store.sync();
        store
    }

    pub fn words(&self) -> &Words {
        &self.words
    }

    fn change(&mut self, change: Change) {
        self.words.apply(&change);
        self.pending.push(change);
    }

    pub fn choose(&mut self, term: &str, word: &str) {
        if !term.is_empty() && !word.is_empty() && self.choice(term) != Some(word) {
            self.change(Change::Choose(term.to_owned(), word.to_owned()));
        }
    }

    pub fn add_count(&mut self, word: &str, n: u64) {
        if !word.is_empty() && n > 0 {
            self.change(Change::Count(word.to_owned(), n));
        }
    }

    pub fn replace(&mut self, term: &str, word: &str) {
        let key = fix(term.trim());
        if !key.is_empty() {
            self.change(Change::Replace(key, word.trim().to_owned()));
        }
    }

    pub fn remove_replacement(&mut self, term: &str) {
        self.change(Change::RemoveReplacement(fix(term.trim())));
    }

    pub fn forget(&mut self, word: &str) {
        self.change(Change::Forget(word.to_owned()));
    }

    pub fn forget_all(&mut self) {
        self.change(Change::ForgetAll);
    }

    /// Writes pending changes and picks up changes made by the other program.
    /// Returns whether the words differ from before because of the latter.
    pub fn sync(&mut self) -> io::Result<bool> {
        let Some(folder) = self.folder.clone() else {
            self.pending.clear();
            return Ok(false);
        };
        let path = folder.join(FILE);
        if self.pending.is_empty() && modified(&path) == self.loaded {
            return Ok(false);
        }
        fs::create_dir_all(&folder)?;
        let lock = File::create(folder.join(LOCK))?;
        wait_for(&lock)?;
        let mut words = read(&path)?;
        for change in &self.pending {
            words.apply(change);
        }
        if !self.pending.is_empty() {
            let temporary = folder.join(format!("{FILE}.{}", std::process::id()));
            fs::write(&temporary, serde_json::to_vec_pretty(&words)?)?;
            fs::rename(&temporary, &path)?;
        }
        self.pending.clear();
        self.loaded = modified(&path);
        let changed = words != self.words;
        self.words = words;
        Ok(changed)
    }
}

/// Gives up after a moment: a stuck program must not freeze typing. The changes
/// stay pending and are written by the next sync.
fn wait_for(lock: &File) -> io::Result<()> {
    for _ in 0..20 {
        match lock.try_lock() {
            Ok(()) => return Ok(()),
            Err(fs::TryLockError::WouldBlock) => std::thread::sleep(Duration::from_millis(5)),
            Err(fs::TryLockError::Error(e)) => return Err(e),
        }
    }
    Err(io::ErrorKind::WouldBlock.into())
}

fn modified(path: &Path) -> Option<SystemTime> {
    fs::metadata(path).and_then(|m| m.modified()).ok()
}

/// A damaged file is set aside rather than overwritten, and never stops typing.
fn read(path: &Path) -> io::Result<Words> {
    let bytes = match fs::read(path) {
        Ok(bytes) => bytes,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(Words::default()),
        Err(e) => return Err(e),
    };
    match serde_json::from_slice(&bytes) {
        Ok(words) => Ok(words),
        Err(_) => {
            fs::rename(path, path.with_extension("damaged.json"))?;
            Ok(Words::default())
        }
    }
}

impl Memory for Store {
    fn choice(&self, term: &str) -> Option<&str> {
        self.words.choices.get(term).map(String::as_str)
    }
    fn count(&self, word: &str) -> u64 {
        self.words.counts.get(word).copied().unwrap_or(0)
    }
    fn replacement(&self, term: &str) -> Option<&str> {
        self.words.replacements.get(term).map(String::as_str)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn folder(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("shuvro-store-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        dir
    }

    #[test]
    fn words_survive_a_restart() {
        let dir = folder("restart");
        let mut store = Store::open(Some(dir.clone()));
        store.choose("kotha", "কোথা");
        store.add_count("কোথা", 1);
        store.replace("Testx", "পরীক্ষা");
        store.sync().unwrap();
        let again = Store::open(Some(dir.clone()));
        assert_eq!(again.choice("kotha"), Some("কোথা"));
        assert_eq!(again.count("কোথা"), 1);
        assert_eq!(again.replacement(&fix("Testx")), Some("পরীক্ষা"));
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn two_programs_keep_each_others_changes() {
        let dir = folder("shared");
        let (mut keyboard, mut app) = (Store::open(Some(dir.clone())), Store::open(Some(dir.clone())));
        keyboard.add_count("আমি", 2);
        app.replace("btw", "ভালো কথা");
        keyboard.sync().unwrap();
        app.sync().unwrap();
        assert!(keyboard.sync().unwrap(), "the keyboard sees the app's change");
        for store in [&keyboard, &app] {
            assert_eq!(store.count("আমি"), 2);
            assert_eq!(store.replacement("btw"), Some("ভালো কথা"));
        }
        app.forget("আমি");
        app.sync().unwrap();
        keyboard.add_count("তুমি", 1);
        keyboard.sync().unwrap();
        assert_eq!(keyboard.count("আমি"), 0, "a forgotten word does not come back");
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn a_damaged_file_is_set_aside() {
        let dir = folder("damaged");
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(FILE), "not json").unwrap();
        let mut store = Store::open(Some(dir.clone()));
        assert_eq!(store.words(), &Words::default());
        assert!(dir.join("words.damaged.json").exists());
        store.add_count("আমি", 1);
        store.sync().unwrap();
        assert_eq!(Store::open(Some(dir.clone())).count("আমি"), 1);
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn an_unwritable_folder_does_not_panic() {
        let mut store = Store::open(Some(PathBuf::from("/dev/null/nope")));
        store.add_count("আমি", 1);
        assert!(store.sync().is_err());
        assert_eq!(store.count("আমি"), 1);
    }
}
