// SPDX-License-Identifier: MPL-2.0
//! Random keys must never crash the engine or leave it in a broken state.

use shuvro_engine::session::Engine;

#[test]
fn random_keys() {
    let keys: Vec<String> = (' '..='~').chain("éকা🙂\u{200c}\u{0}\n\t০".chars()).map(String::from).collect();
    let mut seed: u64 = 0x5EED;
    let mut random = |n: usize| {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        (seed % n as u64) as usize
    };
    let mut e = Engine::new(None);
    for _ in 0..60_000 {
        let session = random(3) as u64;
        let view = match random(24) {
            0 => e.space(session),
            1 => e.enter(session),
            2 => e.tab(session, random(2) == 0),
            3 => e.escape(session),
            4 => e.backspace(session, random(8) == 0),
            5 => e.step(session, random(9) as i64 - 4),
            6 => e.pick(session, random(12)),
            7 => e.finish(session),
            8 => e.clear(session),
            9 => {
                let s = &mut e.settings;
                let switches = [
                    &mut s.suggestions,
                    &mut s.dictionary,
                    &mut s.autocorrect,
                    &mut s.learn,
                    &mut s.offer_english,
                    &mut s.prefer_exact,
                    &mut s.inline_bangla,
                    &mut s.number_keys,
                    &mut s.tab_browses,
                    &mut s.enter_adds_line,
                    &mut s.pipe_is_dot,
                    &mut s.smart_quotes,
                    &mut s.emoji,
                ];
                let n = random(switches.len());
                for (i, switch) in switches.into_iter().enumerate() {
                    *switch ^= i == n;
                }
                e.view(session, true)
            }
            _ => e.type_text(session, &keys[random(keys.len())]),
        };
        assert!(view.candidates.is_empty() || view.selected < view.candidates.len());
        assert!(!view.panel || !view.text.is_empty(), "composing is always visible");
        if view.commit.is_some() {
            assert!(view.text.is_empty() && !view.panel, "a commit ends the composition");
        }
    }
}
