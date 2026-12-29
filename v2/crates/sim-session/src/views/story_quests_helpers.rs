//! Enriched quest, board-offer, story-chain, and rumor-lead helpers split from `views/story.rs`
//! (`<= 780` LOC hard cap, Audit 9 wire parity).

use std::cmp::Ordering;
use std::collections::{BTreeMap, BinaryHeap};

use serde_json::{Map, Value};
use sim_api::view_story::{
    QuestBudgetBreakdownDto, QuestRumorLeadDto, QuestStagePreviewDto, QuestStoryDto,
    QuestWorldOutcomeDto,
};
use sim_core::{IdKey, OrdMap, PlaceId};
use sim_data::{GameData, QuestTemplateDef};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::super::{Lang, is_place_visible, place_name, resolve_abs_season, resolve_person_id};

#[derive(Copy, Clone, PartialEq)]
struct TravelNode {
    cost: f64,
    place_id: PlaceId,
}

impl Eq for TravelNode {}

impl Ord for TravelNode {
    fn cmp(&self, other: &Self) -> Ordering {
        other
            .cost
            .total_cmp(&self.cost)
            .then_with(|| self.place_id.get().cmp(&other.place_id.get()))
    }
}

impl PartialOrd for TravelNode {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

/// Computes shortest-path travel duration in seasons between two places using `PlaceRecord::links`,
/// falling back to tile Euclidean distance when disconnected.
#[must_use]
pub(super) fn estimate_travel_seasons(
    db: &WorldDb,
    from_place: Option<&str>,
    to_place: Option<&str>,
) -> Option<f64> {
    let src_str = from_place.map(str::trim).filter(|s| !s.is_empty())?;
    let dst_str = to_place.map(str::trim).filter(|s| !s.is_empty())?;
    if src_str == dst_str {
        return Some(0.0);
    }
    let src = parse_prefixed_id::<PlaceId>("l", src_str)?;
    let dst = parse_prefixed_id::<PlaceId>("l", dst_str)?;
    let mut dist: BTreeMap<u32, f64> = BTreeMap::new();
    let mut heap = BinaryHeap::new();
    dist.insert(src.get(), 0.0);
    heap.push(TravelNode {
        cost: 0.0,
        place_id: src,
    });
    while let Some(TravelNode { cost, place_id }) = heap.pop() {
        if place_id == dst {
            return Some((cost * 10.0).round() / 10.0);
        }
        if cost > dist.get(&place_id.get()).copied().unwrap_or(f64::INFINITY) + 1e-9 {
            continue;
        }
        let Some(pl) = db.places.get(place_id) else {
            continue;
        };
        for link in &pl.links {
            let Some(next_id) = parse_prefixed_id::<PlaceId>("l", &link.to) else {
                continue;
            };
            let step = if link.seasons.is_finite() && link.seasons > 0.0 {
                link.seasons
            } else {
                1.0
            };
            let next_cost = cost + step;
            if next_cost + 1e-9 < dist.get(&next_id.get()).copied().unwrap_or(f64::INFINITY) {
                dist.insert(next_id.get(), next_cost);
                heap.push(TravelNode {
                    cost: next_cost,
                    place_id: next_id,
                });
            }
        }
    }
    let a = db
        .places
        .get(src)
        .and_then(|p| super::super::parse_tile(p.tile.as_ref()))?;
    let b = db
        .places
        .get(dst)
        .and_then(|p| super::super::parse_tile(p.tile.as_ref()))?;
    let dx = f64::from(a[0] - b[0]);
    let dy = f64::from(a[1] - b[1]);
    let raw = ((dx * dx + dy * dy).sqrt() / 42.0).max(0.5);
    Some((raw * 10.0).round() / 10.0)
}

fn str_from_sources<'a>(
    loc: Option<&'a Map<String, Value>>,
    raw: Option<&'a OrdMap<String, Value>>,
    slot: Option<&'a Value>,
    keys: &[&str],
) -> Option<String> {
    for &k in keys {
        if let Some(s) = loc
            .and_then(|m| m.get(k))
            .and_then(first_nonempty_str)
            .or_else(|| raw.and_then(|m| m.get(k)).and_then(first_nonempty_str))
            .or_else(|| slot.and_then(|v| v.get(k)).and_then(first_nonempty_str))
        {
            return Some(s.to_owned());
        }
    }
    None
}

fn first_nonempty_str(v: &Value) -> Option<&str> {
    match v {
        Value::String(s) => {
            let t = s.trim();
            (!t.is_empty()).then_some(t)
        }
        Value::Array(arr) => arr.iter().find_map(first_nonempty_str),
        Value::Object(m) => ["summary", "text", "label", "name", "id"]
            .into_iter()
            .find_map(|k| m.get(k).and_then(first_nonempty_str)),
        _ => None,
    }
}

fn f64_from_map(raw: &OrdMap<String, Value>, keys: &[&str]) -> Option<f64> {
    keys.iter()
        .find_map(|&k| raw.get(k).and_then(Value::as_f64))
        .filter(|v| v.is_finite())
}

fn f64_from_val(v: &Value, keys: &[&str]) -> Option<f64> {
    keys.iter()
        .find_map(|&k| v.get(k).and_then(Value::as_f64))
        .filter(|n| n.is_finite())
}

/// Builds preview rows for stages strictly after `after_stage_idx`.
#[must_use]
pub(super) fn build_later_stages(
    loc: Option<&Map<String, Value>>,
    stages_val: Option<&Value>,
    tpl: Option<&QuestTemplateDef>,
    after_stage_idx: usize,
) -> Option<Vec<QuestStagePreviewDto>> {
    let mut out = Vec::new();
    let arr = loc
        .and_then(|m| m.get("stages"))
        .and_then(Value::as_array)
        .or_else(|| stages_val.and_then(Value::as_array));
    if let Some(list) = arr {
        for (idx, st) in list.iter().enumerate() {
            if idx <= after_stage_idx {
                continue;
            }
            let title = st
                .get("title")
                .or_else(|| st.get("name"))
                .and_then(first_nonempty_str)
                .map(str::to_owned);
            let objective = st
                .get("objective")
                .or_else(|| st.get("text"))
                .or_else(|| st.get("desc"))
                .and_then(first_nonempty_str)
                .map(str::to_owned);
            let kind = st
                .get("kind")
                .and_then(first_nonempty_str)
                .map(str::to_owned);
            let pay_lt = st
                .get("pay_lt")
                .or_else(|| st.get("pay"))
                .or_else(|| st.get("reward_lt"))
                .and_then(Value::as_f64);
            out.push(QuestStagePreviewDto {
                index: Some(idx as u32),
                title,
                objective,
                kind,
                pay_lt,
            });
        }
    } else if let Some(t) = tpl {
        for (idx, st) in t.stages.iter().enumerate() {
            if idx <= after_stage_idx {
                continue;
            }
            out.push(QuestStagePreviewDto {
                index: Some(idx as u32),
                title: (!st.title.trim().is_empty()).then(|| st.title.clone()),
                objective: (!st.text.trim().is_empty()).then(|| st.text.clone()),
                kind: (!st.kind.trim().is_empty()).then(|| st.kind.clone()),
                pay_lt: None,
            });
        }
    }
    (!out.is_empty()).then_some(out)
}

/// Extracts `QuestBudgetBreakdownDto` from a JSON `budget` sub-object when present.
#[must_use]
pub(super) fn extract_budget_breakdown(budget: Option<&Value>) -> Option<QuestBudgetBreakdownDto> {
    let obj = budget.and_then(Value::as_object)?;
    let stage_pays: Vec<f64> = obj
        .get("stage_pays")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_f64)
                .filter(|v| v.is_finite())
                .collect()
        })
        .unwrap_or_default();
    let final_pay = obj
        .get("final_pay")
        .or_else(|| obj.get("B"))
        .and_then(Value::as_f64);
    let cash_max = obj.get("cash_max").and_then(Value::as_f64);
    let deliver_max = obj.get("deliver_max").and_then(Value::as_f64);
    let s_plan = obj
        .get("s_plan")
        .or_else(|| obj.get("S_plan"))
        .and_then(Value::as_f64);
    if stage_pays.is_empty()
        && final_pay.is_none()
        && cash_max.is_none()
        && deliver_max.is_none()
        && s_plan.is_none()
    {
        return None;
    }
    Some(QuestBudgetBreakdownDto {
        stage_pays,
        final_pay,
        cash_max,
        deliver_max,
        s_plan,
    })
}

/// Resolves the active stage's target place ID from `stages[stage_idx].{place_id,place}`,
/// falling back to the active stage's bound target NPC location, then quest-level
/// `target_place_id` / `place_id` (`RC-041` / `T-062`).
#[must_use]
pub(super) fn resolve_active_stage_place_id(
    fields: &OrdMap<String, Value>,
    stage_idx: usize,
    db: &WorldDb,
) -> Option<String> {
    let active_stage = fields
        .get("stages")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(stage_idx));
    if let Some(st) = active_stage {
        if let Some(pl) = st
            .get("place_id")
            .or_else(|| st.get("place"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            return Some(pl.to_owned());
        }
        if let Some(tid) = st
            .get("target_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            && let Ok(pid) = tid.parse::<sim_core::PersonId>()
            && let Some(loc) = db
                .people
                .get(pid)
                .filter(|p| p.alive)
                .and_then(|p| p.location_id.as_deref())
                .filter(|s| !s.is_empty())
        {
            return Some(loc.to_owned());
        }
    }
    fields
        .get("target_place_id")
        .or_else(|| fields.get("place_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Enriched metadata extracted for one `QuestSummaryDto`.
pub(super) struct QuestSummaryExtras {
    pub reward_lt: Option<f64>,
    pub renown_bonus: Option<f64>,
    pub sect_contrib_bonus: Option<f64>,
    pub realm_index: Option<i32>,
    pub on_site: Option<bool>,
    pub travel_seasons: Option<f64>,
    pub later_stages: Option<Vec<QuestStagePreviewDto>>,
    pub chain_id: Option<String>,
    pub last_event: Option<String>,
    pub budget_left: Option<f64>,
    pub items_left: Option<u32>,
    pub timeout_left: Option<i32>,
}

pub(super) struct QuestSummaryExtrasInput<'a> {
    pub fields: &'a OrdMap<String, Value>,
    pub loc_map: Option<&'a Map<String, Value>>,
    pub tpl: Option<&'a QuestTemplateDef>,
    pub stage_idx: usize,
    pub target_place_id: Option<&'a str>,
    pub player_loc: Option<&'a str>,
    pub deadline_season: Option<i32>,
    pub abs_season: i64,
    pub db: &'a WorldDb,
}

#[must_use]
pub(super) fn extract_quest_summary_extras(
    input: &QuestSummaryExtrasInput<'_>,
) -> QuestSummaryExtras {
    let QuestSummaryExtrasInput {
        fields,
        loc_map,
        tpl,
        stage_idx,
        target_place_id,
        player_loc,
        deadline_season,
        abs_season,
        db,
    } = *input;
    let reward_lt = f64_from_map(fields, &["reward_stones", "reward_lt"]).or_else(|| {
        fields
            .get("budget")
            .and_then(|b| b.get("B"))
            .and_then(Value::as_f64)
    });
    let renown_bonus = f64_from_map(fields, &["renown_bonus", "renown"]);
    let sect_contrib_bonus = f64_from_map(
        fields,
        &["sect_contrib_bonus", "contrib_bonus", "contribution"],
    );
    let realm_index = fields
        .get("realm_index")
        .or_else(|| fields.get("realm"))
        .and_then(Value::as_i64)
        .map(|n| n as i32)
        .or_else(|| tpl.map(|t| t.realm_min as i32));
    let on_site = target_place_id.map(|tp| player_loc == Some(tp));
    let travel_seasons = estimate_travel_seasons(db, player_loc, target_place_id);
    let later_stages = build_later_stages(loc_map, fields.get("stages"), tpl, stage_idx);
    let chain_id = str_from_sources(loc_map, Some(fields), None, &["chain_id", "story_id"]);
    let last_event = str_from_sources(
        loc_map,
        Some(fields),
        None,
        &["last_event", "last_beat", "objective"],
    );
    let budget_left = f64_from_map(fields, &["budget_left"]).or(reward_lt);
    let items_left = fields
        .get("items_left")
        .and_then(Value::as_u64)
        .map(|n| n.min(u64::from(u32::MAX)) as u32);
    let timeout_left = fields
        .get("timeout_left")
        .and_then(Value::as_i64)
        .map(|n| n as i32)
        .or_else(|| deadline_season.map(|dl| (i64::from(dl) - abs_season).max(0) as i32));
    QuestSummaryExtras {
        reward_lt,
        renown_bonus,
        sect_contrib_bonus,
        realm_index,
        on_site,
        travel_seasons,
        later_stages,
        chain_id,
        last_event,
        budget_left,
        items_left,
        timeout_left,
    }
}

/// Enriched metadata extracted for one `QuestBoardSlotDto`.
pub(super) struct QuestBoardSlotExtras {
    pub deadline_season: Option<i32>,
    pub travel_seasons: Option<f64>,
    pub realm_index: Option<i32>,
    pub source_fact: Option<String>,
    pub stake_text: Option<String>,
    pub offer_text: Option<String>,
    pub adversary_name: Option<String>,
    pub stage1_detail: Option<String>,
    pub later_stages: Option<Vec<QuestStagePreviewDto>>,
    pub world_outcomes: Option<Vec<QuestWorldOutcomeDto>>,
    pub lasting_gain_notice: Option<String>,
    pub budget_breakdown: Option<QuestBudgetBreakdownDto>,
    pub renown_bonus: Option<f64>,
    pub sect_contrib_bonus: Option<f64>,
}

#[must_use]
pub(super) fn extract_board_slot_extras(
    slot_val: Option<&Value>,
    rec_fields: Option<&OrdMap<String, Value>>,
    loc_map: Option<&Map<String, Value>>,
    tpl: Option<&QuestTemplateDef>,
    board_place_id: Option<&str>,
    player_loc: Option<&str>,
    db: &WorldDb,
) -> QuestBoardSlotExtras {
    let get_val = |k: &str| -> Option<&Value> {
        loc_map
            .and_then(|m| m.get(k))
            .or_else(|| rec_fields.and_then(|m| m.get(k)))
            .or_else(|| slot_val.and_then(|v| v.get(k)))
    };
    let deadline_season = get_val("deadline_season")
        .or_else(|| get_val("deadline"))
        .or_else(|| get_val("expires_season"))
        .and_then(Value::as_i64)
        .map(|n| n as i32);
    let target_place = str_from_sources(
        loc_map,
        rec_fields,
        slot_val,
        &["target_place_id", "place_id"],
    );
    let dest = target_place.as_deref().or(board_place_id);
    let travel_seasons = estimate_travel_seasons(db, player_loc, dest);
    let realm_index = get_val("realm_index")
        .or_else(|| get_val("realm"))
        .and_then(Value::as_i64)
        .map(|n| n as i32)
        .or_else(|| tpl.map(|t| t.realm_min as i32));
    let source_fact = str_from_sources(
        loc_map,
        rec_fields,
        slot_val,
        &["source_fact", "source_fact_text", "fact_summary"],
    );
    let stake_text =
        str_from_sources(loc_map, rec_fields, slot_val, &["stake_text"]).or_else(|| {
            tpl.filter(|t| !t.stake_text.trim().is_empty())
                .map(|t| t.stake_text.clone())
        });
    let offer_text = str_from_sources(loc_map, rec_fields, slot_val, &["offer_text", "objective"])
        .or_else(|| {
            tpl.and_then(|t| t.offer_text.first())
                .filter(|s| !s.trim().is_empty())
                .cloned()
        });
    let adversary_name = str_from_sources(
        loc_map,
        rec_fields,
        slot_val,
        &["adversary_name", "target_name", "antagonist_name"],
    );
    let stage1_detail = str_from_sources(loc_map, rec_fields, slot_val, &["stage1_detail"])
        .or_else(|| {
            get_val("stages")
                .and_then(Value::as_array)
                .and_then(|a| a.first())
                .and_then(|s| s.get("objective").or_else(|| s.get("text")))
                .and_then(first_nonempty_str)
                .map(str::to_owned)
        })
        .or_else(|| {
            tpl.and_then(|t| t.stages.first())
                .map(|s| s.text.trim())
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        });
    let later_stages = build_later_stages(loc_map, get_val("stages"), tpl, 0);
    let world_outcomes = get_val("world_outcomes")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|item| {
                    let label = item.get("label").and_then(first_nonempty_str)?.to_owned();
                    let value = item.get("value").and_then(first_nonempty_str)?.to_owned();
                    let tone = item
                        .get("tone")
                        .and_then(first_nonempty_str)
                        .map(str::to_owned);
                    Some(QuestWorldOutcomeDto { label, value, tone })
                })
                .collect::<Vec<_>>()
        })
        .filter(|v| !v.is_empty());
    let lasting_gain_notice = str_from_sources(
        loc_map,
        rec_fields,
        slot_val,
        &["lasting_gain_notice", "boon_notice"],
    );
    let budget_breakdown = extract_budget_breakdown(get_val("budget"));
    let renown_bonus = rec_fields
        .and_then(|m| f64_from_map(m, &["renown_bonus", "renown"]))
        .or_else(|| slot_val.and_then(|v| f64_from_val(v, &["renown_bonus", "renown"])));
    let sect_contrib_bonus = rec_fields
        .and_then(|m| f64_from_map(m, &["sect_contrib_bonus", "contrib_bonus", "contribution"]))
        .or_else(|| {
            slot_val.and_then(|v| {
                f64_from_val(v, &["sect_contrib_bonus", "contrib_bonus", "contribution"])
            })
        });

    QuestBoardSlotExtras {
        deadline_season,
        travel_seasons,
        realm_index,
        source_fact,
        stake_text,
        offer_text,
        adversary_name,
        stage1_detail,
        later_stages,
        world_outcomes,
        lasting_gain_notice,
        budget_breakdown,
        renown_bonus,
        sect_contrib_bonus,
    }
}

/// Collects active narrative story chains from `WorldDb::event_stories` for the player.
#[must_use]
pub(super) fn collect_quest_stories(session: &SessionState, db: &WorldDb) -> Vec<QuestStoryDto> {
    let player_id = session.player_id.as_str();
    let abs_season = resolve_abs_season(session, db);
    let mut out = Vec::new();
    for (id, st) in db.event_store.stories.iter() {
        if !player_id.is_empty() && !st.root_id.is_empty() && st.root_id != player_id {
            continue;
        }
        let status_low = st.status.trim().to_ascii_lowercase();
        if matches!(status_low.as_str(), "ended" | "cancelled" | "aborted") {
            continue;
        }
        let timeout_left = if st.timeout_seasons > 0 {
            let due = st.started_season.saturating_add(st.timeout_seasons);
            Some((due - abs_season).max(0) as i32)
        } else {
            None
        };
        let target_place_id = st
            .scopes
            .get("place")
            .or_else(|| st.scopes.get("place_id"))
            .or_else(|| st.variables.get("place_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let budget_left = st
            .variables
            .get("budget_left")
            .or_else(|| st.extras.get("budget_left"))
            .and_then(Value::as_f64);
        let items_left = st
            .variables
            .get("items_left")
            .or_else(|| st.extras.get("items_left"))
            .and_then(Value::as_u64)
            .map(|n| n.min(u64::from(u32::MAX)) as u32);
        let last_event = st
            .extras
            .get("last_event")
            .or_else(|| st.variables.get("last_event"))
            .and_then(first_nonempty_str)
            .map(str::to_owned)
            .or_else(|| (!st.stage_fired.trim().is_empty()).then(|| st.stage_fired.clone()));
        out.push(QuestStoryDto {
            story_id: if st.story_id.is_empty() {
                id.clone()
            } else {
                st.story_id.clone()
            },
            title: if st.name.trim().is_empty() {
                id.clone()
            } else {
                st.name.clone()
            },
            status: (!st.status.trim().is_empty()).then(|| st.status.clone()),
            stage: (!st.stage.trim().is_empty()).then(|| st.stage.clone()),
            last_event,
            budget_left,
            items_left,
            timeout_left,
            target_place_id,
        });
    }
    out
}

/// Collects regional rumor leads from visible `WorldDb::quest_boards` and player `set_rumor_leads`.
#[must_use]
pub(super) fn collect_rumor_leads(
    session: &SessionState,
    db: &WorldDb,
    lang: Lang,
) -> Vec<QuestRumorLeadDto> {
    let mut out = Vec::new();
    let is_obs = session.playthrough_mode == "observer" || session.player_id.is_empty();
    for (bid, board) in db.quest_boards.iter() {
        let visible = parse_prefixed_id::<PlaceId>("l", bid)
            .and_then(|lid| db.places.get(lid))
            .is_none_or(|pl| is_place_visible(pl, Some(session), db, is_obs));
        if !visible {
            continue;
        }
        let bname = place_name(db, Some(bid));
        for (idx, lead) in board.rumor_leads.iter().enumerate() {
            let id = lead
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| format!("rumor:{bid}:{idx}"));
            let title = lead
                .get("title")
                .or_else(|| lead.get("name"))
                .and_then(first_nonempty_str)
                .unwrap_or(lang.pick("Rumor Lead", "Tin đồn", "传闻线索"))
                .to_owned();
            let place_id = lead
                .get("place_id")
                .or_else(|| lead.get("target_place_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| Some(bid.clone()));
            let region_name = lead
                .get("region_name")
                .and_then(first_nonempty_str)
                .map(str::to_owned)
                .or_else(|| bname.clone());
            let source = lead
                .get("source")
                .or_else(|| lead.get("kind"))
                .and_then(first_nonempty_str)
                .map(str::to_owned);
            let summary = lead
                .get("summary")
                .or_else(|| lead.get("text"))
                .or_else(|| lead.get("offer_text"))
                .and_then(first_nonempty_str)
                .map(str::to_owned);
            out.push(QuestRumorLeadDto {
                id,
                title,
                region_name,
                place_id,
                source,
                summary,
            });
        }
    }
    if let Some(player) = resolve_person_id(None, session, db).and_then(|pid| db.people.get(pid))
        && let Some(arr) = player
            .extras
            .get("set_rumor_leads")
            .and_then(Value::as_array)
    {
        for (idx, lead) in arr.iter().enumerate() {
            let title = lead
                .get("title")
                .or_else(|| lead.get("set_name"))
                .or_else(|| lead.get("set_id"))
                .and_then(first_nonempty_str)
                .unwrap_or(lang.pick("Relic Set Rumor", "Tin đồn bộ bảo vật", "套装传闻"))
                .to_owned();
            let place_id = lead
                .get("place_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let region_name = place_name(db, place_id.as_deref());
            out.push(QuestRumorLeadDto {
                id: format!("set_rumor:{idx}"),
                title,
                region_name,
                place_id,
                source: Some("relic_set".to_owned()),
                summary: lead
                    .get("summary")
                    .or_else(|| lead.get("hint"))
                    .and_then(first_nonempty_str)
                    .map(str::to_owned),
            });
        }
    }
    out
}

/// Resolves `(gain_total_w, gain_cap_w)` for the active player.
#[must_use]
pub(super) fn resolve_quest_gain_caps(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> (f64, f64) {
    let total_w = resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.quest_gain_total_w)
        .unwrap_or(0.0)
        .max(0.0);
    let cap_w = gd
        .and_then(|d| d.quest_rules.config.get("quest_gain_cap_w"))
        .and_then(sim_data::DataVal::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(48.0);
    (total_w, cap_w)
}
