// SPDX-License-Identifier: MPL-2.0

/// One byte per character, so the index walks characters instead of UTF-8
/// bytes. Shared with `build.rs`, which writes the index.
#[allow(dead_code)]
pub const SYMBOLS: usize = 226;

pub fn encode(c: char) -> Option<u8> {
    match c as u32 {
        u @ 0x0980..=0x09FF => Some((u - 0x0980) as u8 + 1),
        0x200C => Some(129),
        0x200D => Some(130),
        u @ 0x20..=0x7E => Some(131 + (u - 0x20) as u8),
        _ => None,
    }
}

#[allow(dead_code)]
pub fn decode(b: u8) -> char {
    let u = match b {
        1..=128 => 0x0980 + (b as u32 - 1),
        129 => 0x200C,
        130 => 0x200D,
        _ => 0x20 + (b as u32 - 131),
    };
    char::from_u32(u).unwrap_or('\u{FFFD}')
}
