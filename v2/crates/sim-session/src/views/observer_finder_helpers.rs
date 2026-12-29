//! Character Finder enrichment helpers (`lifespan`, `place_name`, active arcs, drama,
//! memories, momentum, traits, and active sect catalog) split from `observer_god.rs`
//! (`<= 780` LOC, Audit 8 wire parity).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_observer_god::CharacterFinderSectDto;
use sim_api::{CharacterFinderRowDto, CharacterFinderView};
use sim_core::{PersonId, PlaceId, text_norm};
use sim_data::{GameData, PersonRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::super::{
    is_place_visible, len_u32, place_name, resolve_portrait_path_with_data, sect_name,
};

/// Query parameters for [`build_character_finder_filtered`] (`RC5C-P0-06`).
pub struct CharacterFinderQuery<'a> {
    pub query: &'a str,
    pub realm_filter: Option<i32>,
    pub sect_filter: Option<&'a str>,
    pub alive_only: bool,
    pub offset: u32,
    pub limit: u32,
    pub person_ids: Option<&'a [String]>,
    pub location_filter: Option<&'a str>,
    pub in_active_drama: Option<bool>,
    pub trait_filter: Option<&'a str>,
}

/// Builds paginated [`CharacterFinderView`] supporting 5,000+ cultivators with folded search.
#[must_use]
pub fn build_character_finder(
    query: &str,
    realm_filter: Option<i32>,
    sect_filter: Option<&str>,
    alive_only: bool,
    offset: u32,
    limit: u32,
    db: &WorldDb,
) -> CharacterFinderView {
    build_character_finder_filtered(
        &CharacterFinderQuery {
            query,
            realm_filter,
            sect_filter,
            alive_only,
            offset,
            limit,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
        },
        db,
    )
}

/// Builds paginated [`CharacterFinderView`] applying `person_ids` and `location_filter`
/// BEFORE computing `total` and paginating, and excluding spirit beasts unless explicitly
/// requested in `person_ids` (`RC5C-P0-06`, `C-09`).
#[must_use]
pub fn build_character_finder_filtered(
    params: &CharacterFinderQuery<'_>,
    db: &WorldDb,
) -> CharacterFinderView {
    build_character_finder_for(params, db, None, true, None)
}

/// Builds paginated [`CharacterFinderView`] enforcing Mortal FoW on `location_id` /
/// `location_filter` (`RC16-5C-08`) and populating all Audit 8 directory fields.
#[must_use]
pub fn build_character_finder_for(
    params: &CharacterFinderQuery<'_>,
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
    gd: Option<&GameData>,
) -> CharacterFinderView {
    let folded_query = text_norm::fold(params.query.trim());
    let sect_clean = params
        .sect_filter
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != "all");
    let loc_clean = params
        .location_filter
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let trait_clean = params
        .trait_filter
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all" && s != "any");
    let mortal_sess = session.filter(|_| !is_observer);
    let abs_season = mortal_sess.map_or(0, |s| crate::views::resolve_abs_season(s, db));

    let to_power = |raw: f64| {
        gd.map_or(raw, |d| {
            sim_rules::cultivation::ladder::rating_power_number(d, raw) as f64
        })
    };
    let active_arcs = build_active_arc_map(db, session, is_observer, gd);
    let mut matched: Vec<(Option<f64>, CharacterFinderRowDto)> = Vec::new();
    for (id, p) in db.people.iter() {
        let id_str = id.to_string();
        if let Some(ids) = params.person_ids {
            if !ids.iter().any(|x| x == &id_str) {
                continue;
            }
        } else if p.is_beast {
            continue;
        }
        if params.alive_only && !p.alive {
            continue;
        }
        if let Some(rf) = params.realm_filter
            && (p.realm_index as i32) != rf
        {
            continue;
        }
        if let Some(sf) = sect_clean {
            if sf == "__rogue__" || sf == "__loose__" {
                if p.sect_id.as_deref().is_some_and(|s| !s.is_empty()) {
                    continue;
                }
            } else if p.sect_id.as_deref() != Some(sf) {
                continue;
            }
        }
        let visible_loc = p.location_id.as_deref().filter(|loc| {
            is_observer
                || parse_prefixed_id::<PlaceId>("l", loc)
                    .and_then(|lid| db.places.get(lid))
                    .is_some_and(|pl| is_place_visible(pl, session, db, false))
        });
        if let Some(loc) = loc_clean
            && visible_loc != Some(loc)
        {
            continue;
        }
        let sect_label = sect_name(db, p.sect_id.as_deref());
        if !folded_query.is_empty() {
            let name_hit = text_norm::fold(&p.name).contains(&folded_query);
            let id_hit = id_str.contains(&folded_query);
            let sect_hit = sect_label
                .as_deref()
                .is_some_and(|sn| text_norm::fold(sn).contains(&folded_query));
            let place_hit = visible_loc
                .and_then(|loc| place_name(db, Some(loc)))
                .is_some_and(|pn| text_norm::fold(&pn).contains(&folded_query));
            if !name_hit && !id_hit && !sect_hit && !place_hit {
                continue;
            }
        }
        let raw_elo = db
            .ratings
            .get(&id_str)
            .filter(|r| r.state.as_deref() != Some("gone"))
            .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev));
        let p_name = visible_loc.and_then(|loc| place_name(db, Some(loc)));
        let arc_label = active_arcs.get(&id_str).cloned();
        let can_see_agency = mortal_sess.is_none_or(|sess| {
            crate::views::map_snapshot::can_see_npc_agency(p, sess, db, gd, abs_season)
        });
        let milestone_label = if can_see_agency {
            active_milestone_label(p)
        } else {
            None
        };
        let drama_label = arc_label
            .clone()
            .or(milestone_label)
            .or_else(|| {
                if !can_see_agency {
                    return None;
                }
                p.extras
                    .get("drama_label")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            });
        let has_drama = drama_label.is_some();
        if params.in_active_drama == Some(true) && !has_drama {
            continue;
        }
        let (trait_ids, traits) = extract_person_traits(p, gd);
        if let Some(ref tf) = trait_clean
            && !trait_ids
                .iter()
                .any(|id| id.trim().to_ascii_lowercase() == *tf)
        {
            continue;
        }
        let (momentum_score, momentum_reason) =
            compute_person_momentum(p, &id_str, arc_label.as_deref(), db, can_see_agency);
        matched.push((
            raw_elo,
            CharacterFinderRowDto {
                person_id: id_str,
                name: p.name.clone(),
                realm_index: p.realm_index as i32,
                stage: p.stage as i32,
                age: p.age,
                alive: p.alive,
                sect_name: sect_label,
                sect_id: p.sect_id.clone(),
                location_id: visible_loc.map(str::to_owned),
                rating: raw_elo.map(to_power),
                is_beast: p.is_beast,
                sex: p.gender.clone(),
                portrait_path: resolve_portrait_path_with_data(p, db, gd),
                lifespan: Some(compute_person_lifespan(p, gd)),
                place_name: p_name,
                active_arc_label: arc_label,
                drama_label,
                has_drama: Some(has_drama),
                memory_count: Some(len_u32(p.memories.len())),
                momentum_reason,
                momentum_score: Some(momentum_score),
                traits: Some(traits),
                trait_ids: Some(trait_ids),
            },
        ));
    }

    matched.sort_by(|(raw_a, a), (raw_b, b)| {
        let a_exact = !folded_query.is_empty() && a.person_id == folded_query;
        let b_exact = !folded_query.is_empty() && b.person_id == folded_query;
        let ra = raw_a.unwrap_or(f64::NEG_INFINITY);
        let rb = raw_b.unwrap_or(f64::NEG_INFINITY);
        b_exact
            .cmp(&a_exact)
            .then_with(|| rb.total_cmp(&ra))
            .then_with(|| b.realm_index.cmp(&a.realm_index))
            .then_with(|| a.person_id.cmp(&b.person_id))
    });

    let total = len_u32(matched.len());
    let applied_limit = params.limit.clamp(1, 500);
    let rows = matched
        .into_iter()
        .skip(params.offset as usize)
        .take(applied_limit as usize)
        .map(|(_, row)| row)
        .collect();

    CharacterFinderView {
        query: folded_query,
        offset: params.offset,
        limit: applied_limit,
        total,
        rows,
        sects: Some(build_finder_sect_catalog(db)),
    }
}

const DEFAULT_REALM_LIFESPAN: [f64; 5] = [120.0, 240.0, 500.0, 1000.0, 2000.0];

/// Builds a map `person_id -> active arc label` over visible open NPC arcs.
#[must_use]
pub(super) fn build_active_arc_map(
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
    gd: Option<&GameData>,
) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    let Some(w_arcs) = db.world.w_npc_arcs.as_ref() else {
        return out;
    };
    let arr = w_arcs
        .get("active")
        .and_then(Value::as_array)
        .filter(|a| !a.is_empty())
        .or_else(|| w_arcs.get("arcs").and_then(Value::as_array));
    let Some(list) = arr else {
        return out;
    };
    let mortal_sess = session.filter(|_| !is_observer);
    let abs_season = mortal_sess.map_or(0, |s| crate::views::resolve_abs_season(s, db));

    let extract_pid = |val: &Value| -> Option<String> {
        val.as_str()
            .or_else(|| {
                val.as_object().and_then(|m| {
                    m.get("pid")
                        .or_else(|| m.get("person_id"))
                        .or_else(|| m.get("id"))
                        .and_then(Value::as_str)
                })
            })
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };

    for arc in list {
        if crate::views::map_snapshot::is_arc_closed(arc) {
            continue;
        }
        let family = arc
            .get("family")
            .or_else(|| arc.get("variant_id"))
            .or_else(|| arc.get("id"))
            .and_then(Value::as_str)
            .unwrap_or("drama")
            .replace('_', " ");
        let stage = arc.get("stage").and_then(Value::as_i64).unwrap_or(0);
        let label = format!("{family} (Stage {stage})");
        let mut pids = Vec::new();
        for key in ["lead_a", "lead_b", "rival", "target", "mentor"] {
            if let Some(v) = arc.get("roles").and_then(|r| r.get(key)).or_else(|| arc.get(key))
                && let Some(pid) = extract_pid(v)
                && !pids.contains(&pid)
            {
                pids.push(pid);
            }
        }
        // B#10: enforce Mortal FoW per individual arc participant rather than leaking unseen co-participants.
        for pid in pids {
            if let Some(sess) = mortal_sess {
                let seen = pid
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|id| db.people.get(id))
                    .is_some_and(|p| {
                        crate::views::map_snapshot::can_see_npc_agency(p, sess, db, gd, abs_season)
                    });
                if !seen {
                    continue;
                }
            }
            out.entry(pid).or_insert_with(|| label.clone());
        }
    }
    out
}

/// Computes maximum lifespan (`base_realm_lifespan + lifespan_bonus`) for `p`.
#[must_use]
pub(super) fn compute_person_lifespan(p: &PersonRecord, gd: Option<&GameData>) -> f64 {
    let r_idx = p.realm_index.clamp(0, 4) as usize;
    let base = gd
        .and_then(|d| d.realms.iter().nth(r_idx).map(|(_, _, r)| f64::from(r.lifespan)))
        .unwrap_or(DEFAULT_REALM_LIFESPAN[r_idx]);
    (base + p.lifespan_bonus).max(1.0)
}

/// Extracts canonical trait IDs and display trait names for `p`.
#[must_use]
pub(super) fn extract_person_traits(
    p: &PersonRecord,
    gd: Option<&GameData>,
) -> (Vec<String>, Vec<String>) {
    let mut ids: Vec<String> = Vec::new();
    let mut push_id = |raw: &str| {
        let s = raw.trim();
        if !s.is_empty() && !ids.iter().any(|x| x == s) {
            ids.push(s.to_owned());
        }
    };
    if let Some(nt) = p.npc_traits.as_ref() {
        for s in &nt.personality {
            push_id(s);
        }
        if let Some(s) = nt.calling.as_deref() {
            push_id(s);
        }
        if let Some(s) = nt.upbringing.as_deref() {
            push_id(s);
        }
        if let Some(s) = nt.lifestyle.as_deref() {
            push_id(s);
        }
        for s in &nt.fate {
            push_id(s);
        }
        for s in &nt.path {
            push_id(s);
        }
        for s in &nt.health {
            push_id(s);
        }
        for g in &nt.gained {
            push_id(&g.id);
        }
    }
    for v in &p.traits {
        if let Some(s) = v
            .as_str()
            .or_else(|| v.get("id").and_then(Value::as_str))
            .or_else(|| v.get("trait_id").and_then(Value::as_str))
        {
            push_id(s);
        }
    }
    let names: Vec<String> = ids
        .iter()
        .map(|tid| {
            gd.and_then(|d| d.traits.get_by_key(tid))
                .map_or_else(|| tid.clone(), |def| def.name.clone())
        })
        .collect();
    (ids, names)
}

/// Computes rising-momentum `(score, reason)` for Character Finder sorting and badges.
#[must_use]
pub(super) fn compute_person_momentum(
    p: &PersonRecord,
    id_str: &str,
    arc_label: Option<&str>,
    db: &WorldDb,
    can_see_agency: bool,
) -> (f64, Option<String>) {
    if !can_see_agency {
        return (0.0, None);
    }
    if let Some(explicit) = p.extras.get("momentum_score").and_then(Value::as_f64) {
        let reason = p
            .extras
            .get("momentum_reason")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        return (explicit, reason);
    }
    let mut score = 0.0_f64;
    let mut reason: Option<String> = None;
    if let Some(r) = db.ratings.get(id_str)
        && let (Some(base), Some(prev)) = (r.base, r.prev)
    {
        let delta = (base + r.offset.unwrap_or(0.0)) - prev;
        if delta > 0.0 {
            score += delta;
            if delta >= 15.0 {
                reason = Some(format!("Rating +{delta:.0}"));
            }
        }
    }
    if let Some(lbl) = arc_label {
        score += 35.0;
        if reason.is_none() {
            reason = Some(lbl.to_owned());
        }
    }
    if p.alive && p.realm_index >= 1 && p.age < 60.0 + (p.realm_index as f64) * 55.0 {
        let youth_bonus = ((p.realm_index as f64 + 1.0) * 18.0) - (p.age * 0.15);
        if youth_bonus > 10.0 {
            score += youth_bonus;
            if reason.is_none() {
                reason = Some("Young Prodigy".to_owned());
            }
        }
    }
    (score.max(0.0), reason)
}

/// Builds the active sect filter catalog for `CharacterFinderView::sects`.
#[must_use]
pub(super) fn build_finder_sect_catalog(db: &WorldDb) -> Vec<CharacterFinderSectDto> {
    let mut sects: Vec<CharacterFinderSectDto> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            s.fell_year.is_none()
                && s.status.as_deref().unwrap_or("active") != "fallen"
                && s.state.as_deref().unwrap_or("active") != "fallen"
        })
        .map(|(sid, s)| CharacterFinderSectDto {
            sect_id: s.id.clone(),
            name: s.name.clone(),
            kind: s.kind.clone(),
            member_count: Some(len_u32(db.by_sect(sid).len())),
        })
        .collect();
    sects.sort_by(|a, b| {
        b.member_count
            .unwrap_or(0)
            .cmp(&a.member_count.unwrap_or(0))
            .then_with(|| a.sect_id.cmp(&b.sect_id))
    });
    sects
}

fn active_milestone_label(p: &PersonRecord) -> Option<String> {
    let ms = p
        .agent
        .as_ref()
        .and_then(|v| v.get("milestone"))
        .and_then(Value::as_object)?;
    if ms.is_empty()
        || matches!(
            ms.get("state")
                .or_else(|| ms.get("status"))
                .and_then(Value::as_str),
            Some("done" | "completed" | "resolved" | "closed" | "aborted")
        )
    {
        return None;
    }
    ms.get("kind")
        .or_else(|| ms.get("id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|k| k.replace('_', " "))
}

#[cfg(test)]
mod tests {
    use serde_json::json;
    use sim_core::OrdMap;

    use super::*;

    fn make_person(id: u32, name: &str, traits: &[&str]) -> (PersonId, PersonRecord) {
        let pid = PersonId::from_u32(id).expect("pid");
        let rec = PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            realm_index: 2,
            traits: traits.iter().map(|t| Value::String((*t).to_owned())).collect(),
            ..PersonRecord::default()
        };
        (pid, rec)
    }

    #[test]
    fn finder_filters_in_active_drama_and_trait_before_total_and_pagination() {
        let mut db = WorldDb::new();
        let (p1, r1) = make_person(1, "Arc Lead", &["Ambitious", "Martial"]);
        let (p2, mut r2) = make_person(2, "Milestone Seeker", &["scholarly"]);
        r2.agent = Some(json!({ "milestone": { "kind": "seclusion_trial" } }));
        let (p3, r3) = make_person(3, "Quiet Sage", &["ambitious"]);
        db.upsert_person(p1, r1);
        db.upsert_person(p2, r2);
        db.upsert_person(p3, r3);
        let mut arcs = OrdMap::new();
        arcs.insert(
            "active".to_owned(),
            json!([{ "id": "arc1", "family": "relic_scramble", "stage": 1, "state": "STAGE_ACTIVE", "lead_a": "p1" }]),
        );
        db.world.w_npc_arcs = Some(arcs);

        let base = CharacterFinderQuery {
            query: "",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 10,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
        };
        assert_eq!(build_character_finder_filtered(&base, &db).total, 3);

        let drama_q = CharacterFinderQuery { in_active_drama: Some(true), ..base };
        let drama_view = build_character_finder_filtered(&drama_q, &db);
        assert_eq!(drama_view.total, 2);
        assert!(drama_view.rows.iter().all(|r| r.has_drama == Some(true)));

        let trait_q = CharacterFinderQuery { trait_filter: Some("  AMBITIOUS "), ..base };
        let trait_view = build_character_finder_filtered(&trait_q, &db);
        assert_eq!(trait_view.total, 2);

        let both_q = CharacterFinderQuery {
            in_active_drama: Some(true),
            trait_filter: Some("ambitious"),
            limit: 1,
            ..base
        };
        let both_view = build_character_finder_filtered(&both_q, &db);
        assert_eq!(both_view.total, 1);
        assert_eq!(both_view.rows[0].person_id, "p1");

        // "all" / "any" / "" act as no-op trait filter.
        for noop in ["", "all", "ANY", "  All "] {
            let q = CharacterFinderQuery { trait_filter: Some(noop), ..base };
            assert_eq!(build_character_finder_filtered(&q, &db).total, 3);
        }
    }

    #[test]
    fn mortal_fow_gates_drama_label_and_per_participant_arc_visibility() {
        use sim_data::PlaceRecord;
        let mut db = WorldDb::new();
        let l1 = PlaceId::from_u32(1).expect("l1");
        let l2 = PlaceId::from_u32(2).expect("l2");
        db.places.insert(
            l1,
            PlaceRecord { id: "l1".to_owned(), name: "Town".to_owned(), kind: Some("town".to_owned()), ..PlaceRecord::default() },
        );
        db.places.insert(
            l2,
            PlaceRecord { id: "l2".to_owned(), name: "Hidden Lair".to_owned(), kind: Some("secret".to_owned()), hidden: Some(true), ..PlaceRecord::default() },
        );
        let (p1, mut r1) = make_person(1, "Player", &[]);
        r1.is_player = true;
        r1.location_id = Some("l1".to_owned());
        let (p2, mut r2) = make_person(2, "Seen Ally", &[]);
        r2.location_id = Some("l1".to_owned());
        r2.attitude = Some(json!(40));
        let (p3, mut r3) = make_person(3, "Hidden Schemer", &[]);
        r3.location_id = Some("l2".to_owned());
        r3.extras.insert("drama_label".to_owned(), json!("Secret Vendetta"));
        db.upsert_person(p1, r1);
        db.upsert_person(p2, r2);
        db.upsert_person(p3, r3);
        let mut arcs = OrdMap::new();
        arcs.insert(
            "active".to_owned(),
            json!([{ "id": "arc_fow", "family": "blood_vendetta", "stage": 1, "state": "STAGE_ACTIVE", "lead_a": "p2", "lead_b": "p3" }]),
        );
        db.world.w_npc_arcs = Some(arcs);
        let mut sess = SessionState { player_id: "p1".to_owned(), ..SessionState::default() };
        sess.knowledge.insert("places".to_owned(), json!(["l1"]));
        let q = CharacterFinderQuery {
            query: "", realm_filter: None, sect_filter: None, alive_only: true,
            offset: 0, limit: 10, person_ids: None, location_filter: None,
            in_active_drama: None, trait_filter: None,
        };
        let mortal = build_character_finder_for(&q, &db, Some(&sess), false, None);
        let row_p2 = mortal.rows.iter().find(|r| r.person_id == "p2").expect("p2");
        let row_p3 = mortal.rows.iter().find(|r| r.person_id == "p3").expect("p3");
        assert!(row_p2.active_arc_label.is_some() && row_p2.has_drama == Some(true));
        assert_eq!(row_p3.active_arc_label, None);
        assert_eq!(row_p3.drama_label, None);
        assert_eq!(row_p3.has_drama, Some(false));
        let obs = build_character_finder_for(&q, &db, Some(&sess), true, None);
        let obs_p3 = obs.rows.iter().find(|r| r.person_id == "p3").expect("obs p3");
        assert!(obs_p3.active_arc_label.is_some() && obs_p3.has_drama == Some(true));
    }
}
