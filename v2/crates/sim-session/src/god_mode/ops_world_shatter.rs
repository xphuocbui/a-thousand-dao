//! Sect founding and shattering divine operations (extracted from `ops_world_sects.rs`).

use serde_json::{Value, json};
use sim_core::{PersonId, PlaceId, RegionId, SectId};
use sim_data::SectRecord;
use sim_state::MoneyCause;

use crate::SimHost;
use crate::god_mode::{
    GodModeArgs, abs_season, display, log_divine_event_with_data, mark_person_divine_touched,
    mark_sect_divine_touched, parse_living_person, parse_place, parse_sect, place_key,
};

fn lord_chain_contains(db: &sim_state::WorldDb, start: SectId, needle: SectId) -> bool {
    let mut cur = Some(start);
    for _ in 0..64 {
        let Some(sid) = cur else {
            return false;
        };
        if sid == needle {
            return true;
        }
        cur = db
            .sects
            .get(sid)
            .and_then(|s| s.lord_id.as_deref())
            .and_then(|s| s.parse::<SectId>().ok());
    }
    false
}

pub(crate) fn op_found_sect(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.secondary_id)?;
    let founder_pid = parse_living_person(host, args.target_id)?;
    let f_str = founder_pid.to_string();
    if host.db.ledger.player_id() == Some(founder_pid)
        || host.db.people.get(founder_pid).is_some_and(|p| p.is_player)
    {
        return Err((
            "player_cannot_found_sect",
            "Detach from embodied host before founding a sect via God Mode.".to_owned(),
        ));
    }
    let minor_capacity = host.game_data.as_deref().map_or(31.0, |gd| {
        let cfg = gd
            .world_generation
            .sections
            .get("continent")
            .and_then(|c| c.get("sect_capacity"));
        let i = cfg
            .and_then(|s| s.get("i"))
            .and_then(sim_data::DataVal::as_f64)
            .unwrap_or(0.25);
        let base = cfg
            .and_then(|s| s.get("cap_base")?.get("minor")?.as_f64())
            .unwrap_or(25.0);
        (base * (1.0 + i)).floor()
    });
    let already_leads = host.db.sects.iter().any(|(_, s)| {
        s.status.as_deref().unwrap_or("active") == "active"
            && s.leader_id.as_deref() == Some(f_str.as_str())
    });
    if already_leads {
        return Err((
            "founder_already_sect_leader",
            format!("{founder_pid} already leads an active sect."),
        ));
    }
    let hq_key = place_key(lid);
    let hq_occupied = host.db.sects.iter().any(|(_, s)| {
        s.status.as_deref().unwrap_or("active") == "active"
            && s.hq_place_id.as_deref() == Some(hq_key.as_str())
    });
    if hq_occupied {
        return Err((
            "hq_occupied",
            format!("An active sect is already headquartered at {hq_key}."),
        ));
    }
    let prev_sect = host
        .db
        .people
        .get(founder_pid)
        .and_then(|p| p.parsed_sect_id());
    let sect_name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Celestial Mandate Sect");
    let start_raw = args.amount.unwrap_or(5_000.0);
    if !start_raw.is_finite() || start_raw < 0.0 {
        return Err((
            "invalid_amount",
            "treasury must be finite and non-negative.".to_owned(),
        ));
    }
    let start_treasury = start_raw.clamp(0.0, 1_000_000.0);
    let raw_sid = host.db.alloc_id("sects");
    let Some(sid) = SectId::from_u32(raw_sid) else {
        return Err(("alloc_failed", "Sect ID allocation failed.".to_owned()));
    };
    if let Some(old_sid) = prev_sect
        && let Some(old_s) = host.db.sects.get_mut(old_sid)
    {
        old_s.members.retain(|m| m != &f_str);
    }
    let s_str = sid.to_string();
    let region_id = host.db.places.get(lid).and_then(|p| p.region_id.clone());
    // RC14-5B-35: minor sect inside an active great sect's region starts as its loyal vassal.
    let lord_id = region_id
        .as_deref()
        .and_then(|r| sim_state::parse_prefixed_id::<RegionId>("r", r))
        .and_then(|rid| host.db.regions.get(rid))
        .and_then(|r| r.holder.as_ref().and_then(Value::as_str))
        .and_then(|h| h.parse::<SectId>().ok())
        .filter(|&hsid| {
            host.db.sects.get(hsid).is_some_and(|hs| {
                hs.status.as_deref().unwrap_or("active") != "fallen"
                    && hs.kind.as_deref() == Some("great")
            })
        })
        .map(|hsid| hsid.to_string());
    let (loyalty, loyalty_state) = if lord_id.is_some() {
        (Some(60.0), Some(json!("loyal")))
    } else {
        (Some(100.0), Some(json!("independent")))
    };
    let alignment = args
        .params
        .and_then(|m| m.get("alignment"))
        .map(|s| s.trim().to_ascii_lowercase())
        .map(|s| match s.as_str() {
            "chinh" | "righteous" => "chinh".to_owned(),
            "ma" | "ta" | "demonic" => "ma".to_owned(),
            "trung" | "neutral" => "trung".to_owned(),
            _ => "trung".to_owned(),
        })
        .unwrap_or_else(|| "trung".to_owned());
    let sect = SectRecord {
        id: s_str.clone(),
        key: s_str.clone(),
        name: sect_name.to_owned(),
        status: Some("active".to_owned()),
        state: Some("active".to_owned()),
        kind: Some("minor".to_owned()),
        alignment: Some(alignment),
        hq_place_id: Some(hq_key.clone()),
        region_id,
        leader_id: Some(f_str.clone()),
        lord_id,
        loyalty,
        capacity: Some(minor_capacity),
        loyalty_state,
        members: vec![f_str],
        founded_year: Some(i64::from(host.year)),
        levels: Some(json!({"holdings": 1, "institutions": 1, "military": 1, "trade": 1})),
        dials: Some(
            json!({"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2}),
        ),
        ..SectRecord::default()
    };
    host.db.upsert_sect(sid, sect);
    mark_sect_divine_touched(host, sid);
    if let Some(gd) = host.game_data.as_deref() {
        let scfg = sim_world::sects::economy::SectEconomyConfig::from_game_data(gd);
        sim_world::sects::economy::seed_investment(&scfg, &mut host.db);
    }
    let _ = host.db.set_person_sect(founder_pid, Some(sid));
    let _ = host.db.set_person_location(founder_pid, Some(lid));
    if let Some(p) = host.db.people.get_mut(founder_pid) {
        p.sect_rank = Some("tong_chu".to_owned());
        p.has_ledger_or_biography_milestone = Some(true);
        p.extras.shift_remove("travel_job");
        if let Some(Value::Object(ag)) = p.agent.as_mut() {
            ag.remove("travel");
        }
    }
    mark_person_divine_touched(host, founder_pid);
    let _ = sim_world::sects::members::change_standing(&mut host.db, sid, founder_pid, 0.0, 0.0);
    host.db.mark_hook_dirty(founder_pid);
    let _ = sim_world::provinces::map_change::transfer(
        &mut host.db,
        &hq_key,
        &s_str,
        host.year,
        host.season,
        "found_sect",
    );
    if start_treasury > 0.0 {
        let _ = host.db.ledger.mint(
            &sim_state::Holder::Sect(sid),
            start_treasury,
            &MoneyCause::Custom("god_mode".to_owned()),
        );
    }
    let pk = place_key(lid);
    let pl_name = display::place_label(&host.db, lid);
    let founder_name = display::person_label(&host.db, founder_pid);
    crate::god_mode::auto_pin_actor(host, "sect", &s_str);
    let msg = format!("Divine decree founded {sect_name} at {pl_name}, led by {founder_name}.");
    log_divine_event_with_data(
        host,
        "divine_found_sect",
        vec![founder_pid.to_string()],
        msg.clone(),
        Some(pk),
        Some(json!({"sect_id": s_str, "divine": true})),
    );
    Ok(msg)
}

pub(crate) fn op_shatter_sect(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let sid = parse_sect(host, args.target_id)?;
    let s_str = sid.to_string();
    if host
        .db
        .sects
        .get(sid)
        .is_none_or(|s| s.status.as_deref() != Some("active"))
    {
        return Err(("sect_not_active", format!("Sect '{sid}' is not active.")));
    }
    let active_count = host
        .db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .count();
    if active_count <= 1 {
        return Err((
            "last_active_sect",
            "Cannot shatter the last active sect.".to_owned(),
        ));
    }
    let mkey = format!("mk:{s_str}");
    let active_markets: Vec<String> = host
        .db
        .markets
        .iter()
        .filter(|(_, m)| {
            m.fields
                .get("sect_id")
                .and_then(Value::as_str)
                .and_then(|ms| ms.parse::<SectId>().ok())
                .is_some_and(|msid| {
                    host.db
                        .sects
                        .get(msid)
                        .is_some_and(|s| s.status.as_deref() == Some("active"))
                })
        })
        .map(|(k, _)| k.clone())
        .collect();
    let hq_pre = host.db.sects.get(sid).and_then(|s| s.hq_place_id.clone());
    let detaches_market =
        host.db.markets.contains_key(&mkey)
            || host.db.markets.iter().any(|(_, m)| {
                m.fields.get("sect_id").and_then(Value::as_str) == Some(s_str.as_str())
            })
            || hq_pre.as_deref().is_some_and(|hq_id| {
                host.db.markets.iter().any(|(_, m)| {
                    m.fields.get("hub_place_id").and_then(Value::as_str) == Some(hq_id)
                        || m.fields
                            .get("primary_market_place_id")
                            .and_then(Value::as_str)
                            == Some(hq_id)
                })
            });
    if detaches_market && active_markets.len() <= 1 {
        return Err((
            "last_active_market",
            "Cannot shatter the continent's last active market sect.".to_owned(),
        ));
    }
    let abs_s = abs_season(host);
    // Honor explicit conqueror sect ID in `args.secondary_id` before falling back to an active market sect.
    let explicit_conqueror = args
        .secondary_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<SectId>().ok())
        .filter(|&csid| {
            csid != sid
                && host
                    .db
                    .sects
                    .get(csid)
                    .is_some_and(|s| s.status.as_deref() == Some("active"))
        });
    // RC14-5B-35: exclude markets anchored on `hq_pre` (which will be removed) when choosing `dest_sid`.
    let dest_sid: Option<SectId> = explicit_conqueror.or_else(|| {
        host.db.markets.iter().find_map(|(k, m)| {
            if k.as_str() == mkey.as_str() {
                return None;
            }
            if hq_pre.as_deref().is_some_and(|hq_id| {
                m.fields.get("hub_place_id").and_then(Value::as_str) == Some(hq_id)
                    || m.fields
                        .get("primary_market_place_id")
                        .and_then(Value::as_str)
                        == Some(hq_id)
            }) {
                return None;
            }
            let ms = m.fields.get("sect_id")?.as_str()?;
            let msid = ms.parse::<SectId>().ok()?;
            (msid != sid
                && host
                    .db
                    .sects
                    .get(msid)
                    .is_some_and(|s| s.status.as_deref() == Some("active")))
            .then_some(msid)
        })
    });
    let dest_s = dest_sid.map(|d| d.to_string()).unwrap_or_default();
    let (hq, sect_name, held_regions, held_places, member_ids) = {
        let s = host.db.sects.get(sid);
        let mut regs = s.map(|x| x.regions.clone()).unwrap_or_default();
        for (_, rrec) in host.db.regions.iter() {
            if rrec.holder.as_ref().and_then(Value::as_str) == Some(s_str.as_str())
                && !regs.iter().any(|r| r == &rrec.id)
            {
                regs.push(rrec.id.clone());
            }
        }
        let hq = s.and_then(|x| x.hq_place_id.clone());
        let nm = s.map_or_else(|| s_str.clone(), |x| x.name.clone());
        let mut mems: sim_core::OrdMap<PersonId, ()> = host
            .db
            .by_sect(sid)
            .iter()
            .copied()
            .map(|p| (p, ()))
            .collect();
        if let Some(sr) = s {
            for ms in &sr.members {
                if let Ok(mp) = ms.parse::<PersonId>() {
                    mems.insert(mp, ());
                }
            }
        }
        // RC14-5B-15: include `pl.territory == sid` so zero places retain fallen territory refs.
        let pls: Vec<String> = host
            .db
            .places
            .iter()
            .filter(|(_, pl)| {
                pl.holder.as_ref().and_then(Value::as_str) == Some(s_str.as_str())
                    || pl.sect_id.as_deref() == Some(s_str.as_str())
                    || pl.territory.as_ref().and_then(Value::as_str) == Some(s_str.as_str())
            })
            .map(|(_, pl)| pl.id.clone())
            .collect();
        (hq, nm, regs, pls, mems)
    };
    // 1. Cancel ALL open/announced auctions across sect HQ, regions, and places BEFORE burning treasuries (`RC505-P0-19`).
    let cancel_ids: Vec<String> = host
        .db
        .auctions
        .iter()
        .filter(|(_, a)| {
            if !matches!(a.status.as_str(), "open" | "announced" | "scheduled") {
                return false;
            }
            hq.as_deref() == Some(a.place_id.as_str())
                || held_places.iter().any(|p| p == &a.place_id)
                || sim_state::parse_prefixed_id::<PlaceId>("l", &a.place_id)
                    .and_then(|lid| host.db.places.get(lid))
                    .and_then(|pl| pl.region_id.as_deref())
                    .is_some_and(|r| held_regions.iter().any(|hr| hr == r))
        })
        .map(|(_, a)| a.id.clone())
        .collect();
    for aid in cancel_ids {
        let _ = sim_world::auctions::cancel_auction(&mut host.db, &aid, "sect_shattered");
    }
    // 2. Disperse every living member (preserve dead historical members' `former_sect_id`/`last_sect_id`, `RC5B-P1-04`).
    for mpid in member_ids.keys().copied() {
        let is_alive = host.db.people.get(mpid).is_some_and(|p| p.alive);
        if is_alive {
            if let Some(p) = host.db.people.get_mut(mpid) {
                p.former_sect_id = Some(s_str.clone());
                p.last_sect_id = Some(s_str.clone());
                p.last_sect_rank = p.sect_rank.take();
            }
            let _ = host.db.set_person_sect(mpid, None);
        }
    }
    if let Some(s) = host.db.sects.get_mut(sid) {
        s.status = Some("fallen".to_owned());
        s.state = Some("fallen".to_owned());
        s.fell_year = Some(i64::from(host.year));
        s.extras.insert("fell_abs_season".to_owned(), json!(abs_s));
        s.leader_id = None;
        s.lord_id = None;
        s.members.clear();
        s.regions.clear();
        s.wars = Some(json!([]));
        s.truce = Some(json!({}));
        s.relation = Some(json!({}));
    }
    if let Some(ref hq_id) = hq
        && let Some(hq_lid) = sim_state::parse_prefixed_id::<PlaceId>("l", hq_id)
        && let Some(hq_pl) = host.db.places.get_mut(hq_lid)
        && hq_pl.sect_id.as_deref() == Some(s_str.as_str())
    {
        hq_pl.sect_id = None;
    }
    mark_sect_divine_touched(host, sid);
    // 3. Migrate held regions & places to surviving market sect and re-attach to active markets (`RC14-5B-15`, `IC-W14-M2-06`).
    for r in &held_regions {
        let _ = sim_world::provinces::map_change::transfer(
            &mut host.db,
            r,
            &dest_s,
            host.year,
            host.season,
            sim_world::provinces::map_change::CAUSE_GOD_SHATTER,
        );
        if let Some(d_sid) = dest_sid {
            sim_world::economy::world_economy::attach_region_to_market(&mut host.db, r, d_sid);
        }
    }
    for p in &held_places {
        let is_hq = hq.as_deref() == Some(p.as_str());
        let target_s = if is_hq { "" } else { dest_s.as_str() };
        let _ = sim_world::provinces::map_change::transfer(
            &mut host.db,
            p,
            target_s,
            host.year,
            host.season,
            sim_world::provinces::map_change::CAUSE_GOD_SHATTER,
        );
        if let Some(plid) = sim_state::parse_prefixed_id::<PlaceId>("l", p)
            && let Some(pl) = host.db.places.get_mut(plid)
        {
            if pl.sect_id.as_deref() == Some(s_str.as_str()) {
                pl.sect_id = None;
            }
            if pl.territory.as_ref().and_then(Value::as_str) == Some(s_str.as_str()) {
                pl.territory = (!target_s.is_empty()).then(|| Value::String(target_s.to_owned()));
            }
            if pl.holder.as_ref().and_then(Value::as_str) == Some(s_str.as_str()) {
                pl.holder = (!target_s.is_empty()).then(|| Value::String(target_s.to_owned()));
            }
        }
    }
    sim_world::economy::world_economy::invalidate_market_links_cache(&mut host.db);
    // 4. Conclude active wars (record into ledgers, flip `"war"` -> `"peace"`) and free vassals.
    let mut closed_wars = Vec::new();
    if let Some(w_wars) = host.db.world.w_wars.as_mut()
        && let Some(Value::Array(list)) = w_wars.get_mut("wars")
    {
        list.retain(|w| {
            let a = w
                .get("a")
                .or_else(|| w.get("attacker"))
                .and_then(Value::as_str);
            let d = w
                .get("d")
                .or_else(|| w.get("defender"))
                .and_then(Value::as_str);
            if a == Some(s_str.as_str()) || d == Some(s_str.as_str()) {
                closed_wars.push(w.clone());
                false
            } else {
                true
            }
        });
    }
    if !closed_wars.is_empty() {
        let wl = host
            .db
            .world
            .w_world_ledgers
            .get_or_insert_with(Default::default);
        let mut hist = wl
            .get("wars")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        for mut w in closed_wars {
            if let Some(obj) = w.as_object_mut() {
                obj.insert("end_year".to_owned(), json!(host.year));
                obj.insert("end_season".to_owned(), json!(host.season));
                obj.insert("outcome".to_owned(), json!("sect_shattered"));
            }
            hist.push(w);
        }
        wl.insert("wars".to_owned(), Value::Array(hist));
    }
    let other_sids: Vec<SectId> = host
        .db
        .sects
        .iter()
        .filter_map(|(id, _)| (id != sid).then_some(id))
        .collect();
    for oid in other_sids {
        let is_vassal_of_fallen = host
            .db
            .sects
            .get(oid)
            .is_some_and(|os| os.lord_id.as_deref() == Some(s_str.as_str()));
        let new_lord = if is_vassal_of_fallen {
            dest_sid.filter(|&d| d != oid && !lord_chain_contains(&host.db, d, oid))
        } else {
            None
        };
        if let Some(os) = host.db.sects.get_mut(oid) {
            if is_vassal_of_fallen {
                if let Some(nl) = new_lord {
                    os.lord_id = Some(nl.to_string());
                } else {
                    os.lord_id = None;
                    os.loyalty_state = Some(json!("independent"));
                }
            }
            if let Some(Value::Array(ws)) = os.wars.as_mut() {
                ws.retain(|v| v.as_str() != Some(s_str.as_str()));
            }
            // RC14-5B-35: clear all bilateral relations (`war`/`feud`/`pact`/`truce`) with fallen sect.
            if let Some(Value::Object(rels)) = os.relation.as_mut()
                && matches!(
                    rels.get(&s_str).and_then(Value::as_str),
                    Some("war" | "feud" | "pact" | "truce")
                )
            {
                rels.insert(s_str.clone(), Value::String("peace".to_owned()));
            }
            if let Some(Value::Object(tr)) = os.truce.as_mut() {
                tr.remove(&s_str);
            }
        }
    }
    // 5. Burn sect treasury and ALL matching market pools/stashes cleanly (`RC5B-P1-04`).
    let sect_cause = MoneyCause::Custom("sect_shattered".to_owned());
    let sect_bal = host.db.ledger.balance(&sim_state::Holder::Sect(sid));
    if sect_bal > 0.0 {
        let _ = host
            .db
            .ledger
            .burn(&sim_state::Holder::Sect(sid), sect_bal, &sect_cause);
    }
    let matched_markets: Vec<(String, String)> = host
        .db
        .markets
        .iter()
        .filter(|(k, m)| {
            k.as_str() == mkey.as_str()
                || m.fields.get("sect_id").and_then(Value::as_str) == Some(s_str.as_str())
                || hq.as_deref().is_some_and(|hq_id| {
                    m.fields.get("hub_place_id").and_then(Value::as_str) == Some(hq_id)
                        || m.fields
                            .get("primary_market_place_id")
                            .and_then(Value::as_str)
                            == Some(hq_id)
                })
        })
        .map(|(k, m)| {
            let msid = m
                .fields
                .get("sect_id")
                .and_then(Value::as_str)
                .map(str::to_owned)
                .unwrap_or_else(|| k.strip_prefix("mk:").unwrap_or(k.as_str()).to_owned());
            (k.clone(), msid)
        })
        .collect();
    let mut burned_keys: Vec<String> = Vec::new();
    for (mk_k, msid) in matched_markets {
        if host.db.markets.shift_remove(&mk_k).is_some() && !burned_keys.contains(&msid) {
            burned_keys.push(msid.clone());
            for holder in [
                sim_state::Holder::Pool(sim_state::MarketKey(msid.clone())),
                sim_state::Holder::Stash(sim_state::MarketKey(msid)),
            ] {
                let bal = host.db.ledger.balance(&holder);
                if bal > 0.0 {
                    let _ = host.db.ledger.burn(&holder, bal, &sect_cause);
                }
            }
        }
    }
    if let Some(ref hq_id) = hq {
        let _ = sim_story::agency::form_ruin(
            &mut host.db,
            hq_id,
            "sect_fall",
            host.year,
            host.season,
            None,
            0.0,
        );
    }
    log_divine_event_with_data(
        host,
        "divine_shatter_sect",
        Vec::new(),
        format!("Divine wrath shattered {sect_name}."),
        hq,
        Some(json!({"sect_id": sid.to_string(), "divine": true})),
    );
    Ok(format!("Shattered {sect_name}."))
}
