//! Extracted Succession, Tribulation, Codex, and Mercy modal helpers split from
//! `views/lifecycle*.rs` (`<= 780` LOC).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_lifecycle::SuppressedHealSourceDto;
use sim_combat::tribulation_rules::{TribulationStepConfig, sanctuary_bonus_rest_pulses};
use sim_core::{PersonId, PlaceId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::{StatSheet, khi_huyet_max};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_story::succession::{
    ASCENSION_KARMA_BONUS, DEFAULT_KNOWN_PER_KARMA, DEFAULT_REALM_KARMA,
};

use super::super::{
    Lang, extract_root_state, humanize_stat_or_art_label, is_pin_entry_active, item_template_id,
    len_u32, place_name,
};
use super::lifecycle_achievements::is_sandbox_latched;

/// Extended pre-breakthrough Tribulation fields computed from live `WorldDb` + `StatSheet`.
pub(super) struct TribulationExtras {
    pub(super) vitality: Option<f64>,
    pub(super) hp_cur: Option<f64>,
    pub(super) hp_max: Option<f64>,
    pub(super) suppressed_heal_sources: Vec<SuppressedHealSourceDto>,
    pub(super) rest_pulses: u32,
    pub(super) base_rest_pulses: u32,
    pub(super) bonus_rest_pulses: u32,
    pub(super) pavilion_label: Option<String>,
    pub(super) pavilion_fee_lt: Option<f64>,
    pub(super) protector_name: Option<String>,
    pub(super) projected_fail_tam_ma: Option<f64>,
    pub(super) place_tags: Vec<String>,
    pub(super) sanctuary_prep_mult: f64,
    pub(super) sanctuary_fee_lt: f64,
}

#[must_use]
pub(super) fn resolve_tribulation_extras(
    person: Option<&PersonRecord>,
    step_opt: Option<&TribulationStepConfig>,
    db: &WorldDb,
    gd: Option<&GameData>,
    lang: Lang,
) -> TribulationExtras {
    let base_rest_pulses = step_opt.map_or(0, |s| s.rest_pulses as u32);
    let Some(p) = person else {
        return TribulationExtras {
            vitality: None,
            hp_cur: None,
            hp_max: None,
            suppressed_heal_sources: Vec::new(),
            rest_pulses: base_rest_pulses,
            base_rest_pulses,
            bonus_rest_pulses: 0,
            pavilion_label: None,
            pavilion_fee_lt: None,
            protector_name: None,
            projected_fail_tam_ma: None,
            place_tags: Vec::new(),
            sanctuary_prep_mult: 1.0,
            sanctuary_fee_lt: 0.0,
        };
    };

    let empty_gd = GameData::empty();
    let data = gd.unwrap_or(&empty_gd);
    let sheet = super::super::fight::fight_compile::build_full_sheet(
        p,
        db,
        data,
        super::super::fight::fight_compile::CompileGraphs::default(),
    );
    let hp_max = khi_huyet_max(p, data, &sheet).total.max(0.0);
    let vitality = p.vitality.clamp(0.0, 1.0);
    let hp_cur = (hp_max * vitality).max(0.0);

    let suppressed_heal_sources = collect_suppressed_heal_sources(p, &sheet, db, data, lang);

    // Pavilion (`tinh_that`) quote at current location.
    let loc_id = p
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let mut pavilion_label = None;
    let mut pavilion_fee_lt = None;
    let mut pav_backlash_mult = 1.0_f64;
    if let (Some(loc), Ok(pid)) = (loc_id, p.id.parse::<PersonId>())
        && let Some(gp) = db.great_projects.get(loc)
        && gp.kind == "tinh_that"
        && sim_world::provinces::is_gp_complete_active(gp)
        && sim_world::provinces::check_gp_access(db, gp, pid).is_ok()
    {
        let eff_r = gp.refinement.max(0) as f64;
        let bl_c = data
            .great_projects
            .kinds
            .get_by_key("tinh_that")
            .and_then(|k| k.perk.get("backlash_c"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.25);
        pav_backlash_mult = (1.0 / (1.0 + bl_c * (1.0 + eff_r))).clamp(0.5, 1.0);
        let fee = sim_world::provinces::compute_gp_use_fee(db, gd, gp, pid).max(0) as f64;
        let lbl = gp
            .custom_name_en
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| {
                lang.pick("Breakthrough Pavilion", "Tĩnh Thất Đột Phá", "突破静室")
                    .to_owned()
            });
        pavilion_label = Some(lbl);
        pavilion_fee_lt = Some(fee);
    }

    let sanctuary_prep_mult = if pavilion_label.is_some() {
        (1.0 + (1.0 - pav_backlash_mult)).clamp(1.0, 1.5)
    } else {
        1.0
    };
    let sanctuary_fee_lt = pavilion_fee_lt.unwrap_or(0.0);
    let rest_scale = step_opt.map_or(10.0, |s| s.sanctuary_rest_pulse_scale);
    let bonus_rest_pulses = sanctuary_bonus_rest_pulses(sanctuary_prep_mult, rest_scale) as u32;
    let rest_pulses = base_rest_pulses.saturating_add(bonus_rest_pulses);

    let protector_name = find_colocated_protector_name(p, db);
    let prot_mult = if protector_name.is_some() { 0.70 } else { 1.0 };
    let base_fail_gain = data
        .cultivation_realms_meta
        .sections
        .get("breakthrough")
        .and_then(|s| s.get("fail_tam_ma"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);
    let projected_fail_tam_ma =
        (p.tam_ma + base_fail_gain * prot_mult * pav_backlash_mult).clamp(0.0, 100.0);

    let mut place_tags = Vec::new();
    if let Some(lid) = loc_id.and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        && let Some(pl) = db.places.get(lid)
    {
        for opt in [
            pl.kind.as_deref(),
            pl.place_type.as_deref(),
            pl.extras.get("biome").and_then(Value::as_str),
        ] {
            if let Some(s) = opt.map(str::trim).filter(|s| !s.is_empty())
                && !place_tags.iter().any(|t| t == s)
            {
                place_tags.push(s.to_owned());
            }
        }
        if let Some(arr) = pl.extras.get("tags").and_then(Value::as_array) {
            for tv in arr {
                if let Some(s) = tv.as_str().map(str::trim).filter(|s| !s.is_empty())
                    && !place_tags.iter().any(|t| t == s)
                {
                    place_tags.push(s.to_owned());
                }
            }
        }
    }

    TribulationExtras {
        vitality: Some(vitality),
        hp_cur: Some(hp_cur),
        hp_max: Some(hp_max),
        suppressed_heal_sources,
        rest_pulses,
        base_rest_pulses,
        bonus_rest_pulses,
        pavilion_label,
        pavilion_fee_lt,
        protector_name,
        projected_fail_tam_ma: Some(projected_fail_tam_ma),
        place_tags,
        sanctuary_prep_mult,
        sanctuary_fee_lt,
    }
}

fn collect_suppressed_heal_sources(
    p: &PersonRecord,
    sheet: &StatSheet,
    db: &WorldDb,
    gd: &GameData,
    lang: Lang,
) -> Vec<SuppressedHealSourceDto> {
    let mut out = Vec::new();
    for (key, en, vi, zh) in [
        ("healing_pct", "Healing Power", "Hiệu Suất Hồi Phục", "治疗效果"),
        (
            "health_regen_inc_pct",
            "HP Regeneration",
            "Hồi Khí Huyết",
            "气血回复",
        ),
        ("leech_hp_pct", "Vitality Leech", "Hấp Huyết", "吸血"),
    ] {
        let val = sheet.total(key);
        if val > 0.01 {
            out.push(SuppressedHealSourceDto {
                id: key.to_owned(),
                label: lang.pick(en, vi, zh).to_owned(),
                category: "stat".to_owned(),
                detail: format!("+{val:.0}%"),
            });
        }
    }
    if let Some(diag) = p.diagram.as_ref() {
        let art_ids: Vec<&str> = if !diag.slots.is_empty() {
            diag.slots
                .iter()
                .filter_map(|s| s.art_id.as_deref())
                .collect()
        } else {
            diag.placement
                .iter()
                .map(String::as_str)
                .filter(|s| !s.is_empty())
                .collect()
        };
        for aid in art_ids {
            if let Some(def) = gd.combat_arts.get_by_key(aid)
                && (def
                    .tags
                    .iter()
                    .any(|t| matches!(t.as_str(), "heal" | "healing" | "regen"))
                    || def.group.eq_ignore_ascii_case("heal"))
                && !out.iter().any(|x| x.id == aid)
            {
                out.push(SuppressedHealSourceDto {
                    id: aid.to_owned(),
                    label: def.name.clone(),
                    category: "art".to_owned(),
                    detail: lang
                        .pick("Suppressed in tribulation", "Bị áp chế khi độ kiếp", "渡劫期间被压制")
                        .to_owned(),
                });
            }
        }
    }
    for &iid in db.items_by_owner(&p.id) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.kind.as_deref() == Some("pill")
            && crate::views::is_item_not_lost_or_destroyed(it)
            && let Some(tpl) = item_template_id(it)
            && let Some(rec) = gd.items_recipes.recipes.get_by_key(tpl)
            && rec.combat_belt.is_some()
            && rec
                .effect
                .get("type")
                .and_then(DataVal::as_str)
                .is_some_and(|t| t.contains("heal") || t.contains("hp"))
            && !out.iter().any(|x| x.id == tpl)
        {
            out.push(SuppressedHealSourceDto {
                id: tpl.to_owned(),
                label: it.name.clone().unwrap_or_else(|| rec.name.clone()),
                category: "pill".to_owned(),
                detail: lang
                    .pick("Combat belt heal pill", "Đan hồi phục đai chiến", "战带疗伤丹")
                    .to_owned(),
            });
        }
    }
    out
}

fn find_colocated_protector_name(p: &PersonRecord, db: &WorldDb) -> Option<String> {
    let loc = p.location_id.as_deref().filter(|s| !s.trim().is_empty())?;
    let pid = p.id.parse::<PersonId>().ok()?;
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let is_bond = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| {
                m.get("su_do").is_some_and(is_pin_entry_active)
                    || m.get("dao_lu").is_some_and(is_pin_entry_active)
            });
        if !is_bond {
            continue;
        }
        let other = if tie.a == p.id { &tie.b } else { &tie.a };
        if let Some(o) = other.parse::<PersonId>().ok().and_then(|id| db.people.get(id))
            && o.alive
            && o.location_id.as_deref() == Some(loc)
        {
            return Some(o.name.clone());
        }
    }
    None
}

/// Computes itemized fresh Karma earned this life (`realm`, `discoveries`, `ascension`).
#[must_use]
pub(super) fn compute_fresh_karma_breakdown(
    person: Option<&PersonRecord>,
    peak_realm_index: i32,
    ascended: bool,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> BTreeMap<String, i32> {
    let mut out = BTreeMap::new();
    let mode_ok = matches!(session.playthrough_mode.as_str(), "continue" | "mortal");
    let birth_ok = person.is_none_or(|p| p.birth_mode.as_deref() == Some("thien_dinh"));
    if !mode_ok || !birth_ok || session.cheated || is_sandbox_latched(db) {
        return out;
    }
    let r_idx = peak_realm_index.clamp(0, 4) as usize;
    let realm_k = gd
        .and_then(|d| d.meta_codex.realm_karma.get(r_idx).copied())
        .map(|v| v as i32)
        .unwrap_or(DEFAULT_REALM_KARMA[r_idx] as i32);
    let eff_realm_k = if session.is_heir_life && i64::from(peak_realm_index) <= session.start_realm_this_life {
        0
    } else {
        realm_k
    };
    if eff_realm_k > 0 {
        out.insert("realm".to_owned(), eff_realm_k);
    }
    let known_count = session
        .knowledge
        .get("known")
        .and_then(Value::as_object)
        .map_or(0_i64, |m| {
            m.values().filter(|v| **v != Value::Bool(false)).count() as i64
        });
    let per = DEFAULT_KNOWN_PER_KARMA.max(1);
    let disc_k = (known_count / per) as i32;
    if disc_k > 0 {
        out.insert("discoveries".to_owned(), disc_k);
    }
    if ascended {
        out.insert("ascension".to_owned(), ASCENSION_KARMA_BONUS as i32);
    }
    out
}

/// Resolves heir dossier fields (`roots_label`, `traits`, `perks`, `dao_way`).
#[must_use]
pub(super) fn resolve_heir_dossier(
    cand: &PersonRecord,
    gd: Option<&GameData>,
) -> (Option<String>, Vec<String>, Vec<String>, Option<String>) {
    let root = extract_root_state(cand);
    let mut elems: Vec<(&String, f64)> = root
        .variants
        .iter()
        .chain(root.elements.iter())
        .filter(|(_, v)| v.is_finite() && **v > 0.0)
        .map(|(k, &v)| (k, v))
        .collect();
    elems.sort_by(|a, b| b.1.total_cmp(&a.1).then_with(|| a.0.cmp(b.0)));
    let roots_label = (!elems.is_empty()).then(|| {
        elems
            .iter()
            .take(5)
            .map(|(k, v)| format!("{} {:.0}", humanize_stat_or_art_label(k), v))
            .collect::<Vec<_>>()
            .join(" · ")
    });

    let mut traits = Vec::new();
    let mut push_tr = |cat: &str, tid: &str| {
        if tid.is_empty() || traits.len() >= 8 {
            return;
        }
        let lbl = gd
            .and_then(|d| {
                d.traits
                    .get_by_key(&format!("{cat}:{tid}"))
                    .or_else(|| d.traits.get_by_key(tid))
            })
            .map(|d| d.name.clone())
            .unwrap_or_else(|| humanize_stat_or_art_label(tid));
        if !traits.contains(&lbl) {
            traits.push(lbl);
        }
    };
    if let Some(nt) = cand.npc_traits.as_ref() {
        for t in &nt.personality {
            push_tr("personality", t);
        }
        if let Some(c) = nt.calling.as_deref() {
            push_tr("calling", c);
        }
        for t in &nt.talent {
            push_tr("talent", &t.id);
        }
        for t in &nt.fate {
            push_tr("fate", t);
        }
    }

    let perk_defs = gd.and_then(|d| {
        d.character_edges
            .sections
            .get("perks")
            .and_then(DataVal::as_list)
    });
    let mut perks = Vec::new();
    for pv in &cand.perks {
        if let Some(pid) = pv
            .as_str()
            .or_else(|| pv.get("id").and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            let lbl = perk_defs
                .and_then(|list| {
                    list.iter()
                        .find(|d| d.get("id").and_then(DataVal::as_str) == Some(pid))
                        .and_then(|d| d.get("name").and_then(DataVal::as_str))
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .unwrap_or_else(|| humanize_stat_or_art_label(pid));
            if !perks.contains(&lbl) {
                perks.push(lbl);
            }
        }
    }

    let dao_way = cand
        .ways_unlocked
        .as_ref()
        .and_then(|v| {
            v.as_array()
                .and_then(|arr| arr.first())
                .and_then(Value::as_str)
                .or_else(|| v.as_object().and_then(|m| m.keys().next().map(String::as_str)))
        })
        .or(cand.avatar_way_id.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|wid| {
            gd.and_then(|d| d.dao_ways.get_by_key(wid))
                .map(|w| w.name.clone())
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| humanize_stat_or_art_label(wid))
        });

    (roots_label, traits, perks, dao_way)
}

/// Resolves escrowed abode info `(place_name, grade, reattune_fee_lt)` for Succession.
#[must_use]
pub(super) fn resolve_succession_abode_escrow(
    person: Option<&PersonRecord>,
    db: &WorldDb,
) -> (Option<String>, Option<i32>, Option<f64>) {
    let Some(p) = person else {
        return (None, None, None);
    };
    let grade = p.abode_grade.unwrap_or(0);
    let home = p
        .home_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    if grade <= 0 || home.is_none() {
        return (None, None, None);
    }
    let pname = place_name(db, home);
    let fee = 50.0 * f64::from(1_u32 << ((grade - 1).clamp(0, 4) as u32));
    (pname, Some(grade as i32), Some(fee))
}

/// Computes Codex achievement eligibility `(ok, reasons)`.
#[must_use]
pub(super) fn codex_achievement_eligibility(
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
) -> (bool, Vec<String>) {
    let mut reasons = Vec::new();
    if session.cheated {
        reasons.push("cheated".to_owned());
    }
    if is_sandbox_latched(db) {
        reasons.push("sandbox_latched".to_owned());
    }
    if matches!(session.playthrough_mode.as_str(), "observer" | "sandbox") {
        reasons.push(format!("mode_{}", session.playthrough_mode));
    }
    if let Some(p) = player
        && p.birth_mode.as_deref() != Some("thien_dinh")
    {
        reasons.push("custom_birth_mode".to_owned());
    }
    (reasons.is_empty(), reasons)
}

/// Counts living close pinned ties of `opponent_id` (excluding `player_id`) and builds mercy
/// consequence summary lines for `PendingModalPayload::Mercy`.
#[must_use]
pub(super) fn resolve_mercy_modal_extras(
    pending_mercy: &Value,
    opponent_id: &str,
    player_id: &str,
    db: &WorldDb,
    lang: Lang,
) -> (Vec<String>, u32) {
    const CLOSE_PINS: [&str; 7] = [
        "dao_lu",
        "spouse",
        "su_do",
        "kin",
        "ket_nghia",
        "sworn",
        "patron",
    ];
    let close_ties = opponent_id
        .parse::<PersonId>()
        .ok()
        .map_or(0_u32, |opp_pid| {
            let mut count = 0_usize;
            for &tid in db.ties_by_person(opp_pid) {
                let Some(tie) = db.ties.get(tid) else {
                    continue;
                };
                let other = if tie.a == opponent_id { &tie.b } else { &tie.a };
                if other == player_id {
                    continue;
                }
                let is_close = tie
                    .pin
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|m| {
                        CLOSE_PINS
                            .iter()
                            .any(|k| m.get(*k).is_some_and(is_pin_entry_active))
                    });
                if is_close
                    && other
                        .parse::<PersonId>()
                        .ok()
                        .and_then(|oid| db.people.get(oid))
                        .is_some_and(|o| o.alive)
                {
                    count += 1;
                }
            }
            len_u32(count)
        });

    let mut effect_lines: Vec<String> = pending_mercy
        .get("effect_lines")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if effect_lines.is_empty() {
        effect_lines.push(
            lang.pick(
                "Spare: opponent lives; may owe mercy debt.",
                "Tha mạng: đối thủ sống sót; có thể mang ân tình.",
                "放过：对手存活，可能欠下恩情。",
            )
            .to_owned(),
        );
        effect_lines.push(
            lang.pick(
                "Rob: seize carried stones/loot; breeds enmity.",
                "Cướp đoạt: lấy linh thạch/vật phẩm; kết oán sâu.",
                "掠夺：夺取灵石与宝物，结下深仇。",
            )
            .to_owned(),
        );
        effect_lines.push(if close_ties > 0 {
            match lang {
                Lang::Vi => format!(
                    "Kết liễu: đối thủ bỏ mạng; {close_ties} thân nhân/sư môn có thể truy sát báo thù."
                ),
                Lang::Zh => format!("斩杀：对手身陨；{close_ties} 位至亲或师门可能结仇报复。"),
                Lang::En => format!(
                    "Execute: opponent slain; {close_ties} close tie(s) may swear vendetta."
                ),
            }
        } else {
            lang.pick(
                "Execute: opponent slain; no close ties alerted.",
                "Kết liễu: đối thủ bỏ mạng; không có thân nhân gần.",
                "斩杀：对手身陨，无至亲察觉。",
            )
            .to_owned()
        });
    }
    (effect_lines, close_ties)
}
