//! Isolated Steamworks N-API v3 addon (ZERO `sim-*` dependencies).
//!
//! Runs strictly in Electron's main process. Every Steam boundary is guarded
//! by `catch_unwind`; three caught panics disable Steam for the remainder of
//! the session, and an unavailable Steam client falls back gracefully offline.

pub mod cloud_sync;
pub mod input_actions;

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
            if state.client.is_some() {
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

    outcome.unwrap_or_else(|_| SteamInitResult {
        initialized: false,
        offline: true,
        reason: Some("panic caught during steam_init".to_owned()),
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

fn clear_live_client_if_disabled(state: &mut SteamState) {
    if state.disabled {
        state.overlay_cb = None;
        state.overlay_active.store(false, Ordering::Relaxed);
        state.input_initialized = false;
        state.client = None;
    }
}

/// Pumps pending Steam callbacks (expected on a 33 ms main-process timer).
#[napi]
pub fn steam_run_callbacks() -> SteamCallbackResult {
    with_state(|state| {
        let client = state.client.take();
        let has_client = client.is_some();
        let result = run_callback_with_circuit_breaker(
            &mut state.callback_panics,
            &mut state.disabled,
            has_client,
            || {
                if let Some(ref c) = client {
                    c.run_callbacks();
                }
            },
        );
        if state.disabled {
            clear_live_client_if_disabled(state);
        } else {
            state.client = client;
        }
        result
    })
}

/// Verifies `.ttd2` save integrity via SHA-256 before exit / Steam Cloud sync.
///
/// Always validates local `.ttd2` files so blank or truncated saves are flagged
/// before upload; when Steam is offline it returns cleanly with `offline: true`.
#[napi]
pub fn steam_cloud_verify_and_sync(saves_dir: String) -> CloudSyncReport {
    with_state(|state| {
        if state.disabled {
            return cloud_sync::disabled_report(&saves_dir, "steam disabled after repeated panics");
        }
        let client = state.client.take();
        let offline = client.is_none();
        let outcome = record_ffi_outcome(&mut state.callback_panics, &mut state.disabled, || {
            let cloud_enabled = match client.as_ref() {
                Some(c) => {
                    let rs = c.remote_storage();
                    rs.is_cloud_enabled_for_app() && rs.is_cloud_enabled_for_account()
                }
                None => false,
            };
            cloud_sync::verify_saves_dir(&saves_dir, offline, cloud_enabled)
        });
        if state.disabled {
            clear_live_client_if_disabled(state);
        } else {
            state.client = client;
        }
        outcome.unwrap_or_else(|| {
            cloud_sync::disabled_report(
                &saves_dir,
                "panic caught during steam_cloud_verify_and_sync",
            )
        })
    })
}

/// Polls all 14 named Steam Input actions, returning an empty offline snapshot when unavailable.
#[napi]
pub fn steam_input_poll() -> SteamInputSnapshot {
    with_state(|state| {
        if state.disabled {
            return input_actions::offline_snapshot();
        }
        let client = state.client.take();
        let Some(ref live) = client else {
            return input_actions::offline_snapshot();
        };
        let mut input_init = state.input_initialized;
        let outcome = record_ffi_outcome(&mut state.callback_panics, &mut state.disabled, || {
            input_actions::poll_live(live, &mut input_init)
        });
        state.input_initialized = input_init;
        if state.disabled {
            clear_live_client_if_disabled(state);
        } else {
            state.client = client;
        }
        outcome.unwrap_or_else(input_actions::offline_snapshot)
    })
}

/// Unlocks a Steam achievement by API name and stores stats; returns `false` offline or on failure.
#[napi]
pub fn steam_unlock_achievement(id: String) -> bool {
    if id.is_empty() || id.contains('\0') {
        return false;
    }
    with_state(|state| {
        if state.disabled {
            return false;
        }
        let client = state.client.take();
        let Some(ref live) = client else {
            return false;
        };
        let outcome = record_ffi_outcome(&mut state.callback_panics, &mut state.disabled, || {
            let stats = live.user_stats();
            let set_ok = stats.achievement(&id).set().is_ok();
            if !set_ok {
                return false;
            }
            stats.store_stats().is_ok()
        });
        if state.disabled {
            clear_live_client_if_disabled(state);
        } else {
            state.client = client;
        }
        outcome.unwrap_or(false)
    })
}

/// Returns `true` when the Steam Overlay is currently active; safely returns `false` offline.
#[napi]
pub fn steam_is_overlay_active() -> bool {
    with_state(|state| {
        if state.disabled || state.client.is_none() {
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
    let _ = catch_unwind(AssertUnwindSafe(|| {
        with_state(|state| {
            state.overlay_cb = None;
            state.overlay_active.store(false, Ordering::Relaxed);
            state.input_initialized = false;
            state.client = None;
        });
    }));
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
    fn offline_exports_are_safe_noops() {
        assert!(!steam_is_overlay_active());
        assert!(!steam_unlock_achievement("ACH_FIRST_STEP".to_owned()));
        assert!(!steam_unlock_achievement(String::new()));
        assert!(!steam_unlock_achievement("BAD\0ID".to_owned()));
        let snap = steam_input_poll();
        assert!(snap.offline && !snap.active && snap.digital.is_empty() && snap.analog.is_empty());
    }
}
