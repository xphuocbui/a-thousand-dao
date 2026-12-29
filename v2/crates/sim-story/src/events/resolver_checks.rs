//! Event choice check evaluation (`Chance`, `RealmCheck`, `Combat`, `Stat` with derived
//! equipped stealth/flee bonuses) extracted from `events::resolver` (`<= 780` LOC).

use sim_core::{GodotPcg32, ItemId, PersonId, gmath};
use sim_data::{GameData, ItemRecord};
use sim_rules::character::stat_sheet::{ModKind, ModSource, SheetContext, build_numeric};
use sim_rules::character::traits::effects_from_game_data;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::items::{EquipConfig, extract_equipped_ids};
use sim_state::WorldDb;
use sim_world::build_gen::cast_builds::extract_root_state;

use crate::cast_life::natal_sync::{
    collect_tech_side_tree_mods, collect_way_mods_and_effects, parse_active_masteries,
};
use crate::events::stories::EventCheck;

/// Borrowed combat check descriptor passed to a caller-supplied combat callback
/// (`IC-W16-M2-01` / `RC16-4A-P0-02`).
#[derive(Debug, Clone)]
pub struct CombatCheckRequest<'a> {
    /// Actor resolving the event choice.
    pub root_pid: PersonId,
    /// Resolved opponent [`PersonId`] when `enemy_spec` or `event.npc_id` binds a live NPC.
    pub enemy_id: Option<PersonId>,
    /// Authored enemy specifier (`"other"`, `"event_npc"`, explicit person ID, or `""`).
    pub enemy_spec: &'a str,
    /// Combat situation (`"foreseen"`, `"ambush"`, or `""`).
    pub situation: &'a str,
    /// Whether healing is disallowed during the fight.
    pub no_heal: bool,
    /// Resolved event place ID (`event.place_id` or root's `location_id`).
    pub place_id: &'a str,
    /// Ground/terrain tags at `place_id`.
    pub ground_tags: Vec<String>,
    /// Authored fallback win probability for ratio fallback or synthetic enemy scaling.
    pub base_prob: f64,
    /// Current year.
    pub year: i32,
    /// Current absolute season.
    pub abs_season: i64,
}

/// Result returned by a caller-supplied event combat callback (`IC-W16-M2-01`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct CombatCheckOutcome {
    /// True when the root actor won the combat encounter.
    pub won: bool,
    /// Summary lines appended to [`crate::events::resolver::ResolveOutcome::lines`].
    pub lines: Vec<String>,
}

/// Resolves the combat opponent [`PersonId`] from `enemy_spec` and `event` scopes.
pub(super) fn resolve_combat_enemy_pid(
    event: &crate::events::stories::LiveEvent,
    enemy_spec: &str,
) -> Option<PersonId> {
    let raw = match enemy_spec {
        "synthetic" | "none" => return None,
        "other" => {
            if !event.story_anchor_id.is_empty() {
                event.story_anchor_id.as_str()
            } else {
                event.npc_id.as_str()
            }
        }
        "" | "event_npc" | "npc" => event.npc_id.as_str(),
        explicit => explicit,
    };
    raw.parse::<PersonId>()
        .ok()
        .or_else(|| event.npc_id.parse::<PersonId>().ok())
}

/// Extracts deterministic terrain/ground tags for `place_id` to pass to `sim-session::views::fight_compile`.
pub(super) fn extract_place_ground_tags(db: &WorldDb, place_id: &str) -> Vec<String> {
    let mut tags = Vec::new();
    let Some(pl) = crate::events::materialize::place_by_str(db, place_id) else {
        return tags;
    };
    let mut push_uniq = |s: &str| {
        let t = s.trim();
        if !t.is_empty() && !tags.iter().any(|x| x == t) {
            tags.push(t.to_owned());
        }
    };
    push_uniq(crate::events::conditions_custom::place_biome(pl));
    if let Some(k) = pl.kind.as_deref() {
        push_uniq(k);
    }
    if let Some(pt) = pl.place_type.as_deref() {
        push_uniq(pt);
    }
    if let Some(arr) = pl.extras.get("tags").and_then(serde_json::Value::as_array) {
        for v in arr {
            if let Some(s) = v.as_str() {
                push_uniq(s);
            }
        }
    }
    tags
}

/// Parameters for [`try_commit_event_dao_lu`].
pub(super) struct DaoLuCommitCtx<'a> {
    pub(super) is_story: bool,
    pub(super) authored: bool,
    pub(super) allow_vow_break: bool,
    pub(super) abs_season: i64,
    pub(super) cause_kind: &'a str,
}

/// Validates upfront choice-level Dao Lu eligibility, resolving `other_id: Some("other")` and
/// `allow_vow_break` on authored `TieOp` effects (`RC16-4A-P0-01`).
pub(super) fn check_choice_dao_lu_eligible(
    db: &WorldDb,
    event: &crate::events::stories::LiveEvent,
    choice: &crate::events::stories::EventChoice,
    root_pid: PersonId,
) -> bool {
    let is_story = event.source == "story";
    let dl_meta = choice
        .always
        .iter()
        .chain(choice.on_success.effects.iter())
        .chain(choice.on_failure.effects.iter())
        .find_map(|e| match e {
            crate::events::stories::EventEffect::TieOp {
                op,
                other_id,
                allow_vow_break,
                ..
            } if matches!(op.as_str(), "pin_dao_lu" | "dao_lu") => {
                Some((other_id.as_deref(), *allow_vow_break))
            }
            _ => None,
        });
    let (dl_other_spec, dl_allow_vow) = dl_meta.unwrap_or((None, false));
    let dl_other_id = match dl_other_spec {
        Some("other") if !event.story_anchor_id.is_empty() => event.story_anchor_id.as_str(),
        Some(s) if !s.is_empty() && s != "other" => s,
        _ if !event.npc_id.is_empty() => event.npc_id.as_str(),
        _ => event.story_anchor_id.as_str(),
    };
    match (
        db.people.get(root_pid),
        dl_other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id)),
    ) {
        (Some(r), Some(o)) => {
            crate::events::materialize::can_pair_dao_lu_with_vow(db, r, o, is_story, dl_allow_vow)
                && (is_story || crate::events::materialize::dao_lu_attainable_ok(db, r, o))
        }
        _ => false,
    }
}

/// Counts promised reward grants inside a choice outcome for empty-grant fallback detection.
pub(super) fn count_promised_grants(effects: &[crate::events::stories::EventEffect]) -> usize {
    use crate::events::stories::EventEffect;
    use serde_json::Value;
    effects
        .iter()
        .filter(|e| match e {
            EventEffect::StonesDelta { amount, .. } => *amount > 0.0,
            EventEffect::Custom {
                effect_type,
                payload,
            } => match effect_type.as_str() {
                "insight" | "reveal_place" | "dao_glimpse" | "build_piece" | "plan_herb"
                | "breakthrough_pill" | "artifact" | "pill" | "herb" | "material" | "talisman"
                | "treasure" | "cong_phap" | "beast_egg" | "insect_brood" | "diagram"
                | "diagram_manual" => true,
                "linh_thach_routed" => {
                    payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0) > 0.0
                }
                "linh_thach_budget" => {
                    let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.0);
                    let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
                    hi > 0.0
                }
                _ => false,
            },
            _ => false,
        })
        .count()
}

/// Enforces `can_pair_dao_lu_with_vow` strictly at the commit site before mutating `spouse_id`
/// and enqueueing the `"pinned"` `dao_lu` tie op (`RC16-4A-P0-01`).
pub(super) fn try_commit_event_dao_lu(
    db: &mut WorldDb,
    root_pid: PersonId,
    other_pid: PersonId,
    ctx: &DaoLuCommitCtx<'_>,
) -> bool {
    if root_pid == other_pid {
        return false;
    }
    let ok = match (db.people.get(root_pid), db.people.get(other_pid)) {
        (Some(r), Some(o)) => crate::events::materialize::can_pair_dao_lu_with_vow(
            db,
            r,
            o,
            ctx.is_story,
            ctx.allow_vow_break,
        ),
        _ => false,
    };
    if !ok {
        return false;
    }
    crate::story_facts::set_synchronous_dao_lu(db, root_pid, other_pid);
    crate::data_cache::enqueue_story_tie_op_opts(
        db,
        "pin_dao_lu",
        root_pid,
        other_pid,
        crate::data_cache::StoryTieOpts {
            strength: 0,
            abs_season: ctx.abs_season,
            cause_kind: ctx.cause_kind,
            allow_taboo: false,
            authored: ctx.authored,
            allow_vow_break: ctx.allow_vow_break,
            deed: false,
        },
    );
    true
}

/// Applies an event/mercy `tam_ma` delta with optional per-effect budget clamping (`±tam_ma_max`,
/// default `15.0`), player resistance via `sim_rules::character::rules::add_tam_ma`, and strict
/// `[0.0, 100.0]` clamping (`RC16-4A-P1-07`).
pub(super) fn apply_event_tam_ma(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    raw_delta: f64,
    cap_budget: bool,
) -> Option<f64> {
    if !raw_delta.is_finite() {
        return None;
    }
    let (is_player, realm) = {
        let p = db.people.get(pid)?;
        (p.is_player, p.realm_index)
    };
    let delta = if cap_budget {
        let cap = crate::events::effects_items::lookup_budget(gd, realm, "tam_ma_max");
        let lim = if cap > 0.0 { cap } else { 15.0 };
        gmath::clamp_f64(raw_delta, -lim, lim)
    } else {
        raw_delta
    };
    if is_player {
        let cached = crate::data_cache::story_data();
        let rules = gd.unwrap_or(&cached.facts.rules);
        let sheet = build_check_sheet(db, rules, db.people.get(pid));
        if let (Some(sh), Some(p)) = (sheet.as_ref(), db.people.get_mut(pid)) {
            return Some(sim_rules::character::rules::add_tam_ma(p, rules, sh, delta));
        }
    }
    let p = db.people.get_mut(pid)?;
    p.tam_ma = gmath::clamp_f64(p.tam_ma + delta, 0.0, 100.0);
    Some(delta)
}

/// Applies an event `dan_doc` delta with per-effect budget clamping (`±dan_doc_max`, default `15.0`),
/// player resistance via `sim_rules::character::rules::add_dan_doc`, and strict `[0.0, 100.0]`
/// clamping (`RC16-4A-P1-07`).
pub(super) fn apply_event_dan_doc(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    raw_delta: f64,
    cap_budget: bool,
) -> Option<f64> {
    if !raw_delta.is_finite() {
        return None;
    }
    let (is_player, realm) = {
        let p = db.people.get(pid)?;
        (p.is_player, p.realm_index)
    };
    let delta = if cap_budget {
        let cap = crate::events::effects_items::lookup_budget(gd, realm, "dan_doc_max");
        let lim = if cap > 0.0 { cap } else { 15.0 };
        gmath::clamp_f64(raw_delta, -lim, lim)
    } else {
        raw_delta
    };
    if is_player {
        let cached = crate::data_cache::story_data();
        let rules = gd.unwrap_or(&cached.facts.rules);
        let sheet = build_check_sheet(db, rules, db.people.get(pid));
        if let (Some(sh), Some(p)) = (sheet.as_ref(), db.people.get_mut(pid)) {
            return Some(sim_rules::character::rules::add_dan_doc(
                p, rules, sh, delta,
            ));
        }
    }
    let p = db.people.get_mut(pid)?;
    p.dan_doc = gmath::clamp_f64(p.dan_doc + delta, 0.0, 100.0);
    Some(delta)
}

/// Schedules an event follow-up record with inherited scopes and chain budget (`RC16-4A` LOC split).
pub(super) fn schedule_event_followup(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    root_pid: PersonId,
    event: &crate::events::stories::LiveEvent,
    spec: &crate::events::stories::FollowupSpec,
    abs_season: i64,
) -> String {
    let raw_id = db.alloc_id("event_followups");
    let fid = format!("u{raw_id}");
    let swap_root =
        matches!(spec.target_root.as_str(), "other" | "npc") && !event.npc_id.is_empty();
    let fu_root = if swap_root {
        event.npc_id.clone()
    } else {
        event.root_id.clone()
    };
    let fu_other = if swap_root {
        event.root_id.clone()
    } else {
        event.npc_id.clone()
    };
    let mut scopes = serde_json::Map::new();
    if let Some(st_scopes) = (!event.story_instance_id.is_empty())
        .then(|| db.event_store.stories.get(&event.story_instance_id))
        .flatten()
        .and_then(|s| s.scopes.as_object())
    {
        for k in ["sect", "place", "other2"] {
            if let Some(v) = st_scopes.get(k) {
                scopes.insert(k.to_owned(), v.clone());
            }
        }
    }
    if !event.sect_id.is_empty() && !scopes.contains_key("sect") {
        scopes.insert(
            "sect".to_owned(),
            serde_json::Value::String(event.sect_id.clone()),
        );
    }
    if !event.place_id.is_empty() && !scopes.contains_key("place") {
        scopes.insert(
            "place".to_owned(),
            serde_json::Value::String(event.place_id.clone()),
        );
    }
    scopes.insert(
        "root".to_owned(),
        serde_json::Value::String(fu_root.clone()),
    );
    if !fu_other.is_empty() {
        scopes.insert("other".to_owned(), serde_json::Value::String(fu_other));
    }
    let mut extras = sim_core::OrdMap::new();
    if spec.allow_dead_other {
        extras.insert("allow_dead_other".to_owned(), serde_json::Value::Bool(true));
    }
    let mut pinned = (!event.story_instance_id.is_empty())
        .then(|| db.event_store.stories.get(&event.story_instance_id))
        .flatten()
        .map(|s| crate::events::binding::load_pinned_actors(&s.extras))
        .unwrap_or_default();
    if let Some(other_str) = scopes
        .get("other")
        .and_then(serde_json::Value::as_str)
        .filter(|s| !s.is_empty())
    {
        pinned.insert("other".to_owned(), other_str.to_owned());
    }
    crate::events::binding::save_pinned_actors(&mut extras, &pinned);
    let lo = spec.delay_seasons.max(0);
    let hi = spec.delay_max_seasons.max(lo);
    let delay = if hi > lo {
        lo + rng.rand_bounded((hi - lo + 1) as u32) as i64
    } else {
        lo
    };
    let active_chain_id = if !event.story_instance_id.is_empty() {
        db.event_store
            .stories
            .get(&event.story_instance_id)
            .map(|s| s.chain_id.clone())
            .unwrap_or_default()
    } else {
        crate::events::effects_budget::ensure_followup_chain_budget(
            db,
            gd,
            root_pid,
            &event.chain_id,
        )
    };
    db.event_store.set_followup(sim_data::EventFollowupRecord {
        id: fid.clone(),
        event_id: spec.event_id.clone(),
        root_id: fu_root,
        scheduled_at: abs_season,
        due_season: abs_season + delay,
        wait_seasons: spec.wait_seasons.max(1),
        hook: spec.hook.clone(),
        hook_place_id: spec.hook_place_id.clone(),
        chain_id: active_chain_id,
        followup_of: event.template_id.clone(),
        scopes: serde_json::Value::Object(scopes),
        extras,
    });
    format!("followup:{fid}:{}", spec.event_id)
}

/// Inputs required to evaluate an [`EventCheck`] deterministically.
pub(super) struct CheckInputs<'a> {
    pub(super) db: &'a WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) root_pid: PersonId,
    pub(super) root_realm: i64,
    pub(super) root_power: f64,
    pub(super) enemy_power: Option<f64>,
    pub(super) thien_phu: &'a sim_data::records_entities::ThienPhuRecord,
}

/// Evaluates `check` strictly matching v1 `event_resolver.gd:556-566`:
/// `evade`/`hide` bonuses come solely from derived/equipped `sheet.total("stealth")` or
/// `sheet.total("flee_score")`, never raw `thien_phu.than_hon`.
pub(super) fn evaluate_check(
    check: &EventCheck,
    inp: &CheckInputs<'_>,
    rng: &mut GodotPcg32,
) -> bool {
    match check {
        EventCheck::None => true,
        EventCheck::Chance { base_prob } => {
            f64::from(rng.randf()) < gmath::clamp_f64(*base_prob, 0.0, 1.0)
        }
        EventCheck::RealmCheck {
            difficulty_realm,
            base_prob,
            per_realm_delta,
        } => {
            let prob = base_prob + per_realm_delta * ((inp.root_realm - *difficulty_realm) as f64);
            f64::from(rng.randf()) < gmath::clamp_f64(prob, 0.05, 0.95)
        }
        EventCheck::Combat {
            base_prob,
            situation,
            no_heal,
            ..
        } => {
            let opp = inp.enemy_power.unwrap_or_else(|| {
                let b = 80.0 * gmath::pow(2.4, inp.root_realm.clamp(0, 4) as f64);
                let scale = (1.15 - *base_prob).clamp(0.65, 1.45);
                b * scale
            });
            let sit_bonus = match situation.as_str() {
                "foreseen" => 0.08,
                "ambush" => -0.08,
                _ => 0.0,
            };
            let heal_pen = if *no_heal { -0.04 } else { 0.0 };
            let ratio = inp.root_power / (inp.root_power + opp).max(1.0);
            let prob = gmath::clamp_f64(0.15 + 0.70 * ratio + sit_bonus + heal_pen, 0.08, 0.92);
            f64::from(rng.randf()) < prob
        }
        EventCheck::Stat {
            stat,
            difficulty,
            evade,
            evade_kind,
        } => {
            let cached = crate::data_cache::story_data();
            let facts = &cached.facts;
            let base = facts.budget_number("check", "base", 0.5);
            let per_pt = facts.budget_number("check", "per_point", 0.01);
            let kv_per_pt = facts.budget_number("check", "khi_van_per_point", 0.002);
            let kv_neutral = facts.budget_number("check", "khi_van_neutral", 50.0);
            let stealth_per = facts.budget_number("check", "stealth_per_point", 0.01);
            let flee_per = facts.budget_number("check", "flee_per_point", per_pt);
            let p_min = facts.budget_number("check", "min", 0.05);
            let p_max = facts.budget_number("check", "max", 0.95);
            let person = inp.db.people.get(inp.root_pid);
            let sheet = build_check_sheet(inp.db, inp.gd.unwrap_or(&facts.rules), person);
            let val = match (sheet.as_ref(), person) {
                (Some(s), Some(p)) => s.effective(stat, p),
                _ => inp.thien_phu.get(stat).unwrap_or(50.0),
            };
            let kv_val = match (sheet.as_ref(), person) {
                (Some(s), Some(p)) => s.effective("khi_van", p),
                _ => inp.thien_phu.khi_van,
            };
            let kv_bonus = if stat != "khi_van" {
                (kv_val - kv_neutral) * kv_per_pt
            } else {
                0.0
            };
            let eff_kind = if evade_kind.is_empty() && *evade {
                "evade"
            } else {
                evade_kind.as_str()
            };
            let evade_bonus = if *evade || !eff_kind.is_empty() {
                sheet.as_ref().map_or(0.0, |s| {
                    let st = s.total("stealth");
                    let fl = s.total("flee_score");
                    let mut b = 0.0;
                    if *evade || matches!(eff_kind, "hide" | "stealth" | "sneak" | "evade") {
                        b += st * stealth_per;
                    }
                    if matches!(eff_kind, "flee" | "evade") {
                        b += fl * flee_per;
                    }
                    b
                })
            } else {
                0.0
            };
            let prob = gmath::clamp_f64(
                base + (val - *difficulty) * per_pt + kv_bonus + evade_bonus,
                p_min,
                p_max,
            );
            f64::from(rng.randf()) < prob
        }
    }
}

/// Builds a numeric [`sim_rules::character::stat_sheet::StatSheet`] from controlled equipped gear,
/// traits, Dao Do nodes, cluster masteries, 301-Way nodes, and side-tree techs (`RC15-4A-P1-04`).
fn build_check_sheet(
    db: &WorldDb,
    gd: &GameData,
    person: Option<&sim_data::PersonRecord>,
) -> Option<sim_rules::character::stat_sheet::StatSheet> {
    let person = person?;
    let eq_ids = extract_equipped_ids(person);
    let owned_items: Vec<ItemRecord> = eq_ids
        .iter()
        .filter_map(|id_s| id_s.parse::<ItemId>().ok())
        .filter_map(|iid| db.items.get(iid).cloned())
        .collect();
    let equip_cfg = EquipConfig::from_game_data(gd);
    let trait_fx = (!gd.traits.is_empty()).then(|| effects_from_game_data(gd));
    let has_tree = !person.tree_nodes.is_empty() && !gd.dao_do_map.nodes.is_empty();
    let active_masteries = parse_active_masteries(person.dao_do_masteries.as_ref());
    let dao_graph = ((has_tree || !active_masteries.is_empty()) && !gd.dao_do_map.nodes.is_empty())
        .then(|| DaoDoGraph::from_game_data(gd).ok())
        .flatten();
    let root = if has_tree || !active_masteries.is_empty() {
        extract_root_state(person)
    } else {
        sim_rules::dao::RootState::default()
    };
    let dao_do_mods: Vec<ModSource> = if has_tree && let Some(g) = dao_graph.as_ref() {
        g.collect_mods(&person.tree_nodes, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect()
    } else {
        Vec::new()
    };
    let held_effects: Vec<String> = if has_tree && let Some(g) = dao_graph.as_ref() {
        g.held_effects(&person.tree_nodes)
    } else {
        Vec::new()
    };
    let (mastery_mods, mastery_held_effects) = if !active_masteries.is_empty()
        && let Some(g) = dao_graph.as_ref()
    {
        let mi = MasteryIndex::build(g, &gd.dao_do_masteries);
        let mm = mi
            .collect_mods(g, &person.tree_nodes, &active_masteries, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect();
        let mh = mi.held_effects(&active_masteries);
        (mm, mh)
    } else {
        (Vec::new(), Vec::new())
    };
    let (way_mods, way_held_effects) = collect_way_mods_and_effects(person, gd);
    let side_tree_tech_mods = collect_tech_side_tree_mods(person, gd);
    let sctx = SheetContext {
        items: &owned_items,
        equipped_ids: &eq_ids,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tree_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        held_effects: &held_effects,
        mastery_held_effects: &mastery_held_effects,
        way_held_effects: &way_held_effects,
        trait_effects: trait_fx.as_ref(),
        equip_config: Some(&equip_cfg),
        ..SheetContext::default()
    };
    Some(build_numeric(person, gd, &sctx))
}
