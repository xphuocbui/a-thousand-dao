//! Live `FormationBoard` (50 diagrams) and deterministic `sim-combat` `FightPlayback` builders.

#[path = "fight_compile.rs"]
pub mod fight_compile;
#[path = "fight_look.rs"]
mod fight_look;
#[path = "fight_prep_view.rs"]
mod fight_prep_view;

pub(crate) use fight_look::{build_fighter_look_with_context, build_fighter_look_with_profile};

pub use fight_compile::{
    CompileGraphs, FightCompileContext, build_full_sheet, clear_combat_env_cache,
    compile_person_profile, compile_person_profile_with_ctx, compile_person_profile_with_env,
    get_or_compile_combat_env, get_or_compile_combat_env_arc, person_to_sim_build_full,
    person_to_sim_build_full_for_ranking, person_to_sim_build_full_with_ctx,
};

use sim_api::{
    DiagramArtPoolDto, DiagramSlotDto, DiagramSummaryDto, FightPlaybackView, FormationBoardView,
    LogRowDto, MissedCastDto, U64Str,
};
use sim_combat::engine::run_fight;
use sim_combat::types::{FightOptions, LogKind, Setup, SideEnd};
use sim_core::{Breakdown, IdKey, OrdMap, PersonId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::{SessionState, WorldDb};

use self::fight_compile::fight_compile_extra::{
    collect_character_art_pool_ids, diagram_entry_open, diagram_fuel_cost, diagram_level_eff,
    diagram_node_list, diagram_open_node_count, diagram_reserve_share, diagram_slot_count_u32,
    parse_known_diagrams, resolve_diagram_id, starter_diagram_id,
};
use super::dao::way_state_from_person;
use super::{equipped_slot_map, humanize_stat_or_art_label, len_u32, resolve_person_id};

/// Builds a live [`FormationBoardView`] exposing all 50 diagrams and live preset slots.
#[must_use]
pub fn build_formation_board(
    requested_person_id: Option<&str>,
    preset_slot: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<FormationBoardView> {
    build_formation_board_with_graphs(
        requested_person_id,
        preset_slot,
        session,
        db,
        gd,
        CompileGraphs::default(),
    )
}

/// Builds a live [`FormationBoardView`] reusing caller-provided cached Dao/Mastery/Way graphs.
#[must_use]
pub fn build_formation_board_with_graphs(
    requested_person_id: Option<&str>,
    preset_slot: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Option<FormationBoardView> {
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    let slot_key = if preset_slot.trim().is_empty() {
        "default"
    } else {
        preset_slot.trim()
    };

    let preset_val = match slot_key {
        "foreseen" => person
            .diagram_preset_foreseen
            .as_ref()
            .or(person.diagram.as_ref()),
        "ambush" => person
            .diagram_preset_ambush
            .as_ref()
            .or(person.diagram.as_ref()),
        _ => person.diagram.as_ref(),
    };
    let active_diagram_id = preset_val.and_then(|d| resolve_diagram_id(d).map(str::to_owned));
    let lay_mode = preset_val
        .and_then(|d| d.lay_mode.clone())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "auto".to_owned());

    let known = parse_known_diagrams(person);
    let starter = gd.map_or("truong_xa", starter_diagram_id);

    let mut diagrams = Vec::new();
    if let Some(data) = gd {
        for (_, did, def) in data.crafting_diagrams.diagrams.iter() {
            let slot_count = diagram_slot_count_u32(def);
            diagrams.push(DiagramSummaryDto {
                id: def.id.clone(),
                name: def.name.clone(),
                grade: def.grade,
                realm_min: def.realm_min,
                skill_min: def.skill_min,
                unlocked: known.contains_key(did) || did == starter,
                slot_count,
            });
        }
    }
    let is_plain_row = active_diagram_id.is_none()
        || active_diagram_id.as_deref() == Some("plain")
        || lay_mode == "plain"
        || lay_mode == "off";
    let resolved_diag_id = active_diagram_id.or_else(|| {
        diagrams
            .iter()
            .find(|d| d.unlocked)
            .or_else(|| diagrams.first())
            .map(|d| d.id.clone())
    });

    let diag_def = resolved_diag_id
        .as_deref()
        .and_then(|id| gd.and_then(|d| d.crafting_diagrams.diagrams.get_by_key(id)));
    let raw_lv = preset_val
        .map(|d| d.level.max(1))
        .or_else(|| {
            resolved_diag_id
                .as_deref()
                .and_then(|id| known.get(id).copied())
        })
        .unwrap_or(1);
    let effective_lv = match (gd, diag_def) {
        (Some(data), Some(def)) => diagram_level_eff(data, person, raw_lv, def),
        _ => raw_lv,
    };

    let slots = build_diagram_slots(preset_val, resolved_diag_id.as_deref(), effective_lv, gd);
    let art_pool = build_art_pool(person, db, gd, graphs);

    let (stone_fuel_cost, qi_reserve_share, formation_power_pct) = match (gd, diag_def) {
        (Some(data), Some(def)) => {
            let open_n = diagram_open_node_count(def, effective_lv);
            let sheet = build_full_sheet(person, db, data, graphs);
            let reserve_eff = sheet.total("reserve_eff_pct");
            let form_pwr = sheet.total("formation_power_pct");
            (
                diagram_fuel_cost(data, open_n, def.grade, effective_lv, person.realm_index),
                diagram_reserve_share(def, reserve_eff),
                form_pwr,
            )
        }
        _ => (0.0, 0.0, 0.0),
    };
    let node_warnings = compute_formation_node_warnings(
        &slots,
        qi_reserve_share,
        stone_fuel_cost,
        db.ledger.person_balance(pid),
    );

    let legacy_prep = |key: &str| -> Option<String> {
        person
            .extras
            .get(key)
            .or_else(|| person.extras.get("fight_prep").and_then(|fp| fp.get(key)))
            .and_then(|v| {
                v.as_str().or_else(|| {
                    v.as_object().and_then(|m| {
                        m.get("item_id")
                            .or_else(|| m.get("template_id"))
                            .or_else(|| m.get("template"))
                            .and_then(serde_json::Value::as_str)
                    })
                })
            })
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let offense_talisman = preset_val
        .and_then(|d| d.offense_talisman.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| legacy_prep("offense_prep"));
    let defense_talisman = preset_val
        .and_then(|d| d.defense_talisman.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| legacy_prep("defense_prep"));

    let armed_belt_pills = fight_prep_view::collect_armed_belt_pills(person);
    let si_chosen_tag = person
        .si_chosen_tag
        .as_deref()
        .or_else(|| {
            person
                .extras
                .get("si_chosen_tag")
                .and_then(serde_json::Value::as_str)
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let (si_available_tags, prep_choices) = fight_prep_view::build_si_and_prep_choices(
        person,
        db,
        gd,
        graphs,
        &art_pool,
        si_chosen_tag.as_deref(),
    );

    Some(FormationBoardView {
        person_id: person.id.clone(),
        preset_slot: slot_key.to_owned(),
        active_diagram_id: resolved_diag_id,
        lay_mode,
        stone_fuel_cost,
        qi_reserve_share,
        diagrams,
        slots,
        art_pool,
        offense_talisman,
        defense_talisman,
        armed_belt_pills,
        si_chosen_tag,
        si_available_tags,
        prep_choices,
        formation_power_pct: Some(formation_power_pct),
        is_plain_row: Some(is_plain_row),
        node_warnings: (!node_warnings.is_empty()).then_some(node_warnings),
        active_diagram_level: diag_def.and_then(|_| u32::try_from(effective_lv.max(1)).ok()),
    })
}

/// Executes a real deterministic `sim-combat` practice duel between two `WorldDb` fighters.
pub fn run_live_practice_fight(
    fight_id: String,
    opponent_id: Option<&str>,
    seed: u64,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
) -> Result<FightPlaybackView, String> {
    run_live_practice_fight_with_graphs(
        fight_id,
        opponent_id,
        seed,
        session,
        db,
        gd,
        CompileGraphs::default(),
    )
}

/// Executes a deterministic practice duel reusing caller-provided cached Dao/Mastery/Way graphs
/// while keeping `COMBAT_ENV_CACHE` warm across successive duels.
pub fn run_live_practice_fight_with_graphs(
    fight_id: String,
    opponent_id: Option<&str>,
    seed: u64,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Result<FightPlaybackView, String> {
    let a_id = resolve_person_id(None, session, db)
        .or_else(|| db.living().first().copied())
        .ok_or("no active fighter A in WorldDb")?;
    let a_rec = db.people.get(a_id).ok_or("fighter A missing")?;
    let b_id = resolve_opponent(opponent_id, a_id, db).ok_or("no living opponent in WorldDb")?;
    let b_rec = db.people.get(b_id).ok_or("fighter B missing")?;

    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    let pa = compile_person_profile_with_env(a_rec, db, gd, &k, &lib, graphs)?;
    let pb = compile_person_profile_with_env(b_rec, db, gd, &k, &lib, graphs)?;
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: true,
        setup: Setup::default(),
    };
    let res = run_fight(&pa, &pb, &k, seed, &opt);

    let mut vfx_set: OrdMap<String, ()> = OrdMap::new();
    let mut sfx_set: OrdMap<String, ()> = OrdMap::new();
    let log_rows: Vec<LogRowDto> = res
        .log
        .iter()
        .enumerate()
        .map(|(idx, row)| {
            let kind = log_kind_str(row.kind);
            let vfx_recipe_key =
                if !row.name.is_empty() && gd.vfx_recipes.get_by_key(&row.name).is_some() {
                    vfx_set.insert(row.name.clone(), ());
                    Some(row.name.clone())
                } else {
                    None
                };
            let sfx_cue_key = sfx_for_kind(row.kind).map(|s| {
                sfx_set.insert(s.to_owned(), ());
                s.to_owned()
            });
            LogRowDto {
                index: len_u32(idx),
                t_ms: row.t as i32,
                kind: kind.to_owned(),
                side: row.side.to_string(),
                other: row.other.map(|c| c.to_string()),
                hit_kind: row.hit_kind.clone(),
                name: row.name.clone(),
                values: row.v[..row.nv].to_vec(),
                vfx_recipe_key,
                sfx_cue_key,
            }
        })
        .collect();

    let missed_casts = collect_missed_casts("A", &res.a_end)
        .into_iter()
        .chain(collect_missed_casts("B", &res.b_end))
        .collect();

    // RC17-5C-05 (`IC-W17-M3-04`): keep `autopsy.len() == 2` containing strictly `dealt`
    // (`side_a`/`side_b` `FighterLookDto` already carry `ward_paid` and `healed`).
    let mut bd_a = Breakdown::new("fight.side_a.dealt");
    bd_a.base("dealt", res.a_end.dealt);
    let mut bd_b = Breakdown::new("fight.side_b.dealt");
    bd_b.base("dealt", res.b_end.dealt);

    Ok(FightPlaybackView {
        fight_id,
        seed: U64Str::from_u64(seed),
        win_code: res.win_code().to_owned(),
        ending: res.ending,
        duration_ms: res.t_ms as i32,
        side_a: Box::new(build_fighter_look_with_profile(
            "A",
            a_rec,
            &res.a_end,
            db,
            Some(gd),
            None,
            Some((&pa, &k)),
        )),
        side_b: Box::new(build_fighter_look_with_profile(
            "B",
            b_rec,
            &res.b_end,
            db,
            Some(gd),
            None,
            Some((&pb, &k)),
        )),
        log_rows,
        autopsy: vec![bd_a, bd_b],
        missed_casts,
        vfx_recipe_keys: vfx_set.keys().cloned().collect(),
        sfx_cue_keys: sfx_set.keys().cloned().collect(),
    })
}

fn resolve_opponent(requested: Option<&str>, a_id: PersonId, db: &WorldDb) -> Option<PersonId> {
    if let Some(raw) = requested.map(str::trim).filter(|s| !s.is_empty())
        && let Ok(pid) = raw.parse::<PersonId>()
        && db.people.get(pid).is_some_and(|p| p.alive)
    {
        return Some(pid);
    }
    // RC18-5C-06: prefer a colocated same-realm non-beast peer over arbitrary `living()[0]`.
    if let Some(a_rec) = db.people.get(a_id) {
        let a_loc = a_rec
            .location_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let best = db
            .living()
            .iter()
            .copied()
            .filter(|&id| id != a_id)
            .filter_map(|id| {
                let p = db.people.get(id)?;
                if p.is_beast {
                    return None;
                }
                let same_loc = a_loc.is_some()
                    && p.location_id
                        .as_deref()
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        == a_loc;
                let same_realm = p.realm_index == a_rec.realm_index;
                let rank = if same_loc && same_realm {
                    0_u8
                } else if same_realm {
                    1_u8
                } else {
                    2_u8
                };
                let realm_gap = (p.realm_index - a_rec.realm_index).unsigned_abs();
                let level_gap = (p.level - a_rec.level).unsigned_abs();
                Some(((rank, realm_gap, level_gap, id.get()), id))
            })
            .min_by_key(|(k, _)| *k)
            .map(|(_, id)| id);
        if best.is_some() {
            return best;
        }
    }
    db.living().iter().copied().find(|&id| id != a_id)
}

fn collect_missed_casts(side: &str, end: &SideEnd) -> Vec<MissedCastDto> {
    end.art_misses
        .iter()
        .map(|(_, entry)| {
            let by_reason: std::collections::BTreeMap<String, u32> = entry
                .by_reason
                .iter()
                .filter(|(_, v)| **v > 0)
                .map(|(k, v)| (k.clone(), *v as u32))
                .collect();
            MissedCastDto {
                side: side.to_owned(),
                art_id: entry.art_id.clone(),
                first_reason: entry.first_reason.clone(),
                first_t_ms: entry.first_t_ms as i32,
                count: entry.by_reason.values().copied().sum::<i32>().max(0) as u32,
                by_reason: (!by_reason.is_empty()).then_some(by_reason),
            }
        })
        .collect()
}

fn compute_formation_node_warnings(
    slots: &[DiagramSlotDto],
    qi_reserve_share: f64,
    stone_fuel_cost: f64,
    balance_lt: f64,
) -> Vec<String> {
    let mut warnings = Vec::new();
    let mut seen_arts: std::collections::BTreeSet<&str> = std::collections::BTreeSet::new();
    for s in slots {
        let is_open = s.open.unwrap_or(true);
        if is_open && s.art_id.is_none() {
            warnings.push(format!("empty_open_slot:{}", s.slot_index));
        } else if !is_open && s.art_id.is_some() {
            warnings.push(format!("closed_slot_assigned:{}", s.slot_index));
        }
        if let Some(aid) = s.art_id.as_deref()
            && !seen_arts.insert(aid)
        {
            warnings.push(format!("duplicate_art:{aid}"));
        }
    }
    if qi_reserve_share > 0.50 {
        warnings.push("reserve_high".to_owned());
    }
    if stone_fuel_cost > 0.0 && stone_fuel_cost > balance_lt {
        warnings.push("fuel_short".to_owned());
    }
    warnings
}

fn dataval_field<'a>(val: &'a sim_data::DataVal, key: &str) -> Option<&'a sim_data::DataVal> {
    val.as_map()?.get(key)
}

fn dataval_index_1based(val: Option<&sim_data::DataVal>) -> Option<usize> {
    let raw = val
        .and_then(sim_data::DataVal::as_i64)
        .or_else(|| val.and_then(sim_data::DataVal::as_f64).map(|f| f as i64))?;
    (raw >= 1).then_some((raw - 1) as usize)
}

fn build_diagram_slots(
    preset_val: Option<&sim_data::records_entities::PersonDiagramRecord>,
    diag_id: Option<&str>,
    effective_lv: i64,
    gd: Option<&GameData>,
) -> Vec<DiagramSlotDto> {
    let saved_slots = preset_val.map(|d| d.slots.as_slice());
    let saved_placement = preset_val.map(|d| d.placement.as_slice()).unwrap_or(&[]);
    let diag_def =
        diag_id.and_then(|id| gd.and_then(|d| d.crafting_diagrams.diagrams.get_by_key(id)));
    let nodes = diag_def.and_then(diagram_node_list);
    let slot_count = nodes
        .map(|l| l.len())
        .unwrap_or_else(|| {
            saved_slots
                .map_or(0, <[sim_data::records_entities::DiagramSlotRecord]>::len)
                .max(saved_placement.len())
        })
        .max(1);

    let mut feeds: Vec<Vec<u32>> = vec![Vec::new(); slot_count];
    if let Some(links) = diag_def
        .and_then(|d| d.fields.get("links"))
        .and_then(sim_data::DataVal::as_list)
    {
        for link in links {
            if !diagram_entry_open(link, effective_lv) {
                continue;
            }
            let kind = dataval_field(link, "kind").and_then(sim_data::DataVal::as_str);
            // Strictly emit directional `kind == "feed"` links into `feeds_to`; never conflate `adj`.
            if kind == Some("feed")
                && let (Some(from_i), Some(to_i)) = (
                    dataval_index_1based(dataval_field(link, "from")),
                    dataval_index_1based(dataval_field(link, "to")),
                )
                && from_i < slot_count
                && to_i < slot_count
            {
                let to_u = len_u32(to_i);
                if !feeds[from_i].contains(&to_u) {
                    feeds[from_i].push(to_u);
                }
            }
        }
    }

    let has_saved_slots = saved_slots.is_some_and(|arr| !arr.is_empty());
    (0..slot_count)
        .map(|idx| {
            let entry = saved_slots.and_then(|arr| arr.get(idx));
            // When `!diag.slots.is_empty()`, treat `diag.slots` as authoritative (`RC14-5C-30`).
            let art_id = if has_saved_slots {
                entry
                    .and_then(|e| e.art_id.clone())
                    .filter(|s| !s.is_empty())
            } else {
                saved_placement.get(idx).filter(|s| !s.is_empty()).cloned()
            };
            let art_name = art_id
                .as_deref()
                .and_then(|aid| gd.and_then(|d| d.combat_arts.get_by_key(aid)))
                .map(|a| a.name.clone());
            let node_val = nodes.and_then(|ns| ns.get(idx));
            let unlock_level = node_val
                .and_then(|n| dataval_field(n, "unlock"))
                .and_then(sim_data::DataVal::as_i64)
                .unwrap_or(1)
                .max(1) as u32;
            let open = node_val.is_none_or(|n| diagram_entry_open(n, effective_lv));
            let polarity = match node_val
                .and_then(|n| dataval_field(n, "polarity"))
                .and_then(sim_data::DataVal::as_str)
            {
                Some("+") => "plus",
                Some("-") => "minus",
                Some("?") | Some("cond") => "cond",
                _ => match idx % 3 {
                    0 => "plus",
                    1 => "minus",
                    _ => "cond",
                },
            };
            DiagramSlotDto {
                slot_index: len_u32(idx),
                polarity: polarity.to_owned(),
                condition: entry.and_then(|e| e.condition.clone()),
                art_id,
                art_name,
                feeds_to: feeds[idx].clone(),
                open: Some(open),
                unlock_level: Some(unlock_level),
            }
        })
        .collect()
}

fn build_art_pool(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Vec<DiagramArtPoolDto> {
    let Some(data) = gd else {
        return Vec::new();
    };
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| super::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let sheet = build_full_sheet(person, db, data, graphs);
    let eq_ids: Vec<String> = equipped_slot_map(person).values().cloned().collect();
    let used_ids: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or(eq_ids);
    let owned_wc = (graphs.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !data.dao_ways.is_empty())
    .then(|| DaoWayCatalog::from_game_data_unchecked(data));
    let wc_ref = graphs.way_catalog.or(owned_wc.as_ref());
    let way_state = way_state_from_person(person, db);
    let allowed = collect_character_art_pool_ids(
        person,
        &owned_items,
        &used_ids,
        data,
        wc_ref,
        Some(&way_state),
    );
    allowed
        .into_iter()
        .filter_map(|aid| {
            let art = data.combat_arts.get_by_key(&aid)?;
            let guard_mode = fight_compile::fight_compile_gear::art_guard_mode(person, &art.id)
                .unwrap_or_else(|| "auto".to_owned());
            Some(DiagramArtPoolDto {
                art_id: art.id.clone(),
                name: if art.name.trim().is_empty() || art.name == art.id {
                    humanize_stat_or_art_label(&art.id)
                } else {
                    art.name.clone()
                },
                element: art.element.clone(),
                cooldown_s: f64::from(art.cooldown),
                group: art.group.clone(),
                guard_mode,
            })
        })
        .collect()
}

fn log_kind_str(kind: LogKind) -> &'static str {
    match kind {
        LogKind::Pulse => "pulse",
        LogKind::Art => "art",
        LogKind::Hit => "hit",
        LogKind::Tick => "tick",
        LogKind::QiTick => "qi_tick",
        LogKind::Stacks => "stacks",
        LogKind::Status => "status",
        LogKind::Soul => "soul",
        LogKind::Cleanse => "cleanse",
        LogKind::Effect => "effect",
        LogKind::Bank => "bank",
        LogKind::Cull => "cull",
        LogKind::Down => "down",
        LogKind::Escape => "escape",
        LogKind::Step => "step",
        LogKind::Movement => "movement",
        LogKind::Meter => "meter",
        LogKind::Empower => "empower",
        LogKind::Reflect => "reflect",
        LogKind::Return => "return",
        LogKind::Feed => "feed",
        LogKind::TalWard => "tal_ward",
        LogKind::PbStart => "pb_start",
        LogKind::PbInterrupt => "pb_interrupt",
        LogKind::Fatigue => "fatigue",
        LogKind::Evade => "evade",
        LogKind::Rhythm => "rhythm",
        LogKind::Miss => "miss",
    }
}

fn sfx_for_kind(kind: LogKind) -> Option<&'static str> {
    match kind {
        LogKind::Art => Some("combat_art"),
        LogKind::Hit | LogKind::Soul => Some("combat_hit"),
        LogKind::Evade => Some("combat_evade"),
        LogKind::Down | LogKind::Cull => Some("combat_ko"),
        LogKind::TalWard => Some("combat_ward"),
        _ => None,
    }
}

#[cfg(test)]
#[path = "fight_w13_tests.rs"]
mod fight_w13_tests;
