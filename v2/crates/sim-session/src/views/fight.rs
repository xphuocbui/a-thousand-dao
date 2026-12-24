//! Live `FormationBoard` (50 diagrams) and deterministic `sim-combat` `FightPlayback` builders.

#[path = "fight_compile.rs"]
pub mod fight_compile;

pub use fight_compile::{
    CompileGraphs, clear_combat_env_cache, compile_person_profile, compile_person_profile_with_env,
    get_or_compile_combat_env, get_or_compile_combat_env_arc, person_to_sim_build_full,
};

use sim_api::{
    DiagramArtPoolDto, DiagramSlotDto, DiagramSummaryDto, FightPlaybackView, FighterLookDto,
    FormationBoardView, LogRowDto, MissedCastDto, U64Str,
};
use sim_combat::engine::run_fight;
use sim_combat::types::{FightOptions, LogKind, Setup, SideEnd};
use sim_core::{Breakdown, OrdMap, PersonId};
use sim_data::{GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use super::{
    humanize_stat_or_art_label, len_u32, primary_element, resolve_person_id, resolve_portrait_path,
};

/// Builds a live [`FormationBoardView`] exposing all 50 diagrams and live preset slots.
#[must_use]
pub fn build_formation_board(
    requested_person_id: Option<&str>,
    preset_slot: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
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
    let active_diagram_id = preset_val.and_then(|d| {
        d.diagram_id
            .clone()
            .filter(|s| !s.is_empty())
            .or_else(|| (!d.id.is_empty()).then(|| d.id.clone()))
    });
    let lay_mode = preset_val
        .and_then(|d| d.lay_mode.clone())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "auto".to_owned());

    let mut known: OrdMap<String, ()> = OrdMap::new();
    for v in &person.known_diagrams {
        if let Some(id) = v.as_str() {
            known.insert(id.to_owned(), ());
        }
    }

    let mut diagrams = Vec::new();
    if let Some(data) = gd {
        for (_, did, def) in data.crafting_diagrams.diagrams.iter() {
            let slot_count = diagram_node_list(def).map_or(3, |l| len_u32(l.len()));
            diagrams.push(DiagramSummaryDto {
                id: def.id.clone(),
                name: def.name.clone(),
                grade: def.grade,
                realm_min: def.realm_min,
                skill_min: def.skill_min,
                unlocked: known.contains_key(&did.to_owned()) || def.grade <= 1,
                slot_count,
            });
        }
    }
    let resolved_diag_id = active_diagram_id.or_else(|| diagrams.first().map(|d| d.id.clone()));

    let slots = build_diagram_slots(preset_val, resolved_diag_id.as_deref(), gd);
    let art_pool = build_art_pool(person, gd);

    let diag_def = resolved_diag_id
        .as_deref()
        .and_then(|id| gd.and_then(|d| d.crafting_diagrams.diagrams.get_by_key(id)));
    let stone_fuel_cost = diag_def.map_or(25.0, |d| f64::from(d.grade.max(1)) * 25.0);
    let qi_reserve_share = diag_def
        .and_then(|d| d.fields.get("reserve_share"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or_else(|| {
            0.08 * (slots.iter().filter(|s| s.art_id.is_some()).count() as f64).min(4.0)
        });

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
    let a_id = resolve_person_id(None, session, db).ok_or("no active fighter A in WorldDb")?;
    let a_rec = db.people.get(a_id).ok_or("fighter A missing")?;
    let b_id = resolve_opponent(opponent_id, a_id, db).ok_or("no living opponent in WorldDb")?;
    let b_rec = db.people.get(b_id).ok_or("fighter B missing")?;

    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    let graphs = CompileGraphs::default();
    let pa = compile_person_profile_with_env(a_rec, db, gd, &k, &lib, graphs);
    let pb = compile_person_profile_with_env(b_rec, db, gd, &k, &lib, graphs);
    let (pa, pb) = match (pa, pb) {
        (Ok(a), Ok(b)) => (a, b),
        (Err(e), _) | (_, Err(e)) => {
            drop((k, lib));
            clear_combat_env_cache();
            return Err(e);
        }
    };
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: true,
        setup: Setup::default(),
    };
    let res = run_fight(&pa, &pb, &k, seed, &opt);
    drop((k, lib));
    clear_combat_env_cache();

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

    let mut bd_a = Breakdown::new("fight.side_a.dealt");
    bd_a.base("dealt", res.a_end.dealt);
    bd_a.add("healed", res.a_end.healed);
    bd_a.add("ward_paid", res.a_end.ward_paid);
    let mut bd_b = Breakdown::new("fight.side_b.dealt");
    bd_b.base("dealt", res.b_end.dealt);
    bd_b.add("healed", res.b_end.healed);
    bd_b.add("ward_paid", res.b_end.ward_paid);

    Ok(FightPlaybackView {
        fight_id,
        seed: U64Str::from_u64(seed),
        win_code: res.win_code().to_owned(),
        ending: res.ending,
        duration_ms: res.t_ms as i32,
        side_a: fighter_look("A", a_rec, &res.a_end, db),
        side_b: fighter_look("B", b_rec, &res.b_end, db),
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
    db.living().iter().copied().find(|&id| id != a_id)
}

fn fighter_look(side: &str, p: &PersonRecord, end: &SideEnd, db: &WorldDb) -> FighterLookDto {
    FighterLookDto {
        side: side.to_owned(),
        person_id: Some(p.id.clone()),
        name: p.name.clone(),
        realm_index: p.realm_index as i32,
        portrait_path: resolve_portrait_path(p, db),
        element: primary_element(p),
        hp_max: end.hp_max,
        qi_max: end.qi_max,
        hp_end: end.hp,
        qi_end: end.qi,
        dealt: end.dealt,
        healed: end.healed,
        ward_paid: end.ward_paid,
        down: end.down,
        fled: end.fled,
    }
}

fn collect_missed_casts(side: &str, end: &SideEnd) -> Vec<MissedCastDto> {
    end.art_misses
        .iter()
        .map(|(_, entry)| MissedCastDto {
            side: side.to_owned(),
            art_id: entry.art_id.clone(),
            first_reason: entry.first_reason.clone(),
            first_t_ms: entry.first_t_ms as i32,
            count: entry.by_reason.values().copied().sum::<i32>().max(0) as u32,
        })
        .collect()
}

fn diagram_node_list(def: &sim_data::DiagramDef) -> Option<&[sim_data::DataVal]> {
    def.fields
        .get("nodes")
        .or_else(|| def.fields.get("slots"))
        .and_then(sim_data::DataVal::as_list)
}

fn dataval_field<'a>(val: &'a sim_data::DataVal, key: &str) -> Option<&'a sim_data::DataVal> {
    val.as_map()?.get(&key.to_owned())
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
    gd: Option<&GameData>,
) -> Vec<DiagramSlotDto> {
    let saved_slots = preset_val.map(|d| d.slots.as_slice());
    let diag_def =
        diag_id.and_then(|id| gd.and_then(|d| d.crafting_diagrams.diagrams.get_by_key(id)));
    let nodes = diag_def.and_then(diagram_node_list);
    let slot_count = nodes
        .map(|l| l.len())
        .unwrap_or_else(|| {
            saved_slots.map_or(3, <[sim_data::records_entities::DiagramSlotRecord]>::len)
        })
        .max(1);

    let mut feeds: Vec<Vec<u32>> = vec![Vec::new(); slot_count];
    let mut has_links = false;
    if let Some(links) = diag_def
        .and_then(|d| d.fields.get("links"))
        .and_then(sim_data::DataVal::as_list)
    {
        has_links = !links.is_empty();
        for link in links {
            let kind = dataval_field(link, "kind").and_then(sim_data::DataVal::as_str);
            if kind == Some("feed") {
                if let (Some(from_i), Some(to_i)) = (
                    dataval_index_1based(dataval_field(link, "from")),
                    dataval_index_1based(dataval_field(link, "to")),
                ) && from_i < slot_count
                    && to_i < slot_count
                {
                    let to_u = len_u32(to_i);
                    if !feeds[from_i].contains(&to_u) {
                        feeds[from_i].push(to_u);
                    }
                }
            } else if kind == Some("adj")
                && let (Some(a_i), Some(b_i)) = (
                    dataval_index_1based(dataval_field(link, "a")),
                    dataval_index_1based(dataval_field(link, "b")),
                )
                && a_i < slot_count
                && b_i < slot_count
            {
                let b_u = len_u32(b_i);
                let a_u = len_u32(a_i);
                if !feeds[a_i].contains(&b_u) {
                    feeds[a_i].push(b_u);
                }
                if !feeds[b_i].contains(&a_u) {
                    feeds[b_i].push(a_u);
                }
            }
        }
    }

    (0..slot_count)
        .map(|idx| {
            let entry = saved_slots.and_then(|arr| arr.get(idx));
            let art_id = entry.and_then(|e| e.art_id.clone());
            let art_name = art_id
                .as_deref()
                .and_then(|aid| gd.and_then(|d| d.combat_arts.get_by_key(aid)))
                .map(|a| a.name.clone());
            let node_val = nodes.and_then(|ns| ns.get(idx));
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
            let feeds_to = if has_links {
                feeds[idx].clone()
            } else if idx + 1 < slot_count {
                vec![len_u32(idx + 1)]
            } else {
                Vec::new()
            };
            DiagramSlotDto {
                slot_index: len_u32(idx),
                polarity: polarity.to_owned(),
                condition: entry.and_then(|e| e.condition.clone()),
                art_id,
                art_name,
                feeds_to,
            }
        })
        .collect()
}

fn build_art_pool(person: &PersonRecord, gd: Option<&GameData>) -> Vec<DiagramArtPoolDto> {
    let Some(data) = gd else {
        return Vec::new();
    };
    data.combat_arts
        .iter()
        .map(|(_, _, art)| {
            let guard_mode = person
                .extras
                .get(&format!("guard:{}", art.id))
                .and_then(serde_json::Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("auto")
                .to_owned();
            DiagramArtPoolDto {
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
            }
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
