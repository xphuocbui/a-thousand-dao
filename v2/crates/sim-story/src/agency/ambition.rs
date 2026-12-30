//! Formula B ambition scoring, FNV-1a roulette selection, and Formula K migration/admission.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::PersonRecord;

use crate::agency::ambition_pull::{WorldPullSnapshot, memory_bias, tie_pressure};
use crate::agency::tier_cadence::is_dao_bond_blocked;

/// Deterministic fallback ambition when all primary ambitions score `<= 0.0`.
pub const GOAL_CULTIVATE_DILIGENTLY: &str = "cultivate_diligently";

/// Configurable ambition template for Formula B scoring.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AmbitionDef {
    /// Canonical ambition ID.
    pub id: String,
    /// Base weight before trait/stage/tie/world multipliers.
    pub base_weight: f64,
    /// Optional calm-world base weight for `cultivate_diligently` away from hotspots (`T-073`).
    #[serde(default)]
    pub calm_base_weight: Option<f64>,
    /// Optional hotspot base weight (`4.0`) for `cultivate_diligently` near hotspots (`T-073`).
    #[serde(default)]
    pub hotspot_base_weight: Option<f64>,
    /// Minimum eligible realm index.
    pub realm_min: i64,
    /// Maximum eligible realm index.
    pub realm_max: i64,
    /// Tier gate multipliers `[tier0, tier1, tier2]`.
    pub tier_gates: [f64; 3],
    /// Whether this ambition requires travel.
    pub requires_travel: bool,
    /// Whether this ambition relocates the NPC permanently.
    pub is_relocation: bool,
    /// Cooldown in seasons after completing/failing this goal.
    #[serde(default)]
    pub cooldown_seasons: i64,
    /// Default time-to-live in seasons.
    #[serde(default)]
    pub ttl_seasons: i64,
    /// True for the fallback cultivation goal.
    #[serde(default)]
    pub is_fallback: bool,
    /// Authored trait bias weights from `npc_agency.json`.
    #[serde(default)]
    pub trait_weights: OrdMap<String, f64>,
}

/// Built-in 10 ambitions matching `npc_agency.json`.
#[must_use]
pub fn default_ambitions() -> Vec<AmbitionDef> {
    let mk = |id: &str,
              base_weight: f64,
              realm_min: i64,
              realm_max: i64,
              tier_gates: [f64; 3],
              requires_travel: bool,
              is_relocation: bool,
              cooldown_seasons: i64,
              is_fallback: bool| AmbitionDef {
        id: id.to_owned(),
        base_weight,
        calm_base_weight: (id == GOAL_CULTIVATE_DILIGENTLY).then_some(7.5),
        hotspot_base_weight: (id == GOAL_CULTIVATE_DILIGENTLY).then_some(4.0),
        realm_min,
        realm_max,
        tier_gates,
        requires_travel,
        is_relocation,
        cooldown_seasons,
        ttl_seasons: 0,
        is_fallback,
        trait_weights: OrdMap::new(),
    };
    vec![
        mk(
            GOAL_CULTIVATE_DILIGENTLY,
            4.0,
            0,
            4,
            [1.25, 4.0, 18.0],
            false,
            false,
            0,
            true,
        ),
        mk(
            "serve_sect",
            1.8,
            0,
            4,
            [1.0, 1.2, 2.0],
            true,
            false,
            6,
            false,
        ),
        mk(
            "explore_secret_realm",
            1.6,
            1,
            4,
            [1.0, 1.0, 0.75],
            true,
            false,
            8,
            false,
        ),
        mk(
            "seek_treasure",
            1.4,
            0,
            4,
            [1.0, 1.0, 0.75],
            true,
            false,
            8,
            false,
        ),
        mk(
            "seek_breakthrough",
            2.0,
            0,
            4,
            [1.0, 1.0, 1.0],
            true,
            false,
            8,
            false,
        ),
        mk(
            "trade_or_auction",
            1.5,
            0,
            4,
            [1.0, 1.0, 1.0],
            true,
            false,
            6,
            false,
        ),
        mk(
            "hunt_rival",
            1.2,
            1,
            4,
            [1.0, 1.0, 0.5],
            true,
            false,
            10,
            false,
        ),
        mk(
            "flee_danger",
            1.1,
            0,
            4,
            [1.0, 1.0, 1.0],
            true,
            false,
            4,
            false,
        ),
        mk(
            "seek_master_or_dao_lu",
            1.3,
            0,
            3,
            [1.0, 1.0, 0.75],
            true,
            false,
            10,
            false,
        ),
        mk(
            "wander_for_fate",
            1.0,
            0,
            4,
            [1.0, 1.0, 1.0],
            true,
            true,
            8,
            false,
        ),
    ]
}

/// Optional social/world context passed to [`score_ambitions_with_context`] (`RC4B-P2-24`).
#[derive(Debug, Default, Clone, Copy)]
pub struct AmbitionWorldContext<'a> {
    /// Bitmask of active ties (`1=feud, 2=rival/enmity, 4=dao_lu, 8=ket_nghia/su_do`).
    pub tie_mask: u8,
    /// Precomputed per-season world-pull snapshot.
    pub world_pull: Option<&'a WorldPullSnapshot>,
}

/// Formula B ambition scoring in canonical sorted ID order (`RC4B-P2-24`).
#[must_use]
pub fn score_ambitions(
    person: &PersonRecord,
    tier: i32,
    abs_season: i64,
    ambitions: &[AmbitionDef],
    purse_stones: f64,
    reloc_protected: bool,
) -> OrdMap<String, f64> {
    score_ambitions_with_context(
        person,
        tier,
        abs_season,
        ambitions,
        purse_stones,
        reloc_protected,
        AmbitionWorldContext::default(),
    )
}

fn effective_ambition_base_weight(
    amb: &AmbitionDef,
    tier: i32,
    near_hotspot: bool,
    priority_actor: bool,
) -> f64 {
    if amb.id != GOAL_CULTIVATE_DILIGENTLY {
        return amb.base_weight;
    }
    let hotspot_w = amb.hotspot_base_weight.unwrap_or(4.0).min(amb.base_weight);
    let calm_w = amb
        .calm_base_weight
        .unwrap_or(amb.base_weight)
        .max(amb.base_weight);
    if tier <= 1 && (near_hotspot || priority_actor) {
        hotspot_w
    } else {
        calm_w
    }
}

/// Full Formula B ambition scoring including `tie_pressure`, `world_pull`, and `memory_bias`
/// (`npc_agency_engine.gd:1045-1105`, `RC4B-P2-24`).
#[must_use]
pub fn score_ambitions_with_context(
    person: &PersonRecord,
    tier: i32,
    abs_season: i64,
    ambitions: &[AmbitionDef],
    purse_stones: f64,
    reloc_protected: bool,
    wctx: AmbitionWorldContext<'_>,
) -> OrdMap<String, f64> {
    let AmbitionWorldContext {
        tie_mask,
        world_pull,
    } = wctx;
    let mut ordered: Vec<&AmbitionDef> = ambitions.iter().collect();
    ordered.sort_by(|a, b| a.id.cmp(&b.id));

    let t_idx = tier.clamp(0, 2) as usize;
    let has_sect = person.sect_id.as_deref().is_some_and(|s| !s.is_empty());
    let injured = person.injured_seasons.unwrap_or(0) > 0
        || person.injured_this_season.unwrap_or(false)
        || sim_world::demographics::read_dao_injury(person).severity > 0.0;
    let near_hotspot = world_pull.is_some_and(|s| s.is_near_hotspot(person));
    let priority_actor = world_pull.map_or_else(
        || crate::agency::ambition_pull::is_sculpted_chosen_one(person),
        |s| s.is_priority_drama_actor(person),
    );
    let dao_blocked = is_dao_bond_blocked(person);
    let cooldowns = person
        .agent
        .as_ref()
        .and_then(|v| v.get("goal_cooldowns"))
        .and_then(Value::as_object);

    let mut scores = OrdMap::new();
    for amb in ordered {
        if amb.base_weight <= 0.0 {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if let Some(cds) = cooldowns
            && let Some(until) = cds.get(&amb.id).and_then(Value::as_i64)
            && abs_season < until
        {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if person.realm_index < amb.realm_min || person.realm_index > amb.realm_max {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if reloc_protected && amb.is_relocation {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if amb.id == "serve_sect" && !has_sect {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if amb.id == "seek_master_or_dao_lu" && dao_blocked {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        let wp = world_pull.map_or(0.0, |s| s.score_pull(person, &amb.id, purse_stones));
        let tp = tie_pressure(&amb.id, tie_mask, person.realm_index, injured);
        if amb.id == "flee_danger" && !injured && wp <= 0.0 && tp <= 0.0 {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }

        let gate = amb.tier_gates[t_idx];
        if gate <= 0.0 {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        let trait_bias = if !amb.trait_weights.is_empty() {
            authored_trait_bias(person, &amb.trait_weights)
        } else {
            compute_trait_bias(person, &amb.id)
        };
        let stage_bias = if amb.id == "seek_breakthrough" && person.stage >= 3 {
            0.6
        } else {
            0.0
        };
        let tb = gmath::clamp_f64(trait_bias + stage_bias, -0.8, 2.0);
        let mb = memory_bias(person, &amb.id);
        let mult = (1.0 + tb + mb + tp + wp).max(0.0);
        let eff_base = effective_ambition_base_weight(amb, tier, near_hotspot, priority_actor);
        scores.insert(amb.id.clone(), eff_base * mult * gate);
    }
    scores
}

/// Deterministic weighted roulette selection seeded strictly via
/// `GodotPcg32::keyed_str("agency:<seed>:<abs_season>:<pid>:goal")`.
#[must_use]
pub fn select_ambition(
    scores: &OrdMap<String, f64>,
    pid: &str,
    abs_season: i64,
    game_seed: u64,
    include_fallback: bool,
) -> String {
    let mut keys: Vec<(&String, f64)> = scores
        .iter()
        .filter_map(|(k, &w)| {
            ((include_fallback || k != GOAL_CULTIVATE_DILIGENTLY) && w > 0.0).then_some((k, w))
        })
        .collect();
    if keys.is_empty() {
        return GOAL_CULTIVATE_DILIGENTLY.to_owned();
    }
    keys.sort_by(|a, b| a.0.cmp(b.0));
    let total_w: f64 = keys.iter().map(|(_, w)| *w).sum();
    if total_w <= 0.0 {
        return GOAL_CULTIVATE_DILIGENTLY.to_owned();
    }

    let mut lrng = GodotPcg32::keyed_str(&format!("agency:{game_seed}:{abs_season}:{pid}:goal"));
    let roll = f64::from(lrng.randf()) * total_w;
    let mut acc = 0.0;
    for (k, w) in &keys {
        acc += *w;
        if roll < acc {
            return (*k).clone();
        }
    }
    keys[keys.len() - 1].0.clone()
}

/// Inputs for [`select_ambition_fast_with_travel`].
pub(crate) struct AmbitionSelectCtx<'a> {
    pub tier: i32,
    pub abs_season: i64,
    pub purse_stones: f64,
    pub pid_str: &'a str,
    pub game_seed: u64,
    pub reloc_protected: bool,
    pub tie_mask: u8,
    pub world_pull: Option<&'a WorldPullSnapshot>,
}

/// Selected ambition tuple returned by [`select_ambition_fast_with_travel`].
pub(crate) struct SelectedAmbition<'a> {
    pub id: &'a str,
    pub requires_travel: bool,
    pub cooldown_seasons: i64,
}

/// Zero-allocation Formula B scoring + selection for `tick_s8_3_agency`.
///
/// Expects `sorted_ambitions` already sorted ascending by `id`. Includes `cultivate_diligently`
/// whenever `base_weight > 0.0 && tier_gate > 0.0` (matching oracle `include_fallback = true`,
/// `RC6-04-P0-07`).
pub(crate) fn select_ambition_fast_with_travel<'a>(
    person: &PersonRecord,
    sorted_ambitions: &[&'a AmbitionDef],
    sel: AmbitionSelectCtx<'_>,
) -> SelectedAmbition<'a> {
    let AmbitionSelectCtx {
        tier,
        abs_season,
        purse_stones,
        pid_str,
        game_seed,
        reloc_protected,
        tie_mask,
        world_pull,
    } = sel;
    let t_idx = tier.clamp(0, 2) as usize;
    let has_sect = person.sect_id.as_deref().is_some_and(|s| !s.is_empty());
    let injured = person.injured_seasons.unwrap_or(0) > 0
        || person.injured_this_season.unwrap_or(false)
        || sim_world::demographics::read_dao_injury(person).severity > 0.0;
    let near_hotspot = world_pull.is_some_and(|s| s.is_near_hotspot(person));
    let priority_actor = world_pull.map_or_else(
        || crate::agency::ambition_pull::is_sculpted_chosen_one(person),
        |s| s.is_priority_drama_actor(person),
    );
    let dao_blocked = is_dao_bond_blocked(person);
    let cooldowns = person
        .agent
        .as_ref()
        .and_then(|v| v.get("goal_cooldowns"))
        .and_then(Value::as_object);

    let mut items: [(&'a str, bool, i64, f64); 16] = [("", false, 0, 0.0); 16];
    let mut items_len = 0usize;
    let mut overflow: Vec<(&'a str, bool, i64, f64)> = Vec::new();
    let mut total_w = 0.0_f64;
    let mut tb_map: Option<TraitBiases> = None;
    for &amb in sorted_ambitions {
        if amb.base_weight <= 0.0 {
            continue;
        }
        if let Some(cds) = cooldowns
            && let Some(until) = cds.get(&amb.id).and_then(Value::as_i64)
            && abs_season < until
        {
            continue;
        }
        if person.realm_index < amb.realm_min || person.realm_index > amb.realm_max {
            continue;
        }
        if reloc_protected && amb.is_relocation {
            continue;
        }
        if amb.id == "serve_sect" && !has_sect {
            continue;
        }
        if amb.id == "seek_master_or_dao_lu" && dao_blocked {
            continue;
        }
        let wp = world_pull.map_or(0.0, |s| s.score_pull(person, &amb.id, purse_stones));
        let tp = tie_pressure(&amb.id, tie_mask, person.realm_index, injured);
        if amb.id == "flee_danger" && !injured && wp <= 0.0 && tp <= 0.0 {
            continue;
        }
        let gate = amb.tier_gates[t_idx];
        if gate <= 0.0 {
            continue;
        }
        let trait_bias = if !amb.trait_weights.is_empty() {
            authored_trait_bias(person, &amb.trait_weights)
        } else {
            tb_map
                .get_or_insert_with(|| TraitBiases::from_person(person))
                .for_goal(&amb.id)
        };
        let stage_bias = if amb.id == "seek_breakthrough" && person.stage >= 3 {
            0.6
        } else {
            0.0
        };
        let tb = gmath::clamp_f64(trait_bias + stage_bias, -0.8, 2.0);
        let mb = memory_bias(person, &amb.id);
        let mult = (1.0 + tb + mb + tp + wp).max(0.0);
        let eff_base = effective_ambition_base_weight(amb, tier, near_hotspot, priority_actor);
        let w = eff_base * mult * gate;
        if w > 0.0 {
            if items_len < items.len() {
                items[items_len] = (
                    amb.id.as_str(),
                    amb.requires_travel,
                    amb.cooldown_seasons,
                    w,
                );
                items_len += 1;
            } else {
                overflow.push((
                    amb.id.as_str(),
                    amb.requires_travel,
                    amb.cooldown_seasons,
                    w,
                ));
            }
            total_w += w;
        }
    }
    if items_len == 0 || total_w <= 0.0 {
        return SelectedAmbition {
            id: GOAL_CULTIVATE_DILIGENTLY,
            requires_travel: false,
            cooldown_seasons: 0,
        };
    }
    let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
    h = sim_core::rng::fnv1a_32_continue(h, b"agency:");
    h = hash_u64_dec(h, game_seed);
    h = sim_core::rng::fnv1a_32_continue(h, b":");
    h = hash_i64_dec(h, abs_season);
    h = sim_core::rng::fnv1a_32_continue(h, b":");
    h = sim_core::rng::fnv1a_32_continue(h, pid_str.as_bytes());
    h = sim_core::rng::fnv1a_32_continue(h, b":goal");
    let mut lrng = GodotPcg32::from_seed(u64::from(h));
    let roll = f64::from(lrng.randf()) * total_w;
    let mut acc = 0.0;
    for &(k, rt, cd, w) in &items[..items_len] {
        acc += w;
        if roll < acc {
            return SelectedAmbition {
                id: k,
                requires_travel: rt,
                cooldown_seasons: cd,
            };
        }
    }
    for &(k, rt, cd, w) in &overflow {
        acc += w;
        if roll < acc {
            return SelectedAmbition {
                id: k,
                requires_travel: rt,
                cooldown_seasons: cd,
            };
        }
    }
    let (k, rt, cd, _) = overflow.last().copied().unwrap_or(items[items_len - 1]);
    SelectedAmbition {
        id: k,
        requires_travel: rt,
        cooldown_seasons: cd,
    }
}

pub(crate) fn hash_u64_dec(h: u32, mut v: u64) -> u32 {
    let mut buf = [0_u8; 20];
    let mut pos = buf.len();
    loop {
        pos -= 1;
        buf[pos] = b'0' + (v % 10) as u8;
        v /= 10;
        if v == 0 {
            break;
        }
    }
    sim_core::rng::fnv1a_32_continue(h, &buf[pos..])
}

pub(crate) fn hash_i64_dec(h: u32, v: i64) -> u32 {
    let mut buf = [0_u8; 24];
    let mut pos = buf.len();
    let neg = v < 0;
    let mut uv = if neg { (-(v + 1)) as u64 + 1 } else { v as u64 };
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    if neg {
        pos -= 1;
        buf[pos] = b'-';
    }
    sim_core::rng::fnv1a_32_continue(h, &buf[pos..])
}

/// Formula K migration probability in `[0.0, 0.60]`.
#[must_use]
pub fn p_migrate(
    person: &PersonRecord,
    home_qi: f64,
    dest_qi: f64,
    relocation_protected: bool,
) -> f64 {
    if relocation_protected
        || person.sect_id.as_deref().is_some_and(|s| !s.is_empty())
        || dest_qi <= home_qi
    {
        return 0.0;
    }
    let ratio = (dest_qi / home_qi.max(0.1)) - 1.0;
    gmath::clamp_f64(0.25 * ratio * mobility_trait_mult(person), 0.0, 0.60)
}

/// Formula K sect admission probability in `[0.05, 0.90]`.
#[must_use]
pub fn p_sect_admit(person: &PersonRecord, root_factor: f64, sect_selectivity: f64) -> f64 {
    let root_bonus = gmath::clamp_f64(0.35 * (root_factor - 0.3) / 0.7, 0.0, 0.35);
    let realm_bonus = gmath::clamp_f64((person.realm_index as f64) * (0.25 / 4.0), 0.0, 0.25);
    gmath::clamp_f64(
        0.30 + root_bonus + realm_bonus - sect_selectivity,
        0.05,
        0.90,
    )
}

#[derive(Default)]
struct TraitBiases {
    explore_wander: f64,
    treasure_trade: f64,
    cultivate_break: f64,
    wander_penalty: f64,
    hunt_rival: f64,
    flee_danger: f64,
}

impl TraitBiases {
    fn from_person(person: &PersonRecord) -> Self {
        let mut out = Self::default();
        crate::story_facts::for_each_trait_id(person, |t| match t {
            "ambitious" | "wanderer" => out.explore_wander += 0.4,
            "greedy" => out.treasure_trade += 0.4,
            "reclusive" | "homebody" => {
                out.cultivate_break += 0.5;
                out.wander_penalty -= 0.5;
            }
            "vengeful" | "fierce" => out.hunt_rival += 0.45,
            "cautious" => out.flee_danger += 0.45,
            _ => {}
        });
        out
    }

    fn for_goal(&self, goal_id: &str) -> f64 {
        match goal_id {
            "explore_secret_realm" => self.explore_wander,
            "wander_for_fate" => self.explore_wander + self.wander_penalty,
            "seek_treasure" | "trade_or_auction" => self.treasure_trade,
            "cultivate_diligently" | "seek_breakthrough" => self.cultivate_break,
            "hunt_rival" => self.hunt_rival,
            "flee_danger" => self.flee_danger,
            _ => 0.0,
        }
    }
}

fn authored_trait_bias(person: &PersonRecord, weights: &OrdMap<String, f64>) -> f64 {
    let mut bias = 0.0;
    crate::story_facts::for_each_trait_id(person, |t| {
        if let Some(&w) = weights.get(t) {
            bias += w;
        }
    });
    bias
}

fn compute_trait_bias(person: &PersonRecord, goal_id: &str) -> f64 {
    let mut bias = 0.0;
    crate::story_facts::for_each_trait_id(person, |t| match (t, goal_id) {
        ("ambitious" | "wanderer", "explore_secret_realm" | "wander_for_fate") => bias += 0.4,
        ("greedy", "seek_treasure" | "trade_or_auction") => bias += 0.4,
        ("reclusive" | "homebody", "cultivate_diligently" | "seek_breakthrough") => bias += 0.5,
        ("reclusive" | "homebody", "wander_for_fate") => bias -= 0.5,
        ("vengeful" | "fierce", "hunt_rival") => bias += 0.45,
        ("cautious", "flee_danger") => bias += 0.45,
        _ => {}
    });
    bias
}

fn mobility_trait_mult(person: &PersonRecord) -> f64 {
    let mut mult = 1.0_f64;
    crate::story_facts::for_each_trait_id(person, |t| match t {
        "wanderer" | "ambitious" | "pilgrim" | "restless_heart" => mult *= 1.35,
        "reclusive" | "homebody" | "content" | "buried_in_seclusion" | "long_seclusion" => {
            mult *= 0.45;
        }
        _ => {}
    });
    mult
}
