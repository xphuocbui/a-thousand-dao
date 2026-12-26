//! Steam Input action snapshot definitions and live polling helper.
//!
//! Blueprint §3.3: Steam Input lives exclusively in Rust with ~14 named actions
//! (12 digital + 2 analog); no `navigator.getGamepads` polling in the renderer.

use napi_derive::napi;
use steamworks::Client;

/// Named digital actions exposed via Steam Input (12).
pub const DIGITAL_ACTIONS: [&str; 12] = [
    "confirm",
    "cancel",
    "next_season",
    "toggle_run",
    "open_character",
    "open_inventory",
    "open_sect",
    "open_dao_do",
    "open_map",
    "open_wiki",
    "cycle_lens",
    "open_menu",
];

/// Named analog actions exposed via Steam Input (2).
pub const ANALOG_ACTIONS: [&str; 2] = ["map_pan", "map_zoom"];

/// One digital Steam Input action state.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct SteamDigitalAction {
    /// Canonical action identifier.
    pub name: String,
    /// `true` while pressed.
    pub pressed: bool,
    /// `true` when bound and active in the current action set.
    pub active: bool,
}

/// One analog Steam Input action state.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct SteamAnalogAction {
    /// Canonical action identifier.
    pub name: String,
    /// Horizontal axis or scalar delta.
    pub x: f64,
    /// Vertical axis (0 for 1D actions).
    pub y: f64,
    /// `true` when bound and active in the current action set.
    pub active: bool,
}

/// Point-in-time snapshot returned by [`steam_input_poll`].
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct SteamInputSnapshot {
    /// `true` when polled from a live Steam Input instance.
    pub active: bool,
    /// `true` when offline / NullSteam fallback or disabled.
    pub offline: bool,
    /// Number of connected Steam Input controllers.
    pub controller_count: u32,
    /// Digital action states (12 named actions when live, empty offline).
    pub digital: Vec<SteamDigitalAction>,
    /// Analog action states (2 named actions when live, empty offline).
    pub analog: Vec<SteamAnalogAction>,
}

/// Returns a clean empty snapshot when Steam is offline or disabled.
pub fn offline_snapshot() -> SteamInputSnapshot {
    SteamInputSnapshot {
        active: false,
        offline: true,
        controller_count: 0,
        digital: Vec::new(),
        analog: Vec::new(),
    }
}

/// Returns an inactive snapshot when Steam is online but `input.init(true)` failed.
pub(crate) fn inactive_live_snapshot() -> SteamInputSnapshot {
    SteamInputSnapshot {
        active: false,
        offline: false,
        controller_count: 0,
        digital: Vec::new(),
        analog: Vec::new(),
    }
}

/// Default Steam Input action set name activated on live controllers.
const DEFAULT_ACTION_SET_NAME: &str = "InGameControls";
/// Steamworks `STEAM_INPUT_MAX_COUNT` capacity (16) for stack-allocated polling buffer.
const STEAM_INPUT_MAX_CONTROLLERS: usize = 16;

/// Filters raw `get_connected_controllers_slice` output to valid non-zero handles.
fn slice_valid_controllers(
    handles: &[u64; STEAM_INPUT_MAX_CONTROLLERS],
    quantity: usize,
) -> &[u64] {
    let clamped = quantity.min(STEAM_INPUT_MAX_CONTROLLERS);
    let slice = &handles[..clamped];
    if slice.contains(&0) {
        let first_zero = slice.iter().position(|&h| h == 0).unwrap_or(clamped);
        &slice[..first_zero]
    } else {
        slice
    }
}

/// Polls all 14 named Steam Input actions from a live Steamworks client.
///
/// Uses `get_connected_controllers_slice` instead of `steamworks 0.13.1`'s buggy
/// `get_connected_controllers` (which called `shrink_to` instead of `truncate`).
pub fn poll_live(client: &Client, initialized: &mut bool) -> SteamInputSnapshot {
    let input = client.input();
    if !*initialized {
        *initialized = input.init(true);
        if !*initialized {
            return inactive_live_snapshot();
        }
    }
    input.run_frame();
    let mut handles = [0_u64; STEAM_INPUT_MAX_CONTROLLERS];
    let quantity = input.get_connected_controllers_slice(&mut handles);
    let controllers: Vec<u64> = slice_valid_controllers(&handles, quantity)
        .iter()
        .copied()
        .filter(|&h| h != 0)
        .collect();
    let controller_count = u32::try_from(controllers.len()).unwrap_or(u32::MAX);
    let primary = controllers.first().copied();
    if let Some(handle) = primary {
        let action_set = input.get_action_set_handle(DEFAULT_ACTION_SET_NAME);
        if action_set != 0 {
            input.activate_action_set_handle(handle, action_set);
        }
    }

    let mut digital = Vec::with_capacity(DIGITAL_ACTIONS.len());
    for name in DIGITAL_ACTIONS {
        let (pressed, active) = match primary {
            Some(handle) => {
                let action_handle = input.get_digital_action_handle(name);
                if action_handle == 0 {
                    (false, false)
                } else {
                    let data = input.get_digital_action_data(handle, action_handle);
                    (data.bState, data.bActive)
                }
            }
            None => (false, false),
        };
        digital.push(SteamDigitalAction {
            name: name.to_owned(),
            pressed,
            active,
        });
    }

    let mut analog = Vec::with_capacity(ANALOG_ACTIONS.len());
    for name in ANALOG_ACTIONS {
        let (x, y, active) = match primary {
            Some(handle) => {
                let action_handle = input.get_analog_action_handle(name);
                if action_handle == 0 {
                    (0.0, 0.0, false)
                } else {
                    let data = input.get_analog_action_data(handle, action_handle);
                    (f64::from(data.x), f64::from(data.y), data.bActive)
                }
            }
            None => (0.0, 0.0, false),
        };
        analog.push(SteamAnalogAction {
            name: name.to_owned(),
            x,
            y,
            active,
        });
    }

    SteamInputSnapshot {
        active: true,
        offline: false,
        controller_count,
        digital,
        analog,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn action_table_has_fourteen_unique_named_actions() {
        assert_eq!(DIGITAL_ACTIONS.len() + ANALOG_ACTIONS.len(), 14);
        let mut seen = Vec::new();
        for name in DIGITAL_ACTIONS.iter().chain(ANALOG_ACTIONS.iter()) {
            assert!(!name.is_empty());
            assert!(!seen.contains(name), "duplicate Steam Input action: {name}");
            seen.push(name);
        }
    }

    #[test]
    fn offline_snapshot_is_clean_and_empty() {
        let snap = offline_snapshot();
        assert!(!snap.active);
        assert!(snap.offline);
        assert_eq!(snap.controller_count, 0);
        assert!(snap.digital.is_empty());
        assert!(snap.analog.is_empty());
    }

    #[test]
    fn controller_slice_truncates_instead_of_reporting_sixteen_zeros() {
        let empty = [0_u64; STEAM_INPUT_MAX_CONTROLLERS];
        assert!(slice_valid_controllers(&empty, 0).is_empty());
        let mut two = [0_u64; STEAM_INPUT_MAX_CONTROLLERS];
        two[0] = 101;
        two[1] = 202;
        assert_eq!(slice_valid_controllers(&two, 2), &[101, 202]);
        assert_eq!(slice_valid_controllers(&two, 99), &[101, 202]);
    }
}
