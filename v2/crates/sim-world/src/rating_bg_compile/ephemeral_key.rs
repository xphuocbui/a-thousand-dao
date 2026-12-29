//! Deterministic fighter ephemeral/build signature keys for `T-1` ratings cache invalidation
//! (`rating_service.gd:571-730`, `rating_bg_compile.gd:103-195`, `RC6-03-P2-38`).
//!
//! Extracted from `service.rs` so both files stay well below the 780 LOC cap while hashing
//! `way_nodes_open`, `avatar_way_id`, player `diagram_preset_foreseen`, all `capabilities`,
//! both `Array` and `Object` `equipped` item stats, and time-dependent `natal_seasons_eff`.

use serde_json::Value;
use sim_core::{ItemId, PersonId, gmath};
use sim_data::PersonRecord;
use sim_state::WorldDb;

use crate::build_gen::natal_pause::{natal_seasons_eff, person_has_capability};

/// Deterministic ephemeral key mirroring `RatingBgCompile.compile_ephemeral_parts_full` (`RC03-P2-17`).
#[must_use]
pub fn build_ephemeral_key(person: &PersonRecord) -> String {
    build_ephemeral_key_at_season(person, None, None)
}

/// Deterministic ephemeral key including equipped item stats/affixes/grade, sect combat halls,
/// and `w_clock`-resolved `natal_seasons_eff`.
#[must_use]
pub fn build_ephemeral_key_with_db(person: &PersonRecord, db: &WorldDb) -> String {
    build_ephemeral_key_at_season(person, Some(db), None)
}

/// Deterministic bucketed build signature (`RatingRecord.sig`) matching `rating_service.gd:571-746`.
///
/// Separate from [`build_ephemeral_key_at_season`]: hashes persistent combat build state with
/// bucketed `natal_seasons_eff`, plus combat-relevant `own.life.*` keys from `fight_meters` via
/// `push_life_facts_fingerprint`, and omits unrelated per-tick ephemeral fields (`location_id`,
/// `at_seat`, `khi_van`, `dan_doc`, `tam_ma`, `age`, `vitality`, `season_buffs`).
#[must_use]
pub fn build_rating_sig(person: &PersonRecord, db: &WorldDb) -> String {
    build_rating_sig_at_season(person, Some(db), None)
}

/// Deterministic bucketed build signature evaluated at explicit `now_season` (`RC3B-P2-02`).
#[must_use]
pub fn build_rating_sig_at_season(
    person: &PersonRecord,
    db_opt: Option<&WorldDb>,
    now_season: Option<i64>,
) -> String {
    let eff_season = now_season.or_else(|| db_opt.and_then(resolve_db_abs_season));
    let mut build_buf = String::with_capacity(512);
    push_persistent_build_parts(&mut build_buf, person, db_opt, eff_season, true);
    let build_h = fnv1a_64_str(&build_buf);
    format!("{}|{:016x}", person.realm_index, build_h)
}

/// Deterministic ephemeral key evaluated at explicit `now_season` (falling back to `db.world.w_clock`
/// when `now_season` is `None`).
#[must_use]
pub fn build_ephemeral_key_at_season(
    person: &PersonRecord,
    db_opt: Option<&WorldDb>,
    now_season: Option<i64>,
) -> String {
    let eff_season = now_season.or_else(|| db_opt.and_then(resolve_db_abs_season));

    let kv_q = person
        .thien_phu
        .as_ref()
        .map_or(5000_i64, |tp| gmath::round(tp.khi_van * 100.0) as i64);
    let has_thoi = person
        .way_nodes_open
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| m.contains_key("thoi"));
    let age_q = if has_thoi {
        gmath::round(person.age * 4.0) as i64
    } else {
        0
    };
    let dan_q = gmath::round(person.dan_doc * 100.0) as i64;
    let tam_q = if person_has_capability(person, 25) {
        gmath::round(person.tam_ma * 100.0) as i64
    } else {
        0
    };
    let vit_q = if person_has_capability(person, 4) {
        gmath::round(person.vitality * 1000.0) as i64
    } else {
        0
    };
    let mut fm_s = String::new();
    if let Some(fm) = person.fight_meters.as_ref() {
        push_canonical_json(&mut fm_s, fm);
    }

    let mut build_buf = String::with_capacity(512);
    push_persistent_build_parts(&mut build_buf, person, db_opt, eff_season, false);
    build_buf.push_str(person.location_id.as_deref().unwrap_or(""));
    build_buf.push('|');
    let at_seat = db_opt
        .and_then(|db| {
            let sid = person.parsed_sect_id()?;
            let hq = db.sects.get(sid)?.hq_place_id.as_deref()?;
            Some(person.location_id.as_deref() == Some(hq))
        })
        .unwrap_or(false);
    build_buf.push(if at_seat { '1' } else { '0' });
    build_buf.push('|');
    push_opt_json(&mut build_buf, person.extras.get("season_buffs"));
    build_buf.push_str(&fm_s);
    let build_h = fnv1a_64_str(&build_buf);
    format!(
        "{}|{}|{}|{}|{}|{}|{:016x}",
        person.realm_index, kv_q, dan_q, tam_q, age_q, vit_q, build_h
    )
}

fn natal_sig_bucket(eff_seasons: i64) -> i64 {
    if eff_seasons > 0 {
        gmath::floori(gmath::sqrt((eff_seasons as f64) / 4.0) / 0.5)
    } else {
        0
    }
}

fn push_persistent_build_parts(
    build_buf: &mut String,
    person: &PersonRecord,
    db_opt: Option<&WorldDb>,
    eff_season: Option<i64>,
    bucket_natal: bool,
) {
    build_buf.push_str(&person.realm_index.to_string());
    build_buf.push('|');
    build_buf.push_str(&person.level.to_string());
    build_buf.push('|');
    build_buf.push_str(&person.stage.to_string());
    build_buf.push('|');
    build_buf.push(if person.aged_old { '1' } else { '0' });
    build_buf.push('|');
    build_buf.push_str(person.canonical_dao.as_deref().unwrap_or(""));
    build_buf.push('|');
    build_buf.push_str(person.dao_facet.as_deref().unwrap_or(""));
    build_buf.push('|');
    build_buf.push_str(person.stored_jade_art.as_deref().unwrap_or(""));
    build_buf.push('|');
    build_buf.push_str(person.si_chosen_tag.as_deref().unwrap_or(""));
    build_buf.push('|');
    build_buf.push_str(person.main_tech.as_deref().unwrap_or(""));
    build_buf.push('|');
    build_buf.push_str(person.second_tech.as_deref().unwrap_or(""));
    build_buf.push('|');
    for t in &person.aux_tech {
        build_buf.push_str(t);
        build_buf.push(',');
    }
    build_buf.push('|');
    let mut tech_keys: Vec<&String> = person.techniques.keys().collect();
    tech_keys.sort();
    for k in tech_keys {
        let Some(tr) = person.techniques.get(k) else {
            continue;
        };
        build_buf.push_str(k);
        build_buf.push(':');
        build_buf.push_str(tr.id.as_deref().unwrap_or(""));
        build_buf.push(':');
        build_buf.push_str(&tr.level.unwrap_or(0).to_string());
        build_buf.push(':');
        build_buf.push_str(&tr.layer.unwrap_or(0).to_string());
        build_buf.push(':');
        build_buf.push_str(&(gmath::round(tr.mastery.unwrap_or(0.0) * 1000.0) as i64).to_string());
        build_buf.push(',');
    }
    build_buf.push('|');
    for &nid in &person.tree_nodes {
        build_buf.push_str(&nid.to_string());
        build_buf.push(',');
    }
    build_buf.push('|');
    // Hash ALL capabilities in canonical sorted order (`RC6-03-P2-38`).
    let caps = collect_sorted_caps(person.capabilities.as_ref());
    for cid in caps {
        build_buf.push_str(&cid.to_string());
        build_buf.push(',');
    }
    build_buf.push('|');
    push_opt_json(build_buf, person.linh_can.as_ref());
    if let Some(tp) = person.thien_phu.as_ref() {
        for v in [
            tp.ngo_tinh,
            tp.can_cot,
            tp.than_hon,
            tp.dao_tam,
            tp.mi_luc,
            tp.nghi_luc,
        ] {
            build_buf.push_str(&(gmath::round(v * 100.0) as i64).to_string());
            build_buf.push(',');
        }
    }
    build_buf.push('|');
    for pk in &person.perks {
        push_canonical_json(build_buf, pk);
        build_buf.push(',');
    }
    build_buf.push('|');
    if let Some(sk) = person.skills.as_ref() {
        let mut sk_keys: Vec<&String> = sk.keys().collect();
        sk_keys.sort();
        for k in sk_keys {
            if let Some(e) = sk.get(k) {
                build_buf.push_str(k);
                build_buf.push(':');
                build_buf.push_str(&e.level.to_string());
                build_buf.push(',');
            }
        }
    }
    build_buf.push('|');
    // Player tracks `diagram_preset_foreseen` (fallback `diagram`); NPCs keep `diagram` (`rating_service.gd:666-673`).
    let active_diagram = if person.is_player {
        person
            .diagram_preset_foreseen
            .as_ref()
            .or(person.diagram.as_ref())
    } else {
        person.diagram.as_ref()
    };
    if let Some(dg) = active_diagram
        && let Ok(v) = serde_json::to_value(dg)
    {
        push_canonical_json(build_buf, &v);
    }
    build_buf.push('|');
    if let Some(nt) = person.npc_traits.as_ref()
        && let Ok(v) = serde_json::to_value(nt)
    {
        push_canonical_json(build_buf, &v);
    }
    build_buf.push('|');
    push_opt_json(build_buf, person.dao_do_masteries.as_ref());
    push_opt_json(build_buf, person.side_tree_ranks.as_ref());
    // Natal treasure state: bucketed for `sig`, exact seasons for `ephemeral_key`.
    build_buf.push_str(person.natal_item_id.as_deref().unwrap_or(""));
    build_buf.push(':');
    build_buf.push_str(if person.natal_paused.unwrap_or(false) {
        "1"
    } else {
        "0"
    });
    build_buf.push(':');
    if let Some(s) = eff_season {
        let eff = natal_seasons_eff(person, s);
        let val = if bucket_natal {
            natal_sig_bucket(eff)
        } else {
            eff
        };
        build_buf.push_str(&val.to_string());
    } else if bucket_natal {
        let eff = person.natal_base_seasons.unwrap_or(0).max(
            person
                .natal_seasons
                .map_or(0, |v| v.max(0.0).floor() as i64),
        );
        build_buf.push_str(&natal_sig_bucket(eff).to_string());
    } else {
        build_buf.push_str(&person.natal_base_seasons.unwrap_or(0).to_string());
        build_buf.push(':');
        build_buf.push_str(&person.natal_anchor_season.unwrap_or(-1).to_string());
        build_buf.push(':');
        build_buf.push_str(
            &(person
                .natal_seasons
                .map_or(0, |v| (v.max(0.0).floor()) as i64))
            .to_string(),
        );
    }
    build_buf.push('|');
    push_opt_json(build_buf, person.tribulation_buffs.as_ref());
    push_opt_json(build_buf, person.quest_boons.as_ref());
    push_opt_json(build_buf, person.interaction_buffs.as_ref());
    push_opt_json(build_buf, person.scripted_dao.as_ref());
    push_opt_json(build_buf, person.prep_choice_presets.as_ref());
    push_opt_json(build_buf, person.slotted_talismans.as_ref());
    push_opt_json(build_buf, person.slotted_phu_bao.as_ref());
    push_canonical_interaction_flags(build_buf, person);
    push_life_facts_fingerprint(build_buf, person, db_opt);
    for tr in &person.tie_rows {
        build_buf.push_str(&tr.source);
        build_buf.push(':');
        build_buf.push_str(&tr.stat);
        build_buf.push(':');
        build_buf.push_str(&(gmath::round(tr.value * 100.0) as i64).to_string());
        build_buf.push(':');
        build_buf.push_str(&tr.with);
        build_buf.push(',');
    }
    build_buf.push('|');
    if let Some(slots) = person.equip_slots.as_ref() {
        let mut slot_keys: Vec<&String> = slots.keys().collect();
        slot_keys.sort();
        for k in slot_keys {
            if let Some(v) = slots.get(k) {
                build_buf.push_str(k);
                build_buf.push('=');
                build_buf.push_str(v);
                build_buf.push(',');
            }
        }
    }
    build_buf.push('|');
    // Equipped items: extract IDs from BOTH `Value::Array` and `Value::Object`, sort canonically,
    // and hash full item combat stats/affixes/bonuses/abilities/passives (`RC6-03-P2-38`).
    let eq_ids = extract_sorted_equipped_ids(person.equipped.as_ref());
    for iid in &eq_ids {
        build_buf.push_str(iid);
        build_buf.push(',');
        if let Some(db) = db_opt
            && let Some(it) = iid.parse::<ItemId>().ok().and_then(|id| db.items.get(id))
        {
            push_item_combat_fingerprint(build_buf, it);
        }
    }
    build_buf.push('|');
    if let Some(db) = db_opt
        && let Some(sid) = person.parsed_sect_id()
        && let Some(sect) = db.sects.get(sid)
        && let Some(halls) = sect.halls.as_ref()
    {
        push_canonical_json(build_buf, halls);
    }
    build_buf.push('|');
    // Hash `ways_unlocked`, full `way_nodes_open` node IDs, and `avatar_way_id` (`RC6-03-P2-38`).
    push_opt_json(build_buf, person.ways_unlocked.as_ref());
    push_canonical_way_nodes_open(build_buf, person.way_nodes_open.as_ref());
    build_buf.push_str(person.avatar_way_id.as_deref().unwrap_or("").trim());
    build_buf.push('|');
    for tr in &person.traits {
        build_buf.push_str(&tr.to_string());
        build_buf.push(',');
    }
    build_buf.push('|');
    push_opt_json(build_buf, person.formations.as_ref());
    // Sort beast IDs canonically and hash alive, injured, combat/strikes, family, element, tags (`RC3B-P2-02`).
    let mut sorted_beasts: Vec<String> = person
        .beasts
        .iter()
        .map(|b| b.as_str().map_or_else(|| b.to_string(), str::to_owned))
        .collect();
    sorted_beasts.sort();
    for bid_s in &sorted_beasts {
        build_buf.push_str(bid_s);
        if let Some(db) = db_opt
            && let Some(bid) = bid_s.parse::<PersonId>().ok()
        {
            if let Some(bp) = db.people.get(bid) {
                build_buf.push(':');
                build_buf.push(if bp.alive { '1' } else { '0' });
                build_buf.push(if bp.injured_seasons.unwrap_or(0) > 0 {
                    '1'
                } else {
                    '0'
                });
                build_buf.push(':');
                build_buf.push_str(&bp.realm_index.to_string());
                build_buf.push(':');
                build_buf.push_str(&bp.stage.to_string());
                build_buf.push(':');
                build_buf.push_str(&bp.level.to_string());
                build_buf.push(':');
                build_buf.push_str(bp.species.as_deref().unwrap_or(""));
                build_buf.push(':');
                build_buf.push_str(bp.family_id.as_deref().unwrap_or(""));
                build_buf.push(':');
                build_buf
                    .push_str(&(gmath::round(bp.power.unwrap_or(0.0) * 10.0) as i64).to_string());
                build_buf.push(':');
                build_buf
                    .push_str(&(gmath::round(bp.loyalty.unwrap_or(0.0) * 10.0) as i64).to_string());
                build_buf.push(':');
                build_buf.push(if bp.active_in_combat.unwrap_or(false) {
                    '1'
                } else {
                    '0'
                });
                build_buf.push(if bp.is_natal.unwrap_or(false) {
                    '1'
                } else {
                    '0'
                });
                build_buf.push(':');
                build_buf.push_str(
                    &(gmath::round(bp.bond_years.unwrap_or(0.0) * 4.0) as i64).to_string(),
                );
                build_buf.push(':');
                push_opt_json(build_buf, bp.combat.as_ref());
                push_opt_json(
                    build_buf,
                    bp.extras
                        .get("primary_element")
                        .or_else(|| bp.extras.get("element"))
                        .or(bp.root.as_ref()),
                );
                let mut btags: Vec<String> = bp.tags.iter().map(Value::to_string).collect();
                btags.sort();
                for t in btags {
                    build_buf.push_str(&t);
                    build_buf.push(';');
                }
            } else {
                build_buf.push_str(":missing");
            }
        }
        build_buf.push(',');
    }
    build_buf.push('|');
    push_opt_json(build_buf, person.insect_colonies.as_ref());
}

fn push_canonical_interaction_flags(buf: &mut String, person: &PersonRecord) {
    let iflags_map = person.interaction_flags.as_ref().and_then(Value::as_object);
    if let Some(map) = iflags_map
        && let Some(Value::Object(ag)) = map.get("art_guards")
    {
        let mut keys: Vec<&String> = ag.keys().collect();
        keys.sort();
        for k in keys {
            let tk = k.trim();
            if tk.is_empty() {
                continue;
            }
            if let Some(Value::Array(conds)) = ag.get(k)
                && !conds.is_empty()
            {
                buf.push_str("ag:");
                buf.push_str(tk);
                buf.push('=');
                for c in conds {
                    buf.push_str(&c.to_string());
                    buf.push(',');
                }
                buf.push(';');
            }
        }
    }
    if let Some(po) = person
        .extras
        .get("plain_art_order")
        .or_else(|| person.extras.get("plain_order"))
        .or_else(|| iflags_map.and_then(|m| m.get("plain_order")))
        .and_then(Value::as_array)
    {
        let mut seen: Vec<&str> = Vec::new();
        for item in po {
            if let Some(s) = item.as_str().map(str::trim).filter(|s| !s.is_empty())
                && !seen.contains(&s)
            {
                seen.push(s);
                buf.push_str("po:");
                buf.push_str(s);
                buf.push(',');
            }
        }
    }
    buf.push('|');
}

/// Hashes combat-relevant `own.life.*` inputs (`extras`/`fight_meters`/`interaction_flags`,
/// lethal/`mercy_execute` memories, and sect `standing` fallback) so rating caches invalidate
/// whenever any life fact changes (`T-006` / `RC-W2B-05`).
fn push_life_facts_fingerprint(buf: &mut String, person: &PersonRecord, db_opt: Option<&WorldDb>) {
    const LIFE_KEYS: &[&str] = &[
        "kill_count",
        "win_streak",
        "tribulations_survived",
        "merit",
        "merit_lifetime",
        "renown",
        "danh_vong",
        "reputation",
        "tournament_renown",
        "tipsiness",
        "tuu_tipsy",
        "calamity_marks",
        "blood_purity",
        "soul_charges",
    ];
    let iflags = person.interaction_flags.as_ref().and_then(Value::as_object);
    let fmeters = person.fight_meters.as_ref().and_then(Value::as_object);
    for &k in LIFE_KEYS {
        for src in [
            person.extras.get(k),
            fmeters.and_then(|m| m.get(k)),
            iflags.and_then(|m| m.get(k)),
        ] {
            if let Some(v) = src.and_then(Value::as_f64).filter(|v| v.is_finite()) {
                buf.push_str(k);
                buf.push('=');
                buf.push_str(&(gmath::round(v * 100.0) as i64).to_string());
                buf.push(',');
            }
        }
    }
    let mem_kills = person
        .memories
        .iter()
        .filter(|m| {
            let kind = m.get("kind").and_then(Value::as_str);
            kind == Some("mercy_execute")
                || (kind == Some("duel_win")
                    && m.get("lethal").and_then(Value::as_bool) == Some(true))
        })
        .count();
    buf.push_str("mk=");
    buf.push_str(&mem_kills.to_string());
    if let (Some(db), Some(sid), Some(pid)) = (db_opt, person.parsed_sect_id(), person.parsed_id())
    {
        let st = db
            .standing
            .get(&crate::sects::members::standing_key(sid, pid))
            .or_else(|| db.standing.get(&format!("{pid}:{sid}")))
            .or_else(|| db.standing.get(&format!("{sid}:{pid}")))
            .map_or(0.0, |s| s.standing.max(0.0));
        buf.push_str(",st=");
        buf.push_str(&(gmath::round(st * 100.0) as i64).to_string());
    }
    buf.push('|');
}

fn fnv1a_64_str(s: &str) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325_u64;
    for &b in s.as_bytes() {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    h
}

fn push_canonical_json(buf: &mut String, v: &Value) {
    match v {
        Value::Object(map) => {
            buf.push('{');
            let mut keys: Vec<&String> = map.keys().collect();
            keys.sort();
            for (i, k) in keys.into_iter().enumerate() {
                if i > 0 {
                    buf.push(',');
                }
                if let Ok(ks) = serde_json::to_string(k) {
                    buf.push_str(&ks);
                }
                buf.push(':');
                if let Some(val) = map.get(k) {
                    push_canonical_json(buf, val);
                }
            }
            buf.push('}');
        }
        Value::Array(arr) => {
            buf.push('[');
            for (i, item) in arr.iter().enumerate() {
                if i > 0 {
                    buf.push(',');
                }
                push_canonical_json(buf, item);
            }
            buf.push(']');
        }
        _ => buf.push_str(&v.to_string()),
    }
}

fn push_opt_json(buf: &mut String, opt: Option<&Value>) {
    if let Some(v) = opt {
        push_canonical_json(buf, v);
    }
    buf.push('|');
}

pub(crate) fn resolve_db_abs_season(db: &WorldDb) -> Option<i64> {
    let clk = db.world.w_clock.as_ref()?;
    let season_v = clk.get("season").and_then(Value::as_i64);
    let season_i = clk.get("season_i").and_then(Value::as_i64);
    let year_v = clk.get("year").and_then(Value::as_i64);
    match (season_v, season_i) {
        (Some(s), _) if s >= 4 => Some(s.max(0)),
        (s_opt, si_opt) => {
            let s_rel = si_opt.or(s_opt);
            match (year_v, s_rel) {
                (Some(y), Some(sr)) => Some(y.saturating_mul(4) + sr.clamp(0, 3)),
                (Some(y), None) => Some(y.saturating_mul(4)),
                (None, Some(sr)) => Some(sr.max(0)),
                (None, None) => None,
            }
        }
    }
}

fn collect_sorted_caps(caps_opt: Option<&Value>) -> Vec<u64> {
    let mut out = Vec::new();
    match caps_opt {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(u) = v.as_u64() {
                    out.push(u);
                } else if let Some(i) = v.as_i64()
                    && i >= 0
                {
                    out.push(i as u64);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if v.as_bool() == Some(true)
                    && let Ok(u) = k.parse::<u64>()
                {
                    out.push(u);
                }
            }
        }
        _ => {}
    }
    out.sort();
    out.dedup();
    out
}

fn extract_sorted_equipped_ids(eq_opt: Option<&Value>) -> Vec<String> {
    let mut out = Vec::new();
    match eq_opt {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str))
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        Some(Value::Object(map)) => {
            for v in map.values() {
                if let Some(s) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str))
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        _ => {}
    }
    out.sort();
    out.dedup();
    out
}

fn push_item_combat_fingerprint(buf: &mut String, it: &sim_data::ItemRecord) {
    buf.push('#');
    buf.push_str(&it.id);
    buf.push(':');
    buf.push_str(&it.grade.unwrap_or(0).to_string());
    buf.push(':');
    buf.push_str(&it.tier.unwrap_or(0).to_string());
    buf.push(':');
    buf.push_str(&(gmath::round(it.attack.unwrap_or(0.0) * 100.0) as i64).to_string());
    buf.push(':');
    buf.push_str(&(gmath::round(it.defense.unwrap_or(0.0) * 100.0) as i64).to_string());
    buf.push(':');
    buf.push_str(it.named.as_deref().unwrap_or(""));
    buf.push(':');
    push_opt_json(buf, it.arts.as_ref());
    push_opt_json(buf, it.extras.get("roles"));
    push_opt_json(buf, it.extras.get("set_id"));
    push_opt_json(buf, it.extras.get("set"));
    if let Some(af) = it.affixes.as_ref() {
        push_canonical_json(buf, af);
    }
    if let Some(md) = it.modifiers.as_ref() {
        push_canonical_json(buf, md);
    }
    if let Some(bn) = it.bonuses.as_ref()
        && let Ok(v) = serde_json::to_value(bn)
    {
        push_canonical_json(buf, &v);
    }
    if let Some(ab) = it.abilities.as_ref()
        && let Ok(v) = serde_json::to_value(ab)
    {
        push_canonical_json(buf, &v);
    }
    if let Some(ps) = it.passives.as_ref() {
        push_canonical_json(buf, ps);
    }
}

fn push_canonical_way_nodes_open(buf: &mut String, wno: Option<&Value>) {
    let Some(Value::Object(map)) = wno else {
        buf.push('|');
        return;
    };
    let mut keys: Vec<&String> = map.keys().collect();
    keys.sort();
    for wk in keys {
        let Some(val) = map.get(wk) else {
            continue;
        };
        let mut nodes: Vec<u32> = Vec::new();
        match val {
            Value::Array(arr) => {
                for nv in arr {
                    if let Some(u) = nv.as_u64() {
                        nodes.push(u as u32);
                    }
                }
            }
            Value::Object(obj) => {
                for nk in obj.keys() {
                    if let Ok(u) = nk.parse::<u32>() {
                        nodes.push(u);
                    }
                }
            }
            _ => {}
        }
        nodes.sort();
        nodes.dedup();
        buf.push_str(wk);
        buf.push(':');
        for nid in nodes {
            buf.push_str(&nid.to_string());
            buf.push(',');
        }
        buf.push(';');
    }
    buf.push('|');
}
