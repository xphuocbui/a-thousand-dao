//! Phù Bảo direct-hit-only sealable-art whitelist and Hán-Việt sealed element resolver
//! ported verbatim from `talismans.gd:34-66, 1906-2040` (`IC-W14-M1-05`).

use sim_data::{CombatArtDef, DataVal};

const CANONICAL_HV_ELEMENTS: &[&str] = &[
    "kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am",
];

const SELF_SACRIFICE_ACTIONS: &[&str] = &[
    "self_hit",
    "self_damage",
    "pay_hp",
    "hp_cost",
    "sacrifice",
    "self_sacrifice",
    "life_cost",
    "burn_lifespan",
];

fn excluded_source_code(src: &str) -> Option<&'static str> {
    match src {
        "basic" => Some("excluded_source_basic"),
        "talisman" => Some("excluded_source_talisman"),
        "artifact" => Some("excluded_source_artifact"),
        "item" => Some("excluded_source_item"),
        "common_arts" => Some("excluded_source_common_arts"),
        "formation" => Some("excluded_source_formation"),
        "companion" => Some("excluded_source_companion"),
        "beast" => Some("excluded_source_beast"),
        "insect" => Some("excluded_source_insect"),
        "ward" => Some("excluded_source_ward"),
        "heal" => Some("excluded_source_heal"),
        "escape" => Some("excluded_source_escape"),
        _ => None,
    }
}

fn excluded_tag_code(tag: &str) -> Option<&'static str> {
    match tag {
        "basic" => Some("excluded_basic"),
        "talisman" => Some("excluded_talisman"),
        "artifact" => Some("excluded_artifact"),
        "formation" => Some("excluded_formation"),
        "companion" => Some("excluded_companion"),
        _ => None,
    }
}

fn f64_field(art: &CombatArtDef, key: &str) -> Option<f64> {
    art.fields.get(key).and_then(DataVal::as_f64)
}

fn bool_field(art: &CombatArtDef, key: &str) -> bool {
    art.fields
        .get(key)
        .and_then(DataVal::as_bool)
        .unwrap_or(false)
}

fn str_field<'a>(art: &'a CombatArtDef, key: &str) -> &'a str {
    art.fields.get(key).and_then(DataVal::as_str).unwrap_or("")
}

/// Maps an English combat-engine element slug or Hán-Việt element slug to canonical Hán-Việt
/// (`talismans.gd:54-66`: `"ice" -> "bang"`, `"water" -> "thuy"`).
#[must_use]
pub fn map_engine_element(raw: &str) -> String {
    let low = raw.trim().to_ascii_lowercase();
    if CANONICAL_HV_ELEMENTS.contains(&low.as_str()) {
        return low;
    }
    match low.as_str() {
        "fire" => "hoa".to_owned(),
        "water" => "thuy".to_owned(),
        "ice" => "bang".to_owned(),
        "wood" => "moc".to_owned(),
        "metal" => "kim".to_owned(),
        "earth" => "tho".to_owned(),
        "lightning" | "thunder" => "loi".to_owned(),
        "wind" => "phong".to_owned(),
        "light" => "quang".to_owned(),
        "dark" => "am".to_owned(),
        _ => String::new(),
    }
}

/// Extracts the canonical Hán-Việt `sealed_element` from `art` (`talismans.gd:1994-2040`):
/// checks `art.tags` (falling back to `art.fields["tags"]`) in order first, then falls back
/// to `art.element` (or `art.fields["element"]`), or `""` when elementless.
#[must_use]
pub fn resolve_art_sealed_element(art: &CombatArtDef) -> String {
    if !art.tags.is_empty() {
        for raw_t in &art.tags {
            let mapped = map_engine_element(raw_t);
            if !mapped.is_empty() {
                return mapped;
            }
        }
    } else if let Some(raw_tags) = art.fields.get("tags").and_then(DataVal::as_list) {
        for raw_t in raw_tags {
            if let Some(s) = raw_t.as_str() {
                let mapped = map_engine_element(s);
                if !mapped.is_empty() {
                    return mapped;
                }
            }
        }
    }
    let elem = if art.element.is_empty() {
        str_field(art, "element")
    } else {
        art.element.as_str()
    };
    map_engine_element(elem)
}

/// Enforces the Phù Bảo direct-hit-only sealable-art whitelist (`talismans.gd:1906-1990`,
/// `IC-W14-M1-05`). Shared SSOT for both `sim-rules` (`plan_draw`) and `sim-session`.
///
/// # Errors
/// Returns `Err((reason_code, reason_message))` when `art` cannot be sealed into a Phù Bảo.
pub fn is_sealable_art(art: &CombatArtDef) -> Result<(), (&'static str, String)> {
    if art.id.trim().is_empty() && art.fields.is_empty() {
        return Err(("unknown_art", "art definition is missing".to_owned()));
    }
    let src = str_field(art, "source").trim().to_ascii_lowercase();
    if let Some(code) = excluded_source_code(&src) {
        return Err((
            code,
            format!("arts from source '{src}' cannot be sealed into a Phù Bảo"),
        ));
    }
    let kind_raw = if art.kind.is_empty() {
        str_field(art, "kind")
    } else {
        art.kind.as_str()
    };
    let kind = kind_raw.trim().to_ascii_lowercase();
    let aid_raw = if art.id.is_empty() {
        str_field(art, "id")
    } else {
        art.id.as_str()
    };
    let aid = aid_raw.trim().to_ascii_lowercase();

    let mut tags: Vec<String> = Vec::with_capacity(art.tags.len());
    for raw_t in &art.tags {
        let ts = raw_t.trim().to_ascii_lowercase();
        if !ts.is_empty() && !tags.iter().any(|t| t == &ts) {
            tags.push(ts);
        }
    }
    if tags.is_empty()
        && let Some(raw_tags) = art.fields.get("tags").and_then(DataVal::as_list)
    {
        for raw_t in raw_tags {
            if let Some(s) = raw_t.as_str() {
                let ts = s.trim().to_ascii_lowercase();
                if !ts.is_empty() && !tags.iter().any(|t| t == &ts) {
                    tags.push(ts);
                }
            }
        }
    }
    let has_tag = |needle: &str| tags.iter().any(|t| t == needle);

    let dtype = {
        let primary = str_field(art, "dtype");
        let raw = if primary.is_empty() {
            str_field(art, "damage_type")
        } else {
            primary
        };
        raw.trim().to_ascii_lowercase()
    };
    let conv = {
        let primary = match art.fields.get("convert") {
            Some(DataVal::Str(s)) => s.as_str(),
            Some(DataVal::Map(m)) => m.get("to").and_then(DataVal::as_str).unwrap_or(""),
            _ => "",
        };
        let raw = if primary.is_empty() {
            str_field(art, "convert_to")
        } else {
            primary
        };
        raw.trim().to_ascii_lowercase()
    };
    if f64_field(art, "soul_pct").unwrap_or(0.0) > 0.0
        || f64_field(art, "soul_part").unwrap_or(0.0) > 0.0
        || kind == "soul"
        || dtype == "soul"
        || conv == "soul"
        || has_tag("soul")
    {
        return Err((
            "excluded_soul",
            "soul attacks cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if f64_field(art, "body_cost_share").unwrap_or(0.0) > 0.0
        || f64_field(art, "hp_cost").unwrap_or(0.0) > 0.0
    {
        return Err((
            "excluded_body_cost",
            "arts with body/health cost cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if f64_field(art, "escape").unwrap_or(0.0) > 0.0
        || bool_field(art, "is_escape")
        || kind == "escape"
        || has_tag("escape")
    {
        return Err((
            "excluded_escape",
            "escape arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    let heal_val = f64_field(art, "c_heal")
        .or_else(|| f64_field(art, "heal"))
        .unwrap_or(0.0);
    if heal_val > 0.0 || kind == "heal" || has_tag("heal") {
        return Err((
            "excluded_heal",
            "healing arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if bool_field(art, "is_ward")
        || art.fields.contains_key("ward")
        || art.fields.contains_key("s_tal")
        || matches!(kind.as_str(), "ward" | "cast_ward" | "standing_ward")
        || has_tag("ward")
    {
        return Err((
            "excluded_ward",
            "ward arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    for bad_tag in ["basic", "talisman", "artifact", "formation", "companion"] {
        if has_tag(bad_tag) || kind == bad_tag {
            let code = excluded_tag_code(bad_tag).unwrap_or("excluded_basic");
            return Err((
                code,
                format!("{bad_tag} arts cannot be sealed into a Phù Bảo"),
            ));
        }
    }
    let pool = str_field(art, "pool").trim().to_ascii_lowercase();
    if !pool.is_empty() && pool != "qi" {
        return Err((
            "excluded_second_pool",
            format!("second-pool arts ('{pool}') cannot be sealed into a Phù Bảo"),
        ));
    }
    let has_movements = art
        .fields
        .get("movements")
        .and_then(DataVal::as_list)
        .is_some_and(|list| !list.is_empty());
    if bool_field(art, "suite")
        || bool_field(art, "is_suite")
        || bool_field(art, "group_dependent")
        || has_movements
        || has_tag("suite")
    {
        return Err((
            "excluded_suite",
            "suite/group-dependent arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if bool_field(art, "self_sacrifice") || has_tag("self_sacrifice") {
        return Err((
            "excluded_self_sacrifice",
            "self-sacrifice arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if let Some(effects) = art.fields.get("effects").and_then(DataVal::as_list) {
        for raw_ef in effects {
            let Some(ef_map) = raw_ef.as_map() else {
                continue;
            };
            if ef_map
                .get("self_sacrifice")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
            {
                return Err((
                    "excluded_self_sacrifice",
                    "arts with self-sacrifice Effects cannot be sealed into a Phù Bảo".to_owned(),
                ));
            }
            if let Some(do_list) = ef_map.get("do").and_then(DataVal::as_list) {
                for raw_act in do_list {
                    if let Some(act_map) = raw_act.as_map() {
                        for k in act_map.keys() {
                            if SELF_SACRIFICE_ACTIONS.contains(&k.to_ascii_lowercase().as_str()) {
                                return Err((
                                    "excluded_self_sacrifice",
                                    "arts with self-sacrifice Effects cannot be sealed into a Phù Bảo"
                                        .to_owned(),
                                ));
                            }
                        }
                    }
                }
            }
        }
    }
    let standing_st = str_field(art, "standing_status")
        .trim()
        .to_ascii_lowercase();
    if matches!(aid.as_str(), "corpse_rot" | "qi_disruption")
        || matches!(kind.as_str(), "corpse_rot" | "qi_disruption")
        || matches!(standing_st.as_str(), "corpse_rot" | "qi_disruption")
        || has_tag("corpse_rot")
        || has_tag("qi_disruption")
    {
        return Err((
            "excluded_standing_status",
            "standing Corpse Rot / Qi Disruption arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if bool_field(art, "standing") {
        return Err((
            "excluded_standing_status",
            "standing status arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    let c_val = f64_field(art, "c_art")
        .or_else(|| f64_field(art, "c"))
        .unwrap_or(0.0);
    let has_hit_tag = has_tag("hit");
    if bool_field(art, "pure_over_time")
        || kind == "over_time"
        || (has_tag("over_time") && !has_hit_tag)
    {
        return Err((
            "excluded_over_time",
            "pure over-time arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if bool_field(art, "pure_curse")
        || kind == "curse"
        || (has_tag("curse") && c_val <= 0.0 && !has_hit_tag)
    {
        return Err((
            "excluded_pure_curse",
            "pure curse arts cannot be sealed into a Phù Bảo".to_owned(),
        ));
    }
    if c_val.is_nan() || c_val <= 0.0 {
        return Err((
            "no_direct_hit",
            "only direct-hit combat arts (c_art > 0) may be sealed into a Phù Bảo".to_owned(),
        ));
    }
    Ok(())
}
