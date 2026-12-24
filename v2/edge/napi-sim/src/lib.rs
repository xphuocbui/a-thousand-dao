//! Synchronous N-API v3 wrapper over [`sim_session::SimHost`].
//!
//! Runs directly on Electron's `utilityProcess` JS event loop with zero inner
//! Rust threads, zero `Buffer::from_external`, and `catch_unwind` at every
//! exported boundary.

use std::panic::{AssertUnwindSafe, catch_unwind};

use napi::bindgen_prelude::Uint8Array;
use napi_derive::napi;
use sim_session::SimHost;

/// Synchronous simulation addon exposed to `sim-process.js`.
#[napi]
pub struct SimAddon {
    inner: SimHost,
    poisoned: bool,
}

#[napi]
impl SimAddon {
    /// Creates a new simulation host initialized from an optional decimal seed string.
    #[napi(constructor)]
    pub fn new(seed_decimal: Option<String>) -> Self {
        let seed = seed_decimal
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(20_261_223);
        Self {
            inner: SimHost::new(seed),
            poisoned: false,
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
                Uint8Array::from(fault_json("panic caught in SimAddon::post"))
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
            Ok(Ok(count)) => Uint8Array::from(
                format!(r#"{{"ok":true,"active_json_count":{count}}}"#).into_bytes(),
            ),
            Ok(Err(msg)) => {
                let escaped = msg.replace('\\', "\\\\").replace('"', "\\\"");
                Uint8Array::from(format!(r#"{{"ok":false,"error":"{escaped}"}}"#).into_bytes())
            }
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json("panic caught in SimAddon::load_game_data_dir"))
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
                    r#"{{"ok":true,"living_count":{},"province_count":{},"sect_count":{}}}"#,
                    summary.living_count, summary.province_count, summary.sect_count
                )
                .into_bytes(),
            ),
            Ok(Err(msg)) => {
                let escaped = msg.replace('\\', "\\\\").replace('"', "\\\"");
                Uint8Array::from(format!(r#"{{"ok":false,"error":"{escaped}"}}"#).into_bytes())
            }
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json(
                    "panic caught in SimAddon::import_godot_json_bytes",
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
                    r#"{{"ok":true,"living_count":{},"province_count":{},"sect_count":{}}}"#,
                    summary.living_count, summary.province_count, summary.sect_count
                )
                .into_bytes(),
            ),
            Ok(Err(msg)) => {
                let escaped = msg.replace('\\', "\\\\").replace('"', "\\\"");
                Uint8Array::from(format!(r#"{{"ok":false,"error":"{escaped}"}}"#).into_bytes())
            }
            Err(_) => {
                self.poisoned = true;
                Uint8Array::from(fault_json("panic caught in SimAddon::load_ttd2_bytes"))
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
                Uint8Array::from(fault_json("panic caught in SimAddon::step"))
            }
        }
    }
}

fn fault_json(reason: &str) -> Vec<u8> {
    format!(r#"{{"kind":"sim_fault","reason":"{reason}"}}"#).into_bytes()
}
