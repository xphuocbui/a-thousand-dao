#pragma once

#include "fnv1a.hpp"
#include "pcg32.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace wc {

// Phase 3 Story 3.3b Native Agency Kernels (ADR-0015 / ADR-0017):
//   1. solve_build_travel_cost_matrix  — exact 654-hub binary-heap Dijkstra + X-sorted feeder wiring
//                                        + X-sorted flight corridor index (< 3 ms vs ~500 ms GDScript).
//   2. solve_step_travelers_batch      — exact ground & flight waypoint index stepping for all
//                                        mid-transit travelers in one batch (< 0.2 ms vs ~13 ms).
//   3. solve_agency_eval_due_batch     — exact Formula E derived floor, idle demotion, Formula A
//                                        cadence filter, canonical lex sort, Formula B scoring,
//                                        and PCG32 weighted roulette + state handoff (< 0.6 ms).
//   4. solve_agency_coloc_shortlists   — exact occupant/hotspot partition, co-located tie filter,
//                                        Pass A/B/C/D bucketing, dedup, canonical sort, and
//                                        per-actor cap across all touched places (< 0.8 ms vs ~53 ms).
// 100% Godot-free C++17 header (-fno-exceptions, -ffp-contract=off).

static constexpr double AG_INF_COST = 1.0e20;
static constexpr double AG_EPS = 1.0e-6;
static constexpr float AG_UNREACHABLE = -1.0f;

static constexpr uint8_t AG_S2_ALIVE = 1u << 0;
static constexpr uint8_t AG_S2_IS_PLAYER = 1u << 1;
static constexpr uint8_t AG_S2_IS_BEAST = 1u << 2;

// Per-person static/dirty-synced Agency SoA flags (`_ag_person_flags`).
static constexpr uint32_t AG_PF_PRIOR_PLAYER = 1u << 0;
static constexpr uint32_t AG_PF_EVERGREEN_PRODIGY = 1u << 1;
static constexpr uint32_t AG_PF_HAS_CAST_KEY = 1u << 2;
static constexpr uint32_t AG_PF_IS_TONG_CHU = 1u << 3;
static constexpr uint32_t AG_PF_IS_RAW_TONG_CHU = 1u << 4;
static constexpr uint32_t AG_PF_IS_SENIOR_RANK = 1u << 5;
static constexpr uint32_t AG_PF_IS_RAW_SENIOR_RANK = 1u << 6;
static constexpr uint32_t AG_PF_HAS_FEUD_FIELD = 1u << 7;
static constexpr uint32_t AG_PF_HAS_RIVAL_FIELD = 1u << 8;
static constexpr uint32_t AG_PF_INJURED = 1u << 9;
static constexpr uint32_t AG_PF_IS_BOTTLENECK = 1u << 10;
static constexpr uint32_t AG_PF_NO_MASTER_OR_PARTNER = 1u << 11;
static constexpr uint32_t AG_PF_LINH_THACH_200 = 1u << 12;
static constexpr uint32_t AG_PF_HAS_MASTER = 1u << 13;
static constexpr uint32_t AG_PF_IS_ELDER_RIVAL = 1u << 14;
static constexpr uint32_t AG_PF_IS_NOTABLE = 1u << 15;

// Per-person agent-dict flags (`_ag_agent_flags`).
static constexpr uint8_t AG_AF_HAS_AGENT = 1u << 0;
static constexpr uint8_t AG_AF_HAS_ARC_ID = 1u << 1;
static constexpr uint8_t AG_AF_HAS_TRAVEL = 1u << 2;
static constexpr uint8_t AG_AF_HAS_COOLDOWNS = 1u << 3;
static constexpr uint8_t AG_AF_HAS_AMBITION = 1u << 4;
static constexpr uint8_t AG_AF_HAS_VISITED = 1u << 5;
static constexpr uint8_t AG_AF_CLEAN_IDLE = 1u << 6;
static constexpr uint8_t AG_AF_HAS_LAST_EVAL = 1u << 7;

// Per-place dynamic snapshot pull flags.
static constexpr uint8_t AG_PLF_AUC = 1u << 0;
static constexpr uint8_t AG_PLF_SR = 1u << 1;
static constexpr uint8_t AG_PLF_RELIC = 1u << 2;
static constexpr uint8_t AG_PLF_CRISIS = 1u << 3;
static constexpr uint8_t AG_PLF_WAR = 1u << 4;

// Per-region dynamic snapshot pull flags.
static constexpr uint8_t AG_RGF_AUC = 1u << 0;
static constexpr uint8_t AG_RGF_SR = 1u << 1;
static constexpr uint8_t AG_RGF_RELIC = 1u << 2;
static constexpr uint8_t AG_RGF_TRN = 1u << 3;
static constexpr uint8_t AG_RGF_CRISIS = 1u << 4;
static constexpr uint8_t AG_RGF_WAR = 1u << 5;
static constexpr uint8_t AG_RGF_HUB = 1u << 6;

// Canonical ambition goal kinds matching NpcAgencyEngine._GK_*.
static constexpr int32_t AG_GK_OTHER = 0;
static constexpr int32_t AG_GK_SERVE_SECT = 1;
static constexpr int32_t AG_GK_EXPLORE_SR = 2;
static constexpr int32_t AG_GK_SEEK_TREASURE = 3;
static constexpr int32_t AG_GK_FLEE_DANGER = 4;
static constexpr int32_t AG_GK_HUNT_RIVAL = 5;
static constexpr int32_t AG_GK_SEEK_BREAKTHROUGH = 6;
static constexpr int32_t AG_GK_WANDER_FOR_FATE = 7;
static constexpr int32_t AG_GK_TRADE_OR_AUCTION = 8;
static constexpr int32_t AG_GK_SEEK_MASTER_OR_DAO_LU = 9;
static constexpr int32_t AG_GK_CULTIVATE_DILIGENTLY = 10;
static constexpr int32_t AG_GK_COUNT = 11;
static constexpr double AG_MEM_BIAS_MIN = -0.15;
static constexpr double AG_MEM_BIAS_MAX = 0.25;

// Canonical co-location hook codes in EXACT alphabetical string order:
//   0 = ""
//   1 = "blood_feud"    (sev 6)
//   2 = "courtship"     (sev 2)
//   3 = "fate"          (sev 1)
//   4 = "relic_contest" (sev 4)
//   5 = "rival"         (sev 3)
//   6 = "sect_duty"     (sev 1)
//   7 = "trade"         (sev 1)
//   8 = "war_enemy"     (sev 5)
static constexpr uint8_t AG_HK_NONE = 0;
static constexpr uint8_t AG_HK_BLOOD_FEUD = 1;
static constexpr uint8_t AG_HK_COURTSHIP = 2;
static constexpr uint8_t AG_HK_FATE = 3;
static constexpr uint8_t AG_HK_RELIC_CONTEST = 4;
static constexpr uint8_t AG_HK_RIVAL = 5;
static constexpr uint8_t AG_HK_SECT_DUTY = 6;
static constexpr uint8_t AG_HK_TRADE = 7;
static constexpr uint8_t AG_HK_WAR_ENEMY = 8;

namespace ag_detail {

inline double clamp_d(double v, double lo, double hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int32_t posmod_i32(int32_t a, int32_t b) {
	int32_t r = a % b;
	return r < 0 ? r + b : r;
}

// Exact Godot 4 RandomNumberGenerator::randi_range(0, n - 1) via PCG32 boundedrand.
// For n <= 1 returns 0 without advancing RNG state (matches RandomPCG::random(0, 0)).
inline int32_t randi_range_0(Pcg32 &rng, int32_t n) {
	if (n <= 1) {
		return 0;
	}
	const uint32_t bound = static_cast<uint32_t>(n);
	const uint32_t threshold = (0u - bound) % bound;
	for (;;) {
		const uint32_t r = rng.next();
		if (r >= threshold) {
			return static_cast<int32_t>(r % bound);
		}
	}
}

inline int32_t hook_severity(uint8_t hk) {
	switch (hk) {
		case AG_HK_BLOOD_FEUD:
			return 6;
		case AG_HK_WAR_ENEMY:
			return 5;
		case AG_HK_RELIC_CONTEST:
			return 4;
		case AG_HK_RIVAL:
			return 3;
		case AG_HK_COURTSHIP:
			return 2;
		case AG_HK_SECT_DUTY:
		case AG_HK_TRADE:
		case AG_HK_FATE:
			return 1;
		default:
			return 0;
	}
}

// Exact mirror of RatingService.world_fight_chance_fast() + PanelSearch.expected() (Formulas F, ADR-0014).
inline double agency_elo_win_chance(
		double r_a,
		double r_b,
		double vit_a_raw,
		double vit_b_raw,
		double r_floor_v,
		double r_he,
		double ln10,
		double kv_a,
		double kv_b,
		double kv_per_pt,
		double min_c,
		double max_c) {
	const double vit_a = vit_a_raw > r_floor_v ? vit_a_raw : r_floor_v;
	const double vit_b = vit_b_raw > r_floor_v ? vit_b_raw : r_floor_v;
	const double roll_a = r_a + r_he * std::log(vit_a) / ln10;
	const double roll_b = r_b + r_he * std::log(vit_b) / ln10;
	const double expected_a = 1.0 / (1.0 + std::pow(10.0, (roll_b - roll_a) / 400.0));
	return clamp_d(expected_a + (kv_a - kv_b) * kv_per_pt, min_c, max_c);
}

} // namespace ag_detail

// =================================================================================================
// Kernel 1: NpcTravelCostMatrix native build & cached batch traveler stepper
// =================================================================================================

struct AgencyTravelMatrix {
	int32_t n_places = 0;
	int32_t n_hubs = 0;
	std::vector<float> place_pos_x;      // [n_places]
	std::vector<float> place_pos_y;      // [n_places]
	std::vector<uint8_t> is_hub;         // [n_places]
	std::vector<int32_t> hub_to_place;   // [n_hubs]
	std::vector<int32_t> feeder_hub_idx; // [n_places]
	std::vector<float> feeder_cost;      // [n_places]
	std::vector<float> hub_cost_matrix;  // [n_hubs * n_hubs]
	std::vector<int32_t> hub_next_hop;   // [n_hubs * n_hubs]
	std::vector<float> x_sorted_pos_x;   // [n_places]
	std::vector<float> x_sorted_pos_y;   // [n_places]
	std::vector<int32_t> x_sorted_idx;   // [n_places]
	float flight_speeds[5] = { 0.0f, 135.0f, 200.0f, 290.0f, 400.0f };
	double travel_speed_floor = 0.25;
	mutable std::mutex flight_wp_mutex;
	std::unordered_map<uint64_t, std::vector<int32_t>> flight_wp_cache;
	static constexpr size_t MAX_FLIGHT_WP_CACHE = 4096;
};

inline int32_t agency_mat_eta_seasons(
		const AgencyTravelMatrix &mat,
		int32_t o_idx,
		int32_t d_idx,
		int32_t realm_index,
		int32_t max_seasons,
		double travel_mult) {
	if (o_idx < 0 || o_idx >= mat.n_places || d_idx < 0 || d_idx >= mat.n_places) {
		return -1;
	}
	if (o_idx == d_idx) {
		return 0;
	}
	const int32_t band = ag_detail::clamp_i32(realm_index, 0, 4);
	double base_cost = -1.0;
	if (band == 0) {
		const int32_t h_o = mat.feeder_hub_idx[static_cast<size_t>(o_idx)];
		const int32_t h_d = mat.feeder_hub_idx[static_cast<size_t>(d_idx)];
		if (h_o < 0 || h_d < 0) {
			return -1;
		}
		const double f_o = static_cast<double>(mat.feeder_cost[static_cast<size_t>(o_idx)]);
		const double f_d = static_cast<double>(mat.feeder_cost[static_cast<size_t>(d_idx)]);
		if (f_o < 0.0 || f_d < 0.0) {
			return -1;
		}
		const double h_cost = static_cast<double>(
				mat.hub_cost_matrix[static_cast<size_t>(h_o) * static_cast<size_t>(mat.n_hubs) + static_cast<size_t>(h_d)]);
		if (h_cost < 0.0) {
			return -1;
		}
		base_cost = f_o + h_cost + f_d;
	} else {
		const double v_fly = static_cast<double>(mat.flight_speeds[band]);
		if (v_fly <= 0.0) {
			return -1;
		}
		const double dx = static_cast<double>(mat.place_pos_x[static_cast<size_t>(d_idx)]) -
				static_cast<double>(mat.place_pos_x[static_cast<size_t>(o_idx)]);
		const double dy = static_cast<double>(mat.place_pos_y[static_cast<size_t>(d_idx)]) -
				static_cast<double>(mat.place_pos_y[static_cast<size_t>(o_idx)]);
		base_cost = std::sqrt(dx * dx + dy * dy) / v_fly;
	}
	if (base_cost < 0.0) {
		return -1;
	}
	if (base_cost <= 0.0) {
		return 0;
	}
	const double mult = std::max(mat.travel_speed_floor, travel_mult);
	const double scaled = base_cost / mult;
	const int32_t raw_seasons = std::max<int32_t>(1, static_cast<int32_t>(std::ceil(scaled - AG_EPS)));
	if (raw_seasons > max_seasons) {
		return -1;
	}
	return raw_seasons;
}

struct TravelMatrixBuildInputs {
	int32_t n_places = 0;
	int32_t n_hubs = 0;
	const int32_t *adj_head = nullptr;     // [n_hubs + 1]
	const int32_t *adj_to = nullptr;       // [n_adj]
	const float *adj_w = nullptr;          // [n_adj]
	int32_t n_adj = 0;
	const float *place_pos_x = nullptr;    // [n_places]
	const float *place_pos_y = nullptr;    // [n_places]
	const uint8_t *is_hub = nullptr;       // [n_places]
	const int32_t *place_to_hub = nullptr; // [n_places]
	const int32_t *hub_to_place = nullptr; // [n_hubs]
	double wild_speed = 18.0;
	const float *flight_speeds = nullptr;  // [5] optional
};

inline void solve_build_travel_cost_matrix(const TravelMatrixBuildInputs &in, AgencyTravelMatrix &out) {
	const int32_t n = in.n_places > 0 ? in.n_places : 0;
	const int32_t h_count = in.n_hubs > 0 ? in.n_hubs : 0;

	out.n_places = n;
	out.n_hubs = h_count;
	out.flight_wp_cache.clear();

	out.place_pos_x.resize(static_cast<size_t>(n));
	out.place_pos_y.resize(static_cast<size_t>(n));
	out.is_hub.resize(static_cast<size_t>(n));
	if (n > 0) {
		if (in.place_pos_x != nullptr) {
			std::memcpy(out.place_pos_x.data(), in.place_pos_x, static_cast<size_t>(n) * sizeof(float));
		} else {
			std::fill(out.place_pos_x.begin(), out.place_pos_x.end(), 0.0f);
		}
		if (in.place_pos_y != nullptr) {
			std::memcpy(out.place_pos_y.data(), in.place_pos_y, static_cast<size_t>(n) * sizeof(float));
		} else {
			std::fill(out.place_pos_y.begin(), out.place_pos_y.end(), 0.0f);
		}
		if (in.is_hub != nullptr) {
			std::memcpy(out.is_hub.data(), in.is_hub, static_cast<size_t>(n) * sizeof(uint8_t));
		} else {
			std::fill(out.is_hub.begin(), out.is_hub.end(), uint8_t{ 0 });
		}
	}

	out.hub_to_place.resize(static_cast<size_t>(h_count));
	if (h_count > 0 && in.hub_to_place != nullptr) {
		std::memcpy(out.hub_to_place.data(), in.hub_to_place, static_cast<size_t>(h_count) * sizeof(int32_t));
	} else {
		std::fill(out.hub_to_place.begin(), out.hub_to_place.end(), -1);
	}

	if (in.flight_speeds != nullptr) {
		for (int i = 0; i < 5; ++i) {
			out.flight_speeds[i] = in.flight_speeds[i];
		}
	}

	// Step 4: Binary-heap Dijkstra from each hub (exact float32 storage + double arithmetic parity).
	const size_t total_cells = static_cast<size_t>(h_count) * static_cast<size_t>(h_count);
	out.hub_cost_matrix.assign(total_cells, AG_UNREACHABLE);
	out.hub_next_hop.assign(total_cells, -1);

	if (h_count > 0 && in.adj_head != nullptr) {
		std::vector<float> dist(static_cast<size_t>(h_count));
		std::vector<int32_t> first_hop(static_cast<size_t>(h_count));
		size_t heap_cap = static_cast<size_t>(std::max<int32_t>(32, h_count * 2));
		std::vector<float> heap_d(heap_cap);
		std::vector<int32_t> heap_u(heap_cap);

		const float inf_f = static_cast<float>(AG_INF_COST);
		const double half_inf = AG_INF_COST * 0.5;

		for (int32_t src = 0; src < h_count; ++src) {
			std::fill(dist.begin(), dist.end(), inf_f);
			std::fill(first_hop.begin(), first_hop.end(), -1);
			dist[static_cast<size_t>(src)] = 0.0f;
			first_hop[static_cast<size_t>(src)] = src;
			heap_d[0] = 0.0f;
			heap_u[0] = src;
			size_t hsize = 1;

			while (hsize > 0) {
				const double du = static_cast<double>(heap_d[0]);
				const int32_t u = heap_u[0];
				--hsize;
				if (hsize > 0) {
					const double ld = static_cast<double>(heap_d[hsize]);
					const int32_t lu = heap_u[hsize];
					size_t pos = 0;
					while (true) {
						const size_t left = (pos << 1u) + 1u;
						if (left >= hsize) {
							break;
						}
						size_t best = left;
						const size_t right = left + 1u;
						if (right < hsize) {
							const double rd = static_cast<double>(heap_d[right]);
							const double ld_c = static_cast<double>(heap_d[left]);
							if (rd < ld_c || (rd == ld_c && heap_u[right] < heap_u[left])) {
								best = right;
							}
						}
						const double bd = static_cast<double>(heap_d[best]);
						if (bd < ld || (bd == ld && heap_u[best] < lu)) {
							heap_d[pos] = static_cast<float>(bd);
							heap_u[pos] = heap_u[best];
							pos = best;
						} else {
							break;
						}
					}
					heap_d[pos] = static_cast<float>(ld);
					heap_u[pos] = lu;
				}
				if (du > static_cast<double>(dist[static_cast<size_t>(u)]) + AG_EPS) {
					continue;
				}
				const int32_t u_hop = first_hop[static_cast<size_t>(u)];
				const bool is_src = (u == src);
				const int32_t e_start = in.adj_head[u];
				const int32_t e_end = in.adj_head[u + 1];
				for (int32_t ei = e_start; ei < e_end; ++ei) {
					const int32_t v = in.adj_to[ei];
					const double nd = du + static_cast<double>(in.adj_w[ei]);
					const double dv = static_cast<double>(dist[static_cast<size_t>(v)]);
					if (nd <= dv + AG_EPS) {
						const int32_t cand_hop = is_src ? v : u_hop;
						if (nd < dv - AG_EPS || first_hop[static_cast<size_t>(v)] < 0 || cand_hop < first_hop[static_cast<size_t>(v)]) {
							dist[static_cast<size_t>(v)] = static_cast<float>(nd);
							first_hop[static_cast<size_t>(v)] = cand_hop;
							if (hsize >= heap_cap) {
								heap_cap *= 2u;
								heap_d.resize(heap_cap);
								heap_u.resize(heap_cap);
							}
							size_t ins = hsize++;
							while (ins > 0) {
								const size_t par = (ins - 1u) >> 1u;
								const double pd = static_cast<double>(heap_d[par]);
								if (nd < pd || (nd == pd && v < heap_u[par])) {
									heap_d[ins] = static_cast<float>(pd);
									heap_u[ins] = heap_u[par];
									ins = par;
								} else {
									break;
								}
							}
							heap_d[ins] = static_cast<float>(nd);
							heap_u[ins] = v;
						}
					}
				}
			}

			const size_t row_off = static_cast<size_t>(src) * static_cast<size_t>(h_count);
			for (int32_t dst = 0; dst < h_count; ++dst) {
				const double dval = static_cast<double>(dist[static_cast<size_t>(dst)]);
				if (dval < half_inf) {
					out.hub_cost_matrix[row_off + static_cast<size_t>(dst)] = static_cast<float>(dval);
					out.hub_next_hop[row_off + static_cast<size_t>(dst)] = first_hop[static_cast<size_t>(dst)];
				}
			}
		}
	}

	// Step 5: Connect off-network feeders to nearest hub using X-sorted hub pruning.
	out.feeder_hub_idx.assign(static_cast<size_t>(n), -1);
	out.feeder_cost.assign(static_cast<size_t>(n), AG_UNREACHABLE);
	for (int32_t idx = 0; idx < n; ++idx) {
		if (out.is_hub[static_cast<size_t>(idx)] == 1u && in.place_to_hub != nullptr) {
			out.feeder_hub_idx[static_cast<size_t>(idx)] = in.place_to_hub[idx];
			out.feeder_cost[static_cast<size_t>(idx)] = 0.0f;
		}
	}

	if (h_count > 0) {
		std::vector<float> hub_x(static_cast<size_t>(h_count));
		std::vector<float> hub_y(static_cast<size_t>(h_count));
		for (int32_t h = 0; h < h_count; ++h) {
			int32_t pidx = out.hub_to_place[static_cast<size_t>(h)];
			hub_x[static_cast<size_t>(h)] = (pidx >= 0 && pidx < n) ? out.place_pos_x[static_cast<size_t>(pidx)] : 0.0f;
			hub_y[static_cast<size_t>(h)] = (pidx >= 0 && pidx < n) ? out.place_pos_y[static_cast<size_t>(pidx)] : 0.0f;
		}
		std::vector<int32_t> h_order(static_cast<size_t>(h_count));
		for (int32_t h = 0; h < h_count; ++h) {
			h_order[static_cast<size_t>(h)] = h;
		}
		std::sort(h_order.begin(), h_order.end(), [&](int32_t a, int32_t b) {
			const double xa = static_cast<double>(hub_x[static_cast<size_t>(a)]);
			const double xb = static_cast<double>(hub_x[static_cast<size_t>(b)]);
			return xa != xb ? xa < xb : a < b;
		});
		std::vector<float> sh_x(static_cast<size_t>(h_count));
		std::vector<float> sh_y(static_cast<size_t>(h_count));
		std::vector<int32_t> sh_h(static_cast<size_t>(h_count));
		for (int32_t k = 0; k < h_count; ++k) {
			const int32_t hi_id = h_order[static_cast<size_t>(k)];
			sh_x[static_cast<size_t>(k)] = hub_x[static_cast<size_t>(hi_id)];
			sh_y[static_cast<size_t>(k)] = hub_y[static_cast<size_t>(hi_id)];
			sh_h[static_cast<size_t>(k)] = hi_id;
		}

		const double inv_wild = 1.0 / std::max(AG_EPS, in.wild_speed);
		for (int32_t idx = 0; idx < n; ++idx) {
			if (out.is_hub[static_cast<size_t>(idx)] == 1u) {
				continue;
			}
			const double px = static_cast<double>(out.place_pos_x[static_cast<size_t>(idx)]);
			const double py = static_cast<double>(out.place_pos_y[static_cast<size_t>(idx)]);
			int32_t lo = 0;
			int32_t hi = h_count;
			while (lo < hi) {
				const int32_t mid = (lo + hi) >> 1;
				if (static_cast<double>(sh_x[static_cast<size_t>(mid)]) < px) {
					lo = mid + 1;
				} else {
					hi = mid;
				}
			}
			int32_t best_h = -1;
			double best_d2 = AG_INF_COST;
			int32_t r_i = lo;
			while (r_i < h_count) {
				const double dx = static_cast<double>(sh_x[static_cast<size_t>(r_i)]) - px;
				const double dx2 = dx * dx;
				if (dx2 > best_d2) {
					break;
				}
				const double dy = static_cast<double>(sh_y[static_cast<size_t>(r_i)]) - py;
				const double d2 = dx2 + dy * dy;
				const int32_t hid = sh_h[static_cast<size_t>(r_i)];
				if (d2 < best_d2 || (d2 == best_d2 && (best_h < 0 || hid < best_h))) {
					best_d2 = d2;
					best_h = hid;
				}
				++r_i;
			}
			int32_t l_i = lo - 1;
			while (l_i >= 0) {
				const double dx = px - static_cast<double>(sh_x[static_cast<size_t>(l_i)]);
				const double dx2 = dx * dx;
				if (dx2 > best_d2) {
					break;
				}
				const double dy = static_cast<double>(sh_y[static_cast<size_t>(l_i)]) - py;
				const double d2 = dx2 + dy * dy;
				const int32_t hid = sh_h[static_cast<size_t>(l_i)];
				if (d2 < best_d2 || (d2 == best_d2 && (best_h < 0 || hid < best_h))) {
					best_d2 = d2;
					best_h = hid;
				}
				--l_i;
			}
			if (best_h >= 0) {
				out.feeder_hub_idx[static_cast<size_t>(idx)] = best_h;
				out.feeder_cost[static_cast<size_t>(idx)] = static_cast<float>(std::sqrt(best_d2) * inv_wild);
			}
		}
	}

	// Step 6: Build X-sorted spatial index for flight corridor AABB queries.
	out.x_sorted_pos_x.resize(static_cast<size_t>(n));
	out.x_sorted_pos_y.resize(static_cast<size_t>(n));
	out.x_sorted_idx.resize(static_cast<size_t>(n));
	if (n > 0) {
		std::vector<int32_t> x_order(static_cast<size_t>(n));
		for (int32_t i = 0; i < n; ++i) {
			x_order[static_cast<size_t>(i)] = i;
		}
		std::sort(x_order.begin(), x_order.end(), [&](int32_t a, int32_t b) {
			const double xa = static_cast<double>(out.place_pos_x[static_cast<size_t>(a)]);
			const double xb = static_cast<double>(out.place_pos_x[static_cast<size_t>(b)]);
			return xa != xb ? xa < xb : a < b;
		});
		for (int32_t k = 0; k < n; ++k) {
			const int32_t pi = x_order[static_cast<size_t>(k)];
			out.x_sorted_pos_x[static_cast<size_t>(k)] = out.place_pos_x[static_cast<size_t>(pi)];
			out.x_sorted_pos_y[static_cast<size_t>(k)] = out.place_pos_y[static_cast<size_t>(pi)];
			out.x_sorted_idx[static_cast<size_t>(k)] = pi;
		}
	}
}

inline const std::vector<int32_t> &get_or_build_flight_waypoints(
		AgencyTravelMatrix &mat, int32_t o_idx, int32_t d_idx, std::vector<int32_t> &local_tmp) {
	const uint64_t key = (static_cast<uint64_t>(static_cast<uint32_t>(o_idx)) << 32u) |
			static_cast<uint64_t>(static_cast<uint32_t>(d_idx));
	{
		std::lock_guard<std::mutex> lk(mat.flight_wp_mutex);
		auto it = mat.flight_wp_cache.find(key);
		if (it != mat.flight_wp_cache.end()) {
			local_tmp = it->second;
			return local_tmp;
		}
	}

	local_tmp.clear();
	local_tmp.push_back(o_idx);

	const double ox = static_cast<double>(mat.place_pos_x[static_cast<size_t>(o_idx)]);
	const double oy = static_cast<double>(mat.place_pos_y[static_cast<size_t>(o_idx)]);
	const double dx_pos = static_cast<double>(mat.place_pos_x[static_cast<size_t>(d_idx)]);
	const double dy_pos = static_cast<double>(mat.place_pos_y[static_cast<size_t>(d_idx)]);
	const double vx = dx_pos - ox;
	const double vy = dy_pos - oy;
	const double len_sq = vx * vx + vy * vy;

	if (len_sq <= AG_EPS) {
		local_tmp.push_back(d_idx);
		std::lock_guard<std::mutex> lk(mat.flight_wp_mutex);
		if (mat.flight_wp_cache.size() < AgencyTravelMatrix::MAX_FLIGHT_WP_CACHE) {
			mat.flight_wp_cache.emplace(key, local_tmp);
		}
		return local_tmp;
	}

	const double dist = std::sqrt(len_sq);
	const int32_t n_bins = (dist >= 25.0)
			? ag_detail::clamp_i32(static_cast<int32_t>(std::round(dist / 35.0)), 1, 10)
			: 0;
	const int32_t n_places = mat.n_places;
	if (n_bins > 0 && n_places > 2) {
		int32_t best_idx[10];
		float best_d2[10];
		const double max_corridor = std::max(25.0, dist * 0.25);
		const double max_corridor_sq = max_corridor * max_corridor;
		const float max_corridor_sq_f = static_cast<float>(max_corridor_sq);
		for (int32_t b = 0; b < n_bins; ++b) {
			best_idx[b] = -1;
			best_d2[b] = max_corridor_sq_f;
		}
		const double inv_len_sq = 1.0 / len_sq;
		const double bin_scale = static_cast<double>(n_bins) / 0.90;

		const double pad = max_corridor + AG_EPS;
		const double min_x = std::min(ox, dx_pos) - pad;
		const double max_x = std::max(ox, dx_pos) + pad;
		const double min_y = std::min(oy, dy_pos) - pad;
		const double max_y = std::max(oy, dy_pos) + pad;

		const float *xs_x = mat.x_sorted_pos_x.data();
		const float *xs_y = mat.x_sorted_pos_y.data();
		const int32_t *xs_i = mat.x_sorted_idx.data();
		int32_t lo = 0;
		int32_t hi = n_places;
		while (lo < hi) {
			const int32_t mid = (lo + hi) >> 1;
			if (static_cast<double>(xs_x[mid]) < min_x) {
				lo = mid + 1;
			} else {
				hi = mid;
			}
		}
		for (int32_t k = lo; k < n_places; ++k) {
			const double rx = static_cast<double>(xs_x[k]);
			if (rx > max_x) {
				break;
			}
			const double ry = static_cast<double>(xs_y[k]);
			if (ry >= min_y && ry <= max_y) {
				const int32_t i = xs_i[k];
				if (i != o_idx && i != d_idx) {
					const double px = rx - ox;
					const double py = ry - oy;
					const double t = (px * vx + py * vy) * inv_len_sq;
					if (t > 0.05 && t < 0.95) {
						const double perp_x = px - vx * t;
						const double perp_y = py - vy * t;
						const double d2 = perp_x * perp_x + perp_y * perp_y;
						if (d2 < max_corridor_sq) {
							const int32_t b = ag_detail::clamp_i32(
									static_cast<int32_t>(std::floor((t - 0.05) * bin_scale)), 0, n_bins - 1);
							const double bd = static_cast<double>(best_d2[b]);
							if (d2 < bd || (d2 == bd && (best_idx[b] < 0 || i < best_idx[b]))) {
								best_d2[b] = static_cast<float>(d2);
								best_idx[b] = i;
							}
						}
					}
				}
			}
		}

		int32_t prev_idx = o_idx;
		for (int32_t b = 0; b < n_bins; ++b) {
			const int32_t cand = best_idx[b];
			if (cand >= 0 && cand != prev_idx && cand != d_idx) {
				local_tmp.push_back(cand);
				prev_idx = cand;
			}
		}
	}
	local_tmp.push_back(d_idx);

	{
		std::lock_guard<std::mutex> lk(mat.flight_wp_mutex);
		if (mat.flight_wp_cache.size() < AgencyTravelMatrix::MAX_FLIGHT_WP_CACHE) {
			mat.flight_wp_cache.emplace(key, local_tmp);
		}
	}
	return local_tmp;
}

inline void solve_step_travelers_batch(
		AgencyTravelMatrix &mat,
		int32_t n_trav,
		const int32_t *o_idx_arr,
		const int32_t *d_idx_arr,
		const int32_t *realm_arr,
		const int32_t *elapsed_arr,
		const int32_t *total_arr,
		std::vector<int32_t> &hop_scratch,
		std::vector<int32_t> &out_step_idx) {
	out_step_idx.assign(static_cast<size_t>(n_trav), -1);
	if (n_trav <= 0 || mat.n_places <= 0) {
		return;
	}
	const int32_t n_places = mat.n_places;
	const int32_t h_cnt = mat.n_hubs;
	if (static_cast<int32_t>(hop_scratch.size()) < h_cnt) {
		hop_scratch.resize(static_cast<size_t>(std::max<int32_t>(1, h_cnt)));
	}
	std::vector<int32_t> wp_tmp;
	wp_tmp.reserve(16);

	for (int32_t i = 0; i < n_trav; ++i) {
		const int32_t o_idx = o_idx_arr[i];
		const int32_t d_idx = d_idx_arr[i];
		if (o_idx < 0 || o_idx >= n_places || d_idx < 0 || d_idx >= n_places) {
			out_step_idx[static_cast<size_t>(i)] = -1;
			continue;
		}
		if (o_idx == d_idx) {
			out_step_idx[static_cast<size_t>(i)] = o_idx;
			continue;
		}
		const int32_t band = ag_detail::clamp_i32(realm_arr[i], 0, 4);
		const int32_t tot = std::max<int32_t>(1, total_arr[i]);
		const double frac = static_cast<double>(elapsed_arr[i]) / static_cast<double>(tot);

		if (band == 0) {
			const int32_t h_o = mat.feeder_hub_idx[static_cast<size_t>(o_idx)];
			const int32_t h_d = mat.feeder_hub_idx[static_cast<size_t>(d_idx)];
			if (h_o < 0 || h_d < 0 || h_o >= h_cnt || h_d >= h_cnt ||
					mat.feeder_cost[static_cast<size_t>(o_idx)] < 0.0f ||
					mat.feeder_cost[static_cast<size_t>(d_idx)] < 0.0f) {
				out_step_idx[static_cast<size_t>(i)] = -1;
				continue;
			}
			if (mat.hub_cost_matrix[static_cast<size_t>(h_o) * static_cast<size_t>(h_cnt) + static_cast<size_t>(h_d)] < 0.0f) {
				out_step_idx[static_cast<size_t>(i)] = -1;
				continue;
			}
			int32_t cur = h_o;
			int32_t steps = 0;
			hop_scratch[0] = cur;
			while (cur != h_d && steps < h_cnt) {
				const int32_t nxt = mat.hub_next_hop[static_cast<size_t>(cur) * static_cast<size_t>(h_cnt) + static_cast<size_t>(h_d)];
				if (nxt < 0 || nxt >= h_cnt) {
					cur = -1;
					break;
				}
				cur = nxt;
				++steps;
				if (steps < h_cnt) {
					hop_scratch[static_cast<size_t>(steps)] = cur;
				}
			}
			if (cur != h_d) {
				out_step_idx[static_cast<size_t>(i)] = -1;
				continue;
			}
			const int32_t has_o_feeder = (mat.is_hub[static_cast<size_t>(o_idx)] == 0u) ? 1 : 0;
			const int32_t has_d_feeder = (mat.is_hub[static_cast<size_t>(d_idx)] == 0u) ? 1 : 0;
			const int32_t path_len = has_o_feeder + (steps + 1) + has_d_feeder;
			const int32_t wp_idx = ag_detail::clamp_i32(
					static_cast<int32_t>(std::floor(static_cast<double>(path_len) * frac)), 0, path_len - 1);
			if (has_o_feeder == 1 && wp_idx == 0) {
				out_step_idx[static_cast<size_t>(i)] = o_idx;
			} else if (has_d_feeder == 1 && wp_idx == path_len - 1) {
				out_step_idx[static_cast<size_t>(i)] = d_idx;
			} else {
				out_step_idx[static_cast<size_t>(i)] = mat.hub_to_place[static_cast<size_t>(hop_scratch[static_cast<size_t>(wp_idx - has_o_feeder)])];
			}
		} else {
			if (mat.flight_speeds[band] <= 0.0f) {
				out_step_idx[static_cast<size_t>(i)] = -1;
				continue;
			}
			const std::vector<int32_t> &wps = get_or_build_flight_waypoints(mat, o_idx, d_idx, wp_tmp);
			if (wps.empty()) {
				out_step_idx[static_cast<size_t>(i)] = -1;
				continue;
			}
			const int32_t wn = static_cast<int32_t>(wps.size());
			const int32_t f_wp_idx = ag_detail::clamp_i32(
					static_cast<int32_t>(std::floor(static_cast<double>(wn) * frac)), 0, wn - 1);
			out_step_idx[static_cast<size_t>(i)] = wps[static_cast<size_t>(f_wp_idx)];
		}
	}
}

struct AgencyStepActiveTravelersInputs {
	int32_t n_trav = 0;
	int32_t n_slots = 0;
	int32_t n_places = 0;
	bool has_places = true;
	bool has_hidden_places = false;
	bool has_sr_snap = false;
	bool has_auc_snap = false;
	bool has_war_places = false;

	const uint8_t *s2_flags = nullptr;          // [n_slots]
	const int32_t *s2_realm = nullptr;          // [n_slots]
	const int32_t *s2_place_idx = nullptr;      // [n_slots] optional (target rival location check #78 P2-1)
	const uint8_t *hidden_place_mask = nullptr; // [n_places] optional
	const uint8_t *sr_place_mask = nullptr;     // [n_places] optional
	const uint8_t *auc_place_mask = nullptr;    // [n_places] optional
	const uint8_t *war_place_mask = nullptr;    // [n_places] optional

	const int32_t *tr_slot = nullptr;          // [n_trav]
	const int32_t *tr_o_mat = nullptr;         // [n_trav]
	const int32_t *tr_d_mat = nullptr;         // [n_trav]
	const int32_t *tr_dest_s2 = nullptr;       // [n_trav]
	const int32_t *tr_eta = nullptr;           // [n_trav]
	const int32_t *tr_total = nullptr;         // [n_trav]
	const int32_t *tr_prev_step_mat = nullptr; // [n_trav]
	const uint8_t *tr_cat = nullptr;           // [n_trav] 0=none,1=person,2=sr,3=auc,4=war,5=relic
	const int32_t *tr_ref_slot = nullptr;      // [n_trav]
	const uint8_t *tr_has_ref = nullptr;       // [n_trav]
};

struct AgencyStepActiveTravelersOutputs {
	std::vector<int32_t> out_eta;
	std::vector<int32_t> out_step_mat;
	std::vector<int32_t> arrived_idx;
	std::vector<int32_t> cancelled_idx;
	std::vector<int32_t> verify_idx;
	std::vector<int32_t> mid_valid_idx;
	std::vector<int32_t> step_changed_idx;
	std::vector<int32_t> hop_scratch;
	std::vector<int32_t> local_tmp;
};

inline int32_t ag_compute_step_mat_idx(
		AgencyTravelMatrix &mat,
		int32_t oi,
		int32_t di,
		int32_t realm_idx,
		int32_t elapsed,
		int32_t total,
		std::vector<int32_t> &hop_scratch,
		std::vector<int32_t> &local_tmp) {
	const int32_t n_places = mat.n_places;
	const int32_t h_cnt = mat.n_hubs;
	if (oi < 0 || oi >= n_places || di < 0 || di >= n_places) {
		return -1;
	}
	if (oi == di) {
		return oi;
	}
	const int32_t t = std::max<int32_t>(1, total);
	const int32_t e = ag_detail::clamp_i32(elapsed, 0, t);
	if (e == 0) {
		return oi;
	}
	if (e >= t) {
		return di;
	}
	const double frac = ag_detail::clamp_d(static_cast<double>(e) / static_cast<double>(t), 0.0, 1.0);
	const int32_t band = ag_detail::clamp_i32(realm_idx, 0, 4);
	if (band == 0) {
		const int32_t h_o = mat.feeder_hub_idx[static_cast<size_t>(oi)];
		const int32_t h_d = mat.feeder_hub_idx[static_cast<size_t>(di)];
		if (h_o < 0 || h_d < 0 || mat.feeder_cost[static_cast<size_t>(oi)] < 0.0f || mat.feeder_cost[static_cast<size_t>(di)] < 0.0f) {
			return -1;
		}
		if (mat.hub_cost_matrix[static_cast<size_t>(h_o) * static_cast<size_t>(h_cnt) + static_cast<size_t>(h_d)] < 0.0f) {
			return -1;
		}
		int32_t cur = h_o;
		int32_t steps = 0;
		hop_scratch[0] = cur;
		while (cur != h_d && steps < h_cnt) {
			const int32_t nxt = mat.hub_next_hop[static_cast<size_t>(cur) * static_cast<size_t>(h_cnt) + static_cast<size_t>(h_d)];
			if (nxt < 0) {
				cur = -1;
				break;
			}
			cur = nxt;
			++steps;
			if (steps < h_cnt) {
				hop_scratch[static_cast<size_t>(steps)] = cur;
			}
		}
		if (cur != h_d) {
			return -1;
		}
		const int32_t has_o_f = (mat.is_hub[static_cast<size_t>(oi)] == 0u) ? 1 : 0;
		const int32_t has_d_f = (mat.is_hub[static_cast<size_t>(di)] == 0u) ? 1 : 0;
		const int32_t path_len = has_o_f + (steps + 1) + has_d_f;
		const int32_t wp_idx = ag_detail::clamp_i32(static_cast<int32_t>(std::floor(static_cast<double>(path_len) * frac)), 0, path_len - 1);
		if (has_o_f == 1 && wp_idx == 0) {
			return oi;
		}
		if (has_d_f == 1 && wp_idx == path_len - 1) {
			return di;
		}
		return mat.hub_to_place[static_cast<size_t>(hop_scratch[static_cast<size_t>(wp_idx - has_o_f)])];
	}
	if (mat.flight_speeds[band] <= 0.0f) {
		return -1;
	}
	const auto &wps = get_or_build_flight_waypoints(mat, oi, di, local_tmp);
	if (wps.empty()) {
		return -1;
	}
	const int32_t wn = static_cast<int32_t>(wps.size());
	const int32_t f_idx = ag_detail::clamp_i32(static_cast<int32_t>(std::floor(static_cast<double>(wn) * frac)), 0, wn - 1);
	return wps[static_cast<size_t>(f_idx)];
}

inline void solve_step_active_travelers(
		AgencyTravelMatrix &mat,
		const AgencyStepActiveTravelersInputs &in,
		AgencyStepActiveTravelersOutputs &out) {
	const int32_t n = in.n_trav;
	out.out_eta.resize(static_cast<size_t>(std::max<int32_t>(0, n)));
	out.out_step_mat.resize(static_cast<size_t>(std::max<int32_t>(0, n)));
	out.arrived_idx.clear();
	out.cancelled_idx.clear();
	out.verify_idx.clear();
	out.mid_valid_idx.clear();
	out.step_changed_idx.clear();
	if (n <= 0) {
		return;
	}
	if (static_cast<int32_t>(out.hop_scratch.size()) < mat.n_hubs) {
		out.hop_scratch.resize(static_cast<size_t>(std::max<int32_t>(1, mat.n_hubs)));
	}
	out.mid_valid_idx.reserve(static_cast<size_t>(n));
	out.step_changed_idx.reserve(static_cast<size_t>(n));
	out.arrived_idx.reserve(static_cast<size_t>(n / 4 + 16));

	for (int32_t i = 0; i < n; ++i) {
		out.out_eta[static_cast<size_t>(i)] = in.tr_eta[i];
		out.out_step_mat[static_cast<size_t>(i)] = -1;

		const int32_t sl = in.tr_slot[i];
		if (sl < 0 || sl >= in.n_slots) {
			out.cancelled_idx.push_back(i);
			continue;
		}
		const uint8_t s2f = in.s2_flags[sl];
		if ((s2f & AG_S2_ALIVE) == 0u || (s2f & (AG_S2_IS_BEAST | AG_S2_IS_PLAYER)) != 0u) {
			out.cancelled_idx.push_back(i);
			continue;
		}
		const int32_t ds2 = in.tr_dest_s2[i];
		if (in.has_places) {
			if (ds2 < 0 || ds2 >= in.n_places) {
				out.cancelled_idx.push_back(i);
				continue;
			}
			if (in.has_hidden_places && in.hidden_place_mask != nullptr && in.hidden_place_mask[ds2] != 0u) {
				out.cancelled_idx.push_back(i);
				continue;
			}
		}

		const uint8_t cat = in.tr_cat[i];
		const bool has_ref = (in.tr_has_ref[i] != 0u);
		int32_t status = 1; // 1 = valid, 0 = cancel, 2 = verify in GDScript
		if (has_ref && cat == 1u) {
			const int32_t rsl = in.tr_ref_slot[i];
			if (rsl >= 0 && rsl < in.n_slots) {
				const bool alive_ok = ((in.s2_flags[rsl] & AG_S2_ALIVE) != 0u);
				const bool loc_ok = (in.s2_place_idx == nullptr || ds2 < 0 || in.s2_place_idx[rsl] == ds2);
				status = (alive_ok && loc_ok) ? 1 : 0;
			} else {
				status = 2;
			}
		} else if (has_ref && cat == 0u) {
			status = 2;
		} else if (cat == 2u) {
			if (!has_ref && in.has_sr_snap && in.sr_place_mask != nullptr && ds2 >= 0 && ds2 < in.n_places) {
				status = (in.sr_place_mask[ds2] != 0u) ? 1 : 0;
			} else {
				status = 2;
			}
		} else if (cat == 3u) {
			if (!has_ref && in.has_auc_snap && in.auc_place_mask != nullptr && ds2 >= 0 && ds2 < in.n_places) {
				status = (in.auc_place_mask[ds2] != 0u) ? 1 : 0;
			} else {
				status = 2;
			}
		} else if (cat == 4u) {
			if (!has_ref && in.has_war_places && in.war_place_mask != nullptr && ds2 >= 0 && ds2 < in.n_places) {
				status = (in.war_place_mask[ds2] != 0u) ? 1 : 0;
			} else {
				status = 2;
			}
		} else if (cat == 5u && has_ref) {
			status = 2;
		}

		if (status == 0) {
			out.cancelled_idx.push_back(i);
			continue;
		}

		const int32_t next_eta = in.tr_eta[i] - 1;
		out.out_eta[static_cast<size_t>(i)] = next_eta;
		if (next_eta > 0) {
			const int32_t tot = std::max<int32_t>(1, in.tr_total[i]);
			const int32_t step_m = ag_compute_step_mat_idx(
					mat, in.tr_o_mat[i], in.tr_d_mat[i], in.s2_realm[sl], tot - next_eta, tot, out.hop_scratch, out.local_tmp);
			out.out_step_mat[static_cast<size_t>(i)] = step_m;
			if (status == 2) {
				out.verify_idx.push_back(i);
			} else {
				out.mid_valid_idx.push_back(i);
				if (step_m >= 0 && step_m != in.tr_prev_step_mat[i]) {
					out.step_changed_idx.push_back(i);
				}
			}
		} else {
			if (status == 2) {
				out.verify_idx.push_back(i);
			} else {
				out.arrived_idx.push_back(i);
			}
		}
	}
}

// =================================================================================================
// Kernel 2: solve_agency_eval_due_batch (Filter + Demote + Canonical Sort + Formula B + Roulette)
// =================================================================================================

struct AgencyEvalDueInputs {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_places = 0;
	int32_t n_regs = 0;
	int32_t n_sects = 0;
	int32_t n_ambs = 0;
	int32_t n_cast_keys = 0;

	const int32_t *living_slots = nullptr;       // [n_living]
	const uint8_t *s2_flags = nullptr;           // [n_slots]
	const int32_t *s2_realm = nullptr;           // [n_slots]
	const int32_t *s2_stage = nullptr;           // [n_slots]
	const int32_t *s2_sect_idx = nullptr;        // [n_slots]
	const int32_t *s2_place_idx = nullptr;       // [n_slots]
	const int32_t *s2_reg_idx = nullptr;         // [n_slots]

	const int32_t *ag_phase_id = nullptr;        // [n_slots]
	const int32_t *ag_pid_lex_rank = nullptr;    // [n_slots]
	const uint8_t *ag_pid_bytes = nullptr;
	int32_t ag_pid_bytes_len = 0;
	const int32_t *ag_pid_offsets = nullptr;     // [n_slots + 1]
	const int32_t *ag_person_flags = nullptr;    // [n_slots] (bitmask as uint32)
	const int32_t *ag_attitude = nullptr;        // [n_slots]
	const int32_t *ag_cast_key_idx = nullptr;    // [n_slots]
	const uint8_t *ag_agent_flags = nullptr;     // [n_slots]
	const uint8_t *ag_sticky_tier = nullptr;     // [n_slots]
	const int32_t *ag_promoted_season = nullptr; // [n_slots]
	const int32_t *ag_last_notable = nullptr;    // [n_slots]
	const int32_t *ag_amb_expires = nullptr;     // [n_slots]
	const double *ag_trait_sums = nullptr;       // [n_slots * n_ambs]
	const double *ag_mem_bias = nullptr;         // [n_slots * AG_GK_COUNT] optional
	const int32_t *ag_cd_until = nullptr;        // [n_slots * n_ambs]

	// Sparse season sets (slot indices).
	const int32_t *traveling_slots = nullptr;
	int32_t n_traveling = 0;
	const int32_t *claimed_slots = nullptr;
	int32_t n_claimed = 0;
	const int32_t *active_arc_slots = nullptr;
	int32_t n_active_arc = 0;
	const int32_t *active_prodigy_slots = nullptr;
	int32_t n_active_prodigy = 0;
	const int32_t *top50_slots = nullptr;
	int32_t n_top50 = 0;
	const int32_t *relic_holder_slots = nullptr;
	int32_t n_relic_holders = 0;
	const int32_t *strong_tie_slots = nullptr;
	int32_t n_strong_ties = 0;
	const int32_t *mortal_tie_slots = nullptr;
	int32_t n_mortal_ties = 0;
	const int32_t *mortal_reloc_slots = nullptr;
	int32_t n_mortal_reloc = 0;
	const int32_t *tie_mask_slots = nullptr;
	const int32_t *tie_mask_vals = nullptr;
	int32_t n_tie_masks = 0;
	const uint8_t *featured_cast_mask = nullptr; // [n_cast_keys]

	// WorldPull per-place / per-region / per-sect compact arrays.
	const double *place_qi = nullptr;            // [n_places]
	const int32_t *place_danger = nullptr;       // [n_places]
	const uint8_t *place_pull_flags = nullptr;   // [n_places]
	const uint8_t *reg_pull_flags = nullptr;     // [n_regs]
	const uint8_t *sect_has_war_front = nullptr; // [n_sects]

	bool has_hq = false;
	bool has_aucs = false;
	bool has_srs = false;
	bool has_relics = false;
	bool has_trns = false;
	bool has_mkts = false;
	bool has_sects = false;
	bool has_hubs = false;
	bool has_war_regions = false;
	bool has_war_any = false;
	bool has_crisis_regions = false;
	bool has_crisis_any = false;
	double median_qi = 1.0;
	double top_qi_85 = 0.85;
	double sr_base_pull = 0.0;
	double relic_base_pull = 0.0;

	// Compiled ambition arrays (length n_ambs).
	const double *base_weights = nullptr;
	const int32_t *realm_mins = nullptr;
	const int32_t *realm_maxs = nullptr;
	const uint8_t *requires_travel = nullptr;
	const uint8_t *is_reloc = nullptr;
	const double *tg0 = nullptr;
	const double *tg1 = nullptr;
	const double *tg2 = nullptr;
	const int32_t *goal_kinds = nullptr;
	const int32_t *sect_hq_pidx = nullptr;

	double tb_min = -0.8;
	double tb_max = 2.0;
	double tp_min = 0.0;
	double tp_max = 3.0;
	double wp_min = 0.0;
	double wp_max = 2.5;

	int32_t abs_season = 0;
	int32_t cad_0 = 1;
	int32_t cad_1 = 3;
	int32_t cad_2 = 10;
	int32_t demote_idle = 80;
	bool is_embodied = false;
	int32_t reveal_att = 30;
	uint32_t goal_seed_prefix_hash = FNV1A_OFFSET;
};

struct AgencyEvalDueOutputs {
	int32_t eval_count = 0;
	std::vector<int32_t> demote_slots;
	std::vector<int32_t> demote_floor;
	std::vector<int32_t> demote_sticky;

	std::vector<int32_t> due_slots;
	std::vector<uint8_t> due_eff_tier;
	std::vector<uint8_t> due_sticky;
	std::vector<uint8_t> due_did_demote;
	std::vector<int32_t> due_chosen_idx;
	std::vector<int64_t> due_rng_state;

	// Scratch buffers reused across calls.
	std::vector<uint16_t> slot_season_bits;
	std::vector<uint8_t> slot_tie_mask;
	struct DueEntry {
		int32_t sl;
		int32_t lex;
		uint8_t eff_tier;
		uint8_t sticky;
		uint8_t did_demote;
	};
	std::vector<DueEntry> due_work;
	std::vector<double> weights_tmp;
};

inline void solve_agency_eval_due_batch(const AgencyEvalDueInputs &in, AgencyEvalDueOutputs &out) {
	out.eval_count = 0;
	out.demote_slots.clear();
	out.demote_floor.clear();
	out.demote_sticky.clear();
	out.due_slots.clear();
	out.due_eff_tier.clear();
	out.due_sticky.clear();
	out.due_did_demote.clear();
	out.due_chosen_idx.clear();
	out.due_rng_state.clear();

	const int32_t n_slots = in.n_slots;
	const int32_t n_living = in.n_living;
	const int32_t n_ambs = in.n_ambs;
	if (n_slots <= 0 || n_living <= 0 || n_ambs <= 0) {
		return;
	}

	static constexpr uint16_t SB_TRAVELING = 1u << 0;
	static constexpr uint16_t SB_CLAIMED = 1u << 1;
	static constexpr uint16_t SB_ACTIVE_ARC = 1u << 2;
	static constexpr uint16_t SB_PRODIGY = 1u << 3;
	static constexpr uint16_t SB_TOP50 = 1u << 4;
	static constexpr uint16_t SB_RELIC_HOLDER = 1u << 5;
	static constexpr uint16_t SB_STRONG_TIE = 1u << 6;
	static constexpr uint16_t SB_MORTAL_TIE = 1u << 7;
	static constexpr uint16_t SB_MORTAL_RELOC = 1u << 8;

	out.slot_season_bits.assign(static_cast<size_t>(n_slots), uint16_t{ 0 });
	out.slot_tie_mask.assign(static_cast<size_t>(n_slots), uint8_t{ 0 });
	uint16_t *sb = out.slot_season_bits.data();
	uint8_t *stm = out.slot_tie_mask.data();

	auto scatter_bit = [&](const int32_t *arr, int32_t cnt, uint16_t bit) {
		if (arr == nullptr) {
			return;
		}
		for (int32_t i = 0; i < cnt; ++i) {
			const int32_t sl = arr[i];
			if (sl >= 0 && sl < n_slots) {
				sb[sl] |= bit;
			}
		}
	};
	scatter_bit(in.traveling_slots, in.n_traveling, SB_TRAVELING);
	scatter_bit(in.claimed_slots, in.n_claimed, SB_CLAIMED);
	scatter_bit(in.active_arc_slots, in.n_active_arc, SB_ACTIVE_ARC);
	scatter_bit(in.active_prodigy_slots, in.n_active_prodigy, SB_PRODIGY);
	scatter_bit(in.top50_slots, in.n_top50, SB_TOP50);
	scatter_bit(in.relic_holder_slots, in.n_relic_holders, SB_RELIC_HOLDER);
	scatter_bit(in.strong_tie_slots, in.n_strong_ties, SB_STRONG_TIE);
	scatter_bit(in.mortal_tie_slots, in.n_mortal_ties, SB_MORTAL_TIE);
	scatter_bit(in.mortal_reloc_slots, in.n_mortal_reloc, SB_MORTAL_RELOC);

	if (in.tie_mask_slots != nullptr && in.tie_mask_vals != nullptr) {
		for (int32_t i = 0; i < in.n_tie_masks; ++i) {
			const int32_t sl = in.tie_mask_slots[i];
			if (sl >= 0 && sl < n_slots) {
				stm[sl] = static_cast<uint8_t>(in.tie_mask_vals[i] & 0xFF);
			}
		}
	}

	// Pass 1: Filter living cultivators, compute Formula E floor/demotion & Formula A cadence.
	out.due_work.clear();
	out.due_work.reserve(static_cast<size_t>(n_living / 4 + 64));

	const int32_t abs_s = in.abs_season;
	const int32_t cad_0 = std::max<int32_t>(1, in.cad_0);
	const int32_t cad_1 = std::max<int32_t>(1, in.cad_1);
	const int32_t cad_2 = std::max<int32_t>(1, in.cad_2);
	const int32_t demote_idle = std::max<int32_t>(1, in.demote_idle);

	for (int32_t li = 0; li < n_living; ++li) {
		const int32_t sl = in.living_slots[li];
		if (sl < 0 || sl >= n_slots) {
			continue;
		}
		const uint8_t s2f = in.s2_flags[sl];
		if ((s2f & AG_S2_ALIVE) == 0u || (s2f & (AG_S2_IS_BEAST | AG_S2_IS_PLAYER)) != 0u) {
			continue;
		}
		const uint16_t sbits = sb[sl];
		if ((sbits & (SB_TRAVELING | SB_CLAIMED)) != 0u) {
			continue;
		}
		const int32_t p0 = in.ag_pid_offsets[sl];
		const int32_t p1 = in.ag_pid_offsets[sl + 1];
		if (p1 <= p0) {
			continue;
		}

		const uint8_t af = in.ag_agent_flags[sl];
		const bool has_agent = (af & AG_AF_HAS_AGENT) != 0u;
		const uint32_t pf = static_cast<uint32_t>(in.ag_person_flags[sl]);
		const int32_t realm_idx = in.s2_realm[sl];

		int32_t floor_tier = 2;
		const int32_t ck_idx = in.ag_cast_key_idx[sl];
		const bool is_feat_cast = (ck_idx >= 0 && ck_idx < in.n_cast_keys && in.featured_cast_mask != nullptr && in.featured_cast_mask[ck_idx] != 0u);
		if (realm_idx >= 3 ||
				(pf & (AG_PF_IS_TONG_CHU | AG_PF_PRIOR_PLAYER | AG_PF_EVERGREEN_PRODIGY)) != 0u ||
				(af & AG_AF_HAS_ARC_ID) != 0u ||
				(sbits & (SB_ACTIVE_ARC | SB_PRODIGY)) != 0u ||
				is_feat_cast) {
			floor_tier = 0;
		} else if ((pf & (AG_PF_HAS_CAST_KEY | AG_PF_IS_SENIOR_RANK)) != 0u ||
				realm_idx >= 2 ||
				(sbits & (SB_TOP50 | SB_RELIC_HOLDER | SB_STRONG_TIE)) != 0u ||
				(in.is_embodied && (in.ag_attitude[sl] >= in.reveal_att || (sbits & SB_MORTAL_TIE) != 0u))) {
			floor_tier = 1;
		}

		int32_t cur_sticky = has_agent ? ag_detail::clamp_i32(static_cast<int32_t>(in.ag_sticky_tier[sl]), 0, 2) : 2;
		bool did_demote = false;
		if (has_agent && cur_sticky < 2 && cur_sticky < floor_tier) {
			const int32_t last_notable = in.ag_last_notable[sl];
			if (last_notable >= 0 && (abs_s - last_notable) >= demote_idle) {
				cur_sticky = std::min<int32_t>(2, cur_sticky + 1);
				did_demote = true;
			}
		}

		const int32_t eff_tier = (floor_tier < cur_sticky) ? floor_tier : cur_sticky;
		bool is_due = has_agent && (in.ag_promoted_season[sl] == abs_s);
		if (!is_due) {
			const int32_t cad = (eff_tier == 0) ? cad_0 : ((eff_tier == 1) ? cad_1 : cad_2);
			is_due = ag_detail::posmod_i32(abs_s + in.ag_phase_id[sl], cad) == 0;
		}

		if (!is_due) {
			if (did_demote) {
				out.demote_slots.push_back(sl);
				out.demote_floor.push_back(floor_tier);
				out.demote_sticky.push_back(cur_sticky);
			}
			continue;
		}

		out.eval_count += 1;

		if (has_agent && !did_demote && (af & AG_AF_HAS_AMBITION) != 0u && abs_s < in.ag_amb_expires[sl]) {
			continue;
		}

		out.due_work.push_back({ sl, in.ag_pid_lex_rank[sl], static_cast<uint8_t>(eff_tier), static_cast<uint8_t>(cur_sticky), static_cast<uint8_t>(did_demote ? 1 : 0) });
	}

	if (out.due_work.empty()) {
		return;
	}

	// Canonical lex sort of due agents (exact `due_pids.sort()` order).
	std::sort(out.due_work.begin(), out.due_work.end(),
			[](const AgencyEvalDueOutputs::DueEntry &a, const AgencyEvalDueOutputs::DueEntry &b) {
				return a.lex < b.lex;
			});

	// Pass 2: Formula B scoring + exact PCG32 weighted roulette for every due agent.
	out.weights_tmp.resize(static_cast<size_t>(n_ambs));
	double *wbuf = out.weights_tmp.data();

	const size_t n_due = out.due_work.size();
	out.due_slots.reserve(n_due);
	out.due_eff_tier.reserve(n_due);
	out.due_sticky.reserve(n_due);
	out.due_did_demote.reserve(n_due);
	out.due_chosen_idx.reserve(n_due);
	out.due_rng_state.reserve(n_due);

	for (size_t di = 0; di < n_due; ++di) {
		const auto &de = out.due_work[di];
		const int32_t sl = de.sl;
		const int32_t tier = static_cast<int32_t>(de.eff_tier);
		const uint8_t af = in.ag_agent_flags[sl];
		const bool has_agent = (af & AG_AF_HAS_AGENT) != 0u;
		const bool has_cds = (af & AG_AF_HAS_COOLDOWNS) != 0u;
		const uint32_t pf = static_cast<uint32_t>(in.ag_person_flags[sl]);
		const int32_t realm_idx = in.s2_realm[sl];
		const int32_t stage_val = in.s2_stage[sl];
		const int32_t sect_idx = in.s2_sect_idx[sl];
		const bool has_sect = (sect_idx >= 0 && sect_idx < in.n_sects);
		const bool sect_at_war = has_sect && in.sect_has_war_front != nullptr && in.sect_has_war_front[sect_idx] != 0u;
		const int32_t place_idx = in.s2_place_idx[sl];
		const bool has_place = (place_idx >= 0 && place_idx < in.n_places);
		const int32_t reg_idx = in.s2_reg_idx[sl];
		const bool has_reg = (reg_idx >= 0 && reg_idx < in.n_regs);

		const double cur_qi = (has_place && in.place_qi != nullptr) ? in.place_qi[place_idx] : 1.0;
		const int32_t pdanger = (has_place && in.place_danger != nullptr) ? in.place_danger[place_idx] : 1;
		const uint8_t plf = (has_place && in.place_pull_flags != nullptr) ? in.place_pull_flags[place_idx] : uint8_t{ 0 };
		const uint8_t rgf = (has_reg && in.reg_pull_flags != nullptr) ? in.reg_pull_flags[reg_idx] : uint8_t{ 0 };

		const bool reloc_protected = in.is_embodied &&
				(in.ag_attitude[sl] >= in.reveal_att || (sb[sl] & SB_MORTAL_RELOC) != 0u);

		const bool has_feud_field = (pf & AG_PF_HAS_FEUD_FIELD) != 0u;
		const bool has_rival_field = (pf & AG_PF_HAS_RIVAL_FIELD) != 0u;
		uint8_t tie_mask = stm[sl];
		if (has_feud_field) {
			tie_mask |= 1u;
		}
		if (has_rival_field) {
			tie_mask |= 2u;
		}
		const bool injured = (pf & AG_PF_INJURED) != 0u;
		const bool is_bottleneck = (pf & AG_PF_IS_BOTTLENECK) != 0u;

		const double *tg_arr = (tier <= 0) ? in.tg0 : ((tier == 1) ? in.tg1 : in.tg2);
		const double *tsums = in.ag_trait_sums + static_cast<size_t>(sl) * static_cast<size_t>(n_ambs);
		const int32_t *cds = in.ag_cd_until + static_cast<size_t>(sl) * static_cast<size_t>(n_ambs);

		double total_w = 0.0;
		int32_t last_pos = -1;

		for (int32_t i = 0; i < n_ambs; ++i) {
			const double base_w = in.base_weights[i];
			if (base_w <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}
			if (has_cds && abs_s < cds[i]) {
				wbuf[i] = 0.0;
				continue;
			}
			if (realm_idx < in.realm_mins[i] || realm_idx > in.realm_maxs[i]) {
				wbuf[i] = 0.0;
				continue;
			}
			if (reloc_protected && (in.is_reloc[i] == 1u || (in.requires_travel != nullptr && in.requires_travel[i] == 1u))) {
				wbuf[i] = 0.0;
				continue;
			}
			const double tier_gate = tg_arr[i];
			if (tier_gate <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}

			const int32_t gk = in.goal_kinds[i];
			if (gk == AG_GK_SERVE_SECT && !has_sect) {
				wbuf[i] = 0.0;
				continue;
			}
			if (gk == AG_GK_EXPLORE_SR && !in.has_srs) {
				wbuf[i] = 0.0;
				continue;
			}
			if (gk == AG_GK_SEEK_TREASURE && !in.has_relics && !in.has_srs) {
				wbuf[i] = 0.0;
				continue;
			}

			double raw_pull = 0.0;
			double raw_tp = 0.0;

			switch (gk) {
				case AG_GK_SEEK_BREAKTHROUGH:
					raw_pull = is_bottleneck ? 0.90 : ((stage_val >= 2) ? 0.40 : 0.15);
					if (in.has_hq) {
						raw_pull += (cur_qi < in.top_qi_85) ? 0.35 : 0.15;
					}
					if (in.has_aucs) {
						raw_pull += 0.30;
						if ((rgf & AG_RGF_AUC) != 0u) {
							raw_pull += 0.15;
						}
					}
					if (in.has_srs) {
						raw_pull += 0.20;
					}
					break;
				case AG_GK_HUNT_RIVAL:
					if (has_feud_field || has_rival_field) {
						raw_pull = 0.95;
					}
					if (sect_at_war) {
						raw_pull += 0.65;
					} else if (in.has_war_regions && (rgf & AG_RGF_WAR) != 0u) {
						raw_pull += 0.25;
					}
					if (in.has_trns) {
						raw_pull += 0.30;
					}
					if (raw_pull > 0.0 && realm_idx >= 1) {
						raw_pull += 0.10;
					}
					if ((tie_mask & 1u) != 0u) {
						raw_tp += 1.6;
					}
					if ((tie_mask & 2u) != 0u) {
						raw_tp += 0.7;
					}
					break;
				case AG_GK_EXPLORE_SR:
					raw_pull = in.sr_base_pull;
					if (has_place) {
						if ((rgf & AG_RGF_SR) != 0u) {
							raw_pull += 0.40;
						}
						if ((plf & AG_PLF_SR) != 0u) {
							raw_pull += 0.25;
						}
					}
					if (realm_idx >= 1) {
						raw_pull += 0.15;
					}
					break;
				case AG_GK_SEEK_TREASURE:
					if (in.has_relics) {
						raw_pull = in.relic_base_pull;
						if (has_place) {
							if ((rgf & AG_RGF_RELIC) != 0u) {
								raw_pull += 0.40;
							}
							if ((plf & AG_PLF_RELIC) != 0u) {
								raw_pull += 0.30;
							}
						}
						if (realm_idx >= 1) {
							raw_pull += 0.15;
						}
					} else {
						raw_pull = 0.35;
					}
					break;
				case AG_GK_SERVE_SECT:
					if (sect_at_war) {
						raw_pull = 1.25;
					}
					if (in.has_trns) {
						raw_pull += 0.45;
						if ((rgf & AG_RGF_TRN) != 0u) {
							raw_pull += 0.20;
						}
					}
					if (in.has_crisis_regions && (rgf & AG_RGF_CRISIS) != 0u) {
						raw_pull += 0.40;
					}
					raw_pull += 0.20;
					if ((pf & AG_PF_IS_RAW_SENIOR_RANK) != 0u) {
						raw_pull += 0.15;
					}
					if (has_sect && has_place && in.sect_hq_pidx != nullptr) {
						const int32_t hq_s = in.sect_hq_pidx[sect_idx];
						if (hq_s >= 0 && place_idx != hq_s) {
							raw_pull += 2.20;
						}
					}
					break;
				case AG_GK_TRADE_OR_AUCTION:
					if (in.has_aucs) {
						raw_pull = 0.95;
						if (has_place) {
							if ((rgf & AG_RGF_AUC) != 0u) {
								raw_pull += 0.40;
							}
							if ((plf & AG_PLF_AUC) != 0u) {
								raw_pull += 0.25;
							}
						}
					}
					if (in.has_trns) {
						raw_pull += 0.30;
						if (has_place && (rgf & AG_RGF_TRN) != 0u) {
							raw_pull += 0.20;
						}
					}
					if (in.has_mkts) {
						raw_pull += 0.25;
						if ((pf & AG_PF_LINH_THACH_200) != 0u) {
							raw_pull += 0.20;
						}
					}
					break;
				case AG_GK_SEEK_MASTER_OR_DAO_LU:
					if ((pf & AG_PF_NO_MASTER_OR_PARTNER) != 0u) {
						raw_pull = 0.55;
					}
					if (!has_sect && in.has_sects) {
						raw_pull += 0.35;
					}
					if (in.has_trns) {
						raw_pull += 0.35;
					}
					if (in.has_hubs) {
						raw_pull += 0.30;
					}
					if (in.has_aucs) {
						raw_pull += 0.20;
					}
					if ((tie_mask & 4u) != 0u) {
						raw_tp += 0.8;
					}
					if ((tie_mask & 8u) != 0u) {
						raw_tp += 0.4;
					}
					break;
				case AG_GK_FLEE_DANGER:
					if (in.has_crisis_any) {
						if (has_place && (plf & AG_PLF_CRISIS) != 0u) {
							raw_pull += 1.20;
						} else if ((rgf & AG_RGF_CRISIS) != 0u) {
							raw_pull += 0.75;
						}
					}
					if (in.has_war_any) {
						if (has_place && (plf & AG_PLF_WAR) != 0u) {
							raw_pull += 0.95;
						} else if ((rgf & AG_RGF_WAR) != 0u) {
							raw_pull += 0.40;
						}
					}
					if (pdanger >= realm_idx + 3) {
						raw_pull += 0.45;
					}
					if (injured) {
						raw_pull += 0.50;
					}
					if ((tie_mask & 1u) != 0u && (injured || realm_idx <= 1)) {
						raw_tp = 0.8;
					}
					break;
				case AG_GK_WANDER_FOR_FATE:
					if (in.has_hubs) {
						raw_pull = 0.70;
						if (has_place && (rgf & AG_RGF_HUB) != 0u) {
							raw_pull += 0.35;
						}
					}
					if (in.has_srs || in.has_relics) {
						raw_pull += 0.30;
					}
					if (!has_sect) {
						raw_pull += 0.30;
					}
					if (in.has_hq && cur_qi < in.median_qi) {
						raw_pull += 0.25;
					}
					break;
				case AG_GK_CULTIVATE_DILIGENTLY:
					raw_pull = 0.20;
					if (cur_qi >= in.top_qi_85) {
						raw_pull += 0.65;
					} else if (cur_qi >= in.median_qi) {
						raw_pull += 0.35;
					}
					if (has_place && (plf & (AG_PLF_CRISIS | AG_PLF_WAR)) != 0u) {
						raw_pull -= 0.25;
					}
					if (has_sect && has_place && in.sect_hq_pidx != nullptr) {
						const int32_t hq_c = in.sect_hq_pidx[sect_idx];
						if (hq_c >= 0) {
							if (place_idx == hq_c) {
								raw_pull += 0.50;
							} else {
								raw_pull = 0.0;
							}
						}
					}
					break;
				default:
					break;
			}

			const double wp = ag_detail::clamp_d(raw_pull, in.wp_min, in.wp_max);
			const double tp = ag_detail::clamp_d(raw_tp, in.tp_min, in.tp_max);
			if ((gk == AG_GK_FLEE_DANGER || gk == AG_GK_HUNT_RIVAL) && wp <= 0.0 && tp <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}

			double tb_raw = tsums[i];
			if (gk == AG_GK_SEEK_BREAKTHROUGH) {
				if (is_bottleneck) {
					tb_raw += 0.35;
				} else if (stage_val >= 2) {
					tb_raw += 0.15;
				}
			} else if (gk == AG_GK_WANDER_FOR_FATE && realm_idx == 0 && !has_sect) {
				tb_raw += 0.15;
			} else if (gk == AG_GK_FLEE_DANGER && injured) {
				tb_raw += 0.35;
			} else if (gk == AG_GK_CULTIVATE_DILIGENTLY && has_sect && has_place && in.sect_hq_pidx != nullptr) {
				const int32_t hq_tb = in.sect_hq_pidx[sect_idx];
				if (hq_tb >= 0 && place_idx != hq_tb) {
					tb_raw -= 0.80;
				}
			} else if (gk == AG_GK_SERVE_SECT && has_sect && has_place && in.sect_hq_pidx != nullptr) {
				const int32_t hq_st = in.sect_hq_pidx[sect_idx];
				if (hq_st >= 0 && place_idx != hq_st) {
					tb_raw += 1.20;
				}
			}

			const double tb = ag_detail::clamp_d(tb_raw, in.tb_min, in.tb_max);
			const double mb = (in.ag_mem_bias != nullptr && gk >= 0 && gk < AG_GK_COUNT)
					? in.ag_mem_bias[static_cast<size_t>(sl) * static_cast<size_t>(AG_GK_COUNT) + static_cast<size_t>(gk)]
					: 0.0;
			const double mult = std::max(0.0, 1.0 + tb + mb + tp + wp);
			const double w = base_w * mult * tier_gate;
			wbuf[i] = w;
			if (w > 0.0) {
				total_w += w;
				last_pos = i;
			}
		}

		int32_t chosen = -1;
		uint64_t rng_state_after = 0;
		if (total_w > 0.0 && last_pos >= 0) {
			const int32_t p0 = in.ag_pid_offsets[sl];
			const int32_t p1 = in.ag_pid_offsets[sl + 1];
			uint32_t h = fnv1a_continue(in.goal_seed_prefix_hash, in.ag_pid_bytes + p0, static_cast<size_t>(p1 - p0));
			h = fnv1a_continue_str(h, ":goal", 5u);
			Pcg32 rng;
			rng.seed(static_cast<uint64_t>(h));
			const double roll = static_cast<double>(rng.randf()) * total_w;
			double acc = 0.0;
			chosen = last_pos;
			for (int32_t i = 0; i < n_ambs; ++i) {
				const double w = wbuf[i];
				if (w > 0.0) {
					acc += w;
					if (roll < acc) {
						chosen = i;
						break;
					}
				}
			}
			rng_state_after = rng.state;
		} else {
			// Skip zero-byte idle Tier-2 agents that have no existing agent dict and didn't demote.
			if (de.eff_tier >= 2u && de.sticky >= 2u && !has_agent && de.did_demote == 0u) {
				continue;
			}
		}

		out.due_slots.push_back(sl);
		out.due_eff_tier.push_back(de.eff_tier);
		out.due_sticky.push_back(de.sticky);
		out.due_did_demote.push_back(de.did_demote);
		out.due_chosen_idx.push_back(chosen);
		out.due_rng_state.push_back(static_cast<int64_t>(rng_state_after));
	}
}

// =================================================================================================
// Kernel 2B & 2C: Split Filter-Due + Score-and-Plan (with live lt200 + C++ pick_destination & ETA)
// =================================================================================================
// Slot-indexed static tie mask bits (maintained O(1) in WorldDB):
//   b0 (1)  = has_feud
//   b2 (4)  = has_dao_lu
//   b3 (8)  = has_bond (ket_nghia / su_do / companion)
//   b4 (16) = has_strong_static
//   b5 (32) = has_feud_dict (coloc feud_pids)
static constexpr uint8_t AG_STM_FEUD = 1u << 0;
static constexpr uint8_t AG_STM_DAO_LU = 1u << 2;
static constexpr uint8_t AG_STM_BOND = 1u << 3;
static constexpr uint8_t AG_STM_STRONG = 1u << 4;
static constexpr uint8_t AG_STM_FEUD_DICT = 1u << 5;
static constexpr uint8_t AG_STM_HOOK_TIE = 1u << 6;
static constexpr uint8_t AG_STM_PIN_DAO_LU = 1u << 7;

struct AgencyFilterDueInputs {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t abs_season = 0;
	int32_t cad_0 = 1;
	int32_t cad_1 = 2;
	int32_t cad_2 = 6;
	int32_t demote_idle = 16;
	bool is_embodied = false;
	int32_t reveal_att = 15;

	const int32_t *living_slots = nullptr;
	const uint8_t *s2_flags = nullptr;
	const int32_t *s2_realm = nullptr;
	const int32_t *ag_phase_id = nullptr;
	const int32_t *ag_pid_lex_rank = nullptr;
	const int32_t *ag_person_flags = nullptr;
	const int32_t *ag_attitude = nullptr;
	const int32_t *ag_cast_key_idx = nullptr;
	const uint8_t *ag_agent_flags = nullptr;
	const uint8_t *ag_sticky_tier = nullptr;
	const int32_t *ag_promoted_season = nullptr;
	const int32_t *ag_last_notable = nullptr;
	const int32_t *ag_amb_expires = nullptr;

	// Direct O(1) slot-indexed static tie mask from WorldDB (zero 2,500-key dict packing!).
	const uint8_t *slot_tie_static_mask = nullptr;
	int32_t n_slot_tie_static = 0;
	// Live hostile soft tie slots (rival / enmity not yet decayed): adds strong_tie + tie_mask bit 1 (2).
	const int32_t *hostile_soft_slots = nullptr;
	int32_t n_hostile_soft = 0;

	const int32_t *traveling_slots = nullptr;
	int32_t n_traveling = 0;
	const int32_t *claimed_slots = nullptr;
	int32_t n_claimed = 0;
	const int32_t *active_arc_slots = nullptr;
	int32_t n_active_arc = 0;
	const int32_t *active_prodigy_slots = nullptr;
	int32_t n_active_prodigy = 0;
	const int32_t *top50_slots = nullptr;
	int32_t n_top50 = 0;
	const int32_t *relic_holder_slots = nullptr;
	int32_t n_relic_holder = 0;
	const int32_t *mortal_tie_slots = nullptr;
	int32_t n_mortal_tie = 0;
	const int32_t *mortal_reloc_slots = nullptr;
	int32_t n_mortal_reloc = 0;
	const uint8_t *featured_cast_mask = nullptr;
	int32_t n_cast_keys = 0;
};

struct AgencyFilterDueOutputs {
	int32_t eval_count = 0;
	std::vector<int32_t> demote_slots;
	std::vector<int32_t> demote_floor;
	std::vector<int32_t> demote_sticky;
	std::vector<int32_t> due_slots;
	std::vector<uint8_t> due_eff_tier;
	std::vector<uint8_t> due_sticky;
	std::vector<uint8_t> due_did_demote;
	std::vector<uint8_t> due_reloc_prot;
	std::vector<uint8_t> due_tie_mask;

	std::vector<uint8_t> slot_bits;
	std::vector<uint8_t> slot_hostile_soft;
	struct DueEntry {
		int32_t sl;
		int32_t lex;
		uint8_t eff_tier;
		uint8_t sticky;
		uint8_t did_demote;
		uint8_t reloc_prot;
		uint8_t tie_mask;
	};
	std::vector<DueEntry> due_work;
};

inline void solve_agency_filter_due_batch(const AgencyFilterDueInputs &in, AgencyFilterDueOutputs &out) {
	out.eval_count = 0;
	out.demote_slots.clear();
	out.demote_floor.clear();
	out.demote_sticky.clear();
	out.due_slots.clear();
	out.due_eff_tier.clear();
	out.due_sticky.clear();
	out.due_did_demote.clear();
	out.due_reloc_prot.clear();
	out.due_tie_mask.clear();
	out.due_work.clear();

	const int32_t n_slots = in.n_slots;
	const int32_t n_living = in.n_living;
	if (n_slots <= 0 || n_living <= 0) {
		return;
	}

	static constexpr uint8_t SB_SKIP = 1u << 0;
	static constexpr uint8_t SB_ACTIVE_ARC = 1u << 1;
	static constexpr uint8_t SB_PRODIGY = 1u << 2;
	static constexpr uint8_t SB_TOP50 = 1u << 3;
	static constexpr uint8_t SB_RELIC_HOLDER = 1u << 4;
	static constexpr uint8_t SB_MORTAL_TIE = 1u << 5;
	static constexpr uint8_t SB_MORTAL_RELOC = 1u << 6;
	static constexpr uint8_t SB_HOSTILE_SOFT = 1u << 7;

	out.slot_bits.assign(static_cast<size_t>(n_slots), uint8_t{ 0 });
	uint8_t *sb = out.slot_bits.data();

	auto mark_slots = [sb, n_slots](const int32_t *arr, int32_t cnt, uint8_t bit) {
		if (arr == nullptr || cnt <= 0) {
			return;
		}
		for (int32_t i = 0; i < cnt; ++i) {
			const int32_t sl = arr[i];
			if (sl >= 0 && sl < n_slots) {
				sb[sl] |= bit;
			}
		}
	};
	mark_slots(in.traveling_slots, in.n_traveling, SB_SKIP);
	mark_slots(in.claimed_slots, in.n_claimed, SB_SKIP);
	mark_slots(in.active_arc_slots, in.n_active_arc, SB_ACTIVE_ARC);
	mark_slots(in.active_prodigy_slots, in.n_active_prodigy, SB_PRODIGY);
	mark_slots(in.top50_slots, in.n_top50, SB_TOP50);
	mark_slots(in.relic_holder_slots, in.n_relic_holder, SB_RELIC_HOLDER);
	mark_slots(in.hostile_soft_slots, in.n_hostile_soft, SB_HOSTILE_SOFT);
	if (in.is_embodied) {
		mark_slots(in.mortal_tie_slots, in.n_mortal_tie, SB_MORTAL_TIE);
		mark_slots(in.mortal_reloc_slots, in.n_mortal_reloc, SB_MORTAL_RELOC);
	}

	const int32_t abs_s = in.abs_season;
	const int32_t cad_0 = std::max<int32_t>(1, in.cad_0);
	const int32_t cad_1 = std::max<int32_t>(1, in.cad_1);
	const int32_t cad_2 = std::max<int32_t>(1, in.cad_2);
	const int32_t demote_idle = std::max<int32_t>(1, in.demote_idle);

	for (int32_t li = 0; li < n_living; ++li) {
		const int32_t sl = in.living_slots[li];
		if (sl < 0 || sl >= n_slots) {
			continue;
		}
		const uint8_t s2f = in.s2_flags[sl];
		if ((s2f & AG_S2_ALIVE) == 0u || (s2f & (AG_S2_IS_BEAST | AG_S2_IS_PLAYER)) != 0u) {
			continue;
		}
		const uint8_t sbits = sb[sl];
		if ((sbits & SB_SKIP) != 0u) {
			continue;
		}

		const uint8_t st_tie = (in.slot_tie_static_mask != nullptr && sl < in.n_slot_tie_static)
				? in.slot_tie_static_mask[sl]
				: uint8_t{ 0 };
		const bool has_strong_tie = ((st_tie & AG_STM_STRONG) != 0u) || ((sbits & SB_HOSTILE_SOFT) != 0u);

		const uint8_t af = in.ag_agent_flags[sl];
		const bool has_agent = (af & AG_AF_HAS_AGENT) != 0u;
		const uint32_t pf = static_cast<uint32_t>(in.ag_person_flags[sl]);
		const int32_t realm_idx = in.s2_realm[sl];

		int32_t floor_tier = 2;
		const int32_t ck_idx = in.ag_cast_key_idx[sl];
		const bool is_feat_cast = (ck_idx >= 0 && ck_idx < in.n_cast_keys && in.featured_cast_mask != nullptr && in.featured_cast_mask[ck_idx] != 0u);
		if (realm_idx >= 3 ||
				(pf & (AG_PF_IS_TONG_CHU | AG_PF_PRIOR_PLAYER | AG_PF_EVERGREEN_PRODIGY)) != 0u ||
				(af & AG_AF_HAS_ARC_ID) != 0u ||
				(sbits & (SB_ACTIVE_ARC | SB_PRODIGY)) != 0u ||
				is_feat_cast) {
			floor_tier = 0;
		} else if ((pf & (AG_PF_HAS_CAST_KEY | AG_PF_IS_SENIOR_RANK)) != 0u ||
				realm_idx >= 2 ||
				has_strong_tie ||
				(sbits & (SB_TOP50 | SB_RELIC_HOLDER)) != 0u ||
				(in.is_embodied && (in.ag_attitude[sl] >= in.reveal_att || (sbits & SB_MORTAL_TIE) != 0u))) {
			floor_tier = 1;
		}

		int32_t cur_sticky = has_agent ? ag_detail::clamp_i32(static_cast<int32_t>(in.ag_sticky_tier[sl]), 0, 2) : 2;
		bool did_demote = false;
		if (has_agent && cur_sticky < 2 && cur_sticky < floor_tier) {
			const int32_t last_notable = in.ag_last_notable[sl];
			if (last_notable >= 0 && (abs_s - last_notable) >= demote_idle) {
				cur_sticky = std::min<int32_t>(2, cur_sticky + 1);
				did_demote = true;
			}
		}

		const int32_t eff_tier = (floor_tier < cur_sticky) ? floor_tier : cur_sticky;
		bool is_due = has_agent && (in.ag_promoted_season[sl] == abs_s);
		if (!is_due) {
			const int32_t cad = (eff_tier == 0) ? cad_0 : ((eff_tier == 1) ? cad_1 : cad_2);
			is_due = ag_detail::posmod_i32(abs_s + in.ag_phase_id[sl], cad) == 0;
		}

		if (!is_due) {
			if (did_demote) {
				out.demote_slots.push_back(sl);
				out.demote_floor.push_back(floor_tier);
				out.demote_sticky.push_back(cur_sticky);
			}
			continue;
		}

		out.eval_count += 1;

		if (has_agent && !did_demote && (af & AG_AF_HAS_AMBITION) != 0u && abs_s < in.ag_amb_expires[sl]) {
			continue;
		}

		const uint8_t reloc_prot = (in.is_embodied &&
				(in.ag_attitude[sl] >= in.reveal_att || (sbits & SB_MORTAL_RELOC) != 0u))
				? uint8_t{ 1 }
				: uint8_t{ 0 };
		uint8_t tmask = (st_tie & (AG_STM_FEUD | AG_STM_DAO_LU | AG_STM_BOND));
		if ((sbits & SB_HOSTILE_SOFT) != 0u) {
			tmask |= 2u;
		}
		out.due_work.push_back({
				sl,
				in.ag_pid_lex_rank[sl],
				static_cast<uint8_t>(eff_tier),
				static_cast<uint8_t>(cur_sticky),
				static_cast<uint8_t>(did_demote ? 1 : 0),
				reloc_prot,
				tmask,
		});
	}

	if (out.due_work.empty()) {
		return;
	}

	std::sort(out.due_work.begin(), out.due_work.end(),
			[](const AgencyFilterDueOutputs::DueEntry &a, const AgencyFilterDueOutputs::DueEntry &b) {
				return a.lex < b.lex;
			});

	const size_t n_due = out.due_work.size();
	out.due_slots.reserve(n_due);
	out.due_eff_tier.reserve(n_due);
	out.due_sticky.reserve(n_due);
	out.due_did_demote.reserve(n_due);
	out.due_reloc_prot.reserve(n_due);
	out.due_tie_mask.reserve(n_due);
	for (size_t i = 0; i < n_due; ++i) {
		const auto &de = out.due_work[i];
		out.due_slots.push_back(de.sl);
		out.due_eff_tier.push_back(de.eff_tier);
		out.due_sticky.push_back(de.sticky);
		out.due_did_demote.push_back(de.did_demote);
		out.due_reloc_prot.push_back(de.reloc_prot);
		out.due_tie_mask.push_back(de.tie_mask);
	}
}

struct AgencyScoreAndPlanInputs {
	int32_t n_due = 0;
	int32_t n_slots = 0;
	int32_t n_places = 0;
	int32_t n_regs = 0;
	int32_t n_sects = 0;
	int32_t n_ambs = 0;
	int32_t abs_season = 0;
	int32_t max_travel_seasons = 12;
	uint32_t goal_seed_prefix_hash = 0;

	const int32_t *due_slots = nullptr;
	const uint8_t *due_eff_tier = nullptr;
	const uint8_t *due_sticky = nullptr;
	const uint8_t *due_did_demote = nullptr;
	const uint8_t *due_reloc_prot = nullptr;
	const uint8_t *due_tie_mask = nullptr;
	const uint8_t *due_lt200 = nullptr; // Live-refreshed linh_thach >= 200.0 for each due agent!

	const int32_t *s2_realm = nullptr;
	const int32_t *s2_stage = nullptr;
	const int32_t *s2_sect_idx = nullptr;
	const int32_t *s2_place_idx = nullptr;
	const int32_t *s2_reg_idx = nullptr;

	const uint8_t *ag_pid_bytes = nullptr;
	const int32_t *ag_pid_offsets = nullptr;
	const int32_t *ag_person_flags = nullptr;
	const uint8_t *ag_agent_flags = nullptr;
	const double *ag_trait_sums = nullptr;
	const double *ag_mem_bias = nullptr; // [n_slots * AG_GK_COUNT] optional
	const int32_t *ag_cd_until = nullptr;

	const double *place_qi = nullptr;
	const int32_t *place_danger = nullptr;
	const uint8_t *place_pull_flags = nullptr;
	const uint8_t *reg_pull_flags = nullptr;
	const uint8_t *sect_has_war_front = nullptr;

	bool has_hq = false;
	bool has_aucs = false;
	bool has_srs = false;
	bool has_relics = false;
	bool has_trns = false;
	bool has_mkts = false;
	bool has_sects = false;
	bool has_hubs = false;
	bool has_war_regions = false;
	bool has_war_any = false;
	bool has_crisis_regions = false;
	bool has_crisis_any = false;
	double median_qi = 1.0;
	double top_qi_85 = 0.85;
	double sr_base_pull = 0.0;
	double relic_base_pull = 0.0;

	const double *base_weights = nullptr;
	const int32_t *realm_mins = nullptr;
	const int32_t *realm_maxs = nullptr;
	const uint8_t *requires_travel = nullptr;
	const uint8_t *is_reloc = nullptr;
	const double *tg0 = nullptr;
	const double *tg1 = nullptr;
	const double *tg2 = nullptr;
	const int32_t *goal_kinds = nullptr;
	double tb_min = -0.60;
	double tb_max = 0.90;
	double tp_min = 0.0;
	double tp_max = 2.0;
	double wp_min = 0.0;
	double wp_max = 2.0;

	// Destination planning inputs (ALL in WorldDB `s2_place_idx` space `0..n_places-1` so places
	// absent from TravelMatrix preserve exact candidate ordering and return `eta = -1`).
	const AgencyTravelMatrix *mat = nullptr;
	const int32_t *place_to_mat_idx = nullptr; // [n_places] -> mat_idx (-1 if not in travel matrix)

	const int32_t *sr_pidx = nullptr;
	const int32_t *sr_ridx = nullptr;
	int32_t n_sr = 0;

	const int32_t *auc_pidx = nullptr;
	const int32_t *auc_ridx = nullptr;
	const int32_t *auc_fire_season = nullptr;
	int32_t n_auc = 0;

	const int32_t *trn_pidx = nullptr;
	const int32_t *trn_ridx = nullptr;
	int32_t n_trn = 0;

	const int32_t *mkt_pidx = nullptr;
	int32_t n_mkt = 0;

	const int32_t *relic_pidx = nullptr;
	const int32_t *relic_ridx = nullptr;
	int32_t n_relic = 0;

	const int32_t *hq_pidx = nullptr;
	const double *hq_qi = nullptr;
	int32_t n_hq = 0;
	const int32_t *hq_reg_offsets = nullptr; // [n_regs + 1]
	const int32_t *hq_reg_pidx = nullptr;
	const double *hq_reg_qi = nullptr;

	const int32_t *safe_pidx = nullptr;
	int32_t n_safe = 0;
	const int32_t *safe_reg_offsets = nullptr; // [n_regs + 1]
	const int32_t *safe_reg_pidx = nullptr;

	const int32_t *hub_pidx = nullptr;
	const int32_t *hub_ridx = nullptr;
	int32_t n_hub = 0;

	const int32_t *sect_hq_pidx = nullptr; // [n_sects] -> s2_place_idx
	const int32_t *wf_offsets = nullptr;   // [n_sects + 1]
	const int32_t *wf_pidx = nullptr;

	// Optional C++ resolution for `hunt_rival` & `seek_master_or_dao_lu` (eliminates dm2 fallback!).
	const uint8_t *s2_flags = nullptr;          // [n_slots]
	const int32_t *ag_pid_lex_rank = nullptr;   // [n_slots]
	const int32_t *ag_rival_slot = nullptr;     // [n_slots]
	const int32_t *ag_seek_target_slot = nullptr; // [n_slots]
	const int32_t *sect_places_pidx = nullptr;  // [n_sect_places]
	int32_t n_sect_places = 0;
	const int32_t *rival_off = nullptr;         // [n_slots + 1]
	const int32_t *rival_other_sl = nullptr;
	const uint8_t *rival_prio = nullptr;
	bool can_plan_person_goals = false;

	// Optional per-due-slot CSR visited-cycle index arrays (offsets length n_due + 1 when non-null).
	// Each agent holds at most 8 visited_cycle_ids, so scanning [off[di]..off[di+1]) is O(1) and
	// supports unlimited entry indices (0..N-1) without 64-bit bitmask truncation.
	const int32_t *due_vis_sr_off = nullptr;
	const int32_t *due_vis_sr_idx = nullptr;
	const int32_t *due_vis_auc_off = nullptr;
	const int32_t *due_vis_auc_idx = nullptr;
	const int32_t *due_vis_trn_off = nullptr;
	const int32_t *due_vis_trn_idx = nullptr;
	const int32_t *due_vis_rel_off = nullptr;
	const int32_t *due_vis_rel_idx = nullptr;
};

struct AgencyScoreAndPlanOutputs {
	std::vector<int32_t> out_slots;
	std::vector<uint8_t> out_eff_tier;
	std::vector<uint8_t> out_sticky;
	std::vector<uint8_t> out_did_demote;
	std::vector<int32_t> out_chosen_idx;
	// >= 0: chosen s2_place_idx; -1: stay local / no dest; -2: delegate dest pick to GDScript
	std::vector<int32_t> out_dest_mat_idx;
	// > 0: valid trip ETA in seasons; 0: same place / stay local; -1: unreachable or exceeds max_travel_seasons
	std::vector<int32_t> out_eta;
	// >= 0: resolved person target slot for hunt_rival / seek_master_or_dao_lu; -1: none
	std::vector<int32_t> out_dest_ref_slot;
	std::vector<int64_t> out_rng_state;

	std::vector<double> weights_tmp;
	std::vector<int32_t> cand_reg;
	std::vector<int32_t> cand_all;
};

inline bool ag_vis_contains(
		const int32_t *vis_idx,
		int32_t vis_begin,
		int32_t vis_end,
		int32_t entry_i) {
	if (vis_idx == nullptr || vis_begin >= vis_end) {
		return false;
	}
	for (int32_t k = vis_begin; k < vis_end; ++k) {
		if (vis_idx[k] == entry_i) {
			return true;
		}
	}
	return false;
}

inline int32_t ag_pick_entry_place(
		const int32_t *pidx_arr,
		const int32_t *ridx_arr,
		int32_t n_entries,
		int32_t cur_reg,
		int32_t cur_mat_idx,
		Pcg32 &rng,
		bool exclude_current,
		std::vector<int32_t> &cand_reg,
		std::vector<int32_t> &cand_all,
		const int32_t *vis_idx = nullptr,
		int32_t vis_begin = 0,
		int32_t vis_end = 0) {
	if (pidx_arr == nullptr || n_entries <= 0) {
		return -1;
	}
	cand_reg.clear();
	cand_all.clear();
	const bool has_vis = (vis_idx != nullptr && vis_begin < vis_end);
	for (int32_t i = 0; i < n_entries; ++i) {
		if (has_vis && ag_vis_contains(vis_idx, vis_begin, vis_end, i)) {
			continue;
		}
		const int32_t p = pidx_arr[i];
		if (p < 0) {
			continue;
		}
		if (exclude_current && p == cur_mat_idx) {
			continue;
		}
		cand_all.push_back(p);
		if (cur_reg >= 0 && ridx_arr != nullptr && ridx_arr[i] == cur_reg) {
			cand_reg.push_back(p);
		}
	}
	if (!cand_reg.empty()) {
		return cand_reg[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(cand_reg.size())))];
	}
	if (!cand_all.empty()) {
		return cand_all[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(cand_all.size())))];
	}
	return -1;
}

inline int32_t ag_pick_from_list(
		const int32_t *arr,
		int32_t n,
		int32_t cur_mat_idx,
		Pcg32 &rng,
		bool exclude_current) {
	if (arr == nullptr || n <= 0) {
		return -1;
	}
	if (!exclude_current) {
		return arr[ag_detail::randi_range_0(rng, n)];
	}
	if (n == 1) {
		return (arr[0] == cur_mat_idx) ? -1 : arr[0];
	}
	const int32_t start = ag_detail::randi_range_0(rng, n);
	for (int32_t off = 0; off < n; ++off) {
		const int32_t cand = arr[(start + off) % n];
		if (cand != cur_mat_idx) {
			return cand;
		}
	}
	return -1;
}

inline void solve_agency_score_and_plan_batch(const AgencyScoreAndPlanInputs &in, AgencyScoreAndPlanOutputs &out) {
	out.out_slots.clear();
	out.out_eff_tier.clear();
	out.out_sticky.clear();
	out.out_did_demote.clear();
	out.out_chosen_idx.clear();
	out.out_dest_mat_idx.clear();
	out.out_eta.clear();
	out.out_dest_ref_slot.clear();
	out.out_rng_state.clear();

	const int32_t n_due = in.n_due;
	const int32_t n_ambs = in.n_ambs;
	if (n_due <= 0 || n_ambs <= 0) {
		return;
	}

	out.weights_tmp.resize(static_cast<size_t>(n_ambs));
	double *wbuf = out.weights_tmp.data();

	const size_t reserve_n = static_cast<size_t>(n_due);
	out.out_slots.reserve(reserve_n);
	out.out_eff_tier.reserve(reserve_n);
	out.out_sticky.reserve(reserve_n);
	out.out_did_demote.reserve(reserve_n);
	out.out_chosen_idx.reserve(reserve_n);
	out.out_dest_mat_idx.reserve(reserve_n);
	out.out_eta.reserve(reserve_n);
	out.out_dest_ref_slot.reserve(reserve_n);
	out.out_rng_state.reserve(reserve_n);

	const int32_t abs_s = in.abs_season;
	const bool can_plan = (in.mat != nullptr && in.place_to_mat_idx != nullptr);

	for (int32_t di = 0; di < n_due; ++di) {
		const int32_t sl = in.due_slots[di];
		const int32_t tier = static_cast<int32_t>(in.due_eff_tier[di]);
		const uint8_t sticky = in.due_sticky[di];
		const uint8_t did_demote = in.due_did_demote[di];
		const bool reloc_protected = (in.due_reloc_prot[di] != 0u);
		const bool has_lt200 = (in.due_lt200 != nullptr && in.due_lt200[di] != 0u);

		const uint8_t af = in.ag_agent_flags[sl];
		const bool has_agent = (af & AG_AF_HAS_AGENT) != 0u;
		const bool has_cds = (af & AG_AF_HAS_COOLDOWNS) != 0u;
		const uint32_t pf = static_cast<uint32_t>(in.ag_person_flags[sl]);
		const int32_t realm_idx = in.s2_realm[sl];
		const int32_t stage_val = in.s2_stage[sl];
		const int32_t sect_idx = in.s2_sect_idx[sl];
		const bool has_sect = (sect_idx >= 0 && sect_idx < in.n_sects);
		const bool sect_at_war = has_sect && in.sect_has_war_front != nullptr && in.sect_has_war_front[sect_idx] != 0u;
		const int32_t place_idx = in.s2_place_idx[sl];
		const bool has_place = (place_idx >= 0 && place_idx < in.n_places);
		const int32_t reg_idx = in.s2_reg_idx[sl];
		const bool has_reg = (reg_idx >= 0 && reg_idx < in.n_regs);

		const double cur_qi = (has_place && in.place_qi != nullptr) ? in.place_qi[place_idx] : 1.0;
		const int32_t pdanger = (has_place && in.place_danger != nullptr) ? in.place_danger[place_idx] : 1;
		const uint8_t plf = (has_place && in.place_pull_flags != nullptr) ? in.place_pull_flags[place_idx] : uint8_t{ 0 };
		const uint8_t rgf = (has_reg && in.reg_pull_flags != nullptr) ? in.reg_pull_flags[reg_idx] : uint8_t{ 0 };

		const bool has_feud_field = (pf & AG_PF_HAS_FEUD_FIELD) != 0u;
		const bool has_rival_field = (pf & AG_PF_HAS_RIVAL_FIELD) != 0u;
		uint8_t tie_mask = in.due_tie_mask[di];
		if (has_feud_field) {
			tie_mask |= 1u;
		}
		if (has_rival_field) {
			tie_mask |= 2u;
		}
		const bool injured = (pf & AG_PF_INJURED) != 0u;
		const bool is_bottleneck = (pf & AG_PF_IS_BOTTLENECK) != 0u;

		const double *tg_arr = (tier <= 0) ? in.tg0 : ((tier == 1) ? in.tg1 : in.tg2);
		const double *tsums = in.ag_trait_sums + static_cast<size_t>(sl) * static_cast<size_t>(n_ambs);
		const int32_t *cds = in.ag_cd_until + static_cast<size_t>(sl) * static_cast<size_t>(n_ambs);

		double total_w = 0.0;
		int32_t last_pos = -1;

		for (int32_t i = 0; i < n_ambs; ++i) {
			const double base_w = in.base_weights[i];
			if (base_w <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}
			if (has_cds && abs_s < cds[i]) {
				wbuf[i] = 0.0;
				continue;
			}
			if (realm_idx < in.realm_mins[i] || realm_idx > in.realm_maxs[i]) {
				wbuf[i] = 0.0;
				continue;
			}
			if (reloc_protected && (in.is_reloc[i] == 1u || (in.requires_travel != nullptr && in.requires_travel[i] == 1u))) {
				wbuf[i] = 0.0;
				continue;
			}
			const double tier_gate = tg_arr[i];
			if (tier_gate <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}

			const int32_t gk = in.goal_kinds[i];
			if (gk == AG_GK_SERVE_SECT && !has_sect) {
				wbuf[i] = 0.0;
				continue;
			}
			if (gk == AG_GK_EXPLORE_SR && !in.has_srs) {
				wbuf[i] = 0.0;
				continue;
			}
			if (gk == AG_GK_SEEK_TREASURE && !in.has_relics && !in.has_srs) {
				wbuf[i] = 0.0;
				continue;
			}

			double raw_pull = 0.0;
			double raw_tp = 0.0;

			switch (gk) {
				case AG_GK_SEEK_BREAKTHROUGH:
					raw_pull = is_bottleneck ? 0.90 : ((stage_val >= 2) ? 0.40 : 0.15);
					if (in.has_hq) {
						raw_pull += (cur_qi < in.top_qi_85) ? 0.35 : 0.15;
					}
					if (in.has_aucs) {
						raw_pull += 0.30;
						if ((rgf & AG_RGF_AUC) != 0u) {
							raw_pull += 0.15;
						}
					}
					if (in.has_srs) {
						raw_pull += 0.20;
					}
					break;
				case AG_GK_HUNT_RIVAL:
					if (has_feud_field || has_rival_field) {
						raw_pull = 0.95;
					}
					if (sect_at_war) {
						raw_pull += 0.65;
					} else if (in.has_war_regions && (rgf & AG_RGF_WAR) != 0u) {
						raw_pull += 0.25;
					}
					if (in.has_trns) {
						raw_pull += 0.30;
					}
					if (raw_pull > 0.0 && realm_idx >= 1) {
						raw_pull += 0.10;
					}
					if ((tie_mask & 1u) != 0u) {
						raw_tp += 1.6;
					}
					if ((tie_mask & 2u) != 0u) {
						raw_tp += 0.7;
					}
					break;
				case AG_GK_EXPLORE_SR:
					raw_pull = in.sr_base_pull;
					if (has_place) {
						if ((rgf & AG_RGF_SR) != 0u) {
							raw_pull += 0.40;
						}
						if ((plf & AG_PLF_SR) != 0u) {
							raw_pull += 0.25;
						}
					}
					if (realm_idx >= 1) {
						raw_pull += 0.15;
					}
					break;
				case AG_GK_SEEK_TREASURE:
					if (in.has_relics) {
						raw_pull = in.relic_base_pull;
						if (has_place) {
							if ((rgf & AG_RGF_RELIC) != 0u) {
								raw_pull += 0.40;
							}
							if ((plf & AG_PLF_RELIC) != 0u) {
								raw_pull += 0.30;
							}
						}
						if (realm_idx >= 1) {
							raw_pull += 0.15;
						}
					} else {
						raw_pull = 0.35;
					}
					break;
				case AG_GK_SERVE_SECT:
					if (sect_at_war) {
						raw_pull = 1.25;
					}
					if (in.has_trns) {
						raw_pull += 0.45;
						if ((rgf & AG_RGF_TRN) != 0u) {
							raw_pull += 0.20;
						}
					}
					if (in.has_crisis_regions && (rgf & AG_RGF_CRISIS) != 0u) {
						raw_pull += 0.40;
					}
					raw_pull += 0.20;
					if ((pf & AG_PF_IS_RAW_SENIOR_RANK) != 0u) {
						raw_pull += 0.15;
					}
					if (has_sect && has_place && in.sect_hq_pidx != nullptr) {
						const int32_t hq_s = in.sect_hq_pidx[sect_idx];
						if (hq_s >= 0 && place_idx != hq_s) {
							raw_pull += 2.20;
						}
					}
					break;
				case AG_GK_TRADE_OR_AUCTION:
					if (in.has_aucs) {
						raw_pull = 0.95;
						if (has_place) {
							if ((rgf & AG_RGF_AUC) != 0u) {
								raw_pull += 0.40;
							}
							if ((plf & AG_PLF_AUC) != 0u) {
								raw_pull += 0.25;
							}
						}
					}
					if (in.has_trns) {
						raw_pull += 0.30;
						if (has_place && (rgf & AG_RGF_TRN) != 0u) {
							raw_pull += 0.20;
						}
					}
					if (in.has_mkts) {
						raw_pull += 0.25;
						if (has_lt200) {
							raw_pull += 0.20;
						}
					}
					break;
				case AG_GK_SEEK_MASTER_OR_DAO_LU:
					if ((pf & AG_PF_NO_MASTER_OR_PARTNER) != 0u) {
						raw_pull = 0.55;
					}
					if (!has_sect && in.has_sects) {
						raw_pull += 0.35;
					}
					if (in.has_trns) {
						raw_pull += 0.35;
					}
					if (in.has_hubs) {
						raw_pull += 0.30;
					}
					if (in.has_aucs) {
						raw_pull += 0.20;
					}
					if ((tie_mask & 4u) != 0u) {
						raw_tp += 0.8;
					}
					if ((tie_mask & 8u) != 0u) {
						raw_tp += 0.4;
					}
					break;
				case AG_GK_FLEE_DANGER:
					if (in.has_crisis_any) {
						if (has_place && (plf & AG_PLF_CRISIS) != 0u) {
							raw_pull += 1.20;
						} else if ((rgf & AG_RGF_CRISIS) != 0u) {
							raw_pull += 0.75;
						}
					}
					if (in.has_war_any) {
						if (has_place && (plf & AG_PLF_WAR) != 0u) {
							raw_pull += 0.95;
						} else if ((rgf & AG_RGF_WAR) != 0u) {
							raw_pull += 0.40;
						}
					}
					if (pdanger >= realm_idx + 3) {
						raw_pull += 0.45;
					}
					if (injured) {
						raw_pull += 0.50;
					}
					if ((tie_mask & 1u) != 0u && (injured || realm_idx <= 1)) {
						raw_tp = 0.8;
					}
					break;
				case AG_GK_WANDER_FOR_FATE:
					if (in.has_hubs) {
						raw_pull = 0.70;
						if (has_place && (rgf & AG_RGF_HUB) != 0u) {
							raw_pull += 0.35;
						}
					}
					if (in.has_srs || in.has_relics) {
						raw_pull += 0.30;
					}
					if (!has_sect) {
						raw_pull += 0.30;
					}
					if (in.has_hq && cur_qi < in.median_qi) {
						raw_pull += 0.25;
					}
					break;
				case AG_GK_CULTIVATE_DILIGENTLY:
					raw_pull = 0.20;
					if (cur_qi >= in.top_qi_85) {
						raw_pull += 0.65;
					} else if (cur_qi >= in.median_qi) {
						raw_pull += 0.35;
					}
					if (has_place && (plf & (AG_PLF_CRISIS | AG_PLF_WAR)) != 0u) {
						raw_pull -= 0.25;
					}
					if (has_sect && has_place && in.sect_hq_pidx != nullptr) {
						const int32_t hq_c = in.sect_hq_pidx[sect_idx];
						if (hq_c >= 0) {
							if (place_idx == hq_c) {
								raw_pull += 0.50;
							} else {
								raw_pull = 0.0;
							}
						}
					}
					break;
				default:
					break;
			}

			const double wp = ag_detail::clamp_d(raw_pull, in.wp_min, in.wp_max);
			const double tp = ag_detail::clamp_d(raw_tp, in.tp_min, in.tp_max);
			if ((gk == AG_GK_FLEE_DANGER || gk == AG_GK_HUNT_RIVAL) && wp <= 0.0 && tp <= 0.0) {
				wbuf[i] = 0.0;
				continue;
			}

			double tb_raw = tsums[i];
			if (gk == AG_GK_SEEK_BREAKTHROUGH) {
				if (is_bottleneck) {
					tb_raw += 0.35;
				} else if (stage_val >= 2) {
					tb_raw += 0.15;
				}
			} else if (gk == AG_GK_WANDER_FOR_FATE && realm_idx == 0 && !has_sect) {
				tb_raw += 0.15;
			} else if (gk == AG_GK_FLEE_DANGER && injured) {
				tb_raw += 0.35;
			} else if (gk == AG_GK_CULTIVATE_DILIGENTLY && has_sect && has_place && in.sect_hq_pidx != nullptr) {
				const int32_t hq_tb = in.sect_hq_pidx[sect_idx];
				if (hq_tb >= 0 && place_idx != hq_tb) {
					tb_raw -= 0.80;
				}
			} else if (gk == AG_GK_SERVE_SECT && has_sect && has_place && in.sect_hq_pidx != nullptr) {
				const int32_t hq_st = in.sect_hq_pidx[sect_idx];
				if (hq_st >= 0 && place_idx != hq_st) {
					tb_raw += 1.20;
				}
			}

			const double tb = ag_detail::clamp_d(tb_raw, in.tb_min, in.tb_max);
			const double mb = (in.ag_mem_bias != nullptr && gk >= 0 && gk < AG_GK_COUNT)
					? in.ag_mem_bias[static_cast<size_t>(sl) * static_cast<size_t>(AG_GK_COUNT) + static_cast<size_t>(gk)]
					: 0.0;
			const double mult = std::max(0.0, 1.0 + tb + mb + tp + wp);
			const double w = base_w * mult * tier_gate;
			wbuf[i] = w;
			if (w > 0.0) {
				total_w += w;
				last_pos = i;
			}
		}

		int32_t chosen = -1;
		int32_t dest_mat_idx = -1;
		int32_t eta = 0;
		int32_t dest_ref_slot = -1;
		uint64_t rng_state_after = 0;

		if (total_w > 0.0 && last_pos >= 0) {
			const int32_t p0 = in.ag_pid_offsets[sl];
			const int32_t p1 = in.ag_pid_offsets[sl + 1];
			uint32_t h = fnv1a_continue(in.goal_seed_prefix_hash, in.ag_pid_bytes + p0, static_cast<size_t>(p1 - p0));
			h = fnv1a_continue_str(h, ":goal", 5u);
			Pcg32 rng;
			rng.seed(static_cast<uint64_t>(h));
			const double roll = static_cast<double>(rng.randf()) * total_w;
			double acc = 0.0;
			chosen = last_pos;
			for (int32_t i = 0; i < n_ambs; ++i) {
				const double w = wbuf[i];
				if (w > 0.0) {
					acc += w;
					if (roll < acc) {
						chosen = i;
						break;
					}
				}
			}

			const int32_t cgk = in.goal_kinds[chosen];
			if (cgk == AG_GK_OTHER || cgk == AG_GK_CULTIVATE_DILIGENTLY) {
				// cultivate_diligently: stay local (zero RNG draws).
				dest_mat_idx = -1;
				eta = 0;
			} else if (!can_plan || (!in.can_plan_person_goals && (cgk == AG_GK_HUNT_RIVAL || cgk == AG_GK_SEEK_MASTER_OR_DAO_LU))) {
				dest_mat_idx = -2; // Delegate dest pick + ETA to GDScript with exact RNG state.
			} else {
				const int32_t cur_s2 = has_place ? place_idx : -1;
				const int32_t eff_reg = has_reg ? reg_idx : -1;
				const double tmult_plan = (in.has_crisis_regions && has_reg && (rgf & AG_RGF_CRISIS) != 0u) ? 0.75 : 1.0;
				const int32_t o_mat_plan = has_place ? in.place_to_mat_idx[place_idx] : -1;
				const int32_t vsr0 = (in.due_vis_sr_off != nullptr) ? in.due_vis_sr_off[di] : 0;
				const int32_t vsr1 = (in.due_vis_sr_off != nullptr) ? in.due_vis_sr_off[di + 1] : 0;
				const int32_t vauc0 = (in.due_vis_auc_off != nullptr) ? in.due_vis_auc_off[di] : 0;
				const int32_t vauc1 = (in.due_vis_auc_off != nullptr) ? in.due_vis_auc_off[di + 1] : 0;
				const int32_t vtrn0 = (in.due_vis_trn_off != nullptr) ? in.due_vis_trn_off[di] : 0;
				const int32_t vtrn1 = (in.due_vis_trn_off != nullptr) ? in.due_vis_trn_off[di + 1] : 0;
				const int32_t vrel0 = (in.due_vis_rel_off != nullptr) ? in.due_vis_rel_off[di] : 0;
				const int32_t vrel1 = (in.due_vis_rel_off != nullptr) ? in.due_vis_rel_off[di + 1] : 0;
				int32_t d = -1;
				switch (cgk) {
					case AG_GK_HUNT_RIVAL: {
						// Exact parity with NpcWorldPull._find_rival_location + NpcAgencyEngine._find_rival_pid_at!
						const int32_t drs = (in.ag_rival_slot != nullptr) ? in.ag_rival_slot[sl] : -1;
						if (drs >= 0 && drs < in.n_slots && (in.s2_flags[drs] & AG_S2_ALIVE) != 0u) {
							const int32_t rloc = in.s2_place_idx[drs];
							if (rloc >= 0 && rloc != cur_s2) {
								d = rloc;
								dest_ref_slot = drs;
								break;
							}
						}
						int32_t best_sl = -1;
						int32_t best_loc = -1;
						int32_t best_prio = -1;
						int32_t best_lex = 0x7fffffff;
						if (in.rival_off != nullptr) {
							const int32_t re0 = in.rival_off[sl];
							const int32_t re1 = in.rival_off[sl + 1];
							for (int32_t re = re0; re < re1; ++re) {
								const int32_t oth = in.rival_other_sl[re];
								if (oth < 0 || oth >= in.n_slots || oth == sl) {
									continue;
								}
								if ((in.s2_flags[oth] & AG_S2_ALIVE) == 0u) {
									continue;
								}
								const int32_t oloc = in.s2_place_idx[oth];
								if (oloc < 0 || oloc == cur_s2) {
									continue;
								}
								const int32_t pr = static_cast<int32_t>(in.rival_prio[re]);
								const int32_t olex = in.ag_pid_lex_rank[oth];
								if (pr > best_prio || (pr == best_prio && (best_sl < 0 || olex < best_lex))) {
									best_prio = pr;
									best_sl = oth;
									best_loc = oloc;
									best_lex = olex;
								}
							}
						}
						if (best_loc >= 0) {
							d = best_loc;
							dest_ref_slot = best_sl;
						} else if (has_sect && in.wf_offsets != nullptr) {
							const int32_t w0 = in.wf_offsets[sect_idx];
							const int32_t w1 = in.wf_offsets[sect_idx + 1];
							if (w1 > w0) {
								d = ag_pick_from_list(in.wf_pidx + w0, w1 - w0, cur_s2, rng, true);
							}
						}
						break;
					}
					case AG_GK_SEEK_MASTER_OR_DAO_LU: {
						// Exact parity with NpcWorldPull.pick_destination + NpcAgencyEngine._resolve_goal_destination!
						const int32_t tsl = (in.ag_seek_target_slot != nullptr) ? in.ag_seek_target_slot[sl] : -1;
						if (tsl >= 0 && tsl < in.n_slots && (in.s2_flags[tsl] & AG_S2_ALIVE) != 0u) {
							const int32_t tloc = in.s2_place_idx[tsl];
							if (tloc >= 0 && tloc != cur_s2) {
								d = tloc;
								dest_ref_slot = tsl;
								break;
							}
						}
						if (in.n_trn > 0) {
							d = ag_pick_entry_place(in.trn_pidx, in.trn_ridx, in.n_trn, eff_reg, cur_s2, rng, true, out.cand_reg, out.cand_all);
						}
						if (d < 0 && in.n_hub > 0) {
							d = ag_pick_entry_place(in.hub_pidx, in.hub_ridx, in.n_hub, eff_reg, cur_s2, rng, true, out.cand_reg, out.cand_all);
						}
						if (d < 0 && in.n_sect_places > 0) {
							d = ag_pick_from_list(in.sect_places_pidx, in.n_sect_places, cur_s2, rng, true);
						}
						if (d >= 0 && d != cur_s2 && tsl >= 0 && tsl < in.n_slots && in.s2_place_idx[tsl] == d) {
							dest_ref_slot = tsl;
						}
						break;
					}
					case AG_GK_EXPLORE_SR:
						d = ag_pick_entry_place(in.sr_pidx, in.sr_ridx, in.n_sr, eff_reg, cur_s2, rng, false, out.cand_reg, out.cand_all, in.due_vis_sr_idx, vsr0, vsr1);
						break;
					case AG_GK_TRADE_OR_AUCTION:
						if (in.n_auc > 0) {
							out.cand_reg.clear();
							out.cand_all.clear();
							const bool has_vis_auc = (in.due_vis_auc_idx != nullptr && vauc0 < vauc1);
							for (int32_t j = 0; j < in.n_auc; ++j) {
								if (has_vis_auc && ag_vis_contains(in.due_vis_auc_idx, vauc0, vauc1, j)) {
									continue;
								}
								const int32_t ap = in.auc_pidx[j];
								if (ap < 0 || ap == cur_s2) {
									continue;
								}
								if (o_mat_plan >= 0 && ap < in.n_places) {
									const int32_t d_mat_a = in.place_to_mat_idx[ap];
									const int32_t fs = (in.auc_fire_season != nullptr) ? in.auc_fire_season[j] : abs_s;
									const int32_t max_eta_a = std::min<int32_t>(in.max_travel_seasons, std::max<int32_t>(1, fs - abs_s));
									const int32_t eta_a = (d_mat_a >= 0) ? agency_mat_eta_seasons(*in.mat, o_mat_plan, d_mat_a, realm_idx, max_eta_a, tmult_plan) : -1;
									if (eta_a <= 0 || eta_a > max_eta_a) {
										continue;
									}
								}
								out.cand_all.push_back(ap);
								if (eff_reg >= 0 && in.auc_ridx != nullptr && in.auc_ridx[j] == eff_reg) {
									out.cand_reg.push_back(ap);
								}
							}
							if (!out.cand_reg.empty()) {
								d = out.cand_reg[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(out.cand_reg.size())))];
							} else if (!out.cand_all.empty()) {
								d = out.cand_all[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(out.cand_all.size())))];
							}
						}
						if (d < 0 && in.n_trn > 0) {
							d = ag_pick_entry_place(in.trn_pidx, in.trn_ridx, in.n_trn, eff_reg, cur_s2, rng, false, out.cand_reg, out.cand_all, in.due_vis_trn_idx, vtrn0, vtrn1);
							if (d == cur_s2) {
								d = -1;
							}
						}
						if (d < 0) {
							d = ag_pick_from_list(in.mkt_pidx, in.n_mkt, cur_s2, rng, false);
						}
						break;
					case AG_GK_SERVE_SECT: {
						const int32_t w0 = (has_sect && in.wf_offsets != nullptr) ? in.wf_offsets[sect_idx] : 0;
						const int32_t w1 = (has_sect && in.wf_offsets != nullptr) ? in.wf_offsets[sect_idx + 1] : 0;
						if (w1 > w0) {
							d = ag_pick_from_list(in.wf_pidx + w0, w1 - w0, cur_s2, rng, false);
						} else {
							const int32_t hq_ret = (has_sect && in.sect_hq_pidx != nullptr) ? in.sect_hq_pidx[sect_idx] : -1;
							if (hq_ret >= 0 && cur_s2 >= 0 && hq_ret != cur_s2) {
								d = hq_ret;
							} else if (in.n_trn > 0) {
								d = ag_pick_entry_place(in.trn_pidx, in.trn_ridx, in.n_trn, eff_reg, cur_s2, rng, false, out.cand_reg, out.cand_all, in.due_vis_trn_idx, vtrn0, vtrn1);
							} else if (hq_ret >= 0 && hq_ret != cur_s2) {
								d = hq_ret;
							}
						}
						break;
					}
					case AG_GK_SEEK_TREASURE:
						if (in.n_relic > 0) {
							d = ag_pick_entry_place(in.relic_pidx, in.relic_ridx, in.n_relic, eff_reg, cur_s2, rng, false, out.cand_reg, out.cand_all, in.due_vis_rel_idx, vrel0, vrel1);
						} else {
							d = ag_pick_entry_place(in.sr_pidx, in.sr_ridx, in.n_sr, eff_reg, cur_s2, rng, false, out.cand_reg, out.cand_all, in.due_vis_sr_idx, vsr0, vsr1);
						}
						break;
					case AG_GK_SEEK_BREAKTHROUGH:
						out.cand_all.clear();
						if (has_reg && in.hq_reg_offsets != nullptr && in.hq_reg_pidx != nullptr && in.hq_reg_qi != nullptr) {
							const int32_t hr0 = in.hq_reg_offsets[reg_idx];
							const int32_t hr1 = in.hq_reg_offsets[reg_idx + 1];
							for (int32_t j = hr0; j < hr1; ++j) {
								const int32_t hp = in.hq_reg_pidx[j];
								if (hp >= 0 && hp != cur_s2 && in.hq_reg_qi[j] > cur_qi) {
									out.cand_all.push_back(hp);
									if (out.cand_all.size() >= 8u) {
										break;
									}
								}
							}
						}
						if (out.cand_all.empty() && (realm_idx >= 2 || !has_reg)) {
							for (int32_t j = 0; j < in.n_hq; ++j) {
								const int32_t hp = in.hq_pidx[j];
								if (hp >= 0 && hp != cur_s2 && in.hq_qi[j] > cur_qi) {
									out.cand_all.push_back(hp);
									if (out.cand_all.size() >= 24u) {
										break;
									}
								}
							}
						}
						if (!out.cand_all.empty()) {
							d = out.cand_all[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(out.cand_all.size())))];
						}
						break;
					case AG_GK_FLEE_DANGER:
						out.cand_all.clear();
						if (has_reg && in.safe_reg_offsets != nullptr) {
							const int32_t sr0 = in.safe_reg_offsets[reg_idx];
							const int32_t sr1 = in.safe_reg_offsets[reg_idx + 1];
							for (int32_t j = sr0; j < sr1; ++j) {
								const int32_t sp = in.safe_reg_pidx[j];
								if (sp >= 0 && sp != cur_s2 &&
										(in.place_pull_flags == nullptr || (in.place_pull_flags[sp] & (AG_PLF_WAR | AG_PLF_CRISIS)) == 0u)) {
									out.cand_all.push_back(sp);
								}
							}
						}
						if (out.cand_all.empty() && in.safe_pidx != nullptr) {
							for (int32_t j = 0; j < in.n_safe; ++j) {
								const int32_t sp = in.safe_pidx[j];
								if (sp >= 0 && sp != cur_s2 &&
										(in.place_pull_flags == nullptr || (in.place_pull_flags[sp] & (AG_PLF_WAR | AG_PLF_CRISIS)) == 0u)) {
									out.cand_all.push_back(sp);
									if (out.cand_all.size() >= 16u) {
										break;
									}
								}
							}
						}
						if (!out.cand_all.empty()) {
							d = out.cand_all[static_cast<size_t>(ag_detail::randi_range_0(rng, static_cast<int32_t>(out.cand_all.size())))];
						}
						break;
					case AG_GK_WANDER_FOR_FATE:
						if (in.n_hub > 0) {
							d = ag_pick_entry_place(in.hub_pidx, in.hub_ridx, in.n_hub, eff_reg, cur_s2, rng, true, out.cand_reg, out.cand_all);
						}
						if (d < 0) {
							d = ag_pick_from_list(in.hq_pidx, in.n_hq, cur_s2, rng, true);
						}
						if (d < 0) {
							d = ag_pick_from_list(in.mkt_pidx, in.n_mkt, cur_s2, rng, true);
						}
						break;
					default:
						d = -2;
						break;
				}
				if (d == cur_s2) {
					d = -1;
				}
				dest_mat_idx = d; // Note: stores `dest_s2_idx` in `0..n_places-1`!
				if (dest_mat_idx >= 0) {
					const int32_t o_mat = has_place ? in.place_to_mat_idx[place_idx] : -1;
					const int32_t d_mat = (dest_mat_idx < in.n_places) ? in.place_to_mat_idx[dest_mat_idx] : -1;
					if (o_mat >= 0 && d_mat >= 0) {
						const double tmult = (in.has_crisis_regions && has_reg && (rgf & AG_RGF_CRISIS) != 0u) ? 0.75 : 1.0;
						eta = agency_mat_eta_seasons(*in.mat, o_mat, d_mat, realm_idx, in.max_travel_seasons, tmult);
					} else {
						eta = -1;
					}
				} else {
					eta = 0;
				}
			}
			rng_state_after = rng.state;
		} else {
			if (tier >= 2 && sticky >= 2u && !has_agent && did_demote == 0u) {
				continue;
			}
		}

		out.out_slots.push_back(sl);
		out.out_eff_tier.push_back(static_cast<uint8_t>(tier));
		out.out_sticky.push_back(sticky);
		out.out_did_demote.push_back(did_demote);
		out.out_chosen_idx.push_back(chosen);
		out.out_dest_mat_idx.push_back(dest_mat_idx);
		out.out_eta.push_back(eta);
		out.out_dest_ref_slot.push_back(dest_ref_slot);
		out.out_rng_state.push_back(static_cast<int64_t>(rng_state_after));
	}
}

// =================================================================================================
// Kernel 3: solve_agency_coloc_shortlists (Occupants + Hotspots + Pass A/B/C/D + Canonical Sort)
// =================================================================================================

struct AgencyColocInputs {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_places = 0;
	int32_t n_sects = 0;
	int32_t max_shortlist = 16;
	int32_t max_pairs_per_actor = 3;

	const int32_t *living_slots = nullptr;    // [n_living]
	const uint8_t *s2_flags = nullptr;        // [n_slots]
	const int32_t *s2_place_idx = nullptr;    // [n_slots]
	const int32_t *s2_sect_idx = nullptr;     // [n_slots]
	const int32_t *s2_realm = nullptr;        // [n_slots]

	const int32_t *ag_pid_lex_rank = nullptr; // [n_slots]
	const int32_t *ag_person_flags = nullptr; // [n_slots]
	const uint8_t *ag_agent_flags = nullptr;  // [n_slots]
	const uint8_t *ag_tier = nullptr;         // [n_slots]
	const uint8_t *ag_sticky_tier = nullptr;  // [n_slots]
	const uint8_t *ag_resident_hook = nullptr;// [n_slots]

	const int32_t *place_lex_rank = nullptr;  // [n_places]
	const int32_t *sect_lex_rank = nullptr;   // [n_sects]

	const int32_t *claimed_slots = nullptr;
	int32_t n_claimed = 0;
	const int32_t *active_arc_slots = nullptr;
	int32_t n_active_arc = 0;
	const int32_t *feud_slots = nullptr;
	int32_t n_feud = 0;

	const int32_t *arr_slots = nullptr;
	const int32_t *arr_place_idx = nullptr;
	const uint8_t *arr_hook_code = nullptr;
	const int32_t *arr_ref_slot = nullptr;
	int32_t n_arrivals = 0;

	const int32_t *war_sect_a = nullptr;
	const int32_t *war_sect_b = nullptr;
	int32_t n_war_pairs = 0;

	const int32_t *tie_a_slot = nullptr;
	const int32_t *tie_b_slot = nullptr;
	const uint8_t *tie_hook_code = nullptr;
	const uint8_t *tie_is_feud = nullptr;
	int32_t n_ties = 0;

	// Optional direct slot-indexed static tie mask (b5 = has_feud_dict) to avoid packing feud_slots.
	const uint8_t *slot_tie_static_mask = nullptr;
	int32_t n_slot_tie_static = 0;

	// Optional in-C++ p_trigger roll + used_actors + max_per_place filter (returns ONLY triggered pairs!).
	bool eval_triggers = false;
	const uint8_t *ag_pid_bytes = nullptr;
	const int32_t *ag_pid_offsets = nullptr;
	uint32_t coloc_seed_prefix_hash = 0;
	const double *base_hook_probs = nullptr; // [9] indexed by hook_code 0..8
	double crowd_ref = 6.0;
	double prob_min = 0.02;
	double prob_max = 0.90;
	int32_t max_per_place = 3;
};

struct AgencyColocOutputs {
	std::vector<int32_t> out_place_idx;     // [n_active_places]
	std::vector<int32_t> out_place_offsets; // [n_active_places + 1]
	std::vector<int32_t> out_a_slot;        // [total_pairs]
	std::vector<int32_t> out_b_slot;        // [total_pairs]
	std::vector<uint8_t> out_hook_code;     // [total_pairs]

	// Triggered-only outputs when `eval_triggers == true`:
	int32_t pairs_evaluated = 0;
	std::vector<int32_t> trig_place_idx;
	std::vector<int32_t> trig_a_slot;
	std::vector<int32_t> trig_b_slot;
	std::vector<uint8_t> trig_hook_code;
	std::vector<int64_t> trig_rng_state;
	std::vector<uint8_t> used_actors;
	std::vector<int32_t> used_actor_stamp;
	std::vector<int32_t> cur_short_a;
	std::vector<int32_t> cur_short_b;
	std::vector<uint8_t> cur_short_hk;

	// Reusable generation-stamped scratch buffers (zero O(n_slots) fills per call).
	int32_t call_stamp = 0;
	std::vector<int32_t> slot_call_stamp;
	std::vector<uint8_t> slot_flags; // b0=eligible, b1=claimed, b2=arc, b3=t0, b4=feud, b5=has_arrival_info
	std::vector<int32_t> slot_arr_place;
	std::vector<uint8_t> slot_arr_hook;
	std::vector<int32_t> slot_arr_ref;
	std::vector<int32_t> slot_occ_stamp;

	std::vector<int32_t> place_occ_cnt;
	std::vector<int32_t> place_occ_off;
	std::vector<int32_t> place_occ_cur;
	std::vector<int32_t> place_occ_slots;
	std::vector<uint8_t> place_touched;
	std::vector<uint8_t> place_has_arr;
	std::vector<int32_t> place_hot_cnt;
	std::vector<int32_t> touched_places;

	// Co-located ties CSR per active slot (generation-stamped, zero O(n_slots) fills).
	std::vector<int32_t> tie_slot_stamp;
	std::vector<int32_t> tie_active_slots;
	std::vector<int32_t> tie_deg;
	std::vector<int32_t> tie_off;
	std::vector<int32_t> tie_cur;
	struct ColocTieEdge {
		int32_t other_sl;
		uint8_t hook;
		uint8_t is_feud;
	};
	std::vector<ColocTieEdge> tie_edges;
	std::vector<int32_t> coloc_tie_eidx;

	// War matrix [n_sects * n_sects] when n_sects <= 256.
	std::vector<uint8_t> war_mat;

	struct RawCand {
		int32_t a_sl;
		int32_t b_sl;
		int32_t lex_a;
		int32_t lex_b;
		uint8_t hook;
		uint8_t prio_arc;
		uint8_t prio_t0;
		uint8_t prio_fw;
	};
	std::vector<RawCand> raw_cands;
	// Flat stamped open-addressing hash table replacing per-place std::unordered_map seen_pairs.
	std::vector<uint64_t> seen_keys;
	std::vector<int32_t> seen_vals;
	std::vector<int32_t> seen_stamps;
	int32_t seen_stamp = 0;
	int32_t seen_count = 0;
	// Flat stamped scratch buffers replacing per-place local vectors & std::unordered_map by_sect.
	std::vector<uint8_t> sect_has_war;
	std::vector<int32_t> occ;
	std::vector<int32_t> by_hook[9];
	std::vector<int32_t> sect_list;
	std::vector<int32_t> arr_ordered;
	std::vector<int32_t> sect_stamp;
	std::vector<int32_t> sect_cnt;
	std::vector<int32_t> sect_members;
	int32_t cur_occ_stamp = 0;
	std::vector<uint64_t> local_feud_pairs;
	std::vector<int32_t> actor_counts;
	std::vector<int32_t> actor_stamp;
};

inline void solve_agency_coloc_shortlists(const AgencyColocInputs &in, AgencyColocOutputs &out) {
	out.out_place_idx.clear();
	out.out_place_offsets.clear();
	out.out_a_slot.clear();
	out.out_b_slot.clear();
	out.out_hook_code.clear();
	out.pairs_evaluated = 0;
	out.trig_place_idx.clear();
	out.trig_a_slot.clear();
	out.trig_b_slot.clear();
	out.trig_hook_code.clear();
	out.trig_rng_state.clear();

	const int32_t n_slots = in.n_slots;
	const int32_t n_living = in.n_living;
	const int32_t n_places = in.n_places;
	const int32_t n_sects = in.n_sects > 0 ? in.n_sects : 0;
	const int32_t max_shortlist = std::max<int32_t>(1, in.max_shortlist);
	const int32_t max_per_actor = std::max<int32_t>(1, in.max_pairs_per_actor);

	if (n_slots <= 0 || n_living <= 0 || n_places <= 0) {
		out.out_place_offsets.push_back(0);
		return;
	}

	static constexpr uint8_t CF_ELIGIBLE = 1u << 0;
	static constexpr uint8_t CF_CLAIMED = 1u << 1;
	static constexpr uint8_t CF_ARC = 1u << 2;
	static constexpr uint8_t CF_T0 = 1u << 3;
	static constexpr uint8_t CF_FEUD = 1u << 4;
	static constexpr uint8_t CF_ARR_INFO = 1u << 5;

	// Generation-stamped per-slot scratch: grow only when n_slots increases, zero O(n_slots) clears per season!
	const size_t ns_sz = static_cast<size_t>(n_slots);
	bool reset_call_stamps = (out.call_stamp >= 0x70000000);
	if (out.slot_call_stamp.size() < ns_sz) {
		out.slot_call_stamp.resize(ns_sz, 0);
		out.slot_flags.resize(ns_sz, uint8_t{ 0 });
		out.slot_arr_place.resize(ns_sz, -1);
		out.slot_arr_hook.resize(ns_sz, AG_HK_NONE);
		out.slot_arr_ref.resize(ns_sz, -1);
		out.tie_slot_stamp.resize(ns_sz, 0);
		out.tie_deg.resize(ns_sz, 0);
		out.tie_off.resize(ns_sz, 0);
		out.tie_cur.resize(ns_sz, 0);
	}
	if (in.eval_triggers && out.used_actor_stamp.size() < ns_sz) {
		out.used_actor_stamp.resize(ns_sz, 0);
	}
	if (reset_call_stamps) {
		std::fill(out.slot_call_stamp.begin(), out.slot_call_stamp.end(), 0);
		std::fill(out.tie_slot_stamp.begin(), out.tie_slot_stamp.end(), 0);
		std::fill(out.used_actor_stamp.begin(), out.used_actor_stamp.end(), 0);
		out.call_stamp = 0;
	}
	const int32_t cs = ++out.call_stamp;

	uint8_t *sf = out.slot_flags.data();
	int32_t *scs = out.slot_call_stamp.data();
	auto get_sf = [sf, scs, cs](int32_t sl) -> uint8_t {
		return (scs[sl] == cs) ? sf[sl] : uint8_t{ 0 };
	};
	auto set_sf_bit = [sf, scs, cs](int32_t sl, uint8_t bit) {
		if (scs[sl] != cs) {
			scs[sl] = cs;
			sf[sl] = bit;
		} else {
			sf[sl] |= bit;
		}
	};

	if (in.claimed_slots != nullptr) {
		for (int32_t i = 0; i < in.n_claimed; ++i) {
			const int32_t sl = in.claimed_slots[i];
			if (sl >= 0 && sl < n_slots) {
				set_sf_bit(sl, CF_CLAIMED);
			}
		}
	}
	if (in.active_arc_slots != nullptr) {
		for (int32_t i = 0; i < in.n_active_arc; ++i) {
			const int32_t sl = in.active_arc_slots[i];
			if (sl >= 0 && sl < n_slots) {
				set_sf_bit(sl, CF_ARC);
			}
		}
	}
	if (in.feud_slots != nullptr) {
		for (int32_t i = 0; i < in.n_feud; ++i) {
			const int32_t sl = in.feud_slots[i];
			if (sl >= 0 && sl < n_slots) {
				set_sf_bit(sl, CF_FEUD);
			}
		}
	}
	const uint8_t *stm_p = (in.slot_tie_static_mask != nullptr && in.n_slot_tie_static > 0) ? in.slot_tie_static_mask : nullptr;
	const int32_t stm_lim = (stm_p != nullptr) ? std::min<int32_t>(n_slots, in.n_slot_tie_static) : 0;

	out.place_occ_cnt.assign(static_cast<size_t>(n_places), 0);
	out.place_touched.assign(static_cast<size_t>(n_places), uint8_t{ 0 });
	out.place_has_arr.assign(static_cast<size_t>(n_places), uint8_t{ 0 });
	out.place_hot_cnt.assign(static_cast<size_t>(n_places), 0);

	// 1. Index arrivals (matching resolve_season step 2).
	if (in.arr_slots != nullptr && in.arr_place_idx != nullptr) {
		for (int32_t i = 0; i < in.n_arrivals; ++i) {
			const int32_t sl = in.arr_slots[i];
			const int32_t dest_p = in.arr_place_idx[i];
			if (sl < 0 || sl >= n_slots || dest_p < 0 || dest_p >= n_places) {
				continue;
			}
			if ((get_sf(sl) & CF_CLAIMED) != 0u) {
				continue;
			}
			const uint8_t s2f = in.s2_flags[sl];
			if ((s2f & AG_S2_ALIVE) == 0u || (s2f & (AG_S2_IS_BEAST | AG_S2_IS_PLAYER)) != 0u) {
				continue;
			}
			out.place_touched[static_cast<size_t>(dest_p)] = 1u;
			out.place_has_arr[static_cast<size_t>(dest_p)] = 1u;
			set_sf_bit(sl, CF_ARR_INFO);
			out.slot_arr_place[static_cast<size_t>(sl)] = dest_p;
			out.slot_arr_hook[static_cast<size_t>(sl)] = (in.arr_hook_code != nullptr) ? in.arr_hook_code[i] : AG_HK_NONE;
			out.slot_arr_ref[static_cast<size_t>(sl)] = (in.arr_ref_slot != nullptr) ? in.arr_ref_slot[i] : -1;
		}
	}

	// 2. Scan living cultivators: count occupants per place, classify arc/tier0/feud, detect hotspots.
	for (int32_t li = 0; li < n_living; ++li) {
		const int32_t sl = in.living_slots[li];
		if (sl < 0 || sl >= n_slots) {
			continue;
		}
		uint8_t cur_sf = get_sf(sl);
		if ((cur_sf & CF_CLAIMED) != 0u) {
			continue;
		}
		const uint8_t s2f = in.s2_flags[sl];
		if ((s2f & AG_S2_ALIVE) == 0u || (s2f & (AG_S2_IS_BEAST | AG_S2_IS_PLAYER)) != 0u) {
			continue;
		}
		const int32_t pidx = in.s2_place_idx[sl];
		if (pidx < 0 || pidx >= n_places) {
			continue;
		}
		const uint8_t af = in.ag_agent_flags[sl];
		if ((af & AG_AF_HAS_TRAVEL) != 0u) {
			continue;
		}
		cur_sf |= CF_ELIGIBLE;
		out.place_occ_cnt[static_cast<size_t>(pidx)] += 1;

		const bool has_agent = (af & AG_AF_HAS_AGENT) != 0u;
		const uint32_t pf = static_cast<uint32_t>(in.ag_person_flags[sl]);

		const bool p_arc = (cur_sf & CF_ARC) != 0u || (af & AG_AF_HAS_ARC_ID) != 0u;
		const bool p_t0 = (has_agent && (in.ag_tier[sl] == 0u || in.ag_sticky_tier[sl] == 0u)) ||
				in.s2_realm[sl] >= 3 ||
				(pf & (AG_PF_IS_RAW_TONG_CHU | AG_PF_PRIOR_PLAYER)) != 0u;
		const bool p_feud = (cur_sf & CF_FEUD) != 0u || (sl < stm_lim && (stm_p[sl] & AG_STM_FEUD_DICT) != 0u);
		if (p_arc) {
			cur_sf |= CF_ARC;
		}
		if (p_t0) {
			cur_sf |= CF_T0;
		}
		if (p_feud) {
			cur_sf |= CF_FEUD;
		}
		scs[sl] = cs;
		sf[sl] = cur_sf;

		if (out.place_touched[static_cast<size_t>(pidx)] == 0u) {
			if (p_arc || p_t0 || p_feud) {
				const int32_t hc = out.place_hot_cnt[static_cast<size_t>(pidx)] + 1;
				out.place_hot_cnt[static_cast<size_t>(pidx)] = hc;
				if (hc >= 2) {
					out.place_touched[static_cast<size_t>(pidx)] = 1u;
				}
			}
		}
	}

	out.touched_places.clear();
	for (int32_t pidx = 0; pidx < n_places; ++pidx) {
		if (out.place_touched[static_cast<size_t>(pidx)] != 0u && out.place_occ_cnt[static_cast<size_t>(pidx)] >= 2) {
			out.touched_places.push_back(pidx);
		} else {
			out.place_touched[static_cast<size_t>(pidx)] = 0u;
		}
	}
	if (out.touched_places.empty()) {
		out.out_place_offsets.push_back(0);
		return;
	}

	// Sort touched places in canonical string `<` order of `place_id`.
	std::sort(out.touched_places.begin(), out.touched_places.end(), [&](int32_t a, int32_t b) {
		return in.place_lex_rank[a] < in.place_lex_rank[b];
	});

	// Build CSR of occupants ONLY for touched places.
	out.place_occ_off.assign(static_cast<size_t>(n_places) + 1u, 0);
	int32_t total_touched_occ = 0;
	for (int32_t pidx = 0; pidx < n_places; ++pidx) {
		out.place_occ_off[static_cast<size_t>(pidx)] = total_touched_occ;
		if (out.place_touched[static_cast<size_t>(pidx)] != 0u) {
			total_touched_occ += out.place_occ_cnt[static_cast<size_t>(pidx)];
		}
	}
	out.place_occ_off[static_cast<size_t>(n_places)] = total_touched_occ;
	out.place_occ_cur = out.place_occ_off;
	out.place_occ_slots.resize(static_cast<size_t>(total_touched_occ));

	for (int32_t li = 0; li < n_living; ++li) {
		const int32_t sl = in.living_slots[li];
		if (sl < 0 || sl >= n_slots || (get_sf(sl) & CF_ELIGIBLE) == 0u) {
			continue;
		}
		const int32_t pidx = in.s2_place_idx[sl];
		if (out.place_touched[static_cast<size_t>(pidx)] != 0u) {
			const int32_t pos = out.place_occ_cur[static_cast<size_t>(pidx)]++;
			out.place_occ_slots[static_cast<size_t>(pos)] = sl;
		}
	}

	// 3. Build war-enemy lookup table.
	const bool has_wars = (in.n_war_pairs > 0 && n_sects > 0 && in.war_sect_a != nullptr && in.war_sect_b != nullptr);
	const bool use_war_mat = has_wars && (n_sects <= 512);
	auto &sect_has_war = out.sect_has_war;
	if (has_wars) {
		sect_has_war.assign(static_cast<size_t>(n_sects), uint8_t{ 0 });
		if (use_war_mat) {
			out.war_mat.assign(static_cast<size_t>(n_sects) * static_cast<size_t>(n_sects), uint8_t{ 0 });
		}
		for (int32_t i = 0; i < in.n_war_pairs; ++i) {
			const int32_t sa = in.war_sect_a[i];
			const int32_t sb = in.war_sect_b[i];
			if (sa >= 0 && sa < n_sects && sb >= 0 && sb < n_sects && sa != sb) {
				sect_has_war[static_cast<size_t>(sa)] = 1u;
				sect_has_war[static_cast<size_t>(sb)] = 1u;
				if (use_war_mat) {
					out.war_mat[static_cast<size_t>(sa) * static_cast<size_t>(n_sects) + static_cast<size_t>(sb)] = 1u;
					out.war_mat[static_cast<size_t>(sb) * static_cast<size_t>(n_sects) + static_cast<size_t>(sa)] = 1u;
				}
			}
		}
	}
	auto are_sects_at_war = [&](int32_t sa, int32_t sb) -> bool {
		if (!has_wars || sa < 0 || sb < 0 || sa >= n_sects || sb >= n_sects || sa == sb) {
			return false;
		}
		if (use_war_mat) {
			return out.war_mat[static_cast<size_t>(sa) * static_cast<size_t>(n_sects) + static_cast<size_t>(sb)] != 0u;
		}
		for (int32_t i = 0; i < in.n_war_pairs; ++i) {
			if ((in.war_sect_a[i] == sa && in.war_sect_b[i] == sb) || (in.war_sect_a[i] == sb && in.war_sect_b[i] == sa)) {
				return true;
			}
		}
		return false;
	};

	// 4. Filter co-located ties ONLY at touched places (sparse generation-stamped CSR, zero O(n_slots) loops!).
	out.coloc_tie_eidx.clear();
	out.tie_active_slots.clear();
	int32_t *tss = out.tie_slot_stamp.data();
	if (in.n_ties > 0 && in.tie_a_slot != nullptr && in.tie_b_slot != nullptr) {
		for (int32_t e = 0; e < in.n_ties; ++e) {
			const int32_t a = in.tie_a_slot[e];
			const int32_t b = in.tie_b_slot[e];
			if (a < 0 || a >= n_slots || b < 0 || b >= n_slots || a == b) {
				continue;
			}
			if ((get_sf(a) & CF_ELIGIBLE) == 0u || (get_sf(b) & CF_ELIGIBLE) == 0u) {
				continue;
			}
			const int32_t pa = in.s2_place_idx[a];
			if (pa != in.s2_place_idx[b] || out.place_touched[static_cast<size_t>(pa)] == 0u) {
				continue;
			}
			out.coloc_tie_eidx.push_back(e);
			if (tss[a] != cs) {
				tss[a] = cs;
				out.tie_deg[static_cast<size_t>(a)] = 1;
				out.tie_active_slots.push_back(a);
			} else {
				out.tie_deg[static_cast<size_t>(a)] += 1;
			}
			if (tss[b] != cs) {
				tss[b] = cs;
				out.tie_deg[static_cast<size_t>(b)] = 1;
				out.tie_active_slots.push_back(b);
			} else {
				out.tie_deg[static_cast<size_t>(b)] += 1;
			}
		}
	}
	int32_t total_coloc_te = 0;
	for (int32_t sl : out.tie_active_slots) {
		const size_t u = static_cast<size_t>(sl);
		out.tie_off[u] = total_coloc_te;
		out.tie_cur[u] = total_coloc_te;
		total_coloc_te += out.tie_deg[u];
	}
	out.tie_edges.resize(static_cast<size_t>(total_coloc_te));
	for (int32_t e : out.coloc_tie_eidx) {
		const int32_t a = in.tie_a_slot[e];
		const int32_t b = in.tie_b_slot[e];
		const uint8_t hk = (in.tie_hook_code != nullptr) ? in.tie_hook_code[e] : AG_HK_NONE;
		const uint8_t fd = (in.tie_is_feud != nullptr) ? in.tie_is_feud[e] : uint8_t{ 0 };
		out.tie_edges[static_cast<size_t>(out.tie_cur[static_cast<size_t>(a)]++)] = { b, hk, fd };
		out.tie_edges[static_cast<size_t>(out.tie_cur[static_cast<size_t>(b)]++)] = { a, hk, fd };
	}

	// Stamp arrays for O(1) per-place membership, actor counts, and flat by_sect buckets.
	const int32_t side_cap = std::max<int32_t>(4, static_cast<int32_t>(std::ceil(std::sqrt(static_cast<double>(max_shortlist) * 2.0))));
	const int32_t bucket_cap = std::min<int32_t>(max_shortlist, 12);
	const int32_t pass_a_ord_lim = max_shortlist * 2;

	bool reset_stamps = (out.cur_occ_stamp > 0x70000000);
	if (static_cast<int32_t>(out.slot_occ_stamp.size()) < n_slots) {
		out.slot_occ_stamp.assign(static_cast<size_t>(n_slots), 0);
		reset_stamps = true;
	}
	if (static_cast<int32_t>(out.actor_counts.size()) < n_slots) {
		out.actor_counts.assign(static_cast<size_t>(n_slots), 0);
		out.actor_stamp.assign(static_cast<size_t>(n_slots), 0);
		reset_stamps = true;
	}
	if (has_wars) {
		if (static_cast<int32_t>(out.sect_stamp.size()) < n_sects) {
			out.sect_stamp.assign(static_cast<size_t>(n_sects), 0);
			out.sect_cnt.assign(static_cast<size_t>(n_sects), 0);
			reset_stamps = true;
		}
		const size_t sm_need = static_cast<size_t>(n_sects) * static_cast<size_t>(side_cap);
		if (out.sect_members.size() < sm_need) {
			out.sect_members.resize(sm_need);
		}
	}
	if (reset_stamps) {
		std::fill(out.slot_occ_stamp.begin(), out.slot_occ_stamp.end(), 0);
		std::fill(out.actor_stamp.begin(), out.actor_stamp.end(), 0);
		std::fill(out.sect_stamp.begin(), out.sect_stamp.end(), 0);
		out.cur_occ_stamp = 0;
	}
	int32_t cur_stamp = out.cur_occ_stamp;

	if (out.seen_keys.empty()) {
		out.seen_keys.resize(256u, 0u);
		out.seen_vals.resize(256u, 0);
		out.seen_stamps.assign(256u, 0);
		out.seen_stamp = 0;
	}

	auto &occ = out.occ;
	auto &by_hook = out.by_hook;
	auto &sect_list = out.sect_list;
	auto &arr_ordered = out.arr_ordered;

	out.out_place_offsets.push_back(0);

	// 5. Build bounded shortlist for each touched place in canonical sorted order.
	for (int32_t pidx : out.touched_places) {
		++cur_stamp;
		const int32_t o0 = out.place_occ_off[static_cast<size_t>(pidx)];
		const int32_t o1 = out.place_occ_off[static_cast<size_t>(pidx) + 1u];
		const int32_t n_occ = o1 - o0;
		if (n_occ < 2) {
			continue;
		}
		occ.assign(out.place_occ_slots.begin() + o0, out.place_occ_slots.begin() + o1);

		// Sort occupants by exact world priority: (is_arc desc, is_t0 desc, pid_lex asc).
		std::sort(occ.begin(), occ.end(), [&](int32_t a, int32_t b) {
			const uint8_t fa = sf[a];
			const uint8_t fb = sf[b];
			const uint8_t aa = (fa & CF_ARC) ? 1u : 0u;
			const uint8_t ab = (fb & CF_ARC) ? 1u : 0u;
			if (aa != ab) {
				return aa > ab;
			}
			const uint8_t ta = (fa & CF_T0) ? 1u : 0u;
			const uint8_t tb = (fb & CF_T0) ? 1u : 0u;
			if (ta != tb) {
				return ta > tb;
			}
			return in.ag_pid_lex_rank[a] < in.ag_pid_lex_rank[b];
		});

		// Mark occupants & collect co-located feud pairs at this place.
		out.local_feud_pairs.clear();
		for (int32_t sl : occ) {
			out.slot_occ_stamp[static_cast<size_t>(sl)] = cur_stamp;
			if (tss[sl] == cs) {
				const int32_t te0 = out.tie_off[static_cast<size_t>(sl)];
				const int32_t te1 = te0 + out.tie_deg[static_cast<size_t>(sl)];
				for (int32_t te = te0; te < te1; ++te) {
					if (out.tie_edges[static_cast<size_t>(te)].is_feud != 0u) {
						const int32_t oth = out.tie_edges[static_cast<size_t>(te)].other_sl;
						const int32_t la = in.ag_pid_lex_rank[sl];
						const int32_t lb = in.ag_pid_lex_rank[oth];
						if (la < lb) {
							out.local_feud_pairs.push_back((static_cast<uint64_t>(static_cast<uint32_t>(sl)) << 32u) |
									static_cast<uint64_t>(static_cast<uint32_t>(oth)));
						}
					}
				}
			}
		}
		if (out.local_feud_pairs.size() > 1u) {
			std::sort(out.local_feud_pairs.begin(), out.local_feud_pairs.end());
		}
		auto has_local_feud = [&](int32_t a_sl, int32_t b_sl) -> bool {
			if (out.local_feud_pairs.empty()) {
				return false;
			}
			const uint64_t key = (static_cast<uint64_t>(static_cast<uint32_t>(a_sl)) << 32u) |
					static_cast<uint64_t>(static_cast<uint32_t>(b_sl));
			return std::binary_search(out.local_feud_pairs.begin(), out.local_feud_pairs.end(), key);
		};

		// Build flat by_sect and by_hook buckets in exact occ order.
		sect_list.clear();
		for (int h = 1; h <= 8; ++h) {
			by_hook[h].clear();
		}
		const bool has_arrivals = (out.place_has_arr[static_cast<size_t>(pidx)] != 0u);

		for (int32_t sl : occ) {
			if (has_wars) {
				const int32_t sid = in.s2_sect_idx[sl];
				if (sid >= 0 && sid < n_sects && sect_has_war[static_cast<size_t>(sid)] != 0u) {
					const size_t usid = static_cast<size_t>(sid);
					if (out.sect_stamp[usid] != cur_stamp) {
						out.sect_stamp[usid] = cur_stamp;
						out.sect_cnt[usid] = 0;
						sect_list.push_back(sid);
					}
					int32_t scnt = out.sect_cnt[usid];
					if (scnt < side_cap) {
						out.sect_members[usid * static_cast<size_t>(side_cap) + static_cast<size_t>(scnt)] = sl;
						out.sect_cnt[usid] = scnt + 1;
					}
				}
			}
			uint8_t hk = AG_HK_NONE;
			if (has_arrivals && (sf[sl] & CF_ARR_INFO) != 0u) {
				hk = out.slot_arr_hook[static_cast<size_t>(sl)];
			} else if ((in.ag_agent_flags[sl] & AG_AF_HAS_AGENT) != 0u) {
				hk = in.ag_resident_hook[sl];
			}
			if (hk >= 1u && hk <= 8u && static_cast<int32_t>(by_hook[hk].size()) < bucket_cap) {
				by_hook[hk].push_back(sl);
			}
		}

		out.raw_cands.clear();
		if (++out.seen_stamp >= 0x70000000) {
			std::fill(out.seen_stamps.begin(), out.seen_stamps.end(), 0);
			out.seen_stamp = 1;
		}
		out.seen_count = 0;
		const int32_t cur_seen_stamp = out.seen_stamp;

		auto seen_hash = [](uint64_t k) -> size_t {
			k ^= (k >> 30u);
			k *= 0xbf58476d1ce4e5b9ULL;
			k ^= (k >> 27u);
			return static_cast<size_t>(k);
		};
		auto seen_grow = [&]() {
			const size_t old_cap = out.seen_keys.size();
			const size_t new_cap = old_cap * 2u;
			const size_t nmask = new_cap - 1u;
			std::vector<uint64_t> nk(new_cap, 0u);
			std::vector<int32_t> nv(new_cap, 0);
			std::vector<int32_t> ns(new_cap, 0);
			for (size_t i = 0; i < old_cap; ++i) {
				if (out.seen_stamps[i] == cur_seen_stamp) {
					size_t slot = seen_hash(out.seen_keys[i]) & nmask;
					while (ns[slot] == cur_seen_stamp) {
						slot = (slot + 1u) & nmask;
					}
					nk[slot] = out.seen_keys[i];
					nv[slot] = out.seen_vals[i];
					ns[slot] = cur_seen_stamp;
				}
			}
			out.seen_keys.swap(nk);
			out.seen_vals.swap(nv);
			out.seen_stamps.swap(ns);
		};

		auto offer_candidate = [&](int32_t u, int32_t v, uint8_t hk) {
			if (u < 0 || v < 0 || u == v) {
				return;
			}
			const int32_t lu = in.ag_pid_lex_rank[u];
			const int32_t lv = in.ag_pid_lex_rank[v];
			const int32_t a_sl = (lu < lv) ? u : v;
			const int32_t b_sl = (lu < lv) ? v : u;
			const int32_t lex_a = (lu < lv) ? lu : lv;
			const int32_t lex_b = (lu < lv) ? lv : lu;
			const uint64_t pkey = (static_cast<uint64_t>(static_cast<uint32_t>(a_sl)) << 32u) |
					static_cast<uint64_t>(static_cast<uint32_t>(b_sl));

			size_t mask = out.seen_keys.size() - 1u;
			size_t slot = seen_hash(pkey) & mask;
			while (out.seen_stamps[slot] == cur_seen_stamp) {
				if (out.seen_keys[slot] == pkey) {
					auto &prev = out.raw_cands[static_cast<size_t>(out.seen_vals[slot])];
					if (ag_detail::hook_severity(hk) > ag_detail::hook_severity(prev.hook)) {
						prev.hook = hk;
						if (hk == AG_HK_BLOOD_FEUD || hk == AG_HK_WAR_ENEMY) {
							prev.prio_fw = 1u;
						}
					}
					return;
				}
				slot = (slot + 1u) & mask;
			}

			const uint8_t prio_arc = ((sf[a_sl] & CF_ARC) ? 1u : 0u) + ((sf[b_sl] & CF_ARC) ? 1u : 0u);
			const uint8_t prio_t0 = ((sf[a_sl] & CF_T0) ? 1u : 0u) + ((sf[b_sl] & CF_T0) ? 1u : 0u);
			const bool has_fd = has_local_feud(a_sl, b_sl);
			bool is_fw = (hk == AG_HK_BLOOD_FEUD || hk == AG_HK_WAR_ENEMY || has_fd);
			if (!is_fw && has_wars) {
				is_fw = are_sects_at_war(in.s2_sect_idx[a_sl], in.s2_sect_idx[b_sl]);
			}
			uint8_t eff_hk = hk;
			if (eff_hk == AG_HK_NONE) {
				eff_hk = has_fd ? AG_HK_BLOOD_FEUD : (is_fw ? AG_HK_WAR_ENEMY : AG_HK_FATE);
			}
			if ((out.seen_count + 1) * 2 >= static_cast<int32_t>(out.seen_keys.size())) {
				seen_grow();
				mask = out.seen_keys.size() - 1u;
				slot = seen_hash(pkey) & mask;
				while (out.seen_stamps[slot] == cur_seen_stamp) {
					slot = (slot + 1u) & mask;
				}
			}
			out.seen_keys[slot] = pkey;
			out.seen_vals[slot] = static_cast<int32_t>(out.raw_cands.size());
			out.seen_stamps[slot] = cur_seen_stamp;
			++out.seen_count;
			out.raw_cands.push_back({ a_sl, b_sl, lex_a, lex_b, eff_hk, prio_arc, prio_t0, static_cast<uint8_t>(is_fw ? 1u : 0u) });
		};

		// Pass A: Direct tie join + explicit arrival dest_ref_id target join.
		for (int32_t occ_i = 0; occ_i < n_occ; ++occ_i) {
			const int32_t sl = occ[static_cast<size_t>(occ_i)];
			const bool is_arr = has_arrivals && (sf[sl] & CF_ARR_INFO) != 0u;
			if (is_arr) {
				const int32_t ref_sl = out.slot_arr_ref[static_cast<size_t>(sl)];
				if (ref_sl >= 0 && ref_sl < n_slots && ref_sl != sl &&
						out.slot_occ_stamp[static_cast<size_t>(ref_sl)] == cur_stamp) {
					uint8_t ref_hk = out.slot_arr_hook[static_cast<size_t>(sl)];
					if (ref_hk == AG_HK_NONE) {
						ref_hk = AG_HK_BLOOD_FEUD;
					}
					offer_candidate(sl, ref_sl, ref_hk);
				}
			}
			if (occ_i >= pass_a_ord_lim && !is_arr && (sf[sl] & (CF_ARC | CF_T0 | CF_FEUD)) == 0u) {
				continue;
			}
			if (tss[sl] == cs) {
				const int32_t te0 = out.tie_off[static_cast<size_t>(sl)];
				const int32_t te1 = te0 + out.tie_deg[static_cast<size_t>(sl)];
				for (int32_t te = te0; te < te1; ++te) {
					const auto &edge = out.tie_edges[static_cast<size_t>(te)];
					if (edge.hook == AG_HK_NONE) {
						continue;
					}
					if (out.slot_occ_stamp[static_cast<size_t>(edge.other_sl)] != cur_stamp) {
						continue;
					}
					offer_candidate(sl, edge.other_sl, edge.hook);
				}
			}
		}

		// Pass B: War-enemy sect join (canonical sect lex order).
		if (has_wars && sect_list.size() >= 2u) {
			std::sort(sect_list.begin(), sect_list.end(), [&](int32_t a, int32_t b) {
				return in.sect_lex_rank[a] < in.sect_lex_rank[b];
			});
			const size_t n_sl = sect_list.size();
			for (size_t i = 0; i < n_sl; ++i) {
				const int32_t sa = sect_list[i];
				const int32_t na = out.sect_cnt[static_cast<size_t>(sa)];
				const int32_t *mem_a = out.sect_members.data() + static_cast<size_t>(sa) * static_cast<size_t>(side_cap);
				for (size_t j = i + 1u; j < n_sl; ++j) {
					const int32_t sb = sect_list[j];
					if (!are_sects_at_war(sa, sb)) {
						continue;
					}
					const int32_t nb = out.sect_cnt[static_cast<size_t>(sb)];
					const int32_t *mem_b = out.sect_members.data() + static_cast<size_t>(sb) * static_cast<size_t>(side_cap);
					for (int32_t ia = 0; ia < na; ++ia) {
						const int32_t ma = mem_a[ia];
						for (int32_t ib = 0; ib < nb; ++ib) {
							offer_candidate(ma, mem_b[ib], AG_HK_WAR_ENEMY);
						}
					}
				}
			}
		}

		// Pass C: Indexed (place_id, active_hook) bucket join in alphabetical hook order (1..8).
		for (uint8_t hk = 1u; hk <= 8u; ++hk) {
			const auto &members = by_hook[hk];
			const int32_t lim = static_cast<int32_t>(members.size());
			if (lim < 2) {
				continue;
			}
			for (int32_t i = 0; i < lim; ++i) {
				const int32_t j_end = std::min<int32_t>(lim, i + 1 + max_per_actor);
				for (int32_t j = i + 1; j < j_end; ++j) {
					offer_candidate(members[static_cast<size_t>(i)], members[static_cast<size_t>(j)], hk);
				}
			}
		}

		// Pass D: Arrivals with active hook intersecting eligible local residents.
		if (has_arrivals && static_cast<int32_t>(out.raw_cands.size()) < max_shortlist) {
			arr_ordered.clear();
			for (int32_t sl : occ) {
				if ((sf[sl] & CF_ARR_INFO) != 0u && out.slot_arr_place[static_cast<size_t>(sl)] == pidx &&
						out.slot_arr_hook[static_cast<size_t>(sl)] != AG_HK_NONE) {
					arr_ordered.push_back(sl);
					if (static_cast<int32_t>(arr_ordered.size()) >= max_shortlist) {
						break;
					}
				}
			}
			const int32_t occ_lim = std::min<int32_t>(n_occ, max_shortlist);
			for (int32_t u : arr_ordered) {
				const uint8_t u_hk = out.slot_arr_hook[static_cast<size_t>(u)];
				const int32_t u_sect = in.s2_sect_idx[u];
				const int32_t u_realm = in.s2_realm[u];
				for (int32_t io = 0; io < occ_lim; ++io) {
					const int32_t v = occ[static_cast<size_t>(io)];
					if (v == u) {
						continue;
					}
					bool compatible = false;
					if (u_hk == AG_HK_RELIC_CONTEST || u_hk == AG_HK_TRADE || u_hk == AG_HK_FATE || u_hk == AG_HK_COURTSHIP) {
						compatible = true;
					} else if (u_hk == AG_HK_SECT_DUTY) {
						compatible = (u_sect >= 0 && u_sect == in.s2_sect_idx[v]);
					} else if (u_hk == AG_HK_RIVAL) {
						const int32_t d_r = u_realm - in.s2_realm[v];
						compatible = (d_r >= -1 && d_r <= 1);
					}
					if (!compatible) {
						continue;
					}
					offer_candidate(u, v, u_hk);
				}
			}
		}

		if (out.raw_cands.empty()) {
			continue;
		}

		// Canonical priority sort: active_arc > tier_0 > feud_or_war > (pid_a, pid_b).
		if (out.raw_cands.size() > 1u) {
			std::sort(out.raw_cands.begin(), out.raw_cands.end(),
					[](const AgencyColocOutputs::RawCand &x, const AgencyColocOutputs::RawCand &y) {
						if (x.prio_arc != y.prio_arc) {
							return x.prio_arc > y.prio_arc;
						}
						if (x.prio_t0 != y.prio_t0) {
							return x.prio_t0 > y.prio_t0;
						}
						if (x.prio_fw != y.prio_fw) {
							return x.prio_fw > y.prio_fw;
						}
						if (x.lex_a != y.lex_a) {
							return x.lex_a < y.lex_a;
						}
						return x.lex_b < y.lex_b;
					});
		}

		if (in.eval_triggers && in.ag_pid_bytes != nullptr && in.ag_pid_offsets != nullptr && in.base_hook_probs != nullptr) {
			out.cur_short_a.clear();
			out.cur_short_b.clear();
			out.cur_short_hk.clear();
			int32_t added = 0;
			for (const auto &cd : out.raw_cands) {
				int32_t ca = (out.actor_stamp[static_cast<size_t>(cd.a_sl)] == cur_stamp) ? out.actor_counts[static_cast<size_t>(cd.a_sl)] : 0;
				int32_t cb = (out.actor_stamp[static_cast<size_t>(cd.b_sl)] == cur_stamp) ? out.actor_counts[static_cast<size_t>(cd.b_sl)] : 0;
				if (ca >= max_per_actor || cb >= max_per_actor) {
					continue;
				}
				out.actor_stamp[static_cast<size_t>(cd.a_sl)] = cur_stamp;
				out.actor_counts[static_cast<size_t>(cd.a_sl)] = ca + 1;
				out.actor_stamp[static_cast<size_t>(cd.b_sl)] = cur_stamp;
				out.actor_counts[static_cast<size_t>(cd.b_sl)] = cb + 1;
				out.cur_short_a.push_back(cd.a_sl);
				out.cur_short_b.push_back(cd.b_sl);
				out.cur_short_hk.push_back(cd.hook);
				++added;
				if (added >= max_shortlist) {
					break;
				}
			}
			if (added > 0) {
				const double crowd_dampener = std::min(1.0, in.crowd_ref / static_cast<double>(std::max<int32_t>(1, added)));
				int32_t place_enc = 0;
				const int32_t max_pp = std::max<int32_t>(1, in.max_per_place);
				for (int32_t ci = 0; ci < added; ++ci) {
					if (place_enc >= max_pp) {
						break;
					}
					const int32_t sl_a = out.cur_short_a[static_cast<size_t>(ci)];
					const int32_t sl_b = out.cur_short_b[static_cast<size_t>(ci)];
					if (out.used_actor_stamp[static_cast<size_t>(sl_a)] == cs || out.used_actor_stamp[static_cast<size_t>(sl_b)] == cs) {
						continue;
					}
					out.pairs_evaluated += 1;
					const uint8_t hk = out.cur_short_hk[static_cast<size_t>(ci)];
					const int32_t a0 = in.ag_pid_offsets[sl_a];
					const int32_t a1 = in.ag_pid_offsets[sl_a + 1];
					const int32_t b0 = in.ag_pid_offsets[sl_b];
					const int32_t b1 = in.ag_pid_offsets[sl_b + 1];
					uint32_t h = fnv1a_continue(in.coloc_seed_prefix_hash, in.ag_pid_bytes + a0, static_cast<size_t>(a1 - a0));
					h = fnv1a_continue_str(h, ":", 1u);
					h = fnv1a_continue(h, in.ag_pid_bytes + b0, static_cast<size_t>(b1 - b0));
					h = fnv1a_continue_str(h, ":coloc", 6u);
					Pcg32 rng;
					rng.seed(static_cast<uint64_t>(h));
					const double base_p = in.base_hook_probs[hk <= 8u ? hk : 0u];
					const double p_trigger = ag_detail::clamp_d(base_p * crowd_dampener, in.prob_min, in.prob_max);
					if (static_cast<double>(rng.randf()) >= p_trigger) {
						continue;
					}
					out.used_actor_stamp[static_cast<size_t>(sl_a)] = cs;
					out.used_actor_stamp[static_cast<size_t>(sl_b)] = cs;
					place_enc += 1;
					out.trig_place_idx.push_back(pidx);
					out.trig_a_slot.push_back(sl_a);
					out.trig_b_slot.push_back(sl_b);
					out.trig_hook_code.push_back(hk);
					out.trig_rng_state.push_back(static_cast<int64_t>(rng.state));
				}
			}
		} else {
			int32_t added = 0;
			for (const auto &cd : out.raw_cands) {
				int32_t ca = (out.actor_stamp[static_cast<size_t>(cd.a_sl)] == cur_stamp) ? out.actor_counts[static_cast<size_t>(cd.a_sl)] : 0;
				int32_t cb = (out.actor_stamp[static_cast<size_t>(cd.b_sl)] == cur_stamp) ? out.actor_counts[static_cast<size_t>(cd.b_sl)] : 0;
				if (ca >= max_per_actor || cb >= max_per_actor) {
					continue;
				}
				out.actor_stamp[static_cast<size_t>(cd.a_sl)] = cur_stamp;
				out.actor_counts[static_cast<size_t>(cd.a_sl)] = ca + 1;
				out.actor_stamp[static_cast<size_t>(cd.b_sl)] = cur_stamp;
				out.actor_counts[static_cast<size_t>(cd.b_sl)] = cb + 1;

				out.out_a_slot.push_back(cd.a_sl);
				out.out_b_slot.push_back(cd.b_sl);
				out.out_hook_code.push_back(cd.hook);
				++added;
				if (added >= max_shortlist) {
					break;
				}
			}
			if (added > 0) {
				out.out_place_idx.push_back(pidx);
				out.out_place_offsets.push_back(static_cast<int32_t>(out.out_a_slot.size()));
			}
		}
	}
	out.cur_occ_stamp = cur_stamp;
}

// =================================================================================================
// Persistent Pure-C++ Agency World State Cache (Zero Godot Variant Storage, Zero Marshaling)
// =================================================================================================

struct AgencyWorldState {
	int64_t epoch = -1;
	std::string cfg_sig;
	int32_t n_slots = 0;
	int32_t n_ambs = 0;
	int32_t n_places = 0;
	int32_t n_sects = 0;
	int32_t n_regs = 0;
	uint32_t phase_prefix_hash = FNV1A_OFFSET;

	// Cached config & geo maps (rebuilt only on full sync / geo change).
	std::unordered_map<std::string, int32_t> amb_id_to_idx;
	std::vector<int32_t> amb_ttls;
	std::unordered_map<std::string, std::vector<double>> trait_vec;
	std::unordered_set<std::string> senior_ranks;
	std::unordered_map<std::string, std::string> rank_aliases;
	std::unordered_map<std::string, int32_t> cast_key_map;
	std::vector<uint8_t> feat_cast_mask_cached;
	int64_t feat_cast_set_size = -1;
	size_t feat_cast_map_size = 0;
	std::unordered_map<std::string, int32_t> place_to_idx;
	std::vector<int32_t> place_idx_to_ridx;
	std::vector<int32_t> place_lex_rank;
	std::unordered_map<std::string, int32_t> sid_to_idx;
	std::vector<int32_t> sect_lex_rank;

	// Per-slot People + Agency SoA arrays.
	std::vector<uint8_t> s2_flags;
	std::vector<int32_t> s2_realm;
	std::vector<int32_t> s2_stage;
	std::vector<int32_t> s2_sect_idx;
	std::vector<int32_t> s2_place_idx;
	std::vector<int32_t> s2_reg_idx;

	std::vector<uint8_t> ag_pid_bytes;
	std::vector<int32_t> ag_pid_offsets;
	std::vector<int32_t> ag_phase_id;
	std::vector<int32_t> ag_pid_lex_rank;
	std::vector<int32_t> ag_person_flags;
	std::vector<int32_t> ag_attitude;
	std::vector<int32_t> ag_cast_key_idx;
	std::vector<uint8_t> ag_agent_flags;
	std::vector<uint8_t> ag_tier;
	std::vector<uint8_t> ag_sticky_tier;
	std::vector<int32_t> ag_promoted_season;
	std::vector<int32_t> ag_last_notable;
	std::vector<int32_t> ag_amb_expires;
	std::vector<uint8_t> ag_resident_hook;
	std::vector<double> ag_trait_sums;
	std::vector<double> ag_mem_bias;
	std::vector<uint8_t> ag_mem_dirty;
	std::vector<uint8_t> ag_lt200;
	std::vector<uint8_t> ag_lt200_dirty;
	std::vector<float> ag_khi_van;
	std::vector<int32_t> ag_cd_until;
	std::vector<int32_t> ag_seek_target_slot;
	std::vector<int32_t> ag_rival_slot;
	std::vector<uint8_t> ag_score_fields_dirty;

	// Persistent Tie Tables (full scan once on Season 0 in C++, O(dirty) thereafter).
	bool ties_ready = false;
	struct TieRecMeta {
		int32_t a_sl = -1;
		int32_t b_sl = -1;
		uint8_t d_feud = 0;
		uint8_t d_dao_lu = 0;
		uint8_t d_bond = 0;
		uint8_t d_strong = 0;
		uint8_t d_fdict = 0;
		uint8_t d_hook = 0;
		uint8_t d_pin_dl = 0;
		uint8_t hook_role = 0; // b0=pin_has_dl, b1=su_do(a is master), b2=su_do(b is master)
		uint8_t coloc_hk = 0;
		uint8_t is_feud_dict = 0;
		uint8_t rival_prio = 0;
		uint8_t pin_flags = 0; // b0=dao_lu, b1=ket_nghia, b2=is_feud_dict
		int32_t coloc_pos = -1;
		int32_t hsoft_pos = -1;
		int32_t hook_pos = -1;
	};
	std::unordered_map<std::string, TieRecMeta> tie_by_rid;
	std::vector<int32_t> cnt_feud;
	std::vector<int32_t> cnt_dao_lu;
	std::vector<int32_t> cnt_bond;
	std::vector<int32_t> cnt_strong;
	std::vector<int32_t> cnt_fdict;
	std::vector<int32_t> cnt_hook;
	std::vector<int32_t> cnt_pin_dl;
	std::vector<uint8_t> slot_tie_static_mask;
	// Persistent hook-tie (`dao_lu` / `su_do`) dense arrays, per-slot CSR & rolling 1/k slice buckets.
	std::vector<std::string> hook_rids;
	std::vector<int32_t> hook_a;
	std::vector<int32_t> hook_b;
	std::vector<uint8_t> hook_role_arr;
	bool hook_csr_dirty = true;
	std::vector<int32_t> hook_csr_off;
	std::vector<int32_t> hook_csr_other;
	std::vector<uint8_t> hook_csr_role; // per-endpoint: b0=dao_lu, b1=other_is_master, b2=self_is_master
	std::vector<int32_t> hook_csr_cur_scratch;
	int32_t hook_slice_k = 0;
	int32_t hook_slice_next = 0;
	std::vector<std::vector<std::string>> hook_buckets;
	std::unordered_map<std::string, int32_t> hook_rid_to_bucket;
	std::vector<uint32_t> hook_seen_stamp;
	uint32_t hook_cur_stamp = 0;
	// Pair pin/feud refcounts: bits 0..9 = dao_lu, bits 10..19 = ket_nghia, bits 20..29 = feud_dict.
	std::unordered_map<uint64_t, uint32_t> pair_pin_counts;

	std::vector<std::string> coloc_tie_rids;
	std::vector<int32_t> coloc_tie_a;
	std::vector<int32_t> coloc_tie_b;
	std::vector<uint8_t> coloc_tie_hook;
	std::vector<uint8_t> coloc_tie_feud;
	std::vector<uint8_t> coloc_tie_rival_prio;

	struct HostileSoftEntry {
		std::string rid;
		int32_t a_sl = -1;
		int32_t b_sl = -1;
		uint8_t kind = 0; // 1 = rival, 2 = enmity
		std::vector<int32_t> s_set_pairs;
	};
	std::vector<HostileSoftEntry> hsoft_list;

	bool rival_csr_dirty = true;
	std::vector<int32_t> rival_off;
	std::vector<int32_t> rival_other_sl;
	std::vector<uint8_t> rival_prio_arr;

	// Persistent Active Travelers table (pure C++ PODs, synced O(1) on commit/step/cancel).
	bool travelers_ready = false;
	std::string travel_mat_key;
	std::vector<int32_t> tr_slot;
	std::vector<int32_t> tr_o_mat;
	std::vector<int32_t> tr_d_mat;
	std::vector<int32_t> tr_dest_s2;
	std::vector<int32_t> tr_eta;
	std::vector<int32_t> tr_total;
	std::vector<int32_t> tr_prev_step;
	std::vector<uint8_t> tr_cat;
	std::vector<int32_t> tr_ref_slot;
	std::vector<uint8_t> tr_has_ref;
	std::vector<std::string> tr_ref_str;
	std::vector<uint8_t> tr_arr_hook_code;
	std::vector<int32_t> tr_arr_ref_slot;
	std::unordered_map<int32_t, int32_t> tr_pos_by_slot;

	// Cached last-step arrivals for zero-copy coloc handoff.
	std::vector<int32_t> last_arr_slots;
	std::vector<int32_t> last_arr_place_idx;
	std::vector<uint8_t> last_arr_hook_code;
	std::vector<int32_t> last_arr_ref_slot;

	// Reusable scratch buffers.
	std::vector<int32_t> all_slots_scratch;
	std::vector<int32_t> living_slots;
	bool living_slots_dirty = true;
	std::vector<int32_t> hsoft_slots_scratch;
	std::vector<int32_t> pid_sorted_slots;
	std::vector<int32_t> pid_merge_scratch;
	std::vector<int32_t> pid_added_scratch;
	std::vector<int32_t> rival_cur_scratch;

	void ensure_living_slots() {
		if (!living_slots_dirty) {
			return;
		}
		living_slots.clear();
		living_slots.reserve(static_cast<size_t>(n_slots / 2 + 64));
		const uint8_t *fp = s2_flags.data();
		for (int32_t sl = 0; sl < n_slots; ++sl) {
			if ((fp[sl] & 7u) == AG_S2_ALIVE) {
				living_slots.push_back(sl);
			}
		}
		living_slots_dirty = false;
	}

	void ensure_slot_capacity(int32_t new_n) {
		if (new_n <= n_slots) {
			return;
		}
		const size_t ns = static_cast<size_t>(new_n);
		s2_flags.resize(ns, 0u);
		s2_realm.resize(ns, 0);
		s2_stage.resize(ns, 0);
		s2_sect_idx.resize(ns, -1);
		s2_place_idx.resize(ns, -1);
		s2_reg_idx.resize(ns, -1);
		ag_phase_id.resize(ns, 0);
		ag_pid_lex_rank.resize(ns, 0);
		ag_person_flags.resize(ns, 0);
		ag_attitude.resize(ns, 0);
		ag_cast_key_idx.resize(ns, -1);
		ag_agent_flags.resize(ns, 0u);
		ag_tier.resize(ns, 2u);
		ag_sticky_tier.resize(ns, 2u);
		ag_promoted_season.resize(ns, -1);
		ag_last_notable.resize(ns, -1);
		ag_amb_expires.resize(ns, -1);
		ag_resident_hook.resize(ns, 0u);
		ag_seek_target_slot.resize(ns, -1);
		ag_rival_slot.resize(ns, -1);
		ag_score_fields_dirty.resize(ns, 1u);
		const size_t n_am = static_cast<size_t>(std::max<int32_t>(1, n_ambs));
		ag_trait_sums.resize(ns * n_am, 0.0);
		ag_mem_bias.resize(ns * static_cast<size_t>(AG_GK_COUNT), 0.0);
		ag_mem_dirty.resize(ns, 1u);
		ag_lt200.resize(ns, 0u);
		ag_lt200_dirty.resize(ns, 1u);
		ag_khi_van.resize(ns, 50.0f);
		ag_cd_until.resize(ns * n_am, -1);
		cnt_feud.resize(ns, 0);
		cnt_dao_lu.resize(ns, 0);
		cnt_bond.resize(ns, 0);
		cnt_strong.resize(ns, 0);
		cnt_fdict.resize(ns, 0);
		cnt_hook.resize(ns, 0);
		cnt_pin_dl.resize(ns, 0);
		slot_tie_static_mask.resize(ns, 0u);
		hook_seen_stamp.resize(ns, 0u);
		all_slots_scratch.resize(ns);
		for (int32_t i = n_slots; i < new_n; ++i) {
			all_slots_scratch[static_cast<size_t>(i)] = i;
		}
		n_slots = new_n;
		living_slots_dirty = true;
		rival_csr_dirty = true;
		hook_csr_dirty = true;
	}

	void recompute_pid_lex_ranks() {
		ag_pid_lex_rank.resize(static_cast<size_t>(n_slots));
		pid_sorted_slots.resize(static_cast<size_t>(n_slots));
		if (n_slots <= 0) {
			return;
		}
		for (int32_t i = 0; i < n_slots; ++i) {
			pid_sorted_slots[static_cast<size_t>(i)] = i;
		}
		const uint8_t *bp = ag_pid_bytes.data();
		const int32_t *op = ag_pid_offsets.data();
		auto cmp_slot = [bp, op](int32_t a, int32_t b) {
			const int32_t a0 = op[a];
			const int32_t al = op[a + 1] - a0;
			const int32_t b0 = op[b];
			const int32_t bl = op[b + 1] - b0;
			const int32_t m = al < bl ? al : bl;
			const int cmp = (m > 0) ? std::memcmp(bp + a0, bp + b0, static_cast<size_t>(m)) : 0;
			if (cmp != 0) {
				return cmp < 0;
			}
			if (al != bl) {
				return al < bl;
			}
			return a < b;
		};
		std::sort(pid_sorted_slots.begin(), pid_sorted_slots.end(), cmp_slot);
		assign_pid_lex_ranks_from_sorted();
	}

	void insert_new_pid_lex_ranks(int32_t old_n) {
		if (static_cast<int32_t>(pid_sorted_slots.size()) != old_n || old_n <= 0) {
			recompute_pid_lex_ranks();
			return;
		}
		const int32_t add_n = n_slots - old_n;
		if (add_n <= 0) {
			return;
		}
		ag_pid_lex_rank.resize(static_cast<size_t>(n_slots));
		const uint8_t *bp = ag_pid_bytes.data();
		const int32_t *op = ag_pid_offsets.data();
		auto cmp_slot = [bp, op](int32_t a, int32_t b) {
			const int32_t a0 = op[a];
			const int32_t al = op[a + 1] - a0;
			const int32_t b0 = op[b];
			const int32_t bl = op[b + 1] - b0;
			const int32_t m = al < bl ? al : bl;
			const int cmp = (m > 0) ? std::memcmp(bp + a0, bp + b0, static_cast<size_t>(m)) : 0;
			if (cmp != 0) {
				return cmp < 0;
			}
			if (al != bl) {
				return al < bl;
			}
			return a < b;
		};
		pid_added_scratch.resize(static_cast<size_t>(add_n));
		for (int32_t i = 0; i < add_n; ++i) {
			pid_added_scratch[static_cast<size_t>(i)] = old_n + i;
		}
		if (add_n > 1) {
			std::sort(pid_added_scratch.begin(), pid_added_scratch.end(), cmp_slot);
		}
		pid_merge_scratch.resize(static_cast<size_t>(n_slots));
		std::merge(pid_sorted_slots.begin(), pid_sorted_slots.end(),
				pid_added_scratch.begin(), pid_added_scratch.end(), pid_merge_scratch.begin(), cmp_slot);
		pid_sorted_slots.swap(pid_merge_scratch);
		assign_pid_lex_ranks_from_sorted();
	}

	void assign_pid_lex_ranks_from_sorted() {
		if (n_slots <= 0) {
			return;
		}
		const uint8_t *bp = ag_pid_bytes.data();
		const int32_t *op = ag_pid_offsets.data();
		int32_t rk = 0;
		ag_pid_lex_rank[static_cast<size_t>(pid_sorted_slots[0])] = 0;
		for (int32_t i = 1; i < n_slots; ++i) {
			const int32_t prev = pid_sorted_slots[static_cast<size_t>(i - 1)];
			const int32_t cur = pid_sorted_slots[static_cast<size_t>(i)];
			const int32_t pl = op[prev + 1] - op[prev];
			const int32_t cl = op[cur + 1] - op[cur];
			if (pl != cl || (pl > 0 && std::memcmp(bp + op[prev], bp + op[cur], static_cast<size_t>(pl)) != 0)) {
				++rk;
			}
			ag_pid_lex_rank[static_cast<size_t>(cur)] = rk;
		}
	}

	inline void apply_tie_person_delta(
			int32_t sl, int32_t d_f, int32_t d_dl, int32_t d_b, int32_t d_st, int32_t d_fd,
			int32_t d_hk = 0, int32_t d_pdl = 0) {
		if (sl < 0 || sl >= n_slots) {
			return;
		}
		const size_t u = static_cast<size_t>(sl);
		const int32_t c0 = std::max<int32_t>(0, cnt_feud[u] + d_f);
		const int32_t c1 = std::max<int32_t>(0, cnt_dao_lu[u] + d_dl);
		const int32_t c2 = std::max<int32_t>(0, cnt_bond[u] + d_b);
		const int32_t c3 = std::max<int32_t>(0, cnt_strong[u] + d_st);
		const int32_t c4 = std::max<int32_t>(0, cnt_fdict[u] + d_fd);
		const int32_t c5 = std::max<int32_t>(0, cnt_hook[u] + d_hk);
		const int32_t c6 = std::max<int32_t>(0, cnt_pin_dl[u] + d_pdl);
		cnt_feud[u] = c0;
		cnt_dao_lu[u] = c1;
		cnt_bond[u] = c2;
		cnt_strong[u] = c3;
		cnt_fdict[u] = c4;
		cnt_hook[u] = c5;
		cnt_pin_dl[u] = c6;
		slot_tie_static_mask[u] = static_cast<uint8_t>(
				(c0 > 0 ? AG_STM_FEUD : 0u) |
				(c1 > 0 ? AG_STM_DAO_LU : 0u) |
				(c2 > 0 ? AG_STM_BOND : 0u) |
				(c3 > 0 ? AG_STM_STRONG : 0u) |
				(c4 > 0 ? AG_STM_FEUD_DICT : 0u) |
				(c5 > 0 ? AG_STM_HOOK_TIE : 0u) |
				(c6 > 0 ? AG_STM_PIN_DAO_LU : 0u));
	}

	inline void apply_pair_pin_delta(int32_t a_sl, int32_t b_sl, uint8_t pin_flags, int32_t sign) {
		if (pin_flags == 0u || a_sl < 0 || b_sl < 0 || a_sl == b_sl) {
			return;
		}
		const int32_t lo = a_sl < b_sl ? a_sl : b_sl;
		const int32_t hi = a_sl < b_sl ? b_sl : a_sl;
		const uint64_t key = (static_cast<uint64_t>(static_cast<uint32_t>(lo)) << 32u) | static_cast<uint64_t>(static_cast<uint32_t>(hi));
		uint32_t v = 0u;
		auto it = pair_pin_counts.find(key);
		if (it != pair_pin_counts.end()) {
			v = it->second;
		}
		int32_t c0 = static_cast<int32_t>(v & 0x3FFu);
		int32_t c1 = static_cast<int32_t>((v >> 10u) & 0x3FFu);
		int32_t c2 = static_cast<int32_t>((v >> 20u) & 0x3FFu);
		if ((pin_flags & 1u) != 0u) {
			c0 = std::max<int32_t>(0, c0 + sign);
		}
		if ((pin_flags & 2u) != 0u) {
			c1 = std::max<int32_t>(0, c1 + sign);
		}
		if ((pin_flags & 4u) != 0u) {
			c2 = std::max<int32_t>(0, c2 + sign);
		}
		const uint32_t nv = (static_cast<uint32_t>(c0) & 0x3FFu) |
				((static_cast<uint32_t>(c1) & 0x3FFu) << 10u) |
				((static_cast<uint32_t>(c2) & 0x3FFu) << 20u);
		if (nv == 0u) {
			if (it != pair_pin_counts.end()) {
				pair_pin_counts.erase(it);
			}
		} else {
			pair_pin_counts[key] = nv;
		}
	}

	inline uint8_t query_pair_pin_flags(int32_t a_sl, int32_t b_sl) const {
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl) {
			return 0u;
		}
		const int32_t lo = a_sl < b_sl ? a_sl : b_sl;
		const int32_t hi = a_sl < b_sl ? b_sl : a_sl;
		const uint64_t key = (static_cast<uint64_t>(static_cast<uint32_t>(lo)) << 32u) | static_cast<uint64_t>(static_cast<uint32_t>(hi));
		auto it = pair_pin_counts.find(key);
		if (it == pair_pin_counts.end()) {
			return 0u;
		}
		const uint32_t v = it->second;
		return static_cast<uint8_t>(
				((v & 0x3FFu) != 0u ? 1u : 0u) |
				(((v >> 10u) & 0x3FFu) != 0u ? 2u : 0u) |
				(((v >> 20u) & 0x3FFu) != 0u ? 4u : 0u));
	}

	void tie_drop(const std::string &rid) {
		auto it = tie_by_rid.find(rid);
		if (it == tie_by_rid.end()) {
			return;
		}
		const TieRecMeta m = it->second;
		tie_by_rid.erase(it);
		if (m.d_feud || m.d_dao_lu || m.d_bond || m.d_strong || m.d_fdict || m.d_hook || m.d_pin_dl) {
			apply_tie_person_delta(m.a_sl, -static_cast<int32_t>(m.d_feud), -static_cast<int32_t>(m.d_dao_lu),
					-static_cast<int32_t>(m.d_bond), -static_cast<int32_t>(m.d_strong), -static_cast<int32_t>(m.d_fdict),
					-static_cast<int32_t>(m.d_hook), -static_cast<int32_t>(m.d_pin_dl));
			if (m.b_sl != m.a_sl) {
				apply_tie_person_delta(m.b_sl, -static_cast<int32_t>(m.d_feud), -static_cast<int32_t>(m.d_dao_lu),
						-static_cast<int32_t>(m.d_bond), -static_cast<int32_t>(m.d_strong), -static_cast<int32_t>(m.d_fdict),
						-static_cast<int32_t>(m.d_hook), -static_cast<int32_t>(m.d_pin_dl));
			}
		}
		if (m.pin_flags != 0u) {
			apply_pair_pin_delta(m.a_sl, m.b_sl, m.pin_flags, -1);
		}
		if (m.coloc_pos >= 0 && static_cast<size_t>(m.coloc_pos) < coloc_tie_rids.size()) {
			const size_t pos = static_cast<size_t>(m.coloc_pos);
			const size_t last = coloc_tie_rids.size() - 1u;
			if (pos != last) {
				coloc_tie_rids[pos] = std::move(coloc_tie_rids[last]);
				coloc_tie_a[pos] = coloc_tie_a[last];
				coloc_tie_b[pos] = coloc_tie_b[last];
				coloc_tie_hook[pos] = coloc_tie_hook[last];
				coloc_tie_feud[pos] = coloc_tie_feud[last];
				coloc_tie_rival_prio[pos] = coloc_tie_rival_prio[last];
				auto mit = tie_by_rid.find(coloc_tie_rids[pos]);
				if (mit != tie_by_rid.end()) {
					mit->second.coloc_pos = static_cast<int32_t>(pos);
				}
			}
			coloc_tie_rids.pop_back();
			coloc_tie_a.pop_back();
			coloc_tie_b.pop_back();
			coloc_tie_hook.pop_back();
			coloc_tie_feud.pop_back();
			coloc_tie_rival_prio.pop_back();
			if (m.rival_prio > 0u) {
				rival_csr_dirty = true;
			}
		}
		if (m.hsoft_pos >= 0 && static_cast<size_t>(m.hsoft_pos) < hsoft_list.size()) {
			const size_t pos = static_cast<size_t>(m.hsoft_pos);
			const size_t last = hsoft_list.size() - 1u;
			if (pos != last) {
				hsoft_list[pos] = std::move(hsoft_list[last]);
				auto mit = tie_by_rid.find(hsoft_list[pos].rid);
				if (mit != tie_by_rid.end()) {
					mit->second.hsoft_pos = static_cast<int32_t>(pos);
				}
			}
			hsoft_list.pop_back();
		}
		if (m.hook_pos >= 0 && static_cast<size_t>(m.hook_pos) < hook_rids.size()) {
			const size_t pos = static_cast<size_t>(m.hook_pos);
			const size_t last = hook_rids.size() - 1u;
			if (pos != last) {
				hook_rids[pos] = std::move(hook_rids[last]);
				hook_a[pos] = hook_a[last];
				hook_b[pos] = hook_b[last];
				hook_role_arr[pos] = hook_role_arr[last];
				auto mit = tie_by_rid.find(hook_rids[pos]);
				if (mit != tie_by_rid.end()) {
					mit->second.hook_pos = static_cast<int32_t>(pos);
				}
			}
			hook_rids.pop_back();
			hook_a.pop_back();
			hook_b.pop_back();
			hook_role_arr.pop_back();
			hook_csr_dirty = true;
		}
	}

	void clear_ties() {
		tie_by_rid.clear();
		pair_pin_counts.clear();
		std::fill(cnt_feud.begin(), cnt_feud.end(), 0);
		std::fill(cnt_dao_lu.begin(), cnt_dao_lu.end(), 0);
		std::fill(cnt_bond.begin(), cnt_bond.end(), 0);
		std::fill(cnt_strong.begin(), cnt_strong.end(), 0);
		std::fill(cnt_fdict.begin(), cnt_fdict.end(), 0);
		std::fill(cnt_hook.begin(), cnt_hook.end(), 0);
		std::fill(cnt_pin_dl.begin(), cnt_pin_dl.end(), 0);
		std::fill(slot_tie_static_mask.begin(), slot_tie_static_mask.end(), uint8_t{ 0 });
		coloc_tie_rids.clear();
		coloc_tie_a.clear();
		coloc_tie_b.clear();
		coloc_tie_hook.clear();
		coloc_tie_feud.clear();
		coloc_tie_rival_prio.clear();
		hsoft_list.clear();
		hook_rids.clear();
		hook_a.clear();
		hook_b.clear();
		hook_role_arr.clear();
		hook_csr_dirty = true;
		hook_slice_k = 0;
		hook_slice_next = 0;
		hook_buckets.clear();
		hook_rid_to_bucket.clear();
		rival_csr_dirty = true;
		ties_ready = false;
	}

	void register_hook_tie_bucket(const std::string &rid) {
		if (hook_slice_k <= 0 || rid.empty()) {
			return;
		}
		if (hook_rid_to_bucket.find(rid) == hook_rid_to_bucket.end()) {
			const int32_t bi = hook_slice_next % hook_slice_k;
			++hook_slice_next;
			hook_buckets[static_cast<size_t>(bi)].push_back(rid);
			hook_rid_to_bucket.emplace(rid, bi);
		}
	}

	void ensure_hook_buckets(int32_t k, bool force_rebuild = false) {
		const int32_t kk = k > 1 ? k : 1;
		if (!force_rebuild && hook_slice_k == kk && static_cast<int32_t>(hook_buckets.size()) == kk) {
			return;
		}
		hook_slice_k = kk;
		hook_slice_next = 0;
		hook_buckets.assign(static_cast<size_t>(kk), std::vector<std::string>());
		hook_rid_to_bucket.clear();
		hook_rid_to_bucket.reserve(hook_rids.size() * 2u + 8u);
		for (const auto &rid : hook_rids) {
			const int32_t bi = hook_slice_next % kk;
			++hook_slice_next;
			hook_buckets[static_cast<size_t>(bi)].push_back(rid);
			hook_rid_to_bucket.emplace(rid, bi);
		}
	}

	void ensure_hook_csr() {
		if (!hook_csr_dirty && static_cast<int32_t>(hook_csr_off.size()) == n_slots + 1) {
			return;
		}
		hook_csr_off.assign(static_cast<size_t>(n_slots) + 1u, 0);
		const size_t nh = hook_a.size();
		for (size_t e = 0; e < nh; ++e) {
			const int32_t a = hook_a[e];
			const int32_t b = hook_b[e];
			if (a >= 0 && a < n_slots && b >= 0 && b < n_slots && a != b) {
				hook_csr_off[static_cast<size_t>(a) + 1u] += 1;
				hook_csr_off[static_cast<size_t>(b) + 1u] += 1;
			}
		}
		int32_t acc = 0;
		for (int32_t i = 0; i <= n_slots; ++i) {
			acc += hook_csr_off[static_cast<size_t>(i)];
			hook_csr_off[static_cast<size_t>(i)] = acc;
		}
		hook_csr_other.resize(static_cast<size_t>(acc));
		hook_csr_role.resize(static_cast<size_t>(acc));
		hook_csr_cur_scratch.assign(hook_csr_off.begin(), hook_csr_off.end());
		auto &cur = hook_csr_cur_scratch;
		for (size_t e = 0; e < nh; ++e) {
			const int32_t a = hook_a[e];
			const int32_t b = hook_b[e];
			if (a >= 0 && a < n_slots && b >= 0 && b < n_slots && a != b) {
				const uint8_t r = hook_role_arr[e];
				// From a's perspective: b0=dao_lu, b1=other(b)_is_master, b2=self(a)_is_master.
				const uint8_t ra = static_cast<uint8_t>((r & 1u) | ((r & 4u) ? 2u : 0u) | ((r & 2u) ? 4u : 0u));
				// From b's perspective: b0=dao_lu, b1=other(a)_is_master, b2=self(b)_is_master.
				const uint8_t rb = static_cast<uint8_t>((r & 1u) | ((r & 2u) ? 2u : 0u) | ((r & 4u) ? 4u : 0u));
				const int32_t pa = cur[static_cast<size_t>(a)]++;
				hook_csr_other[static_cast<size_t>(pa)] = b;
				hook_csr_role[static_cast<size_t>(pa)] = ra;
				const int32_t pb = cur[static_cast<size_t>(b)]++;
				hook_csr_other[static_cast<size_t>(pb)] = a;
				hook_csr_role[static_cast<size_t>(pb)] = rb;
			}
		}
		hook_csr_dirty = false;
	}

	uint32_t next_hook_stamp() {
		if (hook_seen_stamp.size() < static_cast<size_t>(n_slots)) {
			hook_seen_stamp.resize(static_cast<size_t>(n_slots), 0u);
		}
		++hook_cur_stamp;
		if (hook_cur_stamp == 0u) {
			std::fill(hook_seen_stamp.begin(), hook_seen_stamp.end(), 0u);
			hook_cur_stamp = 1u;
		}
		return hook_cur_stamp;
	}

	void ensure_rival_csr() {
		if (!rival_csr_dirty && static_cast<int32_t>(rival_off.size()) == n_slots + 1) {
			return;
		}
		rival_off.assign(static_cast<size_t>(n_slots) + 1u, 0);
		const size_t nt = coloc_tie_a.size();
		for (size_t e = 0; e < nt; ++e) {
			if (coloc_tie_rival_prio[e] == 0u) {
				continue;
			}
			const int32_t a = coloc_tie_a[e];
			const int32_t b = coloc_tie_b[e];
			if (a >= 0 && a < n_slots && b >= 0 && b < n_slots && a != b) {
				rival_off[static_cast<size_t>(a) + 1u] += 1;
				rival_off[static_cast<size_t>(b) + 1u] += 1;
			}
		}
		int32_t acc = 0;
		for (int32_t i = 0; i <= n_slots; ++i) {
			acc += rival_off[static_cast<size_t>(i)];
			rival_off[static_cast<size_t>(i)] = acc;
		}
		rival_other_sl.resize(static_cast<size_t>(acc));
		rival_prio_arr.resize(static_cast<size_t>(acc));
		rival_cur_scratch.assign(rival_off.begin(), rival_off.end());
		auto &cur = rival_cur_scratch;
		for (size_t e = 0; e < nt; ++e) {
			const uint8_t pr = coloc_tie_rival_prio[e];
			if (pr == 0u) {
				continue;
			}
			const int32_t a = coloc_tie_a[e];
			const int32_t b = coloc_tie_b[e];
			if (a >= 0 && a < n_slots && b >= 0 && b < n_slots && a != b) {
				const int32_t pa = cur[static_cast<size_t>(a)]++;
				rival_other_sl[static_cast<size_t>(pa)] = b;
				rival_prio_arr[static_cast<size_t>(pa)] = pr;
				const int32_t pb = cur[static_cast<size_t>(b)]++;
				rival_other_sl[static_cast<size_t>(pb)] = a;
				rival_prio_arr[static_cast<size_t>(pb)] = pr;
			}
		}
		rival_csr_dirty = false;
	}

	void collect_live_hostile_soft(int32_t abs_season, int32_t rate_rival, int32_t rate_enmity, bool has_rates) {
		hsoft_slots_scratch.clear();
		for (const auto &e : hsoft_list) {
			bool live = false;
			if (e.kind == 1u) {
				if (e.s_set_pairs.size() >= 2u) {
					int32_t s_cur = e.s_set_pairs[0];
					if (has_rates) {
						s_cur -= rate_rival * std::max<int32_t>(0, abs_season - e.s_set_pairs[1]);
					}
					live = (s_cur > 0);
				}
			} else if (e.kind == 2u) {
				for (size_t i = 0; i + 1u < e.s_set_pairs.size(); i += 2u) {
					int32_t s_cur = e.s_set_pairs[i];
					if (has_rates) {
						s_cur -= rate_enmity * std::max<int32_t>(0, abs_season - e.s_set_pairs[i + 1u]);
					}
					if (s_cur > 0) {
						live = true;
						break;
					}
				}
			}
			if (live) {
				if (e.a_sl >= 0 && e.a_sl < n_slots) {
					hsoft_slots_scratch.push_back(e.a_sl);
				}
				if (e.b_sl >= 0 && e.b_sl < n_slots) {
					hsoft_slots_scratch.push_back(e.b_sl);
				}
			}
		}
	}

	void clear_travelers() {
		tr_slot.clear();
		tr_o_mat.clear();
		tr_d_mat.clear();
		tr_dest_s2.clear();
		tr_eta.clear();
		tr_total.clear();
		tr_prev_step.clear();
		tr_cat.clear();
		tr_ref_slot.clear();
		tr_has_ref.clear();
		tr_ref_str.clear();
		tr_arr_hook_code.clear();
		tr_arr_ref_slot.clear();
		tr_pos_by_slot.clear();
		travelers_ready = false;
	}

	size_t tr_upsert(int32_t sl, int32_t oi, int32_t di, int32_t ds2, int32_t eta_v, int32_t tot_v,
			int32_t step_v, uint8_t cat_v, int32_t rsl, uint8_t href, const std::string &rstr,
			uint8_t arr_hk = 0u, int32_t arr_rsl = -1) {
		auto it = tr_pos_by_slot.find(sl);
		if (it != tr_pos_by_slot.end()) {
			const size_t pos = static_cast<size_t>(it->second);
			tr_o_mat[pos] = oi;
			tr_d_mat[pos] = di;
			tr_dest_s2[pos] = ds2;
			tr_eta[pos] = eta_v;
			tr_total[pos] = tot_v;
			tr_prev_step[pos] = step_v;
			tr_cat[pos] = cat_v;
			tr_ref_slot[pos] = rsl;
			tr_has_ref[pos] = href;
			tr_ref_str[pos] = rstr;
			tr_arr_hook_code[pos] = arr_hk;
			tr_arr_ref_slot[pos] = arr_rsl;
			return pos;
		} else {
			const int32_t pos = static_cast<int32_t>(tr_slot.size());
			tr_pos_by_slot.emplace(sl, pos);
			tr_slot.push_back(sl);
			tr_o_mat.push_back(oi);
			tr_d_mat.push_back(di);
			tr_dest_s2.push_back(ds2);
			tr_eta.push_back(eta_v);
			tr_total.push_back(tot_v);
			tr_prev_step.push_back(step_v);
			tr_cat.push_back(cat_v);
			tr_ref_slot.push_back(rsl);
			tr_has_ref.push_back(href);
			tr_ref_str.push_back(rstr);
			tr_arr_hook_code.push_back(arr_hk);
			tr_arr_ref_slot.push_back(arr_rsl);
			return static_cast<size_t>(pos);
		}
	}

	void tr_remove_pos(size_t pos) {
		const size_t last = tr_slot.size() - 1u;
		if (pos > last) {
			return;
		}
		tr_pos_by_slot.erase(tr_slot[pos]);
		if (pos != last) {
			const int32_t moved_sl = tr_slot[last];
			tr_slot[pos] = moved_sl;
			tr_o_mat[pos] = tr_o_mat[last];
			tr_d_mat[pos] = tr_d_mat[last];
			tr_dest_s2[pos] = tr_dest_s2[last];
			tr_eta[pos] = tr_eta[last];
			tr_total[pos] = tr_total[last];
			tr_prev_step[pos] = tr_prev_step[last];
			tr_cat[pos] = tr_cat[last];
			tr_ref_slot[pos] = tr_ref_slot[last];
			tr_has_ref[pos] = tr_has_ref[last];
			tr_ref_str[pos] = std::move(tr_ref_str[last]);
			tr_arr_hook_code[pos] = tr_arr_hook_code[last];
			tr_arr_ref_slot[pos] = tr_arr_ref_slot[last];
			tr_pos_by_slot[moved_sl] = static_cast<int32_t>(pos);
		}
		tr_slot.pop_back();
		tr_o_mat.pop_back();
		tr_d_mat.pop_back();
		tr_dest_s2.pop_back();
		tr_eta.pop_back();
		tr_total.pop_back();
		tr_prev_step.pop_back();
		tr_cat.pop_back();
		tr_ref_slot.pop_back();
		tr_has_ref.pop_back();
		tr_ref_str.pop_back();
		tr_arr_hook_code.pop_back();
		tr_arr_ref_slot.pop_back();
	}

	int32_t tr_remove_slot(int32_t sl) {
		auto it = tr_pos_by_slot.find(sl);
		if (it != tr_pos_by_slot.end()) {
			const int32_t pos = it->second;
			tr_remove_pos(static_cast<size_t>(pos));
			return pos;
		}
		return -1;
	}
};

} // namespace wc
