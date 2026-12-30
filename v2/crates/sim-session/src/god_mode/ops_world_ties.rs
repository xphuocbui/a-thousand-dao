//! `edit_tie` divine operation with explicit refusal causes and faithful `amount` persistence
//! extracted from `god_mode/ops_world.rs` (`<= 780` LOC, `T-075`).

use serde_json::{Map, Value, json};
use sim_core::PersonId;
use sim_data::PersonRecord;
use sim_state::WorldDb;
use sim_world::ties::ties_ops::{SoftWrite, dao_lu_of, master_of, set_feud_at, write_soft};
use sim_world::ties::{add_pinned, end_record, has_pin};

use crate::SimHost;

use super::{
    GodModeArgs, VALID_TIE_KINDS, abs_season, display, log_divine_event, parse_living_person,
};

const CELIBATE_ELDER_RANKS: &[&str] = &[
    "tong_chu",
    "truong_lao",
    "thai_thuong",
    "pho_tong",
    "pho_tong_chu",
    "retired_head",
    "khach_khanh",
];

fn entry_matches_id(v: &Value, id_s: &str) -> bool {
    v.as_str() == Some(id_s)
        || v.get("with").and_then(Value::as_str) == Some(id_s)
        || v.get("id").and_then(Value::as_str) == Some(id_s)
        || v.get("master_id").and_then(Value::as_str) == Some(id_s)
        || v.get("other_id").and_then(Value::as_str) == Some(id_s)
}

fn read_season_i64(v: &Value) -> Option<i64> {
    v.as_i64()
        .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
}

fn has_celibacy_vow(db: &WorldDb, p: &PersonRecord) -> bool {
    if matches!(
        p.marital_status.as_deref(),
        Some("vowed" | "vowed_widow" | "solitary")
    ) {
        return true;
    }
    if p.romance_open == Some(true) {
        return false;
    }
    if let Some(sid) = p.parsed_sect_id()
        && let Some(sect) = db.sects.get(sid)
    {
        let pol = sect
            .marriage_policy
            .as_ref()
            .and_then(Value::as_str)
            .unwrap_or("open");
        if pol.eq_ignore_ascii_case("celibate_strict") {
            return true;
        }
        if pol.eq_ignore_ascii_case("celibate_elders")
            && [p.authored_rank.as_deref(), p.sect_rank.as_deref()]
                .into_iter()
                .flatten()
                .any(|rk| CELIBATE_ELDER_RANKS.contains(&rk.to_ascii_lowercase().as_str()))
        {
            return true;
        }
    }
    p.traits.iter().any(|t| {
        matches!(
            t.as_str(),
            Some("vowed" | "vowed_widow" | "solitary" | "celibate_strict" | "celibate_elders")
        )
    })
}

fn is_parent_child(pa: &PersonRecord, pb: &PersonRecord, a_s: &str, b_s: &str) -> bool {
    pa.parent_id.as_deref() == Some(b_s)
        || pa.co_parent_id.as_deref() == Some(b_s)
        || pb.parent_id.as_deref() == Some(a_s)
        || pb.co_parent_id.as_deref() == Some(a_s)
}

fn validate_pinned_tie(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    kind: &str,
    s_abs: i64,
) -> Result<(), (&'static str, String)> {
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return Err(("unknown_person", "Target cultivator not found.".to_owned()));
    };
    let a_s = a.to_string();
    let b_s = b.to_string();
    let has_past_kn = |p: &PersonRecord, other: &str| {
        p.extras
            .get("past_ket_nghia")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| entry_matches_id(v, other)))
    };
    let has_past_spouse =
        |p: &PersonRecord, other: &str| p.past_spouses.iter().any(|v| entry_matches_id(v, other));
    let has_past_sd =
        |p: &PersonRecord, other: &str| p.past_su_do.iter().any(|v| entry_matches_id(v, other));

    match kind {
        "dao_lu" => {
            if has_pin(db, a, b, "dao_lu") {
                return Ok(());
            }
            if pa.age < 18.0 || pb.age < 18.0 {
                return Err((
                    "underage",
                    format!(
                        "Dao Companion requires both cultivators to be at least 18 ({} is {:.0}y, {} is {:.0}y).",
                        pa.name, pa.age, pb.name, pb.age
                    ),
                ));
            }
            for (who_id, who_rec, other_s) in [(a, pa, b_s.as_str()), (b, pb, a_s.as_str())] {
                if dao_lu_of(db, who_id).is_some_and(|sp| sp.to_string() != other_s)
                    || who_rec.spouse_id.as_deref().is_some_and(|sp| {
                        !sp.is_empty()
                            && sp != other_s
                            && sp
                                .parse::<PersonId>()
                                .ok()
                                .and_then(|id| db.people.get(id))
                                .is_some_and(|r| r.alive)
                    })
                {
                    return Err((
                        "already_married",
                        format!("{} already has a living Dao Companion.", who_rec.name),
                    ));
                }
                if has_celibacy_vow(db, who_rec) {
                    return Err((
                        "celibacy_vow",
                        format!("{} is bound by a celibacy or solitary vow.", who_rec.name),
                    ));
                }
                let m1 = who_rec
                    .extras
                    .get("mourning_until")
                    .and_then(read_season_i64)
                    .unwrap_or(-1);
                let m2 = who_rec
                    .extras
                    .get("mourning_cd_until")
                    .and_then(read_season_i64)
                    .unwrap_or(-1);
                if m1.max(m2) > s_abs {
                    return Err((
                        "mourning_cooldown",
                        format!("{} is still observing a mourning cooldown.", who_rec.name),
                    ));
                }
            }
            if has_pin(db, a, b, "ket_nghia") || has_past_kn(pa, &b_s) || has_past_kn(pb, &a_s) {
                return Err((
                    "tie_blocked",
                    "Dao Companion is mutually exclusive with a current or past Sworn Sibling bond."
                        .to_owned(),
                ));
            }
            if has_pin(db, a, b, "kin") || is_parent_child(pa, pb, &a_s, &b_s) {
                return Err((
                    "tie_blocked",
                    "Dao Companion is blocked by a kinship relationship.".to_owned(),
                ));
            }
            if has_pin(db, a, b, "su_do") || has_past_sd(pa, &b_s) || has_past_sd(pb, &a_s) {
                return Err((
                    "tie_blocked",
                    "Dao Companion is blocked by a current or past Master-Disciple bond."
                        .to_owned(),
                ));
            }
            if has_past_spouse(pa, &b_s) || has_past_spouse(pb, &a_s) {
                return Err((
                    "tie_blocked",
                    "Former Dao Companions cannot be directly re-pinned without reconciliation."
                        .to_owned(),
                ));
            }
        }
        "ket_nghia" => {
            if has_pin(db, a, b, "dao_lu") || has_pin(db, a, b, "su_do") {
                return Err((
                    "tie_blocked",
                    "Sworn Sibling is mutually exclusive with Dao Companion or Master-Disciple."
                        .to_owned(),
                ));
            }
            if has_past_spouse(pa, &b_s)
                || has_past_spouse(pb, &a_s)
                || has_past_sd(pa, &b_s)
                || has_past_sd(pb, &a_s)
            {
                return Err((
                    "tie_blocked",
                    "Sworn Sibling is blocked by a past spouse or master-disciple bond.".to_owned(),
                ));
            }
        }
        "su_do" => {
            if has_pin(db, a, b, "dao_lu") || has_pin(db, a, b, "ket_nghia") {
                return Err((
                    "tie_blocked",
                    "Master-Disciple is mutually exclusive with Dao Companion or Sworn Sibling."
                        .to_owned(),
                ));
            }
            if master_of(db, b).is_some_and(|m| m != a) {
                return Err((
                    "already_has_master",
                    format!("{} already has another living master.", pb.name),
                ));
            }
            let reverse_su_do = db
                .tie_by_pair(a, b)
                .and_then(|tid| db.ties.get(tid))
                .and_then(|t| t.pin.as_ref()?.get("su_do")?.as_str())
                == Some(b_s.as_str());
            if reverse_su_do {
                return Err((
                    "tie_blocked",
                    format!("{} is already the master of {}.", pb.name, pa.name),
                ));
            }
            if has_past_spouse(pa, &b_s)
                || has_past_spouse(pb, &a_s)
                || has_past_sd(pa, &b_s)
                || has_past_sd(pb, &a_s)
            {
                return Err((
                    "tie_blocked",
                    "Master-Disciple is blocked by a past spouse or master-disciple taboo."
                        .to_owned(),
                ));
            }
        }
        _ => {}
    }
    Ok(())
}

/// Applies an exact soft-tie strength (`1..=100` units -> `100..=10_000` hundredths) on `(a, b)`,
/// allowing both raises and reductions rather than silently flooring (`T-075`).
fn stamp_exact_soft_strength(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    kind: &str,
    units: i64,
    s_abs: i64,
) {
    let Some(tid) = db.tie_by_pair(a, b) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let s_h = (units.clamp(1, 100)) * 100;
    if kind == "enmity" {
        let a_s = a.to_string();
        let mut soft = match rec.soft.take() {
            Some(Value::Object(m)) if m.get("kind").and_then(Value::as_str) == Some("enmity") => m,
            _ => {
                let mut m = Map::new();
                m.insert("kind".to_owned(), Value::String("enmity".to_owned()));
                m
            }
        };
        let mut dir = match soft.remove("dir") {
            Some(Value::Object(d)) => d,
            _ => Map::new(),
        };
        dir.insert(
            a_s,
            json!({"s": s_h, "set": s_abs, "cause": {"kind": "divine"}}),
        );
        soft.insert("dir".to_owned(), Value::Object(dir));
        rec.soft = Some(Value::Object(soft));
    } else {
        rec.soft = Some(json!({
            "kind": kind,
            "s": s_h,
            "set": s_abs,
            "cause": {"kind": "divine"},
        }));
    }
    db.upsert_tie(tid, rec);
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

pub(super) fn op_edit_tie(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let a = parse_living_person(host, args.target_id)?;
    let b = parse_living_person(host, args.secondary_id)?;
    if a == b {
        return Err((
            "same_person",
            "Cannot create a tie with oneself.".to_owned(),
        ));
    }
    let kind = args.text.map(str::trim).unwrap_or("");
    if !VALID_TIE_KINDS.contains(&kind) {
        return Err(("invalid_tie_kind", format!("Invalid tie_kind '{kind}'.")));
    }
    if let Some(raw) = args.amount
        && !raw.is_finite()
    {
        return Err(("invalid_amount", "Tie strength must be finite.".to_owned()));
    }
    let cfg = host.ticker_rt.ties_cfg.clone();
    let s_abs = abs_season(host);

    // Validate `amount` bounds explicitly per tie kind instead of silently clamping/ignoring (`T-075`, `RC-W4R4-03`).
    let pin_floor = |k: &str| match k {
        "dao_lu" => cfg.pin_dao_lu,
        "ket_nghia" => cfg.pin_ket_nghia,
        "su_do" => cfg.pin_su_do,
        _ => 0.0,
    };
    let base_feud = cfg.feud_weight.abs();
    let validated_units: Option<i64> = match (kind, args.amount) {
        ("clear", _) => None,
        ("friend", Some(raw)) => {
            if !(1.0..=100.0).contains(&raw) {
                return Err((
                    "amount_out_of_range",
                    format!("Tie strength for 'friend' must be within 1..=100 (got {raw})."),
                ));
            }
            Some(raw.round() as i64)
        }
        ("friend", None) => Some(3),
        ("rival" | "enmity", Some(raw)) => {
            if raw == 0.0 || raw.abs() > 100.0 {
                return Err((
                    "amount_out_of_range",
                    format!(
                        "Tie strength for '{kind}' must be within 1..=100 or -100..=-1 (got {raw})."
                    ),
                ));
            }
            Some(raw.abs().round() as i64)
        }
        ("rival" | "enmity", None) => Some(3),
        ("dao_lu" | "ket_nghia" | "su_do", Some(raw)) => {
            let min_w = pin_floor(kind);
            if raw < min_w || raw > 100.0 {
                return Err((
                    "amount_out_of_range",
                    format!(
                        "Bond affinity for '{kind}' must be within {min_w:.0}..=100 (got {raw})."
                    ),
                ));
            }
            Some(raw.round() as i64)
        }
        ("dao_lu" | "ket_nghia" | "su_do", None) => None,
        ("feud", Some(raw)) => {
            let mag = raw.abs();
            if raw == 0.0 || mag < base_feud || mag > 100.0 {
                return Err((
                    "amount_out_of_range",
                    format!(
                        "Feud intensity must be within {base_feud:.0}..=100 or -100..=-{base_feud:.0} (got {raw})."
                    ),
                ));
            }
            Some(mag.round() as i64)
        }
        ("feud", None) => None,
        _ => None,
    };

    // Rule 7: soft enmity checks active-feud conflict BEFORE mutating state; capacity & eviction
    // are enforced canonically by `write_soft` (honoring `soft_reserve` and `outside_cap`).
    if kind == "enmity"
        && let Some(tid) = host.db.tie_by_pair(a, b)
        && host
            .db
            .ties
            .get(tid)
            .and_then(|t| t.feud.as_ref()?.as_object())
            .is_some_and(|f| f.contains_key(&a.to_string()))
    {
        return Err((
            "feud_blocks_enmity",
            format!(
                "{a} already holds an active blood feud against {b}; clear the feud before setting soft enmity."
            ),
        ));
    }

    if matches!(kind, "dao_lu" | "ket_nghia" | "su_do") {
        validate_pinned_tie(&host.db, a, b, kind, s_abs)?;
    }

    match kind {
        "clear" => {
            if let Some(tid) = host.db.tie_by_pair(a, b) {
                end_record(&mut host.db, tid, "divine_clear", s_abs);
            }
        }
        "dao_lu" | "ket_nghia" | "su_do" => {
            if !add_pinned(&mut host.db, a, b, kind, s_abs) {
                return Err(("tie_blocked", format!("Tie '{kind}' could not be pinned.")));
            }
            if let Some(target_aff) = validated_units {
                let pin_w = match kind {
                    "dao_lu" => cfg.pin_dao_lu,
                    "ket_nghia" => cfg.pin_ket_nghia,
                    "su_do" => cfg.pin_su_do,
                    _ => 0.0,
                }
                .round() as i64;
                let extra = target_aff.saturating_sub(pin_w);
                if extra > 0 {
                    stamp_exact_soft_strength(&mut host.db, a, b, "friend", extra, s_abs);
                } else if let Some(tid) = host.db.tie_by_pair(a, b)
                    && let Some(mut rec) = host.db.ties.get(tid).cloned()
                {
                    rec.soft = None;
                    host.db.upsert_tie(tid, rec);
                }
            }
        }
        "feud" => {
            set_feud_at(
                &mut host.db,
                a,
                b,
                false,
                0,
                json!({"kind": "divine"}),
                s_abs,
            );
            if let Some(mag) = validated_units
                && let Some(tid) = host.db.tie_by_pair(a, b)
                && let Some(mut rec) = host.db.ties.get(tid).cloned()
            {
                if let Some(entry) = rec
                    .feud
                    .as_mut()
                    .and_then(Value::as_object_mut)
                    .and_then(|f| f.get_mut(&a.to_string()))
                    .and_then(Value::as_object_mut)
                {
                    entry.insert("intensity".to_owned(), json!(mag));
                }
                host.db.upsert_tie(tid, rec);
            }
        }
        soft => {
            let s_units = validated_units.unwrap_or(3).clamp(1, 100);
            write_soft(
                &cfg,
                &mut host.db,
                &SoftWrite {
                    holder: a,
                    other: b,
                    kind: soft.to_owned(),
                    delta_units: s_units,
                    season: s_abs,
                    outside_cap: false,
                    deed: true,
                    floor: true,
                    cause: json!({"kind": "divine"}),
                },
            );
            if host.db.tie_by_pair(a, b).is_none() {
                return Err(("no room", "no room".to_owned()));
            }
            stamp_exact_soft_strength(&mut host.db, a, b, soft, s_units, s_abs);
        }
    }

    let a_name = display::person_label(&host.db, a);
    let b_name = display::person_label(&host.db, b);
    let kind_lbl = display::tie_kind_label(kind, crate::views::Lang::of(&host.settings.locale));
    let summary = match validated_units {
        Some(u) => format!("Reshaped {kind_lbl} (strength {u}) between {a_name} and {b_name}."),
        None => format!("Reshaped {kind_lbl} between {a_name} and {b_name}."),
    };
    log_divine_event(
        host,
        "divine_edit_tie",
        vec![a.to_string(), b.to_string()],
        format!("Divine decree reshaped {kind_lbl} between {a_name} and {b_name}."),
        host.db.people.get(a).and_then(|p| p.location_id.clone()),
    );
    Ok(summary)
}
