//! Authoritative craft/seal/venue quote DTOs (`T-048`, `RC24-001`) and multi-season turn-loop
//! stop receipt (`T-058`). Split from `view_craft_abode.rs` to keep every file `<= 780` LOC.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Structured crafting, refining, alchemy, talisman draw, or Phù Bảo sealing outcome emitted on
/// `Reply::ActionAck.craft_outcome` (and `Reply::SeasonReport.craft_outcome` for `DrawTalisman`)
/// so Web UI can retire string-parsing heuristics (`T-048`, `U12-P0-02`, `U12-P2-05`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CraftOutcomeDto {
    /// Canonical outcome kind (`"success"`, `"crit"`, `"safe_fail"`, `"cracked_billet"`,
    /// `"natal_attuned"`, `"stepped"`).
    pub outcome: String,
    /// True when the crafting/upgrade/seal roll succeeded.
    pub succeeded: bool,
    /// True when Khí Vận crit or Heaven's Craftsmanship upgraded the roll.
    pub crit: bool,
    /// True when a failed upgrade/temper/reattune preserved the original artifact intact.
    pub safe_fail: bool,
    /// Canonical operation slug (`"custom_forge"`, `"named_forge"`, `"tier_raise"`,
    /// `"commission_tier_raise"`, `"temper_affixes"`, `"elevate_grade"`,
    /// `"reattune_masterwork_art"`, `"attune_natal"`, `"nurture"`, `"alchemy_craft"`,
    /// `"draw_talisman"`, `"seal_phu_bao"`).
    pub op: String,
    /// Created or modified item ID, if any.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub item_id: Option<String>,
    /// Created or modified item display name, if any.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub item_name: Option<String>,
    /// Zero-based item tier (`0..=4`), when applicable.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub tier: Option<i32>,
    /// Zero-based artifact grade (`0..=4`) or pill quality (`0..=3`), when applicable.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub grade: Option<i32>,
    /// Quantity produced (`0` on failure).
    pub qty: u32,
    /// Exact server roll success odds (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub odds_pct: f64,
    /// Net fuel or spirit ink burned in Linh Thạch.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub fuel_lt: f64,
    /// Kiln or sect commission fee paid in Linh Thạch (`0.0` when none).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub fee_lt: f64,
    /// Calligrapher ink refunded on failure (`0.0` otherwise).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub refund_lt: f64,
    /// Exact skill XP awarded by this operation.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub xp_gained: f64,
    /// Crafter skill level immediately before this operation.
    pub old_skill_level: i32,
    /// Crafter skill level immediately after this operation.
    pub new_skill_level: i32,
    /// True when `new_skill_level > old_skill_level`.
    pub leveled_up: bool,
    /// Rolled stat, affix, art, or mutated-pill summary chips.
    #[serde(default)]
    pub rolled_stats: Vec<String>,
    /// Sealing exhaustion seasons applied (`0` for non-Phù Bảo ops).
    #[serde(default)]
    pub exhaustion_seasons: i32,
}

/// Authoritative venue, facility, purity, discount, and skill-rollover quote shared by
/// `RefiningDetailView` and `TalismanDetailView` (`T-048`, `U12-P1-05`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CrafterVenueQuoteDto {
    /// Facility classification (`"home_furnace"`, `"seat_kiln"`, `"home_altar"`, `"sect_hall"`, `"portable"`).
    pub facility_kind: String,
    /// Human-readable active venue label.
    pub facility_label: String,
    /// True when the crafter is currently standing at their own Cave Abode.
    pub at_home: bool,
    /// Effective home Earth-Fire Furnace or Spirit-Brush Altar level (`0` when away/dormant).
    pub home_work_level: i32,
    /// Effective sect workshop / Talisman Hall level (`0` when not at sect seat).
    pub sect_hall_level: i32,
    /// Success points contributed by sect hall seat (used for non-stacking altar math).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub sect_hall_success_pts: f64,
    /// Effective net success points added by home furnace or home altar.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub home_work_success_pts: f64,
    /// True when a local `dan_lo` Great Kiln is standing and accessible.
    pub kiln_active: bool,
    /// True when the local `dan_lo` Great Kiln is Stage-3 complete with full perks.
    pub kiln_complete: bool,
    /// Exact local `dan_lo` Great Kiln use fee in Linh Thạch.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_fee_lt: f64,
    /// Exact local `dan_lo` Great Kiln fuel multiplier (`1.0` when inactive/incomplete).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_fuel_mult: f64,
    /// Exact standing `dan_lo` failure-divider points.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_divider_pts: f64,
    /// Exact Stage-3 `dan_lo` alchemy potency bonus.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_alchemy_rho_bonus: f64,
    /// Exact Stage-3 `dan_lo` refining grade-heat bonus.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_grade_heat_bonus: f64,
    /// Exact Fire/furnace asymptotic fuel discount percentage (`0.0..=40.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub fire_fuel_cut_pct: f64,
    /// Exact Water/altar/stat asymptotic ink discount percentage (`0.0..=50.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub water_ink_cut_pct: f64,
    /// Canonical Metal root purity from `LinhCan`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kim_purity: f64,
    /// Canonical Fire root purity from `LinhCan`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub hoa_purity: f64,
    /// Canonical Water root purity from `LinhCan`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub thuy_purity: f64,
    /// Effective Soul Strength (`than_hon`) from `StatSheet`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub than_hon: f64,
    /// Effective Comprehension (`ngo_tinh`) from `StatSheet`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ngo_tinh: f64,
    /// Effective Fortune (`khi_van`) from `StatSheet`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub khi_van: f64,
    /// Remaining seasonal focus budget (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub focus_remaining_pct: f64,
    /// Active workshop skill level (`luyen_khi` or `phu_luc`).
    pub skill_level: i32,
    /// Maximum workshop skill level (`9`).
    pub skill_max_level: i32,
    /// Current skill XP.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub skill_xp: f64,
    /// Exact XP required to reach `skill_level + 1` (`0.0` at max level).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub skill_next_xp: f64,
    /// True when the crafter holds `forge_scarred` / `craft:refining`.
    pub has_forge_scarred: bool,
    /// True when the crafter holds `calligrapher` / `craft:talismans`.
    pub has_calligrapher: bool,
    /// Exact Khí Vận critical chance percentage (`0.0..=50.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub p_crit_pct: f64,
}

/// Authoritative per-tier (`0..=4`) Custom Forge quote emitted on `RefiningDetailView` (`T-048`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RefiningTierQuoteDto {
    /// Zero-based artifact tier (`0..=4`).
    pub tier: u32,
    /// Required structural material value `V_req` in Linh Thạch.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub v_mat_req: f64,
    /// Minimum structural material rarity (`1..=4`).
    pub min_rarity: i32,
    /// Nominal Khí Đạo skill level required (stretch minimum is `max(0, min_skill_level - 1)`).
    pub min_skill_level: i32,
    /// Authoritative Unbound forge total cost (fuel + GP fee) at `rho = 1.0`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub unbound_fuel_lt: f64,
    /// Authoritative Personal Soul-Imprint (`bound: true`) total cost at `rho = 1.0`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub personal_fuel_lt: f64,
    /// Exact Linh Thạch saved by Personal Soul-Imprint (`unbound - personal`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub personal_savings_lt: f64,
    /// Authoritative base success odds percentage (`5.0..=95.0`) at `rho = 1.0`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub base_odds_pct: f64,
    /// Authoritative pre-crit maximum grade index (`0..=4`).
    pub grade_cap: u32,
    /// Authoritative pre-crit grade probability distribution (`Phàm..Cực`, length `grade_cap + 1`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64")]
    pub grade_probs: Vec<f64>,
    /// Khí Đạo XP granted on success.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub xp_success: f64,
    /// Khí Đạo XP granted on failure.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub xp_fail: f64,
    /// True when the crafter's realm meets `tier`.
    pub realm_ok: bool,
    /// True when the crafter's Khí Đạo level meets the stretch minimum.
    pub skill_ok: bool,
}

/// Authoritative per-tier (`2..=4`) Phù Bảo sealing quote emitted on `TalismanDetailView` (`T-048`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PhuBaoTierQuoteDto {
    /// Zero-based Phù Bảo tier (`2..=4`, Core Formation through Deity).
    pub tier: u32,
    /// Sealing ritual duration in seasons (`2 / 3 / 4`).
    pub seasons: u32,
    /// Integer charge capacity (`3`).
    pub max_charges: u32,
    /// Charges usable per fight (`1`).
    pub uses_per_fight: u32,
    /// Required structural substrate value `V_pb` in Linh Thạch (`1,200 / 6,400 / 36,000`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub v_mat_req: f64,
    /// Minimum structural material rarity (`3 / 4 / 4`).
    pub min_rarity: i32,
    /// Full 3-charge appraised value `V_appraised` in Linh Thạch (`6,300 / 36,000 / 216,000`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub appraised_value_lt: f64,
    /// Authoritative `ink_cut`-exempt escrowed ink cost matching `refining_sealing.rs`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ink_escrow_lt: f64,
    /// Authoritative Calligrapher ink refund on failed seal (`0.0` without trait).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ink_fail_refund_lt: f64,
    /// Authoritative sealing success odds percentage (`5.0..=95.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub base_odds_pct: f64,
    /// Base Phù Bảo power scalar `M_pb` (`45.0 / 62.0 / 80.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub base_m_pb: f64,
    /// Live asymptotic Sealer Mastery Bonus `sealed_l4_pts`.
    pub sealed_l4_pts: i32,
    /// Minimum compressed art coefficient `c_pb_min` (`3.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub c_pb_min: f64,
    /// Maximum compressed art coefficient `c_pb_max` (`4.5`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub c_pb_max: f64,
    /// Minimum Phù Đạo skill level required.
    pub min_skill_level: i32,
    /// Phù Đạo XP granted on successful seal.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub xp_success: f64,
    /// Phù Đạo XP granted on failed seal.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub xp_fail: f64,
    /// Sealing Exhaustion duration on success (`4` seasons).
    pub exhaustion_success_seasons: i32,
    /// Sealing Exhaustion duration on failure (`2` seasons).
    pub exhaustion_fail_seasons: i32,
    /// Cultivation speed penalty during Sealing Exhaustion (`-30.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub exhaustion_cult_penalty_pct: f64,
    /// True when the crafter's realm meets `tier` (and `>= min_realm`).
    pub realm_ok: bool,
    /// True when the crafter knows the Phù Bảo pattern for `tier`.
    pub pattern_known: bool,
    /// True when Phù Đạo skill level meets `min_skill_level`.
    pub skill_ok: bool,
    /// True when liquid Spirit Stones cover `ink_escrow_lt`.
    pub stones_ok: bool,
    /// True when all non-material prerequisites pass (realm, pattern, skill, stones, no exhaustion/active job, >= 1 sealable art).
    pub can_seal: bool,
}

/// One per-season factual summary item accumulated during a multi-season seclusion loop (`T-059`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SeclusionSeasonReceiptDto {
    /// Calendar year of this stepped season.
    pub year: i32,
    /// Season index (`0..=3`).
    pub season: u32,
    /// Cultivation XP gained during this season.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tu_vi_delta: f64,
    /// Levels gained during this season.
    pub levels_gained: i32,
    /// Authored deterministic summary line for per-season toast/timeline display.
    pub line: String,
    /// Optional notable single-season highlight (death, bottleneck, ripe herb, blocker, etc.).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub highlight: Option<String>,
}

/// Factual 3–5 line seclusion digest summarizing changes across a multi-season cultivation or
/// retreat loop using authored deterministic templates (zero LLM, `T-059`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SeclusionDigestDto {
    /// Canonical turn verb slug (`"cultivate"`, `"closed_door"`, `"retreat_until_ripe"`).
    pub verb: String,
    /// Actual seasons elapsed during this loop.
    pub seasons_elapsed: u32,
    /// Canonical wake/stop reason slug matching `TurnLoopReceiptDto::stop_reason`.
    pub wake_reason: String,
    /// Total cultivation XP gained across the loop.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tu_vi_gained: f64,
    /// Net level-ups gained across the loop.
    pub levels_gained: i32,
    /// True when the player's realm index changed during the loop.
    pub realm_changed: bool,
    /// Count of newly formed ties involving the player.
    pub new_ties_count: i32,
    /// Count of ties involving the player that ended or disappeared.
    pub lost_ties_count: i32,
    /// Count of known NPCs (ties / acquaintances) who died during the loop.
    pub known_deaths_count: u32,
    /// Net change in living rival tie count (`attitude < -10`).
    #[serde(default)]
    pub rivals_delta: i32,
    /// True when the player's sect affiliation changed during the loop.
    pub sect_changed: bool,
    /// Net change in player sect standing during the loop.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub sect_standing_delta: f64,
    /// Localized labels of newly unlocked options (e.g. breakthrough, ripe herb, tribulation).
    #[serde(default)]
    pub newly_unlocked: Vec<String>,
    /// Authored 3–5 factual summary lines (Tu Vi/layer-ups, ties, sect/rivals, unlocks, wake).
    pub lines: Vec<String>,
}

/// Structured stop reason & elapsed-season receipt emitted on `Reply::SeasonReport` for turn verbs
/// including open multi-season Cultivate ("Cultivate Until Something Matters", `T-058`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TurnLoopReceiptDto {
    /// Canonical turn verb slug (`"cultivate"`, `"closed_door"`, `"retreat_until_ripe"`, `"travel"`, ...).
    pub verb: String,
    /// Actual seasons executed during this command (`1..=requested_seasons`).
    pub seasons_elapsed: u32,
    /// Maximum seasons requested or capped for this run.
    pub requested_seasons: u32,
    /// Canonical stop reason: `"completed"`, `"modal_blocker"`, `"life_over"`,
    /// `"breakthrough_bottleneck"`, `"critical_health"`, `"low_lifespan"`, `"ripe_herb"`,
    /// `"known_death"`, `"quest_deadline"`, `"heart_demon"`, `"watched_auction"`,
    /// `"upkeep_shortfall"`, `"open_secret_realm"`, `"travel_arrived"`, `"mission_cap"`,
    /// or `"craft_halted"`.
    pub stop_reason: String,
    /// Blocking modal kind when `stop_reason == "modal_blocker"`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub blocker_kind: Option<String>,
    /// True when random seasonal events remained ON during this loop (`true` for `cultivate`).
    pub random_events_enabled: bool,
    /// Concise human-readable stop summary for HUD / toast display.
    pub summary: String,
    /// Authored 3–5 line factual digest for seclusion/cultivation loops (`T-059`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub digest: Option<SeclusionDigestDto>,
    /// Per-season receipt summary items accumulated across the loop (`T-059`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub season_receipts: Option<Vec<SeclusionSeasonReceiptDto>>,
    /// Recorded live combat replay ID when `mission()` or `explore()` ran a duel/spar (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub fight_id: Option<String>,
    /// Dao Way ID mastered via first-win-per-Way sparring bonus during this verb, if any (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub way_mastery_way_id: Option<String>,
    /// Selected contract or exploration lead ID executed during this turn verb (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub selected_target_id: Option<String>,
}
