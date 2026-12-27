//! Regression tests locking `WasmSimHost` byte-for-byte parity with `SimHost`.

use sim_session::SimHost;
use sim_wasm::WasmSimHost;

const PING_REQ: &[u8] =
    br#"{"kind":"command","command":{"kind":"ping","nonce":"parity_0"},"locale":"en"}"#;
const WORLD_SUMMARY_REQ: &[u8] =
    br#"{"kind":"view","view":{"kind":"world_summary"},"locale":"en"}"#;

#[test]
fn wasm_host_matches_sim_host_on_initial_ping_and_step() {
    let mut native = SimHost::new(20_261_223);
    let mut wasm = WasmSimHost::new(Some("20261223".to_owned()));

    let native_ping = native.post(PING_REQ);
    let wasm_ping = wasm.post(PING_REQ);
    assert_eq!(native_ping, wasm_ping);

    let expected_ping =
        br#"{"kind":"pong","protocol":"v2-wave1","nonce":"parity_0","state_hash":"12568477125119616854"}"#;
    assert_eq!(wasm_ping.as_slice(), expected_ping);

    assert_eq!(native.step(), wasm.step());
    assert_eq!(native.post(WORLD_SUMMARY_REQ), wasm.post(WORLD_SUMMARY_REQ));
}

#[test]
fn wasm_host_default_and_invalid_seed_fallback_matches_default_sim_host() {
    let mut native = SimHost::default();
    let mut wasm_none = WasmSimHost::new(None);
    let mut wasm_bad = WasmSimHost::new(Some("invalid_seed".to_owned()));

    let expected = native.post(PING_REQ);
    assert_eq!(wasm_none.post(PING_REQ), expected);
    assert_eq!(wasm_bad.post(PING_REQ), expected);
}
