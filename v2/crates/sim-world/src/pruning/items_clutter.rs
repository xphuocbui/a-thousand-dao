//! Summer mundane dead/unowned item GC and Autumn 4-bucket living-NPC clutter compaction.
//!
//! Mirrors `compact_living_npc_item_clutter` and `gc_mundane_dead_and_unowned_items` in `world_ticker_pruning.gd`.

use serde_json::Value;
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::ItemRecord;
use sim_state::WorldDb;

use super::dead_strangers::{S11_SHARD_MIN_SIZE, pid_shard_bucket};

/// Ordinary living NPC unequipped mundane item cap (`0` for realm <= 1).
pub const LIVING_NPC_UNEQUIPPED_CAP: usize = 1;
/// Cast/history living NPC unequipped mundane item cap.
pub const LIVING_CAST_UNEQUIPPED_CAP: usize = 3;

/// Summer S11 GC: removes mundane unowned items or items owned by dead/compacted NPCs.
pub fn gc_mundane_dead_and_unowned_items(
    db: &mut WorldDb,
    year: i32,
    lost_decay_years: i64,
) -> usize {
    let cur_y = i64::from(year);
    let keep_y = lost_decay_years.max(1);
    let mut to_remove: Vec<ItemId> = Vec::new();
    for (iid, it) in db.items.iter() {
        if is_item_always_protected(it) {
            continue;
        }
        let owner = it.owner_id.as_deref().unwrap_or("");
        if owner.starts_with("claim:")
            || owner.starts_with("auction:")
            || owner.starts_with("vault:")
            || owner.starts_with("showcase:")
        {
            continue;
        }
        let destroyed = it
            .extras
            .get(&"destroyed_year".to_owned())
            .is_some_and(|v| !v.is_null());
        if destroyed {
            to_remove.push(iid);
            continue;
        }
        if owner.is_empty() {
            let lost_since = it.lost_since.unwrap_or(cur_y);
            if cur_y - lost_since >= keep_y {
                to_remove.push(iid);
            }
            continue;
        }
        if let Ok(opid) = owner.parse::<PersonId>() {
            let dead_or_missing = db.people.get(opid).is_none_or(|p| !p.alive && !p.is_player);
            if dead_or_missing {
                let dy = db
                    .people
                    .get(opid)
                    .and_then(|p| p.death_year)
                    .unwrap_or(cur_y);
                if cur_y - dy >= keep_y {
                    to_remove.push(iid);
                }
            }
        }
    }
    let count = to_remove.len();
    for iid in to_remove {
        let _ = db.remove_item(iid);
    }
    count
}

/// Autumn S11 compaction: trims excess unequipped mundane clutter on sharded living NPCs.
pub fn compact_living_npc_item_clutter(
    db: &mut WorldDb,
    player_id: Option<PersonId>,
    npc_cap: usize,
    cast_cap: usize,
    shard_idx: Option<usize>,
    shard_count: usize,
) -> usize {
    let use_shard =
        shard_idx.is_some() && shard_count > 1 && db.living().len() >= S11_SHARD_MIN_SIZE;
    let max_pid = db.people.next_id() as usize + 1;
    let mut eligible_cap: Vec<u8> = vec![u8::MAX; max_pid];
    for &pid in db.living() {
        if Some(pid) == player_id {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_player {
            continue;
        }
        if let Some(s_idx) = shard_idx
            && use_shard
            && pid_shard_bucket(&p.id, shard_count) != s_idx
        {
            continue;
        }
        let is_cast = p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
            || p.extras.get(&"fixed".to_owned()).and_then(Value::as_bool) == Some(true)
            || p.extras.get(&"history".to_owned()).and_then(Value::as_bool) == Some(true);
        let eff_cap = if is_cast {
            npc_cap.max(cast_cap)
        } else if npc_cap <= 1 && p.realm_index <= 1 {
            0
        } else {
            npc_cap
        };
        let idx = pid.get() as usize;
        if idx < eligible_cap.len() {
            eligible_cap[idx] = eff_cap.min(254) as u8;
        }
    }

    // Group items owned by eligible living NPCs in one linear scan (avoids 5,112 String allocs).
    let mut owned_by_pid: Vec<Vec<ItemId>> = vec![Vec::new(); max_pid];
    let mut touched_pids: Vec<PersonId> = Vec::with_capacity(db.living().len() / 2);
    for (iid, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        if !owner.starts_with('p') {
            continue;
        }
        let Ok(pid) = owner.parse::<PersonId>() else {
            continue;
        };
        let pidx = pid.get() as usize;
        if eligible_cap.get(pidx).copied().unwrap_or(u8::MAX) == u8::MAX {
            continue;
        }
        if owned_by_pid[pidx].is_empty() {
            touched_pids.push(pid);
        }
        owned_by_pid[pidx].push(iid);
    }

    let mut to_remove: Vec<ItemId> = Vec::new();
    for pid in touched_pids {
        let pidx = pid.get() as usize;
        let owned = &owned_by_pid[pidx];
        let eff_cap = eligible_cap[pidx] as usize;
        if owned.len() <= eff_cap {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let equipped = collect_equipped_ids(p);
        let mut prunable: Vec<(ItemId, i64, f64)> = Vec::with_capacity(owned.len());
        for &iid in owned {
            let Some(it) = db.items.get(iid) else {
                continue;
            };
            if equipped.contains(&it.id) || is_item_always_protected(it) {
                continue;
            }
            let rank = it.tier.unwrap_or(0).max(it.grade.unwrap_or(0));
            let val = it.value.unwrap_or(0.0);
            prunable.push((iid, rank, val));
        }
        if prunable.len() <= eff_cap {
            continue;
        }
        prunable.sort_by(|a, b| {
            b.1.cmp(&a.1)
                .then_with(|| b.2.total_cmp(&a.2))
                .then_with(|| a.0.get().cmp(&b.0.get()))
        });
        for (iid, _, _) in prunable.into_iter().skip(eff_cap) {
            to_remove.push(iid);
        }
    }

    let count = to_remove.len();
    for iid in to_remove {
        let _ = db.remove_item(iid);
    }
    count
}

fn is_item_always_protected(it: &ItemRecord) -> bool {
    if it.bound == Some(true)
        || it.consigned == Some(true)
        || it.reserved == Some(true)
        || it.shelf_protected == Some(true)
        || it.unique == Some(true)
        || it.named.as_deref().is_some_and(|s| !s.is_empty())
        || it.tier.unwrap_or(0) >= 3
        || it.grade.unwrap_or(0) >= 4
    {
        return true;
    }
    if it.extras.is_empty() {
        return false;
    }
    it.extras
        .get(&"divine_touched".to_owned())
        .and_then(Value::as_bool)
        == Some(true)
        || it
            .extras
            .get(&"player_origin".to_owned())
            .and_then(Value::as_bool)
            == Some(true)
        || it
            .extras
            .get(&"player_crafted".to_owned())
            .and_then(Value::as_bool)
            == Some(true)
}

fn collect_equipped_ids(p: &sim_data::PersonRecord) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(nid) = p.natal_item_id.as_deref()
        && !nid.is_empty()
    {
        out.push(nid.to_owned());
    }
    if let Some(arr) = p.equipped.as_ref().and_then(Value::as_array) {
        for v in arr {
            if let Some(s) = v.as_str() {
                out.push(s.to_owned());
            }
        }
    }
    if let Some(obj) = p.equip_slots.as_ref() {
        for k in obj.keys() {
            out.push(k.clone());
        }
    }
    out
}
