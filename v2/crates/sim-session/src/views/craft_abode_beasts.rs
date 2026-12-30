//! Live `BeastsDetailView` builder split from `craft_abode.rs` (`<= 780` LOC).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{BeastDto, BeastsDetailView, InsectColonyDto};
use sim_core::{IdKey, OrdMap, PersonId, gmath};
use sim_data::{DataVal, GameData};
use sim_rules::character::beasts::{BeastRecordView, mount_mod_with_injuries};
use sim_rules::character::rules::than_thuc;
use sim_rules::dao::{capability_param_f64, person_capabilities};
use sim_state::{SessionState, WorldDb};

#[path = "craft_abode_beasts_helpers.rs"]
mod helpers;
pub(crate) use self::helpers::{active_pen_level, compute_beast_and_colony_caps};
use self::helpers::{
    beast_diet_feeds, beast_upkeep_lt, cfg_f, cfg_f_vec, cfg_list_f, cfg_list_i,
    collect_available_feed_items, colony_diet_feeds, colony_upkeep_lt, has_pack_resonance,
    owner_feed_cut,
};
use super::super::fight::fight_compile::{CompileGraphs, build_full_sheet};
use super::super::{Lang, beast_loyalty, json_str, resolve_person_id};
use crate::actions::abode_beasts::beasts_colonies::{
    allowed_beast_elements, beast_primary_element, companion_odds,
};
use crate::actions::abode_beasts::{is_authored_beast, realm_lt_max_for};
use crate::host_graph_cache::BeastsByOwnerIndex;

/// Builds live [`BeastsDetailView`] from owned spirit beasts and insect colonies,
/// filtering locked eggs/broods and emitting authoritative odds, caps, and diet feeds
/// (`RC5C-P1-12`, `T-052`).
#[must_use]
pub fn build_beasts_detail(session: &SessionState, db: &WorldDb) -> BeastsDetailView {
    build_beasts_detail_with_data(session, db, None)
}

/// Builds live [`BeastsDetailView`] resolving localized insect species names & `tier` (`RC14-5C-38`)
/// and shared canonical beast loyalty (`RC14-5C-39`).
#[must_use]
pub fn build_beasts_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> BeastsDetailView {
    build_beasts_detail_with_locale(session, db, gd, "")
}

/// Builds live [`BeastsDetailView`] honoring `locale` for localized insect species names
/// (`RC15-5C-33`, `RC16-5C-18`).
#[must_use]
pub fn build_beasts_detail_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> BeastsDetailView {
    build_beasts_detail_indexed(session, db, gd, locale, None)
}

/// Builds live [`BeastsDetailView`] using the host's `O(1)` [`BeastsByOwnerIndex`] when
/// provided, falling back to `db.living()` for standalone view callers (`T-125`, `RC-054`).
#[must_use]
pub fn build_beasts_detail_indexed(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    beasts_by_owner: Option<&BeastsByOwnerIndex>,
) -> BeastsDetailView {
    build_beasts_detail_with_graphs(
        session,
        db,
        gd,
        locale,
        CompileGraphs {
            beasts_by_owner,
            ..CompileGraphs::default()
        },
    )
}

/// Builds live [`BeastsDetailView`] using the full 8-phase `StatSheet` and cached host
/// `CompileGraphs` (`RC-W6AR5-01`, `RC-W6AR5-02`).
#[must_use]
pub fn build_beasts_detail_with_graphs(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    graphs: CompileGraphs<'_>,
) -> BeastsDetailView {
    let beasts_by_owner = graphs.beasts_by_owner;
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();
    let default_gd = GameData::default();
    let gd_ref = gd.unwrap_or(&default_gd);
    let b_cfg = gd.map(|d| &d.creatures_linh_thu.config);
    let i_cfg = gd.map(|d| &d.creatures_linh_trung.config);
    let caps = person.map(person_capabilities).unwrap_or_default();
    let has_cap16 = caps.contains(&16);
    let has_cap17 = caps.contains(&17);
    let pen_level = person.map_or(0, |p| active_pen_level(db, p));
    let pen_here = pid.map_or(0, |id| {
        crate::actions::refining::home_work_eff_level(db, id, "beast_pen") as i32
    });
    let feed_cut = person.map_or(0.0, |p| owner_feed_cut(gd, p, pen_here));
    let owner_realm = person.map_or(0, |p| p.realm_index.max(0));
    let available_items = collect_available_feed_items(db, &owner_key);

    // Preserve explicit `person.beasts` order (updated by `reorder_beast`), then append any
    // remaining owned living beasts from the index/living scan.
    let mut ordered_bids: Vec<PersonId> = Vec::new();
    let mut seen_bids: BTreeSet<u32> = BTreeSet::new();
    if let Some(p) = person {
        for v in &p.beasts {
            if let Some(bid) = v.as_str().and_then(|s| s.parse::<PersonId>().ok())
                && seen_bids.insert(bid.get())
            {
                ordered_bids.push(bid);
            }
        }
    }
    let candidate_beasts: &[PersonId] = match beasts_by_owner {
        Some(idx) if !owner_key.is_empty() => idx.get(&owner_key),
        Some(_) => &[],
        None => db.living(),
    };
    for &bid in candidate_beasts {
        if seen_bids.insert(bid.get()) {
            ordered_bids.push(bid);
        }
    }

    let stage_req = cfg_f(b_cfg, "stage_req", 100.0);
    let mut beasts = Vec::new();
    let mut mount_views: Vec<BeastRecordView> = Vec::new();
    let mut mount_injuries: OrdMap<String, i64> = OrdMap::new();
    let mut active_beasts_for_pr: Vec<(i64, String)> = Vec::new();
    let mut union_cores: Vec<String> = Vec::new();
    let mut union_herbs: Vec<String> = Vec::new();
    let mut union_seen: BTreeSet<String> = BTreeSet::new();

    for bid in ordered_bids {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.alive || !b.is_beast || b.owner_id.as_deref() != Some(owner_key.as_str()) {
            continue;
        }
        let is_locked = b.extras.get("reserved").and_then(Value::as_bool) == Some(true)
            || b.extras.get("consigned").and_then(Value::as_bool) == Some(true);
        if is_locked && b.hatched == Some(false) {
            continue;
        }

        let r_idx = b.realm_index.clamp(0, 4) as usize;
        let base_lifespan = cfg_list_f(
            b_cfg,
            "beast_lifespan",
            r_idx,
            [150.0, 260.0, 650.0, 1400.0, 3000.0][r_idx],
        );
        let upkeep_lt = b
            .extras
            .get("upkeep_lt")
            .and_then(Value::as_f64)
            .unwrap_or_else(|| beast_upkeep_lt(b_cfg, owner_realm, b.realm_index, feed_cut));

        let el_for_rules = beast_primary_element(gd, b);
        let primary_el = (!el_for_rules.is_empty()).then(|| el_for_rules.clone());
        let nickname = b
            .nickname
            .as_deref()
            .or_else(|| b.extras.get("nickname").and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let display_name = nickname.clone().unwrap_or_else(|| b.name.clone());

        let (evolution_odds_pct, evolve_fuel_lt, evolve_value_req, evolve_min_rarity) =
            if b.realm_index < 4
                && let Some(owner) = person
            {
                let target_r = b.realm_index.clamp(0, 4) + 1;
                let t_idx = target_r.clamp(0, 4) as usize;
                let odds = companion_odds(
                    b_cfg,
                    owner,
                    &el_for_rules,
                    b.advance_insight_pp.unwrap_or(0.0),
                    target_r,
                    "adv",
                    [0.0, 0.55, 0.45, 0.35, 0.25],
                );
                let fuel = (realm_lt_max_for(gd, target_r)
                    * cfg_f(b_cfg, "adv_fuel_frac", 0.35)
                    * (1.0 - feed_cut)
                    - 1e-9)
                    .ceil()
                    .max(1.0);
                let v_req = cfg_list_f(
                    b_cfg,
                    "v_core",
                    t_idx,
                    [0.0, 80.0, 240.0, 800.0, 2800.0][t_idx],
                );
                let min_r = cfg_list_i(b_cfg, "min_rarity", t_idx, [0, 2, 3, 4, 5][t_idx]) as i32;
                (
                    Some((odds * 10000.0).round() / 100.0),
                    Some(fuel),
                    Some(v_req),
                    Some(min_r),
                )
            } else {
                (None, None, None, None)
            };

        let allowed_els = allowed_beast_elements(gd, b);
        let (beast_cores, beast_herbs) = beast_diet_feeds(gd, &available_items, &allowed_els);
        let mut diet_feed_item_ids = Vec::with_capacity(beast_cores.len() + beast_herbs.len());
        for cid in &beast_cores {
            diet_feed_item_ids.push(cid.clone());
            if union_seen.insert(cid.clone()) {
                union_cores.push(cid.clone());
            }
        }
        for hid in &beast_herbs {
            diet_feed_item_ids.push(hid.clone());
            if union_seen.insert(hid.clone()) {
                union_herbs.push(hid.clone());
            }
        }

        let loy = beast_loyalty(b);
        let inj = b.injured_seasons.unwrap_or(0).max(0);
        if inj > 0 {
            mount_injuries.insert(b.id.clone(), inj);
        }
        let tags: Vec<String> = b
            .tags
            .iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect();
        let fam_id = b
            .family_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| b.extras.get("family_id").and_then(Value::as_str))
            .unwrap_or("")
            .to_owned();
        let active_combat = b.active_in_combat.unwrap_or(true);
        if active_combat {
            active_beasts_for_pr.push((b.realm_index, el_for_rules));
        }
        // Pass `entity_id` in `BeastRecordView::name` so `mount_mod_with_injuries` returns the
        // winning beast's entity ID directly while sharing 100% of canonical mount rules.
        mount_views.push(BeastRecordView {
            id: bid.to_string(),
            name: bid.to_string(),
            family_id: fam_id.clone(),
            alive: b.alive,
            hatched: b.hatched.unwrap_or(true),
            active_in_combat: active_combat,
            realm_index: b.realm_index,
            stage: b.stage,
            tu_vi: b.tu_vi,
            loyalty: loy,
            tags,
            mount_bonus_pct: b.extras.get("mount_bonus_pct").and_then(Value::as_f64),
        });

        beasts.push(BeastDto {
            entity_id: bid.to_string(),
            name: display_name,
            nickname,
            // Prefer typed `family_id` when `species` is absent (`RC505-P1-38`, `RC505-P1-40`).
            species: b
                .species
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| (!fam_id.is_empty()).then_some(fam_id))
                .unwrap_or_else(|| "spirit_beast".to_owned()),
            realm_index: b.realm_index as i32,
            // RC15-5C-01: living beast records in `db.people` are never eggs.
            hatched: true,
            // Align default `active_in_combat` to `true` matching `fight_companions.rs` (`RC505-P3-08`).
            active_in_combat: active_combat,
            is_natal: b.is_natal.unwrap_or(false),
            loyalty: loy,
            alive: b.alive,
            stage: b.stage as i32,
            tu_vi: b.tu_vi,
            age: b.age,
            lifespan: base_lifespan + b.lifespan_bonus,
            upkeep_lt,
            element: primary_el,
            is_authored: is_authored_beast(b),
            is_unique: b
                .extras
                .get("unique")
                .and_then(Value::as_bool)
                .unwrap_or(false),
            evolution_odds_pct,
            evolve_fuel_lt,
            evolve_value_req,
            evolve_min_rarity,
            advance_insight_pp: Some(b.advance_insight_pp.unwrap_or(0.0)),
            injured_seasons: Some(inj as i32),
            tu_vi_req: Some(stage_req),
            diet_feed_item_ids: Some(diet_feed_item_ids),
        });
    }

    let feed_item_ids = if beasts.is_empty() {
        let (c, h) = beast_diet_feeds(gd, &available_items, &BTreeSet::new());
        let mut all = c;
        all.extend(h);
        all
    } else {
        union_cores.extend(union_herbs);
        union_cores
    };

    let insect_species_map = i_cfg.and_then(|c| c.get("species")?.as_map());
    let ul_arr = cfg_f_vec(i_cfg, "unit_load", &[0.25, 0.5, 1.0, 2.0, 4.0]);
    let cross_load_m = cfg_f(i_cfg, "cross_realm_load_mult", 3.0);
    let sov_load_m = cfg_f(i_cfg, "sovereign_load_mult", 0.85);
    let pr_load_m = cfg_f(i_cfg, "pack_resonance_load_mult", 0.90);

    let mut colonies = Vec::new();
    let mut swarm_load: i64 = 0;
    if let Some(arr) = person
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
    {
        for (idx, c) in arr.iter().enumerate() {
            if c.get("reserved").and_then(Value::as_bool) == Some(true)
                || c.get("consigned").and_then(Value::as_bool) == Some(true)
            {
                continue;
            }
            let mode = json_str(Some(c), "mode").unwrap_or_else(|| {
                if c.get("dormant").and_then(Value::as_bool) == Some(true) {
                    "dormant".to_owned()
                } else {
                    "breed".to_owned()
                }
            });
            let dormant =
                mode == "dormant" || c.get("dormant").and_then(Value::as_bool) == Some(true);
            let deployed = if dormant {
                false
            } else if let Some(d) = c.get("deploy_count").and_then(Value::as_i64) {
                d > 0
            } else {
                c.get("deployed")
                    .or_else(|| c.get("active"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            };
            let species = json_str(Some(c), "species_id")
                .or_else(|| json_str(Some(c), "species"))
                .or_else(|| json_str(Some(c), "family_id"))
                .unwrap_or_else(|| "spirit_insect".to_owned());
            let sp_def = insect_species_map.and_then(|m| m.get(&species));
            let lang = Lang::of(locale);
            let catalog_name = sp_def
                .and_then(|s| {
                    let pick =
                        |k: &str| s.get(k).and_then(DataVal::as_str).filter(|v| !v.is_empty());
                    match lang {
                        Lang::Vi => pick("name_vi").or_else(|| pick("name")),
                        Lang::Zh => pick("name_zh")
                            .or_else(|| pick("zh_name"))
                            .or_else(|| pick("name")),
                        Lang::En => pick("name_en").or_else(|| pick("name")),
                    }
                })
                .map(str::to_owned);
            let name = json_str(Some(c), "name")
                .or(catalog_name)
                .unwrap_or_else(|| format!("Swarm #{}", idx + 1));
            let pop = c
                .get("population")
                .or_else(|| c.get("count"))
                .and_then(Value::as_i64)
                .unwrap_or(10) as i32;
            let deploy_count = if dormant {
                0
            } else {
                c.get("deploy_count")
                    .and_then(Value::as_i64)
                    .map_or(if deployed { pop } else { 0 }, |n| n.max(0) as i32)
            };
            let tier_opt = c
                .get("tier")
                .or_else(|| c.get("realm_index"))
                .and_then(Value::as_i64)
                .map(|n| n as i32);
            let cur_t = i64::from(tier_opt.unwrap_or(0)).clamp(0, 4);
            let stone_sub = c
                .get("stone_substitute")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let col_upkeep = c
                .get("upkeep_lt")
                .and_then(Value::as_f64)
                .unwrap_or_else(|| {
                    colony_upkeep_lt(i_cfg, owner_realm, cur_t, pop, &mode, stone_sub, feed_cut)
                });
            let col_elem = sp_def
                .and_then(|s| s.get("element").and_then(DataVal::as_str))
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| json_str(Some(c), "element"));
            let is_sov = c.get("sovereign").and_then(Value::as_bool).unwrap_or(false);
            let is_hl = c
                .get("heirloom_locked")
                .and_then(Value::as_bool)
                .unwrap_or(false);

            if deployed && deploy_count > 0 {
                let sp_el = col_elem.as_deref().unwrap_or("");
                let pr = has_pack_resonance(gd_ref, cur_t, sp_el, &active_beasts_for_pr);
                let mut eff_ul = ul_arr[(cur_t as usize).min(ul_arr.len().saturating_sub(1))];
                if cur_t > owner_realm {
                    eff_ul *= cross_load_m;
                }
                if is_sov {
                    eff_ul *= sov_load_m;
                }
                if pr {
                    eff_ul *= pr_load_m;
                }
                swarm_load += gmath::ceili((deploy_count as f64) * eff_ul - 1e-9).max(1);
            }

            let (evolution_odds_pct, p_sovereign, evolve_fuel_lt, evolve_value_req, evolve_min_r) =
                if cur_t < 4
                    && let Some(owner) = person
                {
                    let target_t = cur_t + 1;
                    let t_idx = target_t as usize;
                    let sp_el = col_elem.as_deref().unwrap_or("");
                    let insight = c
                        .get("evolve_insight_pp")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    let odds = companion_odds(
                        i_cfg,
                        owner,
                        sp_el,
                        insight,
                        target_t,
                        "evolve",
                        [0.0, 0.65, 0.55, 0.45, 0.35],
                    );
                    let sov_p = if is_sov {
                        1.0
                    } else {
                        let kv = owner
                            .thien_phu
                            .as_ref()
                            .map_or(50.0, |tp| tp.khi_van)
                            .max(0.0);
                        (cfg_f(i_cfg, "sovereign_base", 0.10)
                            + (target_t as f64) * cfg_f(i_cfg, "sovereign_per_tier", 0.05)
                            + kv * cfg_f(i_cfg, "sovereign_per_khi_van", 0.001))
                        .clamp(
                            cfg_f(i_cfg, "sovereign_min", 0.05),
                            cfg_f(i_cfg, "sovereign_max", 0.50),
                        )
                    };
                    let fuel = (realm_lt_max_for(gd, target_t)
                        * cfg_f(i_cfg, "evolve_fuel_frac", 0.40))
                    .ceil()
                    .max(1.0);
                    let v_req = cfg_list_f(
                        i_cfg,
                        "v_evolve",
                        t_idx,
                        [0.0, 100.0, 320.0, 1100.0, 3800.0][t_idx],
                    );
                    let min_r =
                        cfg_list_i(i_cfg, "min_rarity", t_idx, [0, 2, 3, 4, 5][t_idx]) as i32;
                    (
                        Some((odds * 10000.0).round() / 100.0),
                        Some((sov_p * 10000.0).round() / 10000.0),
                        Some(fuel),
                        Some(v_req),
                        Some(min_r),
                    )
                } else {
                    (None, is_sov.then_some(1.0), None, None, None)
                };

            let col_diet_feeds = colony_diet_feeds(gd, &available_items, sp_def);
            colonies.push(InsectColonyDto {
                colony_id: json_str(Some(c), "id").unwrap_or_else(|| format!("col_{idx}")),
                name,
                species,
                population: pop,
                mode,
                deployed,
                stone_substitute: stone_sub,
                breed_target: c
                    .get("breed_target")
                    .and_then(Value::as_u64)
                    .map(|n| n as u32),
                realm_index: tier_opt,
                deploy_count,
                upkeep_lt: col_upkeep,
                element: col_elem,
                evolution_odds_pct,
                p_sovereign,
                evolve_fuel_lt,
                evolve_value_req,
                evolve_min_rarity: evolve_min_r,
                sovereign: Some(is_sov),
                heirloom_locked: Some(is_hl),
                diet_feed_item_ids: Some(col_diet_feeds),
            });
        }
    }

    let mastery_level = person
        .and_then(|p| p.skills.as_ref())
        .and_then(|m| m.get("ngu_thu"))
        .map_or(0, |s| s.level as i32);
    let mount_beast_id =
        mount_mod_with_injuries(gd_ref, owner_realm, &mount_views, &mount_injuries)
            .map(|(id, _)| id);

    let (swarm_budget, beast_cap, colony_cap) = if let Some(p) = person {
        let sheet = build_full_sheet(p, db, gd_ref, graphs);
        let per_lv_b = cfg_f(i_cfg, "swarm_budget_per_level", 0.12);
        let min_ctrl_m = cfg_f(i_cfg, "swarm_control_min_mult", 0.25);
        let cap16_ctrl = if has_cap16 {
            capability_param_f64(gd_ref, 16, "swarm_control_pct", 50.0)
        } else {
            0.0
        };
        let ts = than_thuc(p, gd_ref, &sheet).total.max(1.0);
        let ctrl_m =
            (1.0 + (sheet.total("swarm_control_pct") + cap16_ctrl) / 100.0).max(min_ctrl_m);
        let budget = gmath::floori(ts * (1.0 + (mastery_level.max(0) as f64) * per_lv_b) * ctrl_m)
            .max(1) as i32;
        let (b_cap, c_cap) = compute_beast_and_colony_caps(db, p, gd_ref, &sheet, has_cap16);
        (budget, b_cap, c_cap)
    } else {
        (10, 1, 1)
    };

    BeastsDetailView {
        beasts,
        colonies,
        feed_item_ids,
        mastery_level,
        pen_level,
        mount_beast_id,
        swarm_load: swarm_load.max(0) as i32,
        swarm_budget,
        beast_cap,
        colony_cap,
        has_cap17: Some(has_cap17),
    }
}
