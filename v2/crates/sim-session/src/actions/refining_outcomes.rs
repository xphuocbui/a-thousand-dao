//! Structured [`sim_api::CraftOutcomeDto`] builders for refining, alchemy, talisman draw, and
//! Phù Bảo sealing (`T-048`, `U12-P0-02`, `U12-P1-05`, `U12-P2-05`).

use serde_json::Value;
use sim_api::{AudioCue, CraftOutcomeDto, Reply, U64Str};
use sim_core::{GodotPcg32, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::crafting::refinery::{grade_cap, grade_heat, grade_probs_pre_crit};
use sim_state::WorldDb;

/// Builds a `Reply::ActionAck` carrying an authoritative [`CraftOutcomeDto`].
pub(crate) fn ack_with_craft(action: &str, message: String, outcome: CraftOutcomeDto) -> Reply {
    Reply::ActionAck {
        action: action.to_owned(),
        message,
        state_hash: U64Str::from_u64(0),
        audio_cues: vec![AudioCue::UiClick {
            cue_id: "button_click".to_owned(),
        }],
        craft_outcome: Some(outcome),
    }
}

/// Revokes the previous natal artifact's free side-tree subsidy and binds `iid` (`RC-W5AR3-01`).
pub(crate) fn commit_attune_natal(
    db: &mut WorldDb,
    pid: PersonId,
    iid: sim_core::ItemId,
    abs_s: i64,
    gd: Option<&GameData>,
) {
    let prev = db.people.get(pid).and_then(|p| p.natal_item_id.clone());
    let prev_it = prev
        .as_deref()
        .and_then(|s| sim_state::parse_prefixed_id::<sim_core::ItemId>("i", s))
        .and_then(|o| db.items.get(o).cloned());
    if let Some(p) = db.people.get_mut(pid) {
        if let Some(old) = prev.as_deref() {
            sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(p, old, prev_it.as_ref(), gd);
        }
        p.natal_item_id = Some(iid.to_string());
        p.natal_seasons = Some(0.0);
        p.natal_base_seasons = Some(0);
        p.natal_anchor_season = Some(abs_s);
        p.natal_paused = Some(false);
        p.extras.insert(
            "natal_attuned_this_season".to_owned(),
            serde_json::json!(abs_s),
        );
    }
}

/// Reads the player's current level for `skill_key` (`"luyen_khi"`, `"dan_dao"`, `"phu_luc"`).
#[must_use]
pub(crate) fn skill_level_of(db: &WorldDb, pid: PersonId, skill_key: &str) -> i32 {
    db.people
        .get(pid)
        .and_then(|p| p.skills.as_ref())
        .and_then(|m| m.get(skill_key))
        .map_or(0, |s| s.level as i32)
}

/// Resolves the canonical refining skill key (`"luyen_khi"` by default).
#[must_use]
pub(crate) fn refining_skill_key(gd: Option<&GameData>) -> &str {
    gd.and_then(|d| d.crafting_refining.config.get("skill"))
        .and_then(DataVal::as_str)
        .unwrap_or("luyen_khi")
}

/// Extracts concise human-readable rolled stat / affix / art summary chips from an item.
#[must_use]
pub(crate) fn rolled_stats_from_item(it: &ItemRecord) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(atk) = it.attack.filter(|&v| v > 0.0) {
        out.push(format!("ATK {:.0}", atk.round()));
    }
    if let Some(def) = it.defense.filter(|&v| v > 0.0) {
        out.push(format!("DEF {:.0}", def.round()));
    }
    if let Some(Value::Array(affs)) = it.affixes.as_ref() {
        for a in affs {
            let word = a
                .get("word")
                .or_else(|| a.get("stat"))
                .or_else(|| a.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if word.is_empty() {
                continue;
            }
            if let Some(val) = a.get("value").and_then(Value::as_f64) {
                out.push(format!("{word} +{val:.1}"));
            } else {
                out.push(word.to_owned());
            }
        }
    }
    if let Some(Value::Array(arts)) = it.arts.as_ref() {
        for a in arts.iter().filter_map(Value::as_str) {
            if !a.is_empty() {
                out.push(format!("Art: {a}"));
            }
        }
    }
    out
}

/// Compact parameter pack for [`make_craft_outcome`].
pub(crate) struct CraftOutcomeSpec<'a> {
    pub(crate) outcome: &'a str,
    pub(crate) succeeded: bool,
    pub(crate) crit: bool,
    pub(crate) safe_fail: bool,
    pub(crate) op: &'a str,
    pub(crate) item_id: Option<String>,
    pub(crate) item_name: Option<String>,
    pub(crate) tier: Option<i32>,
    pub(crate) grade: Option<i32>,
    pub(crate) qty: u32,
    pub(crate) odds_pct: f64,
    pub(crate) fuel_lt: f64,
    pub(crate) fee_lt: f64,
    pub(crate) refund_lt: f64,
    pub(crate) xp_gained: f64,
    pub(crate) old_skill_level: i32,
    pub(crate) new_skill_level: i32,
    pub(crate) rolled_stats: Vec<String>,
    pub(crate) exhaustion_seasons: i32,
}

/// Constructs a canonical [`CraftOutcomeDto`] from [`CraftOutcomeSpec`].
#[must_use]
pub(crate) fn make_craft_outcome(s: CraftOutcomeSpec<'_>) -> CraftOutcomeDto {
    CraftOutcomeDto {
        outcome: s.outcome.to_owned(),
        succeeded: s.succeeded,
        crit: s.crit,
        safe_fail: s.safe_fail,
        op: s.op.to_owned(),
        item_id: s.item_id,
        item_name: s.item_name,
        tier: s.tier,
        grade: s.grade,
        qty: s.qty,
        odds_pct: s.odds_pct,
        fuel_lt: s.fuel_lt,
        fee_lt: s.fee_lt,
        refund_lt: s.refund_lt,
        xp_gained: s.xp_gained,
        old_skill_level: s.old_skill_level,
        new_skill_level: s.new_skill_level,
        leveled_up: s.new_skill_level > s.old_skill_level,
        rolled_stats: s.rolled_stats,
        exhaustion_seasons: s.exhaustion_seasons,
    }
}

/// Builds the structured `ActionAck` for `attune_natal` / `nurture`.
pub(crate) fn ack_natal(verb: &str, raw_id: &str, item: Option<&ItemRecord>) -> Reply {
    let outcome = make_craft_outcome(CraftOutcomeSpec {
        outcome: "natal_attuned",
        succeeded: true,
        crit: false,
        safe_fail: false,
        op: verb,
        item_id: Some(raw_id.to_owned()),
        item_name: item.and_then(|it| it.name.clone()),
        tier: item.and_then(|it| it.tier.map(|v| v as i32)),
        grade: item.and_then(|it| it.grade.map(|v| v as i32)),
        qty: 1,
        odds_pct: 100.0,
        fuel_lt: 0.0,
        fee_lt: 0.0,
        refund_lt: 0.0,
        xp_gained: 0.0,
        old_skill_level: 0,
        new_skill_level: 0,
        rolled_stats: item.map_or_else(Vec::new, rolled_stats_from_item),
        exhaustion_seasons: 0,
    });
    ack_with_craft(verb, format!("attuned natal artifact {raw_id}"), outcome)
}

/// Builds the structured `ActionAck` for an intermediate `seal_phu_bao` step.
pub(crate) fn ack_sealing_step(kind: &str, step: u64, max_steps: u64, done: bool) -> Reply {
    let verb = if done { "completed" } else { "stepped" };
    let outcome = make_craft_outcome(CraftOutcomeSpec {
        outcome: if done { "success" } else { "stepped" },
        succeeded: true,
        crit: false,
        safe_fail: false,
        op: kind,
        item_id: None,
        item_name: None,
        tier: None,
        grade: None,
        qty: 0,
        odds_pct: 100.0,
        fuel_lt: 0.0,
        fee_lt: 0.0,
        refund_lt: 0.0,
        xp_gained: 0.0,
        old_skill_level: 0,
        new_skill_level: 0,
        rolled_stats: vec![format!("Step {step}/{max_steps}")],
        exhaustion_seasons: 0,
    });
    ack_with_craft(
        "multi_step",
        format!("{verb} multi-season job '{kind}' ({step}/{max_steps})"),
        outcome,
    )
}

/// Parameter pack for [`ack_sealing_finish`].
pub(crate) struct SealingFinishArgs<'a> {
    pub(crate) succeeded: bool,
    pub(crate) odds_pct: f64,
    pub(crate) reserved_ink: i64,
    pub(crate) refunded: i64,
    pub(crate) xp_gained: f64,
    pub(crate) old_skill_level: i32,
    pub(crate) new_skill_level: i32,
    pub(crate) exhaustion_seasons: i32,
    pub(crate) eff_tier: i64,
    pub(crate) step: u64,
    pub(crate) max_steps: u64,
    pub(crate) sealed_id: Option<String>,
    pub(crate) sealed_art_id: &'a str,
    pub(crate) charges: u32,
}

/// Builds the structured `ActionAck` for final `seal_phu_bao` resolution (fail or success).
pub(crate) fn ack_sealing_finish(a: SealingFinishArgs<'_>) -> Reply {
    let msg = match a.sealed_id.as_deref() {
        Some(sid) => format!(
            "completed seal_phu_bao ({}/{}), sealed {sid} (T{}, exhaustion={})",
            a.step,
            a.max_steps,
            a.eff_tier + 1,
            a.exhaustion_seasons
        ),
        None => format!(
            "seal_phu_bao failed (odds {:.1}%, refund={} LT, exhaustion={} seasons)",
            a.odds_pct, a.refunded, a.exhaustion_seasons
        ),
    };
    let net_ink = (a.reserved_ink - a.refunded).max(0) as f64;
    let rolled_stats = if a.succeeded {
        vec![
            format!("Sealed: {}", a.sealed_art_id),
            format!("Charges: {}", a.charges),
        ]
    } else {
        Vec::new()
    };
    let outcome = make_craft_outcome(CraftOutcomeSpec {
        outcome: if a.succeeded {
            "success"
        } else {
            "cracked_billet"
        },
        succeeded: a.succeeded,
        crit: false,
        safe_fail: false,
        op: "seal_phu_bao",
        item_id: a.sealed_id,
        item_name: a.succeeded.then(|| format!("Phù Bảo: {}", a.sealed_art_id)),
        tier: Some(a.eff_tier as i32),
        grade: None,
        qty: u32::from(a.succeeded),
        odds_pct: a.odds_pct,
        fuel_lt: net_ink,
        fee_lt: 0.0,
        refund_lt: a.refunded.max(0) as f64,
        xp_gained: a.xp_gained,
        old_skill_level: a.old_skill_level,
        new_skill_level: a.new_skill_level,
        rolled_stats,
        exhaustion_seasons: a.exhaustion_seasons,
    });
    ack_with_craft("multi_step", msg, outcome)
}

/// Parameter pack for [`make_draw_talisman_outcome`].
pub(crate) struct DrawTalismanOutcomeArgs {
    pub(crate) succeeded: bool,
    pub(crate) crit: bool,
    pub(crate) item_id: Option<String>,
    pub(crate) item_name: String,
    pub(crate) tier: i32,
    pub(crate) qty: u32,
    pub(crate) odds_pct: f64,
    pub(crate) net_burn_lt: f64,
    pub(crate) refund_lt: f64,
    pub(crate) xp_gained: f64,
    pub(crate) old_skill_level: i32,
    pub(crate) new_skill_level: i32,
}

/// Builds the structured [`CraftOutcomeDto`] for `TurnVerb::DrawTalisman`.
pub(crate) fn make_draw_talisman_outcome(a: DrawTalismanOutcomeArgs) -> CraftOutcomeDto {
    let rolled_stats = if a.succeeded {
        vec![format!("Yield {}x T{}", a.qty, a.tier + 1)]
    } else {
        Vec::new()
    };
    make_craft_outcome(CraftOutcomeSpec {
        outcome: if !a.succeeded {
            "cracked_billet"
        } else if a.crit {
            "crit"
        } else {
            "success"
        },
        succeeded: a.succeeded,
        crit: a.crit,
        safe_fail: false,
        op: "draw_talisman",
        item_id: a.item_id,
        item_name: Some(a.item_name),
        tier: Some(a.tier),
        grade: None,
        qty: if a.succeeded { a.qty } else { 0 },
        odds_pct: a.odds_pct,
        fuel_lt: a.net_burn_lt,
        fee_lt: 0.0,
        refund_lt: a.refund_lt,
        xp_gained: a.xp_gained,
        old_skill_level: a.old_skill_level,
        new_skill_level: a.new_skill_level,
        rolled_stats,
        exhaustion_seasons: 0,
    })
}

/// Parameter pack for refining forge & upgrade structured `ActionAck`s.
pub(crate) struct RefiningAckArgs<'a> {
    pub(crate) action: &'a str,
    pub(crate) message: String,
    pub(crate) succeeded: bool,
    pub(crate) crit: bool,
    pub(crate) safe_fail: bool,
    pub(crate) item_id: Option<String>,
    pub(crate) item_name: Option<String>,
    pub(crate) tier: i32,
    pub(crate) grade: Option<i32>,
    pub(crate) odds_pct: f64,
    pub(crate) fuel_lt: f64,
    pub(crate) fee_lt: f64,
    pub(crate) xp_gained: f64,
    pub(crate) old_skill_level: i32,
    pub(crate) rolled_stats: Vec<String>,
}

/// Builds a refining forge/upgrade `ActionAck` with authoritative `CraftOutcomeDto`.
pub(crate) fn ack_refining_result(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    a: RefiningAckArgs<'_>,
) -> Reply {
    let sk_key = refining_skill_key(gd);
    let new_lv = skill_level_of(db, pid, sk_key);
    let outcome_kind = if a.succeeded {
        if a.crit { "crit" } else { "success" }
    } else if a.safe_fail {
        "safe_fail"
    } else {
        "cracked_billet"
    };
    let outcome = make_craft_outcome(CraftOutcomeSpec {
        outcome: outcome_kind,
        succeeded: a.succeeded,
        crit: a.crit,
        safe_fail: a.safe_fail,
        op: a.action,
        item_id: a.item_id,
        item_name: a.item_name,
        tier: Some(a.tier),
        grade: a.grade,
        qty: u32::from(a.succeeded),
        odds_pct: a.odds_pct,
        fuel_lt: a.fuel_lt,
        fee_lt: a.fee_lt,
        refund_lt: 0.0,
        xp_gained: a.xp_gained,
        old_skill_level: a.old_skill_level,
        new_skill_level: new_lv,
        rolled_stats: a.rolled_stats,
        exhaustion_seasons: 0,
    });
    ack_with_craft(a.action, a.message, outcome)
}

/// Inputs for [`roll_custom_grade`].
pub(super) struct CustomGradeInput {
    pub(super) tier_idx: usize,
    pub(super) skill_lv: i64,
    pub(super) avg_rarity: f64,
    pub(super) rho: f64,
    pub(super) refine_grade_chance: f64,
    pub(super) furn_lv: i64,
    pub(super) gp_heat_bonus: f64,
    pub(super) khi_van: f64,
    pub(super) forge_scarred: bool,
    pub(super) heavens_craftsmanship: bool,
}

/// Rolls custom-forge grade plus whether a Khí Vận / Heaven's Craftsmanship crit fired.
pub(super) fn roll_custom_grade(
    gd: &GameData,
    rng: &mut GodotPcg32,
    i: &CustomGradeInput,
) -> (usize, bool) {
    let max_g = gd.items_artifacts.grades.len().saturating_sub(1).min(4);
    let cap = grade_cap(
        gd,
        i.tier_idx,
        i.skill_lv,
        i.avg_rarity,
        i.refine_grade_chance,
    )
    .min(max_g);
    let heat = grade_heat(
        gd,
        i.tier_idx,
        i.rho,
        i.avg_rarity,
        i.refine_grade_chance,
        i.furn_lv,
        i.gp_heat_bonus,
    );
    let probs = grade_probs_pre_crit(gd, cap, heat, i.forge_scarred);
    let u_grade = f64::from(rng.randf());
    let (mut g_pre, mut cum, mut last_pos) = (cap, 0.0, 0_usize);
    for (g, &p) in probs.iter().enumerate() {
        if p > 0.0 {
            last_pos = g;
        }
        cum += p;
        if u_grade < cum {
            g_pre = g;
            break;
        }
    }
    if g_pre >= probs.len() || probs[g_pre] <= 0.0 {
        g_pre = last_pos;
    }
    if i.forge_scarred && g_pre == 0 {
        g_pre = 1.min(cap);
    }
    let crit_k = gd
        .crafting_refining
        .config
        .get("crit_per_khi_van")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0015);
    let crit_cap = gd
        .crafting_refining
        .config
        .get("crit_cap")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let p_crit = (i.khi_van.max(0.0) * crit_k).clamp(0.0, crit_cap);
    let mut crit = false;
    let mut final_g = if p_crit > 0.0 && f64::from(rng.randf()) < p_crit {
        crit = true;
        (g_pre + 1).min(max_g)
    } else {
        g_pre
    };
    if i.heavens_craftsmanship {
        crit = true;
        final_g = (final_g + 1).min(max_g);
    }
    (final_g, crit)
}
