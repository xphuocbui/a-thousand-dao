//! Deterministic spectator replay reconstruction from persisted observer descriptors
//! (`RC17-5B-04`, `IC-W17-M3-INT-01`; mirrors `game_session.gd:17993-18148`).

use serde_json::Value;
use sim_api::{FightPlaybackView, LogRowDto, MissedCastDto, Reply, U64Str, WireError};
use sim_combat::compiler::{LibraryData, compile_build_json, compile_sim_build_json};
use sim_combat::engine::run_fight;
use sim_combat::types::{Constants, FightOptions, LogKind, Profile, Setup, SideEnd};
use sim_core::{Breakdown, OrdMap, PersonId, fnv1a_64_str};
use sim_data::{DataVal, GameData, PersonRecord, PersonTechRecord};
use sim_state::WorldDb;

use crate::SimHost;
use crate::views::fight::build_fighter_look_with_context;
use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env_arc,
};

fn find_descriptor(db: &WorldDb, clean_id: &str) -> Option<Value> {
    let obs = db.world.w_observer_state.as_ref()?;
    let matches_id = |entry: &Value| {
        let rid = entry
            .get("replay_id")
            .or_else(|| entry.get("id"))
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or("");
        !rid.is_empty() && rid == clean_id
    };
    if clean_id.is_empty() || clean_id == "last" {
        for key in ["replay_descriptors", "pinned_replay_descriptors"] {
            if let Some(last) = obs
                .get(key)
                .and_then(Value::as_array)
                .and_then(|arr| arr.last())
                .filter(|v| v.is_object())
            {
                return Some(last.clone());
            }
        }
        return None;
    }
    for key in [
        "pinned_replay_descriptors",
        "pinned_replays",
        "replay_descriptors",
    ] {
        if let Some(arr) = obs.get(key).and_then(Value::as_array)
            && let Some(found) = arr.iter().rev().find(|v| v.is_object() && matches_id(v))
        {
            return Some(found.clone());
        }
    }
    None
}

fn reconstruct_fighter_record(db: &WorldDb, id_s: &str, snap: Option<&Value>) -> PersonRecord {
    let mut rec = id_s
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid).cloned())
        .unwrap_or_default();
    if rec.id.is_empty() {
        rec.id = id_s.to_owned();
    }
    rec.alive = true;
    if rec.vitality <= 0.0 || !rec.vitality.is_finite() {
        rec.vitality = 1.0;
    }
    let Some(obj) = snap.and_then(Value::as_object) else {
        return rec;
    };
    if let Some(name) = obj
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        rec.name = name.to_owned();
    }
    if let Some(r) = obj.get("realm_index").and_then(Value::as_i64) {
        rec.realm_index = r;
    }
    if let Some(st) = obj.get("stage").and_then(Value::as_i64) {
        rec.stage = st;
    }
    if let Some(lv) = obj.get("level").and_then(Value::as_i64) {
        rec.level = lv;
        rec.level_peak = rec.level_peak.max(lv);
    }
    if let Some(pw) = obj.get("power").and_then(Value::as_f64) {
        rec.power = Some(pw);
    }
    if let Some(cd) = obj
        .get("canonical_dao")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        rec.canonical_dao = Some(cd.to_owned());
    }
    if let Some(df) = obj
        .get("dao_facet")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        rec.dao_facet = Some(df.to_owned());
    }
    if let Some(sid) = obj
        .get("sect_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        rec.sect_id = Some(sid.to_owned());
    }
    if rec.equipped.is_none()
        && let Some(eq) = obj.get("equipped").filter(|v| !v.is_null())
    {
        rec.equipped = Some(eq.clone());
    }
    if rec.beasts.is_empty()
        && let Some(arr) = obj.get("beasts").and_then(Value::as_array)
    {
        rec.beasts = arr.clone();
    }
    if rec.techniques.is_empty()
        && let Some(arr) = obj.get("techniques").and_then(Value::as_array)
    {
        for row in arr {
            if let Some(pair) = row.as_array()
                && let Some(tid) = pair
                    .first()
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            {
                let layer = pair.get(1).and_then(Value::as_i64).unwrap_or(1).max(1);
                rec.techniques.insert(
                    tid.to_owned(),
                    PersonTechRecord {
                        id: Some(tid.to_owned()),
                        level: Some(layer),
                        layer: Some(layer),
                        ..PersonTechRecord::default()
                    },
                );
            }
        }
    }
    rec
}

fn compile_replay_fighter(
    rec: &PersonRecord,
    snap: Option<&Value>,
    db: &WorldDb,
    gd: &GameData,
    k: &Constants,
    lib: &LibraryData,
    graphs: CompileGraphs<'_>,
) -> Result<Profile, String> {
    if let Some(val) = snap.filter(|v| v.is_object()) {
        let has_sim_fields = val.get("arts").is_some() || val.get("m").is_some();
        if has_sim_fields {
            if let Ok(p) = compile_build_json(k, lib, val) {
                return Ok(p);
            }
            if let Ok(p) = compile_sim_build_json(k, val) {
                return Ok(p);
            }
        }
    }
    compile_person_profile_with_env(rec, db, gd, k, lib, graphs)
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

fn collect_missed(side: &str, end: &SideEnd) -> Vec<MissedCastDto> {
    end.art_misses
        .iter()
        .map(|(_, e)| {
            let by_reason: std::collections::BTreeMap<String, u32> = e
                .by_reason
                .iter()
                .filter(|(_, v)| **v > 0)
                .map(|(k, v)| (k.clone(), *v as u32))
                .collect();
            MissedCastDto {
                side: side.to_owned(),
                art_id: e.art_id.clone(),
                first_reason: e.first_reason.clone(),
                first_t_ms: e.first_t_ms as i32,
                count: e.by_reason.values().copied().sum::<i32>().max(0) as u32,
                by_reason: (!by_reason.is_empty()).then_some(by_reason),
            }
        })
        .collect()
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}

/// Reconstructs a deterministic `FightPlaybackView` from `pinned_replay_descriptors` or
/// `replay_descriptors` with zero mutations to `WorldDb` or `host.rng`.
pub(super) fn reconstruct_spectator_replay(host: &SimHost, replay_id: &str) -> Reply {
    let clean_id = replay_id.trim();
    let Some(desc) = find_descriptor(&host.db, clean_id) else {
        return err(
            "replay_not_found",
            format!("Spectator fight replay '{replay_id}' not found"),
        );
    };
    let Some(gd) = host.game_data.as_deref() else {
        return err(
            "game_data_not_loaded",
            "Spectator replay reconstruction requires loaded GameData",
        );
    };
    let desc_rid = desc
        .get("replay_id")
        .or_else(|| desc.get("id"))
        .and_then(Value::as_str)
        .unwrap_or(clean_id)
        .to_owned();
    let a_id = desc
        .get("a_id")
        .or_else(|| desc.get("a"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let b_id = desc
        .get("b_id")
        .or_else(|| desc.get("b"))
        .and_then(Value::as_str)
        .unwrap_or("");
    if a_id.is_empty() || b_id.is_empty() {
        return err(
            "invalid_replay_builds",
            format!("Replay '{desc_rid}' is missing fighter identifiers"),
        );
    }
    let rec_a = reconstruct_fighter_record(&host.db, a_id, desc.get("build_a"));
    let rec_b = reconstruct_fighter_record(&host.db, b_id, desc.get("build_b"));
    let (k, lib) = match get_or_compile_combat_env_arc(gd) {
        Ok(env) => env,
        Err(reason) => return err("combat_compile_failed", reason),
    };
    let graphs = CompileGraphs {
        dao_graph: host.cached_dao_graph.as_deref(),
        mastery_idx: host.cached_mastery_index.as_deref(),
        way_catalog: host.cached_way_catalog.as_deref(),
        equip_config: host.ticker_rt.cached_equip_config.as_deref(),
        cong_phap_config: host.ticker_rt.cached_cong_phap_config.as_deref(),
        trait_effects: host.ticker_rt.cached_trait_effects.as_deref(),
    };
    let pa =
        match compile_replay_fighter(&rec_a, desc.get("build_a"), &host.db, gd, &k, &lib, graphs) {
            Ok(p) => p,
            Err(reason) => return err("invalid_replay_builds", reason),
        };
    let pb =
        match compile_replay_fighter(&rec_b, desc.get("build_b"), &host.db, gd, &k, &lib, graphs) {
            Ok(p) => p,
            Err(reason) => return err("invalid_replay_builds", reason),
        };

    let replay_kind = desc
        .get("replay_kind")
        .or_else(|| desc.get("kind"))
        .and_then(Value::as_str)
        .unwrap_or("reenactment");
    let base_seed = desc
        .get("fight_seed")
        .and_then(Value::as_u64)
        .or_else(|| {
            desc.get("fight_seed")
                .and_then(Value::as_i64)
                .map(|n| n as u64)
        })
        .unwrap_or_else(|| fnv1a_64_str(&format!("observer_reenact:{desc_rid}:0")));
    let expected_code = match desc.get("winner").and_then(Value::as_str) {
        Some("A") => "A",
        Some("B") => "B",
        _ => match desc.get("winner_id").and_then(Value::as_str) {
            Some(w) if !w.is_empty() && w == a_id => "A",
            Some(w) if !w.is_empty() && w == b_id => "B",
            _ => "",
        },
    };

    let probe_opt = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let chosen_seed = if matches!(replay_kind, "authoritative" | "forced_duel")
        || expected_code.is_empty()
        || run_fight(&pa, &pb, &k, base_seed, &probe_opt).win_code() == expected_code
    {
        base_seed
    } else {
        let max_k = gd
            .observer_mode
            .caps
            .get("replay_seed_search_max")
            .and_then(DataVal::as_i64)
            .unwrap_or(32)
            .clamp(1, 64) as u32;
        let mut matched = None;
        for step_k in 0..max_k {
            let cand = fnv1a_64_str(&format!("observer_reenact:{desc_rid}:{step_k}"));
            if run_fight(&pa, &pb, &k, cand, &probe_opt).win_code() == expected_code {
                matched = Some(cand);
                break;
            }
        }
        matched.unwrap_or(base_seed)
    };

    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: true,
        setup: Setup::default(),
    };
    let res = run_fight(&pa, &pb, &k, chosen_seed, &opt);
    let mut vfx_set: OrdMap<String, ()> = OrdMap::new();
    let mut sfx_set: OrdMap<String, ()> = OrdMap::new();
    let log_rows: Vec<LogRowDto> = res
        .log
        .iter()
        .enumerate()
        .map(|(idx, row)| {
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
                index: u32::try_from(idx).unwrap_or(u32::MAX),
                t_ms: row.t as i32,
                kind: log_kind_str(row.kind).to_owned(),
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
    let missed_casts = collect_missed("A", &res.a_end)
        .into_iter()
        .chain(collect_missed("B", &res.b_end))
        .collect();
    let mut bd_a = Breakdown::new("fight.side_a.dealt");
    bd_a.base("dealt", res.a_end.dealt);
    let mut bd_b = Breakdown::new("fight.side_b.dealt");
    bd_b.base("dealt", res.b_end.dealt);

    let trib_boss_id = desc
        .get("tribulation_boss_id")
        .or_else(|| desc.get("boss_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| s.starts_with("tk_"))
        .or_else(|| b_id.starts_with("tk_").then_some(b_id));

    Reply::FightPlayback(FightPlaybackView {
        fight_id: desc_rid,
        seed: U64Str::from_u64(chosen_seed),
        win_code: res.win_code().to_owned(),
        ending: res.ending,
        duration_ms: res.t_ms as i32,
        side_a: Box::new(build_fighter_look_with_context(
            "A",
            &rec_a,
            &res.a_end,
            &host.db,
            Some(gd),
            None,
        )),
        side_b: Box::new(build_fighter_look_with_context(
            "B",
            &rec_b,
            &res.b_end,
            &host.db,
            Some(gd),
            trib_boss_id,
        )),
        log_rows,
        autopsy: vec![bd_a, bd_b],
        missed_casts,
        vfx_recipe_keys: vfx_set.keys().cloned().collect(),
        sfx_cue_keys: sfx_set.keys().cloned().collect(),
    })
}
