//! Curated Tier-2 item generator shared by Pavilion Showcase (`for_showcase = true`) and
//! House Auction lots (`for_showcase = false`).
//!
//! Mirrors `market_pavilion.gd:1055-1180` and `market_auctions.gd:695-756`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, gmath};
use sim_data::ItemRecord;
use sim_state::WorldDb;

use super::economy_config;
use super::goods::goods_catalogue;

/// Deterministic weighted pick from `(key, weight)` pairs.
pub(crate) fn weighted_pick_key<'a>(items: &[(&'a str, u32)], rng: &mut GodotPcg32) -> &'a str {
    let total: u32 = items.iter().map(|(_, w)| *w).sum();
    if total == 0 {
        return items.first().map_or("artifact", |(k, _)| *k);
    }
    let mut roll = rng.next_u32() % total;
    for &(k, w) in items {
        if roll < w {
            return k;
        }
        roll -= w;
    }
    items.last().map_or("artifact", |(k, _)| *k)
}

/// Request parameters for generating a curated Showcase or House Auction item.
pub(crate) struct CuratedItemReq<'a> {
    pub(crate) category: &'a str,
    pub(crate) is_great_seat: bool,
    pub(crate) owner_key: &'a str,
    pub(crate) extra_tags: &'a [(&'a str, Value)],
    pub(crate) seq: usize,
    pub(crate) for_showcase: bool,
}

fn sample_showcase_artifact_tier(is_great_seat: bool, rng: &mut GodotPcg32) -> i64 {
    let place_kind = if is_great_seat { "great_seat" } else { "city" };
    let atw = &economy_config().showcase.artifact_tier_weights;
    let map = atw
        .get(&place_kind.to_owned())
        .or_else(|| atw.get(&"city".to_owned()));
    let mut tiers: Vec<(i64, u32)> = Vec::new();
    if let Some(m) = map {
        for (tk, &tw) in m.iter() {
            if let Ok(ti) = tk.parse::<i64>()
                && ti >= 2
                && tw > 0
            {
                tiers.push((ti, tw));
            }
        }
    }
    if tiers.is_empty() {
        tiers = if is_great_seat {
            vec![(2, 55), (3, 45)]
        } else {
            vec![(2, 80), (3, 20)]
        };
    }
    let total: u32 = tiers.iter().map(|(_, w)| *w).sum();
    if total == 0 {
        return 2;
    }
    let mut roll = rng.next_u32() % total;
    for &(tier, w) in &tiers {
        if roll < w {
            return tier;
        }
        roll -= w;
    }
    tiers.last().map_or(2, |&(t, _)| t)
}

/// Creates a real template-backed Tier-2 item for Showcase pedestals or House Auction lots.
///
/// Only graded kinds (`artifact`, `diagram_manual`, `artifact_blueprint`) carry `grade`.
pub(crate) fn generate_curated_item(
    db: &mut WorldDb,
    req: &CuratedItemReq<'_>,
    rng: &mut GodotPcg32,
) -> Option<ItemId> {
    let cfg = economy_config();
    let app = &cfg.appraisal;
    let sc = &cfg.showcase;
    let cat = goods_catalogue();
    let category = req.category;
    let is_great_seat = req.is_great_seat;
    let for_showcase = req.for_showcase;
    let seq = req.seq;

    let mut rec = ItemRecord {
        owner_id: Some(req.owner_key.to_owned()),
        qty: Some(1.0),
        ..ItemRecord::default()
    };

    match category {
        "max_uses_pill" => {
            if let Some(c) = cat
                && !c.curated.permanent_pills.is_empty()
            {
                let list = &c.curated.permanent_pills;
                let pick = &list[rng.next_u32() as usize % list.len()];
                rec.kind = Some("pill".to_owned());
                rec.template_id = Some(pick.0.clone());
                rec.name = Some(pick.1.clone());
                rec.rarity = Some(4);
                rec.value = Some(pick.2);
                rec.v_q0 = Some(pick.2);
                rec.extras.insert("max_uses".to_owned(), json!(pick.3));
            } else {
                let r = if is_great_seat {
                    3 + i64::from(rng.next_u32() % 3)
                } else {
                    3
                };
                fill_storage(&mut rec, r, app);
            }
        }
        "storage" => {
            let r = if for_showcase {
                sc.storage_rarity.clamp(3, 6)
            } else if is_great_seat {
                (3 + i64::from(rng.next_u32() % 3)).clamp(3, 5)
            } else {
                (3 + i64::from(rng.next_u32() % 2)).clamp(3, 4)
            };
            fill_storage(&mut rec, r, app);
        }
        "diagram_manual" => {
            let target_g = sc.diagram_grade.max(2);
            let picked = cat
                .filter(|c| !c.curated.diagram_manuals.is_empty())
                .and_then(|c| {
                    let pool: Vec<_> = if for_showcase {
                        c.curated
                            .diagram_manuals
                            .iter()
                            .filter(|d| d.2 == target_g)
                            .collect()
                    } else if is_great_seat {
                        let g4: Vec<_> = c
                            .curated
                            .diagram_manuals
                            .iter()
                            .filter(|d| d.2 == 4)
                            .collect();
                        if !g4.is_empty() && (rng.next_u32() % 100) < 20 {
                            g4
                        } else {
                            c.curated
                                .diagram_manuals
                                .iter()
                                .filter(|d| d.2 == 2 || d.2 == 3)
                                .collect()
                        }
                    } else {
                        c.curated
                            .diagram_manuals
                            .iter()
                            .filter(|d| d.2 == 2)
                            .collect()
                    };
                    if pool.is_empty() {
                        return None;
                    }
                    let pick = pool[rng.next_u32() as usize % pool.len()];
                    Some((pick.0.clone(), pick.1.clone(), pick.2))
                });
            let (did, name, g) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => (
                    format!("diagram_g{target_g}"),
                    format!("Array Manual #{seq}"),
                    target_g,
                ),
            };
            let tbl_v = app
                .diagram_manual_base_value
                .get(g.max(0) as usize)
                .copied()
                .unwrap_or(1200.0);
            rec.kind = Some("diagram_manual".to_owned());
            rec.template_id = Some(did.clone());
            rec.diagram_id = Some(did);
            rec.name = Some(name);
            rec.grade = Some(g);
            rec.rarity = Some((g + 2).min(6));
            rec.value = Some(tbl_v);
            rec.v_q0 = Some(tbl_v);
        }
        "talisman_pattern" => {
            let pat_rar = sc.talisman_pattern_rarity.max(4);
            let picked = cat
                .filter(|c| !c.curated.talisman_patterns.is_empty())
                .and_then(|c| {
                    let pool: Vec<_> = if for_showcase {
                        c.curated
                            .talisman_patterns
                            .iter()
                            .filter(|p| p.4 == pat_rar)
                            .collect()
                    } else {
                        c.curated.talisman_patterns.iter().filter(|p| p.3).collect()
                    };
                    if pool.is_empty() {
                        return None;
                    }
                    let pick = pool[rng.next_u32() as usize % pool.len()];
                    Some((pick.0.clone(), pick.1.clone(), pick.2, pick.3, pick.4))
                });
            let (tid, name, t_hint, is_pb, rar) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => {
                    let pb_t = if is_great_seat && (rng.next_u32() % 100) < 40 {
                        3
                    } else {
                        2
                    };
                    (
                        format!("phu_bao_t{pb_t}"),
                        format!("Phù Bảo Pattern T{pb_t}"),
                        pb_t,
                        true,
                        pat_rar,
                    )
                }
            };
            let val = 850.0 + f64::from(rng.next_u32() % 500);
            rec.kind = Some("talisman_pattern".to_owned());
            rec.template_id = Some(tid);
            rec.name = Some(name);
            rec.tier_hint = Some(json!(t_hint));
            rec.is_phu_bao_pattern = is_pb.then_some(true);
            rec.rarity = Some(rar.max(2));
            rec.value = Some(val);
            rec.v_q0 = Some(val);
        }
        "phu_bao" => {
            let (tid, name, base_v, max_c) = cat
                .filter(|c| !c.curated.phu_bao_templates.is_empty())
                .map(|c| {
                    let list = &c.curated.phu_bao_templates;
                    let pick = &list[rng.next_u32() as usize % list.len()];
                    (pick.0.clone(), pick.1.clone(), pick.2, pick.3)
                })
                .unwrap_or_else(|| {
                    (
                        "phu_bao_ancient".to_owned(),
                        format!("Ancient Phu Bao #{seq}"),
                        600.0 + f64::from(rng.next_u32() % 900),
                        3.0,
                    )
                });
            rec.kind = Some("talisman".to_owned());
            rec.template_id = Some(tid);
            rec.name = Some(name);
            rec.tier = Some(3);
            rec.rarity = Some(4);
            rec.is_phu_bao = Some(true);
            rec.charges = Some(max_c);
            rec.max_charges = Some(max_c);
            rec.value = Some(base_v);
            rec.v_q0 = Some(base_v);
        }
        "artifact_blueprint" => {
            let target_g = sc.blueprint_grade.max(2);
            let picked = cat
                .filter(|c| !c.curated.blueprints.is_empty())
                .and_then(|c| {
                    let pool: Vec<_> = c
                        .curated
                        .blueprints
                        .iter()
                        .filter(|b| {
                            !b.4 && b.5
                                && if for_showcase {
                                    b.2 == target_g
                                } else if is_great_seat {
                                    b.2 == 2 || b.2 == 3
                                } else {
                                    b.2 == 2
                                }
                        })
                        .collect();
                    if pool.is_empty() {
                        return None;
                    }
                    let pick = pool[rng.next_u32() as usize % pool.len()];
                    Some((pick.0.clone(), pick.1.clone(), pick.2, pick.3))
                });
            let (nid, name, g, val) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => (
                    format!("bp_g{target_g}"),
                    format!("Refining Blueprint #{seq}"),
                    target_g,
                    500.0 + f64::from(rng.next_u32() % 700),
                ),
            };
            rec.kind = Some("artifact_blueprint".to_owned());
            rec.template_id = Some(nid);
            rec.name = Some(name);
            rec.grade = Some(g);
            rec.rarity = Some((g + 2).min(6));
            rec.value = Some(val);
            rec.v_q0 = Some(val);
        }
        "insect_brood" => {
            let target_t = sc.insect_brood_tier.clamp(1, 4);
            let picked = cat
                .filter(|c| !c.curated.insect_broods.is_empty())
                .map(|c| {
                    // Align brood tier and unit_value (`RC6-03-P2-16`): prefer species matching target tier.
                    let matched: Vec<_> = c
                        .curated
                        .insect_broods
                        .iter()
                        .filter(|b| b.2 == target_t)
                        .collect();
                    let pick = if !matched.is_empty() {
                        matched[rng.next_u32() as usize % matched.len()]
                    } else {
                        let list = &c.curated.insect_broods;
                        &list[rng.next_u32() as usize % list.len()]
                    };
                    (pick.0.clone(), pick.1.clone(), pick.2.clamp(1, 4), pick.3)
                });
            let (sp, name, tier, val) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => (
                    "spirit_insect".to_owned(),
                    format!("Spirit Insect Brood #{seq}"),
                    target_t,
                    450.0,
                ),
            };
            rec.kind = Some("insect_brood".to_owned());
            rec.template_id = Some(sp.clone());
            rec.species = Some(sp.clone());
            rec.species_id = Some(sp);
            rec.name = Some(name);
            rec.tier = Some(tier);
            rec.rarity = Some((tier + 1).min(6));
            rec.value = Some(val);
            rec.v_q0 = Some(val);
        }
        "beast_egg" => {
            let target_r = if for_showcase {
                sc.beast_egg_rarity.clamp(3, 5)
            } else if is_great_seat {
                3 + i64::from(rng.next_u32() % 2)
            } else {
                3
            };
            let picked = cat.filter(|c| !c.curated.beast_eggs.is_empty()).map(|c| {
                // Align egg rarity and unit_value (`RC6-03-P2-16`): prefer species matching target rarity.
                let matched: Vec<_> = c
                    .curated
                    .beast_eggs
                    .iter()
                    .filter(|e| e.2 == target_r)
                    .collect();
                let pick = if !matched.is_empty() {
                    matched[rng.next_u32() as usize % matched.len()]
                } else {
                    let list = &c.curated.beast_eggs;
                    &list[rng.next_u32() as usize % list.len()]
                };
                (pick.0.clone(), pick.1.clone(), pick.2.clamp(3, 5), pick.3)
            });
            let (sp, name, rar, val) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => (
                    "spirit_beast".to_owned(),
                    format!("Spirit Beast Egg #{seq}"),
                    target_r,
                    800.0,
                ),
            };
            rec.kind = Some("beast_egg".to_owned());
            rec.template_id = Some(sp.clone());
            rec.species = Some(sp.clone());
            rec.species_id = Some(sp);
            rec.name = Some(name);
            rec.rarity = Some(rar);
            rec.value = Some(val);
            rec.v_q0 = Some(val);
            rec.extras.insert("hatched".to_owned(), Value::Bool(false));
        }
        "treasure" => {
            let max_rar = if is_great_seat { 6 } else { 5 };
            let picked = cat
                .filter(|c| !c.curated.treasures.is_empty())
                .and_then(|c| {
                    let pool: Vec<_> = c
                        .curated
                        .treasures
                        .iter()
                        .filter(|t| t.2 >= 3 && t.2 <= max_rar)
                        .collect();
                    let list = if pool.is_empty() {
                        c.curated
                            .treasures
                            .iter()
                            .filter(|t| t.2 <= max_rar)
                            .collect()
                    } else {
                        pool
                    };
                    if list.is_empty() {
                        return None;
                    }
                    let pick = list[rng.next_u32() as usize % list.len()];
                    Some((pick.0.clone(), pick.1.clone(), pick.2, pick.3))
                });
            let (tid, name, rar, val) = match picked {
                Some(v) => v,
                None if for_showcase => return None,
                None => (
                    format!("treasure_{seq}"),
                    format!("Heavenly Treasure #{seq}"),
                    4.min(max_rar),
                    1000.0,
                ),
            };
            rec.kind = Some("treasure".to_owned());
            rec.template_id = Some(tid);
            rec.name = Some(name);
            rec.rarity = Some(rar);
            rec.value = Some(val);
            rec.v_q0 = Some(val);
        }
        _ => {
            let t = if for_showcase {
                sample_showcase_artifact_tier(is_great_seat, rng)
            } else if is_great_seat {
                2 + i64::from(rng.next_u32() % 3)
            } else {
                2 + i64::from(rng.next_u32() % 2)
            };
            let g = if for_showcase {
                sc.artifact_grade.max(2)
            } else if is_great_seat {
                2 + i64::from(rng.next_u32() % 2)
            } else {
                2
            };
            let (base_id, name, base_val) = cat
                .filter(|c| !c.curated.artifact_bases.is_empty())
                .map(|c| {
                    let list = &c.curated.artifact_bases;
                    let pick = &list[rng.next_u32() as usize % list.len()];
                    (pick.0.clone(), pick.1.clone(), pick.2)
                })
                .unwrap_or_else(|| {
                    let fallback = if t >= 3 { 1200.0 } else { 420.0 };
                    (
                        format!("relic_base_{t}"),
                        format!("Curated Relic #{seq}"),
                        fallback,
                    )
                });
            let t_scale = cat.map_or(1.0, |c| c.artifact_tier_scale(t));
            let g_mult = cat.map_or(1.0, |c| c.artifact_grade_mult(g));
            let val = gmath::round((base_val * t_scale * g_mult).max(if t >= 3 {
                1200.0
            } else {
                420.0
            }));
            rec.kind = Some("artifact".to_owned());
            rec.base = Some(base_id.clone());
            rec.template_id = Some(base_id);
            rec.name = Some(name);
            rec.tier = Some(t);
            rec.grade = Some(g);
            rec.rarity = Some((g + 1).min(6));
            rec.value = Some(val);
            rec.v_q0 = Some(val);
        }
    }

    let raw_iid = db.alloc_id("items");
    let new_id = ItemId::from_u32(raw_iid)?;
    rec.id = new_id.to_string();
    for (k, v) in req.extra_tags {
        rec.extras.insert((*k).to_owned(), v.clone());
    }
    db.upsert_item(new_id, rec);
    Some(new_id)
}

/// True iff `category` has at least one eligible candidate in the active catalogue
/// (`RC6-03-P2-16`, `RC3A-P2-04`: mirrors `generate_curated_item` exact Showcase filters).
#[must_use]
pub(crate) fn category_has_candidates(
    category: &str,
    is_great_seat: bool,
    for_showcase: bool,
) -> bool {
    let Some(cat) = super::goods::goods_catalogue() else {
        return true;
    };
    let sc = &economy_config().showcase;
    match category {
        "storage" | "artifact" => true,
        "insect_brood" => !cat.curated.insect_broods.is_empty(),
        "beast_egg" => !cat.curated.beast_eggs.is_empty(),
        "treasure" => {
            let max_rar = if is_great_seat { 6 } else { 5 };
            cat.curated.treasures.iter().any(|t| t.2 <= max_rar)
        }
        "artifact_blueprint" => {
            let target_g = sc.blueprint_grade.max(2);
            cat.curated.blueprints.iter().any(|b| {
                !b.4 && b.5
                    && if for_showcase {
                        b.2 == target_g
                    } else if is_great_seat {
                        b.2 == 2 || b.2 == 3
                    } else {
                        b.2 == 2
                    }
            })
        }
        "diagram_manual" => {
            let target_g = sc.diagram_grade.max(2);
            if for_showcase {
                cat.curated.diagram_manuals.iter().any(|d| d.2 == target_g)
            } else if is_great_seat {
                cat.curated
                    .diagram_manuals
                    .iter()
                    .any(|d| matches!(d.2, 2..=4))
            } else {
                cat.curated.diagram_manuals.iter().any(|d| d.2 == 2)
            }
        }
        "talisman_pattern" => {
            let pat_rar = sc.talisman_pattern_rarity.max(4);
            if for_showcase {
                cat.curated.talisman_patterns.iter().any(|p| p.4 == pat_rar)
            } else {
                cat.curated.talisman_patterns.iter().any(|p| p.3)
            }
        }
        "phu_bao" => !cat.curated.phu_bao_templates.is_empty(),
        "max_uses_pill" | "permanent_pill" => !cat.curated.permanent_pills.is_empty(),
        _ => true,
    }
}

fn fill_storage(rec: &mut ItemRecord, r: i64, app: &super::config::AppraisalCfg) {
    let idx = (r - 1).max(0) as usize;
    let cap = app
        .storage_capacity_by_rarity
        .get(idx)
        .copied()
        .unwrap_or(1000);
    let val = app
        .storage_base_value_by_rarity
        .get(idx)
        .copied()
        .unwrap_or(1200.0);
    // Read `economy.json:appraisal.storage_names_by_rarity` (`RC6-03-P2-16`).
    let name = app
        .storage_names_by_rarity
        .get(idx)
        .or_else(|| app.storage_names_by_rarity.last())
        .cloned()
        .unwrap_or_else(|| {
            if r >= 4 {
                "Linh Không Giới".to_owned()
            } else {
                "Trữ Vật Giới".to_owned()
            }
        });
    rec.kind = Some("storage".to_owned());
    rec.template_id = Some(format!("storage_r{r}"));
    rec.name = Some(name);
    rec.rarity = Some(r);
    rec.tier = Some((r - 1).max(1));
    rec.capacity = Some(json!(cap));
    rec.value = Some(val);
    rec.v_q0 = Some(val);
}
