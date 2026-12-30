//! Extended `ItemCardDto` metadata helpers (weight, known state, provenance, lore,
//! consigned venue, contraband/forbidden tags, full modifiers, granted arts/wards, effects)
//! split from `character_inventory.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_core::{AuctionId, OrdMap, PlaceId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::items;
use sim_rules::items::slots::ControlResult;
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::economy::{
    economy_config, is_t2_low_grade_junk, market_of_region, pawn_offer_raw, place_demand, sold_at,
    v_appraised,
};

use crate::views::{Lang, humanize_stat_or_art_label, item_template_id, place_name};

/// Resolves `(market_key, market_sect_id)` for `place_id` using public `WorldDb` fields
/// (mirrors `sim_world::economy::market_ops_telemetry::market_for_place`, `RC-W6AR5-05`).
pub(crate) fn market_for_place_readonly(db: &WorldDb, place_id: &str) -> Option<(String, String)> {
    let pl_id = parse_prefixed_id::<PlaceId>("l", place_id)?;
    let region_id = db.places.get(pl_id)?.region_id.as_deref()?;
    let mkey = market_of_region(db, region_id);
    if mkey.is_empty() {
        return None;
    }
    let msid = db
        .markets
        .get(&mkey)?
        .fields
        .get("sect_id")?
        .as_str()?
        .to_owned();
    Some((mkey, msid))
}

/// Builds the canonical item-ID -> displayed slot label map (`"ring"`, `"ring:1"`, `"extra"`,
/// `"extra:1"`, etc.), resolving unpinned `Value::Array` gear from `ctrl.slot_of` (`RC-W6AR5-04`).
pub(super) fn build_item_to_slot_map(
    person: &PersonRecord,
    ctrl: Option<&ControlResult>,
    slot_map: &OrdMap<String, String>,
) -> OrdMap<String, String> {
    let mut item_to_slot: OrdMap<String, String> = OrdMap::new();
    let mut slot_seen_counts: OrdMap<String, usize> = OrdMap::new();
    let mut record = |iid: &str, base: &str| {
        if iid.is_empty() || item_to_slot.contains_key(iid) {
            return;
        }
        let idx = slot_seen_counts.get(base).copied().unwrap_or(0);
        slot_seen_counts.insert(base.to_owned(), idx + 1);
        let label = if idx == 0 {
            base.to_owned()
        } else {
            format!("{base}:{idx}")
        };
        item_to_slot.insert(iid.to_owned(), label);
    };
    let pins = person.equip_slots.as_ref();
    match person.equipped.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                let Some(iid) = v.as_str().filter(|s| !s.is_empty()) else {
                    continue;
                };
                let base = pins
                    .and_then(|m| m.get(iid))
                    .map(String::as_str)
                    .filter(|s| !s.is_empty())
                    .or_else(|| ctrl.and_then(|c| c.slot_of.get(iid)).map(String::as_str))
                    .unwrap_or("extra");
                record(iid, base);
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                let base = k.split(':').next().unwrap_or(k).trim();
                if let Some(iid) = v.as_str() {
                    record(iid, base);
                } else if let Some(arr) = v.as_array() {
                    for elem in arr {
                        if let Some(iid) = elem.as_str() {
                            record(iid, base);
                        }
                    }
                }
            }
        }
        _ => {}
    }
    for (slot, iid) in slot_map.iter() {
        if !item_to_slot.contains_key(iid) {
            item_to_slot.insert(iid.clone(), slot.clone());
        }
    }
    item_to_slot
}

/// True when `it` is eligible for bulk T2 low-grade junk pawning at `player_loc` (`RC-W6AR5-05`).
#[must_use]
pub(super) fn is_junk_card_eligible(
    it: &ItemRecord,
    outbound_ok: bool,
    forbidden_here: bool,
) -> bool {
    outbound_ok
        && !forbidden_here
        && it.lost != Some(true)
        && it.qty.unwrap_or(1.0) > 0.0
        && is_t2_low_grade_junk(it)
}

/// Computes the exact Pavilion Desk pawn offer for `it` matching `pavilion.rs:124-142`,
/// including Phù Bảo collector ratio + `talisman4` slippage and sect-stamped discounts (`RC-W6AR5-05`).
#[must_use]
pub(super) fn quote_item_pawn_offer(
    db: &WorldDb,
    it: &ItemRecord,
    player_loc: &str,
    outbound_ok: bool,
    is_non_fungible: bool,
    forbidden_here: bool,
) -> Option<i64> {
    if !outbound_ok
        || !is_non_fungible
        || forbidden_here
        || it.lost == Some(true)
        || it.qty.unwrap_or(1.0) <= 0.0
    {
        return None;
    }
    let raw = if it.is_phu_bao == Some(true) {
        let v = v_appraised(it);
        if v <= 0 {
            0
        } else {
            let cfg = economy_config();
            let slip = if !player_loc.is_empty()
                && let Some((mkey, _)) = market_for_place_readonly(db, player_loc)
            {
                place_demand(db, &mkey, player_loc, "talisman4").map_or(1.0, |dp| {
                    let eps = cfg.classes.eps.get("talisman").copied().unwrap_or(0.7);
                    let q_sold = sold_at(db, &mkey, player_loc, "talisman4");
                    gmath::pow(1.0 + q_sold / dp.max(1.0), -eps)
                })
            } else {
                1.0
            };
            gmath::floori((v as f64) * cfg.shop.phu_bao_collector_ratio * slip).max(1)
        }
    } else {
        let s_owner = it
            .extras
            .get("sect_owner_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let forb_out = !s_owner.is_empty() && !forbidden_here;
        pawn_offer_raw(it, forb_out)
    };
    (raw > 0).then_some(raw)
}

pub(super) struct ItemCardExtras {
    pub(super) weight: f64,
    pub(super) unique: Option<bool>,
    pub(super) known: Option<bool>,
    pub(super) layers: Option<i32>,
    pub(super) provenance: Option<String>,
    pub(super) lore: Option<String>,
    pub(super) reserved_sealing: bool,
    pub(super) consigned_place_name: Option<String>,
    pub(super) npc_cap_ratio: Option<f64>,
    pub(super) sect_owner_id: Option<String>,
    pub(super) contraband_tag: Option<String>,
    pub(super) is_forbidden_outside: bool,
    pub(super) modifiers: Vec<String>,
    pub(super) granted: Vec<String>,
    pub(super) effects: Vec<String>,
    pub(super) base_value: Option<f64>,
    pub(super) herb_value: Option<f64>,
    pub(super) resource_kind: Option<String>,
}

pub(super) struct ItemCardExtrasCtx<'a> {
    pub(super) person: &'a PersonRecord,
    pub(super) db: &'a WorldDb,
    pub(super) gd: &'a GameData,
    pub(super) lang: Lang,
    pub(super) known_diags: &'a OrdMap<String, i64>,
    pub(super) sealing_item_id: Option<&'a str>,
    pub(super) forbidden_here: bool,
}

pub(super) fn resolve_item_card_extras(
    it: &ItemRecord,
    k_low: &str,
    consigned: bool,
    ctx: &ItemCardExtrasCtx<'_>,
) -> ItemCardExtras {
    let ItemCardExtrasCtx {
        person,
        db,
        gd,
        lang,
        known_diags,
        sealing_item_id,
        forbidden_here,
    } = *ctx;
    let tpl = item_template_id(it);
    let named_def = it
        .named
        .as_deref()
        .filter(|s| !s.is_empty())
        .and_then(|k| gd.named_items.get_by_key(k));
    let cp_tpl = it
        .tech_id
        .as_deref()
        .or(tpl)
        .and_then(|k| gd.items_cong_phap.templates.get_by_key(k));
    let cit = it
        .named
        .as_deref()
        .filter(|s| !s.is_empty())
        .or(tpl)
        .and_then(|k| gd.combat_items.get_by_key(k));

    let weight = it
        .extras
        .get("weight")
        .or_else(|| it.extras.get("weight_unit"))
        .and_then(Value::as_f64)
        .unwrap_or_else(|| sim_world::economy::market_eval::item_weight_unit(it) as f64);
    let unique = it.unique.or_else(|| named_def.map(|n| n.unique));
    let known = match k_low {
        "manual" | "cong_phap" => Some(
            it.tech_id
                .as_deref()
                .or(tpl)
                .is_some_and(|tid| person.techniques.contains_key(tid)),
        ),
        "diagram" | "diagram_manual" => Some(
            it.diagram_id
                .as_deref()
                .or(tpl)
                .is_some_and(|did| known_diags.contains_key(did)),
        ),
        "blueprint" | "artifact_blueprint" => {
            Some(it.named.as_deref().or(tpl).is_some_and(|bid| {
                person
                    .known_blueprints
                    .iter()
                    .any(|v| v.as_str() == Some(bid))
            }))
        }
        "talisman_pattern" | "pattern" => Some(tpl.is_some_and(|pid| {
            person
                .known_talisman_patterns
                .iter()
                .any(|v| v.as_str() == Some(pid))
        })),
        "recipe" => Some(tpl.is_some_and(|rid| {
            person
                .extras
                .get("known_recipes")
                .and_then(Value::as_array)
                .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(rid)))
        })),
        _ => None,
    };
    let layers = it.layers.map(|l| l as i32).or_else(|| {
        cp_tpl.and_then(|t| {
            t.layers
                .as_i64()
                .or_else(|| t.layers.as_list().map(|l| l.len() as i64))
                .map(|l| l as i32)
        })
    });
    let provenance = it
        .extras
        .get("provenance")
        .and_then(Value::as_str)
        .or_else(|| it.origin.as_ref().and_then(Value::as_str))
        .or(it.origin_market.as_deref())
        .or_else(|| cp_tpl.map(|t| t.source.as_str()).filter(|s| !s.is_empty()))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let lore = it
        .extras
        .get("lore")
        .and_then(Value::as_str)
        .or_else(|| named_def.map(|n| n.lore.as_str()).filter(|s| !s.is_empty()))
        .or_else(|| cp_tpl.map(|t| t.lore.as_str()).filter(|s| !s.is_empty()))
        .or_else(|| {
            tpl.and_then(|k| gd.items_recipes.recipes.get_by_key(k))
                .map(|r| r.desc.as_str())
                .filter(|s| !s.is_empty())
        })
        .or_else(|| {
            tpl.and_then(|k| gd.items_herbs.herbs.get_by_key(k))
                .map(|h| h.desc.as_str())
                .filter(|s| !s.is_empty())
        })
        .or_else(|| {
            tpl.and_then(|k| gd.items_treasures.get_by_key(k))
                .map(|t| t.desc.as_str())
                .filter(|s| !s.is_empty())
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let reserved_sealing = sealing_item_id == Some(it.id.as_str())
        || it.extras.get("reserved_sealing").and_then(Value::as_bool) == Some(true);
    let consigned_place_name = if consigned {
        it.consigned_auction_id
            .as_deref()
            .and_then(|aid| {
                parse_prefixed_id::<AuctionId>("a", aid)
                    .or_else(|| aid.trim().parse::<AuctionId>().ok())
            })
            .and_then(|aid| db.auctions.get(aid))
            .and_then(|auc| place_name(db, Some(auc.place_id.as_str())))
            .or_else(|| {
                it.extras
                    .get("consigned_place_name")
                    .and_then(Value::as_str)
                    .map(str::to_owned)
            })
            .or_else(|| place_name(db, it.origin_market.as_deref()))
    } else {
        None
    };
    let npc_cap_ratio = it
        .extras
        .get("npc_cap_ratio")
        .and_then(Value::as_f64)
        .or_else(|| {
            if sim_world::economy::outbound::is_spent_phu_bao(it) {
                Some(0.25)
            } else if it.market_bought == Some(true) {
                Some(0.50)
            } else {
                None
            }
        });
    let sect_owner_id = it
        .extras
        .get("sect_owner_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let contraband_tag = it
        .extras
        .get("contraband_tag")
        .and_then(Value::as_str)
        .or_else(|| {
            it.extras
                .get("contraband_tags")
                .and_then(Value::as_array)
                .and_then(|a| a.first())
                .and_then(Value::as_str)
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let is_forbidden_outside = forbidden_here
        || it
            .extras
            .get("is_forbidden_outside")
            .or_else(|| it.extras.get("forbidden_outside"))
            .and_then(Value::as_bool)
            == Some(true)
        || (sect_owner_id.is_some() && matches!(k_low, "manual" | "cong_phap"));

    let modifiers: Vec<String> = items::all_lines(it)
        .iter()
        .map(|line| {
            super::format_single_stat_line_scoped(&line.stat, line.value, &line.scope, gd, lang)
        })
        .collect();
    let mut granted = Vec::new();
    let mut push_g = |raw: &str| {
        let t = raw.trim();
        if t.is_empty() {
            return;
        }
        let lbl = gd
            .combat_arts
            .get_by_key(t)
            .map(|a| a.name.clone())
            .unwrap_or_else(|| humanize_stat_or_art_label(t));
        if !granted.contains(&lbl) {
            granted.push(lbl);
        }
    };
    for arr_opt in [&it.arts, &it.reserve_arts, &it.wards] {
        if let Some(arr) = arr_opt.as_ref().and_then(Value::as_array) {
            for v in arr {
                if let Some(s) = v.as_str().or_else(|| {
                    v.get("name")
                        .or_else(|| v.get("id"))
                        .and_then(Value::as_str)
                }) {
                    push_g(s);
                }
            }
        }
    }
    if let Some(c) = cit {
        for a in &c.arts {
            if let Some(s) = a.as_str() {
                push_g(s);
            }
        }
        for w in &c.wards {
            push_g(if w.name.is_empty() { &w.id } else { &w.name });
        }
    }
    if let Some(n) = named_def {
        for a in n.arts.iter().chain(&n.reserve_arts) {
            if let Some(s) = a.as_str() {
                push_g(s);
            }
        }
        for w in &n.wards {
            push_g(if w.name.is_empty() { &w.id } else { &w.name });
        }
    }
    let mut effects = Vec::new();
    let mut push_e = |raw: &str| {
        let t = raw.trim();
        if !t.is_empty() && !effects.iter().any(|e| e == t) {
            effects.push(t.to_owned());
        }
    };
    if let Some(arr) = it.effects.as_ref().and_then(Value::as_array) {
        for v in arr {
            if let Some(s) = v.as_str().or_else(|| {
                v.get("name")
                    .or_else(|| v.get("id"))
                    .and_then(Value::as_str)
            }) {
                push_e(s);
            }
        }
    }
    if let Some(c) = cit {
        for ef in &c.effects {
            if let Some(s) = ef.as_str().or_else(|| {
                ef.get("name")
                    .or_else(|| ef.get("id"))
                    .and_then(DataVal::as_str)
            }) {
                push_e(s);
            }
        }
    }
    if let Some(n) = named_def {
        for ef in &n.effects {
            if let Some(s) = ef.as_str().or_else(|| {
                ef.get("name")
                    .or_else(|| ef.get("id"))
                    .and_then(DataVal::as_str)
            }) {
                push_e(s);
            }
        }
    }

    let mat_def = tpl.and_then(|k| gd.items_materials.get_by_key(k));
    let herb_def = tpl.and_then(|k| gd.items_herbs.herbs.get_by_key(k));
    let base_value = it
        .v_q0
        .or_else(|| mat_def.map(|m| m.base_value))
        .or_else(|| herb_def.map(|h| h.base_value))
        .or_else(|| it.extras.get("base_value").and_then(Value::as_f64));
    let herb_value = if k_low == "herb" {
        tpl.and_then(|k| sim_rules::crafting::herbs::herb_def_from_gd(gd, k))
            .map(|hdef| {
                let eq = sim_rules::crafting::herbs::herb_equiv_params_from_gd(gd);
                sim_core::gmath::round(sim_rules::crafting::herbs::value_at(
                    &hdef,
                    it.age.unwrap_or(0.0),
                    eq,
                ))
                .max(1.0)
            })
            .or(it.value)
    } else {
        None
    };
    let resource_kind = it
        .extras
        .get("resource_kind")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            mat_def
                .map(|m| m.resource_kind.as_str())
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .or_else(|| (k_low == "herb").then(|| "herb".to_owned()));

    ItemCardExtras {
        weight,
        unique,
        known,
        layers,
        provenance,
        lore,
        reserved_sealing,
        consigned_place_name,
        npc_cap_ratio,
        sect_owner_id,
        contraband_tag,
        is_forbidden_outside,
        modifiers,
        granted,
        effects,
        base_value,
        herb_value,
        resource_kind,
    }
}
