//! `S2_people` breakthrough step-chance modifiers and `DaoLineages` Formula E helpers
//! (`RC16-3B-P1-04`, `IC-W16-M2-07`).
//!
//! Extracted from `demographics/s2_people.rs` to keep `s2_people.rs` comfortably under 780 LOC.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PersonId, gmath};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::WorldDb;

use crate::demographics::s2_people::{
    fast_parse_person_id, fast_parse_place_id, fast_parse_province_id, ht_floor_gate_mult,
    kd_thermostat_mult, na_thermostat_mult, tc_thermostat_mult,
};

const LINEAGE_TIERS: [(f64, f64, f64); 4] = [
    (0.0, 0.0, 0.0),
    (25.0, 0.025, 0.01),
    (100.0, 0.05, 0.02),
    (250.0, 0.08, 0.03),
];
const LINEAGE_CULT_CAP: f64 = 0.08;
const LINEAGE_BT_CAP: f64 = 0.03;
const LINEAGE_MAX_MEMBERS: usize = 16;

#[path = "s2_causality.rs"]
mod s2_causality;
pub use s2_causality::{
    EXTRA_BREAKTHROUGH_CATALYST, EXTRA_BT_CATALYST_REROLL_REALM, EXTRA_DAO_INJURY, S2CatalystMod,
    S2DaoInjuryMod, clear_breakthrough_catalyst, grant_breakthrough_catalyst, inflict_dao_injury,
    read_breakthrough_catalyst, read_dao_injury, s2_causality_stage_and_bt_mults,
    tick_s2_causality_modifiers,
};

/// Snapshot counts and macro flags needed to evaluate `npc_bt_step_chance`.
#[derive(Debug, Clone, Copy)]
pub struct BtStepCtx {
    pub realm_idx: usize,
    pub snap_tc: usize,
    pub snap_kd: usize,
    pub snap_na: usize,
    pub snap_ht: usize,
    pub apply_live_macro: bool,
    pub bt_mult: f64,
}

fn lineage_ids_for_person(p: &PersonRecord) -> Vec<String> {
    let mut ids = Vec::new();
    let mut push = |raw: Option<&str>| {
        if let Some(s) = raw.map(str::trim).filter(|s| !s.is_empty())
            && !ids.iter().any(|x| x == s)
        {
            ids.push(s.to_owned());
        }
    };
    push(p.dao_lineage_id.as_deref());
    push(p.su_mon_lineage_id.as_deref());
    push(p.extras.get("dao_lineage_id").and_then(Value::as_str));
    push(p.extras.get("su_mon_lineage_id").and_then(Value::as_str));
    ids
}

fn lineage_bonuses_from_store(db: &WorldDb, p: &PersonRecord) -> (f64, f64) {
    let Some(store) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("dao_lineages"))
        .and_then(Value::as_object)
    else {
        return (0.0, 0.0);
    };
    let ids = lineage_ids_for_person(p);
    let mut max_cult = 0.0_f64;
    let mut max_bt = 0.0_f64;
    for lid in ids {
        let Some(ld) = store.get(&lid).and_then(Value::as_object) else {
            continue;
        };
        let tier = ld
            .get("renown")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .clamp(0, 3) as usize;
        let blessed = ld.get("blessed").and_then(Value::as_bool).unwrap_or(false);
        let b = f64::from(u8::from(blessed));
        let (_, base_c, base_bt) = LINEAGE_TIERS[tier];
        let c_calc = (base_c + b * 0.02).clamp(0.0, LINEAGE_CULT_CAP);
        let bt_calc = (base_bt + b * 0.01).clamp(0.0, LINEAGE_BT_CAP);
        let c_val = ld
            .get("cult_bonus")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(c_calc);
        let bt_val = ld
            .get("bt_bonus")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(bt_calc);
        max_cult = max_cult.max(c_val);
        max_bt = max_bt.max(bt_val);
    }
    (
        max_cult.clamp(0.0, LINEAGE_CULT_CAP),
        max_bt.clamp(0.0, LINEAGE_BT_CAP),
    )
}

/// Non-stacking `DaoLineages` Formula E breakthrough bonus (`0.0..=0.03`, `IC-W16-M2-07`).
#[must_use]
pub fn s2_lineage_bt_bonus(db: &WorldDb, p: &PersonRecord) -> f64 {
    lineage_bonuses_from_store(db, p).1
}

/// Non-stacking `DaoLineages` Formula E cultivation rate bonus in percentage points (`0.0..=8.0`,
/// matching `world_db.gd:862-893` & `IC-W16-M2-07`), plus active `breakthrough_catalyst` (`T-073`).
#[must_use]
pub fn s2_extra_cult_pct(db: &WorldDb, p: &PersonRecord) -> f64 {
    let base = lineage_bonuses_from_store(db, p).0 * 100.0;
    if p.is_beast {
        base
    } else {
        base + read_breakthrough_catalyst(p).cult_pct
    }
}

fn capability_step_add(p: &PersonRecord, gd_opt: Option<&GameData>) -> f64 {
    let mut cap_ids: Vec<u32> = Vec::new();
    match p.capabilities.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(u) = v.as_u64() {
                    cap_ids.push(u as u32);
                } else if let Some(s) = v.as_str()
                    && let Ok(u) = s.parse::<u32>()
                {
                    cap_ids.push(u);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if v.as_bool() == Some(true)
                    && let Ok(u) = k.parse::<u32>()
                {
                    cap_ids.push(u);
                }
            }
        }
        _ => {}
    }
    if cap_ids.is_empty() {
        return 0.0;
    }
    cap_ids.sort();
    cap_ids.dedup();
    let mut total = 0.0_f64;
    if let Some(gd) = gd_opt
        && !gd.dao_do_capabilities.is_empty()
    {
        for cid in cap_ids {
            if let Some((_, _, cap)) = gd.dao_do_capabilities.iter().find(|(_, _, c)| c.id == cid)
                && cap.npc_effect.get("type").and_then(DataVal::as_str) == Some("p_step_add")
                && let Some(val) = cap.npc_effect.get("value").and_then(DataVal::as_f64)
            {
                total += val.max(0.0);
            }
        }
    } else {
        for cid in cap_ids {
            match cid {
                6 => total += 0.03,
                22 | 23 => total += 0.05,
                _ => {}
            }
        }
    }
    total
}

fn sect_meditation_chamber_bonus(db: &WorldDb, p: &PersonRecord, gd_opt: Option<&GameData>) -> f64 {
    let Some(sid) = p.parsed_sect_id() else {
        return 0.0;
    };
    let Some(sect) = db.sects.get(sid) else {
        return 0.0;
    };
    if sect.status.as_deref() != Some("active") {
        return 0.0;
    }
    let Some(hq_s) = sect.hq_place_id.as_deref().filter(|s| !s.is_empty()) else {
        return 0.0;
    };
    let Some(hq_id) = fast_parse_place_id(hq_s) else {
        return 0.0;
    };
    let Some(prov_id) = db
        .places
        .get(hq_id)
        .and_then(|pl| pl.province_id.as_deref())
        .and_then(fast_parse_province_id)
    else {
        return 0.0;
    };
    let Some(prov) = db.provinces.get(prov_id) else {
        return 0.0;
    };
    let mut lv_sum = 0_i64;
    let tally = |kind: &str, obj: &Map<String, Value>, acc: &mut i64| {
        if kind != "meditation_chamber" {
            return;
        }
        let st = obj.get("state").and_then(Value::as_str).unwrap_or("");
        let ruined = st == "ruined" || obj.get("ruined").and_then(Value::as_bool).unwrap_or(false);
        if ruined || st == "cancelled" {
            return;
        }
        let lv = obj.get("level").and_then(Value::as_i64).unwrap_or(0);
        if lv > 0 {
            *acc += lv;
        }
    };
    match prov.buildings.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(obj) = v.as_object() {
                    let kind = obj.get("kind").and_then(Value::as_str).unwrap_or("");
                    tally(kind, obj, &mut lv_sum);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if let Some(obj) = v.as_object() {
                    let kind = obj
                        .get("kind")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .unwrap_or(k.as_str());
                    tally(kind, obj, &mut lv_sum);
                }
            }
        }
        _ => {}
    }
    if lv_sum <= 0 {
        return 0.0;
    }
    let step_per_lv = gd_opt
        .and_then(|gd| gd.province_buildings.kinds.get("meditation_chamber"))
        .and_then(|k| k.get("step_per_level"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.005)
        .max(0.0);
    (lv_sum as f64) * step_per_lv
}

/// Evaluates NPC gate breakthrough fate step probability mirroring `world_ticker_s2.gd:433-464`,
/// including seasonal realm thermostats, Dao Do capability `p_step_add`, `DaoLineages` `bt_bonus`,
/// and active sect `meditation_chamber` bonus (`RC16-3B-P1-04`, `IC-W16-M2-07`).
#[must_use]
pub fn npc_bt_step_chance(
    db: &WorldDb,
    p: &PersonRecord,
    gd_opt: Option<&GameData>,
    ctx: BtStepCtx,
) -> f64 {
    const DEF_STEPS: [(f64, f64, f64); 4] = [
        (0.123, 0.70, 6.0),
        (0.078, 0.70, 6.0),
        (0.059, 0.30, 6.0),
        (0.032, 0.20, 6.0),
    ];
    let npc_cfg = gd_opt.and_then(|gd| gd.character_edges.sections.get("npc"));
    let gi = ctx.realm_idx.min(3);
    let (base, hi_raw, epow) = npc_cfg
        .and_then(|c| c.get("gate_steps"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(gi))
        .map_or(DEF_STEPS[gi], |g| {
            (
                g.get("base")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(DEF_STEPS[gi].0),
                g.get("max")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(DEF_STEPS[gi].1),
                g.get("edge_power")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(DEF_STEPS[gi].2),
            )
        });
    let bm = gd_opt
        .and_then(|gd| gd.dynamic_ages.config.get("npc_gate_base_mult"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(gi))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let mut lo = (base * bm.max(0.1)).clamp(0.001, hi_raw);
    let mut hi = hi_raw;

    // Live seasonal realm multipliers (`tc/kd/na/ht_floor`) scale `[lo, hi]` FIRST
    // matching v1 `world_ticker_s2.gd:426-437`.
    if ctx.apply_live_macro {
        let macro_mult = match gi {
            0 => tc_thermostat_mult(ctx.snap_tc),
            1 => kd_thermostat_mult(ctx.snap_kd),
            2 => na_thermostat_mult(ctx.snap_na),
            3 => ht_floor_gate_mult(ctx.snap_ht),
            _ => 1.0,
        };
        if (macro_mult - 1.0).abs() > 1e-9 {
            lo = (lo * macro_mult).clamp(0.001, 1.0);
            hi = (hi * macro_mult).clamp(lo, 1.0);
        }
    }

    let mut score = 0.0_f64;
    if let Some(Value::Object(lc)) = p.linh_can.as_ref() {
        if let Some(Value::Object(els)) = lc.get("elements")
            && !els.is_empty()
        {
            let avg = els.values().filter_map(Value::as_f64).sum::<f64>() / (els.len() as f64);
            let frac = ((avg - 60.0) / 30.0).clamp(0.0, 1.0);
            score += frac * 0.35;
        }
        if let Some(Value::Object(vars)) = lc.get("variants")
            && !vars.is_empty()
        {
            score += ((vars.len() as f64) * 0.1).min(0.2);
        }
    }
    score += match p.sect_rank.as_deref().unwrap_or("") {
        "noi_mon" => 0.1,
        "truong_lao" => 0.25,
        "tong_chu" => 0.35,
        _ => 0.0,
    };
    if p.background.as_ref().and_then(Value::as_str) == Some("rich_family") {
        score += 0.30;
    }
    score += (p.perks.len() as f64) * 0.35;
    let e = score.clamp(0.0, 1.0);
    let mut step_p = if e > 0.0 {
        lo + gmath::pow(e, epow) * (hi - lo)
    } else {
        lo
    };

    // Additive oracle modifiers: Dao Do capability `p_step_add`, `DaoLineages` `bt_bonus`,
    // and sect `meditation_chamber`, then clamp strictly to `[lo, hi]` (`world_ticker_s2.gd:438-459`).
    step_p += capability_step_add(p, gd_opt);
    if !p.is_beast {
        step_p += s2_lineage_bt_bonus(db, p);
    }
    step_p += sect_meditation_chamber_bonus(db, p, gd_opt);
    if !p.is_beast {
        let cat = read_breakthrough_catalyst(p);
        let inj = read_dao_injury(p);
        if cat.bonus > 0.0 || inj.severity > 0.0 {
            let eff_lo = (lo * (1.0 - inj.severity)).max(0.001).min(hi);
            step_p = (step_p + cat.bonus - inj.severity * 0.35).clamp(eff_lo, hi);
        } else {
            step_p = step_p.clamp(lo, hi);
        }
    } else {
        step_p = step_p.clamp(lo, hi);
    }

    if (ctx.bt_mult - 1.0).abs() > 1e-9 {
        step_p = (step_p * ctx.bt_mult.max(0.0)).clamp(0.0, 1.0);
    }
    step_p
}

fn enroll_in_lineage_store(db: &mut WorldDb, lid: &str, pid: PersonId, want_kind: &str) -> bool {
    let lid_trim = lid.trim();
    if lid_trim.is_empty() {
        return false;
    }
    let Some((alive, fid, hid, kind, mut mems)) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("dao_lineages"))
        .and_then(Value::as_object)
        .and_then(|m| m.get(lid_trim))
        .and_then(Value::as_object)
        .and_then(|ld| {
            let k = ld
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("blood")
                .trim();
            let eff_k = if k.is_empty() { "blood" } else { k };
            if !want_kind.is_empty() && eff_k != want_kind {
                return None;
            }
            let p = db.people.get(pid)?;
            let fid = ld
                .get("founder_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_owned();
            let hid = ld
                .get("heir_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_owned();
            let mems: Vec<String> = ld
                .get("member_ids")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            Some((p.alive, fid, hid, eff_k.to_owned(), mems))
        })
    else {
        return false;
    };
    let ps = pid.to_string();
    if !mems.contains(&ps) {
        if mems.len() >= LINEAGE_MAX_MEMBERS {
            let pos = mems
                .iter()
                .position(|m| {
                    m != &fid
                        && m != &hid
                        && !fast_parse_person_id(m)
                            .and_then(|mp| db.people.get(mp))
                            .is_some_and(|p| p.alive)
                })
                .or_else(|| mems.iter().position(|m| m != &fid && m != &hid));
            if let Some(i) = pos {
                mems.remove(i);
            }
        }
        if mems.len() < LINEAGE_MAX_MEMBERS {
            mems.push(ps.clone());
        }
    }
    let set_heir = ps != fid
        && alive
        && (hid.is_empty()
            || !fast_parse_person_id(&hid)
                .and_then(|hp| db.people.get(hp))
                .is_some_and(|p| p.alive));
    if let Some(Value::Object(lin)) = db
        .world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .get_mut("dao_lineages")
        .and_then(Value::as_object_mut)
        .and_then(|m| m.get_mut(lid_trim))
    {
        lin.insert("member_ids".to_owned(), json!(mems));
        if set_heir {
            lin.insert("heir_id".to_owned(), Value::String(ps));
        }
    }
    if let Some(p) = db.people.get_mut(pid) {
        let cur_typed = p.dao_lineage_id.as_deref().unwrap_or("").trim().to_owned();
        let cur_extra = p
            .extras
            .get("dao_lineage_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim()
            .to_owned();
        let cur = if !cur_typed.is_empty() {
            cur_typed
        } else {
            cur_extra
        };
        let sm_cur = cur.starts_with("lin_su_mon_");
        if kind != "blood" {
            p.su_mon_lineage_id = Some(lid_trim.to_owned());
            p.extras.insert(
                "su_mon_lineage_id".to_owned(),
                Value::String(lid_trim.to_owned()),
            );
        } else if sm_cur {
            p.su_mon_lineage_id = Some(cur.clone());
            p.extras
                .insert("su_mon_lineage_id".to_owned(), Value::String(cur.clone()));
        }
        if cur.is_empty() || (kind == "blood" && sm_cur) {
            p.dao_lineage_id = Some(lid_trim.to_owned());
            p.extras.insert(
                "dao_lineage_id".to_owned(),
                Value::String(lid_trim.to_owned()),
            );
        }
    }
    true
}

/// Enrolls a newborn NPC child into its parent's Bloodline lineage in `w_world_ledgers["dao_lineages"]`
/// (`world_ticker_demographics.gd:465`, `IC-W16-M2-07`).
pub(crate) fn enroll_child_blood_lineage(
    db: &mut WorldDb,
    parent_id: PersonId,
    child_id: PersonId,
) {
    let lid_opt = db.people.get(parent_id).and_then(|p| {
        p.dao_lineage_id
            .as_deref()
            .or_else(|| p.extras.get("dao_lineage_id").and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    });
    if let Some(lid) = lid_opt {
        let _ = enroll_in_lineage_store(db, &lid, child_id, "blood");
    }
}

/// Enrolls a newly adopted `su_do` disciple into its master's Sư Môn lineage in
/// `w_world_ledgers["dao_lineages"]` (`ties.gd:821`, `IC-W16-M2-07`).
pub(crate) fn enroll_disciple_su_mon_lineage(
    db: &mut WorldDb,
    master_id: PersonId,
    disciple_id: PersonId,
) {
    let lid_opt = db.people.get(master_id).and_then(|p| {
        p.su_mon_lineage_id
            .as_deref()
            .or_else(|| p.extras.get("su_mon_lineage_id").and_then(Value::as_str))
            .or_else(|| {
                p.dao_lineage_id
                    .as_deref()
                    .filter(|s| s.starts_with("lin_su_mon_"))
            })
            .or_else(|| {
                p.extras
                    .get("dao_lineage_id")
                    .and_then(Value::as_str)
                    .filter(|s| s.starts_with("lin_su_mon_"))
            })
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    });
    if let Some(lid) = lid_opt {
        let _ = enroll_in_lineage_store(db, &lid, disciple_id, "su_mon");
    }
}
