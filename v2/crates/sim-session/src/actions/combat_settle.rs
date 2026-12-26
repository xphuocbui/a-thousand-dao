//! Shared combat-prep gates and post-fight settlement: the shield-ward gate, combat pill belt
//! arming + consumption, and spar losses (`RC15-5A-13`, `RC15-5A-37`, `RC15-5A-51`, `RC15-5A-66`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::types::{LogKind, LogRow};
use sim_core::{ItemId, PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::rules::{add_dan_doc, vitality_floor};
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::WorldDb;

use crate::actions::{ActionCtx, ack, err, item_template_id, parse_item_id};
use crate::views::equipped_slot_map;

const BELT_PILL_KEY: &str = "combat_belt_pill";
const BELT_PILLS_KEY: &str = "combat_belt_pills";
/// Prefix of the compiled belt-pill effect IDs (`combat_belt:{recipe}` / `combat_belt:{recipe}#{n}`).
const BELT_EFFECT_PREFIX: &str = "combat_belt:";
/// Share of the normal injury vitality loss taken by a spar's loser (`interaction_service.gd`).
const SPAR_LOSS_SHARE: f64 = 0.50;

/// `true` when `it` is in `owner`'s free inventory: owned, stocked, and neither reserved,
/// consigned, lost, nor destroyed.
fn is_free_stock(it: &ItemRecord, owner: &str) -> bool {
    it.owner_id.as_deref() == Some(owner)
        && it.qty.unwrap_or(1.0) > 0.0
        && it.reserved != Some(true)
        && it.consigned != Some(true)
        && it.lost != Some(true)
        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
}

fn positive(v: Option<&DataVal>) -> bool {
    v.and_then(DataVal::as_f64).is_some_and(|x| x > 0.0)
}

/// SSOT gate for `huyen_thuan_phu` (`RC15-5A-37`, oracle `fighter_compiler.gd:1971-2026`): a slotted
/// or pouched talisman with a shield payload, or worn gear whose named wards or base common ward
/// raise a shield. Matches the fight compiler's own check.
pub(super) fn has_slotted_shield_ward(person: &PersonRecord, db: &WorldDb, gd: &GameData) -> bool {
    let owner = person.id.as_str();
    let tal_has_shield = |tpl: &str| {
        gd.crafting_talismans
            .talismans
            .get_by_key(tpl)
            .and_then(|d| d.fields.get("art_spec"))
            .is_some_and(|a| positive(a.get("s_tal")))
    };
    let live_talisman_tpl = |raw: &str| {
        parse_item_id(raw)
            .and_then(|iid| db.items.get(iid))
            .filter(|it| {
                is_free_stock(it, owner)
                    && it.kind.as_deref().is_none_or(|k| k == "talisman")
                    && it.is_phu_bao != Some(true)
            })
            .map(item_template_id)
            .filter(|s| !s.is_empty())
    };
    let slotted = person.slotted_talismans.as_ref().and_then(Value::as_array);
    for v in slotted.into_iter().flatten() {
        let tpl = v
            .get("template_id")
            .or_else(|| v.get("template"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| live_talisman_tpl(v.get("item_id").and_then(Value::as_str)?));
        if tpl.is_some_and(tal_has_shield) {
            return true;
        }
    }
    if !person.is_player
        && let Some(pouch) = person.talisman_pouch.as_ref().and_then(Value::as_array)
        && pouch.iter().any(|v| {
            v.get("item_id")
                .or_else(|| v.get("id"))
                .unwrap_or(v)
                .as_str()
                .and_then(live_talisman_tpl)
                .is_some_and(tal_has_shield)
        })
    {
        return true;
    }
    equipped_slot_map(person).values().any(|raw| {
        let Some(it) = parse_item_id(raw)
            .and_then(|iid| db.items.get(iid))
            .filter(|it| is_free_stock(it, owner))
        else {
            return false;
        };
        let named_shield = it
            .named
            .as_deref()
            .and_then(|n| gd.combat_items.get_by_key(n))
            .is_some_and(|c| c.wards.iter().any(|w| positive(w.fields.get("shield"))));
        let base_shield = it
            .base
            .as_deref()
            .and_then(|b| gd.combat_bases.get_by_key(b))
            .and_then(|b| b.common_ward_obj.as_ref())
            .and_then(|cw| cw.get("fields"))
            .is_some_and(|f| positive(f.get("shield")));
        named_shield || base_shield
    })
}

/// Combat pill-belt capacity: `1 + free_slots.pill` from the sheet, held effects, and worn named items.
fn belt_capacity(person: &PersonRecord, db: &WorldDb, gd: &GameData, sheet: &StatSheet) -> usize {
    let mut names: Vec<&str> = sheet.held_effects().iter().map(String::as_str).collect();
    for raw in equipped_slot_map(person).values() {
        let effects = parse_item_id(raw)
            .and_then(|iid| db.items.get(iid))
            .filter(|it| is_free_stock(it, &person.id))
            .and_then(|it| gd.combat_items.get_by_key(it.named.as_deref()?));
        if let Some(cit) = effects {
            names.extend(cit.effects.iter().filter_map(DataVal::as_str));
        }
    }
    let mut seen: Vec<&str> = Vec::new();
    let mut extra = gmath::floori(sheet.total("free_slots_pill")).max(0);
    for raw in names {
        let short = raw.split(" (").next().unwrap_or(raw);
        if seen.contains(&short) {
            continue;
        }
        seen.push(short);
        if let Some(ed) = gd.combat_effects.get_by_key(short).filter(|e| !e.not_run) {
            extra += ed
                .free_slots
                .iter()
                .filter(|(k, _)| k.as_str() == "pill")
                .map(|(_, &n)| (n as i64).max(0))
                .sum::<i64>();
        }
    }
    1 + usize::try_from(extra).unwrap_or(0)
}

/// Arms (or, with an empty selection, clears) the combat pill belt (`RC15-5A-66`). `raw` is one
/// owned pill item ID or recipe ID, or a comma-separated list up to the belt capacity.
pub(super) fn arm_combat_belt(
    pid: PersonId,
    raw: &str,
    op: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tokens: Vec<&str> = raw
        .split(',')
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    let owner = pid.to_string();
    let Some(person) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    for (i, tok) in tokens.iter().enumerate() {
        let direct = parse_item_id(tok);
        let matched = ctx.db.items_by_owner(&owner).iter().find_map(|&iid| {
            let it = ctx.db.items.get(iid)?;
            let hit = direct == Some(iid) || item_template_id(it) == *tok;
            (hit && it.kind.as_deref() == Some("pill") && is_free_stock(it, &owner)).then_some(it)
        });
        let Some(it) = matched else {
            return err("not_owned", format!("You do not own pill '{tok}'."));
        };
        if let Some(gd) = ctx.game_data {
            let is_combat = gd
                .items_recipes
                .recipes
                .get_by_key(item_template_id(it))
                .is_some_and(|r| r.combat_belt.is_some());
            if !is_combat {
                return err(
                    "not_combat_pill",
                    format!("Pill '{tok}' has no use in a fight."),
                );
            }
        }
        let same = tokens[..=i].iter().filter(|t| *t == tok).count() as f64;
        if direct.is_some() && same > it.qty.unwrap_or(1.0) {
            return err("not_owned", format!("You do not own {same:.0}x '{tok}'."));
        }
    }
    if tokens.len() > 1 {
        let cap = ctx.game_data.map_or(1, |gd| {
            let sheet = crate::views::fight::build_full_sheet(
                person,
                ctx.db,
                gd,
                crate::views::fight::CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..crate::views::fight::CompileGraphs::default()
                },
            );
            belt_capacity(person, ctx.db, gd, &sheet)
        });
        if tokens.len() > cap {
            return err(
                "belt_full",
                format!(
                    "Your pill belt holds {cap} pill(s) (asked for {}).",
                    tokens.len()
                ),
            );
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        write_belt(p, &tokens);
    }
    ack(op, format!("set {BELT_PILL_KEY}='{}'", tokens.join(",")))
}

fn write_belt<S: AsRef<str>>(p: &mut PersonRecord, tokens: &[S]) {
    match tokens.first() {
        Some(first) => {
            p.extras
                .insert(BELT_PILL_KEY.to_owned(), json!(first.as_ref()));
        }
        None => {
            p.extras.shift_remove(BELT_PILL_KEY);
        }
    }
    if tokens.len() > 1 {
        let list: Vec<&str> = tokens.iter().map(AsRef::as_ref).collect();
        p.extras.insert(BELT_PILLS_KEY.to_owned(), json!(list));
    } else {
        p.extras.shift_remove(BELT_PILLS_KEY);
    }
}

fn armed_tokens(p: &PersonRecord) -> Vec<String> {
    let multi: Vec<String> = p
        .extras
        .get(BELT_PILLS_KEY)
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    if !multi.is_empty() {
        return multi;
    }
    p.extras
        .get(BELT_PILL_KEY)
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(|s| vec![s.to_owned()])
        .unwrap_or_default()
}

fn pill_quality(it: &ItemRecord) -> i64 {
    it.quality.as_ref().and_then(Value::as_i64).unwrap_or(0)
}

/// Recipe IDs of side `A`'s belt pills that fired, in log order (one entry per use).
fn fired_belt_pills(log: &[LogRow]) -> Vec<String> {
    log.iter()
        .filter(|r| r.kind == LogKind::Effect && r.side == 'A')
        .filter_map(|r| r.name.strip_prefix(BELT_EFFECT_PREFIX))
        .map(|rid| rid.split('#').next().unwrap_or(rid).to_owned())
        .filter(|rid| !rid.is_empty())
        .collect()
}

/// Settles side `A`'s combat pill belt after a fight (`RC15-5A-13`, oracle
/// `event_resolver.gd::_settle_combat_belt_pill`): each fired belt pill uses up 1 unit (the armed
/// stack first, else the best-quality stack of that recipe) and adds its pill toxicity (x1.5 with
/// Nine Furnaces); belt slots with no stock left are cleared. Returns the number of pills used.
pub(super) fn settle_combat_belt_pill(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    sheet: &StatSheet,
    log: &[LogRow],
) -> usize {
    let owner = pid.to_string();
    let Some(armed) = db.people.get(pid).map(armed_tokens) else {
        return 0;
    };
    if armed.is_empty() {
        return 0;
    }
    let toxicity_mult = if sheet.has_held_effect("Nine Furnaces") {
        1.5
    } else {
        1.0
    };
    let is_stock_of = |it: &ItemRecord, rid: &str| {
        it.kind.as_deref() == Some("pill")
            && is_free_stock(it, &owner)
            && item_template_id(it) == rid
    };
    let fired = fired_belt_pills(log);
    for rid in &fired {
        let stock: Vec<ItemId> = db
            .items_by_owner(&owner)
            .iter()
            .copied()
            .filter(|&iid| db.items.get(iid).is_some_and(|it| is_stock_of(it, rid)))
            .collect();
        let pick = armed
            .iter()
            .filter_map(|t| parse_item_id(t))
            .find(|iid| stock.contains(iid))
            .or_else(|| {
                stock.iter().copied().max_by_key(|&iid| {
                    let q = db.items.get(iid).map_or(0, pill_quality);
                    (q, std::cmp::Reverse(iid.as_u32()))
                })
            });
        if let Some(iid) = pick {
            let left = db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - 1.0;
            if left <= 1e-6 {
                let _ = db.remove_item(iid);
            } else if let Some(it) = db.items.get_mut(iid) {
                it.qty = Some(left);
            }
        }
        let toxicity = gd
            .items_recipes
            .recipes
            .get_by_key(rid)
            .and_then(|r| r.combat_belt.as_ref()?.get("dan_doc")?.as_f64())
            .unwrap_or(0.0)
            * toxicity_mult;
        if toxicity > 0.0
            && let Some(p) = db.people.get_mut(pid)
        {
            add_dan_doc(p, gd, sheet, toxicity);
        }
    }
    if !fired.is_empty() {
        let still_armed: Vec<String> = armed
            .iter()
            .filter(|tok| {
                db.items_by_owner(&owner).iter().any(|&iid| {
                    db.items.get(iid).is_some_and(|it| {
                        (it.id == **tok || item_template_id(it) == tok.as_str())
                            && it.kind.as_deref() == Some("pill")
                            && is_free_stock(it, &owner)
                    })
                })
            })
            .cloned()
            .collect();
        if still_armed.len() < armed.len()
            && let Some(p) = db.people.get_mut(pid)
        {
            write_belt(p, &still_armed);
        }
    }
    fired.len()
}

/// Non-lethal spar loss (`RC15-5A-51`, AC-NI-17): the loser drops half the normal injury share of
/// vitality, never below the vitality floor.
pub(super) fn apply_spar_loss(db: &mut WorldDb, gd: &GameData, loser: PersonId) {
    let loss_pct = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|m| m.get("injury_khi_huyet_loss_pct"))
        .and_then(DataVal::as_f64)
        .unwrap_or(20.0);
    if let Some(p) = db.people.get_mut(loser) {
        let floor = vitality_floor(gd).min(p.vitality);
        p.vitality = (p.vitality - loss_pct / 100.0 * SPAR_LOSS_SHARE).max(floor);
    }
}
