//! Fact-First Chronicle templates (`Who + Action + Result` in ~65 chars) with winning art,
//! relic, and memory/history hooks across EN/VI/ZH and zero broken placeholders (`T-085`).

use serde_json::Value;
use sim_core::{ItemId, PersonId, PlaceId, SectId};
use sim_data::{EventRecord, GameData, PersonRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::events::l10n_overlay::{is_vi_locale, is_zh_locale};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ChronLang {
    En,
    Vi,
    Zh,
}

impl ChronLang {
    fn of(locale: &str) -> Self {
        if is_vi_locale(locale) {
            Self::Vi
        } else if is_zh_locale(locale) {
            Self::Zh
        } else {
            Self::En
        }
    }

    fn pick<'a>(self, en: &'a str, vi: &'a str, zh: &'a str) -> &'a str {
        match self {
            Self::En => en,
            Self::Vi => vi,
            Self::Zh => zh,
        }
    }
}

/// Extracted build & history hooks for a Fact-First chronicle entry (`T-085`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ChronicleHooks {
    /// Winning combat art or signature cultivation technique display name.
    pub winning_art: Option<String>,
    /// Legendary, natal, or contested artifact/relic display name.
    pub relic_name: Option<String>,
    /// Concise localized memory/history hook (vendetta, upset, rivalry, vengeance).
    pub memory_hook: Option<String>,
}

/// Strips unresolved `{placeholder}` / `{{placeholder}}` tokens and cleans orphaned punctuation
/// while leaving `[[id|Label]]` rich entity markup intact (`T-085`).
#[must_use]
pub fn sanitize_chronicle_placeholders(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let chars: Vec<char> = raw.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        if chars[i] == '{' {
            let mut j = i + 1;
            if j < chars.len() && chars[j] == '{' {
                j += 1;
            }
            let start = j;
            while j < chars.len()
                && (chars[j].is_ascii_alphanumeric() || matches!(chars[j], '_' | '.' | '-' | ':'))
            {
                j += 1;
            }
            if j > start && j < chars.len() && chars[j] == '}' {
                j += 1;
                if j < chars.len() && chars[j] == '}' {
                    j += 1;
                }
                i = j;
                continue;
            }
        }
        out.push(chars[i]);
        i += 1;
    }
    let cleaned = out
        .replace("()", "")
        .replace("( )", "")
        .replace("（）", "")
        .replace(" .", ".")
        .replace(" ,", ",")
        .replace(" ;", ";")
        .replace(" :", ":")
        .replace("..", ".");
    cleaned.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn lookup_str<'a>(
    keys: &[&str],
    mut get: impl FnMut(&str) -> Option<&'a Value>,
) -> Option<&'a str> {
    keys.iter().find_map(|k| {
        get(k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    })
}

fn param_str<'a>(ev: &'a EventRecord, keys: &[&str]) -> Option<&'a str> {
    if let Some(s) = ev
        .text_params
        .as_ref()
        .and_then(|tp| lookup_str(keys, |k| tp.get(k)))
    {
        return Some(s);
    }
    let data = ev.data.as_ref()?;
    data.get("text_params")
        .and_then(|v| lookup_str(keys, |k| v.get(k)))
        .or_else(|| {
            data.get("prose")
                .and_then(|p| p.get("slots"))
                .and_then(|v| lookup_str(keys, |k| v.get(k)))
        })
        .or_else(|| lookup_str(keys, |k| data.get(k)))
}

fn param_i64(ev: &EventRecord, key: &str) -> Option<i64> {
    ev.text_params
        .as_ref()
        .and_then(|tp| tp.get(key))
        .and_then(Value::as_i64)
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("text_params"))
                .and_then(|tp| tp.get(key))
                .and_then(Value::as_i64)
        })
        .or_else(|| ev.data.as_ref().and_then(|d| d.get(key)?.as_i64()))
}

fn param_bool(ev: &EventRecord, key: &str) -> bool {
    ev.data
        .as_ref()
        .and_then(|d| {
            d.get(key)
                .or_else(|| d.get("prose").and_then(|p| p.get("slots")?.get(key)))
        })
        .and_then(Value::as_bool)
        == Some(true)
}

fn humanize_slug(raw: &str) -> String {
    raw.trim()
        .split(['_', '-'])
        .filter(|w| !w.is_empty())
        .map(|w| {
            let mut ch = w.chars();
            match ch.next() {
                Some(c) => format!("{}{}", c.to_uppercase(), ch.as_str()),
                None => String::new(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn is_raw_entity_id(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() >= 2
        && matches!(b[0], b'p' | b's' | b'l' | b'i')
        && b[1..].iter().all(u8::is_ascii_digit)
}

fn resolve_entity_name(raw: Option<&str>, db: Option<&WorldDb>) -> String {
    let Some(s) = raw.map(str::trim).filter(|s| !s.is_empty()) else {
        return String::new();
    };
    if db.is_none() && is_raw_entity_id(s) {
        return String::new();
    }
    if let Some(wdb) = db {
        if let Ok(pid) = s.parse::<PersonId>()
            && let Some(p) = wdb.people.get(pid)
            && !p.name.trim().is_empty()
        {
            return p.name.trim().to_owned();
        }
        if let Some(lid) = parse_prefixed_id::<PlaceId>("l", s)
            && let Some(pl) = wdb.places.get(lid)
            && !pl.name.trim().is_empty()
        {
            return pl.name.trim().to_owned();
        }
        if let Ok(sid) = s.parse::<SectId>()
            && let Some(sect) = wdb.sects.get(sid)
            && !sect.name.trim().is_empty()
        {
            return sect.name.trim().to_owned();
        }
        if let Some(iid) = parse_prefixed_id::<ItemId>("i", s)
            && let Some(it) = wdb.items.get(iid)
            && let Some(nm) = it.name.as_deref().map(str::trim).filter(|n| !n.is_empty())
        {
            return nm.to_owned();
        }
    }
    s.to_owned()
}

fn resolve_person_rec<'a>(raw: Option<&str>, db: Option<&'a WorldDb>) -> Option<&'a PersonRecord> {
    let pid = raw?.trim().parse::<PersonId>().ok()?;
    db?.people.get(pid)
}

fn resolve_art_or_tech_name(token: &str, gd: Option<&GameData>, locale: &str) -> String {
    let clean = token.trim();
    if let Some(data) = gd {
        if let Some(tr) = data
            .l10n_str(locale, "combat_arts", clean, "name")
            .or_else(|| data.l10n_str(locale, "items_cong_phap", clean, "name"))
            .filter(|s| !s.trim().is_empty())
        {
            return tr.trim().to_owned();
        }
        if let Some(art) = data.combat_arts.get_by_key(clean)
            && !art.name.trim().is_empty()
        {
            return art.name.trim().to_owned();
        }
        if let Some(tech) = data.items_cong_phap.templates.get_by_key(clean)
            && !tech.name.trim().is_empty()
        {
            return tech.name.trim().to_owned();
        }
    }
    if clean.contains('_') && !clean.contains(' ') {
        humanize_slug(clean)
    } else {
        clean.to_owned()
    }
}

fn resolve_realm_label(ev: &EventRecord, lang: ChronLang) -> String {
    if let Some(idx) = param_i64(ev, "realm_index") {
        let row = match idx {
            0 => ("Qi Refining", "Luyện Khí", "炼气"),
            1 => ("Foundation", "Trúc Cơ", "筑基"),
            2 => ("Core Formation", "Kết Đan", "结丹"),
            3 => ("Nascent Soul", "Nguyên Anh", "元婴"),
            _ => ("Deity Transformation", "Hóa Thần", "化神"),
        };
        return lang.pick(row.0, row.1, row.2).to_owned();
    }
    let Some(raw) = param_str(ev, &["realm", "root_realm", "npc_realm"]) else {
        return String::new();
    };
    if lang == ChronLang::Vi {
        return raw.to_owned();
    }
    const MAP: &[(&str, &str, &str)] = &[
        ("Luyện Khí", "Qi Refining", "炼气"),
        ("Trúc Cơ", "Foundation", "筑基"),
        ("Kết Đan", "Core Formation", "结丹"),
        ("Nguyên Anh", "Nascent Soul", "元婴"),
        ("Hóa Thần", "Deity Transformation", "化神"),
        ("Hoá Thần", "Deity Transformation", "化神"),
    ];
    for &(vi, en, zh) in MAP {
        if raw.starts_with(vi) {
            return lang.pick(en, vi, zh).to_owned();
        }
    }
    raw.to_owned()
}

fn resolve_death_cause(cause: &str, lang: ChronLang) -> &'static str {
    match cause.trim().to_ascii_lowercase().as_str() {
        "old_age" => lang.pick("of old age", "vì thọ tận", "寿终"),
        "tribulation" => lang.pick("in tribulation", "dưới thiên kiếp", "于天劫"),
        "duel" | "arc_duel" | "coloc_duel" => lang.pick("in a duel", "trong tỉ thí", "于斗法"),
        "war" => lang.pick("in sect war", "giữa chiến trận", "于宗战"),
        "qi_deviation" => lang.pick("to qi deviation", "vì tẩu hỏa", "因走火入魔"),
        "murder" | "slain" => lang.pick("by ambush", "bởi sát họa", "遭暗算"),
        "ascended" => lang.pick("by ascension", "phi thăng", "飞升"),
        _ => lang.pick("in the jianghu", "nơi giang hồ", "于江湖"),
    }
}

fn resolve_tie_kind_label(kind: &str, lang: ChronLang) -> &'static str {
    match kind.trim().to_ascii_lowercase().as_str() {
        "dao_lu" => lang.pick("Dao Companions", "đạo lữ", "道侣"),
        "ket_nghia" => lang.pick("sworn kin", "kết nghĩa", "结义"),
        "su_do" => lang.pick("master & disciple", "sư đồ", "师徒"),
        "kin" => lang.pick("kin", "thân nhân", "亲眷"),
        "friend" => lang.pick("friends", "bằng hữu", "故友"),
        "rival" => lang.pick("rivals", "đối thủ", "宿敌"),
        "enmity" | "feud" => lang.pick("blood foes", "cừu nhân", "仇敌"),
        _ => lang.pick("allies", "đạo hữu", "道友"),
    }
}

fn resolve_memory_hook(
    ev: &EventRecord,
    actor: Option<&PersonRecord>,
    other_id: Option<&str>,
    lang: ChronLang,
) -> Option<String> {
    if let Some(raw) = param_str(ev, &["memory_hook"]) {
        return Some(sanitize_chronicle_placeholders(raw));
    }
    if param_bool(ev, "avenged")
        || param_str(ev, &["cause_ref", "memory_kind"])
            .is_some_and(|s| s.contains("avenge") || s.contains("vendetta"))
    {
        return Some(
            lang.pick("avenging a blood feud", "báo huyết thù", "了结血仇")
                .to_owned(),
        );
    }
    if param_bool(ev, "upset") {
        return Some(
            lang.pick("in a major upset", "lội ngược dòng", "以弱胜强")
                .to_owned(),
        );
    }
    let other = other_id.map(str::trim).filter(|s| !s.is_empty())?;
    let p = actor?;
    for mem in p.memories.iter().rev() {
        let target_hit = ["other_id", "target_id", "killer_id", "person_id"]
            .iter()
            .any(|k| mem.get(*k).and_then(Value::as_str) == Some(other));
        if !target_hit {
            continue;
        }
        let kind = mem.get("kind").and_then(Value::as_str).unwrap_or("");
        let label = match kind {
            "feud" | "vendetta" | "betrayal" | "slain_kin" => {
                lang.pick("settling an old feud", "giải quyết cựu thù", "了结旧怨")
            }
            "rivalry" | "duel_loss" | "duel_win" => {
                lang.pick("continuing their rivalry", "nối tiếp túc địch", "再续宿争")
            }
            "sworn_kin" | "dao_lu" | "mentor" => {
                lang.pick("honoring a past oath", "trọn lời thề cũ", "履行旧誓")
            }
            _ => continue,
        };
        return Some(label.to_owned());
    }
    None
}

/// Extracts winning art, relic, and memory/history hooks for `ev` (`T-085`).
#[must_use]
pub fn extract_chronicle_hooks(
    ev: &EventRecord,
    db: Option<&WorldDb>,
    gd: Option<&GameData>,
    locale: &str,
) -> ChronicleHooks {
    let lang = ChronLang::of(locale);
    let primary_id = param_str(ev, &["winner_id", "winner", "actor_id", "a"])
        .or_else(|| ev.people.first().and_then(Value::as_str));
    let other_id = param_str(ev, &["loser_id", "loser", "target_id", "b"])
        .or_else(|| ev.people.get(1).and_then(Value::as_str));
    let primary = resolve_person_rec(primary_id, db);

    let winning_art = param_str(
        ev,
        &[
            "winning_art_name",
            "winning_art",
            "winning_art_id",
            "art_name",
            "art_id",
            "technique",
            "main_tech",
        ],
    )
    .map(|tok| resolve_art_or_tech_name(tok, gd, locale))
    .or_else(|| {
        primary
            .and_then(|p| p.main_tech.as_deref())
            .filter(|s| !s.trim().is_empty())
            .map(|tok| resolve_art_or_tech_name(tok, gd, locale))
    })
    .filter(|s| !s.is_empty());

    let relic_name = param_str(
        ev,
        &["relic_name", "item_name", "item", "artifact_id", "item_id"],
    )
    .map(|raw| {
        let resolved = resolve_entity_name(Some(raw), db);
        if resolved == raw && raw.contains('_') && !raw.contains(' ') {
            humanize_slug(raw)
        } else {
            resolved
        }
    })
    .or_else(|| {
        let wdb = db?;
        let p = primary?;
        if let Some(nid) = p.natal_item_id.as_deref()
            && let Some(iid) = parse_prefixed_id::<ItemId>("i", nid)
            && let Some(it) = wdb.items.get(iid)
            && let Some(nm) = it.name.as_deref().map(str::trim).filter(|s| !s.is_empty())
        {
            return Some(nm.to_owned());
        }
        wdb.items_by_owner(&p.id).iter().find_map(|&iid| {
            let it = wdb.items.get(iid)?;
            let is_named =
                it.unique == Some(true) || it.named.as_deref().is_some_and(|s| !s.is_empty());
            if is_named {
                it.name
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            } else {
                None
            }
        })
    })
    .filter(|s| !s.is_empty());

    let memory_hook = resolve_memory_hook(ev, primary, other_id, lang);
    ChronicleHooks {
        winning_art,
        relic_name,
        memory_hook,
    }
}

fn canonical_event_key(ev: &EventRecord) -> Option<&str> {
    ev.text_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("text_key").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .or_else(|| {
            ev.event_type
                .as_deref()
                .or(ev.kind.as_deref())
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
}

fn append_hook_clause(
    lead: String,
    hooks: &ChronicleHooks,
    lang: ChronLang,
    use_relic: bool,
) -> String {
    let mut parts: Vec<String> = Vec::new();
    if let Some(ref art) = hooks.winning_art {
        parts.push(match lang {
            ChronLang::En => format!("using {art}"),
            ChronLang::Vi => format!("bằng {art}"),
            ChronLang::Zh => format!("凭{art}"),
        });
    } else if use_relic && let Some(ref relic) = hooks.relic_name {
        parts.push(match lang {
            ChronLang::En => format!("bearing {relic}"),
            ChronLang::Vi => format!("mang {relic}"),
            ChronLang::Zh => format!("持{relic}"),
        });
    }
    if let Some(ref mem) = hooks.memory_hook {
        parts.push(mem.clone());
    }
    if parts.is_empty() {
        return match lang {
            ChronLang::Zh => format!("{lead}。"),
            _ => format!("{lead}."),
        };
    }
    match lang {
        ChronLang::Zh => format!("{lead}（{}）。", parts.join("，")),
        _ => format!("{lead} — {}.", parts.join(", ")),
    }
}

/// Formats structured history/chronicle events into strict Fact-First order
/// (`Who + Action + Result`, concise ~65-char core lead) with winning art, relic, and memory
/// hooks across EN/VI/ZH (`T-085`).
#[must_use]
pub fn format_fact_first_chronicle(
    ev: &EventRecord,
    db: Option<&WorldDb>,
    gd: Option<&GameData>,
    locale: &str,
) -> Option<String> {
    let key = canonical_event_key(ev)?;
    let lang = ChronLang::of(locale);
    let hooks = extract_chronicle_hooks(ev, db, gd, locale);
    let a = resolve_entity_name(
        param_str(
            ev,
            &[
                "winner_name",
                "a_name",
                "actor_name",
                "a",
                "actor",
                "winner",
            ],
        )
        .or_else(|| ev.people.first().and_then(Value::as_str)),
        db,
    );
    let b = resolve_entity_name(
        param_str(
            ev,
            &[
                "loser_name",
                "b_name",
                "target_name",
                "b",
                "target",
                "from",
                "loser",
            ],
        )
        .or_else(|| ev.people.get(1).and_then(Value::as_str)),
        db,
    );
    let place = resolve_entity_name(
        param_str(ev, &["place_name", "place", "place_id"])
            .or_else(|| ev.places.first().and_then(Value::as_str)),
        db,
    );
    let realm = resolve_realm_label(ev, lang);
    let tie_lbl = resolve_tie_kind_label(param_str(ev, &["tie_kind", "part"]).unwrap_or(""), lang);

    let raw = match key {
        "history.tick_duel_kill"
        | "tick_duel_kill"
        | "history.coloc_duel_kill"
        | "coloc_duel_kill"
            if !a.is_empty() && !b.is_empty() =>
        {
            let lead = match lang {
                ChronLang::En if !place.is_empty() => format!("{a} slew {b} at {place}"),
                ChronLang::En => format!("{a} slew {b}"),
                ChronLang::Vi if !place.is_empty() => format!("{a} chém {b} tại {place}"),
                ChronLang::Vi => format!("{a} chém {b}"),
                ChronLang::Zh if !place.is_empty() => format!("{a}于{place}斩杀{b}"),
                ChronLang::Zh => format!("{a}斩杀{b}"),
            };
            append_hook_clause(lead, &hooks, lang, true)
        }
        "history.tick_duel" | "tick_duel" | "history.coloc_duel" | "coloc_duel"
            if !a.is_empty() && !b.is_empty() =>
        {
            let winner = resolve_entity_name(param_str(ev, &["winner_name", "winner"]), db);
            let loser = if !winner.is_empty() && winner == a {
                b.as_str()
            } else if !winner.is_empty() && winner == b {
                a.as_str()
            } else {
                ""
            };
            let lead = if !winner.is_empty() && !loser.is_empty() {
                match lang {
                    ChronLang::En if !place.is_empty() => {
                        format!("{winner} defeated {loser} at {place}")
                    }
                    ChronLang::En => format!("{winner} defeated {loser}"),
                    ChronLang::Vi if !place.is_empty() => {
                        format!("{winner} đánh bại {loser} tại {place}")
                    }
                    ChronLang::Vi => format!("{winner} đánh bại {loser}"),
                    ChronLang::Zh if !place.is_empty() => {
                        format!("{winner}于{place}击败{loser}")
                    }
                    ChronLang::Zh => format!("{winner}击败{loser}"),
                }
            } else {
                match lang {
                    ChronLang::En if !place.is_empty() => format!("{a} dueled {b} at {place}"),
                    ChronLang::En => format!("{a} dueled {b}"),
                    ChronLang::Vi if !place.is_empty() => format!("{a} tỉ thí {b} tại {place}"),
                    ChronLang::Vi => format!("{a} tỉ thí {b}"),
                    ChronLang::Zh if !place.is_empty() => format!("{a}与{b}于{place}斗法"),
                    ChronLang::Zh => format!("{a}与{b}斗法"),
                }
            };
            append_hook_clause(lead, &hooks, lang, true)
        }
        "history.tick_breakthrough" | "tick_breakthrough" if !a.is_empty() => {
            let lead = match lang {
                ChronLang::En if !realm.is_empty() => format!("{a} reached {realm}"),
                ChronLang::En => format!("{a} broke through"),
                ChronLang::Vi if !realm.is_empty() => format!("{a} đột phá {realm}"),
                ChronLang::Vi => format!("{a} đột phá cảnh giới"),
                ChronLang::Zh if !realm.is_empty() => format!("{a}突破至{realm}"),
                ChronLang::Zh => format!("{a}突破境界"),
            };
            append_hook_clause(lead, &hooks, lang, true)
        }
        "history.tick_death" | "tick_death" | "tribulation_death" if !a.is_empty() => {
            let cause_key = param_str(ev, &["cause"]).unwrap_or(if key == "tribulation_death" {
                "tribulation"
            } else {
                "old_age"
            });
            let is_old_age = cause_key.eq_ignore_ascii_case("old_age");
            let cause = resolve_death_cause(cause_key, lang);
            let lead = match lang {
                ChronLang::Vi if is_old_age && !realm.is_empty() => {
                    format!("{a} ({realm}) đã tọa hóa")
                }
                ChronLang::Vi if is_old_age => format!("{a} đã tọa hóa"),
                ChronLang::En if !realm.is_empty() => format!("{a} ({realm}) fell {cause}"),
                ChronLang::En => format!("{a} fell {cause}"),
                ChronLang::Vi if !realm.is_empty() => format!("{a} ({realm}) vẫn lạc {cause}"),
                ChronLang::Vi => format!("{a} vẫn lạc {cause}"),
                ChronLang::Zh if !realm.is_empty() => format!("{a}（{realm}）{cause}陨落"),
                ChronLang::Zh => format!("{a}{cause}陨落"),
            };
            let death_hooks = if is_old_age {
                ChronicleHooks {
                    winning_art: None,
                    relic_name: None,
                    memory_hook: hooks.memory_hook,
                }
            } else {
                hooks
            };
            append_hook_clause(lead, &death_hooks, lang, false)
        }
        "tribulation_ascension" if !a.is_empty() => {
            let lead = match lang {
                ChronLang::En => format!("{a} ascended beyond the mortal realm"),
                ChronLang::Vi => format!("{a} độ kiếp phi thăng"),
                ChronLang::Zh => format!("{a}渡劫飞升"),
            };
            append_hook_clause(lead, &hooks, lang, true)
        }
        "history.artifact_looted" | "artifact_looted" | "relic_claimed" if !a.is_empty() => {
            let relic =
                hooks
                    .relic_name
                    .as_deref()
                    .unwrap_or(lang.pick("a relic", "dị bảo", "异宝"));
            let lead = match lang {
                ChronLang::En if !b.is_empty() => format!("{a} seized {relic} from {b}"),
                ChronLang::En => format!("{a} claimed {relic}"),
                ChronLang::Vi if !b.is_empty() => format!("{a} đoạt {relic} từ {b}"),
                ChronLang::Vi => format!("{a} đoạt được {relic}"),
                ChronLang::Zh if !b.is_empty() => format!("{a}自{b}夺得{relic}"),
                ChronLang::Zh => format!("{a}获得{relic}"),
            };
            let no_dup_hooks = ChronicleHooks {
                winning_art: hooks.winning_art,
                relic_name: None,
                memory_hook: hooks.memory_hook,
            };
            append_hook_clause(lead, &no_dup_hooks, lang, false)
        }
        "history.sect_feud" | "history.sect_pact" => {
            let s1 = resolve_entity_name(param_str(ev, &["s1", "attacker", "sect_id"]), db);
            let s2 = resolve_entity_name(param_str(ev, &["s2", "defender"]), db);
            if s1.is_empty() || s2.is_empty() {
                return None;
            }
            let feud = key == "history.sect_feud";
            match (lang, feud) {
                (ChronLang::En, true) => format!("{s1} declared feud on {s2}."),
                (ChronLang::En, false) => format!("{s1} forged a pact with {s2}."),
                (ChronLang::Vi, true) => format!("{s1} kết huyết thù với {s2}."),
                (ChronLang::Vi, false) => format!("{s1} lập minh ước với {s2}."),
                (ChronLang::Zh, true) => format!("{s1}与{s2}反目成仇。"),
                (ChronLang::Zh, false) => format!("{s1}与{s2}缔结盟约。"),
            }
        }
        "history.tick_npc_marriage" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En if !place.is_empty() => format!("{a} and {b} wed at {place}."),
            ChronLang::En => format!("{a} and {b} became Dao Companions."),
            ChronLang::Vi if !place.is_empty() => format!("{a} và {b} kết đạo lữ tại {place}."),
            ChronLang::Vi => format!("{a} và {b} kết thành đạo lữ."),
            ChronLang::Zh if !place.is_empty() => format!("{a}与{b}在{place}结为道侣。"),
            ChronLang::Zh => format!("{a}与{b}结为道侣。"),
        },
        "history.province_blight" | "history.province_raid" | "history.province_beast_tide" => {
            let prov = param_str(ev, &["province"])?;
            match (key, lang) {
                ("history.province_blight", ChronLang::En) => format!("{prov} suffered a blight."),
                ("history.province_blight", ChronLang::Vi) => format!("{prov} gặp dịch hại."),
                ("history.province_blight", ChronLang::Zh) => format!("{prov}爆发疫害。"),
                ("history.province_raid", ChronLang::En) => format!("{prov} came under raid."),
                ("history.province_raid", ChronLang::Vi) => format!("{prov} bị cướp phá."),
                ("history.province_raid", ChronLang::Zh) => format!("{prov}遭劫匪袭扰。"),
                (_, ChronLang::En) => format!("{prov} faced a beast tide."),
                (_, ChronLang::Vi) => format!("{prov} hứng chịu thú triều."),
                (_, ChronLang::Zh) => format!("{prov}遭兽潮冲击。"),
            }
        }
        "history.player_born" if !a.is_empty() => match lang {
            ChronLang::En if !place.is_empty() => format!("{a} began cultivation at {place}."),
            ChronLang::En => format!("{a} began cultivation."),
            ChronLang::Vi if !place.is_empty() => format!("{a} nhập đạo tại {place}."),
            ChronLang::Vi => format!("{a} bước vào tiên đồ."),
            ChronLang::Zh if !place.is_empty() => format!("{a}于{place}踏入仙途。"),
            ChronLang::Zh => format!("{a}踏入仙途。"),
        },
        "history.tie_end.partner_died" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} mourned {b}'s passing."),
            ChronLang::Vi => format!("{a} mất đi duyên cùng {b}."),
            ChronLang::Zh => format!("{a}痛失故人{b}。"),
        },
        "history.tie_end.evicted" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} and {b} drifted apart."),
            ChronLang::Vi => format!("{a} và {b} dần xa cách."),
            ChronLang::Zh => format!("{a}与{b}渐行渐远。"),
        },
        "history.tie_end.avenged" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} avenged the feud with {b}."),
            ChronLang::Vi => format!("{a} báo xong mối thù với {b}."),
            ChronLang::Zh => format!("{a}了结与{b}之血仇。"),
        },
        "history.tie_end_part" | "history.tie_end" if !a.is_empty() && !b.is_empty() => {
            match lang {
                ChronLang::En => format!("{a} severed {tie_lbl} with {b}."),
                ChronLang::Vi => format!("{a} đoạn tuyệt {tie_lbl} với {b}."),
                ChronLang::Zh => format!("{a}与{b}断绝{tie_lbl}之缘。"),
            }
        }
        "history.coloc_bond_sworn" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} and {b} swore kinship."),
            ChronLang::Vi => format!("{a} và {b} kết nghĩa kim lan."),
            ChronLang::Zh => format!("{a}与{b}义结金兰。"),
        },
        "history.coloc_rivalry_spark" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} clashed with rival {b}."),
            ChronLang::Vi => format!("{a} kết oán đối thủ cùng {b}."),
            ChronLang::Zh => format!("{a}与{b}结下宿怨。"),
        },
        "history.tie_formed" if !a.is_empty() && !b.is_empty() => match lang {
            ChronLang::En => format!("{a} and {b} became {tie_lbl}."),
            ChronLang::Vi => format!("{a} và {b} kết thành {tie_lbl}."),
            ChronLang::Zh => format!("{a}与{b}结为{tie_lbl}。"),
        },
        "history.coloc_bond" if !a.is_empty() && !b.is_empty() => {
            let renewed = param_bool(ev, "renewed_bond");
            match (lang, renewed) {
                (ChronLang::En, true) => format!("{a} renewed ties with {b}."),
                (ChronLang::En, false) => format!("{a} forged a bond with {b}."),
                (ChronLang::Vi, true) => format!("{a} nối lại cựu tình cùng {b}."),
                (ChronLang::Vi, false) => format!("{a} kết giao thân thiết với {b}."),
                (ChronLang::Zh, true) => format!("{a}与{b}重续旧谊。"),
                (ChronLang::Zh, false) => format!("{a}与{b}结下深谊。"),
            }
        }
        _ => return None,
    };
    let clean = sanitize_chronicle_placeholders(&raw);
    if db.is_none()
        && clean
            .split(|c: char| !c.is_ascii_alphanumeric())
            .any(is_raw_entity_id)
    {
        return None;
    }
    (!clean.is_empty()).then_some(clean)
}

#[cfg(test)]
mod tests {
    use serde_json::json;
    use sim_core::{ItemId, PersonId};
    use sim_data::{EventRecord, ItemRecord, PersonRecord};
    use sim_state::WorldDb;

    use super::*;

    #[test]
    fn fact_first_chronicles_include_hooks_and_zero_placeholders_across_en_vi_zh() {
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let i1 = ItemId::from_u32(1).expect("i1");
        db.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                name: "Lin Xiao".to_owned(),
                alive: true,
                main_tech: Some("crimson_lotus_slash".to_owned()),
                natal_item_id: Some("i1".to_owned()),
                memories: vec![json!({"kind": "feud", "other_id": "p2"})],
                ..PersonRecord::default()
            },
        );
        db.upsert_person(
            p2,
            PersonRecord {
                id: "p2".to_owned(),
                name: "Han Mu".to_owned(),
                alive: true,
                ..PersonRecord::default()
            },
        );
        db.upsert_item(
            i1,
            ItemRecord {
                id: "i1".to_owned(),
                name: Some("Starfall Blade".to_owned()),
                owner_id: Some("p1".to_owned()),
                unique: Some(true),
                ..ItemRecord::default()
            },
        );

        let ev = EventRecord {
            id: "e1".to_owned(),
            event_type: Some("tick_duel_kill".to_owned()),
            text_key: Some("history.tick_duel_kill".to_owned()),
            people: vec![json!("p1"), json!("p2")],
            data: Some(json!({
                "winner": "p1",
                "loser": "p2",
                "winning_art": "crimson_lotus_slash",
            })),
            ..EventRecord::default()
        };
        for loc in ["en", "vi", "zh_CN"] {
            let line = format_fact_first_chronicle(&ev, Some(&db), None, loc)
                .expect("fact-first duel kill");
            assert!(line.starts_with("Lin Xiao"), "must lead with Who: {line}");
            assert!(
                line.contains("Crimson Lotus Slash"),
                "must include winning art hook ({loc}): {line}"
            );
            assert!(
                !line.contains('{') && !line.contains('}'),
                "zero placeholders ({loc}): {line}"
            );
            let lead = line.split('—').next().unwrap_or(&line);
            assert!(lead.chars().count() <= 65, "concise lead ({loc}): {lead}");
        }

        // Breakthrough with natal relic hook (no "Rumour:" filler).
        let bt = EventRecord {
            id: "e2".to_owned(),
            event_type: Some("tick_breakthrough".to_owned()),
            text_key: Some("history.tick_breakthrough".to_owned()),
            people: vec![json!("p1")],
            data: Some(json!({"actor": "p1", "realm_index": 2})),
            ..EventRecord::default()
        };
        let bt_en = format_fact_first_chronicle(&bt, Some(&db), None, "en").expect("bt en");
        assert!(
            bt_en.starts_with("Lin Xiao reached Core Formation"),
            "{bt_en}"
        );
        assert!(!bt_en.contains("Rumour"), "{bt_en}");

        // Placeholder scrubber leaves [[id|Name]] links intact while purging {missing}.
        let scrubbed =
            sanitize_chronicle_placeholders("[[p1|Lin Xiao]] struck {missing_art} at ({place}).");
        assert_eq!(scrubbed, "[[p1|Lin Xiao]] struck at.");
    }
}
