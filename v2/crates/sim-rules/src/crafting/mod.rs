//! Pure crafting planners returning typed [`CraftPlan`]s without mutating world state.

pub mod alchemy;
pub mod formations;
pub mod herbs;
pub mod refinery;
pub mod refinery_affixes;
mod refinery_fuel;
pub mod talismans;
pub mod talismans_sealable;

pub use talismans_sealable::{is_sealable_art, resolve_art_sealed_element};

use sim_core::{Breakdown, OrdMap};

/// Material or item stack scheduled for consumption by a [`CraftPlan`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConsumedItem {
    /// Item ID to consume.
    pub item_id: String,
    /// Quantity taken from the stack.
    pub qty: u32,
}

/// Pure output specification emitted by a successful [`CraftPlan`].
#[derive(Debug, Clone, PartialEq)]
pub struct OutputItemSpec {
    /// Item kind (`"pill"`, `"artifact"`, `"talisman"`, `"phu_bao"`, `"herb"`, `"formation"`).
    pub kind: String,
    /// Template or recipe identifier.
    pub template_id: String,
    /// Tier index (`0..=4`).
    pub tier: u32,
    /// Quality or grade index (`0..=3`).
    pub grade: u32,
    /// Expected quantity produced on success.
    pub qty: u32,
    /// Optional resolved element slug.
    pub element: String,
    /// Additional deterministic attributes carried into creation.
    pub meta: OrdMap<String, String>,
}

/// Typed, side-effect-free crafting command plan produced by every crafting module.
#[derive(Debug, Clone, PartialEq)]
pub struct CraftPlan {
    /// `true` when all preconditions (level, materials, combined `fuel + fee` affordability) pass.
    pub ok: bool,
    /// Machine-readable refusal code (`""` when `ok == true`).
    pub refusal_code: String,
    /// Human-readable refusal reason (`""` when `ok == true`).
    pub refusal_reason: String,
    /// Total spirit stones required (`fuel_cost + fee_lt`).
    pub cost_stones: i64,
    /// Furnace/ink fuel portion in linh thach.
    pub fuel_cost: i64,
    /// Great Project kiln per-use fee portion in linh thach (`0` when kiln inactive).
    pub fee_lt: i64,
    /// Alias matching `wave2-spec.md` `fuel_lt`.
    pub fuel_lt: i64,
    /// Whether the Great Project `dan_lo` Master Kiln is used.
    pub use_gp_kiln: bool,
    /// Item stacks scheduled for consumption.
    pub consumed_items: Vec<ConsumedItem>,
    /// Output specification when `ok == true`.
    pub output_item_spec: Option<OutputItemSpec>,
    /// Additional output specs (for batch or dual-furnace plans).
    pub produced_items: Vec<OutputItemSpec>,
    /// Structured success-chance or cost explanation.
    pub breakdown: Breakdown,
}

impl CraftPlan {
    /// Builds a refusal [`CraftPlan`] carrying combined stone costs when applicable.
    #[must_use]
    pub fn refused(
        code: impl Into<String>,
        reason: impl Into<String>,
        fuel_cost: i64,
        fee_lt: i64,
        use_gp_kiln: bool,
        breakdown: Breakdown,
    ) -> Self {
        let total = fuel_cost.saturating_add(fee_lt);
        Self {
            ok: false,
            refusal_code: code.into(),
            refusal_reason: reason.into(),
            cost_stones: total,
            fuel_cost,
            fee_lt,
            fuel_lt: fuel_cost,
            use_gp_kiln,
            consumed_items: Vec::new(),
            output_item_spec: None,
            produced_items: Vec::new(),
            breakdown,
        }
    }

    /// Builds an approved [`CraftPlan`].
    #[must_use]
    pub fn approved(
        fuel_cost: i64,
        fee_lt: i64,
        use_gp_kiln: bool,
        consumed_items: Vec<ConsumedItem>,
        output: OutputItemSpec,
        breakdown: Breakdown,
    ) -> Self {
        let total = fuel_cost.saturating_add(fee_lt);
        Self {
            ok: true,
            refusal_code: String::new(),
            refusal_reason: String::new(),
            cost_stones: total,
            fuel_cost,
            fee_lt,
            fuel_lt: fuel_cost,
            use_gp_kiln,
            consumed_items,
            produced_items: vec![output.clone()],
            output_item_spec: Some(output),
            breakdown,
        }
    }
}
