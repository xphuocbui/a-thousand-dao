//! Structured Way capstone `closes` restriction helpers for `sim-session` (`T-007`).

use serde_json::Value;
use sim_api::Reply;
use sim_core::{PersonId, PlaceId, RegionId, SectId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::dao::way_closes::{
    WayCloseRestrictions, apply_heart_demon_floor, is_righteous_sect_alignment,
    way_close_restrictions_for_game_data, way_close_restrictions_for_state,
};
use sim_rules::items::{EquipConfig, can_equip_in_slot};
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::economy::market_of_region;

use crate::actions::{ActionCtx, ack, err};
use crate::views::dao::way_state_from_person;

/// Resolves structured Way capstone `closes` restrictions for `person` (`T-007`).
#[must_use]
pub(crate) fn person_way_close_restrictions(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    way_catalog: Option<&DaoWayCatalog>,
) -> WayCloseRestrictions {
    let Some(gd) = gd else {
        return WayCloseRestrictions::default();
    };
    let state = way_state_from_person(person, db);
    if let Some(wc) = way_catalog {
        way_close_restrictions_for_state(gd, wc, &state)
    } else {
        way_close_restrictions_for_game_data(gd, &state)
    }
}

/// Convenience wrapper resolving `WayCloseRestrictions` for `pid` from `ActionCtx` (`T-007`).
#[must_use]
pub(crate) fn ctx_way_close_restrictions(
    pid: PersonId,
    ctx: &ActionCtx<'_>,
) -> WayCloseRestrictions {
    ctx.db
        .people
        .get(pid)
        .map(|p| person_way_close_restrictions(p, ctx.db, ctx.game_data, ctx.way_catalog))
        .unwrap_or_default()
}

/// Returns `true` when `cur` can be reduced by negative `delta` under `restr`.
#[must_use]
pub(crate) fn can_reduce_tam_ma_with_closes(
    cur: f64,
    delta: f64,
    restr: &WayCloseRestrictions,
) -> bool {
    if delta >= 0.0 || restr.heart_demon_no_meditate {
        return false;
    }
    let floor = if restr.heart_demon_floor.is_finite() && restr.heart_demon_floor > 0.0 {
        restr.heart_demon_floor
    } else {
        0.0
    };
    cur > floor + 1e-9
}

/// Applies `delta` to `cur` while enforcing `heart_demon_no_meditate` and `heart_demon_floor` (`RC-W6AR1-05`).
#[must_use]
pub(crate) fn apply_tam_ma_reduction_with_closes(
    cur: f64,
    delta: f64,
    restr: &WayCloseRestrictions,
) -> f64 {
    if delta < 0.0 {
        if restr.heart_demon_no_meditate {
            return cur;
        }
        return apply_heart_demon_floor((cur + delta).max(0.0), restr.heart_demon_floor);
    }
    (cur + delta).max(0.0)
}

/// Applies `heart_demon_no_meditate` and `heart_demon_floor` during heart-demon meditation (`T-007`).
pub(crate) fn finish_meditate_heart_demon(
    pid: PersonId,
    before: f64,
    drop: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let restr = ctx_way_close_restrictions(pid, ctx);
    if restr.heart_demon_no_meditate {
        let src = restr
            .heart_demon_no_meditate_source
            .as_deref()
            .unwrap_or("Way vow");
        return err(
            "way_close_forbidden",
            format!("{src} forbids quieting your heart demon through meditation."),
        );
    }
    if restr.heart_demon_floor > 0.0 && before <= restr.heart_demon_floor + 1e-9 {
        let src = restr
            .heart_demon_floor_source
            .as_deref()
            .unwrap_or("Way vow");
        return err(
            "way_close_forbidden",
            format!(
                "{src} holds your heart demon at or above {:.0}.",
                restr.heart_demon_floor
            ),
        );
    }
    let next_tm = apply_heart_demon_floor((before - drop).max(0.0), restr.heart_demon_floor);
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let prev = p.tam_ma;
    p.tam_ma = next_tm;
    ack(
        "meditate_heart_demon",
        format!("tam_ma {prev:.1} -> {:.1}", p.tam_ma),
    )
}

/// Blocks bond-forming NPC interaction verbs when `no_bonds` is active (`RC-W6AR1-05`).
#[must_use]
pub(crate) fn check_no_bonds_interaction(
    pid: PersonId,
    verb: &str,
    ctx: &ActionCtx<'_>,
) -> Option<Reply> {
    let v = verb.trim().to_ascii_lowercase();
    if !matches!(
        v.as_str(),
        "dao_lu" | "brotherhood" | "sworn" | "disciple" | "take_disciple" | "companion"
    ) {
        return None;
    }
    let restr = ctx_way_close_restrictions(pid, ctx);
    if restr.no_bonds {
        let src = restr.no_bonds_source.as_deref().unwrap_or("Way vow");
        return Some(err(
            "way_close_forbidden",
            format!("{src} forbids forming personal bonds."),
        ));
    }
    None
}

/// Blocks trade/service with a righteous sect when `no_righteous_sect_trade` is active (`RC-W6AR1-05`).
pub(crate) fn check_righteous_sect_trade_for_sect(
    pid: PersonId,
    sid: SectId,
    ctx: &ActionCtx<'_>,
) -> Result<(), Box<Reply>> {
    let restr = ctx_way_close_restrictions(pid, ctx);
    if restr.no_righteous_sect_trade
        && ctx
            .db
            .sects
            .get(sid)
            .is_some_and(|s| is_righteous_sect_alignment(s.alignment.as_deref()))
    {
        let src = restr
            .no_righteous_sect_trade_source
            .as_deref()
            .unwrap_or("Way vow");
        return Err(Box::new(err(
            "way_close_forbidden",
            format!("{src} forbids trading with righteous sects."),
        )));
    }
    Ok(())
}

/// Resolves the controlling sect of `place_id` (place holder -> place sect -> region market ->
/// region holder) and blocks trade if righteous under `no_righteous_sect_trade` (`RC-W6AR1-05`).
pub(crate) fn check_righteous_sect_trade_for_place(
    pid: PersonId,
    place_id: &str,
    ctx: &ActionCtx<'_>,
) -> Result<(), Box<Reply>> {
    let Some(lid) = parse_prefixed_id::<PlaceId>("l", place_id) else {
        return Ok(());
    };
    let Some(pl) = ctx.db.places.get(lid) else {
        return Ok(());
    };
    let mut ctrl_sid = pl
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or(pl.sect_id.as_deref())
        .unwrap_or("")
        .to_owned();
    if ctrl_sid.is_empty()
        && let Some(rid) = pl.region_id.as_deref().filter(|s| !s.is_empty())
    {
        if !ctx.db.markets.is_empty() {
            let mid = market_of_region(ctx.db, rid);
            if let Some(m) = (!mid.is_empty())
                .then(|| ctx.db.markets.get(&mid))
                .flatten()
                && let Some(msid) = m.fields.get("sect_id").and_then(Value::as_str)
                && !msid.is_empty()
            {
                ctrl_sid = msid.to_owned();
            }
        }
        if ctrl_sid.is_empty()
            && let Some(rh) = rid
                .parse::<RegionId>()
                .ok()
                .and_then(|id| ctx.db.regions.get(id))
                .and_then(|r| r.holder.as_ref()?.as_str())
        {
            ctrl_sid = rh.to_owned();
        }
    }
    if let Ok(sid) = ctrl_sid.parse::<SectId>() {
        return check_righteous_sect_trade_for_sect(pid, sid, ctx);
    }
    Ok(())
}

/// Combined presence + righteous-sect trade gate for `economy.rs` market/pavilion endpoints (`RC-W6AR1-05`).
pub(crate) fn check_market_access(
    pid: PersonId,
    place_id: &str,
    at_place: bool,
    kind: u8,
    ctx: &ActionCtx<'_>,
) -> Result<(), Box<Reply>> {
    if !at_place {
        let msg = match kind {
            1 => "You must be at this market to buy from its showcase.",
            2 => "You must be at the Pavilion Desk here to pawn an item.",
            _ => "You must be at this market to trade.",
        };
        return Err(Box::new(err("not_at_market", msg)));
    }
    check_righteous_sect_trade_for_place(pid, place_id, ctx)
}

/// Blocks laying ground formations when `no_ground_formations` is active (`RC-W6AR1-02`).
pub(crate) fn check_no_ground_formations_lay(
    pid: PersonId,
    ctx: &ActionCtx<'_>,
) -> Result<(), Box<Reply>> {
    if ctx_way_close_restrictions(pid, ctx).no_ground_formations {
        return Err(Box::new(err(
            "way_close_forbidden",
            "Your Way's vow forbids laying ground formations (carried formations remain active).",
        )));
    }
    Ok(())
}

/// Enforces `no_artifact_equip`, `no_weapon_equip`, and `single_artifact_no_armour` during
/// `equip_item_array_with_sheet` (`RC-W6AR1-06`).
pub(crate) fn check_artifact_equip_closes(
    person: &PersonRecord,
    item: &ItemRecord,
    target_slot: &str,
    replacing_existing: bool,
    equipped_count: usize,
    eq_cfg: Option<&EquipConfig>,
    gd: Option<&GameData>,
) -> Result<(), (&'static str, String)> {
    let Some(gd) = gd else {
        return Ok(());
    };
    let state = way_state_from_person(person, &WorldDb::new());
    let restr = way_close_restrictions_for_game_data(gd, &state);
    if !restr.no_artifact_equip && !restr.no_weapon_equip && !restr.single_artifact_no_armour {
        return Ok(());
    }
    if restr.no_artifact_equip {
        return Err((
            "way_close_forbidden",
            "Your Way's vow forbids equipping any artifact.".to_owned(),
        ));
    }
    let fallback_cfg;
    let cfg = match eq_cfg {
        Some(c) => c,
        None => {
            fallback_cfg = EquipConfig::from_game_data(gd);
            &fallback_cfg
        }
    };
    let is_weapon = target_slot == "weapon"
        || can_equip_in_slot(item, "weapon", cfg)
        || item.kind.as_deref() == Some("weapon");
    if restr.no_weapon_equip && is_weapon {
        return Err((
            "way_close_forbidden",
            "Your Way's vow forbids equipping weapon artifacts.".to_owned(),
        ));
    }
    if restr.single_artifact_no_armour {
        let is_armour = target_slot == "armour"
            || can_equip_in_slot(item, "armour", cfg)
            || item.kind.as_deref() == Some("armour");
        if is_armour {
            return Err((
                "way_close_forbidden",
                "Your Way's vow forbids equipping armour artifacts.".to_owned(),
            ));
        }
        let next_count = if replacing_existing {
            equipped_count
        } else {
            equipped_count + 1
        };
        if next_count > 1 {
            return Err((
                "way_close_forbidden",
                "Your Way's vow allows at most one equipped artifact.".to_owned(),
            ));
        }
    }
    Ok(())
}

/// Returns `true` when `person` has `vow` active in foreseen non-ranking/non-arena `prep_choices.thien_vows`.
#[must_use]
pub(crate) fn person_has_active_thien_vow(
    person: &PersonRecord,
    situation: &str,
    for_ranking: bool,
    pure_arena: bool,
    vow: &str,
) -> bool {
    if for_ranking || pure_arena || situation != "foreseen" {
        return false;
    }
    let fp = person.extras.get("fight_prep").and_then(Value::as_object);
    let suppress = fp
        .and_then(|m| m.get("exclude_dao_prep"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || person
            .extras
            .get("exclude_dao_prep")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    if suppress {
        return false;
    }
    let non_empty_obj = |v: &Value| v.as_object().is_some_and(|m| !m.is_empty());
    let raw_pc = fp
        .and_then(|m| m.get("prep_choices"))
        .filter(|v| non_empty_obj(v))
        .or_else(|| {
            person
                .extras
                .get("prep_choices")
                .filter(|v| non_empty_obj(v))
        })
        .or_else(|| {
            person
                .prep_choice_presets
                .as_ref()
                .filter(|v| non_empty_obj(v))
        })
        .or_else(|| {
            person
                .extras
                .get("prep_choice_presets")
                .filter(|v| non_empty_obj(v))
        });
    raw_pc
        .and_then(|v| v.get("thien_vows"))
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|x| x.as_str() == Some(vow)))
}

/// Returns `true` when foreseen `no_pills` vow blocks combat belt pill injection (`RC-W6AR1-04`).
#[must_use]
pub(crate) fn belt_pills_vow_blocked(
    person: &PersonRecord,
    is_blind: bool,
    for_ranking: bool,
) -> bool {
    person_has_active_thien_vow(
        person,
        if is_blind { "blind" } else { "foreseen" },
        for_ranking,
        false,
        "no_pills",
    )
}
