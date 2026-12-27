//! Beast Tide / Demonic Incursion region scoring, province hazard propagation,
//! vassal loyalty pressure, per-occurrence defense tags, and bounty duration trimming
//! (`RC4B-P1-01`, `RC4B-P2-09`, `RC4B-P2-18`).

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_core::{SectId, fnv1a_64_str};
use sim_data::EventFlagRecord;
use sim_rules::text::ProseComposer;
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use super::CYCLE_BEAST_TIDE;
use super::select::set_world_flag;
use super::state::{EvergreenState, load_state, save_state};

/// Crisis duration in seasons (`evergreen_world_cycles.gd:1501`: `crisis_duration_seasons: 8`).
pub(super) const CRISIS_DURATION_SEASONS: i64 = 8;
/// Vassal loyalty penalty applied to a restless minor vassal in the struck region (`4.0`).
const VASSAL_LOYALTY_PENALTY: f64 = 4.0;
/// Raw Beast Tide hazard multiplier (`evergreen_world_cycles.gd`).
const BEAST_TIDE_HAZARD_MULT: f64 = 1.5;
/// Raw Demonic Incursion hazard multiplier (`evergreen_world_cycles.gd`).
const DEMONIC_INCURSION_HAZARD_MULT: f64 = 1.65;

/// Output of firing a Beast Tide or Demonic Incursion cycle.
pub(super) struct CrisisTriggerOutput {
    pub(super) ev_type: &'static str,
    pub(super) text_vi: String,
    pub(super) text_en: String,
    pub(super) touched_places: Vec<String>,
}

struct RegionPick {
    reg_id: String,
    at_war: bool,
    ma_count: usize,
    low_loy_vassals: Vec<SectId>,
}

fn pick_crisis_region(
    db: &WorldDb,
    seed: u64,
    occ_idx: u32,
    prev_reg_id: &str,
    region_hint: &str,
) -> RegionPick {
    let mut low_loy_by_reg: BTreeMap<String, usize> = BTreeMap::new();
    let mut low_loy_vassals_by_reg: BTreeMap<String, Vec<SectId>> = BTreeMap::new();
    let mut ma_by_reg: BTreeMap<String, usize> = BTreeMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref().unwrap_or("active") != "active" {
            continue;
        }
        let Some(srid) = s.region_id.as_deref().filter(|r| !r.is_empty()) else {
            continue;
        };
        if s.alignment.as_deref() == Some("ma") {
            let entry = ma_by_reg.entry(srid.to_owned()).or_insert(0);
            *entry += 1;
        }
        if s.kind.as_deref() == Some("minor") {
            let loy = s.loyalty.unwrap_or(60.0);
            let lstate = s
                .loyalty_state
                .as_ref()
                .and_then(Value::as_str)
                .unwrap_or("");
            if loy <= 35.0 || matches!(lstate, "restless" | "defiant" | "rebelling") {
                let cnt = low_loy_by_reg.entry(srid.to_owned()).or_insert(0);
                *cnt += 1;
                low_loy_vassals_by_reg
                    .entry(srid.to_owned())
                    .or_default()
                    .push(sid);
            }
        }
    }

    let mut beasts_by_reg: BTreeMap<String, usize> = BTreeMap::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || !p.is_beast || p.owner_id.as_deref().is_some_and(|o| !o.is_empty()) {
            continue;
        }
        if let Some(pl) = p
            .location_id
            .as_deref()
            .and_then(crate::data_cache::parse_place_id_any)
            .and_then(|id| db.places.get(id))
            && let Some(rid) = pl.region_id.as_deref().filter(|r| !r.is_empty())
        {
            let cnt = beasts_by_reg.entry(rid.to_owned()).or_insert(0);
            *cnt += 1;
        }
    }

    let mut regs: Vec<(&str, &str)> = db
        .regions
        .iter()
        .map(|(_, r)| {
            let holder = r.holder.as_ref().and_then(Value::as_str).unwrap_or("");
            (r.id.as_str(), holder)
        })
        .collect();
    regs.sort_by(|a, b| a.0.cmp(b.0));

    if !region_hint.is_empty()
        && let Some(&(_, holder)) = regs.iter().find(|(rid, _)| *rid == region_hint)
    {
        let at_war =
            !holder.is_empty() && crate::events::conditions_custom::sect_at_war(db, holder);
        let mut vassals = low_loy_vassals_by_reg
            .get(region_hint)
            .cloned()
            .unwrap_or_default();
        vassals.sort_by(|a, b| a.cmp_numeric(*b));
        return RegionPick {
            reg_id: region_hint.to_owned(),
            at_war,
            ma_count: ma_by_reg.get(region_hint).copied().unwrap_or(0),
            low_loy_vassals: vassals,
        };
    }

    let mut best_reg = String::new();
    let mut best_score = i64::MIN;
    let mut best_tie = 0_u64;
    let mut best_at_war = false;
    let mut best_ma = 0usize;
    let multi_reg = regs.len() > 1;

    for (rid, holder) in regs {
        let at_war =
            !holder.is_empty() && crate::events::conditions_custom::sect_at_war(db, holder);
        let low_loy_n = low_loy_by_reg.get(rid).copied().unwrap_or(0) as i64;
        let ma_n = ma_by_reg.get(rid).copied().unwrap_or(0);
        let beast_n = beasts_by_reg.get(rid).copied().unwrap_or(0) as i64;
        let mut sc = (if at_war { 40 } else { 0 })
            + low_loy_n * 25
            + (ma_n as i64) * 15
            + (beast_n * 3).min(18);
        if multi_reg && !prev_reg_id.is_empty() && rid == prev_reg_id {
            sc -= 35;
        }
        let tie_h = fnv1a_64_str(&format!("{seed}:eg_bt:{occ_idx}:{rid}")) & 0x3fff_ffff;
        if sc > best_score || (sc == best_score && tie_h > best_tie) {
            best_score = sc;
            best_tie = tie_h;
            best_reg = rid.to_owned();
            best_at_war = at_war;
            best_ma = ma_n;
        }
    }

    let mut vassals = low_loy_vassals_by_reg
        .get(&best_reg)
        .cloned()
        .unwrap_or_default();
    vassals.sort_by(|a, b| a.cmp_numeric(*b));
    RegionPick {
        reg_id: best_reg,
        at_war: best_at_war,
        ma_count: best_ma,
        low_loy_vassals: vassals,
    }
}

/// Fires a Beast Tide or Demonic Incursion cycle matching `evergreen_world_cycles.gd:1400-1605`.
pub(super) fn trigger_crisis_cycle(
    db: &mut WorldDb,
    st: &mut EvergreenState,
    cycle_id: &str,
    count: u32,
    region_hint: &str,
    forced: bool,
    ctx: &TickCtx,
) -> CrisisTriggerOutput {
    let occ_idx = (st.counts.get(CYCLE_BEAST_TIDE).copied().unwrap_or(0)
        + st.forced_counts.get(CYCLE_BEAST_TIDE).copied().unwrap_or(0)
        + st.counts.get("demonic_incursion").copied().unwrap_or(0)
        + st.forced_counts
            .get("demonic_incursion")
            .copied()
            .unwrap_or(0))
    .max(1);
    let pick = pick_crisis_region(
        db,
        ctx.seed,
        occ_idx,
        &st.last_crisis_region_id,
        region_hint,
    );
    let reg_id = pick.reg_id;
    let is_demon = if cycle_id == "demonic_incursion" {
        true
    } else if forced {
        false
    } else {
        pick.ma_count > 0 && (pick.at_war || !occ_idx.is_multiple_of(2))
    };
    let kind_tag = if is_demon {
        "demonic_incursion"
    } else {
        CYCLE_BEAST_TIDE
    };
    let hazard_mult = if is_demon {
        DEMONIC_INCURSION_HAZARD_MULT
    } else {
        BEAST_TIDE_HAZARD_MULT
    };
    let danger_bonus = 1_i64;
    let expires = ctx.abs_season + CRISIS_DURATION_SEASONS;

    // Collect visible non-hidden places in `reg_id` sorted numerically by `PlaceId` and pick
    // `anchor_place` via seeded local RNG (`RC15-4B-P3-09`, `evergreen_world_cycles.gd:1495`).
    let mut visible_ids: Vec<sim_core::PlaceId> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            !pl.hidden.unwrap_or(false)
                && (reg_id.is_empty() || pl.region_id.as_deref() == Some(reg_id.as_str()))
        })
        .map(|(pl_id, _)| pl_id)
        .collect();
    visible_ids.sort_by(|a, b| a.cmp_numeric(*b));
    let (anchor_place, touched_places) = if visible_ids.is_empty() {
        (String::new(), Vec::new())
    } else {
        let mut lrng = sim_core::GodotPcg32::keyed(
            ctx.seed,
            &format!("eg_crisis_anchor:{kind_tag}:{reg_id}:{occ_idx}"),
        );
        let pick_i = lrng.rand_bounded(visible_ids.len() as u32) as usize;
        let anchor_id = visible_ids[pick_i];
        let anchor = format!("l{}", anchor_id.as_u32());
        let mut touched = vec![anchor.clone()];
        for &pl_id in &visible_ids {
            if touched.len() >= 4 {
                break;
            }
            if pl_id != anchor_id {
                touched.push(format!("l{}", pl_id.as_u32()));
            }
        }
        (anchor, touched)
    };

    let reg_name = db
        .regions
        .iter()
        .find(|(_, r)| r.id == reg_id)
        .map_or_else(|| reg_id.clone(), |(_, r)| r.name.clone());

    let defense_tag = if reg_id.is_empty() {
        String::new()
    } else {
        format!("evergreen_defense_{kind_tag}_{reg_id}_{occ_idx}")
    };

    if !reg_id.is_empty() {
        st.last_crisis_region_id = reg_id.clone();
        let hazard_payload = json!({
            "kind": kind_tag,
            "year": ctx.year,
            "region_id": reg_id,
            "place_id": anchor_place,
            "hazard_mult": hazard_mult,
            "danger_bonus": danger_bonus,
            "defense_quest_tag": defense_tag,
            "defense_quest_active": true,
            "expires_season": expires,
            "cycle_index": occ_idx,
        });
        for (_, r) in db.regions.iter_mut() {
            if r.id == reg_id {
                r.extras
                    .insert("crisis_pressure".to_owned(), hazard_payload.clone());
            }
        }
        // Update `provinces[..]["beast_tide_hazard"]` for every province in `reg_id` (`RC4B-P2-18`).
        for (_, prov) in db.provinces.iter_mut() {
            if prov.region_id == reg_id {
                prov.extras
                    .insert("beast_tide_hazard".to_owned(), hazard_payload.clone());
            }
        }
        // Apply `vassal_loyalty_penalty: 4.0` to the first low-loyalty minor vassal in `reg_id` (`RC4B-P2-18`).
        if let Some(&vsid) = pick.low_loy_vassals.first()
            && let Some(vs) = db.sects.get_mut(vsid)
        {
            let new_loy = (vs.loyalty.unwrap_or(30.0) - VASSAL_LOYALTY_PENALTY).max(0.0);
            let has_lord = vs.lord_id.as_deref().is_some_and(|l| !l.is_empty());
            vs.loyalty = Some(new_loy);
            vs.loyalty_state = Some(Value::String(
                sim_world::sects::loyalty_state(new_loy, has_lord).to_owned(),
            ));
        }

        // Regional beast-tide flag (`RC4B-P2-18`).
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:world|evergreen_beast_tide_region_{reg_id}"),
            kind: "flag".to_owned(),
            scope_id: "world".to_owned(),
            name: format!("evergreen_beast_tide_region_{reg_id}"),
            value: Value::String(kind_tag.to_owned()),
            expires_season: Some(expires),
            ..EventFlagRecord::default()
        });
        // Per-occurrence defense quest flag (`RC4B-P1-01`).
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:world|evergreen_defense_quest_region_{reg_id}"),
            kind: "flag".to_owned(),
            scope_id: "world".to_owned(),
            name: format!("evergreen_defense_quest_region_{reg_id}"),
            value: json!({
                "tag": defense_tag,
                "kind": kind_tag,
                "region_id": reg_id,
                "place_id": anchor_place,
                "hazard_mult": hazard_mult,
                "danger_bonus": danger_bonus,
                "expires_season": expires,
            }),
            expires_season: Some(expires),
            ..EventFlagRecord::default()
        });
    }

    // Preserve longer active `beast_tide_active` expiry via `existing.max(expires)` (`RC4B-P2-09`).
    let existing_exp = db
        .event_store
        .get_flag("flag:world|beast_tide_active")
        .and_then(|f| f.expires_season)
        .unwrap_or(-1);
    set_world_flag(db, "beast_tide_active", existing_exp.max(expires));

    st.active_cycles.push(json!({
        "cycle_id": cycle_id,
        "kind": kind_tag,
        "region_id": reg_id,
        "place_id": anchor_place,
        "hazard_mult": hazard_mult,
        "danger_bonus": danger_bonus,
        "defense_quest_tag": defense_tag,
        "cycle_index": occ_idx,
        "expires_season": expires,
    }));

    let (ev_type, text_vi, text_en) = if is_demon {
        let subj = if reg_name.is_empty() {
            "biên cương"
        } else {
            &reg_name
        };
        let subj_en = if reg_name.is_empty() {
            "the frontier"
        } else {
            &reg_name
        };
        (
            "evergreen_demonic_incursion",
            format!(
                "{subj} hứng chịu ma triều xâm lấn năm {}, các tông phái khẩn cấp ứng chiến.",
                ctx.year
            ),
            format!(
                "{subj_en} faced a sweeping demonic incursion in {} as frontier defenses rallied.",
                ctx.year
            ),
        )
    } else {
        let (vi, en) = ProseComposer::compose_evergreen(
            &format!("bt:{count}"),
            CYCLE_BEAST_TIDE,
            if reg_name.is_empty() {
                "biên cương"
            } else {
                &reg_name
            },
            ctx.year,
        );
        ("evergreen_beast_tide", vi, en)
    };

    CrisisTriggerOutput {
        ev_type,
        text_vi,
        text_en,
        touched_places,
    }
}

/// Trims remaining duration of an active Beast Tide / Demonic Incursion in `region_id` by 1 season
/// (floor `abs_season + 1`), syncing `crisis_pressure`, `provinces[..]["beast_tide_hazard"]`,
/// `flag:world|evergreen_defense_quest_region_<rid>` (both `expires_season` and `value["expires_season"]`),
/// `flag:world|evergreen_beast_tide_region_<rid>`, and `flag:world|beast_tide_active`
/// (`RC04-P1-23`, `RC4B-P2-09`, `RC4B-P2-18`).
pub fn record_defense_bounty_completed(db: &mut WorldDb, region_id: &str, abs_season: i64) -> bool {
    if region_id.is_empty() || abs_season < 0 {
        return false;
    }
    let mut new_exp_opt = None;
    for (_, reg) in db.regions.iter_mut() {
        if reg.id != region_id {
            continue;
        }
        let Some(cp) = reg
            .extras
            .get_mut("crisis_pressure")
            .and_then(Value::as_object_mut)
        else {
            return false;
        };
        let old_exp = cp
            .get("expires_season")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        if old_exp <= abs_season {
            return false;
        }
        let new_exp = (abs_season + 1).max(old_exp - 1);
        cp.insert("expires_season".to_owned(), json!(new_exp));
        let done = cp
            .get("defense_bounties_completed")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + 1;
        cp.insert("defense_bounties_completed".to_owned(), json!(done));
        new_exp_opt = Some(new_exp);
        break;
    }
    let Some(new_exp) = new_exp_opt else {
        return false;
    };

    for (_, prov) in db.provinces.iter_mut() {
        if prov.region_id == region_id
            && let Some(haz) = prov
                .extras
                .get_mut("beast_tide_hazard")
                .and_then(Value::as_object_mut)
        {
            haz.insert("expires_season".to_owned(), json!(new_exp));
        }
    }

    let mut st = load_state(db);
    let mut max_tide_exp: Option<i64> = None;
    for cyc in &mut st.active_cycles {
        if matches!(
            cyc.get("kind").and_then(Value::as_str),
            Some(CYCLE_BEAST_TIDE | "demonic_incursion")
        ) {
            if cyc.get("region_id").and_then(Value::as_str) == Some(region_id)
                && cyc
                    .get("expires_season")
                    .and_then(Value::as_i64)
                    .is_some_and(|exp| exp > abs_season && new_exp < exp)
                && let Some(obj) = cyc.as_object_mut()
            {
                obj.insert("expires_season".to_owned(), json!(new_exp));
            }
            if let Some(exp) = cyc.get("expires_season").and_then(Value::as_i64)
                && exp > abs_season
            {
                max_tide_exp = Some(max_tide_exp.map_or(exp, |cur| cur.max(exp)));
            }
        }
    }
    save_state(db, &st);

    // Sync BOTH `rec.expires_season` AND `rec.value["expires_season"]` (`RC4B-P2-09`).
    let fk = format!("flag:world|evergreen_defense_quest_region_{region_id}");
    if let Some(mut rec) = db.event_store.get_flag(&fk).cloned() {
        rec.expires_season = Some(new_exp);
        if let Some(obj) = rec.value.as_object_mut() {
            obj.insert("expires_season".to_owned(), json!(new_exp));
        }
        db.event_store.set_flag(rec);
    }
    let reg_fk = format!("flag:world|evergreen_beast_tide_region_{region_id}");
    if let Some(mut rec) = db.event_store.get_flag(&reg_fk).cloned() {
        rec.expires_season = Some(new_exp);
        db.event_store.set_flag(rec);
    }
    if let Some(max_exp) = max_tide_exp {
        set_world_flag(db, "beast_tide_active", max_exp);
    } else {
        db.event_store.remove_flag("flag:world|beast_tide_active");
    }
    true
}
