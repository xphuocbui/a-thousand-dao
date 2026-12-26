//! Province topology for `S6_provinces`: which settlements each wilderness province feeds.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex};

use sim_core::{ProvinceId, RegionId};
use sim_state::{WorldDb, parse_prefixed_id};

/// Settlement flags and each wilderness province's nearest settlements, by province index.
pub(super) struct CachedProvTopo {
    sig: u64,
    max_pid: usize,
    pub is_settlement: Vec<bool>,
    pub wild_hits: Vec<Vec<ProvinceId>>,
}

static PROV_TOPO_CACHE: Mutex<Option<Arc<CachedProvTopo>>> = Mutex::new(None);

fn province_topo_sig(db: &WorldDb, max_hops: usize) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    let mix = |h: &mut u64, v: u64| {
        *h ^= v;
        *h = h.wrapping_mul(0x0000_0100_0000_01b3);
    };
    let mix_bytes = |h: &mut u64, bytes: &[u8]| {
        let (chunks, rem) = bytes.as_chunks::<8>();
        for chunk in chunks {
            *h ^= u64::from_le_bytes(*chunk);
            *h = h.wrapping_mul(0x0000_0100_0000_01b3);
        }
        for &b in rem {
            *h ^= u64::from(b);
            *h = h.wrapping_mul(0x0000_0100_0000_01b3);
        }
    };
    mix(&mut h, db.provinces.len() as u64);
    mix(&mut h, u64::from(db.provinces.next_id()));
    mix(&mut h, max_hops as u64);
    for (pid, prov) in db.provinces.iter() {
        mix(&mut h, u64::from(pid.as_u32()));
        mix_bytes(&mut h, prov.id.as_bytes());
        mix(&mut h, 0x3b);
        mix(
            &mut h,
            u64::from(prov.kind.as_deref() == Some("settlement")),
        );
        mix(&mut h, prov.neighbours.len() as u64);
        for nb in &prov.neighbours {
            mix_bytes(&mut h, nb.province.as_bytes());
            mix(&mut h, 0x2c);
        }
        mix_bytes(&mut h, prov.region_id.as_bytes());
        mix(&mut h, 0x7c);
    }
    h
}

/// Cached province topology, rebuilt when provinces, regions, or borders change.
pub(super) fn province_topo(
    db: &WorldDb,
    max_hops: usize,
    prov_ids: &[ProvinceId],
) -> Arc<CachedProvTopo> {
    let max_pid = db.provinces.next_id() as usize + 1;
    let sig = province_topo_sig(db, max_hops);
    let cached_hit: Option<Arc<CachedProvTopo>> = PROV_TOPO_CACHE.lock().ok().and_then(|g| {
        g.as_ref()
            .filter(|c| c.sig == sig && c.max_pid == max_pid)
            .cloned()
    });
    if let Some(hit) = cached_hit {
        return hit;
    }
    let mut adj: Vec<Vec<ProvinceId>> = vec![Vec::new(); max_pid];
    let mut reg_of: Vec<u32> = vec![0; max_pid];
    let mut is_set: Vec<bool> = vec![false; max_pid];
    for (pid, prov) in db.provinces.iter() {
        let idx = pid.as_u32() as usize;
        reg_of[idx] = parse_prefixed_id::<RegionId>("r", &prov.region_id).map_or(0, |r| r.as_u32());
        is_set[idx] = prov.kind.as_deref() == Some("settlement");
        let neigh = &mut adj[idx];
        neigh.reserve(prov.neighbours.len());
        for entry in &prov.neighbours {
            if let Some(nid) = parse_prefixed_id::<ProvinceId>("v", &entry.province) {
                neigh.push(nid);
            }
        }
    }
    let mut w_hits: Vec<Vec<ProvinceId>> = vec![Vec::new(); max_pid];
    let mut visited_gen: Vec<u32> = vec![0; max_pid];
    let mut bfs_gen: u32 = 0;
    let mut bfs_queue: VecDeque<(ProvinceId, usize)> = VecDeque::with_capacity(64);
    let mut bfs_hits: Vec<ProvinceId> = Vec::with_capacity(8);
    for &wpid in prov_ids {
        let widx = wpid.as_u32() as usize;
        if is_set[widx] {
            continue;
        }
        bfs_gen = bfs_gen.wrapping_add(1);
        if bfs_gen == 0 {
            visited_gen.fill(0);
            bfs_gen = 1;
        }
        bfs_nearest_settlements(BfsSettlementCtx {
            start: wpid,
            region_id: reg_of[widx],
            max_hops,
            adj: &adj,
            reg_of: &reg_of,
            is_settlement: &is_set,
            visited_gen: &mut visited_gen,
            bfs_gen,
            queue: &mut bfs_queue,
            hits: &mut bfs_hits,
        });
        if !bfs_hits.is_empty() {
            w_hits[widx] = bfs_hits.clone();
        }
    }
    let built = Arc::new(CachedProvTopo {
        sig,
        max_pid,
        is_settlement: is_set,
        wild_hits: w_hits,
    });
    if let Ok(mut g) = PROV_TOPO_CACHE.lock() {
        *g = Some(Arc::clone(&built));
    }
    built
}

struct BfsSettlementCtx<'a> {
    start: ProvinceId,
    region_id: u32,
    max_hops: usize,
    adj: &'a [Vec<ProvinceId>],
    reg_of: &'a [u32],
    is_settlement: &'a [bool],
    visited_gen: &'a mut [u32],
    bfs_gen: u32,
    queue: &'a mut VecDeque<(ProvinceId, usize)>,
    hits: &'a mut Vec<ProvinceId>,
}

fn bfs_nearest_settlements(ctx: BfsSettlementCtx<'_>) {
    let BfsSettlementCtx {
        start,
        region_id,
        max_hops,
        adj,
        reg_of,
        is_settlement,
        visited_gen,
        bfs_gen,
        queue,
        hits,
    } = ctx;
    queue.clear();
    hits.clear();
    let sidx = start.as_u32() as usize;
    visited_gen[sidx] = bfs_gen;
    queue.push_back((start, 0usize));
    let mut found_depth: Option<usize> = None;
    while let Some((cur, depth)) = queue.pop_front() {
        if let Some(fd) = found_depth
            && depth > fd
        {
            break;
        }
        if depth > max_hops {
            break;
        }
        let cidx = cur.as_u32() as usize;
        if cur != start && is_settlement[cidx] && reg_of[cidx] == region_id {
            found_depth = Some(depth);
            hits.push(cur);
            continue;
        }
        if depth == max_hops {
            continue;
        }
        for &nxt in &adj[cidx] {
            let nidx = nxt.as_u32() as usize;
            if nidx < visited_gen.len() && visited_gen[nidx] != bfs_gen && reg_of[nidx] == region_id
            {
                visited_gen[nidx] = bfs_gen;
                queue.push_back((nxt, depth + 1));
            }
        }
    }
    hits.sort_by(|a, b| a.cmp_numeric(*b));
}

/// Continues an FNV-1a 64 hash over the decimal text of `v`.
pub(super) fn hash_i64_64(h: u64, v: i64) -> u64 {
    let mut buf = [0_u8; 24];
    let mut pos = buf.len();
    let neg = v < 0;
    let mut uv = if neg { (-(v + 1)) as u64 + 1 } else { v as u64 };
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    if neg {
        pos -= 1;
        buf[pos] = b'-';
    }
    sim_core::rng::fnv1a_64_continue(h, &buf[pos..])
}
