//! Thin `wasm-bindgen` wrapper over [`sim_session::SimHost`].

use std::sync::atomic::{AtomicBool, Ordering};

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
    last_reply_was_error: AtomicBool,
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
            last_reply_was_error: AtomicBool::new(false),
        }
    }

    /// Processes one UTF-8 JSON `WireRequest` and returns UTF-8 JSON `Reply`.
    pub fn post(&mut self, bytes: &[u8]) -> Vec<u8> {
        let (out, is_err) = self.inner.post_with_status(bytes);
        self.last_reply_was_error.store(is_err, Ordering::Relaxed);
        out
    }

    /// Raw-bytes fast-path alias of [`Self::post`] for `rawBytes: true` Web Worker frames (`T-147`).
    ///
    /// Updates [`Self::last_reply_was_error`] so callers can skip worker-side `JSON.parse`.
    pub fn handle_bytes(&mut self, bytes: &[u8]) -> Vec<u8> {
        self.post(bytes)
    }

    /// Read-only raw-bytes view query over `&self` (`WireRequest::View` or bare `ViewReq`) (`T-147`).
    ///
    /// Updates [`Self::last_reply_was_error`] so callers can inspect status without `JSON.parse`.
    #[must_use]
    pub fn view_bytes(&self, bytes: &[u8]) -> Vec<u8> {
        let (out, is_err) = self.inner.view_bytes_with_status(bytes);
        self.last_reply_was_error.store(is_err, Ordering::Relaxed);
        out
    }

    /// Returns `true` when the most recent [`Self::post`], [`Self::handle_bytes`],
    /// [`Self::view_bytes`], or [`Self::step`] returned `Reply::Error` or `Reply::SimFault`,
    /// allowing `rawBytes` workers to skip `JSON.parse`.
    #[must_use]
    pub fn last_reply_was_error(&self) -> bool {
        self.last_reply_was_error.load(Ordering::Relaxed)
    }

    /// Current calendar year (`T-147` zero-parse worker metadata).
    #[must_use]
    pub fn current_year(&self) -> i32 {
        self.inner.year()
    }

    /// Current season index (`T-147` zero-parse worker metadata).
    #[must_use]
    pub fn current_season(&self) -> u32 {
        self.inner.season()
    }

    /// Advances the simulation by one season synchronously on the Worker loop.
    pub fn step(&mut self) -> Vec<u8> {
        let out = self.inner.step();
        let is_err =
            out.starts_with(br#"{"kind":"error""#) || out.starts_with(br#"{"kind":"sim_fault""#);
        self.last_reply_was_error.store(is_err, Ordering::Relaxed);
        out
    }
}

#[cfg(test)]
mod tests {
    use super::WasmSimHost;

    #[test]
    fn raw_bytes_helpers_match_post_and_track_status() {
        let mut host = WasmSimHost::new(Some("4242".to_owned()));
        let ping = br#"{"kind":"command","command":{"kind":"ping","nonce":"n1"},"locale":null}"#;
        let a = host.post(ping);
        assert!(!host.last_reply_was_error());
        let b = host.handle_bytes(ping);
        assert!(!host.last_reply_was_error());
        assert_eq!(a, b);

        let view_req = br#"{"kind":"view","view":{"kind":"hud_summary"},"locale":null}"#;
        let via_post = host.post(view_req);
        let via_view = host.view_bytes(view_req);
        assert_eq!(via_post, via_view);
        assert!(!host.last_reply_was_error());
        assert_eq!(host.current_year(), 0);
        assert_eq!(host.current_season(), 1);

        let bad = br#"{"kind":"command","command":{"kind":"definitely_invalid"},"locale":null}"#;
        let err_bytes = host.handle_bytes(bad);
        assert!(host.last_reply_was_error());
        assert!(std::str::from_utf8(&err_bytes).is_ok_and(|s| s.contains(r#""kind":"error""#)));

        // RC-W4R6-10: `view_bytes` updates `last_reply_was_error` on both error and success,
        // and accepts `ViewReq::Settings` with a locale override identically to `post()`.
        let ok_settings = br#"{"kind":"view","view":{"kind":"settings"},"locale":"vi"}"#;
        let post_settings = host.post(ok_settings);
        let view_settings = host.view_bytes(ok_settings);
        assert_eq!(post_settings, view_settings);
        assert!(!host.last_reply_was_error());

        let bad_view = host.view_bytes(br#"{"not":"valid"}"#);
        assert!(host.last_reply_was_error());
        assert!(std::str::from_utf8(&bad_view).is_ok_and(|s| s.contains(r#""kind":"error""#)));

        let _ = host.view_bytes(view_req);
        assert!(!host.last_reply_was_error());
    }
}
