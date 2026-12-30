//! Extracted Succession, Tribulation, Codex, and Mercy modal helpers split from
//! `views/lifecycle*.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_api::view_lifecycle::{AchievementEligibilityDto, SuppressedHealSourceDto};
use sim_combat::tribulation_rules::{
    TribulationStepConfig, is_tribulation_enabled, sanctuary_bonus_rest_pulses,
};
use sim_core::{PersonId, PlaceId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::{StatSheet, khi_huyet_max};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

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
    pub(super) pavilion_affordable: Option<bool>,
    pub(super) pavilion_backlash_mult: Option<f64>,
    pub(super) protector_name: Option<String>,
    pub(super) protector_tu_vi_loss_mult: Option<f64>,
    pub(super) protector_tam_ma_gain_mult: Option<f64>,
    pub(super) backlash_after_fail: Option<f64>,
    pub(super) projected_fail_tam_ma: Option<f64>,
    pub(super) projected_fail_tam_ma_gain: Option<f64>,
    pub(super) burn_life_available: bool,
    pub(super) burn_life_combined_chance: Option<f64>,
    pub(super) place_tags: Vec<String>,
    pub(super) sanctuary_prep_mult: f64,
    pub(super) sanctuary_fee_lt: f64,
    pub(super) sanctuary_affordable: bool,
}

/// Bundled inputs for [`resolve_tribulation_extras`] (keeps arg count lean, zero `#[allow]`).
pub(super) struct TribulationExtrasArgs<'a> {
    pub(super) person: Option<&'a PersonRecord>,
    pub(super) step_opt: Option<&'a TribulationStepConfig>,
    pub(super) is_peak_realm: bool,
    pub(super) db: &'a WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) lang: Lang,
    pub(super) precomputed_sheet: Option<&'a sim_rules::character::stat_sheet::StatSheet>,
    pub(super) graphs: super::super::fight::fight_compile::CompileGraphs<'a>,
}

#[must_use]
pub(super) fn resolve_tribulation_extras(args: TribulationExtrasArgs<'_>) -> TribulationExtras {
    let TribulationExtrasArgs {
        person,
        step_opt,
        is_peak_realm,
        db,
        gd,
        lang,
        precomputed_sheet,
        graphs,
    } = args;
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
            pavilion_affordable: None,
            pavilion_backlash_mult: None,
            protector_name: None,
            protector_tu_vi_loss_mult: None,
            protector_tam_ma_gain_mult: None,
            backlash_after_fail: None,
            projected_fail_tam_ma: None,
            projected_fail_tam_ma_gain: None,
            burn_life_available: false,
            burn_life_combined_chance: None,
            place_tags: Vec::new(),
            sanctuary_prep_mult: 1.0,
            sanctuary_fee_lt: 0.0,
            sanctuary_affordable: false,
        };
    };

    let empty_gd = GameData::empty();
    let data = gd.unwrap_or(&empty_gd);
    let owned_sheet;
    let sheet = match precomputed_sheet {
        Some(s) => s,
        None => {
            owned_sheet = super::super::fight::fight_compile::build_full_sheet(p, db, data, graphs);
            &owned_sheet
        }
    };
    let hp_max = khi_huyet_max(p, data, sheet).total.max(0.0);
    let vitality = p.vitality.clamp(0.0, 1.0);
    let hp_cur = (hp_max * vitality).max(0.0);

    let suppressed_heal_sources = collect_suppressed_heal_sources(p, sheet, db, data, lang);

    // Pavilion (`tinh_that`) quote at current location.
    let loc_id = p
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let default_pav_label = lang.pick("Breakthrough Pavilion", "Tĩnh Thất Đột Phá", "突破静室");
    let pav = super::super::character::character_combat_extra::read_pavilion_quote(
        p,
        db,
        data,
        default_pav_label,
    );
    let pavilion_label = pav.label.clone();
    let pavilion_fee_lt = pav.active.then_some(pav.fee_lt);
    let pavilion_affordable = pav.active.then_some(pav.affordable);
    let eff_pav_backlash = if pav.active && pav.affordable {
        pav.backlash_mult
    } else {
        1.0
    };

    // T-024 (`game_session.gd:8899-8990, 9177-9205`): Sanctuary mitigation & bonus rest pulses
    // apply ONLY at Peak Realm / Ascension (`is_peak_realm`) AND only when affordable.
    let (sanctuary_prep_mult, sanctuary_fee_lt, sanctuary_affordable, bonus_rest_pulses) =
        if is_peak_realm && pav.active {
            let raw_mult = (1.0 + (1.0 - pav.backlash_mult)).clamp(1.0, 1.5);
            let eff_mult = if pav.affordable { raw_mult } else { 1.0 };
            let rest_scale = step_opt.map_or(10.0, |s| s.sanctuary_rest_pulse_scale);
            let bonus = sanctuary_bonus_rest_pulses(eff_mult, rest_scale) as u32;
            (eff_mult, pav.fee_lt, pav.affordable, bonus)
        } else {
            (1.0, 0.0, false, 0)
        };
    let rest_pulses = base_rest_pulses.saturating_add(bonus_rest_pulses);

    let quote = gd.and_then(|d| {
        super::super::character::character_combat_extra::compute_breakthrough_quote(
            p, db, d, sheet, graphs,
        )
    });
    let protector_name = quote
        .as_ref()
        .and_then(|q| q.protector_name.clone())
        .or_else(|| {
            super::super::character::character_combat_extra::find_colocated_protector(p, db)
        });
    let (protector_tu_vi_loss_mult, protector_tam_ma_gain_mult) = if let Some(ref q) = quote {
        (q.protector_tu_vi_loss_mult, q.protector_tam_ma_gain_mult)
    } else if protector_name.is_some() {
        (0.70, 0.70)
    } else {
        (1.0, 1.0)
    };
    let (
        projected_fail_tam_ma,
        projected_fail_tam_ma_gain,
        backlash_after_fail,
        burn_life_combined,
    ) = if let Some(ref q) = quote {
        (
            q.projected_fail_tam_ma,
            q.fail_tam_ma_gain,
            q.backlash_after_fail_pct,
            q.burn_life_available
                .then_some(q.combined_chance_pct / 100.0),
        )
    } else {
        let base_fail_gain = data
            .cultivation_realms_meta
            .sections
            .get("breakthrough")
            .and_then(|s| {
                s.get("failure_tam_ma_gain")
                    .or_else(|| s.get("fail_tam_ma"))
            })
            .and_then(DataVal::as_f64)
            .unwrap_or(15.0);
        let gain = base_fail_gain * protector_tam_ma_gain_mult * eff_pav_backlash;
        let proj_tm = (p.tam_ma + gain).clamp(0.0, 100.0);
        let mut sim_p = p.clone();
        sim_p.tam_ma = proj_tm;
        let bl =
            sim_rules::cultivation::attempt::backlash_chance(&sim_p, data, sheet, eff_pav_backlash)
                .total
                .clamp(0.0, 100.0);
        (proj_tm, gain, bl, None)
    };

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
        pavilion_affordable,
        pavilion_backlash_mult: Some(eff_pav_backlash),
        protector_name,
        protector_tu_vi_loss_mult: Some(protector_tu_vi_loss_mult),
        protector_tam_ma_gain_mult: Some(protector_tam_ma_gain_mult),
        backlash_after_fail: Some(backlash_after_fail),
        projected_fail_tam_ma: Some(projected_fail_tam_ma),
        projected_fail_tam_ma_gain: Some(projected_fail_tam_ma_gain),
        burn_life_available: quote.as_ref().is_some_and(|q| q.burn_life_available),
        burn_life_combined_chance: burn_life_combined,
        place_tags,
        sanctuary_prep_mult,
        sanctuary_fee_lt,
        sanctuary_affordable,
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
        (
            "healing_pct",
            "Healing Power",
            "Hiệu Suất Hồi Phục",
            "治疗效果",
        ),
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
                        .pick(
                            "Suppressed in tribulation",
                            "Bị áp chế khi độ kiếp",
                            "渡劫期间被压制",
                        )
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
                    .pick(
                        "Combat belt heal pill",
                        "Đan hồi phục đai chiến",
                        "战带疗伤丹",
                    )
                    .to_owned(),
            });
        }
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
                .or_else(|| {
                    v.as_object()
                        .and_then(|m| m.keys().next().map(String::as_str))
                })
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

/// Computes structured Codex [`AchievementEligibilityDto`] matching v1 `game_query.gd:8757-8828`
/// plus `sandbox_latched` quarantine (`T-087`).
#[must_use]
pub(super) fn codex_achievement_eligibility_dto(
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> AchievementEligibilityDto {
    let trib_enabled = session.tribulation_enabled && gd.is_none_or(is_tribulation_enabled);
    let Some(p) = player else {
        return AchievementEligibilityDto {
            can_earn_normal: false,
            can_earn_one_life: false,
            can_earn_tribulation: false,
            birth_mode: String::new(),
            cheated: session.cheated,
            playthrough_mode: session.playthrough_mode.clone(),
            death_reloaded: session.death_reloaded,
            tribulation_enabled: trib_enabled,
            reasons: vec!["no_active_life".to_owned()],
        };
    };
    let birth_mode = p.birth_mode.clone().unwrap_or_default();
    let mode = session.playthrough_mode.clone();
    let mut reasons = Vec::new();
    let sandbox_latched = is_sandbox_latched(db);
    let storyteller_tainted =
        crate::actions::observer::observer_reclaim::is_storyteller_tainted(db);
    let observer_status = session.playthrough_status == "observer";
    let mode_blocked = matches!(mode.as_str(), "observer" | "sandbox") || observer_status;
    let fated = birth_mode == "thien_dinh";
    if !fated {
        reasons.push("custom_birth_mode".to_owned());
    }
    if session.cheated {
        reasons.push("cheated".to_owned());
    }
    if sandbox_latched {
        reasons.push("sandbox_latched".to_owned());
    }
    if storyteller_tainted {
        reasons.push("storyteller_tainted".to_owned());
    }
    if mode_blocked {
        if observer_status && mode != "observer" {
            reasons.push("mode_observer".to_owned());
        } else {
            reasons.push(format!("mode_{mode}"));
        }
    }
    let can_earn_normal =
        fated && !session.cheated && !sandbox_latched && !storyteller_tainted && !mode_blocked;
    if mode == "continue" {
        reasons.push("continue_mode".to_owned());
    } else if mode == "one_life" {
        if session.death_reloaded {
            reasons.push("death_reloaded".to_owned());
        } else if session.playthrough_id.is_empty() {
            reasons.push("missing_playthrough_id".to_owned());
        }
    }
    if !trib_enabled {
        reasons.push("tribulation_off".to_owned());
    }
    let one_life_ok =
        mode == "one_life" && !session.death_reloaded && !session.playthrough_id.is_empty();
    AchievementEligibilityDto {
        can_earn_normal,
        can_earn_one_life: can_earn_normal && one_life_ok,
        can_earn_tribulation: can_earn_normal && trib_enabled,
        birth_mode,
        cheated: session.cheated,
        playthrough_mode: mode,
        death_reloaded: session.death_reloaded,
        tribulation_enabled: trib_enabled,
        reasons,
    }
}

/// Collects sorted unique Hoa Than spirit-root tiers (`1..=5`) recorded across lives (`T-087`).
#[must_use]
pub(super) fn collect_hoa_than_root_tiers(
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
) -> Vec<i32> {
    let mut tiers = std::collections::BTreeSet::new();
    let allow_live = crate::codex_discovery::can_write_codex(session, db);
    for arr in [
        session
            .knowledge
            .get("hoa_than_root_tiers")
            .and_then(Value::as_array),
        allow_live
            .then(|| {
                player
                    .and_then(|p| p.extras.get("hoa_than_root_tiers"))
                    .and_then(Value::as_array)
            })
            .flatten(),
    ]
    .into_iter()
    .flatten()
    {
        for v in arr {
            if let Some(t) = v.as_i64()
                && (1..=5).contains(&t)
            {
                tiers.insert(t as i32);
            }
        }
    }
    if allow_live
        && let Some(t) = player.and_then(|p| {
            p.hoa_than_root_tier
                .or_else(|| p.extras.get("hoa_than_root_tier").and_then(Value::as_i64))
        })
        && (1..=5).contains(&t)
    {
        tiers.insert(t as i32);
    }
    tiers.into_iter().collect()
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
