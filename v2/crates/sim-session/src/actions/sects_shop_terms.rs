//! Scripture Pavilion acquisition terms shared by the sect treasury, seasonal shelf, and manual
//! learning (`RC14-5A-09`, `RC15-5A-40`).

use sim_api::Reply;
use sim_data::DataVal;
use sim_world::sects::members::{
    PavilionManualTerms, pavilion_manual_terms, rank_order, teaching_contrib_cost,
};

use crate::actions::{err, item_template_id};

/// Resolves unified Pavilion acquisition terms for a taught formation diagram, sharing exact
/// `pavilion.standing_by_rank` gating with [`pavilion_manual_terms`] (`RC14-5A-09`).
pub(crate) fn pavilion_diagram_terms(
    gd: &sim_data::GameData,
    sect_key: &str,
    diag_id: &str,
) -> Option<PavilionManualTerms> {
    let ddef = gd.crafting_diagrams.diagrams.get_by_key(diag_id)?;
    let entry = gd.sects_teaching.sects.get(sect_key)?.iter().find(|e| {
        e.get("id").and_then(DataVal::as_str) == Some(diag_id)
            || e.get("item_id").and_then(DataVal::as_str) == Some(diag_id)
    })?;
    let req_rank = entry
        .get("rank")
        .and_then(DataVal::as_str)
        .unwrap_or("ngoai_mon")
        .to_owned();
    let default_st = match req_rank.as_str() {
        "noi_mon" | "chap_su" | "chan_truyen" => 15.0,
        "truong_lao" | "thai_thuong" | "retired_head" => 40.0,
        "tong_chu" => 60.0,
        _ => 0.0,
    };
    let req_standing = entry
        .get("standing")
        .and_then(DataVal::as_f64)
        .or_else(|| {
            gd.sects_members
                .config
                .get("pavilion")
                .and_then(|p| p.get("standing_by_rank"))
                .and_then(|m| m.get(&req_rank))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(default_st);
    let contrib_cost = entry
        .get("contribution")
        .or_else(|| entry.get("contrib_cost"))
        .or_else(|| entry.get("cost_contrib"))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| teaching_contrib_cost(gd, ddef.grade as usize));
    Some(PavilionManualTerms {
        req_rank,
        req_standing,
        contrib_cost,
        tier: i64::from(ddef.grade),
    })
}

/// Finds a taught entry across BOTH `sects_teaching.sects` (diagrams) and
/// `sects_teaching.cong_phap` (Công Pháp manuals), returning `(entry, is_cong_phap)`.
pub(super) fn find_taught_entry<'a>(
    gd: &'a sim_data::GameData,
    sect_key: &str,
    id: &str,
) -> Option<(&'a DataVal, bool)> {
    let matches_id = |e: &&DataVal| {
        e.get("id").and_then(DataVal::as_str) == Some(id)
            || e.get("item_id").and_then(DataVal::as_str) == Some(id)
    };
    if let Some(entry) = gd
        .sects_teaching
        .sects
        .get(sect_key)
        .and_then(|list| list.iter().find(matches_id))
    {
        return Some((entry, false));
    }
    if let Some(entry) = gd
        .sects_teaching
        .cong_phap
        .get(sect_key)
        .and_then(|list| list.iter().find(matches_id))
    {
        return Some((entry, true));
    }
    None
}

pub(super) fn check_pavilion_terms(
    my_rank: &str,
    have_standing: f64,
    terms: &PavilionManualTerms,
) -> Result<(), Box<Reply>> {
    if sim_world::sects::members::rank_order(my_rank)
        < sim_world::sects::members::rank_order(&terms.req_rank)
    {
        return Err(Box::new(err(
            "rank_too_low",
            format!("Requires rank {}.", terms.req_rank),
        )));
    }
    if have_standing + 1e-9 < terms.req_standing {
        return Err(Box::new(err(
            "insufficient_standing",
            format!(
                "Requires standing {:.0} (have {have_standing:.0}).",
                terms.req_standing
            ),
        )));
    }
    Ok(())
}

/// Buyer facts checked by the Pavilion gates.
pub(super) struct PavilionBuyer<'a> {
    pub(super) sect_key: &'a str,
    pub(super) rank: &'a str,
    pub(super) realm: i64,
    pub(super) formation_skill: i64,
    pub(super) standing: f64,
}

/// Lowest rank allowed to buy treasury goods of `rarity` (`treasury_stock_for` shelf rule).
fn min_rank_for_rarity(rarity: i64) -> &'static str {
    if rarity >= 5 {
        "truong_lao"
    } else if rarity >= 3 {
        "noi_mon"
    } else {
        "ngoai_mon"
    }
}

/// Applies the shelf's rank, standing, realm, and skill gates to a direct purchase of an item the
/// sect actually holds (`RC15-5A-40`), so real treasury stock is no looser than seasonal stock.
pub(super) fn check_treasury_item(
    gd: &sim_data::GameData,
    buyer: &PavilionBuyer<'_>,
    it: &sim_data::ItemRecord,
) -> Result<(), Box<Reply>> {
    let need = min_rank_for_rarity(it.rarity.unwrap_or(1));
    if rank_order(buyer.rank) < rank_order(need) {
        return Err(Box::new(err(
            "rank_too_low",
            format!("Requires rank {need}."),
        )));
    }
    let tpl = item_template_id(it);
    let id_or = |v: &Option<String>| {
        v.clone()
            .filter(|s| !s.is_empty())
            .unwrap_or(tpl.to_owned())
    };
    let terms = match it.kind.as_deref() {
        Some("cong_phap") => pavilion_manual_terms(gd, buyer.sect_key, &id_or(&it.tech_id)),
        Some("diagram_manual") => {
            let diag = id_or(&it.diagram_id);
            if let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(&diag) {
                let min_of = |k: &str| ddef.fields.get(k).and_then(DataVal::as_i64).unwrap_or(0);
                if buyer.realm < min_of("realm_min") {
                    return Err(Box::new(err(
                        "realm_too_low",
                        format!("Needs realm {}.", min_of("realm_min")),
                    )));
                }
                if buyer.formation_skill < min_of("skill_min") {
                    return Err(Box::new(err(
                        "skill_too_low",
                        format!("Needs Trận Pháp level {}.", min_of("skill_min")),
                    )));
                }
            }
            pavilion_diagram_terms(gd, buyer.sect_key, &diag)
        }
        _ => None,
    };
    terms.map_or(Ok(()), |t| {
        check_pavilion_terms(buyer.rank, buyer.standing, &t)
    })
}
