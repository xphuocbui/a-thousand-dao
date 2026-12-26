//! Manual teachability, trait-weight, Formula B gift curve, curio filter, active buff,
//! and pair-tie helpers extracted from `interaction::verb_loans` (`<= 780` LOC, `RC6-04-P2-25`).

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::DataVal;
use sim_rules::character::linh_can::LinhCan;
use sim_state::{Holder, WorldDb};

use crate::interaction::verbs::VerbExecReq;

pub(super) fn record_active_buff(
    db: &mut WorldDb,
    actor_id: PersonId,
    source_label: &str,
    stat: &str,
    value: f64,
    expires: i64,
) {
    if let Some(p) = db.people.get_mut(actor_id) {
        let mut buffs = p
            .interaction_buffs
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if let Some(existing) = buffs.iter_mut().find(|b| {
            b.get("source").and_then(Value::as_str) == Some(source_label)
                && b.get("stat").and_then(Value::as_str) == Some(stat)
        }) {
            if let Some(obj) = existing.as_object_mut() {
                obj.insert("value".to_owned(), json!(value));
                obj.insert("expires_season".to_owned(), json!(expires));
            }
        } else {
            buffs.push(json!({
                "source": source_label,
                "stat": stat,
                "value": value,
                "expires_season": expires,
            }));
        }
        p.interaction_buffs = Some(Value::Array(buffs));
    }
}

pub(super) fn collect_pair_ties(db: &WorldDb, a: PersonId, b: PersonId) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(tid) = db.tie_by_pair(a, b)
        && let Some(tie) = db.ties.get(tid)
        && let Some(obj) = tie.pin.as_ref().and_then(Value::as_object)
    {
        for (k, v) in obj {
            if !matches!(v, Value::Bool(false) | Value::Null) {
                out.push(k.clone());
            }
        }
    }
    // Include pending same-season `w_tie_queue` pins (`queue` / `items` / `ops`) so
    // `brotherhood` -> `dao_lu` cannot race.
    let (a_s, b_s) = (a.to_string(), b.to_string());
    if let Some(qmap) = db.world.w_tie_queue.as_ref() {
        for qkey in ["queue", "items", "ops"] {
            let Some(Value::Array(q)) = qmap.get(qkey) else {
                continue;
            };
            for item in q {
                let Some(raw_op) = item
                    .get("kind")
                    .or_else(|| item.get("op"))
                    .and_then(Value::as_str)
                else {
                    continue;
                };
                let payload = item.get("payload").unwrap_or(item);
                let pk_opt = if raw_op == "pinned" {
                    payload
                        .get("pk")
                        .or_else(|| item.get("pk"))
                        .and_then(Value::as_str)
                } else {
                    raw_op.strip_prefix("pin_")
                };
                let Some(pk) = pk_opt.filter(|s| !s.is_empty()) else {
                    continue;
                };
                let pa = payload
                    .get("a")
                    .or_else(|| item.get("a"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let pb = payload
                    .get("b")
                    .or_else(|| item.get("b"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                if ((pa == a_s && pb == b_s) || (pa == b_s && pb == a_s))
                    && !out.iter().any(|x| x == pk)
                {
                    out.push(pk.to_owned());
                }
            }
        }
    }
    out
}

pub(super) fn holder_for(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

/// Lists manuals `npc` can teach to `actor`, inspecting typed `CongPhapTemplateDef.names`
/// alongside `entry.def.names` against `LinhCan::from_person(actor)` (`RC6-04-P2-25`).
pub(super) fn teachable_manuals(
    actor: &sim_data::PersonRecord,
    npc: &sim_data::PersonRecord,
) -> Vec<String> {
    let cached = crate::data_cache::get_cached_story_data();
    let actor_lc = LinhCan::from_person(actor);
    let has_any_root = !actor_lc.elements.is_empty() || !actor_lc.variants.is_empty();
    let mut out = Vec::new();
    for (tid, entry) in npc.techniques.iter() {
        if actor.techniques.contains_key(tid) {
            continue;
        }
        let cp_opt = cached
            .as_deref()
            .and_then(|c| c.facts.rules.items_cong_phap.templates.get_by_key(tid));
        let is_sect_only = cp_opt
            .is_some_and(|cp| !cp.signature_sect.is_empty() || cp.source.starts_with("sect:"))
            || entry
                .source
                .as_deref()
                .is_some_and(|s| s.starts_with("sect:"))
            || entry.def.as_ref().is_some_and(|d| {
                d.origin.starts_with("sect:") || d.origin.eq_ignore_ascii_case("sect")
            });
        if is_sect_only {
            let t_sect = npc.sect_id.as_deref().unwrap_or("");
            if t_sect.is_empty() || actor.sect_id.as_deref() != Some(t_sect) {
                continue;
            }
        }
        let adapted = entry.def.as_ref().is_some_and(|d| d.adapted_copy);
        if !adapted && has_any_root {
            let mut req_names: Vec<String> = Vec::new();
            if let Some(cp) = cp_opt
                && let Some(list) = cp.names.as_list()
            {
                for v in list {
                    if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                        req_names.push(s.to_ascii_lowercase());
                    }
                }
            }
            if req_names.is_empty()
                && let Some(def) = entry.def.as_ref()
            {
                for n in &def.names {
                    let s = n.trim();
                    if !s.is_empty() {
                        req_names.push(s.to_ascii_lowercase());
                    }
                }
            }
            if !req_names.is_empty() && !req_names.iter().any(|el| actor_lc.has(el)) {
                continue;
            }
        }
        out.push(tid.clone());
    }
    out.sort();
    out
}

pub(super) fn trait_weight_tags(npc: &sim_data::PersonRecord, tags: &[&str]) -> f64 {
    let Some(cached) = crate::data_cache::get_cached_story_data() else {
        return 1.0;
    };
    let mut m = 1.0_f64;
    for tid in crate::story_facts::held_trait_ids(npc) {
        if let Some(td) = cached.facts.rules.traits.get_by_key(&tid)
            && let Some(map) = td.tags.as_map()
        {
            for &tag in tags {
                if let Some(w) = map.get(tag).and_then(DataVal::as_f64) {
                    if w <= 0.0 {
                        return 0.0;
                    }
                    m *= w;
                }
            }
        }
    }
    m.clamp(0.1, 5.0)
}

pub(super) fn trait_weight_min(npc: &sim_data::PersonRecord, tag: &str) -> f64 {
    trait_weight_tags(npc, &[tag])
}

pub(super) fn gift_delta_formula_b(
    req: &VerbExecReq<'_>,
    npc: &sim_data::PersonRecord,
    actor: &sim_data::PersonRecord,
    val: f64,
    n_gift: i64,
) -> i64 {
    if val <= 0.0 {
        return 0;
    }
    let k = |name: &str, d: f64| {
        req.interactions
            .knobs
            .get(name)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let w_r = crate::events::effects_items::lookup_budget(None, npc.realm_index, "linh_thach_max")
        .max(1.0);
    let pr = actor
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("mi_luc"))
        .unwrap_or(50.0)
        - 50.0;
    let base = k("gift_gain", 15.0)
        * (1.0 - sim_core::gmath::exp(-val / w_r))
        * trait_weight_min(npc, "greedy")
        * sim_core::gmath::pow(0.5, n_gift.max(0) as f64);
    sim_core::gmath::roundf(base * (1.0 + k("k_ch", 0.01) * pr).max(0.0)) as i64
}

pub(super) fn curio_excluded(actor: &sim_data::PersonRecord, it: &sim_data::ItemRecord) -> bool {
    crate::quests::stage_items::is_item_protected_or_bound(Some(actor), it, false)
}
