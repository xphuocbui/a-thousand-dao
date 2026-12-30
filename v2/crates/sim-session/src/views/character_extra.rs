//! Extracted Character detail helpers (`CongPhapSlotDto`, `TraitRowDto`, `CharacterTieSummaryDto`,
//! natal artifact nurturing math, craft/profile metadata, and extended `StatSheet` rows)
//! split from `views/character.rs` to keep every file `<= 780` LOC.

use serde_json::Value;
use sim_api::{CharacterTieSummaryDto, CombatSustainDto, CongPhapSlotDto, StatSheetRowDto};
use sim_core::{Breakdown, PersonId, gmath};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::{LinhCan, StatSheet};
use sim_rules::cultivation::cong_phap::{
    CongPhapConfig, technique_entry_with_gd, usable as cong_phap_usable,
};
use sim_rules::dao::person_capabilities;
use sim_state::WorldDb;

use crate::views::fight::fight_compile::fight_compile_extra::{
    diagram_reserve_share, parse_known_diagrams, resolve_diagram_id, resolve_tech_template,
    tpl_elements,
};
use crate::views::story::{compute_blended_tie_affinity, resolve_active_pin, ties_config_from_gd};
use crate::views::{humanize_stat_or_art_label, sect_name};

/// Computed `(natal_seasons, natal_bonus_pct, natal_paused)` for a character's natal artifact.
#[must_use]
pub(super) fn compute_natal_info(
    person: &PersonRecord,
    gd: &GameData,
    abs_season: i64,
) -> (f64, f64, bool) {
    let caps = person_capabilities(person);
    let paused = person.natal_paused.unwrap_or(false);
    let ticked = person.natal_seasons.unwrap_or(0.0).max(0.0);
    let base_s = person.natal_base_seasons.unwrap_or(0).max(0) as f64;
    let eff_s = if person.is_player {
        ticked
    } else if let Some(anchor) = person.natal_anchor_season.filter(|&a| a >= 0) {
        let rate = if caps.contains(&3) { 2.0 } else { 1.0 };
        base_s + ((abs_season - anchor).max(0) as f64) * rate
    } else if ticked > 0.0 && base_s == 0.0 {
        ticked
    } else {
        0.0
    };
    let natal_k = gd
        .crafting_refining
        .config
        .get("natal_k")
        .and_then(DataVal::as_f64)
        .unwrap_or(5.0);
    let spy = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get("seasons_per_year"))
        .and_then(DataVal::as_f64)
        .unwrap_or(4.0)
        .max(1.0);
    let bonus_pct = if !paused && eff_s > 0.0 && natal_k > 0.0 {
        natal_k * gmath::sqrt(eff_s / spy)
    } else {
        0.0
    };
    (eff_s, bonus_pct, paused)
}

/// Builds a richly populated [`CongPhapSlotDto`] including `layers`, `mastery`, `next_cost`,
/// `gated`, `usable`, and `lore`.
#[must_use]
pub(super) fn build_cong_phap_slot_dto(
    slot: &str,
    clean_tid: Option<&str>,
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
    cp_cfg: &CongPhapConfig,
) -> CongPhapSlotDto {
    let tech = clean_tid.and_then(|k| person.techniques.get(k));
    let tpl = match (clean_tid, tech) {
        (Some(k), Some(t)) => {
            resolve_tech_template(gd, k, t).or_else(|| gd.items_cong_phap.templates.get_by_key(k))
        }
        (Some(k), None) => gd.items_cong_phap.templates.get_by_key(k),
        _ => None,
    };
    let name = tech
        .and_then(|t| t.def.as_deref())
        .map(|d| d.name.as_str())
        .filter(|s| !s.is_empty())
        .or_else(|| tpl.map(|d| d.name.as_str()).filter(|s| !s.is_empty()))
        .map(str::to_owned)
        .or_else(|| clean_tid.map(humanize_stat_or_art_label))
        .unwrap_or_default();
    let layer = tech.and_then(|t| t.layer.or(t.level)).unwrap_or(0).max(0) as u32;
    let elements = tech
        .and_then(|t| t.def.as_deref())
        .map(|d| d.names.clone())
        .or_else(|| tpl.map(tpl_elements))
        .unwrap_or_default();
    let tech_kind = clean_tid.map(|_| {
        tech.and_then(|t| t.def.as_deref())
            .map(|d| d.tech_kind.as_str())
            .filter(|s| !s.is_empty())
            .or_else(|| tpl.map(|d| d.tech_kind.as_str()).filter(|s| !s.is_empty()))
            .unwrap_or(if slot.starts_with("aux") {
                "aux"
            } else {
                "main"
            })
            .to_owned()
    });
    let tier_idx = tech
        .and_then(|t| t.def.as_deref().map(|d| d.tier))
        .or_else(|| tpl.map(|d| i64::from(d.tier)))
        .unwrap_or(0)
        .max(0) as usize;
    let tier_max_realm = cp_cfg
        .tier_max_realm
        .get(tier_idx)
        .copied()
        .unwrap_or(4)
        .clamp(0, 4);
    let max_layers = clean_tid.map(|_| {
        let from_def = tech
            .and_then(|t| t.def.as_deref())
            .map(|d| d.layers)
            .filter(|&l| l > 0);
        let from_tpl = tpl.and_then(|d| {
            d.layers
                .as_i64()
                .or_else(|| d.layers.as_list().map(|l| l.len() as i64))
                .filter(|&l| l > 0)
        });
        from_def
            .or(from_tpl)
            .unwrap_or(((tier_max_realm + 1) * 3).max(3)) as u32
    });
    let mastery = tech.and_then(|t| t.mastery);
    let next_cost = max_layers.and_then(|max_l| {
        if layer >= max_l {
            return None;
        }
        let next_layer = layer as usize; // 0-based index of the layer to climb
        let realm_band = (next_layer / 3).min(4);
        let trio = cp_cfg.trio_cost[realm_band];
        let weight = cp_cfg.layer_weights[next_layer % 3];
        let tier_mult = cp_cfg
            .tier_layer_cost_mult
            .get(tier_idx)
            .copied()
            .unwrap_or(1.0);
        let catchup = if (realm_band as i64) < person.realm_index {
            cp_cfg.catchup_mult
        } else {
            1.0
        };
        Some((trio * weight * tier_mult * catchup).max(1.0))
    });
    let gated = max_layers.map(|max_l| {
        let realm_layer_cap = ((person.realm_index.max(0) + 1) * 3) as u32;
        layer < max_l && layer >= realm_layer_cap
    });
    let usable = clean_tid.map(|k| {
        technique_entry_with_gd(person, k, gd).is_none_or(|entry| cong_phap_usable(lc, &entry))
    });
    let lore = tpl
        .map(|d| d.lore.trim())
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let (manual_speed_factor, harmony_mult, beyond_realm) =
        super::character_fate::compute_cong_phap_slot_metrics(
            slot, clean_tid, person, gd, lc, cp_cfg,
        );

    CongPhapSlotDto {
        slot: slot.to_owned(),
        tech_id: clean_tid.map(str::to_owned),
        name,
        layer,
        elements,
        tech_kind,
        layers: max_layers,
        mastery,
        next_cost,
        gated,
        usable,
        lore,
        manual_speed_factor,
        harmony_mult,
        beyond_realm,
    }
}

/// Builds up to 64 prioritized tie summaries with lineage metadata (`lifespan_max`, `sect_name`,
/// `parent_id`, `master_id`) so multi-generation Lineage Trees never truncate parents/grandparents.
#[must_use]
pub(super) fn build_tie_summaries(
    pid: PersonId,
    db: &WorldDb,
    gd: Option<&GameData>,
    abs_season: i64,
) -> Vec<CharacterTieSummaryDto> {
    let tcfg = ties_config_from_gd(gd);
    let subject_rec = db.people.get(pid);
    let self_id = pid.to_string();
    let mut out = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let other_id = if tie.a == self_id { &tie.b } else { &tie.a };
        let other_rec = other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid));
        let other_name = other_rec.map_or_else(|| other_id.clone(), |p| p.name.clone());
        let active_pin = resolve_active_pin(tie);
        let has_self_feud = tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key(&self_id));
        let pinned = sim_world::ties::is_pinned(tie);
        let soft_kind = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let relation = if active_pin.as_deref() == Some("su_do") {
            let su_do_master = tie
                .pin
                .as_ref()
                .and_then(|p| p.get("su_do"))
                .and_then(Value::as_str);
            if su_do_master == Some(self_id.as_str()) {
                "disciple".to_owned()
            } else {
                "master".to_owned()
            }
        } else {
            active_pin
                .or_else(|| has_self_feud.then(|| "feud".to_owned()))
                .or_else(|| (!soft_kind.is_empty()).then(|| soft_kind.to_owned()))
                .unwrap_or_else(|| "soft".to_owned())
        };
        let score = compute_blended_tie_affinity(
            &tcfg,
            tie,
            pid,
            &self_id,
            subject_rec,
            other_rec,
            abs_season,
        );
        let other_life = other_rec.map(|o| estimate_person_lifespan(o, gd));
        out.push(CharacterTieSummaryDto {
            target_id: other_id.clone(),
            target_name: other_name,
            relation,
            score,
            pinned,
            age: other_rec.map(|o| o.age),
            realm_index: other_rec.map(|o| o.realm_index as i32),
            alive: other_rec.map(|o| o.alive),
            sex: other_rec.and_then(|o| o.gender.clone()),
            lifespan_max: other_life,
            sect_name: other_rec.and_then(|o| sect_name(db, o.sect_id.as_deref())),
            parent_id: other_rec
                .and_then(|o| o.parent_id.clone())
                .filter(|s| !s.trim().is_empty()),
            master_id: other_rec
                .and_then(|o| o.master_id.clone())
                .filter(|s| !s.trim().is_empty()),
        });
    }
    out.sort_by(|a, b| {
        b.pinned
            .cmp(&a.pinned)
            .then_with(|| b.score.abs().total_cmp(&a.score.abs()))
            .then_with(|| a.target_id.cmp(&b.target_id))
    });
    out.truncate(64);
    out
}

fn estimate_person_lifespan(p: &PersonRecord, gd: Option<&GameData>) -> f64 {
    const DEFAULTS: [f64; 5] = [120.0, 200.0, 500.0, 1000.0, 2000.0];
    let idx = p.realm_index.max(0) as usize;
    let base = gd
        .and_then(|d| d.realms.iter().nth(idx))
        .map(|(_, _, r)| f64::from(r.lifespan))
        .unwrap_or_else(|| DEFAULTS[idx.min(4)]);
    (base + p.lifespan_bonus).max(1.0)
}

/// Extended scalar/metadata bundle attached to `CharacterView`.
pub(super) struct CharacterProfileExtras {
    pub(super) provisional: bool,
    pub(super) social_status: Option<String>,
    pub(super) sect_contribution: Option<f64>,
    pub(super) bare_attempts: u32,
    pub(super) bare_cap: u32,
    pub(super) bt_talisman_used: bool,
    pub(super) known_diagrams: Vec<String>,
    pub(super) bought_sect_starter_companion: bool,
    pub(super) renown: f64,
    pub(super) birth_mode: Option<String>,
    pub(super) origin_label: Option<String>,
    pub(super) background_label: Option<String>,
    pub(super) epitaph_cause: Option<String>,
    pub(super) epitaph_year: Option<i32>,
    pub(super) epitaph_killer_id: Option<String>,
    pub(super) epitaph_killer_name: Option<String>,
    pub(super) dao_lineage_name: Option<String>,
    pub(super) dao_lineage_renown: Option<f64>,
    pub(super) khi_dao_level: u32,
    pub(super) dan_dao_level: u32,
    pub(super) phu_dao_level: u32,
    pub(super) tran_dao_level: u32,
    pub(super) linh_thuc_level: u32,
}

fn skill_level(person: &PersonRecord, primary: &str, alias: &str) -> u32 {
    person
        .skills
        .as_ref()
        .and_then(|m| m.get(primary).or_else(|| m.get(alias)))
        .map(|s| s.level.max(0) as u32)
        .unwrap_or(0)
}

#[must_use]
pub(super) fn resolve_character_profile_extras(
    pid: PersonId,
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    sheet: &StatSheet,
) -> CharacterProfileExtras {
    let provisional = db
        .ratings
        .get(&person.id)
        .is_none_or(|r| r.state.as_deref() == Some("provisional") || r.n.unwrap_or(0) < 3);

    let social_status = resolve_social_status(person, db);
    let sect_contribution = person.sect_id.as_deref().and_then(|sid_str| {
        let sid = sid_str.parse::<sim_core::SectId>().ok();
        sid.and_then(|s| {
            db.standing
                .get(&sim_world::sects::members::standing_key(s, pid))
        })
        .or_else(|| db.standing.get(&format!("{pid}:{sid_str}")))
        .or_else(|| db.standing.get(&format!("{sid_str}:{pid}")))
        .map(|st| st.contribution)
    });

    let bare_attempts = person.bare_attempts.max(0) as u32;
    let bare_cap = gd
        .cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|s| s.get("bare_attempt_cap"))
        .and_then(DataVal::as_i64)
        .unwrap_or(3)
        .max(1) as u32;
    let bt_talisman_used = person.talisman_used.unwrap_or(false)
        || person
            .extras
            .get(&format!(
                "breakthrough_talisman_used:{}",
                person.realm_index
            ))
            .and_then(Value::as_bool)
            == Some(true);
    let known_diagrams: Vec<String> = parse_known_diagrams(person).keys().cloned().collect();
    let bought_sect_starter_companion = person
        .extras
        .get("bought_sect_starter_companion")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let renown = crate::views::fight::fight_compile::fight_compile_life::resolve_person_renown(
        person, sheet,
    );
    let birth_mode = person
        .birth_mode
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let origin_label = person
        .origin
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|oid| {
            gd.character_attributes
                .sections
                .get("origins")
                .and_then(DataVal::as_list)
                .and_then(|list| {
                    list.iter()
                        .find(|o| o.get("id").and_then(DataVal::as_str) == Some(oid))
                        .and_then(|o| o.get("name").and_then(DataVal::as_str))
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .unwrap_or_else(|| humanize_stat_or_art_label(oid))
        });
    let background_label = person
        .background
        .as_ref()
        .and_then(|v| {
            v.as_str()
                .or_else(|| {
                    v.get("name")
                        .or_else(|| v.get("label"))
                        .or_else(|| v.get("id"))
                        .and_then(Value::as_str)
                })
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(humanize_stat_or_art_label)
        })
        .or_else(|| {
            person
                .npc_traits
                .as_ref()
                .and_then(|nt| nt.calling.as_deref())
                .filter(|s| !s.is_empty())
                .map(|cid| {
                    gd.traits
                        .get_by_key(&format!("calling:{cid}"))
                        .or_else(|| gd.traits.get_by_key(cid))
                        .map_or_else(|| humanize_stat_or_art_label(cid), |d| d.name.clone())
                })
        });
    let epitaph_cause = person
        .death_cause
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let epitaph_year = person.death_year.map(|y| y as i32);
    let epitaph_killer_id = person
        .extras
        .get("last_death_killer")
        .or_else(|| person.extras.get("killer_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let epitaph_killer_name = epitaph_killer_id
        .as_deref()
        .and_then(|kid| kid.parse::<PersonId>().ok())
        .and_then(|kpid| db.people.get(kpid))
        .map(|k| k.name.clone());

    let lineage_id = person
        .dao_lineage_id
        .as_deref()
        .or(person.su_mon_lineage_id.as_deref())
        .or_else(|| person.extras.get("dao_lineage_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let lineage_obj = lineage_id.and_then(|lid| {
        db.world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("dao_lineages"))
            .and_then(|m| m.get(lid))
    });
    let dao_lineage_name = lineage_obj
        .and_then(|o| o.get("name").and_then(Value::as_str))
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let dao_lineage_renown = lineage_obj.and_then(|o| o.get("renown").and_then(Value::as_f64));

    CharacterProfileExtras {
        provisional,
        social_status,
        sect_contribution,
        bare_attempts,
        bare_cap,
        bt_talisman_used,
        known_diagrams,
        bought_sect_starter_companion,
        renown,
        birth_mode,
        origin_label,
        background_label,
        epitaph_cause,
        epitaph_year,
        epitaph_killer_id,
        epitaph_killer_name,
        dao_lineage_name,
        dao_lineage_renown,
        khi_dao_level: skill_level(person, "khi_dao", "refining"),
        dan_dao_level: skill_level(person, "dan_dao", "alchemy"),
        phu_dao_level: skill_level(person, "phu_dao", "talisman"),
        tran_dao_level: skill_level(person, "tran_dao", "formation"),
        linh_thuc_level: skill_level(person, "linh_thuc", "herbology"),
    }
}

fn resolve_social_status(person: &PersonRecord, db: &WorldDb) -> Option<String> {
    if let Some(sid) = person.spouse_id.as_deref().filter(|s| !s.trim().is_empty()) {
        if let Some(sp) = sid
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
        {
            if sp.alive {
                return Some(format!("dao_lu:{}", sp.name));
            }
            return Some(format!("widowed:{}", sp.name));
        }
        return Some("dao_lu".to_owned());
    }
    if let Some(ms) = person
        .marital_status
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        return Some(ms.to_owned());
    }
    if person.late_dao_lu.is_some() || person.late_spouse.is_some() {
        return Some("widowed".to_owned());
    }
    if person.romance_open == Some(false) {
        return Some("vowed_celibate".to_owned());
    }
    Some("solitary".to_owned())
}

/// Scalar vitals/slotting inputs for [`append_extra_stat_rows`].
pub(super) struct ExtraStatMetrics<'a> {
    pub(super) hp_ratio: f64,
    pub(super) ll_max: f64,
    pub(super) slotted_arts: u32,
    pub(super) combat_sustain: Option<&'a CombatSustainDto>,
    pub(super) combat_talisman_cap: u32,
    pub(super) burn_life_available: bool,
}

/// Appends missing derived/telemetry `StatSheetRowDto` rows expected by v2 Character & HUD views.
pub(super) fn append_extra_stat_rows(
    rows: &mut Vec<StatSheetRowDto>,
    gd: &GameData,
    person: &PersonRecord,
    sheet: &StatSheet,
    extras: &CharacterProfileExtras,
    metrics: ExtraStatMetrics<'_>,
) {
    let ExtraStatMetrics {
        hp_ratio,
        ll_max,
        slotted_arts,
        combat_sustain,
        combat_talisman_cap,
        burn_life_available,
    } = metrics;
    let push_if_missing =
        |dst: &mut Vec<StatSheetRowDto>, key: &str, label: &str, unit: &str, val: f64| {
            if dst.iter().any(|r| r.key == key) {
                return;
            }
            let mut bd = Breakdown::new(key);
            bd.base(key, val);
            dst.push(StatSheetRowDto {
                key: key.to_owned(),
                label: label.to_owned(),
                unit: unit.to_owned(),
                total: val,
                breakdown: bd,
            });
        };

    let regen_inc = sheet.total("linh_luc_regen_inc_pct") + sheet.total("linh_luc_regen_pct");
    let fallback_qi_regen =
        (ll_max * 0.04 * (1.0 + regen_inc / 100.0) + sheet.total("linh_luc_regen")).max(0.0);
    let fallback_cost_red = sheet.total("art_cost_pct") + sheet.total("qi_cost_reduction_pct");
    let fallback_qi_burn =
        ((f64::from(slotted_arts) * 1.8) * (1.0 - fallback_cost_red / 100.0).max(0.1)).max(0.0);
    let diag_reserve = person
        .diagram
        .as_ref()
        .and_then(|d| resolve_diagram_id(d))
        .and_then(|id| gd.crafting_diagrams.diagrams.get_by_key(id))
        .map(|def| diagram_reserve_share(def, sheet.total("reserve_eff_pct")) * 100.0)
        .unwrap_or(0.0);
    let (qi_regen_per_s, qi_burn_per_s, qi_cost_red, qi_reserved_pct) = match combat_sustain {
        Some(cs) => (
            cs.qi_regen_per_s,
            cs.qi_burn_per_s,
            cs.cost_red_pct,
            cs.reserved_pct,
        ),
        None => (
            fallback_qi_regen,
            fallback_qi_burn,
            fallback_cost_red,
            diag_reserve + sheet.total("qi_reserved_pct"),
        ),
    };
    let crit_mult_pct = if sheet.total("crit_damage_pct").abs() > 1e-9 {
        sheet.total("crit_damage_pct")
    } else {
        sheet.total("crit_dmg_pct")
    };
    let elem_dmg_pct = sheet.total("element_damage_pct") + sheet.total("element_affinity_pct");
    let cleanse_floor = gd
        .character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get("cleanse_potency_floor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.35);

    push_if_missing(
        rows,
        "combat_rating_provisional",
        "Provisional Rating",
        "flag",
        if extras.provisional { 1.0 } else { 0.0 },
    );
    push_if_missing(
        rows,
        "qi_regen_per_s",
        "Qi Regen / s",
        "flat",
        qi_regen_per_s,
    );
    push_if_missing(rows, "qi_burn_per_s", "Qi Burn / s", "flat", qi_burn_per_s);
    push_if_missing(
        rows,
        "qi_cost_reduction_pct",
        "Qi Cost Reduction",
        "pct",
        qi_cost_red,
    );
    push_if_missing(
        rows,
        "qi_reserved_pct",
        "Qi Reserved",
        "pct",
        qi_reserved_pct,
    );
    push_if_missing(
        rows,
        "combat_talisman_cap",
        "Combat Talisman Cap",
        "flat",
        f64::from(combat_talisman_cap),
    );
    if let Some(cs) = combat_sustain {
        for layer in &cs.layers {
            let key = format!("damage_layer_{}", layer.layer.to_ascii_lowercase());
            let label = format!("Damage Layer {}", layer.layer);
            push_if_missing(rows, &key, &label, "flat", layer.value);
        }
    }
    push_if_missing(
        rows,
        "crit_mult_pct",
        "Crit Multiplier",
        "pct",
        150.0 + crit_mult_pct,
    );
    push_if_missing(
        rows,
        "element_damage_pct",
        "Elemental Damage",
        "pct",
        elem_dmg_pct,
    );
    push_if_missing(
        rows,
        "final_damage_pct",
        "Final Damage",
        "pct",
        sheet.total("final_damage_pct"),
    );
    push_if_missing(
        rows,
        "true_damage_pct",
        "True Damage",
        "pct",
        sheet.total("true_damage_pct"),
    );
    push_if_missing(
        rows,
        "cleanse_potency_floor",
        "Cleanse Potency Floor",
        "flat",
        cleanse_floor,
    );
    push_if_missing(
        rows,
        "bare_bt_attempts",
        "Bare Breakthrough Attempts",
        "flat",
        f64::from(extras.bare_attempts),
    );
    push_if_missing(
        rows,
        "burn_life_available",
        "Burn Life Available",
        "flag",
        if burn_life_available { 1.0 } else { 0.0 },
    );
    if let Some(contrib) = extras.sect_contribution {
        push_if_missing(
            rows,
            "sect_contribution",
            "Sect Contribution",
            "flat",
            contrib,
        );
    }
    push_if_missing(rows, "hp_ratio", "Vitality Ratio", "flat", hp_ratio);
}
