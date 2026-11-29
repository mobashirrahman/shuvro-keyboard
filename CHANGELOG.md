# Changelog

## 0.1.0

First version: a Rust engine, a keyboard and an app.

Compared with iAvro, whose engine this one was ported from:

- Digits are typed, not used to choose a word, after `-`, `.`, `:` and the like.
- Words chosen with the number keys are remembered, not only those chosen with
  the arrow keys.
- `H` and `TH` keep their plain meaning at the start of a word and before a
  vowel: `Hasan` is হাসান, not ঃাসান.
- Emoji, curly quotes, Option-Delete, pages of candidates, and a list whose font
  and size can be set are new.
- Text in other scripts no longer enters the word being typed.
