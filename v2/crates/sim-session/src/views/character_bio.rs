//! Per-person reverse-chronological biography events with preserved `[[id|Name]]` rich links
//! and Fog-of-War gated NPC ambition readout for `CharacterView` (`T-081`).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::{CharacterAmbitionDto, CharacterBiographyEventDto};
use sim_core::{PersonId, PlaceId};
use sim_data::{DataVal, EventRecord, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use crate::views::story::{
    event_importance_tier, is_hidden_chronicle, localized_event_text_with_context,
};
use crate::views::{Lang, humanize_stat_or_art_label, len_u32, place_name, sect_name};

/// Maximum number of per-person biography rows returned on `CharacterView.biography_events`.
const BIOGRAPHY_EVENTS_CAP: usize = 64;

const NOISY_TIE_END_REASONS: [&str; 4] = ["faded", "evicted", "cancelled", "replaced"];

/// Builds bounded, reverse-chronological per-person biography events preserving `[[id|Name]]`
/// rich links and enforcing Mortal Fog-of-War redaction (`T-081`, `RC-W5AR2-03`).
#[must_use]
pub(super) fn build_character_biography(
    person: &PersonRecord,
    session: &SessionState,
    observer_mode: bool,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> (Vec<CharacterBiographyEventDto>, u32) {
    let pid_str = person.id.as_str();
    let is_obs = observer_mode || session.player_id.is_empty();
    let is_sandbox = crate::ticker::helpers_state::is_sandbox_authorized(session, db);
    let mortal_fow = !is_obs && !is_sandbox;
    let place_is_shown = |place_id: &str| -> bool {
        parse_prefixed_id::<PlaceId>("l", place_id)
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| {
                crate::views::is_place_visible(pl, Some(session), db, is_obs || is_sandbox)
            })
    };
    let lang = Lang::of(locale);
    let mut rows: Vec<CharacterBiographyEventDto> = Vec::new();
    let mut seen_yr_s_types: Vec<(i32, u32, String)> = Vec::new();

    for (_, ev) in db.events.iter().rev() {
        let hidden_killer = hidden_killer_id(ev, session, mortal_fow);
        if is_hidden_chronicle(ev) || !event_involves_person(ev, pid_str, hidden_killer) {
            continue;
        }
        if is_noisy_tie_end(ev) {
            continue;
        }
        let raw_text = localized_event_text_with_context(ev, locale, gd, Some(db));
        if raw_text.trim().is_empty() {
            continue;
        }
        let BioEntities {
            ids: entity_ids,
            labels: entity_labels,
            redacted,
        } = collect_bio_entities(ev, db, hidden_killer, &place_is_shown);
        let scrubbed = redact_hidden_entities(&raw_text, &redacted, lang);
        let text_markup = enrich_with_rich_links(&scrubbed, &entity_ids, &entity_labels);
        let event_type = ev
            .event_type
            .as_deref()
            .or(ev.kind.as_deref())
            .unwrap_or("chronicle")
            .to_owned();
        let chapter = classify_bio_chapter(&event_type, ev.data.as_ref(), person.realm_index);
        let yr = ev.year.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;
        let sn = ev.season.max(0) as u32;
        seen_yr_s_types.push((yr, sn, event_type.clone()));
        rows.push(CharacterBiographyEventDto {
            id: ev.id.clone(),
            year: yr,
            season: sn,
            event_type,
            chapter,
            text_markup,
            entity_ids,
            entity_labels,
            importance_tier: Some(event_importance_tier(ev, Some(db))),
        });
    }

    // Merge permanent `person.life_ledger` milestones not already represented in `db.events`.
    for (idx, entry) in person.life_ledger.iter().enumerate() {
        let Some(obj) = entry.as_object() else {
            continue;
        };
        let is_secret = obj.get("secret").and_then(Value::as_bool) == Some(true)
            || obj.get("hidden").and_then(Value::as_bool) == Some(true);
        let is_uncovered = obj.get("uncovered").and_then(Value::as_bool) == Some(true);
        if is_secret && !is_uncovered {
            continue;
        }
        let ledger_hidden_killer = if mortal_fow
            && (obj.get("known").and_then(Value::as_bool) == Some(false)
                || obj.get("witnessed").and_then(Value::as_bool) == Some(false))
        {
            obj.get("killer_id")
                .or_else(|| obj.get("killer"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty() && *s != session.player_id.as_str())
        } else {
            None
        };
        if ledger_hidden_killer == Some(pid_str) {
            continue;
        }
        let yr = obj
            .get("y")
            .or_else(|| obj.get("year"))
            .and_then(Value::as_i64)
            .unwrap_or(0) as i32;
        let sn = obj
            .get("s")
            .or_else(|| obj.get("season"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0) as u32;
        let kind = obj
            .get("kind")
            .or_else(|| obj.get("type"))
            .and_then(Value::as_str)
            .unwrap_or("milestone")
            .trim()
            .to_owned();
        if seen_yr_s_types
            .iter()
            .any(|(sy, ss, sk)| *sy == yr && *ss == sn && *sk == kind)
        {
            continue;
        }
        let mut entity_ids = vec![person.id.clone()];
        let mut entity_labels = BTreeMap::new();
        entity_labels.insert(person.id.clone(), person.name.clone());
        let mut redacted: Vec<(String, String, bool)> = Vec::new();
        for key in [
            "other_id",
            "target_id",
            "partner_id",
            "killer_id",
            "killer",
            "sect_id",
            "place_id",
        ] {
            if let Some(eid) = obj
                .get(key)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                if ledger_hidden_killer == Some(eid) {
                    if let Some(lbl) = resolve_entity_label(eid, db) {
                        redacted.push((eid.to_owned(), lbl, true));
                    }
                    continue;
                }
                if parse_prefixed_id::<PlaceId>("l", eid).is_some() && !place_is_shown(eid) {
                    if let Some(lbl) = resolve_entity_label(eid, db) {
                        redacted.push((eid.to_owned(), lbl, false));
                    }
                    continue;
                }
                if !entity_ids.iter().any(|x| x == eid) {
                    if let Some(lbl) = resolve_entity_label(eid, db) {
                        entity_labels.insert(eid.to_owned(), lbl);
                    }
                    entity_ids.push(eid.to_owned());
                }
            }
        }
        let raw_prose = obj
            .get(match lang {
                Lang::Vi => "text_vi",
                Lang::Zh => "text_zh",
                Lang::En => "text_en",
            })
            .or_else(|| obj.get("text"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| {
                format!(
                    "[[{}|{}]] · {}",
                    person.id,
                    person.name,
                    humanize_stat_or_art_label(&kind)
                )
            });
        let scrubbed = redact_hidden_entities(&raw_prose, &redacted, lang);
        let text_markup = enrich_with_rich_links(&scrubbed, &entity_ids, &entity_labels);
        rows.push(CharacterBiographyEventDto {
            id: format!("ledger:{pid_str}:{idx}"),
            year: yr,
            season: sn,
            event_type: kind,
            chapter: "milestone".to_owned(),
            text_markup,
            entity_ids,
            entity_labels,
            importance_tier: Some(3),
        });
    }

    rows.sort_by(|a, b| {
        b.year
            .cmp(&a.year)
            .then_with(|| b.season.cmp(&a.season))
            .then_with(|| event_id_sort_key(&b.id).cmp(&event_id_sort_key(&a.id)))
    });
    let total = len_u32(rows.len());
    rows.truncate(BIOGRAPHY_EVENTS_CAP);
    (rows, total)
}

fn event_id_sort_key(id: &str) -> (u8, u64, &str) {
    if let Some(num) = id.strip_prefix('e').and_then(|s| s.parse::<u64>().ok()) {
        return (1, num, id);
    }
    if let Some(rest) = id.strip_prefix("ledger:")
        && let Some((_, idx_s)) = rest.rsplit_once(':')
        && let Ok(idx) = idx_s.parse::<u64>()
    {
        return (0, idx, id);
    }
    (0, 0, id)
}

fn hidden_killer_id<'a>(
    ev: &'a EventRecord,
    session: &SessionState,
    mortal_fow: bool,
) -> Option<&'a str> {
    if !mortal_fow {
        return None;
    }
    let data = ev.data.as_ref()?;
    let unknown = data.get("known").and_then(Value::as_bool) == Some(false)
        || data.get("witnessed").and_then(Value::as_bool) == Some(false);
    if !unknown {
        return None;
    }
    let kid = data
        .get("killer_id")
        .or_else(|| data.get("killer"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())?;
    (kid != session.player_id.as_str()).then_some(kid)
}

fn event_involves_person(ev: &EventRecord, pid: &str, hidden_killer: Option<&str>) -> bool {
    if hidden_killer == Some(pid) {
        return false;
    }
    if ev.people.iter().any(|v| v.as_str() == Some(pid)) {
        return true;
    }
    if let Some(data) = ev.data.as_ref() {
        for key in [
            "actor_id",
            "target_id",
            "person_id",
            "winner_id",
            "loser_id",
            "killer_id",
            "killer",
            "root_id",
        ] {
            if data.get(key).and_then(Value::as_str) == Some(pid) {
                return true;
            }
        }
    }
    false
}

fn is_noisy_tie_end(ev: &EventRecord) -> bool {
    let et = ev
        .event_type
        .as_deref()
        .or(ev.kind.as_deref())
        .unwrap_or("");
    if et != "tie_end" && et != "tie_end_part" {
        return false;
    }
    let reason = ev
        .data
        .as_ref()
        .and_then(|d| d.get("reason").and_then(Value::as_str))
        .unwrap_or("");
    NOISY_TIE_END_REASONS.contains(&reason)
}

fn resolve_entity_label(eid: &str, db: &WorldDb) -> Option<String> {
    if let Ok(pid) = eid.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        return Some(p.name.clone());
    }
    if parse_prefixed_id::<PlaceId>("l", eid).is_some()
        && let Some(pn) = place_name(db, Some(eid))
    {
        return Some(pn);
    }
    if eid.starts_with('s')
        && let Some(sn) = sect_name(db, Some(eid))
    {
        return Some(sn);
    }
    None
}

struct BioEntities {
    ids: Vec<String>,
    labels: BTreeMap<String, String>,
    redacted: Vec<(String, String, bool)>,
}

fn collect_bio_entities<F: Fn(&str) -> bool>(
    ev: &EventRecord,
    db: &WorldDb,
    hidden_killer: Option<&str>,
    place_is_shown: &F,
) -> BioEntities {
    let mut ids: Vec<String> = Vec::new();
    let mut labels: BTreeMap<String, String> = BTreeMap::new();
    let mut redacted: Vec<(String, String, bool)> = Vec::new();
    let mut push_id = |raw: &str| {
        let s = raw.trim();
        if s.is_empty() {
            return;
        }
        if hidden_killer == Some(s) {
            if let Some(lbl) = resolve_entity_label(s, db)
                && !redacted.iter().any(|(id, _, _)| id == s)
            {
                redacted.push((s.to_owned(), lbl, true));
            }
            return;
        }
        if parse_prefixed_id::<PlaceId>("l", s).is_some() && !place_is_shown(s) {
            if let Some(lbl) = resolve_entity_label(s, db)
                && !redacted.iter().any(|(id, _, _)| id == s)
            {
                redacted.push((s.to_owned(), lbl, false));
            }
            return;
        }
        if ids.iter().any(|x| x == s) {
            return;
        }
        if let Some(lbl) = resolve_entity_label(s, db) {
            labels.insert(s.to_owned(), lbl);
        }
        ids.push(s.to_owned());
    };
    for p in &ev.people {
        if let Some(s) = p.as_str() {
            push_id(s);
        }
    }
    for pl in &ev.places {
        if let Some(s) = pl.as_str() {
            push_id(s);
        }
    }
    if let Some(data) = ev.data.as_ref() {
        for key in [
            "sect_id",
            "place_id",
            "actor_id",
            "target_id",
            "killer_id",
            "killer",
        ] {
            if let Some(s) = data.get(key).and_then(Value::as_str) {
                push_id(s);
            }
        }
    }
    BioEntities {
        ids,
        labels,
        redacted,
    }
}

fn redact_hidden_entities(text: &str, redacted: &[(String, String, bool)], lang: Lang) -> String {
    if redacted.is_empty() {
        return text.to_owned();
    }
    let mut out = text.to_owned();
    for (eid, name, is_killer) in redacted {
        let replacement = if *is_killer {
            match lang {
                Lang::Vi => "kẻ ẩn danh",
                Lang::Zh => "神秘人",
                Lang::En => "an unknown assailant",
            }
        } else {
            match lang {
                Lang::Vi => "một bí cảnh vô danh",
                Lang::Zh => "某处秘境",
                Lang::En => "an uncharted place",
            }
        };
        let bracketed = format!("[[{eid}|{name}]]");
        if out.contains(&bracketed) {
            out = out.replace(&bracketed, replacement);
        }
        if !name.is_empty() && out.contains(name.as_str()) {
            out = out.replace(name.as_str(), replacement);
        }
    }
    out
}

/// Preserves existing `[[id|Name]]` rich links and wraps every unlinked entity display name in
/// `[[id|Name]]` outside existing `[[...]]` spans with ASCII word-boundary checks (`T-081`,
/// `RC-W5AR2-12`).
#[must_use]
pub(crate) fn enrich_with_rich_links(
    text: &str,
    entity_ids: &[String],
    entity_labels: &BTreeMap<String, String>,
) -> String {
    let mut out = text.to_owned();
    let mut candidates: Vec<(&str, &str)> = entity_ids
        .iter()
        .filter_map(|id| {
            let lbl = entity_labels.get(id)?.trim();
            (!lbl.is_empty()).then_some((id.as_str(), lbl))
        })
        .collect();
    // Longest display names first so shorter substrings do not split longer names.
    candidates.sort_by(|a, b| b.1.len().cmp(&a.1.len()).then_with(|| a.0.cmp(b.0)));

    for (eid, name) in candidates {
        let link = format!("[[{eid}|{name}]]");
        let mut search_from = 0_usize;
        while let Some(pos) = find_outside_brackets_from(&out, name, search_from) {
            let mut next = String::with_capacity(out.len() + eid.len() + 5);
            next.push_str(&out[..pos]);
            next.push_str(&link);
            next.push_str(&out[pos + name.len()..]);
            out = next;
            search_from = pos + link.len();
        }
    }
    out
}

/// Finds the first byte offset `>= search_from` of `needle` in `haystack` lying strictly outside
/// `[[...]]`, enforcing non-ASCII-alphanumeric boundaries on ASCII alphanumeric edges.
fn find_outside_brackets_from(haystack: &str, needle: &str, search_from: usize) -> Option<usize> {
    if needle.is_empty() || needle.len() > haystack.len() || search_from > haystack.len() {
        return None;
    }
    let lead_alnum = needle
        .as_bytes()
        .first()
        .is_some_and(u8::is_ascii_alphanumeric);
    let trail_alnum = needle
        .as_bytes()
        .last()
        .is_some_and(u8::is_ascii_alphanumeric);
    let bytes = haystack.as_bytes();
    let mut i = 0_usize;
    let mut in_bracket = false;
    while i < bytes.len() {
        if !in_bracket && haystack[i..].starts_with("[[") {
            in_bracket = true;
            i += 2;
            continue;
        }
        if in_bracket && haystack[i..].starts_with("]]") {
            in_bracket = false;
            i += 2;
            continue;
        }
        if !in_bracket && i >= search_from && haystack[i..].starts_with(needle) {
            let prev_ok = !lead_alnum || i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
            let end = i + needle.len();
            let next_ok = !trail_alnum || end >= bytes.len() || !bytes[end].is_ascii_alphanumeric();
            if prev_ok && next_ok {
                return Some(i);
            }
        }
        let ch_len = haystack[i..].chars().next().map_or(1, char::len_utf8);
        i += ch_len;
    }
    None
}

fn classify_bio_chapter(event_type: &str, data: Option<&Value>, realm_index: i64) -> String {
    if let Some(r) = data.and_then(|d| d.get("realm_index").and_then(Value::as_i64)) {
        return realm_chapter_slug(r).to_owned();
    }
    match event_type {
        "breakthrough" | "tick_breakthrough" | "ascension" | "player_ascended" => {
            realm_chapter_slug(realm_index).to_owned()
        }
        "tie_formed" | "co_reside_dao_lu" | "tick_npc_marriage" => "bonds".to_owned(),
        "tick_duel" | "tick_duel_kill" | "coloc_duel" | "coloc_duel_kill" => "combat".to_owned(),
        "sect_join" | "sect_leave" | "sect_succession" | "sect_war" => "sect".to_owned(),
        _ => realm_chapter_slug(realm_index).to_owned(),
    }
}

fn realm_chapter_slug(realm: i64) -> &'static str {
    match realm.clamp(0, 4) {
        0 => "qi_refining",
        1 => "foundation",
        2 => "core_formation",
        3 => "nascent_soul",
        _ => "deity_transformation",
    }
}

/// Builds the Fog-of-War gated [`CharacterAmbitionDto`] matching v1 `can_see_npc_agency` (`T-081`).
///
/// In Mortal mode, NPC ambitions and travel destinations are strictly redacted (`visible: false`,
/// all detail fields `None`) unless the player is inspecting themselves, `attitude >= 30`, or
/// holds a fresh rumour within `rumour_window_seasons` (`8`). Observer and Sandbox modes are
/// omniscient.
#[must_use]
pub(super) fn build_character_ambition(
    person: &PersonRecord,
    session: &SessionState,
    observer_mode: bool,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    abs_season: i64,
) -> CharacterAmbitionDto {
    let (visible, reason) = can_see_npc_agency(person, session, observer_mode, db, gd, abs_season);
    if !visible {
        return CharacterAmbitionDto {
            visible: false,
            visibility_reason: reason.to_owned(),
            goal_id: None,
            goal_label: None,
            goal_desc: None,
            arc_id: None,
            milestone_kind: None,
            milestone_label: None,
            milestone_progress: None,
            milestone_duration: None,
            traveling: None,
            travel_dest_id: None,
            travel_dest_name: None,
            travel_eta_seasons: None,
        };
    }

    let agent = person.agent.as_ref().and_then(Value::as_object);
    let raw_goal = agent
        .and_then(|a| {
            a.get("goal")
                .or_else(|| a.get("ambition"))
                .or_else(|| a.get("state"))
                .and_then(Value::as_str)
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .extras
                .get("ambition")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        });
    let goal_id = raw_goal.map(|g| resolve_ambition_alias(gd, g));
    let (goal_label, goal_desc) = match goal_id.as_deref() {
        Some(gid) => {
            let lbl = gd
                .and_then(|d| d.l10n_str(locale, "npc_agency", gid, "name"))
                .filter(|s| !s.trim().is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| humanize_stat_or_art_label(gid));
            let desc = gd
                .and_then(|d| d.l10n_str(locale, "npc_agency", gid, "desc"))
                .filter(|s| !s.trim().is_empty())
                .map(str::to_owned);
            (Some(lbl), desc)
        }
        None => (None, None),
    };

    let arc_id = agent
        .and_then(|a| a.get("arc_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);

    let ms = agent
        .and_then(|a| a.get("milestone"))
        .and_then(Value::as_object);
    let milestone_kind = ms
        .and_then(|m| m.get("kind").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let milestone_label = milestone_kind.as_deref().map(|mk| {
        gd.and_then(|d| d.l10n_str(locale, "npc_agency", mk, "name"))
            .filter(|s| !s.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(mk))
    });
    let (milestone_progress, milestone_duration) = ms.map_or((None, None), |m| {
        let start = m
            .get("started_season")
            .and_then(Value::as_i64)
            .unwrap_or(abs_season);
        let res = m
            .get("resolve_season")
            .and_then(Value::as_i64)
            .unwrap_or(start + 4);
        let dur = (res - start).max(1) as u32;
        let prog = (abs_season - start).clamp(0, i64::from(dur)) as u32;
        (Some(prog), Some(dur))
    });

    let is_obs = observer_mode || session.player_id.is_empty();
    let is_sandbox = crate::ticker::helpers_state::is_sandbox_authorized(session, db);
    let place_is_shown = |place_id: &str| -> bool {
        parse_prefixed_id::<PlaceId>("l", place_id)
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| {
                crate::views::is_place_visible(pl, Some(session), db, is_obs || is_sandbox)
            })
    };
    let travel = agent
        .and_then(|a| a.get("travel"))
        .and_then(Value::as_object);
    let raw_travel_dest = travel
        .filter(|_| person.alive)
        .and_then(|t| t.get("dest_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let traveling = raw_travel_dest.is_some();
    let travel_dest_id = raw_travel_dest
        .filter(|did| place_is_shown(did))
        .map(str::to_owned);
    let travel_dest_name = travel_dest_id
        .as_deref()
        .and_then(|did| place_name(db, Some(did)));
    let travel_eta_seasons = raw_travel_dest.and_then(|_| {
        travel
            .and_then(|t| {
                t.get("eta_seasons")
                    .or_else(|| t.get("seasons_left"))
                    .and_then(Value::as_i64)
            })
            .map(|e| e.max(0) as u32)
    });

    CharacterAmbitionDto {
        visible: true,
        visibility_reason: reason.to_owned(),
        goal_id,
        goal_label,
        goal_desc,
        arc_id,
        milestone_kind,
        milestone_label,
        milestone_progress,
        milestone_duration,
        traveling: Some(traveling),
        travel_dest_id,
        travel_dest_name,
        travel_eta_seasons,
    }
}

fn can_see_npc_agency(
    person: &PersonRecord,
    session: &SessionState,
    observer_mode: bool,
    db: &WorldDb,
    gd: Option<&GameData>,
    abs_season: i64,
) -> (bool, &'static str) {
    if observer_mode || session.player_id.is_empty() {
        return (true, "observer");
    }
    if crate::ticker::helpers_state::is_sandbox_authorized(session, db) {
        return (true, "sandbox");
    }
    if person.is_player || person.id == session.player_id {
        return (true, "self");
    }
    let reveal_att = gd
        .and_then(|d| d.npc_agency.config.get("ambition_reveal_attitude"))
        .and_then(DataVal::as_i64)
        .unwrap_or(30);
    let rumour_win = gd
        .and_then(|d| d.npc_agency.config.get("rumour_window_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(8);
    let att = sim_story::events::conditions_custom::attitude_of(person);
    if att >= reveal_att {
        return (true, "attitude");
    }
    if let Some(seen) = rumour_seen_season(person, session, db) {
        let delta = abs_season - seen;
        if delta >= 0 && delta <= rumour_win {
            return (true, "rumour");
        }
    }
    (false, "hidden")
}

fn rumour_seen_season(person: &PersonRecord, session: &SessionState, db: &WorldDb) -> Option<i64> {
    if let Some(s) = session
        .knowledge
        .get("npc_rumours")
        .and_then(|m| m.get(&person.id))
        .and_then(Value::as_i64)
    {
        return Some(s);
    }
    if let Some(s) = person
        .interaction_flags
        .as_ref()
        .and_then(|m| m.get("rumour_seen_season"))
        .and_then(Value::as_i64)
    {
        return Some(s);
    }
    if let Some(s) = person
        .extras
        .get("rumour_seen_season")
        .and_then(Value::as_i64)
    {
        return Some(s);
    }
    if !session.player_id.is_empty() {
        let fk = format!("flag:{}|rumour_{}", session.player_id, person.id);
        if let Some(rec) = db.event_store.get_flag(&fk)
            && let Some(s) = rec.value.as_i64()
        {
            return Some(s);
        }
    }
    None
}

fn resolve_ambition_alias(gd: Option<&GameData>, raw: &str) -> String {
    gd.and_then(|d| d.npc_agency.config.get("ambition_aliases"))
        .and_then(|m| m.get(raw))
        .and_then(DataVal::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| raw.to_owned())
}
