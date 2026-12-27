//! Full seasonal lifecycle for player-owned Spirit Beasts and Spirit Insect Colonies
//! (`RC17-5B-03`, `IC-W17-M2-07`; mirrors `beast_keeper.gd:1490-1710` & `insect_colony_keeper.gd:863-1040`).

use serde_json::{Map, Value, json};
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord, SkillEntryRecord};
use sim_rules::character::LinhCan;
use sim_rules::character::rules::add_tam_ma;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::ladder::stage_first_level;
use sim_rules::dao::person_capabilities;
use sim_state::{Holder, MoneyCause, WorldDb};

use super::helpers_abode_upkeep::home_work_eff_at_home;
use crate::actions::refining::home_work_eff_level;
use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet};

const FORBIDDEN_MAT: &str = "linh_thach_khoang";
const DEF_FEED: [f64; 5] = [2.0, 10.0, 75.0, 500.0, 3750.0];
const DEF_LIFE: [f64; 5] = [150.0, 260.0, 650.0, 1400.0, 3000.0];
const DEF_FPR: [f64; 5] = [3.0, 15.0, 110.0, 750.0, 5500.0];
const DEF_DPR: [f64; 5] = [12.0, 48.0, 190.0, 760.0, 3000.0];
const DEF_NREF: [f64; 5] = [50.0, 120.0, 300.0, 750.0, 1800.0];
const BEAST_GK: [(&str, f64); 4] = [
    ("growth_per_skill_level", 0.10),
    ("growth_per_moc_purity", 0.003),
    ("growth_per_pen_level", 0.12),
    ("growth_per_vitality_pct", 0.005),
];
const BREED_GK: [(&str, f64); 4] = [
    ("breed_per_skill_level", 0.06),
    ("breed_per_moc_purity", 0.002),
    ("breed_per_pen_level", 0.08),
    ("breed_per_vitality_pct", 0.004),
];

type CfgMap = OrdMap<String, DataVal>;
type JsonObj = Map<String, Value>;

fn cfg_f(cfg: &CfgMap, k: &str, fb: f64) -> f64 {
    cfg.get(k)
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(fb)
}

fn cfg_i(cfg: &CfgMap, k: &str, fb: i64) -> i64 {
    cfg.get(k).and_then(DataVal::as_i64).unwrap_or(fb)
}

fn cfg_list_f(cfg: &CfgMap, k: &str, idx: usize, fb: [f64; 5]) -> f64 {
    let l = cfg.get(k).and_then(DataVal::as_list);
    let el = l.and_then(|v| v.get(idx).or_else(|| v.last()));
    el.and_then(DataVal::as_f64)
        .filter(|n| n.is_finite())
        .unwrap_or(fb[idx.min(4)])
}

fn c_bool(c: &JsonObj, k: &str) -> bool {
    c.get(k).and_then(Value::as_bool).unwrap_or(false)
}

fn c_i64(c: &JsonObj, k: &str, fb: i64) -> i64 {
    c.get(k).and_then(Value::as_i64).unwrap_or(fb)
}

fn c_count(c: &JsonObj) -> i64 {
    c.get("count")
        .or_else(|| c.get("population"))
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1)
}

fn c_tier(c: &JsonObj) -> i64 {
    c.get("tier")
        .or_else(|| c.get("realm_index"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .clamp(0, 4)
}

fn set_i(c: &mut JsonObj, k: &str, v: i64) {
    c.insert(k.to_owned(), json!(v));
}

fn set_b(c: &mut JsonObj, k: &str, v: bool) {
    c.insert(k.to_owned(), Value::Bool(v));
}

fn unbind_beast(b: &mut PersonRecord) {
    (b.owner_id, b.is_natal, b.bond_years, b.active_in_combat) =
        (None, Some(false), Some(0.0), Some(false));
}

fn drop_beast_ref(db: &mut WorldDb, pid: PersonId, bid: PersonId) {
    if let Some(o) = db.people.get_mut(pid) {
        let s = bid.to_string();
        o.beasts.retain(|v| v.as_str() != Some(s.as_str()));
    }
}

fn shrink_colony(col: &mut JsonObj, frac: f64) {
    let nc = (((c_count(col) as f64) * (1.0 - frac) + 1e-9).floor() as i64).max(1);
    set_i(col, "count", nc);
    set_i(col, "population", nc);
    set_i(col, "deploy_count", c_i64(col, "deploy_count", 0).min(nc));
}

fn character_feed_cut(gd: &GameData, db: &WorldDb, pid: PersonId, owner: &PersonRecord) -> f64 {
    let cfg = &gd.creatures_linh_thu.config;
    let moc = LinhCan::from_person(owner).purity("moc").max(0.0);
    let pen = home_work_eff_level(db, pid, "beast_pen") as f64;
    let has_cb = sim_rules::character::traits::held_traits(owner)
        .iter()
        .any(|(tid, _)| {
            matches!(tid.as_str(), "beast_tamer" | "beast_bonded" | "wild_raised")
                || gd
                    .traits
                    .get_by_key(tid)
                    .and_then(|t| t.fields.get("opens")?.as_list())
                    .is_some_and(|l| l.iter().any(|v| v.as_str() == Some("craft:beasts")))
        });
    let cb = if has_cb {
        cfg_f(cfg, "feed_cut_craft_beasts", 0.20)
    } else {
        0.0
    };
    let m_k = cfg_f(cfg, "feed_cut_moc_per_purity", 0.0025);
    let p_k = cfg_f(cfg, "feed_cut_pen_per_level", 0.03);
    let raw = (moc * m_k + pen * p_k + cb).max(0.0);
    if raw <= 0.0 {
        return 0.0;
    }
    let asym = cfg_f(cfg, "feed_cut_asym", 0.45);
    let half = cfg_f(cfg, "feed_cut_half", 0.45).max(1e-9);
    asym * raw / (raw + half)
}

fn award_ngu_thu_xp(gd: &GameData, p: &mut PersonRecord, xp_gain: f64) {
    if xp_gain <= 0.0 || !xp_gain.is_finite() {
        return;
    }
    let cfg = &gd.creatures_linh_thu.config;
    let sid = cfg
        .get("skill")
        .and_then(DataVal::as_str)
        .unwrap_or("ngu_thu");
    let max_lv = cfg_i(cfg, "max_level", 9).max(1);
    let per_lv = cfg_f(cfg, "xp_per_level", 100.0).max(1.0);
    let sk = p.skills.get_or_insert_with(OrdMap::new);
    if !sk.contains_key(sid) {
        sk.insert(sid.to_owned(), SkillEntryRecord { level: 0, xp: 0.0 });
    }
    if let Some(e) = sk.get_mut(sid) {
        e.xp += xp_gain;
        while e.level < max_lv && e.xp + 1e-9 >= per_lv * (e.level + 1) as f64 {
            e.xp -= per_lv * (e.level + 1) as f64;
            e.level += 1;
        }
        if e.level >= max_lv {
            e.xp = 0.0;
        }
    }
}

fn growth_mult(
    cfg: &CfgMap,
    o: &PersonRecord,
    sheet: &StatSheet,
    pen: i64,
    gk: [(&str, f64); 4],
) -> f64 {
    let sid = cfg
        .get("skill")
        .and_then(DataVal::as_str)
        .unwrap_or("ngu_thu");
    let lv = o
        .skills
        .as_ref()
        .and_then(|s| s.get(sid))
        .map_or(0, |e| e.level)
        .max(0) as f64;
    let moc = LinhCan::from_person(o).purity("moc").max(0.0);
    let vit = sheet.total("companion_health_pct").max(0.0);
    let (k0, k1) = (cfg_f(cfg, gk[0].0, gk[0].1), cfg_f(cfg, gk[1].0, gk[1].1));
    let (k2, k3) = (cfg_f(cfg, gk[2].0, gk[2].1), cfg_f(cfg, gk[3].0, gk[3].1));
    1.0 + lv * k0 + moc * k1 + (pen.max(0) as f64) * k2 + vit * k3
}

fn sync_mount_maturation(gd: &GameData, b: &mut PersonRecord) {
    if b.hatched != Some(true) || b.tags.iter().any(|v| v.as_str() == Some("mount")) {
        return;
    }
    let cfg = &gd.creatures_linh_thu.config;
    let Some(fams) = cfg.get("beast_families").and_then(DataVal::as_map) else {
        return;
    };
    let mut fid = b.family_id.as_deref().filter(|s| !s.is_empty());
    let ord = cfg.get("family_inference_order").and_then(DataVal::as_list);
    for k in ord.into_iter().flatten().filter_map(DataVal::as_str) {
        if fid.is_some() {
            break;
        }
        let mt = fams.get(k).and_then(|f| f.get("match_tags")?.as_list());
        let hit = mt.is_some_and(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .any(|t| b.tags.iter().any(|x| x.as_str() == Some(t)))
        });
        if hit {
            fid = Some(k);
        }
    }
    let Some(fd) = fid.and_then(|k| fams.get(k)) else {
        return;
    };
    if fd.get("mount_eligible").and_then(DataVal::as_bool) != Some(true) {
        return;
    }
    let Some(u) = fd.get("mount_unlock").and_then(DataVal::as_map) else {
        return;
    };
    let mr = u.get("min_realm").and_then(DataVal::as_i64).unwrap_or(0);
    let ms = u.get("min_stage").and_then(DataVal::as_i64).unwrap_or(0);
    if b.realm_index >= mr && b.stage >= ms {
        b.tags.push(Value::String("mount".to_owned()));
    }
}

fn apply_beast_tu_vi(gd: &GameData, b: &mut PersonRecord, gain: f64) {
    let cfg = &gd.creatures_linh_thu.config;
    let max_s = cfg_i(cfg, "max_stage", 3).max(1);
    let req = cfg_f(cfg, "stage_req", 100.0).max(1.0);
    let prev = b.stage.max(0);
    let (mut st, mut tv) = (prev, (b.tu_vi + gain.max(0.0)).max(0.0));
    while st < max_s && tv + 1e-9 >= req {
        tv = (tv - req).max(0.0);
        st += 1;
    }
    (b.stage, b.tu_vi) = if st >= max_s { (max_s, 0.0) } else { (st, tv) };
    if b.stage != prev {
        let lv = stage_first_level(gd, b.realm_index, b.stage);
        (b.level, b.level_peak) = (lv, b.level_peak.max(lv));
    }
    sync_mount_maturation(gd, b);
}

/// Steps all player-owned Spirit Beasts and Spirit Insect Colonies for one season.
pub(super) fn step_player_beasts_and_colonies(
    db: &mut WorldDb,
    gd: &GameData,
    player_id: PersonId,
    spy: u32,
    graphs: CompileGraphs<'_>,
) {
    let Some(os) = db.people.get(player_id).cloned().filter(|p| p.alive) else {
        return;
    };
    let sheet = build_full_sheet(&os, db, gd, graphs);
    let dt = 1.0 / f64::from(spy.max(1));
    step_player_beasts(db, gd, player_id, &os, &sheet, dt);
    step_player_colonies(db, gd, player_id, &os, &sheet);
}

fn step_player_beasts(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    os: &PersonRecord,
    sheet: &StatSheet,
    dt: f64,
) {
    let pid_s = pid.to_string();
    let (mut natals, mut others, mut stale) = (Vec::new(), Vec::new(), Vec::new());
    for bs in os.beasts.iter().filter_map(Value::as_str) {
        let found = bs
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id).map(|b| (id, b)));
        match found {
            Some((id, b))
                if b.alive && b.is_beast && b.owner_id.as_deref() == Some(pid_s.as_str()) =>
            {
                if b.is_natal == Some(true) {
                    &mut natals
                } else {
                    &mut others
                }
                .push(id);
            }
            _ => stale.push(bs.to_owned()),
        }
    }
    if !stale.is_empty()
        && let Some(o) = db.people.get_mut(pid)
    {
        o.beasts
            .retain(|v| v.as_str().is_none_or(|s| !stale.iter().any(|d| d == s)));
    }
    let ordered: Vec<PersonId> = natals.into_iter().chain(others).collect();
    if ordered.is_empty() {
        return;
    }

    let cfg = &gd.creatures_linh_thu.config;
    let loy = cfg.get("loyalty");
    let li = |k, fb| {
        loy.and_then(|m| m.get(k))
            .and_then(DataVal::as_i64)
            .unwrap_or(fb)
    };
    let (max_loy, fed_gain) = (li("max", 100), li("fed_gain", 2));
    let (cross_u, natal_fl) = (li("cross_realm_unrest", 5), li("natal_floor", 50));
    let cap16 = person_capabilities(os).contains(&16);
    let cap16_fl = if cap16 {
        sim_rules::dao::capability_param_f64(gd, 16, "loyalty_floor", 30.0)
            .round()
            .max(0.0) as i64
    } else {
        0
    };
    let unfed_base = loy
        .and_then(|m| m.get("unfed_loss"))
        .and_then(DataVal::as_f64)
        .unwrap_or(8.0);
    let xp_fed = cfg_f(cfg, "xp_per_season_fed", 3.0);
    let cr_mult = cfg_f(cfg, "cross_realm_feed_mult", 2.0);
    let v_mit = 1.0 / (1.0 + sheet.total("companion_health_pct") / 100.0).max(0.25);
    let cut = character_feed_cut(gd, db, pid, os);
    let pen = home_work_eff_level(db, pid, "beast_pen");
    let is_pl = db.ledger.player_id() == Some(pid);
    let holder = if is_pl {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };

    for bid in ordered {
        let Some(bs) = db.people.get(bid).cloned().filter(|b| b.alive) else {
            continue;
        };
        let ex_h = bs
            .extras
            .get("hatched_this_season")
            .and_then(Value::as_bool)
            == Some(true);
        if bs.hatched_this_season == Some(true) || ex_h {
            if let Some(b) = db.people.get_mut(bid) {
                (b.hatched_this_season, b.injured_this_season) = (Some(false), Some(false));
                b.extras.shift_remove("hatched_this_season");
            }
            continue;
        }
        let is_natal = bs.is_natal == Some(true);
        let r = bs.realm_index.clamp(0, 4) as usize;
        let prepaid = bs
            .extras
            .get("prepaid_feed_seasons")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let cross = if bs.realm_index > os.realm_index {
            cr_mult
        } else {
            1.0
        };
        let raw_c = cfg_list_f(cfg, "feed_lt_by_season", r, DEF_FEED) * cross * (1.0 - cut);
        let rnd_c = if bs.realm_index <= 1 {
            (raw_c + 0.5).floor()
        } else {
            (raw_c - 1e-9).ceil()
        };
        let cost = if prepaid > 0 { 0.0 } else { rnd_c.max(1.0) };
        let fed = prepaid > 0 || db.ledger.balance(&holder) + 1e-9 >= cost;
        let gain = if fed {
            if prepaid <= 0 && cost > 0.0 {
                let _ = db.ledger.burn(&holder, cost, &MoneyCause::CraftFuel);
            }
            let live_o = db.people.get(pid).cloned().unwrap_or_else(|| os.clone());
            let btv = match cfg.get("beast_base_tu_vi") {
                Some(DataVal::List(l)) => l.get(r).or_else(|| l.last()).and_then(DataVal::as_f64),
                Some(v) => v.as_f64(),
                None => None,
            };
            (btv.unwrap_or(10.0) * growth_mult(cfg, &live_o, sheet, pen, BEAST_GK)).max(0.0)
        } else {
            0.0
        };
        let max_life = cfg_list_f(cfg, "beast_lifespan", r, DEF_LIFE);
        let (mut abandoned, mut died) = (false, false);
        if let Some(b) = db.people.get_mut(bid) {
            if fed {
                if prepaid > 0 {
                    b.extras.insert(
                        "prepaid_feed_seasons".to_owned(),
                        json!((prepaid - 1).max(0)),
                    );
                }
                let nl = (b.loyalty.unwrap_or(0.0).round() as i64 + fed_gain).min(max_loy);
                b.loyalty = Some(nl as f64);
                b.vitality = (b.vitality + 0.25).clamp(0.0, 1.0);
                let inj = b.injured_seasons.unwrap_or(0);
                if bs.injured_this_season != Some(true) && inj > 0 {
                    b.injured_seasons = Some((inj - 1).max(0));
                }
                apply_beast_tu_vi(gd, b, gain);
            } else {
                let extra = if bs.realm_index > os.realm_index {
                    cross_u
                } else {
                    0
                };
                let loss = ((unfed_base * v_mit + 0.5).floor() as i64).max(1) + extra;
                let fl = if is_natal { natal_fl } else { cap16_fl };
                let nl = (bs.loyalty.unwrap_or(0.0).round() as i64 - loss).max(fl);
                b.loyalty = Some(nl as f64);
                if nl <= 0 && !is_natal {
                    abandoned = true;
                    unbind_beast(b);
                }
            }
            (b.hatched_this_season, b.injured_this_season) = (Some(false), Some(false));
            b.extras.shift_remove("hatched_this_season");
            b.age += dt;
            if !abandoned {
                b.bond_years = Some(b.bond_years.unwrap_or(0.0) + dt);
            }
            if b.age >= max_life {
                died = true;
                b.death_cause = Some("old_age".to_owned());
                unbind_beast(b);
            }
        }
        if fed && let Some(o) = db.people.get_mut(pid) {
            award_ngu_thu_xp(gd, o, xp_fed);
        }
        if abandoned || died {
            drop_beast_ref(db, pid, bid);
        }
        if died {
            let _ = db.set_person_alive(bid, false);
            if !abandoned
                && is_natal
                && let Some(o) = db.people.get_mut(pid)
            {
                let _ = add_tam_ma(o, gd, sheet, cfg_f(cfg, "natal_violent_tam_ma", 15.0));
                let frac = cfg_f(cfg, "natal_violent_tu_vi_loss_frac", 0.10).clamp(0.0, 1.0);
                o.tu_vi = (o.tu_vi.max(0.0) * (1.0 - frac)).max(0.0);
            }
        }
    }
}

fn col_need(
    gd: &GameData,
    key: &str,
    fb: [f64; 5],
    or_cut: (i64, f64),
    tier: i64,
    cnt: i64,
) -> f64 {
    let cfg = &gd.creatures_linh_trung.config;
    let t = tier.clamp(0, 4) as usize;
    let per_ref = cfg_list_f(cfg, key, t, fb);
    let nref = cfg_list_f(cfg, "n_ref", t, DEF_NREF).max(1.0);
    let cr_m = cfg_f(cfg, "cross_realm_feed_mult", 2.0);
    let cross = if tier > or_cut.0 { cr_m } else { 1.0 };
    (per_ref * (cnt.max(1) as f64 / nref) * cross * (1.0 - or_cut.1) - 1e-9)
        .ceil()
        .max(1.0)
}

fn diet_cand_val(
    gd: &GameData,
    it: &ItemRecord,
    owner_s: &str,
    cfg_d: (&[&str], &[&str], f64),
) -> Option<(f64, i64)> {
    let (mats, hels, h_ratio) = cfg_d;
    let blocked = it.bound.unwrap_or(false)
        || it.reserved.unwrap_or(false)
        || it.consigned.unwrap_or(false)
        || it.lost.unwrap_or(false);
    if it.owner_id.as_deref() != Some(owner_s)
        || it.qty.unwrap_or(1.0) <= 0.0
        || blocked
        || !it.extras.get("destroyed_year").is_none_or(Value::is_null)
    {
        return None;
    }
    let tpl = it
        .template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("");
    match it.kind.as_deref().unwrap_or("") {
        "material" if tpl != FORBIDDEN_MAT && mats.contains(&tpl) => {
            let bv = gd
                .items_materials
                .get_by_key(tpl)
                .map(|m| m.base_value)
                .or(it.value)
                .unwrap_or(1.0)
                .max(1.0);
            Some((it.value.unwrap_or(bv).max(1.0), bv.floor().max(1.0) as i64))
        }
        "herb"
            if !hels.is_empty()
                && super::herb_growth::parse_plot_index(it.plot.as_ref()).is_none()
                && !sim_world::economy::goods::goods_catalogue()
                    .is_some_and(|c| c.is_breakthrough_main_herb(tpl)) =>
        {
            let hd = gd.items_herbs.herbs.get_by_key(tpl)?;
            let el_ok = (!hd.element.is_empty() && hels.contains(&hd.element.as_str()))
                || hd.elements.iter().any(|he| hels.contains(&he.as_str()));
            if !el_ok {
                return None;
            }
            let hv = sim_rules::crafting::herbs::herb_value_gd(gd, tpl, it.age.unwrap_or(0.0))
                .or(it.value)
                .unwrap_or(hd.base_value.max(1.0))
                .max(1.0);
            let uc = hv.min(hd.base_value.max(1.0)).floor().max(1.0) as i64;
            (hv <= h_ratio * (uc as f64)).then_some((hv, uc))
        }
        _ => None,
    }
}

fn plan_breed_auto_feed(
    db: &WorldDb,
    gd: &GameData,
    pid_s: &str,
    col: &JsonObj,
    costs: (f64, f64, f64),
) -> (bool, f64, f64, Vec<(ItemId, i64)>) {
    let (base_due, v_diet, balance) = costs;
    let cfg = &gd.creatures_linh_trung.config;
    let cur_cr = col
        .get("diet_credit")
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let need = (v_diet - cur_cr).max(0.0);
    let sp_id = col.get("species_id").and_then(Value::as_str).unwrap_or("");
    let diet = cfg
        .get("species")
        .and_then(|m| m.get(sp_id))
        .and_then(|s| s.get("diet"));
    let list_of = |k: &str| -> Vec<&str> {
        let l = diet.and_then(|d| d.get(k)?.as_list());
        l.map(|a| a.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default()
    };
    let (mats, hels) = (list_of("materials"), list_of("herb_elements"));
    let rare_cap = cfg_f(cfg, "auto_feed_rare_floor", 60.0)
        .max(cfg_f(cfg, "auto_feed_rare_mult", 3.0) * v_diet);
    let h_ratio = cfg_f(cfg, "auto_feed_herb_ratio_max", 2.0);
    let mut cands: Vec<(i64, f64, String, ItemId, i64, i64)> = Vec::new();
    for &iid in db.items_by_owner(pid_s) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        let Some((hv, uc)) = diet_cand_val(gd, it, pid_s, (&mats, &hels, h_ratio)) else {
            continue;
        };
        if hv <= rare_cap {
            let qty = it.qty.unwrap_or(1.0).floor().max(1.0) as i64;
            cands.push((
                hv.round() as i64,
                it.age.unwrap_or(0.0),
                it.id.clone(),
                iid,
                qty,
                uc,
            ));
        }
    }
    cands.sort_by(|a, b| {
        a.0.cmp(&b.0)
            .then_with(|| a.1.total_cmp(&b.1))
            .then_with(|| a.2.cmp(&b.2))
    });
    let (mut picks, mut matched) = (Vec::new(), 0.0_f64);
    for (_, _, _, iid, qty, uc) in cands {
        let rem = need - matched;
        if rem <= 1e-9 {
            break;
        }
        let take = (((rem / (uc as f64) - 1e-9).ceil() as i64).max(1)).min(qty);
        picks.push((iid, take));
        matched += (take * uc) as f64;
    }
    let shortfall = (need - matched).max(0.0);
    let sub_on = c_bool(col, "stone_substitute");
    let sub_m = cfg_f(cfg, "stone_substitute_mult", 3.5);
    let sub_cost = if shortfall > 1e-9 && sub_on {
        (sub_m * shortfall - 1e-9).ceil().max(0.0)
    } else {
        0.0
    };
    let stone_due = base_due + sub_cost;
    let can_pay = balance + 1e-9 >= stone_due && (shortfall <= 1e-9 || sub_on);
    let cap = cfg_f(cfg, "diet_credit_cap_mult", 2.0) * v_diet;
    let next_cr = (cur_cr - cur_cr.min(v_diet) + (matched - need).max(0.0)).min(cap);
    (can_pay, stone_due, next_cr, picks)
}

fn apply_unpaid_shock(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    or: i64,
    sheet: &StatSheet,
    col: &mut JsonObj,
) {
    let cfg = &gd.creatures_linh_trung.config;
    let is_cross = c_tier(col) > or;
    let cull_k = if is_cross {
        "unpaid_cull_cross_realm"
    } else {
        "unpaid_cull_same_realm"
    };
    let cull = cfg_f(cfg, cull_k, if is_cross { 0.15 } else { 0.10 });
    shrink_colony(col, cull);
    set_i(col, "prepaid_feed_lt", 0);
    col.insert("mode".to_owned(), Value::String("dormant".to_owned()));
    set_b(col, "dormant", true);
    set_b(col, "active", false);
    set_b(col, "deployed", false);
    if is_cross && let Some(o) = db.people.get_mut(pid) {
        let _ = add_tam_ma(o, gd, sheet, cfg_f(cfg, "unpaid_backlash_tam_ma", 5.0));
    }
}

fn step_player_colonies(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    os: &PersonRecord,
    sheet: &StatSheet,
) {
    let Some(mut cols_val) = db
        .people
        .get_mut(pid)
        .and_then(|p| p.insect_colonies.take())
    else {
        return;
    };
    let pid_s = pid.to_string();
    let is_pl = db.ledger.player_id() == Some(pid);
    let holder = if is_pl {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    let or_cut = (os.realm_index, character_feed_cut(gd, db, pid, os));
    let pen_here = home_work_eff_level(db, pid, "beast_pen");
    let pen_prot = home_work_eff_at_home(db, pid, "beast_pen") >= 1;
    let cfg = &gd.creatures_linh_trung.config;
    let grace = cfg_i(cfg, "dormant_grace_seasons", 8).max(0);
    let decay_f = cfg_f(cfg, "dormant_decay_frac", 0.05).clamp(0.0, 1.0);
    let xp_col = cfg_f(cfg, "xp_per_season_colony", 3.0);
    let maint_f = cfg_f(cfg, "maintain_feed_frac", 0.35);

    let mut tick_one = |col: &mut JsonObj| {
        let tier = c_tier(col);
        if c_bool(col, "heirloom_locked") && tier <= or_cut.0 + 1 {
            set_b(col, "heirloom_locked", false);
        }
        if c_bool(col, "hatched_this_season") || c_bool(col, "evolved_this_season") {
            set_b(col, "hatched_this_season", false);
            set_b(col, "evolved_this_season", false);
            return;
        }
        let mode = col
            .get("mode")
            .and_then(Value::as_str)
            .unwrap_or("maintain")
            .to_owned();
        if mode == "dormant" || c_bool(col, "dormant") {
            set_i(col, "prepaid_feed_lt", 0);
            if c_bool(col, "heirloom_locked") {
                return;
            }
            let ds = c_i64(col, "dormant_seasons", 0) + 1;
            set_i(col, "dormant_seasons", ds);
            if ds > grace && !pen_prot {
                shrink_colony(col, decay_f);
            }
            return;
        }
        let cnt = c_count(col);
        let prepaid = col
            .get("prepaid_feed_lt")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let full_feed = col_need(gd, "feed_per_ref", DEF_FPR, or_cut, tier, cnt);
        if mode != "breed" {
            let due = ((maint_f * full_feed - 1e-9).ceil().max(1.0) - prepaid).max(0.0);
            if db.ledger.balance(&holder) + 1e-9 < due {
                apply_unpaid_shock(db, gd, pid, or_cut.0, sheet, col);
                return;
            }
            if due > 0.0 {
                let _ = db.ledger.burn(&holder, due, &MoneyCause::CraftFuel);
            }
            set_i(col, "dormant_seasons", 0);
            set_i(col, "prepaid_feed_lt", 0);
            return;
        }
        let v_diet = col_need(gd, "diet_val_per_ref", DEF_DPR, or_cut, tier, cnt);
        let costs = (
            (full_feed - prepaid).max(0.0),
            v_diet,
            db.ledger.balance(&holder),
        );
        let (ok, due, next_cr, picks) = plan_breed_auto_feed(db, gd, &pid_s, col, costs);
        if !ok {
            apply_unpaid_shock(db, gd, pid, or_cut.0, sheet, col);
            return;
        }
        if due > 0.0 {
            let _ = db.ledger.burn(&holder, due, &MoneyCause::CraftFuel);
        }
        for (iid, take) in picks {
            let left = db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - (take as f64);
            if left <= 1e-9 {
                let _ = db.remove_item(iid);
            } else if let Some(it) = db.items.get_mut(iid) {
                it.qty = Some(left);
            }
        }
        let live_o = db.people.get(pid).cloned().unwrap_or_else(|| os.clone());
        let gm = growth_mult(cfg, &live_o, sheet, pen_here, BREED_GK);
        let gb = (cfg_f(cfg, "g_breed_base", 0.16) * gm).max(0.0);
        let nc = cnt + (((cnt as f64) * gb + 1e-9).floor() as i64).max(1);
        set_i(col, "count", nc);
        set_i(col, "population", nc);
        col.insert("diet_credit".to_owned(), json!(next_cr));
        set_i(col, "dormant_seasons", 0);
        set_i(col, "prepaid_feed_lt", 0);
        let target = c_i64(col, "breed_target", 0);
        if target > 0 && nc >= target {
            col.insert("mode".to_owned(), Value::String("maintain".to_owned()));
        }
        if let Some(o) = db.people.get_mut(pid) {
            award_ngu_thu_xp(gd, o, xp_col);
        }
    };

    match cols_val {
        Value::Array(ref mut arr) => arr
            .iter_mut()
            .filter_map(Value::as_object_mut)
            .for_each(&mut tick_one),
        Value::Object(ref mut map) => {
            let mut ks: Vec<String> = map.keys().cloned().collect();
            ks.sort();
            for k in ks {
                if let Some(obj) = map.get_mut(&k).and_then(Value::as_object_mut) {
                    tick_one(obj);
                }
            }
        }
        _ => {}
    }
    if let Some(o) = db.people.get_mut(pid) {
        o.insect_colonies = Some(cols_val);
    }
}
