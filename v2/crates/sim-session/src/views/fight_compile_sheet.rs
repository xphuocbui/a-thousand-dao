//! Shared full 8-phase `StatSheet` builder and `COMBAT_ENV_CACHE` split from
//! `fight_compile.rs` (`<= 780` LOC, `RC505-P1-27`, `RC505-P2-13`, `RC505-P3-07`).
//!
//! `build_full_sheet` and `build_full_sheet_with_items` NEVER allocate or discard combat
//! build JSON; `person_to_sim_build_full` reuses the exact same `compute_full_sheet_bundle`.

use std::sync::{Arc, Mutex};

use serde_json::Value;
use sim_combat::compiler::{LibraryData, compile_library, constants_from_game_data};
use sim_combat::types::Constants;
use sim_core::{OrdMap, PlaceId, ProvinceId, SectId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::beasts::BeastRecordView;
use sim_rules::character::stat_sheet::{
    HallStatDef, ModKind, ModSource, SheetContext, StatSheet, build_with_context,
};
use sim_rules::character::traits::{TraitEffects, effects_from_game_data as trait_effects_from_gd};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::{
    DaoWayCatalog, WayCharState, add_mods as way_add_mods, held_effects as way_held_effects,
};
use sim_rules::items::EquipConfig;
use sim_state::{WorldDb, parse_prefixed_id};

use super::fight_companions::{
    build_side_tree_views, collect_tree_and_mastery_mods, merge_effects, parse_side_tree_ranks,
};
use super::fight_compile_loadout::combat_env_digest;
use crate::host_graph_cache::{BeastsByOwnerIndex, owned_living_beasts};
use crate::views::dao::way_state_from_person;
use crate::views::{beast_loyalty, equipped_slot_map, extract_open_tree_nodes, extract_root_state};

type CombatEnvCacheEntry = (u64, String, Arc<Constants>, Arc<LibraryData>);

static COMBAT_ENV_CACHE: Mutex<Option<CombatEnvCacheEntry>> = Mutex::new(None);

/// Optional pre-built Dao/Mastery/Way graphs and rule configs passed during fighter compilation
/// and sheet evaluation.
#[derive(Clone, Copy, Default)]
pub struct CompileGraphs<'a> {
    pub dao_graph: Option<&'a DaoDoGraph>,
    pub mastery_idx: Option<&'a MasteryIndex>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
    pub equip_config: Option<&'a EquipConfig>,
    pub cong_phap_config: Option<&'a CongPhapConfig>,
    pub trait_effects: Option<&'a TraitEffects>,
    pub hall_defs: Option<&'a OrdMap<String, HallStatDef>>,
    pub beasts_by_owner: Option<&'a BeastsByOwnerIndex>,
}

/// Intermediate state produced by [`compute_full_sheet_bundle`] and reused by
/// `fight_compile.rs` without re-evaluating the 8-phase `StatSheet`.
pub(super) struct SheetBundle {
    pub sheet: StatSheet,
    pub owned_items: Vec<ItemRecord>,
    pub equipped_ids: Vec<String>,
    pub used_ids: Vec<String>,
    pub held_effects: Vec<String>,
    pub way_held_effects: Vec<String>,
    pub way_state: WayCharState,
    pub owned_wc: Option<DaoWayCatalog>,
    pub cp_cfg_owned: Option<CongPhapConfig>,
}

/// Loads or reuses the shared `Arc`-wrapped `(Constants, LibraryData)` pair (zero deep clone).
pub fn get_or_compile_combat_env_arc(
    gd: &GameData,
) -> Result<(Arc<Constants>, Arc<LibraryData>), String> {
    let digest = combat_env_digest(gd);
    if let Ok(guard) = COMBAT_ENV_CACHE.lock()
        && let Some((cached_digest, cached_ver, k, lib)) = guard.as_ref()
        && *cached_digest == digest
        && *cached_ver == gd.version
    {
        return Ok((Arc::clone(k), Arc::clone(lib)));
    }
    let mut k = constants_from_game_data(gd)?;
    let lib = compile_library(&mut k, gd)?;
    let k_arc = Arc::new(k);
    let lib_arc = Arc::new(lib);
    if let Ok(mut guard) = COMBAT_ENV_CACHE.lock() {
        *guard = Some((
            digest,
            gd.version.clone(),
            Arc::clone(&k_arc),
            Arc::clone(&lib_arc),
        ));
    }
    Ok((k_arc, lib_arc))
}

/// Drops the static compiled `(Constants, LibraryData)` cache to reclaim ~60 MiB native RAM
/// after one-shot interactive practice fights.
pub fn clear_combat_env_cache() {
    if let Ok(mut guard) = COMBAT_ENV_CACHE.lock() {
        *guard = None;
    }
}

/// Loads or reuses the compiled `(Constants, LibraryData)` pair for `gd`.
/// Prefer [`get_or_compile_combat_env_arc`] to avoid deep-cloning `Constants` and `LibraryData`.
pub fn get_or_compile_combat_env(gd: &GameData) -> Result<(Constants, LibraryData), String> {
    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    Ok(((*k).clone(), (*lib).clone()))
}

/// Collects owned living Spirit Beasts, per-beast injury seasons, `at_home`, and `at_sect_seat`
/// preferring `person.beasts` with `db.living()` fallback on legacy fixtures
/// (`RC505-P1-27`, `RC505-P1-40`, `RC505-P2-13`, `RC505-P3-08`, `RC14-5C-39`, `RC14-5C-43`).
#[must_use]
pub(crate) fn collect_sheet_env_and_injuries(
    person: &PersonRecord,
    db: &WorldDb,
) -> (Vec<BeastRecordView>, OrdMap<String, i64>, bool, bool) {
    collect_sheet_env_and_injuries_indexed(person, db, None)
}

#[must_use]
pub(crate) fn collect_sheet_env_and_injuries_indexed(
    person: &PersonRecord,
    db: &WorldDb,
    beasts_by_owner: Option<&BeastsByOwnerIndex>,
) -> (Vec<BeastRecordView>, OrdMap<String, i64>, bool, bool) {
    let mut beasts = Vec::new();
    let mut injuries = OrdMap::new();
    for bid in owned_living_beasts(person, db, beasts_by_owner) {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || !b.alive || b.owner_id.as_deref() != Some(person.id.as_str()) {
            continue;
        }
        if let Some(n) = b.injured_seasons.filter(|&n| n > 0) {
            injuries.insert(b.id.clone(), n);
        }
        let tags: Vec<String> = b
            .tags
            .iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect();
        let family_id = b
            .family_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| b.extras.get("family_id").and_then(Value::as_str))
            .unwrap_or("")
            .to_owned();
        beasts.push(BeastRecordView {
            id: b.id.clone(),
            name: b.name.clone(),
            family_id,
            alive: b.alive,
            hatched: b.hatched.unwrap_or(true),
            active_in_combat: b.active_in_combat.unwrap_or(true),
            realm_index: b.realm_index,
            stage: b.stage,
            tu_vi: b.tu_vi,
            loyalty: beast_loyalty(b),
            tags,
            mount_bonus_pct: b.extras.get("mount_bonus_pct").and_then(Value::as_f64),
        });
    }
    let at_home = person
        .home_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .is_some_and(|hid| person.location_id.as_deref() == Some(hid));
    let at_sect_seat = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .and_then(|sect| sect.hq_place_id.as_deref())
        .filter(|s| !s.is_empty())
        .is_some_and(|hq| person.location_id.as_deref() == Some(hq));
    (beasts, injuries, at_home, at_sect_seat)
}

/// Builds Phase 6 [`HallStatDef`] table from `gd.province_buildings.kinds` (`RC505-P1-27`).
#[must_use]
pub(crate) fn build_hall_defs(gd: &GameData) -> OrdMap<String, HallStatDef> {
    let mut defs = OrdMap::new();
    for (kind, dv) in gd.province_buildings.kinds.iter() {
        let mut member_stats = OrdMap::new();
        if let Some(ms) = dv.get("member_stats").and_then(DataVal::as_map) {
            for (sk, sv) in ms.iter() {
                if let Some(v) = sv.as_f64() {
                    member_stats.insert(sk.clone(), v);
                }
            }
        }
        let mut seat_stats = OrdMap::new();
        if let Some(ss) = dv.get("seat_stats").and_then(DataVal::as_map) {
            for (sk, sv) in ss.iter() {
                if let Some(v) = sv.as_f64() {
                    seat_stats.insert(sk.clone(), v);
                }
            }
        }
        if member_stats.is_empty() && seat_stats.is_empty() {
            continue;
        }
        let name = dv
            .get("name")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(kind.as_str())
            .to_owned();
        defs.insert(
            kind.clone(),
            HallStatDef {
                name,
                member_stats,
                seat_stats,
            },
        );
    }
    defs
}

/// Collects active (non-ruined, paid) sect hall levels at `person`'s sect seat province (`RC505-P1-27`).
#[must_use]
pub(crate) fn collect_sect_halls(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    hall_defs: &OrdMap<String, HallStatDef>,
) -> OrdMap<String, f64> {
    let mut levels = OrdMap::new();
    if hall_defs.is_empty() {
        return levels;
    }
    let Some(sid) = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<SectId>().ok())
    else {
        return levels;
    };
    let Some(sect) = db.sects.get(sid) else {
        return levels;
    };
    let Some(hq_pid) = sect
        .hq_place_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
    else {
        return levels;
    };
    let Some(hq_place) = db.places.get(hq_pid) else {
        return levels;
    };
    let Some(prov_id) = hq_place
        .province_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s))
    else {
        return levels;
    };
    let Some(prov) = db.provinces.get(prov_id) else {
        return levels;
    };
    let mut absorb_building = |fallback_key: Option<&str>, entry: &Value| {
        let raw_kind = entry
            .get("kind")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or(fallback_key)
            .unwrap_or("");
        let kind = raw_kind.split('#').next().unwrap_or(raw_kind);
        if kind.is_empty() || !hall_defs.contains_key(kind) {
            return;
        }
        let state = entry.get("state").and_then(Value::as_str);
        let ruined = entry
            .get("ruined")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || matches!(state, Some("ruined" | "cancelled"));
        if ruined {
            return;
        }
        let is_upkept = gd
            .province_buildings
            .kinds
            .get(kind)
            .is_some_and(|dv| dv.get("kind").and_then(DataVal::as_str) == Some("upkept"));
        let unpaid = entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
        if is_upkept && (unpaid > 0 || state == Some("unpaid")) {
            return;
        }
        let lv = entry
            .as_f64()
            .or_else(|| entry.get("level").and_then(Value::as_f64))
            .unwrap_or(0.0);
        if lv > 0.0 {
            let prev = levels.get(kind).copied().unwrap_or(0.0);
            levels.insert(kind.to_owned(), prev + lv);
        }
    };
    match prov.buildings.as_ref() {
        Some(Value::Object(b_obj)) => {
            for (bkind, entry) in b_obj {
                absorb_building(Some(bkind.as_str()), entry);
            }
        }
        Some(Value::Array(b_arr)) => {
            for entry in b_arr {
                absorb_building(None, entry);
            }
        }
        _ => {}
    }
    levels
}

/// Shared full [`StatSheet`] builder used by combat compile, views, seasonal cultivation,
/// lifespan checks, and breakthrough resolution. NEVER builds combat JSON (`RC505-P2-13`).
#[must_use]
pub fn build_full_sheet(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> StatSheet {
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    build_full_sheet_with_items(person, db, gd, &owned_items, graphs)
}

/// Builds the full 8-phase [`StatSheet`] reusing caller-collected `owned_items` and cached graphs.
#[must_use]
pub fn build_full_sheet_with_items(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    owned_items: &[ItemRecord],
    graphs: CompileGraphs<'_>,
) -> StatSheet {
    compute_full_sheet_bundle(person, db, gd, owned_items.to_vec(), graphs).sheet
}

/// Executes the unified 8-phase [`StatSheet`] pipeline for a combat compile context, honoring
/// foreseen `no_extra_artifacts` vow truncation before Phase 7 (`RC-W6AR1-04`).
pub(super) fn compute_full_sheet_bundle_for_fight(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    owned_items: Vec<ItemRecord>,
    graphs: CompileGraphs<'_>,
    compile_ctx: &super::FightCompileContext<'_>,
) -> SheetBundle {
    let (_is_blind, extra_ranking, situation) =
        super::fight_compile_slots::resolve_fight_mode(person, compile_ctx.situation);
    let cap_one = crate::actions::dao::person_has_active_thien_vow(
        person,
        situation,
        compile_ctx.for_ranking || extra_ranking,
        compile_ctx.pure_arena,
        "no_extra_artifacts",
    );
    compute_full_sheet_bundle_inner(person, db, gd, owned_items, graphs, cap_one)
}

/// Executes the unified 8-phase [`StatSheet`] pipeline once, returning the sheet plus
/// resolved Dao/Way/item context for `fight_compile.rs`.
pub(super) fn compute_full_sheet_bundle(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    owned_items: Vec<ItemRecord>,
    graphs: CompileGraphs<'_>,
) -> SheetBundle {
    compute_full_sheet_bundle_inner(person, db, gd, owned_items, graphs, false)
}

fn compute_full_sheet_bundle_inner(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    owned_items: Vec<ItemRecord>,
    graphs: CompileGraphs<'_>,
    cap_one_artifact: bool,
) -> SheetBundle {
    let eq_map = equipped_slot_map(person);
    let mut equipped_ids: Vec<String> = eq_map.values().cloned().collect();
    if cap_one_artifact && equipped_ids.len() > 1 {
        equipped_ids.truncate(1);
    }
    let root = extract_root_state(person);
    let open_nodes = extract_open_tree_nodes(person);

    let owned_graph = if graphs.dao_graph.is_none()
        && (!open_nodes.is_empty() || person.dao_do_masteries.is_some())
        && !gd.dao_do_map.nodes.is_empty()
    {
        DaoDoGraph::from_map(&gd.dao_do_map).ok()
    } else {
        None
    };
    let graph_ref = graphs.dao_graph.or(owned_graph.as_ref());
    let owned_mi = if graphs.mastery_idx.is_none() && person.dao_do_masteries.is_some() {
        graph_ref.map(|g| MasteryIndex::build(g, &gd.dao_do_masteries))
    } else {
        None
    };
    let mi_ref = graphs.mastery_idx.or(owned_mi.as_ref());
    let owned_wc = if graphs.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !gd.dao_ways.is_empty()
    {
        Some(DaoWayCatalog::from_game_data_unchecked(gd))
    } else {
        None
    };
    let wc_ref = graphs.way_catalog.or(owned_wc.as_ref());

    let mut held_effects: Vec<String> = Vec::new();
    let (dao_do_mods, mastery_mods) = collect_tree_and_mastery_mods(
        person,
        gd,
        &root,
        &open_nodes,
        graph_ref,
        mi_ref,
        &mut held_effects,
    );
    let way_state = way_state_from_person(person, db);
    let mut way_held_list: Vec<String> = Vec::new();
    let way_mods: Vec<ModSource> = wc_ref
        .map(|wc| {
            // Keep Way-held effects separate from Dao Do `held_effects` (`ModKind::Way`)
            // and deduplicate by base name so Nirvana/shared effects never double-apply (`RC505-P1-27`).
            let raw_way_effs = way_held_effects(wc, &way_state);
            let mut filtered = Vec::with_capacity(raw_way_effs.len());
            for raw in raw_way_effs {
                let base = sim_rules::dao::base_effect_name(&raw);
                if !base.is_empty()
                    && !held_effects
                        .iter()
                        .any(|x| sim_rules::dao::base_effect_name(x) == base)
                {
                    filtered.push(raw);
                }
            }
            merge_effects(&mut way_held_list, &filtered);
            way_add_mods(wc, &way_state)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Way, m.scope))
                .collect()
        })
        .unwrap_or_default();

    let owned_eq_cfg;
    let eq_cfg = match graphs.equip_config {
        Some(cfg) => cfg,
        None => {
            owned_eq_cfg = EquipConfig::from_game_data(gd);
            &owned_eq_cfg
        }
    };
    let mut cp_cfg_owned: Option<CongPhapConfig> = None;
    let cp_cfg: &CongPhapConfig = match graphs.cong_phap_config {
        Some(cfg) => cfg,
        None => cp_cfg_owned.insert(CongPhapConfig::from_game_data(gd)),
    };
    let owned_trait_fx;
    let trait_fx = match graphs.trait_effects {
        Some(fx) => Some(fx),
        None if !gd.traits.is_empty() => {
            owned_trait_fx = trait_effects_from_gd(gd);
            Some(&owned_trait_fx)
        }
        None => None,
    };

    let (beasts_view, beast_injuries, at_home, at_sect_seat) =
        collect_sheet_env_and_injuries_indexed(person, db, graphs.beasts_by_owner);
    let dormant_formations = collect_dormant_formations(person, db);
    let owned_hall_defs;
    let hall_defs = match graphs.hall_defs {
        Some(defs) => defs,
        None => {
            owned_hall_defs = build_hall_defs(gd);
            &owned_hall_defs
        }
    };
    let sect_halls = collect_sect_halls(person, db, gd, hall_defs);

    // Phase 1 technique side-tree mods do not depend on equipped items; evaluate them BEFORE
    // `pre_sheet` so Phase 7 `controlled_linear` sees the exact same non-item `than_thuc_pct`,
    // `artifact_slots`, and `single_artifact` as `stat_sheet_phases.rs:437-462` (`RC505-P1-27`).
    let side_tech_mods = collect_side_tree_tech_mods(person, gd, &owned_items);
    let item_ranks = parse_item_side_tree_ranks(person);
    let side_item_mods = if item_ranks.is_empty() {
        Vec::new()
    } else {
        let pre_ctx = SheetContext {
            beasts: &beasts_view,
            beast_injured_seasons: Some(&beast_injuries),
            sect_halls: (!sect_halls.is_empty()).then_some(&sect_halls),
            hall_defs: (!hall_defs.is_empty()).then_some(hall_defs),
            at_sect_seat,
            at_home,
            dao_do_mods: &dao_do_mods,
            side_tree_tech_mods: &side_tech_mods,
            mastery_mods: &mastery_mods,
            way_mods: &way_mods,
            held_effects: &held_effects,
            way_held_effects: &way_held_list,
            dormant_formations: &dormant_formations,
            trait_effects: trait_fx,
            equip_config: Some(eq_cfg),
            cong_phap_config: Some(cp_cfg),
            ..SheetContext::default()
        };
        let pre_sheet = build_with_context(gd, person, &pre_ctx, &[]);
        collect_side_tree_item_mods_with_ranks(
            person,
            gd,
            &owned_items,
            &equipped_ids,
            eq_cfg,
            &pre_sheet,
            &item_ranks,
        )
    };

    let sheet_ctx = SheetContext {
        items: &owned_items,
        equipped_ids: &equipped_ids,
        beasts: &beasts_view,
        beast_injured_seasons: Some(&beast_injuries),
        sect_halls: (!sect_halls.is_empty()).then_some(&sect_halls),
        hall_defs: (!hall_defs.is_empty()).then_some(hall_defs),
        at_sect_seat,
        at_home,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        side_tree_item_mods: &side_item_mods,
        held_effects: &held_effects,
        way_held_effects: &way_held_list,
        dormant_formations: &dormant_formations,
        trait_effects: trait_fx,
        equip_config: Some(eq_cfg),
        cong_phap_config: Some(cp_cfg),
        ..SheetContext::default()
    };
    let sheet = build_with_context(gd, person, &sheet_ctx, &[]);
    let used_ids: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or_else(|| equipped_ids.clone());

    SheetBundle {
        sheet,
        owned_items,
        equipped_ids,
        used_ids,
        held_effects,
        way_held_effects: way_held_list,
        way_state,
        owned_wc,
        cp_cfg_owned,
    }
}

/// Collects dormant cave-abode formations from home `place.qi["abode"]["dormant"]` and
/// legacy `person.extras["dormant_formations"]` (`RC5C-P1-14`).
fn collect_dormant_formations(person: &PersonRecord, db: &WorldDb) -> Vec<String> {
    let mut out = Vec::new();
    let mut push_unique = |raw: &str| {
        let s = raw.trim();
        if !s.is_empty() && !out.iter().any(|x: &String| x == s) {
            out.push(s.to_owned());
        }
    };
    if let Some(home_id) = person
        .home_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        && let Some(place) = db.places.get(home_id)
        && let Some(abode) = place
            .qi
            .as_ref()
            .and_then(|q| q.get("abode"))
            .and_then(Value::as_object)
    {
        let owner_ok = abode
            .get("owner")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .is_none_or(|ow| ow == person.id);
        if owner_ok && let Some(arr) = abode.get("dormant").and_then(Value::as_array) {
            for v in arr {
                if let Some(s) = v.as_str() {
                    push_unique(s);
                }
            }
        }
    }
    if let Some(arr) = person
        .extras
        .get("dormant_formations")
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(s) = v.as_str() {
                push_unique(s);
            }
        }
    }
    out
}

/// Phase 1 technique side-tree modifiers (independent of controlled worn items; evaluated
/// BEFORE `pre_sheet` so Phase 7 `controlled_linear` matches `stat_sheet_phases.rs`, `RC505-P1-27`).
pub(crate) fn collect_side_tree_tech_mods(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[ItemRecord],
) -> Vec<ModSource> {
    use sim_rules::dao::side_tree::{LoadoutView, collect_mods as side_tree_collect_mods};
    let side_ranks = parse_side_tree_ranks(person);
    let mut tech_ranks = OrdMap::new();
    for (k, v) in side_ranks.iter() {
        if !k.starts_with("item:") {
            tech_ranks.insert(k.clone(), v.clone());
        }
    }
    if tech_ranks.is_empty() {
        return Vec::new();
    }
    let (tech_views, item_views, slotted_cp) = build_side_tree_views(person, gd, owned_items);
    let lv = LoadoutView {
        owner_id: &person.id,
        techs: &tech_views,
        items: &item_views,
        slotted_cong_phap: &slotted_cp,
        equipped_ids: &[],
        controlled_items: &[],
        all_ranks: &tech_ranks,
    };
    side_tree_collect_mods(gd, &lv)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
        .collect()
}

fn parse_item_side_tree_ranks(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
    let side_ranks = parse_side_tree_ranks(person);
    let mut item_ranks = OrdMap::new();
    for (k, v) in side_ranks.iter() {
        if k.starts_with("item:") {
            item_ranks.insert(k.clone(), v.clone());
        }
    }
    item_ranks
}

/// Phase 7 item side-tree modifiers evaluated via `controlled_linear` matching
/// `sim_rules::character::stat_sheet_phases::apply_phase7_items` (`RC505-P1-27`).
fn collect_side_tree_item_mods_with_ranks(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[ItemRecord],
    equipped_ids: &[String],
    eq_cfg: &EquipConfig,
    pre_sheet: &StatSheet,
    item_ranks: &OrdMap<String, OrdMap<String, u32>>,
) -> Vec<ModSource> {
    use sim_rules::dao::side_tree::{LoadoutView, collect_mods as side_tree_collect_mods};
    use sim_rules::items::{LinearControlOptions, slots::controlled_linear_with_burden};
    let (tech_views, item_views, slotted_cp) = build_side_tree_views(person, gd, owned_items);
    let raw_tt = sim_rules::character::rules::than_thuc_unscaled(person, gd, pre_sheet);
    let non_item_tt_pct = pre_sheet.total_except_kind("than_thuc_pct", ModKind::Item);
    let burden_pct =
        sim_rules::dao::way_closes::collect_way_close_restrictions(gd, pre_sheet.held_effects())
            .artifact_burden_pct;
    let pre_ctrl = controlled_linear_with_burden(
        person,
        gd,
        owned_items,
        equipped_ids,
        &LinearControlOptions {
            raw_than_thuc: raw_tt,
            non_item_than_thuc_pct: non_item_tt_pct,
            extra_artifact_slots: sim_core::gmath::floori(pre_sheet.total("artifact_slots")),
            single_artifact: pre_sheet.has_flag("single_artifact"),
            cfg: eq_cfg,
        },
        burden_pct,
    );
    let lv = LoadoutView {
        owner_id: &person.id,
        techs: &tech_views,
        items: &item_views,
        slotted_cong_phap: &slotted_cp,
        equipped_ids,
        controlled_items: &pre_ctrl.used,
        all_ranks: item_ranks,
    };
    side_tree_collect_mods(gd, &lv)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::ItemSideTree, m.scope))
        .collect()
}
