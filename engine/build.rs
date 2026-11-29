// SPDX-License-Identifier: MPL-2.0
//! Packs data/words.tsv into the word index embedded in the engine.

#[path = "src/symbol.rs"]
mod symbol;
#[path = "src/tables.rs"]
mod tables;

use std::{collections::BTreeMap, env, fs, path::Path};

fn main() {
    for f in ["data/words.tsv", "src/symbol.rs", "src/tables.rs", "build.rs"] {
        println!("cargo:rerun-if-changed={f}");
    }
    let text = fs::read_to_string("data/words.tsv").expect("data/words.tsv");
    let mut map = BTreeMap::new();
    for line in text.lines() {
        let (word, names) = line.split_once('\t').expect("word and tables");
        let key: Vec<u8> = word
            .chars()
            .map(|c| symbol::encode(c).unwrap_or_else(|| panic!("no symbol for {c:?} in {word}")))
            .collect();
        let names: Vec<&str> = names.split(',').collect();
        let mask = tables::mask(&names);
        assert_eq!(mask.count_ones() as usize, names.len(), "unknown table in {line}");
        *map.entry(key).or_insert(0) |= mask;
    }
    let mut index = fst::MapBuilder::memory();
    for (key, mask) in &map {
        index.insert(key, *mask).expect("sorted keys");
    }
    let out = Path::new(&env::var("OUT_DIR").unwrap()).join("words.fst");
    fs::write(out, index.into_inner().unwrap()).unwrap();
}
