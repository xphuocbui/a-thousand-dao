//! Quest offer acquisition (`ask_work`), per-season `offers_per_season` cap, and acceptance
//! validation helpers extracted from `quests::service` (`RC6-04-P1-21`, `RC6-04-P1-37`).

use serde_json::{Value, json};
use sim_core::{PersonId, SectId};
use sim_data::{GameData, QuestRecord};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use crate::quests::generator::{
    QuestOffer, QuestOfferParams, QuestTemplate, generate_offer, offer_to_fields,
    templates_from_game_data,
};
use crate::quests::service::{
    QuestActionOutcome, active_quest_cap, count_active_quests, next_offer_seq, refuse, rule_i64,
    store_offered_quest,
};

/// Requests a commission directly from a co-located NPC using `gd.quest_templates` (`225`),
/// enforcing `offers_per_season` (`3`), `active_cap`, liveness, co-location, and hostility
/// (`RC6-04-P1-21`). Persists the offer in `db.quests` with `status: "offered"`.
pub fn ask_work(
    db: &mut WorldDb,
    gd: &GameData,
    actor_id: PersonId,
    npc_id: PersonId,
    seed: u64,
    abs_season: i64,
) -> Option<QuestOffer> {
    let templates = templates_from_game_data(gd);
    ask_work_with_templates(db, &templates, actor_id, npc_id, seed, abs_season)
}

/// Shared direct-work commission generator accepting pre-loaded templates so both
/// `quests::service::ask_work` and `interaction::verb_effects` enforce identical rules
/// (`RC6-04-P1-21`, `RC6-04-P1-37`).
pub(crate) fn ask_work_with_templates(
    db: &mut WorldDb,
    templates: &[QuestTemplate],
    actor_id: PersonId,
    npc_id: PersonId,
    seed: u64,
    abs_season: i64,
) -> Option<QuestOffer> {
    let (actor_loc, actor_realm) = {
        let p = db.people.get(actor_id)?;
        if !p.alive {
            return None;
        }
        (p.location_id.clone().unwrap_or_default(), p.realm_index)
    };
    let (npc_loc, npc_sect, npc_att) = {
        let n = db.people.get(npc_id)?;
        if !n.alive {
            return None;
        }
        (
            n.location_id.clone().unwrap_or_default(),
            n.sect_id.clone().unwrap_or_default(),
            crate::events::conditions_custom::attitude_of(n),
        )
    };
    if actor_loc.is_empty() || actor_loc != npc_loc || npc_att <= -30 {
        return None;
    }
    if count_active_quests(db, &actor_id.to_string()) >= active_quest_cap() {
        return None;
    }
    // Enforce `quest_rules.json["offers_per_season"]` (`3`) per player (`RC4B-P2-12`).
    let max_offers = rule_i64("offers_per_season", 3).max(1);
    let count_key = format!("offers_count_{actor_id}|{abs_season}");
    let cur_offers = db
        .world
        .extras
        .get("w_quest_meta")
        .and_then(|m| m.get(&count_key))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if cur_offers >= max_offers {
        return None;
    }

    let offer_idx = next_offer_seq(db);
    let sect_active = !npc_sect.is_empty()
        && npc_sect
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
    let (source, eff_sect) = if sect_active {
        ("sect", npc_sect.as_str())
    } else {
        ("person", "")
    };
    let issuer_s = npc_id.to_string();
    let mut exclude_tpls: Vec<String> = Vec::new();
    let mut spent_pairs: Vec<String> = Vec::new();
    if let Some(meta) = db.world.extras.get("w_quest_meta") {
        let prefix = format!("cd:{issuer_s}:");
        for (k, v) in meta.iter() {
            if let Some(tpl_id) = k.strip_prefix(&prefix)
                && !tpl_id.is_empty()
                && v.as_i64().is_some_and(|exp| exp > abs_season)
            {
                exclude_tpls.push(tpl_id.to_owned());
            }
        }
        // Pass permanently spent non-board `source_fact` pairs (`RC15-4B-P2-14`).
        if let Some(spent) = meta.get("spent_facts").and_then(Value::as_object) {
            for (pair_k, active) in spent {
                if active.as_bool() == Some(true) && !pair_k.is_empty() {
                    spent_pairs.push(pair_k.clone());
                }
            }
        }
    }
    // Prioritize active patron board `rumor_leads` matching `contact_npc_id` (`RC-041` / `RC-W2D-04`):
    // scan every matching lead across sorted boards and consume the first one that generates cleanly.
    let mut board_keys: Vec<String> = db.quest_boards.keys().cloned().collect();
    board_keys.sort();
    let mut candidate_leads: Vec<(String, usize, String)> = Vec::new();
    for bkey in &board_keys {
        let Some(board) = db.quest_boards.get(bkey) else {
            continue;
        };
        for (lidx, lead) in board.rumor_leads.iter().enumerate() {
            let exp = lead
                .get("expires_season")
                .and_then(Value::as_i64)
                .unwrap_or(i64::MAX);
            if exp <= abs_season {
                continue;
            }
            let contact = lead
                .get("contact_npc_id")
                .or_else(|| lead.get("contact_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let lead_tpl_id = lead
                .get("template_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            if contact == issuer_s
                && !lead_tpl_id.is_empty()
                && !exclude_tpls.iter().any(|ex| ex == lead_tpl_id)
            {
                candidate_leads.push((bkey.clone(), lidx, lead_tpl_id.to_owned()));
            }
        }
    }
    let cached_story = crate::data_cache::get_cached_story_data();
    let mut matched_offer: Option<(String, usize, QuestOffer)> = None;
    for (bkey, lidx, lead_tpl_id) in candidate_leads {
        let Some(tpl) = templates.iter().find(|t| t.id == lead_tpl_id).or_else(|| {
            cached_story
                .as_ref()
                .and_then(|c| c.quest_templates.iter().find(|t| t.id == lead_tpl_id))
        }) else {
            continue;
        };
        if let Some(off) = generate_offer(
            db,
            &QuestOfferParams {
                templates: std::slice::from_ref(tpl),
                source,
                place_id: &actor_loc,
                issuer_id: &issuer_s,
                sect_id: eff_sect,
                applicant_realm: actor_realm,
                seed,
                abs_season,
                offer_idx,
                exclude_template_ids: &exclude_tpls,
                spent_pairs: &spent_pairs,
            },
        ) {
            matched_offer = Some((bkey, lidx, off));
            break;
        }
    }
    let offer = if let Some((bkey, lidx, off)) = matched_offer {
        if let Some(board) = db.quest_boards.get_mut(&bkey)
            && lidx < board.rumor_leads.len()
        {
            board.rumor_leads.remove(lidx);
        }
        off
    } else {
        generate_offer(
            db,
            &QuestOfferParams {
                templates,
                source,
                place_id: &actor_loc,
                issuer_id: &issuer_s,
                sect_id: eff_sect,
                applicant_realm: actor_realm,
                seed,
                abs_season,
                offer_idx,
                exclude_template_ids: &exclude_tpls,
                spent_pairs: &spent_pairs,
            },
        )?
    };
    store_offered_quest(db, actor_id, &offer, abs_season);
    let mut meta = db
        .world
        .extras
        .get("w_quest_meta")
        .cloned()
        .unwrap_or_default();
    meta.insert(count_key, json!(cur_offers + 1));
    db.world.extras.insert("w_quest_meta".to_owned(), meta);
    Some(offer)
}

/// Validates actor liveness, co-location (`place_id`), and living `target_id` before accepting
/// either a board offer or a direct `"offered"` record (`RC6-04-P1-21`).
pub(super) fn validate_accept_preconditions(
    db: &WorldDb,
    actor_id: PersonId,
    place_id: &str,
    target_id: &str,
) -> Option<&'static str> {
    let Some(actor) = db.people.get(actor_id) else {
        return Some("actor_not_found");
    };
    if !actor.alive {
        return Some("actor_dead");
    }
    let actor_loc = actor.location_id.as_deref().unwrap_or("");
    if !place_id.is_empty() && actor_loc != place_id {
        return Some("wrong_place");
    }
    if !target_id.is_empty() && !accept_target_alive(db, target_id) {
        return Some("target_dead");
    }
    None
}

fn accept_target_alive(db: &WorldDb, target_id: &str) -> bool {
    if target_id.starts_with('s') && target_id.parse::<SectId>().is_ok() {
        return target_id
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
    }
    target_id
        .parse::<PersonId>()
        .ok()
        .and_then(|tpid| db.people.get(tpid))
        .is_some_and(|p| p.alive)
}

fn validate_offer_stage_targets(
    db: &WorldDb,
    stages: &[crate::quests::generator::QuestStageMeta],
) -> Option<&'static str> {
    for st in stages {
        let tid = st.target_id.trim();
        if !tid.is_empty() && st.if_target_lost != "skip" && !accept_target_alive(db, tid) {
            return Some("target_dead");
        }
    }
    None
}

fn validate_json_stage_targets(db: &WorldDb, stages: &[Value]) -> Option<&'static str> {
    for st in stages {
        let tid = st
            .get("target_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim();
        let policy = st
            .get("if_target_lost")
            .and_then(Value::as_str)
            .unwrap_or("orphan");
        if !tid.is_empty() && policy != "skip" && !accept_target_alive(db, tid) {
            return Some("target_dead");
        }
    }
    None
}

/// Shared issuer co-location, liveness, non-hostility, and active sect guard for both
/// `accept_direct_offered_quest` and `accept_quest` (`RC15-4B-P2-16`).
fn validate_accept_issuer_and_sect(
    db: &WorldDb,
    actor_id: PersonId,
    source: &str,
    issuer_id: &str,
    sect_id: &str,
) -> Option<&'static str> {
    if source == "sect" && !sect_id.is_empty() {
        let active = sect_id
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
        if !active {
            return Some("sect_inactive");
        }
    }
    if source != "board"
        && !issuer_id.is_empty()
        && let Ok(ipid) = issuer_id.parse::<PersonId>()
    {
        let Some(npc) = db.people.get(ipid) else {
            return Some("issuer_missing");
        };
        if !npc.alive {
            return Some("issuer_dead");
        }
        let actor_loc = db
            .people
            .get(actor_id)
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("");
        let npc_loc = npc.location_id.as_deref().unwrap_or("");
        if !actor_loc.is_empty() && !npc_loc.is_empty() && actor_loc != npc_loc {
            return Some("not_same_place");
        }
        if crate::events::conditions_custom::attitude_of(npc) <= -30 {
            return Some("issuer_hostile");
        }
    }
    None
}

/// Accepts a direct `"offered"` record stored in `db.quests`, enforcing liveness, co-location,
/// living issuer/target, active sect, hostility, deadline, and active cap (`RC6-04-P1-21`, `RC15-4B-P2-16`).
pub(super) fn accept_direct_offered_quest(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    abs_season: i64,
) -> Option<QuestActionOutcome> {
    let actor_str = actor_id.to_string();
    let direct_offered = db.quests.get(&quest_id.to_owned()).and_then(|q| {
        (q.fields.get("status").and_then(Value::as_str) == Some("offered")
            && q.fields.get("player_id").and_then(Value::as_str) == Some(actor_str.as_str()))
        .then(|| {
            (
                q.fields
                    .get("deadline_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(i64::MAX),
                q.fields
                    .get("offer_expires_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(i64::MAX),
                q.fields
                    .get("deadline_span")
                    .and_then(Value::as_i64)
                    .unwrap_or(0),
                q.fields
                    .get("source")
                    .and_then(Value::as_str)
                    .unwrap_or("person")
                    .to_owned(),
                q.fields
                    .get("issuer_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                q.fields
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                q.fields
                    .get("place_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                q.fields
                    .get("target_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                q.fields
                    .get("stages")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default(),
            )
        })
    })?;
    let (dl, offer_exp, dl_span, src, iss_id, sec_id, offer_place, target_id, stages_json) =
        direct_offered;
    if dl <= abs_season || offer_exp <= abs_season {
        // Mark expired direct offer `status = "expired"` on rejection (`RC4B-P3-05`).
        if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
            q.fields
                .insert("status".to_owned(), Value::String("expired".to_owned()));
        }
        return Some(refuse("quest_expired", quest_id));
    }
    if let Some(err) = validate_accept_preconditions(db, actor_id, &offer_place, &target_id)
        .or_else(|| validate_json_stage_targets(db, &stages_json))
    {
        return Some(refuse(err, quest_id));
    }
    if let Some(err) = validate_accept_issuer_and_sect(db, actor_id, &src, &iss_id, &sec_id) {
        return Some(refuse(err, quest_id));
    }
    if count_active_quests(db, &actor_str) >= active_quest_cap() {
        return Some(refuse("quest_cap_full", quest_id));
    }
    if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
        q.fields
            .insert("status".to_owned(), Value::String("active".to_owned()));
        q.fields.insert(
            "accepted_season".to_owned(),
            Value::Number(abs_season.into()),
        );
        // Anchor Formula C deadline to acceptance season (`RC4B-P2-03`).
        if dl_span > 0 {
            q.fields.insert(
                "deadline_season".to_owned(),
                Value::Number((abs_season + dl_span).into()),
            );
        }
    }
    Some(QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        stage: 0,
        status: "active".to_owned(),
        ..QuestActionOutcome::default()
    })
}

/// Accepts `offer` for `actor_id`, enforcing liveness, co-location, living target, issuer
/// liveness/non-hostility for non-board offers (`RC4B-P3-05`), active-quest cap, dedupe,
/// deadline checks, and Formula C acceptance deadline anchoring (`RC4B-P2-03`).
pub fn accept_quest(
    db: &mut WorldDb,
    actor_id: PersonId,
    offer: &QuestOffer,
    abs_season: i64,
) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    if offer.deadline_season <= abs_season {
        return refuse("quest_expired", &offer.id);
    }
    if let Some(err) =
        validate_accept_preconditions(db, actor_id, &offer.place_id, &offer.target_id)
            .or_else(|| validate_offer_stage_targets(db, &offer.stages))
    {
        return refuse(err, &offer.id);
    }
    // Verify issuer co-location, liveness, non-hostility, and active sect (`RC4B-P3-05`, `RC15-4B-P2-16`).
    if let Some(err) = validate_accept_issuer_and_sect(
        db,
        actor_id,
        &offer.source,
        &offer.issuer_id,
        &offer.sect_id,
    ) {
        return refuse(err, &offer.id);
    }
    if let Some(existing) = db.quests.get(&offer.id)
        && existing.fields.get("status").and_then(Value::as_str) != Some("offered")
    {
        return refuse("duplicate_quest_id", &offer.id);
    }
    if count_active_quests(db, &actor_str) >= active_quest_cap() {
        return refuse("quest_cap_full", &offer.id);
    }

    let mut fields = offer_to_fields(offer);
    fields.insert("player_id".to_owned(), Value::String(actor_str));
    fields.insert("status".to_owned(), Value::String("active".to_owned()));
    fields.insert("stage".to_owned(), Value::Number(0.into()));
    fields.insert(
        "accepted_season".to_owned(),
        Value::Number(abs_season.into()),
    );
    // Re-anchor Formula C deadline to acceptance season when `deadline_span > 0` (`RC4B-P2-03`).
    if offer.deadline_span > 0 {
        fields.insert(
            "deadline_season".to_owned(),
            Value::Number((abs_season + offer.deadline_span).into()),
        );
    }
    db.quests.insert(
        offer.id.clone(),
        QuestRecord {
            id: offer.id.clone(),
            fields,
        },
    );
    QuestActionOutcome {
        ok: true,
        quest_id: offer.id.clone(),
        stage: 0,
        status: "active".to_owned(),
        ..QuestActionOutcome::default()
    }
}

pub(crate) fn dead_offerer_heirs(db: &WorldDb, iss_pid: PersonId) -> Vec<PersonId> {
    let mut heirs = Vec::new();
    if let Some(p) = db.people.get(iss_pid)
        && let Some(sp) = p
            .spouse_id
            .as_deref()
            .and_then(|s| s.parse::<PersonId>().ok())
        && db.people.get(sp).is_some_and(|h| h.alive && !h.is_player)
    {
        heirs.push(sp);
    }
    for cid in sim_world::ties::families::children_of(db, iss_pid) {
        if !heirs.contains(&cid) && db.people.get(cid).is_some_and(|h| h.alive && !h.is_player) {
            heirs.push(cid);
        }
    }
    heirs
}

pub(crate) fn dead_offerer_estate_avail(db: &WorldDb, iss_pid: PersonId) -> f64 {
    let Some(p) = db.people.get(iss_pid) else {
        return 0.0;
    };
    let cap = p
        .estate_at_death
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    if cap < 1.0 {
        return 0.0;
    }
    if db.markets.is_empty() {
        return cap;
    }
    let mut backed = db.ledger.balance(&Holder::Npc(iss_pid)).max(0.0);
    if let Some(sid) = p.parsed_sect_id()
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        backed += db.ledger.balance(&Holder::Sect(sid)).max(0.0);
    }
    for heir_pid in dead_offerer_heirs(db, iss_pid) {
        backed += db.ledger.balance(&Holder::Npc(heir_pid)).max(0.0);
    }
    cap.min(backed)
}

pub(crate) fn board_holder_sect(db: &WorldDb, rec: &QuestRecord) -> Option<SectId> {
    if let Some(sec_s) = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        && let Ok(sid) = sec_s.parse::<SectId>()
    {
        return Some(sid);
    }
    rec.fields
        .get("place_id")
        .and_then(Value::as_str)
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl| db.places.get(pl))
        .and_then(|pl| pl.holder.as_ref())
        .and_then(Value::as_str)
        .map(|s| s.strip_prefix("mk:").unwrap_or(s))
        .and_then(|s| s.parse::<SectId>().ok())
}

/// Conserved v1 quest cash payout (`RC15-4B-P0-02` AC-QS-54, `P1-ST17`):
/// - Orphaned non-board (`"person"`/`"sect"`): living offerer -> dead offerer conserved `estate_at_death` -> active sect treasury (NEVER town Pool/Stash!).
/// - Active non-board (`"person"`/`"sect"`): living offerer -> dead offerer conserved `estate_at_death` -> active sect treasury -> floored market pool -> stash -> truncate.
/// - Board (`"board"`): holding active sect -> floored market pool -> stash -> truncate.
pub(crate) fn pay_quest_reward_conserved(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    amount: f64,
) -> f64 {
    if amount <= 0.0 {
        return 0.0;
    }
    let to = if db.ledger.player_id() == Some(actor_id) {
        Holder::Player
    } else {
        Holder::Npc(actor_id)
    };
    if db.markets.is_empty() {
        return db
            .ledger
            .mint(&to, amount, &MoneyCause::Custom("quest_reward".to_owned()))
            .unwrap_or(0.0);
    }
    let cause = MoneyCause::Moved("quest_reward".to_owned());
    let mut rem = amount;
    let mut paid = 0.0;
    let source = rec
        .fields
        .get("source")
        .and_then(Value::as_str)
        .unwrap_or("person");
    let is_orphaned = rec.fields.get("status").and_then(Value::as_str) == Some("orphaned");
    if source != "board" {
        if let Some(iss_s) = rec
            .fields
            .get("issuer_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            && let Ok(iss_pid) = iss_s.parse::<PersonId>()
            && let Some(iss_snap) = db.people.get(iss_pid).cloned()
        {
            if iss_snap.alive {
                let take = rem.min(db.ledger.balance(&Holder::Npc(iss_pid)).max(0.0));
                if take > 0.0
                    && let Ok(got) = db.ledger.transfer(&Holder::Npc(iss_pid), &to, take, &cause)
                {
                    paid += got;
                    rem -= got;
                }
            } else {
                let estate = iss_snap
                    .estate_at_death
                    .as_ref()
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0);
                let mut est_rem = rem.min(estate).floor().max(0.0);
                let mut est_paid = 0.0;
                if est_rem > 0.0 {
                    let mut sources = vec![Holder::Npc(iss_pid)];
                    if let Some(sid) = iss_snap.parsed_sect_id()
                        && db
                            .sects
                            .get(sid)
                            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
                    {
                        sources.push(Holder::Sect(sid));
                    }
                    for heir_pid in dead_offerer_heirs(db, iss_pid) {
                        sources.push(Holder::Npc(heir_pid));
                    }
                    for src_h in sources {
                        if est_rem <= 0.0 {
                            break;
                        }
                        let take = est_rem.min(db.ledger.balance(&src_h).max(0.0));
                        if take > 0.0
                            && let Ok(got) = db.ledger.transfer(&src_h, &to, take, &cause)
                        {
                            est_paid += got;
                            est_rem -= got;
                        }
                    }
                    if est_paid > 0.0 {
                        paid += est_paid;
                        rem -= est_paid;
                        if let Some(p_mut) = db.people.get_mut(iss_pid) {
                            p_mut.estate_at_death = Some(json!((estate - est_paid).max(0.0)));
                        }
                    }
                }
            }
        }
        if rem > 0.0
            && let Some(sec_s) = rec
                .fields
                .get("sect_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            && let Ok(sid) = sec_s.parse::<SectId>()
            && db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
        {
            let take = rem.min(db.ledger.balance(&Holder::Sect(sid)).max(0.0));
            if take > 0.0
                && let Ok(got) = db.ledger.transfer(&Holder::Sect(sid), &to, take, &cause)
            {
                paid += got;
                rem -= got;
            }
        }
        if is_orphaned || rem <= 0.0 {
            return paid;
        }
    }

    if source == "board"
        && let Some(sid) = board_holder_sect(db, rec)
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        let take = rem.min(db.ledger.balance(&Holder::Sect(sid)).max(0.0));
        if take > 0.0
            && let Ok(got) = db.ledger.transfer(&Holder::Sect(sid), &to, take, &cause)
        {
            paid += got;
            rem -= got;
        }
    }
    if rem > 0.0
        && let Some(mk_s) = rec
            .fields
            .get("place_id")
            .and_then(Value::as_str)
            .and_then(|pl| crate::quests::stages::resolve_market_sect_for_place(db, pl))
    {
        let mk = MarketKey(mk_s);
        let floor = db.ledger.pool_reserve_floor(&mk);
        if let Ok(got) =
            db.ledger
                .transfer_above_floor(&Holder::Pool(mk.clone()), &to, rem, floor, &cause)
        {
            paid += got;
            rem -= got;
        }
        if rem > 0.0 {
            let take = rem.min(db.ledger.balance(&Holder::Stash(mk.clone())).max(0.0));
            if take > 0.0
                && let Ok(got) = db.ledger.transfer(&Holder::Stash(mk), &to, take, &cause)
            {
                paid += got;
            }
        }
    }
    paid
}
