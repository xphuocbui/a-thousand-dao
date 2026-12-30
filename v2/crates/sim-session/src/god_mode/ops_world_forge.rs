//! Creative Forge & Storyteller Rules divine operations (extracted from `ops_world_sects.rs`).

use std::sync::Arc;

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId};
use sim_data::{ItemRecord, NpcTraitsRecord, PersonRecord};
use sim_state::MoneyCause;

use crate::SimHost;
use crate::god_mode::{
    GodModeArgs, display, log_divine_event, mark_item_divine_touched, mark_person_divine_touched,
    parse_living_person, parse_place, place_key,
};
use crate::ticker::helpers_cycles::{
    normalize_storyteller_preset, storyteller_dial_bounds, storyteller_rules_for_preset_with_gd,
};
use crate::worldgen::worldgen_cast_builds::build_tech_def_from_template;

use super::super::{divine_finish, person_loc};

pub(crate) fn op_set_storyteller_rules(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let raw = args.text.or(args.target_id).map(str::trim).unwrap_or("");
    // Support custom dials (`dial:<key>=<val>`) and `bypass_caps=<bool>` without wiping overrides (`RC505-P2-10`).
    if let Some(spec) = raw.strip_prefix("dial:") {
        let Some((k_raw, v_raw)) = spec.split_once('=') else {
            return Err(("invalid_dial", format!("Malformed dial spec '{raw}'.")));
        };
        let key = k_raw.trim();
        let val_s = v_raw.trim();
        let is_bypass = key == "bypass_caps";
        let num_opt = if is_bypass {
            None
        } else {
            let v = val_s
                .parse::<f64>()
                .map_err(|_| ("invalid_dial", format!("Invalid dial value '{val_s}'.")))?;
            if !v.is_finite() {
                return Err(("invalid_dial", "Dial value must be finite.".to_owned()));
            }
            if !matches!(
                key,
                "mortality_mult"
                    | "breakthrough_mult"
                    | "qi_mult"
                    | "war_mult"
                    | "arc_tempo_mult"
                    | "crisis_freq_mult"
                    | "auction_mult"
            ) {
                return Err(("invalid_dial", format!("Unknown storyteller dial '{key}'.")));
            }
            let (lo, hi) = storyteller_dial_bounds(host.game_data.as_deref(), key);
            Some(v.clamp(lo, hi))
        };
        let bypass_val = if is_bypass {
            match val_s {
                "true" | "1" => true,
                "false" | "0" => false,
                _ => return Err(("invalid_dial", "bypass_caps must be true/false.".to_owned())),
            }
        } else {
            false
        };
        let gd_opt = host.game_data.clone();
        let rules = host.db.world.w_storyteller_rules.get_or_insert_with(|| {
            storyteller_rules_for_preset_with_gd(gd_opt.as_deref(), &host.storyteller_preset)
        });
        if is_bypass {
            rules.insert("bypass_caps".to_owned(), Value::Bool(bypass_val));
            host.storyteller_overrides
                .insert(key.to_owned(), bypass_val.to_string());
            if bypass_val {
                host.session.playthrough_mode = "sandbox".to_owned();
                host.session.cheated = true;
            }
        } else if let Some(v) = num_opt {
            rules.insert(key.to_owned(), json!(v));
            host.storyteller_overrides
                .insert(key.to_owned(), format!("{v:.3}"));
        }
        // RC5B-P1-10: custom dial edits switch active preset to `"custom"` (`storyteller_rules.gd:206`).
        rules.insert("preset".to_owned(), Value::String("custom".to_owned()));
        host.storyteller_preset = "custom".to_owned();
        let ov_json: serde_json::Map<String, Value> = host
            .storyteller_overrides
            .iter()
            .map(|(k, v)| (k.clone(), Value::String(v.clone())))
            .collect();
        let ledgers = host
            .db
            .world
            .w_world_ledgers
            .get_or_insert_with(Default::default);
        ledgers.insert(
            "storyteller_preset".to_owned(),
            Value::String("custom".to_owned()),
        );
        ledgers.insert("storyteller_overrides".to_owned(), Value::Object(ov_json));
        let dial_lbl = display::dial_label(key, crate::views::Lang::of(&host.settings.locale));
        return divine_finish(
            host,
            "divine_storyteller_rules",
            Vec::new(),
            format!("Divine decree updated {dial_lbl} to {val_s}."),
            None,
        );
    }
    let Some(preset) = normalize_storyteller_preset(raw) else {
        return Err((
            "invalid_preset",
            format!("Invalid storyteller preset '{raw}'."),
        ));
    };
    let switched = host.storyteller_preset != preset;
    let prev_preset_is_sandbox = host.storyteller_preset == "sandbox";
    let prev_bypass = host
        .db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("bypass_caps"))
        .and_then(Value::as_bool);
    host.storyteller_preset = preset.to_owned();
    if switched {
        host.storyteller_overrides.clear();
    }
    let mut rules = storyteller_rules_for_preset_with_gd(host.game_data.as_deref(), preset);
    if !switched {
        for (k, v) in &host.storyteller_overrides {
            if k == "bypass_caps" {
                rules.insert(k.clone(), Value::Bool(v == "true"));
            } else if let Ok(n) = v.parse::<f64>() {
                rules.insert(k.clone(), json!(n));
            }
        }
    }
    if switched
        && preset != "sandbox"
        && !prev_preset_is_sandbox
        && let Some(b) = prev_bypass
    {
        // RC15-5B-21: switching named presets never silently drops an active `bypass_caps`.
        rules.insert("bypass_caps".to_owned(), Value::Bool(b));
        if b {
            // Kept as an override too, so re-applying the same preset or a reload rebuilds it.
            host.storyteller_overrides
                .insert("bypass_caps".to_owned(), "true".to_owned());
        }
    }
    if preset == "sandbox" {
        host.session.playthrough_mode = "sandbox".to_owned();
        host.session.cheated = true;
    }
    host.db.world.w_storyteller_rules = Some(rules);
    let ledgers = host
        .db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    ledgers.insert(
        "storyteller_preset".to_owned(),
        Value::String(preset.to_owned()),
    );
    if switched {
        let kept: serde_json::Map<String, Value> = host
            .storyteller_overrides
            .iter()
            .map(|(k, v)| (k.clone(), Value::String(v.clone())))
            .collect();
        ledgers.insert("storyteller_overrides".to_owned(), Value::Object(kept));
    }
    let preset_lbl = display::preset_label(preset, crate::views::Lang::of(&host.settings.locale));
    divine_finish(
        host,
        "divine_storyteller_rules",
        Vec::new(),
        format!("Divine decree shifted world rhythm to {preset_lbl}."),
        None,
    )
}

pub(crate) fn op_create_cultivator(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.secondary_id.or(args.target_id))?;
    let created_count = host
        .db
        .people
        .iter()
        .filter(|(_, p)| p.extras.get("god_created").and_then(Value::as_bool) == Some(true))
        .count();
    if created_count >= 32 {
        return Err((
            "god_created_cap",
            "Maximum of 32 god-created cultivators reached.".to_owned(),
        ));
    }
    let name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Heaven-Born Wanderer");
    let raw_pid = host.db.alloc_id("people");
    let Some(pid) = PersonId::from_u32(raw_pid) else {
        return Err(("alloc_failed", "Person ID allocation failed.".to_owned()));
    };
    let max_realm = host
        .game_data
        .as_deref()
        .map_or(4_i64, |gd| gd.realms.len().saturating_sub(1) as i64);
    let realm = args
        .amount
        .map_or(0_i64, |r| (r.floor() as i64).clamp(0, max_realm));
    let lvl = host
        .game_data
        .as_deref()
        .map_or((realm * 3 + 1).max(1), |gd| {
            sim_rules::cultivation::ladder::stage_first_level(gd, realm, 0)
        });
    let mut rng = sim_core::GodotPcg32::keyed(host.seed, &format!("god_create:{pid}"));
    // RC14-5B-18: realm-appropriate age instead of hardcoded 18.0 for high realms.
    let age = match realm {
        0 => 18.0 + f64::from(rng.rand_bounded(12)),
        1 => 35.0 + f64::from(rng.rand_bounded(25)),
        2 => 80.0 + f64::from(rng.rand_bounded(50)),
        3 => 180.0 + f64::from(rng.rand_bounded(100)),
        _ => 380.0 + f64::from(rng.rand_bounded(150)),
    };
    let tp = host
        .game_data
        .as_deref()
        .map(|gd| crate::worldgen::worldgen_cast_builds::roll_thien_phu_6(gd, &mut rng));
    let els = ["kim", "moc", "thuy", "hoa", "tho"];
    let param_el = args
        .params
        .and_then(|m| m.get("element"))
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| els.contains(&s.as_str()));
    let el_count = 1 + (rng.rand_bounded(3) as usize);
    let mut el_map = serde_json::Map::new();
    let start_i = param_el
        .as_deref()
        .and_then(|e| els.iter().position(|&x| x == e))
        .unwrap_or_else(|| rng.rand_bounded(5) as usize);
    let primary_el = els[start_i];
    for k in 0..el_count {
        let el = els[(start_i + k) % 5];
        let purity = if k == 0 {
            55.0 + f64::from(rng.rand_bounded(35))
        } else {
            25.0 + f64::from(rng.rand_bounded(35))
        };
        el_map.insert(el.to_owned(), json!(purity));
    }
    let female_chance = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            gd.world_generation
                .sections
                .get("people")
                .and_then(|p| p.get("female_chance"))
        })
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(0.4);
    let gender = match args
        .params
        .and_then(|m| m.get("gender"))
        .map(|s| s.trim().to_ascii_lowercase())
        .as_deref()
    {
        Some("female" | "f") => "female",
        Some("male" | "m") => "male",
        _ => {
            if f64::from(rng.randf()) < female_chance {
                "female"
            } else {
                "male"
            }
        }
    };
    let mut nt = NpcTraitsRecord::default();
    if let Some(tid) = args
        .params
        .and_then(|m| m.get("trait_id").or_else(|| m.get("trait")))
        .map(String::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.starts_with("__"))
    {
        nt.personality.push(tid.to_owned());
    } else if let Some(gd) = host.game_data.as_deref() {
        let pers: Vec<&str> = gd
            .traits
            .iter()
            .filter(|(_, _, t)| t.category == "personality")
            .map(|(_, _, t)| t.id.as_str())
            .collect();
        if !pers.is_empty() {
            let pick = pers[rng.rand_bounded(pers.len() as u32) as usize];
            nt.personality.push(pick.to_owned());
        }
    }
    let purse = args
        .params
        .and_then(|m| m.get("purse"))
        .and_then(|s| s.trim().parse::<f64>().ok())
        .filter(|v| v.is_finite() && *v >= 0.0)
        .map(|v| v.clamp(0.0, 1_000_000.0))
        .unwrap_or_else(|| {
            host.game_data.as_deref().map_or(50.0, |gd| {
                crate::worldgen::worldgen_cast_builds::starter_purse_for_realm(gd, realm, &mut rng)
            })
        });
    let param_sect = args
        .params
        .and_then(|m| m.get("sect_id").or_else(|| m.get("sect")))
        .map(String::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .filter(|&sid| {
            host.db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        });
    let total_pts = host.game_data.as_deref().map_or((realm * 4).max(0), |gd| {
        sim_rules::cultivation::ladder::points_total(gd, lvl)
    });
    let pk = place_key(lid);
    let mut rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        age,
        born_year: Some(i64::from(host.year) - (age as i64)),
        gender: Some(gender.to_owned()),
        birth_mode: Some("god_created".to_owned()),
        realm_index: realm,
        stage: 0,
        level: lvl,
        level_peak: lvl,
        tree_points: Some(total_pts),
        vitality: 1.0,
        linh_can: Some(json!({"elements": Value::Object(el_map), "variants": {}, "road": {}})),
        thien_phu: tp,
        npc_traits: Some(nt),
        location_id: Some(pk.clone()),
        home_id: Some(pk.clone()),
        ..PersonRecord::default()
    };
    if let Some(gd) = host.game_data.as_deref()
        && let Some((_, _, tpl)) = gd
            .items_cong_phap
            .templates
            .iter()
            .find(|(_, _, t)| t.tech_kind == "main" && i64::from(t.tier) <= realm)
            .or_else(|| gd.items_cong_phap.templates.iter().next())
    {
        let tid = tpl.id.clone();
        let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
        rec.main_tech = Some(tid.clone());
        rec.techniques.insert(
            tid.clone(),
            sim_data::records_entities::PersonTechRecord {
                id: Some(tid),
                level: Some(1),
                layer: Some(1),
                mastery: Some(0.0),
                seal_seasons: Some(0),
                source: Some("god_mode".to_owned()),
                def: Some(def),
                ..sim_data::records_entities::PersonTechRecord::default()
            },
        );
    }
    rec.extras
        .insert("god_created".to_owned(), Value::Bool(true));
    rec.extras
        .insert("divine_touched".to_owned(), Value::Bool(true));
    host.db.upsert_person(pid, rec);
    let _ = host.db.ledger.mint(
        &sim_state::Holder::Npc(pid),
        purse,
        &MoneyCause::Custom("god_mode".to_owned()),
    );
    let _ = host.db.set_person_location(pid, Some(lid));
    if let Some(sid) = param_sect {
        let _ = host.db.set_person_sect(pid, Some(sid));
        if let Some(p) = host.db.people.get_mut(pid) {
            p.sect_rank = Some("ngoai_mon".to_owned());
        }
        if let Some(s) = host.db.sects.get_mut(sid)
            && !s.members.iter().any(|m| m == &pid.to_string())
        {
            s.members.push(pid.to_string());
        }
    }
    // RC14-5B-18: hydrate realm-appropriate starter gear and full Dao Do build.
    if let Some(gd) = host.game_data.clone() {
        if let Some(iid) = ItemId::from_u32(host.db.alloc_id("items")) {
            let t_mult: f64 = [1.0, 2.5, 6.0, 15.0, 40.0][(realm as usize).min(4)];
            let mut gear = ItemRecord {
                id: iid.to_string(),
                template_id: Some("sword".to_owned()),
                name: Some(format!("{name}'s Blade")),
                kind: Some("artifact".to_owned()),
                base: Some("sword".to_owned()),
                element: Some(primary_el.to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                tier: Some(realm),
                grade: Some(1),
                rarity: Some(1),
                attack: Some((14.0 * t_mult).round()),
                value: Some((120.0 * t_mult).round()),
                v_q0: Some((120.0 * t_mult).round()),
                ..ItemRecord::default()
            };
            gear.extras
                .insert("divine_touched".to_owned(), Value::Bool(true));
            host.db.upsert_item(iid, gear);
            let anchor_abs = crate::god_mode::abs_season(host);
            if let Some(p) = host.db.people.get_mut(pid) {
                p.equipped = Some(json!([iid.to_string()]));
                let slots = p.equip_slots.get_or_insert_with(Default::default);
                slots.insert(iid.to_string(), "weapon".to_owned());
                if realm >= 2 {
                    p.natal_item_id = Some(iid.to_string());
                    p.natal_seasons = Some(0.0);
                    p.natal_base_seasons = Some((realm * 40).max(20));
                    p.natal_anchor_season = Some(anchor_abs);
                }
            }
        }
        let cache = std::sync::Arc::clone(&host.graph_cache);
        if let Some(g) = cache.dao_graph() {
            let gb_opt = if let Some(bc) = cache.build_gen() {
                sim_world::build_gen::generator::generate_npc_build_cached(
                    &host.db,
                    pid,
                    sim_world::build_gen::BuildGenEnv {
                        graph: g,
                        gd: &gd,
                        cache: bc,
                    },
                    total_pts.max(0) as u32,
                    400,
                    &mut rng,
                )
            } else {
                sim_world::build_gen::generator::generate_npc_build(
                    &host.db,
                    pid,
                    g,
                    &gd,
                    total_pts.max(0) as u32,
                    400,
                    &mut rng,
                )
            };
            if let Some(gb) = gb_opt
                && let Some(p) = host.db.people.get_mut(pid)
            {
                let mut spent = 0_i64;
                for nid in gb.plan.opened {
                    if !p.tree_nodes.contains(&nid) {
                        p.tree_nodes.push(nid);
                        if !g.start_of.contains_key(&nid) {
                            spent += 1;
                        }
                    }
                }
                p.tree_points = Some((total_pts - spent).max(0));
                if !gb.picked_masteries.is_empty() {
                    let mut cm = serde_json::Map::new();
                    for (cid, mid) in gb.picked_masteries.iter() {
                        cm.insert(cid.to_string(), Value::String(mid.clone()));
                    }
                    p.dao_do_masteries = Some(Value::Object(cm));
                }
            }
            let _ = sim_world::build_gen::generator::refresh_power_with_graph(
                &mut host.db,
                pid,
                g,
                &gd,
            );
        } else {
            let _ = sim_world::build_gen::generator::refresh_power(&mut host.db, pid, &gd);
        }
    }
    host.db.mark_hook_dirty(pid);
    crate::god_mode::auto_pin_actor(host, "person", &pid.to_string());
    let pl_name = display::place_label(&host.db, lid);
    divine_finish(
        host,
        "divine_create_cultivator",
        vec![pid.to_string()],
        format!("Divine decree birthed cultivator {name} at {pl_name}."),
        Some(pk),
    )
}

pub(crate) fn op_drop_relic_lure(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.target_id)?;
    let name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Fallen Heaven Relic");
    let raw_iid = host.db.alloc_id("items");
    let Some(iid) = ItemId::from_u32(raw_iid) else {
        return Err(("alloc_failed", "Item ID allocation failed.".to_owned()));
    };
    let relic_el = args
        .params
        .and_then(|m| m.get("element"))
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && !s.starts_with("__"));
    let mut rec = ItemRecord {
        id: iid.to_string(),
        name: Some(name.to_owned()),
        kind: Some("artifact".to_owned()),
        owner_id: None,
        element: relic_el,
        tier: Some(args.amount.map_or(3, |t| (t.floor() as i64).clamp(1, 5))),
        grade: Some(2),
        unique: Some(true),
        qty: Some(1.0),
        value: Some(1_500.0),
        ..ItemRecord::default()
    };
    rec.lost = Some(true);
    rec.extras
        .insert("place_id".to_owned(), Value::String(place_key(lid)));
    rec.extras
        .insert("relic_lure".to_owned(), Value::Bool(true));
    host.db.upsert_item(iid, rec);
    mark_item_divine_touched(host, iid);
    host.db
        .world
        .w_meta
        .get_or_insert_with(Default::default)
        .insert("has_relic_lure".to_owned(), Value::Bool(true));
    let pk = place_key(lid);
    let pl_name = display::place_label(&host.db, lid);
    divine_finish(
        host,
        "divine_relic_lure",
        Vec::new(),
        format!("A radiant relic '{name}' descended upon {pl_name}."),
        Some(pk),
    )
}

pub(crate) fn op_bless_bloodline(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    use sim_story::agency::dao_lineages::{
        KIND_BLOOD, MAX_LINEAGES, RegisterLineageReq, add_renown, enforce_cap, ensure_store,
        register_lineage, set_blessed,
    };

    let pid = parse_living_person(host, args.target_id)?;
    let custom_name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("");
    let existing_lid = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.dao_lineage_id.clone())
        .filter(|id| {
            !id.is_empty() && ensure_store(&mut host.db).is_some_and(|m| m.contains_key(id))
        });

    let lineage_id = if let Some(lid) = existing_lid {
        let _ = set_blessed(&mut host.db, &lid, true);
        if let Some(pts) = args.amount.filter(|a| a.is_finite() && *a > 0.0) {
            let _ = add_renown(&mut host.db, &lid, pts.clamp(0.0, 250.0));
        }
        if !custom_name.is_empty()
            && let Some(lin) = ensure_store(&mut host.db)
                .and_then(|m| m.get_mut(&lid))
                .and_then(Value::as_object_mut)
        {
            lin.insert("name".to_owned(), Value::String(custom_name.to_owned()));
        }
        lid
    } else {
        if ensure_store(&mut host.db).is_some_and(|m| m.len() >= MAX_LINEAGES) {
            let _ = enforce_cap(&mut host.db, MAX_LINEAGES.saturating_sub(1));
            if ensure_store(&mut host.db).is_some_and(|m| m.len() >= MAX_LINEAGES) {
                return Err((
                    "dao_lineage_cap_exceeded",
                    format!("Dao lineage cap ({MAX_LINEAGES}) reached with no evictable lineage."),
                ));
            }
        }
        let sect_s = host
            .db
            .people
            .get(pid)
            .and_then(|p| p.sect_id.clone())
            .unwrap_or_default();
        let initial_points = args
            .amount
            .filter(|a| a.is_finite())
            .map_or(0.0, |a| a.clamp(0.0, 250.0));
        let Some(created) = register_lineage(
            &mut host.db,
            &RegisterLineageReq {
                founder_id: pid,
                kind: KIND_BLOOD,
                lineage_name: custom_name,
                founded_year: host.year,
                sect_id: &sect_s,
                initial_points,
                emit_event: false,
                season: host.season,
            },
        ) else {
            return Err((
                "dao_lineage_cap_exceeded",
                format!("Failed to register bloodline for {pid}."),
            ));
        };
        let cid = created
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if cid.is_empty() {
            return Err((
                "dao_lineage_cap_exceeded",
                format!("Failed to register bloodline for {pid}."),
            ));
        }
        let _ = set_blessed(&mut host.db, &cid, true);
        cid
    };

    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.shift_remove("blessed_bloodline");
    }
    let disp_name = ensure_store(&mut host.db)
        .and_then(|m| m.get(&lineage_id))
        .and_then(|v| v.get("name"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(if custom_name.is_empty() {
            "Blessed Lineage"
        } else {
            custom_name
        })
        .to_owned();
    mark_person_divine_touched(host, pid);
    let loc = person_loc(host, pid);
    let p_name = display::person_label(&host.db, pid);
    log_divine_event(
        host,
        "divine_bless_bloodline",
        vec![pid.to_string()],
        format!("Divine decree blessed the bloodline '{disp_name}' of {p_name}."),
        loc,
    );
    Ok(format!("Blessed bloodline '{disp_name}' for {p_name}."))
}
