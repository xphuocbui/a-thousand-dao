//! Master Refiner commission seat validation, fee transfer, and Grade-3+ masterwork art pooling
//! (`RC14-5A-04`, `RC14-5A-05`, `RC14-5A-51`).

use serde_json::Value;
use sim_api::Reply;
use sim_core::{GodotPcg32, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::{CombatArtDef, DataVal, GameData};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::economy::market_of_region;
use sim_world::provinces::buildings::read_buildings_snapshot;

use crate::actions::{ActionCtx, err};

/// Validated Master Refiner Commission seat snapshot (`RC14-5A-04`).
#[derive(Debug, Clone)]
pub(super) struct CommissionSeat {
    pub(super) forge_level: i64,
    pub(super) payee: Option<Holder>,
}

fn seat_artifact_forge_level(db: &WorldDb, gd: Option<&GameData>, place_id: &str) -> i64 {
    let Some(place) = parse_prefixed_id::<PlaceId>("l", place_id).and_then(|l| db.places.get(l))
    else {
        return 0;
    };
    let prov = place
        .province_id
        .as_deref()
        .and_then(|v| parse_prefixed_id::<ProvinceId>("v", v))
        .and_then(|vid| db.provinces.get(vid))
        .or_else(|| {
            db.provinces.iter().find_map(|(_, pv)| {
                (pv.seat_place.as_deref() == Some(place_id)
                    || pv.places.iter().any(|p| p == place_id))
                .then_some(pv)
            })
        });
    if let Some(pv) = prov
        && (pv.seat_place.as_deref() == Some(place_id)
            || (pv.seat_place.as_deref().is_none_or(str::is_empty)
                && pv.places.iter().any(|p| p == place_id)))
    {
        let upkept = gd
            .and_then(|d| d.province_buildings.kinds.get("artifact_forge"))
            .is_none_or(|dv| dv.get("kind").and_then(DataVal::as_str) == Some("upkept"));
        let (mut saw, mut total) = (false, 0_i64);
        for (kind, entry) in read_buildings_snapshot(pv.buildings.as_ref()) {
            if kind != "artifact_forge" {
                continue;
            }
            saw = true;
            let ruined = entry
                .get("ruined")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || matches!(
                    entry.get("state").and_then(Value::as_str),
                    Some("ruined" | "cancelled")
                );
            let unpaid = entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
            if !ruined && (!upkept || unpaid <= 0) {
                total += entry
                    .as_i64()
                    .or_else(|| entry.get("level").and_then(Value::as_i64))
                    .unwrap_or(0)
                    .max(0);
            }
        }
        if saw {
            return total;
        }
    }
    let hall_lv = |h: Option<&Value>| {
        h.and_then(|v| v.get("artifact_forge"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0)
    };
    let raw_h = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or(place.sect_id.as_deref())
        .unwrap_or("");
    if let Ok(sid) = raw_h.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
        && s.hq_place_id.as_deref() == Some(place_id)
    {
        let lv = hall_lv(s.halls.as_ref());
        if lv > 0 {
            return lv;
        }
    }
    for (_, s) in db.sects.iter() {
        if s.hq_place_id.as_deref() == Some(place_id) {
            let lv = hall_lv(s.halls.as_ref());
            if lv > 0 {
                return lv;
            }
        }
    }
    hall_lv(place.extras.get("halls"))
}

fn seat_holder_realm_index(db: &WorldDb, place_id: &str, exclude_pid: PersonId) -> i64 {
    let Some(place) = parse_prefixed_id::<PlaceId>("l", place_id).and_then(|l| db.places.get(l))
    else {
        return 0;
    };
    let raw_h = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or(place.sect_id.as_deref())
        .unwrap_or("");
    let max_in = |by_sect: bool, needle: &str| -> i64 {
        let mut best = -1_i64;
        for &id in db.living() {
            if id == exclude_pid {
                continue;
            }
            let Some(p) = db.people.get(id) else {
                continue;
            };
            if !p.alive || p.is_player || p.is_beast {
                continue;
            }
            let f = if by_sect {
                p.sect_id.as_deref()
            } else {
                p.location_id.as_deref()
            };
            if f == Some(needle) {
                best = best.max(p.realm_index.max(0));
            }
        }
        best
    };
    if let Ok(sid) = raw_h.parse::<SectId>()
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        let r = max_in(true, raw_h);
        if r >= 0 {
            return r;
        }
    }
    max_in(false, place_id).max(0)
}

fn are_sects_at_war(db: &WorldDb, a: &str, b: &str) -> bool {
    if a.is_empty() || b.is_empty() || a == b {
        return false;
    }
    let chk = |from: &str, to: &str| -> bool {
        let Some(s) = from.parse::<SectId>().ok().and_then(|id| db.sects.get(id)) else {
            return false;
        };
        let in_w = match s.wars.as_ref() {
            Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(to)),
            Some(Value::Object(m)) => m.contains_key(to),
            _ => false,
        };
        let rel_w = s
            .relation
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|m| m.get(to))
            .and_then(Value::as_str)
            == Some("war");
        in_w || rel_w
    };
    chk(a, b) || chk(b, a)
}

/// Validates Option A Master Refiner Commission seat gates (`RC14-5A-04`): active `artifact_forge`,
/// non-closed/non-hostile/non-embargoed seat, and `target_tier <= min(realm_idx, seat_max_tier)`.
pub(super) fn validate_commission_seat(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    target_tier: i64,
) -> Result<CommissionSeat, Box<Reply>> {
    let Some(p) = db.people.get(pid) else {
        return Err(Box::new(err("no_player", "character missing")));
    };
    if target_tier > p.realm_index.max(0) {
        return Err(Box::new(err(
            "realm_too_low",
            format!("Commissioning tier {target_tier} requires realm {target_tier}."),
        )));
    }
    let place_id = p.location_id.as_deref().unwrap_or("");
    let forge_lv = seat_artifact_forge_level(db, gd, place_id);
    let Some(pl) = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|lid| db.places.get(lid))
        .filter(|_| forge_lv >= 1)
    else {
        return Err(Box::new(err(
            "no_forge",
            "Commissioned upgrades require an active Artifact Forge at this seat.",
        )));
    };
    let holder_sect_id = pl
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or(pl.sect_id.as_deref())
        .unwrap_or("")
        .to_owned();
    let (mut ctrl_sid, mut market_rec, mut mkt_sid) = (holder_sect_id.clone(), None, String::new());
    if let Some(rid) = pl.region_id.as_deref().filter(|s| !s.is_empty()) {
        if !db.markets.is_empty() {
            let mid = market_of_region(db, rid);
            if let Some(m) = (!mid.is_empty()).then(|| db.markets.get(&mid)).flatten() {
                mkt_sid = m
                    .fields
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                if ctrl_sid.is_empty() {
                    ctrl_sid = mkt_sid.clone();
                }
                market_rec = Some(m);
            }
        }
        if ctrl_sid.is_empty()
            && let Some(rh) = rid
                .parse::<sim_core::RegionId>()
                .ok()
                .and_then(|id| db.regions.get(id))
                .and_then(|r| r.holder.as_ref()?.as_str())
        {
            ctrl_sid = rh.to_owned();
        }
    }
    let ctrl_sect = ctrl_sid
        .parse::<SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid));
    if ctrl_sect.is_some_and(|s| {
        sim_rules::dao::way_closes::is_righteous_sect_alignment(s.alignment.as_deref())
    }) && crate::actions::dao::person_way_close_restrictions(p, db, gd, None)
        .no_righteous_sect_trade
    {
        return Err(Box::new(err(
            "way_close_forbidden",
            "Your Way's vow forbids commissioning upgrades from a righteous sect.",
        )));
    }
    let is_str_ci = |v: Option<&Value>, w: &str| {
        v.and_then(Value::as_str)
            .is_some_and(|s| s.eq_ignore_ascii_case(w))
    };
    let is_closed = pl.extras.get("closed").and_then(Value::as_bool) == Some(true)
        || is_str_ci(pl.extras.get("market_state"), "closed")
        || is_str_ci(pl.extras.get("status"), "closed")
        || ctrl_sect.is_some_and(|s| {
            s.status.as_deref().unwrap_or("active") != "active"
                || s.state.as_deref() == Some("Fallen")
                || s.extras.get("closed").and_then(Value::as_bool) == Some(true)
        })
        || market_rec.is_some_and(|m| {
            m.fields.get("closed").and_then(Value::as_bool) == Some(true)
                || is_str_ci(m.fields.get("status"), "closed")
        });
    if is_closed {
        return Err(Box::new(err(
            "seat_closed",
            "This forge seat is closed to commissions.",
        )));
    }
    let hostile_t = gd
        .and_then(|d| d.sects_members.config.get("hostile_threshold"))
        .and_then(DataVal::as_f64)
        .unwrap_or(-30.0);
    let standing = if ctrl_sid.is_empty() {
        0.0
    } else {
        db.standing
            .get(&format!("{ctrl_sid}:{pid}"))
            .map_or(0.0, |s| s.standing)
    };
    let at_war = p
        .sect_id
        .as_deref()
        .is_some_and(|ps| are_sects_at_war(db, ps, &ctrl_sid));
    if !ctrl_sid.is_empty() && (standing <= hostile_t || at_war) {
        return Err(Box::new(err(
            "sect_hostile",
            "The controlling sect is hostile and refuses commissions.",
        )));
    }
    let is_member = !ctrl_sid.is_empty() && p.sect_id.as_deref() == Some(ctrl_sid.as_str());
    let is_embargoed = pl.extras.get("embargoed").and_then(Value::as_bool) == Some(true)
        || is_str_ci(pl.extras.get("market_state"), "embargoed")
        || ctrl_sect.is_some_and(|s| {
            s.dials
                .as_ref()
                .and_then(|d| d.get("openness")?.as_i64())
                .unwrap_or(2)
                <= 0
        });
    if is_embargoed && !is_member {
        return Err(Box::new(err(
            "seat_embargoed",
            "This seat is embargoed to outsiders.",
        )));
    }
    let max_t = gd
        .and_then(|d| d.crafting_refining.config.get("difficulty"))
        .and_then(DataVal::as_list)
        .map_or(4_i64, |l| l.len().saturating_sub(1) as i64);
    let seat_max_tier = max_t.min(seat_holder_realm_index(db, place_id, pid).max(forge_lv));
    if target_tier > seat_max_tier {
        return Err(Box::new(err(
            "seat_tier_too_low",
            format!("Seat master can only forge up to tier {seat_max_tier}."),
        )));
    }
    let payee = if let Ok(sid) = ctrl_sid.parse::<SectId>()
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        Some(Holder::Sect(sid))
    } else if !mkt_sid.is_empty() {
        Some(Holder::Pool(MarketKey(mkt_sid)))
    } else {
        None
    };
    Ok(CommissionSeat {
        forge_level: forge_lv,
        payee,
    })
}

/// Atomically burns fuel base and transfers commission fee to the holding sect or market pool
/// (`RC14-5A-04`).
pub(super) fn debit_commission_fee(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    fuel_base: i64,
    comm_fee: i64,
    payee: Option<Holder>,
) -> Option<Reply> {
    let holder = ctx.holder_of(pid);
    let total = fuel_base.max(0).saturating_add(comm_fee.max(0));
    if total > 0 && ctx.db.ledger.balance(&holder) + 1e-9 < (total as f64) {
        return Some(err(
            "insufficient_stones",
            format!("Need {total} LT (fuel {fuel_base} + commission fee {comm_fee})."),
        ));
    }
    if fuel_base > 0
        && let Err(e) = ctx.db.ledger.burn(
            &holder,
            fuel_base as f64,
            &MoneyCause::Custom("burn_craft".to_owned()),
        )
    {
        return Some(err("insufficient_stones", e.to_string()));
    }
    if comm_fee > 0 {
        let res = match payee {
            Some(dest) => ctx.db.ledger.transfer(
                &holder,
                &dest,
                comm_fee as f64,
                &MoneyCause::Moved("refining_commission".to_owned()),
            ),
            None => ctx.db.ledger.burn(
                &holder,
                comm_fee as f64,
                &MoneyCause::Custom("burn_craft".to_owned()),
            ),
        };
        if let Err(e) = res {
            if fuel_base > 0 {
                let _ = ctx.db.ledger.mint(
                    &holder,
                    fuel_base as f64,
                    &MoneyCause::Custom("commission_rollback".to_owned()),
                );
            }
            return Some(err("insufficient_stones", e.to_string()));
        }
    }
    None
}

/// Base-ID -> preferred Combat Art tags for Grade 3-4 Masterwork Art rolling (`item_factory.gd`).
fn masterwork_base_tags(base_id: &str) -> &'static [&'static str] {
    match base_id {
        "phi_kiem" => &["sword"],
        "thuong" => &["spear", "pierce"],
        "mao" => &["spear", "pierce", "harpoon"],
        "cung" => &["bow", "pierce"],
        "con" => &["staff"],
        "sao_do" => &["staff", "pole", "wave"],
        "phu" => &["heavy", "saber", "sabre"],
        "bua_ren" => &["heavy", "hammer", "slam", "quench"],
        "keo_cat" => &["sword", "cut", "saber", "sabre"],
        "cham" | "tien_tieu" => &["needle", "pierce", "quick"],
        "lac_thiet" => &["heavy", "strike", "fire"],
        "an" => &["seal", "heavy"],
        "but_long" => &["seal", "talisman"],
        "ban_tinh" => &["formation", "coin", "control"],
        "ky" => &["formation", "field"],
        "co" => &["formation", "song", "bell"],
        "cam" => &["song", "echo"],
        "chuong_rong" => &["bell", "song", "soul"],
        "phien" => &["fan", "wind", "quick"],
        "quat_so" => &["fan", "wind", "seal"],
        "chuong" => &["bell", "ward"],
        "thuan" => &["ward", "body", "stance"],
        "giap" => &["ward", "body", "mantle"],
        "dao_bao" => &["ward", "body", "mantle", "cleanse"],
        "ho_lo" => &["heal", "pill", "cleanse", "buff"],
        "kinh" => &["ward", "soul", "light", "quang"],
        "huong_lo" => &["soul", "smoke", "heal", "cleanse"],
        "dang" => &["soul", "fire", "light", "ward"],
        "loi_truong" => &["lightning", "thunder", "bolt"],
        "nhan" => &["buff", "ward", "quick"],
        "ngoc_boi" => &["ward", "cleanse", "heal", "buff"],
        _ => &[],
    }
}

fn to_engine_element(gd: &GameData, elem: &str) -> String {
    let clean = elem.trim().to_ascii_lowercase();
    if clean.is_empty() {
        return String::new();
    }
    if let Some(m) = gd
        .combat_engine
        .character_mods
        .get("scope_element")
        .and_then(DataVal::as_map)
        .and_then(|map| map.get(&clean))
        .and_then(DataVal::as_str)
    {
        return m.to_owned();
    }
    match clean.as_str() {
        "kim" => "metal",
        "moc" => "wood",
        "thuy" => "water",
        "hoa" => "fire",
        "tho" => "earth",
        "bang" => "ice",
        "loi" => "thunder",
        "phong" => "wind",
        "quang" => "light",
        "am" => "dark",
        "hu_khong" => "void",
        "huyet" => "blood",
        other => other,
    }
    .to_owned()
}

fn art_has_any_tag(art: &CombatArtDef, want: &[&str]) -> bool {
    art.tags.iter().any(|t| want.contains(&t.as_str()))
        || art
            .fields
            .get("tags")
            .and_then(DataVal::as_list)
            .is_some_and(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .any(|t| want.contains(&t))
            })
}

/// Returns the sorted, base-archetype-matched Masterwork Combat Art pool (`item_factory.gd:556`,
/// `RC14-5A-05`, `RC14-5A-51`).
pub(super) fn masterwork_art_pool(
    gd: &GameData,
    base_id: &str,
    elem: &str,
    grade: usize,
) -> Vec<String> {
    if grade < 3 || gd.combat_arts.is_empty() {
        return Vec::new();
    }
    let eng = to_engine_element(gd, elem);
    let collect_src = |want_src: &str, by_el: bool| -> Vec<String> {
        let mut out: Vec<String> = gd
            .combat_arts
            .iter()
            .filter_map(|(_, k, a)| {
                let src = a
                    .fields
                    .get("source")
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                if src != want_src {
                    return None;
                }
                if by_el && !eng.is_empty() && !a.element.is_empty() && a.element != eng {
                    return None;
                }
                Some(k.to_owned())
            })
            .collect();
        if out.is_empty() && by_el && !eng.is_empty() {
            out = gd
                .combat_arts
                .iter()
                .filter(|(_, _, a)| {
                    a.fields.get("source").and_then(DataVal::as_str) == Some(want_src)
                })
                .map(|(_, k, _)| k.to_owned())
                .collect();
        }
        out.sort();
        out
    };
    let mut elem_pool = collect_src("part_authored", true);
    if grade == 3 {
        elem_pool.extend(collect_src("part_common", true));
        elem_pool.sort();
        elem_pool.dedup();
    }
    let want_tags = masterwork_base_tags(base_id);
    if !want_tags.is_empty() {
        let filter_tags = |src: &[String]| -> Vec<String> {
            src.iter()
                .filter(|id| {
                    gd.combat_arts
                        .get_by_key(id.as_str())
                        .is_some_and(|a| art_has_any_tag(a, want_tags))
                })
                .cloned()
                .collect()
        };
        let matched = filter_tags(&elem_pool);
        if !matched.is_empty() {
            return matched;
        }
        let mut all_pool = collect_src("part_authored", false);
        if grade == 3 {
            all_pool.extend(collect_src("part_common", false));
            all_pool.sort();
            all_pool.dedup();
        }
        let cross = filter_tags(&all_pool);
        if !cross.is_empty() {
            return cross;
        }
    }
    elem_pool
}

/// Canonical deterministic seed tag matching `ItemFactory.masterwork_art_tag`.
pub(super) fn masterwork_art_tag(
    base_id: &str,
    tier_idx: usize,
    grade: usize,
    elem: &str,
    affixes: &[Value],
) -> String {
    let mut tag = format!("{base_id}:{tier_idx}:{grade}:{elem}:{}", affixes.len());
    if let Some(first) = affixes.first().and_then(Value::as_object) {
        let aid = first.get("id").and_then(Value::as_str).unwrap_or("");
        let aval = first.get("value").and_then(Value::as_f64).unwrap_or(0.0);
        tag.push_str(&format!(":{aid}:{aval:.1}"));
    }
    tag
}

/// Deterministically rolls a Grade-3+ masterwork art via keyed sub-stream (`0` draws on caller
/// `rng`, `RC14-5A-51`).
pub(super) fn masterwork_authored_art(
    gd: &GameData,
    base_id: &str,
    elem: &str,
    tier_idx: usize,
    grade: usize,
    seed_tag: &str,
) -> Option<String> {
    let pool = masterwork_art_pool(gd, base_id, elem, grade);
    if pool.is_empty() {
        return None;
    }
    let key = format!("mw_art:{base_id}:{elem}:{tier_idx}:{grade}:{seed_tag}");
    let mut r = GodotPcg32::keyed_str(&key);
    let idx = r.randi_range(0, (pool.len() - 1) as i32) as usize;
    pool.get(idx).cloned()
}
