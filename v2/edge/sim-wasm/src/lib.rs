//! Thin `wasm-bindgen` wrapper over [`sim_session::SimHost`].

use sim_session::SimHost;
use wasm_bindgen::prelude::wasm_bindgen;

/// Browser/Worker simulation handle matching the desktop `napi-sim` contract.
#[wasm_bindgen]
pub struct WasmSimHost {
    inner: SimHost,
}

#[wasm_bindgen]
impl WasmSimHost {
    /// Creates a new simulation host initialized with a 64-bit decimal seed string.
    ///
    /// Falls back to the default seed if `seed_decimal` is omitted or invalid.
    #[wasm_bindgen(constructor)]
    #[must_use]
    pub fn new(seed_decimal: Option<String>) -> Self {
        let seed = seed_decimal
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(20_261_223);
        Self {
            inner: SimHost::new(seed),
        }
    }

    /// Processes one UTF-8 JSON `WireRequest` and returns UTF-8 JSON `Reply`.
    pub fn post(&mut self, bytes: &[u8]) -> Vec<u8> {
        self.inner.post(bytes)
    }

    /// Advances the simulation by one season synchronously on the Worker loop.
    pub fn step(&mut self) -> Vec<u8> {
        self.inner.step()
    }
}
