//! Live `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` view builders.

#[path = "world_market.rs"]
mod world_market;
#[path = "world_province.rs"]
mod world_province;

pub(crate) use world_market::lookup_good_meta;
pub use world_market::{
    build_market_detail, build_market_detail_for, build_market_detail_for_locale,
};
pub use world_province::{
    build_province_detail, build_province_detail_for, build_province_detail_for_data,
};
use world_province::{parse_province_buildings, province_owner_sect_id};

use serde_json::Value;
use sim_api::{
    RankingRowDto, RankingsView, SectLeverDto, SectMemberRowDto, SectShopItemDto, SectView,
    SectWarDto, SectWorkDto,
};
use sim_core::{PersonId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};

use super::{
    canonical_sect_rank_slug, item_template_id, len_u32, resolve_abs_season,
    resolve_clock_abs_season, resolve_person_id, resolve_portrait_path_with_data, sect_name,
};

/// Builds a live [`SectView`] backed by `WorldDb::sects`, `by_sect`, and `MoneyLedger`.
#[must_use]
pub fn build_sect_detail(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<SectView> {
    build_sect_detail_with_data(requested_sect_id, session, db, None)
}

/// Builds a live [`SectView`] enriched with `gd.sects_members` and `gd.sects_teaching` metadata.
#[must_use]
pub fn build_sect_detail_with_data(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<SectView> {
    let player_pid = resolve_person_id(None, session, db);
    let player_sect = player_pid
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.sect_id.clone());

    let sid = requested_sect_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<SectId>().ok())
        .filter(|&id| db.sects.get(id).is_some())
        .or_else(|| {
            player_sect
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .filter(|&id| db.sects.get(id).is_some())
        })
        .or_else(|| db.sects.iter().next().map(|(id, _)| id))?;

    let sect = db.sects.get(sid)?;
    let leader_name = sect
        .leader_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .and_then(|pid| db.people.get(pid))
        .map(|p| p.name.clone());

    let abs_season = resolve_abs_season(session, db);
    let mut diplomacy = Vec::new();
    let active_wars: Vec<String> = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|w| {
                    let is_active = w
                        .get("status")
                        .and_then(Value::as_str)
                        .is_none_or(|st| st == "active");
                    if !is_active {
                        return None;
                    }
                    let a = w.get("a").and_then(Value::as_str)?;
                    let d = w.get("d").and_then(Value::as_str)?;
                    if crate::host_views::sects_have_active_truce(db, a, d, abs_season) {
                        return None;
                    }
                    if a == sect.id {
                        Some(d.to_owned())
                    } else if d == sect.id {
                        Some(a.to_owned())
                    } else {
                        None
                    }
                })
                .collect()
        })
        .unwrap_or_default();
    let att_obj = sect.attitude.as_ref().and_then(Value::as_object);
    let live_attitude = |other_sid: &str| -> Option<f64> {
        att_obj
            .and_then(|m| m.get(other_sid))
            .and_then(Value::as_f64)
    };
    let mut seen_diplo: Vec<String> = Vec::new();
    let other_sect_meta = |other_sid: &str| -> (String, String, bool, Option<f64>, String, Option<f64>) {
        other_sid
            .parse::<SectId>()
            .ok()
            .and_then(|osid| db.sects.get(osid))
            .map_or_else(
                || (other_sid.to_owned(), String::new(), false, None, String::new(), None),
                |os| {
                    let is_vassal = os.lord_id.as_deref() == Some(sect.id.as_str())
                        && os.status.as_deref() != Some("fallen")
                        && os.state.as_deref() != Some("fallen")
                        && os.fell_year.is_none();
                    (
                        os.name.clone(),
                        os.key.clone(),
                        is_vassal,
                        os.compact_breach,
                        os.kind.clone().unwrap_or_else(|| "minor".to_owned()),
                        os.loyalty,
                    )
                },
            )
    };
    let war_meta_for = |other_sid: &str| -> (Option<String>, Option<String>, Option<f64>, Option<i32>) {
        db.world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .and_then(|arr| {
                arr.iter().find_map(|w| {
                    if w.get("status").and_then(Value::as_str).is_some_and(|st| st != "active") {
                        return None;
                    }
                    let a = w.get("a").and_then(Value::as_str)?;
                    let d = w.get("d").and_then(Value::as_str)?;
                    let role = if a == sect.id && d == other_sid {
                        "attacker"
                    } else if d == sect.id && a == other_sid {
                        "defender"
                    } else {
                        return None;
                    };
                    let goal = w.get("goal").or_else(|| w.get("goal_kind")).and_then(Value::as_str).map(str::to_owned);
                    let score = w.get("warscore").or_else(|| w.get("score")).and_then(Value::as_f64);
                    let yr = w.get("began_year").or_else(|| w.get("year")).and_then(Value::as_i64).map(|y| y as i32);
                    Some((Some(role.to_owned()), goal, score, yr))
                })
            })
            .unwrap_or((None, None, None, None))
    };
    let truce_rem = |other_sid: &str| -> Option<i32> {
        sect.truce
            .as_ref()
            .and_then(|t| t.get(other_sid))
            .and_then(Value::as_i64)
            .filter(|&v| v > 0)
            .map(|v| (if v > abs_season { v - abs_season } else { v }) as i32)
    };
    let push_diplo = |out: &mut Vec<SectWarDto>, other_sid: &str, status: &str, score: f64| {
        let (other_name, other_key, is_vassal, compact_breach, other_kind, loyalty) =
            other_sect_meta(other_sid);
        let eff_status = if is_vassal && status == "neutral" { "vassal" } else { status };
        let (war_role, war_goal, warscore, war_began_year) =
            if eff_status == "war" { war_meta_for(other_sid) } else { (None, None, None, None) };
        out.push(SectWarDto {
            sect_id: other_sid.to_owned(),
            sect_name: other_name,
            status: eff_status.to_owned(),
            relation_score: score,
            is_vassal,
            sect_key: other_key,
            compact_breach,
            sect_kind: other_kind,
            loyalty,
            truce_seasons_left: truce_rem(other_sid),
            war_role,
            war_goal,
            warscore,
            war_began_year,
        });
    };
    if let Some(rel_obj) = sect.relation.as_ref().and_then(Value::as_object) {
        for (other_sid, val) in rel_obj {
            seen_diplo.push(other_sid.clone());
            let in_truce =
                crate::host_views::sects_have_active_truce(db, &sect.id, other_sid, abs_season);
            let in_war = !in_truce && active_wars.iter().any(|w| w == other_sid);
            let (status, fallback_score) = if let Some(raw) = val.as_str() {
                if in_truce {
                    ("truce", -25.0)
                } else if in_war || raw == "war" {
                    ("war", -100.0)
                } else if raw == "truce" {
                    ("truce", -25.0)
                } else if matches!(raw, "pact" | "ally") {
                    ("ally", 75.0)
                } else if matches!(raw, "feud" | "rival") {
                    ("rival", -60.0)
                } else {
                    ("neutral", 0.0)
                }
            } else {
                let s = val.as_f64().unwrap_or(0.0);
                let st = if in_truce {
                    "truce"
                } else if in_war {
                    "war"
                } else if s >= 50.0 {
                    "ally"
                } else if s <= -30.0 {
                    "rival"
                } else {
                    "neutral"
                };
                (st, s)
            };
            let score = live_attitude(other_sid).unwrap_or(fallback_score);
            push_diplo(&mut diplomacy, other_sid, status, score);
        }
    }
    for war_sid in &active_wars {
        if !seen_diplo.iter().any(|s| s == war_sid) {
            seen_diplo.push(war_sid.clone());
            let score = live_attitude(war_sid).unwrap_or(-100.0);
            push_diplo(&mut diplomacy, war_sid, "war", score);
        }
    }
    // Scan active vassals (`lord_id == Some(sect.id)`) so all vassals surface in diplomacy (`RC5C-P1-10`, `C-06`).
    for (_, other) in db.sects.iter() {
        if other.id == sect.id
            || other.status.as_deref() == Some("fallen")
            || other.state.as_deref() == Some("fallen")
            || other.fell_year.is_some()
        {
            continue;
        }
        if other.lord_id.as_deref() == Some(sect.id.as_str())
            && !seen_diplo.iter().any(|s| s == &other.id)
        {
            seen_diplo.push(other.id.clone());
            push_diplo(&mut diplomacy, &other.id, "vassal", live_attitude(&other.id).unwrap_or(50.0));
        }
    }

    let members: Vec<SectMemberRowDto> = db
        .by_sect(sid)
        .iter()
        .filter_map(|&pid| db.people.get(pid).map(|p| (pid, p)))
        .map(|(mpid, p)| {
            let raw_rank = p
                .sect_rank
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("ngoai_mon");
            let rank = canonical_sect_rank_slug(raw_rank);
            let m_contrib = db
                .standing
                .get(&sim_world::sects::members::standing_key(sid, mpid))
                .map(|s| s.contribution);
            SectMemberRowDto {
                person_id: p.id.clone(),
                name: p.name.clone(),
                rank,
                realm_index: p.realm_index as i32,
                level: p.level as i32,
                age: p.age,
                attitude: p.attitude.as_ref().and_then(Value::as_i64).map(|a| a as i32),
                contribution: m_contrib,
                portrait_path: resolve_portrait_path_with_data(p, db, gd),
            }
        })
        .collect();

    let mut works = Vec::new();
    if let Some(due_obj) = sect.works_due.as_ref().and_then(Value::as_object) {
        let sav_obj = sect.works_saving.as_ref().and_then(Value::as_object);
        for (k, v) in due_obj {
            works.push(SectWorkDto {
                id: k.clone(),
                label: k.replace('_', " "),
                saved_lt: sav_obj
                    .and_then(|s| s.get(k))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0),
                due_lt: v.as_f64().unwrap_or(0.0),
            });
        }
    } else {
        // RC15-5C-09: per-building `due`/`saved` only; the sect-level scalar aggregate is emitted
        // once as a dedicated treasury-summary row, never duplicated onto N buildings.
        let scalar_saving = sect
            .works_saving
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let scalar_due = sect
            .works_due
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        for (_, prov) in db.provinces.iter() {
            let held = province_owner_sect_id(prov, db).as_deref() == Some(sect.id.as_str());
            if !held {
                continue;
            }
            for (idx, bld) in parse_province_buildings(prov).into_iter().enumerate() {
                if bld.ruined || (bld.level <= 0 && bld.state.as_deref() != Some("building")) {
                    continue;
                }
                let wid = format!("{}:{}:{idx}", prov.id, bld.kind);
                let label = if bld.state.as_deref() == Some("building") {
                    format!("{} · {} (building)", prov.name, bld.kind.replace('_', " "))
                } else {
                    format!(
                        "{} · {} Lv.{}",
                        prov.name,
                        bld.kind.replace('_', " "),
                        bld.level
                    )
                };
                works.push(SectWorkDto {
                    id: wid,
                    label,
                    saved_lt: bld.saved_lt.unwrap_or(0.0),
                    due_lt: bld.due_lt.unwrap_or(0.0),
                });
            }
        }
        if scalar_saving > 0.0 || scalar_due > 0.0 {
            works.push(SectWorkDto {
                id: format!("works:{}", sect.id),
                label: "Sect Works Fund".to_owned(),
                saved_lt: scalar_saving,
                due_lt: scalar_due,
            });
        }
    }

    let mut levers = Vec::new();
    // RC16-5C-02: detect `compact_keeper` across key (`thien_xu`), `archetype`, `doctrine`,
    // `extras["doctrine"]`, and `gd.sects_members.sect_archetypes` matching `sects_politics.rs`.
    let is_compact_keeper = sect.key == "thien_xu"
        || sect.archetype.as_deref() == Some("compact_keeper")
        || sect.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper")
        || sect.extras.get("doctrine").and_then(Value::as_str) == Some("compact_keeper")
        || gd
            .and_then(|d| d.sects_members.sect_archetypes.get(&sect.key))
            .map(String::as_str)
            == Some("compact_keeper");
    let lever_max = |k: &str| {
        if is_compact_keeper && k == "expansion" {
            1.0
        } else {
            4.0
        }
    };
    if let Some(dials) = sect.dials.as_ref().and_then(Value::as_object) {
        let dial_kv = |k: &String, v: f64| SectLeverDto {
            id: k.clone(),
            label: k.replace('_', " "),
            value: v,
            min: 0.0,
            max: lever_max(k),
        };
        for (k, v) in dials {
            if let Some(num) = v.as_f64() {
                levers.push(dial_kv(k, num));
            }
        }
    } else if let Some(d) = gd
        && let Some(arch) = d.sects_members.sect_archetypes.get(&sect.key)
        && let Some(preset) = d.sects_members.archetype_dials.get(arch)
    {
        levers.extend(preset.iter().map(|(k, &val)| SectLeverDto {
            id: k.clone(),
            label: k.replace('_', " "),
            value: f64::from(val),
            min: 0.0,
            max: lever_max(k),
        }));
    }

    let mut treasury_shop: Vec<SectShopItemDto> = Vec::new();
    if let Some(data) = gd
        && sect.status.as_deref() != Some("fallen")
        && sect.state.as_deref() != Some("fallen")
        && sect.fell_year.is_none()
    {
        for entry in sim_world::sects::economy::treasury_stock_for(sect, abs_season, data, db) {
            treasury_shop.push(SectShopItemDto {
                item_id: entry.item_id,
                name: entry.name,
                cost_lt: entry.cost_lt.max(0.0),
                cost_contrib: entry.cost_contrib.max(0.0),
                min_rank: entry.min_rank,
                stock: entry.stock,
                min_realm: entry.min_realm,
                min_skill: entry.min_skill,
            });
        }
    }
    for &iid in db.items_by_owner(&format!("sect:{sid}")) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
            || it.bound == Some(true)
            || it.reserved == Some(true)
            || it.consigned == Some(true)
            || it.lost == Some(true)
        {
            continue;
        }
        // RC16-5C-02: align owned `sect:<sid>` treasury shop pricing with `actions/sects_shop.rs:294-298`.
        let base_cost = (sim_world::economy::market_eval::v_appraised(it) as f64)
            .max(it.value.unwrap_or(10.0))
            .max(1.0)
            .round();
        let tpl = item_template_id(it);
        let pav_terms = gd
            .zip(tpl)
            .filter(|_| {
                matches!(
                    it.kind.as_deref(),
                    Some("cong_phap" | "manual" | "diagram_manual")
                )
            })
            .and_then(|(data, mid)| sim_world::sects::pavilion_manual_terms(data, &sect.key, mid));
        let cost_contrib = 0.0;
        let min_rank = pav_terms.as_ref().map_or_else(
            || {
                it.extras
                    .get("min_rank")
                    .and_then(Value::as_str)
                    .unwrap_or("outer")
                    .to_owned()
            },
            |t| t.req_rank.clone(),
        );
        treasury_shop.push(SectShopItemDto {
            item_id: it.id.clone(),
            name: it
                .name
                .clone()
                .or_else(|| tpl.map(str::to_owned))
                .unwrap_or_else(|| it.id.clone()),
            cost_lt: base_cost,
            cost_contrib,
            min_rank,
            stock: it.qty.map(|q| q.max(0.0).floor() as u32),
            min_realm: it
                .extras
                .get("min_realm")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32,
            min_skill: it
                .extras
                .get("min_skill")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32,
        });
    }

    // RC16-5C-02: check canonical `standing_key(sid, pid)` (`{sid}:{pid}`) + key + legacy reversed.
    let player_expelled = player_pid.is_some_and(|pid| {
        [
            sim_world::sects::members::standing_key(sid, pid),
            format!("{}:{pid}", sect.key),
            format!("{pid}:{}", sect.id),
            format!("{pid}:{}", sect.key),
        ]
        .iter()
        .any(|key| {
            db.standing
                .get(key)
                .and_then(|s| s.extras.get("expelled_from_sect"))
                .and_then(Value::as_bool)
                == Some(true)
        })
    });

    let standing_rec = player_pid.and_then(|pid| {
        [
            sim_world::sects::members::standing_key(sid, pid),
            format!("{pid}:{}", sect.id),
        ]
        .iter()
        .find_map(|key| db.standing.get(key))
    });

    // IC-W16-M1-10 & RC16-5C-30: sect sovereign priority fields.
    let pinned_wonder_id = sect
        .extras
        .get("pinned_wonder_id")
        .or_else(|| sect.extras.get("pinned_wonder"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let pinned_work_key = sect
        .extras
        .get("pinned_work_key")
        .or_else(|| sect.extras.get("pinned_work"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let pinnable_wonders: Vec<SectWorkDto> = db
        .great_projects
        .iter()
        .filter(|(_, gp)| {
            gp.founder_sect_id.as_deref() == Some(sect.id.as_str())
                || gp
                    .province_id
                    .strip_prefix('v')
                    .and_then(|n| n.parse::<u32>().ok())
                    .and_then(sim_core::ProvinceId::from_u32)
                    .and_then(|vid| db.provinces.get(vid))
                    .is_some_and(|pr| {
                        province_owner_sect_id(pr, db).as_deref() == Some(sect.id.as_str())
                    })
        })
        .map(|(k, gp)| SectWorkDto {
            id: k.clone(),
            label: gp
                .custom_name_en
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| gp.kind.replace('_', " ")),
            saved_lt: gp.pool_lt,
            due_lt: gp.target_cost,
        })
        .collect();

    let treasury_lt = db.ledger.sect_treasury(sid);
    let mut holds_count = 0_u32;
    let mut seat_facilities = Vec::new();
    let mut talisman_hall_level = 0_i32;
    for (_, prov) in db.provinces.iter() {
        if province_owner_sect_id(prov, db).as_deref() != Some(sect.id.as_str()) {
            continue;
        }
        holds_count = holds_count.saturating_add(1);
        let is_seat_prov = sect.hq_place_id.as_deref().is_some_and(|hq| prov.seat_place.as_deref() == Some(hq) || prov.places.iter().any(|p| p == hq));
        for bld in parse_province_buildings(prov) {
            if bld.level <= 0 || bld.ruined {
                continue;
            }
            if matches!(bld.kind.as_str(), "talisman_hall" | "phu_duong") {
                talisman_hall_level = talisman_hall_level.max(bld.level);
            }
            if is_seat_prov && !seat_facilities.iter().any(|k| k == &bld.kind) {
                seat_facilities.push(bld.kind);
            }
        }
    }
    if holds_count == 0 {
        holds_count = len_u32(sect.regions.len());
    }
    let bh_cfg = gd.and_then(|d| d.sects_members.config.get("beast_hall"));
    let beast_hall_price_lt = bh_cfg.and_then(|c| c.get("price_lt").or_else(|| c.get("cost_lt"))).and_then(sim_data::DataVal::as_f64).unwrap_or(144.0);
    let beast_hall_min_standing = bh_cfg.and_then(|c| c.get("min_standing")).and_then(sim_data::DataVal::as_f64).unwrap_or(10.0);
    let enf_cfg = gd.and_then(|d| d.sects_members.config.get("enforcement"));
    let p_realm = player_pid.and_then(|pid| db.people.get(pid)).map_or(0_usize, |p| p.realm_index.clamp(0, 4) as usize);
    let p_rank = player_pid.and_then(|pid| db.people.get(pid)).and_then(|p| p.sect_rank.as_deref()).unwrap_or("ngoai_mon");
    let atone_base = enf_cfg.and_then(|c| c.get("atonement_stone_cost_base")).and_then(sim_data::DataVal::as_f64).unwrap_or(500.0);
    let atone_mult = [1.0, 2.0, 4.0, 8.0, 16.0][p_realm];
    let atonement_stone_cost = (atone_base * atone_mult).round();
    let atone_cd = enf_cfg.and_then(|c| c.get("atonement_cooldown_seasons")).and_then(sim_data::DataVal::as_i64).unwrap_or(8);
    let unlock_s = standing_rec.and_then(|s| s.extras.get("atonement_unlock_season").and_then(Value::as_i64).or_else(|| s.extras.get("expelled_at_season").and_then(Value::as_i64).map(|e| e + atone_cd))).unwrap_or(0);
    let atonement_cooldown_left = (unlock_s - abs_season).max(0) as i32;
    let enforcement_warning = standing_rec.and_then(|s| s.extras.get("warning_reason").or_else(|| s.extras.get("expelled_reason")).and_then(Value::as_str)).map(str::to_owned);
    let enforcement_warning_count = standing_rec.and_then(|s| s.extras.get("warning_count").and_then(Value::as_u64)).unwrap_or(0) as u32;
    let rank_mult: f64 = match canonical_sect_rank_slug(p_rank).as_str() {
        "tong_chu" => 4.0, "truong_lao" => 2.5, "noi_mon" => 1.5, _ => 1.0,
    };
    let yearly_stipend_lt = (24.0_f64 * [1.0_f64, 3.0, 9.0, 27.0, 81.0][p_realm] * rank_mult).round();
    let yearly_stipend_cp = (15.0_f64 * rank_mult).round();
    let cur_year = session.year;
    let treasury_copay_used = sect.extras.get("last_treasury_copay_year").and_then(Value::as_i64) == Some(cur_year);
    let treasury_copay_floor_lt = (treasury_lt * 0.25).round().max(250.0);
    let player_is_member = player_sect.as_deref() == Some(sect.id.as_str());
    let treasury_copay_eligible = player_is_member && !treasury_copay_used && treasury_lt > treasury_copay_floor_lt && matches!(canonical_sect_rank_slug(p_rank).as_str(), "truong_lao" | "tong_chu");

    Some(SectView {
        sect_id: sect.id.clone(),
        key: sect.key.clone(),
        name: sect.name.clone(),
        sect_kind: sect.kind.clone().unwrap_or_else(|| "minor".to_owned()),
        status: sect
            .status
            .clone()
            .or_else(|| sect.state.clone())
            .unwrap_or_else(|| "active".to_owned()),
        alignment: sect
            .alignment
            .clone()
            .unwrap_or_else(|| "neutral".to_owned()),
        leader_id: sect.leader_id.clone(),
        leader_name,
        hq_place_id: sect.hq_place_id.clone(),
        treasury_lt,
        gross_income_lt: sect.gross_income.unwrap_or(0.0),
        member_count: len_u32(members.len()),
        capacity: sect.capacity.unwrap_or(0.0),
        hegemony_rank: sect.hegemony_rank.unwrap_or(0) as i32,
        diplomacy,
        members,
        works,
        levers,
        player_is_member,
        treasury_shop,
        player_expelled,
        player_contribution: standing_rec.map(|s| s.contribution),
        player_standing: standing_rec.map(|s| s.standing),
        pinned_wonder_id,
        pinned_work_key,
        pinnable_wonders,
        founded_year: sect.founded_year.map(|y| y as i32),
        holds_count,
        seat_facilities,
        war_weariness: sect.extras.get("war_weariness").and_then(Value::as_f64).unwrap_or(0.0),
        compact_breach: sect.compact_breach.or_else(|| sect.extras.get("compact_breach").and_then(Value::as_f64)),
        beast_hall_price_lt,
        beast_hall_min_standing,
        talisman_hall_level,
        enforcement_warning,
        enforcement_warning_count,
        atonement_cooldown_left,
        atonement_stone_cost,
        yearly_stipend_lt,
        yearly_stipend_cp,
        treasury_copay_eligible,
        treasury_copay_used,
        treasury_copay_floor_lt,
    })
}

/// Builds the live paginated `T-1` combat power [`RankingsView`].
#[must_use]
pub fn build_rankings(
    realm_filter: Option<i32>,
    offset: u32,
    limit: u32,
    db: &WorldDb,
) -> RankingsView {
    build_rankings_with_data(realm_filter, offset, limit, db, None)
}

/// Builds the live paginated `T-1` combat power [`RankingsView`] with `GameData` for accurate
/// portrait resolution (`IC-W16-M1-10`, `RC16-5C-30`).
#[must_use]
pub fn build_rankings_with_data(
    realm_filter: Option<i32>,
    offset: u32,
    limit: u32,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RankingsView {
    let ratings_season = db
        .ratings
        .get("~season")
        .and_then(|r| r.n)
        .filter(|&n| n > 0)
        .or_else(|| {
            let cy = db
                .world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("year").or_else(|| c.get("kd_year")))
                .and_then(Value::as_i64)
                .map_or(0, |y| y as i32);
            let abs = resolve_clock_abs_season(cy, 0, db);
            (abs > 0).then_some(abs)
        })
        .unwrap_or(0) as i32;

    let to_power = |raw: f64| {
        gd.map_or(raw, |d| {
            sim_rules::cultivation::ladder::rating_power_number(d, raw) as f64
        })
    };
    let mut scored: Vec<(f64, u32, f64, PersonId, RankingRowDto)> = Vec::new();
    for (key, rec) in db.ratings.iter() {
        if key.starts_with('~') || rec.state.as_deref() == Some("gone") {
            continue;
        }
        let Ok(pid) = key.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast {
            continue;
        }
        let r_idx = p.realm_index as i32;
        if let Some(rf) = realm_filter
            && r_idx != rf
        {
            continue;
        }
        let raw_elo = rec
            .base
            .map(|b| b + rec.offset.unwrap_or(0.0))
            .or(rec.prev)
            .unwrap_or(0.0);
        let matches = rec.n.unwrap_or(0).max(0) as u32;
        scored.push((
            raw_elo,
            matches,
            p.age,
            pid,
            RankingRowDto {
                rank: 0,
                person_id: p.id.clone(),
                name: p.name.clone(),
                sect_id: p.sect_id.clone(),
                sect_name: sect_name(db, p.sect_id.as_deref()),
                realm_index: r_idx,
                level: p.level as i32,
                rating: to_power(raw_elo),
                prev_rating: rec.prev.map(to_power),
                matches,
                age: Some(p.age),
                sex: p.gender.clone(),
                portrait_path: resolve_portrait_path_with_data(p, db, gd),
            },
        ));
    }
    scored.sort_by(|a, b| {
        b.0.total_cmp(&a.0).then_with(|| b.1.cmp(&a.1)).then_with(|| b.2.total_cmp(&a.2)).then_with(|| a.3.cmp_numeric(b.3))
    });
    let total = len_u32(scored.len());
    let applied_limit = limit.clamp(1, 500);
    let rows = scored.into_iter().enumerate().skip(offset as usize).take(applied_limit as usize)
        .map(|(idx, (_, _, _, _, mut row))| { row.rank = len_u32(idx + 1); row }).collect();
    RankingsView { ratings_season, realm_filter, offset, limit: applied_limit, total, rows }
}
