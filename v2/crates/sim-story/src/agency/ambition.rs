//! Formula B ambition scoring, FNV-1a roulette selection, and Formula K migration/admission.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::PersonRecord;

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
}

/// Built-in 10 ambitions matching `npc_agency.json`.
#[must_use]
pub fn default_ambitions() -> Vec<AmbitionDef> {
    vec![
        AmbitionDef {
            id: GOAL_CULTIVATE_DILIGENTLY.to_owned(),
            base_weight: 1.0,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.0, 1.0, 1.0],
            requires_travel: false,
            is_relocation: false,
        },
        AmbitionDef {
            id: "serve_sect".to_owned(),
            base_weight: 0.7,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.0, 1.0, 0.8],
            requires_travel: false,
            is_relocation: false,
        },
        AmbitionDef {
            id: "explore_secret_realm".to_owned(),
            base_weight: 0.55,
            realm_min: 1,
            realm_max: 4,
            tier_gates: [1.2, 1.0, 0.3],
            requires_travel: true,
            is_relocation: false,
        },
        AmbitionDef {
            id: "seek_treasure".to_owned(),
            base_weight: 0.5,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.1, 0.9, 0.35],
            requires_travel: true,
            is_relocation: false,
        },
        AmbitionDef {
            id: "seek_breakthrough".to_owned(),
            base_weight: 0.65,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.2, 1.0, 0.5],
            requires_travel: false,
            is_relocation: false,
        },
        AmbitionDef {
            id: "trade_or_auction".to_owned(),
            base_weight: 0.45,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.0, 0.9, 0.4],
            requires_travel: true,
            is_relocation: false,
        },
        AmbitionDef {
            id: "hunt_rival".to_owned(),
            base_weight: 0.35,
            realm_min: 1,
            realm_max: 4,
            tier_gates: [1.1, 0.8, 0.2],
            requires_travel: true,
            is_relocation: false,
        },
        AmbitionDef {
            id: "flee_danger".to_owned(),
            base_weight: 0.3,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.0, 1.0, 0.8],
            requires_travel: true,
            is_relocation: false,
        },
        AmbitionDef {
            id: "seek_master_or_dao_lu".to_owned(),
            base_weight: 0.4,
            realm_min: 0,
            realm_max: 3,
            tier_gates: [1.0, 0.8, 0.3],
            requires_travel: false,
            is_relocation: false,
        },
        AmbitionDef {
            id: "wander_for_fate".to_owned(),
            base_weight: 0.35,
            realm_min: 0,
            realm_max: 4,
            tier_gates: [1.0, 0.8, 0.25],
            requires_travel: true,
            is_relocation: true,
        },
    ]
}

/// Formula B ambition scoring in canonical sorted ID order.
#[must_use]
pub fn score_ambitions(
    person: &PersonRecord,
    tier: i32,
    abs_season: i64,
    ambitions: &[AmbitionDef],
    purse_stones: f64,
    reloc_protected: bool,
) -> OrdMap<String, f64> {
    let mut ordered: Vec<&AmbitionDef> = ambitions.iter().collect();
    ordered.sort_by(|a, b| a.id.cmp(&b.id));

    let t_idx = tier.clamp(0, 2) as usize;
    let has_sect = person.sect_id.as_deref().is_some_and(|s| !s.is_empty());
    let injured =
        person.injured_seasons.unwrap_or(0) > 0 || person.injured_this_season.unwrap_or(false);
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
        if amb.id == "trade_or_auction" && purse_stones < 200.0 {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        if amb.id == "flee_danger" && !injured {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }

        let gate = amb.tier_gates[t_idx];
        if gate <= 0.0 {
            scores.insert(amb.id.clone(), 0.0);
            continue;
        }
        let trait_bias = compute_trait_bias(person, &amb.id);
        let stage_bias = if amb.id == "seek_breakthrough" && person.stage >= 3 {
            0.6
        } else {
            0.0
        };
        let tb = gmath::clamp_f64(trait_bias + stage_bias, -0.8, 2.0);
        let mult = (1.0 + tb).max(0.0);
        scores.insert(amb.id.clone(), amb.base_weight * mult * gate);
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

/// Zero-allocation Formula B scoring + selection for `tick_s8_3_agency`.
///
/// Expects `sorted_ambitions` already sorted ascending by `id`. Produces the exact same
/// ambition ID as `score_ambitions` + `select_ambition(..., include_fallback = false)`.
pub(crate) fn select_ambition_fast<'a>(
    person: &PersonRecord,
    tier: i32,
    abs_season: i64,
    sorted_ambitions: &[&'a AmbitionDef],
    purse_stones: f64,
    pid_str: &str,
    game_seed: u64,
) -> &'a str {
    let t_idx = tier.clamp(0, 2) as usize;
    let has_sect = person.sect_id.as_deref().is_some_and(|s| !s.is_empty());
    let injured =
        person.injured_seasons.unwrap_or(0) > 0 || person.injured_this_season.unwrap_or(false);
    let dao_blocked = is_dao_bond_blocked(person);
    let cooldowns = person
        .agent
        .as_ref()
        .and_then(|v| v.get("goal_cooldowns"))
        .and_then(Value::as_object);

    let mut items: [(&'a str, f64); 16] = [("", 0.0); 16];
    let mut items_len = 0usize;
    let mut overflow: Vec<(&'a str, f64)> = Vec::new();
    let mut total_w = 0.0_f64;
    let tb_map = TraitBiases::from_person(person);
    for &amb in sorted_ambitions {
        if amb.id == GOAL_CULTIVATE_DILIGENTLY || amb.base_weight <= 0.0 {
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
        if amb.id == "serve_sect" && !has_sect {
            continue;
        }
        if amb.id == "seek_master_or_dao_lu" && dao_blocked {
            continue;
        }
        if amb.id == "trade_or_auction" && purse_stones < 200.0 {
            continue;
        }
        if amb.id == "flee_danger" && !injured {
            continue;
        }
        let gate = amb.tier_gates[t_idx];
        if gate <= 0.0 {
            continue;
        }
        let trait_bias = tb_map.for_goal(&amb.id);
        let stage_bias = if amb.id == "seek_breakthrough" && person.stage >= 3 {
            0.6
        } else {
            0.0
        };
        let tb = gmath::clamp_f64(trait_bias + stage_bias, -0.8, 2.0);
        let mult = (1.0 + tb).max(0.0);
        let w = amb.base_weight * mult * gate;
        if w > 0.0 {
            if items_len < items.len() {
                items[items_len] = (amb.id.as_str(), w);
                items_len += 1;
            } else {
                overflow.push((amb.id.as_str(), w));
            }
            total_w += w;
        }
    }
    if items_len == 0 || total_w <= 0.0 {
        return GOAL_CULTIVATE_DILIGENTLY;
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
    for &(k, w) in &items[..items_len] {
        acc += w;
        if roll < acc {
            return k;
        }
    }
    for &(k, w) in &overflow {
        acc += w;
        if roll < acc {
            return k;
        }
    }
    overflow.last().map_or(items[items_len - 1].0, |&(k, _)| k)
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
        for raw_t in &person.traits {
            let Some(t) = raw_t.as_str() else {
                continue;
            };
            match t {
                "ambitious" | "wanderer" => out.explore_wander += 0.4,
                "greedy" => out.treasure_trade += 0.4,
                "reclusive" | "homebody" => {
                    out.cultivate_break += 0.5;
                    out.wander_penalty -= 0.5;
                }
                "vengeful" | "fierce" => out.hunt_rival += 0.45,
                "cautious" => out.flee_danger += 0.45,
                _ => {}
            }
        }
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

fn compute_trait_bias(person: &PersonRecord, goal_id: &str) -> f64 {
    let mut bias = 0.0;
    for raw_t in &person.traits {
        let Some(t) = raw_t.as_str() else {
            continue;
        };
        match (t, goal_id) {
            ("ambitious" | "wanderer", "explore_secret_realm" | "wander_for_fate") => bias += 0.4,
            ("greedy", "seek_treasure" | "trade_or_auction") => bias += 0.4,
            ("reclusive" | "homebody", "cultivate_diligently" | "seek_breakthrough") => bias += 0.5,
            ("reclusive" | "homebody", "wander_for_fate") => bias -= 0.5,
            ("vengeful" | "fierce", "hunt_rival") => bias += 0.45,
            ("cautious", "flee_danger") => bias += 0.45,
            _ => {}
        }
    }
    bias
}

fn mobility_trait_mult(person: &PersonRecord) -> f64 {
    let mut mult = 1.0_f64;
    for raw_t in &person.traits {
        if let Some(t) = raw_t.as_str() {
            match t {
                "wanderer" | "ambitious" | "pilgrim" | "restless_heart" => mult *= 1.35,
                "reclusive" | "homebody" | "content" | "buried_in_seclusion" | "long_seclusion" => {
                    mult *= 0.45;
                }
                _ => {}
            }
        }
    }
    mult
}
