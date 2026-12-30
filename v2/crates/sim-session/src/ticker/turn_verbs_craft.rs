//! Explore & DrawTalisman turn-verb helpers extracted from `ticker/turn_verbs.rs` (`<= 780` LOC).

use serde_json::{Value, json};
use sim_core::{EventId, IdKey, ItemId, PersonId, PlaceId};
use sim_data::{DataVal, EventRecord, GameData, ItemRecord, SkillEntryRecord};
use sim_rules::character::LinhCan;
use sim_rules::crafting::ConsumedItem;
use sim_rules::crafting::talismans::{TalismanDrawInput, plan_draw, talisman_tier_value_gd};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::economy::market_eval::{cargo_capacity, cargo_weight};

use crate::SimHost;

use super::{talisman_inputs, tile_xy};

/// Executes a real `Explore` action against hidden slots, tile secrets, relic lures, and herbs.
pub(crate) fn exec_explore_turn_verb(host: &mut SimHost) {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return;
    };
    let Some(lid) = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", &s))
    else {
        return;
    };
    let place_s = format!("l{}", lid.get());
    // 1. Pick up any dropped God Mode relic lure waiting at this place.
    let lure_id = host
        .db
        .items
        .iter()
        .find(|(_, it)| {
            it.lost == Some(true)
                && it.extras.get("place_id").and_then(Value::as_str) == Some(place_s.as_str())
                && it.extras.get("relic_lure").and_then(Value::as_bool) == Some(true)
        })
        .map(|(iid, it)| (iid, it.name.clone().unwrap_or_else(|| it.id.clone())));
    if let Some((iid, rname)) = lure_id {
        if let Some(it) = host.db.items.get_mut(iid) {
            it.lost = Some(false);
        }
        let _ = host.db.set_item_owner(iid, Some(pid.to_string()));
        crate::codex_discovery::record_codex_item_ids(&mut host.session, &host.db, &[iid]);
        if let Some(eid) = EventId::from_u32(host.db.alloc_id("events")) {
            host.db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(host.year),
                    season: i64::from(host.season),
                    event_type: Some("explore_relic_lure".to_owned()),
                    text: format!("Recovered the relic {rname} at {place_s}."),
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    places: vec![Value::String(place_s)],
                    ..EventRecord::default()
                },
            );
        }
        return;
    }

    // 2. Discover secrets matching ONLY the rolled `place_id`/`tile` using `MapKnowledge::detect(DS, H)`.
    let cur_tile_xy = host
        .db
        .places
        .get(lid)
        .and_then(|pl| pl.tile.as_ref())
        .and_then(Value::as_array)
        .and_then(|a| tile_xy(a));
    let divine_sense = host
        .game_data
        .as_deref()
        .zip(host.db.people.get(pid))
        .map_or(10.0, |(gd, p)| {
            let graphs = super::super::runtime::runtime_graphs(&host.ticker_rt);
            let sheet =
                crate::views::fight::fight_compile::build_full_sheet(p, &host.db, gd, graphs);
            sim_rules::character::rules::than_thuc(p, gd, &sheet)
                .total
                .max(0.0)
        });
    let comp_guard = super::super::helpers::vendetta_escort::companion_travel_guard(&host.db, pid);
    let mut discovered: Option<(String, String, Option<String>)> = None;
    if let Some(ledgers) = host.db.world.w_world_ledgers.as_mut() {
        for bucket in ["hidden_slots", "tile_secrets"] {
            if discovered.is_some() {
                break;
            }
            if let Some(Value::Array(arr)) = ledgers.get_mut(&bucket.to_owned()) {
                for entry in arr.iter_mut() {
                    if entry.get("discovered").and_then(Value::as_bool) == Some(true) {
                        continue;
                    }
                    let exact_place =
                        entry.get("place_id").and_then(Value::as_str) == Some(place_s.as_str());
                    let exact_tile = entry
                        .get("tile")
                        .and_then(Value::as_array)
                        .and_then(|a| tile_xy(a))
                        .is_some_and(|xy| cur_tile_xy == Some(xy));
                    if !(exact_place || exact_tile) {
                        continue;
                    }
                    let h = entry
                        .get("hidden_h")
                        .and_then(Value::as_f64)
                        .unwrap_or(10.0)
                        .max(0.0);
                    let p_detect = super::super::helpers::vendetta_escort::apply_scout_rumor_bonus(
                        divine_sense / (divine_sense + h).max(0.0001),
                        &comp_guard,
                        0.99,
                    );
                    if f64::from(host.rng.randf()) < p_detect
                        && let Some(obj) = entry.as_object_mut()
                    {
                        obj.insert("discovered".to_owned(), Value::Bool(true));
                        let name = obj
                            .get("name")
                            .and_then(Value::as_str)
                            .unwrap_or("secret")
                            .to_owned();
                        let slot = obj
                            .get("slot")
                            .and_then(Value::as_str)
                            .unwrap_or(bucket)
                            .to_owned();
                        let pid_s = obj
                            .get("place_id")
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned);
                        discovered = Some((slot, name, pid_s));
                        break;
                    }
                }
            }
        }
    }
    if let Some((slot, name, disc_pid_opt)) = discovered {
        if let Some(dp_s) = disc_pid_opt.as_deref()
            && let Some(dp_lid) = parse_prefixed_id::<PlaceId>("l", dp_s)
            && let Some(pl) = host.db.places.get_mut(dp_lid)
        {
            pl.hidden = Some(false);
        }
        let k = "clues".to_owned();
        let mut clues = host
            .session
            .knowledge
            .get(&k)
            .cloned()
            .unwrap_or_else(|| Value::Array(Vec::new()));
        if let Value::Array(arr) = &mut clues {
            arr.push(json!({
                "id": format!("clue_{}_{}_{}", host.year, host.season, slot),
                "slot": slot,
                "name": name,
                "place_id": place_s,
            }));
        }
        host.session.knowledge.insert(k, clues);
        crate::codex_discovery::note_secret(&mut host.session, &host.db, &slot, "seen");
        if let Some(eid) = EventId::from_u32(host.db.alloc_id("events")) {
            host.db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(host.year),
                    season: i64::from(host.season),
                    event_type: Some("explore_discovery".to_owned()),
                    text: format!("Uncovered a hidden trace: {name}."),
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    places: vec![Value::String(place_s)],
                    ..EventRecord::default()
                },
            );
        }
    }

    // 3. Otherwise roll for a real herb/material find per `session_actions.explore`.
    let (mat_chance, mat_qty_max) = host
        .game_data
        .as_deref()
        .and_then(|gd| gd.session_actions.sections.get("explore"))
        .map_or((0.4, 2_u32), |ex| {
            (
                ex.get("material_find_chance")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.4),
                ex.get("material_qty_max")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(2)
                    .max(1) as u32,
            )
        });
    if f64::from(host.rng.randf()) < mat_chance {
        let qty = 1 + host.rng.rand_bounded(mat_qty_max);
        // RC5B-P3-02: pick weighted by `pl.herb_grounds` fit when `pl.herb_site` is absent.
        let herb_id = pick_explore_herb(host, lid);
        let (name, val, mature_age) = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb_id))
            .map_or_else(
                || (herb_id.clone(), 12.0, 10.0),
                |h| {
                    (
                        h.name.clone(),
                        h.base_value.max(1.0),
                        h.mature_years.max(1.0),
                    )
                },
            );
        let age_roll =
            ((0.5 + f64::from(host.rng.randf()) * 2.5) * mature_age * 10.0).round() / 10.0;
        if let Some(iid) = ItemId::from_u32(host.db.alloc_id("items")) {
            host.db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(herb_id.clone()),
                    name: Some(name),
                    kind: Some("herb".to_owned()),
                    owner_id: Some(pid.to_string()),
                    qty: Some(f64::from(qty)),
                    age: Some(age_roll),
                    value: Some(val),
                    ..ItemRecord::default()
                },
            );
            crate::codex_discovery::note_herb(&mut host.session, &host.db, &herb_id, "seen");
        }
    }
}

fn pick_explore_herb(host: &mut SimHost, lid: PlaceId) -> String {
    if let Some(main_h) = host
        .db
        .places
        .get(lid)
        .and_then(|pl| pl.herb_site.as_ref())
        .and_then(|hs| hs.main_herb.clone())
        .filter(|s| !s.is_empty())
    {
        return main_h;
    }
    if let Some(grounds) = host
        .db
        .places
        .get(lid)
        .and_then(|pl| pl.herb_grounds.as_ref())
        .filter(|g| !g.is_empty())
    {
        let total: f64 = grounds.iter().map(|g| g.fit.max(0.0)).sum();
        if total > 0.0 {
            let mut roll = f64::from(host.rng.randf()) * total;
            for g in grounds {
                roll -= g.fit.max(0.0);
                if roll <= 0.0 && !g.herb.is_empty() {
                    return g.herb.clone();
                }
            }
            if let Some(last) = grounds.last()
                && !last.herb.is_empty()
            {
                return last.herb.clone();
            }
        }
    }
    host.game_data
        .as_deref()
        .and_then(|gd| {
            gd.items_herbs
                .herbs
                .iter()
                .next()
                .map(|(_, _, h)| h.id.clone())
        })
        .unwrap_or_else(|| "ngung_khi_thao".to_owned())
}

fn config_f64_at(gd: &GameData, key: &str, idx: usize, fb: f64) -> f64 {
    gd.crafting_talismans
        .config
        .get(key)
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(idx).or_else(|| l.last()))
        .and_then(DataVal::as_f64)
        .unwrap_or(fb)
}

fn config_f64(gd: &GameData, key: &str, fb: f64) -> f64 {
    gd.crafting_talismans
        .config
        .get(key)
        .and_then(DataVal::as_f64)
        .unwrap_or(fb)
}

/// Adds `phu_luc` mastery XP on the `crafting_talismans.json` curve (`xp_per_level * (level + 1)`,
/// `max_level`), zeroing leftover XP at the cap (`character.gd::add_skill_xp`, `RC15-5B-28`).
fn award_phu_luc_xp(gd: &GameData, p: &mut sim_data::PersonRecord, xp_gain: f64) {
    if xp_gain <= 0.0 || !xp_gain.is_finite() {
        return;
    }
    let max_level = config_f64(gd, "max_level", 9.0) as i64;
    let xp_per_level = config_f64(gd, "xp_per_level", 100.0).max(1.0);
    let skills = p.skills.get_or_insert_with(Default::default);
    if !skills.contains_key("phu_luc") {
        skills.insert("phu_luc".to_owned(), SkillEntryRecord { level: 0, xp: 0.0 });
    }
    if let Some(entry) = skills.get_mut("phu_luc") {
        entry.xp += xp_gain;
        while entry.level < max_level {
            let need = xp_per_level * (entry.level + 1) as f64;
            if entry.xp + 1e-9 < need {
                break;
            }
            entry.xp -= need;
            entry.level += 1;
        }
        if entry.level >= max_level {
            entry.xp = 0.0;
        }
    }
}

/// True when `p` holds the `craft:talismans` lifestyle edge (`talismans.gd::has_calligrapher`).
fn holds_calligrapher(gd: &GameData, p: &sim_data::PersonRecord) -> bool {
    sim_rules::character::traits::held_traits(p)
        .iter()
        .any(|(tid, _)| {
            tid == "calligrapher"
                || gd
                    .traits
                    .get_by_key(tid)
                    .and_then(|td| td.fields.get("opens")?.as_list())
                    .is_some_and(|l| l.iter().any(|v| v.as_str() == Some("craft:talismans")))
        })
}

/// F2 bonus-yield chances `(p_altar, p_crit)` (`talismans.gd:486-499`, `RC15-5B-17`).
fn bonus_yield_chances(gd: &GameData, altar_lv: i64, khi_van: f64) -> (f64, f64) {
    let lv = altar_lv.max(0) as f64;
    let p_altar = if lv > 0.0 {
        lv / (lv + config_f64(gd, "altar_yield_k", 10.0).max(1e-6))
    } else {
        0.0
    };
    let p_crit = if khi_van > 0.0 {
        (khi_van * config_f64(gd, "crit_per_khi_van", 0.0015))
            .clamp(0.0, config_f64(gd, "crit_cap", 0.5))
    } else {
        0.0
    };
    (p_altar, p_crit)
}

/// `RngUtils.chance`: draws only for `0 < p < 1`.
fn roll_chance(host: &mut SimHost, p: f64) -> bool {
    if p.is_nan() || p <= 0.0 {
        false
    } else {
        p >= 1.0 || f64::from(host.rng.randf()) < p
    }
}

/// Trade Goods Formula I `origin_market` of the consumed `(item, qty, unit value)` stacks: the
/// highest-value input's origin; ties across origins or with an untagged input fall to the local
/// market, then the smallest origin (`talismans.gd:511-553`, `RC15-5B-16`).
fn inherited_origin_market(
    host: &SimHost,
    pid: PersonId,
    consumed: &[(ItemId, f64, f64)],
) -> Option<String> {
    let max_val = consumed
        .iter()
        .map(|&(_, q, v)| q * v)
        .fold(0.0_f64, f64::max);
    let mut origins: Vec<String> = Vec::new();
    let mut untagged = max_val <= 0.0;
    for &(iid, q, v) in consumed {
        if q * v + 1e-9 < max_val {
            continue;
        }
        let origin = host
            .db
            .items
            .get(iid)
            .and_then(|it| it.origin_market.clone())
            .filter(|o| !o.is_empty());
        match origin {
            Some(o) if !origins.contains(&o) => origins.push(o),
            Some(_) => {}
            None => untagged = true,
        }
    }
    if !untagged && origins.len() == 1 {
        return origins.pop();
    }
    let local = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| host.db.places.get(lid))
        .and_then(|pl| pl.region_id.as_deref())
        .map(|r| sim_world::economy::market_of_region(&host.db, r))
        .filter(|m| !m.is_empty() && host.db.markets.contains_key(m));
    local.or_else(|| origins.into_iter().min())
}

/// Structural requirement `(V_mat_talisman, min_rarity)` of a tier.
fn talisman_material_need(gd: &GameData, tier: i64) -> (f64, i64) {
    let t = tier.clamp(0, 4) as usize;
    let v = config_f64_at(
        gd,
        "V_mat_talisman",
        t,
        [10.0, 55.0, 300.0, 1600.0, 9000.0][t],
    );
    let r = config_f64_at(gd, "min_rarity", t, [1.0, 2.0, 3.0, 4.0, 4.0][t]).round();
    (v, r as i64)
}

/// Read-only plan returned by [`plan_draw_talisman_readonly`] before any mutation (`T-050`).
struct DrawTalismanPlan {
    pid: PersonId,
    pid_s: String,
    gd: std::sync::Arc<GameData>,
    tpl_id: String,
    tier_u: usize,
    is_calligrapher: bool,
    p_altar: f64,
    p_crit: f64,
    plan: sim_rules::crafting::CraftPlan,
    out_tier: u32,
    base_qty: u32,
    headroom: i64,
    to_consume: Vec<(ItemId, f64, f64)>,
}

/// Validates a `DrawTalisman` turn verb with zero mutation, RNG draw, or clone (`T-050`).
pub(crate) fn preflight_draw_talisman_turn_verb(
    host: &SimHost,
    raw_tpl: &str,
    manual_material_ids: Option<&[String]>,
    catalyst_id: Option<&str>,
) -> Result<(), (&'static str, String)> {
    plan_draw_talisman_readonly(host, raw_tpl, manual_material_ids, catalyst_id).map(|_| ())
}

fn plan_draw_talisman_readonly(
    host: &SimHost,
    raw_tpl: &str,
    manual_material_ids: Option<&[String]>,
    catalyst_id: Option<&str>,
) -> Result<DrawTalismanPlan, (&'static str, String)> {
    let (tpl_id, requested_tier) = match raw_tpl.rsplit_once(':') {
        Some((base, t_s)) if !base.is_empty() && t_s.parse::<i64>().is_ok() => {
            (base, t_s.parse::<i64>().ok())
        }
        _ => (raw_tpl, None),
    };
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return Err(("no_player", "no active character".to_owned()));
    };
    let Some(gd) = host.game_data.clone() else {
        return Err(("no_data", "game data not loaded".to_owned()));
    };
    let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl_id) else {
        return Err(("unknown_talisman", format!("unknown talisman '{tpl_id}'")));
    };
    let Some(person_snap) = host.db.people.get(pid).cloned() else {
        return Err(("no_player", "no active character".to_owned()));
    };

    let graphs = super::super::runtime::runtime_graphs(&host.ticker_rt);
    let sheet =
        crate::views::fight::fight_compile::build_full_sheet(&person_snap, &host.db, &gd, graphs);
    let lc = LinhCan::from_person(&person_snap);
    let skill_lv = person_snap
        .skills
        .as_ref()
        .and_then(|m| m.get("phu_luc"))
        .map_or(0, |e| e.level);
    let than_hon = sheet.effective("than_hon", &person_snap);
    let thuy_purity = lc.purity("thuy");
    let tpl_elem = if !tdef.element.is_empty() {
        tdef.element.as_str()
    } else {
        tdef.fields
            .get("element")
            .and_then(DataVal::as_str)
            .unwrap_or("")
    };
    let elem_match_purity = talisman_inputs::element_match_purity(&gd, &lc, tpl_elem);
    // RC15-5B-08 & RC16-5B-08: Spirit-Brush Altar (`talisman_altar`) never stacks with a sect
    // Talisman Hall seat bonus already present on `sheet.total("talisman_success")` (Rule 4).
    let altar_lv = crate::actions::refining::home_work_eff_level(&host.db, pid, "talisman_altar");
    let seat_hall_success =
        talisman_inputs::seat_hall_talisman_success(&gd, &host.db, &person_snap);
    let is_calligrapher = holds_calligrapher(&gd, &person_snap);
    let (p_altar, p_crit) =
        bonus_yield_chances(&gd, altar_lv, sheet.effective("khi_van", &person_snap));
    let knows_pattern = person_snap
        .known_talisman_patterns
        .iter()
        .any(|v| v.as_str() == Some(tpl_id));
    let fixed_tier = tdef
        .fields
        .get("tier")
        .or_else(|| tdef.fields.get("fixed_tier"))
        .and_then(DataVal::as_i64);
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let realm_cap = person_snap.realm_index.clamp(0, max_r);
    let target_tier = fixed_tier
        .or(requested_tier)
        .unwrap_or(realm_cap)
        .clamp(0, max_r);
    let pid_s = pid.to_string();
    let (req_v_mat, min_rarity) = talisman_material_need(&gd, target_tier);
    let pick_res = talisman_inputs::pick_talisman_inputs_with_manual(
        &host.db,
        &gd,
        &talisman_inputs::TalismanPickReq {
            owner: &pid_s,
            req_v: req_v_mat,
            min_rarity,
            tpl_elem,
            manual_material_ids,
            catalyst_id,
        },
    );
    let structural_for_plan: Vec<ConsumedItem> = pick_res
        .as_ref()
        .map(|p| {
            p.structural
                .iter()
                .map(|(iid, q, _)| ConsumedItem {
                    item_id: iid.to_string(),
                    qty: q.ceil() as u32,
                })
                .collect()
        })
        .unwrap_or_default();
    let purse_lt = host.db.ledger.balance(&Holder::Player).floor() as i64;
    let plan = plan_draw(
        &gd,
        &TalismanDrawInput {
            template_id: tpl_id,
            tier: target_tier,
            realm_index: Some(person_snap.realm_index.max(0)),
            known_pattern: Some(knows_pattern),
            sealed_element: "",
            is_phu_bao: false,
            skill_lv,
            than_hon,
            thuy_purity,
            elem_match_purity,
            altar_level_eff: altar_lv,
            talisman_success_total: sheet.total("talisman_success"),
            seat_hall_success,
            talisman_ink_pct: sheet.total("talisman_ink_pct"),
            purse_lt,
            materials: structural_for_plan,
        },
    );
    if !plan.ok {
        let code: &'static str = match plan.refusal_code.as_str() {
            "unknown_talisman" => "unknown_talisman",
            "invalid_tier" => "invalid_tier",
            "realm_too_low" => "realm_too_low",
            "skill_too_low" => "skill_too_low",
            "pattern_required" => "unknown_pattern",
            "insufficient_ink" => "insufficient_stones",
            _ => "draw_talisman_refused",
        };
        return Err((code, plan.refusal_reason));
    }

    let out_spec = plan
        .output_item_spec
        .as_ref()
        .ok_or(("draw_talisman_refused", "missing output spec".to_owned()))?;
    let out_tier = out_spec.tier;
    let base_qty = out_spec.qty.max(1);
    let tier_u = (out_tier as usize).min(4);
    let picked = pick_res?;
    let to_consume = picked.all_consumed();

    // Check cargo capacity for output talisman stack (accounting for consumed materials + catalyst).
    let cur_cargo = cargo_weight(&host.db, pid);
    let max_cargo = cargo_capacity(&host.db, pid);
    let freed_w: i64 = to_consume.iter().map(|(_, q, _)| q.ceil() as i64).sum();
    let after_consume = (cur_cargo - freed_w).max(0);
    let headroom = (max_cargo - after_consume).max(0);
    if i64::from(base_qty) > headroom {
        return Err((
            "cargo_full",
            format!("Not enough cargo capacity ({cur_cargo}/{max_cargo})."),
        ));
    }

    Ok(DrawTalismanPlan {
        pid,
        pid_s,
        gd,
        tpl_id: tpl_id.to_owned(),
        tier_u,
        is_calligrapher,
        p_altar,
        p_crit,
        plan,
        out_tier,
        base_qty,
        headroom,
        to_consume,
    })
}

/// Executes a real `DrawTalisman` via `sim_rules::crafting::talismans::plan_draw` enforcing
/// materials, tier/skill gates, cargo weight, ink cost/discounts, fail refund, and `phu_luc` XP (`RC5B-P1-09`).
pub(crate) fn exec_draw_talisman_turn_verb(
    host: &mut SimHost,
    raw_tpl: &str,
    manual_material_ids: Option<&[String]>,
    catalyst_id: Option<&str>,
) -> Result<sim_api::CraftOutcomeDto, (&'static str, String)> {
    let DrawTalismanPlan {
        pid,
        pid_s,
        gd,
        tpl_id,
        tier_u,
        is_calligrapher,
        p_altar,
        p_crit,
        plan,
        out_tier,
        base_qty,
        headroom,
        to_consume,
    } = plan_draw_talisman_readonly(host, raw_tpl, manual_material_ids, catalyst_id)?;
    let tpl_id = tpl_id.as_str();
    let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl_id) else {
        return Err(("unknown_talisman", format!("unknown talisman '{tpl_id}'")));
    };

    // Consume materials + catalyst & evaluate roll via canonical `plan.breakdown.total`.
    let origin_market = inherited_origin_market(host, pid, &to_consume);
    for (iid, take_q, _) in to_consume {
        let mut remove = false;
        if let Some(it) = host.db.items.get_mut(iid) {
            let rem = it.qty.unwrap_or(0.0) - take_q;
            if rem <= 1e-9 {
                remove = true;
            } else {
                it.qty = Some(rem);
            }
        }
        if remove {
            host.db.remove_item(iid);
        }
    }
    let p_ok = (plan.breakdown.total / 100.0).clamp(0.0, 1.0);
    let succeeded = f64::from(host.rng.randf()) < p_ok;
    // RC15-5B-17 & RC16-5B-08: strict oracle roll order success -> altar -> crit, capped to cargo headroom.
    let allows_bonus = tdef
        .fields
        .get("allow_bonus_yield")
        .and_then(DataVal::as_bool)
        .unwrap_or(true);
    let mut out_qty = base_qty;
    let mut crit_rolled = false;
    if succeeded && allows_bonus {
        out_qty += u32::from(is_calligrapher);
        out_qty += u32::from(roll_chance(host, p_altar));
        crit_rolled = roll_chance(host, p_crit);
        out_qty += u32::from(crit_rolled);
        out_qty = out_qty.min(headroom as u32).max(base_qty);
    }
    let ink_lt = (plan.cost_stones.max(0)) as f64;
    // RC15-5B-16: only a Calligrapher salvages ink from a failed draw.
    let net_burn = if succeeded {
        ink_lt
    } else {
        let frac = if is_calligrapher {
            config_f64(&gd, "calligrapher_fail_refund", 0.5).clamp(0.0, 1.0)
        } else {
            0.0
        };
        (ink_lt - (frac * ink_lt).floor()).max(1.0).min(ink_lt)
    };
    let refund_lt = (ink_lt - net_burn).max(0.0);
    if net_burn > 0.0 {
        let _ = host.db.ledger.burn(
            &Holder::Player,
            net_burn,
            &MoneyCause::Custom("burn_craft".to_owned()),
        );
    }
    let xp_src = tdef
        .fields
        .get("xp_override")
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| {
            let fallback = [25.0, 50.0, 100.0, 180.0, 280.0][tier_u];
            config_f64_at(&gd, "xp_base", tier_u, fallback)
        });
    let xp_mult = if succeeded {
        1.0
    } else {
        config_f64(&gd, "fail_xp_fraction", 0.5)
    };
    let xp_gain = (xp_src * xp_mult + 0.5).floor();
    let old_lv =
        crate::actions::refining::refining_outcomes::skill_level_of(&host.db, pid, "phu_luc");
    if let Some(p) = host.db.people.get_mut(pid) {
        award_phu_luc_xp(&gd, p, xp_gain);
    }
    let new_lv =
        crate::actions::refining::refining_outcomes::skill_level_of(&host.db, pid, "phu_luc");
    let disp_name = if tdef.name.is_empty() {
        tdef.name_en.clone()
    } else {
        tdef.name.clone()
    };
    let mut created_id: Option<String> = None;
    if succeeded && let Some(iid) = ItemId::from_u32(host.db.alloc_id("items")) {
        let unit_val = talisman_tier_value_gd(&gd, tpl_id, i64::from(out_tier), false)
            .map_or(10.0, |v| (v.max(1)) as f64);
        created_id = Some(iid.to_string());
        host.db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tpl_id.to_owned()),
                name: Some(disp_name.clone()),
                kind: Some("talisman".to_owned()),
                owner_id: Some(pid_s),
                qty: Some(f64::from(out_qty)),
                tier: Some(i64::from(out_tier)),
                value: Some(unit_val),
                v_q0: Some(unit_val),
                origin_market,
                ..ItemRecord::default()
            },
        );
        let spy = super::super::helpers::seasons_per_year(Some(&gd));
        let abs_s = super::super::helpers::abs_season(host.year, host.season, spy);
        let _ = sim_story::quests::stages::on_item_crafted(&mut host.db, pid, iid, abs_s);
    }
    Ok(
        crate::actions::refining::refining_outcomes::make_draw_talisman_outcome(
            crate::actions::refining::refining_outcomes::DrawTalismanOutcomeArgs {
                succeeded,
                crit: crit_rolled,
                item_id: created_id,
                item_name: disp_name,
                tier: out_tier as i32,
                qty: out_qty,
                odds_pct: plan.breakdown.total,
                net_burn_lt: net_burn,
                refund_lt,
                xp_gained: xp_gain,
                old_skill_level: old_lv,
                new_skill_level: new_lv,
            },
        ),
    )
}
