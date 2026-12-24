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

/// Polls all 14 named Steam Input actions from a live Steamworks client.
pub fn poll_live(client: &Client, initialized: &mut bool) -> SteamInputSnapshot {
    let input = client.input();
    if !*initialized {
        *initialized = input.init(true);
        if !*initialized {
            return offline_snapshot();
        }
    }
    input.run_frame();
    let controllers = input.get_connected_controllers();
    let controller_count = u32::try_from(controllers.len()).unwrap_or(u32::MAX);
    let primary = controllers.first().copied();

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
}
