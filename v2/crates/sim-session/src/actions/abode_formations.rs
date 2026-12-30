//! Formation building and sect province building funding split from `abode_beasts.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::DataVal;
use sim_state::MoneyCause;
use sim_world::provinces::{province_infra_surcharge_mult, province_is_coastal};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, push_story_event,
};

const VALID_FORMATIONS: &[&str] = &[
    "tu_linh",
    "thanh_moc",
    "ho_son",
    "dia_hoa_dan",
    "linh_cham_bao",
    "thanh_mac_phu",
    "tinh_tam_tran",
    "thanh_tuyen_tran",
    "an_vu_tran",
    "ngu_thu_vien",
    "dan_van_tran",
    "ngu_hanh_dinh",
];

/// Parses a formation level stored either as a bare integer or `{ "level": N }` (`RC-W5AR5-08`).
fn parse_formation_level(v: &Value) -> i64 {
    v.as_i64()
        .or_else(|| v.get("level").and_then(Value::as_i64))
        .unwrap_or(0)
}

pub(super) fn op_formation_build(
    pid: PersonId,
    form_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let fid = form_opt.map(str::trim).unwrap_or("");
    let fdef = ctx
        .game_data
        .and_then(|gd| gd.crafting_formations.formations.get_by_key(fid));
    if ctx.game_data.is_some() {
        if fdef.is_none() {
            return err(
                "unknown_formation",
                format!("Cannot build: unknown formation '{fid}'"),
            );
        }
    } else if !VALID_FORMATIONS.contains(&fid) {
        return err(
            "unknown_formation",
            format!("Cannot build: unknown formation '{fid}'"),
        );
    }
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    let home_id = p.home_id.clone().unwrap_or_default();
    let at_home = !home_id.is_empty() && p.location_id.as_deref() == Some(home_id.as_str());
    if !at_home && !sim_rules::dao::person_capabilities(p).contains(&14) {
        return err(
            "not_at_abode",
            "Formations can only be laid at your động phủ.",
        );
    }
    let season_cost = fdef
        .and_then(|f| f.fields.get("season_cost"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .clamp(0.25, 1.0);
    let next_season = match check_season_budget(ctx, pid, season_cost) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let cur_lv = p
        .formations
        .as_ref()
        .and_then(|v| v.get(fid))
        .map_or(0, parse_formation_level);
    let target_lv = cur_lv + 1;
    let skill_key = ctx
        .game_data
        .and_then(|gd| gd.crafting_formations.config.get("skill"))
        .and_then(DataVal::as_str)
        .unwrap_or("tran_phap")
        .to_owned();
    let skill_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get(&skill_key))
        .map_or(0, |s| s.level);
    let cap15_bonus = if sim_rules::dao::person_capabilities(p).contains(&15) {
        ctx.game_data
            .map_or(2_i64, |gd| {
                sim_rules::dao::capability_param_f64(gd, 15, "extra_levels", 2.0)
                    .round()
                    .max(0.0) as i64
            })
            .max(1)
    } else {
        0
    };
    // Exact v1 formula: no static max_level=5; cap is skill + 1 + cap15.extra_levels.
    let max_lv = sim_rules::crafting::formations::max_level(skill_lv, cap15_bonus);
    if target_lv > max_lv {
        return err(
            "skill_too_low",
            format!(
                "Level {target_lv} needs Trận pháp level {} (have {skill_lv}).",
                target_lv - 1
            ),
        );
    }
    // Resolve authoritative abode grade from `home.qi["abode"]["grade"]`, falling back to person/residence.
    let home_place_id = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", &home_id);
    let pid_str_grade = pid.to_string();
    let place_grade = home_place_id
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| {
            q.get("abode")
                .and_then(|a| a.get("grade"))
                .and_then(Value::as_i64)
                .or_else(|| {
                    q.get("residences")?
                        .get(&pid_str_grade)?
                        .get("grade")?
                        .as_i64()
                })
        });
    let person_grade = p
        .abode_grade
        .or_else(|| p.extras.get("residence_grade").and_then(Value::as_i64));
    let abode_grade = place_grade.unwrap_or(0).max(person_grade.unwrap_or(0));
    // RC-W5AR5-08: reject formation construction when player has no active abode or residence.
    if abode_grade <= 0 {
        return err("no_abode", "Open or claim a cave abode or residence first.");
    }
    // Enforce slot cap excluding dormant works/formations (`RC505-P1-10`, `RC16-5A-19`).
    let cap_slots = sim_world::provinces::cave_abode::slots(abode_grade);
    let used_slots = super::abode_ops::active_home_slot_count(ctx.db, pid, Some(fid));
    if cur_lv == 0 && used_slots >= cap_slots {
        return err(
            "abode_slots_full",
            format!(
                "Abode grade {} only supports {cap_slots} work/formation slot(s).",
                abode_grade.max(1)
            ),
        );
    }
    let base_lt = fdef
        .and_then(|f| f.fields.get("cost_lt"))
        .and_then(DataVal::as_f64)
        .unwrap_or(150.0);
    let growth = fdef
        .and_then(|f| f.fields.get("cost_growth"))
        .and_then(DataVal::as_f64)
        .unwrap_or(2.5);
    let price_mult = if abode_grade > 0 {
        sim_world::provinces::cave_abode::price_mult(abode_grade, target_lv)
    } else {
        1.0
    };
    let cost = sim_core::gmath::round(
        base_lt
            * sim_core::gmath::pow(growth, f64::from((target_lv - 1).max(0) as i32))
            * price_mult,
    );
    let mat_need = (fdef
        .and_then(|f| f.fields.get("materials_per_level"))
        .and_then(DataVal::as_i64)
        .unwrap_or(0)
        * target_lv)
        .max(0) as usize;
    let mat_rarity = fdef
        .and_then(|f| f.fields.get("material_rarity"))
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let p_str = pid.to_string();
    let mat_plan = collect_formation_materials(ctx, pid, mat_rarity, mat_need);
    if mat_plan.is_none() && mat_need > 0 {
        return err(
            "missing_materials",
            format!("Needs {mat_need} material(s) of rarity >= {mat_rarity}."),
        );
    }
    if let Some(r) = super::try_burn_lt(ctx, pid, cost, MoneyCause::Abode) {
        return r;
    }
    if let Some(plan) = mat_plan {
        for (iid, take) in plan {
            let left = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - take;
            if left <= 1e-6 {
                let _ = ctx.db.remove_item(iid);
            } else if let Some(it) = ctx.db.items.get_mut(iid) {
                it.qty = Some(left);
            }
        }
    }
    let (xp_per_lv_built, xp_per_lv, max_skill_lv) =
        ctx.game_data.map_or((40.0, 100.0, 9_i64), |gd| {
            let cfg = &gd.crafting_formations.config;
            (
                cfg.get("xp_per_level_built")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(40.0),
                cfg.get("xp_per_level")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0)
                    .max(1.0),
                cfg.get("max_skill_level")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(9),
            )
        });
    if let Some(pm) = ctx.db.people.get_mut(pid) {
        let map = pm.formations.get_or_insert_with(|| json!({}));
        if let Some(obj) = map.as_object_mut() {
            obj.insert(fid.to_owned(), json!(target_lv));
        }
        // RC16-5A-12: shared quadratic skill XP progression (`xp_per_level * (level + 1)`).
        crate::actions::refining::add_skill_xp(
            pm,
            &skill_key,
            xp_per_lv_built * f64::from(target_lv as u32),
            xp_per_lv,
            max_skill_lv,
        );
    }
    crate::codex_discovery::note_recipe(ctx.session, ctx.db, fid);
    commit_season_budget(ctx, pid, next_season);
    // RC5A-P0-09: ONLY write `qi["abode"]` on true cave abodes (`kind == "abode"`) using `"owner"`
    // (NEVER corrupt non-abode towns and NEVER write `"owner_id"`!).
    if let Some(lid) = home_place_id
        && let Some(pl) = ctx.db.places.get_mut(lid)
        && pl.kind.as_deref() == Some("abode")
    {
        let qi = pl.qi.get_or_insert_with(|| json!({}));
        if let Some(qobj) = qi.as_object_mut() {
            let abode_entry = qobj.entry("abode".to_owned()).or_insert_with(|| {
                json!({
                    "owner": p_str,
                    "grade": abode_grade.max(1),
                    "unpaid": 0,
                    "pending": 0,
                    "state": "open",
                    "order": [],
                    "dormant": [],
                })
            });
            if !abode_entry.is_object() {
                let owner_s = abode_entry
                    .as_str()
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
                    .unwrap_or_else(|| p_str.clone());
                *abode_entry = json!({
                    "owner": owner_s,
                    "grade": abode_grade.max(1),
                    "unpaid": 0,
                    "pending": 0,
                    "state": "open",
                    "order": [],
                    "dormant": [],
                });
            }
            if let Some(aobj) = abode_entry.as_object_mut() {
                let fm = aobj
                    .entry("formations".to_owned())
                    .or_insert_with(|| json!({}));
                if let Some(fobj) = fm.as_object_mut() {
                    fobj.insert(fid.to_owned(), json!(target_lv));
                }
            }
        }
    }
    // RC15-5A-05: a rented residence keeps its formations under the renter's layer-1 record.
    if let Some(lid) = home_place_id
        && let Some(pl) = ctx.db.places.get_mut(lid)
        && pl.kind.as_deref() != Some("abode")
    {
        store_residence_formation(pl, &p_str, fid, target_lv);
    }
    let _ = sim_story::quests::on_formation_crafted(ctx.db, pid, ctx.abs_season());
    ack(
        "formation_build",
        format!("built formation '{fid}' Lv.{target_lv} (paid {cost:.0} LT)"),
    )
}

/// Records formation `fid` at `level` in `qi.layer1[pid]["formations"]` of a rented residence.
fn store_residence_formation(pl: &mut sim_data::PlaceRecord, pid_str: &str, fid: &str, level: i64) {
    if let Some(fobj) = pl
        .qi
        .get_or_insert_with(|| json!({}))
        .as_object_mut()
        .and_then(|q| {
            q.entry("layer1".to_owned())
                .or_insert_with(|| json!({}))
                .as_object_mut()
        })
        .and_then(|l1| {
            l1.entry(pid_str.to_owned())
                .or_insert_with(|| json!({}))
                .as_object_mut()
        })
        .and_then(|mine| {
            mine.entry("formations".to_owned())
                .or_insert_with(|| json!({}))
                .as_object_mut()
        })
    {
        fobj.insert(fid.to_owned(), json!(level));
    }
}

/// Backfills the residence record from `p.formations` for saves written before formations were
/// persisted per residence (`RC15-5A-05`).
pub(super) fn backfill_residence_formations(
    db: &mut sim_state::WorldDb,
    pid: PersonId,
    home: sim_core::PlaceId,
) {
    let forms: Vec<(String, i64)> = db
        .people
        .get(pid)
        .and_then(|p| p.formations.as_ref()?.as_object())
        .map(|m| {
            m.iter()
                .filter_map(|(k, v)| {
                    let l = parse_formation_level(v);
                    (l > 0).then(|| (k.clone(), l))
                })
                .collect()
        })
        .unwrap_or_default();
    if let Some(pl) = db.places.get_mut(home)
        && pl.kind.as_deref() != Some("abode")
    {
        for (fid, lv) in &forms {
            store_residence_formation(pl, &pid.to_string(), fid, *lv);
        }
    }
}

fn collect_formation_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    min_rarity: i64,
    need: usize,
) -> Option<Vec<(ItemId, f64)>> {
    if need == 0 {
        return Some(Vec::new());
    }
    let person = ctx.db.people.get(pid)?;
    let mut rem = need as f64;
    let mut out = Vec::new();
    for &iid in ctx.db.items_by_owner(&pid.to_string()) {
        if rem <= 1e-6 {
            break;
        }
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        if !crate::actions::is_spendable_raw_material(person, it)
            || !matches!(
                it.kind.as_deref(),
                Some("material" | "ore" | "beast_material" | "special")
            )
        {
            continue;
        }
        let tpl = crate::actions::item_template_id(it);
        let eff_rarity = it.rarity.unwrap_or_else(|| {
            ctx.game_data
                .and_then(|gd| gd.items_materials.get_by_key(tpl))
                .map_or(1, |m| i64::from(m.rarity))
        });
        if eff_rarity < min_rarity {
            continue;
        }
        let avail = it.qty.unwrap_or(1.0).max(0.0);
        if avail <= 1e-6 {
            continue;
        }
        let take = avail.min(rem);
        out.push((iid, take));
        rem -= take;
    }
    (rem <= 1e-6).then_some(out)
}

/// Level of a province building entry, stored either as a bare integer or as `{level, ..}`.
fn building_level(e: &Value) -> i64 {
    e.as_i64()
        .or_else(|| e.get("level").and_then(Value::as_i64))
        .unwrap_or(0)
}

pub(super) fn op_fund_building(
    pid: PersonId,
    place_opt: Option<&str>,
    building_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err(
            "no_sect",
            "Province buildings are funded through a sect, and you belong to none.",
        );
    };
    // IC-W15-M4-05: `ProvinceBuildingDto.id` may carry a `#idx` suffix.
    let bid = building_opt
        .map(|s| s.split('#').next().unwrap_or("").trim())
        .unwrap_or("");
    // The first season tick seeds this table; funding may come before any tick ran.
    if let Some(gd) = ctx.game_data {
        sim_world::provinces::buildings::init_building_config_from_gd(gd);
    }
    let cfg = sim_world::provinces::buildings::building_config();
    if bid.is_empty() || !cfg.kinds.contains_key(&bid.to_owned()) {
        return err("unknown_building", format!("Unknown building '{bid}'."));
    }
    let prov_id_opt = place_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| {
            if s.starts_with('v') {
                Some(s.to_owned())
            } else {
                sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s)
                    .and_then(|lid| ctx.db.places.get(lid))
                    .and_then(|pl| pl.province_id.clone())
            }
        })
        .or_else(|| {
            ctx.db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s))
                .and_then(|lid| ctx.db.places.get(lid))
                .and_then(|pl| pl.province_id.clone())
        });
    let Some(prov_id_s) = prov_id_opt else {
        return err("no_province", "No province found to fund this building.");
    };
    let Some(prid) = sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", &prov_id_s) else {
        return err("no_province", format!("Invalid province '{prov_id_s}'."));
    };
    // RC16-5A-19 (`game_session.gd:1430-1475`): open to any non-hostile member of the controlling
    // sect at 0.0 season cost, queuing a timed construction order without wiping array buildings.
    let refused = ctx
        .db
        .standing
        .get(&sim_world::sects::members::standing_key(sid, pid))
        .is_some_and(|st| {
            st.standing < 0.0
                || st
                    .extras
                    .get("expelled_from_sect")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
        });
    if refused {
        return err(
            "hostile_standing",
            "Your sect does not accept your funding while your standing is negative.",
        );
    }
    let Some(def) = cfg.kinds.get(bid) else {
        return err("unknown_building", format!("Unknown building '{bid}'."));
    };
    if !def.live {
        return err(
            "building_not_live",
            format!("Building '{bid}' is not available to build."),
        );
    }
    let (
        target_key,
        cur_lv,
        next_lv,
        cur_ruined,
        slots_used,
        slots_cap,
        has_prereq,
        infra_surcharge,
        seat_place_opt,
    ) = match ctx.db.provinces.get(prid) {
        Some(prov) => {
            if sim_world::provinces::buildings::province_payer_sect(ctx.db, prov) != Some(sid) {
                return err(
                    "forbidden",
                    format!("Your sect does not control province '{prov_id_s}'."),
                );
            }
            let snap = sim_world::provinces::buildings::read_buildings_keyed_snapshot(
                prov.buildings.as_ref(),
            );
            let matching: Vec<&(String, String, Value)> = snap
                .iter()
                .filter(|(_, bk, v)| {
                    bk == bid && v.get("state").and_then(Value::as_str) != Some("cancelled")
                })
                .collect();
            let non_building = matching
                .iter()
                .find(|(_, _, v)| v.get("state").and_then(Value::as_str) != Some("building"));
            if !matching.is_empty() && non_building.is_none() {
                return err(
                    "already_building",
                    format!(
                        "Building '{bid}' in {prov_id_s} already has an active construction order."
                    ),
                );
            }
            let (tkey, cur_lv, ruined) = match non_building {
                Some((mk, _, e)) => (
                    Some(mk.clone()),
                    building_level(e),
                    e.get("ruined").and_then(Value::as_bool).unwrap_or(false)
                        || e.get("state").and_then(Value::as_str) == Some("ruined"),
                ),
                None => (None, 0, false),
            };
            let used = sim_world::provinces::buildings::building_slots_used(prov);
            let cap = sim_world::provinces::buildings::building_slots_cap(prov);
            let prereq_ok = def.needs.is_empty()
                || (def.needs == "water"
                    && (prov.river_tiles.unwrap_or(0) > 0 || province_is_coastal(prov)))
                || snap
                    .iter()
                    .any(|(_, bk, v)| bk == &def.needs && building_level(v) > 0);
            let surcharge = province_infra_surcharge_mult(prov);
            (
                tkey,
                cur_lv,
                if ruined { cur_lv.max(1) } else { cur_lv + 1 },
                ruined,
                used,
                cap,
                prereq_ok,
                surcharge,
                prov.seat_place.clone(),
            )
        }
        None => {
            return err("no_province", format!("Invalid province '{prov_id_s}'."));
        }
    };
    if !has_prereq {
        return err(
            "missing_prereq",
            format!("Building '{bid}' requires '{}' in {prov_id_s}.", def.needs),
        );
    }
    if target_key.is_none() && !cur_ruined && slots_used >= slots_cap {
        return err(
            "slots_full",
            format!(
                "Province '{prov_id_s}' has no free building slots ({slots_used}/{slots_cap})."
            ),
        );
    }
    // RC5A-P2-02: Remove fabricated `max_level = 5` cap; only enforce if data authors a positive cap.
    if let Some(max_lv) = ctx
        .game_data
        .and_then(|gd| gd.province_buildings.kinds.get(bid))
        .and_then(|k| k.get("max_level"))
        .and_then(DataVal::as_i64)
        .filter(|&m| m > 0)
        && !cur_ruined
        && next_lv > max_lv
    {
        return err(
            "max_level",
            format!("Building '{bid}' is already at max level {max_lv}."),
        );
    }
    // T-044 / RC-W5AR5-10: apply track free_level surcharge (`building_cost_with_free`) +
    // canonical 1.25x overloaded-infrastructure surcharge (`infra_usage > infra`).
    let sect_eco = sim_world::sects::economy::sect_economy_config_current();
    let free = i64::from(sim_world::sects::works::free_level(
        &sect_eco, ctx.db, sid, &def.track,
    ));
    let repair_mult = if cur_ruined { 0.5 } else { 1.0 };
    let cost = (sim_world::provinces::buildings::building_cost_with_free(bid, next_lv, free)
        .max(50.0)
        * infra_surcharge
        * repair_mult)
        .round();
    let raw_seasons = sim_world::provinces::buildings::building_build_seasons(bid, next_lv);
    let build_left = if cur_ruined {
        sim_core::gmath::round((raw_seasons as f64) * 0.5).max(1.0) as i64
    } else {
        raw_seasons
    };
    // Debit personal purse (`Holder::Player`) so players cannot farm personal standing/contrib
    // from sect treasury (`RC505-P0-07`).
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < cost {
        return err(
            "insufficient_stones",
            format!("Need {cost:.0} LT from your purse to fund '{bid}'."),
        );
    }
    if let Err(e) = ctx.db.ledger.burn(&payer, cost, &MoneyCause::Works) {
        return err("insufficient_stones", e.to_string());
    }
    if let Some(prov) = ctx.db.provinces.get_mut(prid) {
        let map_key = target_key.unwrap_or_else(|| bid.to_owned());
        let stored_lv = if cur_ruined { 0 } else { cur_lv };
        let entry_id = prov
            .buildings
            .as_ref()
            .and_then(|b| b.get(&map_key)?.get("id")?.as_str())
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| {
                let n = prov
                    .extras
                    .get("next_building")
                    .and_then(Value::as_i64)
                    .unwrap_or(1)
                    .max(1);
                prov.extras.insert("next_building".to_owned(), json!(n + 1));
                format!("{prov_id_s}_b{n}")
            });
        if let Some(map) =
            sim_world::provinces::buildings::try_normalize_buildings_map(&mut prov.buildings)
        {
            let mut obj = map
                .get(&map_key)
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            obj.insert("id".to_owned(), Value::String(entry_id));
            obj.insert("kind".to_owned(), Value::String(bid.to_owned()));
            obj.insert("level".to_owned(), json!(stored_lv));
            obj.insert("target".to_owned(), json!(next_lv));
            obj.insert("state".to_owned(), Value::String("building".to_owned()));
            obj.insert("left".to_owned(), json!(build_left));
            obj.insert("ruined".to_owned(), Value::Bool(false));
            obj.insert("unpaid".to_owned(), json!(0));
            obj.insert("infra".to_owned(), json!(def.infra));
            obj.insert("cap_b".to_owned(), json!(def.cap_b));
            obj.insert("funded_by_sect".to_owned(), Value::String(sid.to_string()));
            obj.insert(
                "funded_by_player".to_owned(),
                Value::String(pid.to_string()),
            );
            map.insert(map_key, Value::Object(obj));
        }
    }
    // T-044: award v1 `fund_building` perks from `sects_members.json` (`contribution_per_cash = 0.25`,
    // `standing_events.mission = 3.0`) and record `player_fund_building` event.
    let contrib_per_cash = ctx
        .game_data
        .and_then(|gd| gd.sects_members.config.get("contribution_per_cash"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25)
        .max(0.0);
    let standing_gain = ctx
        .game_data
        .and_then(|gd| gd.sects_members.config.get("standing_events"))
        .and_then(|se| se.get("mission"))
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0)
        .max(0.0);
    let contrib_gain = (cost * contrib_per_cash).round().max(1.0);
    let _ =
        sim_world::sects::members::change_standing(ctx.db, sid, pid, standing_gain, contrib_gain);
    let places_vec = seat_place_opt
        .into_iter()
        .map(Value::String)
        .collect::<Vec<_>>();
    push_story_event(
        ctx,
        "player_fund_building",
        Some("province_building"),
        format!(
            "Funded province building '{bid}' Lv.{next_lv} in {prov_id_s} ({cost:.0} LT, +{contrib_gain:.0} contrib)"
        ),
        false,
        vec![Value::String(pid.to_string())],
        places_vec,
    );
    ack(
        "fund_building",
        format!(
            "queued building '{bid}' Lv.{next_lv} in {prov_id_s} ({build_left} season(s), paid {cost:.0} LT, +{contrib_gain:.0} contrib)"
        ),
    )
}
