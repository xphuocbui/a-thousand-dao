//! Formation diagram selection, placement, upgrading, art guards, and fight-prep talisman
//! handlers extracted from `observer.rs` (`IC-01`, `RC5A-P0-05`, `RC5A-P1-05`, `RC5A-P2-04`, `RC5A-P2-13`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};

use crate::actions::combat_settle::has_slotted_shield_ward;
use crate::actions::{ActionCtx, ack, err};
use crate::views::fight::fight_compile::fight_compile_extra;
use crate::views::resolve_person_id;

const VALID_PREP_PRESET_SLOTS: &[&str] = &["default", "foreseen", "ambush"];
const VALID_PREP_TALISMAN_KINDS: &[&str] = &[
    "offense_prep",
    "defense_prep",
    "offense",
    "defense",
    "prep_offense",
    "prep_defense",
];

/// Validates and normalises a formation preset slot (`RC15-5A-36`).
fn preset_or_err(raw: &str) -> Result<String, Box<Reply>> {
    let slot = raw.trim().to_ascii_lowercase();
    if VALID_PREP_PRESET_SLOTS.contains(&slot.as_str()) {
        Ok(slot)
    } else {
        Err(Box::new(err(
            "invalid_preset_slot",
            format!("Unknown formation preset '{raw}'."),
        )))
    }
}

/// `true` when `lay_mode` keeps the formation carried instead of laying it.
fn is_lay_off(mode: &str) -> bool {
    matches!(mode, "" | "off" | "none" | "unlaid" | "disabled" | "save")
}

fn knows_diagram(p: &PersonRecord, diagram_id: &str, gd: &GameData) -> bool {
    let starter = fight_compile_extra::starter_diagram_id(gd);
    diagram_id == starter
        || p.known_diagrams.iter().any(|v| {
            v.as_str() == Some(diagram_id)
                || v.get("id").and_then(Value::as_str) == Some(diagram_id)
        })
}

/// Validates live ownership of `art_id` strictly against owned items / arts pool & techniques
/// (no stale diagram-slot fallback after selling/destroying an artifact, `RC5A-P2-04`).
pub(super) fn player_owns_art(p: &PersonRecord, art_id: &str, ctx: &ActionCtx<'_>) -> bool {
    if let Some(gd) = ctx.game_data {
        let p_str = p.id.clone();
        let owned_items: Vec<ItemRecord> = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .filter_map(|&id| ctx.db.items.get(id).cloned())
            .filter(|it| {
                it.extras.get("destroyed_year").is_none_or(Value::is_null) && it.lost != Some(true)
            })
            .collect();
        let used_ids: Vec<String> = crate::views::equipped_slot_map(p)
            .values()
            .cloned()
            .collect();
        let way_state = crate::views::dao::way_state_from_person(p, ctx.db);
        let pool =
            crate::views::fight::fight_compile::fight_compile_extra::collect_character_art_pool_ids(
                p,
                &owned_items,
                &used_ids,
                gd,
                ctx.way_catalog,
                Some(&way_state),
            );
        if pool.iter().any(|x| x == art_id) {
            return true;
        }
    }
    if p.techniques.contains_key(&art_id.to_owned()) {
        return true;
    }
    for tech in p.techniques.values() {
        if let Some(def) = tech.def.as_deref()
            && def.abilities.iter().any(|a| a.ability_id == art_id)
        {
            return true;
        }
    }
    false
}

fn resolve_diagram_id(d: &sim_data::records_entities::PersonDiagramRecord) -> Option<String> {
    d.diagram_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| (!d.id.is_empty()).then_some(d.id.as_str()))
        .map(str::to_owned)
}

fn known_diagram_level(p: &PersonRecord, diagram_id: &str) -> i64 {
    p.known_diagrams
        .iter()
        .find_map(|v| {
            (v.get("id").and_then(Value::as_str) == Some(diagram_id))
                .then(|| v.get("level").and_then(Value::as_i64))
                .flatten()
        })
        .or_else(|| {
            p.extras
                .get("diagram_levels")
                .and_then(|m| m.get(diagram_id))
                .and_then(Value::as_i64)
        })
        .unwrap_or(1)
        .max(1)
}

pub fn set_diagram(preset_slot: &str, diagram_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let preset_slot = match preset_or_err(preset_slot) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let preset_slot = preset_slot.as_str();
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    if gd
        .crafting_diagrams
        .diagrams
        .get_by_key(diagram_id)
        .is_none()
    {
        return err("unknown_diagram", format!("unknown diagram '{diagram_id}'"));
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some((is_known, canon_lv)) = ctx.db.people.get(pid).map(|p| {
        (
            knows_diagram(p, diagram_id, gd),
            known_diagram_level(p, diagram_id),
        )
    }) else {
        return err("no_player", "no active character");
    };
    if !is_known {
        return err("diagram_not_known", "You do not know that formation.");
    }
    let no_ground = crate::actions::dao::ctx_way_close_restrictions(pid, ctx).no_ground_formations;
    *ctx.active_diagram_preset = preset_slot.to_owned();
    update_diagram_field(ctx, preset_slot, |diag| {
        let changed = resolve_diagram_id(diag).as_deref() != Some(diagram_id);
        diag.diagram_id = Some(diagram_id.to_owned());
        diag.id = diagram_id.to_owned();
        diag.level = canon_lv;
        if changed {
            diag.slots.clear();
            diag.placement.clear();
        }
        // The ambush preset (and Ways forbidding ground formations) is always carried, never laid.
        diag.lay = preset_slot != "ambush" && !no_ground;
    })
}

pub fn set_diagram_lay(preset_slot: &str, lay_mode: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let preset_slot = match preset_or_err(preset_slot) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let preset_slot = preset_slot.as_str();
    let trimmed = lay_mode.trim().to_ascii_lowercase();
    if !matches!(
        trimmed.as_str(),
        "" | "auto"
            | "manual"
            | "always"
            | "foreseen"
            | "ambush"
            | "save"
            | "off"
            | "none"
            | "unlaid"
            | "disabled"
    ) {
        return err("invalid_lay_mode", format!("Unknown lay mode '{trimmed}'."));
    }
    if preset_slot == "ambush" && !is_lay_off(trimmed.as_str()) {
        return err(
            "ambush_always_carried",
            "The ambush formation is always carried and cannot be laid.",
        );
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if !is_lay_off(trimmed.as_str())
        && let Err(r) = crate::actions::dao::check_no_ground_formations_lay(pid, ctx)
    {
        return *r;
    }
    let has_owned = ctx.db.people.get(pid).is_some_and(|p| {
        let cur = match preset_slot {
            "foreseen" => p.diagram_preset_foreseen.as_ref().or(p.diagram.as_ref()),
            "ambush" => p.diagram_preset_ambush.as_ref().or(p.diagram.as_ref()),
            _ => p.diagram.as_ref(),
        };
        cur.and_then(resolve_diagram_id).is_some()
    });
    if !has_owned {
        return err("no_diagram", "Set a formation diagram first.");
    }
    let reply = update_diagram_field(ctx, preset_slot, |diag| {
        diag.lay_mode = Some(trimmed.clone());
        diag.lay = !is_lay_off(trimmed.as_str());
    });
    if preset_slot == "foreseen"
        && let Some(person) = ctx.db.people.get_mut(pid)
        && let Some(foreseen) = person.diagram_preset_foreseen.clone()
    {
        person.diagram = Some(foreseen);
    }
    reply
}

pub fn place_diagram_art(
    preset_slot: &str,
    slot_index: u32,
    art_id: Option<&str>,
    condition: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let preset_slot = match preset_or_err(preset_slot) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let preset_slot = preset_slot.as_str();
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let aid_clean = art_id.map(str::trim).filter(|s| !s.is_empty());
    if let Some(aid) = aid_clean {
        if gd.combat_arts.get_by_key(aid).is_none() {
            return err("unknown_art", "You have no such art in your slots.");
        }
        let owned = ctx
            .db
            .people
            .get(pid)
            .is_some_and(|p| player_owns_art(p, aid, ctx));
        if !owned {
            return err("art_not_owned", "You do not know or own that combat art.");
        }
    }
    let starter = fight_compile_extra::starter_diagram_id(gd);
    let (diag_id_opt, seed_from_default) = match ctx.db.people.get(pid) {
        Some(p) => {
            let preset_opt = match preset_slot {
                "foreseen" => p.diagram_preset_foreseen.as_ref(),
                "ambush" => p.diagram_preset_ambush.as_ref(),
                _ => p.diagram.as_ref(),
            };
            if let Some(id) = preset_opt.and_then(resolve_diagram_id) {
                (Some(id), None)
            } else if matches!(preset_slot, "foreseen" | "ambush")
                && let Some(def) = p.diagram.as_ref()
                && let Some(id) = resolve_diagram_id(def)
            {
                (Some(id), Some(def.clone()))
            } else if !starter.is_empty()
                && gd.crafting_diagrams.diagrams.get_by_key(starter).is_some()
            {
                // RC5A-P2-13: Synthesize & persist the starter diagram on fresh characters before
                // explicit `SelectDiagram` so `PlaceDiagramArt` succeeds immediately.
                (Some(starter.to_owned()), None)
            } else {
                (None, None)
            }
        }
        None => (None, None),
    };
    let Some(diag_id) = diag_id_opt else {
        return err("no_diagram", "Set a formation diagram first.");
    };
    let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(&diag_id) else {
        return err("unknown_diagram", format!("Unknown diagram '{diag_id}'."));
    };
    // RC15-5A-65: only the nodes open at the diagram's effective level can hold an art.
    let level = ctx.db.people.get(pid).map_or(1, |p| {
        let raw_lv = known_diagram_level(p, &diag_id);
        fight_compile_extra::diagram_level_eff(gd, p, raw_lv, ddef)
    });
    let node_open = fight_compile_extra::diagram_node_list(ddef)
        .and_then(|nodes| nodes.get(slot_index as usize))
        .is_some_and(|n| fight_compile_extra::diagram_entry_open(n, level));
    if !node_open {
        let open_n = fight_compile_extra::diagram_open_node_count(ddef, level);
        return err(
            "invalid_slot",
            format!("Diagram '{diag_id}' has {open_n} open slot(s) at level {level}."),
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid)
        && !p.known_diagrams.iter().any(|v| {
            v.as_str() == Some(diag_id.as_str())
                || v.get("id").and_then(Value::as_str) == Some(diag_id.as_str())
        })
    {
        p.known_diagrams.push(json!({"id": diag_id, "level": 1}));
    }
    update_diagram_field(ctx, preset_slot, |diag| {
        if let Some(seed_def) = seed_from_default.as_ref()
            && resolve_diagram_id(diag).is_none()
        {
            *diag = seed_def.clone();
        }
        if diag.diagram_id.is_none() {
            diag.diagram_id = Some(diag_id.clone());
        }
        if diag.id.is_empty() {
            diag.id = diag_id.clone();
        }
        if diag.level <= 0 {
            diag.level = 1;
        }
        // RC19-5A-01: preserve pre-existing v1 `placement` entries before resizing `slots`.
        if diag.slots.is_empty() && !diag.placement.is_empty() {
            diag.slots = diag
                .placement
                .iter()
                .map(|raw| {
                    let s = raw.trim();
                    sim_data::records_entities::DiagramSlotRecord {
                        art_id: (!s.is_empty()).then(|| s.to_owned()),
                        condition: None,
                    }
                })
                .collect();
        }
        let idx = slot_index as usize;
        if diag.slots.len() <= idx {
            diag.slots.resize(
                idx + 1,
                sim_data::records_entities::DiagramSlotRecord::default(),
            );
        }
        diag.slots[idx] = sim_data::records_entities::DiagramSlotRecord {
            art_id: aid_clean.map(str::to_owned),
            condition: condition.map(str::to_owned),
        };
        if idx < diag.placement.len() {
            diag.placement[idx] = aid_clean.unwrap_or("").to_owned();
        }
        if preset_slot == "ambush" {
            diag.lay = false;
        } else if !diag
            .lay_mode
            .as_deref()
            .is_some_and(|m| !m.is_empty() && is_lay_off(m))
        {
            diag.lay = true;
        }
    })
}

/// Raises a known formation diagram by 1 level using top-level `crafting_diagrams.json` F3 cost
/// table (`cost_lt[grade] * pow(cost_growth, max(0, target - 2))`) and clamping Cap #15 strictly
/// to the diagram's own `max_level` (`RC5A-P1-05`).
pub fn raise_diagram(diagram_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(diagram_id) else {
        return err("unknown_diagram", "You do not know that formation.");
    };
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some((known, at_home, cur_lv, skill_lv, cap15)) = ctx.db.people.get(pid).map(|p| {
        let lv = known_diagram_level(p, diagram_id);
        let at_h = p
            .home_id
            .as_deref()
            .is_some_and(|h| !h.is_empty() && p.location_id.as_deref() == Some(h));
        let tp = p
            .skills
            .as_ref()
            .and_then(|m| m.get("tran_phap"))
            .map_or(0, |s| s.level);
        (
            knows_diagram(p, diagram_id, gd),
            at_h,
            lv,
            tp,
            sim_rules::dao::person_capabilities(p).contains(&15),
        )
    }) else {
        return err("no_player", "character missing");
    };
    if !known {
        return err("diagram_not_known", "You do not know that formation.");
    }
    if !at_home {
        return err("not_at_abode", "Return to your abode to raise a diagram.");
    }
    let cfg = &gd.crafting_diagrams.config;
    let strength_max = cfg
        .get("strength")
        .and_then(|s| s.get("max_level"))
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    let own_max = ddef
        .fields
        .get("max_level")
        .and_then(DataVal::as_i64)
        .unwrap_or(strength_max);
    let cap15_extra = if cap15 {
        (sim_rules::dao::capability_param_f64(gd, 15, "extra_levels", 2.0).max(0.0) as i64).max(2)
    } else {
        0
    };
    // Oracle `game_session.gd:7891-7897`: Cap #15 lifts the skill/global cap by +2, bounded by `own_max`.
    let max_lv = (strength_max.min(skill_lv + 1) + cap15_extra).min(own_max);
    if cur_lv >= max_lv {
        return err(
            "max_level",
            format!("Diagram '{diagram_id}' is already at max level {max_lv}."),
        );
    }
    let next_lv = cur_lv + 1;
    let cost = super::diagram_raise_cost(gd, ddef.grade as usize, next_lv);
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err(
            "insufficient_stones",
            format!("Need {cost:.0} LT to raise diagram."),
        );
    }
    if let Err(e) = ctx.db.ledger.burn(
        &holder,
        cost,
        &sim_state::MoneyCause::Custom("raise_diagram".to_owned()),
    ) {
        return err("insufficient_stones", e.to_string());
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut updated_known = false;
        for v in &mut p.known_diagrams {
            if v.as_str() == Some(diagram_id) {
                *v = json!({"id": diagram_id, "level": next_lv});
                updated_known = true;
            } else if v.get("id").and_then(Value::as_str) == Some(diagram_id)
                && let Some(o) = v.as_object_mut()
            {
                o.insert("level".to_owned(), Value::Number(next_lv.into()));
                updated_known = true;
            }
        }
        if !updated_known {
            p.known_diagrams
                .push(json!({"id": diagram_id, "level": next_lv}));
        }
        let mut levels = p
            .extras
            .get("diagram_levels")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        levels.insert(diagram_id.to_owned(), Value::Number(next_lv.into()));
        p.extras
            .insert("diagram_levels".to_owned(), Value::Object(levels));
        for diag_opt in [
            &mut p.diagram,
            &mut p.diagram_preset_foreseen,
            &mut p.diagram_preset_ambush,
        ] {
            if let Some(d) = diag_opt.as_mut()
                && resolve_diagram_id(d).as_deref() == Some(diagram_id)
            {
                d.level = next_lv;
            }
        }
    }
    let _ = sim_story::quests::on_formation_crafted(ctx.db, pid, ctx.abs_season());
    ack(
        "raise_diagram",
        format!("diagram {diagram_id} raised to Lv.{next_lv} ({cost:.0} LT)"),
    )
}

/// Validates one non-empty fight-prep talisman reference (item ID or template slug) for the target
/// slot (`is_defense == false` -> offense, `true` -> defense), returning canonical item ID (`IC-01`).
fn validate_prep_talisman(
    pid: PersonId,
    person: &PersonRecord,
    raw_tid: &str,
    is_defense: bool,
    ctx: &ActionCtx<'_>,
) -> Result<String, Box<Reply>> {
    let p_str = pid.to_string();
    let mut item_ids: Vec<sim_core::ItemId> = ctx.db.items_by_owner(&p_str).to_vec();
    item_ids.sort_by_key(|id| id.get());
    let mut matched: Option<&ItemRecord> = None;
    for &iid in &item_ids {
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        let tpl = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| it.template.as_ref().and_then(Value::as_str))
            .unwrap_or("");
        let id_match = it.id == raw_tid || tpl == raw_tid;
        if !id_match {
            continue;
        }
        if it.kind.as_deref() != Some("talisman") {
            return Err(Box::new(err(
                "invalid_talisman",
                format!("Item '{raw_tid}' is not a talisman."),
            )));
        }
        if it.is_phu_bao == Some(true) {
            return Err(Box::new(err(
                "invalid_talisman",
                "Phù Bảo cannot be placed in a Fight Prep talisman slot.",
            )));
        }
        if it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
            || it.lost == Some(true)
            || it.qty.unwrap_or(1.0) <= 0.0
        {
            continue;
        }
        matched = Some(it);
        if it.id == raw_tid {
            break;
        }
    }
    let Some(it) = matched else {
        return Err(Box::new(err(
            "not_owned",
            format!("You do not own an available '{raw_tid}' talisman."),
        )));
    };
    let tpl_id = it
        .template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("");
    let item_tier = it.tier.unwrap_or(0).max(0);
    if item_tier > person.realm_index {
        return Err(Box::new(err(
            "tier_too_high",
            format!(
                "Talisman tier {} exceeds your realm {}.",
                item_tier + 1,
                person.realm_index + 1
            ),
        )));
    }
    if let Some(gd) = ctx.game_data {
        let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl_id) else {
            return Err(Box::new(err(
                "unknown_talisman",
                format!("Unknown talisman template '{tpl_id}'."),
            )));
        };
        let cat = tdef
            .fields
            .get("category")
            .and_then(DataVal::as_str)
            .unwrap_or("");
        if cat != "fight_prep" {
            return Err(Box::new(err(
                "not_fight_prep",
                format!("Talisman '{tpl_id}' is not a Fight Prep talisman."),
            )));
        }
        let use_kind = tdef
            .fields
            .get("use")
            .and_then(DataVal::as_str)
            .unwrap_or("");
        let expected_ok = if is_defense {
            use_kind == "prep_defense"
        } else {
            use_kind == "prep_offense"
        };
        if !expected_ok {
            return Err(Box::new(err(
                "wrong_prep_slot",
                format!("Talisman '{tpl_id}' does not match this Fight Prep slot."),
            )));
        }
        let needs_ward = tpl_id == "huyen_thuan_phu"
            || tdef
                .fields
                .get("fight_payload")
                .and_then(|fp| fp.get("scope_gate"))
                .and_then(DataVal::as_str)
                == Some("has_slotted_shield_ward");
        if needs_ward && !has_slotted_shield_ward(person, ctx.db, gd) {
            return Err(Box::new(err(
                "missing_shield_ward",
                "huyen_thuan_phu requires active shield-ward gear or a slotted shield ward.",
            )));
        }
    }
    Ok(it.id.clone())
}

/// Sets or clears Fight Prep talismans on the canonical active preset `PersonDiagramRecord`
/// (`IC-01`, `RC5A-P0-05`):
/// - `(None, None)` on a preset slot returns `Ok` and clears BOTH slots.
/// - Partial update `(Some(off), None)` or `(None, Some(def))` preserves the unspecified slot.
/// - Passing `Some("")` clears only that specific slot while preserving the other.
/// - Single-slot kinds (`offense_prep`/`defense_prep`) set or clear only that slot.
pub fn set_fight_prep(
    preset_slot: &str,
    offense_talisman: Option<&str>,
    defense_talisman: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let slot = preset_slot.trim();
    if slot.is_empty() {
        return err("invalid_source", "source_id is required");
    }
    let normalized = slot.to_ascii_lowercase();
    let is_preset = VALID_PREP_PRESET_SLOTS.contains(&normalized.as_str());
    let is_kind = VALID_PREP_TALISMAN_KINDS.contains(&normalized.as_str());
    if !is_preset && !is_kind {
        return err("invalid_kind", "kind must be offense_prep or defense_prep");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };

    enum SlotOp {
        Keep,
        Clear,
        Set(String),
    }

    let (off_op, def_op) = if is_preset {
        if offense_talisman.is_none() && defense_talisman.is_none() {
            (SlotOp::Clear, SlotOp::Clear)
        } else {
            let o = match offense_talisman {
                None => SlotOp::Keep,
                Some(s) if s.trim().is_empty() => SlotOp::Clear,
                Some(s) => match validate_prep_talisman(pid, &person, s.trim(), false, ctx) {
                    Ok(id) => SlotOp::Set(id),
                    Err(r) => return *r,
                },
            };
            let d = match defense_talisman {
                None => SlotOp::Keep,
                Some(s) if s.trim().is_empty() => SlotOp::Clear,
                Some(s) => match validate_prep_talisman(pid, &person, s.trim(), true, ctx) {
                    Ok(id) => SlotOp::Set(id),
                    Err(r) => return *r,
                },
            };
            (o, d)
        }
    } else if matches!(
        normalized.as_str(),
        "offense_prep" | "offense" | "prep_offense"
    ) {
        let raw = offense_talisman.or(defense_talisman);
        let o = match raw.map(str::trim).filter(|s| !s.is_empty()) {
            None => SlotOp::Clear,
            Some(s) => match validate_prep_talisman(pid, &person, s, false, ctx) {
                Ok(id) => SlotOp::Set(id),
                Err(r) => return *r,
            },
        };
        (o, SlotOp::Keep)
    } else {
        let raw = defense_talisman.or(offense_talisman);
        let d = match raw.map(str::trim).filter(|s| !s.is_empty()) {
            None => SlotOp::Clear,
            Some(s) => match validate_prep_talisman(pid, &person, s, true, ctx) {
                Ok(id) => SlotOp::Set(id),
                Err(r) => return *r,
            },
        };
        (SlotOp::Keep, d)
    };

    let target_preset = if is_preset {
        normalized
    } else {
        ctx.active_diagram_preset.clone()
    };
    let starter = ctx.game_data.map(fight_compile_extra::starter_diagram_id);
    update_diagram_field(ctx, &target_preset, |diag| {
        if resolve_diagram_id(diag).is_none()
            && let Some(st) = starter.filter(|s| !s.is_empty())
        {
            diag.diagram_id = Some(st.to_owned());
            diag.id = st.to_owned();
            if diag.level <= 0 {
                diag.level = 1;
            }
        }
        match off_op {
            SlotOp::Keep => {}
            SlotOp::Clear => diag.offense_talisman = None,
            SlotOp::Set(id) => diag.offense_talisman = Some(id),
        }
        match def_op {
            SlotOp::Keep => {}
            SlotOp::Clear => diag.defense_talisman = None,
            SlotOp::Set(id) => diag.defense_talisman = Some(id),
        }
    })
}

fn update_diagram_field(
    ctx: &mut ActionCtx<'_>,
    preset_slot: &str,
    mutate: impl FnOnce(&mut sim_data::records_entities::PersonDiagramRecord),
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    // RC15-5A-36: a first edit of the foreseen/ambush preset starts from the default formation.
    let seed = person.diagram.clone().unwrap_or_default();
    let target = match preset_slot {
        "foreseen" => &mut person.diagram_preset_foreseen,
        "ambush" => &mut person.diagram_preset_ambush,
        _ => &mut person.diagram,
    };
    let diag = target.get_or_insert_with(|| {
        let mut d = seed;
        if preset_slot == "ambush" {
            d.lay = false;
            d.lay_mode = Some("off".to_owned());
        }
        d
    });
    mutate(diag);
    ack("formation_update", format!("updated preset {preset_slot}"))
}
