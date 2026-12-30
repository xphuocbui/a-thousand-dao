//! Player-specific pre-tick modifiers, disciple errands, and sect stipend helpers
//! (extracted from `ticker/helpers.rs`).

use serde_json::{Value, json};
use sim_core::{EventId, PersonId, SectId};
use sim_data::{DataVal, EventRecord, GameData, PersonRecord, PlaceRecord};
use sim_rules::character::LinhCan;
use sim_rules::cultivation::rules::tu_vi_step_plan;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb, parse_prefixed_id};
use sim_story::succession::{DeathKarmaRequest, compute_death_karma};
use sim_world::economy::EconomyConfig;
use sim_world::provinces::share_work_pushes;
use sim_world::sects::members::{change_standing, disciple_errand_params};
use sim_world::ties::ties_ops::TiesConfig;

use crate::actions::turn_cult::{PlayerDeathSettlement, settle_player_death_world_effects};

/// Delegates to `sim_world::provinces::study_mastery_mult` (`tang_kinh_cac`, `RC16-5B-09`, `IC-W16-M2-08`).
pub(super) fn player_study_mult(
    gd: &GameData,
    db: &WorldDb,
    person_id: PersonId,
    person: &PersonRecord,
) -> f64 {
    let Some(loc) = person.location_id.as_deref() else {
        return 1.0;
    };
    sim_world::provinces::study_mastery_mult(gd, db, person_id, loc)
}

pub(super) fn compute_player_pre_tick_mods(
    db: &WorldDb,
    _gd: Option<&GameData>,
    player_id: PersonId,
) -> (f64, f64, f64) {
    let Some(p) = db.people.get(player_id) else {
        return (0.0, 0.0, 1.0);
    };
    // RC16-5B-12: read tier-scaled `dao_lineages` bonus (falling back to legacy `blessed_bloodline`).
    // Density comes strictly from canonical `land_density::stacked_density` (`RC-W2D-06` / `F-12`).
    let lin_cult = sim_story::agency::dao_lineages::get_lineage_bonus(db, p).cult_bonus;
    let bl = if lin_cult > 0.0 {
        1.0 + lin_cult
    } else {
        p.extras
            .get("blessed_bloodline")
            .and_then(|v| v.get("cult_bonus")?.as_f64())
            .map_or(1.0, |b| 1.0 + b)
    };
    (0.0, 0.0, bl)
}

/// Computes Formula A + Layer-3 elemental land affinity multiplier matching `land_qi.gd:80-165` (`RC5B-P1-06`).
pub(crate) fn compute_land_match_mult(
    person: &PersonRecord,
    gd: &GameData,
    place: &PlaceRecord,
) -> f64 {
    let Some(qi) = place.qi.as_ref().and_then(Value::as_object) else {
        return 1.0;
    };
    let Some(shares) = qi.get("shares").and_then(Value::as_object) else {
        return 1.0;
    };
    let variants = qi.get("variants").and_then(Value::as_object);
    let mr = &gd.world_map_config.match_rules;
    let k = mr
        .get("match_gain")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let unowned = mr
        .get("match_unowned_rate")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let land_min = mr
        .get("match_land_min")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.8);
    let stack_min = mr
        .get("match_stack_min")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.8);
    let share_cap_l3 = mr
        .get("share_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(80.0);
    let match_cap_l3 = mr
        .get("match_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.3);

    let lc = LinhCan::from_person(person);
    let elem_q = |e: &str| -> f64 {
        let p = lc.purity(e);
        if p <= 0.0 {
            return 0.0;
        }
        let owned = lc.elements.contains_key(e) || lc.variants.contains_key(e);
        (if owned { 1.0 } else { unowned }) * p / 100.0
    };

    let mut sum = 0.0_f64;
    if !gd.land_element_means.is_empty() {
        for (e, &mu_e) in gd.land_element_means.iter() {
            let q = elem_q(e);
            if q > 0.0 {
                let s_val = shares
                    .get(e)
                    .or_else(|| variants.and_then(|v| v.get(e)))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                // `world_provinces.json` stores `land_element_means` in `0..100` percentage points,
                // whereas `world_continent.json` `mu` uses `0..1` fractions.
                let mu_frac = if mu_e > 1.0 { mu_e / 100.0 } else { mu_e };
                sum += q * (s_val / 100.0 - mu_frac);
            }
        }
    } else {
        for (e, v) in shares {
            let q = elem_q(e);
            if q > 0.0 {
                let s_val = v.as_f64().unwrap_or(0.0);
                sum += q * (s_val / 100.0 - 0.2);
            }
        }
    }
    let mut total = (1.0 + k * sum).max(land_min);
    if let Some(Value::Array(l3_items)) = qi.get("layer3") {
        let mut l3 = 0.0_f64;
        for item in l3_items {
            if item.get("active").and_then(Value::as_bool) != Some(true) {
                continue;
            }
            if let Some(push_map) = item.get("push").and_then(Value::as_object) {
                for (e, pv) in push_map {
                    let q = elem_q(e);
                    if q > 0.0 {
                        l3 += k * q * pv.as_f64().unwrap_or(0.0).min(share_cap_l3) / 100.0;
                    }
                }
            }
        }
        if l3 > 0.0 {
            total += l3.min(match_cap_l3);
        }
    }
    // T-045 / RC-034: Layer-2 (`qi_channel`) and active Layer-1 (`private_spring`, `focus_array`)
    // share pushes feed Formula B land affinity without layer caps (`scale-without-caps.md`).
    let at_home_pid =
        (person.home_id.as_deref() == Some(place.id.as_str())).then_some(person.id.as_str());
    let (l2_pushes, l1_pushes) =
        share_work_pushes(gd, place, at_home_pid, person.extras.get("dormant_works"));
    for (e, push) in l2_pushes.iter().chain(l1_pushes.iter()) {
        let q = elem_q(e);
        if q > 0.0 && *push > 0.0 {
            total += k * q * *push / 100.0;
        }
    }
    total.max(stack_min)
}

/// Steps player Natal Treasure nourishment once per season, porting oracle
/// `refinery.gd::step_natal_nourishment` (`game_session.gd:1724`, `RC5B-P1-11`, `RC15-5B-15`):
/// the attunement season is skipped, an unequipped natal bond breaks, a lost/destroyed item
/// severs with `natal_break_heart_demon` (`+8` `tam_ma`), an unslotted item pauses, and the
/// tick is `+2` with Capability #3 (else `+1`).
pub(super) fn step_player_natal_nourishment(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    abs_s: i64,
    graphs: crate::views::fight::fight_compile::CompileGraphs<'_>,
) {
    let Some(p) = db.people.get_mut(player_id) else {
        return;
    };
    let attuned = p
        .extras
        .shift_remove("natal_attuned_this_season")
        .and_then(|v| v.as_i64());
    let Some(natal_s) = p.natal_item_id.clone().filter(|s| !s.is_empty()) else {
        return;
    };
    if attuned == Some(abs_s) {
        return;
    }
    let pid_s = player_id.to_string();
    let valid_item = parse_prefixed_id::<sim_core::ItemId>("i", &natal_s)
        .and_then(|iid| db.items.get(iid))
        .is_some_and(|it| {
            it.owner_id.as_deref() == Some(pid_s.as_str())
                && it.lost != Some(true)
                && !it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
        });
    let Some(p) = db.people.get(player_id) else {
        return;
    };
    let equipped = sim_rules::items::slots::extract_equipped_ids(p).contains(&natal_s);
    let sever = !valid_item || !equipped;
    if sever {
        let hd = if valid_item {
            0.0
        } else {
            gd.and_then(|d| d.crafting_refining.config.get("natal_break_heart_demon"))
                .and_then(DataVal::as_f64)
                .unwrap_or(8.0)
        };
        let natal_it = parse_prefixed_id::<sim_core::ItemId>("i", &natal_s)
            .filter(|_| valid_item)
            .and_then(|iid| db.items.get(iid).cloned());
        if let Some(p) = db.people.get_mut(player_id) {
            sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(
                p,
                &natal_s,
                natal_it.as_ref(),
                gd,
            );
            p.natal_item_id = None;
            p.natal_seasons = None;
            p.natal_base_seasons = None;
            p.natal_anchor_season = None;
            p.natal_paused = None;
            p.tam_ma += hd;
        }
        return;
    }
    let unslotted = gd.is_some_and(|d| natal_unslotted(db, d, player_id, &natal_s, graphs));
    let Some(p) = db.people.get_mut(player_id) else {
        return;
    };
    if unslotted {
        p.natal_paused = Some(true);
        return;
    }
    p.natal_paused = Some(false);
    let delta = if sim_world::build_gen::person_has_capability(p, 3) {
        2.0
    } else {
        1.0
    };
    p.natal_seasons = Some(p.natal_seasons.unwrap_or(0.0) + delta);
}

/// `true` when `EquipSlots::controlled_linear` leaves `natal_id` without a slot (pauses nourishment).
fn natal_unslotted(
    db: &WorldDb,
    gd: &GameData,
    pid: PersonId,
    natal_id: &str,
    graphs: crate::views::fight::fight_compile::CompileGraphs<'_>,
) -> bool {
    use sim_rules::items::{EquipConfig, LinearControlOptions, controlled_linear};
    let Some(person) = db.people.get(pid) else {
        return false;
    };
    let sheet = crate::views::fight::fight_compile::build_full_sheet(person, db, gd, graphs);
    let owned: Vec<sim_data::ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid).cloned())
        .collect();
    let eq_ids = sim_rules::items::slots::extract_equipped_ids(person);
    let owned_cfg;
    let cfg = match graphs.equip_config {
        Some(c) => c,
        None => {
            owned_cfg = EquipConfig::from_game_data(gd);
            &owned_cfg
        }
    };
    let ctrl = controlled_linear(
        person,
        gd,
        &owned,
        &eq_ids,
        &LinearControlOptions {
            raw_than_thuc: sim_rules::character::rules::than_thuc_unscaled(person, gd, &sheet),
            non_item_than_thuc_pct: sheet.total_except_kind(
                "than_thuc_pct",
                sim_rules::character::stat_sheet::ModKind::Item,
            ),
            extra_artifact_slots: sim_core::gmath::floori(sheet.total("artifact_slots")),
            single_artifact: sheet.has_flag("single_artifact"),
            cfg,
        },
    );
    !ctrl.slot_of.contains_key(natal_id) || ctrl.unslotted.iter().any(|u| u == natal_id)
}

/// Steps player-owned Spirit Beasts, Spirit Insect Colonies, and heir cave-abode reattunement
/// once per season (`RC17-5B-03`, `IC-W17-M2-07`, `RC16-5B-09`).
pub(super) fn step_player_beasts_season(
    db: &mut WorldDb,
    gd: &GameData,
    player_id: PersonId,
    spy: u32,
    graphs: crate::views::fight::fight_compile::CompileGraphs<'_>,
) {
    super::helpers_beasts::step_player_beasts_and_colonies(db, gd, player_id, spy, graphs);
    // RC16-5B-03 / IC-W16-M2-02: `sim-world::provinces::cave_abode::npc_season` (`player_abode_season`
    // in Step #12 `S6_abode`) is the SOLE owner of player cave-abode grade upkeep & `claim_season` grace.
    // RC16-5B-09 / IC-W16-M2-03: settle any pending heir cave-abode reattunement once per season.
    let _ = sim_story::succession::settle_abode_reattune(db, player_id);
}

pub(super) fn resolve_disciple_errands(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    master_id: PersonId,
) {
    let mut completed = Vec::new();
    let master_sect = db.people.get(master_id).and_then(|p| p.parsed_sect_id());
    let me = master_id.to_string();
    let disciples: Vec<PersonId> = db
        .ties_by_person(master_id)
        .iter()
        .filter_map(|&tid| {
            let t = db.ties.get(tid).filter(|t| {
                t.pin
                    .as_ref()
                    .and_then(|p| p.get("su_do"))
                    .and_then(Value::as_str)
                    == Some(me.as_str())
            })?;
            (if t.a == me { &t.b } else { &t.a })
                .parse::<PersonId>()
                .ok()
        })
        .collect();
    for did in disciples {
        let Some(d) = db.people.get_mut(did) else {
            continue;
        };
        if !d.alive {
            d.extras.shift_remove("active_errand");
            d.extras.shift_remove("errand_seasons_left");
            continue;
        }
        let Some(kind) = d
            .extras
            .get("active_errand")
            .and_then(Value::as_str)
            .map(str::to_owned)
        else {
            continue;
        };
        let left = d
            .extras
            .get("errand_seasons_left")
            .and_then(Value::as_i64)
            .unwrap_or(1)
            - 1;
        if left <= 0 {
            d.extras.shift_remove("active_errand");
            d.extras.shift_remove("errand_seasons_left");
            let same_sect = master_sect.filter(|ms| d.parsed_sect_id() == Some(*ms));
            completed.push((
                did,
                kind,
                d.realm_index,
                same_sect.or(master_sect),
                d.location_id.clone(),
            ));
        } else {
            d.extras
                .insert("errand_seasons_left".to_owned(), json!(left));
        }
    }
    for (did, kind, realm_idx, sid_opt, loc_opt) in completed {
        let r_scale = 1.0 + realm_idx.max(0) as f64;
        let (lt, errand_tu_vi, _) = gd.map_or((15.0 * r_scale, 10.0 * r_scale, 2), |d| {
            disciple_errand_params(d, realm_idx, &kind)
        });
        let errand_cfg = gd.and_then(|d| d.sects_members.config.get("disciple_errand"));
        let cp = errand_cfg
            .and_then(|c| c.get("errand_contrib_reward")?.as_f64())
            .unwrap_or(8.0 * r_scale);
        let active_sid = sid_opt.filter(|&sid| {
            db.sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        });
        if let Some(sid) = active_sid {
            pay_from_sect(db, sid, master_id, lt, "errand");
            let _ = change_standing(db, sid, master_id, 1.0, cp);
        } else if let Some(reg) = loc_opt
            .as_deref()
            .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s))
            .and_then(|lid| db.places.get(lid))
            .and_then(|pl| pl.region_id.clone())
        {
            // Rogue-master errands draw reward LT from the local regional market pool respecting
            // `pool_reserve_floor` (`RC05-P1-32`, `RC16-5B-18`).
            let mk = sim_world::economy::market_of_region(db, &reg);
            if let Some(msid) = db
                .markets
                .get(&mk)
                .and_then(|m| m.fields.get("sect_id"))
                .and_then(Value::as_str)
                .map(str::to_owned)
            {
                let mkey = sim_state::MarketKey(msid);
                let floor = db.ledger.pool_reserve_floor(&mkey);
                let _ = db.ledger.transfer_above_floor(
                    &Holder::Pool(mkey),
                    &purse_holder(db, master_id),
                    lt,
                    floor,
                    &MoneyCause::Moved("errand".to_owned()),
                );
            }
        }
        // Grant a gathered herb matched to location/tier using real `gd.items_herbs` (`RC505-P2-09`).
        if matches!(kind.as_str(), "gather" | "herb" | "forage")
            && let Some(data) = gd
            && let Some(hdef) = pick_errand_herb(db, data, loc_opt.as_deref(), realm_idx)
            && let Some(iid) = sim_core::ItemId::from_u32(db.alloc_id("items"))
        {
            db.upsert_item(
                iid,
                sim_data::ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(hdef.id.clone()),
                    name: Some(hdef.name.clone()),
                    kind: Some("herb".to_owned()),
                    owner_id: Some(master_id.to_string()),
                    qty: Some(1.0),
                    value: Some(hdef.base_value.max(1.0)),
                    ..sim_data::ItemRecord::default()
                },
            );
        }
        let tu_vi_gain = errand_cfg
            .and_then(|c| c.get("errand_tu_vi_reward")?.as_f64())
            .unwrap_or(errand_tu_vi);
        apply_tu_vi_gain(db, gd, did, tu_vi_gain.max(0.0));
    }
}

/// Grants cultivation through `tu_vi_step_plan`, so level-ups, tree points and the bottleneck
/// clamp all apply (`RC15-5B-34`); without `GameData` only the raw tu vi is added.
fn apply_tu_vi_gain(db: &mut WorldDb, gd: Option<&GameData>, pid: PersonId, gain: f64) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    let Some(gd) = gd else {
        p.tu_vi += gain;
        return;
    };
    let plan = tu_vi_step_plan(p, gd, gain);
    p.tu_vi = plan.tu_vi;
    p.level = plan.level;
    p.level_peak = p.level_peak.max(plan.level);
    p.stage = plan.stage;
    if plan.tree_points_gained > 0 {
        p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
    }
}

/// Stone purse of `pid`: `Holder::Player` only for the embodied player (`RC15-5B-33`).
fn purse_holder(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

fn pay_from_sect(db: &mut WorldDb, sid: SectId, pid: PersonId, amt: f64, cause: &str) {
    let to = purse_holder(db, pid);
    let pay = amt.min(db.ledger.balance(&Holder::Sect(sid)).max(0.0));
    if pay > 0.0 {
        let _ = db.ledger.transfer(
            &Holder::Sect(sid),
            &to,
            pay,
            &MoneyCause::Moved(cause.to_owned()),
        );
    }
}

/// Authoritative yearly sect stipend `(yearly_lt, yearly_cp, rank_mult)` resolved strictly from
/// `assets/data/session_actions.json` (`sect` section), unifying ticker payouts and `SectView`
/// (`T-066`).
#[must_use]
pub(crate) fn compute_player_sect_stipend(
    gd: Option<&GameData>,
    realm_index: i64,
    raw_rank: &str,
) -> (f64, f64, f64) {
    const FALLBACK_SLUGS: [&str; 5] = ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"];
    const FALLBACK_BASE_LT: [f64; 5] = [12.0, 80.0, 200.0, 1_300.0, 10_000.0];
    let max_r = gd
        .filter(|d| !d.realms.is_empty())
        .map_or(4_usize, |d| d.realms.len() - 1);
    let r_idx = (realm_index.max(0) as usize).min(max_r);
    let slug = gd
        .and_then(|d| d.realms.iter().nth(r_idx).map(|(_, _, r)| r.id.as_str()))
        .unwrap_or(FALLBACK_SLUGS[r_idx.min(4)]);
    let clean_rank = raw_rank.trim();
    let lookup_rank = if clean_rank.is_empty() {
        "ngoai_mon".to_owned()
    } else {
        crate::views::canonical_sect_rank_slug(clean_rank)
    };
    let fb_rank = if lookup_rank == "chan_truyen" {
        "chan_truyen"
    } else {
        sim_world::sects::succession::canonical_ladder_rank(&lookup_rank)
    };
    let cfg = gd.and_then(|d| d.session_actions.sections.get("sect"));
    let num = |k: &str, sub: &str| cfg.and_then(|s| s.get(k)?.get(sub)?.as_f64());
    let base_lt = num("stipend_per_year_by_realm", slug)
        .unwrap_or(FALLBACK_BASE_LT[r_idx.min(4)])
        .max(0.0);
    let fallback_mult = match fb_rank {
        "tong_chu" => 3.0,
        "truong_lao" => 2.5,
        "chan_truyen" => 2.0,
        "noi_mon" => 1.5,
        _ => 1.0,
    };
    let rank_mult = num("stipend_rank_mult", &lookup_rank)
        .or_else(|| num("stipend_rank_mult", fb_rank))
        .unwrap_or(fallback_mult)
        .max(0.0);
    let fallback_cp = match fb_rank {
        "tong_chu" => 100.0,
        "truong_lao" => 70.0,
        "chan_truyen" => 45.0,
        "noi_mon" => 25.0,
        _ => 10.0,
    };
    let yearly_cp = num("stipend_contribution_per_year_by_rank", &lookup_rank)
        .or_else(|| num("stipend_contribution_per_year_by_rank", fb_rank))
        .unwrap_or(fallback_cp)
        .max(0.0)
        .round();
    let yearly_lt = (base_lt * rank_mult).round();
    (yearly_lt, yearly_cp, rank_mult)
}

pub(crate) fn pay_player_sect_stipend(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
) {
    let Some((sid, realm_idx, rank)) = db.people.get(player_id).and_then(|p| {
        let sid = p.parsed_sect_id()?;
        db.sects
            .get(sid)
            .is_some_and(sim_world::sects::is_sect_active)
            .then_some(())?;
        Some((
            sid,
            p.realm_index,
            p.sect_rank
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("ngoai_mon")
                .to_owned(),
        ))
    }) else {
        return;
    };
    let (yearly_lt, yearly_cp, _) = compute_player_sect_stipend(gd, realm_idx, &rank);
    pay_from_sect(db, sid, player_id, yearly_lt, "stipend");
    let _ = change_standing(db, sid, player_id, 0.5, yearly_cp);
}

fn pick_errand_herb<'a>(
    db: &WorldDb,
    gd: &'a GameData,
    loc_opt: Option<&str>,
    realm_idx: i64,
) -> Option<&'a sim_data::HerbDef> {
    let place_opt = loc_opt
        .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid));
    if let Some(pl) = place_opt {
        if let Some(main_h) = pl.herb_site.as_ref().and_then(|hs| hs.main_herb.as_deref())
            && let Some(hdef) = gd.items_herbs.herbs.get_by_key(main_h)
        {
            return Some(hdef);
        }
        if let Some(grounds) = pl.herb_grounds.as_deref()
            && let Some(best) = grounds
                .iter()
                .max_by(|a, b| a.fit.total_cmp(&b.fit).then_with(|| b.herb.cmp(&a.herb)))
            && let Some(hdef) = gd.items_herbs.herbs.get_by_key(&best.herb)
        {
            return Some(hdef);
        }
    }
    let max_rarity = (realm_idx.max(0) + 1) as u32;
    gd.items_herbs
        .herbs
        .iter()
        .find(|(_, _, h)| h.rarity <= max_rarity)
        .or_else(|| gd.items_herbs.herbs.iter().next())
        .map(|(_, _, h)| h)
}

/// Credits Karma once per life, guarding on `sandbox_latched` in `db` (`RC16-5B-17`) and
/// computing real Gen 2+ `fresh_bonus` (`T-022`, `RC-003`).
pub(crate) fn credit_player_death_karma_checked(
    db: &WorldDb,
    gd: Option<&GameData>,
    session: &mut SessionState,
    person: &PersonRecord,
    ascended: bool,
) {
    if crate::ticker::helpers_state::is_sandbox_authorized(session, db) {
        return;
    }
    let fresh =
        crate::views::lifecycle::compute_fresh_karma_award(db, gd, session, person, ascended);
    use crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life as ol;
    let ol_earned = ol::credit_one_life_milestones_into_session(db, gd, session, person);
    let earned = credit_player_death_karma_with_fresh(gd, session, person, ascended, fresh.total)
        .saturating_add(ol_earned);
    if !fresh.newly_credited.is_empty() {
        let mut cred_map = session
            .knowledge
            .get("fresh_karma_credited")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for ck in fresh.newly_credited {
            cred_map.insert(ck, Value::Bool(true));
        }
        session
            .knowledge
            .insert("fresh_karma_credited".to_owned(), Value::Object(cred_map));
    }
    if !fresh.breakdown.is_empty() {
        session
            .last_death
            .insert("fresh_karma_breakdown".to_owned(), json!(fresh.breakdown));
    }
    session
        .last_death
        .insert("fresh_karma_bonus".to_owned(), json!(fresh.total));
    session
        .last_death
        .insert("karma_earned".to_owned(), json!(earned));
}

/// Credits Karma once per life reading `known_per_karma` from `gd.meta_codex` (`RC505-P2-09`).
fn credit_player_death_karma_with_fresh(
    gd: Option<&GameData>,
    session: &mut SessionState,
    person: &PersonRecord,
    ascended: bool,
    fresh_bonus: i64,
) -> i64 {
    let bm = person.birth_mode.as_deref().unwrap_or("thien_dinh");
    let tainted = session.cheated
        || session.playthrough_mode == "sandbox"
        || session.playthrough_mode == "observer";
    // RC14-5B-13: prefer canonical `session.start_realm_this_life`, falling back to `heir_baselines`.
    let start_realm = if session.start_realm_this_life > 0 {
        session.start_realm_this_life
    } else {
        session
            .heir_baselines
            .get("start_realm")
            .and_then(Value::as_i64)
            .unwrap_or(0)
    };
    let known_per_karma = gd
        .and_then(|d| d.meta_codex.config.get("known_per_karma"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(6);
    let earned = compute_death_karma(&DeathKarmaRequest {
        playthrough_mode: &session.playthrough_mode,
        birth_mode: bm,
        tainted,
        r_max: person.realm_index,
        is_heir_life: session.is_heir_life,
        start_realm,
        k_new: session.k_new_this_life.max(0),
        known_per_karma,
        ascended,
        fresh_bonus,
    });
    if earned > 0 {
        session.karma = session.karma.saturating_add(earned);
    }
    earned
}

/// Clears all pending mortal modal fields and DB pending event (`RC505-P1-21`).
pub(crate) fn clear_player_modals(db: &mut WorldDb, session: &mut SessionState) {
    // Schema parity: an idle event modal is `{}` (`RC15-5B-37`).
    // In-memory canonical "no event" is `Null` (matches `post_load_normalize`); saves write `{}`.
    session.pending_event = Value::Null;
    sim_story::events::pulse::clear_pending_event(db);
    session.pending_meta = Value::Null;
    session.pending_mercy = Value::Null;
    session.pending_perk_offer.clear();
    session.pending_perk_context.clear();
    session.pending_way_glimpse = Value::Null;
    session.pending_tribulation_reward = Value::Null;
}

pub(super) struct PlayerDeathArgs<'a> {
    pub(super) pid: PersonId,
    pub(super) person: &'a PersonRecord,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) ties_cfg: &'a TiesConfig,
    pub(super) econ_cfg: &'a EconomyConfig,
}

/// Finalizes player old-age death: clears modals/sealing job, removes from sect, flushes
/// `run_s8b_ties`, releases/holds beasts, settles estate (when not continuing), and logs event.
pub(super) fn finalize_player_old_age_death(
    db: &mut WorldDb,
    gd: &GameData,
    session: &mut SessionState,
    args: &PlayerDeathArgs<'_>,
) {
    let PlayerDeathArgs {
        pid,
        person,
        year,
        season,
        ties_cfg,
        econ_cfg,
    } = *args;
    let pid_s = pid.to_string();
    let estate = db.ledger.balance(&Holder::Player);
    let is_continue = session.playthrough_mode == "continue";
    if let Some(p) = db.people.get_mut(pid) {
        p.death_cause = Some("old_age".to_owned());
        p.death_year = Some(i64::from(year));
        p.estate_at_death = Some(json!(estate));
        p.extras.insert("death_season".to_owned(), json!(season));
    }
    settle_player_death_world_effects(PlayerDeathSettlement {
        db,
        gd: Some(gd),
        pid,
        year,
        season,
        cause: "old_age",
        killer_id: None,
        defer_for_continue_heir: is_continue,
        ties_cfg: Some(ties_cfg),
        econ_cfg: Some(econ_cfg),
    });
    clear_player_modals(db, session);
    session.life_over = true;
    session.playthrough_status = if is_continue { "succession" } else { "ended" }.to_owned();
    session.epitaph = format!("Lifespan exhausted at age {}", person.age as i64);
    credit_player_death_karma_checked(db, Some(gd), session, person, false);
    let raw_eid = db.alloc_id("events");
    if let Some(eid) = EventId::from_u32(raw_eid) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("player_old_age_death".to_owned()),
                text: session.epitaph.clone(),
                news: Some(true),
                people: vec![Value::String(pid_s)],
                ..EventRecord::default()
            },
        );
    }
}
