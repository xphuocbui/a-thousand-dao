//! Whole-bundle checks for [`crate::GameData::load`]: which stems must be present, what every
//! file must look like before it is typed, and content SHA-256 computation for `cast_ratings`.
//! Mirrors v1 `DataRegistry.load_dir` and `RatingService.cast_asset_digest`.

use serde_json::{Map, Value};
use sha2::{Digest, Sha256};
use sim_core::{OrdMap, SimError, SimResult};

pub(crate) use crate::load_checks_social::check_social_and_ages_configs;

/// Stems a bundle cannot run without: every active stem except the three that gameplay never
/// reads (`services_llm`, `events_prompts`, `combat_rating_workers`).
pub const REQUIRED_STEMS: &[&str] = &[
    "audio_config",
    "cast_life_events",
    "cast_ratings",
    "cave_abode",
    "character_attributes",
    "character_edges",
    "character_elements",
    "character_stat_labels",
    "combat_effects",
    "combat_engine",
    "combat_library",
    "combat_rankings",
    "combat_reference_fighters",
    "combat_rules",
    "crafting_diagrams",
    "crafting_formations",
    "crafting_refining",
    "crafting_talismans",
    "creatures_linh_thu",
    "creatures_linh_trung",
    "cultivation_realms",
    "dao",
    "dao_do_capabilities",
    "dao_do_edge_styles",
    "dao_do_halos",
    "dao_do_map",
    "dao_do_masteries",
    "dao_do_side_trees",
    "dao_do_tree",
    "dynamic_ages",
    "economy",
    "events_budgets",
    "events_cultivation",
    "events_hooks",
    "events_stories",
    "events_templates",
    "glossary",
    "great_projects",
    "items_artifacts",
    "items_cong_phap",
    "items_herbs",
    "items_materials",
    "items_named",
    "items_rarity",
    "items_recipes",
    "items_sets",
    "items_treasures",
    "l10n_config",
    "map_resources",
    "map_works",
    "meta_achievements",
    "meta_codex",
    "npc_agency",
    "npc_dialogue_lines",
    "npc_emergent_arcs",
    "npc_interactions",
    "npc_relationships",
    "observer_mode",
    "province_buildings",
    "provinces",
    "quest_rules",
    "quest_templates",
    "sects_members",
    "sects_teaching",
    "session_actions",
    "session_advisor",
    "sfx_recipes",
    "tile_biome_art",
    "traits",
    "travel_rules",
    "tribulation_bosses",
    "tribulation_rules",
    "ui_hud",
    "ui_symbols",
    "ui_terms",
    "ui_windows",
    "vfx_recipes",
    "world_continent",
    "world_generation",
    "world_history",
    "world_map",
    "world_names",
    "world_place_lore",
    "world_provinces",
    "world_scripted_events",
];

/// Always-included cast-asset stems matching oracle `rating_service.gd:26-37`.
const CAST_ASSET_FILES: &[&str] = &[
    "combat_library",
    "dao",
    "dao_do_map",
    "items_sets",
    "items_named",
    "items_cong_phap",
    "traits",
    "combat_rules",
    "creatures_linh_thu",
    "creatures_linh_trung",
];

/// Diagram stems hashed into `cast_asset_digest` when `crafting_diagrams.npc_use == true`.
const CAST_DIAGRAM_ASSET_FILES: &[&str] = &["crafting_diagrams", "sects_teaching"];

/// Mastery stems hashed into `cast_asset_digest` when `dao_do_masteries.npc_use == true`.
const CAST_MASTERY_ASSET_FILES: &[&str] = &["dao_do_masteries"];

/// Single-pass per-stem SHA-256 accumulator for `cast_ratings` content digest computation
/// (`RC16-1A-P2-04`). Records a compact 32-byte digest per cast-asset stem before raw
/// `serde_json::Value` trees are dropped, then combines them in exact v1 order.
#[derive(Debug, Default)]
pub(crate) struct CastAssetDigestBuilder {
    stem_hashes: OrdMap<String, [u8; 32]>,
    wg_selective_hash: Option<[u8; 32]>,
}

impl CastAssetDigestBuilder {
    /// Records the canonical JSON SHA-256 for `stem` if it participates in `cast_asset_digest`.
    pub(crate) fn record_stem(&mut self, stem: &str, value: &Value) -> SimResult<()> {
        let is_cast_stem = CAST_ASSET_FILES.contains(&stem)
            || CAST_DIAGRAM_ASSET_FILES.contains(&stem)
            || CAST_MASTERY_ASSET_FILES.contains(&stem);
        if is_cast_stem {
            let serialized = serde_json::to_vec(value).map_err(|err| SimError::Invariant {
                reason: format!("failed to serialize cast-asset stem '{stem}' for SHA-256: {err}"),
            })?;
            let digest: [u8; 32] = Sha256::digest(&serialized).into();
            self.stem_hashes.insert(stem.to_owned(), digest);
        } else if stem == "world_generation" {
            let mut selective = Map::new();
            selective.insert(
                "archetypes".to_owned(),
                value
                    .get("archetypes")
                    .cloned()
                    .unwrap_or_else(|| Value::Array(Vec::new())),
            );
            selective.insert(
                "npc_builds".to_owned(),
                value
                    .get("npc_builds")
                    .cloned()
                    .unwrap_or_else(|| Value::Object(Map::new())),
            );
            let mut people_sel = Map::new();
            let age_min = value
                .get("people")
                .and_then(|p| p.get("age_min_by_realm"))
                .cloned()
                .unwrap_or_else(|| Value::Array(Vec::new()));
            people_sel.insert("age_min_by_realm".to_owned(), age_min);
            selective.insert("people".to_owned(), Value::Object(people_sel));
            let serialized = serde_json::to_vec(&Value::Object(selective)).map_err(|err| {
                SimError::Invariant {
                    reason: format!(
                        "failed to serialize world_generation:selective for SHA-256: {err}"
                    ),
                }
            })?;
            let digest: [u8; 32] = Sha256::digest(&serialized).into();
            self.wg_selective_hash = Some(digest);
        }
        Ok(())
    }

    /// Finalizes the deterministic 16-lowercase-hex SHA-256 content digest across the exact
    /// v1 `cast_asset_files` set and `world_generation:selective`.
    #[must_use]
    pub(crate) fn finish(self, diagrams_npc_use: bool, masteries_npc_use: bool) -> String {
        let mut hasher = Sha256::new();
        let mut ordered_stems: Vec<&str> = CAST_ASSET_FILES.to_vec();
        if diagrams_npc_use {
            ordered_stems.extend_from_slice(CAST_DIAGRAM_ASSET_FILES);
        }
        if masteries_npc_use {
            ordered_stems.extend_from_slice(CAST_MASTERY_ASSET_FILES);
        }
        for fid in ordered_stems {
            hasher.update(fid.as_bytes());
            hasher.update(b"\n");
            if let Some(bytes) = self.stem_hashes.get(fid) {
                hasher.update(bytes);
            }
            hasher.update(b"\n");
        }
        if let Some(wg_bytes) = self.wg_selective_hash {
            hasher.update(b"world_generation:selective\n");
            hasher.update(wg_bytes);
            hasher.update(b"\n");
        }
        let digest = hasher.finalize();
        let mut hex = String::with_capacity(16);
        for byte in &digest[..8] {
            let _ = std::fmt::Write::write_fmt(&mut hex, format_args!("{byte:02x}"));
        }
        hex
    }
}

/// Rejects a file whose root is not an object or whose `schema_version` is not an integer `>= 1`.
pub(crate) fn check_file_shape(stem: &str, value: &Value) -> SimResult<()> {
    if !value.is_object() {
        return Err(SimError::Invariant {
            reason: format!("data file '{stem}' must have a JSON object at its root"),
        });
    }
    check_version(stem, value, "schema_version")?;
    match stem {
        "provinces" => check_version(stem, value, "provinces_version"),
        "world_history" => check_version(stem, value, "world_data_version"),
        _ => Ok(()),
    }
}

fn check_version(stem: &str, value: &Value, field: &str) -> SimResult<()> {
    if value
        .get(field)
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .unwrap_or(0)
        >= 1
    {
        return Ok(());
    }
    Err(SimError::Invariant {
        reason: format!("data file '{stem}' needs an integer {field} >= 1"),
    })
}

/// Rejects a bundle that lacks any of [`REQUIRED_STEMS`], naming every missing one.
pub(crate) fn check_required_stems(is_loaded: impl Fn(&str) -> bool) -> SimResult<()> {
    let missing: Vec<&str> = REQUIRED_STEMS
        .iter()
        .copied()
        .filter(|stem| !is_loaded(stem))
        .collect();
    if missing.is_empty() {
        return Ok(());
    }
    Err(SimError::Invariant {
        reason: format!("missing required data files: {}", missing.join(", ")),
    })
}

fn is_16_lower_hex(s: &str) -> bool {
    s.len() == 16 && s.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
}

/// Validates `cast_ratings` header metadata, version alignment, digest format, computed
/// SHA-256 content digest presence, and entry counts against `world_history` and `combat_rankings`.
///
/// Mirrors oracle `rating_service.gd:2112`: invalid headers fail closed on load, while the
/// deterministic content SHA-256 is exposed on `CastRatingsDef.computed_asset_digest` and
/// `WMetaAnchors.computed_cast_asset_digest` so callers can detect staleness without breaking
/// non-crashing load on live Godot-formatted `cast_ratings.json`.
pub(crate) fn check_cast_ratings_digest(
    cr: &crate::defs_meta::CastRatingsDef,
    wh_data_version: &str,
    wh_world_data_version: u32,
    cr_data_version: &str,
    rankings_data_version: &str,
) -> SimResult<()> {
    if cr.schema_version != 1 {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.schema_version must be 1, got {}",
                cr.schema_version
            ),
        });
    }
    let cr_wh_version = cr.world_history_version.as_str();
    let cr_world_data_version = cr.world_data_version;
    if cr_wh_version.is_empty() || wh_data_version.is_empty() || cr_wh_version != wh_data_version {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.world_history_version '{cr_wh_version}' does not match world_history.data_version '{wh_data_version}'"
            ),
        });
    }
    if cr_world_data_version == 0 || cr_world_data_version != wh_world_data_version {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.world_data_version '{cr_world_data_version}' does not match world_history.world_data_version '{wh_world_data_version}'"
            ),
        });
    }
    if cr_data_version.is_empty()
        || rankings_data_version.is_empty()
        || cr_data_version != rankings_data_version
    {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.data_version '{cr_data_version}' does not match combat_rankings.data_version '{rankings_data_version}'"
            ),
        });
    }
    if !is_16_lower_hex(&cr.asset_digest) {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.asset_digest '{}' must be 16 lowercase hex characters",
                cr.asset_digest
            ),
        });
    }
    if !is_16_lower_hex(&cr.computed_asset_digest) {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.computed_asset_digest '{}' must be 16 lowercase hex characters",
                cr.computed_asset_digest
            ),
        });
    }
    if cr.count as usize != cr.entries.len() {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.count {} does not match entries.len() {}",
                cr.count,
                cr.entries.len()
            ),
        });
    }
    if cr.cast_count.checked_add(cr.beast_count) != Some(cr.count) {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.cast_count {} + beast_count {} != count {}",
                cr.cast_count, cr.beast_count, cr.count
            ),
        });
    }
    for (key, entry) in cr.entries.iter() {
        if !entry.base.is_finite() {
            return Err(SimError::Invariant {
                reason: format!("cast_ratings.entries['{key}'].base must be finite"),
            });
        }
        if entry.realm > 4 {
            return Err(SimError::Invariant {
                reason: format!(
                    "cast_ratings.entries['{key}'].realm {} out of 0..=4",
                    entry.realm
                ),
            });
        }
        if entry.sig.is_empty() {
            return Err(SimError::Invariant {
                reason: format!("cast_ratings.entries['{key}'].sig must be non-empty"),
            });
        }
    }
    Ok(())
}
