//! Live `CharacterDetail` and `Inventory` view builders backed by 8-phase `StatSheet`.
//! `InventoryView` lives in [`character_inventory`] (`<= 780` LOC, `RC505-P3-07`).

#[path = "character_bio.rs"]
pub(crate) mod character_bio;
#[path = "character_combat_extra.rs"]
pub(crate) mod character_combat_extra;
#[path = "character_extra.rs"]
mod character_extra;
#[path = "character_fate.rs"]
mod character_fate;
#[path = "character_interact.rs"]
mod character_interact;
#[path = "character_inventory.rs"]
mod character_inventory;
#[path = "character_sheet.rs"]
mod character_sheet;

use character_extra::{
    ExtraStatMetrics, append_extra_stat_rows, build_cong_phap_slot_dto, build_tie_summaries,
    compute_natal_info, resolve_character_profile_extras,
};

pub use character_inventory::{
    InventoryQuery, build_inventory, build_inventory_with_graphs,
    build_inventory_with_graphs_for_locale,
};
pub(crate) use character_inventory::{format_item_stat_labels, market_for_place_readonly};
pub(crate) use character_sheet::build_full_character_sheet_with_graphs;
use character_sheet::{build_known_manuals, build_traits, compute_cultivation_land_factors};

use serde_json::Value;
use sim_api::{
    CharacterView, CongPhapSlotDto, EquipSlotDto, FormationSummaryDto, PlainArtEntryDto,
    StatSheetRowDto,
};
use sim_core::{Breakdown, OrdMap, PersonId, PlaceId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::character::{
    LinhCan, SheetContext, StatSheet, base_thien_phu, build_with_context, effective_talent,
    khi_huyet_max, lifespan_max, linh_luc, than_thuc,
};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::ladder::{level_cap, level_cost, rating_power_number};
use sim_rules::cultivation::rules::cultivation_rate;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::fight::fight_compile::CompileGraphs;
use super::fight::fight_compile::fight_compile_extra::resolve_diagram_id;
pub use super::resolve_portrait_path;
use super::{
    canonical_sect_rank_slug, equipped_slot_map, humanize_stat_or_art_label, place_name,
    realm_display_name, resolve_abs_season, resolve_person_id, sect_name,
};

const FALLBACK_STATS: [&str; 12] = [
    "attack_pct",
    "defense_pct",
    "health_pct",
    "linh_luc_max_pct",
    "crit_pct",
    "evade_pct",
    "cultivation_speed_pct",
    "breakthrough_chance",
    "than_thuc",
    "khi_huyet_max",
    "linh_luc_regen",
    "lifespan_max",
];

const TALENT_ROWS: [(&str, &str); 6] = [
    ("ngo_tinh", "Ngộ tính"),
    ("can_cot", "Căn cốt"),
    ("than_hon", "Thần hồn"),
    ("khi_van", "Khí vận"),
    ("dao_tam", "Đạo tâm"),
    ("mi_luc", "Mị lực"),
];

const LINH_CAN_ROWS: [(&str, &str); 5] = [
    ("moc", "Linh căn · Mộc"),
    ("hoa", "Linh căn · Hỏa"),
    ("tho", "Linh căn · Thổ"),
    ("kim", "Linh căn · Kim"),
    ("thuy", "Linh căn · Thủy"),
];

/// Builds a live [`CharacterView`] backed by `WorldDb` and `sim_rules::character::build_with_context`.
#[must_use]
pub fn build_character_detail(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<CharacterView> {
    build_character_detail_with_graphs(
        requested_person_id,
        session,
        db,
        game_data,
        CompileGraphs::default(),
    )
}

/// Builds a live [`CharacterView`] reusing caller-provided cached Dao/Mastery/Way graphs (`RC505-P2-13`).
#[must_use]
pub fn build_character_detail_with_graphs(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Option<CharacterView> {
    let observer_mode = session.player_id.is_empty() || session.playthrough_mode == "observer";
    build_character_detail_for_host(
        requested_person_id,
        session,
        observer_mode,
        "en",
        db,
        game_data,
        graphs,
    )
}

/// Host-aware [`CharacterView`] builder passing explicit `observer_mode` and `locale` for
/// `T-031` Fate, `T-065` 37-verb Interact, and `T-081` Biography & FoW-gated Ambition.
#[must_use]
pub fn build_character_detail_for_host(
    requested_person_id: Option<&str>,
    session: &SessionState,
    observer_mode: bool,
    locale: &str,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Option<CharacterView> {
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);

    let owner_key = person.id.as_str();
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let mut item_by_id: OrdMap<&str, &ItemRecord> = OrdMap::new();
    for it in &owned_items {
        item_by_id.insert(it.id.as_str(), it);
    }

    let sheet = if game_data.is_some() {
        build_full_character_sheet_with_graphs(person, db, gd, &owned_items, graphs)
    } else {
        let eq_map = equipped_slot_map(person);
        let eq_ids: Vec<String> = eq_map.values().cloned().collect();
        let ctx = SheetContext {
            items: &owned_items,
            equipped_ids: &eq_ids,
            ..SheetContext::default()
        };
        build_with_context(gd, person, &ctx, &[])
    };
    let linh_can = LinhCan::from_person(person);
    // Resolve local qi density and `qi_mult_divine` from current `location_id` first (`RC505-P1-37`).
    let clean_loc_id = person
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    // RC15-5C-37 & RC16-5C-15: secret-realm defense in depth; never leak hidden location or
    // compute `tu_vi_rate_season` from a hidden place's density/shares.
    let loc_hidden = !person.is_player
        && clean_loc_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| pl.hidden == Some(true));
    let at_home = !loc_hidden
        && person
            .home_id
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .is_some_and(|hid| clean_loc_id.as_deref() == Some(hid));
    let (eff_density, land_match_mult) = if loc_hidden {
        (1.0, 1.0)
    } else {
        let (abode_work_density, lm) =
            compute_cultivation_land_factors(person, db, gd, &linh_can, at_home);
        let d = if game_data.is_some() {
            crate::actions::land_density::stacked_density(db, gd, person, &sheet).max(0.1)
        } else {
            let (local_density, divine_qi_mult) = clean_loc_id
                .as_deref()
                .or_else(|| person.home_id.as_deref().filter(|s| !s.trim().is_empty()))
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|lid| db.places.get(lid))
                .map_or((1.0, 1.0), |pl| {
                    let ld = pl
                        .qi
                        .as_ref()
                        .and_then(|q| q.get("land_density"))
                        .and_then(Value::as_f64)
                        .or(pl.density)
                        .unwrap_or(1.0);
                    let dq = pl
                        .extras
                        .get("qi_mult_divine")
                        .or_else(|| pl.qi.as_ref().and_then(|q| q.get("divine_qi_mult")))
                        .and_then(Value::as_f64)
                        .unwrap_or(1.0)
                        .clamp(0.25, 5.0);
                    (ld, dq)
                });
            (local_density * divine_qi_mult + abode_work_density).max(0.1)
        };
        (d, lm)
    };
    let mut stats = collect_stat_rows(
        gd,
        person,
        &sheet,
        &linh_can,
        eff_density,
        at_home,
        land_match_mult,
    );
    let ctrl_used: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or_default();
    let has_ctrl = sheet.cached_control().is_some();

    let abs_season = resolve_abs_season(session, db);
    let (natal_seasons, natal_bonus_pct, natal_paused) = compute_natal_info(person, gd, abs_season);
    let cong_phap = build_cong_phap_slots(person, gd, &linh_can);
    let slot_map = equipped_slot_map(person);
    let mut gear = Vec::new();
    for (slot, item_id) in slot_map.iter() {
        let item = item_by_id.get(item_id.as_str()).copied();
        let controlled = item.is_some() && (!has_ctrl || ctrl_used.iter().any(|u| u == item_id));
        let is_natal = person.natal_item_id.as_deref() == Some(item_id.as_str());
        gear.push(EquipSlotDto {
            slot: slot.clone(),
            item_id: Some(item_id.clone()),
            item_name: item
                .and_then(|it| it.name.clone())
                .or_else(|| Some(item_id.clone())),
            grade: item.and_then(|it| it.grade).map_or(0, |g| g.max(0) as u32),
            controlled,
            is_natal: Some(is_natal),
            natal_paused: is_natal.then_some(natal_paused),
            natal_seasons: is_natal.then_some(natal_seasons),
            natal_bonus_pct: is_natal.then_some(natal_bonus_pct),
        });
    }

    let traits = build_traits(person, gd);
    let ties = build_tie_summaries(pid, db, game_data, abs_season);
    let formation = build_formation_summary(person, gd);
    let hp_max_val = khi_huyet_max(person, gd, &sheet).total.max(0.0);
    let hp_ratio_val = person.vitality.clamp(0.0, 1.0);
    let hp_cur_val = (hp_max_val * hp_ratio_val).max(0.0);
    let ll_max_val = linh_luc(person, gd, &sheet).total.max(0.0);
    let prof_extras = resolve_character_profile_extras(pid, person, db, gd, &sheet);
    let combat_talisman_cap = character_combat_extra::compute_combat_talisman_cap(&sheet, gd);
    let (combat_sustain, compiled_has_escape_art) = match game_data.and_then(|d| {
        character_combat_extra::compute_combat_sustain_and_escape(person, db, d, &sheet, graphs)
    }) {
        Some((s, esc)) => (Some(s), Some(esc)),
        None => (None, None),
    };
    let breakthrough_quote = game_data
        .and_then(|d| {
            character_combat_extra::compute_breakthrough_quote(person, db, d, &sheet, graphs)
        })
        .map(Box::new);
    append_extra_stat_rows(
        &mut stats,
        gd,
        person,
        &sheet,
        &prof_extras,
        ExtraStatMetrics {
            hp_ratio: hp_ratio_val,
            ll_max: ll_max_val,
            slotted_arts: formation.slotted_arts,
            combat_sustain: combat_sustain.as_ref(),
            combat_talisman_cap,
            burn_life_available: breakthrough_quote
                .as_deref()
                .is_some_and(|q| q.burn_life_available),
        },
    );

    // Exclude retired/departed `"gone"` ratings (`RC505-P1-37`) and emit `power_number` (`RC18-5C-01`).
    let combat_rating = db
        .ratings
        .get(&person.id)
        .filter(|r| r.state.as_deref() != Some("gone"))
        .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
        .map(|raw| game_data.map_or(raw, |d| rating_power_number(d, raw) as f64));
    let max_life = if game_data.is_some() {
        lifespan_max(person, gd, &sheet).total
    } else {
        person.lifespan_bonus + 100.0 * (person.realm_index.max(0) + 1) as f64
    };

    let sect_rank_id = person
        .sect_rank
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .map(canonical_sect_rank_slug);
    let co_residing = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|ppid| db.people.get(ppid))
        .is_some_and(|player| super::is_co_residing(db, player, person));
    let known_manuals = build_known_manuals(person, gd);
    let plain_arts: Vec<PlainArtEntryDto> = game_data
        .map(|d| {
            super::fight::fight_compile::regular_combat_art_ids_for_person(person, db, d, graphs)
                .into_iter()
                .map(|(art_id, name)| PlainArtEntryDto { art_id, name })
                .collect()
        })
        .unwrap_or_default();
    let mut qualified_variant_elems: Vec<String> = linh_can
        .variants
        .iter()
        .filter(|(vid, pur)| **pur > 0.0 || linh_can.purity(vid) > 0.0)
        .map(|(vid, _)| vid.clone())
        .collect();
    for v in ["loi", "am", "hon_don", "bang", "quang", "phong"] {
        if linh_can.has(v) {
            qualified_variant_elems.push(v.to_owned());
        }
    }
    qualified_variant_elems.sort();
    qualified_variant_elems.dedup();
    let sex = person.gender.clone();
    let portrait_path = super::resolve_portrait_path_with_data(person, db, game_data);
    let preflight = game_data
        .and_then(|d| {
            super::character_preflight::build_character_preflight(person, d, Some(db), Some(&sheet))
        })
        .map(Box::new);
    let fate = Some(Box::new(character_fate::build_character_fate(
        person,
        session,
        gd,
        locale,
        prof_extras.origin_label.clone(),
        prof_extras.background_label.clone(),
        compiled_has_escape_art,
    )));
    let interact = character_interact::build_character_interact(
        person,
        session,
        observer_mode,
        db,
        gd,
        locale,
    )
    .map(Box::new);
    let (bio_events, bio_total) = character_bio::build_character_biography(
        person,
        session,
        observer_mode,
        db,
        game_data,
        locale,
    );
    let ambition = Some(Box::new(character_bio::build_character_ambition(
        person,
        session,
        observer_mode,
        db,
        game_data,
        locale,
        abs_season,
    )));
    let ironman_ledger =
        super::lifecycle::lifecycle_achievements::lifecycle_one_life::collect_character_ironman_ledger(
            person,
            session,
            db,
            super::Lang::of(locale),
        );

    Some(CharacterView {
        person_id: person.id.clone(),
        name: super::display_person_name(person),
        nickname: person.nickname.clone(),
        is_player: person.is_player,
        alive: person.alive,
        age: person.age,
        lifespan_max: max_life,
        realm_index: person.realm_index as i32,
        realm_name: realm_display_name(game_data, person.realm_index),
        stage: person.stage as i32,
        level: person.level as i32,
        tu_vi: person.tu_vi,
        dan_doc: person.dan_doc,
        tam_ma: person.tam_ma,
        sect_id: person.sect_id.clone(),
        sect_name: sect_name(db, person.sect_id.as_deref()),
        sect_rank: sect_rank_id.clone(),
        location_id: clean_loc_id.clone().filter(|_| !loc_hidden),
        location_name: place_name(db, clean_loc_id.as_deref().filter(|_| !loc_hidden)),
        balance_lt: db.ledger.person_balance(pid),
        combat_rating,
        stats,
        cong_phap,
        gear,
        traits,
        ties,
        formation,
        co_residing,
        sect_rank_id,
        known_manuals,
        plain_arts,
        qualified_variant_elems,
        sex,
        portrait_path,
        preflight,
        provisional: Some(prof_extras.provisional),
        social_status: prof_extras.social_status,
        sect_contribution: prof_extras.sect_contribution,
        hp_ratio: Some(hp_ratio_val),
        hp_cur: Some(hp_cur_val),
        hp_max: Some(hp_max_val),
        bare_attempts: Some(prof_extras.bare_attempts),
        bare_cap: Some(prof_extras.bare_cap),
        bt_talisman_used: Some(prof_extras.bt_talisman_used),
        known_diagrams: Some(prof_extras.known_diagrams),
        bought_sect_starter_companion: Some(prof_extras.bought_sect_starter_companion),
        renown: Some(prof_extras.renown),
        birth_mode: prof_extras.birth_mode,
        origin_label: prof_extras.origin_label,
        background_label: prof_extras.background_label,
        epitaph_cause: prof_extras.epitaph_cause,
        epitaph_year: prof_extras.epitaph_year,
        epitaph_killer_id: prof_extras.epitaph_killer_id,
        epitaph_killer_name: prof_extras.epitaph_killer_name,
        dao_lineage_name: prof_extras.dao_lineage_name,
        dao_lineage_renown: prof_extras.dao_lineage_renown,
        khi_dao_level: Some(prof_extras.khi_dao_level),
        dan_dao_level: Some(prof_extras.dan_dao_level),
        phu_dao_level: Some(prof_extras.phu_dao_level),
        tran_dao_level: Some(prof_extras.tran_dao_level),
        linh_thuc_level: Some(prof_extras.linh_thuc_level),
        breakthrough_quote,
        combat_sustain: combat_sustain.map(Box::new),
        combat_talisman_cap: Some(combat_talisman_cap),
        fate,
        interact,
        biography_events: Some(bio_events),
        biography_total: Some(bio_total),
        ambition,
        ironman_one_life: Some(ironman_ledger.ironman_one_life),
        duel_win_streak: Some(ironman_ledger.duel_win_streak),
        duel_best_streak: Some(ironman_ledger.duel_best_streak),
        duel_wins: Some(ironman_ledger.duel_wins),
        duel_losses: Some(ironman_ledger.duel_losses),
        scars: Some(ironman_ledger.scars),
    })
}

fn collect_stat_rows(
    gd: &GameData,
    person: &PersonRecord,
    sheet: &StatSheet,
    linh_can: &LinhCan,
    local_density: f64,
    at_home: bool,
    land_match_mult: f64,
) -> Vec<StatSheetRowDto> {
    let derived_keys = [
        "khi_huyet_max",
        "hp_cur",
        "linh_luc_max",
        "than_thuc_max",
        "than_thuc",
        "tu_vi_req",
        "tu_vi_rate_season",
    ];
    let mut keys: Vec<String> = if !gd.character_stat_labels.labels.is_empty() {
        gd.character_stat_labels.labels.keys().cloned().collect()
    } else {
        FALLBACK_STATS.iter().map(|s| (*s).to_owned()).collect()
    };
    keys.retain(|k| {
        !TALENT_ROWS.iter().any(|(tk, _)| *tk == k.as_str()) && !derived_keys.contains(&k.as_str())
    });
    keys.sort();
    let mut rows: Vec<StatSheetRowDto> = keys
        .into_iter()
        .map(|key| {
            let meta = gd.character_stat_labels.labels.get(&key);
            let raw_label = meta.map_or_else(|| key.as_str(), |m| m.name.as_str());
            let label = humanize_stat_or_art_label(raw_label);
            let unit = meta.map_or_else(|| "flat".to_owned(), |m| m.unit.clone());
            let mut breakdown = sheet.explain(&key);
            let total = sheet.total(&key);
            if (breakdown.total - total).abs() > 1e-9 {
                breakdown.add("curve_or_ceiling", total - breakdown.total);
            }
            StatSheetRowDto {
                total,
                key,
                label,
                unit,
                breakdown,
            }
        })
        .collect();

    let kh_bd = khi_huyet_max(person, gd, sheet);
    let mut hp_bd = Breakdown::new("hp_cur");
    hp_bd.base("khi_huyet_max", kh_bd.total);
    hp_bd.mul("vitality", person.vitality.clamp(0.0, 1.0));
    let tt_bd = than_thuc(person, gd, sheet);
    let r_idx = person.realm_index.max(0) as usize;
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    // Delegate to canonical `sim_rules::character::rules::linh_luc` (avoids stale base fallback, `RC5C-P3-02`).
    let ll_bd = linh_luc(person, gd, sheet);
    let push_row = |dst: &mut Vec<StatSheetRowDto>, key: &str, label: &str, bd: Breakdown| {
        dst.push(StatSheetRowDto {
            key: key.to_owned(),
            label: label.to_owned(),
            unit: "flat".to_owned(),
            total: bd.total,
            breakdown: bd,
        });
    };
    for (key, label, bd) in [
        ("khi_huyet_max", "Vitality Max (Khí huyết)", kh_bd),
        ("hp_cur", "Vitality Current", hp_bd),
        ("linh_luc_max", "Spiritual Power (Linh lực)", ll_bd),
        (
            "than_thuc_max",
            "Divine Sense Max (Thần thức)",
            tt_bd.clone(),
        ),
        ("than_thuc", "Divine Sense (Thần thức)", tt_bd),
    ] {
        push_row(&mut rows, key, label, bd);
    }
    if person.level < level_cap(gd) {
        let mut bd = Breakdown::new("tu_vi_req");
        bd.base("level_cost", level_cost(gd, person.level));
        push_row(&mut rows, "tu_vi_req", "Tu Vi Required", bd);
    }
    if gd.realms.iter().nth(r_idx).is_some() {
        let closed_door = person
            .extras
            .get("activity_mode")
            .and_then(Value::as_str)
            .is_some_and(|m| m == "closed_door")
            && at_home;
        let bd = cultivation_rate(
            person,
            gd,
            sheet,
            local_density,
            closed_door,
            land_match_mult,
            &cp_cfg,
        );
        push_row(&mut rows, "tu_vi_rate_season", "Tu Vi / Season", bd);
    }

    for (key, fallback_label) in TALENT_ROWS {
        let meta = gd.character_stat_labels.labels.get(key);
        let label = meta.map_or_else(
            || fallback_label.to_owned(),
            |m| humanize_stat_or_art_label(m.name.as_str()),
        );
        let base = base_thien_phu(person, key);
        let mod_bd = sheet.explain(key);
        let total = if base > 0.0 || mod_bd.total != 0.0 {
            effective_talent(gd, person, sheet, key)
        } else {
            0.0
        };
        let mut breakdown = Breakdown::new(key);
        breakdown.base("innate", base);
        for step in &mod_bd.steps {
            breakdown.add(step.label_key.clone(), step.value);
        }
        if (breakdown.total - total).abs() > 1e-9 {
            breakdown.add("clamp", total - breakdown.total);
        }
        rows.push(StatSheetRowDto {
            key: key.to_owned(),
            label,
            unit: "flat".to_owned(),
            total,
            breakdown,
        });
    }

    for (el, label) in LINH_CAN_ROWS {
        let key = format!("linh_can_{el}");
        let base_purity = linh_can.elements.get(el).copied().unwrap_or(0.0);
        let road_purity = linh_can.road.get(el).copied().unwrap_or(0.0);
        // Include road-only purity even when innate root is absent (`RC5C-P3-02`).
        let total = (base_purity + road_purity).max(0.0);
        let mut breakdown = Breakdown::new(&key);
        breakdown.base("innate", base_purity);
        if road_purity != 0.0 {
            breakdown.add("dao_do_road", road_purity);
        }
        rows.push(StatSheetRowDto {
            key,
            label: label.to_owned(),
            unit: "flat".to_owned(),
            total,
            breakdown,
        });
    }
    // RC16-5C-10 (`R9_H19-14`): surface owned/qualified variant spiritual roots alongside base roots.
    for (vid, &base_val) in linh_can.variants.iter() {
        let road_purity = linh_can.road.get(vid).copied().unwrap_or(0.0);
        let total = (base_val + road_purity).max(0.0);
        if total <= 0.0 {
            continue;
        }
        let key = format!("linh_can_{vid}");
        let vname = gd
            .character_elements
            .variants
            .iter()
            .find(|v| v.get("id").and_then(sim_data::DataVal::as_str) == Some(vid.as_str()))
            .and_then(|v| v.get("name").and_then(sim_data::DataVal::as_str))
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(vid));
        let mut breakdown = Breakdown::new(&key);
        breakdown.base("variant", base_val);
        if road_purity != 0.0 {
            breakdown.add("dao_do_road", road_purity);
        }
        rows.push(StatSheetRowDto {
            key,
            label: format!("Linh căn · {vname}"),
            unit: "flat".to_owned(),
            total,
            breakdown,
        });
    }

    rows
}

fn build_cong_phap_slots(
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
) -> Vec<CongPhapSlotDto> {
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    let mut slots = Vec::new();
    let push_slot = |out: &mut Vec<CongPhapSlotDto>, slot: &str, tid: Option<&str>| {
        let clean_tid = tid.map(str::trim).filter(|s| !s.is_empty());
        out.push(build_cong_phap_slot_dto(
            slot, clean_tid, person, gd, lc, &cp_cfg,
        ));
    };
    push_slot(&mut slots, "main", person.main_tech.as_deref());
    let has_second_cap =
        sim_rules::dao::person_capabilities(person).contains(&cp_cfg.second_main_capability);
    let has_second_tech = person
        .second_tech
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty());
    if has_second_cap || has_second_tech {
        push_slot(&mut slots, "second", person.second_tech.as_deref());
    }
    let aux_cap = cp_cfg.aux_slots.max(person.aux_tech.len());
    for idx in 0..aux_cap {
        let tid = person
            .aux_tech
            .get(idx)
            .map(String::as_str)
            .filter(|s| !s.trim().is_empty());
        push_slot(&mut slots, &format!("aux:{idx}"), tid);
    }
    slots
}

fn build_formation_summary(person: &PersonRecord, gd: &GameData) -> FormationSummaryDto {
    let diag = person.diagram.as_ref();
    let diagram_id = diag.and_then(|d| resolve_diagram_id(d).map(str::to_owned));
    let diagram_name = diagram_id
        .as_deref()
        .and_then(|id| gd.crafting_diagrams.diagrams.get_by_key(id))
        .map_or_else(
            || diagram_id.clone().unwrap_or_else(|| "None".to_owned()),
            |d| d.name.clone(),
        );
    // RC16-5C-16: check schema presence (`!d.slots.is_empty()`), never falling back to stale
    // `d.placement` when all explicit `d.slots` have been cleared.
    let slotted_arts = diag.map_or(0, |d| {
        if !d.slots.is_empty() {
            d.slots.iter().filter(|s| s.art_id.is_some()).count() as u32
        } else {
            d.placement.iter().filter(|s| !s.is_empty()).count() as u32
        }
    });
    FormationSummaryDto {
        preset_slot: "default".to_owned(),
        diagram_id,
        diagram_name,
        slotted_arts,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_data::records_entities::ThienPhuRecord;

    #[test]
    fn collect_stat_rows_emits_live_talents_and_linh_can_purities() {
        let gd = GameData::empty();
        let person = PersonRecord {
            id: "p_test".to_owned(),
            thien_phu: Some(ThienPhuRecord {
                ngo_tinh: 33.0,
                can_cot: 67.0,
                than_hon: 34.0,
                khi_van: 33.0,
                dao_tam: 48.0,
                mi_luc: 31.0,
                nghi_luc: 0.0,
            }),
            linh_can: Some(serde_json::json!({
                "elements": { "tho": 45.0, "kim": 35.0 },
                "variants": {},
                "road": { "tho": 5.0 },
            })),
            ..PersonRecord::default()
        };

        let sheet = build_with_context(&gd, &person, &SheetContext::default(), &[]);
        let lc = LinhCan::from_person(&person);
        let rows = collect_stat_rows(&gd, &person, &sheet, &lc, 1.0, false, 1.0);

        let find = |k: &str| rows.iter().find(|r| r.key == k).map(|r| r.total);
        assert_eq!(find("ngo_tinh"), Some(33.0));
        assert_eq!(find("can_cot"), Some(67.0));
        assert_eq!(find("than_hon"), Some(34.0));
        assert_eq!(find("khi_van"), Some(33.0));
        assert_eq!(find("dao_tam"), Some(48.0));
        assert_eq!(find("mi_luc"), Some(31.0));
        assert_eq!(find("linh_can_tho"), Some(50.0));
        assert_eq!(find("linh_can_kim"), Some(35.0));
        assert_eq!(find("linh_can_moc"), Some(0.0));
        assert_eq!(find("linh_can_hoa"), Some(0.0));
        assert_eq!(find("linh_can_thuy"), Some(0.0));
    }
}
