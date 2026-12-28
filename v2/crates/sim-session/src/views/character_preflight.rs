//! Maps pure `sim_world::build_gen::preflight::analyze_person` diagnostics onto `BuildPreflightDto`
//! and derives additive pre-fight telegraph hints (`E12`/`E14`/`E16`) for `FighterLookDto`.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{
    BuildPreflightDto, PreflightRootLockDto, PreflightScopedMatchDto, PreflightStanceClashDto,
    PreflightStrippedArtDto,
};
use sim_core::ItemId;
use sim_data::{
    CombatArtDef, CombatEffectDef, CombatItemDef, CombatWardDef, DataVal, EffectCondDef, GameData,
    ItemRecord, PersonRecord,
};
use sim_rules::character::{LinhCan, StatSheet};
use sim_rules::cultivation::cong_phap::{CongPhapConfig, slotted_with_gd};
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::build_gen::preflight::{PreflightReport, analyze_person, short_eff_name};

use crate::views::fight::fight_compile::fight_compile_extra::{
    resolve_tech_template, tpl_abilities, tpl_effects,
};
use crate::views::{equipped_slot_map, humanize_stat_or_art_label, item_template_id, len_u32};

/// Builds a typed [`BuildPreflightDto`] for `person` using the pure `sim-world` preflight analyzer.
#[must_use]
pub(crate) fn build_character_preflight(
    person: &PersonRecord,
    gd: &GameData,
    db: Option<&WorldDb>,
    sheet: Option<&StatSheet>,
) -> Option<BuildPreflightDto> {
    let report = analyze_person(person, gd, db, sheet);
    Some(map_report_to_dto(&report, gd))
}

fn resolve_art_display_name(gd: &GameData, art_id: &str, fallback_name: &str) -> String {
    if !fallback_name.trim().is_empty() && fallback_name != art_id {
        return fallback_name.to_owned();
    }
    gd.combat_arts
        .get_by_key(art_id)
        .map(|a| a.name.as_str())
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| humanize_stat_or_art_label(art_id))
}

fn map_report_to_dto(report: &PreflightReport, gd: &GameData) -> BuildPreflightDto {
    let stripped_arts = report
        .stripped_art_ids
        .iter()
        .map(|art_id| {
            let reason = report.stripped_art_reasons.get(art_id);
            PreflightStrippedArtDto {
                art_id: art_id.clone(),
                art_name: resolve_art_display_name(gd, art_id, ""),
                only_tag: reason.map_or_else(String::new, |r| r.only_tag.clone()),
                source_name: reason.map_or_else(String::new, |r| r.source_name.clone()),
            }
        })
        .collect();

    let root_locked_arts = report
        .root_locked_arts
        .iter()
        .map(|lock| PreflightRootLockDto {
            art_id: lock.art_id.clone(),
            art_name: resolve_art_display_name(gd, &lock.art_id, &lock.art_name),
            elem: lock.elem.clone(),
            elem_key: lock.elem_key.clone(),
            gate: lock.gate.clone(),
            required: lock.required,
            current: lock.current,
            adapted_copy: lock.adapted_copy,
        })
        .collect();

    let scoped_matches = report
        .scoped_matches
        .iter()
        .map(|m| {
            let source_name = report
                .notable_matches
                .get(&m.source_id)
                .or_else(|| report.item_matches.get(&m.source_id))
                .map(|g| g.source_name.as_str())
                .filter(|s| !s.trim().is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| humanize_stat_or_art_label(&m.source_id));
            PreflightScopedMatchDto {
                source_id: m.source_id.clone(),
                source_name,
                stat: m.stat.clone(),
                scope: m.scope.clone(),
                matched_art_ids: m.matched_art_ids.clone(),
                matched_art_count: len_u32(m.matched_art_count),
                inactive: m.inactive,
            }
        })
        .collect();

    let stance_clashes = report
        .stance_clashes
        .iter()
        .map(|cl| PreflightStanceClashDto {
            art_a: cl.art_a.clone(),
            art_b: cl.art_b.clone(),
            name_a: resolve_art_display_name(gd, &cl.art_a, &cl.name_a),
            name_b: resolve_art_display_name(gd, &cl.art_b, &cl.name_b),
            group: cl.group.clone(),
            reason: cl.reason.clone(),
        })
        .collect();

    let coexisting_stance_labels = report
        .coexisting_stance_pairs
        .iter()
        .map(|pair| {
            let na = resolve_art_display_name(gd, &pair.art_a, &pair.name_a);
            let nb = resolve_art_display_name(gd, &pair.art_b, &pair.name_b);
            format!("{na} + {nb}")
        })
        .collect();

    let clock_conflict_summaries = report
        .clock_conflicts
        .iter()
        .map(|ck| {
            if ck.window > 0.0 && ck.cd.is_finite() {
                format!("{} ({:.1}s > {:.1}s)", ck.source_name, ck.cd, ck.window)
            } else {
                ck.source_name.clone()
            }
        })
        .collect();

    let stat_override_summaries = report
        .stat_overrides
        .values()
        .map(|ov| {
            let stat_label = humanize_stat_or_art_label(&ov.stat);
            format!(
                "{stat_label}: {:.0} -> {} ({})",
                ov.before, ov.after, ov.source_name
            )
        })
        .collect();

    BuildPreflightDto {
        total_art_count: len_u32(report.total_art_count),
        active_art_count: len_u32(report.active_art_count),
        active_art_ratio: report.active_art_ratio.clone(),
        active_art_ids: report.active_art_ids.clone(),
        stripped_arts,
        root_locked_arts,
        adapted_art_ids: report.adapted_art_ids.clone(),
        has_zero_offense: report.has_zero_offense,
        scoped_matches,
        phantom_companion_sources: report.phantom_companion_sources.clone(),
        dead_healing: report.dead_healing,
        stance_clashes,
        coexisting_stance_labels,
        clock_conflict_summaries,
        stat_override_summaries,
        error_count: len_u32(report.error_count),
        warning_count: len_u32(report.warning_count),
        positive_count: len_u32(report.positive_count),
        is_clean: report.is_clean,
    }
}

/// Additive pre-fight combat telegraph hints embedded on [`sim_api::FighterLookDto`].
pub(crate) struct FighterTelegraphs {
    pub(crate) death_refusal_source: Option<String>,
    pub(crate) threshold_notches: Option<Vec<f32>>,
    pub(crate) has_dipper: bool,
    pub(crate) has_soul_art: bool,
    pub(crate) ward_intents: Option<Vec<String>>,
}

const REFUSAL_KWS: &[&str] = &[
    "nine wicks",
    "grave silk",
    "blood debt",
    "s2a a11 blood ward",
    "last breath",
    "refuse down",
    "ash rebirth",
    "last blossom",
    "nirvana of the red wall",
    "pawn the pearl",
    "the lamp stays lit",
];
const WARD_INTENT_ORDER: &[&str] = &["canopy", "reflect", "reserved", "drain", "cast"];

struct WardEntry(String, String, String, String, f64);

fn first_non_empty(a: &str, b: &str) -> String {
    let t = a.trim();
    if t.is_empty() { b.trim() } else { t }.to_owned()
}

fn ward_stub(id: String) -> WardEntry {
    WardEntry(id, String::new(), String::new(), String::new(), 0.0)
}

fn ward_entry_from_def(cw: &CombatWardDef) -> WardEntry {
    let fs = |k: &str| cw.fields.get(k).and_then(DataVal::as_str).unwrap_or("");
    let cd = cw.fields.get("cooldown").and_then(DataVal::as_f64);
    WardEntry(
        cw.id.trim().to_owned(),
        cw.name.trim().to_owned(),
        first_non_empty(fs("model"), fs("kind")),
        first_non_empty(fs("intent"), fs("ward_intent")),
        cd.unwrap_or(0.0),
    )
}

fn dv_str<'a>(a: &'a DataVal, b: &'a DataVal, k: &str) -> &'a str {
    let v = a.get(k).or_else(|| b.get(k));
    v.and_then(DataVal::as_str).unwrap_or("")
}

fn ward_entry_from_dataval(dv: &DataVal) -> Option<WardEntry> {
    let f = dv.get("fields").filter(|x| x.as_map().is_some());
    let f = f.unwrap_or(dv);
    let wid = dv_str(dv, f, "id").trim();
    let wn = dv_str(dv, f, "name").trim();
    if wid.is_empty() && wn.is_empty() {
        return None;
    }
    let cd = f.get("cooldown").or_else(|| dv.get("cooldown"));
    Some(WardEntry(
        wid.to_owned(),
        wn.to_owned(),
        first_non_empty(dv_str(f, dv, "model"), dv_str(f, dv, "kind")),
        first_non_empty(dv_str(f, dv, "intent"), dv_str(f, dv, "ward_intent")),
        cd.and_then(DataVal::as_f64).unwrap_or(0.0),
    ))
}

fn resolve_ward_by_id(gd: &GameData, pref: Option<&CombatItemDef>, id: &str) -> Option<WardEntry> {
    let t = id.trim();
    if t.is_empty() {
        return None;
    }
    let eq = |cw: &CombatWardDef| {
        cw.id.trim().eq_ignore_ascii_case(t) || cw.name.trim().eq_ignore_ascii_case(t)
    };
    pref.and_then(|c| c.wards.iter().find(|w| eq(w)))
        .or_else(|| {
            gd.combat_items
                .iter()
                .find_map(|(_, _, c)| c.wards.iter().find(|w| eq(w)))
        })
        .map(ward_entry_from_def)
        .or_else(|| {
            gd.combat_bases.iter().find_map(|(_, _, b)| {
                b.common_ward_obj
                    .as_ref()
                    .and_then(ward_entry_from_dataval)
                    .filter(|e| e.0.eq_ignore_ascii_case(t) || e.1.eq_ignore_ascii_case(t))
            })
        })
        .or_else(|| {
            gd.combat_items
                .get_by_key(t)
                .and_then(|c| c.wards.first())
                .map(ward_entry_from_def)
        })
}

fn non_empty_trimmed(raw: Option<&str>) -> Option<String> {
    raw.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn push_unique(dst: &mut Vec<String>, raw: &str) {
    let t = raw.trim();
    if !t.is_empty() && !dst.iter().any(|s| s == t) {
        dst.push(t.to_owned());
    }
}

fn lookup_item<'a>(db: &'a WorldDb, item_id: &str) -> Option<&'a ItemRecord> {
    let iid = parse_prefixed_id::<ItemId>("i", item_id)
        .or_else(|| item_id.trim().parse::<ItemId>().ok())?;
    db.items.get(iid)
}

fn matches_refusal_kw(raw: &str) -> bool {
    let norm = raw.trim().to_ascii_lowercase().replace(['-', '_'], " ");
    REFUSAL_KWS.iter().any(|kw| norm.contains(kw))
}

fn add_notch(bucket: &mut BTreeSet<i32>, val: f64) {
    if val.is_finite() && (0.04..=0.96).contains(&val) {
        bucket.insert((val * 100.0).round() as i32);
    }
}

fn collect_dv_hp_notches(val: &DataVal, bucket: &mut BTreeSet<i32>) {
    match val {
        DataVal::Map(m) => {
            if matches!(
                m.get("read").and_then(DataVal::as_str),
                Some("own.hp_share" | "foe.hp_share")
            ) && let Some(v) = m.get("value").and_then(DataVal::as_f64)
            {
                add_notch(bucket, v);
            }
            for child in m.values() {
                collect_dv_hp_notches(child, bucket);
            }
        }
        DataVal::List(arr) => {
            for item in arr {
                collect_dv_hp_notches(item, bucket);
            }
        }
        _ => {}
    }
}

fn collect_cond_hp_notches(cond: &EffectCondDef, bucket: &mut BTreeSet<i32>) {
    if matches!(cond.read.as_deref(), Some("own.hp_share" | "foe.hp_share"))
        && let Some(v) = cond.value.as_ref().and_then(DataVal::as_f64)
    {
        add_notch(bucket, v);
    }
    for sub in &cond.any {
        collect_cond_hp_notches(sub, bucket);
    }
}

fn art_has_refuse_down(def: &CombatArtDef) -> bool {
    if let Some(DataVal::List(efs)) = def.fields.get("effects") {
        for ef in efs {
            if let DataVal::Map(m) = ef
                && let Some(DataVal::List(acts)) = m.get("do")
                && acts
                    .iter()
                    .any(|a| matches!(a, DataVal::Map(am) if am.contains_key("refuse_down")))
            {
                return true;
            }
        }
    }
    def.fields
        .get("rule")
        .and_then(DataVal::as_str)
        .is_some_and(|r| {
            let low = r.to_ascii_lowercase();
            low.contains("refuse") || low.contains("1 hp") || low.contains("1 health")
        })
}

fn effect_has_refuse_down(def: &CombatEffectDef) -> bool {
    let verb_hit = def
        .records
        .iter()
        .any(|r| r.actions.iter().any(|a| a.verb == "refuse_down"));
    let low = def.rule.to_ascii_lowercase();
    verb_hit
        || low.contains("refuse_down")
        || low.contains("refuse a lethal")
        || low.contains("refuse defeat")
}

fn art_is_soul(def: &CombatArtDef) -> bool {
    let f = &def.fields;
    let conv_soul = matches!(
        f.get("convert"),
        Some(DataVal::Map(m))
            if m.get("to")
                .and_then(DataVal::as_str)
                .is_some_and(|s| s.eq_ignore_ascii_case("soul"))
    );
    def.element.eq_ignore_ascii_case("soul")
        || def
            .tags
            .iter()
            .any(|t| t.trim().eq_ignore_ascii_case("soul"))
        || f.get("dtype")
            .and_then(DataVal::as_str)
            .is_some_and(|d| d.eq_ignore_ascii_case("soul"))
        || f.get("soul_pct").and_then(DataVal::as_f64).unwrap_or(0.0) > 0.0
        || f.get("soul_part").and_then(DataVal::as_f64).unwrap_or(0.0) > 0.0
        || conv_soul
}

fn classify_ward_intent(w: &WardEntry) -> &'static str {
    match w.3.trim().to_ascii_lowercase().as_str() {
        "canopy" => return "canopy",
        "reflect" | "thorns" => return "reflect",
        "reserved" => return "reserved",
        "drain" => return "drain",
        "cast" => return "cast",
        _ => {}
    }
    let wid = w.0.trim().to_ascii_lowercase();
    match wid.as_str() {
        "s2a-a6-spirit-parasol-canopy" => return "canopy",
        "s2a-a3-counter-thorns-shell"
        | "s2a-a5-dipper-parry-ward"
        | "s2a-a14-storm-screen-ward" => return "reflect",
        "s2a-a4-cornerstone-reserved-ward" => return "reserved",
        "s2a-a1-pear-blossom-ward" | "s2a-a9-silence-ward" => return "drain",
        "s2a-a2-simmer-lid-cast-ward" | "s2a-a11-blood-ward" => return "cast",
        _ => {}
    }
    let model = w.2.trim().to_ascii_lowercase();
    let hay = format!("{wid} {}", w.1.trim().to_ascii_lowercase());
    let any = |ks: &[&str]| ks.iter().any(|k| hay.contains(k));
    if any(&["canopy", "parasol"]) {
        "canopy"
    } else if any(&["thorn", "reflect", "parry", "mirror", "counter"]) {
        "reflect"
    } else if model == "reserved" || any(&["reserved", "cornerstone"]) {
        "reserved"
    } else if model == "drain" || any(&["drain", "frost-veil"]) {
        "drain"
    } else if model == "cast" || any(&["cast", "simmer"]) {
        "cast"
    } else if model == "per_hit" {
        "reflect"
    } else if model == "shield" && w.4 > 0.0 {
        "cast"
    } else {
        "drain"
    }
}

fn collect_fighter_loadout(
    p: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> (Vec<String>, Vec<String>, Vec<WardEntry>) {
    let (mut arts, mut effects, mut wards) = (Vec::new(), Vec::new(), Vec::new());
    if let Some(diag) = p.diagram.as_ref() {
        for s in &diag.slots {
            if let Some(aid) = s.art_id.as_deref() {
                push_unique(&mut arts, aid);
            }
        }
        for aid in &diag.placement {
            push_unique(&mut arts, aid);
        }
    }
    if let Some(data) = gd {
        let rep = analyze_person(p, data, Some(db), None);
        for aid in rep.active_art_ids.iter().chain(&rep.stripped_art_ids) {
            push_unique(&mut arts, aid);
        }
        for lk in &rep.root_locked_arts {
            push_unique(&mut arts, &lk.art_id);
        }
        for &nid in &p.tree_nodes {
            if let Some(nd) = data.dao_do_map.nodes.iter().find(|n| n.id == nid)
                && let Some(ef) = nd.effect.as_deref()
            {
                push_unique(&mut effects, &short_eff_name(ef));
            }
        }
        if let Some(Value::Object(mmap)) = p.dao_do_masteries.as_ref() {
            for opt_id in mmap.values().filter_map(Value::as_str) {
                for g in data.dao_do_masteries.groups.values() {
                    if let Some(o) = g.options.iter().find(|o| o.id == opt_id) {
                        push_unique(&mut effects, &short_eff_name(&o.effect));
                    }
                }
            }
        }
        if let Some(Value::Object(wmap)) = p.way_nodes_open.as_ref() {
            for (wid, v) in wmap {
                let (Some(way), Some(arr)) = (data.dao_ways.get_by_key(wid), v.as_array()) else {
                    continue;
                };
                for lid in arr.iter().filter_map(|x| x.as_u64().map(|n| n as u32)) {
                    if let Some(nd) = way.nodes.iter().find(|n| n.local_id == lid)
                        && let Some(ef) = nd.effect.as_deref()
                    {
                        push_unique(&mut effects, &short_eff_name(ef));
                    }
                }
            }
        }
    }
    let tech_keys: Vec<String> = if let Some(data) = gd {
        slotted_with_gd(
            p,
            &LinhCan::from_person(p),
            &CongPhapConfig::from_game_data(data),
            data,
        )
    } else {
        let mut ks = Vec::new();
        for k in [p.main_tech.as_deref(), p.second_tech.as_deref()]
            .into_iter()
            .flatten()
            .chain(p.aux_tech.iter().map(String::as_str))
        {
            push_unique(&mut ks, k);
        }
        ks
    };
    for key in &tech_keys {
        let Some(tr) = p.techniques.get(key) else {
            continue;
        };
        let layer = tr.layer.or(tr.level).unwrap_or(1);
        if let Some(def) = tr.def.as_deref() {
            for ev in &def.effects {
                let nm = ev.as_str().or_else(|| {
                    (layer >= ev.get("unlock_layer").and_then(Value::as_i64).unwrap_or(1))
                        .then(|| {
                            ev.get("name")
                                .or_else(|| ev.get("id"))
                                .and_then(Value::as_str)
                        })
                        .flatten()
                });
                if let Some(s) = nm {
                    push_unique(&mut effects, &short_eff_name(s));
                }
            }
        } else if let Some(data) = gd
            && let Some(tpl) = resolve_tech_template(data, key, tr)
        {
            for (aid, ul) in tpl_abilities(tpl) {
                if (layer as f64) >= ul {
                    push_unique(&mut arts, &aid);
                }
            }
            for (ef, ul) in tpl_effects(tpl) {
                if layer >= ul {
                    push_unique(&mut effects, &short_eff_name(&ef));
                }
            }
        }
        if let Some(data) = gd {
            let tid = tr
                .def
                .as_deref()
                .map(|d| d.tech_id.as_str())
                .filter(|s| !s.is_empty())
                .unwrap_or(key.as_str());
            if let Some(list) = data.combat_library_meta.tech_effects.get(tid) {
                for te in list {
                    if layer >= i64::from(te.unlock_layer) {
                        push_unique(&mut effects, &short_eff_name(&te.name));
                    }
                }
            }
        }
    }
    for (_, item_id) in equipped_slot_map(p).iter() {
        let Some(it) = lookup_item(db, item_id) else {
            continue;
        };
        let named_key = non_empty_trimmed(it.named.as_deref());
        let has_named = named_key.is_some();
        let cit = gd.and_then(|data| {
            named_key
                .as_deref()
                .or_else(|| item_template_id(it))
                .and_then(|k| data.combat_items.get_by_key(k))
        });
        if let Some(arr) = it.wards.as_ref().and_then(Value::as_array) {
            for e in arr {
                if let Some(s) = non_empty_trimmed(e.as_str()) {
                    let entry = gd.and_then(|d| resolve_ward_by_id(d, cit, &s));
                    wards.push(entry.unwrap_or_else(|| ward_stub(s)));
                } else if e.is_object()
                    && let Some(mut entry) = ward_entry_from_dataval(&DataVal::from_json(e))
                {
                    if entry.2.is_empty()
                        && entry.3.is_empty()
                        && let Some(d) = gd
                    {
                        let k = if entry.0.is_empty() {
                            &entry.1
                        } else {
                            &entry.0
                        };
                        if let Some(found) = resolve_ward_by_id(d, cit, k) {
                            entry = found;
                        }
                    }
                    wards.push(entry);
                }
            }
        }
        let Some(data) = gd else {
            continue;
        };
        if let Some(cit) = cit {
            for ef in &cit.effects {
                let s = ef.as_str().or_else(|| {
                    ef.get("name")
                        .or_else(|| ef.get("id"))
                        .and_then(DataVal::as_str)
                });
                if let Some(raw) = s {
                    push_unique(&mut effects, &short_eff_name(raw));
                }
            }
            for cw in &cit.wards {
                wards.push(ward_entry_from_def(cw));
            }
        }
        if !has_named
            && let Some(base) = it.base.as_deref().map(str::trim).filter(|s| !s.is_empty())
            && let Some(bdef) = data.combat_bases.get_by_key(base)
        {
            if let Some(entry) = bdef
                .common_ward_obj
                .as_ref()
                .and_then(ward_entry_from_dataval)
            {
                wards.push(entry);
            } else if let Some(cw) = non_empty_trimmed(bdef.common_ward.as_deref()) {
                let entry = resolve_ward_by_id(data, None, &cw);
                wards.push(entry.unwrap_or_else(|| ward_stub(cw)));
            }
        }
    }
    (arts, effects, wards)
}

/// Derives pre-fight telegraph hints for [`sim_api::FighterLookDto`] from a fighter's loadout.
#[must_use]
pub(crate) fn resolve_fighter_telegraphs(
    p: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> FighterTelegraphs {
    let (arts, effects, wards) = collect_fighter_loadout(p, db, gd);
    let mut death_refusal_source = wards
        .iter()
        .find(|w| matches_refusal_kw(&w.0) || matches_refusal_kw(&w.1))
        .map(|w| {
            if !w.0.is_empty() {
                w.0.clone()
            } else {
                w.1.clone()
            }
        });
    if death_refusal_source.is_none() {
        death_refusal_source = arts
            .iter()
            .find(|a| {
                matches_refusal_kw(a)
                    || gd
                        .and_then(|d| d.combat_arts.get_by_key(a))
                        .is_some_and(art_has_refuse_down)
            })
            .cloned();
    }
    if death_refusal_source.is_none() {
        death_refusal_source = effects
            .iter()
            .find(|e| {
                matches_refusal_kw(e)
                    || gd
                        .and_then(|d| d.combat_effects.get_by_key(e))
                        .is_some_and(effect_has_refuse_down)
            })
            .cloned();
    }

    let has_dipper = arts.iter().any(|a| {
        let low = a.to_ascii_lowercase();
        low == "the-handle-points-east" || low.contains("dipper")
    });
    let has_soul_art = arts.iter().any(|a| {
        gd.and_then(|d| d.combat_arts.get_by_key(a))
            .map_or_else(|| a.to_ascii_lowercase().contains("soul"), art_is_soul)
    });

    let mut notch_set: BTreeSet<i32> = BTreeSet::new();
    let mut corpus = String::new();
    for a in &arts {
        corpus.push_str(&a.to_ascii_lowercase());
        corpus.push(' ');
        if let Some(def) = gd.and_then(|d| d.combat_arts.get_by_key(a)) {
            for k in ["guards", "steps", "empower", "effects"] {
                if let Some(v) = def.fields.get(k) {
                    collect_dv_hp_notches(v, &mut notch_set);
                }
            }
        }
    }
    for e in &effects {
        corpus.push_str(&e.to_ascii_lowercase());
        corpus.push(' ');
        if let Some(def) = gd.and_then(|d| d.combat_effects.get_by_key(e)) {
            for r in &def.records {
                for c in &r.conds {
                    collect_cond_hp_notches(c, &mut notch_set);
                }
            }
        }
    }
    for w in &wards {
        corpus.push_str(&w.0.to_ascii_lowercase());
        corpus.push(' ');
        corpus.push_str(&w.1.to_ascii_lowercase());
        corpus.push(' ');
    }
    if ["bell", "hanging-bells", "tolls", "hundred-bell"]
        .iter()
        .any(|k| corpus.contains(k))
    {
        for v in [0.75, 0.50, 0.25] {
            add_notch(&mut notch_set, v);
        }
    }
    if [
        "granary",
        "blood-debt",
        "s2a-a11",
        "low-life",
        "ash-rebirth",
    ]
    .iter()
    .any(|k| corpus.contains(k))
    {
        for v in [0.50, 0.40, 0.20] {
            add_notch(&mut notch_set, v);
        }
    }
    if has_soul_art
        || ["tide", "still-moon", "deep-lake", "brimming"]
            .iter()
            .any(|k| corpus.contains(k))
    {
        add_notch(&mut notch_set, 0.50);
    }
    let threshold_notches = (!notch_set.is_empty()).then(|| {
        notch_set
            .into_iter()
            .map(|pct| (pct as f32) / 100.0)
            .collect()
    });

    let mut intents: BTreeSet<&'static str> = wards.iter().map(classify_ward_intent).collect();
    if arts.iter().any(|a| {
        a.to_ascii_lowercase().contains("canopy")
            || gd
                .and_then(|d| d.combat_arts.get_by_key(a))
                .is_some_and(|d| {
                    d.tags
                        .iter()
                        .any(|t| t.trim().eq_ignore_ascii_case("canopy"))
                })
    }) {
        intents.insert("canopy");
    }
    let ward_intents: Vec<String> = WARD_INTENT_ORDER
        .iter()
        .copied()
        .filter(|i| intents.contains(i))
        .map(str::to_owned)
        .collect();

    FighterTelegraphs {
        death_refusal_source,
        threshold_notches,
        has_dipper,
        has_soul_art,
        ward_intents: (!ward_intents.is_empty()).then_some(ward_intents),
    }
}
