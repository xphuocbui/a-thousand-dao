//! Tier-2 localization overlay application (`l10n/{en,zh_CN}/quest_templates.json`),
//! dynamic Evergreen defense bounty localization (`vi`/`en`/`zh`), quest `"event"` stage
//! placeholder stamping, and bilingual completion chronicle params (`RC17-4B-02`, `RC18-4B-02`).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PersonId, SectId};
use sim_data::{DataVal, GameData, QuestRecord};
use sim_state::WorldDb;

use crate::quests::generator::QuestOffer;

const EVERGREEN_DEFENSE_TPL: &str = "evergreen_beast_tide_defense";

struct QuestSubs {
    offerer: String,
    place: String,
    target_place: String,
    target_person: String,
    adversary: String,
    sect: String,
}

impl QuestSubs {
    fn render(&self, raw: &str) -> String {
        raw.replace("{offerer}", &self.offerer)
            .replace("{place}", &self.place)
            .replace("{target_place}", &self.target_place)
            .replace("{target_person}", &self.target_person)
            .replace("{adversary}", &self.adversary)
            .replace("{sect}", &self.sect)
    }
}

fn has_locale_prefix(locale: &str, prefix: &str) -> bool {
    let t = locale.trim();
    t.eq_ignore_ascii_case(prefix)
        || (t.len() > prefix.len()
            && t.is_char_boundary(prefix.len())
            && t[..prefix.len()].eq_ignore_ascii_case(prefix)
            && matches!(t.as_bytes()[prefix.len()], b'-' | b'_'))
}

fn localized_stage_objective(kind: &str, locale: &str) -> &'static str {
    match (has_locale_prefix(locale, "zh"), kind) {
        (true, "visit") => "前往指定地点或拜会联系人。",
        (true, "deliver") => "交付所需物品或灵石。",
        (true, "defeat") => "击败目标敌手。",
        (true, "craft") => "炼制所需物品。",
        (true, "mission") => "完成指定的驻守或外派任务。",
        (true, "reach") => "达到所需修为境界。",
        (true, "event") => "处理相关机缘事件。",
        (true, _) => "完成委托目标。",
        (false, "visit") => "Travel to the designated location or contact.",
        (false, "deliver") => "Deliver the requested item or spirit stones.",
        (false, "defeat") => "Defeat the marked adversary.",
        (false, "craft") => "Craft the requested item.",
        (false, "mission") => "Complete the assigned field or remote mission.",
        (false, "reach") => "Reach the required cultivation level.",
        (false, "event") => "Resolve the linked encounter.",
        (false, _) => "Complete the commission objective.",
    }
}

fn lookup_person_or_sect_name<'a>(db: &'a WorldDb, id: &str) -> Option<&'a str> {
    if let Ok(pid) = id.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
        && !p.name.is_empty()
    {
        return Some(p.name.as_str());
    }
    lookup_sect_name(db, id)
}

fn lookup_place_name<'a>(db: &'a WorldDb, id: &str) -> Option<&'a str> {
    crate::data_cache::parse_place_id_any(id)
        .and_then(|pl| db.places.get(pl))
        .map(|p| p.name.as_str())
        .filter(|s| !s.is_empty())
}

fn lookup_sect_name<'a>(db: &'a WorldDb, id: &str) -> Option<&'a str> {
    id.strip_prefix("mk:")
        .unwrap_or(id)
        .parse::<SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .map(|s| s.name.as_str())
        .filter(|s| !s.is_empty())
}

fn lookup_region_name(db: &WorldDb, reg_id: &str, place_id: &str) -> String {
    let eff = (!reg_id.is_empty()).then_some(reg_id).or_else(|| {
        crate::data_cache::parse_place_id_any(place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.region_id.as_deref())
    });
    if let Some(rid) = eff {
        if let Some((_, r)) = db.regions.iter().find(|(_, r)| r.id == rid)
            && !r.name.is_empty()
        {
            return r.name.clone();
        }
        return rid.to_owned();
    }
    lookup_place_name(db, place_id)
        .unwrap_or(place_id)
        .to_owned()
}

struct QuestSlotIds<'a> {
    offerer_id: &'a str,
    place_id: &'a str,
    target_place_id: &'a str,
    target_person_id: &'a str,
    adversary_id: &'a str,
    sect_id: &'a str,
}

fn build_subs_from_ids(db: &WorldDb, locale: &str, ids: &QuestSlotIds<'_>) -> QuestSubs {
    let zh = has_locale_prefix(locale, "zh");
    let place = lookup_place_name(db, ids.place_id)
        .unwrap_or(ids.place_id)
        .to_owned();
    let fb_tp = if ids.target_place_id.is_empty() {
        place.as_str()
    } else {
        ids.target_place_id
    };
    let eff_sect = (!ids.sect_id.is_empty())
        .then_some(ids.sect_id)
        .or_else(|| {
            crate::data_cache::parse_place_id_any(ids.place_id)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.holder.as_ref())
                .and_then(Value::as_str)
        });
    QuestSubs {
        offerer: lookup_person_or_sect_name(db, ids.offerer_id)
            .unwrap_or(if zh { "执事" } else { "Steward" })
            .to_owned(),
        target_place: lookup_place_name(db, ids.target_place_id)
            .unwrap_or(fb_tp)
            .to_owned(),
        sect: eff_sect
            .and_then(|id| lookup_sect_name(db, id))
            .unwrap_or(if zh { "宗门" } else { "the sect" })
            .to_owned(),
        target_person: lookup_person_or_sect_name(db, ids.target_person_id)
            .or_else(|| lookup_person_or_sect_name(db, ids.adversary_id))
            .unwrap_or(if zh { "目标人物" } else { "the contact" })
            .to_owned(),
        adversary: lookup_person_or_sect_name(db, ids.adversary_id)
            .or_else(|| lookup_person_or_sect_name(db, ids.target_person_id))
            .unwrap_or(if zh {
                "敌对修士"
            } else {
                "rival cultivator"
            })
            .to_owned(),
        place,
    }
}

fn non_empty_str<'a>(map: &'a Map<String, Value>, key: &str) -> Option<&'a str> {
    map.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

fn overlay_text_list(val: Option<&DataVal>) -> Vec<&str> {
    match val {
        Some(DataVal::Str(s)) if !s.trim().is_empty() => vec![s.as_str()],
        Some(DataVal::List(items)) => items
            .iter()
            .filter_map(DataVal::as_str)
            .filter(|s| !s.trim().is_empty())
            .collect(),
        _ => Vec::new(),
    }
}

fn first_overlay_text(val: Option<&DataVal>) -> Option<&str> {
    overlay_text_list(val).into_iter().next()
}

fn is_demonic_crisis(
    db: &WorldDb,
    reg_id: &str,
    crisis_kind: Option<&str>,
    fact_id: &str,
    title: &str,
) -> bool {
    if let Some(ck) = crisis_kind {
        return ck == "demonic_incursion";
    }
    let lf = fact_id.to_ascii_lowercase();
    if lf.contains("demonic") || lf.contains("beast_tide") {
        return lf.contains("demonic");
    }
    if title.to_ascii_lowercase().contains("demonic")
        || title.contains("ma kiếp")
        || title.contains("魔劫")
    {
        return true;
    }
    !reg_id.is_empty()
        && db
            .event_store
            .get_flag(&format!(
                "flag:world|evergreen_defense_quest_region_{reg_id}"
            ))
            .and_then(|f| f.value.get("kind").and_then(Value::as_str))
            == Some("demonic_incursion")
}

fn evergreen_defense_strings(
    db: &WorldDb,
    locale: &str,
    demonic: bool,
    reg_id: &str,
    place_id: &str,
) -> (String, String, String, String) {
    let reg = lookup_region_name(db, reg_id, place_id);
    let pl = lookup_place_name(db, place_id).unwrap_or(place_id);
    let (t, o, s0, s1) = match (
        has_locale_prefix(locale, "vi"),
        has_locale_prefix(locale, "zh"),
        demonic,
    ) {
        (true, _, true) => (
            "Chống ma kiếp xâm lấn ({reg})",
            "Tuần tra và trấn thủ {pl} chống ma kiếp xâm lấn.",
            "Báo danh tại trạm phòng thủ {pl}",
            "Trấn thủ {pl} chống ma kiếp",
        ),
        (true, _, false) => (
            "Đẩy lùi thú triều ({reg})",
            "Tuần tra và trấn thủ {pl} trước thú triều.",
            "Báo danh tại trạm phòng thủ {pl}",
            "Trấn thủ {pl} trước thú triều",
        ),
        (false, true, true) => (
            "抵御魔劫入侵（{reg}）",
            "巡逻并镇守{pl}，抵御魔劫入侵。",
            "前往{pl}防线哨所报到",
            "镇守{pl}防线抵御魔劫",
        ),
        (false, true, false) => (
            "击退兽潮（{reg}）",
            "巡逻并镇守{pl}，抵御兽潮。",
            "前往{pl}防线哨所报到",
            "击退{pl}周边兽潮",
        ),
        (false, false, true) => (
            "Defend Against Demonic Incursion ({reg})",
            "Patrol and defend {pl} against the demonic incursion.",
            "Report to defense post at {pl}",
            "Hold the Demonic Incursion defense line at {pl}",
        ),
        (false, false, false) => (
            "Repel Beast Tide ({reg})",
            "Patrol and defend {pl} against the beast tide.",
            "Report to defense post at {pl}",
            "Drive back the Beast Tide around {pl}",
        ),
    };
    let sub = |raw: &str| raw.replace("{reg}", &reg).replace("{pl}", pl);
    (sub(t), sub(o), sub(s0), sub(s1))
}

fn localize_evergreen_offer(offer: &mut QuestOffer, db: &WorldDb, locale: &str) {
    let ck = offer.slots.get("crisis_kind").map(String::as_str);
    let demonic = is_demonic_crisis(
        db,
        &offer.crisis_region_id,
        ck,
        &offer.fact_id,
        &offer.title,
    );
    let (title, obj, st0, st1) = evergreen_defense_strings(
        db,
        locale,
        demonic,
        &offer.crisis_region_id,
        &offer.place_id,
    );
    offer.title = title;
    offer.objective = obj;
    if let Some(s0) = offer.stages.first_mut() {
        s0.title = st0;
    }
    if let Some(s1) = offer.stages.get_mut(1) {
        s1.title = st1;
    }
}

fn evergreen_json_demonic(db: &WorldDb, fields: &Map<String, Value>, title: &str) -> bool {
    let reg_id = non_empty_str(fields, "crisis_region_id").unwrap_or("");
    let fact_id = non_empty_str(fields, "fact_id").unwrap_or("");
    let ck = non_empty_str(fields, "crisis_kind").or_else(|| {
        fields
            .get("slots")
            .and_then(Value::as_object)
            .and_then(|s| non_empty_str(s, "crisis_kind"))
    });
    is_demonic_crisis(db, reg_id, ck, fact_id, title)
}

fn is_evergreen_json(fields: &Map<String, Value>) -> bool {
    fields
        .get("evergreen_defense_quest")
        .and_then(Value::as_bool)
        == Some(true)
        || non_empty_str(fields, "template_id") == Some(EVERGREEN_DEFENSE_TPL)
}

fn localize_evergreen_json(fields: &mut Map<String, Value>, db: &WorldDb, locale: &str) {
    let reg_id = non_empty_str(fields, "crisis_region_id")
        .unwrap_or("")
        .to_owned();
    let place_id = non_empty_str(fields, "place_id").unwrap_or("").to_owned();
    let raw_t = non_empty_str(fields, "title")
        .or_else(|| non_empty_str(fields, "name"))
        .unwrap_or("")
        .to_owned();
    let demonic = evergreen_json_demonic(db, fields, &raw_t);
    let (title, obj, st0, st1) = evergreen_defense_strings(db, locale, demonic, &reg_id, &place_id);
    fields.insert("title".to_owned(), Value::String(title.clone()));
    if fields.contains_key("name") {
        fields.insert("name".to_owned(), Value::String(title));
    }
    let patch = |val: Option<&mut Value>| {
        if let Some(Value::Array(arr)) = val {
            for (idx, lbl) in [(0, &st0), (1, &st1)] {
                if let Some(st) = arr.get_mut(idx).and_then(Value::as_object_mut) {
                    st.insert("title".to_owned(), Value::String(lbl.clone()));
                }
            }
        }
    };
    patch(fields.get_mut("stages"));
    if let Some(plan) = fields.get_mut("plan").and_then(Value::as_object_mut) {
        patch(plan.get_mut("stages"));
    }
    let st = fields.get("status").and_then(Value::as_str).unwrap_or("");
    let idx = fields.get("stage").and_then(Value::as_u64).unwrap_or(0);
    let use_s1 = matches!(st, "active" | "accepted" | "open" | "orphaned") && idx == 1;
    fields.insert(
        "objective".to_owned(),
        Value::String(if use_s1 { st1 } else { obj }),
    );
}

/// Overlays translated quest `title`, `objective`, and `stages[*].{title,text}` onto
/// a [`QuestOffer`] using `gd.l10n_record(locale, "quest_templates", &offer.template_id)`.
///
/// Evergreen defense bounties localize dynamically for `"vi"`, `"en"`, and `"zh"`.
/// Base Vietnamese (`"vi"`) is a no-op for authored templates.
pub fn localize_quest_offer(offer: &mut QuestOffer, db: &WorldDb, gd: &GameData, locale: &str) {
    if offer.evergreen_defense_quest || offer.template_id == EVERGREEN_DEFENSE_TPL {
        localize_evergreen_offer(offer, db, locale);
        return;
    }
    if has_locale_prefix(locale, "vi") || offer.template_id.is_empty() {
        return;
    }
    let tpl_id = offer.template_id.as_str();
    if gd.l10n_record(locale, "quest_templates", tpl_id).is_none() {
        return;
    }
    let slot = |k: &str| {
        offer
            .slots
            .get(k)
            .map(String::as_str)
            .filter(|s| !s.is_empty())
    };
    let stages = &offer.stages;
    let st_pl = stages
        .iter()
        .find(|s| s.place_slot == "target_place" && !s.place_id.is_empty())
        .or_else(|| {
            stages
                .iter()
                .find(|s| !s.place_id.is_empty() && s.place_id != offer.place_id)
        })
        .map(|s| s.place_id.as_str());
    let st_tp = stages
        .iter()
        .find(|s| s.target_slot == "target_person" && !s.target_id.is_empty())
        .map(|s| s.target_id.as_str());
    let st_adv = stages
        .iter()
        .find(|s| (s.target_slot == "adversary" || s.kind == "defeat") && !s.target_id.is_empty())
        .map(|s| s.target_id.as_str());
    let subs = build_subs_from_ids(
        db,
        locale,
        &QuestSlotIds {
            offerer_id: slot("offerer").unwrap_or(offer.issuer_id.as_str()),
            place_id: offer.place_id.as_str(),
            target_place_id: slot("target_place")
                .or(st_pl)
                .unwrap_or(offer.place_id.as_str()),
            target_person_id: slot("target_person")
                .or(st_tp)
                .unwrap_or(offer.target_id.as_str()),
            adversary_id: slot("adversary")
                .or(st_adv)
                .unwrap_or(offer.target_id.as_str()),
            sect_id: offer.sect_id.as_str(),
        },
    );

    if let Some(ov_name) = gd.l10n_str(locale, "quest_templates", tpl_id, "name") {
        offer.title = subs.render(ov_name);
    }
    let ov_stages = gd
        .l10n_field(locale, "quest_templates", tpl_id, "stages")
        .and_then(DataVal::as_list);
    for (idx, st) in offer.stages.iter_mut().enumerate() {
        let ov_st = ov_stages.and_then(|arr| arr.get(idx));
        if let Some(t) = ov_st
            .and_then(|v| v.get("title"))
            .and_then(DataVal::as_str)
            .filter(|s| !s.trim().is_empty())
        {
            st.title = subs.render(t);
        } else if st.title.trim().is_empty() {
            st.title = localized_stage_objective(&st.kind, locale).to_owned();
        }
        if let Some(line) = first_overlay_text(ov_st.and_then(|v| v.get("text"))) {
            st.text = subs.render(line);
        }
    }
    let ov_stake = gd.l10n_str(locale, "quest_templates", tpl_id, "stake_text");
    let ov_offer =
        first_overlay_text(gd.l10n_field(locale, "quest_templates", tpl_id, "offer_text"));
    offer.objective = ov_stake
        .or(ov_offer)
        .map(|s| subs.render(s))
        .or_else(|| {
            offer
                .stages
                .first()
                .map(|s| s.title.as_str())
                .filter(|s| !s.trim().is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| {
            let fk = offer.stage_kinds.first().map_or("", String::as_str);
            localized_stage_objective(fk, locale).to_owned()
        });
}

fn localize_stages_array(
    stages_arr: &mut [Value],
    ov_stages: Option<&[DataVal]>,
    subs: &QuestSubs,
    locale: &str,
) {
    for (idx, st_val) in stages_arr.iter_mut().enumerate() {
        let Some(st_obj) = st_val.as_object_mut() else {
            continue;
        };
        let st_kind = non_empty_str(st_obj, "kind").unwrap_or("").to_owned();
        let ov_st = ov_stages.and_then(|arr| arr.get(idx));
        if let Some(t) = ov_st
            .and_then(|v| v.get("title"))
            .and_then(DataVal::as_str)
            .filter(|s| !s.trim().is_empty())
        {
            st_obj.insert("title".to_owned(), Value::String(subs.render(t)));
        } else if non_empty_str(st_obj, "title").is_none() {
            st_obj.insert(
                "title".to_owned(),
                Value::String(localized_stage_objective(&st_kind, locale).to_owned()),
            );
        }
        let ov_texts = overlay_text_list(ov_st.and_then(|v| v.get("text")));
        if !ov_texts.is_empty() {
            let rendered: Vec<String> = ov_texts.iter().map(|s| subs.render(s)).collect();
            let first = rendered[0].clone();
            let text_val = if st_obj.get("text").is_some_and(Value::is_array) {
                Value::Array(rendered.into_iter().map(Value::String).collect())
            } else {
                Value::String(first.clone())
            };
            st_obj.insert("text".to_owned(), text_val);
            if st_obj.contains_key("text_rendered") {
                st_obj.insert("text_rendered".to_owned(), Value::String(first));
            }
        }
    }
}

fn stage_id_by_slot<'a>(
    stages: Option<&'a [Value]>,
    slot_k: &str,
    want: &str,
    alt_kind: Option<&str>,
    id_k: &str,
) -> Option<&'a str> {
    stages?.iter().find_map(|st| {
        let hit = st.get(slot_k).and_then(Value::as_str) == Some(want)
            || alt_kind.is_some_and(|k| st.get("kind").and_then(Value::as_str) == Some(k));
        hit.then(|| st.get(id_k).and_then(Value::as_str))
            .flatten()
            .filter(|s| !s.is_empty())
    })
}

fn stage_id_neq<'a>(stages: Option<&'a [Value]>, id_k: &str, exclude: &str) -> Option<&'a str> {
    stages?.iter().find_map(|st| {
        st.get(id_k)
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty() && *s != exclude)
    })
}

fn extract_subs_from_json(db: &WorldDb, fields: &Map<String, Value>, locale: &str) -> QuestSubs {
    let slots = fields.get("slots").and_then(Value::as_object);
    let stages = fields
        .get("stages")
        .and_then(Value::as_array)
        .or_else(|| fields.get("plan")?.get("stages")?.as_array())
        .map(Vec::as_slice);
    let slot = |k: &str| slots.and_then(|m| non_empty_str(m, k));
    let offerer_id = slot("offerer")
        .or_else(|| non_empty_str(fields, "issuer_id"))
        .or_else(|| non_empty_str(fields, "offerer_root_id"))
        .or_else(|| non_empty_str(fields, "offerer_id"))
        .unwrap_or("");
    let place_id = non_empty_str(fields, "place_id")
        .or_else(|| slot("offer_place"))
        .unwrap_or("");
    let sect_id = non_empty_str(fields, "sect_id")
        .or_else(|| non_empty_str(fields, "offerer_sect_id"))
        .or_else(|| slot("offerer_sect"))
        .unwrap_or("");
    let target_place_id = non_empty_str(fields, "target_place_id")
        .or_else(|| slot("target_place"))
        .or_else(|| stage_id_by_slot(stages, "place_slot", "target_place", None, "place_id"))
        .or_else(|| stage_id_neq(stages, "place_id", place_id))
        .unwrap_or(place_id);
    let target_person_id = slot("target_person")
        .or_else(|| stage_id_by_slot(stages, "target_slot", "target_person", None, "target_id"))
        .or_else(|| non_empty_str(fields, "target_id"))
        .or_else(|| stage_id_neq(stages, "target_id", offerer_id))
        .unwrap_or("");
    let adversary_id = slot("adversary")
        .or_else(|| non_empty_str(fields, "adversary_root_id"))
        .or_else(|| non_empty_str(fields, "adversary_id"))
        .or_else(|| {
            stage_id_by_slot(
                stages,
                "target_slot",
                "adversary",
                Some("defeat"),
                "target_id",
            )
        })
        .or_else(|| non_empty_str(fields, "target_id"))
        .unwrap_or("");
    build_subs_from_ids(
        db,
        locale,
        &QuestSlotIds {
            offerer_id,
            place_id,
            target_place_id,
            target_person_id,
            adversary_id,
            sect_id,
        },
    )
}

/// Overlays translated quest `title`, `objective`, and `stages[*].{title,text}` onto a
/// persisted board slot or active `QuestRecord` JSON map (including pre-baked Y200 VI boards).
///
/// Evergreen defense bounties localize dynamically for `"vi"`, `"en"`, and `"zh"`.
/// Base Vietnamese (`"vi"`) is a no-op for authored templates.
pub fn localize_quest_json(
    fields: &mut Map<String, Value>,
    db: &WorldDb,
    gd: &GameData,
    locale: &str,
) {
    if is_evergreen_json(fields) {
        localize_evergreen_json(fields, db, locale);
        return;
    }
    if has_locale_prefix(locale, "vi") {
        return;
    }
    let Some(tpl_id) = non_empty_str(fields, "template_id").map(str::to_owned) else {
        return;
    };
    if gd.l10n_record(locale, "quest_templates", &tpl_id).is_none() {
        return;
    }

    let subs = extract_subs_from_json(db, fields, locale);
    let ov_name = gd
        .l10n_str(locale, "quest_templates", &tpl_id, "name")
        .map(|s| subs.render(s));
    let ov_stake = gd
        .l10n_str(locale, "quest_templates", &tpl_id, "stake_text")
        .map(|s| subs.render(s));
    let ov_offers: Vec<String> =
        overlay_text_list(gd.l10n_field(locale, "quest_templates", &tpl_id, "offer_text"))
            .into_iter()
            .map(|s| subs.render(s))
            .collect();
    let ov_stages = gd
        .l10n_field(locale, "quest_templates", &tpl_id, "stages")
        .and_then(DataVal::as_list);

    let patch_text_keys = |map: &mut Map<String, Value>, set_title: bool| {
        if let Some(ref title) = ov_name {
            if set_title {
                map.insert("title".to_owned(), Value::String(title.clone()));
            }
            if map.contains_key("name") {
                map.insert("name".to_owned(), Value::String(title.clone()));
            }
        }
        if let Some(ref stake) = ov_stake
            && map.contains_key("stake_text")
        {
            map.insert("stake_text".to_owned(), Value::String(stake.clone()));
        }
        if !ov_offers.is_empty() && map.contains_key("offer_text") {
            let val = if map.get("offer_text").is_some_and(Value::is_array) {
                Value::Array(ov_offers.iter().cloned().map(Value::String).collect())
            } else {
                Value::String(ov_offers[0].clone())
            };
            map.insert("offer_text".to_owned(), val);
        }
        if let Some(Value::Array(arr)) = map.get_mut("stages") {
            localize_stages_array(arr, ov_stages, &subs, locale);
        }
    };
    patch_text_keys(fields, true);
    if let Some(Value::Object(plan)) = fields.get_mut("plan") {
        patch_text_keys(plan, false);
    }

    let status = fields.get("status").and_then(Value::as_str).unwrap_or("");
    let sidx = fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as usize;
    let st_title = |i: usize| -> Option<String> {
        fields
            .get("stages")?
            .as_array()?
            .get(i)?
            .as_object()
            .and_then(|st| non_empty_str(st, "title"))
            .map(str::to_owned)
    };
    let progressed = matches!(status, "active" | "accepted" | "open" | "orphaned") && sidx > 0;
    let objective = progressed
        .then(|| st_title(sidx))
        .flatten()
        .or(ov_stake)
        .or_else(|| ov_offers.first().cloned())
        .or_else(|| st_title(0))
        .unwrap_or_else(|| {
            let k = fields
                .get("stage_kinds")
                .and_then(|v| v.get(0))
                .and_then(Value::as_str);
            localized_stage_objective(k.unwrap_or(""), locale).to_owned()
        });
    fields.insert("objective".to_owned(), Value::String(objective));
}

fn fields_to_json_map(fields: &OrdMap<String, Value>) -> Map<String, Value> {
    fields.iter().map(|(k, v)| (k.clone(), v.clone())).collect()
}

/// Stamps `quest_template_id` and resolved placeholder `subs` onto a synthetic `qev_*` pending
/// event payload so `events::l10n_overlay` resolves all `269/269` quest `"event"` stages cleanly
/// (`RC18-4B-02`, `IC-W18-M2-04`).
pub(crate) fn stamp_quest_event_subs(
    db: &WorldDb,
    rec: &QuestRecord,
    obj: &mut Map<String, Value>,
) {
    let fmap = fields_to_json_map(&rec.fields);
    let q_tid = non_empty_str(&fmap, "template_id").unwrap_or("");
    let stage_u = obj.get("stage_idx").or_else(|| obj.get("stage")).and_then(Value::as_u64);
    if !q_tid.is_empty() {
        obj.insert("quest_template_id".to_owned(), json!(q_tid));
    }
    let s = extract_subs_from_json(db, &fmap, "en");
    let entry = obj.entry("subs".to_owned()).or_insert_with(|| json!({}));
    if !entry.is_object() {
        *entry = json!({});
    }
    if let Some(m) = entry.as_object_mut() {
        if !q_tid.is_empty() {
            m.insert("quest_template_id".to_owned(), json!(q_tid));
        }
        if let Some(u) = stage_u {
            m.insert("stage_idx".to_owned(), json!(u.to_string()));
        }
        for (k, v) in [
            ("offerer", s.offerer),
            ("place", s.place),
            ("target_place", s.target_place),
            ("target_person", s.target_person),
            ("adversary", s.adversary),
            ("sect", s.sect),
        ] {
            if non_empty_str(m, k).is_none() {
                m.insert(k.to_owned(), Value::String(v));
            }
        }
    }
}

/// Builds deterministic bilingual `text_params` (`en`, `vi`, optional `zh_CN`) for
/// `quest_completed` and `quest_orphaned_completed` chronicle records (`RC18-4B-02`, `IC-W18-M2-04`).
#[must_use]
pub(crate) fn quest_completed_text_params(
    db: &WorldDb,
    rec: &QuestRecord,
    title_raw: &str,
    orphaned: bool,
) -> OrdMap<String, Value> {
    let fmap = fields_to_json_map(&rec.fields);
    let tpl_id = non_empty_str(&fmap, "template_id").unwrap_or("");
    let (title_en, title_vi, title_zh) = if is_evergreen_json(&fmap) {
        let reg = non_empty_str(&fmap, "crisis_region_id").unwrap_or("");
        let pl = non_empty_str(&fmap, "place_id").unwrap_or("");
        let dem = evergreen_json_demonic(db, &fmap, title_raw);
        (
            evergreen_defense_strings(db, "en", dem, reg, pl).0,
            evergreen_defense_strings(db, "vi", dem, reg, pl).0,
            Some(evergreen_defense_strings(db, "zh_CN", dem, reg, pl).0),
        )
    } else {
        let cached = crate::data_cache::get_cached_story_data();
        let res = |loc: &str| {
            cached
                .as_ref()
                .and_then(|c| {
                    c.l10n_overlays
                        .resolve_str(loc, "quest_templates", tpl_id, "name")
                })
                .map(|raw| extract_subs_from_json(db, &fmap, loc).render(raw))
        };
        (
            res("en").unwrap_or_else(|| title_raw.to_owned()),
            title_raw.to_owned(),
            res("zh_CN"),
        )
    };
    let (ep, vp, zp) = if orphaned {
        (
            "Completed orphaned quest: ",
            "Hoàn thành ủy thác vô chủ: ",
            "完成无主委托：",
        )
    } else {
        ("Completed quest: ", "Hoàn thành ủy thác: ", "完成委托：")
    };
    let mut tp = OrdMap::new();
    tp.insert("en".to_owned(), json!(format!("{ep}{title_en}")));
    tp.insert("vi".to_owned(), json!(format!("{vp}{title_vi}")));
    if let Some(zh) = title_zh {
        tp.insert("zh_CN".to_owned(), json!(format!("{zp}{zh}")));
    }
    tp
}
