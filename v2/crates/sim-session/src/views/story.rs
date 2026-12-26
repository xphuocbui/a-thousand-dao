//! Live `QuestsState`, `NewsFeed`, `Relationships`, and `WikiIndex` builders.

#[path = "story_wiki.rs"]
mod story_wiki;

pub(crate) use story_wiki::interpolate_dao_do_glossary;
pub use story_wiki::{build_wiki_index, build_wiki_index_paged, wiki_category_counts};

use serde_json::Value;
use sim_api::{
    NewsRowDto, NewsView, QuestBoardSlotDto, QuestSummaryDto, QuestsView, RelationshipsView,
    TieRowDto,
};
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::{json_str, len_u32, resolve_abs_season, resolve_person_id};

/// Hydrates [`sim_world::ties::TiesConfig`] from `gd.npc_relationships` (`RC05-P1-51`).
#[must_use]
pub(crate) fn ties_config_from_gd(gd: Option<&GameData>) -> sim_world::ties::TiesConfig {
    let mut cfg = sim_world::ties::TiesConfig::default();
    let Some(data) = gd else {
        return cfg;
    };
    let c = &data.npc_relationships.config;
    let f = |k: &str, d: f64| c.get(k).and_then(DataVal::as_f64).unwrap_or(d);
    let i = |k: &str, d: i64| c.get(k).and_then(DataVal::as_i64).unwrap_or(d);
    let sub_f = |sec: &str, k: &str, d: f64| {
        c.get(sec)
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let sub_i = |sec: &str, k: &str, d: i64| {
        c.get(sec)
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_i64)
            .unwrap_or(d)
    };
    cfg.pin_kin = sub_f("pin", "kin", cfg.pin_kin);
    cfg.pin_su_do = sub_f("pin", "su_do", cfg.pin_su_do);
    cfg.pin_ket_nghia = sub_f("pin", "ket_nghia", cfg.pin_ket_nghia);
    cfg.pin_dao_lu = sub_f("pin", "dao_lu", cfg.pin_dao_lu);
    cfg.pin_companion = sub_f("pin", "companion", cfg.pin_companion);
    cfg.feud_weight = f("feud", cfg.feud_weight);
    cfg.soft_friend = sub_f("soft", "friend", cfg.soft_friend);
    cfg.soft_rival = sub_f("soft", "rival", cfg.soft_rival);
    cfg.soft_enmity = sub_f("soft", "enmity", cfg.soft_enmity);
    cfg.debt_debtor = sub_f("debt", "debtor", cfg.debt_debtor);
    cfg.debt_creditor = sub_f("debt", "creditor", cfg.debt_creditor);
    cfg.rate_friend = sub_i("rate", "friend", cfg.rate_friend);
    cfg.rate_rival = sub_i("rate", "rival", cfg.rate_rival);
    cfg.rate_enmity = sub_i("rate", "enmity", cfg.rate_enmity);
    cfg.rate_debt = sub_i("rate", "debt", cfg.rate_debt);
    cfg.cap_ordinary = i("cap_ordinary", cfg.cap_ordinary as i64).max(1) as usize;
    cfg.cap_notable = i("cap_notable", cfg.cap_notable as i64).max(1) as usize;
    cfg.soft_reserve_ordinary =
        sub_i("soft_reserve", "ordinary", cfg.soft_reserve_ordinary as i64).max(0) as usize;
    cfg.soft_reserve_notable =
        sub_i("soft_reserve", "notable", cfg.soft_reserve_notable as i64).max(0) as usize;
    cfg.met_notable_max = i("met_notable_max", cfg.met_notable_max as i64).max(0) as usize;
    cfg.feud_threshold = i("feud_threshold", cfg.feud_threshold);
    cfg.inherit_feud_max = i("inherit_feud_max", cfg.inherit_feud_max as i64).max(0) as usize;
    cfg.inherit_enmity = i("inherit_enmity", cfg.inherit_enmity);
    cfg.inherit_debt = f("inherit_debt", cfg.inherit_debt);
    cfg.mourner_max = i("mourner_max", cfg.mourner_max as i64).max(0) as usize;
    cfg.master_cult_pct = f("master_cult_pct", cfg.master_cult_pct);
    cfg.daolu_cult_pct = f("daolu_cult_pct", cfg.daolu_cult_pct);
    cfg.hook_slice_k = i("hook_slice_k", cfg.hook_slice_k as i64).max(1) as usize;
    cfg.rival_gap = f("rival_gap", cfg.rival_gap);
    cfg.rival_power_ratio = f("rival_power_ratio", cfg.rival_power_ratio);
    cfg.delta_betrayal_enmity = sub_i("delta", "betrayal_enmity", cfg.delta_betrayal_enmity);
    cfg.delta_repay_friend = sub_i("delta", "repay_friend", cfg.delta_repay_friend);
    cfg.delta_close_fight_rival = sub_i("delta", "close_fight_rival", cfg.delta_close_fight_rival);
    cfg
}

/// Builds live [`QuestsView`] backed by `WorldDb::quests` and `quest_boards`.
#[must_use]
pub fn build_quests_state(db: &WorldDb) -> QuestsView {
    let empty_session = SessionState::default();
    build_quests_state_for(&empty_session, db, None)
}

/// Builds player-scoped [`QuestsView`] exposing `"active" | "accepted" | "open" | "orphaned" |
/// "completed" | "failed" | "expired" | "abandoned"` quests and surfacing player-owned `"offered"`
/// quests in `board_offers` (`RC505-P0-25`).
#[must_use]
pub fn build_quests_state_for(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> QuestsView {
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
            let tpl = rec
                .fields
                .get("template_id")
                .and_then(Value::as_str)
                .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
            let title = rec
                .fields
                .get("title")
                .or_else(|| rec.fields.get("name"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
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
                    deadline_season: rec
                        .fields
                        .get("deadline_season")
                        .or_else(|| rec.fields.get("deadline"))
                        .and_then(Value::as_i64)
                        .map(|n| n as i32),
                    objective: rec
                        .fields
                        .get("objective")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    target_place_id,
                    target_province_id,
                    progress_pct,
                    total_stages,
                    current_stage_kind,
                },
            ))
        })
        .collect();
    quest_rows.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.quest_id.cmp(&b.1.quest_id)));
    let active_quests: Vec<QuestSummaryDto> = quest_rows.into_iter().map(|(_, q)| q).collect();

    let mut board_offers = Vec::new();
    // RC15-5C-35: resolve the player's location once for both offer loops.
    let player_loc = resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.location_id.as_deref());
    // Surface player-owned `"offered"` quests ("Ask for Work") into `board_offers` (`RC505-P0-25`).
    for (qid, rec) in db.quests.iter() {
        let status = rec.fields.get("status").and_then(Value::as_str);
        if status != Some("offered") || !belongs_to_player(rec) {
            continue;
        }
        let tpl = rec
            .fields
            .get("template_id")
            .and_then(Value::as_str)
            .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
        let title = rec
            .fields
            .get("title")
            .or_else(|| rec.fields.get("name"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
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
            .unwrap_or_else(|| "Personal Offer".to_owned());
        let is_local = match (offer_place_id, player_loc) {
            (Some(pl), Some(loc)) => loc == pl,
            (Some(_), None) => false,
            (None, _) => true,
        };
        board_offers.push(QuestBoardSlotDto {
            board_id,
            offer_id: qid.clone(),
            title,
            kind,
            reward_lt,
            board_name,
            is_local,
        });
    }
    for (bid, board) in db.quest_boards.iter() {
        let board_name = super::place_name(db, Some(bid)).unwrap_or_else(|| bid.clone());
        let is_local = player_loc.is_some_and(|loc| loc == bid.as_str());
        for (idx, slot) in board.slots.iter().enumerate() {
            let tpl = slot
                .get("template_id")
                .and_then(Value::as_str)
                .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
            let title = json_str(Some(slot), "name")
                .or_else(|| json_str(Some(slot), "title"))
                .or_else(|| tpl.map(|t| t.name.clone()).filter(|s| !s.is_empty()))
                .unwrap_or_else(|| "Commission".to_owned());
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
            board_offers.push(QuestBoardSlotDto {
                board_id: bid.clone(),
                offer_id: json_str(Some(slot), "id").unwrap_or_else(|| format!("{bid}:{idx}")),
                title,
                kind,
                reward_lt,
                board_name: board_name.clone(),
                is_local,
            });
        }
    }
    // IC-W15-M4-06: one row per `(board_id, offer_id)` (offered quests may also sit on a board).
    let mut seen_offers: std::collections::BTreeSet<(String, String)> =
        std::collections::BTreeSet::new();
    board_offers.retain(|o| seen_offers.insert((o.board_id.clone(), o.offer_id.clone())));

    QuestsView {
        active_quests,
        board_offers,
    }
}

/// Builds paginated [`NewsView`] backed by `WorldDb::events` in reverse chronological order.
#[must_use]
pub fn build_news_feed(category: Option<&str>, offset: u32, limit: u32, db: &WorldDb) -> NewsView {
    build_news_feed_localized(category, offset, limit, "en", db)
}

fn news_matches_category(cat: &str, filter: &str) -> bool {
    let low = cat.to_ascii_lowercase();
    match filter {
        "sects" | "sect" => {
            low.contains("sect")
                || low.contains("war")
                || low.contains("truce")
                || low.contains("pact")
                || low.contains("hegemon")
                || low.contains("ruin")
                || low.contains("vassal")
                || low.contains("diploma")
        }
        "cast" | "people" => {
            low.contains("duel")
                || low.contains("breakthrough")
                || low.contains("death")
                || low.contains("arc")
                || low.contains("marriage")
                || low.contains("disciple")
                || low.contains("tribulation")
                || low.contains("npc")
                || low.contains("cast")
        }
        "eras" | "era" | "calamity" => {
            low.contains("era")
                || low.contains("calamit")
                || low.contains("tide")
                || low.contains("incursion")
                || low.contains("compact")
                || low.contains("evergreen")
                || low.contains("world")
        }
        _ => low.contains(filter),
    }
}

/// Builds paginated localized [`NewsView`] selecting `ev.text_params[locale]` or `ev.data["text_*"]`,
/// filtering `sects`/`cast`/`eras` tabs BEFORE pagination (`RC05-P2-23`).
#[must_use]
pub fn build_news_feed_localized(
    category: Option<&str>,
    offset: u32,
    limit: u32,
    locale: &str,
    db: &WorldDb,
) -> NewsView {
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");

    let all_events: Vec<_> = db.events.iter().collect();
    let mut rows: Vec<NewsRowDto> = all_events
        .into_iter()
        .rev()
        .filter_map(|(_, ev)| {
            let cat = ev
                .kind
                .clone()
                .or_else(|| ev.event_type.clone())
                .unwrap_or_else(|| "world".to_owned());
            if let Some(ref filter) = cat_filter
                && !news_matches_category(&cat, filter)
            {
                return None;
            }
            let entity_ids: Vec<String> = ev
                .people
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect();
            let mut entity_labels = std::collections::BTreeMap::new();
            for eid in &entity_ids {
                if let Ok(pid) = eid.parse::<PersonId>()
                    && let Some(p) = db.people.get(pid)
                {
                    entity_labels.insert(eid.clone(), p.name.clone());
                } else if let Some(sn) = super::sect_name(db, Some(eid)) {
                    entity_labels.insert(eid.clone(), sn);
                } else if let Some(pn) = super::place_name(db, Some(eid)) {
                    entity_labels.insert(eid.clone(), pn);
                }
            }
            let text_markup = localized_event_text(ev, locale);
            Some(NewsRowDto {
                id: ev.id.clone(),
                year: ev.year as i32,
                season: ev.season.max(0) as u32,
                category: cat,
                text_markup,
                entity_ids,
                entity_labels,
            })
        })
        .collect();

    let total = len_u32(rows.len());
    let applied_limit = limit.clamp(1, 500);
    rows = rows
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .collect();

    NewsView {
        category: category.map(str::to_owned),
        offset,
        limit: applied_limit,
        total,
        rows,
    }
}

/// Resolves localized headline/body text from `ev.text_params`, falling back to `ev.data["text_*"]`
/// and finally `ev.text`. Shared with `observer_god.rs::build_observer_dashboard`.
#[must_use]
pub(crate) fn localized_event_text(ev: &sim_data::EventRecord, locale: &str) -> String {
    let keys: &[&str] = if locale.starts_with("vi") {
        &["vi", locale]
    } else if locale.starts_with("zh") {
        &["zh_CN", "zh", locale]
    } else {
        &["en", locale]
    };
    if let Some(tp) = ev.text_params.as_ref() {
        for key in keys {
            if let Some(s) = tp
                .get(*key)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return s.to_owned();
            }
        }
    }
    if let Some(data) = ev.data.as_ref() {
        let data_keys: &[&str] = if locale.starts_with("vi") {
            &["text_vi", "text_en"]
        } else if locale.starts_with("zh") {
            &["text_zh_CN", "text_zh", "text_en", "text_vi"]
        } else {
            &["text_en", "text_vi"]
        };
        for dk in data_keys {
            if let Some(s) = data
                .get(*dk)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return s.to_owned();
            }
        }
    }
    if let Some(tp) = ev.text_params.as_ref() {
        for fallback in ["en", "vi"] {
            if let Some(s) = tp
                .get(fallback)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return s.to_owned();
            }
        }
    }
    ev.text.clone()
}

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
        // IC-W15-M4-06: a pair may hold at most one exclusive pin (`dao_lu`/`su_do`/`ket_nghia`).
        let exclusive_pins = tie.pin.as_ref().and_then(Value::as_object).map_or(0, |m| {
            ["dao_lu", "su_do", "ket_nghia"]
                .iter()
                .filter(|k| m.get(**k).is_some_and(super::is_pin_entry_active))
                .count()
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
        });
    }
    // Unpinned ties conflict once every pin slot is taken (`IC-W15-M4-06`).
    if pinned_count >= actor_cap {
        for row in ties.iter_mut().filter(|r| !r.pinned) {
            row.has_conflicting_pin = true;
        }
    }
    let soft_cap = sim_world::ties::soft_limit(&tcfg, db, pid) as u32;

    RelationshipsView {
        person_id: self_id,
        pinned_count,
        pinned_cap: actor_cap,
        soft_count,
        soft_cap,
        ties,
        person_name,
    }
}
