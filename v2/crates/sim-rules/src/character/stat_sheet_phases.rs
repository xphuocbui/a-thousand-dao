//! 8-phase `StatSheet` pipeline execution (`build`, `build_with_context`, `build_numeric`,
//! `build_combat_pre_item`, and `clone_and_apply_items`).

use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};

use super::beasts::mount_mod;
use super::linh_can::{self, LinhCan};
use super::stat_sheet::{
    DEFAULT_SEALING_EXHAUSTION_PCT, ModKind, ModSource, SheetContext, StatSheet,
};
use super::traits::{
    add_mods as trait_add_mods, add_mods_numeric as trait_add_mods_numeric,
    effects_from_game_data as trait_effects_from_gd,
};
use crate::cultivation::cong_phap::{self, CongPhapConfig};
use crate::cultivation::edges;
use crate::items::{self, is_artifact_local};

/// Pure free-function entry point building a full-Breakdown [`StatSheet`] with `extra_mods`.
#[must_use]
pub fn build(gd: &GameData, person: &PersonRecord, extra_mods: &[ModSource]) -> StatSheet {
    let ctx = SheetContext::default();
    build_with_context(gd, person, &ctx, extra_mods)
}

/// Full 8-phase [`StatSheet`] build with injected [`SheetContext`] and `extra_mods`.
#[must_use]
pub fn build_with_context(
    gd: &GameData,
    person: &PersonRecord,
    ctx: &SheetContext<'_>,
    extra_mods: &[ModSource],
) -> StatSheet {
    let mut sheet = StatSheet::new(gd, false, false);
    run_phases(&mut sheet, person, gd, ctx, extra_mods, false);
    sheet
}

/// Fast numeric-only integer-grid [`StatSheet`] build.
#[must_use]
pub fn build_numeric(person: &PersonRecord, gd: &GameData, ctx: &SheetContext<'_>) -> StatSheet {
    let mut sheet = StatSheet::new(gd, true, false);
    run_phases(&mut sheet, person, gd, ctx, &[], false);
    sheet
}

/// Pre-item combat [`StatSheet`] stopping before Phase 7 (mount & sealing exhaustion folded into pre-item sums).
#[must_use]
pub fn build_combat_pre_item(
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
) -> StatSheet {
    let mut sheet = StatSheet::new(gd, true, true);
    run_phases(&mut sheet, person, gd, ctx, &[], true);
    sheet.finalize_pre_item_split();
    sheet
}

pub(super) fn run_phases(
    sheet: &mut StatSheet,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
    extra_mods: &[ModSource],
    stop_pre_item: bool,
) {
    let lc = LinhCan::from_person(person);
    sheet.merge_held_effects(ctx.held_effects);

    // Phase 1: LinhCan pairs+variants -> Dao Do -> tech Side-Trees -> Masteries -> Way -> effect lines
    sheet.push_phase("phase1_roots_dao");
    let pair_pct = linh_can::pair_bonus_pct(gd);
    if pair_pct != 0.0 {
        for pair in linh_can::generating_pairs(&lc, gd) {
            let src = format!(
                "Tương sinh: {} → {}",
                linh_can::element_name(gd, &pair.from),
                linh_can::element_name(gd, &pair.to)
            );
            sheet.add_mod(ModSource::plain(src, "cultivation_speed_pct", pair_pct));
        }
    }
    for (vname, line) in linh_can::all_variant_lines(&lc, gd) {
        sheet.add_mod(ModSource::plain(
            format!("Biến dị: {vname}"),
            line.stat,
            line.value,
        ));
    }
    for m in ctx
        .dao_do_mods
        .iter()
        .chain(ctx.side_tree_tech_mods.iter())
        .chain(ctx.mastery_mods.iter())
        .chain(ctx.way_mods.iter())
    {
        sheet.add_mod(m.clone());
    }
    apply_effect_static_lines(sheet, gd);

    // Phase 2: Perks & Protagonist edge
    sheet.push_phase("phase2_edges");
    for m in edges::perk_mods(person, gd) {
        sheet.add_mod(m);
    }
    let edge_on = ctx
        .edge_override
        .unwrap_or_else(|| person.has_edge.unwrap_or(false));
    if edge_on {
        for m in edges::protagonist_mods(person, gd) {
            sheet.add_mod(m);
        }
    }

    // Phase 3: Formations
    sheet.push_phase("phase3_formations");
    apply_phase3_formations(sheet, person, gd, ctx);

    // Phase 4: Traits & Tribulation buffs
    sheet.push_phase("phase4_traits_tribulation");
    let has_person_traits = !person.traits.is_empty() || person.npc_traits.is_some();
    let owned_te = if ctx.trait_effects.is_none() && has_person_traits && !gd.traits.is_empty() {
        Some(trait_effects_from_gd(gd))
    } else {
        None
    };
    if let Some(te) = ctx.trait_effects.or(owned_te.as_ref()) {
        if sheet.is_numeric_mode() {
            for (stat, value, scope) in trait_add_mods_numeric(person, te, &lc) {
                sheet.add_mod(ModSource::scoped("", stat, value, ModKind::General, scope));
            }
        } else {
            for row in trait_add_mods(gd, person, te, &lc) {
                sheet.add_mod(ModSource::scoped(
                    row.source,
                    row.stat,
                    row.value,
                    ModKind::General,
                    row.scope,
                ));
            }
        }
    }
    if let Some(raw) = &person.tribulation_buffs {
        apply_nested_mods_val(
            sheet,
            &DataVal::from_json(raw),
            "tribulation_tempered",
            ModKind::Tribulation,
        );
    }

    // Phase 5: CongPhap (reads effective can_cot & ngo_tinh mid-build!)
    sheet.push_phase("phase5_cong_phap");
    if !person.techniques.is_empty() {
        let eff_cc = sheet.effective("can_cot", person);
        let eff_nt = sheet.effective("ngo_tinh", person);
        let loaded_cp;
        let cp_cfg = if let Some(cfg) = ctx.cong_phap_config {
            cfg
        } else {
            loaded_cp = CongPhapConfig::from_game_data(gd);
            &loaded_cp
        };
        for line in cong_phap::bonus_lines(person, gd, &lc, eff_cc, eff_nt, cp_cfg) {
            sheet.add_mod(ModSource::plain(line.source, line.stat, line.value));
        }
    }

    // Phase 6: Capabilities, Ties, Quests, Interactions, Sect halls
    sheet.push_phase("phase6_social_halls");
    apply_phase6_social_and_halls(sheet, person, gd, ctx);

    // Caller-injected extra modifiers applied in sorted deterministic order.
    let mut sorted_extra: Vec<&ModSource> = extra_mods.iter().collect();
    sorted_extra.sort_by(|a, b| {
        a.stat
            .cmp(&b.stat)
            .then_with(|| a.source.cmp(&b.source))
            .then_with(|| a.value.to_bits().cmp(&b.value.to_bits()))
    });
    for m in sorted_extra {
        sheet.add_mod(m.clone());
    }

    if stop_pre_item {
        sheet.push_phase("phase8_mount_exhaustion");
        apply_phase8_mount_and_exhaustion(sheet, person, gd, ctx);
        return;
    }

    // Phase 7: Controlled worn artifacts, sets, and item side-trees
    sheet.push_phase("phase7_items_sets");
    apply_phase7_items(sheet, person, gd, ctx);

    // Phase 8: Mount, Sealing Exhaustion, and post-item sheet_from effects
    sheet.push_phase("phase8_mount_exhaustion_sheet_from");
    apply_phase8_mount_and_exhaustion(sheet, person, gd, ctx);
    apply_phase8_post_item_sheet_from(sheet, gd);
}

fn apply_effect_static_lines(sheet: &mut StatSheet, gd: &GameData) {
    let held = sheet.held_effects().to_vec();
    for ename in held {
        let base = ename.split(" (").next().unwrap_or(ename.as_str());
        let Some(eid) = gd.combat_effects.id_of(base) else {
            continue;
        };
        let Some(eff) = gd.combat_effects.get(eid) else {
            continue;
        };
        if eff.not_run {
            continue;
        }
        for line in &eff.lines {
            sheet.add_mod(ModSource::scoped(
                format!("Đạo Đồ: {base}"),
                line.key.clone(),
                line.value,
                ModKind::Tree,
                line.scope.clone(),
            ));
        }
    }
}

fn apply_phase3_formations(
    sheet: &mut StatSheet,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
) {
    let Some(raw) = &person.formations else {
        return;
    };
    let val = DataVal::from_json(raw);
    let Some(map) = val.as_map() else {
        return;
    };
    let power = 1.0 + sheet.total("formation_power_pct") / 100.0;
    let has_cap14 = has_capability(person, 14);
    let has_cap15 = has_capability(person, 15);
    let tran_lv = person
        .skills
        .as_ref()
        .and_then(|s| s.get("tran_phap"))
        .map_or(0.0, |v| v.level as f64);
    let cap15_extra = if has_cap15 {
        crate::dao::capability_param_f64(gd, 15, "extra_levels", 1.0)
    } else {
        0.0
    };
    let cap_lv = (tran_lv + 1.0 + cap15_extra).max(1.0);
    for (_, _, fdef) in gd.crafting_formations.formations.iter() {
        let raw_lv = map.get(&fdef.id).and_then(DataVal::as_f64).unwrap_or(0.0);
        if raw_lv <= 0.0 {
            continue;
        }
        let lv = raw_lv.min(cap_lv);
        if fdef.applies == "home" && !ctx.at_home && !has_cap14 {
            continue;
        }
        let stat = if fdef.stat == "density_bonus" {
            "home_array_density"
        } else {
            fdef.stat.as_str()
        };
        sheet.add_mod(ModSource::plain(
            format!("Trận pháp: {} level {}", fdef.name, lv as i64),
            stat,
            fdef.per_level * lv * power,
        ));
    }
}

fn apply_phase6_social_and_halls(
    sheet: &mut StatSheet,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
) {
    if has_capability(person, 2) {
        let v = if ctx.cap2_than_thuc_pct != 0.0 {
            ctx.cap2_than_thuc_pct
        } else {
            crate::dao::capability_param_f64(gd, 2, "than_thuc_pct", 20.0)
        };
        if v != 0.0 {
            sheet.add_mod(ModSource::plain("Thần Thức Phân Hóa", "than_thuc_pct", v));
        }
    }
    if has_capability(person, 4) {
        let vit_thr = gd
            .character_attributes
            .sections
            .get("derived")
            .and_then(|d| d.get("blood_commands_spirit"))
            .and_then(|b| b.get("vitality_threshold"))
            .and_then(DataVal::as_i64)
            .unwrap_or(300);
        let atk_pct = gd
            .character_attributes
            .sections
            .get("derived")
            .and_then(|d| d.get("blood_commands_spirit"))
            .and_then(|b| b.get("attack_pct"))
            .and_then(DataVal::as_f64)
            .unwrap_or(-20.0);
        if (gmath::roundf(person.vitality * 1000.0) as i64) < vit_thr {
            sheet.add_mod(ModSource::plain("Huyết Ngự Linh", "attack_pct", atk_pct));
        }
    }
    if has_capability(person, 13) {
        let v = if ctx.cap13_talisman_keep_pct != 0.0 {
            ctx.cap13_talisman_keep_pct
        } else {
            crate::dao::capability_param_f64(gd, 13, "talisman_keep_pct", 30.0)
        };
        if v != 0.0 {
            sheet.add_mod(ModSource::plain("Phù Lục Bất Tận", "talisman_keep_pct", v));
        }
    }
    if has_capability(person, 17) {
        let v = if ctx.cap17_bonus_slots != 0.0 {
            ctx.cap17_bonus_slots
        } else {
            crate::dao::capability_param_f64(gd, 17, "bonus_slots", -1.0)
        };
        if v != 0.0 {
            sheet.add_mod(ModSource::plain("Thú Hồn Hợp Thể", "bonus_slots", v));
        }
    }
    if has_capability(person, 25) {
        let dev_pct = derived_nested_f64(gd, "heart_demon_strength", "deviation_pct", 100.0);
        let threshold = derived_nested_f64(gd, "heart_demon_strength", "threshold", 50.0);
        let divisor = derived_nested_f64(gd, "heart_demon_strength", "divisor", 2.0).max(1e-6);
        sheet.add_mod(ModSource::plain(
            "Tâm Ma Hóa Lực",
            "qi_deviation_pct",
            dev_pct,
        ));
        if person.tam_ma > threshold {
            sheet.add_mod(ModSource::plain(
                "Tâm Ma Hóa Lực",
                "attack_pct",
                person.tam_ma / divisor,
            ));
        }
    }

    for row in &person.tie_rows {
        if !row.stat.is_empty() {
            let src = if row.source.is_empty() {
                "tie"
            } else {
                row.source.as_str()
            };
            sheet.add_mod(ModSource::with_kind(
                format!("Quan hệ: {src}"),
                &row.stat,
                row.value,
                ModKind::Tie,
            ));
        }
    }
    if let Some(raw) = &person.quest_boons {
        apply_nested_mods_val(
            sheet,
            &DataVal::from_json(raw),
            "Ủy thác",
            ModKind::QuestBoon,
        );
    }
    if let Some(raw) = &person.interaction_buffs {
        let val = DataVal::from_json(raw);
        if let Some(list) = val.as_list() {
            for row in list {
                if let (Some(stat), Some(num)) = (
                    row.get("stat").and_then(DataVal::as_str),
                    row.get("value").and_then(DataVal::as_f64),
                ) && num != 0.0
                {
                    let src = row
                        .get("source")
                        .and_then(DataVal::as_str)
                        .unwrap_or("Giao tế");
                    sheet.add_mod(ModSource::with_kind(src, stat, num, ModKind::Interaction));
                }
            }
        }
    }

    if let (Some(sect_halls), Some(hall_defs)) = (ctx.sect_halls, ctx.hall_defs) {
        for (hall_id, lv) in sect_halls.iter() {
            if *lv <= 0.0 {
                continue;
            }
            let Some(hdef) = hall_defs.get(hall_id) else {
                continue;
            };
            let src = format!("Sect hall: {}", hdef.name);
            for (stat, per_lv) in hdef.member_stats.iter() {
                sheet.add_mod(ModSource::plain(src.clone(), stat.clone(), per_lv * lv));
            }
            if ctx.at_sect_seat {
                for (stat, per_lv) in hdef.seat_stats.iter() {
                    sheet.add_mod(ModSource::plain(src.clone(), stat.clone(), per_lv * lv));
                }
            }
        }
    }
}

pub(super) fn apply_phase7_items(
    sheet: &mut StatSheet,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
) {
    if ctx.items.is_empty() {
        return;
    }
    let eq_cfg = ctx
        .equip_config
        .cloned()
        .unwrap_or_else(|| items::EquipConfig::from_game_data(gd));
    let base_tt = super::rules::than_thuc(person, gd, sheet).total;
    let extra_art_slots = gmath::floori(sheet.total("artifact_slots"));
    let single_art = sheet.has_flag("single_artifact");
    let ctrl = items::controlled(
        person,
        gd,
        ctx.items,
        ctx.equipped_ids,
        &items::ControlOptions {
            base_than_thuc: base_tt,
            extra_artifact_slots: extra_art_slots,
            single_artifact: single_art,
            cfg: &eq_cfg,
        },
    );
    let by_id: OrdMap<&str, &ItemRecord> = ctx.items.iter().fold(OrdMap::new(), |mut acc, it| {
        acc.insert(it.id.as_str(), it);
        acc
    });

    let mut worn_named = Vec::new();
    let labels = &gd.character_stat_labels.labels;
    let has_labels = !labels.is_empty();

    for item_id in &ctrl.used {
        let Some(item) = by_id.get(&item_id.as_str()) else {
            continue;
        };
        if item
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
            || item.reserved.unwrap_or(false)
            || item.consigned.unwrap_or(false)
        {
            continue;
        }
        if let Some(named) = item.named.as_deref()
            && !named.is_empty()
        {
            worn_named.push(named.to_owned());
        }
        let src = format!("Pháp bảo: {}", item.name.as_deref().unwrap_or("?"));
        for line in items::lines(item) {
            if is_artifact_local(&line.stat) {
                continue;
            }
            if has_labels {
                match labels.get(&line.stat) {
                    Some(lbl) if !lbl.fight_only => {}
                    _ => continue,
                }
            }
            sheet.add_mod(ModSource::with_kind(
                src.clone(),
                line.stat,
                line.value,
                ModKind::Item,
            ));
        }
    }

    for set_mod in items::active_mod_sources(gd, &worn_named, false) {
        sheet.add_mod(set_mod);
    }
    for m in ctx.side_tree_item_mods {
        sheet.add_mod(m.clone());
    }
    sheet.set_cached_control(ctrl);
}

fn apply_phase8_mount_and_exhaustion(
    sheet: &mut StatSheet,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &SheetContext<'_>,
) {
    if !ctx.beasts.is_empty()
        && let Some((name, bonus)) = mount_mod(gd, person.realm_index, ctx.beasts)
    {
        sheet.add_mod(ModSource::plain(
            format!("Tọa kỵ: {name}"),
            "travel_speed_pct",
            bonus,
        ));
    }
    if person.sealing_exhaustion_seasons > 0 {
        let pen = gd
            .crafting_talismans
            .config
            .get("phu_bao")
            .and_then(|pb| pb.get("exhaustion_cultivation_speed_pct"))
            .and_then(DataVal::as_f64)
            .unwrap_or(DEFAULT_SEALING_EXHAUSTION_PCT);
        if pen != 0.0 {
            sheet.add_mod(ModSource::plain(
                format!(
                    "Sealing Exhaustion ({} seasons)",
                    person.sealing_exhaustion_seasons
                ),
                "cultivation_speed_pct",
                pen,
            ));
        }
    }
}

pub(super) fn apply_phase8_post_item_sheet_from(sheet: &mut StatSheet, gd: &GameData) {
    let held = sheet.held_effects().to_vec();
    for ename in held {
        let base = ename.split(" (").next().unwrap_or(ename.as_str());
        let Some(eid) = gd.combat_effects.id_of(base) else {
            continue;
        };
        let Some(eff) = gd.combat_effects.get(eid) else {
            continue;
        };
        if eff.not_run {
            continue;
        }
        for sf in &eff.sheet_from {
            let val = sheet.total(&sf.from) * sf.factor;
            sheet.add_mod(ModSource::with_kind(
                format!("Đạo Đồ: {base}"),
                sf.key.clone(),
                val,
                ModKind::Tree,
            ));
        }
    }
}

fn apply_nested_mods_val(sheet: &mut StatSheet, val: &DataVal, default_src: &str, kind: ModKind) {
    let Some(list) = val.as_list() else {
        return;
    };
    for row in list {
        let src = row
            .get("source")
            .or_else(|| row.get("title"))
            .or_else(|| row.get("quest_id"))
            .and_then(DataVal::as_str)
            .unwrap_or(default_src);
        let label = if kind == ModKind::QuestBoon && !src.starts_with("Ủy thác:") {
            format!("Ủy thác: {src}")
        } else {
            src.to_owned()
        };
        if let Some(mods) = row.get("mods").and_then(DataVal::as_list) {
            for m in mods {
                if let (Some(stat), Some(num)) = (
                    m.get("stat").and_then(DataVal::as_str),
                    m.get("value").and_then(DataVal::as_f64),
                ) && !stat.is_empty()
                    && num != 0.0
                {
                    sheet.add_mod(ModSource::with_kind(label.clone(), stat, num, kind));
                }
            }
        }
    }
}

fn has_capability(person: &PersonRecord, cap_id: i64) -> bool {
    let Some(raw) = &person.capabilities else {
        return false;
    };
    let val = DataVal::from_json(raw);
    match val {
        DataVal::List(list) => list.iter().any(|v| v.as_i64() == Some(cap_id)),
        DataVal::Map(map) => map
            .get(&cap_id.to_string())
            .and_then(DataVal::as_bool)
            .unwrap_or(false),
        _ => false,
    }
}

fn derived_nested_f64(gd: &GameData, parent: &str, key: &str, default: f64) -> f64 {
    gd.character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get(parent))
        .and_then(|p| p.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}
