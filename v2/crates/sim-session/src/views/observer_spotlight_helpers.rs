//! Stamped Observer Journal milestone projection, Spotlight formatting, and Y200
//! `CensusMortal` name sanitization split from `observer_flashpoints.rs` (`<= 780` LOC, `T-075`,
//! `T-079`).

use serde_json::Value;
use sim_api::ObserverMilestoneDto;
use sim_core::OrdMap;
use sim_data::PersonRecord;
use sim_state::WorldDb;

use super::super::{Lang, sect_name, sect_rank_label};

const CENSUS_FALLBACK_NAMES: &[&str] = &[
    "Lâm Thanh Vân",
    "Thẩm Mặc Hàn",
    "Tô Cẩm Niên",
    "Cố Trường An",
    "Hứa Bạch Y",
    "Tạ Huyền Thanh",
    "Lục Vấn Đạo",
    "Bùi Tĩnh Viễn",
];

/// Replaces fixture/bot placeholder names (`CensusMortal_*`) with a deterministic cultivator name
/// (`T-075`). Real names pass through untouched.
#[must_use]
pub(crate) fn sanitize_census_display_name(raw: &str, pid_num: u32) -> String {
    let trimmed = raw.trim();
    if trimmed.to_ascii_lowercase().starts_with("censusmortal") {
        let idx = (pid_num as usize) % CENSUS_FALLBACK_NAMES.len();
        return CENSUS_FALLBACK_NAMES[idx].to_owned();
    }
    trimmed.to_owned()
}

/// Returns a localized display label for cultivation realm index `0..=4`.
#[must_use]
pub(super) fn realm_label_localized(realm_index: i64, lang: Lang) -> &'static str {
    match realm_index.clamp(0, 4) {
        0 => lang.pick("Qi Refining", "Luyện Khí", "炼气"),
        1 => lang.pick("Foundation", "Trúc Cơ", "筑基"),
        2 => lang.pick("Golden Core", "Kim Đan", "金丹"),
        3 => lang.pick("Nascent Soul", "Nguyên Anh", "元婴"),
        _ => lang.pick("Deity Transformation", "Hóa Thần", "化神"),
    }
}

/// Formats rich Spotlight `detail` and `goal_line` strings for a watched cultivator (`T-079`),
/// replacing the bare `"alive"` / `"fallen"` placeholders.
#[must_use]
pub(super) fn format_watch_person_detail(
    p: &PersonRecord,
    db: &WorldDb,
    lang: Lang,
    visible_place_name: Option<&str>,
    active_arc_label: Option<&str>,
) -> (String, Option<String>) {
    let realm = realm_label_localized(p.realm_index, lang);
    let s_name = sect_name(db, p.sect_id.as_deref());
    let is_ascended = p.extras.get("ascended").and_then(Value::as_bool) == Some(true);
    if is_ascended || !p.alive {
        let status_lbl = if is_ascended {
            lang.pick("Ascended", "Phi Thăng", "飞升")
        } else {
            lang.pick("Fallen", "Vẫn lạc", "陨落")
        };
        let event_year = if is_ascended {
            p.extras
                .get("ascended_year")
                .and_then(Value::as_i64)
                .or(p.death_year)
        } else {
            p.death_year
        };
        let detail = match event_year {
            Some(dy) => match lang {
                Lang::Vi => format!("{realm} · {status_lbl} N{dy}"),
                Lang::Zh => format!("{realm} · {status_lbl} 第{dy}年"),
                Lang::En => format!("{realm} · {status_lbl} Y{dy}"),
            },
            None => format!("{realm} · {status_lbl}"),
        };
        let goal = if is_ascended {
            Some(
                lang.pick(
                    "Ascended beyond the mortal realm",
                    "Đã phi thăng thượng giới",
                    "已飞升上界",
                )
                .to_owned(),
            )
        } else {
            p.death_cause
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        };
        return (detail, goal);
    }
    let age_y = p.age.max(0.0).floor() as i32;
    let age_tok = match lang {
        Lang::Vi => format!("{age_y} tuổi"),
        Lang::Zh => format!("{age_y}岁"),
        Lang::En => format!("{age_y}y"),
    };
    let affiliation = s_name
        .as_deref()
        .unwrap_or_else(|| lang.pick("Wandering", "Tán Tu", "散修"));
    let detail = format!("{realm} · {age_tok} · {affiliation}");
    let goal_line = if let Some(arc_lbl) = active_arc_label.filter(|s| !s.is_empty()) {
        Some(arc_lbl.to_owned())
    } else if let Some(pname) = visible_place_name.filter(|s| !s.is_empty()) {
        Some(match lang {
            Lang::Vi => format!("Tại {pname}"),
            Lang::Zh => format!("身处{pname}"),
            Lang::En => format!("At {pname}"),
        })
    } else {
        p.sect_rank
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .map(sect_rank_label)
    };
    (detail, goal_line)
}

/// Extracts both legacy `Vec<String>` milestone IDs and stamped [`ObserverMilestoneDto`] records
/// carrying immutable `unlocked_year` / `unlocked_season` / `summary` (`T-079`).
#[must_use]
pub(super) fn collect_observer_milestones(
    obs_state: Option<&OrdMap<String, Value>>,
) -> (Vec<String>, Vec<ObserverMilestoneDto>) {
    let mut ids: Vec<String> = Vec::new();
    let mut entries: Vec<ObserverMilestoneDto> = Vec::new();
    let Some(obs) = obs_state else {
        return (ids, entries);
    };
    let records = obs.get("milestone_records").and_then(Value::as_object);

    let mut push_entry = |id: &str, inline_obj: Option<&serde_json::Map<String, Value>>| {
        let clean = id.trim();
        if clean.is_empty() || ids.iter().any(|x| x == clean) {
            return;
        }
        ids.push(clean.to_owned());
        let rec_obj = records
            .and_then(|m| m.get(clean))
            .and_then(Value::as_object);
        let lookup_i32 = |k1: &str, k2: &str| {
            rec_obj
                .and_then(|m| m.get(k1).or_else(|| m.get(k2)).and_then(Value::as_i64))
                .or_else(|| {
                    inline_obj.and_then(|m| m.get(k1).or_else(|| m.get(k2)).and_then(Value::as_i64))
                })
                .map(|v| v as i32)
        };
        let lookup_u32 = |k1: &str, k2: &str| {
            rec_obj
                .and_then(|m| m.get(k1).or_else(|| m.get(k2)).and_then(Value::as_u64))
                .or_else(|| {
                    inline_obj.and_then(|m| m.get(k1).or_else(|| m.get(k2)).and_then(Value::as_u64))
                })
                .map(|v| (v % 4) as u32)
        };
        let summary = rec_obj
            .and_then(|m| m.get("summary").and_then(Value::as_str))
            .or_else(|| inline_obj.and_then(|m| m.get("summary").and_then(Value::as_str)))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        entries.push(ObserverMilestoneDto {
            id: clean.to_owned(),
            unlocked_year: lookup_i32("unlocked_year", "year"),
            unlocked_season: lookup_u32("unlocked_season", "season"),
            summary,
        });
    };

    if let Some(arr) = obs
        .get("milestones")
        .or_else(|| obs.get("observer_milestones"))
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(s) = v.as_str() {
                push_entry(s, None);
            } else if let Some(obj) = v.as_object()
                && let Some(id) = obj.get("id").and_then(Value::as_str)
            {
                push_entry(id, Some(obj));
            }
        }
    }
    if let Some(rec_map) = records {
        for (k, v) in rec_map {
            push_entry(k, v.as_object());
        }
    }
    (ids, entries)
}
