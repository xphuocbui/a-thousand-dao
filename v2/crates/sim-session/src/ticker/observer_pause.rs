//! Pure read-only ADR-0007 `observer_auto_pause` trigger evaluator (`RC16-5B-10`, `RC17-5B-05`).
//!
//! Honors deceased-actor filtering on `tick_duel_kill`, `spoiler_safe_duels` lethal-duel routing,
//! `watchlist_stars` (`★` silent track vs `★★` auto-pause), `"cast_life"` duel payload checks, and
//! `"story"` preset content + pacing filters (`observer_pacing_helper.gd`) with zero DB/RNG writes.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_api::ObserverPauseEventDto;
use sim_core::{EventId, PersonId, PlaceId, SectId};
use sim_data::EventRecord;
use sim_state::{AutoPauseState, WorldDb, parse_prefixed_id};

const DEATH_ETS: &str =
    "tick_death|tick_duel_kill|divine_death|tribulation_death|npc_agency_death|npc_death";
const DUEL_ETS: &str =
    "tick_duel|tick_duel_kill|duel|forced_duel|coloc_duel|arc_duel|divine_force_duel|npc_duel";
const BT_ETS: &str = "tick_breakthrough|realm_breakthrough|breakthrough|tribulation_breakthrough";
const WAR_ETS: &str = "sect_war|war|war_declared|war_ended|sect_war_won|sect_war_failed|sect_truce|sect_truce_brokered|sect_pact|sect_pact_envoy_sealed|sect_feud|sect_war_ended|sect_treaty_signed";
const SUCC_ETS: &str = "tick_succession|sect_head_ascended|vassal_rebellion|rebellion_crushed|vassal_new_lord|vassal_splinter_switch|vassal_splinter_independent|sect_fallen|sect_founded_new|sect_founded|sect_succession";
const CAT_ETS: &str = "evergreen_secret_realm|evergreen_beast_tide|evergreen_sect_tournament|evergreen_sect_tournament_settled|crisis|omen|tournament|realm_opened|realm_closed|divine_world_cycle|ruin_formed|demonic_incursion|sect_war_cataclysm|calamity";
const MAJOR_CAT_ETS: &str =
    "crisis|evergreen_beast_tide|demonic_incursion|sect_war_cataclysm|calamity";
const MS_ETS: &str = "milestone_outcome|milestone_completed|milestone_climax|npc_milestone_completed|npc_milestone_outcome";
const BOND_ETS: &str = "tick_npc_marriage|dao_lu|cast_courtship|tie_end|tie_formed";
const ART_ETS: &str = "artifact_forged|artifact_claimed|artifact_looted|artifact_transferred";
const ERA_ETS: &str = "era_dao_congress|era_apex_cultivator|era_spirit_vein_surge|era_frontier_omen|dynamic_era_shift";
const PPL_KS: &str = "person_id|pid|actor_id|target_id|victim_id|dead|dead_id|winner_id|winner|loser_id|loser|a_id|b_id|a|b";
const SECT_KS: &str = "sect_id|a_sect|b_sect|attacker|defender|lord_id";
const TRIGS: [(&str, u8, [i64; 3]); 17] = [
    ("watched_npc_death", 1, [0, 0, 0]),
    ("watched_npc_duel", 2, [20, 24, 14]),
    ("world_realm_ascension_hoa_than_plus", 3, [0, 0, 0]),
    ("watched_sect_war_or_treaty", 4, [0, 0, 0]),
    ("watched_sect_succession_or_rebellion", 5, [0, 0, 0]),
    ("watched_betrayal", 6, [12, 14, 10]),
    ("world_catastrophe_or_cycle", 6, [0, 0, 0]),
    ("watched_npc_arc_climax", 7, [12, 14, 10]),
    ("watched_milestone", 8, [20, 16, 16]),
    ("watched_npc_realm_breakthrough", 8, [16, 12, 10]),
    ("watched_npc_major_bond", 9, [0, 0, 0]),
    ("watched_arc_stage_advance", 10, [0, 0, 0]),
    ("world_artifact_forged_or_claimed", 11, [0, 0, 0]),
    ("world_era_change", 12, [0, 0, 0]),
    ("run_until_target_reached", 13, [0, 0, 0]),
    ("era_shift", 14, [0, 0, 0]),
    ("great_power_shift", 15, [32, 36, 20]),
];

struct WatchedSets {
    npc_stars: BTreeMap<String, i64>,
    memorial_stars: BTreeMap<String, i64>,
    sects: BTreeSet<String>,
    arcs: BTreeSet<String>,
}

struct RawMatch {
    ev_id: String,
    trig_idx: usize,
    trigger_key: &'static str,
    priority: u8,
    is_duel: bool,
    entity_id: Option<String>,
    entity_kind: Option<&'static str>,
    full_text: String,
    replay_id: Option<String>,
}

fn has_et(csv: &str, s: &str) -> bool {
    !s.is_empty() && csv.split('|').any(|x| x == s)
}

fn push_uniq(dst: &mut Vec<String>, s: &str) {
    if !s.is_empty() && !dst.iter().any(|x| x == s) {
        dst.push(s.to_owned());
    }
}

fn d_bool(ev: &EventRecord, k: &str) -> bool {
    ev.data.as_ref().and_then(|d| d.get(k)?.as_bool()) == Some(true)
}

fn obj_str<'a>(v: &'a Value, csv: &str) -> Option<&'a str> {
    csv.split('|')
        .find_map(|k| v.get(k)?.as_str().filter(|s| !s.is_empty()))
}

fn d_str<'a>(ev: &'a EventRecord, csv: &str) -> Option<&'a str> {
    obj_str(ev.data.as_ref()?, csv)
}

fn parse_star(v: &Value) -> Option<(String, i64)> {
    if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
        return Some((s.to_owned(), 2));
    }
    let pid = obj_str(v, "pid|person_id|id|target_id")?.to_owned();
    let st = v
        .get("star_level")
        .or_else(|| v.get("star"))
        .and_then(Value::as_i64);
    Some((pid, st.unwrap_or(2)))
}

fn push_ids_set(v: Option<&Value>, out: &mut BTreeSet<String>) {
    match v {
        Some(Value::Array(a)) => out.extend(
            a.iter()
                .filter_map(|x| x.as_str().or_else(|| obj_str(x, "id|target_id|pid")))
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
        ),
        Some(Value::Object(m)) => out.extend(m.keys().filter(|k| !k.is_empty()).cloned()),
        _ => {}
    }
}

fn collect_watched_sets(db: &WorldDb) -> WatchedSets {
    let mut s = WatchedSets {
        npc_stars: BTreeMap::new(),
        memorial_stars: BTreeMap::new(),
        sects: BTreeSet::new(),
        arcs: BTreeSet::new(),
    };
    let Some(obs) = db.world.w_observer_state.as_ref() else {
        return s;
    };
    if let Some(Value::Object(wt)) = obs.get("watched_targets") {
        for (id, kv) in wt.iter().filter(|(k, _)| !k.is_empty()) {
            match kv.as_str().unwrap_or("") {
                "sect" => { s.sects.insert(id.clone()); }
                "arc" => { s.arcs.insert(id.clone()); }
                "" if id.starts_with('s') => { s.sects.insert(id.clone()); }
                "" if id.starts_with("arc") => { s.arcs.insert(id.clone()); }
                _ => { s.npc_stars.entry(id.clone()).or_insert(2); }
            }
        }
    }
    match obs.get("watchlist_npcs") {
        Some(Value::Array(a)) => {
            for item in a {
                if let Some((pid, st)) = parse_star(item) {
                    if item.is_object() {
                        s.npc_stars.insert(pid, st);
                    } else {
                        s.npc_stars.entry(pid).or_insert(st);
                    }
                }
            }
        }
        Some(Value::Object(m)) => {
            s.npc_stars.extend(
                m.iter()
                    .filter(|(k, _)| !k.is_empty())
                    .map(|(k, v)| (k.clone(), v.as_i64().unwrap_or(2))),
            );
        }
        _ => {}
    }
    if let Some(Value::Array(mems)) = obs.get("memorials") {
        s.memorial_stars.extend(mems.iter().filter_map(parse_star));
    }
    push_ids_set(obs.get("watchlist_sects"), &mut s.sects);
    push_ids_set(obs.get("watchlist_arcs"), &mut s.arcs);
    if let Some(Value::Object(stars)) = obs.get("watchlist_stars") {
        for (k, v) in stars.iter().filter(|(k, _)| !k.is_empty()) {
            if let Some(st) = v.as_i64() {
                s.npc_stars.insert(k.clone(), st);
                if s.memorial_stars.contains_key(k) {
                    s.memorial_stars.insert(k.clone(), st);
                }
            }
        }
    }
    s
}

fn npc_star(db: &WorldDb, w: &WatchedSets, pid_s: &str, incl_mem: bool) -> i64 {
    let mem = incl_mem.then(|| w.memorial_stars.get(pid_s)).flatten();
    if let Some(&st) = w.npc_stars.get(pid_s).or(mem) {
        return st;
    }
    let p = pid_s
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id));
    let fl = p.is_some_and(|x| {
        x.observer_watched == Some(true)
            || x.extras.get("observer_watched").and_then(Value::as_bool) == Some(true)
    });
    if fl { 2 } else { 0 }
}

fn push_obj_fields(dst: &mut Vec<String>, src: Option<&Value>, csv: &str, pfx: Option<char>) {
    let Some(v) = src else { return };
    for k in csv.split('|') {
        if let Some(s) = v.get(k).and_then(Value::as_str)
            && pfx.is_none_or(|c| s.starts_with(c))
        {
            push_uniq(dst, s);
        }
    }
}

fn collect_ids(
    ev: &EventRecord,
    pfx: char,
    ref_ks: &str,
    data_ks: &str,
    sects_arr: bool,
) -> Vec<String> {
    let mut out = Vec::new();
    let sa = sects_arr
        .then(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("sects"))
                .or_else(|| ev.extras.get("sects"))
        })
        .flatten()
        .and_then(Value::as_array);
    for s in ev
        .people
        .iter()
        .chain(sa.into_iter().flatten())
        .filter_map(Value::as_str)
    {
        if s.starts_with(pfx) {
            push_uniq(&mut out, s);
        }
    }
    let refs = ev.data.as_ref().and_then(|d| d.get("refs"));
    push_obj_fields(&mut out, refs, ref_ks, Some(pfx));
    push_obj_fields(&mut out, ev.data.as_ref(), data_ks, Some(pfx));
    out
}

fn find_replay_entry<'a>(
    db: &'a WorldDb,
    ev: &EventRecord,
    people: &[String],
) -> Option<&'a Value> {
    let arr = db
        .world
        .w_observer_state
        .as_ref()?
        .get("replay_descriptors")?
        .as_array()?;
    let ex_r = ev
        .extras
        .get("replay_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    if let Some(r) = d_str(ev, "replay_id").or(ex_r)
        && let Some(e) = arr
            .iter()
            .rev()
            .find(|e| obj_str(e, "replay_id|id") == Some(r))
    {
        return Some(e);
    }
    arr.iter().rev().find(|e| {
        e.get("year").and_then(Value::as_i64) == Some(ev.year)
            && e.get("season").and_then(Value::as_i64) == Some(ev.season)
            && people.iter().any(|p| {
                Some(p.as_str()) == obj_str(e, "a_id|a") || Some(p.as_str()) == obj_str(e, "b_id|b")
            })
    })
}

fn person_alive_opt(db: &WorldDb, pid_s: &str) -> Option<bool> {
    db.people
        .get(pid_s.parse::<PersonId>().ok()?)
        .map(|p| p.alive)
}

fn has_duel_payload(ev: &EventRecord) -> bool {
    let duel_obj = ev
        .data
        .as_ref()
        .and_then(|d| d.get("duel"))
        .is_some_and(Value::is_object);
    d_bool(ev, "has_duel")
        || d_bool(ev, "duel")
        || duel_obj
        || d_str(ev, "winner_id|winner|replay_id").is_some()
}

fn is_lethal_duel(et: &str, ev: &EventRecord) -> bool {
    et == "tick_duel_kill"
        || (matches!(et, "arc_duel" | "forced_duel" | "divine_force_duel") && d_bool(ev, "lethal"))
        || (et == "arc_climax" && d_bool(ev, "lethal") && has_duel_payload(ev))
}

fn resolve_deceased_watched(
    db: &WorldDb,
    w: &WatchedSets,
    ev: &EventRecord,
    et: &str,
    ppl: &[String],
) -> Option<String> {
    let is_duel_d = matches!(et, "tick_duel_kill" | "arc_duel" | "arc_climax");
    if is_duel_d && et != "tick_duel_kill" && !d_bool(ev, "lethal") {
        return None;
    }
    let refs = ev.data.as_ref().and_then(|d| d.get("refs"));
    let (dks, rks) = if is_duel_d {
        ("victim_id|dead|dead_id|loser_id|loser", "loser|b")
    } else {
        ("victim_id|dead|dead_id|person_id|pid", "a|b")
    };
    let mut cands = Vec::new();
    push_obj_fields(&mut cands, ev.data.as_ref(), dks, None);
    push_obj_fields(&mut cands, refs, rks, None);
    if is_duel_d {
        if cands.is_empty()
            && et == "tick_duel_kill"
            && let Some(s) = ev.people.get(1).and_then(Value::as_str)
        {
            push_uniq(&mut cands, s);
        }
        if cands.is_empty() {
            let win = d_str(ev, "winner_id|winner").or_else(|| refs.and_then(|r| obj_str(r, "a")));
            for p in ppl
                .iter()
                .filter(|p| Some(p.as_str()) != win && person_alive_opt(db, p) == Some(false))
            {
                push_uniq(&mut cands, p);
            }
        }
    } else {
        ppl.iter().for_each(|p| push_uniq(&mut cands, p));
    }
    cands
        .into_iter()
        .find(|c| npc_star(db, w, c, true) >= 2 && person_alive_opt(db, c) != Some(true))
}

fn is_betrayal_event(et: &str, ev: &EventRecord) -> bool {
    if has_et("betrayal|tie_betrayal|npc_betrayal|mentor_betrayal", et) {
        return true;
    }
    match et {
        "tie_end" => {
            let r = d_str(ev, "reason|end_reason")
                .unwrap_or("")
                .trim()
                .to_ascii_lowercase();
            let tk = d_str(ev, "text_key")
                .unwrap_or("")
                .trim()
                .to_ascii_lowercase();
            matches!(r.as_str(), "betrayed" | "betrayal")
                || d_bool(ev, "betrayed")
                || tk.ends_with(".betrayed")
                || tk.ends_with(".betrayal")
        }
        "arc_climax" | "arc_resolved" => {
            d_bool(ev, "betrayal")
                || d_str(ev, "family|arc_family")
                    .is_some_and(|s| s.eq_ignore_ascii_case("mentor_betrayal"))
        }
        "npc_agency" => {
            let p = ev.data.as_ref().and_then(|d| d.get("prose"));
            let comp = p.and_then(|x| x.get("comp_id")?.as_str()).unwrap_or("");
            let out = p
                .and_then(|x| x.get("slots")?.get("outcome")?.as_str())
                .or_else(|| d_str(ev, "outcome"))
                .unwrap_or("");
            let is_b = out.eq_ignore_ascii_case("betrayal");
            (comp.eq_ignore_ascii_case("coloc_betrayal") && is_b)
                || (d_str(ev, "kind")
                    .unwrap_or("")
                    .eq_ignore_ascii_case("coloc_betrayal")
                    && (out.is_empty() || is_b))
        }
        _ => false,
    }
}

fn is_high_stakes_story_duel(db: &WorldDb, ev: &EventRecord, et: &str, ppl: &[String]) -> bool {
    let hi = "tick_duel_kill|arc_duel|arc_climax|forced_duel|divine_force_duel";
    if has_et(hi, et) || d_bool(ev, "lethal") || d_bool(ev, "upset") {
        return true;
    }
    let desc = find_replay_entry(db, ev, ppl);
    if desc.and_then(|e| e.get("lethal")?.as_bool()) == Some(true) {
        return true;
    }
    let srcs = [
        desc,
        ev.data.as_ref().and_then(|d| d.get("refs")),
        ev.data.as_ref(),
    ];
    let pick = |ks: &str| srcs.into_iter().flatten().find_map(|v| obj_str(v, ks));
    let fa = pick("a_id|a")
        .or_else(|| ppl.first().map(String::as_str))
        .unwrap_or("");
    let fb = pick("b_id|b")
        .or_else(|| ppl.get(1).map(String::as_str))
        .unwrap_or("");
    let win = pick("winner_id|winner").unwrap_or("");
    let lose_fb = if win == fa {
        fb
    } else if win == fb {
        fa
    } else {
        ""
    };
    let lose = d_str(ev, "loser_id|loser").unwrap_or(lose_fb);
    let get_r = |s: &str| {
        db.people
            .get(s.parse::<PersonId>().ok()?)
            .map(|p| p.realm_index)
    };
    !win.is_empty() && win != lose && get_r(win).zip(get_r(lose)).is_some_and(|(w, l)| w < l)
}

fn match_single_event(
    db: &WorldDb,
    ap: &AutoPauseState,
    w: &WatchedSets,
    ev: &EventRecord,
    is_story: bool,
) -> Option<RawMatch> {
    let et = ev
        .event_type
        .as_deref()
        .or(ev.kind.as_deref())
        .unwrap_or("");
    if et.is_empty() {
        return None;
    }
    let ppl = collect_ids(ev, 'p', "a|b|winner|loser", PPL_KS, false);
    let sects = collect_ids(ev, 's', "sect|sect_id|a_sect|b_sect|a|b", SECT_KS, true);
    let ex_arc = ev
        .extras
        .get("arc_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    let w_npc = ppl
        .iter()
        .find(|p| npc_star(db, w, p, false) >= 2)
        .map(String::as_str);
    let w_sect = sects
        .iter()
        .find(|s| w.sects.contains(*s))
        .map(String::as_str);
    let w_arc = d_str(ev, "arc_id")
        .or(ex_arc)
        .is_some_and(|a| w.arcs.contains(a));
    let r_idx = ev
        .data
        .as_ref()
        .and_then(|m| {
            m.get("to_realm")
                .or_else(|| m.get("realm_index"))
                .or_else(|| m.get("new_realm"))
                .or_else(|| m.get("text_params")?.get("realm_index"))
                .and_then(Value::as_i64)
        })
        .unwrap_or(-1);
    let sp_duel = ap.spoiler_safe_duels && ap.watched_npc_duel && is_lethal_duel(et, ev);
    let is_death =
        has_et(DEATH_ETS, et) || (matches!(et, "arc_duel" | "arc_climax") && d_bool(ev, "lethal"));
    let cl_duel = has_duel_payload(ev)
        || d_str(ev, "category") == Some("war")
        || d_str(ev, "outcome").is_some_and(|s| s.to_ascii_lowercase().contains("duel"));
    let is_duel = has_et(DUEL_ETS, et)
        || (et == "cast_life" && cl_duel)
        || (et == "arc_climax" && has_duel_payload(ev));
    let is_bt = has_et(BT_ETS, et);

    let dead = (ap.watched_npc_death && !sp_duel && is_death)
        .then(|| resolve_deceased_watched(db, w, ev, et, &ppl))
        .flatten();
    let duel_fb = sp_duel
        .then(|| {
            ppl.iter()
                .find(|p| npc_star(db, w, p, true) >= 2)
                .map(String::as_str)
        })
        .flatten();
    let duel_ok = ap.watched_npc_duel
        && is_duel
        && (!is_story || is_high_stakes_story_duel(db, ev, et, &ppl));
    let duel_pid = duel_ok.then(|| w_npc.or(duel_fb)).flatten();
    let ms_out = d_str(ev, "outcome|reason")
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let maj_ms_ks =
        "forge_signature_art_or_relic|found_branch_clan|usurp_elder_seat|avenge_fallen_kin";
    let maj_ms = !has_et("failed|backfired|aborted|cancelled|canceled", &ms_out)
        && (et == "milestone_climax"
            || d_str(ev, "kind")
                .is_some_and(|k| has_et(maj_ms_ks, &k.trim().to_ascii_lowercase())));
    let cat_ks = "beast_tide|demonic_incursion|catastrophe|demon_tide|dynamic_era_shift";
    let maj_cat = has_et(MAJOR_CAT_ETS, et)
        || d_bool(ev, "is_major")
        || d_bool(ev, "is_catastrophe")
        || d_str(ev, "cycle_id|kind|mode")
            .is_some_and(|s| has_et(cat_ks, &s.trim().to_ascii_lowercase()));
    let real_era = et == "dynamic_era_shift"
        || matches!((d_str(ev, "era_id"), d_str(ev, "prev_era_id")), (Some(a), Some(b)) if a.trim() != b.trim());
    let is_ht = matches!(et, "player_ascended" | "ht_ascended") || (r_idx >= 4 && is_bt);
    let is_arc_cl = has_et("arc_climax|arc_resolved|arc_fallback_resolved", et);
    let ms_ok = ap.watched_milestone
        && w_npc.is_some()
        && has_et(MS_ETS, et)
        && (!is_story || maj_ms)
        && !has_et("aborted|cancelled|canceled", &ms_out);

    let (p0, s0, pl0) = (
        ppl.first().map(String::as_str),
        sects.first().map(String::as_str),
        ev.places.first().and_then(Value::as_str),
    );
    let (wn, ws, wa) = (w_npc.is_some(), w_sect.is_some(), w_npc.is_some() || w_arc);
    let (pk, sk, lk) = (Some("person"), Some("sect"), Some("place"));
    let (succ_ok, war_ok) = (
        ap.watched_sect_succession_or_rebellion && ws && has_et(SUCC_ETS, et),
        ap.watched_sect_war_or_treaty && ws && has_et(WAR_ETS, et),
    );
    let cat_ok = ap.world_catastrophe_or_cycle && has_et(CAT_ETS, et) && (!is_story || maj_cat);
    let arc_adv = ap.watched_arc_stage_advance && wa && et == "arc_stage_advance";
    let bt_ok = ap.watched_npc_realm_breakthrough && wn && r_idx >= 1 && is_bt;
    let era_ok = ap.world_era_change && has_et(ERA_ETS, et) && (!is_story || real_era);
    let (idx, eid, ek, duel_flag) = (0..17).find_map(|i| match i {
        0 if dead.is_some() => Some((0, dead.as_deref(), pk, et == "tick_duel_kill")),
        1 if duel_pid.is_some() => Some((1, duel_pid, pk, true)),
        2 if ap.world_realm_ascension_hoa_than_plus && is_ht => Some((2, p0, p0.and(pk), false)),
        3 if war_ok => Some((3, w_sect, sk, false)),
        4 if succ_ok => Some((4, w_sect, sk, false)),
        5 if ap.watched_betrayal && wn && is_betrayal_event(et, ev) => Some((5, w_npc, pk, false)),
        6 if cat_ok => Some((6, pl0, pl0.and(lk), false)),
        7 if ap.watched_npc_arc_climax && wa && is_arc_cl => {
            Some((7, w_npc, w_npc.and(pk), has_duel_payload(ev)))
        }
        8 if ms_ok => Some((8, w_npc, pk, false)),
        9 if bt_ok => Some((9, w_npc, pk, false)),
        10 if ap.watched_npc_major_bond && wn && has_et(BOND_ETS, et) => {
            Some((10, w_npc, pk, false))
        }
        11 if arc_adv => Some((11, w_npc, w_npc.and(pk), false)),
        12 if ap.world_artifact_forged_or_claimed && has_et(ART_ETS, et) => {
            Some((12, p0, p0.and(pk), false))
        }
        13 if era_ok => Some((13, None, None, false)),
        14 if ap.run_until_target_reached && et == "run_until_target_reached" => {
            Some((14, None, None, false))
        }
        15 if ap.era_shift && et == "dynamic_era_shift" => Some((15, None, None, false)),
        16 if ap.great_power_shift && et == "great_power_shift" => {
            Some((16, s0, s0.and(sk), false))
        }
        _ => None,
    })?;
    let (tk, base_prio, _) = TRIGS[idx];
    let priority = if idx == 1 && sp_duel { 1 } else { base_prio };
    let raw = ev.text.trim();
    let full_text = if raw.is_empty() {
        format!("Observer event: {tk}")
    } else {
        raw.to_owned()
    };
    let replay_id = duel_flag
        .then(|| {
            let ex = ev
                .extras
                .get("replay_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty());
            let fb = || find_replay_entry(db, ev, &ppl).and_then(|e| obj_str(e, "replay_id|id"));
            d_str(ev, "replay_id").or(ex).or_else(fb).map(str::to_owned)
        })
        .flatten();
    Some(RawMatch {
        ev_id: ev.id.clone(),
        trig_idx: idx,
        trigger_key: tk,
        priority,
        is_duel: duel_flag,
        entity_id: eid.map(str::to_owned),
        entity_kind: ek,
        full_text,
        replay_id,
    })
}

fn filter_story_matches(
    matches: Vec<RawMatch>,
    w_count: usize,
    abs_s: i64,
    last_pause_s: i64,
    last_trig_s: &BTreeMap<&'static str, i64>,
) -> Vec<RawMatch> {
    if matches.is_empty() {
        return matches;
    }
    const TIERS: [(i64, i64, i64, i64, i64, i64, i64); 3] = [
        (4, 0, 0, 68, 4, 4, 12),
        (14, 12, 10, 16, 2, 2, 4),
        (6, 5, 4, 0, 4, 4, 12),
    ];
    let tid = usize::from(w_count > 1) + usize::from(w_count > 8);
    let (mut min_g, glob_g, mut d_g, d_s, dm, dg, dt) = TIERS[tid];
    let in_d =
        d_s > 0 && last_pause_s >= 0 && abs_s >= last_pause_s && (abs_s - last_pause_s) >= d_s;
    if in_d {
        (min_g, d_g) = (min_g.min(dm), d_g.min(2));
    }
    let eff_glob = if in_d { glob_g.min(dg) } else { glob_g };
    let within =
        |prev: i64, gap: i64| gap > 0 && prev >= 0 && abs_s >= prev && (abs_s - prev) < gap;
    matches
        .into_iter()
        .filter(|m| {
            let tk = m.trigger_key;
            if matches!(m.trig_idx, 13..=15) {
                return true;
            }
            if m.trig_idx == 0 {
                return !within(last_pause_s, eff_glob)
                    && !last_trig_s.get(tk).is_some_and(|&ld| within(ld, d_g));
            }
            if within(last_pause_s, min_g.max(eff_glob)) {
                return false;
            }
            let pg = TRIGS[m.trig_idx].2[tid];
            let eff_pg = if in_d && pg > 0 { pg.min(dt) } else { pg };
            !last_trig_s.get(tk).is_some_and(|&lt| within(lt, eff_pg))
        })
        .collect()
}

fn derive_story_pacing(
    db: &WorldDb,
    ap: &AutoPauseState,
    w: &WatchedSets,
    w_count: usize,
    prev_event_max: u32,
    cur_abs: i64,
) -> (i64, BTreeMap<&'static str, i64>) {
    let obs = db.world.w_observer_state.as_ref();
    let explicit = obs
        .and_then(|o| o.get("last_auto_pause_season")?.as_i64())
        .unwrap_or(-1);
    let (mut last_pause, mut last_trig) = (-1_i64, BTreeMap::new());
    let win_start = (cur_abs - 80).max(0);
    let mut by_season: BTreeMap<i64, Vec<&EventRecord>> = BTreeMap::new();
    for rid in (1..prev_event_max).rev() {
        let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid)) else {
            continue;
        };
        let ev_abs = ev.year * 4 + ev.season;
        if ev_abs < win_start {
            break;
        }
        if ev_abs < cur_abs {
            by_season.entry(ev_abs).or_default().push(ev);
        }
    }
    for (s_abs, mut evs) in by_season {
        evs.reverse();
        let raw: Vec<RawMatch> = evs
            .into_iter()
            .filter_map(|e| match_single_event(db, ap, w, e, true))
            .collect();
        let kept = filter_story_matches(raw, w_count, s_abs, last_pause, &last_trig);
        if !kept.is_empty() {
            last_pause = s_abs;
            for km in kept {
                last_trig.insert(km.trigger_key, s_abs);
            }
        }
    }
    (last_pause.max(explicit), last_trig)
}

/// Evaluates all 17 ADR-0007 `observer_auto_pause` triggers over newly emitted events
/// (`prev_event_max..db.events.next_id()`). Strictly read-only (`0` DB/RNG mutations).
pub(super) fn evaluate_observer_auto_pause(
    db: &WorldDb,
    ap: &AutoPauseState,
    prev_event_max: u32,
) -> Vec<ObserverPauseEventDto> {
    let next_max = db.events.next_id();
    if next_max <= prev_event_max {
        return Vec::new();
    }
    let w = collect_watched_sets(db);
    let is_story = ap.preset.is_empty() || ap.preset == "story";
    let (mut raw_matches, mut cur_abs) = (Vec::new(), None);
    for raw_eid in prev_event_max..next_max {
        let Some(ev) = EventId::from_u32(raw_eid).and_then(|eid| db.events.get(eid)) else {
            continue;
        };
        cur_abs.get_or_insert(ev.year * 4 + ev.season);
        if let Some(m) = match_single_event(db, ap, &w, ev, is_story) {
            raw_matches.push(m);
        }
    }
    if raw_matches.is_empty() {
        return Vec::new();
    }
    let kept = if is_story {
        let wc = w.npc_stars.values().filter(|&&st| st >= 2).count();
        let abs_s = cur_abs.unwrap_or(0);
        let (lp, lt) = derive_story_pacing(db, ap, &w, wc, prev_event_max, abs_s);
        filter_story_matches(raw_matches, wc, abs_s, lp, &lt)
    } else {
        raw_matches
    };
    if kept.is_empty() {
        return Vec::new();
    }

    let (mut deaths, mut ordered) = (Vec::new(), Vec::new());
    for m in kept {
        if m.trigger_key == "watched_npc_death" { deaths.push(m); } else { ordered.push(m); }
    }
    let pname = |eid: Option<&str>, fb: &'static str| -> &str {
        eid.and_then(|s| s.parse::<PersonId>().ok())
            .and_then(|i| db.people.get(i))
            .map(|x| x.name.as_str()).filter(|s| !s.is_empty()).unwrap_or(fb)
    };
    if !deaths.is_empty() {
        let mut first = deaths.remove(0);
        if !deaths.is_empty() {
            let nm = pname(first.entity_id.as_deref(), "A watched cultivator");
            first.full_text = format!("{nm} and {} other watched cultivators fell.", deaths.len());
        }
        ordered.push(first);
    }
    ordered.sort_by_key(|m| m.priority);
    ordered.truncate(8);
    let tile_of = |lid: &str| -> Option<[i32; 2]> {
        let a = parse_prefixed_id::<PlaceId>("l", lid).and_then(|id| db.places.get(id))?.tile.as_ref()?.as_array()?;
        Some([a.first()?.as_i64()? as i32, a.get(1)?.as_i64()? as i32])
    };
    let duel_by_eid: Vec<(Option<&str>, String)> = ordered.iter().filter(|d| d.is_duel)
        .map(|d| (d.entity_id.as_deref(), format!("pause_{}_{}", d.ev_id, d.trigger_key))).collect();
    ordered.iter().map(|m| {
        let sp = m.is_duel && ap.spoiler_safe_duels;
        let subj = pname(m.entity_id.as_deref(), "a watched cultivator");
        let (headline, spoiler_text) = if sp {
            (format!("Duel erupted involving {subj} (outcome hidden)"), Some(m.full_text.clone()))
        } else {
            (m.full_text.clone(), None)
        };
        let person = (m.entity_kind == Some("person"))
            .then(|| m.entity_id.as_deref()?.parse::<PersonId>().ok()).flatten()
            .and_then(|id| db.people.get(id));
        let tile = match m.entity_kind {
            Some("person") => person.and_then(|p| p.location_id.as_deref()).and_then(tile_of),
            Some("place") => m.entity_id.as_deref().and_then(tile_of),
            Some("sect") => m.entity_id.as_deref().and_then(|s| parse_prefixed_id::<SectId>("s", s))
                .and_then(|sid| db.sects.get(sid)?.hq_place_id.as_deref()).and_then(tile_of),
            _ => None,
        };
        let linked_duel_id = (!m.is_duel && matches!(m.trigger_key, "watched_npc_death" | "watched_sect_succession_or_rebellion"))
            .then(|| m.entity_id.as_deref().and_then(|eid| duel_by_eid.iter().find(|(d, _)| *d == Some(eid)).map(|(_, id)| id.clone()))).flatten();
        let run_until_reason = (m.trigger_key == "run_until_target_reached").then(|| headline.clone());
        ObserverPauseEventDto {
            id: format!("pause_{}_{}", m.ev_id, m.trigger_key), trigger_key: m.trigger_key.to_owned(),
            headline, is_duel: m.is_duel, spoiler_text, replay_id: m.replay_id.clone(),
            entity_id: m.entity_id.clone(), entity_kind: m.entity_kind.map(str::to_owned),
            detail: None, category_label: None, linked_duel_id,
            actor_portrait_url: person.and_then(|p| crate::views::resolve_portrait_path(p, db)),
            actor_dead: person.map(|p| !p.alive), tile, run_until_reason,
        }
    }).collect()
}
