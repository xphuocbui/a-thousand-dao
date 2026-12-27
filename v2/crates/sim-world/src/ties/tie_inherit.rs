//! Death inheritance (`_inherit`, `_eldest_first`) and close-tie grouping for `S8b_ties`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, TieId};
use sim_state::WorldDb;

use crate::ties::families::{children_of, sort_eldest_first};
use crate::ties::tie_tick::TieOp;
use crate::ties::ties_ops::{self, SoftWrite, TiesConfig};
use crate::ties::ties_pin;

/// Close ties grouped by kind for death bereavement and inheritance.
#[derive(Debug, Default, Clone)]
pub struct CloseTies {
    pub dao_lu: Vec<PersonId>,
    pub master: Vec<PersonId>,
    pub kin: Vec<PersonId>,
    pub ket_nghia: Vec<PersonId>,
    pub disciples: Vec<PersonId>,
    pub all: Vec<PersonId>,
}

/// Returns close ties (kin, master, disciples, `ket_nghia`, `dao_lu`) for `did`.
#[must_use]
pub fn close_ties(db: &WorldDb, did: PersonId) -> CloseTies {
    let mut out = CloseTies::default();
    let did_s = did.to_string();
    let mut tids: Vec<TieId> = db.ties_by_person(did).to_vec();
    tids.sort_by(|a, b| a.cmp_numeric(*b));
    for tid in tids {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let Some(other) = ties_ops::other_endpoint(rec, did) else {
            continue;
        };
        let Some(Value::Object(pin)) = rec.pin.as_ref() else {
            continue;
        };
        let mut close = false;
        if pin.contains_key("dao_lu") {
            out.dao_lu.push(other);
            close = true;
        }
        if let Some(m) = pin.get("su_do").and_then(Value::as_str) {
            if m == did_s {
                out.disciples.push(other);
            } else {
                out.master.push(other);
            }
            close = true;
        }
        if pin.contains_key("kin") {
            out.kin.push(other);
            close = true;
        }
        if pin.contains_key("ket_nghia") {
            out.ket_nghia.push(other);
            close = true;
        }
        if close {
            out.all.push(other);
        }
    }
    out
}

pub(crate) fn inherit_on_death(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    death_op: &TieOp,
    dead_map: &OrdMap<PersonId, TieOp>,
    season: i64,
    touched: &mut OrdMap<PersonId, ()>,
) {
    let TieOp::Death {
        dead,
        killer,
        known,
        place,
        cause,
        event_id,
    } = death_op
    else {
        return;
    };
    let did = *dead;
    let is_alive = |db: &WorldDb, id: PersonId| db.people.get(id).is_some_and(|p| p.alive);
    let living_killer = killer.filter(|&k| *known && !dead_map.contains_key(&k) && is_alive(db, k));
    let payload = json!({
        "dead": did.to_string(),
        "killer": living_killer.map(|k| k.to_string()).unwrap_or_default(),
        "place": place,
        "cause": cause,
        "season": season,
        "event": event_id,
    });
    let close = close_ties(db, did);
    let mut children = children_of(db, did);
    children.retain(|&id| is_alive(db, id));
    sort_eldest_first(db, &mut children);
    let mut disciples: Vec<PersonId> = close
        .disciples
        .iter()
        .copied()
        .filter(|&id| is_alive(db, id))
        .collect();
    sort_eldest_first(db, &mut disciples);
    let mut other_kin: Vec<PersonId> = close
        .kin
        .iter()
        .copied()
        .filter(|&k| is_alive(db, k) && !children.contains(&k))
        .collect();
    sort_eldest_first(db, &mut other_kin);

    let mut mourn_order = Vec::new();
    mourn_order.extend(close.dao_lu.iter().copied().filter(|&id| is_alive(db, id)));
    mourn_order.extend(close.master.iter().copied().filter(|&id| is_alive(db, id)));
    mourn_order.extend_from_slice(&children);
    mourn_order.extend_from_slice(&other_kin);
    mourn_order.extend(
        close
            .ket_nghia
            .iter()
            .copied()
            .filter(|&id| is_alive(db, id)),
    );
    mourn_order.extend_from_slice(&disciples);

    if let Some(k) = living_killer {
        let mut struck: Vec<PersonId> = dead_map.keys().copied().collect();
        struck.push(did);
        struck.push(k);
        let mut avengers: Vec<(i64, PersonId)> = Vec::new();
        for &o in &close.all {
            if struck.contains(&o) || !is_alive(db, o) {
                continue;
            }
            if let Some(tid) = db.tie_by_pair(o, k)
                && let Some(r) = db.ties.get(tid)
            {
                let has_feud = r
                    .feud
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|m| m.contains_key(&o.to_string()));
                if has_feud {
                    avengers.push((1_000_000, o));
                } else {
                    let es = ties_ops::soft_s(cfg, r, o, season);
                    let is_enm = r
                        .soft
                        .as_ref()
                        .and_then(Value::as_object)
                        .and_then(|s| s.get("kind"))
                        .and_then(Value::as_str)
                        == Some("enmity");
                    if is_enm && es > 0 {
                        avengers.push((es, o));
                    }
                }
            }
        }
        avengers.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
        let av_ids: Vec<PersonId> = avengers.into_iter().map(|(_, id)| id).collect();
        let mut heirs = Vec::new();
        uniq_push(db, &mut heirs, &av_ids, &struck, cfg.inherit_feud_max);
        uniq_push(db, &mut heirs, &children, &struck, cfg.inherit_feud_max);
        uniq_push(db, &mut heirs, &disciples, &struck, cfg.inherit_feud_max);
        let mut taken = struck.clone();
        for &h in &heirs {
            let own = av_ids.contains(&h);
            ties_ops::set_feud_at(
                db,
                h,
                k,
                !own,
                0,
                json!({"kind": if own { "kill" } else { "inherited" }, "death": payload}),
                season,
            );
            touched.insert(h, ());
            taken.push(h);
        }
        let mut mourners = Vec::new();
        uniq_push(db, &mut mourners, &mourn_order, &taken, cfg.mourner_max);
        for m in mourners {
            ties_ops::write_soft(
                cfg,
                db,
                &SoftWrite {
                    holder: m,
                    other: k,
                    kind: "enmity".to_owned(),
                    delta_units: cfg.inherit_enmity,
                    season,
                    outside_cap: true,
                    deed: false,
                    floor: true,
                    cause: json!({"kind": "inherited", "death": payload}),
                },
            );
            touched.insert(m, ());
        }
        touched.insert(k, ());
    }

    let mut tids: Vec<TieId> = db.ties_by_person(did).to_vec();
    tids.sort_by(|a, b| a.cmp_numeric(*b));
    let did_s = did.to_string();
    for tid in &tids {
        let Some(rec) = db.ties.get(*tid).cloned() else {
            continue;
        };
        let Some(target) = ties_ops::other_endpoint(&rec, did) else {
            continue;
        };
        if dead_map.contains_key(&target) || !is_alive(db, target) {
            continue;
        }
        if let Some(fd) = rec
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|f| f.get(&did_s))
            .and_then(Value::as_object)
        {
            let mut struck2: Vec<PersonId> = dead_map.keys().copied().collect();
            struck2.push(did);
            struck2.push(target);
            let mut heirs2 = Vec::new();
            uniq_push(db, &mut heirs2, &children, &struck2, cfg.inherit_feud_max);
            uniq_push(db, &mut heirs2, &disciples, &struck2, cfg.inherit_feud_max);
            let next_gen = fd.get("generation").and_then(Value::as_i64).unwrap_or(0) + 1;
            let already_inh = fd
                .get("inherited")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let origin = fd
                .get("cause")
                .and_then(Value::as_object)
                .and_then(|c| c.get("origin").or_else(|| c.get("death")))
                .cloned()
                .unwrap_or_else(|| payload.clone());
            let cause2 = json!({
                "kind": "inherited",
                "death": payload,
                "origin": origin,
                "generation": next_gen,
            });
            for &h in &heirs2 {
                if already_inh {
                    ties_ops::write_soft(
                        cfg,
                        db,
                        &SoftWrite {
                            holder: h,
                            other: target,
                            kind: "enmity".to_owned(),
                            delta_units: cfg.inherit_enmity,
                            season,
                            outside_cap: true,
                            deed: false,
                            floor: true,
                            cause: cause2.clone(),
                        },
                    );
                } else {
                    ties_ops::set_feud_at(db, h, target, true, next_gen, cause2.clone(), season);
                }
                touched.insert(h, ());
            }
            // Match v1 `tie_tick.gd:625-642`: mourners2 receive inherited enmity on dead's feuds (`RC03-P2-09`).
            let mut taken2 = struck2.clone();
            taken2.extend_from_slice(&heirs2);
            let mut mourners2 = Vec::new();
            uniq_push(db, &mut mourners2, &mourn_order, &taken2, cfg.mourner_max);
            for m in mourners2 {
                ties_ops::write_soft(
                    cfg,
                    db,
                    &SoftWrite {
                        holder: m,
                        other: target,
                        kind: "enmity".to_owned(),
                        delta_units: cfg.inherit_enmity,
                        season,
                        outside_cap: true,
                        deed: false,
                        floor: true,
                        cause: cause2.clone(),
                    },
                );
                touched.insert(m, ());
            }
            touched.insert(target, ());
        }
        if let Some(debt) = rec.debt.as_ref().and_then(Value::as_object)
            && debt.get("debtor").and_then(Value::as_str) != Some(did_s.as_str())
        {
            let s =
                ((ties_ops::debt_s(cfg, &rec, season) as f64) * cfg.inherit_debt).floor() as i64;
            if s >= 100 {
                let mut struck3: Vec<PersonId> = dead_map.keys().copied().collect();
                struck3.push(did);
                struck3.push(target);
                let mut heirs3 = Vec::new();
                uniq_push(db, &mut heirs3, &children, &struck3, cfg.inherit_feud_max);
                uniq_push(db, &mut heirs3, &disciples, &struck3, cfg.inherit_feud_max);
                for h in heirs3 {
                    ties_ops::write_debt_opts(
                        cfg,
                        db,
                        &ties_ops::DebtWriteReq {
                            debtor: target,
                            creditor: h,
                            delta_units: s / 100,
                            season,
                            cause: json!({"kind": "inherited", "death": payload}),
                            floor: true,
                        },
                    );
                    touched.insert(h, ());
                }
                touched.insert(target, ());
            }
        }
    }
    for tid in tids {
        let end_reason = db.ties.get(tid).map_or("partner_died", |rec| {
            let Some(other) = ties_ops::other_endpoint(rec, did) else {
                return "partner_died";
            };
            let is_killer = Some(other) == living_killer;
            let did_feud = rec
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|f| f.contains_key(&did_s));
            let other_s = other.to_string();
            let other_feud = rec
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|f| f.contains_key(&other_s));
            let other_enmity = rec
                .soft
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|s| s.get("kind"))
                .and_then(Value::as_str)
                == Some("enmity")
                && ties_ops::soft_s(cfg, rec, other, season) > 0;
            let held = other_feud || other_enmity;
            let killer_hates_did = living_killer.is_some_and(|k| {
                db.tie_by_pair(k, did)
                    .and_then(|kt| db.ties.get(kt))
                    .is_some_and(|kr| {
                        let k_s = k.to_string();
                        kr.feud
                            .as_ref()
                            .and_then(Value::as_object)
                            .is_some_and(|f| f.contains_key(&k_s))
                            || (kr
                                .soft
                                .as_ref()
                                .and_then(Value::as_object)
                                .and_then(|s| s.get("kind"))
                                .and_then(Value::as_str)
                                == Some("enmity")
                                && ties_ops::soft_s(cfg, kr, k, season) > 0)
                    })
            });
            if held {
                if living_killer.is_some() {
                    if is_killer || killer_hates_did {
                        "avenged"
                    } else {
                        "slain"
                    }
                } else {
                    "target_died"
                }
            } else if did_feud
                && let Some(TieOp::Death {
                    killer: o_killer,
                    known: o_known,
                    ..
                }) = dead_map.get(&other)
            {
                if *o_known && let Some(ok) = *o_killer {
                    if ok == did {
                        "avenged"
                    } else if !dead_map.contains_key(&ok) {
                        "slain"
                    } else {
                        "target_died"
                    }
                } else {
                    "target_died"
                }
            } else if did_feud {
                "holder_died"
            } else {
                "partner_died"
            }
        });
        if let Some(rec) = db.ties.get(tid)
            && let Some(o) = ties_ops::other_endpoint(rec, did)
        {
            touched.insert(o, ());
        }
        ties_pin::end_record(db, tid, end_reason, season);
    }
}

fn uniq_push(
    db: &WorldDb,
    out: &mut Vec<PersonId>,
    cands: &[PersonId],
    struck: &[PersonId],
    max_n: usize,
) {
    for &id in cands {
        if out.len() >= max_n {
            return;
        }
        if !struck.contains(&id) && !out.contains(&id) && db.people.get(id).is_some_and(|p| p.alive)
        {
            out.push(id);
        }
    }
}
