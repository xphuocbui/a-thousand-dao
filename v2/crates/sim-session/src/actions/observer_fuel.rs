//! Combat formation lay-fuel debit with Rule 9a occupancy & reserve-cap guard
//! (`RC14-5A-25`, `RC16-5A-34`, `IC-W16-M1-11`).

use serde_json::Value;
use sim_data::DataVal;

/// Burns formation lay fuel (`MoneyCause::Custom("burn_formation")`) for `pid` at live combat
/// entry (`RC14-5A-25`, `RC16-5A-34`, paired with `RC14-5C-07` & `IC-W16-M1-11`). Validates
/// Rule 9a occupancy (`occ <= slots_cap`) and `reserved + res_diag <= reserve_cap` before debiting.
pub fn charge_formation_lay_fuel(
    db: &mut sim_state::WorldDb,
    gd: &sim_data::GameData,
    pid: sim_core::PersonId,
    is_blind: bool,
    force_diagram_always: bool,
) -> bool {
    charge_formation_lay_fuel_with_sheet(db, gd, pid, is_blind, force_diagram_always, None)
}

/// Variant of [`charge_formation_lay_fuel`] reusing a precomputed [`sim_rules::character::stat_sheet::StatSheet`].
pub(crate) fn charge_formation_lay_fuel_with_sheet(
    db: &mut sim_state::WorldDb,
    gd: &sim_data::GameData,
    pid: sim_core::PersonId,
    is_blind: bool,
    force_diagram_always: bool,
    precomputed_sheet: Option<&sim_rules::character::stat_sheet::StatSheet>,
) -> bool {
    use crate::views::fight::fight_compile::fight_compile_extra::{
        diagram_fuel_cost, diagram_level_eff, diagram_open_node_count, diagram_reserve_share,
        parse_known_diagrams, resolve_diagram_id, starter_diagram_id,
    };
    use sim_state::{Holder, MoneyCause};

    let Some(person) = db.people.get(pid).cloned() else {
        return false;
    };
    let eff_blind = is_blind
        || person
            .extras
            .get("diagram_blind")
            .or_else(|| person.extras.get("fight_blind"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || person
            .extras
            .get("fight_situation")
            .and_then(Value::as_str)
            .is_some_and(|s| s.eq_ignore_ascii_case("blind"));
    let diagram_always = force_diagram_always
        || person
            .extras
            .get("diagram_always")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let diag = if person.is_player {
        let primary = if eff_blind {
            person.diagram_preset_ambush.as_ref()
        } else {
            person.diagram_preset_foreseen.as_ref()
        };
        let secondary = if eff_blind {
            person.diagram_preset_foreseen.as_ref()
        } else {
            person.diagram_preset_ambush.as_ref()
        };
        primary
            .filter(|d| resolve_diagram_id(d).is_some())
            .or_else(|| secondary.filter(|d| resolve_diagram_id(d).is_some()))
            .or(person.diagram.as_ref())
    } else {
        person
            .diagram
            .as_ref()
            .filter(|d| resolve_diagram_id(d).is_some())
            .or(person.diagram_preset_foreseen.as_ref())
            .or(person.diagram_preset_ambush.as_ref())
    };
    let Some(diag) = diag else {
        return false;
    };
    let Some(did) = resolve_diagram_id(diag) else {
        return false;
    };
    let Some(def) = gd.crafting_diagrams.diagrams.get_by_key(did) else {
        return false;
    };
    if person.is_player {
        let known = parse_known_diagrams(&person);
        if !known.contains_key(did) && did != starter_diagram_id(gd) {
            return false;
        }
    }
    let laid = diag.lay && (diagram_always || !eff_blind);
    if !laid {
        return false;
    }
    let level_eff = diagram_level_eff(gd, &person, diag.level.max(1), def);
    let open_n = diagram_open_node_count(def, level_eff);
    // RC16-5A-34 (`IC-W16-M1-11`): mirror Rule 9a occupancy (`occ <= slots_cap`) & reserve cap
    // from `sim-combat/src/compiler/build_diagram.rs:108-120` so rejected diagrams never burn LT.
    let owned_sheet;
    let sheet = match precomputed_sheet {
        Some(sh) => sh,
        None => {
            owned_sheet = crate::views::fight::fight_compile::build_full_sheet(
                &person,
                db,
                gd,
                crate::views::fight::fight_compile::CompileGraphs::default(),
            );
            &owned_sheet
        }
    };
    let r_idx = person.realm_index.clamp(0, 4) as usize;
    let max_art_slots = gd
        .combat_library_meta
        .constants
        .get("slots_by_realm")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(r_idx))
        .and_then(DataVal::as_i64)
        .unwrap_or(3 + r_idx as i64)
        .max(1) as usize;
    let slots_cap =
        (max_art_slots as i64 + sheet.total("bonus_slots").round() as i64).max(1) as usize;
    let placement: Vec<&str> = if !diag.slots.is_empty() {
        diag.slots
            .iter()
            .map(|s| s.art_id.as_deref().unwrap_or(""))
            .collect()
    } else {
        diag.placement.iter().map(String::as_str).collect()
    };
    let occ = if placement.is_empty() {
        open_n
    } else {
        let mut seen: Vec<&str> = Vec::new();
        let nodes = def
            .fields
            .get("nodes")
            .and_then(DataVal::as_list)
            .unwrap_or(&[]);
        for (ni, node) in nodes.iter().enumerate() {
            let unlock = node.get("unlock").and_then(DataVal::as_i64).unwrap_or(1);
            if unlock > level_eff {
                continue;
            }
            let aid = placement.get(ni).copied().unwrap_or("").trim();
            if !aid.is_empty() && aid != "phu_bao" && !seen.contains(&aid) {
                seen.push(aid);
            }
        }
        seen.len()
    };
    let reserve_cap = gd
        .combat_library_meta
        .constants
        .get("reserve_cap")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.40);
    let res_diag = diagram_reserve_share(def, sheet.total("reserve_eff_pct"));
    let reserved_base = sheet.total("reserved").max(0.0);
    if occ > slots_cap || reserved_base + res_diag > reserve_cap + 1e-9 {
        return false;
    }
    let need = diagram_fuel_cost(gd, open_n, def.grade, level_eff, person.realm_index);
    if need <= 0.0 {
        return true;
    }
    let holder = if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    if db.ledger.balance(&holder) + 1e-9 < need {
        return false;
    }
    db.ledger
        .burn(
            &holder,
            need,
            &MoneyCause::Custom("burn_formation".to_owned()),
        )
        .is_ok()
}
