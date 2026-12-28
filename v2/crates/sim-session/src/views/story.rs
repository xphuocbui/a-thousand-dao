//! Live `QuestsState`, `NewsFeed`, `Relationships`, and `WikiIndex` builders.

#[path = "story_quests_helpers.rs"]
mod story_quests_helpers;
#[path = "story_ties_helpers.rs"]
mod story_ties_helpers;
#[path = "story_wiki.rs"]
mod story_wiki;

pub(crate) use story_wiki::glossary_player_body;
pub use story_wiki::{build_wiki_index, build_wiki_index_paged, wiki_category_counts};

use serde_json::Value;
use sim_api::{QuestBoardSlotDto, QuestSummaryDto, QuestsView, RelationshipsView, TieRowDto};
use sim_core::PersonId;
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};

use super::{json_str, len_u32, resolve_abs_season, resolve_person_id};

pub(crate) use story_ties_helpers::ties_config_from_gd;

/// Builds live [`QuestsView`] backed by `WorldDb::quests` and `quest_boards`.
#[must_use]
pub fn build_quests_state(db: &WorldDb) -> QuestsView {
    let empty_session = SessionState::default();
    build_quests_state_for(&empty_session, db, None)
}

/// Builds player-scoped [`QuestsView`] in English; see [`build_quests_state_for_locale`].
#[must_use]
pub fn build_quests_state_for(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> QuestsView {
    build_quests_state_for_locale(session, db, gd, "en")
}

/// Builds player-scoped [`QuestsView`] in `locale` (`RC17-5C-09`, `IC-W17-M3-10`), overlaying
/// Tier-2 `l10n/{locale}/quest_templates.json` across active quests, offered quests, and board
/// offers.
#[must_use]
pub fn build_quests_state_for_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> QuestsView {
    let lang = super::Lang::of(locale);
    let apply_quest_l10n =
        |fields: &sim_core::OrdMap<String, Value>| -> Option<serde_json::Map<String, Value>> {
            let data = gd?;
            let is_evergreen = fields.get("template_id").and_then(Value::as_str)
                == Some("evergreen_beast_tide_defense");
            if lang == super::Lang::Vi && !is_evergreen {
                return None;
            }
            let mut map = serde_json::Map::with_capacity(fields.len());
            for (k, v) in fields.iter() {
                map.insert(k.clone(), v.clone());
            }
            sim_story::quests::localize_quest_json(&mut map, db, data, locale);
            Some(map)
        };
    let player_id = session.player_id.as_str();
    let belongs_to_player = |rec: &sim_data::QuestRecord| -> bool {
        if player_id.is_empty() {
            return true;
        }
        rec.fields
            .get("person_id")
            .or_else(|| rec.fields.get("player_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .is_none_or(|owner| owner == player_id)
    };
    let status_rank = |st: &str| -> u8 {
        match st {
            "active" | "accepted" | "open" | "orphaned" => 0,
            "completed" => 1,
            _ => 2,
        }
    };
    let abs_season = resolve_abs_season(session, db);
    let player_loc = resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.location_id.as_deref());
    let mut quest_rows: Vec<(u8, QuestSummaryDto)> = db
        .quests
        .iter()
        .filter_map(|(qid, rec)| {
            let status = rec
                .fields
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or("active");
            if !matches!(
                status,
                "active"
                    | "accepted"
                    | "open"
                    | "orphaned"
                    | "completed"
                    | "failed"
                    | "expired"
                    | "abandoned"
            ) || !belongs_to_player(rec)
            {
                return None;
            }
            let loc_map = apply_quest_l10n(&rec.fields);
            let tpl = rec
                .fields
                .get("template_id")
                .and_then(Value::as_str)
                .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
            let title = loc_map
                .as_ref()
                .and_then(|m| m.get("title").or_else(|| m.get("name")))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    rec.fields
                        .get("title")
                        .or_else(|| rec.fields.get("name"))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                })
                .or_else(|| tpl.map(|t| t.name.as_str()).filter(|s| !s.is_empty()))
                .unwrap_or(qid)
                .to_owned();
            let target_place_id = rec
                .fields
                .get("target_place_id")
                .or_else(|| rec.fields.get("place_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let target_province_id = rec
                .fields
                .get("target_province_id")
                .or_else(|| rec.fields.get("province_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let progress_pct = rec
                .fields
                .get("progress_pct")
                .or_else(|| rec.fields.get("progress"))
                .and_then(Value::as_f64)
                .map(|v| v.clamp(0.0, 100.0));
            let total_stages = tpl
                .map(|t| len_u32(t.stages.len()))
                .filter(|&n| n > 0)
                .or_else(|| {
                    rec.fields
                        .get("total_stages")
                        .and_then(Value::as_u64)
                        .and_then(|n| u32::try_from(n).ok())
                        .filter(|&n| n > 0)
                });
            let stage_idx = rec
                .fields
                .get("stage")
                .and_then(|v| {
                    v.as_u64()
                        .or_else(|| v.as_str().and_then(|s| s.trim().parse::<u64>().ok()))
                })
                .unwrap_or(0) as usize;
            let current_stage_kind = rec
                .fields
                .get("stages")
                .and_then(Value::as_array)
                .and_then(|arr| arr.get(stage_idx))
                .and_then(|v| v.get("kind"))
                .and_then(Value::as_str)
                .or_else(|| {
                    rec.fields
                        .get("stage_kinds")
                        .and_then(Value::as_array)
                        .and_then(|arr| arr.get(stage_idx))
                        .and_then(Value::as_str)
                })
                .or_else(|| {
                    tpl.and_then(|t| t.stages.get(stage_idx))
                        .map(|s| s.kind.as_str())
                })
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let deadline_season = rec
                .fields
                .get("deadline_season")
                .or_else(|| rec.fields.get("deadline"))
                .and_then(Value::as_i64)
                .map(|n| n as i32);
            let qx = story_quests_helpers::extract_quest_summary_extras(
                &story_quests_helpers::QuestSummaryExtrasInput {
                    fields: &rec.fields,
                    loc_map: loc_map.as_ref(),
                    tpl,
                    stage_idx,
                    target_place_id: target_place_id.as_deref(),
                    player_loc,
                    deadline_season,
                    abs_season,
                    db,
                },
            );
            Some((
                status_rank(status),
                QuestSummaryDto {
                    quest_id: qid.clone(),
                    title,
                    status: status.to_owned(),
                    stage: rec
                        .fields
                        .get("stage")
                        .map(|v| match v {
                            Value::Number(n) => n.to_string(),
                            Value::String(s) => s.clone(),
                            _ => "0".to_owned(),
                        })
                        .unwrap_or_else(|| "0".to_owned()),
                    deadline_season,
                    objective: loc_map
                        .as_ref()
                        .and_then(|m| m.get("objective"))
                        .and_then(Value::as_str)
                        .or_else(|| rec.fields.get("objective").and_then(Value::as_str))
                        .unwrap_or("")
                        .to_owned(),
                    target_place_id,
                    target_province_id,
                    progress_pct,
                    total_stages,
                    current_stage_kind,
                    reward_lt: qx.reward_lt,
                    renown_bonus: qx.renown_bonus,
                    sect_contrib_bonus: qx.sect_contrib_bonus,
                    realm_index: qx.realm_index,
                    on_site: qx.on_site,
                    travel_seasons: qx.travel_seasons,
                    later_stages: qx.later_stages,
                    chain_id: qx.chain_id,
                    last_event: qx.last_event,
                    budget_left: qx.budget_left,
                    items_left: qx.items_left,
                    timeout_left: qx.timeout_left,
                },
            ))
        })
        .collect();
    quest_rows.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.quest_id.cmp(&b.1.quest_id)));
    let active_quests: Vec<QuestSummaryDto> = quest_rows.into_iter().map(|(_, q)| q).collect();

    let mut board_offers = Vec::new();
    // Surface player-owned `"offered"` quests ("Ask for Work") into `board_offers` (`RC505-P0-25`).
    for (qid, rec) in db.quests.iter() {
        let status = rec.fields.get("status").and_then(Value::as_str);
        if status != Some("offered") || !belongs_to_player(rec) {
            continue;
        }
        let loc_map = apply_quest_l10n(&rec.fields);
        let tpl = rec
            .fields
            .get("template_id")
            .and_then(Value::as_str)
            .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
        let title = loc_map
            .as_ref()
            .and_then(|m| m.get("title").or_else(|| m.get("name")))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                rec.fields
                    .get("title")
                    .or_else(|| rec.fields.get("name"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .or_else(|| tpl.map(|t| t.name.as_str()).filter(|s| !s.is_empty()))
            .unwrap_or(qid)
            .to_owned();
        let kind = rec
            .fields
            .get("offer_kind")
            .or_else(|| rec.fields.get("kind"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| tpl.and_then(|t| t.offer_kinds.first().map(String::as_str)))
            .unwrap_or("personal")
            .to_owned();
        let reward_lt = rec
            .fields
            .get("reward_stones")
            .or_else(|| rec.fields.get("reward_lt"))
            .or_else(|| rec.fields.get("budget").and_then(|b| b.get("B")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let offer_place_id = rec
            .fields
            .get("place_id")
            .or_else(|| rec.fields.get("board_id"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let board_id = offer_place_id.unwrap_or("offered").to_owned();
        let board_name = rec
            .fields
            .get("board_name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| super::place_name(db, offer_place_id))
            .unwrap_or_else(|| {
                lang.pick("Personal Offer", "Ủy thác cá nhân", "个人委托")
                    .to_owned()
            });
        let is_local = match (offer_place_id, player_loc) {
            (Some(pl), Some(loc)) => loc == pl,
            (Some(_), None) => false,
            (None, _) => true,
        };
        let bx = story_quests_helpers::extract_board_slot_extras(
            None,
            Some(&rec.fields),
            loc_map.as_ref(),
            tpl,
            offer_place_id,
            player_loc,
            db,
        );
        board_offers.push(QuestBoardSlotDto {
            board_id,
            offer_id: qid.clone(),
            title,
            kind,
            reward_lt,
            board_name,
            is_local,
            deadline_season: bx.deadline_season,
            travel_seasons: bx.travel_seasons,
            realm_index: bx.realm_index,
            source_fact: bx.source_fact,
            stake_text: bx.stake_text,
            offer_text: bx.offer_text,
            adversary_name: bx.adversary_name,
            stage1_detail: bx.stage1_detail,
            later_stages: bx.later_stages,
            world_outcomes: bx.world_outcomes,
            lasting_gain_notice: bx.lasting_gain_notice,
            budget_breakdown: bx.budget_breakdown,
            renown_bonus: bx.renown_bonus,
            sect_contrib_bonus: bx.sect_contrib_bonus,
        });
    }
    for (bid, board) in db.quest_boards.iter() {
        let board_name = super::place_name(db, Some(bid)).unwrap_or_else(|| bid.clone());
        let is_local = player_loc.is_some_and(|loc| loc == bid.as_str());
        for (idx, slot) in board.slots.iter().enumerate() {
            let is_evergreen = slot.get("template_id").and_then(Value::as_str)
                == Some("evergreen_beast_tide_defense");
            let loc_slot = match (gd, slot.as_object()) {
                (Some(data), Some(obj)) if lang != super::Lang::Vi || is_evergreen => {
                    let mut m = obj.clone();
                    sim_story::quests::localize_quest_json(&mut m, db, data, locale);
                    Some(m)
                }
                _ => None,
            };
            let tpl = slot
                .get("template_id")
                .and_then(Value::as_str)
                .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
            let title = loc_slot
                .as_ref()
                .and_then(|m| m.get("title").or_else(|| m.get("name")))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| json_str(Some(slot), "name"))
                .or_else(|| json_str(Some(slot), "title"))
                .or_else(|| tpl.map(|t| t.name.clone()).filter(|s| !s.is_empty()))
                .unwrap_or_else(|| lang.pick("Commission", "Ủy thác", "委托").to_owned());
            let kind = json_str(Some(slot), "offer_kind")
                .or_else(|| json_str(Some(slot), "kind"))
                .or_else(|| tpl.and_then(|t| t.offer_kinds.first().cloned()))
                .unwrap_or_else(|| "bounty".to_owned());
            let reward_lt = slot
                .get("reward_stones")
                .or_else(|| slot.get("reward_lt"))
                .or_else(|| slot.get("budget").and_then(|b| b.get("B")))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let bx = story_quests_helpers::extract_board_slot_extras(
                Some(slot),
                None,
                loc_slot.as_ref(),
                tpl,
                Some(bid.as_str()),
                player_loc,
                db,
            );
            board_offers.push(QuestBoardSlotDto {
                board_id: bid.clone(),
                offer_id: json_str(Some(slot), "id").unwrap_or_else(|| format!("{bid}:{idx}")),
                title,
                kind,
                reward_lt,
                board_name: board_name.clone(),
                is_local,
                deadline_season: bx.deadline_season,
                travel_seasons: bx.travel_seasons,
                realm_index: bx.realm_index,
                source_fact: bx.source_fact,
                stake_text: bx.stake_text,
                offer_text: bx.offer_text,
                adversary_name: bx.adversary_name,
                stage1_detail: bx.stage1_detail,
                later_stages: bx.later_stages,
                world_outcomes: bx.world_outcomes,
                lasting_gain_notice: bx.lasting_gain_notice,
                budget_breakdown: bx.budget_breakdown,
                renown_bonus: bx.renown_bonus,
                sect_contrib_bonus: bx.sect_contrib_bonus,
            });
        }
    }
    let declined_offers: std::collections::BTreeSet<&str> = resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.extras.get("declined_quest_offers"))
        .and_then(Value::as_array)
        .map(|arr| arr.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    // IC-W15-M4-06: one row per `(board_id, offer_id)` (offered quests may also sit on a board).
    let mut seen_offers: std::collections::BTreeSet<(String, String)> =
        std::collections::BTreeSet::new();
    board_offers.retain(|o| {
        !declined_offers.contains(o.offer_id.as_str())
            && seen_offers.insert((o.board_id.clone(), o.offer_id.clone()))
    });

    let stories = story_quests_helpers::collect_quest_stories(session, db);
    let rumor_leads = story_quests_helpers::collect_rumor_leads(session, db, lang);
    let (gain_total_w, gain_cap_w) = story_quests_helpers::resolve_quest_gain_caps(session, db, gd);

    QuestsView {
        active_quests,
        board_offers,
        stories: Some(stories),
        rumor_leads: Some(rumor_leads),
        gain_total_w: Some(gain_total_w),
        gain_cap_w: Some(gain_cap_w),
    }
}

#[path = "story_news.rs"]
mod story_news;
pub use story_news::{
    build_news_feed, build_news_feed_for, build_news_feed_for_data, build_news_feed_localized,
    localized_event_text, localized_event_text_with_gd,
};
pub(crate) use story_news::{is_hidden_chronicle, localized_event_text_with_context};

/// Builds live [`RelationshipsView`] centered on `person_id`.
#[must_use]
pub fn build_relationships(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> RelationshipsView {
    build_relationships_with_data(requested_person_id, session, db, None)
}

/// Builds live [`RelationshipsView`] using `TiesConfig` from `gd.npc_relationships`, directional
/// feud ownership, negated `"rival"` affinity, and currency-only `debt_lt` (`RC05-P1-51`).
#[must_use]
pub fn build_relationships_with_data(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RelationshipsView {
    let tcfg = ties_config_from_gd(gd);
    let Some(pid) = resolve_person_id(requested_person_id, session, db) else {
        return RelationshipsView {
            person_id: String::new(),
            pinned_count: 0,
            pinned_cap: tcfg.cap_ordinary as u32,
            soft_count: 0,
            soft_cap: tcfg.soft_reserve_ordinary as u32,
            ties: Vec::new(),
            person_name: String::new(),
            outside_cap: Some(0),
            next_evict: None,
            met: Some(Vec::new()),
            adoptable_child_candidates: Some(Vec::new()),
        };
    };
    let subject_person = db.people.get(pid);
    let person_name = subject_person.map_or_else(String::new, |p| p.name.clone());
    let is_notable = sim_world::ties::notable(db, pid);
    let actor_cap = if is_notable {
        tcfg.cap_notable
    } else {
        tcfg.cap_ordinary
    } as u32;
    let abs_season = resolve_abs_season(session, db);
    let self_id = pid.to_string();
    let mut pinned_count = 0_u32;
    let mut soft_count = 0_u32;
    let mut outside_cap_count = 0_u32;
    let mut outside_cap_ids = std::collections::BTreeSet::new();
    let mut tied_partner_ids = std::collections::BTreeSet::new();
    let mut ties = Vec::new();
    const PIN_PRIORITY: &[&str] = &["dao_lu", "spouse", "su_do", "ket_nghia", "kin", "companion"];
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let other_id = if tie.a == self_id { &tie.b } else { &tie.a };
        let other = other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid));
        let active_pin = tie.pin.as_ref().and_then(Value::as_object).and_then(|m| {
            PIN_PRIORITY
                .iter()
                .find(|&&k| m.get(k).is_some_and(super::is_pin_entry_active))
                .map(|&k| k.to_owned())
                .or_else(|| {
                    m.iter()
                        .find(|(_, v)| super::is_pin_entry_active(v))
                        .map(|(k, _)| k.clone())
                })
        });
        let pinned = sim_world::ties::is_pinned(tie);
        let is_outside = story_ties_helpers::is_tie_outside_cap_for(tie, &self_id);
        if is_outside {
            outside_cap_count = outside_cap_count.saturating_add(1);
            outside_cap_ids.insert(tie.id.clone());
        }
        tied_partner_ids.insert(other_id.clone());
        if pinned {
            pinned_count = pinned_count.saturating_add(1);
        } else {
            soft_count = soft_count.saturating_add(1);
        }
        let self_feud = tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|m| m.get(&self_id));
        let has_self_feud = self_feud.is_some();
        let su_do_master = tie
            .pin
            .as_ref()
            .and_then(|p| p.get("su_do"))
            .and_then(Value::as_str);
        let (label, category) = if active_pin.as_deref() == Some("su_do") {
            // Distinguish master vs disciple (`ties_pin.rs:321-334` stores master ID in `pin["su_do"]`, `RC505-P1-34`).
            if su_do_master == Some(self_id.as_str()) {
                ("disciple".to_owned(), "disciple")
            } else {
                ("master".to_owned(), "master")
            }
        } else {
            let lbl = active_pin
                .clone()
                .or_else(|| has_self_feud.then(|| "feud".to_owned()))
                .or_else(|| {
                    tie.soft
                        .as_ref()
                        .and_then(|s| s.get("kind"))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .unwrap_or_else(|| "acquaintance".to_owned());
            let label_low = lbl.to_ascii_lowercase();
            let cat = if label_low == "dao_lu"
                || label_low.contains("spouse")
                || label_low.contains("dao_lu")
            {
                "dao_lu"
            } else if label_low == "ket_nghia" || label_low.contains("sworn") {
                "sworn"
            } else if label_low == "kin"
                || label_low.contains("parent")
                || label_low.contains("child")
                || label_low.contains("family")
                || label_low.contains("sibling")
                || label_low.contains("blood")
            {
                "family"
            } else if label_low == "su_do" || label_low.contains("master") {
                "master"
            } else if label_low.contains("disciple") {
                "disciple"
            } else if label_low == "companion" {
                // RC15-5C-23: pinned companions keep their own category.
                "companion"
            } else if has_self_feud || label_low == "enmity" {
                "enmity"
            } else {
                "soft"
            };
            (lbl, cat)
        };
        let soft_strength = (sim_world::ties::soft_s(&tcfg, tie, pid, abs_season) as f64) / 100.0;
        let soft_kind = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let affinity = if matches!(soft_kind, "enmity" | "rival") {
            -soft_strength
        } else {
            soft_strength
        };
        let feud_score = if let Some(entry) = self_feud {
            let generation = entry
                .get("generation")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            tcfg.feud_weight.abs() * (1.0 + generation * 0.25)
        } else {
            0.0
        };
        // Separate currency `debt_lt` (strictly LT amount) from dimensionless `debt_strength` (`0..=100`, `RC5C-P1-09`, `C-03`).
        let debt_lt = tie
            .debt
            .as_ref()
            .and_then(|d| d.get("amount_lt").or_else(|| d.get("lt")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let debt_strength =
            ((sim_world::ties::debt_s(&tcfg, tie, abs_season) as f64) / 100.0).clamp(0.0, 100.0);
        let is_disciple =
            active_pin.as_deref() == Some("su_do") && su_do_master == Some(self_id.as_str());
        let co_residing = subject_person
            .zip(other)
            .is_some_and(|(sp, op)| super::is_co_residing(db, sp, op));
        // IC-W16-M1-02: physical colocation distinct from Dao Lu `co_residing`.
        let colocated = subject_person.zip(other).is_some_and(|(sp, op)| {
            sp.location_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .is_some_and(|sloc| op.location_id.as_deref().map(str::trim) == Some(sloc))
        });
        let sex = other.and_then(|p| p.gender.clone());
        let portrait_path = other.and_then(|p| super::resolve_portrait_path_with_data(p, db, gd));
        // IC-W15-M4-06: a pair may hold at most one exclusive pin (`dao_lu`/`su_do`/`ket_nghia`).
        let exclusive_pins = tie.pin.as_ref().and_then(Value::as_object).map_or(0, |m| {
            ["dao_lu", "su_do", "ket_nghia"]
                .iter()
                .filter(|k| m.get(**k).is_some_and(super::is_pin_entry_active))
                .count()
        });
        let gh = story_ties_helpers::compute_tie_giang_ho(&story_ties_helpers::TieGiangHoInput {
            tie,
            subject_id: &self_id,
            subject: subject_person,
            other_id,
            other,
            category,
            pinned,
            is_disciple,
            colocated,
            self_feud,
            tcfg: &tcfg,
            abs_season,
            db,
            gd,
        });
        ties.push(TieRowDto {
            tie_id: tie.id.clone(),
            target_id: other_id.clone(),
            target_name: other.map_or_else(|| other_id.clone(), |p| p.name.clone()),
            target_realm_index: other.map_or(0, |p| p.realm_index as i32),
            category: category.to_owned(),
            pinned,
            label,
            affinity,
            feud_score,
            debt_lt,
            alive: other.is_some_and(|p| p.alive),
            co_residing,
            target_age: other.map(|p| p.age),
            is_disciple,
            debt_strength,
            target_sect_id: other
                .and_then(|p| p.sect_id.clone())
                .filter(|s| !s.is_empty()),
            has_conflicting_pin: exclusive_pins > 1,
            colocated,
            sex,
            portrait_path,
            direction: gh.direction,
            inherited: gh.inherited,
            cause: gh.cause,
            place_id: gh.place_id,
            place_name: gh.place_name,
            daolu_cult_pct: gh.daolu_cult_pct,
            can_protect: gh.can_protect,
            protector_active: gh.protector_active,
            travel_guard_active: gh.travel_guard_active,
            in_player_region: gh.in_player_region,
            vendetta_cooldown_left: gh.vendetta_cooldown_left,
            alarm_protected: gh.alarm_protected,
            errand_eligible: gh.errand_eligible,
            errand_cost_lt: gh.errand_cost_lt,
            errand_cooldown_left: gh.errand_cooldown_left,
            can_call_help: gh.can_call_help,
            favour_owed: gh.favour_owed,
            help_cooldown_left: gh.help_cooldown_left,
            p_help: gh.p_help,
        });
    }
    // Unpinned ties conflict once every pin slot is taken (`IC-W15-M4-06`).
    if pinned_count >= actor_cap {
        for row in ties.iter_mut().filter(|r| !r.pinned) {
            row.has_conflicting_pin = true;
        }
    }
    let soft_cap = sim_world::ties::soft_limit(&tcfg, db, pid) as u32;
    let next_evict = story_ties_helpers::compute_next_evict(&ties, &outside_cap_ids);
    let met = story_ties_helpers::collect_met_acquaintances(
        &self_id,
        subject_person,
        &tied_partner_ids,
        session,
        db,
        gd,
    );
    let adoptable_child_candidates =
        story_ties_helpers::collect_adoptable_candidates(&self_id, pid, db);

    RelationshipsView {
        person_id: self_id,
        pinned_count,
        pinned_cap: actor_cap,
        soft_count,
        soft_cap,
        ties,
        person_name,
        outside_cap: Some(outside_cap_count),
        next_evict,
        met: Some(met),
        adoptable_child_candidates: Some(adoptable_child_candidates),
    }
}
