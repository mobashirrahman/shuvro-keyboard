# Notices

Shuvro Keyboard is open source. Different parts are under different licences.
The full texts are in [LICENSES](LICENSES).

## Code and data from iAvro (Mozilla Public License 1.1)

The following are derived from [iAvro](https://github.com/torifat/iAvro),
Copyright (C) 2012 OmicronLab, and are covered by the Mozilla Public License,
version 1.1:

- `engine/src/pattern.rs`, `lexicon.rs`, `suggest.rs`, `split.rs` and
  `session.rs`, ported from Objective-C to Rust;
- everything in `engine/data/`: the dictionary, the suffixes, the automatic
  replacements and the spelling patterns;
- `engine/tests/golden.tsv` and `engine/tests/punctuation.tsv`, recorded from
  the original engine;
- the list of applications in `app/Sources/ShuvroKit/Apps.swift`.

iAvro's contributors, from its git history: Rifat Nabi, Mehdi Hasan Khan, Sarim
Khan, Muhammad Mominul Huque and Md Mobashir Rahman.

What was changed: the code was rewritten in Rust with a different search method,
and the data was converted to text tables by `tools/extract_data.py`.

The source code for these parts, in the form in which they are compiled, is this
repository: https://github.com/mobashirrahman/shuvro-keyboard

Shuvro Keyboard is not made or endorsed by OmicronLab.

## Everything else (Mozilla Public License 2.0)

All other files in this repository, Copyright (C) 2026 Md Mobashir Rahman, are
covered by the Mozilla Public License, version 2.0.

## Libraries

Compiled into the engine, each under its own licence:

| Library | Licence | Use |
|---|---|---|
| [okkhor](https://github.com/gulshan/okkhor) | MIT, Gulshanur Rahman | letter by letter conversion |
| [fst](https://github.com/BurntSushi/fst) | MIT or Unlicense, Andrew Gallant | the word index |
| [emojicon](https://github.com/mominul/emojicon) | MIT, Muhammad Mominul Huque | emoji names |
| [serde, serde_json](https://serde.rs), itoa, memchr, zmij | MIT or Apache-2.0 | reading and writing JSON |

The licence texts are in [LICENSES/third-party.txt](LICENSES/third-party.txt),
written by `tools/third_party.py`.

The letter in the icon is drawn from [Baloo Da 2](https://github.com/EkType/Baloo2),
Copyright 2019 The Baloo 2 Project Authors, under the SIL Open Font License 1.1.
The font itself is not included.
