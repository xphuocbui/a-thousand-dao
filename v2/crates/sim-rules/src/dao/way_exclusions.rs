//! Capstone rival exclusion and shared minor Effect ownership across open Ways (AC-DAO-23).

use sim_data::DaoNodeDef;

use crate::dao::way::{DaoWayCatalog, WayCharState, WayGraph};

/// Iterates `(way, node)` over every open node, in unlock order (v1 `held_shared_minors`).
fn open_nodes<'a>(
    catalog: &'a DaoWayCatalog,
    state: &'a WayCharState,
) -> impl Iterator<Item = (&'a WayGraph, &'a DaoNodeDef)> {
    let unlocked = state.ways_unlocked.iter();
    let rest = state
        .way_nodes_open
        .keys()
        .filter(|wid| !state.ways_unlocked.contains(*wid));
    unlocked
        .chain(rest)
        .filter_map(|wid| Some((catalog.way(wid)?, state.way_nodes_open.get(wid)?)))
        .flat_map(|(w, open)| {
            open.iter()
                .filter_map(move |&nid| w.nodes.get(nid as usize).map(|nd| (w, nd)))
        })
}

pub(super) fn is_shared_minor(nd: &DaoNodeDef) -> bool {
    nd.effect_tier.as_deref() == Some("minor")
        && nd.effect.as_deref().is_some_and(|e| !e.is_empty())
}

/// The Way and node that already grant minor Effect `effect` to `state`, if any (AC-DAO-23).
#[must_use]
pub fn shared_minor_holder(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    effect: &str,
) -> Option<(String, u32)> {
    open_nodes(catalog, state)
        .find(|(_, nd)| is_shared_minor(nd) && nd.effect.as_deref() == Some(effect))
        .map(|(w, nd)| (w.id.clone(), nd.local_id))
}

/// True when capstone `a` names `b` as a rival, by `"<way>:<node>"` reference or by Effect name.
pub(super) fn names_rival(a: &DaoNodeDef, b_way: &str, b: &DaoNodeDef) -> bool {
    a.rivals.iter().any(|r| {
        r.split_once(':')
            .is_some_and(|(w, n)| w == b_way && n.parse() == Ok(b.local_id))
            || b.effect.as_deref().is_some_and(|e| !e.is_empty() && e == r)
    })
}

/// Returns the held capstone that excludes capstone `node_id` of `way_id`, if any.
///
/// Rivalry is symmetric and applies within one Way as well as across Ways.
#[must_use]
pub fn rival_conflict(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    way_id: &str,
    node_id: u32,
) -> Option<(String, u32)> {
    let nd = catalog.way(way_id)?.nodes.get(node_id as usize)?;
    if nd.kind != "K" {
        return None;
    }
    open_nodes(catalog, state)
        .filter(|(_, held)| held.kind == "K")
        .find(|(hw, held)| names_rival(nd, &hw.id, held) || names_rival(held, way_id, nd))
        .map(|(hw, held)| (hw.id.clone(), held.local_id))
}

pub(super) fn rival_error(
    catalog: &DaoWayCatalog,
    w: &WayGraph,
    nid: u32,
    rival: &(String, u32),
) -> (&'static str, String) {
    let (rival_name, rival_way) = catalog.way(&rival.0).map_or_else(
        || (format!("#{}", rival.1), rival.0.clone()),
        |rw| (rw.node_name(rival.1), rw.name.clone()),
    );
    (
        "rival_locked",
        format!(
            "Capstone {} is rival to {rival_name} ({rival_way}).",
            w.node_name(nid)
        ),
    )
}
