//! Isolated Steamworks N-API v3 addon (ZERO `sim-*` dependencies).
//!
//! Runs strictly in Electron's main process. Every Steam boundary is guarded
//! by `catch_unwind`; three caught panics disable Steam for the remainder of
//! the session, and an unavailable Steam client falls back gracefully offline.

pub mod cloud_sync;
pub mod input_actions;
mod meta_json;
mod sha256;

use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use napi_derive::napi;
use steamworks::{AppId, CallbackHandle, Client, GameOverlayActivated};

pub use cloud_sync::{CloudSaveDigest, CloudSyncReport};
pub use input_actions::{SteamAnalogAction, SteamDigitalAction, SteamInputSnapshot};

/// Maximum tolerated panics before disabling Steam for the session.
const MAX_STEAM_PANICS: u32 = 3;

struct SteamState {
    client: Option<Client>,
    overlay_cb: Option<CallbackHandle>,
    overlay_active: Arc<AtomicBool>,
    input_initialized: bool,
    callbacks_in_flight: bool,
    shutdown_pending: bool,
    callback_panics: u32,
    disabled: bool,
}

static STEAM_STATE: Mutex<Option<SteamState>> = Mutex::new(None);

fn with_state<R>(f: impl FnOnce(&mut SteamState) -> R) -> R {
    let mut guard = match STEAM_STATE.lock() {
        Ok(g) => g,
        Err(poisoned) => poisoned.into_inner(),
    };
    let state = guard.get_or_insert_with(|| SteamState {
        client: None,
        overlay_cb: None,
        overlay_active: Arc::new(AtomicBool::new(false)),
        input_initialized: false,
        callbacks_in_flight: false,
        shutdown_pending: false,
        callback_panics: 0,
        disabled: false,
    });
    f(state)
}

/// Result object returned by [`steam_init`].
#[napi(object)]
pub struct SteamInitResult {
    /// `true` when the live Steam client initialized cleanly.
    pub initialized: bool,
    /// `true` when operating in offline/NullSteam fallback mode.
    pub offline: bool,
    /// Optional diagnostic explaining offline fallback or error.
    pub reason: Option<String>,
}

/// Result object returned by [`steam_run_callbacks`].
#[napi(object)]
pub struct SteamCallbackResult {
    /// `true` when callbacks ran against a live client.
    pub active: bool,
    /// `true` when Steam has been disabled after repeated panics.
    pub disabled: bool,
    /// Cumulative number of caught panics in this process.
    pub panic_count: u32,
}

/// Restarts the app via Steam if launched outside the Steam client.
///
/// Returns `false` when Steam is unavailable or if a panic is caught across FFI.
#[napi]
pub fn steam_restart_app_if_necessary(app_id: u32) -> bool {
    catch_unwind(AssertUnwindSafe(|| {
        steamworks::restart_app_if_necessary(AppId(app_id))
    }))
    .unwrap_or(false)
}

/// Initializes Steamworks pre-`whenReady`, returning gracefully offline when unavailable.
#[napi]
pub fn steam_init(app_id: Option<u32>) -> SteamInitResult {
    let outcome = catch_unwind(AssertUnwindSafe(|| {
        with_state(|state| {
            if state.disabled {
                return SteamInitResult {
                    initialized: false,
                    offline: true,
                    reason: Some("steam disabled after repeated panics".to_owned()),
                };
            }
            if state.shutdown_pending {
                return SteamInitResult {
                    initialized: false,
                    offline: true,
                    reason: Some("steam shutdown pending".to_owned()),
                };
            }
            if state.client.is_some() || state.callbacks_in_flight {
                return SteamInitResult {
                    initialized: true,
                    offline: false,
                    reason: None,
                };
            }
            let init = match app_id {
                Some(id) => Client::init_app(AppId(id)),
                None => Client::init(),
            };
            match init {
                Ok(client) => {
                    let overlay_flag = Arc::clone(&state.overlay_active);
                    let cb = client.register_callback(move |ev: GameOverlayActivated| {
                        overlay_flag.store(ev.active, Ordering::Relaxed);
                    });
                    state.overlay_cb = Some(cb);
                    state.overlay_active.store(false, Ordering::Relaxed);
                    state.input_initialized = false;
                    state.client = Some(client);
                    SteamInitResult {
                        initialized: true,
                        offline: false,
                        reason: None,
                    }
                }
                Err(err) => SteamInitResult {
                    initialized: false,
                    offline: true,
                    reason: Some(err.to_string()),
                },
            }
        })
    }));

    outcome.unwrap_or_else(|_| {
        with_state(|state| {
            state.callback_panics = state.callback_panics.saturating_add(1);
            if state.callback_panics >= MAX_STEAM_PANICS {
                state.disabled = true;
                clear_live_client_if_disabled(state);
            }
        });
        SteamInitResult {
            initialized: false,
            offline: true,
            reason: Some("panic caught during steam_init".to_owned()),
        }
    })
}

fn record_ffi_outcome<T>(
    panics: &mut u32,
    disabled: &mut bool,
    run: impl FnOnce() -> T,
) -> Option<T> {
    if *disabled {
        return None;
    }
    match catch_unwind(AssertUnwindSafe(run)) {
        Ok(value) => Some(value),
        Err(_) => {
            *panics = panics.saturating_add(1);
            if *panics >= MAX_STEAM_PANICS {
                *disabled = true;
            }
            None
        }
    }
}

fn run_callback_with_circuit_breaker(
    panics: &mut u32,
    disabled: &mut bool,
    active: bool,
    run: impl FnOnce(),
) -> SteamCallbackResult {
    if *disabled {
        return SteamCallbackResult {
            active: false,
            disabled: true,
            panic_count: *panics,
        };
    }
    if !active {
        return SteamCallbackResult {
            active: false,
            disabled: false,
            panic_count: *panics,
        };
    }
    let _ = record_ffi_outcome(panics, disabled, run);
    SteamCallbackResult {
        active: !*disabled,
        disabled: *disabled,
        panic_count: *panics,
    }
}

fn shutdown_input_if_initialized(state: &mut SteamState) {
    if state.input_initialized {
        if let Some(ref c) = state.client {
            let _ = catch_unwind(AssertUnwindSafe(|| {
                c.input().shutdown();
            }));
        }
        state.input_initialized = false;
    }
}

fn clear_live_client_if_disabled(state: &mut SteamState) {
    if state.disabled {
        state.overlay_active.store(false, Ordering::Relaxed);
        let cb = state.overlay_cb.take();
        let _ = catch_unwind(AssertUnwindSafe(|| drop(cb)));
        shutdown_input_if_initialized(state);
        let client = state.client.take();
        let _ = catch_unwind(AssertUnwindSafe(|| drop(client)));
    }
}

/// Pumps pending Steam callbacks (expected on a 33 ms main-process timer).
#[napi]
pub fn steam_run_callbacks() -> SteamCallbackResult {
    let (client, prior_panics, prior_disabled) = with_state(|state| {
        if state.disabled {
            return (None, state.callback_panics, true);
        }
        if state.callbacks_in_flight || state.client.is_none() {
            return (None, state.callback_panics, false);
        }
        state.callbacks_in_flight = true;
        (state.client.take(), state.callback_panics, false)
    });
    if prior_disabled {
        return SteamCallbackResult {
            active: false,
            disabled: true,
            panic_count: prior_panics,
        };
    }
    let Some(live_client) = client else {
        return SteamCallbackResult {
            active: false,
            disabled: false,
            panic_count: prior_panics,
        };
    };
    // Release STEAM_STATE across run_callbacks() FFI to prevent re-entrancy deadlocks.
    let mut local_panics = prior_panics;
    let mut local_disabled = false;
    let cb_res =
        run_callback_with_circuit_breaker(&mut local_panics, &mut local_disabled, true, || {
            live_client.run_callbacks();
        });
    let panic_delta = local_panics.saturating_sub(prior_panics);
    with_state(|state| {
        state.callbacks_in_flight = false;
        if panic_delta > 0 {
            state.callback_panics = state.callback_panics.saturating_add(panic_delta);
            if state.callback_panics >= MAX_STEAM_PANICS {
                state.disabled = true;
            }
        }
        state.client = Some(live_client);
        if state.disabled || state.shutdown_pending {
            state.shutdown_pending = false;
            drop_client_handles(state);
        }
        SteamCallbackResult {
            active: cb_res.active && !state.disabled && state.client.is_some(),
            disabled: state.disabled,
            panic_count: state.callback_panics,
        }
    })
}

fn drop_client_handles(state: &mut SteamState) {
    state.overlay_active.store(false, Ordering::Relaxed);
    let cb = state.overlay_cb.take();
    let _ = catch_unwind(AssertUnwindSafe(|| drop(cb)));
    shutdown_input_if_initialized(state);
    let client = state.client.take();
    let _ = catch_unwind(AssertUnwindSafe(|| drop(client)));
}

/// Outcome of [`lease_client`]: whether a live Steam client could be checked out of
/// `STEAM_STATE` for an FFI call made *without* holding the state mutex.
enum Lease {
    /// Steam was disabled by the panic circuit breaker.
    Disabled,
    /// Another leased FFI call (or `steam_run_callbacks`) is in flight.
    Busy,
    /// No live client (offline / NullSteam fallback).
    Offline,
    /// Live client, prior panic count, and prior `input_initialized` flag.
    Live(Client, u32, bool),
}

/// Busy-flag take step (RC15-6-28): moves the client out of `STEAM_STATE` and marks
/// `callbacks_in_flight` so the mutex is NOT held across Steamworks FFI, matching
/// [`steam_run_callbacks`]. Pair every `Lease::Live` with [`release_client`].
fn lease_client() -> Lease {
    with_state(|state| {
        if state.disabled {
            return Lease::Disabled;
        }
        if state.callbacks_in_flight {
            return Lease::Busy;
        }
        match state.client.take() {
            None => Lease::Offline,
            Some(client) => {
                state.callbacks_in_flight = true;
                Lease::Live(client, state.callback_panics, state.input_initialized)
            }
        }
    })
}

/// Relock step of the busy-flag pattern: returns the client, clears the in-flight flag, folds
/// `panic_delta` caught during the FFI call into the circuit breaker and honours a
/// `steam_shutdown` that arrived meanwhile.
fn release_client(client: Client, panic_delta: u32, input_initialized: Option<bool>) {
    with_state(|state| {
        state.callbacks_in_flight = false;
        if let Some(init) = input_initialized {
            state.input_initialized = init;
        }
        if panic_delta > 0 {
            state.callback_panics = state.callback_panics.saturating_add(panic_delta);
            if state.callback_panics >= MAX_STEAM_PANICS {
                state.disabled = true;
            }
        }
        state.client = Some(client);
        if state.disabled || state.shutdown_pending {
            state.shutdown_pending = false;
            drop_client_handles(state);
        }
    });
}

fn finalize_cloud_report(saves_dir: &str, status: Result<(bool, bool), &str>) -> CloudSyncReport {
    match status {
        Ok((offline, cloud_enabled)) => {
            cloud_sync::verify_saves_dir(saves_dir, offline, cloud_enabled)
        }
        Err(disabled_reason) => {
            let mut report = cloud_sync::verify_saves_dir(saves_dir, true, false);
            report.ok = false;
            report.reason = Some(match report.reason {
                Some(file_reason) => format!("{file_reason}; {disabled_reason}"),
                None => disabled_reason.to_owned(),
            });
            report
        }
    }
}

/// Verifies `.ttd2` save integrity via SHA-256 before exit / Steam Cloud Auto-Cloud sync.
///
/// Steam Auto-Cloud handles directory synchronization of `userData/saves/` on process exit
/// after this verification pass (coupled with Electron main quarantining any `rejected_blank`
/// files out of `userData/saves/` before exit); no duplicate `ISteamRemoteStorage::file_write`
/// is issued unless remote-storage API mode is explicitly adopted. Always validates local
/// `.ttd2` files even when Steam is disabled or panicked so corrupt saves are quarantined
/// before upload.
#[napi]
pub fn steam_cloud_verify_and_sync(saves_dir: String) -> CloudSyncReport {
    let status = match lease_client() {
        Lease::Disabled => Err("steam disabled after repeated panics"),
        Lease::Busy => Err("steam callbacks in flight"),
        Lease::Offline => Ok((true, false)),
        Lease::Live(client, prior_panics, _) => {
            // STEAM_STATE is released across the remote-storage FFI calls.
            let mut panics = prior_panics;
            let mut disabled = false;
            let outcome = record_ffi_outcome(&mut panics, &mut disabled, || {
                let rs = client.remote_storage();
                rs.is_cloud_enabled_for_app() && rs.is_cloud_enabled_for_account()
            });
            release_client(client, panics.saturating_sub(prior_panics), None);
            match outcome {
                Some(cloud_enabled) => Ok((false, cloud_enabled)),
                None => Err("panic caught during steam_cloud_verify_and_sync"),
            }
        }
    };
    finalize_cloud_report(&saves_dir, status)
}

/// Polls all 14 named Steam Input actions, returning an empty offline snapshot when unavailable.
#[napi]
pub fn steam_input_poll() -> SteamInputSnapshot {
    let Lease::Live(client, prior_panics, mut input_init) = lease_client() else {
        return input_actions::offline_snapshot();
    };
    // STEAM_STATE is released across the Steam Input FFI poll.
    let mut panics = prior_panics;
    let mut disabled = false;
    let outcome = record_ffi_outcome(&mut panics, &mut disabled, || {
        input_actions::poll_live(&client, &mut input_init)
    });
    release_client(
        client,
        panics.saturating_sub(prior_panics),
        Some(input_init),
    );
    outcome.unwrap_or_else(input_actions::offline_snapshot)
}

/// Unlocks a Steam achievement by API name and stores stats; returns `false` offline or on failure.
#[napi]
pub fn steam_unlock_achievement(id: String) -> bool {
    if id.is_empty() || id.contains('\0') {
        return false;
    }
    let Lease::Live(client, prior_panics, _) = lease_client() else {
        return false;
    };
    // STEAM_STATE is released across the achievement/stats FFI calls.
    let mut panics = prior_panics;
    let mut disabled = false;
    let outcome = record_ffi_outcome(&mut panics, &mut disabled, || {
        let stats = client.user_stats();
        let set_ok = stats.achievement(&id).set().is_ok();
        if !set_ok {
            return false;
        }
        stats.store_stats().is_ok()
    });
    release_client(client, panics.saturating_sub(prior_panics), None);
    outcome.unwrap_or(false)
}

/// Returns `true` when the Steam Overlay is currently active; safely returns `false` offline.
#[napi]
pub fn steam_is_overlay_active() -> bool {
    with_state(|state| {
        if state.disabled || (state.client.is_none() && !state.callbacks_in_flight) {
            return false;
        }
        record_ffi_outcome(&mut state.callback_panics, &mut state.disabled, || {
            state.overlay_active.load(Ordering::Relaxed)
        })
        .unwrap_or(false)
    })
}

/// Shuts down Steamworks cleanly by dropping the held [`Client`] handle and callback.
#[napi]
pub fn steam_shutdown() {
    with_state(|state| {
        if state.callbacks_in_flight {
            state.shutdown_pending = true;
            return;
        }
        drop_client_handles(state);
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn callback_panic_circuit_breaker_disables_after_three_panics() {
        let mut panics = 0;
        let mut disabled = false;

        let r1 = run_callback_with_circuit_breaker(&mut panics, &mut disabled, true, || {
            panic!("forced steam callback panic 1");
        });
        assert!(r1.active);
        assert!(!r1.disabled);
        assert_eq!(r1.panic_count, 1);

        let r2 = run_callback_with_circuit_breaker(&mut panics, &mut disabled, true, || {
            panic!("forced steam callback panic 2");
        });
        assert!(r2.active);
        assert!(!r2.disabled);
        assert_eq!(r2.panic_count, 2);

        let r3 = run_callback_with_circuit_breaker(&mut panics, &mut disabled, true, || {
            panic!("forced steam callback panic 3");
        });
        assert!(!r3.active);
        assert!(r3.disabled);
        assert_eq!(r3.panic_count, 3);

        let mut fourth_invoked = false;
        let r4 = run_callback_with_circuit_breaker(&mut panics, &mut disabled, true, || {
            fourth_invoked = true;
            panic!("should never execute once disabled");
        });
        assert!(!fourth_invoked, "4th callback must be a safe no-op");
        assert!(!r4.active);
        assert!(r4.disabled);
        assert_eq!(r4.panic_count, 3);
    }

    #[test]
    fn callback_offline_is_noop_and_ok_keeps_active() {
        let mut panics = 0;
        let mut disabled = false;
        let mut called = false;

        let offline = run_callback_with_circuit_breaker(&mut panics, &mut disabled, false, || {
            called = true;
        });
        assert!(!called);
        assert!(!offline.active);
        assert!(!offline.disabled);
        assert_eq!(offline.panic_count, 0);

        let live = run_callback_with_circuit_breaker(&mut panics, &mut disabled, true, || {
            called = true;
        });
        assert!(called);
        assert!(live.active);
        assert!(!live.disabled);
        assert_eq!(live.panic_count, 0);
    }

    #[test]
    fn ffi_circuit_breaker_trips_across_mixed_calls() {
        let mut panics = 0;
        let mut disabled = false;

        assert!(record_ffi_outcome(&mut panics, &mut disabled, || 7u32) == Some(7));
        assert!(
            record_ffi_outcome(&mut panics, &mut disabled, || -> u32 { panic!("1") }).is_none()
        );
        assert_eq!(panics, 1);
        assert!(!disabled);
        assert!(
            record_ffi_outcome(&mut panics, &mut disabled, || -> u32 { panic!("2") }).is_none()
        );
        assert!(
            record_ffi_outcome(&mut panics, &mut disabled, || -> u32 { panic!("3") }).is_none()
        );
        assert!(disabled);
        assert!(record_ffi_outcome(&mut panics, &mut disabled, || 99u32).is_none());
    }

    #[test]
    fn clear_live_client_resets_flags_only_when_disabled() {
        let mut state = SteamState {
            client: None,
            overlay_cb: None,
            overlay_active: Arc::new(AtomicBool::new(true)),
            input_initialized: true,
            callbacks_in_flight: false,
            shutdown_pending: false,
            callback_panics: 0,
            disabled: false,
        };
        clear_live_client_if_disabled(&mut state);
        assert!(state.input_initialized);
        assert!(state.overlay_active.load(Ordering::Relaxed));

        state.disabled = true;
        clear_live_client_if_disabled(&mut state);
        assert!(!state.input_initialized);
        assert!(!state.overlay_active.load(Ordering::Relaxed));
        assert!(state.overlay_cb.is_none());
        assert!(state.client.is_none());
    }

    #[test]
    fn cloud_verify_still_scans_and_flags_corrupt_saves_when_steam_disabled() {
        use std::io::Write;
        let dir = std::env::temp_dir().join(format!(
            "ttd_napi_steam_disabled_scan_{}",
            std::process::id()
        ));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).expect("create temp saves dir");

        let meta = br#"{"schema_version":1,"season":1,"seed":"11","label":"Year 1 Season 1"}"#;
        let mut payload = vec![0x04, 0x22, 0x4D, 0x18];
        payload.extend_from_slice(b"valid-lz4-body");
        let mut hasher = sha256::Sha256::new();
        hasher.update(&payload);
        let hash = hasher.finalize_bytes();
        let mut good = Vec::with_capacity(46 + meta.len() + payload.len());
        good.extend_from_slice(cloud_sync::TTD2_MAGIC);
        good.extend_from_slice(&cloud_sync::TTD2_FORMAT_VERSION.to_le_bytes());
        good.extend_from_slice(&(meta.len() as u32).to_le_bytes());
        good.extend_from_slice(&(payload.len() as u32).to_le_bytes());
        good.extend_from_slice(&hash);
        good.extend_from_slice(meta);
        good.extend_from_slice(&payload);

        std::fs::File::create(dir.join("good.ttd2"))
            .expect("create good.ttd2")
            .write_all(&good)
            .expect("write good.ttd2");
        std::fs::File::create(dir.join("blank.ttd2"))
            .expect("create blank.ttd2")
            .write_all(&[0u8; 64])
            .expect("write blank.ttd2");

        let report = finalize_cloud_report(
            &dir.to_string_lossy(),
            Err("steam disabled after repeated panics"),
        );
        let _ = std::fs::remove_dir_all(&dir);

        assert!(!report.ok);
        assert!(report.offline);
        assert!(!report.cloud_enabled);
        assert_eq!(report.verified_count, 1);
        assert_eq!(report.rejected_count, 1);
        let blank = report
            .entries
            .iter()
            .find(|e| e.file_name == "blank.ttd2")
            .expect("blank entry");
        assert!(blank.rejected_blank);
        assert!(
            report
                .reason
                .as_deref()
                .is_some_and(|r| r.contains("steam disabled"))
        );
    }

    #[test]
    fn offline_exports_are_safe_noops() {
        assert!(!steam_is_overlay_active());
        assert!(!steam_unlock_achievement("ACH_FIRST_STEP".to_owned()));
        assert!(!steam_unlock_achievement(String::new()));
        assert!(!steam_unlock_achievement("BAD\0ID".to_owned()));
        let snap = steam_input_poll();
        assert!(snap.offline && !snap.active && snap.digital.is_empty() && snap.analog.is_empty());
    }

    #[test]
    fn callbacks_in_flight_blocks_reentrant_init_and_preserves_overlay_state() {
        with_state(|state| {
            state.callbacks_in_flight = true;
            state.disabled = false;
            state.overlay_active.store(true, Ordering::Relaxed);
        });
        let init = steam_init(Some(480));
        assert!(init.initialized && !init.offline);
        assert!(steam_is_overlay_active());
        assert!(!steam_unlock_achievement("ACH_TEST".to_owned()));
        let snap = steam_input_poll();
        assert!(snap.offline && !snap.active);
        let cloud = steam_cloud_verify_and_sync("__nonexistent_in_flight_dir__".to_owned());
        assert!(!cloud.ok);
        assert!(
            cloud
                .reason
                .as_deref()
                .is_some_and(|r| r.contains("callbacks in flight"))
        );
        with_state(|state| {
            state.callbacks_in_flight = false;
            state.overlay_active.store(false, Ordering::Relaxed);
        });
    }

    #[test]
    fn lease_client_reports_disabled_busy_and_offline_without_leaking_in_flight() {
        // RC15-6-28: only a live client may flip `callbacks_in_flight`.
        with_state(|state| {
            state.disabled = false;
            state.callbacks_in_flight = false;
            state.client = None;
        });
        assert!(matches!(lease_client(), Lease::Offline));
        assert!(!with_state(|state| state.callbacks_in_flight));

        with_state(|state| state.callbacks_in_flight = true);
        assert!(matches!(lease_client(), Lease::Busy));
        assert!(with_state(|state| state.callbacks_in_flight));

        with_state(|state| {
            state.callbacks_in_flight = false;
            state.disabled = true;
        });
        assert!(matches!(lease_client(), Lease::Disabled));
        with_state(|state| state.disabled = false);
    }

    #[test]
    fn steam_init_refuses_while_shutdown_pending_until_drain_finishes() {
        with_state(|state| {
            state.disabled = false;
            state.callbacks_in_flight = true;
            state.shutdown_pending = false;
        });
        steam_shutdown();
        assert!(with_state(|state| state.shutdown_pending));
        let init = steam_init(Some(480));
        assert!(!init.initialized);
        assert!(init.offline);
        assert!(
            init.reason
                .as_deref()
                .is_some_and(|r| r.contains("shutdown pending"))
        );
        with_state(|state| {
            state.callbacks_in_flight = false;
            if state.shutdown_pending {
                state.shutdown_pending = false;
                drop_client_handles(state);
            }
        });
        assert!(with_state(
            |state| state.client.is_none() && !state.shutdown_pending
        ));
    }

    #[test]
    fn leased_exports_do_not_hold_state_mutex_while_offline_or_busy() {
        with_state(|state| {
            state.callbacks_in_flight = true;
            state.disabled = false;
        });
        // Busy lease must return immediately and leave the mutex re-lockable.
        assert!(!steam_unlock_achievement("ACH_BUSY".to_owned()));
        assert!(steam_input_poll().offline);
        assert!(!steam_cloud_verify_and_sync("__busy_dir__".to_owned()).ok);
        assert!(STEAM_STATE.try_lock().is_ok());
        with_state(|state| state.callbacks_in_flight = false);
    }
}
