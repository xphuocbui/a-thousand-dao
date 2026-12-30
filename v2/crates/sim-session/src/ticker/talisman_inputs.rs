//! Smart material/catalyst picker, variant purity, and sect Talisman Hall seat-bonus helpers
//! for normal talisman drawing (`RC16-5B-08`, oracle `talismans.gd:225-390, 884-1110`).

use serde_json::Value;
use sim_core::{ItemId, SectId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::LinhCan;
use sim_state::WorldDb;

/// Selected structural substrate stacks + optional decoupled elemental catalyst for `DrawTalisman`.
pub(super) struct PickedTalismanInputs {
    pub(super) structural: Vec<(ItemId, f64, f64)>,
    pub(super) catalyst: Option<(ItemId, f64, f64)>,
}

impl PickedTalismanInputs {
    /// Returns all consumed stacks (structural substrate + optional catalyst).
    pub(super) fn all_consumed(&self) -> Vec<(ItemId, f64, f64)> {
        let mut out = self.structural.clone();
        if let Some(cat) = self.catalyst {
            out.push(cat);
        }
        out
    }
}

/// Returns the `talisman_success` bonus contributed by the player's sect seat Talisman Hall
/// (`talismans.gd:225-244`, Rule 4 non-stacking with home Spirit-Brush Altar).
pub(super) fn seat_hall_talisman_success(
    gd: &GameData,
    db: &WorldDb,
    person: &PersonRecord,
) -> f64 {
    let Some(sid) = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<SectId>().ok())
    else {
        return 0.0;
    };
    let Some(sect) = db.sects.get(sid) else {
        return 0.0;
    };
    if person.location_id.as_deref() != sect.hq_place_id.as_deref()
        || sect.hq_place_id.as_deref().is_none_or(str::is_empty)
    {
        return 0.0;
    }
    let hall_defs = crate::views::fight::fight_compile::fight_compile_sheet::build_hall_defs(gd);
    let sect_halls = crate::views::fight::fight_compile::fight_compile_sheet::collect_sect_halls(
        person, db, gd, &hall_defs,
    );
    let mut total = 0.0_f64;
    for (hall_id, &lv) in sect_halls.iter() {
        if lv <= 0.0 {
            continue;
        }
        if let Some(hdef) = hall_defs.get(hall_id) {
            let per = hdef
                .seat_stats
                .get("talisman_success")
                .copied()
                .unwrap_or(0.0);
            if per > 0.0 {
                total += per * lv;
            }
        }
    }
    total
}

/// Union of `linh_can.variant_parents` and `character_elements.variants[].requires` for `element`.
pub(super) fn variant_constituents(gd: &GameData, element: &str) -> Vec<String> {
    if element.is_empty() {
        return Vec::new();
    }
    let mut out = sim_rules::character::linh_can::variant_parents(gd, element);
    for v in &gd.character_elements.variants {
        if v.get("id").and_then(DataVal::as_str) != Some(element) {
            continue;
        }
        if let Some(reqs) = v.get("requires").and_then(DataVal::as_list) {
            for r in reqs {
                if let Some(s) = r.as_str().filter(|s| !s.is_empty())
                    && !out.iter().any(|x| x == s)
                {
                    out.push(s.to_owned());
                }
            }
        }
    }
    out
}

/// Matching-element purity `Elem_match` including variant constituent roots (`talismans.gd:263-270`).
pub(crate) fn element_match_purity(gd: &GameData, lc: &LinhCan, element: &str) -> f64 {
    if element.is_empty() {
        return 0.0;
    }
    let mut best = lc.purity(element).max(0.0);
    for base_e in variant_constituents(gd, element) {
        best = best.max(lc.purity(&base_e));
    }
    best
}

fn input_matches_element(gd: &GameData, item_elems: &[String], target: &str) -> bool {
    if target.is_empty() {
        return true;
    }
    let mut accepted = vec![target.to_owned()];
    for base_e in variant_constituents(gd, target) {
        if !accepted.iter().any(|x| x == &base_e) {
            accepted.push(base_e);
        }
    }
    item_elems
        .iter()
        .any(|e| !e.is_empty() && accepted.iter().any(|a| a.eq_ignore_ascii_case(e)))
}

#[derive(Clone)]
struct MatRow {
    iid: ItemId,
    rarity: i64,
    unit_v: f64,
    qty: f64,
    is_match: bool,
    origin_market: String,
}

struct HerbCatRow {
    iid: ItemId,
    unit_v: f64,
    age: f64,
    origin_market: String,
}

fn cmp_mat_plain(a: &MatRow, b: &MatRow) -> std::cmp::Ordering {
    a.rarity
        .cmp(&b.rarity)
        .then_with(|| a.unit_v.total_cmp(&b.unit_v))
        .then_with(|| a.origin_market.cmp(&b.origin_market))
        .then_with(|| a.iid.cmp_numeric(b.iid))
}

fn cmp_mat_prefer_match(a: &MatRow, b: &MatRow) -> std::cmp::Ordering {
    a.rarity
        .cmp(&b.rarity)
        .then_with(|| b.is_match.cmp(&a.is_match))
        .then_with(|| a.unit_v.total_cmp(&b.unit_v))
        .then_with(|| a.origin_market.cmp(&b.origin_market))
        .then_with(|| a.iid.cmp_numeric(b.iid))
}

fn fill_structural(
    pool: &[MatRow],
    req_v: f64,
    prefer_match: bool,
) -> (Vec<(ItemId, f64, f64)>, f64, bool) {
    if req_v <= 0.0 {
        return (Vec::new(), 0.0, false);
    }
    let mut sorted = pool.to_vec();
    if prefer_match {
        sorted.sort_by(cmp_mat_prefer_match);
    } else {
        sorted.sort_by(cmp_mat_plain);
    }
    let mut picked = Vec::new();
    let mut covered = 0.0_f64;
    let mut has_match = false;
    for m in &sorted {
        if covered + 1e-9 >= req_v {
            break;
        }
        if m.qty <= 0.0 || m.unit_v <= 0.0 {
            continue;
        }
        let take = ((req_v - covered) / m.unit_v).ceil().min(m.qty);
        if take > 0.0 {
            picked.push((m.iid, take, m.unit_v));
            covered += take * m.unit_v;
            if m.is_match {
                has_match = true;
            }
        }
    }
    (picked, covered, has_match)
}

/// Smart material + elemental catalyst picker matching oracle `talismans.gd:884-1055`.
///
/// Excludes `bound`, `reserved`, `consigned`, `lost`, destroyed items, and `linh_thach_khoang`.
/// Returns `insufficient_materials` when qualifying `rarity >= min_rarity` stock cannot cover
/// `req_v`, and `missing_catalyst` when `tpl_elem` is non-empty and no matching material or
/// unplanted spirit herb exists.
pub(super) fn smart_pick_talisman_inputs(
    db: &WorldDb,
    gd: &GameData,
    owner: &str,
    req_v: f64,
    min_rarity: i64,
    tpl_elem: &str,
) -> Result<PickedTalismanInputs, (&'static str, String)> {
    let mut qual_mats: Vec<MatRow> = Vec::new();
    let mut cat_mats: Vec<MatRow> = Vec::new();
    let mut cat_herbs: Vec<HerbCatRow> = Vec::new();

    for &iid in db.items_by_owner(owner) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.bound == Some(true)
            || it.reserved == Some(true)
            || it.consigned == Some(true)
            || it.lost == Some(true)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            continue;
        }
        let qty = it.qty.unwrap_or(0.0);
        if qty <= 0.0 {
            continue;
        }
        let kind = it.kind.as_deref().unwrap_or("");
        let tpl_key = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| {
                it.template
                    .as_ref()
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            });
        if kind == "material" {
            if tpl_key == Some("linh_thach_khoang") {
                continue;
            }
            let mat_def = tpl_key.and_then(|k| gd.items_materials.get_by_key(k));
            let rar = it
                .rarity
                .or_else(|| mat_def.map(|m| i64::from(m.rarity)))
                .unwrap_or(1);
            let unit_v = it
                .v_q0
                .or(it.value)
                .or_else(|| mat_def.map(|m| m.base_value))
                .unwrap_or(0.0);
            if unit_v <= 0.0 {
                continue;
            }
            let mut elems = Vec::new();
            if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
                elems.push(el.to_owned());
            } else if let Some(md) = mat_def
                && !md.element.is_empty()
            {
                elems.push(md.element.clone());
            }
            let is_match = !tpl_elem.is_empty() && input_matches_element(gd, &elems, tpl_elem);
            let row = MatRow {
                iid,
                rarity: rar,
                unit_v,
                qty,
                is_match,
                origin_market: it.origin_market.clone().unwrap_or_default(),
            };
            if rar >= min_rarity {
                qual_mats.push(row);
            } else if rar >= 1 && is_match {
                cat_mats.push(row);
            }
        } else if kind == "herb"
            && !tpl_elem.is_empty()
            && crate::ticker::helpers::herb_growth::parse_plot_index(it.plot.as_ref()).is_none()
        {
            let herb_def = tpl_key.and_then(|k| gd.items_herbs.herbs.get_by_key(k));
            let mut elems = Vec::new();
            if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
                elems.push(el.to_owned());
            }
            if let Some(arr) = it.elements.as_ref().and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
                        elems.push(s.to_owned());
                    }
                }
            }
            if let Some(hd) = herb_def {
                if !hd.element.is_empty() {
                    elems.push(hd.element.clone());
                }
                elems.extend(hd.elements.iter().cloned());
            }
            if input_matches_element(gd, &elems, tpl_elem) {
                let unit_v = it
                    .v_q0
                    .or(it.value)
                    .or_else(|| herb_def.map(|h| h.base_value))
                    .unwrap_or(1.0)
                    .max(1.0);
                cat_herbs.push(HerbCatRow {
                    iid,
                    unit_v,
                    age: it.age.unwrap_or(0.0),
                    origin_market: it.origin_market.clone().unwrap_or_default(),
                });
            }
        }
    }

    let (mut chosen_mats, covered_v, step1_has_elem) = fill_structural(&qual_mats, req_v, true);
    if covered_v + 1e-9 < req_v {
        return Err((
            "insufficient_materials",
            format!("Need materials worth {req_v:.0} LT (rarity >= {min_rarity})."),
        ));
    }
    let mut chosen_cat: Option<(ItemId, f64, f64)> = None;
    let mut has_elem = tpl_elem.is_empty() || step1_has_elem;

    if !has_elem {
        if !cat_mats.is_empty() {
            cat_mats.sort_by(cmp_mat_plain);
            let cm = &cat_mats[0];
            chosen_cat = Some((cm.iid, 1.0, cm.unit_v));
            has_elem = true;
        } else if !cat_herbs.is_empty() {
            cat_herbs.sort_by(|a, b| {
                a.unit_v
                    .total_cmp(&b.unit_v)
                    .then_with(|| a.age.total_cmp(&b.age))
                    .then_with(|| a.origin_market.cmp(&b.origin_market))
                    .then_with(|| a.iid.cmp_numeric(b.iid))
            });
            let ch = &cat_herbs[0];
            chosen_cat = Some((ch.iid, 1.0, ch.unit_v));
            has_elem = true;
        } else {
            let mut matching_qual: Vec<MatRow> =
                qual_mats.iter().filter(|m| m.is_match).cloned().collect();
            if !matching_qual.is_empty() {
                matching_qual.sort_by(cmp_mat_plain);
                let seed_m = &matching_qual[0];
                let rem_v = (req_v - seed_m.unit_v).max(0.0);
                if rem_v <= 1e-9 {
                    chosen_mats = vec![(seed_m.iid, 1.0, seed_m.unit_v)];
                    has_elem = true;
                } else {
                    let mut minus_one = qual_mats.clone();
                    if let Some(entry) = minus_one.iter_mut().find(|m| m.iid == seed_m.iid) {
                        entry.qty = (entry.qty - 1.0).max(0.0);
                    }
                    let (refill, ref_cov, _) = fill_structural(&minus_one, rem_v, false);
                    if seed_m.unit_v + ref_cov + 1e-9 >= req_v {
                        let mut merged = vec![(seed_m.iid, 1.0, seed_m.unit_v)];
                        for (iid, take, uv) in refill {
                            if let Some(ex) = merged.iter_mut().find(|x| x.0 == iid) {
                                ex.1 += take;
                            } else {
                                merged.push((iid, take, uv));
                            }
                        }
                        chosen_mats = merged;
                        has_elem = true;
                    }
                }
            }
        }
    }

    if !has_elem {
        return Err((
            "missing_catalyst",
            format!("Requires a matching '{tpl_elem}' material or unplanted spirit herb catalyst."),
        ));
    }

    Ok(PickedTalismanInputs {
        structural: chosen_mats,
        catalyst: chosen_cat,
    })
}

/// Request parameters for manual or auto-picked talisman drawing inputs.
pub(super) struct TalismanPickReq<'a> {
    pub(super) owner: &'a str,
    pub(super) req_v: f64,
    pub(super) min_rarity: i64,
    pub(super) tpl_elem: &'a str,
    pub(super) manual_material_ids: Option<&'a [String]>,
    pub(super) catalyst_id: Option<&'a str>,
}

/// Validates and selects user-supplied `manual_material_ids` and/or `catalyst_id` for `DrawTalisman`.
pub(super) fn pick_talisman_inputs_with_manual(
    db: &WorldDb,
    gd: &GameData,
    req: &TalismanPickReq<'_>,
) -> Result<PickedTalismanInputs, (&'static str, String)> {
    let TalismanPickReq {
        owner,
        req_v,
        min_rarity,
        tpl_elem,
        manual_material_ids,
        catalyst_id,
    } = *req;
    let manual_ids: Vec<&str> = manual_material_ids
        .unwrap_or(&[])
        .iter()
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .collect();
    let cat_raw = catalyst_id.map(str::trim).filter(|s| !s.is_empty());
    if manual_ids.is_empty() && cat_raw.is_none() {
        return smart_pick_talisman_inputs(db, gd, owner, req_v, min_rarity, tpl_elem);
    }

    let validate_avail =
        |raw: &str| -> Result<(ItemId, &sim_data::ItemRecord), (&'static str, String)> {
            let Some(iid) = sim_state::parse_prefixed_id::<ItemId>("i", raw) else {
                return Err(("invalid_material", format!("Unknown item '{raw}'.")));
            };
            let Some(it) = db.items.get(iid) else {
                return Err(("invalid_material", format!("Unknown item '{raw}'.")));
            };
            if it.owner_id.as_deref() != Some(owner)
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
                || it.lost == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
                || it.qty.unwrap_or(0.0) <= 0.0
            {
                return Err((
                    "invalid_material",
                    format!("Item '{raw}' is not available."),
                ));
            }
            Ok((iid, it))
        };

    let item_elems =
        |it: &sim_data::ItemRecord, kind: &str, tpl_key: Option<&str>| -> Vec<String> {
            let mut elems = Vec::new();
            if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
                elems.push(el.to_owned());
            }
            if let Some(arr) = it.elements.as_ref().and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
                        elems.push(s.to_owned());
                    }
                }
            }
            if kind == "material" {
                if let Some(md) = tpl_key.and_then(|k| gd.items_materials.get_by_key(k))
                    && !md.element.is_empty()
                {
                    elems.push(md.element.clone());
                }
            } else if kind == "herb"
                && let Some(hd) = tpl_key.and_then(|k| gd.items_herbs.herbs.get_by_key(k))
            {
                if !hd.element.is_empty() {
                    elems.push(hd.element.clone());
                }
                elems.extend(hd.elements.iter().cloned());
            }
            elems
        };

    // 1. Validate explicit catalyst if provided.
    let explicit_cat: Option<(ItemId, f64, f64)> = if let Some(cid_s) = cat_raw {
        let (ciid, cit) = validate_avail(cid_s).map_err(|(_, m)| ("invalid_catalyst", m))?;
        let ckind = cit.kind.as_deref().unwrap_or("");
        let ctpl = cit
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| {
                cit.template
                    .as_ref()
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            });
        if ctpl == Some("linh_thach_khoang")
            || (ckind == "herb"
                && crate::ticker::helpers::herb_growth::parse_plot_index(cit.plot.as_ref())
                    .is_some())
            || !matches!(ckind, "material" | "herb")
        {
            return Err((
                "invalid_catalyst",
                format!("Item '{cid_s}' cannot serve as a catalyst."),
            ));
        }
        let celems = item_elems(cit, ckind, ctpl);
        if !tpl_elem.is_empty() && !input_matches_element(gd, &celems, tpl_elem) {
            return Err((
                "invalid_catalyst",
                format!("Catalyst '{cid_s}' does not match required element '{tpl_elem}'."),
            ));
        }
        let unit_v = cit
            .v_q0
            .or(cit.value)
            .or_else(|| {
                if ckind == "material" {
                    ctpl.and_then(|k| gd.items_materials.get_by_key(k))
                        .map(|m| m.base_value)
                } else {
                    ctpl.and_then(|k| gd.items_herbs.herbs.get_by_key(k))
                        .map(|h| h.base_value)
                }
            })
            .unwrap_or(1.0)
            .max(1.0);
        Some((ciid, 1.0, unit_v))
    } else {
        None
    };

    // 2. Pick structural materials (manual if provided, else smart auto-pick).
    if manual_ids.is_empty() {
        let mut auto = smart_pick_talisman_inputs(db, gd, owner, req_v, min_rarity, tpl_elem)?;
        if let Some((ciid, cq, cv)) = explicit_cat {
            let used_on_cat: f64 = auto
                .structural
                .iter()
                .filter(|(iid, _, _)| *iid == ciid)
                .map(|(_, q, _)| *q)
                .sum();
            let avail_qty = db.items.get(ciid).and_then(|i| i.qty).unwrap_or(0.0);
            if used_on_cat + cq > avail_qty + 1e-9 {
                return Err((
                    "insufficient_materials",
                    "Selected catalyst stack lacks enough quantity.".to_owned(),
                ));
            }
            auto.catalyst = Some((ciid, cq, cv));
        }
        return Ok(auto);
    }

    let mut structural: Vec<(ItemId, f64, f64)> = Vec::new();
    let mut covered = 0.0_f64;
    let mut has_elem = tpl_elem.is_empty() || explicit_cat.is_some();
    for raw in manual_ids {
        if covered + 1e-9 >= req_v {
            break;
        }
        let (iid, it) = validate_avail(raw)?;
        if it.kind.as_deref() != Some("material") {
            return Err((
                "invalid_material",
                format!("Item '{raw}' is not a crafting material."),
            ));
        }
        let tpl_key = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| {
                it.template
                    .as_ref()
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            });
        if tpl_key == Some("linh_thach_khoang") {
            return Err((
                "invalid_material",
                "Linh Thạch Khoáng cannot be used as talisman substrate.".to_owned(),
            ));
        }
        let mat_def = tpl_key.and_then(|k| gd.items_materials.get_by_key(k));
        let rar = it
            .rarity
            .or_else(|| mat_def.map(|m| i64::from(m.rarity)))
            .unwrap_or(1);
        if rar < min_rarity {
            return Err((
                "invalid_material",
                format!("Material '{raw}' rarity {rar} is below required {min_rarity}."),
            ));
        }
        let unit_v = it
            .v_q0
            .or(it.value)
            .or_else(|| mat_def.map(|m| m.base_value))
            .unwrap_or(0.0);
        if unit_v <= 0.0 {
            continue;
        }
        let reserved_for_cat = explicit_cat
            .filter(|(ciid, _, _)| *ciid == iid)
            .map_or(0.0, |(_, cq, _)| cq);
        let already_used: f64 = structural
            .iter()
            .filter(|(x, _, _)| *x == iid)
            .map(|(_, q, _)| *q)
            .sum();
        let avail = (it.qty.unwrap_or(0.0) - reserved_for_cat - already_used).max(0.0);
        if avail <= 0.0 {
            continue;
        }
        let take = ((req_v - covered) / unit_v).ceil().min(avail);
        if take > 0.0 {
            if let Some(ex) = structural.iter_mut().find(|(x, _, _)| *x == iid) {
                ex.1 += take;
            } else {
                structural.push((iid, take, unit_v));
            }
            covered += take * unit_v;
            if !has_elem {
                let elems = item_elems(it, "material", tpl_key);
                if input_matches_element(gd, &elems, tpl_elem) {
                    has_elem = true;
                }
            }
        }
    }
    if covered + 1e-9 < req_v {
        return Err((
            "insufficient_materials",
            format!(
                "Selected materials cover {covered:.0} / {req_v:.0} LT (rarity >= {min_rarity})."
            ),
        ));
    }
    let mut final_cat = explicit_cat;
    if !has_elem
        && let Ok(auto) = smart_pick_talisman_inputs(db, gd, owner, req_v, min_rarity, tpl_elem)
        && let Some((ciid, cq, cv)) = auto.catalyst
    {
        let used: f64 = structural
            .iter()
            .filter(|(x, _, _)| *x == ciid)
            .map(|(_, q, _)| *q)
            .sum();
        let avail = db.items.get(ciid).and_then(|i| i.qty).unwrap_or(0.0);
        if used + cq <= avail + 1e-9 {
            final_cat = Some((ciid, cq, cv));
            has_elem = true;
        }
    }
    if !has_elem {
        return Err((
            "missing_catalyst",
            format!("Requires a matching '{tpl_elem}' material or unplanted spirit herb catalyst."),
        ));
    }
    Ok(PickedTalismanInputs {
        structural,
        catalyst: final_cat,
    })
}
