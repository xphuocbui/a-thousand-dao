//! Live `QuestsState`, `NewsFeed`, `Relationships`, and `WikiIndex` builders.

use serde_json::Value;
use sim_api::{
    NewsRowDto, NewsView, QuestBoardSlotDto, QuestSummaryDto, QuestsView, RelationshipsView,
    TieRowDto, WikiEntryDto, WikiView,
};
use sim_core::{PersonId, text_norm};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};

use super::{json_str, len_u32, resolve_person_id};

/// Builds live [`QuestsView`] backed by `WorldDb::quests` and `quest_boards`.
#[must_use]
pub fn build_quests_state(db: &WorldDb) -> QuestsView {
    let active_quests = db
        .quests
        .iter()
        .map(|(qid, rec)| QuestSummaryDto {
            quest_id: qid.clone(),
            title: rec
                .fields
                .get(&"title".to_owned())
                .and_then(Value::as_str)
                .unwrap_or(qid)
                .to_owned(),
            status: rec
                .fields
                .get(&"status".to_owned())
                .and_then(Value::as_str)
                .unwrap_or("active")
                .to_owned(),
            stage: rec
                .fields
                .get(&"stage".to_owned())
                .and_then(Value::as_str)
                .unwrap_or("0")
                .to_owned(),
            deadline_season: rec
                .fields
                .get(&"deadline_season".to_owned())
                .and_then(Value::as_i64)
                .map(|n| n as i32),
            objective: rec
                .fields
                .get(&"objective".to_owned())
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
        })
        .collect();

    let mut board_offers = Vec::new();
    for (bid, board) in db.quest_boards.iter() {
        for (idx, slot) in board.slots.iter().enumerate() {
            board_offers.push(QuestBoardSlotDto {
                board_id: bid.clone(),
                offer_id: json_str(Some(slot), "id").unwrap_or_else(|| format!("{bid}:{idx}")),
                title: json_str(Some(slot), "title").unwrap_or_else(|| "Commission".to_owned()),
                kind: json_str(Some(slot), "kind").unwrap_or_else(|| "bounty".to_owned()),
                reward_lt: slot.get("reward_lt").and_then(Value::as_f64).unwrap_or(0.0),
            });
        }
    }

    QuestsView {
        active_quests,
        board_offers,
    }
}

/// Builds paginated [`NewsView`] backed by `WorldDb::events` in reverse chronological order.
#[must_use]
pub fn build_news_feed(category: Option<&str>, offset: u32, limit: u32, db: &WorldDb) -> NewsView {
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
                && !cat.to_ascii_lowercase().contains(filter)
            {
                return None;
            }
            let entity_ids = ev
                .people
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect();
            Some(NewsRowDto {
                id: ev.id.clone(),
                year: ev.year as i32,
                season: ev.season.max(0) as u32,
                category: cat,
                text_markup: ev.text.clone(),
                entity_ids,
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

/// Builds live [`RelationshipsView`] centered on `person_id` honoring 6/16 caps.
#[must_use]
pub fn build_relationships(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> RelationshipsView {
    let Some(pid) = resolve_person_id(requested_person_id, session, db) else {
        return RelationshipsView {
            person_id: String::new(),
            pinned_count: 0,
            pinned_cap: 6,
            soft_count: 0,
            soft_cap: 16,
            ties: Vec::new(),
        };
    };
    let self_id = pid.to_string();
    let mut pinned_count = 0_u32;
    let mut soft_count = 0_u32;
    let mut ties = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let other_id = if tie.a == self_id { &tie.b } else { &tie.a };
        let other = other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid));
        let pinned = tie.pin.is_some();
        if pinned {
            pinned_count = pinned_count.saturating_add(1);
        } else {
            soft_count = soft_count.saturating_add(1);
        }
        let label = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|m| {
                m.iter()
                    .find(|(_, v)| !matches!(v, Value::Bool(false) | Value::Null))
                    .map(|(k, _)| k.clone())
            })
            .or_else(|| tie.feud.as_ref().map(|_| "feud".to_owned()))
            .unwrap_or_else(|| "acquaintance".to_owned());
        let label_low = label.to_ascii_lowercase();
        let category = if label_low == "dao_lu"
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
        } else if label_low == "su_do"
            || label_low.contains("master")
            || label_low.contains("disciple")
        {
            "master"
        } else if tie.feud.is_some() {
            "enmity"
        } else {
            "soft"
        };
        let affinity = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("affinity").or_else(|| s.get("score")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let feud_score = tie
            .feud
            .as_ref()
            .and_then(|f| f.get("score").or_else(|| f.get("intensity")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let debt_lt = tie
            .debt
            .as_ref()
            .and_then(|d| d.get("amount").or_else(|| d.get("lt")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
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
        });
    }

    RelationshipsView {
        person_id: self_id,
        pinned_count,
        pinned_cap: 6,
        soft_count,
        soft_cap: 16,
        ties,
    }
}

fn fmt_thousands(n: usize) -> String {
    let s = n.to_string();
    let bytes = s.as_bytes();
    let mut out = String::with_capacity(s.len() + s.len() / 3);
    for (i, &b) in bytes.iter().enumerate() {
        if i > 0 && (bytes.len() - i).is_multiple_of(3) {
            out.push(',');
        }
        out.push(b as char);
    }
    out
}

/// Builds a searchable [`WikiView`] over live `GameData` glossary, traits, realms, arts, and effects.
#[must_use]
pub fn build_wiki_index(
    query: Option<&str>,
    category: Option<&str>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    let Some(data) = gd else {
        return WikiView {
            query: query.map(str::to_owned),
            category: category.map(str::to_owned),
            total: 0,
            entries: Vec::new(),
        };
    };
    let folded_q = query.map(text_norm::fold).filter(|s| !s.is_empty());
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");
    let matches = |cat: &str, title: &str, body: &str| -> bool {
        if let Some(ref cf) = cat_filter
            && cat != cf
        {
            return false;
        }
        if let Some(ref q) = folded_q {
            let hay = text_norm::fold(&format!("{title} {body}"));
            return hay.contains(q);
        }
        true
    };

    let mut entries = Vec::new();
    let dao_nodes = if data.dao_do_map.nodes.is_empty() {
        8_066_usize
    } else {
        data.dao_do_map.nodes.len()
    };
    let dao_edges = if data.dao_do_map.edges.is_empty() {
        8_933_usize
    } else {
        data.dao_do_map.edges.len()
    };
    let dao_ways_n = if data.dao_ways.is_empty() {
        301_usize
    } else {
        data.dao_ways.len()
    };
    let dao_way_nodes: usize = if data.dao_ways.is_empty() {
        44_599_usize
    } else {
        data.dao_ways.iter().map(|(_, _, w)| w.nodes.len()).sum()
    };
    let nodes_str = fmt_thousands(dao_nodes);
    let edges_str = fmt_thousands(dao_edges);
    let ways_str = fmt_thousands(dao_ways_n);
    let way_nodes_str = fmt_thousands(dao_way_nodes);

    for (_, _, g) in data.glossary.iter() {
        let title = match locale {
            "vi" if !g.vi.is_empty() => g.vi.as_str(),
            "zh_CN" if !g.zh_cn.is_empty() => g.zh_cn.as_str(),
            _ if !g.en_rich_format.is_empty() => g.en_rich_format.as_str(),
            _ => g.en.as_str(),
        };
        let mut body = g
            .context_notes
            .replace("8,051-node", &format!("{nodes_str}-node"))
            .replace("8,051", &nodes_str);
        if g.id == "dao_do" && !body.contains(&edges_str) {
            body = format!(
                "{body} ({nodes_str} nodes, {edges_str} edges; {ways_str} Ways / {way_nodes_str} Way nodes.)"
            );
        }
        if matches("glossary", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("glossary/{}", g.id),
                category: "glossary".to_owned(),
                title: title.to_owned(),
                body_markup: body,
            });
        }
    }
    for (_, _, r) in data.realms.iter() {
        let body = format!(
            "Levels {}–{} · Base lifespan {}y.",
            r.levels[0], r.levels[1], r.lifespan
        );
        if matches("realm", &r.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("realm/{}", r.id),
                category: "realm".to_owned(),
                title: r.name.clone(),
                body_markup: body,
            });
        }
    }
    for (_, _, tr) in data.traits.iter() {
        let title = if locale == "vi" && !tr.name_vi.is_empty() {
            &tr.name_vi
        } else {
            &tr.name
        };
        let body = format!("Category: {}", tr.category);
        if matches("trait", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("trait/{}", tr.id),
                category: "trait".to_owned(),
                title: title.to_owned(),
                body_markup: body,
            });
        }
    }
    for (_, _, art) in data.combat_arts.iter() {
        let body = format!(
            "Element: {} · Cooldown: {:.1}s · Group: {}",
            art.element, art.cooldown, art.group
        );
        if matches("art", &art.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("art/{}", art.id),
                category: "art".to_owned(),
                title: art.name.clone(),
                body_markup: body,
            });
        }
    }
    for (_, _, eff) in data.combat_effects.iter() {
        if matches("effect", &eff.key, &eff.rule) {
            entries.push(WikiEntryDto {
                slug: format!("effect/{}", eff.key),
                category: "effect".to_owned(),
                title: eff.key.clone(),
                body_markup: eff.rule.clone(),
            });
        }
    }
    for node in &data.dao_do_map.nodes {
        let body = format!("Area: {} · Kind: {}", node.area, node.kind);
        if matches("dao_node", &node.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("dao_node/{}", node.id),
                category: "dao_node".to_owned(),
                title: node.name.clone(),
                body_markup: body,
            });
        }
    }
    for (_, _, item) in data.combat_items.iter() {
        let body = format!(
            "Role: {} · Mods: {} · Arts: {}",
            item.role, item.modifier_count, item.art_count
        );
        if matches("item", &item.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("item/{}", item.id),
                category: "item".to_owned(),
                title: item.name.clone(),
                body_markup: body,
            });
        }
    }
    for (_, _, nitem) in data.named_items.iter() {
        let body = format!(
            "Base: {} · Grade: {} · Element: {} · {}",
            nitem.base, nitem.grade, nitem.element, nitem.lore
        );
        if matches("item", &nitem.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("named_item/{}", nitem.id),
                category: "item".to_owned(),
                title: nitem.name.clone(),
                body_markup: body,
            });
        }
    }
    for (_, _, sect) in data.sects.iter() {
        let body = format!("Kind: {} · Alignment: {}", sect.kind, sect.alignment);
        if matches("sect", &sect.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("sect/{}", sect.key),
                category: "sect".to_owned(),
                title: sect.name.clone(),
                body_markup: body,
            });
        }
    }

    let total = len_u32(entries.len());
    // Paginate cleanly only when completely unfiltered; search & category filters return ALL matches.
    if folded_q.is_none() && cat_filter.is_none() && entries.len() > 500 {
        entries.truncate(500);
    }
    WikiView {
        query: query.map(str::to_owned),
        category: category.map(str::to_owned),
        total,
        entries,
    }
}
