# Shuvro Keyboard

Type Bangla on a Mac the way it sounds. `ami banglay likhi` becomes আমি বাংলায় লিখি.

Shuvro (শুভ্র, "bright white") is a phonetic keyboard for macOS 27 on Apple
silicon. The typing engine is written in Rust, and the keyboard and its app in
Swift.

![The Shuvro app](docs/home.png)

**Status:** early. The engine and the keyboard's logic are covered by tests, but
there is no release yet. Build it from source to try it.

## What it does

- Suggests words from a dictionary of more than 160,000 as you type, and
  remembers the ones you choose.
- Adds suffixes to words (`boi` + `gulo`) and fixes doubled letters (`kothha`).
- Number keys, arrows or the mouse choose a word. Esc gives back the letters you
  typed, and Option-Delete drops the whole word.
- Types `3.14`, `10:30` and `covid-19` as you mean them.
- Your own replacements, with import and export.
- Leaves your keys alone in terminals and code editors, or any app you pick.
- Optional emoji, curly quotes, and plain letter by letter typing.
- A list that goes down or across, in the font and size you like. It follows the
  light and dark appearance, and is labelled for VoiceOver.

It keeps everything on your Mac. It goes online only if you press Check Now on
the About page.

## Build

You need a Mac with Apple silicon, macOS 27, Xcode 27 and Rust 1.89 or later.

```sh
tools/build.sh
open build/Shuvro.app
```

Press **Set Up** in the app. It copies the keyboard to
`~/Library/Input Methods` and opens System Settings, because macOS lets only you
add a new keyboard. Next to Input Sources press **Edit**, then **+**, choose
Bangla, then Shuvro, and press **Add**. Switch to it with Control-Space or the
globe key.

The build is signed for your own Mac only. To share it, set `SIGN_IDENTITY` to a
Developer ID and notarize the result.

## Speed

Measured with `cargo run --release --example bench` on an M4, for the 164 keys
of 20 words:

| | Median | 95% under | Slowest |
|---|---|---|---|
| A word typed for the first time | 0.03 ms | 0.06 ms | 0.18 ms |
| Typed before | 0.001 ms | 0.01 ms | 0.06 ms |

The engine starts in 1 to 1.5 ms and the benchmark uses 3 MB of memory. The
keyboard's test suite, which includes drawing the list, takes about 0.6 ms a key.

## How it is put together

| | |
|---|---|
| `engine/` | The Rust engine. Keys go in; text and candidates come out. |
| `engine/data/` | The dictionary, suffixes, replacements and spelling patterns. |
| `app/Sources/ShuvroKit` | Swift access to the engine, and the settings. |
| `app/Sources/KeyboardCore` | The keyboard: sessions, and the candidate list. |
| `app/Sources/ShuvroKeyboard` | The program macOS runs as the input method. |
| `app/Sources/Shuvro` | The app: setup, settings, words and the layout guide. |

The engine packs the dictionary into a finite state index when it is built. Each
typed word becomes a small automaton of every spelling it could mean, and the two
are walked together, so only words that can match are ever looked at.

## Test

```sh
cargo test --release
cd app && swift test
```

The engine is compared with a recording of the engine it was ported from, over
5,506 inputs, and fed random keys.

## Licence

[MPL 2.0](LICENSE), except for code and data derived from
[iAvro](https://github.com/torifat/iAvro), Copyright (C) 2012 OmicronLab, which
are under the [MPL 1.1](LICENSES/MPL-1.1.txt). [NOTICE.md](NOTICE.md) says which
is which. Shuvro is not made or endorsed by OmicronLab.
