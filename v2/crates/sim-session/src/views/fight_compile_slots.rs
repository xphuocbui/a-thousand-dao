//! Free-slot budget tracking (`StatSheet` + active effects + worn named items),
//! Track C combat compiler fields (`carried_ground_share`, `diagram_always`, `prep_choices`,
//! `alt_arts`, `stored_jade_art`, `chosen_tag`, `plain_order`), and Cap #17 companion hook pruning.

use serde_json::{Value, json};
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::WorldDb;

use super::fight_compile_extra::collect_character_art_pool_ids;
use super::fight_compile_sheet::{CompileGraphs, build_full_sheet};
use crate::views::dao::way_state_from_person;
use crate::views::{equipped_slot_map, humanize_stat_or_art_label};

const ALL_FREE_SLOT_KINDS: &[&str] = &[
    "talisman",
    "artifact_active",
    "escape",
    "pill",
    "feint",
    "palm",
];

const OVERFLOW_FREE_SLOT_KINDS: &[&str] = &["artifact_active", "escape", "pill", "feint", "palm"];

/// Tracks `free_slots[kind]` budgets and per-slot `free_slots_min_cd` thresholds across
/// `StatSheet`, held Dao Do/Way/Mastery effects, technique effects, and worn named items.
#[derive(Debug, Default)]
pub(super) struct FreeSlotTracker {
    rem_slots: OrdMap<String, Vec<f64>>,
    totals: OrdMap<String, usize>,
    seen_effects: Vec<String>,
}

impl FreeSlotTracker {
    #[must_use]
    pub(super) fn from_sheet_and_sources(
        sheet: &StatSheet,
        gd: &GameData,
        held_effects: &[String],
        owned_items: &[ItemRecord],
        used_ids: &[String],
    ) -> Self {
        let mut tracker = Self::default();
        for &kind in ALL_FREE_SLOT_KINDS {
            let cap = gmath::floori(sheet.total(&format!("free_slots_{kind}"))).max(0) as usize;
            if cap > 0 {
                tracker.add_slots(kind, cap, 0.0);
            }
        }
        for raw in held_effects {
            tracker.absorb_effect(gd, raw);
        }
        for iid in used_ids {
            let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
                continue;
            };
            if !crate::views::is_item_not_lost_or_destroyed(it)
                || it.reserved.unwrap_or(false)
                || it.consigned.unwrap_or(false)
            {
                continue;
            }
            if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
                && let Some(cit) = gd.combat_items.get_by_key(named)
            {
                for ev in &cit.effects {
                    if let Some(ename) = ev.as_str() {
                        tracker.absorb_effect(gd, ename);
                    }
                }
            }
        }
        tracker
    }

    pub(super) fn absorb_effect(&mut self, gd: &GameData, raw_eff: &str) {
        let short = effect_short_name(raw_eff);
        if short.is_empty() || self.seen_effects.iter().any(|s| s == short) {
            return;
        }
        self.seen_effects.push(short.to_owned());
        let Some(ed) = gd.combat_effects.get_by_key(short) else {
            return;
        };
        if ed.not_run || ed.free_slots.is_empty() {
            return;
        }
        let min_cd = ed.free_slots_min_cd.unwrap_or(0.0).max(0.0);
        for (fk, &cnt) in ed.free_slots.iter() {
            if cnt > 0 && ALL_FREE_SLOT_KINDS.contains(&fk.as_str()) {
                self.add_slots(fk, cnt as usize, min_cd);
            }
        }
    }

    fn add_slots(&mut self, kind: &str, count: usize, min_cd: f64) {
        if count == 0 {
            return;
        }
        let prev = self.totals.get(kind).copied().unwrap_or(0);
        self.totals.insert(kind.to_owned(), prev + count);
        let entry = match self.rem_slots.get_mut(kind) {
            Some(list) => list,
            None => {
                self.rem_slots.insert(kind.to_owned(), Vec::new());
                match self.rem_slots.get_mut(kind) {
                    Some(list) => list,
                    None => return,
                }
            }
        };
        for _ in 0..count {
            entry.push(min_cd);
        }
        entry.sort_by(f64::total_cmp);
    }

    pub(super) fn try_take(&mut self, kind: &str, art_cd: f64) -> bool {
        let Some(list) = self.rem_slots.get_mut(kind) else {
            return false;
        };
        // Pick the strictest eligible min_cd <= art_cd so restricted slots are spent first.
        let Some(best_idx) = list.iter().rposition(|&req_cd| art_cd + 1e-6 >= req_cd) else {
            return false;
        };
        list.remove(best_idx);
        true
    }

    #[must_use]
    pub(super) fn total(&self, kind: &str) -> usize {
        self.totals.get(kind).copied().unwrap_or(0)
    }

    #[must_use]
    pub(super) fn to_json(&self) -> Value {
        let mut map = serde_json::Map::new();
        for &kind in ALL_FREE_SLOT_KINDS {
            let cnt = self.total(kind);
            if cnt > 0 {
                map.insert(kind.to_owned(), json!(cnt));
            }
        }
        Value::Object(map)
    }
}

/// Context for [`push_lib_art_with_free`] keeping argument count clean with zero `#[allow]`.
pub(super) struct ArtPushCtx<'a> {
    pub gd: &'a GameData,
    pub cap: usize,
    pub seen: &'a mut Vec<String>,
    pub arts: &'a mut Vec<Value>,
    pub free_tracker: Option<&'a mut FreeSlotTracker>,
}

pub(super) fn push_lib_art_with_free(
    ctx: &mut ArtPushCtx<'_>,
    aid: &str,
    common: bool,
    is_artifact_source: bool,
    extra: Option<Value>,
) {
    let Some(art_def) = ctx.gd.combat_arts.get_by_key(aid) else {
        return;
    };
    if ctx.seen.iter().any(|x| x == aid) {
        return;
    }
    let ord_count = ctx
        .arts
        .iter()
        .filter(|a| {
            let is_tal_free = a
                .get("talisman_free_slot")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let free_k = a
                .get("free_slot_kind")
                .and_then(Value::as_str)
                .unwrap_or("");
            !is_tal_free && free_k.is_empty()
        })
        .count();
    let mut overflow_kind: Option<&str> = None;
    let mut merge_artifact_tag = false;
    if ord_count >= ctx.cap {
        let Some(ft) = ctx.free_tracker.as_deref_mut() else {
            return;
        };
        let cd = f64::from(art_def.cooldown);
        let explicit = art_def
            .fields
            .get("free_slot_kind")
            .and_then(DataVal::as_str)
            .filter(|k| OVERFLOW_FREE_SLOT_KINDS.contains(k));
        let is_escape = art_def
            .fields
            .get("escape")
            .and_then(DataVal::as_f64)
            .is_some_and(|v| v > 0.0)
            || art_def.group == "escape"
            || art_def.tags.iter().any(|t| t == "escape");
        let mut claimed: Option<&str> = None;
        if let Some(ek) = explicit
            && ft.try_take(ek, cd)
        {
            claimed = Some(ek);
        }
        if claimed.is_none() && is_escape && ft.try_take("escape", cd) {
            claimed = Some("escape");
        }
        if claimed.is_none()
            && (art_def.group == "feint" || art_def.tags.iter().any(|t| t == "feint"))
            && ft.try_take("feint", cd)
        {
            claimed = Some("feint");
        }
        if claimed.is_none()
            && (art_def.group == "palm" || art_def.tags.iter().any(|t| t == "palm"))
            && ft.try_take("palm", cd)
        {
            claimed = Some("palm");
        }
        if claimed.is_none()
            && (is_artifact_source
                || art_def.group == "artifact_active"
                || art_def.tags.iter().any(|t| t == "artifact_active"))
            && ft.try_take("artifact_active", cd)
        {
            claimed = Some("artifact_active");
            merge_artifact_tag = true;
        }
        let Some(kind) = claimed else {
            return;
        };
        overflow_kind = Some(kind);
    }
    ctx.seen.push(aid.to_owned());
    let mut obj = serde_json::Map::new();
    obj.insert("lib".to_owned(), json!(aid));
    if common {
        obj.insert("is_common_rolled".to_owned(), json!(true));
    }
    if let Some(kind) = overflow_kind {
        obj.insert("free_slot_kind".to_owned(), json!(kind));
    }
    if let Some(Value::Object(ex)) = extra {
        for (k, v) in ex {
            obj.insert(k, v);
        }
    }
    if merge_artifact_tag {
        let mut tags: Vec<String> = obj
            .get("tags")
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_else(|| art_def.tags.clone());
        if !tags.iter().any(|t| t == "artifact_active") {
            tags.push("artifact_active".to_owned());
        }
        obj.insert("tags".to_owned(), json!(tags));
    }
    ctx.arts.push(Value::Object(obj));
}

/// Active effect boolean flags scanned once across held, technique, and worn named-item effects.
#[derive(Debug, Default, Clone, Copy)]
pub(super) struct EffectFlagState {
    pub carried_ground: bool,
    pub sky_array: bool,
    pub diagram_always: bool,
}

#[must_use]
pub(super) fn effect_short_name(raw: &str) -> &str {
    raw.split(" (").next().unwrap_or(raw).trim()
}

/// Scans `held_effects`, `tech_effects`, and worn named-item effects for Track C flags.
#[must_use]
pub(super) fn scan_effect_flags(
    gd: &GameData,
    held_effects: &[String],
    tech_effects: &[Value],
    owned_items: &[ItemRecord],
    used_ids: &[String],
) -> EffectFlagState {
    let mut state = EffectFlagState::default();
    let mut check = |raw: &str| {
        let short = effect_short_name(raw);
        if short.is_empty() {
            return;
        }
        if short == "The Sky Is Your Array" {
            state.sky_array = true;
        }
        if let Some(ed) = gd.combat_effects.get_by_key(short)
            && !ed.not_run
        {
            if ed.carried_ground {
                state.carried_ground = true;
            }
            if ed.diagram_always {
                state.diagram_always = true;
            }
        }
    };
    for raw in held_effects {
        check(raw);
    }
    for tv in tech_effects {
        if let Some(s) = tv.as_str() {
            check(s);
        }
    }
    for iid in used_ids {
        let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        if !crate::views::is_item_not_lost_or_destroyed(it)
            || it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
        {
            continue;
        }
        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(cit) = gd.combat_items.get_by_key(named)
        {
            for ev in &cit.effects {
                if let Some(s) = ev.as_str() {
                    check(s);
                }
            }
        }
    }
    state
}

/// Optional per-fight compile overrides (encounter situation, explicit multi-slot combat belt
/// pills, carried ground L4 points, and ranking consumable exclusion; `RC14-5C-21`).
#[derive(Clone, Copy, Debug, Default)]
pub struct FightCompileContext<'a> {
    /// Encounter situation override (`"foreseen"`, `"ambush"`, or `"blind"`).
    pub situation: Option<&'a str>,
    /// Explicit multi-slot combat belt pill tokens (item IDs or recipe template IDs).
    pub belt_pills: Option<&'a [String]>,
    /// Carried-ground L4 bonus points scaled by situation share.
    pub carried_l4_pts: Option<f64>,
    /// When `true`, excludes all finite consumables while allowing formations to lay.
    pub for_ranking: bool,
    /// Pure arena (`IC-W15-M3-INT-03`): suppresses every consumable, fight and Dao prep, and Phu
    /// Bao, and never lays the carried diagram, so tournament fights are decided by build alone.
    pub pure_arena: bool,
    /// Tribulation compile (`IC-W15-M3-INT-03`): excludes combat belt pills (NPC + player) only.
    pub exclude_belt_pills: bool,
    /// Forces the situation preset used for fight-prep resolution (e.g. `"foreseen"` for
    /// tribulations) instead of the person's stored `fight_prep.situation`.
    pub prep_preset_override: Option<&'a str>,
}

/// Resolves `(is_blind, for_ranking, situation)` for the current compile pass, honoring an
/// explicit [`FightCompileContext`] situation override before `person.extras` (`RC14-5C-12`, `RC14-5C-21`).
#[must_use]
pub(super) fn resolve_fight_mode(
    person: &PersonRecord,
    ctx_situation: Option<&str>,
) -> (bool, bool, &'static str) {
    let fp = person.extras.get("fight_prep").and_then(Value::as_object);
    let explicit_sit = ctx_situation
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            fp.and_then(|m| m.get("situation"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        });
    let sit_raw = explicit_sit.unwrap_or_else(|| {
        person
            .extras
            .get("fight_situation")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim()
    });
    let is_blind = if let Some(es) = explicit_sit {
        es.eq_ignore_ascii_case("blind")
    } else {
        person
            .extras
            .get("diagram_blind")
            .or_else(|| person.extras.get("fight_blind"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || sit_raw.eq_ignore_ascii_case("blind")
    };
    let for_ranking = fp
        .and_then(|m| {
            m.get("for_ranking")
                .or_else(|| m.get("exclude_consumables"))
        })
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || person
            .extras
            .get("for_ranking")
            .or_else(|| person.extras.get("exclude_consumables"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let situation = if is_blind {
        "blind"
    } else if sit_raw.eq_ignore_ascii_case("ambush") {
        "ambush"
    } else {
        "foreseen"
    };
    (is_blind, for_ranking, situation)
}

/// Bundled read-only context for [`apply_track_c_pre_json`] (keeps arg count `<= 7`).
pub(super) struct TrackCPreCtx<'a> {
    pub person: &'a PersonRecord,
    pub gd: &'a GameData,
    pub eff_flags: EffectFlagState,
    pub situation: &'a str,
    pub carried_l4_override: Option<f64>,
    pub for_ranking: bool,
}

/// Applies Track C pre-JSON hooks (`carried_ground_share` into `life`/`layers[3]` and
/// `stored_jade_art` into `arts`).
pub(super) fn apply_track_c_pre_json(
    ctx: TrackCPreCtx<'_>,
    layers: &mut [f64],
    life: &mut Value,
    arts: &mut Vec<Value>,
) {
    let TrackCPreCtx {
        person,
        gd,
        eff_flags,
        situation,
        carried_l4_override,
        for_ranking,
    } = ctx;
    let fp = (!for_ranking).then(|| person.extras.get("fight_prep").and_then(Value::as_object)).flatten();
    let carried_l4 = carried_l4_override
        .or_else(|| {
            fp.and_then(|m| m.get("carried_l4_pts"))
                .and_then(Value::as_f64)
        })
        .or_else(|| person.extras.get("carried_l4_pts").and_then(Value::as_f64))
        .unwrap_or(0.0);
    if eff_flags.carried_ground || eff_flags.sky_array || carried_l4 > 0.0 {
        let sit_idx = match situation {
            "foreseen" => 0,
            "ambush" => 1,
            _ => 2,
        };
        let shares: Vec<f64> = gd
            .combat_engine
            .k
            .get("carried_ground_shares")
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
            .filter(|v: &Vec<f64>| !v.is_empty())
            .unwrap_or_else(|| vec![1.0, 0.7, 0.5]);
        let share = if eff_flags.sky_array {
            1.0
        } else {
            shares[sit_idx.min(shares.len().saturating_sub(1))]
        };
        if let Some(life_obj) = life.as_object_mut() {
            life_obj.insert("carried_ground_share".to_owned(), json!(share));
        }
        if carried_l4 > 0.0 && layers.len() >= 4 {
            layers[3] += carried_l4 * share;
        }
    }

    // Read per-fight `fight_prep.stored_jade_art` override BEFORE character preset (`RC14-5C-41`).
    if !for_ranking {
        let is_non_empty_jade = |v: &Value| {
            v.as_str().is_some_and(|s| !s.trim().is_empty())
                || v.as_object().is_some_and(|m| !m.is_empty())
        };
        let raw_override = fp
            .and_then(|m| m.get("stored_jade_art"))
            .filter(|v| is_non_empty_jade(v))
            .or_else(|| {
                person
                    .extras
                    .get("stored_jade_art")
                    .filter(|v| is_non_empty_jade(v))
            });
        let push_jade_str = |jid: &str, arts: &mut Vec<Value>| {
            if gd.combat_arts.get_by_key(jid).is_some() {
                arts.push(json!({
                    "lib": jid,
                    "id": format!("jade:{jid}"),
                    "is_talisman": true,
                    "talisman_stock": 1,
                    "talisman_free_slot": true,
                }));
            }
        };
        if let Some(raw_jade) = raw_override {
            if let Some(jid) = raw_jade.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                push_jade_str(jid, arts);
            } else if let Some(obj) = raw_jade.as_object().filter(|m| !m.is_empty()) {
                let mut jd = obj.clone();
                jd.insert("is_talisman".to_owned(), json!(true));
                jd.insert("talisman_stock".to_owned(), json!(1));
                jd.insert("talisman_free_slot".to_owned(), json!(true));
                arts.push(Value::Object(jd));
            }
        } else if let Some(jid) = person
            .stored_jade_art
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            push_jade_str(jid, arts);
        }
    }
    if for_ranking && let Some(m) = life.as_object_mut() { m.insert("_for_ranking".to_owned(), json!(true)); }
}

/// Applies Track C post-JSON fields (`diagram_always`, `prep_choices`, `alt_arts`,
/// `chosen_tag`, `plain_order`) onto the build JSON object.
pub(super) fn apply_track_c_post_json(
    person: &PersonRecord,
    gd: &GameData,
    situation: &str,
    diagram_always: bool,
    out: &mut Value,
) {
    if diagram_always {
        out["diagram_always"] = json!(true);
    }

    let for_ranking = out.get_mut("life").and_then(Value::as_object_mut)
        .and_then(|m| m.remove("_for_ranking")).and_then(|v| v.as_bool()).unwrap_or(false);
    let fp = (!for_ranking).then(|| person.extras.get("fight_prep").and_then(Value::as_object)).flatten();
    let suppress_dao_prep = fp
        .and_then(|m| m.get("exclude_dao_prep"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || person
            .extras
            .get("exclude_dao_prep")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    if !suppress_dao_prep {
        // Per-fight `fight_prep.prep_choices` override takes precedence over character presets (`RC14-5C-41`).
        let non_empty_obj = |v: &Value| v.as_object().is_some_and(|m| !m.is_empty());
        let raw_pc = fp
            .and_then(|m| m.get("prep_choices"))
            .filter(|v| non_empty_obj(v))
            .or_else(|| {
                person
                    .extras
                    .get("prep_choices")
                    .filter(|v| non_empty_obj(v))
            })
            .or_else(|| {
                person
                    .prep_choice_presets
                    .as_ref()
                    .filter(|v| non_empty_obj(v))
            })
            .or_else(|| {
                person
                    .extras
                    .get("prep_choice_presets")
                    .filter(|v| non_empty_obj(v))
            });
        if let Some(obj) = raw_pc.and_then(Value::as_object) {
            let mut pc_out = obj.clone();
            if !pc_out.contains_key("_situation") {
                pc_out.insert("_situation".to_owned(), json!(situation));
            }
            out["prep_choices"] = Value::Object(pc_out);
        }
    }

    let non_empty_arr = |v: &Value| v.as_array().is_some_and(|a| !a.is_empty());
    if let Some(arr) = fp
        .and_then(|m| m.get("second_arts").or_else(|| m.get("alt_arts")))
        .filter(|v| non_empty_arr(v))
        .or_else(|| {
            person
                .extras
                .get("second_arts")
                .or_else(|| person.extras.get("alt_arts"))
                .filter(|v| non_empty_arr(v))
        })
        .and_then(Value::as_array)
    {
        let mut alt_out = Vec::new();
        for entry in arr {
            if let Some(aid) = entry.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                if gd.combat_arts.get_by_key(aid).is_some() {
                    alt_out.push(json!({"lib": aid}));
                }
            } else if entry.is_object() {
                alt_out.push(entry.clone());
            }
        }
        if !alt_out.is_empty() {
            out["alt_arts"] = Value::Array(alt_out);
        }
    }

    // Per-fight `fight_prep.si_chosen_tag` override takes precedence over `person.si_chosen_tag` (`RC14-5C-41`).
    if let Some(tag) = fp
        .and_then(|m| m.get("si_chosen_tag"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .extras
                .get("si_chosen_tag")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .or_else(|| {
            person
                .si_chosen_tag
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
    {
        out["chosen_tag"] = json!(tag);
    }

    if let Some(arr) = person
        .extras
        .get("plain_art_order")
        .or_else(|| person.extras.get("plain_order"))
        .or_else(|| {
            person
                .interaction_flags
                .as_ref()
                .and_then(|f| f.get("plain_order"))
        })
        .and_then(Value::as_array)
    {
        let order: Vec<Value> = arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(|s| Value::String(s.to_owned()))
            .collect();
        if !order.is_empty() {
            out["plain_order"] = Value::Array(order);
        }
    }
}

/// Returns regular combat `(art_id, display_name)` pairs legitimately owned by `person`,
/// ordered by `plain_art_order` / `plain_order` (`IC-W16-M3-INT-05`, `IC-W16-M1-03`).
#[must_use]
pub(crate) fn regular_combat_art_ids_for_person(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Vec<(String, String)> {
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let sheet = build_full_sheet(person, db, gd, graphs);
    let eq_ids: Vec<String> = equipped_slot_map(person).values().cloned().collect();
    let used_ids: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or(eq_ids);
    let owned_wc = (graphs.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !gd.dao_ways.is_empty())
    .then(|| DaoWayCatalog::from_game_data_unchecked(gd));
    let wc_ref = graphs.way_catalog.or(owned_wc.as_ref());
    let way_state = way_state_from_person(person, db);
    let pool = collect_character_art_pool_ids(
        person,
        &owned_items,
        &used_ids,
        gd,
        wc_ref,
        Some(&way_state),
    );
    let mut ordered: Vec<String> = Vec::with_capacity(pool.len());
    if let Some(arr) = person
        .extras
        .get("plain_art_order")
        .or_else(|| person.extras.get("plain_order"))
        .or_else(|| {
            person
                .interaction_flags
                .as_ref()
                .and_then(|f| f.get("plain_order"))
        })
        .and_then(Value::as_array)
    {
        for raw in arr.iter().filter_map(Value::as_str).map(str::trim) {
            if pool.iter().any(|x| x == raw) && !ordered.iter().any(|x| x == raw) {
                ordered.push(raw.to_owned());
            }
        }
    }
    for aid in pool {
        if !ordered.iter().any(|x| x == &aid) {
            ordered.push(aid);
        }
    }
    ordered
        .into_iter()
        .filter_map(|aid| {
            let art = gd.combat_arts.get_by_key(&aid)?;
            let name = if art.name.trim().is_empty() || art.name == art.id {
                humanize_stat_or_art_label(&art.id)
            } else {
                art.name.clone()
            };
            Some((art.id.clone(), name))
        })
        .collect()
}

/// Prunes companion inline hooks belonging to beasts/swarms truncated by Cap #17 (`RC5C-P1-08`).
pub(super) fn prune_companion_hooks(comps: &[Value], comp_effects: &mut Vec<Value>) {
    let kept_ids: Vec<&str> = comps
        .iter()
        .filter_map(|c| c.get("comp_id").and_then(Value::as_str))
        .collect();
    comp_effects.retain(|ef| {
        let by_filter = ef
            .get("filter")
            .and_then(|f| f.get("tags"))
            .and_then(Value::as_array)
            .is_some_and(|tags| {
                tags.iter()
                    .filter_map(Value::as_str)
                    .any(|t| kept_ids.contains(&t))
            });
        let by_id = ef.get("id").and_then(Value::as_str).is_some_and(|id| {
            kept_ids
                .iter()
                .any(|cid| id.starts_with(cid) && id.as_bytes().get(cid.len()) == Some(&b':'))
        });
        by_filter || by_id
    });
}
