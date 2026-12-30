//! Travel Guard escorts (`pin.companion`), Alarm Array detection, and regional blood-feud
//! Vendetta Ambush evaluation (`T-065`), mirroring v1 `ties.gd` & `game_session.gd`.

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, PersonId, PlaceId};
use sim_data::{DataVal, EventRecord, GameData, PersonRecord, TieRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

fn feud_entry_active(v: &Value) -> bool {
    !matches!(v, Value::Bool(false) | Value::Null)
}

/// Returns `true` when `tie` carries any active blood feud (bool, active map entry, or soft feud)
/// (`RC-W5AR2-02`).
#[must_use]
pub(crate) fn tie_has_any_feud(tie: &TieRecord) -> bool {
    let feud_active = tie.feud.as_ref().is_some_and(|fv| match fv {
        Value::Bool(b) => *b,
        Value::Object(m) => m.values().any(feud_entry_active),
        _ => false,
    });
    feud_active
        || tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("feud")
}

/// Returns `true` when `holder_id` actively holds a directed blood feud on `tie` (`RC-W5AR2-02`).
fn tie_has_feud_held_by(tie: &TieRecord, holder_id: &str) -> bool {
    let feud_held = tie.feud.as_ref().is_some_and(|fv| match fv {
        Value::Bool(b) => *b,
        Value::Object(m) => {
            m.get(holder_id).is_some_and(feud_entry_active)
                || m.get("kind").and_then(Value::as_str) == Some("feud")
        }
        _ => false,
    });
    feud_held
        || tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("feud")
}

/// Companion Travel Guard summary (`ties.gd::companion_travel_guard`).
#[derive(Debug, Clone, PartialEq)]
pub(crate) struct CompanionTravelGuard {
    pub(crate) active: bool,
    pub(crate) companion_ids: Vec<PersonId>,
    pub(crate) hazard_mult: f64,
    pub(crate) scout_rumor_bonus: f64,
}

/// Lists all living non-beast `companion` (`pin.companion`) escorts of `player_id` without an
/// active feud.
#[must_use]
pub(crate) fn active_companions(db: &WorldDb, player_id: PersonId) -> Vec<PersonId> {
    let p_str = player_id.to_string();
    let mut out = Vec::new();
    for &tid in db.ties_by_person(player_id) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let is_comp = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|m| m.get("companion"))
            .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null));
        let has_feud = tie_has_any_feud(tie);
        if !is_comp || has_feud {
            continue;
        }
        let other = if tie.a == p_str { &tie.b } else { &tie.a };
        if let Ok(oid) = other.parse::<PersonId>()
            && let Some(op) = db.people.get(oid)
            && op.alive
            && !op.is_beast
            && op.extras.get("ascended") != Some(&Value::Bool(true))
            && !out.contains(&oid)
        {
            out.push(oid);
        }
    }
    out.sort_by(|a, b| a.cmp_numeric(*b));
    out
}

/// Computes the `-20%` travel-hazard guard bonus and `+15%` scouting rumor yield from active
/// traveling `companion` escorts (`T-065`, `ties.gd:1656-1665`).
#[must_use]
pub(crate) fn companion_travel_guard(db: &WorldDb, player_id: PersonId) -> CompanionTravelGuard {
    let comps = active_companions(db, player_id);
    if comps.is_empty() {
        return CompanionTravelGuard {
            active: false,
            companion_ids: Vec::new(),
            hazard_mult: 1.0,
            scout_rumor_bonus: 0.0,
        };
    }
    CompanionTravelGuard {
        active: true,
        companion_ids: comps,
        hazard_mult: 0.80,
        scout_rumor_bonus: 0.15,
    }
}

/// Applies a traveling companion's `+15%` scouting rumor yield bonus (`T-065`), bounded by `cap`.
/// Leaves `base_prob <= 0.0` (e.g. false clues) strictly at `0.0` (`RC-W5AR2-05`).
#[must_use]
pub(crate) fn apply_scout_rumor_bonus(
    base_prob: f64,
    guard: &CompanionTravelGuard,
    cap: f64,
) -> f64 {
    if !guard.active || guard.scout_rumor_bonus <= 0.0 || base_prob <= 0.0 {
        return base_prob.clamp(0.0, 1.0);
    }
    (base_prob * (1.0 + guard.scout_rumor_bonus))
        .min(base_prob.max(cap))
        .clamp(0.0, 1.0)
}

/// Relocates living owned spirit beasts and living `companion` escorts alongside `player_id`,
/// clearing in-flight `agent["travel"]` and guarding hidden secret realms / ascended companions
/// (`RC-W5AR2-05`).
pub(crate) fn relocate_companions_and_beasts(
    db: &mut WorldDb,
    player_id: PersonId,
    dest: PlaceId,
) -> Vec<PersonId> {
    if db.places.get(dest).is_none_or(|pl| pl.hidden == Some(true)) {
        return Vec::new();
    }
    let beasts: Vec<PersonId> = db
        .people
        .get(player_id)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beasts {
        if db.people.get(bid).is_some_and(|b| b.alive) {
            let _ = db.set_person_location(bid, Some(dest));
        }
    }
    let dest_s = format!("l{}", dest.get());
    let comps = active_companions(db, player_id);
    let mut moved = Vec::new();
    for cid in comps {
        let Some((alive, ascended, already_here)) = db.people.get(cid).map(|c| {
            (
                c.alive,
                c.extras.get("ascended") == Some(&Value::Bool(true)),
                c.location_id.as_deref() == Some(dest_s.as_str()),
            )
        }) else {
            continue;
        };
        if !alive || ascended {
            continue;
        }
        let mut cleared_travel = false;
        if let Some(c_mut) = db.people.get_mut(cid)
            && let Some(agent_obj) = c_mut.agent.as_mut().and_then(Value::as_object_mut)
        {
            cleared_travel = agent_obj.remove("travel").is_some();
        }
        if !already_here {
            let _ = db.set_person_location(cid, Some(dest));
            moved.push(cid);
        }
        if !already_here || cleared_travel {
            db.mark_hook_dirty(cid);
        }
    }
    moved
}

fn is_alarm_array_key(k: &str) -> bool {
    let low = k.to_ascii_lowercase();
    low.contains("canh") || low.contains("alarm") || low.contains("ho_") || low.contains("guard")
}

fn alarm_entry_active(v: &Value) -> bool {
    match v {
        Value::Object(m) => {
            m.get("active").and_then(Value::as_bool).unwrap_or(true)
                && m.get("level").and_then(Value::as_i64).unwrap_or(1) > 0
        }
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_f64().is_some_and(|f| f > 0.0),
        Value::String(s) => !s.trim().is_empty(),
        _ => false,
    }
}

fn person_has_alarm_extras(p: &PersonRecord) -> bool {
    let dormant = p.extras.get("dormant_works").and_then(Value::as_array);
    let is_dormant =
        |tag: &str| dormant.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(tag)));
    if let Some(forms) = p
        .extras
        .get("abode_formations")
        .or_else(|| p.extras.get("formations"))
        .and_then(Value::as_object)
    {
        for (fk, fv) in forms {
            if is_alarm_array_key(fk) && alarm_entry_active(fv) && !is_dormant(&format!("f:{fk}")) {
                return true;
            }
        }
    }
    if let Some(works) = p.extras.get("abode_work_levels").and_then(Value::as_object) {
        for (wk, wv) in works {
            if is_alarm_array_key(wk) && alarm_entry_active(wv) && !is_dormant(&format!("w:{wk}")) {
                return true;
            }
        }
    }
    if let Some(Value::Array(arr)) = p.extras.get("abode_works") {
        for w in arr.iter().filter_map(Value::as_str) {
            if is_alarm_array_key(w) && !is_dormant(&format!("w:{w}")) {
                return true;
            }
        }
    }
    false
}

fn l1_owner_entry_has_alarm(
    entry: &serde_json::Map<String, Value>,
    owner_dormant: Option<&Vec<Value>>,
) -> bool {
    let p_dorm = entry.get("dormant").and_then(Value::as_array);
    let is_dorm = |tag: &str| {
        p_dorm.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(tag)))
            || owner_dormant.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(tag)))
    };
    let works_obj = entry
        .get("works")
        .and_then(Value::as_object)
        .unwrap_or(entry);
    for (wk, wv) in works_obj {
        if wk == "dormant" {
            continue;
        }
        if is_alarm_array_key(wk) && alarm_entry_active(wv) && !is_dorm(&format!("w:{wk}")) {
            return true;
        }
    }
    false
}

/// Returns `true` when `place_id` holds an active Alarm Array (`canh_gioi` / `alarm` / `ho_` /
/// `guard`) for `player` or an abode co-resident/owner, mirroring v1 `CaveAbode.has_alarm_array`
/// (`T-065`, `RC-W5AR2-08`).
#[must_use]
pub(crate) fn has_alarm_array(db: &WorldDb, place_id: &str, player: &PersonRecord) -> bool {
    let Some(pl) = parse_prefixed_id::<PlaceId>("l", place_id).and_then(|lid| db.places.get(lid))
    else {
        return false;
    };
    let l1 = pl
        .qi
        .as_ref()
        .and_then(|q| q.get("layer1"))
        .and_then(Value::as_object);
    let at_home = player.home_id.as_deref() == Some(place_id)
        || l1.is_some_and(|m| m.contains_key(&player.id));
    if at_home && person_has_alarm_extras(player) {
        return true;
    }
    let owner_id = pl
        .qi
        .as_ref()
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("owner"))
        .and_then(Value::as_str)
        .or_else(|| pl.extras.get("owner_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty());
    if let Some(oid_s) = owner_id
        && oid_s != player.id
        && let Ok(oid) = oid_s.parse::<PersonId>()
        && let Some(owner) = db.people.get(oid)
        && person_has_alarm_extras(owner)
    {
        return true;
    }
    if let Some(l1_map) = l1 {
        for (k, v) in l1_map {
            if is_alarm_array_key(k) && alarm_entry_active(v) {
                return true;
            }
            if let Some(nested) = v.as_object() {
                let owner_dorm = k
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|oid| db.people.get(oid))
                    .and_then(|p| p.extras.get("dormant_works"))
                    .and_then(Value::as_array);
                if l1_owner_entry_has_alarm(nested, owner_dorm) {
                    return true;
                }
            }
        }
    }
    false
}

/// Evaluation outcome of a regional blood-feud Vendetta Ambush check (`T-065`).
#[derive(Debug, Clone, PartialEq)]
pub(crate) struct VendettaAmbushOutcome {
    pub(crate) triggered: bool,
    pub(crate) avenger_id: Option<PersonId>,
    pub(crate) avenger_name: String,
    pub(crate) detected_early: bool,
    pub(crate) alarm_protected: bool,
    pub(crate) companion_guarded: bool,
    pub(crate) chance: f64,
    pub(crate) reason: &'static str,
}

/// Optional overrides for deterministic vendetta ambush evaluation.
#[derive(Debug, Clone, Default)]
pub(crate) struct VendettaEvalOpts<'a> {
    pub(crate) ambush_preset: &'a str,
    pub(crate) base_chance: Option<f64>,
    pub(crate) roll_override: Option<f64>,
}

/// Pure evaluation of whether a blood-feud vendetta ambush triggers upon arrival at `place_id`
/// (`ties.gd::evaluate_feud_vendetta_ambush`, `T-065`).
#[must_use]
pub(crate) fn evaluate_feud_vendetta_ambush(
    db: &WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    place_id: &str,
    abs_season: i64,
    opts: &VendettaEvalOpts<'_>,
) -> VendettaAmbushOutcome {
    let mut none = VendettaAmbushOutcome {
        triggered: false,
        avenger_id: None,
        avenger_name: String::new(),
        detected_early: false,
        alarm_protected: false,
        companion_guarded: false,
        chance: 0.0,
        reason: "",
    };
    let Some(player) = db.people.get(player_id) else {
        return none;
    };
    if !player.alive {
        none.reason = "player_dead";
        return none;
    }
    let avenger_max = gd
        .and_then(|d| d.npc_relationships.config.get("avenger_max"))
        .and_then(DataVal::as_i64)
        .unwrap_or(1)
        .max(0);
    if avenger_max <= 0 {
        none.reason = "avenger_max_zero";
        return none;
    }
    let cd_until = player
        .interaction_flags
        .as_ref()
        .and_then(|f| f.get("feud_ambush_cooldown_until"))
        .and_then(Value::as_i64)
        .unwrap_or(-999_999);
    if abs_season < cd_until {
        none.reason = "cooldown";
        return none;
    }
    let Some(pl) = parse_prefixed_id::<PlaceId>("l", place_id).and_then(|lid| db.places.get(lid))
    else {
        none.reason = "unknown_place";
        return none;
    };
    let pl_reg = pl.region_id.as_deref().unwrap_or("");
    let p_str = player_id.to_string();
    let mut candidates: Vec<(PersonId, &PersonRecord)> = Vec::new();
    for &tid in db.ties_by_person(player_id) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let oid_str = if tie.a == p_str { &tie.b } else { &tie.a };
        if !tie_has_feud_held_by(tie, oid_str) {
            continue;
        }
        let Ok(oid) = oid_str.parse::<PersonId>() else {
            continue;
        };
        let Some(other) = db.people.get(oid) else {
            continue;
        };
        if !other.alive
            || other.is_beast
            || other.extras.get("ascended") == Some(&Value::Bool(true))
        {
            continue;
        }
        let same_place = other.location_id.as_deref() == Some(place_id);
        let same_region = !pl_reg.is_empty()
            && other
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|lid| db.places.get(lid))
                .and_then(|opl| opl.region_id.as_deref())
                == Some(pl_reg);
        if same_place || same_region {
            candidates.push((oid, other));
        }
    }
    if candidates.is_empty() {
        none.reason = "no_avenger";
        return none;
    }
    candidates.sort_by(|a, b| a.1.id.cmp(&b.1.id));
    let (avenger_id, avenger) = candidates[0];

    let alarm_prot = has_alarm_array(db, place_id, player);
    let comp_guard = companion_travel_guard(db, player_id);
    let mut base_p = opts.base_chance.unwrap_or(0.25).clamp(0.0, 1.0);
    if alarm_prot {
        base_p *= 0.5;
    }
    if comp_guard.active {
        base_p *= comp_guard.hazard_mult;
    }
    if matches!(
        opts.ambush_preset.trim().to_ascii_lowercase().as_str(),
        "safe_roads" | "safest" | "safe" | "evade" | "defensive"
    ) {
        base_p *= 0.65;
    }
    let u = opts.roll_override.unwrap_or_else(|| {
        let mut rng =
            GodotPcg32::keyed_str(&format!("feud_ambush:{player_id}:{place_id}:{abs_season}"));
        f64::from(rng.randf())
    });
    if u >= base_p {
        none.chance = base_p;
        none.alarm_protected = alarm_prot;
        none.companion_guarded = comp_guard.active;
        none.reason = "roll_missed";
        return none;
    }
    let th_val = player
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("than_hon"))
        .unwrap_or(0.0);
    let detected_early = alarm_prot || comp_guard.active || th_val >= 85.0;
    VendettaAmbushOutcome {
        triggered: true,
        avenger_id: Some(avenger_id),
        avenger_name: avenger.name.clone(),
        detected_early,
        alarm_protected: alarm_prot,
        companion_guarded: comp_guard.active,
        chance: base_p,
        reason: "vendetta_ambush",
    }
}

/// Commits the 8-season blood-feud vendetta ambush cooldown on `player_id`.
pub(crate) fn commit_vendetta_ambush_cooldown(
    db: &mut WorldDb,
    player_id: PersonId,
    abs_season: i64,
    cooldown_seasons: i64,
) {
    if let Some(p) = db.people.get_mut(player_id) {
        let mut flags = p
            .interaction_flags
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        flags.insert(
            "feud_ambush_cooldown_until".to_owned(),
            json!(abs_season + cooldown_seasons.max(1)),
        );
        p.interaction_flags = Some(Value::Object(flags));
    }
}

/// Bundled arrival coordinates and timestamp for travel arrival escort & vendetta hooks.
#[derive(Debug, Clone, Copy)]
pub(crate) struct ArrivalContext {
    pub player_id: PersonId,
    pub dest: PlaceId,
    pub year: i32,
    pub season: u32,
    pub abs_season: i64,
}

/// Arrival hook reading `travel_route_posture` from `ctx.player_id` and running escort relocation
/// + blood-feud vendetta ambush check cleanly.
pub(crate) fn handle_travel_arrival(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    session: &mut SessionState,
    ctx: ArrivalContext,
) -> VendettaAmbushOutcome {
    let posture = db
        .people
        .get(ctx.player_id)
        .and_then(|p| p.extras.get("travel_route_posture"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    handle_arrival_vendetta_and_escorts(
        db,
        gd,
        session,
        ctx,
        &VendettaEvalOpts {
            ambush_preset: &posture,
            ..VendettaEvalOpts::default()
        },
    )
}

/// Arrival hook shared by 1-season and multi-season travel: relocates companions & beasts,
/// then evaluates regional blood-feud vendetta ambush with Alarm Array & Escort protection.
pub(crate) fn handle_arrival_vendetta_and_escorts(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    session: &mut SessionState,
    ctx: ArrivalContext,
    opts: &VendettaEvalOpts<'_>,
) -> VendettaAmbushOutcome {
    let ArrivalContext {
        player_id,
        dest,
        year,
        season,
        abs_season,
    } = ctx;
    if session.player_id.is_empty() || session.playthrough_mode == "observer" {
        return VendettaAmbushOutcome {
            triggered: false,
            avenger_id: None,
            avenger_name: String::new(),
            detected_early: false,
            alarm_protected: false,
            companion_guarded: false,
            chance: 0.0,
            reason: "observer_mode",
        };
    }
    let _ = relocate_companions_and_beasts(db, player_id, dest);
    let dest_s = format!("l{}", dest.get());
    let out = evaluate_feud_vendetta_ambush(db, gd, player_id, &dest_s, abs_season, opts);
    if !out.triggered {
        return out;
    }
    let Some(avenger_id) = out.avenger_id else {
        return out;
    };
    let place_name = db
        .places
        .get(dest)
        .map_or_else(|| dest_s.clone(), |pl| pl.name.clone());
    let av_name = out.avenger_name.clone();
    if out.detected_early {
        commit_vendetta_ambush_cooldown(db, player_id, abs_season, 8);
        if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
            let text_en = format!(
                "Your wards and vigilance expose [[{avenger_id}|{av_name}]]'s ambush at [[{dest_s}|{place_name}]] before they can strike!"
            );
            let text_vi = format!(
                "Cảnh giới và phòng bị của bạn đã phát giác phục kích của [[{avenger_id}|{av_name}]] tại [[{dest_s}|{place_name}]]!"
            );
            let mut tp = sim_core::OrdMap::new();
            tp.insert("en".to_owned(), Value::String(text_en.clone()));
            tp.insert("vi".to_owned(), Value::String(text_vi));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: Some("vendetta_ambush_foiled".to_owned()),
                    text: text_en,
                    text_params: Some(tp),
                    news: Some(true),
                    people: vec![
                        Value::String(player_id.to_string()),
                        Value::String(avenger_id.to_string()),
                    ],
                    places: vec![Value::String(dest_s)],
                    data: Some(json!({
                        "avenger_id": avenger_id.to_string(),
                        "alarm_protected": out.alarm_protected,
                        "companion_guarded": out.companion_guarded,
                        "detected_early": true,
                    })),
                    ..EventRecord::default()
                },
            );
        }
        return out;
    }

    let has_open_modal = crate::actions::guards::highest_open_modal(session, db).is_some()
        || sim_story::events::pulse::has_pending_event_in_world(db);
    if !has_open_modal {
        commit_vendetta_ambush_cooldown(db, player_id, abs_season, 8);
        let av_th = db
            .people
            .get(avenger_id)
            .and_then(|p| p.thien_phu.as_ref())
            .and_then(|tp| tp.get("than_hon"))
            .unwrap_or(45.0);
        let slip_diff = (av_th + 10.0).clamp(25.0, 140.0);
        let root_name = db
            .people
            .get(player_id)
            .map_or_else(|| player_id.to_string(), |p| p.name.clone());
        let mut subs = sim_core::OrdMap::new();
        subs.insert("root".to_owned(), root_name);
        subs.insert("avenger".to_owned(), av_name.clone());
        subs.insert("npc".to_owned(), av_name.clone());
        subs.insert("place".to_owned(), place_name.clone());

        let live = sim_story::events::stories::LiveEvent {
            template_id: "feud_vendetta_ambush".to_owned(),
            source: "ties_vendetta".to_owned(),
            source_domain: "ties_vendetta".to_owned(),
            root_id: player_id.to_string(),
            npc_id: avenger_id.to_string(),
            story_anchor_id: String::new(),
            place_id: dest_s.clone(),
            sect_id: String::new(),
            story_instance_id: String::new(),
            chain_id: String::new(),
            story_id: String::new(),
            story_stage: String::new(),
            title: format!("Blood-Feud Ambush: {av_name}"),
            text: format!(
                "{av_name} springs out in {place_name} to settle your blood feud! Your Ambush Preset snaps into place."
            ),
            log: format!("{av_name} ambushed you at {place_name} over a blood feud."),
            hook: "feud_vendetta_ambush".to_owned(),
            offers_dao_lu: false,
            subs,
            situation: "ambush".to_owned(),
            newsworthy: true,
            mercy_choice: true,
            choices: vec![
                sim_story::events::stories::EventChoice {
                    id: "choice_0".to_owned(),
                    label: "Stand & Fight (Ambush Preset)".to_owned(),
                    orig_idx: 0,
                    locked: false,
                    offers_dao_lu: false,
                    stone_cost: 0.0,
                    check: sim_story::events::stories::EventCheck::Combat {
                        enemy_id: avenger_id.to_string(),
                        base_prob: 0.50,
                        situation: "ambush".to_owned(),
                        mercy_allowed: true,
                        no_heal: false,
                    },
                    on_success: sim_story::events::stories::ChoiceOutcome {
                        text: format!(
                            "You repel {av_name}'s ambush in {place_name} and seize the upper hand."
                        ),
                        effects: Vec::new(),
                    },
                    on_failure: sim_story::events::stories::ChoiceOutcome {
                        text: format!(
                            "{av_name} wounds you in the sudden clash before slipping into the shadows."
                        ),
                        effects: vec![sim_story::events::stories::EventEffect::Custom {
                            effect_type: "khi_huyet_loss_pct".to_owned(),
                            payload: json!({ "amount": 15.0 }),
                        }],
                    },
                    tags: vec!["combat".to_owned(), "ambush".to_owned()],
                    ..sim_story::events::stories::EventChoice::default()
                },
                sim_story::events::stories::EventChoice {
                    id: "choice_1".to_owned(),
                    label: "Slip Away".to_owned(),
                    orig_idx: 1,
                    locked: false,
                    offers_dao_lu: false,
                    stone_cost: 0.0,
                    check: sim_story::events::stories::EventCheck::Stat {
                        stat: "than_hon".to_owned(),
                        difficulty: slip_diff,
                        evade: true,
                        evade_kind: "evade".to_owned(),
                    },
                    on_success: sim_story::events::stories::ChoiceOutcome {
                        text: format!(
                            "You weave out of {av_name}'s killing arc and vanish into {place_name}."
                        ),
                        effects: Vec::new(),
                    },
                    on_failure: sim_story::events::stories::ChoiceOutcome {
                        text: format!(
                            "{av_name} grazes your flank as you tear free from the ambush."
                        ),
                        effects: vec![sim_story::events::stories::EventEffect::Custom {
                            effect_type: "khi_huyet_loss_pct".to_owned(),
                            payload: json!({ "amount": 12.0 }),
                        }],
                    },
                    tags: vec!["evade".to_owned()],
                    ..sim_story::events::stories::EventChoice::default()
                },
            ],
        };
        sim_story::events::pulse::store_pending_event(db, &live);
        session.pending_event = sim_story::events::live_event_to_pending_json(&live);
    }
    out
}
