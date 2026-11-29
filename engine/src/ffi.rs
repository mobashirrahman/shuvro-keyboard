// SPDX-License-Identifier: MPL-2.0

//! The C interface. One call takes a JSON request and returns a JSON reply, so
//! there is a single place where memory changes hands and panics are caught.

use crate::exchange;
use crate::session::{Engine, Settings, View};
use serde::Deserialize;
use serde_json::{Value, json};
use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::PathBuf;

#[derive(Deserialize)]
#[serde(tag = "do", rename_all = "snake_case")]
enum Request {
    Settings { settings: Settings },
    Type { session: u64, text: String },
    Space { session: u64 },
    Enter { session: u64 },
    Tab { session: u64, back: bool },
    Escape { session: u64 },
    Backspace { session: u64, whole_word: bool },
    Step { session: u64, by: i64 },
    Pick { session: u64, index: usize },
    Finish { session: u64 },
    Clear { session: u64 },
    Close { session: u64 },
    Sync,
    Convert { text: String },
    Words,
    Replace { term: String, word: String },
    RemoveReplacement { term: String },
    Forget { word: String },
    ForgetAll,
    Export,
    Import { text: String },
}

fn answer(engine: &mut Engine, request: Request) -> Value {
    let view = |v: View| serde_json::to_value(v).unwrap_or(Value::Null);
    match request {
        Request::Settings { settings } => engine.settings = settings,
        Request::Type { session, text } => return view(engine.type_text(session, &text)),
        Request::Space { session } => return view(engine.space(session)),
        Request::Enter { session } => return view(engine.enter(session)),
        Request::Tab { session, back } => return view(engine.tab(session, back)),
        Request::Escape { session } => return view(engine.escape(session)),
        Request::Backspace { session, whole_word } => {
            return view(engine.backspace(session, whole_word));
        }
        Request::Step { session, by } => return view(engine.step(session, by)),
        Request::Pick { session, index } => return view(engine.pick(session, index)),
        Request::Finish { session } => return view(engine.finish(session)),
        Request::Clear { session } => return view(engine.clear(session)),
        Request::Close { session } => engine.close(session),
        Request::Sync => {
            return match engine.sync() {
                Ok(changed) => json!({ "ok": true, "changed": changed }),
                Err(e) => json!({ "ok": false, "error": e.to_string() }),
            };
        }
        Request::Convert { text } => {
            return json!({ "ok": true, "text": engine.suggester.translit.convert(&text) });
        }
        Request::Words => return json!({ "ok": true, "words": engine.store.words() }),
        Request::Replace { term, word } => engine.replace(&term, &word),
        Request::RemoveReplacement { term } => engine.remove_replacement(&term),
        Request::Forget { word } => engine.store.forget(&word),
        Request::ForgetAll => engine.store.forget_all(),
        Request::Export => {
            return json!({ "ok": true, "text": exchange::export(engine.store.words()) });
        }
        Request::Import { text } => {
            return match exchange::import(&text, &mut engine.store) {
                Some(done) => {
                    engine.suggester.forget_cached();
                    json!({ "ok": true, "replacements": done.replacements, "learned": done.learned })
                }
                None => json!({ "ok": false, "error": "no words found" }),
            };
        }
    }
    json!({ "ok": true })
}

fn respond(value: Value) -> *mut c_char {
    CString::new(value.to_string()).map_or(std::ptr::null_mut(), CString::into_raw)
}

/// Creates an engine. `folder` may be null, in which case nothing is saved.
///
/// # Safety
/// `folder` must be null or a valid C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn shuvro_new(folder: *const c_char) -> *mut Engine {
    let folder = (!folder.is_null())
        .then(|| PathBuf::from(unsafe { CStr::from_ptr(folder) }.to_string_lossy().into_owned()));
    catch_unwind(|| Box::into_raw(Box::new(Engine::new(folder)))).unwrap_or(std::ptr::null_mut())
}

/// Answers a request. Release the reply with `shuvro_release`.
///
/// # Safety
/// `engine` must come from `shuvro_new` and be used by one thread at a time.
/// `request` must be a valid C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn shuvro_call(engine: *mut Engine, request: *const c_char) -> *mut c_char {
    let (Some(engine), false) = (unsafe { engine.as_mut() }, request.is_null()) else {
        return std::ptr::null_mut();
    };
    let request = unsafe { CStr::from_ptr(request) };
    let reply = catch_unwind(AssertUnwindSafe(|| match serde_json::from_slice(request.to_bytes()) {
        Ok(request) => answer(engine, request),
        Err(e) => json!({ "ok": false, "error": e.to_string() }),
    }));
    respond(reply.unwrap_or_else(|_| json!({ "ok": false, "error": "internal error" })))
}

/// # Safety
/// `reply` must come from `shuvro_call` and not have been released.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn shuvro_release(reply: *mut c_char) {
    if !reply.is_null() {
        drop(unsafe { CString::from_raw(reply) });
    }
}

/// # Safety
/// `engine` must come from `shuvro_new` and not have been freed.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn shuvro_free(engine: *mut Engine) {
    if !engine.is_null() {
        drop(unsafe { Box::from_raw(engine) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn call(engine: *mut Engine, request: &str) -> Value {
        let request = CString::new(request).unwrap();
        unsafe {
            let reply = shuvro_call(engine, request.as_ptr());
            let value = serde_json::from_slice(CStr::from_ptr(reply).to_bytes()).unwrap();
            shuvro_release(reply);
            value
        }
    }

    #[test]
    fn round_trip() {
        let engine = unsafe { shuvro_new(std::ptr::null()) };
        for key in ["a", "m", "i"] {
            call(engine, &format!(r#"{{"do":"type","session":7,"text":"{key}"}}"#));
        }
        let reply = call(engine, r#"{"do":"space","session":7}"#);
        assert_eq!(reply["commit"], "আমি");
        assert_eq!(reply["handled"], false);
        assert_eq!(call(engine, r#"{"do":"sync"}"#)["ok"], true);
        assert_eq!(call(engine, r#"{"do":"settings","settings":{"emoji":true}}"#)["ok"], true);
        for bad in ["", "{}", "[1]", r#"{"do":"dance"}"#, r#"{"do":"type"}"#] {
            assert_eq!(call(engine, bad)["ok"], false, "{bad}");
        }
        unsafe {
            shuvro_release(std::ptr::null_mut());
            assert!(shuvro_call(std::ptr::null_mut(), c"{}".as_ptr()).is_null());
            assert!(shuvro_call(engine, std::ptr::null()).is_null());
            shuvro_free(engine);
            shuvro_free(std::ptr::null_mut());
        }
    }
}
