//! Isolated Steamworks N-API v3 addon (ZERO `sim-*` dependencies).
//!
//! Runs strictly in Electron's main process. Every Steam boundary is guarded
//! by `catch_unwind`; three caught callback panics disable Steam for the
//! remainder of the session, and an unavailable Steam client falls back
//! gracefully to offline mode.

use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::Mutex;

use napi_derive::napi;
use steamworks::{AppId, Client};

/// Maximum tolerated callback panics before disabling Steam for the session.
const MAX_CALLBACK_PANICS: u32 = 3;

struct SteamState {
    client: Option<Client>,
    callback_panics: u32,
    disabled: bool,
}

static STEAM_STATE: Mutex<SteamState> = Mutex::new(SteamState {
    client: None,
    callback_panics: 0,
    disabled: false,
});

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
        let mut guard = match STEAM_STATE.lock() {
            Ok(g) => g,
            Err(poisoned) => poisoned.into_inner(),
        };
        if guard.disabled {
            return SteamInitResult {
                initialized: false,
                offline: true,
                reason: Some("steam disabled after repeated panics".to_owned()),
            };
        }
        if guard.client.is_some() {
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
                guard.client = Some(client);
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
    }));

    outcome.unwrap_or_else(|_| SteamInitResult {
        initialized: false,
        offline: true,
        reason: Some("panic caught during steam_init".to_owned()),
    })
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
    let ran = catch_unwind(AssertUnwindSafe(run));
    if ran.is_err() {
        *panics = panics.saturating_add(1);
        if *panics >= MAX_CALLBACK_PANICS {
            *disabled = true;
        }
    }
    SteamCallbackResult {
        active: !*disabled,
        disabled: *disabled,
        panic_count: *panics,
    }
}

/// Pumps pending Steam callbacks (expected on a 33 ms main-process timer).
#[napi]
pub fn steam_run_callbacks() -> SteamCallbackResult {
    let mut guard = match STEAM_STATE.lock() {
        Ok(g) => g,
        Err(poisoned) => poisoned.into_inner(),
    };
    let state = &mut *guard;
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
    if !state.disabled {
        state.client = client;
    }
    result
}

/// Shuts down Steamworks cleanly by dropping the held [`Client`] handle.
#[napi]
pub fn steam_shutdown() {
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let mut guard = match STEAM_STATE.lock() {
            Ok(g) => g,
            Err(poisoned) => poisoned.into_inner(),
        };
        guard.client = None;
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
}
