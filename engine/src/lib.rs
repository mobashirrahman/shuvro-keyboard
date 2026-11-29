// SPDX-License-Identifier: MPL-2.0

//! The typing engine of Shuvro Keyboard. It has no user interface: keys go in,
//! Bangla text and candidate lists come out.

mod emoji;
pub mod exchange;
pub mod ffi;
pub mod lexicon;
mod pattern;
pub mod session;
mod split;
pub mod store;
pub mod suggest;
mod symbol;
mod tables;
pub mod translit;
mod typo;
