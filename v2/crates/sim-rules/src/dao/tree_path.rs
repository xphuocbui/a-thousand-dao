//! Bidirectional CSR BFS and value-maximizing shortest-path DP for [`DaoDoGraph`].

use std::collections::VecDeque;

use sim_core::gmath;
use sim_data::GameData;

use crate::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NODE_FLAG_HAS_CAP, NodeIx};
use crate::dao::{RootState, VariantMeta};

struct PathDpCtx<'a> {
    meet: &'a [u32],
    meet_depth_f: i32,
    target_dist: i32,
    target_dense: u32,
    root: &'a RootState,
    meta: &'a VariantMeta,
    gd: &'a GameData,
}

impl DaoDoGraph {
    /// Returns the shortest route from `open_ids` to `target_id` (inclusive of `target_id`, exclusive of open nodes),
    /// breaking shortest-length ties by maximum total W value and then lowest diverging raw node ID.
    #[must_use]
    pub fn path_to(
        &self,
        open_ids: &[u32],
        root: &RootState,
        realm_index: u32,
        gd: &GameData,
        target_id: u32,
    ) -> Vec<u32> {
        let Some(target_ix) = self.to_dense(target_id) else {
            return Vec::new();
        };
        let meta = VariantMeta::from_game_data(gd);
        let chaos_gate_purity = f64::from(gd.dao_do_tree.chaos_gate_purity);
        let gate = self.gate_open(root, &meta, chaos_gate_purity);
        let cap_min = gd.dao_do_tree.cap_realm_min;
        let block_mask = (if gate { 0 } else { NODE_FLAG_GATED })
            | (if realm_index < cap_min {
                NODE_FLAG_HAS_CAP
            } else {
                0
            });
        if (self.nodes[target_ix.0 as usize].flags & block_mask) != 0 || open_ids.is_empty() {
            return Vec::new();
        }
        let n = self.nodes.len();
        let mut f_dist = vec![-1_i32; n];
        let mut f_q = VecDeque::new();
        for &oid in open_ids {
            if let Some(ix) = self.to_dense(oid) {
                if ix == target_ix {
                    return Vec::new();
                }
                if f_dist[ix.0 as usize] < 0 {
                    f_dist[ix.0 as usize] = 0;
                    f_q.push_back(ix.0);
                }
            }
        }
        if f_q.is_empty() {
            return Vec::new();
        }
        let mut r_dist = vec![-1_i32; n];
        let mut r_q = VecDeque::new();
        r_dist[target_ix.0 as usize] = 0;
        r_q.push_back(target_ix.0);
        let mut d_f = 0_i32;
        let mut d_b = 0_i32;
        let mut meet: Vec<u32> = Vec::new();
        while !f_q.is_empty() && !r_q.is_empty() {
            if f_q.len() <= r_q.len() {
                let len = f_q.len();
                d_f += 1;
                for _ in 0..len {
                    let Some(cur) = f_q.pop_front() else {
                        break;
                    };
                    for &nb in self.neighbors_dense(NodeIx(cur)) {
                        if f_dist[nb as usize] >= 0
                            || (block_mask != 0
                                && (self.nodes[nb as usize].flags & block_mask) != 0)
                        {
                            continue;
                        }
                        f_dist[nb as usize] = d_f;
                        if r_dist[nb as usize] == d_b {
                            meet.push(nb);
                        } else {
                            f_q.push_back(nb);
                        }
                    }
                }
            } else {
                let len = r_q.len();
                d_b += 1;
                for _ in 0..len {
                    let Some(cur) = r_q.pop_front() else {
                        break;
                    };
                    for &nb in self.neighbors_dense(NodeIx(cur)) {
                        if r_dist[nb as usize] >= 0 {
                            continue;
                        }
                        if f_dist[nb as usize] == d_f {
                            r_dist[nb as usize] = d_b;
                            meet.push(nb);
                            continue;
                        }
                        if block_mask != 0 && (self.nodes[nb as usize].flags & block_mask) != 0 {
                            continue;
                        }
                        r_dist[nb as usize] = d_b;
                        r_q.push_back(nb);
                    }
                }
            }
            if !meet.is_empty() {
                break;
            }
        }
        if meet.is_empty() {
            return Vec::new();
        }
        let target_dist = d_f + d_b;
        if target_dist == 1 {
            return vec![target_id];
        }
        let dp_ctx = PathDpCtx {
            meet: &meet,
            meet_depth_f: d_f,
            target_dist,
            target_dense: target_ix.0,
            root,
            meta: &meta,
            gd,
        };
        self.reconstruct_best_path(&dp_ctx, &mut f_dist, &r_dist)
    }

    fn reconstruct_best_path(
        &self,
        ctx: &PathDpCtx<'_>,
        f_dist: &mut [i32],
        r_dist: &[i32],
    ) -> Vec<u32> {
        let n = self.nodes.len();
        let target_dist = ctx.target_dist;
        let meet_depth_f = ctx.meet_depth_f;
        let mut in_dag = vec![false; n];
        let mut layers: Vec<Vec<u32>> = vec![Vec::new(); (target_dist as usize) + 1];
        for &m in ctx.meet {
            in_dag[m as usize] = true;
            layers[meet_depth_f as usize].push(m);
        }
        for d in (2..=meet_depth_f).rev() {
            let want = d - 1;
            let cur_layer = layers[d as usize].clone();
            for u in cur_layer {
                for &nb in self.neighbors_dense(NodeIx(u)) {
                    if !in_dag[nb as usize] && f_dist[nb as usize] == want {
                        in_dag[nb as usize] = true;
                        layers[want as usize].push(nb);
                    }
                }
            }
        }
        for d in meet_depth_f..target_dist {
            let next_d = d + 1;
            let want_rev = target_dist - next_d;
            let cur_layer = layers[d as usize].clone();
            for u in cur_layer {
                for &nb in self.neighbors_dense(NodeIx(u)) {
                    if !in_dag[nb as usize] && r_dist[nb as usize] == want_rev {
                        in_dag[nb as usize] = true;
                        f_dist[nb as usize] = next_d;
                        layers[next_d as usize].push(nb);
                    }
                }
            }
        }
        let scales = self.area_scales(
            ctx.root,
            ctx.meta,
            f64::from(ctx.gd.dao_do_tree.chaos_gate_purity),
        );
        let rp = ctx.gd.dao_do_tree.road_purity;
        let pp = if ctx.gd.dao_do_tree.purity_price > 0.0 {
            ctx.gd.dao_do_tree.purity_price
        } else {
            0.3
        };
        let mut dp_val = vec![0.0_f64; n];
        let mut dp_parent = vec![u32::MAX; n];
        for d in 1..=target_dist {
            let prev_d = d - 1;
            for &u in &layers[d as usize] {
                let nd = &self.nodes[u as usize];
                let mut val = if nd.mod_w != 0.0 {
                    nd.mod_w * scales.get(nd.area_idx as usize).copied().unwrap_or(1.0)
                } else {
                    0.0
                };
                for (_, gw) in &nd.grants {
                    val += gw * rp * pp;
                }
                if d == 1 {
                    dp_val[u as usize] = val;
                    continue;
                }
                let mut chosen_nb = u32::MAX;
                let mut chosen_val = 0.0_f64;
                for &nb in self.neighbors_dense(NodeIx(u)) {
                    if !in_dag[nb as usize] || f_dist[nb as usize] != prev_d {
                        continue;
                    }
                    let cand = dp_val[nb as usize] + val;
                    let tol = gmath::CMP_EPSILON * 1.0_f64.max(cand.abs()).max(chosen_val.abs());
                    let better = if chosen_nb == u32::MAX {
                        true
                    } else if (cand - chosen_val).abs() >= tol {
                        cand > chosen_val
                    } else {
                        self.tie_break_ancestor(nb, chosen_nb, &dp_parent)
                    };
                    if better {
                        chosen_nb = nb;
                        chosen_val = cand;
                    }
                }
                dp_val[u as usize] = chosen_val;
                dp_parent[u as usize] = chosen_nb;
            }
        }
        let mut out = vec![0_u32; target_dist as usize];
        let mut cur = ctx.target_dense;
        for step in (0..target_dist as usize).rev() {
            out[step] = self.dense_to_raw[cur as usize];
            cur = dp_parent[cur as usize];
            if cur == u32::MAX && step > 0 {
                return Vec::new();
            }
        }
        out
    }

    fn tie_break_ancestor(&self, a: u32, b: u32, dp_parent: &[u32]) -> bool {
        let mut pa = a;
        let mut pb = b;
        let mut da = a;
        let mut db = b;
        while pa != pb && pa != u32::MAX && pb != u32::MAX {
            da = pa;
            db = pb;
            pa = dp_parent[pa as usize];
            pb = dp_parent[pb as usize];
        }
        self.dense_to_raw[da as usize] < self.dense_to_raw[db as usize]
    }
}
