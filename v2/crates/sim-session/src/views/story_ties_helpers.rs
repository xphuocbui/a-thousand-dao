//! Giang Ho relationship tie enrichment, met acquaintances, adoptable candidates, and
//! soft-tie eviction helpers split from `views/story.rs` (`<= 780` LOC, Audit 8 wire parity).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::TieRowDto;
use sim_api::view_story::{AdoptableCandidateDto, MetAcquaintanceDto, NextEvictDto};
use sim_core::{PersonId, PlaceId};
use sim_data::{DataVal, GameData, PersonRecord, TieRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_world::sects::members::disciple_errand_params;
use sim_world::ties::TiesConfig;

use super::super::{
    is_pin_entry_active, is_place_visible, place_name, resolve_portrait_path_with_data, sect_name,
};

/// Canonical pin display priority shared by `RelationshipsView` and `CharacterView` (`RC24-027`).
pub(crate) const PIN_PRIORITY: &[&str] = &[
    "dao_lu",
    "spouse",
    "su_do",
    "ket_nghia",
    "kin",
    "companion",
    "patron",
    "sworn",
];

/// Resolves the highest-priority active pin kind on `tie` deterministically.
#[must_use]
pub(crate) fn resolve_active_pin(tie: &TieRecord) -> Option<String> {
    tie.pin.as_ref().and_then(Value::as_object).and_then(|m| {
        for &key in PIN_PRIORITY {
            if m.get(key).is_some_and(is_pin_entry_active) {
                return Some(key.to_owned());
            }
        }
        let mut rem: Vec<&String> = m
            .iter()
            .filter(|(_, v)| is_pin_entry_active(v))
            .map(|(k, _)| k)
            .collect();
        rem.sort();
        rem.first().map(|k| (*k).clone())
    })
}

/// Blends player-facing `attitude` (when either endpoint is the player), active pin weight,
/// directional feud weight, and signed soft tie strength into `[-100.0, 100.0]` (`RC24-027`,
/// `RC-039`, `RC-W2C-04`).
#[must_use]
pub(crate) fn compute_blended_tie_affinity(
    tcfg: &TiesConfig,
    tie: &TieRecord,
    subject_pid: PersonId,
    subject_id: &str,
    subject: Option<&PersonRecord>,
    other: Option<&PersonRecord>,
    abs_season: i64,
) -> f64 {
    let soft_strength =
        (sim_world::ties::soft_s(tcfg, tie, subject_pid, abs_season) as f64) / 100.0;
    let soft_kind = tie
        .soft
        .as_ref()
        .and_then(|s| s.get("kind"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let soft_signed = if matches!(soft_kind, "enmity" | "rival") {
        -soft_strength
    } else {
        soft_strength
    };
    let mut best_pin = 0.0_f64;
    if let Some(pin_map) = tie.pin.as_ref().and_then(Value::as_object) {
        for (k, v) in pin_map {
            if !is_pin_entry_active(v) {
                continue;
            }
            let w = match k.as_str() {
                "dao_lu" | "spouse" => tcfg.pin_dao_lu,
                "ket_nghia" | "sworn" => tcfg.pin_ket_nghia,
                "kin" => tcfg.pin_kin,
                "su_do" => tcfg.pin_su_do,
                "companion" => tcfg.pin_companion,
                _ => 0.0,
            };
            best_pin = best_pin.max(w);
        }
    }
    let feud_term = tie
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(subject_id))
        .map_or(0.0, |entry| {
            entry
                .get("intensity")
                .and_then(Value::as_f64)
                .filter(|&v| v.is_finite() && v > 0.0)
                .map_or(tcfg.feud_weight, |v| {
                    -(v.clamp(tcfg.feud_weight.abs(), 100.0))
                })
        });
    let player_facing_att = if subject.is_some_and(|p| p.is_player) {
        read_attitude_f64(other.and_then(|p| p.attitude.as_ref()))
    } else if other.is_some_and(|p| p.is_player) {
        read_attitude_f64(subject.and_then(|p| p.attitude.as_ref()))
    } else {
        None
    }
    .unwrap_or(0.0)
    .clamp(-100.0, 100.0);
    (player_facing_att + best_pin + feud_term + soft_signed).clamp(-100.0, 100.0)
}

/// Hydrates [`TiesConfig`] from `gd.npc_relationships` (`RC05-P1-51`).
#[must_use]
pub(crate) fn ties_config_from_gd(gd: Option<&GameData>) -> TiesConfig {
    let mut cfg = TiesConfig::default();
    let Some(data) = gd else {
        return cfg;
    };
    let c = &data.npc_relationships.config;
    let f = |k: &str, d: f64| c.get(k).and_then(DataVal::as_f64).unwrap_or(d);
    let i = |k: &str, d: i64| c.get(k).and_then(DataVal::as_i64).unwrap_or(d);
    let sub_f = |sec: &str, k: &str, d: f64| {
        c.get(sec)
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let sub_i = |sec: &str, k: &str, d: i64| {
        c.get(sec)
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_i64)
            .unwrap_or(d)
    };
    cfg.pin_kin = sub_f("pin", "kin", cfg.pin_kin);
    cfg.pin_su_do = sub_f("pin", "su_do", cfg.pin_su_do);
    cfg.pin_ket_nghia = sub_f("pin", "ket_nghia", cfg.pin_ket_nghia);
    cfg.pin_dao_lu = sub_f("pin", "dao_lu", cfg.pin_dao_lu);
    cfg.pin_companion = sub_f("pin", "companion", cfg.pin_companion);
    cfg.feud_weight = f("feud", cfg.feud_weight);
    cfg.soft_friend = sub_f("soft", "friend", cfg.soft_friend);
    cfg.soft_rival = sub_f("soft", "rival", cfg.soft_rival);
    cfg.soft_enmity = sub_f("soft", "enmity", cfg.soft_enmity);
    cfg.debt_debtor = sub_f("debt", "debtor", cfg.debt_debtor);
    cfg.debt_creditor = sub_f("debt", "creditor", cfg.debt_creditor);
    cfg.rate_friend = sub_i("rate", "friend", cfg.rate_friend);
    cfg.rate_rival = sub_i("rate", "rival", cfg.rate_rival);
    cfg.rate_enmity = sub_i("rate", "enmity", cfg.rate_enmity);
    cfg.rate_debt = sub_i("rate", "debt", cfg.rate_debt);
    cfg.cap_ordinary = i("cap_ordinary", cfg.cap_ordinary as i64).max(1) as usize;
    cfg.cap_notable = i("cap_notable", cfg.cap_notable as i64).max(1) as usize;
    cfg.soft_reserve_ordinary =
        sub_i("soft_reserve", "ordinary", cfg.soft_reserve_ordinary as i64).max(0) as usize;
    cfg.soft_reserve_notable =
        sub_i("soft_reserve", "notable", cfg.soft_reserve_notable as i64).max(0) as usize;
    cfg.met_notable_max = i("met_notable_max", cfg.met_notable_max as i64).max(0) as usize;
    cfg.feud_threshold = i("feud_threshold", cfg.feud_threshold);
    cfg.inherit_feud_max = i("inherit_feud_max", cfg.inherit_feud_max as i64).max(0) as usize;
    cfg.inherit_enmity = i("inherit_enmity", cfg.inherit_enmity);
    cfg.inherit_debt = f("inherit_debt", cfg.inherit_debt);
    cfg.mourner_max = i("mourner_max", cfg.mourner_max as i64).max(0) as usize;
    cfg.master_cult_pct = f("master_cult_pct", cfg.master_cult_pct);
    cfg.daolu_cult_pct = f("daolu_cult_pct", cfg.daolu_cult_pct);
    cfg.hook_slice_k = i("hook_slice_k", cfg.hook_slice_k as i64).max(1) as usize;
    cfg.rival_gap = f("rival_gap", cfg.rival_gap);
    cfg.rival_power_ratio = f("rival_power_ratio", cfg.rival_power_ratio);
    cfg.delta_betrayal_enmity = sub_i("delta", "betrayal_enmity", cfg.delta_betrayal_enmity);
    cfg.delta_repay_friend = sub_i("delta", "repay_friend", cfg.delta_repay_friend);
    cfg.delta_close_fight_rival = sub_i("delta", "close_fight_rival", cfg.delta_close_fight_rival);
    cfg
}

fn read_attitude_f64(att: Option<&Value>) -> Option<f64> {
    let v = att?;
    v.as_f64()
        .or_else(|| v.as_i64().map(|n| n as f64))
        .or_else(|| {
            v.get("value")
                .and_then(|inner| inner.as_f64().or_else(|| inner.as_i64().map(|n| n as f64)))
        })
        .filter(|n| n.is_finite())
}

fn read_attitude_i32(att: Option<&Value>) -> Option<i32> {
    read_attitude_f64(att).map(|f| f.round() as i32)
}

fn place_region_id<'a>(db: &'a WorldDb, place_id: Option<&str>) -> Option<&'a str> {
    let lid = parse_prefixed_id::<PlaceId>("l", place_id?.trim())?;
    db.places
        .get(lid)
        .and_then(|pl| pl.region_id.as_deref())
        .filter(|s| !s.is_empty())
}

/// Returns `true` when `tie.outside_cap` marks `subject_id` as exempt from the soft tie cap.
#[must_use]
pub(super) fn is_tie_outside_cap_for(tie: &TieRecord, subject_id: &str) -> bool {
    match tie.outside_cap.as_ref() {
        Some(Value::Bool(b)) => *b,
        Some(Value::String(s)) => s == subject_id,
        Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(subject_id)),
        Some(Value::Object(m)) => m.get(subject_id).and_then(Value::as_bool) == Some(true),
        _ => false,
    }
}

/// Per-tie Giang Ho social metadata (Audit 8 wire parity).
pub(super) struct TieGiangHoMeta {
    pub direction: Option<String>,
    pub inherited: Option<bool>,
    pub cause: Option<String>,
    pub place_id: Option<String>,
    pub place_name: Option<String>,
    pub daolu_cult_pct: Option<f64>,
    pub can_protect: Option<bool>,
    pub protector_active: Option<bool>,
    pub travel_guard_active: Option<bool>,
    pub in_player_region: Option<bool>,
    pub vendetta_cooldown_left: Option<i32>,
    pub alarm_protected: Option<bool>,
    pub errand_eligible: Option<bool>,
    pub errand_cost_lt: Option<f64>,
    pub errand_cooldown_left: Option<i32>,
    pub can_call_help: Option<bool>,
    pub favour_owed: Option<bool>,
    pub help_cooldown_left: Option<i32>,
    pub p_help: Option<f64>,
}

/// Input bundle for [`compute_tie_giang_ho`].
pub(super) struct TieGiangHoInput<'a> {
    pub(super) tie: &'a TieRecord,
    pub(super) subject_id: &'a str,
    pub(super) subject: Option<&'a PersonRecord>,
    pub(super) other_id: &'a str,
    pub(super) other: Option<&'a PersonRecord>,
    pub(super) category: &'a str,
    pub(super) pinned: bool,
    pub(super) is_disciple: bool,
    pub(super) colocated: bool,
    pub(super) self_feud: Option<&'a Value>,
    pub(super) tcfg: &'a TiesConfig,
    pub(super) abs_season: i64,
    pub(super) db: &'a WorldDb,
    pub(super) gd: Option<&'a GameData>,
}

/// Computes authoritative Giang Ho social fields for one relationship tie.
#[must_use]
pub(super) fn compute_tie_giang_ho(input: &TieGiangHoInput<'_>) -> TieGiangHoMeta {
    let TieGiangHoInput {
        tie,
        subject_id,
        subject,
        other_id,
        other,
        category,
        pinned,
        is_disciple,
        colocated,
        self_feud,
        tcfg,
        abs_season,
        db,
        gd,
    } = *input;
    let other_feud = tie
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(other_id));
    let direction = if self_feud.is_some() || other_feud.is_some() {
        Some(
            match (self_feud.is_some(), other_feud.is_some()) {
                (true, true) => "mutual",
                (true, false) => "outbound",
                (false, true) => "inbound",
                (false, false) => "mutual",
            }
            .to_owned(),
        )
    } else if let Some(d) = tie.soft.as_ref().and_then(|s| s.get("dir")) {
        let a_s = d.get(subject_id).and_then(Value::as_f64).unwrap_or(0.0);
        let b_s = d.get(other_id).and_then(Value::as_f64).unwrap_or(0.0);
        Some(
            if a_s > 0.0 && b_s > 0.0 {
                "mutual"
            } else if a_s > 0.0 {
                "outbound"
            } else if b_s > 0.0 {
                "inbound"
            } else {
                "mutual"
            }
            .to_owned(),
        )
    } else if pinned {
        Some("mutual".to_owned())
    } else {
        None
    };

    let inherited = self_feud
        .or(other_feud)
        .and_then(|f| {
            f.get("inherited")
                .and_then(Value::as_bool)
                .or_else(|| f.get("generation").and_then(Value::as_i64).map(|g| g > 0))
        })
        .or_else(|| tie.extras.get("inherited").and_then(Value::as_bool));

    let cause = self_feud
        .or(other_feud)
        .and_then(|f| f.get("cause"))
        .or_else(|| tie.soft.as_ref().and_then(|s| s.get("cause")))
        .or_else(|| tie.debt.as_ref().and_then(|d| d.get("cause")))
        .or_else(|| tie.extras.get("cause"))
        .and_then(|v| {
            v.as_str()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    v.get("label")
                        .or_else(|| v.get("kind"))
                        .or_else(|| v.get("reason"))
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
        });

    let other_loc = other
        .and_then(|p| p.location_id.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let place_id = other_loc.map(str::to_owned);
    let p_name = place_name(db, other_loc);

    let subj_region = place_region_id(db, subject.and_then(|p| p.location_id.as_deref()));
    let other_region = place_region_id(db, other_loc);
    let in_player_region =
        Some(colocated || (subj_region.is_some() && subj_region == other_region));

    let is_alive_human = other.is_some_and(|p| p.alive && !p.is_beast);
    let has_any_feud = self_feud.is_some() || other_feud.is_some();
    let daolu_cult_pct = (category == "dao_lu" && is_alive_human).then_some(tcfg.daolu_cult_pct);

    let can_protect = is_alive_human
        && !has_any_feud
        && matches!(category, "master" | "dao_lu" | "sworn" | "family")
        && other
            .zip(subject)
            .is_some_and(|(op, sp)| op.realm_index >= sp.realm_index);
    let protector_active = subject
        .is_some_and(|sp| sp.extras.get("protector_id").and_then(Value::as_str) == Some(other_id))
        || tie.extras.get("protector_active").and_then(Value::as_bool) == Some(true)
        || (can_protect && colocated && category == "master");
    let active_comps = subject_id
        .parse::<PersonId>()
        .ok()
        .map(|spid| crate::ticker::helpers::vendetta_escort::active_companions(db, spid))
        .unwrap_or_default();
    let other_is_active_comp = other_id
        .parse::<PersonId>()
        .ok()
        .is_some_and(|opid| active_comps.contains(&opid));
    let travel_guard_active = other_is_active_comp
        || subject.is_some_and(|sp| {
            sp.extras.get("travel_guard_id").and_then(Value::as_str) == Some(other_id)
        })
        || tie
            .extras
            .get("travel_guard_active")
            .and_then(Value::as_bool)
            == Some(true)
        || (category == "companion" && is_alive_human && !has_any_feud && colocated);

    let vendetta_cd_key = format!("flag:{subject_id}|vendetta_cd_{other_id}");
    let subject_feud_cd = subject
        .and_then(|sp| sp.interaction_flags.as_ref())
        .and_then(|f| f.get("feud_ambush_cooldown_until"))
        .and_then(Value::as_i64)
        .map(|until| (until - abs_season).max(0) as i32);
    let flag_feud_cd = db
        .event_store
        .get_flag(&vendetta_cd_key)
        .and_then(|rec| rec.expires_season)
        .map(|exp| (exp - abs_season).max(0) as i32);
    let vendetta_cooldown_left = has_any_feud
        .then(|| subject_feud_cd.unwrap_or(0).max(flag_feud_cd.unwrap_or(0)))
        .or(flag_feud_cd);
    let alarm_protected = has_any_feud.then(|| {
        tie.extras.get("alarm_protected").and_then(Value::as_bool) == Some(true)
            || subject.is_some_and(|sp| {
                sp.location_id.as_deref().is_some_and(|loc| {
                    crate::ticker::helpers::vendetta_escort::has_alarm_array(db, loc, sp)
                })
            })
    });

    let errand_cooldown_left = is_disciple.then(|| {
        other
            .and_then(|p| p.extras.get("errand_seasons_left"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0) as i32
    });
    let errand_eligible =
        is_disciple.then(|| is_alive_human && errand_cooldown_left.unwrap_or(0) == 0);
    let errand_cost_lt = if is_disciple {
        let d_realm = other.map_or(0, |p| p.realm_index);
        let cost = gd.map_or_else(
            || [40.0, 120.0, 400.0, 1200.0, 3200.0][d_realm.clamp(0, 4) as usize],
            |data| disciple_errand_params(data, d_realm, "gather").0,
        );
        Some(cost)
    } else {
        None
    };

    let is_sworn = tie
        .pin
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|pin| pin.get("ket_nghia"))
        .is_some_and(is_pin_entry_active);
    let favour_owed_flag = tie.favour.as_ref().and_then(Value::as_str) == Some(subject_id)
        || tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|pin| pin.get("favour"))
            .and_then(Value::as_str)
            == Some(subject_id)
        || tie.extras.get("favour").and_then(Value::as_str) == Some(subject_id);
    let help_cd_key = format!("flag:{subject_id}|sworn_help_cd_{other_id}");
    let help_cd = db
        .event_store
        .get_flag(&help_cd_key)
        .and_then(|rec| rec.expires_season)
        .map_or(0, |exp| (exp - abs_season).max(0) as i32);
    let can_call_help =
        is_sworn.then_some(is_alive_human && !has_any_feud && !favour_owed_flag && help_cd == 0);
    let p_help = is_sworn.then(|| {
        let att =
            f64::from(read_attitude_i32(other.and_then(|p| p.attitude.as_ref())).unwrap_or(20));
        (0.55 + att * 0.004).clamp(0.15, 0.95)
    });

    TieGiangHoMeta {
        direction,
        inherited,
        cause,
        place_id,
        place_name: p_name,
        daolu_cult_pct,
        can_protect: Some(can_protect),
        protector_active: Some(protector_active),
        travel_guard_active: Some(travel_guard_active),
        in_player_region,
        vendetta_cooldown_left,
        alarm_protected,
        errand_eligible,
        errand_cost_lt,
        errand_cooldown_left,
        can_call_help,
        favour_owed: Some(favour_owed_flag),
        help_cooldown_left: is_sworn.then_some(help_cd),
        p_help,
    }
}

/// Computes the weakest evictable soft tie for `RelationshipsView::next_evict`.
#[must_use]
pub(super) fn compute_next_evict(
    ties: &[TieRowDto],
    outside_cap_ids: &BTreeSet<String>,
) -> Option<NextEvictDto> {
    let weakest = ties
        .iter()
        .filter(|t| !t.pinned && t.feud_score <= 0.0 && !outside_cap_ids.contains(&t.tie_id))
        .min_by(|a, b| {
            a.affinity
                .abs()
                .total_cmp(&b.affinity.abs())
                .then_with(|| a.tie_id.cmp(&b.tie_id))
        })?;
    let score = weakest.affinity.abs().max(weakest.debt_strength);
    let band = if score >= 67.0 {
        "deep"
    } else if score >= 34.0 {
        "firm"
    } else {
        "faint"
    };
    Some(NextEvictDto {
        partner_id: Some(weakest.target_id.clone()),
        partner: weakest.target_name.clone(),
        kind: weakest.label.clone(),
        band: band.to_owned(),
    })
}

/// Collects real `Met, no tie` acquaintances for `subject` (excluding self and tied partners).
#[must_use]
pub(super) fn collect_met_acquaintances(
    subject_id: &str,
    subject: Option<&PersonRecord>,
    tied_ids: &BTreeSet<String>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Vec<MetAcquaintanceDto> {
    let mut candidate_ids: BTreeSet<String> = BTreeSet::new();
    if let Some(sp) = subject {
        for v in &sp.met_list {
            if let Some(id) = v
                .as_str()
                .or_else(|| v.get("id").and_then(Value::as_str))
                .or_else(|| v.get("person_id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                candidate_ids.insert(id.to_owned());
            }
        }
        if sp.is_player || sp.id == session.player_id {
            for (pid, p) in db.people.iter() {
                if !p.is_beast && p.met_player == Some(true) {
                    candidate_ids.insert(pid.to_string());
                }
            }
        }
    }
    let is_obs = session.playthrough_mode == "observer" || session.player_id.is_empty();
    let mut out = Vec::new();
    for cid in candidate_ids {
        if cid == subject_id || tied_ids.contains(&cid) {
            continue;
        }
        let Some(pid) = cid.parse::<PersonId>().ok() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        let visible_loc = p.location_id.as_deref().filter(|loc| {
            is_obs
                || parse_prefixed_id::<PlaceId>("l", loc)
                    .and_then(|lid| db.places.get(lid))
                    .is_some_and(|pl| is_place_visible(pl, Some(session), db, false))
        });
        out.push(MetAcquaintanceDto {
            id: cid,
            name: crate::views::display_person_name(p),
            realm_index: p.realm_index as i32,
            alive: p.alive,
            age: Some(p.age),
            sect_id: p.sect_id.clone().filter(|s| !s.is_empty()),
            sect_name: sect_name(db, p.sect_id.as_deref()),
            location_id: visible_loc.map(str::to_owned),
            place_name: place_name(db, visible_loc),
            attitude: read_attitude_i32(p.attitude.as_ref()),
            sex: p.gender.clone(),
            portrait_path: resolve_portrait_path_with_data(p, db, gd),
        });
    }
    out.sort_by(|a, b| {
        b.alive
            .cmp(&a.alive)
            .then_with(|| b.realm_index.cmp(&a.realm_index))
            .then_with(|| a.id.cmp(&b.id))
    });
    out.truncate(128);
    out
}

/// Collects living disciples eligible for `adopt_disciple_as_child` (`actions/sects.rs:569`).
#[must_use]
pub(super) fn collect_adoptable_candidates(
    subject_id: &str,
    pid: PersonId,
    db: &WorldDb,
) -> Vec<AdoptableCandidateDto> {
    let mut out = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let other_id = if tie.a == subject_id { &tie.b } else { &tie.a };
        let Some(oid) = other_id.parse::<PersonId>().ok() else {
            continue;
        };
        let Some(other) = db.people.get(oid) else {
            continue;
        };
        if !other.alive || other.is_beast || other.parent_id.as_deref() == Some(subject_id) {
            continue;
        }
        let pin_obj = tie.pin.as_ref().and_then(Value::as_object);
        let is_disciple = other.master_id.as_deref() == Some(subject_id)
            || pin_obj
                .is_some_and(|pin| pin.get("su_do").and_then(Value::as_str) == Some(subject_id));
        if !is_disciple {
            continue;
        }
        let has_conflict = pin_obj.is_some_and(|pin| {
            ["dao_lu", "ket_nghia", "kin"]
                .iter()
                .any(|k| pin.get(*k).is_some_and(is_pin_entry_active))
        });
        if has_conflict {
            continue;
        }
        out.push(AdoptableCandidateDto {
            id: other_id.clone(),
            name: crate::views::display_person_name(other),
            realm_index: other.realm_index as i32,
            age: Some(other.age),
            attitude: read_attitude_i32(other.attitude.as_ref()),
            is_disciple: true,
        });
    }
    out.sort_by(|a, b| {
        b.realm_index
            .cmp(&a.realm_index)
            .then_with(|| a.id.cmp(&b.id))
    });
    out
}
