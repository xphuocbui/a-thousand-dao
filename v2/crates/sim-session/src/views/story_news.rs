//! Paginated localized `NewsView` builder split from `views/story.rs` (`<= 780` LOC,
//! `RC16-5C-22` hidden-chronicle secrecy filter, `RC16-5C-26` `"personal"`/`"chronicles"` tabs,
//! `T-084` significance filtering, reverse scan & single-RPC `category_counts`).

#[path = "story_news_filter.rs"]
mod story_news_filter;
#[path = "story_news_l10n.rs"]
mod story_news_l10n;

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_story::NewsRowMetaDto;
use sim_api::{NewsRowDto, NewsView};
use sim_core::{OrdMap, PersonId, text_norm};
use sim_data::GameData;
use sim_state::WorldDb;

use self::story_news_filter::{
    classify_event_flags, flags_match_filter, is_personal_event, resolve_news_category,
};
pub(crate) use self::story_news_filter::{
    event_importance_tier, is_hidden_chronicle, is_significant_news,
};
use super::super::{len_u32, resolve_portrait_path_with_data};

/// Full query parameters for [`build_news_feed_query`] (`T-084`).
#[derive(Debug, Clone, Default)]
pub struct NewsFeedQuery<'a> {
    pub category: Option<&'a str>,
    pub offset: u32,
    pub limit: u32,
    pub locale: &'a str,
    pub player_id: Option<&'a str>,
    pub query: Option<&'a str>,
    pub major_only: bool,
    pub watched_only: bool,
    pub watched_targets: Option<&'a OrdMap<String, String>>,
    /// Immutable Turn-1 worldgen news floor ID from `SessionState.frontend` (`RC-W5AR6-03`).
    pub worldgen_news_floor_id: Option<&'a str>,
    /// Explicit UI read cursor from `SessionState.frontend` (`RC-W5AR6-03`).
    pub last_seen_news_id: Option<&'a str>,
}

fn build_news_row_meta(
    ev: &sim_data::EventRecord,
    entity_ids: &[String],
    importance_tier: u8,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> NewsRowMetaDto {
    let data = ev.data.as_ref();
    let str_key = |keys: &[&str]| -> Option<String> {
        let d = data?;
        keys.iter()
            .find_map(|&k| d.get(k).and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let headline = str_key(&["headline", "title", "name"]);
    let tier = str_key(&["tier", "chronicle_tier"]).or_else(|| {
        data.and_then(|d| {
            (d.get("uncovered").and_then(Value::as_bool) == Some(true))
                .then(|| "chronicle".to_owned())
        })
    });
    let status = str_key(&["status", "state"]).or_else(|| {
        data.and_then(|d| {
            (d.get("uncovered").and_then(Value::as_bool) == Some(true))
                .then(|| "uncovered".to_owned())
        })
    });
    let consequence = str_key(&["consequence", "aftermath", "outcome", "effect_summary"]);
    let portrait_path = str_key(&["portrait_path"]).or_else(|| {
        entity_ids.iter().find_map(|eid| {
            let pid = eid.parse::<PersonId>().ok()?;
            let person = db.people.get(pid)?;
            resolve_portrait_path_with_data(person, db, gd)
        })
    });
    NewsRowMetaDto {
        headline,
        tier,
        status,
        consequence,
        portrait_path,
        importance_tier: Some(importance_tier),
    }
}

/// Builds paginated [`NewsView`] backed by `WorldDb::events` in reverse chronological order.
#[must_use]
pub fn build_news_feed(category: Option<&str>, offset: u32, limit: u32, db: &WorldDb) -> NewsView {
    build_news_feed_for(category, offset, limit, "en", None, db)
}

/// Builds paginated localized [`NewsView`] selecting `ev.text_params[locale]` or `ev.data["text_*"]`,
/// filtering hidden chronicles and category tabs BEFORE pagination (`RC05-P2-23`, `RC16-5C-22`).
#[must_use]
pub fn build_news_feed_localized(
    category: Option<&str>,
    offset: u32,
    limit: u32,
    locale: &str,
    db: &WorldDb,
) -> NewsView {
    build_news_feed_for(category, offset, limit, locale, None, db)
}

/// Builds paginated localized [`NewsView`] with active `player_id` for the `"personal"` tab
/// (`RC16-5C-22`, `RC16-5C-26`).
#[must_use]
pub fn build_news_feed_for(
    category: Option<&str>,
    offset: u32,
    limit: u32,
    locale: &str,
    player_id: Option<&str>,
    db: &WorldDb,
) -> NewsView {
    build_news_feed_for_data(category, offset, limit, locale, player_id, db, None)
}

/// Builds paginated localized [`NewsView`] with `GameData` Tier-2 `l10n_domain` and expanded
/// hydrated `text_key` template resolution (`RC18-5C-03`, `IC-W18-M3-06`).
#[must_use]
pub fn build_news_feed_for_data(
    category: Option<&str>,
    offset: u32,
    limit: u32,
    locale: &str,
    player_id: Option<&str>,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> NewsView {
    build_news_feed_query(
        &NewsFeedQuery {
            category,
            offset,
            limit,
            locale,
            player_id,
            query: None,
            major_only: false,
            watched_only: false,
            watched_targets: None,
            worldgen_news_floor_id: None,
            last_seen_news_id: None,
        },
        db,
        gd,
    )
}

fn event_might_have_text(ev: &sim_data::EventRecord) -> bool {
    if !ev.text.trim().is_empty()
        || ev.text_key.is_some()
        || ev.text_params.as_ref().is_some_and(|m| !m.is_empty())
        || ev.event_type.as_deref() == Some("sect_treaty_signed")
        || ev.kind.as_deref() == Some("sect_treaty_signed")
    {
        return true;
    }
    ev.data.as_ref().is_some_and(|d| {
        d.get("text_key").is_some()
            || d.get("text_en").is_some()
            || d.get("text_vi").is_some()
            || d.get("text_zh").is_some()
            || d.get("text_zh_CN").is_some()
            || d.get("l10n_id").is_some()
            || d.get("narration").is_some()
            || d.get("prose").is_some()
    })
}

fn collect_entity_ids_and_labels(
    ev: &sim_data::EventRecord,
    db: &WorldDb,
) -> (Vec<String>, BTreeMap<String, String>) {
    let entity_ids: Vec<String> = ev
        .people
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_owned)
        .collect();
    let mut entity_labels = BTreeMap::new();
    for eid in &entity_ids {
        if let Ok(pid) = eid.parse::<PersonId>()
            && let Some(p) = db.people.get(pid)
        {
            entity_labels.insert(eid.clone(), p.name.clone());
        } else if let Some(sn) = super::super::sect_name(db, Some(eid)) {
            entity_labels.insert(eid.clone(), sn);
        } else if let Some(pn) = super::super::place_name(db, Some(eid)) {
            entity_labels.insert(eid.clone(), pn);
        }
    }
    (entity_ids, entity_labels)
}

/// Builds paginated localized [`NewsView`] with single-RPC `category_counts`, non-personal
/// `ev.news == true` significance gating, real `"world"` / `"major"` / `"watched"` filters,
/// server-side search, and post-slice DTO materialization (`T-084`).
#[must_use]
pub fn build_news_feed_query(
    params: &NewsFeedQuery<'_>,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> NewsView {
    let cat_filter = params
        .category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");
    let clean_pid = params.player_id.map(str::trim).filter(|s| !s.is_empty());
    let folded_query = params
        .query
        .map(|q| text_norm::fold(q.trim()))
        .unwrap_or_default();
    let locale = if params.locale.trim().is_empty() {
        "en"
    } else {
        params.locale
    };

    let last_seen_id = params
        .last_seen_news_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            db.world
                .w_meta
                .as_ref()
                .and_then(|m| m.get("last_seen_news_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.trim().is_empty())
        })
        .or_else(|| {
            db.world
                .w_observer_state
                .as_ref()
                .and_then(|m| m.get("last_seen_news_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.trim().is_empty())
        });
    let floor_id = params
        .worldgen_news_floor_id
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let start_year = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("start_year"))
        .and_then(Value::as_i64);
    let clock_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64);
    let clock_season = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("season_i").or_else(|| c.get("season")))
        .and_then(Value::as_i64)
        .map(|s| s.rem_euclid(4));

    let mut counts: BTreeMap<String, u32> = [
        ("all", 0),
        ("world", 0),
        ("sects", 0),
        ("cast", 0),
        ("personal", 0),
        ("chronicles", 0),
        ("divine", 0),
        ("major", 0),
        ("watched", 0),
        ("eras", 0),
    ]
    .into_iter()
    .map(|(k, v)| (k.to_owned(), v))
    .collect();
    let bump = |map: &mut BTreeMap<String, u32>, key: &str| {
        if let Some(slot) = map.get_mut(key) {
            *slot = slot.saturating_add(1);
        }
    };

    let mut unread_ids: Vec<String> = Vec::new();
    let mut hit_seen = false;
    let mut hit_floor = false;
    struct Candidate<'a> {
        ev: &'a sim_data::EventRecord,
        cat: String,
        tier: u8,
        pre_text: Option<String>,
        pre_entities: Option<(Vec<String>, BTreeMap<String, String>)>,
    }
    let mut matched: Vec<Candidate<'_>> = Vec::new();

    for (_, ev) in db.events.iter().rev() {
        // Flip watermarks before any category/major/watched filter can skip them (`RC-W4R2-05`).
        if !hit_seen && last_seen_id.is_some_and(|seen| ev.id == seen) {
            hit_seen = true;
        }
        if !hit_floor && floor_id.is_some_and(|fl| ev.id == fl) {
            hit_floor = true;
        }
        if is_hidden_chronicle(ev) || !event_might_have_text(ev) {
            continue;
        }
        let cat = resolve_news_category(ev);
        let low = cat.to_ascii_lowercase();
        let personal = is_personal_event(ev, &low, clean_pid);
        if !personal && !is_significant_news(ev, Some(db)) {
            continue;
        }
        let flags = classify_event_flags(ev, &cat, clean_pid, params.watched_targets, db);

        let mut pre_text = None;
        let mut pre_entities = None;
        if !folded_query.is_empty() {
            let text_markup = localized_event_text_with_context(ev, locale, gd, Some(db));
            if text_markup.trim().is_empty() {
                continue;
            }
            let (entity_ids, entity_labels) = collect_entity_ids_and_labels(ev, db);
            let headline = ev
                .data
                .as_ref()
                .and_then(|d| d.get("headline").or_else(|| d.get("title")))
                .and_then(Value::as_str)
                .unwrap_or("");
            let hit = text_norm::fold(&text_markup).contains(&folded_query)
                || text_norm::fold(headline).contains(&folded_query)
                || text_norm::fold(&cat).contains(&folded_query)
                || entity_ids
                    .iter()
                    .any(|e| text_norm::fold(e).contains(&folded_query))
                || entity_labels
                    .values()
                    .any(|lbl| text_norm::fold(lbl).contains(&folded_query));
            if !hit {
                continue;
            }
            pre_text = Some(text_markup);
            pre_entities = Some((entity_ids, entity_labels));
        } else if ev.text.trim().is_empty() {
            let text_markup = localized_event_text_with_context(ev, locale, gd, Some(db));
            if text_markup.trim().is_empty() {
                continue;
            }
            pre_text = Some(text_markup);
        }

        // Single-RPC category counts over all eligible (and search-matching) news events.
        bump(&mut counts, "all");
        if flags.world {
            bump(&mut counts, "world");
        }
        if flags.sects {
            bump(&mut counts, "sects");
        }
        if flags.cast {
            bump(&mut counts, "cast");
        }
        if flags.personal {
            bump(&mut counts, "personal");
        }
        if flags.chronicles {
            bump(&mut counts, "chronicles");
        }
        if flags.divine {
            bump(&mut counts, "divine");
        }
        if flags.major {
            bump(&mut counts, "major");
        }
        if flags.watched {
            bump(&mut counts, "watched");
        }
        if flags.eras {
            bump(&mut counts, "eras");
        }

        if let Some(ref filter) = cat_filter
            && !flags_match_filter(&flags, &cat, filter)
        {
            continue;
        }
        if params.major_only && !flags.major {
            continue;
        }
        if params.watched_only && !flags.watched {
            continue;
        }

        let is_unread = if last_seen_id.is_some() {
            !hit_seen && !hit_floor
        } else if hit_floor {
            false
        } else if ev
            .data
            .as_ref()
            .and_then(|d| d.get("unread"))
            .and_then(Value::as_bool)
            == Some(true)
        {
            true
        } else if floor_id.is_some() {
            // Exact Turn-1 floor known: post-floor Turn-1 events ARE unread, and Turn 2+ rolls
            // cleanly per season without permanently freezing unread state (`RC-W5AR6-03`).
            clock_year.is_some_and(|cy| ev.year == cy)
                && clock_season.is_none_or(|cs| ev.season.rem_euclid(4) == cs)
        } else if clock_year.is_some() && clock_year == start_year && clock_season == Some(0) {
            // Legacy/standalone fallback when no floor is tracked: suppress Turn-1 spam.
            false
        } else {
            clock_year.is_some_and(|cy| ev.year == cy)
                && clock_season.is_none_or(|cs| ev.season.rem_euclid(4) == cs)
        };
        if is_unread && unread_ids.len() < 128 {
            unread_ids.push(ev.id.clone());
        }

        matched.push(Candidate {
            ev,
            cat,
            tier: flags.tier,
            pre_text,
            pre_entities,
        });
    }

    let total = len_u32(matched.len());
    let applied_limit = params.limit.clamp(1, 500);
    let mut rows = Vec::with_capacity(applied_limit.min(total) as usize);
    let mut row_meta = BTreeMap::new();
    for cand in matched
        .into_iter()
        .skip(params.offset as usize)
        .take(applied_limit as usize)
    {
        let text_markup = cand
            .pre_text
            .unwrap_or_else(|| localized_event_text_with_context(cand.ev, locale, gd, Some(db)));
        let (entity_ids, entity_labels) = cand
            .pre_entities
            .unwrap_or_else(|| collect_entity_ids_and_labels(cand.ev, db));
        let meta = build_news_row_meta(cand.ev, &entity_ids, cand.tier, db, gd);
        row_meta.insert(cand.ev.id.clone(), meta);
        rows.push(NewsRowDto {
            id: cand.ev.id.clone(),
            year: cand.ev.year as i32,
            season: cand.ev.season.max(0) as u32,
            category: cand.cat,
            text_markup,
            entity_ids,
            entity_labels,
        });
    }

    NewsView {
        category: params.category.map(str::to_owned),
        offset: params.offset,
        limit: applied_limit,
        total,
        rows,
        unread_ids: Some(unread_ids),
        row_meta: Some(row_meta),
        category_counts: Some(counts),
    }
}

/// Backwards-compatible wrapper resolving localized event text without `GameData`.
#[must_use]
pub fn localized_event_text(ev: &sim_data::EventRecord, locale: &str) -> String {
    localized_event_text_with_gd(ev, locale, None)
}

/// Resolves localized headline/body text with optional `GameData` Tier-2 l10n overlays (`RC18-5C-03`).
#[must_use]
pub fn localized_event_text_with_gd(
    ev: &sim_data::EventRecord,
    locale: &str,
    gd: Option<&GameData>,
) -> String {
    localized_event_text_with_context(ev, locale, gd, None)
}

/// Resolves localized headline/body text with optional `GameData` and `WorldDb` entity lookup.
#[must_use]
pub(crate) fn localized_event_text_with_context(
    ev: &sim_data::EventRecord,
    locale: &str,
    gd: Option<&GameData>,
    db: Option<&WorldDb>,
) -> String {
    story_news_l10n::localized_event_text_with_context(ev, locale, gd, db)
}

pub(super) fn format_sect_treaty_signed(
    ev: &sim_data::EventRecord,
    lang: super::super::Lang,
    db: Option<&WorldDb>,
) -> Option<String> {
    let sects = ev
        .data
        .as_ref()
        .and_then(|d| d.get("sects"))
        .and_then(Value::as_array)
        .filter(|a| !a.is_empty())
        .unwrap_or(&ev.people);
    let resolve = |raw: Option<&str>| -> String {
        let Some(s) = raw.map(str::trim).filter(|s| !s.is_empty()) else {
            return String::new();
        };
        db.and_then(|wdb| super::super::sect_name(wdb, Some(s)))
            .unwrap_or_else(|| s.to_owned())
    };
    let s1 = resolve(sects.first().and_then(Value::as_str));
    let s2 = resolve(sects.get(1).and_then(Value::as_str));
    if s1.is_empty() {
        return None;
    }
    let kind_raw = ev
        .data
        .as_ref()
        .and_then(|d| d.get("treaty_kind").or_else(|| d.get("outcome")))
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim();
    let kind_lbl = match kind_raw {
        "pact" => lang.pick("a pact", "hiệp ước", "盟约"),
        "truce" => lang.pick("a truce", "hòa ước", "停战协议"),
        "trade" => lang.pick("a trade accord", "thương ước", "商贸协定"),
        "alliance" => lang.pick("an alliance", "minh ước", "同盟条约"),
        "vassal" => lang.pick("a vassalage treaty", "chư hầu ước", "附庸条约"),
        "non_aggression" => lang.pick("a non-aggression pact", "ước bất xâm phạm", "互不侵犯条约"),
        _ => lang.pick("a treaty", "hiệp ước", "条约"),
    };
    Some(match lang {
        super::super::Lang::Vi if !s2.is_empty() => format!("{s1} và {s2} ký kết {kind_lbl}."),
        super::super::Lang::Vi => format!("{s1} ký kết {kind_lbl}."),
        super::super::Lang::Zh if !s2.is_empty() => format!("{s1}与{s2}缔结了{kind_lbl}。"),
        super::super::Lang::Zh => format!("{s1}缔结了{kind_lbl}。"),
        super::super::Lang::En if !s2.is_empty() => format!("{s1} and {s2} signed {kind_lbl}."),
        super::super::Lang::En => format!("{s1} signed {kind_lbl}."),
    })
}

pub(super) fn localize_work_slug(
    slug: &str,
    locale: &str,
    lang: super::super::Lang,
    gd: Option<&GameData>,
) -> Option<String> {
    if let Some(s) = gd.and_then(|d| {
        d.l10n_str(locale, "province_buildings", slug, "name")
            .or_else(|| d.l10n_str(locale, "map_works", slug, "name"))
    }) {
        return Some(s.to_owned());
    }
    let lbl = match slug {
        "spirit_fields" => lang.pick("Spirit fields", "Linh điền", "灵田"),
        "mine_works" | "worked_mine" => lang.pick("Mine works", "Khai khoáng", "采矿场"),
        "hunting_lodge" => lang.pick("Hunting lodge", "Săn thú quán", "猎兽馆"),
        "vein_dressing" => lang.pick("Vein dressing", "Tu mạch", "修脉"),
        "road" => lang.pick("Road", "Quan lộ", "官道"),
        "caravan_post" => lang.pick("Caravan post", "Dịch trạm", "驿站"),
        "landing" => lang.pick("Landing", "Bến", "渡口"),
        "storehouse" => lang.pick("Storehouse", "Kho", "仓库"),
        "market_hall" => lang.pick("Market hall", "Thị đường", "市堂"),
        "granary" => lang.pick("Granary", "Kho lương", "粮仓"),
        "warding_wall" => lang.pick("Warding wall", "Hộ tường", "护墙"),
        "gathering_array" | "sect_array" => {
            lang.pick("Gathering array", "Đại tụ linh trận", "大聚灵阵")
        }
        "spirit_grove" => lang.pick("Spirit grove", "Linh lâm", "灵林"),
        "qi_channel" => lang.pick("Qi channel", "Dẫn linh cừ", "引灵渠"),
        "alchemy_hall" => lang.pick("Alchemy hall", "Đan phòng", "丹房"),
        "artifact_forge" => lang.pick("Artifact forge", "Luyện khí phòng", "炼器房"),
        "talisman_hall" => lang.pick("Talisman hall", "Phù lục đường", "符箓堂"),
        "formation_hall" => lang.pick("Formation hall", "Trận pháp đường", "阵法堂"),
        "scripture_pavilion" => lang.pick("Scripture pavilion", "Tàng kinh các", "藏经阁"),
        "meditation_chamber" => lang.pick("Meditation chamber", "Tĩnh thất", "静室"),
        "recruitment_hall" => lang.pick("Recruitment hall", "Chiêu sinh điện", "招生殿"),
        _ => return (lang != super::super::Lang::Vi).then(|| slug.replace('_', " ")),
    };
    Some(lbl.to_owned())
}
