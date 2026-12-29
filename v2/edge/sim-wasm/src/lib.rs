//! Thin `wasm-bindgen` wrapper over [`sim_session::SimHost`].

use sim_session::SimHost;
use wasm_bindgen::prelude::wasm_bindgen;

#[cfg(all(target_arch = "wasm32", debug_assertions))]
#[wasm_bindgen]
extern "C" {
    #[wasm_bindgen(js_namespace = console, js_name = error)]
    fn console_error(msg: &str);
}

#[cfg(all(target_arch = "wasm32", debug_assertions))]
fn install_panic_hook() {
    use std::sync::Once;
    static PANIC_HOOK_ONCE: Once = Once::new();
    PANIC_HOOK_ONCE.call_once(|| {
        std::panic::set_hook(Box::new(|info| {
            let loc = info
                .location()
                .map(|l| format!("{}:{}:{}", l.file(), l.line(), l.column()))
                .unwrap_or_else(|| "unknown location".to_owned());
            let msg = format!("[sim-wasm panic] {info} ({loc})");
            console_error(&msg);
        }));
    });
}

#[cfg(not(all(target_arch = "wasm32", debug_assertions)))]
fn install_panic_hook() {}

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
        install_panic_hook();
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
