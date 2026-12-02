#pragma once

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <unordered_map>
#include <vector>

namespace wc {

// Kernel 7A: Persistent static Đạo Đồ CSR graph + plain-mod CSR + effect bitset.
//   - solve_path_to(): exact C++17 port of DaoDoTree.path_to() bidirectional CSR BFS +
//     shortest-path DAG + forward DP with Godot-exact is_equal_approx & lowest-ID ancestor tie-break.
//   - solve_sum_plain_mods(): exact int64_t(std::floor(val * scale * u + 1e-6)) accumulation
//     plus sorted effect node ID list (replaces DaoDoTree.add_mods_numeric + held_effects).
// 100% Godot-free C++17 header (-fno-exceptions, -ffp-contract=off).

namespace detail {

// Exact match to godot::Math::is_equal_approx(double, double) (CMP_EPSILON = 0.00001).
inline bool ddt_is_equal_approx(double p_left, double p_right) {
	if (p_left == p_right) {
		return true;
	}
	constexpr double CMP_EPS = 0.00001;
	double tolerance = CMP_EPS * std::fabs(p_left);
	if (tolerance < CMP_EPS) {
		tolerance = CMP_EPS;
	}
	return std::fabs(p_left - p_right) < tolerance;
}

} // namespace detail

struct DaoDoTreeData {
	int32_t node_count = 0;
	int32_t area_count = 0;
	int32_t stat_count = 0;
	bool use_dense_id = false;
	int32_t max_id = -1;

	// ID <-> dense index mapping.
	std::vector<int32_t> id_to_idx;
	std::unordered_map<int32_t, int32_t> id_to_idx_map;
	std::vector<int32_t> idx_to_id;

	// Static graph CSR & node metadata.
	std::vector<int32_t> adj_off;        // [node_count + 1]
	std::vector<int32_t> adj_dst;        // [total_edges]
	std::vector<uint8_t> node_flags;     // [node_count] b0: gated, b1: has_cap
	std::vector<double> node_mod_w;      // [node_count]
	std::vector<int32_t> node_area_idx;  // [node_count]
	std::vector<int32_t> grant_off;      // [node_count + 1]
	std::vector<double> grant_val;       // [total_grants]

	// Plain-mod CSR for solve_sum_plain_mods().
	std::vector<int32_t> mod_off;        // [node_count + 1]
	std::vector<int32_t> mod_stat_idx;   // [total_plain_mods]
	std::vector<double> mod_val;         // [total_plain_mods]

	// Compact bitset of nodes carrying a Đạo Đồ Effect (1 bit per dense node index).
	std::vector<uint64_t> effect_bits;

	inline int32_t lookup_idx(int32_t node_id) const {
		if (use_dense_id) {
			if (node_id >= 0 && node_id <= max_id) {
				return id_to_idx[static_cast<size_t>(node_id)];
			}
			return -1;
		}
		auto it = id_to_idx_map.find(node_id);
		return (it != id_to_idx_map.end()) ? it->second : -1;
	}

	inline void clear_effect_bits() {
		const size_t n_words = (static_cast<size_t>(node_count) + 63u) / 64u;
		effect_bits.assign(n_words, 0ULL);
	}

	inline void set_node_effect(int32_t idx) {
		if (idx < 0 || idx >= node_count) {
			return;
		}
		const size_t u = static_cast<size_t>(idx);
		effect_bits[u >> 6u] |= (1ULL << (u & 63u));
	}

	inline bool node_has_effect(int32_t idx) const {
		if (idx < 0 || idx >= node_count) {
			return false;
		}
		const size_t u = static_cast<size_t>(idx);
		return (effect_bits[u >> 6u] & (1ULL << (u & 63u))) != 0ULL;
	}

	// Builds id_to_idx / id_to_idx_map from idx_to_id (exact mirror of DaoDoTree._build_csr).
	inline void rebuild_id_lookup() {
		id_to_idx.clear();
		id_to_idx_map.clear();
		use_dense_id = false;
		max_id = -1;
		if (node_count <= 0 || static_cast<int32_t>(idx_to_id.size()) != node_count) {
			return;
		}
		int32_t min_id = idx_to_id[0];
		int32_t hi_id = idx_to_id[0];
		for (int32_t i = 1; i < node_count; ++i) {
			const int32_t id = idx_to_id[static_cast<size_t>(i)];
			if (id < min_id) {
				min_id = id;
			}
			if (id > hi_id) {
				hi_id = id;
			}
		}
		if (min_id >= 0 && hi_id <= 65536) {
			use_dense_id = true;
			max_id = hi_id;
			id_to_idx.assign(static_cast<size_t>(hi_id) + 1u, -1);
			for (int32_t i = 0; i < node_count; ++i) {
				id_to_idx[static_cast<size_t>(idx_to_id[static_cast<size_t>(i)])] = i;
			}
		} else {
			id_to_idx_map.reserve(static_cast<size_t>(node_count) * 2u);
			for (int32_t i = 0; i < node_count; ++i) {
				id_to_idx_map[idx_to_id[static_cast<size_t>(i)]] = i;
			}
		}
	}
};

struct DaoDoPathScratch {
	int32_t path_gen = 0;
	std::vector<int32_t> bfs_stamp;
	std::vector<int32_t> bfs_dist;
	std::vector<int32_t> bfs_queue;
	std::vector<int32_t> rev_stamp;
	std::vector<int32_t> rev_dist;
	std::vector<int32_t> rev_queue;
	std::vector<int32_t> meet_nodes;
	std::vector<int32_t> dag_stamp;
	std::vector<int32_t> dag_nodes;
	std::vector<double> dp_val;
	std::vector<int32_t> dp_parent;
	std::vector<int32_t> layer_lo;
	std::vector<int32_t> layer_hi;

	inline void ensure_size(int32_t n) {
		if (static_cast<int32_t>(bfs_stamp.size()) != n) {
			const size_t un = static_cast<size_t>(n > 0 ? n : 0);
			path_gen = 0;
			bfs_stamp.assign(un, 0);
			bfs_dist.resize(un);
			bfs_queue.resize(un);
			rev_stamp.assign(un, 0);
			rev_dist.resize(un);
			rev_queue.resize(un);
			meet_nodes.resize(un);
			dag_stamp.assign(un, 0);
			dag_nodes.resize(un);
			dp_val.resize(un);
			dp_parent.resize(un);
		}
	}
};

inline void solve_path_to(
		const DaoDoTreeData &tree,
		const int32_t *open_nodes,
		int32_t n_open,
		int32_t target_id,
		uint8_t block_mask,
		const double *area_scales,
		int32_t n_area_scales,
		double road_purity,
		double purity_price,
		DaoDoPathScratch &sc,
		std::vector<int32_t> &out_path) {
	out_path.clear();
	const int32_t n_nodes = tree.node_count;
	if (n_nodes <= 0 || n_open <= 0 || open_nodes == nullptr) {
		return;
	}

	const int32_t target_idx = tree.lookup_idx(target_id);
	if (target_idx < 0) {
		return;
	}
	const uint8_t *node_flags = tree.node_flags.data();
	if ((node_flags[target_idx] & block_mask) != 0u) {
		return;
	}

	sc.ensure_size(n_nodes);
	sc.path_gen += 1;
	if (sc.path_gen >= 0x7FFFFFF0) {
		std::fill(sc.bfs_stamp.begin(), sc.bfs_stamp.end(), 0);
		std::fill(sc.rev_stamp.begin(), sc.rev_stamp.end(), 0);
		std::fill(sc.dag_stamp.begin(), sc.dag_stamp.end(), 0);
		sc.path_gen = 1;
	}
	const int32_t gen = sc.path_gen;

	int32_t *bfs_stamp = sc.bfs_stamp.data();
	int32_t *bfs_dist = sc.bfs_dist.data();
	int32_t *bfs_queue = sc.bfs_queue.data();
	int32_t *rev_stamp = sc.rev_stamp.data();
	int32_t *rev_dist = sc.rev_dist.data();
	int32_t *rev_queue = sc.rev_queue.data();
	int32_t *meet_nodes = sc.meet_nodes.data();
	int32_t *dag_stamp = sc.dag_stamp.data();
	int32_t *dag_nodes = sc.dag_nodes.data();
	double *dp_val = sc.dp_val.data();
	int32_t *dp_parent = sc.dp_parent.data();

	const int32_t *adj_off = tree.adj_off.data();
	const int32_t *adj_dst = tree.adj_dst.data();

	// Seed forward frontier from open set.
	int32_t f_head = 0;
	int32_t f_tail = 0;
	for (int32_t i = 0; i < n_open; ++i) {
		const int32_t ai_idx = tree.lookup_idx(open_nodes[i]);
		if (ai_idx < 0) {
			continue;
		}
		if (ai_idx == target_idx) {
			return;
		}
		if (bfs_stamp[ai_idx] != gen) {
			bfs_stamp[ai_idx] = gen;
			bfs_dist[ai_idx] = 0;
			bfs_queue[f_tail++] = ai_idx;
		}
	}
	if (f_tail == 0) {
		return;
	}

	// Seed backward frontier from target_idx and run level-synchronous Bidirectional BFS.
	rev_stamp[target_idx] = gen;
	rev_dist[target_idx] = 0;
	rev_queue[0] = target_idx;
	int32_t b_head = 0;
	int32_t b_tail = 1;
	int32_t d_f = 0;
	int32_t d_b = 0;
	int32_t meet_len = 0;
	int32_t meet_depth_f = -1;
	int32_t target_dist = -1;

	if (block_mask == 0u) {
		while (f_head < f_tail && b_head < b_tail) {
			if ((f_tail - f_head) <= (b_tail - b_head)) {
				const int32_t level_end = f_tail;
				d_f += 1;
				while (f_head < level_end) {
					const int32_t cur = bfs_queue[f_head++];
					for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
						const int32_t nb = adj_dst[e];
						if (bfs_stamp[nb] == gen) {
							continue;
						}
						bfs_stamp[nb] = gen;
						bfs_dist[nb] = d_f;
						if (rev_stamp[nb] == gen && rev_dist[nb] == d_b) {
							meet_nodes[meet_len++] = nb;
						} else {
							bfs_queue[f_tail++] = nb;
						}
					}
				}
				if (meet_len > 0) {
					meet_depth_f = d_f;
					target_dist = d_f + d_b;
					break;
				}
			} else {
				const int32_t level_end = b_tail;
				d_b += 1;
				while (b_head < level_end) {
					const int32_t cur = rev_queue[b_head++];
					for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
						const int32_t nb = adj_dst[e];
						if (rev_stamp[nb] == gen) {
							continue;
						}
						rev_stamp[nb] = gen;
						rev_dist[nb] = d_b;
						if (bfs_stamp[nb] == gen && bfs_dist[nb] == d_f) {
							meet_nodes[meet_len++] = nb;
						} else {
							rev_queue[b_tail++] = nb;
						}
					}
				}
				if (meet_len > 0) {
					meet_depth_f = d_f;
					target_dist = d_f + d_b;
					break;
				}
			}
		}
	} else {
		while (f_head < f_tail && b_head < b_tail) {
			if ((f_tail - f_head) <= (b_tail - b_head)) {
				const int32_t level_end = f_tail;
				d_f += 1;
				while (f_head < level_end) {
					const int32_t cur = bfs_queue[f_head++];
					for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
						const int32_t nb = adj_dst[e];
						if (bfs_stamp[nb] == gen || (node_flags[nb] & block_mask) != 0u) {
							continue;
						}
						bfs_stamp[nb] = gen;
						bfs_dist[nb] = d_f;
						if (rev_stamp[nb] == gen && rev_dist[nb] == d_b) {
							meet_nodes[meet_len++] = nb;
						} else {
							bfs_queue[f_tail++] = nb;
						}
					}
				}
				if (meet_len > 0) {
					meet_depth_f = d_f;
					target_dist = d_f + d_b;
					break;
				}
			} else {
				const int32_t level_end = b_tail;
				d_b += 1;
				while (b_head < level_end) {
					const int32_t cur = rev_queue[b_head++];
					for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
						const int32_t nb = adj_dst[e];
						if (rev_stamp[nb] == gen) {
							continue;
						}
						if (bfs_stamp[nb] == gen && bfs_dist[nb] == d_f) {
							rev_stamp[nb] = gen;
							rev_dist[nb] = d_b;
							meet_nodes[meet_len++] = nb;
							continue;
						}
						if ((node_flags[nb] & block_mask) != 0u) {
							continue;
						}
						rev_stamp[nb] = gen;
						rev_dist[nb] = d_b;
						rev_queue[b_tail++] = nb;
					}
				}
				if (meet_len > 0) {
					meet_depth_f = d_f;
					target_dist = d_f + d_b;
					break;
				}
			}
		}
	}

	if (target_dist < 0) {
		return;
	}
	if (target_dist == 1) {
		out_path.push_back(target_id);
		return;
	}

	// Reconstruct exact shortest-path DAG layers 1..target_dist from the meeting layer.
	sc.layer_lo.resize(static_cast<size_t>(target_dist) + 1u);
	sc.layer_hi.resize(static_cast<size_t>(target_dist) + 1u);
	int32_t *layer_lo = sc.layer_lo.data();
	int32_t *layer_hi = sc.layer_hi.data();

	layer_lo[meet_depth_f] = 0;
	layer_hi[meet_depth_f] = meet_len;
	for (int32_t i = 0; i < meet_len; ++i) {
		const int32_t mn = meet_nodes[i];
		dag_stamp[mn] = gen;
		dag_nodes[i] = mn;
	}
	int32_t dag_len = meet_len;

	// Walk downward from meet_depth_f to 1 (nodes on shortest paths to open set).
	for (int32_t d = meet_depth_f; d > 1; --d) {
		const int32_t want = d - 1;
		const int32_t next_lo = dag_len;
		const int32_t lo = layer_lo[d];
		const int32_t hi = layer_hi[d];
		for (int32_t k = lo; k < hi; ++k) {
			const int32_t cur = dag_nodes[k];
			for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
				const int32_t nb = adj_dst[e];
				if (dag_stamp[nb] != gen && bfs_stamp[nb] == gen && bfs_dist[nb] == want) {
					dag_stamp[nb] = gen;
					dag_nodes[dag_len++] = nb;
				}
			}
		}
		layer_lo[want] = next_lo;
		layer_hi[want] = dag_len;
	}

	// Walk upward from meet_depth_f to target_dist (nodes on shortest paths to target_idx).
	for (int32_t d = meet_depth_f; d < target_dist; ++d) {
		const int32_t next_d = d + 1;
		const int32_t want_rev = target_dist - next_d;
		const int32_t next_lo = dag_len;
		const int32_t lo = layer_lo[d];
		const int32_t hi = layer_hi[d];
		for (int32_t k = lo; k < hi; ++k) {
			const int32_t cur = dag_nodes[k];
			for (int32_t e = adj_off[cur], e_end = adj_off[cur + 1]; e < e_end; ++e) {
				const int32_t nb = adj_dst[e];
				if (dag_stamp[nb] != gen && rev_stamp[nb] == gen && rev_dist[nb] == want_rev) {
					dag_stamp[nb] = gen;
					bfs_dist[nb] = next_d;
					dag_nodes[dag_len++] = nb;
				}
			}
		}
		layer_lo[next_d] = next_lo;
		layer_hi[next_d] = dag_len;
	}

	// Forward DP over the pruned shortest-path DAG with exact is_equal_approx & lowest-ID ancestor tie-break.
	const double *node_mod_w = tree.node_mod_w.data();
	const int32_t *node_area_idx = tree.node_area_idx.data();
	const int32_t *grant_off = tree.grant_off.data();
	const double *grant_val = tree.grant_val.data();
	const int32_t *idx_to_id = tree.idx_to_id.data();
	const bool has_grants = !tree.grant_off.empty() && static_cast<int32_t>(tree.grant_off.size()) >= n_nodes + 1;

	for (int32_t d = 1; d <= target_dist; ++d) {
		const int32_t prev_d = d - 1;
		const int32_t lo = layer_lo[d];
		const int32_t hi = layer_hi[d];
		for (int32_t k = lo; k < hi; ++k) {
			const int32_t u = dag_nodes[k];
			double value = 0.0;
			const double mw = node_mod_w[u];
			if (mw != 0.0) {
				const int32_t ai = node_area_idx[u];
				const double scale = (ai >= 0 && ai < n_area_scales && area_scales != nullptr) ? area_scales[ai] : 1.0;
				value = mw * scale;
			}
			if (has_grants) {
				for (int32_t gs = grant_off[u], ge = grant_off[u + 1]; gs < ge; ++gs) {
					value += grant_val[gs] * road_purity * purity_price;
				}
			}
			if (d == 1) {
				dp_val[u] = value;
				dp_parent[u] = -1;
				continue;
			}
			double chosen_val = 0.0;
			int32_t chosen_nb = -1;
			for (int32_t e = adj_off[u], e_end = adj_off[u + 1]; e < e_end; ++e) {
				const int32_t nb = adj_dst[e];
				if (dag_stamp[nb] != gen || bfs_dist[nb] != prev_d) {
					continue;
				}
				const double cand_val = dp_val[nb] + value;
				if (chosen_nb < 0) {
					chosen_val = cand_val;
					chosen_nb = nb;
				} else if (!detail::ddt_is_equal_approx(cand_val, chosen_val)) {
					if (cand_val > chosen_val) {
						chosen_val = cand_val;
						chosen_nb = nb;
					}
				} else {
					int32_t pa = nb;
					int32_t pb = chosen_nb;
					int32_t da = pa;
					int32_t db_i = pb;
					while (pa != pb) {
						da = pa;
						db_i = pb;
						pa = dp_parent[pa];
						pb = dp_parent[pb];
					}
					if (idx_to_id[da] < idx_to_id[db_i]) {
						chosen_val = cand_val;
						chosen_nb = nb;
					}
				}
			}
			dp_val[u] = chosen_val;
			dp_parent[u] = chosen_nb;
		}
	}

	out_path.resize(static_cast<size_t>(target_dist));
	int32_t cur_p = target_idx;
	for (int32_t step = target_dist - 1; step >= 0; --step) {
		out_path[static_cast<size_t>(step)] = idx_to_id[cur_p];
		cur_p = dp_parent[cur_p];
	}
}

// =================================================================================================
// solve_sum_plain_mods: exact DaoDoTree.add_mods_numeric() + held_effects()
// =================================================================================================

struct DaoDoModScratch {
	uint32_t mod_gen = 0;
	std::vector<uint32_t> stat_stamp;
	std::vector<int64_t> stat_accum;
	std::vector<int32_t> touched_stats;

	inline void ensure_size(int32_t n_stats) {
		if (static_cast<int32_t>(stat_stamp.size()) < n_stats) {
			const size_t us = static_cast<size_t>(n_stats > 0 ? n_stats : 0);
			mod_gen = 0;
			stat_stamp.assign(us, 0u);
			stat_accum.assign(us, 0);
		}
	}
};

struct DaoDoModSumsOutput {
	std::vector<int32_t> stat_idx_list;
	std::vector<int64_t> q_sums;
	std::vector<int32_t> effect_node_ids;
};

inline void solve_sum_plain_mods(
		const DaoDoTreeData &tree,
		const int32_t *open_nodes,
		int32_t n_open,
		const double *area_scales,
		int32_t n_area_scales,
		const double *units_by_stat_idx,
		int32_t n_units,
		DaoDoModScratch &sc,
		DaoDoModSumsOutput &out) {
	out.stat_idx_list.clear();
	out.q_sums.clear();
	out.effect_node_ids.clear();

	if (tree.node_count <= 0 || n_open <= 0 || open_nodes == nullptr) {
		return;
	}

	const bool has_mods = tree.stat_count > 0 &&
			static_cast<int32_t>(tree.mod_off.size()) >= tree.node_count + 1;
	uint32_t gen = 0;
	if (has_mods) {
		sc.ensure_size(tree.stat_count);
		sc.mod_gen += 1u;
		if (sc.mod_gen == 0u) {
			std::fill(sc.stat_stamp.begin(), sc.stat_stamp.end(), 0u);
			sc.mod_gen = 1u;
		}
		gen = sc.mod_gen;
		sc.touched_stats.clear();
	}

	const int32_t *mod_off = has_mods ? tree.mod_off.data() : nullptr;
	const int32_t *mod_stat_idx = has_mods ? tree.mod_stat_idx.data() : nullptr;
	const double *mod_val = has_mods ? tree.mod_val.data() : nullptr;
	const int32_t *node_area_idx = tree.node_area_idx.data();
	uint32_t *stat_stamp = has_mods ? sc.stat_stamp.data() : nullptr;
	int64_t *stat_accum = has_mods ? sc.stat_accum.data() : nullptr;

	for (int32_t k = 0; k < n_open; ++k) {
		const int32_t nid = open_nodes[k];
		const int32_t idx = tree.lookup_idx(nid);
		if (idx < 0) {
			continue;
		}
		if (tree.node_has_effect(idx)) {
			out.effect_node_ids.push_back(nid);
		}
		if (!has_mods) {
			continue;
		}
		const int32_t ms = mod_off[idx];
		const int32_t me = mod_off[idx + 1];
		if (ms >= me) {
			continue;
		}
		const int32_t ai = node_area_idx[idx];
		const double scale = (ai >= 0 && ai < n_area_scales && area_scales != nullptr) ? area_scales[ai] : 1.0;
		for (int32_t m = ms; m < me; ++m) {
			const int32_t sidx = mod_stat_idx[m];
			if (sidx < 0 || sidx >= tree.stat_count) {
				continue;
			}
			const double u = (sidx < n_units && units_by_stat_idx != nullptr) ? units_by_stat_idx[sidx] : 1.0;
			const int64_t q = static_cast<int64_t>(std::floor(mod_val[m] * scale * u + 1e-6));
			if (stat_stamp[sidx] != gen) {
				stat_stamp[sidx] = gen;
				stat_accum[sidx] = q;
				sc.touched_stats.push_back(sidx);
			} else {
				stat_accum[sidx] += q;
			}
		}
	}

	if (has_mods && !sc.touched_stats.empty()) {
		const size_t nt = sc.touched_stats.size();
		out.stat_idx_list.resize(nt);
		out.q_sums.resize(nt);
		for (size_t i = 0; i < nt; ++i) {
			const int32_t sidx = sc.touched_stats[i];
			out.stat_idx_list[i] = sidx;
			out.q_sums[i] = stat_accum[sidx];
		}
	}

	if (out.effect_node_ids.size() > 1u) {
		std::sort(out.effect_node_ids.begin(), out.effect_node_ids.end());
	}
}

} // namespace wc
