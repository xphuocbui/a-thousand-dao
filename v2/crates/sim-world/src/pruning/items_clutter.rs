//! Summer mundane dead/unowned item GC and Autumn 4-bucket living-NPC clutter compaction.
//!
//! Mirrors `compact_living_npc_item_clutter` and `gc_mundane_dead_and_unowned_items` in `world_ticker_pruning.gd`.

use serde_json::Value;
use sim_core::{IdKey, ItemId, OrdMap, PersonId};
use sim_data::ItemRecord;
use sim_state::WorldDb;

use super::dead_strangers::{S11_SHARD_MIN_SIZE, pid_shard_bucket};
use crate::demographics::s2_people::fast_parse_person_id;

/// Ordinary living NPC unequipped mundane item cap (`0` for realm <= 1).
pub const LIVING_NPC_UNEQUIPPED_CAP: usize = 1;
/// Cast/history living NPC unequipped mundane item cap.
pub const LIVING_CAST_UNEQUIPPED_CAP: usize = 3;

const CLOSED_QUEST_STATUSES: &[&str] = &[
    "done",
    "failed",
    "expired",
    "completed",
    "abandoned",
    "cancelled",
    "dropped",
];
const ITEM_PLAYER_OWNER_KEYS: &[&str] = &[
    "maker_id",
    "creator_id",
    "crafter_id",
    "forger_id",
    "origin_holder_id",
    "prev_owner_id",
    "last_player_owner_id",
];

fn fast_parse_item_id(s: &str) -> Option<ItemId> {
    let bytes = s.as_bytes();
    if bytes.first() != Some(&b'i') || bytes.len() < 2 {
        return s.parse::<ItemId>().ok();
    }
    let mut n: u32 = 0;
    for &b in &bytes[1..] {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return s.parse::<ItemId>().ok();
        }
        n = n.checked_mul(10)?.checked_add(u32::from(d))?;
    }
    ItemId::from_u32(n)
}

struct ProtectedItems {
    bits: Vec<bool>,
    extra: sim_core::OrdMap<String, ()>,
}

impl ProtectedItems {
    fn insert(&mut self, s: &str) {
        if let Some(iid) = fast_parse_item_id(s) {
            let idx = iid.get() as usize;
            if idx < self.bits.len() {
                self.bits[idx] = true;
                return;
            }
        }
        self.extra.insert(s.to_owned(), ());
    }

    fn contains(&self, iid: ItemId, id_str: &str) -> bool {
        if self.bits.get(iid.get() as usize).copied().unwrap_or(false) {
            return true;
        }
        !self.extra.is_empty() && self.extra.contains_key(id_str)
    }
}

fn collect_protected_item_ids(db: &WorldDb) -> ProtectedItems {
    let mut out = ProtectedItems {
        bits: vec![false; db.items.next_id() as usize + 1],
        extra: sim_core::OrdMap::new(),
    };
    for (_, q) in db.quests.iter() {
        let status = q
            .fields
            .get("status")
            .or_else(|| q.fields.get("state"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if CLOSED_QUEST_STATUSES.contains(&status) {
            continue;
        }
        for k in ["item_id", "target_item_id", "reward_item_id"] {
            if let Some(s) = q
                .fields
                .get(k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.insert(s);
            }
        }
    }
    for (_, auc) in db.auctions.iter() {
        if auc.status != "announced" && auc.status != "open" {
            continue;
        }
        for lot in &auc.lots {
            if let Some(s) = lot
                .get("item_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.insert(s);
            }
        }
    }
    if let Some(arcs_map) = db.world.w_npc_arcs.as_ref() {
        for key in ["arcs", "active"] {
            if let Some(Value::Array(arr)) = arcs_map.get(key) {
                for ad in arr {
                    for k in ["item_id", "relic_id", "target_item_id"] {
                        if let Some(s) = ad.get(k).and_then(Value::as_str).filter(|s| !s.is_empty())
                        {
                            out.insert(s);
                        }
                    }
                    if let Some(roles) = ad.get("roles").and_then(Value::as_object) {
                        for rv in roles.values() {
                            if let Some(s) = rv.as_str().filter(|s| s.starts_with('i')) {
                                out.insert(s);
                            }
                        }
                    }
                }
            }
        }
    }
    if let Some(wl) = db.world.w_world_ledgers.as_ref()
        && let Some(arts) = wl.get("artifacts").and_then(Value::as_object)
    {
        for k in arts.keys() {
            out.insert(k);
        }
    }
    fn val_id(v: &Value) -> Option<&str> {
        v.as_str()
            .or_else(|| v.get("id").and_then(Value::as_str))
            .filter(|s| !s.is_empty())
    }
    for (_, ev) in db.events.iter() {
        if let Some(s) = ev.item.as_ref().and_then(val_id) {
            out.insert(s);
        }
        for iv in &ev.items {
            if let Some(s) = val_id(iv) {
                out.insert(s);
            }
        }
        let Some(data) = ev.data.as_ref() else {
            continue;
        };
        for k in ["item_id", "target_item_id", "reward_item_id", "relic_id"] {
            if let Some(s) = data
                .get(k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.insert(s);
            }
        }
        if let Some(arr) = data.get("items").and_then(Value::as_array) {
            for iv in arr {
                if let Some(s) = val_id(iv) {
                    out.insert(s);
                }
            }
        }
    }
    out
}

struct PlayerIdSet {
    bits: Vec<bool>,
    has_any: bool,
}

impl PlayerIdSet {
    fn contains(&self, raw: &str) -> bool {
        if !self.has_any {
            return false;
        }
        fast_parse_person_id(raw.trim())
            .and_then(|pid| self.bits.get(pid.get() as usize).copied())
            .unwrap_or(false)
    }
}

fn collect_player_ids(db: &WorldDb) -> PlayerIdSet {
    let mut bits = vec![false; db.people.next_id() as usize + 1];
    let mut has_any = false;
    if let Some(pid) = db.ledger.player_id()
        && (pid.get() as usize) < bits.len()
    {
        bits[pid.get() as usize] = true;
        has_any = true;
    }
    for (pid, p) in db.people.iter() {
        let is_prior = !p.extras.is_empty()
            && ["prior_player", "prior_life", "was_player"]
                .iter()
                .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true));
        if (p.is_player || is_prior) && (pid.get() as usize) < bits.len() {
            bits[pid.get() as usize] = true;
            has_any = true;
        }
    }
    PlayerIdSet { bits, has_any }
}

fn has_player_maker_or_origin(it: &ItemRecord, player_ids: &PlayerIdSet) -> bool {
    if !player_ids.has_any {
        return false;
    }
    if it
        .maker_id
        .as_deref()
        .is_some_and(|m| !m.trim().is_empty() && player_ids.contains(m))
    {
        return true;
    }
    if it.extras.is_empty() {
        return false;
    }
    ITEM_PLAYER_OWNER_KEYS.iter().any(|k| {
        it.extras
            .get(*k)
            .and_then(Value::as_str)
            .is_some_and(|s| !s.trim().is_empty() && player_ids.contains(s))
    })
}

fn collect_active_arc_person_bits(db: &WorldDb) -> Vec<bool> {
    let mut bits = vec![false; db.people.next_id() as usize + 1];
    let mark = |bits: &mut [bool], v: &Value| {
        if let Some(pid) = crate::pruning::extract_pid_from_val(v) {
            crate::pruning::mark_pid_bit(bits, pid);
        }
    };
    if let Some(arcs_map) = db.world.w_npc_arcs.as_ref() {
        for key in ["arcs", "active"] {
            if let Some(Value::Array(arr)) = arcs_map.get(key) {
                for ad in arr {
                    if let Some(roles) = ad.get("roles").and_then(Value::as_object) {
                        for rv in roles.values() {
                            mark(&mut bits, rv);
                        }
                    }
                    if let Some(actors) = ad.get("actor_ids").and_then(Value::as_array) {
                        for av in actors {
                            mark(&mut bits, av);
                        }
                    }
                    for k in ["target_id", "lead_a", "lead_b"] {
                        if let Some(v) = ad.get(k) {
                            mark(&mut bits, v);
                        }
                    }
                }
            }
        }
        if let Some(Value::Object(claims)) = arcs_map.get("actor_claims") {
            for k in claims.keys() {
                if let Some(pid) = fast_parse_person_id(k) {
                    crate::pruning::mark_pid_bit(&mut bits, pid);
                }
            }
        }
    }
    bits
}

fn is_estate_sink_exempt_person(
    pid: PersonId,
    op: &sim_data::PersonRecord,
    active_arc_pids: &[bool],
    player_ids: &PlayerIdSet,
) -> bool {
    if active_arc_pids
        .get(pid.get() as usize)
        .copied()
        .unwrap_or(false)
        || player_ids.contains(&op.id)
        || op.is_player
        || op.cast_key.as_deref().is_some_and(|s| !s.trim().is_empty())
        || matches!(op.created_by.as_deref(), Some("cast" | "history"))
    {
        return true;
    }
    if op
        .agent
        .as_ref()
        .and_then(|a| a.get("arc_id"))
        .and_then(Value::as_str)
        .is_some_and(|s| !s.trim().is_empty())
    {
        return true;
    }
    if op.extras.is_empty() {
        return false;
    }
    [
        "prior_player",
        "prior_life",
        "was_player",
        "divine_touched",
        "fixed",
        "history",
    ]
    .iter()
    .any(|k| op.extras.get(*k).and_then(Value::as_bool) == Some(true))
}

/// Immediate dead-stranger estate sink (`world_db.gd:4741-4769`, `RC15-3B-P1-07`): returns IDs
/// among `owned_ids` that should be deleted immediately on `dead_pid`'s death (never reading
/// `observer_watched` and never deleting exempt persons or protected/non-mundane items).
pub(crate) fn dead_stranger_sink_items(
    db: &WorldDb,
    dead_pid: PersonId,
    owned_ids: &[ItemId],
) -> Vec<ItemId> {
    let Some(op) = db.people.get(dead_pid) else {
        return Vec::new();
    };
    let player_ids = collect_player_ids(db);
    let active_arc_pids = collect_active_arc_person_bits(db);
    if is_estate_sink_exempt_person(dead_pid, op, &active_arc_pids, &player_ids) {
        return Vec::new();
    }
    let protected_items = collect_protected_item_ids(db);
    let closed_quests = collect_closed_quest_ids(db);
    owned_ids
        .iter()
        .copied()
        .filter(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                !protected_items.contains(iid, &it.id)
                    && !is_estate_gc_exempt(it, &player_ids, &closed_quests)
            })
        })
        .collect()
}

/// Summer S11 GC: removes mundane unowned items or items owned by dead non-exempt strangers
/// immediately, preserving estate-exempt items (`tier >= 2 || grade >= 2`, pills, talismans,
/// relics, worldgen/history/treasure_lost, player-crafted) and dead cast/history/active-arc/
/// prior-player/divine-touched owners, while applying `lost_decay_years` strictly to bare-place
/// lost items (`world_db.gd:4502-4605, 4820-4890`, `RC6-03-P1-36`).
pub fn gc_mundane_dead_and_unowned_items(
    db: &mut WorldDb,
    year: i32,
    lost_decay_years: i64,
) -> usize {
    let cur_y = i64::from(year);
    let keep_y = lost_decay_years.max(1);
    let protected_items = collect_protected_item_ids(db);
    let player_ids = collect_player_ids(db);
    let active_arc_pids = collect_active_arc_person_bits(db);
    let closed_quests = collect_closed_quest_ids(db);
    let mut to_remove: Vec<(ItemId, Option<(String, String)>)> = Vec::new();
    let mut to_stamp_lost: Vec<ItemId> = Vec::new();
    for (iid, it) in db.items.iter() {
        if protected_items.contains(iid, &it.id)
            || is_estate_gc_exempt(it, &player_ids, &closed_quests)
        {
            continue;
        }
        let owner = it.owner_id.as_deref().unwrap_or("");
        if owner.contains(':') {
            continue;
        }
        let destroyed = it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null());
        if destroyed {
            to_remove.push((iid, None));
            continue;
        }
        if owner.is_empty() {
            // Non-exempt unowned mundane items collect immediately (`world_db.gd:4837-4872`).
            to_remove.push((iid, None));
            continue;
        }
        if owner.starts_with('l') && it.lost == Some(true) {
            if let Some(lost_since) = it.lost_since {
                if cur_y - lost_since >= keep_y {
                    to_remove.push((
                        iid,
                        Some((it.name.clone().unwrap_or_default(), owner.to_owned())),
                    ));
                }
            } else {
                to_stamp_lost.push(iid);
            }
            continue;
        }
        if let Some(opid) = fast_parse_person_id(owner) {
            let Some(op) = db.people.get(opid) else {
                to_remove.push((iid, None));
                continue;
            };
            if !op.alive && !is_estate_sink_exempt_person(opid, op, &active_arc_pids, &player_ids) {
                // Non-exempt dead-stranger mundane items collect immediately without `lost_decay_years`.
                to_remove.push((iid, None));
            }
        }
    }
    for iid in to_stamp_lost {
        if let Some(it) = db.items.get_mut(iid) {
            it.lost_since = Some(cur_y);
        }
    }
    let season_i = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| {
            c.get("season_i").and_then(Value::as_i64).or_else(|| {
                c.get("season")
                    .and_then(Value::as_i64)
                    .map(|s| s.rem_euclid(4))
            })
        })
        .unwrap_or(1);
    let count = to_remove.len();
    for (iid, decay_info) in to_remove {
        let _ = db.remove_item(iid);
        if let Some((item_name, place_id)) = decay_info {
            let _ = crate::bilingual::log_bilingual(
                db,
                crate::bilingual::BilingualEvent {
                    year: cur_y,
                    season: season_i,
                    event_type: "tick_item_decay".to_owned(),
                    en: format!("{item_name} decayed away at {place_id}."),
                    vi: format!("{item_name} đã mục nát tại {place_id}."),
                    places: vec![place_id],
                    news: false,
                    ..crate::bilingual::BilingualEvent::default()
                },
            );
        }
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
        let is_prior = !p.extras.is_empty()
            && ["prior_player", "prior_life", "was_player"]
                .iter()
                .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true));
        if p.is_player || is_prior {
            continue;
        }
        if let Some(s_idx) = shard_idx
            && use_shard
            && pid_shard_bucket(&p.id, shard_count) != s_idx
        {
            continue;
        }
        let is_cast = p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
            || p.extras.get("fixed").and_then(Value::as_bool) == Some(true)
            || p.extras.get("history").and_then(Value::as_bool) == Some(true);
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

    // Group items owned by eligible living NPCs via a flat intrusive list (4 B/pid, zero per-owner Vec allocs).
    let mut head_by_pid: Vec<u32> = vec![u32::MAX; max_pid];
    let cap_hint = if use_shard {
        db.items.len() / shard_count.max(1)
    } else {
        db.items.len()
    };
    let mut item_nodes: Vec<(ItemId, u32)> = Vec::with_capacity(cap_hint);
    let mut touched_pids: Vec<PersonId> = Vec::with_capacity(db.living().len() / 2);
    for (iid, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        if !owner.starts_with('p') {
            continue;
        }
        let Some(pid) = fast_parse_person_id(owner) else {
            continue;
        };
        let pidx = pid.get() as usize;
        if eligible_cap.get(pidx).copied().unwrap_or(u8::MAX) == u8::MAX {
            continue;
        }
        let prev = head_by_pid[pidx];
        if prev == u32::MAX {
            touched_pids.push(pid);
        }
        let node_idx = item_nodes.len() as u32;
        item_nodes.push((iid, prev));
        head_by_pid[pidx] = node_idx;
    }

    let protected_items = collect_protected_item_ids(db);
    let player_ids = collect_player_ids(db);
    let closed_quests = collect_closed_quest_ids(db);
    let mut to_remove: Vec<ItemId> = Vec::new();
    let mut owned_buf: Vec<ItemId> = Vec::with_capacity(16);
    let mut eq_gen: Vec<u32> = vec![0; db.items.next_id() as usize + 1];
    let mut cur_gen = 0_u32;
    let mut eq_extra: Vec<&str> = Vec::new();
    for pid in touched_pids {
        let pidx = pid.get() as usize;
        let eff_cap = eligible_cap[pidx] as usize;
        owned_buf.clear();
        let mut cur = head_by_pid[pidx];
        while cur != u32::MAX {
            let (iid, next) = item_nodes[cur as usize];
            owned_buf.push(iid);
            cur = next;
        }
        if owned_buf.len() <= eff_cap {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        cur_gen = cur_gen.wrapping_add(1);
        if cur_gen == 0 {
            eq_gen.fill(0);
            cur_gen = 1;
        }
        eq_extra.clear();
        mark_equipped_ids(p, &mut eq_gen, cur_gen, &mut eq_extra);
        let mut prunable: Vec<(ItemId, i64, f64)> = Vec::with_capacity(owned_buf.len());
        for &iid in &owned_buf {
            let Some(it) = db.items.get(iid) else {
                continue;
            };
            let is_eq = eq_gen.get(iid.get() as usize).copied() == Some(cur_gen)
                || (!eq_extra.is_empty() && eq_extra.iter().any(|e| *e == it.id));
            if is_eq
                || protected_items.contains(iid, &it.id)
                || is_living_clutter_exempt(it, &player_ids, &closed_quests)
            {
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

fn collect_closed_quest_ids(db: &WorldDb) -> OrdMap<String, ()> {
    let mut out = OrdMap::new();
    for (qid, q) in db.quests.iter() {
        let status = q
            .fields
            .get("status")
            .or_else(|| q.fields.get("state"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if CLOSED_QUEST_STATUSES.contains(&status) {
            out.insert(qid.to_string(), ());
            if !q.id.is_empty() {
                out.insert(q.id.clone(), ());
            }
        }
    }
    out
}

fn is_common_protected_item(
    it: &ItemRecord,
    player_ids: &PlayerIdSet,
    closed_quests: &OrdMap<String, ()>,
) -> bool {
    if it.bound == Some(true)
        || it.consigned == Some(true)
        || it.reserved == Some(true)
        || it.shelf_protected == Some(true)
        || it.unique == Some(true)
        || it.named.as_deref().is_some_and(|s| !s.is_empty())
        || it.origin.as_ref().and_then(Value::as_str) == Some("player")
        || it.tier_name.as_deref() == Some("Thiên giai")
        || has_player_maker_or_origin(it, player_ids)
    {
        return true;
    }
    if it.extras.is_empty() {
        return false;
    }
    const BOOL_KEYS: [&str; 5] = [
        "divine_touched",
        "player_origin",
        "player_crafted",
        "legendary",
        "relic",
    ];
    let has_bool = BOOL_KEYS
        .iter()
        .any(|k| it.extras.get(*k).and_then(Value::as_bool) == Some(true));
    let has_str = ["arc_id", "auction_id"].iter().any(|k| {
        it.extras
            .get(*k)
            .and_then(Value::as_str)
            .is_some_and(|s| !s.trim().is_empty())
    });
    let has_open_quest = it
        .extras
        .get("quest_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .is_some_and(|qid| !qid.is_empty() && !closed_quests.contains_key(qid));
    if has_bool || has_str || has_open_quest {
        return true;
    }
    match it.extras.get("provenance") {
        Some(Value::Array(a)) => !a.is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        Some(Value::String(s)) => !s.trim().is_empty(),
        _ => false,
    }
}

/// Summer estate-sink GC exemption matching `world_pruning_fast.gd:1278-1291` (`RC3B-P1-11`).
fn is_estate_gc_exempt(
    it: &ItemRecord,
    player_ids: &PlayerIdSet,
    closed_quests: &OrdMap<String, ()>,
) -> bool {
    if is_common_protected_item(it, player_ids, closed_quests) {
        return true;
    }
    let kind_exempt = match it.kind.as_deref().unwrap_or("") {
        "artifact" | "cong_phap" => it.tier.unwrap_or(0) > 1,
        "herb" | "material" => it.rarity.unwrap_or(1) > 1,
        "diagram_manual" | "artifact_blueprint" => it.grade.unwrap_or(0) > 1,
        _ => true,
    };
    kind_exempt
        || it.extras.get("discoverable").and_then(Value::as_bool) == Some(true)
        || ["created_by", "source"].iter().any(|k| {
            matches!(
                it.extras.get(*k).and_then(Value::as_str),
                Some("worldgen" | "history" | "treasure_lost")
            )
        })
}

/// Autumn living-NPC clutter exemption (stricter tier/grade threshold than Summer estate GC).
fn is_living_clutter_exempt(
    it: &ItemRecord,
    player_ids: &PlayerIdSet,
    closed_quests: &OrdMap<String, ()>,
) -> bool {
    is_common_protected_item(it, player_ids, closed_quests)
        || it.tier.unwrap_or(0) >= 3
        || it.grade.unwrap_or(0) >= 4
}

fn mark_eq_id<'a>(s: &'a str, eq_gen: &mut [u32], cur_gen: u32, eq_extra: &mut Vec<&'a str>) {
    if s.is_empty() {
        return;
    }
    if let Some(iid) = fast_parse_item_id(s) {
        let idx = iid.get() as usize;
        if idx < eq_gen.len() {
            eq_gen[idx] = cur_gen;
            return;
        }
    }
    eq_extra.push(s);
}

fn mark_eq_json<'a>(
    val: Option<&'a Value>,
    eq_gen: &mut [u32],
    cur_gen: u32,
    eq_extra: &mut Vec<&'a str>,
) {
    match val {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str)) {
                    mark_eq_id(s, eq_gen, cur_gen, eq_extra);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                mark_eq_id(k.as_str(), eq_gen, cur_gen, eq_extra);
                if let Some(s) = v.as_str() {
                    mark_eq_id(s, eq_gen, cur_gen, eq_extra);
                }
            }
        }
        _ => {}
    }
}

fn mark_equipped_ids<'a>(
    p: &'a sim_data::PersonRecord,
    eq_gen: &mut [u32],
    cur_gen: u32,
    eq_extra: &mut Vec<&'a str>,
) {
    if let Some(nid) = p.natal_item_id.as_deref() {
        mark_eq_id(nid, eq_gen, cur_gen, eq_extra);
    }
    mark_eq_json(p.equipped.as_ref(), eq_gen, cur_gen, eq_extra);
    mark_eq_json(p.talisman_pouch.as_ref(), eq_gen, cur_gen, eq_extra);
    mark_eq_json(p.slotted_talismans.as_ref(), eq_gen, cur_gen, eq_extra);
    mark_eq_json(p.slotted_phu_bao.as_ref(), eq_gen, cur_gen, eq_extra);
    if let Some(obj) = p.equip_slots.as_ref() {
        for (k, v) in obj.iter() {
            mark_eq_id(k.as_str(), eq_gen, cur_gen, eq_extra);
            mark_eq_id(v.as_str(), eq_gen, cur_gen, eq_extra);
        }
    }
}
