//! Paginated localized `NewsView` builder split from `views/story.rs` (`<= 780` LOC,
//! `RC16-5C-22` hidden-chronicle secrecy filter, `RC16-5C-26` `"personal"`/`"chronicles"` tabs).

#[path = "story_news_l10n.rs"]
mod story_news_l10n;

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_story::NewsRowMetaDto;
use sim_api::{NewsRowDto, NewsView};
use sim_core::PersonId;
use sim_data::GameData;
use sim_state::WorldDb;

use super::super::{len_u32, resolve_portrait_path_with_data};

/// Returns `true` when `ev` is an unrevealed secret/hidden chronicle that MUST never appear in
/// `NewsView` (`event_engine.gd:1208-1211`, `game_query.gd:9419`, `RC16-5C-22`).
#[must_use]
pub(crate) fn is_hidden_chronicle(ev: &sim_data::EventRecord) -> bool {
    let uncovered = ev
        .data
        .as_ref()
        .and_then(|d| d.get("uncovered"))
        .and_then(Value::as_bool)
        == Some(true);
    if uncovered {
        return false;
    }
    if ev.event_type.as_deref() == Some("hidden") || ev.kind.as_deref() == Some("hidden") {
        return true;
    }
    ev.data
        .as_ref()
        .and_then(|d| d.get("secret"))
        .and_then(Value::as_bool)
        == Some(true)
}

fn news_matches_category(
    ev: &sim_data::EventRecord,
    cat: &str,
    filter: &str,
    player_id: Option<&str>,
) -> bool {
    let low = cat.to_ascii_lowercase();
    match filter {
        "personal" => {
            let explicit_personal = ev
                .data
                .as_ref()
                .and_then(|d| d.get("category"))
                .and_then(Value::as_str)
                .is_some_and(|c| c.eq_ignore_ascii_case("personal"));
            let involves_player = player_id.is_some_and(|pid| {
                ev.people.iter().any(|v| v.as_str() == Some(pid))
                    || ev
                        .data
                        .as_ref()
                        .and_then(|d| d.get("person_id").or_else(|| d.get("actor_id")))
                        .and_then(Value::as_str)
                        == Some(pid)
            });
            let is_player_story = low == "story"
                || low.starts_with("player_")
                || (ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("newsworthy"))
                    .and_then(Value::as_bool)
                    == Some(false)
                    && ev
                        .data
                        .as_ref()
                        .and_then(|d| d.get("divine"))
                        .and_then(Value::as_bool)
                        != Some(true));
            explicit_personal || involves_player || is_player_story
        }
        "chronicles" | "chronicle" => ev.data.as_ref().is_some_and(|d| {
            d.get("uncovered").and_then(Value::as_bool) == Some(true)
                || d.get("authored").and_then(Value::as_bool) == Some(true)
                || d.get("chronicle").and_then(Value::as_bool) == Some(true)
                || d.get("tier").and_then(Value::as_str) == Some("landmark")
        }),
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
        "divine" | "decree" => is_divine_event(ev, &low),
        "world" => {
            !is_divine_event(ev, &low)
                && low != "story"
                && !low.starts_with("player_")
                && !low.starts_with("st_")
                && !low.starts_with("ev_")
                && (low.contains("era")
                    || low.contains("calamit")
                    || low.contains("tide")
                    || low.contains("incursion")
                    || low.contains("compact")
                    || low.contains("evergreen")
                    || low.contains("world")
                    || low.contains("auction")
                    || low.contains("market")
                    || low.contains("trade")
                    || low.contains("econ")
                    || low.contains("relic")
                    || low.contains("wonder")
                    || low.contains("great_project")
                    || low.contains("ruin")
                    || low.contains("breakthrough")
                    || low.contains("tribulation")
                    || low.contains("tournament")
                    || low.contains("hegemon")
                    || ev.news == Some(true))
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

fn is_divine_event(ev: &sim_data::EventRecord, low: &str) -> bool {
    let data_divine = ev.data.as_ref().is_some_and(|d| {
        d.get("divine").and_then(Value::as_bool) == Some(true)
            || d.get("cause_ref")
                .and_then(Value::as_str)
                .is_some_and(|s| s.starts_with("div:"))
            || d.get("category")
                .and_then(Value::as_str)
                .is_some_and(|c| c.eq_ignore_ascii_case("divine"))
    });
    let et_divine = ev
        .event_type
        .as_deref()
        .is_some_and(|s| s.starts_with("divine_") || s.starts_with("god_"));
    let kind_divine = ev
        .kind
        .as_deref()
        .is_some_and(|s| s.starts_with("divine_") || s.starts_with("god_"));
    data_divine || et_divine || kind_divine || low.contains("divine") || low.contains("decree")
}

fn build_news_row_meta(
    ev: &sim_data::EventRecord,
    entity_ids: &[String],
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
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");
    let clean_pid = player_id.map(str::trim).filter(|s| !s.is_empty());

    let last_seen_id = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("last_seen_news_id"))
        .and_then(Value::as_str)
        .or_else(|| {
            db.world
                .w_observer_state
                .as_ref()
                .and_then(|m| m.get("last_seen_news_id"))
                .and_then(Value::as_str)
        });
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

    let all_events: Vec<_> = db.events.iter().collect();
    let mut unread_ids: Vec<String> = Vec::new();
    let mut hit_seen = false;
    let mut entries: Vec<(NewsRowDto, NewsRowMetaDto)> = all_events
        .into_iter()
        .rev()
        .filter_map(|(_, ev)| {
            if is_hidden_chronicle(ev) {
                return None;
            }
            let cat = if is_divine_event(ev, ev.kind.as_deref().unwrap_or("")) {
                "divine".to_owned()
            } else if ev.event_type.as_deref() == Some("story")
                || ev.kind.as_deref().is_some_and(|k| {
                    k.as_bytes().get(..3).is_some_and(|p| {
                        p.eq_ignore_ascii_case(b"st_") || p.eq_ignore_ascii_case(b"ev_")
                    })
                })
            {
                "story".to_owned()
            } else {
                ev.kind
                    .clone()
                    .or_else(|| ev.event_type.clone())
                    .unwrap_or_else(|| "world".to_owned())
            };
            if let Some(ref filter) = cat_filter
                && !news_matches_category(ev, &cat, filter, clean_pid)
            {
                return None;
            }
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
            let text_markup = localized_event_text_with_context(ev, locale, gd, Some(db));
            if text_markup.trim().is_empty() {
                return None;
            }
            let is_unread = if let Some(seen) = last_seen_id {
                if ev.id == seen {
                    hit_seen = true;
                }
                !hit_seen
            } else if ev
                .data
                .as_ref()
                .and_then(|d| d.get("unread"))
                .and_then(Value::as_bool)
                == Some(true)
            {
                true
            } else {
                clock_year.is_some_and(|cy| ev.year == cy)
                    && clock_season.is_none_or(|cs| ev.season.rem_euclid(4) == cs)
            };
            if is_unread && unread_ids.len() < 128 {
                unread_ids.push(ev.id.clone());
            }
            let meta = build_news_row_meta(ev, &entity_ids, db, gd);
            Some((
                NewsRowDto {
                    id: ev.id.clone(),
                    year: ev.year as i32,
                    season: ev.season.max(0) as u32,
                    category: cat,
                    text_markup,
                    entity_ids,
                    entity_labels,
                },
                meta,
            ))
        })
        .collect();

    let total = len_u32(entries.len());
    let applied_limit = limit.clamp(1, 500);
    entries = entries
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .collect();
    let mut rows = Vec::with_capacity(entries.len());
    let mut row_meta = BTreeMap::new();
    for (row, meta) in entries {
        row_meta.insert(row.id.clone(), meta);
        rows.push(row);
    }

    NewsView {
        category: category.map(str::to_owned),
        offset,
        limit: applied_limit,
        total,
        rows,
        unread_ids: Some(unread_ids),
        row_meta: Some(row_meta),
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
