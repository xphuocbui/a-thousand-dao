//! Optional diagram payload application (`build_compiler.hpp:4222-4505`).

use serde_json::Value;
use sim_core::{OrdMap, gmath};

use super::library::LibraryData;
use super::pack_expr::{j_f64, j_str};
use super::raw_expr::compile_raw_cond;
use crate::types::{ArtDef, Constants, FeedDef, Profile};

/// Applies a diagram payload onto an already-compiled [`Profile`], clearing any stale
/// Phù Bảo diagram gate conditions before re-applying and synchronizing guard flags
/// (`tribulation_runner.gd:751-759`, `IC-W16-M1-11`).
pub fn apply_diagram_payload_to_profile(
    k: &Constants,
    lib: &LibraryData,
    p: &mut Profile,
    pay: &Value,
) -> Result<(), String> {
    p.phu_bao.gate_conds.clear();
    p.has_phu_bao_conds = false;
    let mut pb_ready_cd = p.phu_bao.ready_cd_ms as f64 / 1000.0;
    apply_diagram_payload(k, lib, p, &mut pb_ready_cd, pay)?;
    p.has_art_guards = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| !a.guards.is_empty());
    p.has_phu_bao_conds =
        p.phu_bao.present && (!p.phu_bao.guards.is_empty() || !p.phu_bao.gate_conds.is_empty());
    Ok(())
}

/// Applies optional rating-panel / combat diagram payload onto `p`.
pub(super) fn apply_diagram_payload(
    k: &Constants,
    lib: &LibraryData,
    p: &mut Profile,
    pb_ready_cd: &mut f64,
    pay: &Value,
) -> Result<(), String> {
    let Some(rec) = pay
        .get("record")
        .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()))
    else {
        return Ok(());
    };
    let level = j_f64(pay, "level", 99.0) as i32;
    let slots = j_f64(pay, "slots", 0.0) as i32;
    let eff = j_f64(pay, "eff", 0.0);
    let s_val = j_f64(pay, "s", 1.0);
    let share = j_f64(pay, "share", 1.0);
    let nodes = rec
        .get("nodes")
        .and_then(Value::as_array)
        .map(Vec::as_slice)
        .unwrap_or(&[]);
    let is_open = |entry: &Value| (j_f64(entry, "unlock", 1.0) as i32) <= level;
    let open_n = nodes.iter().filter(|n| is_open(n)).count() as i32;
    let res_share = j_f64(rec, "reserve_share", 0.0);
    let res_diag = res_share * (1.0 - eff.min(50.0) / 100.0);

    let placement: Vec<&str> = pay
        .get("placement")
        .and_then(Value::as_array)
        .map(|a| a.iter().map(|v| v.as_str().unwrap_or("")).collect())
        .unwrap_or_default();
    let mut by_id: OrdMap<String, usize> = OrdMap::with_capacity(p.arts.len());
    for (i, a) in p.arts.iter().enumerate() {
        by_id.insert(a.base.id.clone(), i);
    }

    let n_nodes = nodes.len();
    let mut node_arts: Vec<Option<ArtDef>> = vec![None; n_nodes];
    let mut placed: Vec<String> = Vec::new();
    let pb_id = if p.phu_bao.present {
        p.phu_bao.id.as_str()
    } else {
        ""
    };
    let mut pb_node: Option<usize> = None;

    for (ni, node) in nodes.iter().enumerate() {
        let aid = if is_open(node) {
            placement.get(ni).copied().unwrap_or("")
        } else {
            ""
        };
        if !aid.is_empty() && (aid == "phu_bao" || (!pb_id.is_empty() && aid == pb_id)) {
            if !pb_id.is_empty() && p.phu_bao.armed && p.phu_bao.uses_per_fight > 0 {
                pb_node = Some(ni);
            }
            continue;
        }
        if !aid.is_empty()
            && !placed.iter().any(|x| x == aid)
            && let Some(&idx) = by_id.get(aid)
        {
            let cand = &p.arts[idx];
            if cand.base.talisman_free_slot
                || !cand.base.free_slot_kind.is_empty()
                || (cand.base.is_talisman && cand.base.talisman_stock == 0)
            {
                continue;
            }
            placed.push(aid.to_owned());
            node_arts[ni] = Some(cand.clone());
        }
    }

    // Rule 9a partial-fill occupancy (diagrams.gd:237-300, 961-971, 1170-1185):
    // empty placement preserves offline open_n check; non-empty counts valid placed arts.
    let occ = if placement.is_empty() {
        open_n
    } else {
        placed.len() as i32
    };
    if occ > slots || p.reserved + res_diag > k.reserve_cap + 1e-9 {
        return Ok(());
    }

    let links = rec
        .get("links")
        .and_then(Value::as_array)
        .map(Vec::as_slice)
        .unwrap_or(&[]);
    let mut adj: Vec<Vec<usize>> = vec![Vec::new(); n_nodes];
    for l in links {
        if j_str(l, "kind") == "adj" && is_open(l) {
            let a_i = j_f64(l, "a", 0.0) as isize - 1;
            let b_i = j_f64(l, "b", 0.0) as isize - 1;
            if a_i >= 0 && (a_i as usize) < n_nodes && b_i >= 0 && (b_i as usize) < n_nodes {
                adj[a_i as usize].push(b_i as usize);
                adj[b_i as usize].push(a_i as usize);
            }
        }
    }

    let matches_scope = |rule: &Value, tags: &[i32], k_ref: &Constants| {
        let Some(sc) = rule.get("scope").and_then(Value::as_array) else {
            return true;
        };
        sc.iter()
            .all(|tv| tags.contains(&k_ref.intern_tag(tv.as_str().unwrap_or(""))))
    };
    let scaled = |v: f64, pol: &str| {
        if pol == "-" {
            v * share
        } else {
            v * s_val * share
        }
    };

    for (ni, node) in nodes.iter().enumerate() {
        let Some(rule) = node.get("rule").filter(|v| v.is_object()) else {
            continue;
        };
        let pol = node.get("polarity").and_then(Value::as_str).unwrap_or("+");
        let rtype = j_str(rule, "type");
        if pb_node == Some(ni) {
            let apply_pb = |mkey: &str, v: f64, p_ref: &mut Profile, cd: &mut f64| {
                if mkey == "art_cost_pct" && v > 0.0 {
                    *cd *= 1.0 + v / 100.0;
                    p_ref.phu_bao.ready_cd_ms = gmath::ms(*cd);
                } else if mkey == "damage_pct" && v < 0.0 {
                    p_ref.phu_bao.neg_dmg_mult =
                        (p_ref.phu_bao.neg_dmg_mult * (1.0 + v / 100.0)).max(0.50);
                }
            };
            if rtype == "mod" && matches_scope(rule, &p.phu_bao.tags, k) {
                apply_pb(
                    j_str(rule, "key"),
                    scaled(j_f64(rule, "value", 0.0), pol),
                    p,
                    pb_ready_cd,
                );
            } else if rtype == "adj_mod" {
                let need_tid = k.intern_tag(j_str(rule, "tag"));
                let hit = adj[ni].iter().any(|&o| {
                    if pb_node == Some(o) {
                        p.phu_bao.tags.contains(&need_tid)
                    } else {
                        node_arts[o]
                            .as_ref()
                            .is_some_and(|a| a.base.tags.contains(&need_tid))
                    }
                });
                if hit {
                    apply_pb(
                        j_str(rule, "key"),
                        scaled(j_f64(rule, "value", 0.0), pol),
                        p,
                        pb_ready_cd,
                    );
                }
            } else if rtype == "gate"
                && let Some(cond_v) = rule.get("cond")
            {
                p.phu_bao.gate_conds.push(compile_raw_cond(k, cond_v)?);
                p.has_phu_bao_conds = true;
            }
            continue;
        }
        let hit_adj = if rtype == "adj_mod" {
            let need_tid = k.intern_tag(j_str(rule, "tag"));
            adj[ni].iter().any(|&o| {
                if pb_node == Some(o) {
                    p.phu_bao.tags.contains(&need_tid)
                } else {
                    node_arts[o]
                        .as_ref()
                        .is_some_and(|a| a.base.tags.contains(&need_tid))
                }
            })
        } else {
            false
        };
        let Some(art) = node_arts[ni].as_mut() else {
            continue;
        };
        let mut apply_art = |mkey: &str, v: f64| match mkey {
            "art_speed_pct" => art.base.node_speed_pct += v,
            "art_cost_pct" if art.base.is_talisman => {
                if v > 0.0 {
                    art.base.talisman_cost_cd_mult *= 1.0 + v / 100.0;
                }
            }
            "art_cost_pct" => {
                art.base.node_cost_pct = (art.base.node_cost_pct + v).max(lib.node_cost_min_pct);
            }
            "damage_pct" => art.base.m_mult *= 1.0 + v / 100.0,
            _ => {}
        };
        if (rtype == "mod" && matches_scope(rule, &art.base.tags, k))
            || (rtype == "adj_mod" && hit_adj)
        {
            apply_art(j_str(rule, "key"), scaled(j_f64(rule, "value", 0.0), pol));
        } else if rtype == "gate"
            && let Some(cond_v) = rule.get("cond")
        {
            art.guards.push(compile_raw_cond(k, cond_v)?);
            p.has_art_guards = true;
        }
    }

    let mut new_arts = Vec::with_capacity(p.arts.len());
    let mut node_slot: Vec<Option<usize>> = vec![None; n_nodes];
    for (ni, slot_art) in node_arts.into_iter().enumerate() {
        if let Some(art) = slot_art {
            node_slot[ni] = Some(new_arts.len());
            new_arts.push(art);
        }
    }
    for art in p.arts.drain(..) {
        if !placed.iter().any(|x| x == &art.base.id) {
            new_arts.push(art);
        }
    }
    p.arts = new_arts;
    p.feeds.clear();
    for l in links {
        if j_str(l, "kind") != "feed" || !is_open(l) {
            continue;
        }
        let fi = j_f64(l, "from", 0.0) as isize - 1;
        let ti = j_f64(l, "to", 0.0) as isize - 1;
        if fi < 0 || (fi as usize) >= n_nodes || ti < 0 || (ti as usize) >= n_nodes {
            continue;
        }
        if let (Some(fs), Some(ts)) = (node_slot[fi as usize], node_slot[ti as usize]) {
            let secs = scaled(j_f64(l, "seconds", 0.0), "+");
            p.feeds.push(FeedDef {
                from_slot: fs,
                to_slot: ts,
                ms: gmath::ms(secs),
            });
        }
    }
    if res_diag > 0.0 {
        p.reserved += res_diag;
    }
    p.formation_standing = pay
        .get("laid")
        .filter(|v| !v.is_null())
        .map_or(share >= 1.0 - 1e-6, |v| v.as_bool().unwrap_or(false));
    Ok(())
}
