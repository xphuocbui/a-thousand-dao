//! Synchronous N-API v3 wrapper over [`sim_session::SimHost`].
//!
//! Runs directly on Electron's `utilityProcess` JS event loop with zero inner
//! Rust threads, zero `Buffer::from_external`, and `catch_unwind` at every
//! exported boundary.

use std::fmt::Write as _;
use std::panic::{AssertUnwindSafe, catch_unwind};

use napi::bindgen_prelude::Uint8Array;
use napi_derive::napi;
use sim_session::SimHost;

/// Synchronous simulation addon exposed to `sim-process.js`.
#[napi]
pub struct SimAddon {
    inner: SimHost,
    poisoned: bool,
    last_data_dir: Option<String>,
}

#[napi]
impl SimAddon {
    /// Creates a new simulation host initialized from an optional 64-bit decimal seed string.
    ///
    /// Falls back to the default seed (`20_261_223`) if `seed_decimal` is omitted or invalid,
    /// matching `sim-wasm`.
    #[napi(constructor)]
    pub fn new(seed_decimal: Option<String>) -> napi::Result<Self> {
        let seed = seed_decimal
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(20_261_223);
        let inner = catch_unwind(AssertUnwindSafe(|| SimHost::new(seed))).map_err(|_| {
            napi::Error::from_reason("panic caught in SimAddon::new (instance poisoned)")
        })?;
        Ok(Self {
            inner,
            poisoned: false,
            last_data_dir: None,
        })
    }

    /// Reinitializes the underlying [`SimHost`], reloads previously loaded `GameData` if any,
    /// and clears panic poisoning on success.
    ///
    /// Falls back to the default seed (`20_261_223`) if `seed_decimal` is omitted or invalid,
    /// matching `sim-wasm`. A recoverable `GameData` reload error leaves `self.inner` and
    /// `self.poisoned` intact (returning `error_json` if healthy, or `fault_json` if already
    /// poisoned).
    #[napi]
    pub fn reset(&mut self, seed_decimal: Option<String>) -> Uint8Array {
        let seed = seed_decimal
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(20_261_223);
        let data_dir = self.last_data_dir.clone();
        match catch_unwind(AssertUnwindSafe(|| {
            let mut host = SimHost::new(seed);
            if let Some(ref dir) = data_dir {
                host.load_game_data_dir(std::path::Path::new(dir))?;
            }
            Ok::<SimHost, String>(host)
        })) {
            Ok(Ok(host)) => {
                self.inner = host;
                self.poisoned = false;
                Uint8Array::from(br#"{"ok":true,"reset":true}"#.to_vec())
            }
            Ok(Err(msg)) => {
                let reason = format!("SimAddon::reset failed reloading GameData: {msg}");
                if self.poisoned {
                    Uint8Array::from(fault_json(&reason))
                } else {
                    Uint8Array::from(error_json(&reason))
                }
            }
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::reset (instance poisoned)",
                ))
            }
        }
    }

    /// Processes one UTF-8 JSON `WireRequest` byte array and returns a UTF-8 JSON `Reply`.
    ///
    /// Wraps execution in `catch_unwind`; a caught panic poisons the instance
    /// and returns a structured `sim_fault` JSON payload instead of aborting Node.
    #[napi]
    pub fn post(&mut self, bytes: Uint8Array) -> Uint8Array {
        if self.poisoned {
            return Uint8Array::from(fault_json("instance poisoned after prior panic"));
        }
        let input = bytes.as_ref();
        match catch_unwind(AssertUnwindSafe(|| self.inner.post(input))) {
            Ok(out) => Uint8Array::from(out),
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::post (instance poisoned)",
                ))
            }
        }
    }

    /// Loads static `GameData` directly from a filesystem directory, bypassing JS IPC JSON cloning.
    #[napi]
    pub fn load_game_data_dir(&mut self, dir_path: String) -> Uint8Array {
        if self.poisoned {
            return Uint8Array::from(fault_json("instance poisoned after prior panic"));
        }
        match catch_unwind(AssertUnwindSafe(|| {
            self.inner
                .load_game_data_dir(std::path::Path::new(&dir_path))
        })) {
            Ok(Ok(count)) => {
                self.last_data_dir = Some(dir_path);
                Uint8Array::from(
                    format!(r#"{{"ok":true,"active_json_count":{count}}}"#).into_bytes(),
                )
            }
            Ok(Err(msg)) => Uint8Array::from(error_json(&msg)),
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::load_game_data_dir (instance poisoned)",
                ))
            }
        }
    }

    /// Imports a raw Godot v3 JSON save byte buffer directly, bypassing JS string cloning.
    #[napi]
    pub fn import_godot_json_bytes(&mut self, bytes: Uint8Array) -> Uint8Array {
        if self.poisoned {
            return Uint8Array::from(fault_json("instance poisoned after prior panic"));
        }
        let input = bytes.as_ref();
        match catch_unwind(AssertUnwindSafe(|| {
            self.inner.import_godot_json_bytes(input)
        })) {
            Ok(Ok(summary)) => Uint8Array::from(
                format!(
                    r#"{{"ok":true,"year":{},"season":{},"living_count":{},"province_count":{},"sect_count":{}}}"#,
                    summary.year,
                    summary.season,
                    summary.living_count,
                    summary.province_count,
                    summary.sect_count
                )
                .into_bytes(),
            ),
            Ok(Err(msg)) => Uint8Array::from(error_json(&msg)),
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::import_godot_json_bytes (instance poisoned)",
                ))
            }
        }
    }

    /// Loads a raw binary `TTD2` world archive directly, bypassing base64/JSON JS IPC overhead.
    #[napi]
    pub fn load_ttd2_bytes(&mut self, bytes: Uint8Array) -> Uint8Array {
        if self.poisoned {
            return Uint8Array::from(fault_json("instance poisoned after prior panic"));
        }
        let input = bytes.as_ref();
        match catch_unwind(AssertUnwindSafe(|| self.inner.load_ttd2_bytes(input))) {
            Ok(Ok(summary)) => Uint8Array::from(
                format!(
                    r#"{{"ok":true,"year":{},"season":{},"living_count":{},"province_count":{},"sect_count":{}}}"#,
                    summary.year,
                    summary.season,
                    summary.living_count,
                    summary.province_count,
                    summary.sect_count
                )
                .into_bytes(),
            ),
            Ok(Err(msg)) => Uint8Array::from(error_json(&msg)),
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::load_ttd2_bytes (instance poisoned)",
                ))
            }
        }
    }

    /// Advances the simulation by one season synchronously.
    #[napi]
    pub fn step(&mut self) -> Uint8Array {
        if self.poisoned {
            return Uint8Array::from(fault_json("instance poisoned after prior panic"));
        }
        match catch_unwind(AssertUnwindSafe(|| self.inner.step())) {
            Ok(out) => Uint8Array::from(out),
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::step (instance poisoned)",
                ))
            }
        }
    }
}

/// Escapes all RFC 8259 control characters, quotes, and backslashes for JSON string values.
fn json_escape(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 8);
    for ch in input.chars() {
        match ch {
            '"' => out.push_str(r#"\""#),
            '\\' => out.push_str(r"\\"),
            '\u{08}' => out.push_str(r"\b"),
            '\u{0c}' => out.push_str(r"\f"),
            '\n' => out.push_str(r"\n"),
            '\r' => out.push_str(r"\r"),
            '\t' => out.push_str(r"\t"),
            c if (c as u32) < 0x20 => {
                let _ = write!(out, r"\u{:04x}", c as u32);
            }
            c => out.push(c),
        }
    }
    out
}

fn error_json(msg: &str) -> Vec<u8> {
    let escaped = json_escape(msg);
    format!(r#"{{"ok":false,"error":"{escaped}"}}"#).into_bytes()
}

fn fault_json(reason: &str) -> Vec<u8> {
    let escaped = json_escape(reason);
    format!(r#"{{"kind":"sim_fault","poisoned":true,"reason":"{escaped}"}}"#).into_bytes()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn json_escape_handles_multiline_and_control_chars() {
        let raw = "bad \"quote\" \\ path\nline2\r\t\u{0000}\u{001f}";
        let escaped = json_escape(raw);
        assert_eq!(escaped, r#"bad \"quote\" \\ path\nline2\r\t\u0000\u001f"#);
    }

    #[test]
    fn error_and_fault_json_escape_payloads() {
        let err = String::from_utf8(error_json("line1\n\"line2\"")).unwrap_or_default();
        assert_eq!(err, r#"{"ok":false,"error":"line1\n\"line2\""}"#);
        let fault = String::from_utf8(fault_json("boom\t\\x")).unwrap_or_default();
        assert_eq!(
            fault,
            r#"{"kind":"sim_fault","poisoned":true,"reason":"boom\t\\x"}"#
        );
    }

    #[test]
    fn reset_recoverable_reload_error_preserves_healthy_instance() {
        let mut addon = SimAddon::new(Some("not-a-number".to_owned())).expect("default fallback");
        addon.last_data_dir = Some("__nonexistent_ttd_data_dir_wave14__".to_owned());
        let res = addon.reset(None);
        let text = String::from_utf8(res.to_vec()).unwrap_or_default();
        assert!(text.contains(r#""ok":false"#), "got: {text}");
        assert!(!addon.poisoned, "healthy addon must not be poisoned");
        let ping = addon.post(Uint8Array::from(
            br#"{"kind":"command","command":{"kind":"ping","nonce":"ok"},"locale":"en"}"#.to_vec(),
        ));
        let ping_text = String::from_utf8(ping.to_vec()).unwrap_or_default();
        assert!(ping_text.contains(r#""kind":"pong""#), "got: {ping_text}");

        addon.poisoned = true;
        let poisoned_res = addon.reset(None);
        let poisoned_text = String::from_utf8(poisoned_res.to_vec()).unwrap_or_default();
        assert!(
            poisoned_text.contains(r#""kind":"sim_fault""#)
                && poisoned_text.contains(r#""poisoned":true"#),
            "already-poisoned addon must emit fault_json on failed reset, got: {poisoned_text}"
        );
    }
}
