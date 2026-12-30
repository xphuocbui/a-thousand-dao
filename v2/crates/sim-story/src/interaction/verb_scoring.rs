//! Shared acceptance scoring, Formula F7 trait alignment, zero-slot-burn trade check,
//! realm-scaled sworn-sibling aid cap, and loan/flag inspection helpers (`T-065`).

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{
    DataVal, GameData, InteractionVerbDef, NpcInteractionsDef, PersonRecord, TieRecord,
};
use sim_state::WorldDb;

use crate::interaction::service::has_active_pin_key;
use crate::interaction::verb_loans::{
    actor_has_any_overdue_loan, has_open_loan_between, has_overdue_loan_between,
};
use crate::interaction::verb_manuals::holder_for;

/// Default realm-scaled stipend table from `assets/data/economy.json["money"]["stipend"]`.
const DEFAULT_STIPEND_BY_REALM: [f64; 5] = [3.0, 20.0, 50.0, 325.0, 2500.0];

/// Returns `true` for verbs that never burn or block on the seasonal social slot limit
/// (`repay` + zero-slot-burn `trade`/`barter`, `T-065`).
#[must_use]
pub(crate) fn is_zero_slot_burn_verb(cid: &str, vdef: &InteractionVerbDef) -> bool {
    vdef.bypass_season_limit || matches!(cid, "trade" | "barter")
}

/// Returns the per-person seasonal social interaction cap from `npc_interactions.json` knobs
/// (`RC-W5AR2-04`).
#[must_use]
pub(crate) fn max_interactions_per_season(interactions: &NpcInteractionsDef) -> u64 {
    interactions
        .knobs
        .get("interactions_per_person_per_season")
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(1) as u64
}

/// Returns `true` when `tie` carries any active blood feud (bool, active map entry, or soft feud)
/// (`RC-W5AR2-02`).
#[must_use]
pub(crate) fn tie_has_any_feud(tie: &TieRecord) -> bool {
    let feud_active = tie.feud.as_ref().is_some_and(|fv| match fv {
        Value::Bool(b) => *b,
        Value::Object(m) => m
            .values()
            .any(|v| !matches!(v, Value::Bool(false) | Value::Null)),
        _ => false,
    });
    feud_active
        || tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("feud")
}

/// Computes realm-scaled sworn-sibling aid cap from `economy.money.stipend[sibling_realm]`
/// matching v1 `ties.gd::call_sworn_sibling_help` (`T-065`).
#[must_use]
pub fn sworn_help_realm_stipend(gd: Option<&GameData>, sibling_realm: i64) -> f64 {
    let idx = sibling_realm.max(0) as usize;
    let pick_from = |d: &GameData| {
        d.economy
            .sections
            .get("money")
            .and_then(|m| m.get("stipend"))
            .and_then(DataVal::as_list)
            .and_then(|list| {
                (!list.is_empty())
                    .then(|| list[idx.min(list.len().saturating_sub(1))].as_f64())
                    .flatten()
            })
    };
    gd.and_then(pick_from)
        .or_else(|| {
            crate::data_cache::get_cached_story_data()
                .as_deref()
                .and_then(|c| pick_from(&c.facts.rules))
        })
        .unwrap_or(DEFAULT_STIPEND_BY_REALM[idx.min(DEFAULT_STIPEND_BY_REALM.len() - 1)])
        .max(1.0)
}

/// Formula F7 trait alignment result (`tam_ma_raw`, `cost_mult`).
#[derive(Debug, Clone, Copy)]
pub(crate) struct F7TraitAlignment {
    pub(crate) tam_ma_raw: f64,
    pub(crate) cost_mult: f64,
}

/// Evaluates Formula F7 trait alignment for `actor` executing a verb with `tags`.
#[must_use]
pub(crate) fn eval_f7_trait_alignment(
    gd: Option<&GameData>,
    actor: &PersonRecord,
    tags: &[String],
    f7_used_before: f64,
    interactions: &NpcInteractionsDef,
) -> F7TraitAlignment {
    let neutral = F7TraitAlignment {
        tam_ma_raw: 0.0,
        cost_mult: 1.0,
    };
    if tags.is_empty() {
        return neutral;
    }
    let cached = gd
        .is_none()
        .then(crate::data_cache::get_cached_story_data)
        .flatten();
    let traits_tbl = gd
        .map(|d| &d.traits)
        .or_else(|| cached.as_deref().map(|c| &c.facts.rules.traits));
    let Some(traits_tbl) = traits_tbl else {
        return neutral;
    };
    let mut n_with = 0_usize;
    let mut n_against = 0_usize;
    for tid in crate::story_facts::held_trait_ids(actor) {
        let Some(tmap) = traits_tbl.get_by_key(&tid).and_then(|td| td.tags.as_map()) else {
            continue;
        };
        let mut p_t = 1.0_f64;
        let mut neg = false;
        for g in tags {
            if let Some(w) = tmap.get(g).and_then(DataVal::as_f64) {
                if w <= 0.0 {
                    neg = true;
                    break;
                }
                p_t *= w;
            }
        }
        if neg || p_t < 0.99 {
            n_against += 1;
        } else if p_t > 1.01 {
            n_with += 1;
        }
    }
    let knob = |k: &str, d: f64| {
        interactions
            .knobs
            .get(&k.to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let tam_ma_raw = if n_against > 0 {
        (knob("f7_tm_a", 2.0) * (n_against as f64))
            .min((knob("f7_tm_cap", 6.0) - f7_used_before).max(0.0))
    } else {
        0.0
    };
    let discount = knob("f7_in_char_discount", 0.10).clamp(0.0, 0.95);
    let max_tr = knob("f7_in_char_max_traits", 2.0).max(0.0).round() as usize;
    let exp = n_with.min(max_tr) as i32;
    let cost_mult = if exp > 0 {
        sim_core::gmath::pow(1.0 - discount, f64::from(exp))
    } else {
        1.0
    };
    F7TraitAlignment {
        tam_ma_raw,
        cost_mult,
    }
}

/// Inputs for pure acceptance score computation shared by execution & UI preview.
pub(crate) struct AcceptScoreInput<'a> {
    pub(crate) db: &'a WorldDb,
    pub(crate) gd: Option<&'a GameData>,
    pub(crate) interactions: &'a NpcInteractionsDef,
    pub(crate) actor_id: PersonId,
    pub(crate) npc_id: PersonId,
    pub(crate) actor: &'a PersonRecord,
    pub(crate) npc: &'a PersonRecord,
    pub(crate) vdef: &'a InteractionVerbDef,
    pub(crate) cid: &'a str,
    pub(crate) sub_kind: &'a str,
    pub(crate) cur_att: i64,
    pub(crate) bond_ties: &'a [String],
    pub(crate) abs_season: i64,
}

/// Computes `(accept_score, is_never)` matching v1 `interaction_rules.gd:184-262`.
#[must_use]
pub(crate) fn compute_accept_score(inp: &AcceptScoreInput<'_>) -> (f64, bool) {
    let vdef = inp.vdef;
    if vdef.always_accept {
        return (100.0, false);
    }
    let k_num = |key: &str, d: f64| {
        inp.interactions
            .knobs
            .get(key)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let base_bv = if !inp.sub_kind.is_empty() {
        vdef.sub_b_v_map
            .get(inp.sub_kind)
            .copied()
            .unwrap_or(vdef.b_v + vdef.sub_b_v)
    } else {
        vdef.b_v + vdef.sub_b_v
    };
    let mi_luc = inp
        .actor
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("mi_luc"))
        .unwrap_or(50.0);
    let delta_r = (inp.npc.realm_index - inp.actor.realm_index).abs() as f64;
    let sect_standing = inp.npc.parsed_sect_id().map_or(0.0, |sid| {
        let key = sim_world::sects::members::standing_key(sid, inp.actor_id);
        inp.db.standing.get(&key).map_or(0.0, |r| r.standing)
    });
    let flag_sum: f64 = vdef
        .flag_mods
        .iter()
        .filter_map(|(fk, mv)| {
            let active = if fk == "dao_lu_tie" {
                inp.bond_ties.iter().any(|t| t == "dao_lu")
            } else if fk == "owes_loan" {
                has_open_loan_between(inp.db, inp.actor_id, inp.npc_id)
            } else if fk == "owes_loan_overdue" {
                has_overdue_loan_between(inp.db, inp.actor_id, inp.npc_id)
            } else {
                inp.npc
                    .interaction_flags
                    .as_ref()
                    .and_then(|m| m.get(fk))
                    .is_some_and(|v| match v {
                        Value::Bool(b) => *b,
                        Value::Number(n) if fk == "clan_invoked" => {
                            n.as_i64().is_some_and(|exp| exp > inp.abs_season)
                        }
                        Value::Object(obj) => {
                            let active_val =
                                obj.get("value").and_then(Value::as_bool).unwrap_or(true);
                            let not_expired = obj
                                .get("expires_season")
                                .and_then(Value::as_i64)
                                .is_none_or(|exp| exp < 0 || exp > inp.abs_season);
                            active_val && not_expired
                        }
                        Value::Null => false,
                        _ => true,
                    })
                    || crate::events::conditions::has_flag_active(
                        inp.db,
                        &inp.actor_id.to_string(),
                        &format!("{fk}_{}", inp.npc_id),
                        inp.abs_season,
                    )
            };
            active.then(|| mv.as_f64().unwrap_or(0.0))
        })
        .sum();
    let npc_traits = crate::story_facts::held_trait_ids(inp.npc);
    let (tr_term, never_pen, is_never) = if !vdef.tags.is_empty() && !npc_traits.is_empty() {
        let mut m = 1.0_f64;
        let mut is_never = false;
        let cached = inp
            .gd
            .is_none()
            .then(crate::data_cache::get_cached_story_data)
            .flatten();
        let traits_tbl = inp
            .gd
            .map(|d| &d.traits)
            .or_else(|| cached.as_deref().map(|c| &c.facts.rules.traits));
        if let Some(traits_tbl) = traits_tbl {
            for tid in &npc_traits {
                let Some(tmap) = traits_tbl.get_by_key(tid).and_then(|td| td.tags.as_map()) else {
                    continue;
                };
                for g in &vdef.tags {
                    if let Some(wv) = tmap.get(g).and_then(DataVal::as_f64) {
                        if wv <= 0.0 {
                            is_never = true;
                            break;
                        }
                        m *= wv;
                    }
                }
                if is_never {
                    break;
                }
            }
        }
        let m_eff = if is_never { 0.1 } else { m.clamp(0.1, 5.0) };
        let tr = sim_core::gmath::roundf(
            k_num("k_tr", 10.0) * (sim_core::gmath::ln(m_eff) / core::f64::consts::LN_2),
        );
        let never = if is_never {
            k_num("never_trait_penalty", -100.0)
        } else {
            0.0
        };
        (tr, never, is_never)
    } else {
        (0.0, 0.0, false)
    };
    let overdue_pen = if actor_has_any_overdue_loan(inp.db, inp.actor_id)
        && matches!(inp.cid, "help" | "loan" | "trade_curio" | "wager")
    {
        -k_num("loan_overdue", 30.0).abs()
    } else {
        0.0
    };
    (
        base_bv
            + k_num("k_att", 1.0) * (inp.cur_att as f64)
            + k_num("k_pr", 0.25) * (mi_luc - 50.0)
            + vdef.g_v * delta_r
            + k_num("k_st", 0.2) * sect_standing
            + tr_term
            + never_pen
            + overdue_pen
            + flag_sum,
        is_never,
    )
}

/// Read-only preview of sworn-sibling help eligibility and expected realm-scaled LT aid.
pub(crate) fn preview_sworn_help(
    db: &WorldDb,
    gd: &GameData,
    actor_id: PersonId,
    npc_id: PersonId,
    npc: &PersonRecord,
    abs_season: i64,
) -> (bool, Option<&'static str>, Option<f64>) {
    let actor_str = actor_id.to_string();
    let tie = db
        .tie_by_pair(actor_id, npc_id)
        .and_then(|t| db.ties.get(t));
    let is_sworn = tie
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| has_active_pin_key(pin, "ket_nghia"));
    let has_feud = tie.is_some_and(tie_has_any_feud);
    if !is_sworn || has_feud {
        return (false, Some("not_ket_nghia"), None);
    }
    let cap = sworn_help_realm_stipend(Some(gd), npc.realm_index);
    let avail = db.ledger.balance(&holder_for(db, npc_id)).max(0.0);
    let expected = cap.min((avail * 0.25).floor().max(0.0));
    let favour_owed = tie.is_some_and(|t| {
        t.favour.as_ref().and_then(Value::as_str) == Some(actor_str.as_str())
            || t.pin
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|pin| pin.get("favour"))
                .and_then(Value::as_str)
                == Some(actor_str.as_str())
            || t.extras.get("favour").and_then(Value::as_str) == Some(actor_str.as_str())
    });
    if favour_owed {
        return (false, Some("favour_owed"), Some(expected));
    }
    let cd_key = format!("flag:{actor_id}|sworn_help_cd_{npc_id}");
    if db
        .event_store
        .get_flag(&cd_key)
        .is_some_and(|r| r.expires_season.is_some_and(|exp| exp > abs_season))
    {
        return (false, Some("sworn_help_on_cooldown"), Some(expected));
    }
    (true, None, Some(expected))
}
