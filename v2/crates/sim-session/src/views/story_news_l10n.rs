//! Tier-2 `l10n_domain` and hydrated `text_key` chronicle localization helpers split from
//! `views/story_news.rs` (`RC18-5C-03`, `IC-W18-M2-03`, `IC-W18-M3-06`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId, PlaceId};
use sim_data::{DataVal, GameData};
use sim_state::{WorldDb, parse_prefixed_id};

use super::super::super::{Lang, place_name, sect_name};

const EVENT_DOMAINS: [&str; 4] = [
    "events_hooks",
    "events_templates",
    "events_stories",
    "events_cultivation",
];

/// Resolves localized headline/body text for `ev` using active-locale params, Tier-2 `l10n_domain`
/// overlays, and expanded hydrated `text_key` / `prose` templates before raw VI `ev.text` on
/// non-VI locales (`RC18-5C-03`, `IC-W18-M3-06`).
#[must_use]
pub(super) fn localized_event_text_with_context(
    ev: &sim_data::EventRecord,
    locale: &str,
    gd: Option<&GameData>,
    db: Option<&WorldDb>,
) -> String {
    let lang = Lang::of(locale);
    if let Some(fact) = sim_story::events::format_fact_first_chronicle(ev, db, gd, locale) {
        return fact;
    }
    let tp_keys: &[&str] = match lang {
        Lang::Vi => &["vi", locale],
        Lang::Zh => &["zh_CN", "zh", locale],
        Lang::En => &["en", locale],
    };
    if let Some(s) = first_tp_str(ev.text_params.as_ref(), tp_keys) {
        return sim_story::events::sanitize_chronicle_placeholders(s);
    }
    let data_keys: &[&str] = match lang {
        Lang::Vi => &["text_vi"],
        Lang::Zh => &["text_zh_CN", "text_zh"],
        Lang::En => &["text_en"],
    };
    if let Some(s) = first_data_str(ev.data.as_ref(), data_keys) {
        return sim_story::events::sanitize_chronicle_placeholders(s);
    }
    if lang != Lang::Vi {
        if let Some(data) = gd
            && let Some(rendered) = resolve_l10n_domain_text(ev, locale, lang, data)
        {
            return sim_story::events::sanitize_chronicle_placeholders(&rendered);
        }
        if let Some(expanded) = expand_known_hydrated_event_text(ev, locale, lang, gd, db) {
            return sim_story::events::sanitize_chronicle_placeholders(&expanded);
        }
    }
    if let Some(s) = first_tp_str(ev.text_params.as_ref(), &["en", "vi"])
        .or_else(|| first_data_str(ev.data.as_ref(), &["text_en", "text_vi"]))
    {
        return sim_story::events::sanitize_chronicle_placeholders(s);
    }
    if !ev.text.trim().is_empty() {
        return sim_story::events::sanitize_chronicle_placeholders(&ev.text);
    }
    if let Some(expanded) = expand_known_hydrated_event_text(ev, locale, lang, gd, db) {
        return sim_story::events::sanitize_chronicle_placeholders(&expanded);
    }
    fallback_text_key_label(ev)
}

fn first_tp_str<'a>(tp: Option<&'a OrdMap<String, Value>>, keys: &[&str]) -> Option<&'a str> {
    let map = tp?;
    keys.iter().find_map(|k| {
        map.get(*k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    })
}

fn first_data_str<'a>(data: Option<&'a Value>, keys: &[&str]) -> Option<&'a str> {
    let val = data?;
    keys.iter().find_map(|k| {
        val.get(*k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    })
}

fn non_empty_val_str<'a>(map: &'a serde_json::Map<String, Value>, key: &str) -> Option<&'a str> {
    map.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

fn param_str<'a>(ev: &'a sim_data::EventRecord, keys: &[&str]) -> Option<&'a str> {
    if let Some(s) = first_tp_str(ev.text_params.as_ref(), keys) {
        return Some(s);
    }
    let data = ev.data.as_ref()?;
    if let Some(tp) = data.get("text_params").and_then(Value::as_object)
        && let Some(s) = keys.iter().find_map(|k| non_empty_val_str(tp, k))
    {
        return Some(s);
    }
    if let Some(slots) = data
        .get("prose")
        .and_then(|p| p.get("slots"))
        .and_then(Value::as_object)
        && let Some(s) = keys.iter().find_map(|k| non_empty_val_str(slots, k))
    {
        return Some(s);
    }
    first_data_str(Some(data), keys)
}

fn param_i64(ev: &sim_data::EventRecord, key: &str) -> Option<i64> {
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
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get(key))
                .and_then(Value::as_i64)
        })
}

fn translate_realm_token(raw: &str, lang: Lang) -> String {
    if lang == Lang::Vi {
        return raw.trim().to_owned();
    }
    const REALMS: [(&str, &str, &str); 6] = [
        ("Luyện Khí", "Qi Refining", "炼气"),
        ("Trúc Cơ", "Foundation Establishment", "筑基"),
        ("Kết Đan", "Core Formation", "结丹"),
        ("Nguyên Anh", "Nascent Soul", "元婴"),
        ("Hóa Thần", "Deity Transformation", "化神"),
        ("Hoá Thần", "Deity Transformation", "化神"),
    ];
    let trimmed = raw.trim();
    for (vi, en, zh) in REALMS {
        if let Some(rest) = trimmed.strip_prefix(vi) {
            let base = if lang == Lang::Zh { zh } else { en };
            let tail = rest.trim();
            if tail.is_empty() {
                return base.to_owned();
            }
            let st = match tail {
                "Sơ kỳ" => Some(lang.pick("Early", "Sơ kỳ", "初期")),
                "Trung kỳ" => Some(lang.pick("Mid", "Trung kỳ", "中期")),
                "Hậu kỳ" => Some(lang.pick("Late", "Hậu kỳ", "后期")),
                "Đại viên mãn" => Some(lang.pick("Peak", "Đại viên mãn", "大圆满")),
                _ => None,
            };
            return match st {
                Some(s) if lang == Lang::Zh => format!("{base}{s}"),
                Some(s) => format!("{base} {s}"),
                None => format!("{base} {tail}"),
            };
        }
    }
    trimmed.to_owned()
}

fn localized_realm_by_index(idx: i64, lang: Lang) -> Option<&'static str> {
    let row = match idx {
        0 => ("Qi Refining", "Luyện Khí", "炼气"),
        1 => ("Foundation Establishment", "Trúc Cơ", "筑基"),
        2 => ("Core Formation", "Kết Đan", "结丹"),
        3 => ("Nascent Soul", "Nguyên Anh", "元婴"),
        4 => ("Deity Transformation", "Hóa Thần", "化神"),
        _ => return None,
    };
    Some(lang.pick(row.0, row.1, row.2))
}

fn translate_sub_value(key: &str, raw: &str, lang: Lang) -> String {
    if lang == Lang::Vi {
        return raw.to_owned();
    }
    if matches!(key, "root_realm" | "npc_realm" | "other_realm" | "realm") {
        return translate_realm_token(raw, lang);
    }
    if matches!(key, "npc_history" | "other_history")
        && matches!(raw.trim(), "sống ẩn dật" | "Sống ẩn dật")
    {
        return lang
            .pick("lived in seclusion", "sống ẩn dật", "隐居修行")
            .to_owned();
    }
    raw.to_owned()
}

fn render_template(tpl: &str, subs: &OrdMap<String, String>) -> String {
    let mut out = tpl.to_owned();
    for (k, v) in subs.iter() {
        let token = format!("{{{k}}}");
        if out.contains(&token) {
            out = out.replace(&token, v);
        }
    }
    out
}

fn pick_record_text<'a>(
    rec: &'a OrdMap<String, DataVal>,
    field: &str,
    variant_idx: usize,
) -> Option<&'a str> {
    let extract = |val: &'a DataVal| -> Option<&'a str> {
        match val {
            DataVal::Str(s) if !s.trim().is_empty() => Some(s.as_str()),
            DataVal::List(arr) => arr
                .get(variant_idx)
                .and_then(DataVal::as_str)
                .filter(|s| !s.trim().is_empty())
                .or_else(|| {
                    arr.iter()
                        .filter_map(DataVal::as_str)
                        .find(|s| !s.trim().is_empty())
                }),
            _ => None,
        }
    };
    [field, "log", "text", "title"]
        .into_iter()
        .find_map(|k| rec.get(k).and_then(extract))
}

fn lookup_event_l10n_record<'a>(
    gd: &'a GameData,
    locale: &str,
    preferred: Option<&str>,
    rec_id: &str,
) -> Option<&'a OrdMap<String, DataVal>> {
    if rec_id.is_empty() {
        return None;
    }
    if let Some(dom) = preferred.filter(|s| !s.is_empty())
        && let Some(rec) = gd.l10n_record(locale, dom, rec_id)
    {
        return Some(rec);
    }
    EVENT_DOMAINS
        .into_iter()
        .filter(|&d| Some(d) != preferred)
        .find_map(|d| gd.l10n_record(locale, d, rec_id))
}

fn resolve_l10n_domain_text(
    ev: &sim_data::EventRecord,
    locale: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<String> {
    let data = ev.data.as_ref()?;
    let dom = first_data_str(Some(data), &["l10n_domain"]);
    let rec_id = first_data_str(Some(data), &["l10n_id"])?;
    let field = first_data_str(Some(data), &["l10n_field"]).unwrap_or("log");
    let variant = data
        .get("l10n_variant")
        .and_then(Value::as_u64)
        .unwrap_or(0) as usize;
    let rec = lookup_event_l10n_record(gd, locale, dom, rec_id)?;
    let tpl = pick_record_text(rec, field, variant)?;

    let mut subs: OrdMap<String, String> = OrdMap::new();
    for map_key in ["text_params", "l10n_subs"] {
        if let Some(m) = data.get(map_key).and_then(Value::as_object) {
            for (k, v) in m {
                let s = match v {
                    Value::String(st) => st.clone(),
                    Value::Number(n) => n.to_string(),
                    _ => continue,
                };
                subs.insert(k.clone(), translate_sub_value(k, &s, lang));
            }
        }
    }
    let rendered = sim_story::events::sanitize_chronicle_placeholders(&render_template(tpl, &subs));
    (!rendered.trim().is_empty()).then_some(rendered)
}

fn resolve_entity_name(raw: Option<&str>, db: Option<&WorldDb>) -> String {
    let Some(s) = raw.map(str::trim).filter(|s| !s.is_empty()) else {
        return String::new();
    };
    if let Some(wdb) = db {
        if let Ok(pid) = s.parse::<PersonId>()
            && let Some(p) = wdb.people.get(pid)
        {
            return p.name.clone();
        }
        if parse_prefixed_id::<PlaceId>("l", s).is_some()
            && let Some(pn) = place_name(wdb, Some(s))
        {
            return pn;
        }
        if s.starts_with('s')
            && let Some(sn) = sect_name(wdb, Some(s))
        {
            return sn;
        }
    }
    s.to_owned()
}

fn localized_tie_kind(kind: &str, lang: Lang) -> &str {
    match kind {
        "dao_lu" => lang.pick("Dao companions", "đạo lữ", "道侣"),
        "ket_nghia" => lang.pick("sworn kin", "kết nghĩa", "结义"),
        "su_do" => lang.pick("master and disciple", "sư đồ", "师徒"),
        "kin" => lang.pick("kin", "thân nhân", "亲眷"),
        "friend" => lang.pick("friends", "bằng hữu", "故友"),
        "rival" => lang.pick("rivals", "đối thủ", "宿敌"),
        "enmity" => lang.pick("foes", "cừu nhân", "仇敌"),
        other => other,
    }
}

fn resolve_npc_event_text(
    ev: &sim_data::EventRecord,
    locale: &str,
    lang: Lang,
    gd: Option<&GameData>,
    db: Option<&WorldDb>,
) -> Option<String> {
    let tpl_id = first_data_str(ev.data.as_ref(), &["template_id"]);
    let actor = resolve_entity_name(
        param_str(ev, &["actor_name", "a_name", "actor", "root", "actor_id"])
            .or_else(|| ev.people.first().and_then(Value::as_str)),
        db,
    );
    let other = resolve_entity_name(
        param_str(ev, &["target_name", "b_name", "other", "npc", "target_id"])
            .or_else(|| ev.people.get(1).and_then(Value::as_str)),
        db,
    );
    let place = resolve_entity_name(
        param_str(ev, &["place_name", "place", "place_id"])
            .or_else(|| ev.places.first().and_then(Value::as_str)),
        db,
    );
    let sect = resolve_entity_name(param_str(ev, &["sect_name", "sect", "sect_id"]), db);

    if let (Some(data_gd), Some(tid)) = (gd, tpl_id)
        && let Some(rec) = lookup_event_l10n_record(data_gd, locale, Some("events_templates"), tid)
    {
        let mut subs: OrdMap<String, String> = OrdMap::new();
        for (k, v) in [
            ("root", &actor),
            ("player", &actor),
            ("actor", &actor),
            ("other", &other),
            ("npc", &other),
            ("place", &place),
            ("sect", &sect),
        ] {
            subs.insert(k.to_owned(), v.clone());
        }
        if let Some(log_tpl) = pick_record_text(rec, "log", 0) {
            let rendered = render_template(log_tpl, &subs);
            if !rendered.trim().is_empty() {
                return Some(rendered);
            }
        }
        if let Some(title) = rec.get("title").and_then(DataVal::as_str)
            && !title.trim().is_empty()
        {
            return Some(if !actor.is_empty() && !place.is_empty() {
                format!("{actor} · {title} ({place})")
            } else if !actor.is_empty() {
                format!("{actor} · {title}")
            } else {
                title.to_owned()
            });
        }
    }
    if actor.is_empty() {
        return None;
    }
    Some(match lang {
        Lang::Vi if !other.is_empty() && !place.is_empty() => {
            format!("{actor} và {other} gặp biến cố tại {place}.")
        }
        Lang::Vi if !place.is_empty() => format!("{actor} gặp kỳ ngộ tại {place}."),
        Lang::Vi => format!("{actor} gặp một đoạn cơ duyên."),
        Lang::Zh if !other.is_empty() && !place.is_empty() => {
            format!("{actor}与{other}在{place}遭遇机缘。")
        }
        Lang::Zh if !place.is_empty() => format!("{actor}在{place}遭遇机缘。"),
        Lang::Zh => format!("{actor}遭遇一段机缘。"),
        Lang::En if !other.is_empty() && !place.is_empty() => {
            format!("{actor} and {other} crossed paths in an encounter at {place}.")
        }
        Lang::En if !place.is_empty() => format!("{actor} experienced an encounter at {place}."),
        Lang::En => format!("{actor} experienced a notable encounter."),
    })
}

fn expand_history_event_key(
    tk: &str,
    ev: &sim_data::EventRecord,
    locale: &str,
    lang: Lang,
    gd: Option<&GameData>,
    db: Option<&WorldDb>,
) -> Option<String> {
    let a = resolve_entity_name(
        param_str(ev, &["a_name", "actor_name", "a", "actor", "winner_name"]),
        db,
    );
    let b = resolve_entity_name(
        param_str(
            ev,
            &["b_name", "target_name", "b", "target", "from", "loser_name"],
        ),
        db,
    );
    let place = resolve_entity_name(param_str(ev, &["place_name", "place", "place_id"]), db);
    let realm = param_i64(ev, "realm_index")
        .and_then(|idx| localized_realm_by_index(idx, lang).map(str::to_owned))
        .or_else(|| param_str(ev, &["realm"]).map(|r| translate_realm_token(r, lang)))
        .unwrap_or_default();
    let tk_label = localized_tie_kind(param_str(ev, &["tie_kind", "part"]).unwrap_or(""), lang);

    match tk {
        "history.npc_event" => resolve_npc_event_text(ev, locale, lang, gd, db),
        "history.tick_death" if !a.is_empty() => Some(match lang {
            Lang::Vi if !realm.is_empty() => format!("{a} ({realm}) đã tọa hóa."),
            Lang::Vi => format!("{a} đã tọa hóa."),
            Lang::Zh if !realm.is_empty() => format!("{a}（{realm}）坐化陨落。"),
            Lang::Zh => format!("{a}坐化陨落。"),
            Lang::En if !realm.is_empty() => format!("{a} ({realm}) passed away."),
            Lang::En => format!("{a} passed away."),
        }),
        "history.tick_breakthrough" if !a.is_empty() => Some(match lang {
            Lang::Vi if !realm.is_empty() => format!("Tin đồn: {a} vừa đột phá {realm}."),
            Lang::Vi => format!("Tin đồn: {a} vừa đột phá cảnh giới."),
            Lang::Zh if !realm.is_empty() => format!("传闻：{a}刚刚突破至{realm}。"),
            Lang::Zh => format!("传闻：{a}刚刚突破境界。"),
            Lang::En if !realm.is_empty() => format!("Rumour: {a} broke through to {realm}."),
            Lang::En => format!("Rumour: {a} achieved a breakthrough."),
        }),
        "history.sect_feud" | "history.sect_pact" => {
            let s1 = resolve_entity_name(param_str(ev, &["s1"]), db);
            let s2 = resolve_entity_name(param_str(ev, &["s2"]), db);
            if s1.is_empty() || s2.is_empty() {
                return None;
            }
            let is_feud = tk == "history.sect_feud";
            Some(match (lang, is_feud) {
                (Lang::Vi, true) => format!("{s1} và {s2} trở mặt thành thù."),
                (Lang::Vi, false) => format!("{s1} và {s2} kết minh ước."),
                (Lang::Zh, true) => format!("{s1}与{s2}反目成仇。"),
                (Lang::Zh, false) => format!("{s1}与{s2}缔结盟约。"),
                (Lang::En, true) => format!("{s1} and {s2} fell into a bitter feud."),
                (Lang::En, false) => format!("{s1} and {s2} forged an alliance pact."),
            })
        }
        "history.tick_npc_marriage" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi if !place.is_empty() => format!("{a} và {b} kết thành đạo lữ tại {place}."),
            Lang::Vi => format!("{a} và {b} kết thành đạo lữ."),
            Lang::Zh if !place.is_empty() => format!("{a}与{b}在{place}结为道侣。"),
            Lang::Zh => format!("{a}与{b}结为道侣。"),
            Lang::En if !place.is_empty() => {
                format!("{a} and {b} became Dao companions at {place}.")
            }
            Lang::En => format!("{a} and {b} became Dao companions."),
        }),
        "history.tick_duel_kill" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi if !place.is_empty() => {
                format!("{a} chém chết {b} trong trận đại chiến tại {place}.")
            }
            Lang::Vi => format!("{a} chém chết {b} trong trận đại chiến."),
            Lang::Zh if !place.is_empty() => format!("{a}于{place}激战斩杀{b}。"),
            Lang::Zh => format!("{a}于激战中斩杀{b}。"),
            Lang::En if !place.is_empty() => format!("{a} slew {b} in a duel at {place}."),
            Lang::En => format!("{a} slew {b} in a fatal duel."),
        }),
        "history.tick_duel" if !a.is_empty() && !b.is_empty() => {
            let winner = resolve_entity_name(param_str(ev, &["winner_name", "winner"]), db);
            Some(match lang {
                Lang::Vi if !place.is_empty() && !winner.is_empty() => {
                    format!("{a} và {b} đại chiến tại {place}; {winner} thắng.")
                }
                Lang::Vi => format!("{a} và {b} đại chiến."),
                Lang::Zh if !place.is_empty() && !winner.is_empty() => {
                    format!("{a}与{b}于{place}激战，{winner}胜出。")
                }
                Lang::Zh => format!("{a}与{b}展开激战。"),
                Lang::En if !place.is_empty() && !winner.is_empty() => {
                    format!("{a} and {b} clashed at {place}; {winner} prevailed.")
                }
                Lang::En if !winner.is_empty() => {
                    format!("{a} and {b} clashed in a duel; {winner} prevailed.")
                }
                Lang::En => format!("{a} and {b} clashed in a duel."),
            })
        }
        "history.province_blight" | "history.province_raid" | "history.province_beast_tide" => {
            let prov = param_str(ev, &["province"])?;
            Some(match (tk, lang) {
                ("history.province_blight", Lang::Vi) => format!("Dịch hại tràn qua {prov}."),
                ("history.province_blight", Lang::Zh) => format!("疫害席卷{prov}。"),
                ("history.province_blight", Lang::En) => format!("Blight swept across {prov}."),
                ("history.province_raid", Lang::Vi) => format!("Cướp phá ở {prov}."),
                ("history.province_raid", Lang::Zh) => format!("劫匪侵扰{prov}。"),
                ("history.province_raid", Lang::En) => format!("Raiders struck {prov}."),
                (_, Lang::Vi) => format!("Thú triều đổ vào {prov}."),
                (_, Lang::Zh) => format!("兽潮涌入{prov}。"),
                (_, Lang::En) => format!("A beast tide poured into {prov}."),
            })
        }
        "history.player_born" if !a.is_empty() => Some(match lang {
            Lang::Vi if !place.is_empty() => format!("{a} bước lên con đường tu tiên tại {place}."),
            Lang::Vi => format!("{a} bước lên con đường tu tiên."),
            Lang::Zh if !place.is_empty() => format!("{a}于{place}踏上修仙之路。"),
            Lang::Zh => format!("{a}踏上修仙之路。"),
            Lang::En if !place.is_empty() => {
                format!("{a} stepped onto the path of cultivation at {place}.")
            }
            Lang::En => format!("{a} stepped onto the path of cultivation."),
        }),
        "history.sect_works" => {
            let sect = resolve_entity_name(param_str(ev, &["sect"]), db);
            let work = first_data_str(ev.data.as_ref(), &["work"])
                .and_then(|slug| super::localize_work_slug(slug, locale, lang, gd))
                .or_else(|| param_str(ev, &["work"]).map(str::to_owned))
                .unwrap_or_default();
            let prov = param_str(ev, &["province"]).unwrap_or("");
            (!sect.is_empty() && !work.is_empty()).then(|| match lang {
                Lang::Vi if !prov.is_empty() => format!("{sect} xây {work} tại {prov}."),
                Lang::Vi => format!("{sect} xây dựng {work}."),
                Lang::Zh if !prov.is_empty() => format!("{sect}在{prov}兴建{work}。"),
                Lang::Zh => format!("{sect}兴建{work}。"),
                Lang::En if !prov.is_empty() => format!("{sect} built {work} in {prov}."),
                Lang::En => format!("{sect} built {work}."),
            })
        }
        "history.tie_end.partner_died" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("Mối duyên giữa {a} và {b} kết thúc khi một bên tọa hóa."),
            Lang::Zh => format!("{a}与{b}之缘因故人陨落而终。"),
            Lang::En => format!("The bond between {a} and {b} ended with a partner's passing."),
        }),
        "history.tie_end.evicted" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} dần xa cách."),
            Lang::Zh => format!("{a}与{b}渐行渐远。"),
            Lang::En => format!("{a} and {b} drifted apart."),
        }),
        "history.tie_end.avenged" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("Ân oán giữa {a} và {b} đã được báo thù."),
            Lang::Zh => format!("{a}与{b}之仇终得清算。"),
            Lang::En => format!("The feud between {a} and {b} was settled in vengeance."),
        }),
        "history.tie_end_part" | "history.tie_end" if !a.is_empty() && !b.is_empty() => {
            Some(match lang {
                Lang::Vi if tk_label.is_empty() => format!("{a} và {b} chia tay."),
                Lang::Vi => format!("{a} và {b} đoạn tuyệt quan hệ ({tk_label})."),
                Lang::Zh if tk_label.is_empty() => format!("{a}与{b}分道扬镳。"),
                Lang::Zh => format!("{a}与{b}缘尽于此（{tk_label}）。"),
                Lang::En if tk_label.is_empty() => format!("{a} and {b} parted ways."),
                Lang::En => format!("{a} and {b} ended their tie ({tk_label})."),
            })
        }
        "history.artifact_looted" if !a.is_empty() => {
            let item = param_str(ev, &["item", "item_name"]).unwrap_or(lang.pick(
                "an artifact",
                "một kiện pháp bảo",
                "一件法宝",
            ));
            Some(match lang {
                Lang::Vi if !b.is_empty() && !place.is_empty() => {
                    format!("{a} đoạt lấy {item} từ {b} tại {place}.")
                }
                Lang::Vi if !b.is_empty() => format!("{a} đoạt lấy {item} từ {b}."),
                Lang::Vi => format!("{a} đoạt lấy {item}."),
                Lang::Zh if !b.is_empty() && !place.is_empty() => {
                    format!("{a}于{place}自{b}处夺得{item}。")
                }
                Lang::Zh if !b.is_empty() => format!("{a}自{b}处夺得{item}。"),
                Lang::Zh => format!("{a}夺得{item}。"),
                Lang::En if !b.is_empty() && !place.is_empty() => {
                    format!("{a} seized {item} from {b} at {place}.")
                }
                Lang::En if !b.is_empty() => format!("{a} seized {item} from {b}."),
                Lang::En => format!("{a} claimed {item}."),
            })
        }
        "history.coloc_bond_sworn" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} kết nghĩa kim lan."),
            Lang::Zh => format!("{a}与{b}义结金兰。"),
            Lang::En => format!("{a} and {b} swore an oath of kinship."),
        }),
        "history.coloc_rivalry_spark" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} nảy sinh hiềm khích."),
            Lang::Zh => format!("{a}与{b}结下嫌隙。"),
            Lang::En => format!("Rivalry sparked between {a} and {b}."),
        }),
        "history.coloc_duel_kill" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} giao đấu và trảm sát {b}."),
            Lang::Zh => format!("{a}于斗法中斩杀{b}。"),
            Lang::En => format!("{a} slew {b} in a fatal duel."),
        }),
        "history.coloc_duel" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} giao thủ tỷ thí."),
            Lang::Zh => format!("{a}与{b}交手切磋。"),
            Lang::En => format!("{a} and {b} clashed in a duel."),
        }),
        "history.tie_formed" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi if tk_label.is_empty() => format!("{a} và {b} kết giao đạo duyên."),
            Lang::Vi => format!("{a} và {b} kết thành {tk_label}."),
            Lang::Zh if tk_label.is_empty() => format!("{a}与{b}结下机缘。"),
            Lang::Zh => format!("{a}与{b}结为{tk_label}。"),
            Lang::En if tk_label.is_empty() => format!("{a} and {b} forged a bond."),
            Lang::En => format!("{a} and {b} became {tk_label}."),
        }),
        "history.coloc_bond" if !a.is_empty() && !b.is_empty() => {
            let renewed = ev
                .data
                .as_ref()
                .and_then(|d| d.get("renewed_bond"))
                .and_then(Value::as_bool)
                == Some(true);
            Some(match (lang, renewed) {
                (Lang::Vi, true) => format!("{a} và {b} ôn lại cựu tình."),
                (Lang::Vi, false) => format!("{a} và {b} kết giao thân thiết."),
                (Lang::Zh, true) => format!("{a}与{b}重续旧谊。"),
                (Lang::Zh, false) => format!("{a}与{b}结下深厚情谊。"),
                (Lang::En, true) => format!("{a} and {b} renewed their bond."),
                (Lang::En, false) => format!("{a} and {b} forged a close bond."),
            })
        }
        _ => None,
    }
}

fn expand_known_hydrated_event_text(
    ev: &sim_data::EventRecord,
    locale: &str,
    lang: Lang,
    gd: Option<&GameData>,
    db: Option<&WorldDb>,
) -> Option<String> {
    if (ev.event_type.as_deref() == Some("sect_treaty_signed")
        || ev.kind.as_deref() == Some("sect_treaty_signed"))
        && let Some(rendered) = super::format_sect_treaty_signed(ev, lang, db)
    {
        return Some(rendered);
    }
    let data = ev.data.as_ref();
    let text_key = ev
        .text_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| first_data_str(data, &["text_key"]));
    if let Some(tk) = text_key
        && let Some(rendered) = expand_history_event_key(tk, ev, locale, lang, gd, db)
    {
        return Some(rendered);
    }

    let prose = data.and_then(|d| d.get("prose"));
    let comp = prose
        .and_then(|p| p.get("comp_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())?;
    let a = resolve_entity_name(
        param_str(ev, &["a_name", "actor_name", "a", "actor", "winner_name"]),
        db,
    );
    let b = resolve_entity_name(
        param_str(
            ev,
            &["b_name", "target_name", "b", "target", "from", "loser_name"],
        ),
        db,
    );
    match comp {
        "trait_shift" if !a.is_empty() => {
            let old_t = param_str(ev, &["old_trait"])?;
            let new_t = param_str(ev, &["new_trait"])?;
            Some(match lang {
                Lang::Vi => format!("Tâm tính {a} chuyển từ {old_t} sang {new_t}."),
                Lang::Zh => format!("{a}心性由{old_t}转为{new_t}。"),
                Lang::En => format!("{a}'s temperament shifted from {old_t} to {new_t}."),
            })
        }
        "coloc_duel" if !a.is_empty() && !b.is_empty() => {
            let lethal = prose
                .and_then(|p| p.get("slots"))
                .and_then(|s| s.get("lethal"))
                .and_then(Value::as_bool)
                == Some(true);
            Some(match (lang, lethal) {
                (Lang::Vi, true) => format!("{a} và {b} sinh tử giao phong."),
                (Lang::Vi, false) => format!("{a} và {b} giao thủ tỷ thí."),
                (Lang::Zh, true) => format!("{a}与{b}生死相搏。"),
                (Lang::Zh, false) => format!("{a}与{b}交手切磋。"),
                (Lang::En, true) => format!("{a} and {b} fought a fatal duel."),
                (Lang::En, false) => format!("{a} and {b} clashed in a duel."),
            })
        }
        "coloc_betrayal" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} trở mặt thành thù."),
            Lang::Zh => format!("{a}与{b}反目生隙。"),
            Lang::En => format!("Rivalry erupted between {a} and {b}."),
        }),
        "coloc_bond" if !a.is_empty() && !b.is_empty() => Some(match lang {
            Lang::Vi => format!("{a} và {b} kết giao thân thiết."),
            Lang::Zh => format!("{a}与{b}结下情谊。"),
            Lang::En => format!("{a} and {b} forged a bond."),
        }),
        _ => None,
    }
}

fn fallback_text_key_label(ev: &sim_data::EventRecord) -> String {
    let text_key = ev
        .text_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| first_data_str(ev.data.as_ref(), &["text_key"]));
    let Some(tk) = text_key else {
        return String::new();
    };
    let a = param_str(ev, &["a_name", "actor_name", "a", "actor", "winner_name"]).unwrap_or("");
    let b = param_str(
        ev,
        &["b_name", "target_name", "b", "target", "from", "loser_name"],
    )
    .unwrap_or("");
    let label = tk.rsplit('.').next().unwrap_or(tk).replace('_', " ");
    if !a.is_empty() && !b.is_empty() {
        format!("{a} · {b} ({label})")
    } else if !a.is_empty() {
        format!("{a} ({label})")
    } else {
        label
    }
}
