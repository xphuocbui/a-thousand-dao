//! Region clue search (`RC14-5A-33`) and ancient `npc_ruin` / dynamic-ages scavenging
//! (`RC14-5A-35`) split from `world_misc_travel.rs` and `world_misc_ops.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{GodotPcg32, ItemId, PersonId, fnv1a_64_str, gmath};
use sim_data::{DataVal, ItemRecord};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_place_id,
    push_story_event,
};
use crate::views::fight::{CompileGraphs, build_full_sheet};

use super::super::world_misc_auction::{SimpleItemSpec, grant_simple_item};

/// Searches the current region using active clues (`discovery.gd:235-320`, `RC14-5A-33`):
/// spends `1.0` season, rolls Formula F detection with `than_thuc`, `travel_speed_pct`, and
/// `co_duyen_pct`, reveals discovered hidden places/secrets, and auto-debunks exhausted false leads.
pub(in crate::actions::world_misc) fn op_search_impl(
    pid: PersonId,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let region_id = parse_place_id(&loc)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.region_id.clone())
        .unwrap_or_default();
    let mut found_next = ctx
        .session
        .knowledge
        .get("found")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let mut clues_next = ctx
        .session
        .knowledge
        .get("clues")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let matching_indices: Vec<usize> = clues_next
        .iter()
        .enumerate()
        .filter_map(|(idx, clue)| {
            if clue.get("debunked").and_then(Value::as_bool) == Some(true) {
                return None;
            }
            let slot = clue
                .get("slot")
                .or_else(|| clue.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if !slot.is_empty() && found_next.contains_key(slot) {
                return None;
            }
            let clue_reg = clue.get("region").and_then(Value::as_str).unwrap_or("");
            let reg_ok = if !clue_reg.is_empty() && !region_id.is_empty() {
                clue_reg == region_id
            } else {
                clue.get("place_id")
                    .and_then(Value::as_str)
                    .is_none_or(|p| p.is_empty() || p == loc)
            };
            reg_ok.then_some(idx)
        })
        .collect();
    if matching_indices.is_empty() {
        return err(
            "no_searchable_clues",
            "You hold no active searchable clues in this region.",
        );
    }
    let (ds, speed_f, co_duyen_pct) = match (ctx.game_data, ctx.db.people.get(pid)) {
        (Some(gd), Some(p)) => {
            let sheet = build_full_sheet(
                p,
                ctx.db,
                gd,
                CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..CompileGraphs::default()
                },
            );
            let ds = sim_rules::character::rules::than_thuc(p, gd, &sheet)
                .total
                .max(0.0);
            let f_min = gd
                .travel_rules
                .config
                .get("travel_speed_floor")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.25);
            let f = (1.0 + sheet.total("travel_speed_pct") / 100.0).max(f_min);
            (ds, f, sheet.total("co_duyen_pct").max(0.0))
        }
        _ => (50.0, 1.0, 0.0),
    };
    let get_f =
        |v: Option<&DataVal>, k: &str, fb: f64| v.and_then(|m| m.get(k)?.as_f64()).unwrap_or(fb);
    let tr = ctx.game_data.map(|gd| &gd.travel_rules.config);
    let sc = tr.and_then(|c| c.get("search"));
    let cd = ctx
        .game_data
        .and_then(|gd| gd.character_edges.sections.get("co_duyen"));
    let disc = ctx
        .game_data
        .and_then(|gd| gd.session_actions.sections.get("discovery"));
    let v_wild = tr
        .and_then(|c| c.get("speed")?.get("wilderness")?.as_f64())
        .unwrap_or(18.0);
    let r_k = get_f(sc, "r_k", 4.4);
    let r_max = sc.and_then(|m| m.get("r_max")?.as_i64()).unwrap_or(36);
    let sense_ref = get_f(sc, "sense_ref", 135.0).max(1.0);
    let rumour_share = get_f(sc, "rumour_area_share", 0.2);
    let slip_area = get_f(sc, "jade_slip_area", 400.0);
    let disc_scale = get_f(cd, "discovery_scale", 0.5);
    let disc_max = get_f(cd, "discovery_mult_max", 2.0);
    let disc_cap = get_f(cd, "detect_chance_cap", 0.99);
    let min_cov = get_f(disc, "min_coverage_per_search", 0.40);
    let max_cov = get_f(disc, "max_coverage_per_search", 0.54);
    let debunk_thresh = get_f(disc, "debunk_coverage_threshold", 0.85);
    let sight_r = (gmath::round(r_k * (ds / sense_ref).sqrt()) as i64).clamp(0, r_max);
    let m_disc = (1.0 + disc_scale * co_duyen_pct / 100.0).clamp(1.0, disc_max);
    let region_tiles = region_id
        .parse::<sim_core::RegionId>()
        .ok()
        .and_then(|rid| ctx.db.regions.get(rid))
        .map_or(400.0, |r| {
            ((r.places.len().max(1) as f64) * 30.0).max(100.0)
        });
    let comp_guard = crate::ticker::helpers::vendetta_escort::companion_travel_guard(ctx.db, pid);
    let (mut revealed_places, mut found_slots, mut debunked_ids) =
        (Vec::new(), Vec::new(), Vec::new());

    for idx in matching_indices {
        let Some(clue_obj) = clues_next.get_mut(idx).and_then(Value::as_object_mut) else {
            continue;
        };
        let slot = clue_obj
            .get("slot")
            .or_else(|| clue_obj.get("id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let clue_id = clue_obj
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map_or_else(|| format!("{slot}|{region_id}"), str::to_owned);
        let roll_opt = ctx
            .db
            .world
            .w_meta
            .as_ref()
            .and_then(|m| m.get("ledger")?.get(&slot))
            .cloned();
        let roll_place_id = roll_opt
            .as_ref()
            .and_then(|r| r.get("place_id")?.as_str())
            .or_else(|| clue_obj.get("place_id").and_then(Value::as_str))
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let mut is_false = clue_obj
            .get("false")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if !is_false
            && !region_id.is_empty()
            && let Some(true_reg) = roll_place_id
                .as_deref()
                .and_then(parse_place_id)
                .and_then(|rlid| ctx.db.places.get(rlid))
                .and_then(|pl| pl.region_id.as_deref())
            && !true_reg.is_empty()
            && true_reg != region_id
        {
            is_false = true;
            clue_obj.insert("false".to_owned(), Value::Bool(true));
        }
        let h = roll_place_id
            .as_deref()
            .and_then(parse_place_id)
            .and_then(|lid| ctx.db.places.get(lid))
            .and_then(|pl| pl.extras.get("hidden_h")?.as_f64())
            .or_else(|| roll_opt.as_ref().and_then(|r| r.get("hidden_h")?.as_f64()))
            .or_else(|| clue_obj.get("hidden_h").and_then(Value::as_f64))
            .unwrap_or(300.0)
            .max(0.0);
        let p_det = ds / (ds + h).max(0.0001);
        let p_det_base = if m_disc <= 1.0 {
            p_det
        } else {
            (p_det * m_disc).min(p_det.max(disc_cap))
        };
        let p_det_eff = crate::ticker::helpers::vendetta_escort::apply_scout_rumor_bonus(
            p_det_base,
            &comp_guard,
            disc_cap,
        );
        let c_kind = clue_obj
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or("rumour");
        let qual = clue_obj
            .get("quality")
            .and_then(Value::as_f64)
            .unwrap_or(1.0)
            .clamp(0.1, 1.0);
        let shown = if c_kind == "map" {
            1.0
        } else {
            let area = if c_kind == "jade_slip" {
                slip_area
            } else {
                (region_tiles * rumour_share).max(1.0)
            };
            let exponent = -qual * (v_wild * speed_f / 1.5) * (2 * sight_r + 1) as f64 * p_det_eff
                / area.max(1.0);
            1.0 - gmath::exp(exponent)
        };
        clue_obj.insert("shown_conditional".to_owned(), Value::Bool(true));
        clue_obj.insert("searched".to_owned(), Value::Bool(true));
        if f64::from(ctx.rng.randf()) < (if is_false { 0.0 } else { shown }) {
            if !slot.is_empty() {
                found_next.insert(
                    slot.clone(),
                    json!({ "year": ctx.year, "how": "search", "slot": slot }),
                );
                found_slots.push(slot);
            }
            if let Some(rpid) = roll_place_id {
                revealed_places.push(rpid);
            }
        } else {
            let done_n = clue_obj
                .get("searches_done")
                .and_then(Value::as_i64)
                .unwrap_or(0)
                + 1;
            let prev_cov = clue_obj
                .get("cumulative_coverage")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .clamp(0.0, 1.0);
            let h_u = ((fnv1a_64_str(&format!("disc_cov:{clue_id}|{slot}|{region_id}")) & 0xFFFF)
                as f64)
                / 65535.0;
            let step_cov = shown
                .max(min_cov + (max_cov - min_cov) * h_u)
                .clamp(0.0, 1.0);
            let new_cov =
                gmath::round((1.0 - (1.0 - prev_cov) * (1.0 - step_cov)) * 10_000.0) / 10_000.0;
            clue_obj.insert("searches_done".to_owned(), json!(done_n));
            clue_obj.insert("cumulative_coverage".to_owned(), json!(new_cov));
            if is_false && new_cov + 1e-9 >= debunk_thresh {
                clue_obj.insert("debunked".to_owned(), Value::Bool(true));
                clue_obj.insert(
                    "debunked_reason".to_owned(),
                    Value::String("exhausted_search".to_owned()),
                );
                debunked_ids.push(clue_id);
            }
        }
    }

    ctx.session
        .knowledge
        .insert("clues".to_owned(), Value::Array(clues_next));
    ctx.session
        .knowledge
        .insert("found".to_owned(), Value::Object(found_next));
    let p_str = pid.to_string();
    crate::ticker::helpers::mark_person_visited_and_known(ctx.db, ctx.session, pid, &loc);
    for rpid in &revealed_places {
        if let Some(lid) = parse_place_id(rpid)
            && let Some(pl) = ctx.db.places.get_mut(lid)
        {
            pl.hidden = Some(false);
            let mut fb = pl
                .extras
                .get("found_by")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if !fb.iter().any(|v| v.as_str() == Some(p_str.as_str())) {
                fb.push(Value::String(p_str.clone()));
            }
            pl.extras.insert("found_by".to_owned(), Value::Array(fb));
        }
        let mut known_places = ctx
            .session
            .knowledge
            .get("places")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if !known_places
            .iter()
            .any(|v| v.as_str() == Some(rpid.as_str()))
        {
            known_places.push(Value::String(rpid.clone()));
        }
        ctx.session
            .knowledge
            .insert("places".to_owned(), Value::Array(known_places));
    }
    if !found_slots.is_empty() {
        if let Some(ledgers) = ctx.db.world.w_world_ledgers.as_mut() {
            for bucket in ["hidden_slots", "tile_secrets"] {
                if let Some(Value::Array(arr)) = ledgers.get_mut(&bucket.to_owned()) {
                    for entry in arr.iter_mut() {
                        let s = entry.get("slot").and_then(Value::as_str).unwrap_or("");
                        if found_slots.iter().any(|fs| fs == s)
                            && let Some(o) = entry.as_object_mut()
                        {
                            o.insert("discovered".to_owned(), Value::Bool(true));
                        }
                    }
                }
            }
        }
        for slot in &found_slots {
            let _ = crate::codex_discovery::record_codex_discovery(
                ctx.session,
                ctx.db,
                "secrets",
                slot,
                "known",
            );
            push_story_event(
                ctx,
                "discovery",
                Some(slot),
                format!("Discovered hidden secret '{slot}' while searching."),
                true,
                vec![Value::String(p_str.clone())],
                revealed_places
                    .iter()
                    .map(|p| Value::String(p.clone()))
                    .collect(),
            );
        }
        if let Some(first_pl) = revealed_places.first() {
            let _ = sim_story::quests::stages::on_arrive_place(ctx.db, pid, first_pl);
        }
    }
    if (!found_slots.is_empty() || !revealed_places.is_empty())
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        // RC16-5A-31: signal `host_commands.rs` to fire live `"on_discover"` story hook.
        p.extras
            .insert("pending_discover_hook".to_owned(), Value::Bool(true));
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "search",
        format!(
            "searched region (found={}, debunked={})",
            found_slots.len(),
            debunked_ids.len()
        ),
    )
}

/// Scavenges an ancient `npc_ruin` abode's one-time `ruin_cache` (`cave_abode.gd:1150-1226`,
/// `RC14-5A-35`), or delegates conserved dynamic-ages ledger ruins to `resolve_ruin_delve`.
pub(in crate::actions::world_misc) fn op_scavenge_ruin_impl(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let player_loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let target_s = target_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(player_loc.as_str())
        .to_owned();
    let Some(lid) = parse_place_id(&target_s) else {
        return err("not_at_ruin", "not_at_ruin");
    };
    if player_loc != target_s {
        return err(
            "not_at_ruin",
            "You must be at the ancient ruin to scavenge it.",
        );
    }
    let abs_s = ctx.abs_season();
    let Some(pl_snap) = ctx.db.places.get(lid).cloned() else {
        return err("not_at_ruin", "not_at_ruin");
    };
    let is_npc_ruin = pl_snap
        .extras
        .get("npc_ruin")
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || pl_snap
            .qi
            .as_ref()
            .and_then(|q| q.get("abode")?.get("npc_ruin")?.as_bool())
            .unwrap_or(false);
    if is_npc_ruin {
        let Some(mut cache) = pl_snap
            .extras
            .get("ruin_cache")
            .and_then(Value::as_object)
            .cloned()
        else {
            return err("empty_ruin", "Nothing of value remains in this ruin.");
        };
        if cache.get("scavenged").and_then(Value::as_bool) == Some(true) {
            return err(
                "already_scavenged",
                "This ancient abode has already been scavenged.",
            );
        }
        let next_season = match check_season_budget(ctx, pid, 0.5) {
            Ok(s) => s,
            Err(r) => return *r,
        };
        let ruin_s = pl_snap
            .extras
            .get("ruin_season")
            .or_else(|| cache.get("ruin_season"))
            .and_then(Value::as_i64)
            .unwrap_or(abs_s);
        let elapsed_years = ((abs_s - ruin_s).max(0) as f64) * 0.25;
        let orig_realm = cache
            .get("original_realm_index")
            .or_else(|| cache.get("realm_index"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .clamp(0, 4);
        let dom_el = cache
            .get("dominant_element")
            .and_then(Value::as_str)
            .unwrap_or("moc")
            .to_owned();
        let mut r_rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "scavenge_ruin:{target_s}:{pid}:{abs_s}"
        )));
        let p_str = pid.to_string();
        let mut items_gained = 0_usize;
        let mut aged_herbs = cache
            .get("aged_herbs")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if aged_herbs.is_empty() {
            let h_id = ctx
                .game_data
                .and_then(|gd| {
                    gd.items_herbs
                        .herbs
                        .iter()
                        .find(|(_, _, h)| h.element == dom_el)
                        .or_else(|| gd.items_herbs.herbs.iter().next())
                        .map(|(_, k, _)| k.to_owned())
                })
                .unwrap_or_else(|| "ngung_khi_thao".to_owned());
            aged_herbs
                .push(json!({"herb_id": h_id, "base_age": 25.0 + (orig_realm as f64) * 10.0}));
        }
        for raw_h in &aged_herbs {
            let hid = raw_h
                .get("herb_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("ngung_khi_thao");
            let age_y = (raw_h
                .get("base_age")
                .and_then(Value::as_f64)
                .unwrap_or(25.0)
                + elapsed_years)
                .min(300.0);
            let hdef = ctx
                .game_data
                .and_then(|gd| gd.items_herbs.herbs.get_by_key(hid));
            let val = ctx
                .game_data
                .and_then(|gd| sim_rules::crafting::herbs::herb_value_gd(gd, hid, age_y))
                .unwrap_or_else(|| hdef.map_or(15.0, |h| h.base_value.max(1.0)));
            if let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) {
                let mut ex = sim_core::OrdMap::new();
                ex.insert(
                    "source".to_owned(),
                    Value::String("ancient_ruin".to_owned()),
                );
                ctx.db.upsert_item(
                    iid,
                    ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(hid.to_owned()),
                        name: Some(hdef.map_or_else(|| hid.to_owned(), |h| h.name.clone())),
                        kind: Some("herb".to_owned()),
                        owner_id: Some(p_str.clone()),
                        qty: Some(1.0),
                        age: Some(age_y),
                        value: Some(val.max(1.0)),
                        rarity: Some(hdef.map_or(1, |h| i64::from(h.rarity.max(1)))),
                        element: hdef
                            .filter(|h| !h.element.is_empty())
                            .map(|h| h.element.clone()),
                        extras: ex,
                        ..ItemRecord::default()
                    },
                );
                items_gained += 1;
                let _ = crate::codex_discovery::record_codex_discovery(
                    ctx.session,
                    ctx.db,
                    "herbs",
                    hid,
                    "known",
                );
            }
        }
        let mut tu_vi_gained = 0.0_f64;
        if let Some(note) = cache.get("relic_note").and_then(Value::as_object) {
            tu_vi_gained = note
                .get("tu_vi_bonus")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            if tu_vi_gained > 0.0
                && let Some(p) = ctx.db.people.get_mut(pid)
            {
                // RC15-5A-29: the shared step plan applies level-ups, bottlenecks and tree points.
                if let Some(gd) = ctx.game_data {
                    let _ = crate::actions::turn_cult::apply_tu_vi_gain(p, gd, tu_vi_gained);
                } else {
                    p.tu_vi += tu_vi_gained;
                }
            }
            if note
                .get("has_material_relic")
                .and_then(Value::as_bool)
                .unwrap_or(false)
            {
                let rel_r = ((orig_realm + 1).clamp(2, 5)) as u32;
                let (mid, mname, mval, mrar, mel) = ctx
                    .game_data
                    .map(|gd| {
                        let pool: Vec<_> = gd
                            .items_materials
                            .iter()
                            .filter(|(_, _, m)| m.id != "linh_thach_khoang" && m.rarity <= rel_r)
                            .collect();
                        let by_el: Vec<_> = pool
                            .iter()
                            .copied()
                            .filter(|(_, _, m)| m.element == dom_el)
                            .collect();
                        let use_pool = if by_el.is_empty() { &pool } else { &by_el };
                        let pick = if use_pool.is_empty() {
                            None
                        } else {
                            let i = r_rng.rand_bounded(use_pool.len() as u32) as usize;
                            use_pool.get(i).copied()
                        };
                        pick.map_or_else(
                            || {
                                (
                                    "tinh_thiet".to_owned(),
                                    "Tinh Thiết".to_owned(),
                                    15.0,
                                    2_i64,
                                    "kim".to_owned(),
                                )
                            },
                            |(_, _, m)| {
                                (
                                    m.id.clone(),
                                    m.name.clone(),
                                    m.base_value.max(5.0),
                                    i64::from(m.rarity.max(1)),
                                    m.element.clone(),
                                )
                            },
                        )
                    })
                    .unwrap_or_else(|| {
                        (
                            "tinh_thiet".to_owned(),
                            "Tinh Thiết".to_owned(),
                            15.0,
                            2_i64,
                            "kim".to_owned(),
                        )
                    });
                let mut ex = sim_core::OrdMap::new();
                ex.insert(
                    "source".to_owned(),
                    Value::String("ancient_ruin".to_owned()),
                );
                grant_simple_item(
                    ctx,
                    pid,
                    SimpleItemSpec {
                        tpl: &mid,
                        name: &mname,
                        kind: "material",
                        qty: 1.0,
                        tier: (mrar - 1).clamp(0, 4),
                        grade: 0,
                        value: mval,
                        rarity: Some(mrar),
                        element: Some(&mel).filter(|e| !e.is_empty()).map(String::as_str),
                        extras: ex,
                    },
                );
                items_gained += 1;
            }
        }
        let has_remnant = cache
            .get("array_remnant")
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty());
        cache.insert("scavenged".to_owned(), Value::Bool(true));
        cache.insert("scavenged_by".to_owned(), Value::String(p_str));
        cache.insert("scavenged_season".to_owned(), json!(abs_s));
        if let Some(pm) = ctx.db.places.get_mut(lid) {
            pm.extras
                .insert("ruin_cache".to_owned(), Value::Object(cache));
        }
        commit_season_budget(ctx, pid, next_season);
        return ack(
            "scavenge_ruin",
            format!(
                "scavenged ancient abode ({items_gained} item(s), +{tu_vi_gained:.0} tu_vi, remnant={has_remnant})"
            ),
        );
    }

    let has_ledger_ruin = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                v.get("place_id").and_then(Value::as_str) == Some(target_s.as_str())
                    || v.get("id").and_then(Value::as_str) == Some(target_s.as_str())
            })
        });
    if !has_ledger_ruin {
        return err(
            "not_npc_ruin",
            "This location is not an ancient cultivator ruin with a scavengeable cache.",
        );
    }
    let next_season = match check_season_budget(ctx, pid, 0.5) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let cfg = ctx.game_data.map_or_else(
        sim_story::agency::dynamic_ages::DynamicAgesConfig::default,
        sim_story::agency::config_loader::dynamic_ages_config_from_game_data,
    );
    let mk_opt = pl_snap
        .region_id
        .as_deref()
        .map(|rid| sim_world::economy::market_of_region(ctx.db, rid))
        .and_then(|mk| mk.strip_prefix("mk:").map(str::to_owned));
    let res = sim_story::agency::dynamic_ages::resolve_ruin_delve(
        ctx.db,
        &target_s,
        pid,
        mk_opt.as_deref(),
        cfg.ruin_delve_cap,
        &cfg,
    );
    if !res.ok {
        return err(&res.reason, format!("Ruin delve failed: {}", res.reason));
    }
    if let Some(pm) = ctx.db.places.get_mut(lid) {
        pm.extras
            .insert("last_scavenged_season".to_owned(), json!(abs_s));
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "scavenge_ruin",
        format!(
            "delved ruin {} (salvaged {:.0} LT)",
            res.ruin_id, res.total_paid
        ),
    )
}
