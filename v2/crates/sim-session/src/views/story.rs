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
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or(qid)
                .to_owned(),
            status: rec
                .fields
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or("active")
                .to_owned(),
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
                .and_then(Value::as_i64)
                .map(|n| n as i32),
            objective: rec
                .fields
                .get("objective")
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
                reward_lt: slot
                    .get("reward_stones")
                    .or_else(|| slot.get("reward_lt"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0),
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

/// Builds live [`RelationshipsView`] centered on `person_id` honoring canonical `TieRecord`
/// fields (`soft.s`, `debt.s`, per-holder `feud`) and `TiesConfig` (`cap_ordinary`/`cap_notable`).
#[must_use]
pub fn build_relationships(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> RelationshipsView {
    let tcfg = sim_world::ties::TiesConfig::default();
    let Some(pid) = resolve_person_id(requested_person_id, session, db) else {
        return RelationshipsView {
            person_id: String::new(),
            pinned_count: 0,
            pinned_cap: tcfg.cap_ordinary as u32,
            soft_count: 0,
            soft_cap: tcfg.cap_notable as u32,
            ties: Vec::new(),
        };
    };
    let is_notable = sim_world::ties::notable(db, pid);
    let actor_cap = if is_notable {
        tcfg.cap_notable
    } else {
        tcfg.cap_ordinary
    } as u32;
    let clock_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .unwrap_or(1200);
    let clock_season = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("season"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let abs_season = clock_year * 4 + clock_season;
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
        let active_pin = tie.pin.as_ref().and_then(Value::as_object).and_then(|m| {
            m.iter()
                .find(|(_, v)| !matches!(v, Value::Bool(false) | Value::Null))
                .map(|(k, _)| k.clone())
        });
        let pinned = active_pin.is_some();
        if pinned {
            pinned_count = pinned_count.saturating_add(1);
        } else {
            soft_count = soft_count.saturating_add(1);
        }
        let has_feud = tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty());
        let label = active_pin
            .or_else(|| has_feud.then(|| "feud".to_owned()))
            .or_else(|| {
                tie.soft
                    .as_ref()
                    .and_then(|s| s.get("kind"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            })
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
        } else if has_feud || label_low == "enmity" {
            "enmity"
        } else {
            "soft"
        };
        let soft_strength = sim_world::ties::soft_s(&tcfg, tie, pid, abs_season) as f64;
        let soft_kind = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let affinity = if soft_kind == "enmity" {
            -soft_strength
        } else {
            soft_strength
        };
        let feud_score = if has_feud {
            let generation = tie
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|m| m.get(&self_id).or_else(|| m.values().next()))
                .and_then(|v| v.get("generation"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            tcfg.feud_weight.abs() * (1.0 + generation * 0.25)
        } else {
            0.0
        };
        let debt_lt = sim_world::ties::debt_s(&tcfg, tie, abs_season) as f64;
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
        pinned_cap: actor_cap,
        soft_count,
        soft_cap: actor_cap,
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
        .filter(|s| !s.is_empty() && s != "all")
        .map(|s| match s.as_str() {
            "terms" | "term" => "glossary".to_owned(),
            "realms" => "realm".to_owned(),
            "traits" => "trait".to_owned(),
            "arts" => "art".to_owned(),
            "effects" => "effect".to_owned(),
            "dao_do" | "dao_nodes" => "dao_node".to_owned(),
            "ways" | "dao_ways" => "dao_way".to_owned(),
            "items" => "item".to_owned(),
            "sects" => "sect".to_owned(),
            "formations" => "formation".to_owned(),
            "elements" => "element".to_owned(),
            "ties" => "tie".to_owned(),
            "guides" => "guide".to_owned(),
            _ => s,
        });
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
    let dao_nodes = data.dao_do_map.nodes.len();
    let dao_edges = data.dao_do_map.edges.len();
    let dao_ways_n = data.dao_ways.len();
    let dao_way_nodes: usize = data.dao_ways.iter().map(|(_, _, w)| w.nodes.len()).sum();
    let nodes_str = fmt_thousands(dao_nodes);
    let edges_str = fmt_thousands(dao_edges);
    let ways_str = fmt_thousands(dao_ways_n);
    let way_nodes_str = fmt_thousands(dao_way_nodes);

    for (_, _, g) in data.glossary.iter() {
        let title = match locale {
            "vi" if !g.vi.is_empty() => g.vi.as_str(),
            "zh_CN" | "zh" if !g.zh_cn.is_empty() => g.zh_cn.as_str(),
            _ if !g.en_rich_format.is_empty() => g.en_rich_format.as_str(),
            _ => g.en.as_str(),
        };
        let mut body = g
            .context_notes
            .replace("8,051-node", &format!("{nodes_str}-node"))
            .replace("8,051", &nodes_str);
        if g.id == "dao_do" && dao_nodes > 0 && !body.contains(&edges_str) {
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
        let title = if locale.starts_with("vi") && !tr.name_vi.is_empty() {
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
    for (_, _, way) in data.dao_ways.iter() {
        let body = format!("{} nodes · {} edges", way.nodes.len(), way.edges.len());
        if matches("dao_way", &way.name, &body) {
            entries.push(WikiEntryDto {
                slug: format!("dao_way/{}", way.id),
                category: "dao_way".to_owned(),
                title: way.name.clone(),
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
    for (_, _, h) in data.items_herbs.herbs.iter() {
        let title = &h.name;
        let body = format!(
            "Herb · {} · Rarity {} · {:.0}y",
            h.element, h.rarity, h.mature_years
        );
        if matches("item", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("herb/{}", h.id),
                category: "item".to_owned(),
                title: title.to_owned(),
                body_markup: body,
            });
        }
    }
    for (_, _, m) in data.items_materials.iter() {
        let title = &m.name;
        let body = format!("Material · {} · Rarity {}", m.element, m.rarity);
        if matches("item", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("material/{}", m.id),
                category: "item".to_owned(),
                title: title.to_owned(),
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
    for (_, fk, diag) in data.crafting_diagrams.diagrams.iter() {
        let title = if locale.starts_with("vi") && !diag.name_vi.is_empty() {
            &diag.name_vi
        } else if !diag.name.is_empty() {
            &diag.name
        } else {
            fk
        };
        let body = format!("Combat formation diagram: {fk} · Grade {}", diag.grade);
        if matches("formation", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("formation/{fk}"),
                category: "formation".to_owned(),
                title: title.to_owned(),
                body_markup: body,
            });
        }
    }
    for ek in ["kim", "moc", "thuy", "hoa", "tho"] {
        let title = match (ek, locale.starts_with("vi")) {
            ("kim", true) => "Kim",
            ("moc", true) => "Mộc",
            ("thuy", true) => "Thủy",
            ("hoa", true) => "Hỏa",
            ("tho", true) => "Thổ",
            ("kim", false) => "Metal",
            ("moc", false) => "Wood",
            ("thuy", false) => "Water",
            ("hoa", false) => "Fire",
            _ => "Earth",
        };
        let body = if locale.starts_with("vi") {
            "Ngũ hành linh căn căn bản."
        } else {
            "Foundational five-element spiritual root affinity."
        };
        if matches("element", title, body) {
            entries.push(WikiEntryDto {
                slug: format!("element/{ek}"),
                category: "element".to_owned(),
                title: title.to_owned(),
                body_markup: body.to_owned(),
            });
        }
    }
    for (tk, title_en, title_vi) in [
        ("dao_lu", "Dao Companion", "Đạo Lữ"),
        ("ket_nghia", "Sworn Sibling", "Kết Nghĩa"),
        ("su_do", "Master & Disciple", "Sư Đồ"),
        ("kin", "Blood Kin", "Thân Tộc"),
        ("companion", "Companion", "Đồng Hành"),
        ("feud", "Blood Feud", "Huyết Thù"),
    ] {
        let title = if locale.starts_with("vi") {
            title_vi
        } else {
            title_en
        };
        let body = format!("Relationship tie kind: {title}");
        if matches("tie", title, &body) {
            entries.push(WikiEntryDto {
                slug: format!("tie/{tk}"),
                category: "tie".to_owned(),
                title: title.to_owned(),
                body_markup: body,
            });
        }
    }
    for (gk, title, body) in [
        (
            "cultivation",
            "Cultivation Loop",
            "Pass seasons to gather qi, raise tu vi, temper your foundation, and attempt realm breakthroughs.",
        ),
        (
            "dao_do",
            "Dao Do Constellation",
            "Spend Dao points to link nodes across the constellation and unlock Way masteries.",
        ),
        (
            "quests",
            "Quests & Boards",
            "Check town and sect quest boards every four seasons, complete real objectives, and deliver before deadlines.",
        ),
        (
            "succession",
            "Lineage Succession",
            "After death in Continue mode, spend Karma to continue as an eligible heir with capped estate inheritance.",
        ),
    ] {
        if matches("guide", title, body) {
            entries.push(WikiEntryDto {
                slug: format!("guide/{gk}"),
                category: "guide".to_owned(),
                title: title.to_owned(),
                body_markup: body.to_owned(),
            });
        }
    }

    let total = len_u32(entries.len());
    // Never truncate when a category or search query is supplied; only cap raw unfiltered browsing.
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
