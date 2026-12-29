//! Exhaustive string-to-enum parsers matching `pack_common.hpp:240-660`
//! and `build_compiler.hpp:410-683`.

use sim_core::gmath;

use super::{index_of_name, index_of_status, parse_strict_double, parse_strict_int};
use crate::types::{
    BKey, CondOp, Constants, CtxKind, DKey, EventFieldId, EventId, FiredWithinWhat, MAXEL,
    ModKeyId, ReadDef, ReadKeyId, VerbId, fnv1a_64_nz, life_key_hash,
};

/// Parses a buff stat name into [`BKey`].
#[must_use]
pub fn parse_buff_key(s: &str) -> Option<BKey> {
    match s {
        "speed" => Some(BKey::Speed),
        "qi_max" => Some(BKey::QiMax),
        "dmg" => Some(BKey::Dmg),
        "dmg_phys" => Some(BKey::DmgPhys),
        "phys_dampen" => Some(BKey::PhysDampen),
        "regen" => Some(BKey::Regen),
        "hregen" => Some(BKey::HRegen),
        "evade" => Some(BKey::Evade),
        "acc" => Some(BKey::Acc),
        "crit" => Some(BKey::Crit),
        _ => None,
    }
}

/// Parses a debuff stat name into [`DKey`].
#[must_use]
pub fn parse_debuff_key(s: &str) -> Option<DKey> {
    match s {
        "cost_up" => Some(DKey::CostUp),
        "phys_taken" => Some(DKey::PhysTaken),
        "critdmg_taken" => Some(DKey::CritDmgTaken),
        "crit_taken" => Some(DKey::CritTaken),
        "chaos_soul_taken" => Some(DKey::ChaosSoulTaken),
        "evade_down" => Some(DKey::EvadeDown),
        "acc_down" => Some(DKey::AccDown),
        "heal_taken_down" => Some(DKey::HealTakenDown),
        _ => None,
    }
}

/// Parses an event name (including `healed`/`batch_expired` aliases) into [`EventId`].
#[must_use]
pub fn parse_event_id(s: &str) -> Option<EventId> {
    match s {
        "always" => Some(EventId::Always),
        "fight_start" => Some(EventId::FightStart),
        "pulse" => Some(EventId::Pulse),
        "art_fired" => Some(EventId::ArtFired),
        "hit_landed" => Some(EventId::HitLanded),
        "crit" => Some(EventId::Crit),
        "evaded" => Some(EventId::Evaded),
        "was_evaded" => Some(EventId::WasEvaded),
        "was_hit" => Some(EventId::WasHit),
        "hit_stopped" => Some(EventId::HitStopped),
        "tick_dealt" => Some(EventId::TickDealt),
        "tick_taken" => Some(EventId::TickTaken),
        "heal_restored" | "healed" => Some(EventId::HealRestored),
        "heal_overflow" => Some(EventId::HealOverflow),
        "overflow" => Some(EventId::Overflow),
        "foe_ward_paid" => Some(EventId::FoeWardPaid),
        "foe_cost_extra" => Some(EventId::FoeCostExtra),
        "shield_broken" => Some(EventId::ShieldBroken),
        "status_applied" => Some(EventId::StatusApplied),
        "cleansed" => Some(EventId::Cleansed),
        "soul_hit" => Some(EventId::SoulHit),
        "buff_gained" => Some(EventId::BuffGained),
        "batch_ended" | "batch_expired" => Some(EventId::BatchEnded),
        "blocked" => Some(EventId::Blocked),
        "ward_absorbed" => Some(EventId::WardAbsorbed),
        "wounded" => Some(EventId::Wounded),
        "broken" => Some(EventId::Broken),
        "escape_failed" => Some(EventId::EscapeFailed),
        "qi_drained" => Some(EventId::QiDrained),
        "down" => Some(EventId::Down),
        "refused" => Some(EventId::Refused),
        "step_unlocked" => Some(EventId::StepUnlocked),
        "empowered" => Some(EventId::Empowered),
        "kill" => Some(EventId::Kill),
        "pill_burned" => Some(EventId::PillBurned),
        "soul_taken" => Some(EventId::SoulTaken),
        "decoy_struck" => Some(EventId::DecoyStruck),
        "foe_art_fired" => Some(EventId::FoeArtFired),
        _ => None,
    }
}

/// Parses a modifier key name (all 113 `ModKeyId` variants + `status_chance_pct` alias).
#[must_use]
pub fn parse_mod_key(s: &str) -> Option<ModKeyId> {
    parse_mod_key_core(s).or_else(|| parse_mod_key_ext(s))
}

fn parse_mod_key_core(s: &str) -> Option<ModKeyId> {
    match s {
        "L1" => Some(ModKeyId::L1),
        "L2" => Some(ModKeyId::L2),
        "L3" => Some(ModKeyId::L3),
        "L4" => Some(ModKeyId::L4),
        "L5" => Some(ModKeyId::L5),
        "dmg_more" => Some(ModKeyId::DmgMore),
        "crit" => Some(ModKeyId::Crit),
        "crit_mult" => Some(ModKeyId::CritMult),
        "evade" => Some(ModKeyId::Evade),
        "acc" => Some(ModKeyId::Acc),
        "resist" => Some(ModKeyId::Resist),
        "pen" => Some(ModKeyId::Pen),
        "pierce" => Some(ModKeyId::Pierce),
        "block" => Some(ModKeyId::Block),
        "tick_block" => Some(ModKeyId::TickBlock),
        "bypass" => Some(ModKeyId::Bypass),
        "ward_bill" => Some(ModKeyId::WardBill),
        "art_speed" => Some(ModKeyId::ArtSpeed),
        "basic_speed" => Some(ModKeyId::BasicSpeed),
        "opening_haste" => Some(ModKeyId::OpeningHaste),
        "basic_coef" => Some(ModKeyId::BasicCoef),
        "cost_red" => Some(ModKeyId::CostRed),
        "hp_cost_red" => Some(ModKeyId::HpCostRed),
        "art_cost_hp" => Some(ModKeyId::ArtCostHp),
        "blood_cast" => Some(ModKeyId::BloodCast),
        "shield_pays" => Some(ModKeyId::ShieldPays),
        "regen" => Some(ModKeyId::Regen),
        "no_regen" => Some(ModKeyId::NoRegen),
        "hregen" => Some(ModKeyId::HRegen),
        "hregen_inc" => Some(ModKeyId::HRegenInc),
        "healing" => Some(ModKeyId::Healing),
        "heal_taken" => Some(ModKeyId::HealTaken),
        "heal_cap" => Some(ModKeyId::HealCap),
        "gain_on_hit" => Some(ModKeyId::GainOnHit),
        "leech_qi" => Some(ModKeyId::LeechQi),
        "leech_hp" => Some(ModKeyId::LeechHp),
        "dampen_taken" => Some(ModKeyId::DampenTaken),
        "soul_res" => Some(ModKeyId::SoulRes),
        "foe_soul_res" => Some(ModKeyId::FoeSoulRes),
        "x_soul" => Some(ModKeyId::XSoul),
        "stack_grant" => Some(ModKeyId::StackGrant),
        "stack_dur" => Some(ModKeyId::StackDur),
        "status_dur" => Some(ModKeyId::StatusDur),
        "status_resist" => Some(ModKeyId::StatusResist),
        "timer_resist" => Some(ModKeyId::TimerResist),
        "curse_effect" => Some(ModKeyId::CurseEffect),
        "curse_fast" => Some(ModKeyId::CurseFast),
        "companion_speed" => Some(ModKeyId::CompanionSpeed),
        "companion_power" => Some(ModKeyId::CompanionPower),
        "shield_hold" => Some(ModKeyId::ShieldHold),
        "qi_on_crit" => Some(ModKeyId::QiOnCrit),
        "cast_ward_dur" => Some(ModKeyId::CastWardDur),
        "escape" => Some(ModKeyId::Escape),
        "lock" => Some(ModKeyId::Lock),
        "talisman_fast" => Some(ModKeyId::TalismanFast),
        "ward_pct" => Some(ModKeyId::WardPct),
        _ => None,
    }
}

fn parse_mod_key_ext(s: &str) -> Option<ModKeyId> {
    match s {
        "no_block" => Some(ModKeyId::NoBlock),
        "ignore_block" => Some(ModKeyId::IgnoreBlock),
        "no_body_shield" => Some(ModKeyId::NoBodyShield),
        "no_evade" => Some(ModKeyId::NoEvade),
        "no_gain_on_hit" => Some(ModKeyId::NoGainOnHit),
        "sure_crit" => Some(ModKeyId::SureCrit),
        "crit_cap_to" => Some(ModKeyId::CritCapTo),
        "speed_locked" => Some(ModKeyId::SpeedLocked),
        "overheat" => Some(ModKeyId::Overheat),
        "status_immune" => Some(ModKeyId::StatusImmune),
        "tick_to_heal" => Some(ModKeyId::TickToHeal),
        "counted_crit" => Some(ModKeyId::CountedCrit),
        "delay_immune" => Some(ModKeyId::DelayImmune),
        "reflect_first" => Some(ModKeyId::ReflectFirst),
        "stack_more" => Some(ModKeyId::StackMore),
        "unmoved" => Some(ModKeyId::Unmoved),
        "counted_curse_per" => Some(ModKeyId::CountedCursePer),
        "next_art_cost" => Some(ModKeyId::NextArtCost),
        "ward_fixed" => Some(ModKeyId::WardFixed),
        "soul_reflect" => Some(ModKeyId::SoulReflect),
        "curse_reflect" => Some(ModKeyId::CurseReflect),
        "pill_double" => Some(ModKeyId::PillDouble),
        "cleanse_resist" => Some(ModKeyId::CleanseResist),
        "status_dur_stack" => Some(ModKeyId::StatusDurStack),
        "status_chance" | "status_chance_pct" => Some(ModKeyId::StatusChance),
        "tick_evade" => Some(ModKeyId::TickEvade),
        "double_block" => Some(ModKeyId::DoubleBlock),
        "convert_least_resisted" => Some(ModKeyId::ConvertLeastResisted),
        "soul_lockout_per_art" => Some(ModKeyId::SoulLockoutPerArt),
        "untargetable" => Some(ModKeyId::Untargetable),
        "companion_sink" => Some(ModKeyId::CompanionSink),
        "body_stops_chaos" => Some(ModKeyId::BodyStopsChaos),
        "body_stops_soul" => Some(ModKeyId::BodyStopsSoul),
        "shield_floor" => Some(ModKeyId::ShieldFloor),
        "shield_no_wear" => Some(ModKeyId::ShieldNoWear),
        "shield_decay_rate" => Some(ModKeyId::ShieldDecayRate),
        "sweep_wards" => Some(ModKeyId::SweepWards),
        "max_hit_hp_share" => Some(ModKeyId::MaxHitHpShare),
        "ignore_dampen" => Some(ModKeyId::IgnoreDampen),
        "immune_foe_on_hit" => Some(ModKeyId::ImmuneFoeOnHit),
        "no_conditional_l5" => Some(ModKeyId::NoConditionalL5),
        "escape_instant" => Some(ModKeyId::EscapeInstant),
        "escape_sure" => Some(ModKeyId::EscapeSure),
        "foe_layer_clip" => Some(ModKeyId::FoeLayerClip),
        "foe_no_refusal" => Some(ModKeyId::FoeNoRefusal),
        "batch_grow" => Some(ModKeyId::BatchGrow),
        "batch_decay_flat" => Some(ModKeyId::BatchDecayFlat),
        "batch_decay_share" => Some(ModKeyId::BatchDecayShare),
        "snap_cd_to_pulse" => Some(ModKeyId::SnapCdToPulse),
        "cost_over_pulse" => Some(ModKeyId::CostOverPulse),
        "leech_on_ticks" => Some(ModKeyId::LeechOnTicks),
        "foe_debuff_as_own_buff" => Some(ModKeyId::FoeDebuffAsOwnBuff),
        "companion_to_player_pct" => Some(ModKeyId::CompanionToPlayerPct),
        "untaught_variant_extra" => Some(ModKeyId::UntaughtVariantExtra),
        "disable_full_set" => Some(ModKeyId::DisableFullSet),
        "protect_counter" => Some(ModKeyId::ProtectCounter),
        "damage_stagger_pct" => Some(ModKeyId::DamageStaggerPct),
        "trigger_can_crit" => Some(ModKeyId::TriggerCanCrit),
        _ => None,
    }
}

/// Parses a context kind string into [`CtxKind`].
#[must_use]
pub fn parse_ctx_kind(s: &str) -> Option<CtxKind> {
    match s {
        "art" => Some(CtxKind::Art),
        "basic" => Some(CtxKind::Basic),
        "companion" => Some(CtxKind::Companion),
        "trigger" => Some(CtxKind::Trigger),
        "buff" => Some(CtxKind::Buff),
        "debuff" => Some(CtxKind::Debuff),
        "curse" => Some(CtxKind::Curse),
        "tick" => Some(CtxKind::Tick),
        "pulse" => Some(CtxKind::Pulse),
        "phu_bao" => Some(CtxKind::PhuBao),
        _ => None,
    }
}

/// Parses a comparison operator string into [`CondOp`].
#[must_use]
pub fn parse_cond_op(s: &str) -> Option<CondOp> {
    match s {
        ">=" => Some(CondOp::Ge),
        ">" => Some(CondOp::Gt),
        "<=" => Some(CondOp::Le),
        "<" => Some(CondOp::Lt),
        "==" => Some(CondOp::Eq),
        "!=" => Some(CondOp::Ne),
        _ => None,
    }
}

/// Parses a strict raw condition op (`>=`, `>`, `<=`, `<`, `==`).
#[must_use]
pub fn parse_raw_op(s: &str) -> Option<CondOp> {
    match s {
        ">=" => Some(CondOp::Ge),
        ">" => Some(CondOp::Gt),
        "<=" => Some(CondOp::Le),
        "<" => Some(CondOp::Lt),
        "==" => Some(CondOp::Eq),
        _ => None,
    }
}

/// Parses an action verb name into [`VerbId`].
#[must_use]
pub fn parse_verb_id(s: &str) -> Option<VerbId> {
    match s {
        "mod" => Some(VerbId::Mod),
        "gain_qi" => Some(VerbId::GainQi),
        "heal" => Some(VerbId::Heal),
        "free_hit" => Some(VerbId::FreeHit),
        "stacks" => Some(VerbId::Stacks),
        "status" => Some(VerbId::Status),
        "cleanse" => Some(VerbId::Cleanse),
        "refund" => Some(VerbId::Refund),
        "burn_qi" => Some(VerbId::BurnQi),
        "shield" => Some(VerbId::Shield),
        "self_hit" => Some(VerbId::SelfHit),
        "emit" => Some(VerbId::Emit),
        "counter" => Some(VerbId::Counter),
        "bank" => Some(VerbId::Bank),
        "timer" => Some(VerbId::Timer),
        "state" => Some(VerbId::State),
        "summon" => Some(VerbId::Summon),
        "fire_art" => Some(VerbId::FireArt),
        "consume" => Some(VerbId::Consume),
        "strip" => Some(VerbId::Strip),
        "refresh" => Some(VerbId::Refresh),
        "protect" => Some(VerbId::Protect),
        "store_damage" => Some(VerbId::StoreDamage),
        "return_damage" => Some(VerbId::ReturnDamage),
        "cull" => Some(VerbId::Cull),
        "refuse_down" => Some(VerbId::RefuseDown),
        "last_act" => Some(VerbId::LastAct),
        "stop_clock" => Some(VerbId::StopClock),
        "last_act_window" => Some(VerbId::LastActWindow),
        "burn_pill" => Some(VerbId::BurnPill),
        "burn_life" => Some(VerbId::BurnLife),
        "move_own_debuffs" => Some(VerbId::MoveOwnDebuffs),
        "meter" => Some(VerbId::Meter),
        "ward_grow" => Some(VerbId::WardGrow),
        "release_ward" => Some(VerbId::ReleaseWard),
        "decoy" => Some(VerbId::Decoy),
        "ground_tag" => Some(VerbId::GroundTag),
        "swap_loadout" => Some(VerbId::SwapLoadout),
        "remove_art" => Some(VerbId::RemoveArt),
        "copy_foe_art" => Some(VerbId::CopyFoeArt),
        "pay_hp" => Some(VerbId::PayHp),
        _ => None,
    }
}

/// Parses an event field name into [`EventFieldId`].
#[must_use]
pub fn parse_event_field(s: &str) -> Option<EventFieldId> {
    match s {
        "amount" => Some(EventFieldId::Amount),
        "share" => Some(EventFieldId::Share),
        "overflow" => Some(EventFieldId::Overflow),
        "cost" => Some(EventFieldId::Cost),
        "hp_paid_share" => Some(EventFieldId::HpPaidShare),
        "crit" => Some(EventFieldId::Crit),
        "stopped" => Some(EventFieldId::Stopped),
        "emitted" => Some(EventFieldId::Emitted),
        "stacks" => Some(EventFieldId::Stacks),
        "qi" => Some(EventFieldId::Qi),
        "rekindled" => Some(EventFieldId::Rekindled),
        "stance_ward" => Some(EventFieldId::StanceWard),
        "slot" => Some(EventFieldId::Slot),
        "in_turn" => Some(EventFieldId::InTurn),
        "movement" => Some(EventFieldId::Movement),
        "step" => Some(EventFieldId::Step),
        "grade" => Some(EventFieldId::Grade),
        "failed" => Some(EventFieldId::Failed),
        "reflected" => Some(EventFieldId::Reflected),
        "strip" => Some(EventFieldId::Strip),
        "talisman_ward" => Some(EventFieldId::TalismanWard),
        _ => None,
    }
}

/// Parses `"L1"..="L5"` into `0..=4`.
#[must_use]
pub fn parse_layer_idx(s: &str) -> Option<i32> {
    match s {
        "L1" => Some(0),
        "L2" => Some(1),
        "L3" => Some(2),
        "L4" => Some(3),
        "L5" => Some(4),
        _ => None,
    }
}

/// Parses simple side-scoped readable keys.
#[must_use]
pub fn parse_simple_side_read(s: &str) -> Option<ReadKeyId> {
    match s {
        "hp_share" => Some(ReadKeyId::HpShare),
        "hp_missing_share" => Some(ReadKeyId::HpMissingShare),
        "qi_share" => Some(ReadKeyId::QiShare),
        "qi_missing_share" => Some(ReadKeyId::QiMissingShare),
        "distinct_statuses" => Some(ReadKeyId::DistinctStatuses),
        "fired" => Some(ReadKeyId::Fired),
        "curses" => Some(ReadKeyId::Curses),
        "cleansable" => Some(ReadKeyId::Cleansable),
        "divine_sense_lead" => Some(ReadKeyId::DivineSenseLead),
        "ward_paid" => Some(ReadKeyId::WardPaid),
        "body_shield_share" => Some(ReadKeyId::BodyShieldShare),
        "boss" => Some(ReadKeyId::Boss),
        "tam_ma" => Some(ReadKeyId::TamMa),
        "state.any" => Some(ReadKeyId::StateAny),
        "buff_elements" => Some(ReadKeyId::BuffElements),
        "evade" => Some(ReadKeyId::Evade),
        "since_hit" => Some(ReadKeyId::SinceHit),
        "hp_max_lead" => Some(ReadKeyId::HpMaxLead),
        "composed" => Some(ReadKeyId::Composed),
        "composed_time" => Some(ReadKeyId::ComposedTime),
        "pressing" => Some(ReadKeyId::Pressing),
        "foe_pressed" => Some(ReadKeyId::FoePressed),
        "since_act" => Some(ReadKeyId::SinceAct),
        "field_up" => Some(ReadKeyId::FieldUp),
        "broken" => Some(ReadKeyId::Broken),
        "wounded" => Some(ReadKeyId::Wounded),
        "ward_share" => Some(ReadKeyId::WardShare),
        "ward_peak" => Some(ReadKeyId::WardPeak),
        "ward_of_peak" => Some(ReadKeyId::WardOfPeak),
        "weapon_count" => Some(ReadKeyId::WeaponCount),
        "sword_count" => Some(ReadKeyId::SwordCount),
        "active_art_count" => Some(ReadKeyId::ActiveArtCount),
        "art_speed_deficit" => Some(ReadKeyId::ArtSpeedDeficit),
        "qi_max_bonus_pct" => Some(ReadKeyId::QiMaxBonusPct),
        "incomplete_sets" => Some(ReadKeyId::IncompleteSets),
        "untaught_variant" => Some(ReadKeyId::UntaughtVariant),
        _ => None,
    }
}

/// Returns `true` if `s` is a recognised filter key.
#[must_use]
pub fn is_filter_key(s: &str) -> bool {
    matches!(
        s,
        "tags"
            | "not_tags"
            | "not_art_id"
            | "is_crit"
            | "dtype"
            | "element"
            | "kind"
            | "status"
            | "art_id"
            | "source"
            | "group"
    )
}

/// Returns `true` if `s` applies to `TempMod` filters.
#[must_use]
pub fn is_temp_mod_filter_key(s: &str) -> bool {
    matches!(s, "dtype" | "element" | "tags" | "kind")
}

/// Returns `true` if `s` applies to `NextCostEntry` filters (`pack_common.hpp:664`).
#[must_use]
pub fn is_next_cost_filter_key(s: &str) -> bool {
    matches!(s, "group" | "tags" | "element" | "dtype" | "art_id")
}

/// Compiles a raw readable string into [`ReadDef`] (`build_compiler.hpp:415-678`).
pub fn compile_raw_read(k: &Constants, key: &str) -> Result<ReadDef, String> {
    let mut out = ReadDef::default();
    if key == "time" {
        out.side = 2;
        out.key = ReadKeyId::Time;
        return Ok(out);
    }
    if let Some(param) = key.strip_prefix("event.") {
        out.side = 2;
        out.key = ReadKeyId::Event;
        out.event_field =
            parse_event_field(param).ok_or_else(|| format!("unknown event readable: {key}"))?;
        return Ok(out);
    }
    if let Some(tag_s) = key.strip_prefix("tag.") {
        out.side = 2;
        out.key = ReadKeyId::Tag;
        out.tag_id = k.intern_tag(tag_s);
        return Ok(out);
    }
    if let Some(cyc_s) = key.strip_prefix("cycle.") {
        let n = parse_strict_int(cyc_s)
            .filter(|&v| v >= 1)
            .ok_or_else(|| format!("read {key}: cycle.<n> needs a whole n of at least 1"))?;
        out.side = 2;
        out.key = ReadKeyId::Cycle;
        out.window_ms = n;
        return Ok(out);
    }
    let (side_sv, rest) = key
        .split_once('.')
        .ok_or_else(|| format!("unknown readable {key}"))?;
    out.side = match side_sv {
        "own" => 0,
        "foe" => 1,
        _ => return Err(format!("unknown readable {key}")),
    };
    if let Some(rk) = parse_simple_side_read(rest) {
        out.key = rk;
        return Ok(out);
    }
    if let Some(p) = rest.strip_prefix("tech_layer.") {
        out.key = ReadKeyId::TechLayer;
        out.str_hash = fnv1a_64_nz(p);
    } else if let Some(p) = rest.strip_prefix("layer.") {
        out.key = ReadKeyId::Layer;
        out.layer_idx = parse_layer_idx(p).ok_or_else(|| format!("read {key}: unknown layer"))?;
    } else if let Some(p) = rest.strip_prefix("has_tag.") {
        if p.is_empty() {
            return Err(format!("read {key}: missing tag"));
        }
        out.key = ReadKeyId::HasTag;
        out.tag_id = k.intern_tag(p);
    } else if let Some(p) = rest.strip_prefix("life.") {
        if p.is_empty() {
            return Err(format!("read {key}: missing life key"));
        }
        out.key = ReadKeyId::Life;
        out.life_key = life_key_hash(p);
    } else if rest == "overcap_res" {
        out.key = ReadKeyId::OvercapRes;
        out.dt = -1;
    } else if let Some(p) = rest.strip_prefix("overcap_res.") {
        out.key = ReadKeyId::OvercapRes;
        if p.is_empty() || p == "all" {
            out.dt = -1;
        } else {
            let mut dt = index_of_name(&k.dt_names, p);
            if dt < 0 {
                let el = index_of_name(&k.el_names, p);
                if el >= 0 && (el as usize) < MAXEL {
                    dt = k.elem_dt[el as usize];
                }
            }
            if dt < 0 {
                return Err(format!("read {key}: unknown dtype/element"));
            }
            out.dt = dt;
        }
    } else if let Some(p) = rest
        .strip_prefix("buff.")
        .or_else(|| rest.strip_prefix("stack."))
    {
        let el = if p.is_empty() {
            -1
        } else {
            index_of_name(&k.el_names, p)
        };
        if el < 0 {
            return Err(format!("read {key}: unknown element"));
        }
        out.key = ReadKeyId::Buff;
        out.el = el;
    } else if let Some(p) = rest.strip_prefix("debuff.") {
        let el = if p.is_empty() {
            -1
        } else {
            index_of_name(&k.el_names, p)
        };
        if el < 0 {
            return Err(format!("read {key}: unknown element"));
        }
        out.key = ReadKeyId::Debuff;
        out.el = el;
    } else if let Some(p) = rest.strip_prefix("status.") {
        let sid = index_of_status(k, p);
        if sid < 0 {
            return Err(format!("read {key}: unknown status"));
        }
        out.key = ReadKeyId::Status;
        out.sid = sid;
    } else if let Some(p) = rest.strip_prefix("counter.") {
        out.key = ReadKeyId::Counter;
        out.str_hash = fnv1a_64_nz(p);
        out.own_counter_idx = -1;
    } else if let Some(p) = rest.strip_prefix("state.") {
        out.key = ReadKeyId::State;
        out.str_hash = fnv1a_64_nz(p);
    } else if let Some(p) = rest.strip_prefix("since.") {
        out.key = ReadKeyId::Since;
        out.str_hash = fnv1a_64_nz(p);
    } else if let Some(p) = rest.strip_prefix("step.") {
        out.key = ReadKeyId::Step;
        out.str_hash = fnv1a_64_nz(p);
    } else if let Some(tail) = rest.strip_prefix("lost_last.") {
        let (what_sv, sec_sv) = tail
            .split_once('.')
            .ok_or_else(|| format!("read {key}: lost_last.<hp|qi>.<seconds>"))?;
        let secs = parse_strict_double(sec_sv)
            .ok_or_else(|| format!("read {key}: lost_last.<hp|qi>.<seconds>"))?;
        if what_sv != "hp" && what_sv != "qi" {
            return Err(format!("read {key}: lost_last.<hp|qi>.<seconds>"));
        }
        out.key = ReadKeyId::LostLast;
        out.lost_last_hp = what_sv == "hp";
        out.window_ms = gmath::ms(secs);
    } else if let Some(p) = rest.strip_prefix("counter_hours.") {
        out.key = ReadKeyId::CounterHours;
        out.str_hash = fnv1a_64_nz(p);
        out.own_counter_idx = -1;
    } else if let Some(p) = rest.strip_prefix("counter_this_hour.") {
        out.key = ReadKeyId::CounterThisHour;
        out.str_hash = fnv1a_64_nz(p);
        out.own_counter_idx = -1;
    } else if let Some(tail) = rest.strip_prefix("fired_within.") {
        let parts: Vec<&str> = tail.split('.').collect();
        if parts.len() < 2 {
            return Err(format!(
                "read {key}: fired_within.<seconds>.<all|tag|group|art>[.<value>]"
            ));
        }
        let secs =
            parse_strict_double(parts[0]).ok_or_else(|| format!("read {key}: bad seconds"))?;
        let param = if parts.len() > 2 {
            parts[2..].join(".")
        } else {
            String::new()
        };
        out.key = ReadKeyId::FiredWithin;
        out.window_ms = gmath::ms(secs);
        match parts[1] {
            "all" => out.what = FiredWithinWhat::All,
            "tag" => {
                out.what = FiredWithinWhat::Tag;
                out.tag_id = k.intern_tag(&param);
            }
            "group" => {
                out.what = FiredWithinWhat::Group;
                out.str_hash = fnv1a_64_nz(&param);
            }
            "art" => {
                out.what = FiredWithinWhat::Art;
                out.str_hash = fnv1a_64_nz(&param);
            }
            _ => {
                return Err(format!(
                    "read {key}: fired_within.<seconds>.<all|tag|group|art>[.<value>]"
                ));
            }
        }
    } else {
        return Err(format!("unknown readable {key}"));
    }
    Ok(out)
}
