//! Side-tree DAG connectivity check split from `side_tree.rs` (`<= 780` LOC).

use std::collections::VecDeque;

use sim_core::OrdMap;
use sim_data::SideTreeTemplateDef;

pub(crate) fn check_side_tree_connectivity(
    tmpl: &SideTreeTemplateDef,
    ranks: &OrdMap<String, u32>,
    removing_id: &str,
) -> Result<(), String> {
    let mut children: OrdMap<String, Vec<&str>> = OrdMap::new();
    let mut roots: Vec<&str> = Vec::new();
    for nd in &tmpl.nodes {
        if nd.parents.is_empty() {
            roots.push(&nd.id);
        } else {
            for p in &nd.parents {
                if let Some(list) = children.get_mut(p) {
                    list.push(&nd.id);
                } else {
                    children.insert(p.clone(), vec![&nd.id]);
                }
            }
        }
    }
    let remain: Vec<&str> = ranks
        .iter()
        .filter(|(k, v)| !k.starts_with("__") && k.as_str() != removing_id && **v >= 1)
        .map(|(k, _)| k.as_str())
        .collect();
    if remain.is_empty() {
        return Ok(());
    }
    let mut visited: Vec<&str> = Vec::new();
    let mut q = VecDeque::new();
    for rid in roots {
        if remain.contains(&rid) && !visited.contains(&rid) {
            visited.push(rid);
            q.push_back(rid);
        }
    }
    while let Some(cur) = q.pop_front() {
        if let Some(ch_list) = children.get(&cur.to_owned()) {
            for &ch in ch_list {
                if remain.contains(&ch) && !visited.contains(&ch) {
                    visited.push(ch);
                    q.push_back(ch);
                }
            }
        }
    }
    if visited.len() < remain.len() {
        return Err(format!(
            "Unallocating '{removing_id}' would disconnect {} downstream side-tree node(s).",
            remain.len() - visited.len()
        ));
    }
    Ok(())
}
