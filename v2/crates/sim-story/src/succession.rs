//! Continue-mode heir succession rules matching v1 `KarmicRules` & `session_succession.gd`.
//!
//! Enforces Karma affordability & spend (`[0, 1, 3, 6, 10]`), eligible heir filtering
//! (kin, disciple, `dao_lu`; never beasts, dead actors, killer, or arbitrary NPCs),
//! `50%` estate tax + realm purse caps (`[200, 1200, 10000, 80000, 300000]`),
//! heirloom (`3`) & misc (`5`) item caps with breakthrough/planted/tier exclusions,
//! and conserved excess tax transfer via `MoneyLedger`.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_world::ties::families::children_of;

/// Default Karma cost indexed by heir `realm_index` (`karmic_rules.gd:182`).
pub const DEFAULT_HEIR_KARMA_COSTS: [i64; 5] = [0, 1, 3, 6, 10];
/// Default estate tax rate (`0.50`, `session_succession.gd:1451`).
pub const DEFAULT_ESTATE_TAX_RATE: f64 = 0.50;
/// Default heir purse cap indexed by heir `realm_index` (`session_succession.gd:1452`).
pub const DEFAULT_HEIR_PURSE_CAPS: [f64; 5] = [200.0, 1_200.0, 10_000.0, 80_000.0, 300_000.0];
/// Maximum heirloom items transferred (`session_succession.gd:1453`).
pub const DEFAULT_HEIRLOOM_MAX: usize = 3;
/// Maximum misc items transferred (`session_succession.gd:1454`).
pub const DEFAULT_MISC_ITEM_CAP: usize = 5;

/// Returns the Karma cost to continue as an heir of `realm_index`.
#[must_use]
pub fn heir_karma_cost(realm_index: i64) -> i64 {
    DEFAULT_HEIR_KARMA_COSTS[realm_index.clamp(0, 4) as usize]
}

/// Returns the purse cap for an heir of `realm_index`.
#[must_use]
pub fn heir_purse_cap(realm_index: i64) -> f64 {
    DEFAULT_HEIR_PURSE_CAPS[realm_index.clamp(0, 4) as usize]
}

/// Returns `true` when `candidate` is an eligible living heir of `dead_id`
/// (child, parent/sibling kin, disciple/`su_do`, or `dao_lu`/spouse; never beast, dead, self, or killer).
#[must_use]
pub fn is_eligible_heir(
    db: &WorldDb,
    dead_id: PersonId,
    candidate: PersonId,
    known_killer: Option<PersonId>,
) -> bool {
    if candidate == dead_id || known_killer == Some(candidate) {
        return false;
    }
    let Some(cand) = db.people.get(candidate) else {
        return false;
    };
    if !cand.alive || cand.is_beast {
        return false;
    }
    let dead_str = dead_id.to_string();
    let cand_str = candidate.to_string();
    if children_of(db, dead_id).contains(&candidate) {
        return true;
    }
    if cand.parent_id.as_deref() == Some(dead_str.as_str())
        || cand.master_id.as_deref() == Some(dead_str.as_str())
    {
        return true;
    }
    if let Some(dead) = db.people.get(dead_id) {
        if dead.spouse_id.as_deref() == Some(cand_str.as_str())
            || cand.spouse_id.as_deref() == Some(dead_str.as_str())
        {
            return true;
        }
        if dead
            .parent_id
            .as_deref()
            .is_some_and(|dp| !dp.is_empty() && cand.parent_id.as_deref() == Some(dp))
        {
            return true;
        }
        if dead.parent_id.as_deref() == Some(cand_str.as_str()) {
            return true;
        }
    }
    if let Some(tid) = db.tie_by_pair(dead_id, candidate)
        && let Some(tie) = db.ties.get(tid)
        && let Some(pin) = tie.pin.as_ref().and_then(Value::as_object)
    {
        for k in ["kin", "su_do", "dao_lu"] {
            if let Some(v) = pin.get(k)
                && !matches!(v, Value::Bool(false) | Value::Null)
            {
                return true;
            }
        }
    }
    false
}

/// Lists all eligible living heirs of `dead_id` sorted deterministically (children/dao_lu/disciples).
#[must_use]
pub fn list_eligible_heirs(
    db: &WorldDb,
    dead_id: PersonId,
    known_killer: Option<PersonId>,
) -> Vec<PersonId> {
    let mut cands: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| is_eligible_heir(db, dead_id, pid, known_killer))
        .collect();
    let dead_kids = children_of(db, dead_id);
    cands.sort_by(|&a, &b| {
        let a_kid = dead_kids.contains(&a);
        let b_kid = dead_kids.contains(&b);
        b_kid
            .cmp(&a_kid)
            .then_with(|| {
                let a_age = db.people.get(a).map_or(0.0, |p| p.age);
                let b_age = db.people.get(b).map_or(0.0, |p| p.age);
                b_age.total_cmp(&a_age)
            })
            .then_with(|| a.cmp_numeric(b))
    });
    cands
}

/// Outcome of planning and settling a Continue-mode heir estate.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EstateSettlement {
    pub heirlooms_moved: usize,
    pub misc_moved: usize,
    pub heir_purse_received: f64,
    pub taxed_to_sink: f64,
    pub excluded_count: usize,
}

/// Settles the dead predecessor's purse (50% estate tax + realm purse cap, excess routed cleanly
/// to a conserved stash account via `MoneyLedger`) and transfers up to `3` heirlooms + `5` misc items.
pub fn settle_heir_estate(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
) -> EstateSettlement {
    let mut out = EstateSettlement::default();
    let heir_realm = db.people.get(new_pid).map_or(0, |p| p.realm_index);
    let old_str = old_pid.to_string();
    let new_str = new_pid.to_string();

    // 1. Item partitioning with v1 exclusions and 3/5 caps.
    let item_ids: Vec<ItemId> = db.items_by_owner(&old_str).to_vec();
    let mut heirlooms: Vec<(i64, f64, ItemId)> = Vec::new();
    let mut misc: Vec<(i64, f64, ItemId)> = Vec::new();
    for iid in item_ids {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.bound.unwrap_or(false) {
            out.excluded_count += 1;
            continue;
        }
        let kind = it.kind.as_deref().unwrap_or("");
        let tpl = it.template_id.as_deref().unwrap_or("");
        let is_bt = matches!(kind, "pill" | "talisman")
            && (tpl.contains("breakthrough") || tpl.contains("truc_co") || tpl.contains("ket_dan"));
        let is_planted = kind == "herb"
            && it
                .extras
                .get("plot")
                .and_then(Value::as_i64)
                .is_some_and(|p| p >= 0);
        let tier_too_high =
            matches!(kind, "cong_phap" | "manual") && it.tier.unwrap_or(0) > heir_realm + 1;
        if is_bt || is_planted || tier_too_high {
            out.excluded_count += 1;
            continue;
        }
        let is_heirloom = matches!(kind, "artifact" | "phu_bao" | "treasure")
            || it.authored_scripted.unwrap_or(false)
            || it.extras.contains_key("named_id");
        let score = (it.rarity.unwrap_or(1), it.value.unwrap_or(0.0), iid);
        if is_heirloom {
            heirlooms.push(score);
        } else {
            misc.push(score);
        }
    }
    heirlooms.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| b.1.total_cmp(&a.1)));
    misc.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| b.1.total_cmp(&a.1)));

    for (_, _, iid) in heirlooms.into_iter().take(DEFAULT_HEIRLOOM_MAX) {
        if db.set_item_owner(iid, Some(new_str.clone())).is_ok() {
            out.heirlooms_moved += 1;
        }
    }
    for (_, _, iid) in misc.into_iter().take(DEFAULT_MISC_ITEM_CAP) {
        if db.set_item_owner(iid, Some(new_str.clone())).is_ok() {
            out.misc_moved += 1;
        }
    }

    // 2. Estate tax (50%) + realm purse cap (excess routed to conserved `estate_tax` stash).
    let old_holder = if db.ledger.player_id() == Some(old_pid) {
        Holder::Player
    } else {
        Holder::Npc(old_pid)
    };
    let heir_holder = Holder::Npc(new_pid);
    let purse_dead = db.ledger.balance(&old_holder).max(0.0);
    if purse_dead > 0.0 {
        let after_tax = (purse_dead * (1.0 - DEFAULT_ESTATE_TAX_RATE))
            .floor()
            .max(0.0);
        let cap = heir_purse_cap(heir_realm);
        let heir_share = after_tax.min(cap).min(purse_dead);
        let tax_excess = (purse_dead - heir_share).max(0.0);
        if heir_share > 0.0
            && let Ok(paid) = db.ledger.transfer(
                &old_holder,
                &heir_holder,
                heir_share,
                &MoneyCause::Moved("estate_inheritance".to_owned()),
            )
        {
            out.heir_purse_received = paid;
        }
        if tax_excess > 0.0 {
            let sink = Holder::Stash(MarketKey("estate_tax".to_owned()));
            if let Ok(taxed) = db.ledger.transfer(
                &old_holder,
                &sink,
                tax_excess,
                &MoneyCause::Moved("estate_tax".to_owned()),
            ) {
                out.taxed_to_sink = taxed;
            }
        }
    }

    // 3. Mark predecessor as `prior_player` and clear `is_player`.
    if let Some(old) = db.people.get_mut(old_pid) {
        old.is_player = false;
        old.extras.insert("prior_player".to_owned(), json!(true));
    }

    // 4. Reset per-life progression counters on the newly active heir.
    if let Some(heir) = db.people.get_mut(new_pid) {
        heir.is_player = true;
        heir.extras.shift_remove("breakthrough_ages");
        heir.extras.shift_remove("hoa_than_root_tier");
        heir.extras.shift_remove("player_milestones");
    }

    out
}

/// Transfers predecessor abode (grade - 1, min 1) onto `new_pid` when `new_pid` has a lower grade.
pub fn inherit_abode(db: &mut WorldDb, old_pid: PersonId, new_pid: PersonId) -> i64 {
    let (prev_grade, prev_slot, prev_home) = db.people.get(old_pid).map_or((0, None, None), |p| {
        (
            p.abode_grade.unwrap_or(0),
            p.abode_slot.clone(),
            p.home_id.clone(),
        )
    });
    if prev_grade <= 0 {
        return 0;
    }
    let inherited = (prev_grade - 1).max(1);
    if let Some(heir) = db.people.get_mut(new_pid)
        && heir.abode_grade.unwrap_or(0) < inherited
    {
        heir.abode_grade = Some(inherited);
        heir.abode_slot = prev_slot;
        if heir.home_id.is_none() {
            heir.home_id = prev_home;
        }
    }
    inherited
}
