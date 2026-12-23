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
