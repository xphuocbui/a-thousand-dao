//! Real v1-faithful `PersonRecord` -> `sim-combat` `Profile` compiler (`fighter_compiler.gd`).
//! Sheet-only building and `COMBAT_ENV_CACHE` live in [`fight_compile_sheet`] (`RC505-P2-13`).

#[path = "fight_companions.rs"]
pub(crate) mod fight_companions;
#[path = "fight_compile_beast.rs"]
pub(crate) mod fight_compile_beast;
#[path = "fight_compile_extra.rs"]
pub(crate) mod fight_compile_extra;
#[path = "fight_compile_gear.rs"]
pub(crate) mod fight_compile_gear;
#[path = "fight_compile_life.rs"]
pub(crate) mod fight_compile_life;
#[path = "fight_compile_loadout.rs"]
pub(crate) mod fight_compile_loadout;
#[path = "fight_compile_phu_bao.rs"]
pub(crate) mod fight_compile_phu_bao;
#[path = "fight_compile_sheet.rs"]
pub(crate) mod fight_compile_sheet;
#[path = "fight_compile_slots.rs"]
pub(crate) mod fight_compile_slots;
#[path = "fight_compile_talismans.rs"]
pub(crate) mod fight_compile_talismans;

pub use fight_compile_sheet::{
    CompileGraphs, build_full_sheet, build_full_sheet_with_items, clear_combat_env_cache,
    get_or_compile_combat_env, get_or_compile_combat_env_arc,
};
pub use fight_compile_slots::FightCompileContext;
pub(crate) use fight_compile_slots::regular_combat_art_ids_for_person;

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_combat::compiler::{LibraryData, compile_build_json, compile_sim_build_json};
use sim_combat::types::{Constants, Profile};
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::rules::khi_huyet_max;
use sim_rules::character::stat_sheet::{ModKind, StatSheet, chunk_combat_kv};
use sim_rules::cultivation::cong_phap::{self, CongPhapConfig};
use sim_rules::cultivation::ladder;
use sim_rules::dao::person_capabilities;
use sim_rules::dao::way::{DaoWayCatalog, WayCharState};
use sim_state::WorldDb;

use self::fight_companions::{
    character_mod_keys, collect_companions_json, merge_effects, scaled_artifact_numbers,
    weapon_element_art_override,
};
use self::fight_compile_extra::{TechCompileOut, compile_slotted_techniques};
use self::fight_compile_gear::{
    build_counts_tags_life_meters, cap16_inline_effect, collect_art_guards_json,
    compile_beast_build_file,
};
use self::fight_compile_loadout::{
    BeltPillCtx, BuildExtras, PostBuildCtx, TalismanCompileCtx, append_combat_belt_pills,
    append_slotted_talismans, apply_post_build_steps, apply_sheet_convert_tags,
    collect_phu_bao_json, finalize_build_json_extras, is_combat_worn_gear, minimal_sim_build_json,
    npc_power_mult, resolve_compile_now_season, strip_body_as_l3_if_worn,
};
use self::fight_compile_phu_bao::{append_way_arts, build_purity_map, compute_own_l2};
use self::fight_compile_sheet::compute_full_sheet_bundle;
use self::fight_compile_slots::{
    ArtPushCtx, FreeSlotTracker, TrackCPreCtx, apply_track_c_pre_json, prune_companion_hooks,
    push_lib_art_with_free, resolve_fight_mode, scan_effect_flags,
};
use self::fight_compile_talismans::count_ordinary_arts;

/// Compiles a real [`PersonRecord`] into a `sim-combat` [`Profile`] using cached `Arc` env.
pub fn compile_person_profile(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Result<Profile, String> {
    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    compile_person_profile_with_env(person, db, gd, &k, &lib, graphs)
}

/// Compiles a real [`PersonRecord`] using a caller-provided `(Constants, LibraryData)` pair.
pub fn compile_person_profile_with_env(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    k: &Constants,
    lib: &LibraryData,
    graphs: CompileGraphs<'_>,
) -> Result<Profile, String> {
    compile_person_profile_with_env_for_ranking(person, db, gd, k, lib, graphs, false)
}

/// Compiles a real [`PersonRecord`] with an explicit [`FightCompileContext`] (`RC14-5C-21`).
pub fn compile_person_profile_with_ctx(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    k: &Constants,
    lib: &LibraryData,
    graphs: CompileGraphs<'_>,
    ctx: FightCompileContext<'_>,
) -> Result<Profile, String> {
    let k_local = k.clone();
    let caps = person_capabilities(person);
    if caps.contains(&16) && caps.contains(&17) {
        return Err(
            "Capabilities #16 (Vạn Thú Đồng Tâm) and #17 (Thú Hồn Hợp Thể) are mutually exclusive."
                .to_owned(),
        );
    }
    if gd.combat_arts.is_empty() {
        let fallback = minimal_sim_build_json(person, gd);
        return compile_sim_build_json(&k_local, &fallback);
    }
    let bf = person_to_sim_build_full_with_ctx(person, db, gd, graphs, ctx);
    compile_build_json(&k_local, lib, &bf)
}

/// Compiles a real [`PersonRecord`] with an explicit `for_ranking` flag (`RC14-5C-05`, `RC14-5B-06`).
pub(crate) fn compile_person_profile_with_env_for_ranking(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    k: &Constants,
    lib: &LibraryData,
    graphs: CompileGraphs<'_>,
    for_ranking: bool,
) -> Result<Profile, String> {
    compile_person_profile_with_ctx(
        person,
        db,
        gd,
        k,
        lib,
        graphs,
        FightCompileContext {
            situation: for_ranking.then_some("foreseen"),
            for_ranking,
            ..FightCompileContext::default()
        },
    )
}

/// Builds the full v1-faithful `character_build_file` JSON for `person`.
#[must_use]
pub fn person_to_sim_build_full(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Value {
    person_to_sim_build_full_with_ctx(person, db, gd, graphs, FightCompileContext::default())
}

/// Builds the full v1-faithful `character_build_file` JSON with explicit `for_ranking` override
/// (`RC14-5C-05`).
#[must_use]
pub fn person_to_sim_build_full_for_ranking(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    for_ranking: bool,
) -> Value {
    person_to_sim_build_full_with_ctx(
        person,
        db,
        gd,
        graphs,
        FightCompileContext {
            situation: for_ranking.then_some("foreseen"),
            for_ranking,
            ..FightCompileContext::default()
        },
    )
}

/// Builds the full v1-faithful `character_build_file` JSON with explicit [`FightCompileContext`]
/// overrides (`RC14-5C-21`).
#[must_use]
pub fn person_to_sim_build_full_with_ctx(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    compile_ctx: FightCompileContext<'_>,
) -> Value {
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let bundle = compute_full_sheet_bundle(person, db, gd, owned_items, graphs);
    let wc_ref = graphs.way_catalog.or(bundle.owned_wc.as_ref());
    let fallback_cp_cfg;
    let cp_cfg = match graphs.cong_phap_config.or(bundle.cp_cfg_owned.as_ref()) {
        Some(cfg) => cfg,
        None => {
            fallback_cp_cfg = CongPhapConfig::from_game_data(gd);
            &fallback_cp_cfg
        }
    };
    let mut combined_held = bundle.held_effects;
    merge_effects(&mut combined_held, &bundle.way_held_effects);

    assemble_build_file_json(&BuildBundle {
        person,
        db,
        gd,
        sheet: &bundle.sheet,
        owned_items: &bundle.owned_items,
        equipped_ids: &bundle.equipped_ids,
        used_ids: &bundle.used_ids,
        held_effects: &combined_held,
        way_catalog: wc_ref,
        way_state: &bundle.way_state,
        cp_cfg,
        compile_ctx,
        beasts_by_owner: graphs.beasts_by_owner,
    })
}

struct BuildBundle<'a> {
    person: &'a PersonRecord,
    db: &'a WorldDb,
    gd: &'a GameData,
    sheet: &'a StatSheet,
    owned_items: &'a [ItemRecord],
    equipped_ids: &'a [String],
    used_ids: &'a [String],
    held_effects: &'a [String],
    way_catalog: Option<&'a DaoWayCatalog>,
    way_state: &'a WayCharState,
    cp_cfg: &'a CongPhapConfig,
    compile_ctx: FightCompileContext<'a>,
    beasts_by_owner: Option<&'a crate::host_graph_cache::BeastsByOwnerIndex>,
}

fn assemble_build_file_json(b: &BuildBundle<'_>) -> Value {
    let BuildBundle {
        person,
        db,
        gd,
        sheet,
        owned_items,
        equipped_ids,
        used_ids,
        held_effects,
        way_catalog,
        way_state,
        cp_cfg,
        compile_ctx,
        beasts_by_owner,
    } = *b;
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let r = person.realm_index.clamp(0, max_r) as usize;
    let typ_val = gd.combat_library_meta.typical.get(r).map(data_val_to_json);
    if person.is_beast {
        return compile_beast_build_file(person, gd, typ_val.as_ref(), r);
    }
    let stage_m_unscaled = ladder::stage_mult(gd, person.stage);
    let mut layers = vec![0.0; 5];
    if let Some(arr) = typ_val
        .as_ref()
        .and_then(|v| v.get("layers"))
        .and_then(Value::as_array)
    {
        for (i, lv) in arr.iter().enumerate().take(5) {
            layers[i] = lv.as_f64().unwrap_or(0.0);
        }
    }
    layers[0] = 0.0;

    let fp = |k: &str, d: f64| {
        gd.combat_rules
            .fighter_pools
            .get(k)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let fg = |k: &str, d: f64| {
        gd.combat_rules
            .fighter_gear
            .get(k)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let attr_d = |k: &str, d: f64| {
        gd.character_attributes
            .sections
            .get("derived")
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let lc = LinhCan::from_person(person);
    let realm_def = gd.realms.iter().nth(r).map(|(_, _, rm)| rm);
    let per_cc = attr_d("khi_huyet_per_can_cot", 10.0);
    let kh_mult = realm_def.map_or(1.0, |rm| rm.khi_huyet_mult.max(1e-6));
    let ll_base = realm_def.map_or(100.0, |rm| rm.linh_luc_base.max(1e-6));
    let ref_talent = fp("ref_talent", 45.0).max(1.0);
    let ref_tech_pow = fp("ref_tech_power", 1.0).max(0.1);
    let n_min = fp("n_min", 0.25);
    let n_max = fp("n_max", 8.0);
    let body_pool =
        (sheet.effective("can_cot", person) * per_cc * kh_mult * stage_m_unscaled).max(1.0);
    let mut qi_pool = ll_base
        * stage_m_unscaled
        * cong_phap::tech_power_with_gd(
            person,
            &lc,
            cp_cfg,
            sheet.effective("ngo_tinh", person),
            gd,
        );
    if person_capabilities(person).contains(&4) {
        let conv = attr_d("linh_luc_conversion", 0.0) * khi_huyet_max(person, gd, sheet).total;
        let pct_mult = sheet.mult("linh_luc_pct");
        if pct_mult > 0.0 {
            qi_pool += conv / pct_mult;
        }
    }
    let n_body_unscaled =
        (body_pool / (ref_talent * per_cc * kh_mult).max(1.0)).clamp(n_min, n_max);
    let n_qi = (qi_pool / (ll_base * ref_tech_pow).max(1.0)).clamp(n_min, n_max);
    // Compute `n_body_eff`, `unit`, gear L3, ward, and body using UNSCALED `stage_m`/`n_body`
    // before applying NPC `m_way` multiplier (`fighter_compiler.gd:832-847`, `RC505-P1-29`).
    let n_body_eff = n_body_unscaled * sheet.mult("khi_huyet_pct");

    let owned_keys = character_mod_keys(gd);
    let combat_keys: Vec<&str> = owned_keys.iter().map(String::as_str).collect();
    let mut modifiers = Vec::new();
    for (k, v) in sheet.export_non_item_combat_lines(&combat_keys) {
        modifiers.push(json!({"key": k, "value": v}));
    }
    let mut scoped_agg: OrdMap<(String, Vec<String>), f64> = OrdMap::new();
    for m in sheet.scoped_lines() {
        // Keep `ModKind::ItemSideTree` (only raw worn `ModKind::Item` lines are excluded).
        if m.kind != ModKind::Item && combat_keys.contains(&m.stat.as_str()) {
            let key = (m.stat.clone(), m.scope.clone());
            let prev = scoped_agg.get(&key).copied().unwrap_or(0.0);
            scoped_agg.insert(key, prev + m.value);
        }
    }
    for ((st, sc), val) in scoped_agg.iter() {
        if *val == 0.0 {
            continue;
        }
        let mut out = Vec::new();
        chunk_combat_kv(st, *val, &mut out);
        for (ck, cv) in out {
            modifiers.push(json!({"key": ck, "value": cv, "scope": sc}));
        }
    }

    let max_art_slots = gd
        .combat_library_meta
        .constants
        .get("slots_by_realm")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(r))
        .and_then(DataVal::as_i64)
        .unwrap_or(3 + r as i64)
        .max(1) as usize;
    let bonus_slots = sheet.total("bonus_slots").round() as i64;
    let art_cap = (max_art_slots as i64 + bonus_slots).max(1) as usize;
    let mut free_tracker =
        FreeSlotTracker::from_sheet_and_sources(sheet, gd, held_effects, owned_items, used_ids);

    let mut arts = Vec::new();
    let mut art_seen = Vec::new();
    let mut wards = Vec::new();
    let mut named_items = Vec::new();
    let mut tech_layers = serde_json::Map::new();
    let mut tech_effects: Vec<Value> = Vec::new();
    let mut atk_total = 0.0_f64;
    let mut def_w = 0.0_f64;
    let mut def_b = 0.0_f64;

    compile_slotted_techniques(
        person,
        gd,
        &lc,
        &mut TechCompileOut {
            art_cap,
            art_seen: &mut art_seen,
            arts: &mut arts,
            modifiers: &mut modifiers,
            tech_layers: &mut tech_layers,
            tech_effects: &mut tech_effects,
            free_tracker: &mut free_tracker,
        },
    );

    let now_season = resolve_compile_now_season(db, person);
    let mut has_worn_gear = false;
    let mut base_counts: OrdMap<String, usize> = OrdMap::new();
    for iid in equipped_ids {
        if let Some(it) = owned_items.iter().find(|x| &x.id == iid)
            && let Some(bk) = it.base.as_deref().filter(|s| !s.is_empty())
        {
            let prev = base_counts.get(bk).copied().unwrap_or(0);
            base_counts.insert(bk.to_owned(), prev + 1);
        }
    }
    let ctrl_slot_of = sheet.cached_control().map(|c| &c.slot_of);
    let eq_slot_lookup = person.equip_slots.as_ref();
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
        if is_combat_worn_gear(gd, it) {
            has_worn_gear = true;
        }
        let base_id = it.base.as_deref().unwrap_or("");
        let bdef = gd.combat_bases.get_by_key(base_id);
        let roles: &[String] = bdef.map_or(&[], |bd| bd.roles.as_slice());
        let is_body = roles.iter().any(|rl| rl == "body_gear");
        let slot_name = ctrl_slot_of
            .and_then(|m| m.get(iid))
            .or_else(|| eq_slot_lookup.and_then(|m| m.get(iid)))
            .map(String::as_str);
        let (s_atk, s_def) =
            scaled_artifact_numbers(person, gd, sheet, it, slot_name, &base_counts, now_season);
        atk_total += s_atk;
        if is_body {
            def_b += s_def;
        } else {
            def_w += s_def;
        }

        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty()) {
            if let Some(c_it) = gd.combat_items.get_by_key(named) {
                named_items.push(Value::String(named.to_owned()));
                for av in &c_it.arts {
                    if let Some(aid) = av.as_str() {
                        push_lib_art_with_free(
                            &mut ArtPushCtx {
                                gd,
                                cap: art_cap,
                                seen: &mut art_seen,
                                arts: &mut arts,
                                free_tracker: Some(&mut free_tracker),
                            },
                            aid,
                            false,
                            true,
                            None,
                        );
                    }
                }
            }
            continue;
        }
        if let Some(aff_arr) = it.affixes.as_ref().and_then(Value::as_array) {
            for a in aff_arr {
                if let (Some(st), Some(val)) = (
                    a.get("stat").and_then(Value::as_str),
                    a.get("value").and_then(Value::as_f64),
                ) && combat_keys.contains(&st)
                {
                    let mut out = Vec::new();
                    chunk_combat_kv(st, val, &mut out);
                    for (ck, cv) in out {
                        let mut line = json!({"key": ck, "value": cv});
                        if let Some(sc) = a.get("scope").filter(|v| v.is_array()) {
                            line["scope"] = sc.clone();
                        }
                        modifiers.push(line);
                    }
                }
            }
        }
        if let Some(raw_arts) = it.arts.as_ref().and_then(Value::as_array) {
            for rv in raw_arts {
                if let Some(aid) = rv.as_str() {
                    push_lib_art_with_free(
                        &mut ArtPushCtx {
                            gd,
                            cap: art_cap,
                            seen: &mut art_seen,
                            arts: &mut arts,
                            free_tracker: Some(&mut free_tracker),
                        },
                        aid,
                        false,
                        true,
                        None,
                    );
                }
            }
        }
        if let Some(bd) = bdef {
            if roles.iter().any(|rl| rl == "weapon")
                && let Some(ca) = bd.common_art.as_deref()
            {
                let ov = weapon_element_art_override(gd, it, ca);
                push_lib_art_with_free(
                    &mut ArtPushCtx {
                        gd,
                        cap: art_cap,
                        seen: &mut art_seen,
                        arts: &mut arts,
                        free_tracker: Some(&mut free_tracker),
                    },
                    ca,
                    true,
                    true,
                    ov,
                );
            }
            if let Some(r0) = roles.first()
                && (r0 == "body_gear" || r0 == "ward_gear")
                && let Some(cw_obj) = bd.common_ward_obj.as_ref()
            {
                let mut w = data_val_to_json(cw_obj);
                if let Some(obj) = w.as_object_mut() {
                    obj.insert(
                        "source".to_owned(),
                        json!(format!("item {}", it.name.as_deref().unwrap_or(iid))),
                    );
                    obj.insert("own_slot".to_owned(), json!(r0 == "body_gear"));
                }
                wards.push(w);
            }
        }
    }
    append_way_arts(
        way_catalog,
        way_state,
        gd,
        art_cap,
        &mut art_seen,
        &mut arts,
        &mut free_tracker,
    );
    layers[1] = (layers[1] - compute_own_l2(&modifiers, &named_items, gd)).max(0.0);

    let power_base = realm_def
        .map(|rm| rm.power_base)
        .filter(|&v| v > 0.0)
        .unwrap_or_else(|| 10.0 * gmath::pow(4.0, r as f64));
    let unit = (power_base * gmath::sqrt(stage_m_unscaled.max(1e-9))).max(1.0);
    let a_w = def_w / unit;
    let a_b = def_b / unit;
    layers[2] = 100.0 * atk_total / unit;

    let mut w_layers = vec![40.0, 40.0, 20.0, 10.0];
    if let Some(arr) = typ_val
        .as_ref()
        .and_then(|v| v.get("ward"))
        .and_then(|w| w.get("layers"))
        .and_then(Value::as_array)
    {
        for (i, lv) in arr.iter().enumerate().take(4) {
            w_layers[i] = lv.as_f64().unwrap_or(w_layers[i]);
        }
    }
    w_layers[1] = 100.0 * fg("layer_gear_scale", 0.47) * a_w;
    let ws = 100.0 * fg("ward_gear_scale", 0.30) * a_w;
    let ward_block = fg("flesh_block", 4.4) * n_body_eff + fg("gear_block", 12.0) * a_w.min(1.0);

    let mut stage_m = stage_m_unscaled;
    let mut n_body = n_body_unscaled;
    let way_mult = npc_power_mult(person, gd);
    if (way_mult - 1.0).abs() > 1e-9 {
        let m_way = gmath::sqrt(way_mult.max(0.01));
        stage_m *= m_way;
        n_body *= m_way;
    }

    let purity = build_purity_map(person);
    let mut held_effects = held_effects.to_vec();
    strip_body_as_l3_if_worn(has_worn_gear, gd, &mut tech_effects, &mut held_effects);

    let mut inline_effects: Vec<Value> = Vec::new();
    let mut ward_obj = json!({
        "ws_base": ws,
        "we": ws,
        "layers": w_layers,
        "block": ward_block,
    });
    let mut body_opt = (a_b > 0.0).then(|| {
        json!({
            "block": fg("gear_block", 12.0) * a_b,
            "layers": [0.0, 100.0 * fg("layer_gear_scale", 0.47) * a_b, 0.0, 0.0],
        })
    });
    let extras_pure_arena = !compile_ctx.for_ranking
        && person
            .extras
            .get("fight_prep")
            .and_then(|fp| fp.get("pure_arena"))
            .or_else(|| person.extras.get("pure_arena"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
    // `pure_arena` (tournaments) suppresses every consumable like ranking mode, carries the
    // diagram without laying it, and forces `situation = "foreseen"` (`IC-W15-M3-INT-03`, `RC16-5C-13`).
    let pure_arena = compile_ctx.pure_arena || extras_pure_arena;
    let sit_override = compile_ctx
        .prep_preset_override
        .or(compile_ctx.situation)
        .or_else(|| compile_ctx.for_ranking.then_some("foreseen"));
    let (raw_blind, extras_for_ranking, raw_sit) = resolve_fight_mode(person, sit_override);
    let (is_blind, situation) = if pure_arena {
        (false, "foreseen")
    } else {
        (raw_blind, raw_sit)
    };
    let for_ranking = compile_ctx.for_ranking || extras_for_ranking;
    let no_consumables = for_ranking || pure_arena;
    let eff_flags = scan_effect_flags(gd, &held_effects, &tech_effects, owned_items, used_ids);
    let diagram_always = eff_flags.diagram_always
        || person
            .extras
            .get("diagram_always")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    // Capture own-art presence BEFORE appending consumable talismans (`RC14-5C-22`, `fighter_compiler.gd:1000`).
    let had_own_arts = !arts.is_empty();
    if !no_consumables {
        append_slotted_talismans(TalismanCompileCtx {
            person,
            owned_items,
            used_ids,
            gd,
            sheet,
            held_effects: &held_effects,
            w_layers: &w_layers,
            ws_base: ws,
            stage_m,
            art_cap,
            free_talisman_slots: free_tracker.total("talisman"),
            is_blind,
            situation,
            ward_obj: &mut ward_obj,
            body_opt: &mut body_opt,
            arts: &mut arts,
            art_seen: &mut art_seen,
            inline_effects: &mut inline_effects,
        });
    }
    // Typical kit fallback when character has zero own arts (`RC14-5C-22`), filling `art_cap - ord_count`.
    if !had_own_arts
        && let Some(typ_arts) = typ_val
            .as_ref()
            .and_then(|v| v.get("arts"))
            .and_then(Value::as_array)
    {
        let rem_cap = art_cap.saturating_sub(count_ordinary_arts(&arts));
        for ta in typ_arts.iter().take(rem_cap) {
            if let Some(id) = ta.get("id").and_then(Value::as_str)
                && art_seen.iter().any(|s| s == id)
            {
                continue;
            }
            arts.push(ta.clone());
        }
    }
    apply_sheet_convert_tags(&mut arts, sheet, gd);

    let lx = fight_compile_life::LifeEffectsCtx { db, tech_effects: &tech_effects, held_effects: &held_effects };
    let (counts, tags, mut life, meters) =
        build_counts_tags_life_meters(person, gd, sheet, owned_items, used_ids, lx);
    let (mut comps, mut comp_effects) =
        collect_companions_json(person, db, gd, sheet, beasts_by_owner);
    let caps = person_capabilities(person);
    let max_companions = caps.contains(&17).then(|| {
        sim_rules::dao::capability_param_f64(gd, 17, "max_combat_companions", 1.0).max(0.0) as usize
    });
    if let Some(mc) = max_companions
        && comps.len() > mc
    {
        comps.truncate(mc);
        prune_companion_hooks(&comps, &mut comp_effects);
    }
    inline_effects.extend(comp_effects);
    if caps.contains(&16) {
        inline_effects.push(cap16_inline_effect(gd));
    }
    append_combat_belt_pills(
        BeltPillCtx {
            person,
            owned_items,
            gd,
            sheet,
            belt_cap: 1 + free_tracker.total("pill"),
            explicit_belt_pills: compile_ctx.belt_pills,
            is_blind,
            for_ranking: no_consumables || compile_ctx.exclude_belt_pills,
        },
        &mut inline_effects,
    );
    let art_guards = collect_art_guards_json(person);
    let free_slots = free_tracker.to_json();
    let phu_bao = (!no_consumables)
        .then(|| collect_phu_bao_json(person, owned_items, gd, sheet, is_blind))
        .flatten();
    apply_track_c_pre_json(
        TrackCPreCtx {
            person,
            gd,
            eff_flags,
            situation,
            carried_l4_override: compile_ctx.carried_l4_pts,
            for_ranking: no_consumables,
        },
        &mut layers,
        &mut life,
        &mut arts,
    );

    let mut out = json!({
        "name": if person.name.is_empty() { person.id.as_str() } else { person.name.as_str() },
        "realm": r,
        "layers": layers,
        "n_body": n_body,
        "n_qi": n_qi,
        "stage_mult": stage_m,
        "bonus_slots": bonus_slots,
        "ward": ward_obj,
        "modifiers": modifiers,
        "items": named_items,
        "arts": arts,
        "wards": wards,
        "purity": Value::Object(purity),
        "tech_layers": Value::Object(tech_layers),
        "tech_effects": tech_effects,
        "tree_effects": held_effects,
        "tree_lines_on_sheet": true,
        "counts": counts,
        "life": life,
        "companions": comps,
    });
    finalize_build_json_extras(
        &mut out,
        BuildExtras {
            has_worn_gear,
            tags,
            meters,
            inline_effects,
            free_slots,
            phu_bao,
            max_companions,
            art_guards,
        },
    );
    apply_post_build_steps(
        &mut out,
        PostBuildCtx {
            person,
            db,
            gd,
            sheet,
            held_effects: &held_effects,
            tech_effects: &tech_effects,
            r,
            art_cap,
            diagram_always,
            situation,
            is_blind,
            for_ranking,
            pure_arena,
            exclude_belt_pills: compile_ctx.exclude_belt_pills,
            body_opt,
        },
    );
    out
}
