//! `Command::NewGame` lifecycle handler and canonical D7 player birth preset resolver.
//!
//! Extracted from `lifecycle.rs` so every `sim-session` production module stays strictly `<= 780` LOC.

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::{Reply, U64Str, WireError};
use sim_data::PersonRecord;

use crate::SimHost;
use crate::ticker::helpers_state::sync_observer_session_mode;
use crate::worldgen::{WorldGenOptions, generate_world, normalize_birth_mode};

/// Canonical D7 player birth presets paired with their verified youth type portrait keys.
pub const D7_PLAYER_PRESETS: &[(&str, &str)] = &[
    ("tan_tu_m", "m_youth_loose_low_0"),
    ("tan_tu_f", "f_youth_loose_low_0"),
    ("tong_mon_m", "m_youth_minor_chinh_low_0"),
    ("tong_mon_f", "f_youth_minor_chinh_low_0"),
    ("gia_toc_m", "m_youth_minor_trung_low_0"),
    ("gia_toc_f", "f_youth_minor_trung_low_0"),
];

/// Default D7 player birth preset key (`Sect · Male`).
pub const DEFAULT_D7_PLAYER_PRESET: &str = "tong_mon_m";

/// Default D7 youth type portrait key paired with [`DEFAULT_D7_PLAYER_PRESET`].
pub const DEFAULT_D7_PORTRAIT_KEY: &str = "m_youth_minor_chinh_low_0";

/// Looks up a raw preset token in [`D7_PLAYER_PRESETS`], returning `(preset_id, paired_portrait_key)`.
#[must_use]
pub fn lookup_d7_player_preset(raw: &str) -> Option<(&'static str, &'static str)> {
    let norm = raw.trim().to_ascii_lowercase();
    D7_PLAYER_PRESETS
        .iter()
        .copied()
        .find(|&(preset_id, _)| preset_id == norm)
}

/// Deterministically derives a canonical D7 preset from `(origin_id, gender)`.
///
/// Falls back to [`DEFAULT_D7_PLAYER_PRESET`] (`tong_mon_m`) when `origin_id` is absent or unknown.
#[must_use]
pub fn auto_match_d7_player_preset(
    origin_id: Option<&str>,
    gender: Option<&str>,
) -> (&'static str, &'static str) {
    let origin = origin_id
        .map(|s| s.trim().to_ascii_lowercase())
        .unwrap_or_default();
    let is_female = gender
        .map(|s| s.trim().to_ascii_lowercase())
        .is_some_and(|g| matches!(g.as_str(), "f" | "female" | "nu" | "nữ"));
    match (origin.as_str(), is_female) {
        ("tan_tu", false) => ("tan_tu_m", "m_youth_loose_low_0"),
        ("tan_tu", true) => ("tan_tu_f", "f_youth_loose_low_0"),
        ("tong_mon", false) => ("tong_mon_m", "m_youth_minor_chinh_low_0"),
        ("tong_mon", true) => ("tong_mon_f", "f_youth_minor_chinh_low_0"),
        ("gia_toc", false) => ("gia_toc_m", "m_youth_minor_trung_low_0"),
        ("gia_toc", true) => ("gia_toc_f", "f_youth_minor_trung_low_0"),
        _ => (DEFAULT_D7_PLAYER_PRESET, DEFAULT_D7_PORTRAIT_KEY),
    }
}

/// Resolves `(canonical_preset_id, verified_portrait_key)` for a D7 player character.
///
/// - Uses `fighter_preset` when it matches one of the 6 canonical [`D7_PLAYER_PRESETS`].
/// - Otherwise auto-matches from `(origin_id, gender)`, defaulting to `tong_mon_m`.
/// - Uses `portrait_key` when it matches one of the 6 allowlisted keys or a verified
///   `assets/portraits/portraits.json` `type` key (rejecting any path traversal or unknown key);
///   otherwise derives the paired portrait key from `canonical_preset_id`.
/// - Draws zero RNG.
#[must_use]
pub fn resolve_d7_player_preset(
    origin_id: Option<&str>,
    gender: Option<&str>,
    fighter_preset: Option<&str>,
    portrait_key: Option<&str>,
) -> (&'static str, String) {
    let (canon_preset, paired_portrait) = fighter_preset
        .and_then(lookup_d7_player_preset)
        .unwrap_or_else(|| auto_match_d7_player_preset(origin_id, gender));

    let verified_portrait = portrait_key
        .map(str::trim)
        .filter(|k| !k.is_empty() && !k.contains('/') && !k.contains('\\') && !k.contains(".."))
        .and_then(|k| {
            if let Some(&(_, allowed)) = D7_PLAYER_PRESETS
                .iter()
                .find(|&&(_, pk)| pk.eq_ignore_ascii_case(k))
            {
                Some(allowed.to_owned())
            } else if crate::views::portraits::is_verified_type_portrait_key(k) {
                Some(k.to_owned())
            } else {
                None
            }
        })
        .unwrap_or_else(|| paired_portrait.to_owned());

    (canon_preset, verified_portrait)
}

/// Persists `extras["fighter_preset"]` and verified `portrait_path` onto `person` with zero RNG draws.
pub fn apply_player_preset_to_person(person: &mut PersonRecord, opts: &WorldGenOptions) {
    let origin = person
        .origin
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            let o = opts.origin_id.trim();
            (!o.is_empty()).then_some(o)
        });
    let gender = opts
        .gender
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .gender
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
        });
    let (canon_preset, verified_key) = resolve_d7_player_preset(
        origin,
        gender,
        opts.fighter_preset.as_deref(),
        opts.portrait_key.as_deref(),
    );
    person.extras.insert(
        "fighter_preset".to_owned(),
        Value::String(canon_preset.to_owned()),
    );
    person.portrait_path = Some(format!("assets/portraits/type/{verified_key}.webp"));
}

/// Full parameter bundle for [`handle_new_game_with_opts`] (`IC-W16-M1-04`, `RC16-5B-04`, Living Fighters D7).
#[derive(Debug, Clone)]
pub(crate) struct NewGameRequest<'a> {
    pub(crate) seed: &'a U64Str,
    pub(crate) name: String,
    pub(crate) origin_id: String,
    pub(crate) root_id: String,
    pub(crate) observer_start: bool,
    pub(crate) storyteller_preset: String,
    pub(crate) playthrough_mode: Option<String>,
    pub(crate) birth_mode: Option<String>,
    pub(crate) tribulation_enabled: Option<bool>,
    pub(crate) gender: Option<String>,
    pub(crate) fighter_preset: Option<String>,
    pub(crate) portrait_key: Option<String>,
    pub(crate) custom_talents: Option<BTreeMap<String, f64>>,
    pub(crate) custom_purities: Option<BTreeMap<String, f64>>,
    pub(crate) custom_variants: Option<Vec<String>>,
}

/// Applies optional custom-birth (`tu_dinh`) talents, root purities, and variant roots to `person`.
pub(crate) fn apply_custom_birth_to_person(
    person: &mut PersonRecord,
    custom_talents: Option<&BTreeMap<String, f64>>,
    custom_purities: Option<&BTreeMap<String, f64>>,
    custom_variants: Option<&[String]>,
) {
    if let Some(talents) = custom_talents.filter(|m| !m.is_empty()) {
        let tp = person
            .thien_phu
            .get_or_insert_with(sim_data::ThienPhuRecord::default);
        for (k, &v) in talents {
            if !v.is_finite() {
                continue;
            }
            let clamped = v.clamp(1.0, 100.0);
            match k.trim().to_ascii_lowercase().as_str() {
                "ngo_tinh" => tp.ngo_tinh = clamped,
                "can_cot" | "the_chat" => tp.can_cot = clamped,
                "than_hon" => tp.than_hon = clamped,
                "khi_van" => tp.khi_van = clamped,
                "dao_tam" | "tam_tinh" => tp.dao_tam = clamped,
                "mi_luc" => tp.mi_luc = clamped,
                "nghi_luc" => tp.nghi_luc = clamped,
                _ => {}
            }
        }
    }
    let has_purities = custom_purities.is_some_and(|m| !m.is_empty());
    let has_variants = custom_variants.is_some_and(|v| !v.is_empty());
    if has_purities || has_variants {
        let mut lc_obj = person
            .linh_can
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        if let Some(purities) = custom_purities.filter(|m| !m.is_empty()) {
            let mut el_map = serde_json::Map::new();
            for (k, &v) in purities {
                let ek = k.trim().to_ascii_lowercase();
                if matches!(ek.as_str(), "kim" | "moc" | "thuy" | "hoa" | "tho")
                    && v.is_finite()
                    && v > 0.0
                {
                    el_map.insert(ek, json!(v.clamp(1.0, 100.0)));
                }
            }
            if !el_map.is_empty() {
                lc_obj.insert("elements".to_owned(), Value::Object(el_map));
            }
        }
        if let Some(variants) = custom_variants.filter(|v| !v.is_empty()) {
            let mut v_map = serde_json::Map::new();
            for raw_v in variants {
                let vk = raw_v.trim().to_ascii_lowercase();
                if !vk.is_empty() && !vk.starts_with("__") {
                    v_map.insert(vk, json!(75.0));
                }
            }
            lc_obj.insert("variants".to_owned(), Value::Object(v_map));
        }
        lc_obj.entry("road".to_owned()).or_insert_with(|| json!({}));
        person.linh_can = Some(Value::Object(lc_obj));
    }
}

/// Handles `Command::NewGame` through the [`crate::worldgen::generate_world`] seam.
pub fn handle_new_game(
    host: &mut SimHost,
    seed: &U64Str,
    name: String,
    origin_id: String,
    root_id: String,
    observer_start: bool,
    storyteller_preset: String,
) -> Reply {
    handle_new_game_with_opts(
        host,
        NewGameRequest {
            seed,
            name,
            origin_id,
            root_id,
            observer_start,
            storyteller_preset,
            playthrough_mode: None,
            birth_mode: None,
            tribulation_enabled: None,
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
        },
    )
}

/// Handles `Command::NewGame` with full Wave 16 `IC-W16-M1-04` and D7 preset options.
pub(crate) fn handle_new_game_with_opts(host: &mut SimHost, req: NewGameRequest<'_>) -> Reply {
    let Some(gd) = host.game_data.clone() else {
        return err(
            "game_data_not_loaded",
            "NewGame requires loaded GameData definitions",
        );
    };
    let parsed_seed = match req.seed.to_u64() {
        Ok(s) => s,
        Err(e) => {
            return err(
                "invalid_seed",
                format!("Invalid seed '{}': {e}", req.seed.0),
            );
        }
    };
    let trimmed_preset = req.storyteller_preset.trim();
    let canon_preset = if trimmed_preset.is_empty() {
        "standard".to_owned()
    } else {
        match crate::ticker::helpers_cycles::normalize_storyteller_preset(trimmed_preset) {
            Some(p) => p.to_owned(),
            None => {
                return err(
                    "unknown_storyteller_preset",
                    format!("Unknown storyteller preset '{}'", req.storyteller_preset),
                );
            }
        }
    };
    let carryover =
        crate::ticker::helpers_state::extract_carryover_profile(&host.session, &host.db);
    let norm_birth_mode = req.birth_mode.as_deref().and_then(normalize_birth_mode);
    let opts = WorldGenOptions {
        player_name: req.name,
        origin_id: req.origin_id,
        root_id: req.root_id,
        observer_start: req.observer_start,
        storyteller_preset: canon_preset.clone(),
        playthrough_mode: req.playthrough_mode,
        birth_mode: norm_birth_mode,
        tribulation_enabled: req.tribulation_enabled,
        gender: req.gender,
        fighter_preset: req.fighter_preset,
        portrait_key: req.portrait_key,
    };
    match generate_world(&gd, parsed_seed, &opts) {
        Ok((mut session, mut db)) => {
            if !req.observer_start
                && let Ok(pid) = session.player_id.parse::<sim_core::PersonId>()
                && let Some(p) = db.people.get_mut(pid)
            {
                apply_custom_birth_to_person(
                    p,
                    req.custom_talents.as_ref(),
                    req.custom_purities.as_ref(),
                    req.custom_variants.as_deref(),
                );
            }
            host.reset_transient_host_state();
            let year = i32::try_from(session.year).unwrap_or(0);
            let season = u32::try_from(session.season.max(0)).unwrap_or(0);
            let rng_state = session.rng_state.parse::<u64>().unwrap_or(parsed_seed);
            if canon_preset == "sandbox" {
                session.playthrough_mode = "sandbox".to_owned();
                session.cheated = true;
            }
            crate::ticker::helpers_state::apply_carryover_profile(carryover, &mut session, &mut db);
            if canon_preset == "sandbox" || req.observer_start {
                sync_observer_session_mode(&mut db, &session, req.observer_start);
            }
            // RC15-5B-02 / IC-W15-M3-INT-04: install the NEW session BEFORE `install_world_state`
            // hydrates the ticker so the prior game's Winter `rating_pending` never leaks.
            host.session = session;
            host.install_world_state(year, season, parsed_seed, rng_state, db, req.observer_start);
            if !req.observer_start {
                let abs = i64::from(year) * 4 + i64::from(season);
                crate::actions::story::refresh_player_board(
                    &mut host.db,
                    Some(&gd),
                    &host.session.player_id,
                    parsed_seed,
                    abs,
                );
            }
            host.ticker_rt.share_host_graphs(
                host.cached_dao_graph.clone(),
                host.cached_mastery_index.clone(),
                host.cached_way_catalog.clone(),
            );
            host.storyteller_preset = canon_preset;
            host.storyteller_overrides.clear();
            host.recompute_sim_hash();
            Reply::WorldSummary(host.world_summary())
        }
        Err(e) => err("worldgen_failed", e.to_string()),
    }
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
