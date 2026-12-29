//! Shared combat-prep gates and post-fight settlement: the shield-ward gate, combat pill belt
//! arming + consumption, and spar losses (`RC15-5A-13`, `RC15-5A-37`, `RC15-5A-51`, `RC15-5A-66`).

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::engine::run_fight;
use sim_combat::tribulation::{
    TalismanSettleInput, TalismanUsage, settle_talismans_with_free_uses,
};
use sim_combat::types::{FightOptions, FightResult, LogKind, LogRow, Setup, TAG_NONE};
use sim_core::{ItemId, PersonId, fnv1a_64_str, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::rules::{add_dan_doc, vitality_floor};
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::WorldDb;

use crate::actions::observer::charge_formation_lay_fuel_with_sheet;
use crate::actions::{ActionCtx, ack, err, item_template_id, parse_item_id};
use crate::views::equipped_slot_map;
use crate::views::fight::{
    CompileGraphs, FightCompileContext, build_full_sheet, compile_person_profile_with_ctx,
    get_or_compile_combat_env_arc,
};

const BELT_PILL_KEY: &str = "combat_belt_pill";
const BELT_PILLS_KEY: &str = "combat_belt_pills";
/// Prefix of the compiled belt-pill effect IDs (`combat_belt:{recipe}` / `combat_belt:{recipe}#{n}`).
const BELT_EFFECT_PREFIX: &str = "combat_belt:";
/// Share of the normal injury vitality loss taken by a spar's loser (`interaction_service.gd`).
const SPAR_LOSS_SHARE: f64 = 0.50;

/// `true` when `it` is in `owner`'s free inventory: owned, stocked, and neither reserved,
/// consigned, lost, nor destroyed.
pub(crate) fn is_free_stock(it: &ItemRecord, owner: &str) -> bool {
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

/// Arms (or, with an empty selection, clears) the combat pill belt (`RC15-5A-66`, `RC16-5A-13`).
/// Tracks cumulative claimed quantity per concrete `ItemId` across both ID and recipe-slug tokens.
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
    let mut claimed: BTreeMap<u32, f64> = BTreeMap::new();
    for tok in &tokens {
        let direct = parse_item_id(tok);
        let mut saw_owned = false;
        let matched = ctx.db.items_by_owner(&owner).iter().find_map(|&iid| {
            let it = ctx.db.items.get(iid)?;
            let hit = direct == Some(iid) || item_template_id(it) == *tok;
            if !(hit && it.kind.as_deref() == Some("pill") && is_free_stock(it, &owner)) {
                return None;
            }
            saw_owned = true;
            let used = claimed.get(&iid.as_u32()).copied().unwrap_or(0.0);
            let avail = it.qty.unwrap_or(1.0) - used;
            (avail + 1e-6 >= 1.0).then_some((iid, it))
        });
        let Some((iid, it)) = matched else {
            return if saw_owned {
                err("not_owned", format!("You do not own enough '{tok}' pills."))
            } else {
                err("not_owned", format!("You do not own pill '{tok}'."))
            };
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
        *claimed.entry(iid.as_u32()).or_insert(0.0) += 1.0;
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
    // RC16-5A-13: keep nested `extras["fight_prep"]` synchronized so cleared/consumed belt pills
    // never resurrect via `fight_compile_loadout.rs`'s `fight_prep` precedence.
    if let Some(fp) = p
        .extras
        .get_mut("fight_prep")
        .and_then(Value::as_object_mut)
    {
        match tokens.first() {
            Some(first) => {
                fp.insert(BELT_PILL_KEY.to_owned(), json!(first.as_ref()));
            }
            None => {
                fp.remove(BELT_PILL_KEY);
            }
        }
        if tokens.len() > 1 {
            let list: Vec<&str> = tokens.iter().map(AsRef::as_ref).collect();
            fp.insert(BELT_PILLS_KEY.to_owned(), json!(list));
        } else {
            fp.remove(BELT_PILLS_KEY);
        }
    }
}

fn armed_tokens(p: &PersonRecord) -> Vec<String> {
    let extract_tok = |v: &Value| -> Option<String> {
        v.as_str()
            .or_else(|| v.get("item_id").and_then(Value::as_str))
            .or_else(|| v.get("id").and_then(Value::as_str))
            .or_else(|| v.get("recipe_id").and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let fp = p.extras.get("fight_prep").and_then(Value::as_object);
    let multi: Vec<String> = fp
        .and_then(|m| m.get(BELT_PILLS_KEY))
        .or_else(|| p.extras.get(BELT_PILLS_KEY))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(extract_tok)
        .collect();
    if !multi.is_empty() {
        return multi;
    }
    fp.and_then(|m| m.get(BELT_PILL_KEY))
        .or_else(|| p.extras.get(BELT_PILL_KEY))
        .and_then(extract_tok)
        .map(|s| vec![s])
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

/// Applies positive finite `SideEnd.life_cost_years` onto `p.age` (`RC16-5A-13`,
/// oracle `combat_service.gd:158-167`).
pub(super) fn apply_combat_life_cost(db: &mut WorldDb, pid: PersonId, life_cost_years: f64) {
    if life_cost_years.is_finite()
        && life_cost_years > 0.0
        && let Some(p) = db.people.get_mut(pid)
    {
        p.age += life_cost_years;
    }
}

/// Parameters for a live compiled 1v1 player combat encounter (`RC16-5A-13`, `IC-W16-M2-01/10`).
pub(super) struct PlayerDuelSpec<'a> {
    pub player_pid: PersonId,
    pub opponent_pid: PersonId,
    pub situation: &'a str,
    pub no_heal: bool,
    pub pure_arena: bool,
    pub save_meters: bool,
    pub mark_fight_end_hook: bool,
    pub seed_tag: &'a str,
    pub ground_tags: &'a [String],
}

/// Pure execution output of a compiled 1v1 duel before world-state settlement.
pub(super) struct ExecutedDuel {
    pub player_won: bool,
    pub result: FightResult,
    pub player_diagram_always: bool,
    pub opponent_diagram_always: bool,
    pub seed: u64,
}

/// Compiles and executes a 1v1 duel against an immutable [`WorldDb`] (usable directly inside
/// `challenge_sect_head_with_duel`'s `&WorldDb` callback as well as [`run_and_settle_player_duel`]).
pub(super) fn execute_compiled_duel(
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    world_seed: u64,
    abs_season: i64,
    spec: &PlayerDuelSpec<'_>,
) -> Option<ExecutedDuel> {
    let p_rec = db.people.get(spec.player_pid)?;
    let o_rec = db.people.get(spec.opponent_pid)?;
    let (k, lib) = get_or_compile_combat_env_arc(gd).ok()?;
    let eff_sit = if spec.situation.trim().is_empty() {
        "foreseen"
    } else {
        spec.situation.trim()
    };
    let compile_ctx = FightCompileContext {
        situation: Some(eff_sit),
        pure_arena: spec.pure_arena,
        exclude_belt_pills: spec.pure_arena,
        prep_preset_override: (!spec.pure_arena).then_some(eff_sit),
        ..FightCompileContext::default()
    };
    let pa = compile_person_profile_with_ctx(p_rec, db, gd, &k, &lib, graphs, compile_ctx).ok()?;
    let pb = compile_person_profile_with_ctx(o_rec, db, gd, &k, &lib, graphs, compile_ctx).ok()?;
    let p_sheet = build_full_sheet(p_rec, db, gd, graphs);
    let o_sheet = build_full_sheet(o_rec, db, gd, graphs);
    let seed = fnv1a_64_str(&format!(
        "{world_seed}:{}:{abs_season}:{}:{}",
        spec.seed_tag, spec.player_pid, spec.opponent_pid
    ));
    let mut tags = Vec::new();
    for raw_tag in spec.ground_tags {
        let tid = k.intern_tag(raw_tag.trim());
        if tid != TAG_NONE && !tags.contains(&tid) {
            tags.push(tid);
        }
    }
    let result = run_fight(
        &pa,
        &pb,
        &k,
        seed,
        &FightOptions {
            fixed_order: true,
            log_enabled: !spec.pure_arena,
            track_telemetry: false,
            setup: Setup {
                no_heal: spec.no_heal,
                tags,
                ..Setup::default()
            },
        },
    );
    let player_won = result.win_code() == "A";
    Some(ExecutedDuel {
        player_won,
        result,
        player_diagram_always: p_sheet.has_flag("diagram_always"),
        opponent_diagram_always: o_sheet.has_flag("diagram_always"),
        seed,
    })
}

/// Settles lay fuel, belt pills, Phù Bảo/combat/prep talismans, `life_cost_years`, `fight_meters`,
/// and the `on_fight_end` hook marker after an [`ExecutedDuel`] (`RC16-5A-13`, `RC17-5A-03`).
pub(super) fn settle_executed_duel(
    db: &mut WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    world_seed: u64,
    spec: &PlayerDuelSpec<'_>,
    duel: &ExecutedDuel,
) {
    let settle_tal = !spec.seed_tag.eq_ignore_ascii_case("spar");
    settle_executed_duel_opts(db, gd, graphs, world_seed, spec, duel, settle_tal);
}

fn settle_executed_duel_opts(
    db: &mut WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    world_seed: u64,
    spec: &PlayerDuelSpec<'_>,
    duel: &ExecutedDuel,
    settle_tal: bool,
) {
    apply_combat_life_cost(db, spec.player_pid, duel.result.a_end.life_cost_years);
    apply_combat_life_cost(db, spec.opponent_pid, duel.result.b_end.life_cost_years);
    if !spec.pure_arena {
        let is_blind = spec.situation.trim().eq_ignore_ascii_case("blind");
        let p_snap = db.people.get(spec.player_pid).cloned();
        let o_snap = db.people.get(spec.opponent_pid).cloned();
        if let Some(ref p_rec) = p_snap {
            let p_sheet = build_full_sheet(p_rec, db, gd, graphs);
            let _ = charge_formation_lay_fuel_with_sheet(
                db,
                gd,
                spec.player_pid,
                is_blind,
                duel.player_diagram_always,
                Some(&p_sheet),
            );
            settle_combat_belt_pill(db, gd, spec.player_pid, &p_sheet, &duel.result.log);
            if settle_tal {
                settle_single_fight_talismans(
                    db,
                    gd,
                    spec.player_pid,
                    &p_sheet,
                    world_seed,
                    spec.situation,
                    duel,
                );
            }
            super::combat_settle_life::settle_duel_life_stats(db, &p_sheet, spec, duel);
        }
        if let Some(ref o_rec) = o_snap {
            let o_sheet = build_full_sheet(o_rec, db, gd, graphs);
            let _ = charge_formation_lay_fuel_with_sheet(
                db,
                gd,
                spec.opponent_pid,
                is_blind,
                duel.opponent_diagram_always,
                Some(&o_sheet),
            );
        }
        if spec.save_meters
            && !duel.result.a_end.meters.is_empty()
            && let Some(p) = db.people.get_mut(spec.player_pid)
        {
            let mut fm = p
                .fight_meters
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            for (mk, mv) in duel.result.a_end.meters.iter() {
                if mv.is_finite() {
                    fm.insert(mk.clone(), json!(mv));
                }
            }
            p.fight_meters = Some(Value::Object(fm));
        }
    }
    if spec.mark_fight_end_hook
        && let Some(p) = db.people.get_mut(spec.player_pid)
    {
        p.extras
            .insert("pending_fight_end_hook".to_owned(), Value::Bool(true));
    }
}

fn settle_single_fight_talismans(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    sheet: &StatSheet,
    world_seed: u64,
    situation: &str,
    duel: &ExecutedDuel,
) {
    let p_str = pid.to_string();
    let eff_sit = if situation.trim().is_empty() {
        "foreseen"
    } else {
        situation.trim()
    };
    let (off_res, def_res) = if !eff_sit.eq_ignore_ascii_case("blind")
        && let Some(p) = db.people.get(pid)
    {
        let has_ward = has_slotted_shield_ward(p, db, gd);
        (
            crate::actions::story::resolve_duel_prep(p, db, gd, eff_sit, true, has_ward),
            crate::actions::story::resolve_duel_prep(p, db, gd, eff_sit, false, has_ward),
        )
    } else {
        (None, None)
    };
    let (off_iid, def_iid) = (off_res.as_ref().map(|x| x.1), def_res.as_ref().map(|x| x.1));
    let (offense_prep, defense_prep) = (off_res.map(|x| x.0), def_res.map(|x| x.0));
    let pb_opt = db.people.get(pid).and_then(|p| {
        let pb_id = p.slotted_phu_bao.as_ref()?.get("item_id")?.as_str().filter(|s| !s.is_empty())?;
        let iid = parse_item_id(pb_id)?;
        let it = db.items.get(iid)?;
        if is_free_stock(it, &p_str) && it.is_phu_bao == Some(true) {
            Some((iid, it.charges.unwrap_or(0.0).max(0.0) as i32))
        } else {
            None
        }
    });
    let usages: Vec<TalismanUsage> = duel
        .result
        .a_end
        .talisman_usages
        .iter()
        .filter(|u| u.fired > 0)
        .map(|u| TalismanUsage {
            slot: u.slot.max(0) as usize,
            free_slot: u.free_slot,
            art_id: u.art_id.clone(),
            template: u.tpl.clone(),
            tier: u.tier,
            fired: u.fired,
        })
        .collect();
    if usages.is_empty()
        && duel.result.a_end.pb_charges_used <= 0
        && offense_prep.is_none()
        && defense_prep.is_none()
    {
        return;
    }
    let keep_half_k = gd
        .crafting_talismans
        .config
        .get("keep_half_k")
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0);
    let plan = settle_talismans_with_free_uses(
        &TalismanSettleInput {
            world_seed: world_seed as i64,
            tribulation_id: duel.seed as i64,
            talisman_keep_pct: sheet.total("talisman_keep_pct").max(0.0),
            keep_half_k,
            phu_bao_charges_initial: pb_opt.map_or(-1, |(_, ch)| ch),
            phu_bao_charges_used: duel.result.a_end.pb_charges_used,
            offense_prep,
            defense_prep,
            slotted_combat: usages,
            legacy_stock: Default::default(),
        },
        sim_rules::crafting::talismans::free_uses_per_talisman(sheet.held_effects()),
    );
    if let Some((pb_iid, _)) = pb_opt
        && plan.phu_bao_charges_used > 0
        && plan.phu_bao_charges_left >= 0
    {
        if plan.phu_bao_burned || plan.phu_bao_charges_left <= 0 {
            let _ = db.remove_item(pb_iid);
            if let Some(p) = db.people.get_mut(pid) {
                p.slotted_phu_bao = None;
            }
        } else if let Some(it) = db.items.get_mut(pb_iid) {
            it.charges = Some(f64::from(plan.phu_bao_charges_left));
        }
    }
    for ded in &plan.deductions {
        let mut rem = ded.deducted.max(0) as f64;
        let preferred = match ded.source {
            "offense_prep" => off_iid,
            "defense_prep" => def_iid,
            _ => None,
        };
        let mut ids: Vec<ItemId> = preferred.into_iter().collect();
        for &iid in db.items_by_owner(&p_str) {
            if !ids.contains(&iid) {
                ids.push(iid);
            }
        }
        for iid in ids {
            if rem <= 1e-6 {
                break;
            }
            let matches = db.items.get(iid).is_some_and(|it| {
                is_free_stock(it, &p_str)
                    && it.is_phu_bao != Some(true)
                    && it.kind.as_deref().is_some_and(|k| k.contains("talisman"))
                    && item_template_id(it) == ded.template.as_str()
                    && (ded.tier < 0 || it.tier.unwrap_or(0) as i32 == ded.tier)
            });
            if !matches {
                continue;
            }
            let q = db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
            if q <= rem + 1e-6 {
                let _ = db.remove_item(iid);
                rem -= q;
            } else if let Some(it) = db.items.get_mut(iid) {
                it.qty = Some(q - rem);
                rem = 0.0;
            }
        }
    }
    crate::actions::story::clear_exhausted_duel_prep(db, pid);
}

/// Runs and settles a compiled 1v1 player duel atomically (`RC16-5A-13`).
pub(super) fn run_and_settle_player_duel(
    db: &mut WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    world_seed: u64,
    abs_season: i64,
    spec: &PlayerDuelSpec<'_>,
) -> Option<ExecutedDuel> {
    let duel = execute_compiled_duel(db, gd, graphs, world_seed, abs_season, spec)?;
    settle_executed_duel(db, gd, graphs, world_seed, spec, &duel);
    Some(duel)
}

/// Runs and settles a friendly spar (`RC17-5A-03`): preserves diagram lay fuel and combat belt
/// pill settlement while exempting slotted combat talismans, fight-prep talismans, and Phù Bảo.
pub(super) fn run_and_settle_friendly_spar(
    db: &mut WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
    world_seed: u64,
    abs_season: i64,
    spec: &PlayerDuelSpec<'_>,
) -> Option<ExecutedDuel> {
    let duel = execute_compiled_duel(db, gd, graphs, world_seed, abs_season, spec)?;
    settle_executed_duel_opts(db, gd, graphs, world_seed, spec, &duel, false);
    Some(duel)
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
