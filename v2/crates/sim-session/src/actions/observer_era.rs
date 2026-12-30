//! `T-100` ("Birth Into This Evolved Era") and `T-102` (Auto-Seed Post-Death Observer Watchlist).
//!
//! Hosted as a sibling module of `actions/observer.rs` (`<= 780` LOC hard cap).

use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{DataVal, ItemRecord, PersonRecord, PersonTechRecord};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

#[path = "observer_post_death.rs"]
mod observer_post_death;
pub(crate) use self::observer_post_death::{
    apply_post_death_observer_watchlist_seed, collect_post_death_seed_targets,
};

use crate::actions::story::story_life_baselines::strip_local_place_knowledge_keys;
use crate::actions::{ActionCtx, ack, can_alloc_table_ids, err, push_story_event};
use crate::lifecycle::{apply_player_preset_to_person, is_sandbox_authorized};
use crate::lifecycle_new_game::{
    pick_compatible_starting_sect, seed_birth_perk_offer, select_player_start_and_elements,
    select_starter_cong_phap,
};
use crate::ticker::helpers_state::{
    mark_person_visited_and_known_with_gd, seed_initial_map_knowledge, sync_observer_session_mode,
};
use crate::worldgen::worldgen_cast_builds::{build_tech_def_from_template, roll_thien_phu_6};
use crate::worldgen::worldgen_player::{
    OriginCfg, is_valid_origin_id, origin_home_cids, parse_origin_cfg, spawn_origin_herbs,
    spawn_starter_talismans,
};
use crate::worldgen::{WorldGenOptions, roll_npc_linh_can_with_variants};

/// Resolves world `start_year` (default `1200`) from `w_meta` or `w_world_ledgers`.
#[must_use]
pub(crate) fn world_start_year(db: &WorldDb) -> i64 {
    db.world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("start_year"))
        .and_then(Value::as_i64)
        .or_else(|| {
            db.world
                .w_world_ledgers
                .as_ref()
                .and_then(|l| l.get("w_meta"))
                .and_then(|m| m.get("start_year"))
                .and_then(Value::as_i64)
        })
        .unwrap_or(1200)
}

/// Monotonically latches `w_observer_state["storyteller_tainted"] = true` (hashed in `sim_hash`)
/// when an Observer modifies storyteller dials/rules, preventing cleared-override laundering.
pub(crate) fn latch_observer_storyteller_taint(db: &mut WorldDb) {
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert("storyteller_tainted".to_owned(), Value::Bool(true));
}

/// Request payload for [`birth_into_evolved_era`] (`T-100`).
#[derive(Debug, Clone, Copy)]
pub struct BirthIntoEraRequest<'a> {
    pub name: &'a str,
    pub origin_id: &'a str,
    pub root_id: Option<&'a str>,
    pub playthrough_mode: Option<&'a str>,
    pub gender: Option<&'a str>,
    pub fighter_preset: Option<&'a str>,
    pub portrait_key: Option<&'a str>,
    pub tribulation_enabled: Option<bool>,
}

/// Checks whether a world has any recorded divine decree, God Mode ripple, or divine-touched entity.
#[must_use]
pub(crate) fn has_any_divine_decree(db: &WorldDb) -> bool {
    if let Some(obs) = db.world.w_observer_state.as_ref() {
        if obs
            .get("decree_count")
            .and_then(Value::as_u64)
            .is_some_and(|n| n > 0)
        {
            return true;
        }
        for key in ["ripple_log", "interventions"] {
            if obs
                .get(key)
                .and_then(Value::as_array)
                .is_some_and(|arr| !arr.is_empty())
            {
                return true;
            }
        }
    }
    if db.events.iter().any(|(_, ev)| {
        ev.event_type
            .as_deref()
            .is_some_and(|t| t.starts_with("divine_") || t.starts_with("god_"))
            || ev.data.as_ref().is_some_and(|d| {
                d.get("divine").and_then(Value::as_bool) == Some(true)
                    || d.get("cause_ref")
                        .and_then(Value::as_str)
                        .is_some_and(|s| s.starts_with("div:"))
            })
    }) {
        return true;
    }
    let is_touched = |extras: &OrdMap<String, Value>| {
        extras.get("divine_touched").and_then(Value::as_bool) == Some(true)
    };
    db.people.iter().any(|(_, p)| is_touched(&p.extras))
        || db.items.iter().any(|(_, i)| is_touched(&i.extras))
        || db.sects.iter().any(|(_, s)| is_touched(&s.extras))
}

/// Validates whether the current Observer world is a clean read-only world eligible for
/// `Command::BirthIntoEvolvedEra` (all 7 strict gates: detached pure observer, `!sandbox`,
/// `!cheated`, `!death_reloaded`, `0` decrees, zero prior mortal lives, untainted storyteller).
pub(crate) fn check_birth_into_evolved_era_eligibility(
    session: &SessionState,
    db: &WorldDb,
    observer_mode: bool,
) -> Result<(), (&'static str, &'static str)> {
    // Gate 1: must not currently embody a cultivator.
    if !session.player_id.trim().is_empty() {
        return Err((
            "already_embodied",
            "Detach to Observer Mode before birthing a new cultivator into this evolved era.",
        ));
    }
    // Gate 2a: reject prior mortal modes (`one_life`/`continue`/`mortal`/`ended`).
    if matches!(
        session.playthrough_mode.as_str(),
        "one_life" | "continue" | "mortal"
    ) || session.playthrough_status == "ended"
    {
        return Err((
            "prior_mortal_life",
            "Birth Into This Evolved Era is only available in pure Observer worlds with no prior mortal life.",
        ));
    }
    // Gate 3: reject sandbox / God Mode / bypass_caps (checked before strict mode match so
    // detached Sandbox Observers report explicit `sandbox_tainted` rather than `not_observer_mode`).
    let bypass_caps = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("bypass_caps"))
        .and_then(Value::as_bool)
        == Some(true);
    if is_sandbox_authorized(session, db) || bypass_caps {
        return Err((
            "sandbox_tainted",
            "Cannot birth a clean Fated cultivator into a sandbox-tainted Observer world.",
        ));
    }
    // Gate 2b: must be a pure Observer playthrough.
    if !(observer_mode
        && session.playthrough_mode == "observer"
        && session.playthrough_status == "observer")
    {
        return Err((
            "not_observer_mode",
            "Birth Into This Evolved Era requires detached Observer Mode.",
        ));
    }
    // Gate 4: reject cheated or save-scummed worlds.
    if session.cheated || session.death_reloaded {
        return Err((
            "world_tainted",
            "Cannot birth a clean Fated cultivator into a cheated or edited Observer world.",
        ));
    }
    // Gate 5: reject any divine decree, ripple, or divine-touched entity.
    if has_any_divine_decree(db) {
        return Err((
            "decree_tainted",
            "Cannot birth a clean Fated cultivator into an Observer world altered by divine decrees.",
        ));
    }
    // Gate 6: reject any prior mortal life, prior host, or repeated BirthIntoEvolvedEra loop.
    let obs = db.world.w_observer_state.as_ref();
    let has_prior_life = obs.is_some_and(|o| {
        matches!(
            o.get("detached_origin").and_then(Value::as_str),
            Some("living" | "post_death")
        ) || o.get("session_mode").and_then(Value::as_str) == Some("POST_DEATH_OBSERVER")
            || o.get("born_into_evolved_era_pid")
                .and_then(Value::as_str)
                .is_some_and(|s| !s.trim().is_empty())
            || o.get("prior_hosts").is_some_and(|v| match v {
                Value::Array(a) => !a.is_empty(),
                Value::Object(m) => !m.is_empty(),
                _ => false,
            })
    }) || !session.past_ties.is_empty()
        || session.continue_generation > 0
        || session.fated_continue_generation > 0
        || db.people.iter().any(|(_, p)| {
            p.created_by.as_deref() == Some("player")
                || p.extras.get("prior_player").and_then(Value::as_bool) == Some(true)
        });
    if has_prior_life {
        return Err((
            "prior_mortal_life",
            "Cannot birth a fresh Fated cultivator into a world that already had a mortal player life.",
        ));
    }
    // Gate 7: reject custom storyteller overrides or latched post-start Observer rule edits.
    let storyteller_tainted = obs
        .and_then(|o| o.get("storyteller_tainted"))
        .and_then(Value::as_bool)
        == Some(true)
        || db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("storyteller_overrides"))
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
        || db
            .world
            .w_storyteller_rules
            .as_ref()
            .and_then(|r| r.get("preset"))
            .and_then(Value::as_str)
            == Some("custom");
    if storyteller_tainted {
        return Err((
            "storyteller_tainted",
            "Cannot birth a clean Fated cultivator into an Observer world with modified storyteller rules.",
        ));
    }
    Ok(())
}

/// Dispatches [`sim_api::Command::BirthIntoEvolvedEra`] cleanly (`T-100`).
pub(crate) fn birth_into_evolved_era_cmd(
    command: sim_api::Command,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if let sim_api::Command::BirthIntoEvolvedEra {
        name,
        origin_id,
        root_id,
        playthrough_mode,
        gender,
        fighter_preset,
        portrait_key,
        tribulation_enabled,
    } = command
    {
        return birth_into_evolved_era(
            &BirthIntoEraRequest {
                name: &name,
                origin_id: &origin_id,
                root_id: root_id.as_deref(),
                playthrough_mode: playthrough_mode.as_deref(),
                gender: gender.as_deref(),
                fighter_preset: fighter_preset.as_deref(),
                portrait_key: portrait_key.as_deref(),
                tribulation_enabled,
            },
            ctx,
        );
    }
    err("invalid_command", "expected BirthIntoEvolvedEra")
}

/// Spawns a fresh Fated (`thien_dinh`) QR1 mortal into a clean read-only evolved Observer world
/// while preserving full Achievements, Codex, and Karma eligibility (`T-100`).
pub(crate) fn birth_into_evolved_era(
    req: &BirthIntoEraRequest<'_>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if let Err((code, msg)) =
        check_birth_into_evolved_era_eligibility(ctx.session, ctx.db, *ctx.observer_mode)
    {
        return err(code, msg);
    }
    let target_mode = match req
        .playthrough_mode
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        None | Some("one_life") | Some("mortal") => "one_life".to_owned(),
        Some("continue") => "continue".to_owned(),
        Some(other) => {
            return err(
                "invalid_playthrough_mode",
                format!(
                    "Playthrough mode '{other}' is not allowed for Birth Into This Evolved Era; use 'one_life' or 'continue'."
                ),
            );
        }
    };
    let raw_origin = req.origin_id.trim();
    if !raw_origin.is_empty()
        && let Some(gd) = ctx.game_data
        && !is_valid_origin_id(gd, raw_origin)
    {
        return err(
            "invalid_origin",
            format!("Unknown origin_id '{raw_origin}'."),
        );
    }
    let origin_id = if raw_origin.is_empty() {
        "tan_tu".to_owned()
    } else {
        raw_origin.to_owned()
    };
    let origin_cfg = ctx.game_data.map_or_else(
        || OriginCfg {
            join_sect: origin_id == "tong_mon",
            start_lt: match origin_id.as_str() {
                "gia_toc" => 120.0,
                "tong_mon" => 65.0,
                _ => 30.0,
            },
            kv_bonus: if origin_id == "tan_tu" { 5.0 } else { 0.0 },
            cp_tier: if origin_id == "tong_mon" {
                "huyen".to_owned()
            } else {
                "hoang".to_owned()
            },
            herbs: Vec::new(),
        },
        |gd| parse_origin_cfg(gd, &origin_id),
    );
    let herb_item_count: u32 = origin_cfg
        .herbs
        .iter()
        .map(|(_, _, q)| (*q).max(0) as u32)
        .sum();
    if !can_alloc_table_ids(ctx.db, "people", 1)
        || !can_alloc_table_ids(ctx.db, "items", herb_item_count + 2)
    {
        return err("alloc_failed", "Could not allocate new character IDs.");
    }
    let snap = (
        ctx.db.clone(),
        ctx.session.clone(),
        *ctx.observer_mode,
        *ctx.rng,
    );
    let Some(new_pid) = PersonId::from_u32(ctx.db.alloc_id("people")) else {
        return err("alloc_failed", "Could not allocate new character ID.");
    };

    let gender = match req.gender.map(str::trim).unwrap_or("") {
        "f" | "female" | "nu" | "nữ" => "female".to_owned(),
        "m" | "male" | "nam" => "male".to_owned(),
        _ => {
            if ctx.rng.randf() < 0.4 {
                "female".to_owned()
            } else {
                "male".to_owned()
            }
        }
    };
    let name = match req.name.trim() {
        "" => "Vô Danh".to_owned(),
        raw => raw.to_owned(),
    };

    let all_visible_places: Vec<PlaceId> = ctx
        .db
        .places
        .iter()
        .filter(|(_, pl)| pl.hidden != Some(true))
        .map(|(lid, _)| lid)
        .collect();
    let home_pool: Vec<PlaceId> = ctx
        .game_data
        .map(|gd| {
            let mut cid_map: OrdMap<u32, PlaceId> = OrdMap::new();
            for (lid, pl) in ctx.db.places.iter() {
                if pl.hidden != Some(true) {
                    cid_map.insert(lid.get(), lid);
                    if let Some(cid) = pl.extras.get("cid").and_then(Value::as_u64) {
                        cid_map.insert(cid as u32, lid);
                    }
                }
            }
            origin_home_cids(gd, &origin_id)
                .iter()
                .filter_map(|cid| cid_map.get(cid).copied())
                .collect::<Vec<_>>()
        })
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| all_visible_places.clone());
    let initial_home = (!home_pool.is_empty())
        .then(|| home_pool[ctx.rng.rand_bounded(home_pool.len() as u32) as usize]);
    let mut start_place = initial_home.map(|lid| format!("l{}", lid.get()));
    let linh_can = if let Some(gd) = ctx.game_data {
        roll_npc_linh_can_with_variants(gd, ctx.db, start_place.as_deref(), ctx.rng)
    } else {
        json!({
            "elements": {"kim": 45.0, "moc": 45.0, "thuy": 45.0},
            "variants": {},
            "road": {},
        })
    };

    let mut sect_id_opt: Option<SectId> = None;
    if origin_cfg.join_sect
        && let Some(gd) = ctx.game_data
    {
        let mut sect_map: OrdMap<String, SectId> = OrdMap::new();
        for (sid, s) in ctx.db.sects.iter() {
            sect_map.insert(s.id.clone(), sid);
        }
        let (chosen_sid, chosen_place) = pick_compatible_starting_sect(
            gd,
            ctx.db,
            &home_pool,
            &sect_map,
            initial_home,
            &linh_can,
            ctx.rng,
        );
        sect_id_opt = chosen_sid;
        if let Some(pl) = chosen_place {
            start_place = Some(pl);
        }
    }

    let (start_node, main_tech, techniques, starter_diag, tp, start_age, start_tree_pts) =
        if let Some(gd) = ctx.game_data {
            spawn_origin_herbs(gd, ctx.db, new_pid, &origin_cfg.herbs);
            let (sn, primary_key, strongest_el) =
                select_player_start_and_elements(gd, &linh_can, false);
            let target_tier: u32 = match origin_cfg.cp_tier.as_str() {
                "huyen" => 1,
                "dia" => 2,
                "thien" => 3,
                _ => 0,
            };
            let mut techs = OrdMap::new();
            let mut m_tech = None;
            if let Some(tpl) =
                select_starter_cong_phap(gd, target_tier, &linh_can, &primary_key, &strongest_el)
            {
                let tid = tpl.id.clone();
                m_tech = Some(tid.clone());
                let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
                techs.insert(
                    tid.clone(),
                    PersonTechRecord {
                        id: Some(tid.clone()),
                        level: Some(1),
                        layer: Some(1),
                        mastery: Some(0.0),
                        seal_seasons: Some(0),
                        source: Some("origin".to_owned()),
                        def: Some(def),
                        ..PersonTechRecord::default()
                    },
                );
                if let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) {
                    ctx.db.upsert_item(
                        iid,
                        ItemRecord {
                            id: iid.to_string(),
                            template_id: Some(tid),
                            name: Some(tpl.name.clone()),
                            kind: Some("cong_phap".to_owned()),
                            owner_id: Some(new_pid.to_string()),
                            tier: Some(i64::from(tpl.tier)),
                            qty: Some(1.0),
                            value: Some(40.0),
                            ..ItemRecord::default()
                        },
                    );
                }
            }
            spawn_starter_talismans(gd, ctx.db, new_pid);
            let diag = gd
                .crafting_diagrams
                .diagrams
                .iter()
                .find(|(_, _, d)| d.grade <= 1)
                .map(|(_, _, d)| json!({"id": d.id, "level": 1}));
            let start_cfg = gd.character_attributes.sections.get("start");
            let s_age = start_cfg
                .and_then(|s| s.get("age").and_then(DataVal::as_f64))
                .unwrap_or(16.0);
            let s_tp = start_cfg
                .and_then(|s| s.get("tree_points").and_then(DataVal::as_i64))
                .unwrap_or(2);
            let mut rolled_tp = roll_thien_phu_6(gd, ctx.rng);
            rolled_tp.khi_van = (rolled_tp.khi_van + origin_cfg.kv_bonus).clamp(1.0, 100.0);
            (sn, m_tech, techs, diag, rolled_tp, s_age, s_tp)
        } else {
            (
                None,
                None,
                OrdMap::new(),
                None,
                sim_data::ThienPhuRecord {
                    ngo_tinh: 50.0,
                    can_cot: 50.0,
                    than_hon: 50.0,
                    khi_van: (50.0 + origin_cfg.kv_bonus).clamp(1.0, 100.0),
                    dao_tam: 50.0,
                    mi_luc: 50.0,
                    nghi_luc: 50.0,
                },
                16.0,
                2,
            )
        };

    let mut extras = OrdMap::new();
    extras.insert("born_into_evolved_era_year".to_owned(), json!(ctx.year));
    extras.insert(
        "storyteller_preset".to_owned(),
        Value::String(ctx.storyteller_preset.clone()),
    );
    extras.insert(
        "origin_cong_phap_tier".to_owned(),
        Value::String(origin_cfg.cp_tier.clone()),
    );
    let mut person = PersonRecord {
        id: new_pid.to_string(),
        name: name.clone(),
        gender: Some(gender.clone()),
        alive: true,
        is_player: false,
        origin: Some(origin_id.clone()),
        birth_mode: Some("thien_dinh".to_owned()),
        age: start_age,
        born_year: Some(i64::from(ctx.year) - start_age as i64),
        realm_index: 0,
        stage: 0,
        level: 1,
        level_peak: 1,
        tree_points: Some(start_tree_pts),
        sect_id: sect_id_opt.map(|s| s.to_string()),
        sect_rank: sect_id_opt.map(|_| "ngoai_mon".to_owned()),
        ever_joined_sect: sect_id_opt.map(|_| true),
        location_id: start_place.clone(),
        home_id: start_place.clone(),
        created_by: Some("player".to_owned()),
        power: Some(15.0),
        vitality: 1.0,
        linh_can: Some(linh_can),
        thien_phu: Some(tp),
        main_tech,
        techniques,
        tree_nodes: start_node.into_iter().collect(),
        known_diagrams: starter_diag.into_iter().collect(),
        abode_grade: Some(1),
        season_time_used: Some(0.0),
        extras,
        ..PersonRecord::default()
    };
    let preset_opts = WorldGenOptions {
        player_name: name.clone(),
        origin_id: origin_id.clone(),
        root_id: req.root_id.unwrap_or("balanced").to_owned(),
        observer_start: false,
        storyteller_preset: ctx.storyteller_preset.clone(),
        playthrough_mode: Some(target_mode.clone()),
        birth_mode: Some("thien_dinh".to_owned()),
        tribulation_enabled: req.tribulation_enabled,
        gender: Some(gender),
        fighter_preset: req.fighter_preset.map(str::to_owned),
        portrait_key: req.portrait_key.map(str::to_owned),
        starting_sect_id: None,
    };
    apply_player_preset_to_person(&mut person, &preset_opts);
    ctx.db.upsert_person(new_pid, person);
    if let Some(sid) = sect_id_opt
        && let Some(sect) = ctx.db.sects.get_mut(sid)
    {
        sect.members.push(new_pid.to_string());
    }
    if let Err(e) = ctx.db.try_switch_player(Some(new_pid)) {
        (*ctx.db, *ctx.session, *ctx.observer_mode, *ctx.rng) = snap;
        return err(
            "ledger_invariant",
            format!("Failed to bind player ledger state: {e}"),
        );
    }
    if let Err(e) = ctx.db.ledger.mint(
        &Holder::Player,
        origin_cfg.start_lt,
        &MoneyCause::Custom("birth_into_evolved_era".to_owned()),
    ) {
        (*ctx.db, *ctx.session, *ctx.observer_mode, *ctx.rng) = snap;
        return err(
            "ledger_invariant",
            format!("Failed to mint starting spirit stones: {e}"),
        );
    }

    *ctx.observer_mode = false;
    ctx.session.player_id = new_pid.to_string();
    ctx.session.playthrough_mode = target_mode.clone();
    ctx.session.playthrough_status = "active".to_owned();
    if ctx.session.playthrough_id.trim().is_empty() {
        ctx.session.playthrough_id = format!("pt_era_{}_{}_{}", ctx.seed, ctx.year, new_pid);
    }
    ctx.session.cheated = false;
    ctx.session.tribulation_enabled = req.tribulation_enabled.unwrap_or(true);
    ctx.session.start_realm_this_life = 0;
    ctx.session.life_over = false;
    ctx.session.is_heir_life = false;
    ctx.session.k_new_this_life = 0;
    ctx.session.recognition_used = 0;
    ctx.session.co_duyen_used.clear();
    ctx.session.season_time_used = 0.0;
    ctx.session.frontend.focus_baselines.clear();
    ctx.session.frontend.once_per_bottleneck = false;
    ctx.session.frontend.once_per_lifespan = false;
    ctx.session.epitaph.clear();
    ctx.session.last_death.clear();
    ctx.session.pending_event = Value::Null;
    ctx.session.pending_meta = Value::Null;
    ctx.session.pending_tribulation_reward = Value::Null;
    ctx.session.pending_mercy = Value::Null;
    ctx.session.pending_perk_offer.clear();
    ctx.session.pending_perk_context.clear();
    ctx.session.pending_way_glimpse = Value::Null;
    ctx.db
        .world
        .extras
        .shift_remove(&sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned());
    let stale_hb: Vec<String> = ctx
        .session
        .heir_baselines
        .keys()
        .filter(|k| !k.starts_with("__divine_"))
        .cloned()
        .collect();
    for k in stale_hb {
        ctx.session.heir_baselines.shift_remove(&k);
    }
    // Preserve account-level Codex books, achievements, and Karma while scrubbing local FoW keys.
    strip_local_place_knowledge_keys(ctx.session);
    for k in ["places", "found", "crossed", "clues"] {
        ctx.session.knowledge.shift_remove(&k.to_owned());
    }
    seed_initial_map_knowledge(ctx.db, ctx.session, ctx.game_data, new_pid);
    if let Some(ref loc) = start_place {
        mark_person_visited_and_known_with_gd(ctx.db, ctx.session, ctx.game_data, new_pid, loc);
    }
    crate::codex_discovery::record_codex_player_variants(ctx.session, ctx.db);
    if let Some(gd) = ctx.game_data {
        seed_birth_perk_offer(gd, ctx.session, ctx.seed, Some("thien_dinh"));
        crate::actions::story::refresh_player_board(
            ctx.db,
            Some(gd),
            &ctx.session.player_id,
            ctx.seed,
            ctx.abs_season(),
        );
    }
    let obs = ctx
        .db
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new);
    obs.insert("detached_origin".to_owned(), Value::String(String::new()));
    obs.insert("born_into_evolved_era_year".to_owned(), json!(ctx.year));
    obs.insert(
        "born_into_evolved_era_pid".to_owned(),
        Value::String(new_pid.to_string()),
    );
    if let Some(Value::Object(ru)) = obs.get_mut("run_until") {
        ru.insert("active".to_owned(), Value::Bool(false));
    }
    sync_observer_session_mode(ctx.db, ctx.session, false);
    crate::ticker::helpers::bump_state_revision(ctx.db);

    push_story_event(
        ctx,
        "birth_into_evolved_era",
        None,
        format!(
            "Born as {name} ({new_pid}) into evolved Year {} ({origin_id}).",
            ctx.year
        ),
        true,
        vec![Value::String(new_pid.to_string())],
        start_place.into_iter().map(Value::String).collect(),
    );
    ack(
        "birth_into_evolved_era",
        format!(
            "Born as {name} ({new_pid}) into evolved Year {} ({target_mode}, Fated QR1).",
            ctx.year
        ),
    )
}
