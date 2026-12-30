//! Deterministic rotating seasonal Sect Treasury catalog (`sect_economy.gd:600-840`).
//!
//! Generates `3..=6` sect-specialty herbs, cleansing/respec pills, refining materials, and
//! breakthrough sub-ingredients purchasable with Sect Contribution + Spirit Stones (`IC-M2-07`).

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PlaceId, RegionId, gmath};
use sim_data::{DataVal, GameData, HerbDef, MaterialDef, RecipeDef, SectRecord};
use sim_rules::crafting::herbs::{HerbDef as RuleHerbDef, HerbEquivParams, equivalents_at};
use sim_state::{WorldDb, parse_prefixed_id};

use super::economy_treasury_cfg::{BreakthroughSubSpec, CleansingPillSpec, TreasuryCatalogCfg};
use crate::economy::goods::band_of;
use crate::economy::world_economy::kind_of_class;

/// One seasonal item offered in a sect's Treasury Shop (`IC-M2-07` locked 18-field schema).
#[derive(Debug, Clone, PartialEq)]
pub struct TreasuryStockEntry {
    pub item_id: String,
    pub category: String,
    pub name: String,
    pub kind: String,
    pub template_id: Option<String>,
    pub qty: u32,
    pub age: Option<f64>,
    pub quality: Option<i64>,
    pub rarity: i64,
    pub min_rank: String,
    pub cost_lt: f64,
    pub cost_contrib: f64,
    pub stock: Option<u32>,
    pub min_realm: i32,
    pub min_skill: i32,
    pub bound: bool,
    pub market_value: f64,
    pub p_loc: f64,
}

fn herb_equiv_params(gd: &GameData) -> HerbEquivParams {
    let mut params = HerbEquivParams::default();
    let eq = &gd.items_herbs.equivalent;
    if let Some(v) = eq.get("s").and_then(DataVal::as_f64) {
        params.s = v;
    }
    if let Some(v) = eq.get("x_k").and_then(DataVal::as_f64) {
        params.x_k = v;
    }
    if let Some(v) = eq.get("d").and_then(DataVal::as_f64) {
        params.d = v;
    }
    if let Some(v) = eq
        .get("K_y")
        .or_else(|| eq.get("k_y"))
        .and_then(DataVal::as_f64)
    {
        params.k_y = v;
    }
    if let Some(v) = eq
        .get("D_y")
        .or_else(|| eq.get("d_y"))
        .and_then(DataVal::as_f64)
    {
        params.d_y = v;
    }
    params
}

fn herb_value_at(h: &HerbDef, age: f64, params: HerbEquivParams) -> i64 {
    let els = herb_elements_of(h);
    let rule_h = RuleHerbDef {
        id: h.id.clone(),
        name: h.name.clone(),
        elements: els,
        rarity: i64::from(h.rarity.max(1)),
        base_value: h.base_value.max(1.0),
        mature_years: h.mature_years.max(1.0),
        seed_price: h.seed_price as i64,
    };
    let eq = equivalents_at(&rule_h, age.max(0.0), params);
    gmath::round(h.base_value.max(1.0) * eq).max(1.0) as i64
}

fn herb_elements_of(h: &HerbDef) -> Vec<String> {
    if !h.elements.is_empty() {
        h.elements.clone()
    } else if !h.element.is_empty() {
        vec![h.element.clone()]
    } else {
        Vec::new()
    }
}

fn breakthrough_main_herbs(gd: &GameData) -> OrdMap<String, bool> {
    let mut barred = OrdMap::new();
    for (_, _, r) in gd.items_recipes.recipes.iter() {
        if r.effect.get("type").and_then(DataVal::as_str) != Some("breakthrough") {
            continue;
        }
        let mut main_herb = String::new();
        let mut most = -1.0_f64;
        for ing in &r.ingredients {
            let Some(herb) = ing
                .extra
                .get("herb")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let qty = ing
                .extra
                .get("qty")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let min_age = ing
                .extra
                .get("min_age")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let years = qty * min_age;
            if years > most {
                most = years;
                main_herb = herb.to_owned();
            }
        }
        if !main_herb.is_empty() {
            barred.insert(main_herb, true);
        }
    }
    barred
}

fn base_elements_of(gd: &GameData, sect: &SectRecord) -> Vec<String> {
    let raw: Vec<String> = if !sect.lineage_elements.is_empty() {
        sect.lineage_elements.clone()
    } else if let Some(val) = sect.extras.get("lineage_elements") {
        val.as_array()
            .map(|arr| {
                arr.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default()
    } else {
        sect.leans.clone()
    };
    let has_table = !gd.character_elements.elements.is_empty();
    raw.into_iter()
        .filter(|id| {
            if has_table {
                gd.character_elements.elements.contains_key(id.as_str())
            } else {
                matches!(id.as_str(), "kim" | "moc" | "thuy" | "hoa" | "tho")
            }
        })
        .collect()
}

fn archetype_for_sect(gd: &GameData, sect: &SectRecord) -> String {
    let presets = &gd.sects_members.archetype_dials;
    if presets.is_empty() {
        return String::new();
    }
    let from_arch = sect
        .extras
        .get("archetype")
        .and_then(Value::as_str)
        .unwrap_or("");
    let from_doc = sect.doctrine.as_ref().and_then(Value::as_str).unwrap_or("");
    let from_key = if !sect.key.is_empty() {
        gd.sects_members
            .sect_archetypes
            .get(sect.key.as_str())
            .map_or("", String::as_str)
    } else {
        ""
    };
    for cand in [from_arch, from_doc, from_key] {
        if !cand.is_empty() && presets.contains_key(cand) {
            return cand.to_owned();
        }
    }
    String::new()
}

fn min_rank_for_rarity(rarity: i64) -> &'static str {
    if rarity >= 5 {
        "truong_lao"
    } else if rarity >= 3 {
        "noi_mon"
    } else {
        "ngoai_mon"
    }
}

fn raw_class_for(gd: &GameData, kind: &str, tpl: &str, rarity: i64) -> (String, String) {
    let band = band_of(rarity.clamp(1, 6) as u32);
    if kind == "herb" {
        return (format!("herb{band}"), "herb".to_owned());
    }
    let rk = gd
        .map_resources
        .config
        .get("resource_kind")
        .and_then(|m| m.get(tpl))
        .and_then(DataVal::as_str)
        .map(str::to_owned)
        .or_else(|| {
            gd.items_materials
                .get_by_key(tpl)
                .map(|m| m.resource_kind.clone())
        })
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "material".to_owned());
    (format!("{rk}{band}"), rk)
}

fn crafted_class_for(gd: &GameData, kind: &str, unit_val: f64) -> (String, String) {
    let edges = if gd.items_rarity.pill_band_edges.is_empty() {
        &[20, 150, 1_500, 8_000, 60_000][..]
    } else {
        gd.items_rarity.pill_band_edges.as_slice()
    };
    let tier = 1 + edges.iter().filter(|&&e| f64::from(e) < unit_val).count();
    let cid = format!("{kind}{tier}");
    let fk = kind_of_class(&cid).to_owned();
    (cid, fk)
}

fn live_p_loc_for_item(
    gd: &GameData,
    sect: &SectRecord,
    kind: &str,
    tpl: &str,
    rarity: i64,
    unit_val: i64,
    db: &WorldDb,
) -> f64 {
    let is_raw = kind == "herb" || kind == "material";
    let (cid, fallback_k) = if is_raw && !tpl.is_empty() {
        raw_class_for(gd, kind, tpl, rarity)
    } else if !is_raw {
        crafted_class_for(gd, kind, unit_val as f64)
    } else {
        (String::new(), kind.to_owned())
    };
    let mut p_loc = 1.0_f64;
    if !db.markets.is_empty() {
        let rid_opt = sect
            .hq_place_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|pid| db.places.get(pid))
            .and_then(|pl| pl.region_id.as_deref())
            .filter(|s| !s.is_empty())
            .or_else(|| sect.regions.first().map(String::as_str));
        if let Some(rid_s) = rid_opt
            && let Some(rid) = parse_prefixed_id::<RegionId>("r", rid_s)
            && let Some(reg) = db.regions.get(rid)
            && let Some(Value::Object(pi)) = reg.price_index.as_ref()
            && !pi.is_empty()
        {
            if let Some(v) = pi.get(&cid).and_then(Value::as_f64) {
                p_loc = v;
            } else if let Some(v) = pi.get(&fallback_k).and_then(Value::as_f64) {
                p_loc = v;
            }
        }
    } else if let Some(Value::Object(lpi)) = sect.extras.get("local_price_index")
        && !lpi.is_empty()
    {
        if let Some(v) = lpi.get(&cid).and_then(Value::as_f64) {
            p_loc = v;
        } else if let Some(v) = lpi.get(&fallback_k).and_then(Value::as_f64) {
            p_loc = v;
        }
    }
    p_loc.max(1.0)
}

fn max_sell_total_for(gd: &GameData, is_raw: bool, unit_val: i64, p_loc: f64, qty: u32) -> i64 {
    let Some(shop) = gd.economy.sections.get("shop") else {
        return 0;
    };
    let mg_city = shop
        .get("mg_sell")
        .and_then(|m| m.get("city"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let mg_gs = shop
        .get("mg_sell")
        .and_then(|m| m.get("great_seat"))
        .and_then(DataVal::as_f64)
        .unwrap_or(mg_city);
    let mg_max = mg_city.max(mg_gs);
    let unit_sell = if is_raw {
        let sr_raw = shop.get("sr_raw").and_then(DataVal::as_f64).unwrap_or(0.90);
        let bm_raw = shop.get("bm_raw").and_then(DataVal::as_f64).unwrap_or(1.10);
        let eff_ceil = crate::economy::raw_sell_eff_ceil(bm_raw, sr_raw);
        gmath::floori((unit_val as f64) * p_loc * eff_ceil * mg_max + 1e-6).max(1)
    } else {
        let sr_fin = shop.get("sr_fin").and_then(DataVal::as_f64).unwrap_or(0.60);
        let f_sell_ceil = shop
            .get("f_sell_ceil")
            .and_then(DataVal::as_f64)
            .unwrap_or(1.32);
        gmath::floori((unit_val as f64) * p_loc * (sr_fin * f_sell_ceil) * mg_max + 1e-6).max(1)
    };
    unit_sell * i64::from(qty)
}

struct DraftTreasuryItem {
    category: &'static str,
    kind: &'static str,
    template: String,
    name: String,
    qty: u32,
    age: Option<f64>,
    quality: Option<i64>,
    rarity: i64,
    unit_val: i64,
}

struct TreasuryEntryCtx<'a> {
    gd: &'a GameData,
    tcfg: &'a TreasuryCatalogCfg,
    sid: &'a str,
    abs_season: i64,
    sect: &'a SectRecord,
    db: &'a WorldDb,
}

fn make_treasury_entry(
    ctx: &TreasuryEntryCtx<'_>,
    slot_idx: usize,
    item: DraftTreasuryItem,
) -> TreasuryStockEntry {
    let qty = item.qty.max(1);
    let unit_val = item.unit_val.max(1);
    let total_val = (unit_val * i64::from(qty)).max(1);
    let is_raw = item.kind == "herb" || item.kind == "material";
    let stone_share = if is_raw {
        ctx.tcfg.raw_stone_share
    } else {
        ctx.tcfg.stone_share
    };
    let min_stone = ctx.tcfg.min_stone_cost.max(1);
    let min_contrib = ctx.tcfg.min_contrib_cost.max(1);
    let p_loc = live_p_loc_for_item(
        ctx.gd,
        ctx.sect,
        item.kind,
        &item.template,
        item.rarity,
        unit_val,
        ctx.db,
    );
    let max_sell = max_sell_total_for(ctx.gd, is_raw, unit_val, p_loc, qty);
    let raw_stone = gmath::ceili((total_val as f64) * stone_share);
    let stone_cost = min_stone.max(raw_stone).max(max_sell);
    let contrib_cost =
        min_contrib.max(gmath::round((total_val as f64) * ctx.tcfg.contrib_share) as i64);
    TreasuryStockEntry {
        item_id: format!("{}:{}:{slot_idx}", ctx.sid, ctx.abs_season),
        category: item.category.to_owned(),
        name: if item.name.is_empty() {
            item.template.clone()
        } else {
            item.name
        },
        kind: item.kind.to_owned(),
        template_id: Some(item.template),
        qty,
        age: item.age,
        quality: item.quality,
        rarity: item.rarity,
        min_rank: min_rank_for_rarity(item.rarity).to_owned(),
        cost_lt: stone_cost as f64,
        cost_contrib: contrib_cost as f64,
        stock: Some(1),
        min_realm: 0,
        min_skill: 0,
        bound: false,
        market_value: total_val as f64,
        p_loc,
    }
}

fn pick_specialty_herb(
    gd: &GameData,
    rng: &mut GodotPcg32,
    elems: &[String],
    max_rarity: i64,
    barred: &OrdMap<String, bool>,
    exclude: &OrdMap<String, bool>,
    params: HerbEquivParams,
) -> Option<DraftTreasuryItem> {
    let mut pool: Vec<&HerbDef> = Vec::new();
    for (_, _, h) in gd.items_herbs.herbs.iter() {
        if h.id.is_empty()
            || exclude.contains_key(&h.id)
            || barred.contains_key(&h.id)
            || i64::from(h.rarity.max(1)) > max_rarity
        {
            continue;
        }
        if elems.is_empty() {
            pool.push(h);
        } else {
            let hels = herb_elements_of(h);
            if elems.iter().any(|e| hels.iter().any(|he| he == e)) {
                pool.push(h);
            }
        }
    }
    if pool.is_empty() {
        for (_, _, h) in gd.items_herbs.herbs.iter() {
            if !h.id.is_empty()
                && !exclude.contains_key(&h.id)
                && !barred.contains_key(&h.id)
                && i64::from(h.rarity.max(1)) <= max_rarity
            {
                pool.push(h);
            }
        }
    }
    if pool.is_empty() {
        return None;
    }
    pool.sort_by(|a, b| a.id.cmp(&b.id));
    let chosen = pool[(rng.randi() as usize) % pool.len()];
    let mat_yrs = chosen.mature_years.max(1.0);
    let raw_age = mat_yrs * f64::from(rng.randf_range(1.0, 1.5));
    let age = gmath::round(raw_age * 2.0) * 0.5;
    let unit_val = herb_value_at(chosen, age, params);
    Some(DraftTreasuryItem {
        category: "specialty_herb",
        kind: "herb",
        template: chosen.id.clone(),
        name: chosen.name.clone(),
        qty: 1,
        age: Some(age),
        quality: None,
        rarity: i64::from(chosen.rarity.max(1)),
        unit_val,
    })
}

fn pick_refining_material(
    gd: &GameData,
    rng: &mut GodotPcg32,
    elems: &[String],
    archetype: &str,
    max_rarity: i64,
    exclude: &OrdMap<String, bool>,
) -> Option<DraftTreasuryItem> {
    let prefer_kind = if archetype == "beast_taming" {
        "beast"
    } else if archetype == "artisan_forge" {
        "ore"
    } else {
        ""
    };
    let mut pool: Vec<&MaterialDef> = Vec::new();
    for (_, _, m) in gd.items_materials.iter() {
        if m.id.is_empty() || exclude.contains_key(&m.id) || i64::from(m.rarity.max(1)) > max_rarity
        {
            continue;
        }
        let rk_match = !prefer_kind.is_empty() && m.resource_kind == prefer_kind;
        let el_match =
            !elems.is_empty() && !m.element.is_empty() && elems.iter().any(|e| e == &m.element);
        if rk_match || el_match {
            pool.push(m);
        }
    }
    if pool.is_empty() {
        for (_, _, m) in gd.items_materials.iter() {
            if !m.id.is_empty()
                && !exclude.contains_key(&m.id)
                && i64::from(m.rarity.max(1)) <= max_rarity
            {
                pool.push(m);
            }
        }
    }
    if pool.is_empty() {
        return None;
    }
    pool.sort_by(|a, b| a.id.cmp(&b.id));
    let chosen = pool[(rng.randi() as usize) % pool.len()];
    let rar = i64::from(chosen.rarity.max(1));
    let qty = if rar <= 1 {
        3
    } else if rar == 2 {
        2
    } else {
        1
    };
    Some(DraftTreasuryItem {
        category: "refining_material",
        kind: "material",
        template: chosen.id.clone(),
        name: chosen.name.clone(),
        qty,
        age: None,
        quality: None,
        rarity: rar,
        unit_val: gmath::round(chosen.base_value.max(1.0)).max(1.0) as i64,
    })
}

fn pill_unit_value(r: &RecipeDef, quality: i64) -> i64 {
    gmath::floori(r.price.max(1.0) * (1.0 + 0.5 * (quality.clamp(0, 3) as f64))).max(1)
}

/// Deterministic seasonal Sect Treasury catalog for `sect` at `abs_season` (`IC-M2-07`).
///
/// Generates `3..=6` rotating sect-specialty herbs, cleansing/respec pills, refining materials,
/// and breakthrough sub-ingredients purchasable with Sect Contribution + Spirit Stones.
#[must_use]
pub fn treasury_stock_for(
    sect: &SectRecord,
    abs_season: i64,
    gd: &GameData,
    db: &WorldDb,
) -> Vec<TreasuryStockEntry> {
    let sid = if !sect.id.is_empty() {
        sect.id.as_str()
    } else if !sect.key.is_empty() {
        sect.key.as_str()
    } else {
        ""
    };
    if sid.is_empty() {
        return Vec::new();
    }
    let tcfg = TreasuryCatalogCfg::from_game_data(gd);
    let slot_min = tcfg.slot_min.clamp(3, 6);
    let slot_max = tcfg.slot_max.clamp(slot_min, 6);
    let is_great = sect.kind.as_deref() == Some("great");
    let inst_lv = sect
        .levels
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get("institutions"))
        .and_then(Value::as_i64)
        .unwrap_or(if is_great { 2 } else { 1 });
    let target_slots = ((if is_great { 4 } else { 3 })
        + i64::from(inst_lv >= 3)
        + i64::from(is_great && inst_lv >= 5))
    .clamp(slot_min, slot_max) as usize;
    let max_rarity = (2 + (inst_lv / 2) + i64::from(is_great)).clamp(2, 5);
    let mut rng = GodotPcg32::keyed_str(&format!("sect_treasury:{sid}:{abs_season}"));
    let elems = base_elements_of(gd, sect);
    let arch = archetype_for_sect(gd, sect);
    let barred_bt = breakthrough_main_herbs(gd);
    let params = herb_equiv_params(gd);
    let mut used_herbs: OrdMap<String, bool> = OrdMap::new();
    let mut used_mats: OrdMap<String, bool> = OrdMap::new();
    let mut out = Vec::with_capacity(target_slots);
    let entry_ctx = TreasuryEntryCtx {
        gd,
        tcfg: &tcfg,
        sid,
        abs_season,
        sect,
        db,
    };

    // Slot 1: Sect-specialty herb.
    if let Some(herb) = pick_specialty_herb(
        gd,
        &mut rng,
        &elems,
        max_rarity,
        &barred_bt,
        &used_herbs,
        params,
    ) {
        used_herbs.insert(herb.template.clone(), true);
        out.push(make_treasury_entry(&entry_ctx, out.len(), herb));
    }

    // Slot 2: Cleansing / respec pill.
    let pill_pool: Vec<(&CleansingPillSpec, &RecipeDef)> = tcfg
        .cleansing_pills
        .iter()
        .filter(|pd| pd.min_institutions <= inst_lv)
        .filter_map(|pd| gd.items_recipes.recipes.get_by_key(&pd.id).map(|r| (pd, r)))
        .collect();
    if !pill_pool.is_empty() {
        let (chosen_p, rec) = pill_pool[(rng.randi() as usize) % pill_pool.len()];
        let p_rar = (1 + chosen_p.min_institutions).clamp(1, 5);
        out.push(make_treasury_entry(
            &entry_ctx,
            out.len(),
            DraftTreasuryItem {
                category: "cleansing_pill",
                kind: "pill",
                template: chosen_p.id.clone(),
                name: rec.name.clone(),
                qty: chosen_p.qty.max(1),
                age: None,
                quality: Some(chosen_p.quality),
                rarity: p_rar,
                unit_val: pill_unit_value(rec, chosen_p.quality),
            },
        ));
    }

    // Slot 3: Refining material.
    if let Some(mat) = pick_refining_material(gd, &mut rng, &elems, &arch, max_rarity, &used_mats) {
        used_mats.insert(mat.template.clone(), true);
        out.push(make_treasury_entry(&entry_ctx, out.len(), mat));
    }

    // Slot 4: Breakthrough sub-ingredient (never breakthrough main herbs; dedup against `used_herbs`).
    if out.len() < target_slots {
        let bt_all: Vec<(&BreakthroughSubSpec, &HerbDef)> = tcfg
            .breakthrough_sub_ingredients
            .iter()
            .filter(|bd| !barred_bt.contains_key(&bd.herb_id) && bd.min_institutions <= inst_lv)
            .filter_map(|bd| {
                gd.items_herbs
                    .herbs
                    .get_by_key(&bd.herb_id)
                    .map(|h| (bd, h))
            })
            .collect();
        let bt_dedup: Vec<(&BreakthroughSubSpec, &HerbDef)> = bt_all
            .iter()
            .copied()
            .filter(|(bd, _)| !used_herbs.contains_key(&bd.herb_id))
            .collect();
        let bt_pool = if !bt_dedup.is_empty() {
            bt_dedup
        } else {
            bt_all
        };
        if !bt_pool.is_empty() {
            let (chosen_b, hdef) = bt_pool[(rng.randi() as usize) % bt_pool.len()];
            used_herbs.insert(chosen_b.herb_id.clone(), true);
            let age = chosen_b.age.max(0.0);
            let unit_val = herb_value_at(hdef, age, params);
            out.push(make_treasury_entry(
                &entry_ctx,
                out.len(),
                DraftTreasuryItem {
                    category: "breakthrough_ingredient",
                    kind: "herb",
                    template: chosen_b.herb_id.clone(),
                    name: hdef.name.clone(),
                    qty: 1,
                    age: Some(age),
                    quality: None,
                    rarity: i64::from(hdef.rarity.max(1)),
                    unit_val,
                },
            ));
        }
    }

    // Slot 5: Element purity pill matching sect lineage, or second specialty herb.
    if out.len() < target_slots {
        let ep_cands: Vec<(&String, &RecipeDef)> = elems
            .iter()
            .filter_map(|e| tcfg.element_purity_pills.get(e))
            .filter_map(|epid| gd.items_recipes.recipes.get_by_key(epid).map(|r| (epid, r)))
            .collect();
        if !ep_cands.is_empty() {
            let (epid, rec) = ep_cands[(rng.randi() as usize) % ep_cands.len()];
            out.push(make_treasury_entry(
                &entry_ctx,
                out.len(),
                DraftTreasuryItem {
                    category: "cleansing_pill",
                    kind: "pill",
                    template: epid.clone(),
                    name: rec.name.clone(),
                    qty: 1,
                    age: None,
                    quality: Some(1),
                    rarity: 3,
                    unit_val: pill_unit_value(rec, 1),
                },
            ));
        } else if let Some(h2) = pick_specialty_herb(
            gd,
            &mut rng,
            &elems,
            max_rarity,
            &barred_bt,
            &used_herbs,
            params,
        ) {
            used_herbs.insert(h2.template.clone(), true);
            out.push(make_treasury_entry(&entry_ctx, out.len(), h2));
        }
    }

    // Slot 6: Second refining material.
    if out.len() < target_slots
        && let Some(m2) =
            pick_refining_material(gd, &mut rng, &elems, &arch, max_rarity, &used_mats)
    {
        out.push(make_treasury_entry(&entry_ctx, out.len(), m2));
    }

    out
}
