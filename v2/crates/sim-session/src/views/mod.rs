//! Live read-only `SimHost` view builders backed by `WorldDb`, `GameData`, `sim-rules`, and `sim-combat`.

pub(crate) mod advisor_summary;
pub mod barter_appraisal;
pub mod character;
pub mod character_hud;
pub(crate) mod character_preflight;
pub mod combat_benchmark;
pub mod craft_abode;
pub mod dao;
pub mod dao_node_detail;
pub mod fight;
pub mod lifecycle;
pub(crate) mod map_snapshot;
pub mod observer_god;
pub(crate) mod observer_pulse;
pub mod portraits;
pub mod story;
pub mod tooltips;
pub mod world;

pub use portraits::{resolve_portrait_path, resolve_portrait_path_with_data};

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::RootState;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

/// Projects a read-only display name for `p`, replacing legacy census fixture placeholders
/// (`CensusMortal_*`) deterministically without mutating `WorldDb` (`RC-W4R4-02`).
#[must_use]
pub(crate) fn display_person_name(p: &PersonRecord) -> String {
    let pid_num = p.id.parse::<PersonId>().map(IdKey::get).unwrap_or(0);
    observer_god::observer_flashpoints::sanitize_census_display_name(&p.name, pid_num)
}

/// Normalizes an active sect rank token or alias to its canonical lowercase slug (`RC505-P1-31`).
/// Historical/retired tokens (`"founder"`, `"last_head"`, `"former_officer"`, `"war_marshal"`)
/// remain distinct non-privileged slugs so retired roles never gain active Head/Elder UI actions.
#[must_use]
pub fn canonical_sect_rank_slug(raw: &str) -> String {
    let trimmed = raw.trim();
    match trimmed.to_ascii_lowercase().as_str() {
        "tong_chu" | "head" | "leader" | "sect_head" => "tong_chu".to_owned(),
        "pho_tong_chu" | "vice_head" | "deputy_head" => "pho_tong_chu".to_owned(),
        "thai_thuong" | "supreme_elder" => "thai_thuong".to_owned(),
        "retired_head" => "retired_head".to_owned(),
        "truong_lao" | "elder" => "truong_lao".to_owned(),
        "khach_khanh" | "guest_elder" => "khach_khanh".to_owned(),
        "chan_truyen" | "core" | "core_disciple" => "chan_truyen".to_owned(),
        "chap_su" | "steward" => "chap_su".to_owned(),
        "noi_mon" | "inner" | "inner_disciple" => "noi_mon".to_owned(),
        "ngoai_mon" | "outer" | "outer_disciple" => "ngoai_mon".to_owned(),
        "tap_dich" | "servitor" | "servitor_disciple" => "tap_dich".to_owned(),
        other => other.to_owned(),
    }
}

/// Returns `true` when a `sect.truce[other]` entry is still active at `abs_season` (`RC505-P1-31`).
/// Numeric values are remaining countdown seasons (`1..=20` per `politics_war_ai.rs:7-55`);
/// object records compare `expires_season`/`until_season`/`until` against `abs_season`.
#[must_use]
pub(crate) fn is_truce_active(val: &Value, abs_season: i64) -> bool {
    match val {
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_i64().is_some_and(|rem| rem > 0),
        Value::Object(m) => m
            .get("expires_season")
            .or_else(|| m.get("until_season"))
            .or_else(|| m.get("until"))
            .and_then(Value::as_i64)
            .is_none_or(|exp| exp > abs_season),
        _ => false,
    }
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

/// Computes the canonical absolute season counter using `w_clock` when present,
/// guarding relative `0..=3` `season` fields when `season_i` is absent.
#[must_use]
pub(crate) fn resolve_clock_abs_season(year: i32, season: u32, db: &WorldDb) -> i64 {
    let clock = db.world.w_clock.as_ref();
    let clock_year = clock
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .unwrap_or_else(|| i64::from(year));
    match (
        clock.and_then(|c| c.get("season")).and_then(Value::as_i64),
        clock
            .and_then(|c| c.get("season_i"))
            .and_then(Value::as_i64),
    ) {
        (Some(s), Some(_)) => s,
        (Some(s), None) if s >= 4 => s,
        (Some(s), None) => clock_year * 4 + s,
        (None, Some(si)) => clock_year * 4 + si,
        (None, None) => i64::from(year) * 4 + i64::from(season),
    }
}

/// Computes absolute season from `SessionState` + `WorldDb::world.w_clock`.
#[must_use]
pub(crate) fn resolve_abs_season(session: &SessionState, db: &WorldDb) -> i64 {
    resolve_clock_abs_season(session.year as i32, session.season.max(0) as u32, db)
}

/// Resolves an optional person ID string (falling back to the active embodied player only;
/// returns `None` when unembodied instead of hijacking an arbitrary NPC, `RC5C-P3-02`).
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
    None
}

/// Returns `true` when `subject` and `other` have an active `dao_lu`/`spouse` bond AND an
/// explicit co-residence flag (`extras["co_residing_with"]` or pinned legacy `extras["co_residing"]`),
/// never plain town/home colocation (`IC-06`, `RC5C-P0-07`).
#[must_use]
pub(crate) fn is_co_residing(db: &WorldDb, subject: &PersonRecord, other: &PersonRecord) -> bool {
    if subject.id == other.id {
        return false;
    }
    let has_spouse_field = subject.spouse_id.as_deref() == Some(other.id.as_str())
        || other.spouse_id.as_deref() == Some(subject.id.as_str());
    let has_dao_lu_pin = subject.id.parse::<PersonId>().ok().is_some_and(|spid| {
        db.ties_by_person(spid).iter().any(|&tid| {
            let Some(tie) = db.ties.get(tid) else {
                return false;
            };
            if !sim_world::ties::is_pinned(tie) {
                return false;
            }
            let matches_pair = (tie.a == subject.id && tie.b == other.id)
                || (tie.a == other.id && tie.b == subject.id);
            if !matches_pair {
                return false;
            }
            let Some(pin_obj) = tie.pin.as_ref().and_then(Value::as_object) else {
                return false;
            };
            let is_pin_active = |key: &str| pin_obj.get(key).is_some_and(is_pin_entry_active);
            is_pin_active("dao_lu") || is_pin_active("spouse")
        })
    });
    if !has_spouse_field && !has_dao_lu_pin {
        return false;
    }

    if other.extras.get("co_residing_with").and_then(Value::as_str) == Some(subject.id.as_str())
        || subject
            .extras
            .get("co_residing_with")
            .and_then(Value::as_str)
            == Some(other.id.as_str())
    {
        return true;
    }

    let legacy_flag = |owner: &PersonRecord, target_id: &str| match owner.extras.get("co_residing")
    {
        Some(Value::Bool(true)) => true,
        Some(Value::Object(map)) => map.get(target_id).and_then(Value::as_bool) == Some(true),
        _ => false,
    };
    legacy_flag(other, &subject.id) || legacy_flag(subject, &other.id)
}

/// Canonical active predicate for a single entry inside `tie.pin` (`RC14-5C-44`).
/// Rejects `false`, `null`, and object records carrying `"ended": true`.
#[must_use]
pub(crate) fn is_pin_entry_active(v: &Value) -> bool {
    match v {
        Value::Bool(b) => *b,
        Value::Null => false,
        Value::Object(m) => m.get("ended").and_then(Value::as_bool) != Some(true),
        _ => true,
    }
}

/// Resolves an item's template slug defensively from `template_id` with v1 `template` fallback
/// (`RC14-5C-04`, `IC-W14-M3-04`).
#[must_use]
pub(crate) fn item_template_id(it: &sim_data::ItemRecord) -> Option<&str> {
    it.template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            it.template
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
}

/// Resolves an item card's visual template slug (`template_id -> template -> base`) strictly for
/// `ItemCardDto` and `RefiningItemDto` (`RC19-5C-07`, `IC-W19-ITEM-TEMPLATE-ID`).
///
/// Kept separate from [`item_template_id`] so World Legends relic deduplication never collapses
/// distinct legendary artifacts sharing a common weapon `base`.
#[must_use]
pub(crate) fn item_card_template_id(it: &sim_data::ItemRecord) -> Option<&str> {
    item_template_id(it).or_else(|| it.base.as_deref().filter(|s| !s.is_empty()))
}

/// True when `it` is neither marked `lost` nor stamped `destroyed_year` (`RC15-5C-20`).
#[must_use]
pub(crate) fn is_item_not_lost_or_destroyed(it: &sim_data::ItemRecord) -> bool {
    it.lost != Some(true) && it.extras.get("destroyed_year").is_none_or(Value::is_null)
}

/// Locale family used for view text (`vi*`, `zh*`, otherwise English; `RC15-5C-22`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Lang {
    /// Vietnamese (`vi`, `vi-VN`).
    Vi,
    /// Chinese (`zh_CN`, `zh-CN`, `zh-Hans`, ...).
    Zh,
    /// English / unknown locales.
    En,
}

impl Lang {
    /// Picks the text for this locale family.
    #[must_use]
    pub(crate) fn pick<'a>(self, en: &'a str, vi: &'a str, zh: &'a str) -> &'a str {
        match self {
            Self::Vi => vi,
            Self::Zh => zh,
            Self::En => en,
        }
    }

    /// Normalizes any BCP-47 / POSIX locale tag onto a [`Lang`].
    #[must_use]
    pub(crate) fn of(locale: &str) -> Self {
        let l = locale.trim().to_ascii_lowercase();
        if l.starts_with("vi") {
            Self::Vi
        } else if l.starts_with("zh") {
            Self::Zh
        } else {
            Self::En
        }
    }
}

/// Authored Chinese display name (`zh_cn` / `name_zh`), when the data row carries one.
#[must_use]
pub(crate) fn zh_name(fields: &OrdMap<String, sim_data::DataVal>) -> Option<&str> {
    ["zh_cn", "name_zh"]
        .iter()
        .filter_map(|k| fields.get(*k).and_then(sim_data::DataVal::as_str))
        .find(|s| !s.is_empty())
}

/// Resolves a spirit beast's loyalty using the canonical v1 default (`0.0`, `RC14-5C-39`).
#[must_use]
pub(crate) fn beast_loyalty(b: &PersonRecord) -> f64 {
    b.loyalty.unwrap_or(0.0)
}

/// Returns `true` when `key` identifies a place in `session.knowledge` (`"place:..."` or `"l<digits>"`).
fn is_place_knowledge_key(key: &str) -> bool {
    if key.starts_with("place:") {
        return true;
    }
    key.strip_prefix('l')
        .is_some_and(|rest| !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit()))
}

/// Returns `true` when `session.knowledge` actively tracks discovered places (ignoring non-place
/// codex entries such as `"recipe:*"`, `"herb:*"`, or `"clues"`, `RC14-5C-01`, `RC14-5C-02`).
#[must_use]
pub(crate) fn has_place_knowledge(session: &SessionState) -> bool {
    if let Some(places_val) = session.knowledge.get("places") {
        let non_empty = match places_val {
            Value::Object(m) => !m.is_empty(),
            Value::Array(a) => !a.is_empty(),
            _ => false,
        };
        if non_empty {
            return true;
        }
    }
    for bucket in ["known", "seen", "found"] {
        let Some(val) = session.knowledge.get(bucket) else {
            continue;
        };
        let has_place = match val {
            Value::Object(m) => m
                .iter()
                .any(|(k, v)| v != &Value::Bool(false) && is_place_knowledge_key(k)),
            Value::Array(arr) => arr
                .iter()
                .filter_map(Value::as_str)
                .any(is_place_knowledge_key),
            _ => false,
        };
        if has_place {
            return true;
        }
    }
    false
}

/// Returns `true` when `place_id` is present in `session.knowledge`'s place discovery buckets.
#[must_use]
pub(crate) fn mortal_knows_place(session: &SessionState, place_id: &str) -> bool {
    let prefixed = format!("place:{place_id}");
    for bucket in ["places", "known", "seen", "found"] {
        let Some(val) = session.knowledge.get(bucket) else {
            continue;
        };
        let hit = match val {
            Value::Object(m) => m
                .get(place_id)
                .or_else(|| m.get(&prefixed))
                .is_some_and(|v| v != &Value::Bool(false)),
            Value::Array(arr) => arr
                .iter()
                .filter_map(Value::as_str)
                .any(|s| s == place_id || s == prefixed),
            _ => false,
        };
        if hit {
            return true;
        }
    }
    false
}

/// Returns `true` when `place_id` was recorded in `player.extras["revealed_places"]` (`P1-ST27`).
fn player_revealed_place(player: &PersonRecord, place_id: &str) -> bool {
    match player.extras.get("revealed_places") {
        Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(place_id)),
        Some(Value::Object(m)) => m.get(place_id).is_some_and(|v| v != &Value::Bool(false)),
        _ => false,
    }
}

/// Canonical place visibility gate mirroring v1 `game_query.gd:_shown()` (`RC14-5C-01`):
/// - Places with `hidden == Some(true)` (secret realms) are hidden in BOTH Mortal and Observer modes.
/// - Non-hidden places are always visible in Observer mode or when no place-knowledge bucket exists.
/// - In Mortal mode with populated place knowledge, visible iff player is here, owns home here,
///   `player.extras["revealed_places"]` lists it, or `mortal_knows_place(session, &p.id)` holds.
#[must_use]
pub(crate) fn is_place_visible(
    p: &sim_data::PlaceRecord,
    session: Option<&SessionState>,
    db: &WorldDb,
    is_observer: bool,
) -> bool {
    if p.hidden == Some(true) {
        return false;
    }
    if is_observer {
        return true;
    }
    let Some(sess) = session else {
        return true;
    };
    if !has_place_knowledge(sess) {
        return true;
    }
    if let Ok(pid) = sess.player_id.parse::<PersonId>()
        && let Some(player) = db.people.get(pid)
        && (player.location_id.as_deref() == Some(p.id.as_str())
            || player.home_id.as_deref() == Some(p.id.as_str())
            || player_revealed_place(player, &p.id))
    {
        return true;
    }
    if mortal_knows_place(sess, &p.id) {
        return true;
    }
    // RC15-5C-02: public baseline (`map_knowledge.gd::start`) stays visible even when the seeded
    // `knowledge["places"]` set is missing or sparse, so one search discovery EXPANDS the map
    // instead of collapsing it to a single pin.
    if p.famous == Some(true)
        || p.kind
            .as_deref()
            .is_some_and(|k| PUBLIC_BASELINE_KINDS.contains(&k))
    {
        return true;
    }
    p.region_id.as_deref().is_some_and(|rid| {
        sess.player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .and_then(|pl| pl.home_id.as_deref())
            .and_then(|hid| parse_prefixed_id::<PlaceId>("l", hid))
            .and_then(|hid| db.places.get(hid))
            .is_some_and(|home| home.region_id.as_deref() == Some(rid))
    })
}

/// Place kinds every mortal knows from the start (`travel_rules.overview_kinds` defaults).
const PUBLIC_BASELINE_KINDS: [&str; 8] = [
    "city",
    "great_seat",
    "minor_seat",
    "town",
    "sect_hall",
    "market",
    "village",
    "mine",
];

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
                    .and_then(|m| m.get(item_id))
                    .map(String::as_str)
                    .filter(|s| !s.is_empty());
                if let Some(s) = slot {
                    if out.contains_key(s) {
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

#[cfg(test)]
#[path = "world_map_w13_tests.rs"]
mod world_map_w13_tests;
#[cfg(test)]
#[path = "world_social_w13_tests.rs"]
mod world_social_w13_tests;
