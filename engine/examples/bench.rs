// SPDX-License-Identifier: MPL-2.0
//! Time per keystroke: cargo run --release --example bench

use shuvro_engine::suggest::{Memory, Sources, Suggester};
use std::time::Instant;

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

fn main() {
    let words = "ami tumi bangla kotha bhalO kothha opareshan shikkha bangladesh muktijuddho projukti \
                 rashtropoti sadhinota onubhuti protishThan biggan shongskriti kormokorta \
                 bishwobidyaloy poriborton";
    let start = Instant::now();
    let mut s = Suggester::default();
    println!("startup {:.2} ms", start.elapsed().as_secs_f64() * 1e3);
    let sources = Sources { dictionary: true, autocorrect: true };
    for round in ["first time", "seen before"] {
        let mut times = Vec::new();
        for word in words.split_whitespace() {
            for end in 1..=word.len() {
                let t = Instant::now();
                std::hint::black_box(s.list(&word[..end], sources, &Blank));
                times.push(t.elapsed().as_secs_f64() * 1e3);
            }
        }
        times.sort_by(f64::total_cmp);
        let n = times.len();
        println!(
            "{round}: {n} keys, median {:.3} ms, 95% under {:.3} ms, slowest {:.3} ms",
            times[n / 2],
            times[n * 95 / 100],
            times[n - 1]
        );
    }
}
