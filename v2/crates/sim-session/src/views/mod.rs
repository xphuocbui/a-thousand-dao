//! Live read-only `SimHost` view builders backed by `WorldDb`, `GameData`, `sim-rules`, and `sim-combat`.

pub mod character;
pub mod craft_abode;
pub mod dao;
pub mod fight;
pub mod lifecycle;
pub mod observer_god;
pub mod story;
pub mod world;

use std::sync::OnceLock;

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, SectId, fnv1a_32_str};
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::RootState;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

const PORTRAITS_JSON: &str = include_str!("../../../../../assets/portraits/portraits.json");

const VERIFIED_BEAST_PORTRAITS: &[&str] = &[
    "bach_ho_vuong",
    "bich_lam_dieu",
    "family_cattle_turtle",
    "family_crane_raptor",
    "family_lynx_tiger",
    "family_sable_marten",
    "family_seal_aquatic",
    "family_spirit_bird",
    "family_spirit_steed",
    "family_wolf_hound",
    "han_suong_lang",
    "huyen_bang_quy",
    "loi_van_ky",
    "thanh_phong_bang",
    "thuong_hai_giao",
    "xich_diem_loan",
];

struct PortraitCatalog {
    types: Vec<String>,
    cast: OrdMap<String, ()>,
    tribulation: OrdMap<String, ()>,
}

fn portrait_catalog() -> &'static PortraitCatalog {
    static CAT: OnceLock<PortraitCatalog> = OnceLock::new();
    CAT.get_or_init(|| {
        let mut types = Vec::new();
        let mut cast = OrdMap::new();
        let mut tribulation = OrdMap::new();
        if let Ok(val) = serde_json::from_str::<Value>(PORTRAITS_JSON) {
            if let Some(arr) = val.get("type").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        types.push(s.to_owned());
                    }
                }
            }
            if let Some(arr) = val.get("cast").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        cast.insert(s.to_owned(), ());
                    }
                }
            }
            if let Some(arr) = val.get("tribulation").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        tribulation.insert(s.to_owned(), ());
                    }
                }
            }
        }
        PortraitCatalog {
            types,
            cast,
            tribulation,
        }
    })
}

/// Maps an internal sect rank token onto its proper Vietnamese diacritic title (`sects_members.json`).
#[must_use]
pub fn sect_rank_label(raw: &str) -> String {
    let trimmed = raw.trim();
    match trimmed.to_ascii_lowercase().as_str() {
        "tong_chu" | "head" | "leader" | "sect_head" => "Tông Chủ".to_owned(),
        "pho_tong_chu" | "vice_head" | "deputy_head" => "Phó Tông Chủ".to_owned(),
        "thai_thuong" | "supreme_elder" => "Thái Thượng Trưởng Lão".to_owned(),
        "retired_head" => "Tông Chủ Thoái Vị".to_owned(),
        "truong_lao" | "elder" => "Trưởng Lão".to_owned(),
        "khach_khanh" | "guest_elder" => "Khách Khanh".to_owned(),
        "chan_truyen" | "core" | "core_disciple" => "Chân Truyền".to_owned(),
        "chap_su" | "steward" => "Chấp Sự".to_owned(),
        "noi_mon" | "inner" | "inner_disciple" => "Nội Môn".to_owned(),
        "ngoai_mon" | "outer" | "outer_disciple" | "" => "Ngoại Môn".to_owned(),
        "tap_dich" | "servitor" | "servitor_disciple" => "Tạp Dịch".to_owned(),
        _ => trimmed.to_owned(),
    }
}

/// Humanizes mixed-language stat labels and raw snake_case technique/art slugs.
#[must_use]
pub fn humanize_stat_or_art_label(raw: &str) -> String {
    let trimmed = raw.trim();
    match trimmed.to_ascii_lowercase().as_str() {
        "alchemy_success" | "luyện đan success" => return "Alchemy Success".to_owned(),
        "alchemy_yield" | "pills per luyện đan" => return "Pills per Alchemy".to_owned(),
        "cultivation_speed_pct" | "tu luyện speed" => return "Cultivation Speed".to_owned(),
        "cultivation_speed_per_element_pct" | "tu luyện speed per linh căn element" => {
            return "Cultivation Speed per Root Element".to_owned();
        }
        "refining_success" | "luyện bảo success" => return "Refining Success".to_owned(),
        "refining_furnace" | "địa hỏa lò level" => {
            return "Earth-Fire Furnace Level".to_owned();
        }
        "talisman_success" | "phù lục success" => return "Talisman Success".to_owned(),
        "talisman_altar" | "phù án level" => return "Talisman Altar Level".to_owned(),
        "artifact_power_pct" | "pháp bảo power" => return "Artifact Power".to_owned(),
        "artifact_attack_pct" | "pháp bảo attack" => return "Artifact Attack".to_owned(),
        "artifact_defense_pct" | "pháp bảo defense" => return "Artifact Defense".to_owned(),
        "artifact_slots" | "extra pháp bảo slots" => return "Extra Artifact Slots".to_owned(),
        "single_artifact" | "only one pháp bảo, much stronger" => {
            return "Single Artifact Mastery".to_owned();
        }
        "dan_doc_resist_pct" | "đan độc resistance" => {
            return "Pill Toxin Resistance".to_owned();
        }
        "dan_doc_decay" | "đan độc fading per season" => {
            return "Pill Toxin Decay / Season".to_owned();
        }
        "dan_doc_no_penalty" | "đan độc no longer weakens pills" => {
            return "Pill Toxin Immunity".to_owned();
        }
        "tam_ma_resist_pct" | "tâm ma resistance" => return "Heart Demon Resistance".to_owned(),
        "field_plots" | "linh điền plots" => return "Herb Field Plots".to_owned(),
        "co_duyen_pct" | "cơ duyên frequency" => return "Fated Encounter Frequency".to_owned(),
        "density_bonus" | "linh khí density" => return "Ambient Qi Density".to_owned(),
        "formation_power_pct" | "trận pháp strength" => return "Formation Strength".to_owned(),
        "safe_failure" | "failed breakthroughs cost no tu vi, half the tâm ma" => {
            return "Safe Breakthrough Failure".to_owned();
        }
        "khi_huyet_pct" | "khí huyết" => return "Vitality (Khí Huyết)".to_owned(),
        "linh_luc_pct" | "linh lực" => return "Spiritual Qi (Linh Lực)".to_owned(),
        "than_thuc_pct" | "thần thức" => return "Divine Sense (Thần Thức)".to_owned(),
        "than_thuc_cost_pct" | "thần thức cost" => return "Divine Sense Cost".to_owned(),
        "leech_linh_luc_pct" | "leech linh lực" => return "Spiritual Qi Leech".to_owned(),
        "linh_luc_on_crit_pct" | "linh lực on crit" => return "Spiritual Qi on Crit".to_owned(),
        "linh_luc_on_hit_pct" | "linh lực on hit" => return "Spiritual Qi on Hit".to_owned(),
        "linh_luc_regen_pct" | "linh lực regen" => return "Spiritual Qi Regen".to_owned(),
        "linh_luc_regen_inc_pct" | "linh lực regen inc" => {
            return "Spiritual Qi Regen Bonus".to_owned();
        }
        "lifespan_years" | "lifespan_pct" | "thọ nguyên" => {
            return "Lifespan (Thọ Nguyên)".to_owned();
        }
        "single_slash" => return "Single Slash".to_owned(),
        "basic_strike" => return "Basic Strike".to_owned(),
        _ => {}
    }
    if trimmed.contains('_') || trimmed.contains('-') {
        return trimmed
            .split(['_', '-'])
            .filter(|part| !part.is_empty())
            .map(title_word)
            .collect::<Vec<_>>()
            .join(" ");
    }
    trimmed.to_owned()
}

fn title_word(word: &str) -> String {
    let mut chars = word.chars();
    let Some(first) = chars.next() else {
        return String::new();
    };
    let mut out = first.to_uppercase().to_string();
    out.push_str(chars.as_str());
    out
}

/// Resolves a deterministic, verified portrait asset path under `assets/portraits/`.
///
/// Mirrors `portrait_picker.gd`: explicit verified path -> cast painting (aging phase aware) ->
/// beast painting -> `type` cascade (`sex_look_dress_tier_variant`). Every returned path is
/// verified against `assets/portraits/portraits.json` or the verified beast set.
#[must_use]
pub fn resolve_portrait_path(person: &PersonRecord, db: &WorldDb) -> Option<String> {
    let cat = portrait_catalog();

    // 1. Honor existing explicit portrait_path only when verified inside our catalog.
    if let Some(raw) = person.portrait_path.as_deref() {
        let norm = raw.trim().trim_start_matches("res://");
        if let Some(verified) = verify_portrait_rel_path(norm, cat) {
            return Some(verified);
        }
    }

    // 2. Spirit beast portraits.
    if person.is_beast {
        let key = person.species.as_deref().unwrap_or("").trim();
        if VERIFIED_BEAST_PORTRAITS.contains(&key) {
            return Some(format!("assets/portraits/beasts/{key}.webp"));
        }
        let fold = key.to_ascii_lowercase();
        let picked = if fold.contains("tiger") || fold.contains("lynx") || fold.contains("ho") {
            "family_lynx_tiger"
        } else if fold.contains("bird") || fold.contains("loan") || fold.contains("dieu") {
            "family_spirit_bird"
        } else if fold.contains("crane") || fold.contains("bang") || fold.contains("raptor") {
            "family_crane_raptor"
        } else if fold.contains("turtle") || fold.contains("quy") || fold.contains("cattle") {
            "family_cattle_turtle"
        } else if fold.contains("seal") || fold.contains("giao") || fold.contains("aquatic") {
            "family_seal_aquatic"
        } else if fold.contains("steed") || fold.contains("horse") || fold.contains("ky") {
            "family_spirit_steed"
        } else if fold.contains("marten") || fold.contains("sable") {
            "family_sable_marten"
        } else {
            "family_wolf_hound"
        };
        return Some(format!("assets/portraits/beasts/{picked}.webp"));
    }

    // 3. Authored cast portrait with aging stage variant (`__p2`, `__p1`).
    if let Some(cast_key) = person
        .cast_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let stage = portrait_age_stage(person);
        if stage >= 2 {
            let p2 = format!("{cast_key}__p2");
            if cat.cast.contains_key(&p2) {
                return Some(format!("assets/portraits/cast/{p2}.webp"));
            }
        }
        if stage >= 1 {
            let p1 = format!("{cast_key}__p1");
            if cat.cast.contains_key(&p1) {
                return Some(format!("assets/portraits/cast/{p1}.webp"));
            }
        }
        if cat.cast.contains_key(&cast_key.to_owned()) {
            return Some(format!("assets/portraits/cast/{cast_key}.webp"));
        }
    }

    // 4. Deterministic generic type portrait cascade matching v1 `portrait_picker.gd`.
    if cat.types.is_empty() {
        return None;
    }
    let sex = match person
        .gender
        .as_deref()
        .map(|s| s.trim().to_ascii_lowercase())
        .as_deref()
    {
        Some("f" | "female" | "nu" | "nữ") => "f",
        Some("m" | "male" | "nam") => "m",
        _ => {
            if fnv1a_32_str(&format!("{}:sex", person.id)).is_multiple_of(2) {
                "m"
            } else {
                "f"
            }
        }
    };
    let look = match portrait_age_stage(person) {
        0 => "youth",
        2 => "elder",
        _ => "prime",
    };
    let tier = if person.realm_index >= 2 {
        "high"
    } else {
        "low"
    };
    let dress = portrait_dress_slug(person, db);
    let prefixes = [
        format!("{sex}_{look}_{dress}_{tier}_"),
        format!("{sex}_{look}_loose_{tier}_"),
        format!("{sex}_{look}_"),
        format!("{sex}_"),
    ];
    let h = fnv1a_32_str(&person.id) as usize;
    for prefix in &prefixes {
        let hits: Vec<&str> = cat
            .types
            .iter()
            .filter(|k| k.starts_with(prefix.as_str()))
            .map(String::as_str)
            .collect();
        if !hits.is_empty() {
            return Some(format!(
                "assets/portraits/type/{}.webp",
                hits[h % hits.len()]
            ));
        }
    }
    Some(format!(
        "assets/portraits/type/{}.webp",
        cat.types[h % cat.types.len()]
    ))
}

fn verify_portrait_rel_path(norm: &str, cat: &PortraitCatalog) -> Option<String> {
    let rest = norm.strip_prefix("assets/portraits/")?;
    let stem = rest.strip_suffix(".webp")?;
    if let Some(key) = stem.strip_prefix("beasts/") {
        return VERIFIED_BEAST_PORTRAITS
            .contains(&key)
            .then(|| format!("assets/portraits/beasts/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("cast/") {
        return cat
            .cast
            .contains_key(&key.to_owned())
            .then(|| format!("assets/portraits/cast/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("tribulation/") {
        return cat
            .tribulation
            .contains_key(&key.to_owned())
            .then(|| format!("assets/portraits/tribulation/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("type/") {
        return cat
            .types
            .iter()
            .any(|k| k == key)
            .then(|| format!("assets/portraits/type/{key}.webp"));
    }
    None
}

fn portrait_age_stage(person: &PersonRecord) -> u8 {
    if person.aged_old {
        return 2;
    }
    if person.age < 24.0 { 0 } else { 1 }
}

fn portrait_dress_slug(person: &PersonRecord, db: &WorldDb) -> &'static str {
    let Some(sid) = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<SectId>().ok())
    else {
        return "loose";
    };
    let Some(sect) = db.sects.get(sid) else {
        return "loose";
    };
    match sect.key.as_str() {
        "bang_tam" => "bang_tam",
        "lac_ha" => "lac_ha",
        "phuong_minh" => "phuong_minh",
        "thien_xu" => "thien_xu",
        "thinh_vu" => "thinh_vu",
        "thuy_vi" => "thuy_vi",
        "tung_dao" => "tung_dao",
        _ => match sect.alignment.as_deref().unwrap_or("trung") {
            "chinh" => "minor_chinh",
            "ma" => "minor_ma",
            _ => "minor_trung",
        },
    }
}

/// Resolves an optional person ID string (falling back to player or first living NPC).
#[must_use]
pub fn resolve_person_id(
    requested: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<PersonId> {
    if let Some(raw) = requested.map(str::trim).filter(|s| !s.is_empty())
        && let Ok(pid) = raw.parse::<PersonId>()
        && db.people.get(pid).is_some()
    {
        return Some(pid);
    }
    if let Ok(pid) = session.player_id.parse::<PersonId>()
        && db.people.get(pid).is_some()
    {
        return Some(pid);
    }
    db.living().first().copied()
}

/// Resolves a place ID string (`"l123"`) to its display name.
#[must_use]
pub fn place_name(db: &WorldDb, raw_place_id: Option<&str>) -> Option<String> {
    let lid = parse_prefixed_id::<PlaceId>("l", raw_place_id?)?;
    db.places.get(lid).map(|p| p.name.clone())
}

/// Resolves a sect ID string (`"s12"`) to its display name.
#[must_use]
pub fn sect_name(db: &WorldDb, raw_sect_id: Option<&str>) -> Option<String> {
    let sid = raw_sect_id?.parse::<SectId>().ok()?;
    db.sects.get(sid).map(|s| s.name.clone())
}

/// Extracts open Dao Do raw node IDs from `PersonRecord::tree_nodes`.
#[must_use]
pub fn extract_open_tree_nodes(person: &PersonRecord) -> Vec<u32> {
    person.tree_nodes.clone()
}

/// Extracts active cluster mastery assignments (`cluster_id -> mastery_id`).
#[must_use]
pub fn extract_masteries(person: &PersonRecord) -> OrdMap<u32, String> {
    let mut out = OrdMap::new();
    let Some(obj) = person.dao_do_masteries.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in obj {
        if let Ok(cid) = k.parse::<u32>()
            && let Some(mid) = v.as_str()
            && !mid.is_empty()
        {
            out.insert(cid, mid.to_owned());
        }
    }
    out
}

/// Extracts unlocked Dao Way IDs from `PersonRecord::ways_unlocked`.
#[must_use]
pub fn extract_unlocked_ways(person: &PersonRecord) -> Vec<String> {
    let mut out = Vec::new();
    match person.ways_unlocked.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str()
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if v.as_bool() != Some(false) && !k.is_empty() {
                    out.push(k.clone());
                }
            }
        }
        _ => {}
    }
    out
}

/// Extracts per-Way open node lists (`way_id -> Vec<u32>`).
#[must_use]
pub fn extract_way_nodes_open(person: &PersonRecord) -> OrdMap<String, Vec<u32>> {
    let mut out = OrdMap::new();
    let Some(obj) = person.way_nodes_open.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (wid, val) in obj {
        let mut nodes = Vec::new();
        if let Some(arr) = val.as_array() {
            for item in arr {
                if let Some(id) = item.as_u64().and_then(|v| u32::try_from(v).ok()) {
                    nodes.push(id);
                }
            }
        }
        out.insert(wid.clone(), nodes);
    }
    out
}

/// Builds a pure [`RootState`] from a `PersonRecord`'s `linh_can` JSON value.
#[must_use]
pub fn extract_root_state(person: &PersonRecord) -> RootState {
    let mut root = RootState::default();
    let Some(obj) = person.linh_can.as_ref().and_then(Value::as_object) else {
        return root;
    };
    if let Some(elems) = obj.get("elements").and_then(Value::as_object) {
        for (k, v) in elems {
            if let Some(val) = v.as_f64() {
                root.elements.insert(k.clone(), val);
            }
        }
    }
    if let Some(vars) = obj.get("variants").and_then(Value::as_object) {
        for (k, v) in vars {
            if let Some(val) = v.as_f64() {
                root.variants.insert(k.clone(), val);
            }
        }
    }
    if let Some(road) = obj.get("road").and_then(Value::as_object) {
        for (k, v) in road {
            if let Some(val) = v.as_f64() {
                root.road.insert(k.clone(), val);
            }
        }
    }
    root
}

/// Extracts a realm display name from `GameData::realms` (falling back to `"Realm N"`).
#[must_use]
pub fn realm_display_name(gd: Option<&GameData>, realm_index: i64) -> String {
    if let Some(data) = gd
        && let Ok(idx) = usize::try_from(realm_index.max(0))
        && let Some((_, _, r)) = data.realms.iter().nth(idx)
    {
        return r.name.clone();
    }
    format!("Realm {realm_index}")
}

/// Extracts a numeric float field from a JSON object, trying `key` then returning `default`.
#[must_use]
pub fn json_f64(val: Option<&Value>, key: &str, default: f64) -> f64 {
    val.and_then(|v| v.get(key))
        .and_then(Value::as_f64)
        .unwrap_or(default)
}

/// Extracts a string field from a JSON value.
#[must_use]
pub fn json_str(val: Option<&Value>, key: &str) -> Option<String> {
    val.and_then(|v| v.get(key))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Safely converts `usize` length to `u32`.
#[must_use]
pub fn len_u32(len: usize) -> u32 {
    u32::try_from(len).unwrap_or(u32::MAX)
}

/// Extracts tile coordinates `[x, y]` from a JSON array.
#[must_use]
pub fn parse_tile(value: Option<&Value>) -> Option<[i32; 2]> {
    let arr = value?.as_array()?;
    if arr.len() < 2 {
        return None;
    }
    let to_i32 = |v: &Value| -> Option<i32> {
        v.as_i64()
            .and_then(|n| i32::try_from(n).ok())
            .or_else(|| v.as_f64().map(|f| f as i32))
    };
    Some([to_i32(&arr[0])?, to_i32(&arr[1])?])
}

/// Resolves numeric person ID from string key.
#[must_use]
pub fn person_key_str(id: PersonId) -> String {
    format!("p{}", id.get())
}

/// Builds a map of equipped slot -> item ID from `PersonRecord::equipped`.
/// Supports both v2 Object format (`{slot: item_id | [item_id, ...]}`) and v1 Array format
/// (`[item_id, ...]` paired with `person.equip_slots`).
#[must_use]
pub fn equipped_slot_map(person: &PersonRecord) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    match person.equipped.as_ref() {
        Some(Value::Object(obj)) => {
            for (slot, val) in obj {
                match val {
                    Value::String(item_id) if !item_id.is_empty() => {
                        out.insert(slot.clone(), item_id.clone());
                    }
                    Value::Array(arr) => {
                        for (idx, item) in arr.iter().enumerate() {
                            if let Some(item_id) = item.as_str().filter(|s| !s.is_empty()) {
                                out.insert(format!("{slot}:{idx}"), item_id.to_owned());
                            }
                        }
                    }
                    _ => {}
                }
            }
        }
        Some(Value::Array(arr)) => {
            let slots_map = person.equip_slots.as_ref();
            let mut extra_idx = 0_usize;
            for item in arr {
                let Some(item_id) = item.as_str().filter(|s| !s.is_empty()) else {
                    continue;
                };
                let slot = slots_map
                    .and_then(|m| m.get(&item_id.to_owned()))
                    .map(String::as_str)
                    .filter(|s| !s.is_empty());
                if let Some(s) = slot {
                    if out.contains_key(&s.to_owned()) {
                        out.insert(format!("{s}:{extra_idx}"), item_id.to_owned());
                        extra_idx += 1;
                    } else {
                        out.insert(s.to_owned(), item_id.to_owned());
                    }
                } else {
                    out.insert(format!("extra:{extra_idx}"), item_id.to_owned());
                    extra_idx += 1;
                }
            }
        }
        _ => {}
    }
    out
}

/// Extracts the primary element slug from a `PersonRecord`.
#[must_use]
pub fn primary_element(person: &PersonRecord) -> String {
    let root = extract_root_state(person);
    let mut best = ("kim".to_owned(), -1.0_f64);
    for (el, &purity) in root.elements.iter() {
        if purity > best.1 {
            best = (el.clone(), purity);
        }
    }
    best.0
}
