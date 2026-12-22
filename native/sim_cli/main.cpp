// Standalone Godot-free C++17 Full-World + FightCore Soak Engine (`sim_cli`).
// Pure STL TU: includes ZERO `world_core` or `fight_core` headers.

#include "sim_types.hpp"

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <string>
#include <thread>
#include <vector>

namespace {

constexpr double GODOT_SOAK_BASELINE_S = 473.57;
constexpr double GODOT_TICKER_BASELINE_S = 186.61;

void print_usage(const char *argv0) {
	std::fprintf(stderr,
			"Usage: %s --snap <path.wcs1> [options]\n"
			"Options:\n"
			"  --snap <path>            Path to WCS1 binary snapshot (required)\n"
			"  --verify-golden          Verify Season-0 bit-exact parity vs embedded Godot golden digests\n"
			"  --no-soak                Skip multi-season soak (use with --verify-golden)\n"
			"  --seasons <N>            Seasons per seed (default: 800 = 200 years)\n"
			"  --seeds <N>              Number of seeds for multi-seed soak (default: 16)\n"
			"  --threads <T>            Worker threads for multi-seed soak (default: 16)\n"
			"  --ratings on|off         Enable periodic FightCore rating strides (default: on)\n"
			"  --ratings-stride <K>     Run FightCore batch every K seasons (default: 4)\n"
			"  --ratings-full-scale     Override stride workload to %d pairs + %d mirrors = %d fights/stride\n"
			"  --ratings-pairs <N>      Override stride pair fights (leaves golden pairs untouched)\n"
			"  --ratings-mirrors <M>    Override stride mirror fights (leaves golden mirrors untouched)\n",
			argv0,
			simcli::DEFAULT_FULL_SCALE_PAIRS,
			simcli::DEFAULT_FULL_SCALE_MIRRORS,
			simcli::DEFAULT_FULL_SCALE_PAIRS + simcli::DEFAULT_FULL_SCALE_MIRRORS);
}

bool parse_nonneg_i32(const char *s, int32_t &out) {
	if (s == nullptr || *s == '\0') {
		return false;
	}
	errno = 0;
	char *end = nullptr;
	const long long v = std::strtoll(s, &end, 10);
	if (errno != 0 || end == s || *end != '\0' || v < 0 ||
			v > static_cast<long long>(std::numeric_limits<int32_t>::max())) {
		return false;
	}
	out = static_cast<int32_t>(v);
	return true;
}

bool check_hash(const char *label, uint64_t got, uint64_t expected, int &failures) {
	if (got == expected) {
		std::printf("  [PASS] %-24s 0x%016llx\n", label, static_cast<unsigned long long>(got));
		return true;
	}
	std::printf("  [FAIL] %-24s got=0x%016llx expected=0x%016llx\n",
			label, static_cast<unsigned long long>(got), static_cast<unsigned long long>(expected));
	++failures;
	return false;
}

bool check_count(const char *label, int64_t got, int64_t expected, int &failures) {
	if (got == expected) {
		return true;
	}
	std::printf("  [FAIL] %-24s count got=%lld expected=%lld\n",
			label, static_cast<long long>(got), static_cast<long long>(expected));
	++failures;
	return false;
}

int verify_golden(
		const simcli::WorldSnapshot &snap,
		const simcli::WorldSharedData &world_shared,
		const simcli::FightSharedData *fight_shared,
		int fight_threads) {
	if (!snap.golden.present) {
		std::fprintf(stderr, "FAIL: --verify-golden requested, but snapshot has no GOLDEN (0x09) section\n");
		return 1;
	}
	if (fight_shared == nullptr) {
		std::fprintf(stderr, "FAIL: --verify-golden requires initialized fight_core data (FIGHT_JSON 0x08 missing or not loaded)\n");
		return 1;
	}
	std::printf("\n=== SEASON-0 BIT-EXACT GOLDEN PARITY GATE (sim_cli C++17 vs Godot Native DLLs) ===\n");
	simcli::WorldGoldenReport wr;
	std::string err;
	if (!simcli::run_world_golden(snap, world_shared, wr, err)) {
		std::fprintf(stderr, "FAIL: run_world_golden error: %s\n", err.c_str());
		return 1;
	}

	int failures = 0;
	const auto &g = snap.golden;
	check_hash("geo.events", wr.geo_events_hash, g.geo_events_hash, failures);
	check_hash("geo.map_production", wr.geo_prod_hash, g.geo_prod_hash, failures);
	check_hash("geo.provinces_season", wr.geo_prov_hash, g.geo_prov_hash, failures);
	check_hash("economy.markets", wr.econ_hash, g.econ_hash, failures);
	check_hash("people.talent_place", wr.people_tp_hash, g.people_tp_hash, failures);
	check_hash("people.s2_batch", wr.people_s2_hash, g.people_s2_hash, failures);
	check_hash("people.rng_state_out", wr.people_rng_out, g.people_rng_out, failures);
	check_hash("money.npcs", wr.money_npc_hash, g.money_npc_hash, failures);
	check_hash("money.mission_payouts", wr.money_miss_hash, g.money_miss_hash, failures);
	check_hash("misc.sect_attitudes", wr.misc_sect_hash, g.misc_sect_hash, failures);
	check_hash("misc.cave_abode", wr.misc_abode_hash, g.misc_abode_hash, failures);
	check_hash("agency.travel_matrix", wr.agency_travel_mat_hash, g.agency_travel_mat_hash, failures);
	check_hash("agency.travel_step", wr.agency_travel_step_hash, g.agency_travel_step_hash, failures);
	check_hash("agency.eval_due", wr.agency_eval_hash, g.agency_eval_hash, failures);
	check_hash("agency.coloc_shortlist", wr.agency_coloc_hash, g.agency_coloc_hash, failures);
	check_hash("dao_do_tree.path_to", wr.tree_path_hash, g.tree_path_hash, failures);
	check_hash("dao_do_tree.plain_mods", wr.tree_mods_hash, g.tree_mods_hash, failures);

	check_count("geo.n_ev_hits", wr.n_ev_hits, g.n_ev_hits, failures);
	check_count("people.n_stage_ups", wr.n_stage_ups, g.n_stage_ups, failures);
	check_count("people.n_breakthroughs", wr.n_breakthroughs, g.n_breakthroughs, failures);
	check_count("people.n_deaths", wr.n_deaths, g.n_deaths, failures);
	check_count("agency.n_eval_due", wr.n_eval_due, g.n_eval_due, failures);
	check_count("agency.n_coloc_trigs", wr.n_coloc_trigs, g.n_coloc_trigs, failures);
	check_count("tree.n_path_len", wr.n_tree_path_len, g.n_tree_path_len, failures);

	simcli::FightGoldenReport fr_1t, fr_mt;
	if (!simcli::run_fight_golden(*fight_shared, 1, fr_1t, err)) {
		std::fprintf(stderr, "FAIL: run_fight_golden(1T) error: %s\n", err.c_str());
		return 1;
	}
	const int mt = std::max(1, std::min(fight_threads, 8));
	if (!simcli::run_fight_golden(*fight_shared, mt, fr_mt, err)) {
		std::fprintf(stderr, "FAIL: run_fight_golden(%dT) error: %s\n", mt, err.c_str());
		return 1;
	}
	check_hash("fight_core.pairs (1T)", fr_1t.pairs_hash, g.fight_pairs_hash, failures);
	check_hash("fight_core.mirrors (1T)", fr_1t.mirrors_hash, g.fight_mirrors_hash, failures);
	check_hash("fight_core.panels (1T)", fr_1t.panels_hash, g.fight_panels_hash, failures);
	check_hash("fight_core.pairs (MT==1T)", fr_mt.pairs_hash, fr_1t.pairs_hash, failures);
	check_hash("fight_core.mirrors (MT==1T)", fr_mt.mirrors_hash, fr_1t.mirrors_hash, failures);
	check_hash("fight_core.panels (MT==1T)", fr_mt.panels_hash, fr_1t.panels_hash, failures);
	check_count("fight_core.n_pairs", fr_1t.n_pairs, g.n_fight_pairs, failures);
	check_count("fight_core.n_mirrors", fr_1t.n_mirrors, g.n_fight_mirrors, failures);
	check_count("fight_core.n_panels", fr_1t.n_panels, g.n_fight_panels, failures);
	check_count("fight_core.panel_fights", fr_1t.total_panel_fights, g.total_panel_fights, failures);

	if (failures > 0) {
		std::fprintf(stderr, "[FAIL] GOLDEN PARITY FAILED (%d mismatches)\n", failures);
		return 1;
	}
	std::printf("[PASS] GOLDEN PARITY 100%% BIT-EXACT (17/17 world_core + 3/3 fight_core + 1T==MT)\n");
	return 0;
}

} // namespace

int main(int argc, char **argv) {
	std::string snap_path;
	bool do_verify_golden = false;
	bool do_soak = true;
	int32_t n_seasons = 800;
	int32_t n_seeds = 16;
	int32_t n_threads = static_cast<int32_t>(std::thread::hardware_concurrency());
	if (n_threads <= 0) n_threads = 4;
	n_threads = std::min<int32_t>(n_threads, 16);
	bool ratings_on = true;
	int32_t ratings_stride = 4;
	bool ratings_full_scale = false;
	simcli::FightStrideConfig stride_cfg;

	for (int i = 1; i < argc; ++i) {
		if (std::strcmp(argv[i], "--snap") == 0 && i + 1 < argc) {
			snap_path = argv[++i];
		} else if (std::strcmp(argv[i], "--verify-golden") == 0) {
			do_verify_golden = true;
		} else if (std::strcmp(argv[i], "--no-soak") == 0) {
			do_soak = false;
		} else if (std::strcmp(argv[i], "--seasons") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v) || v < 1) {
				std::fprintf(stderr, "Error: --seasons must be an integer >= 1\n");
				return 2;
			}
			n_seasons = v;
		} else if (std::strcmp(argv[i], "--seeds") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v) || v < 1) {
				std::fprintf(stderr, "Error: --seeds must be an integer >= 1\n");
				return 2;
			}
			n_seeds = v;
		} else if (std::strcmp(argv[i], "--threads") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v) || v < 1) {
				std::fprintf(stderr, "Error: --threads must be an integer >= 1\n");
				return 2;
			}
			n_threads = v;
		} else if (std::strcmp(argv[i], "--ratings") == 0 && i + 1 < argc) {
			const char *v = argv[++i];
			ratings_on = (std::strcmp(v, "on") == 0 || std::strcmp(v, "true") == 0 || std::strcmp(v, "1") == 0);
		} else if (std::strcmp(argv[i], "--ratings-stride") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v) || v < 1) {
				std::fprintf(stderr, "Error: --ratings-stride must be an integer >= 1\n");
				return 2;
			}
			ratings_stride = v;
		} else if (std::strcmp(argv[i], "--ratings-full-scale") == 0) {
			ratings_full_scale = true;
		} else if (std::strcmp(argv[i], "--ratings-pairs") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v)) {
				std::fprintf(stderr, "Error: --ratings-pairs must be a non-negative integer\n");
				return 2;
			}
			stride_cfg.override_pairs = true;
			stride_cfg.pairs = v;
		} else if (std::strcmp(argv[i], "--ratings-mirrors") == 0 && i + 1 < argc) {
			int32_t v = 0;
			if (!parse_nonneg_i32(argv[++i], v)) {
				std::fprintf(stderr, "Error: --ratings-mirrors must be a non-negative integer\n");
				return 2;
			}
			stride_cfg.override_mirrors = true;
			stride_cfg.mirrors = v;
		} else if (std::strcmp(argv[i], "--help") == 0 || std::strcmp(argv[i], "-h") == 0) {
			print_usage(argv[0]);
			return 0;
		} else {
			std::fprintf(stderr, "Unknown argument: %s\n", argv[i]);
			print_usage(argv[0]);
			return 2;
		}
	}

	if (ratings_full_scale) {
		if (!stride_cfg.override_pairs) {
			stride_cfg.override_pairs = true;
			stride_cfg.pairs = simcli::DEFAULT_FULL_SCALE_PAIRS;
		}
		if (!stride_cfg.override_mirrors) {
			stride_cfg.override_mirrors = true;
			stride_cfg.mirrors = simcli::DEFAULT_FULL_SCALE_MIRRORS;
		}
	}

	if (snap_path.empty()) {
		std::fprintf(stderr, "Error: --snap <path.wcs1> is required\n");
		print_usage(argv[0]);
		return 2;
	}

	// 1. Load & validate WCS1 snapshot
	auto load_t0 = std::chrono::steady_clock::now();
	simcli::WorldSnapshot snap;
	std::string err;
	if (!simcli::read_world_snapshot(snap_path, snap, err)) {
		std::fprintf(stderr, "FAIL: read_world_snapshot: %s\n", err.c_str());
		return 1;
	}
	double snap_read_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - load_t0).count();

	double travel_build_ms = 0.0;
	simcli::WorldSharedPtr world_shared = simcli::build_world_shared(snap, travel_build_ms, err);
	if (!world_shared) {
		std::fprintf(stderr, "FAIL: build_world_shared: %s\n", err.c_str());
		return 1;
	}

	simcli::FightSharedPtr fight_shared;
	simcli::FightBundleMeta fight_meta;
	if (do_verify_golden && !snap.has_fight) {
		std::fprintf(stderr, "FAIL: --verify-golden requested, but snapshot has no FIGHT_JSON (0x08) section\n");
		return 1;
	}
	if (snap.has_fight && (ratings_on || do_verify_golden)) {
		fight_shared = simcli::build_fight_shared(snap.fight_json, fight_meta, err);
		if (!fight_shared) {
			std::fprintf(stderr, "FAIL: build_fight_shared: %s\n", err.c_str());
			return 1;
		}
		if (!simcli::configure_fight_stride_scale(*fight_shared, stride_cfg, fight_meta, err)) {
			std::fprintf(stderr, "FAIL: configure_fight_stride_scale: %s\n", err.c_str());
			return 1;
		}
	}

	std::printf("=== SIM_CLI: C++17 Full-World Kernel + FightCore Soak (Godot-free) ===\n");
	std::printf("Snapshot : %s (%.2f MB, WCS1 v%u, seed=%llu, fnv64=0x%016llx, read=%.2f ms, travel_build=%.2f ms)\n",
			snap_path.c_str(),
			static_cast<double>(snap.file_bytes) / (1024.0 * 1024.0),
			snap.version,
			static_cast<unsigned long long>(snap.seed_val),
			static_cast<unsigned long long>(snap.payload_fnv64),
			snap_read_ms,
			travel_build_ms);
	std::printf("World    : %d living NPCs (%d slots) | %d places (%d hubs) | %d provinces (%d settled, %d wild) | %d regions | %d sects | %d markets | %d goods | %d tree nodes\n",
			snap.people.n_living, snap.people.n_slots,
			snap.agency.n_places, snap.agency.n_hubs,
			snap.geo.n_provs, snap.geo.n_settled, snap.geo.n_wild,
			snap.geo.n_regs, snap.misc.sa_n, snap.econ.n_markets, snap.econ.n_goods, snap.tree.node_count);
	if (fight_shared) {
		std::printf("FightCore: %d cast profiles | %d realms x %d ladder rungs | lib(%d arts, %d items, %d effects) | golden_jobs(%d pairs, %d mirrors, %d panels) | stride_jobs(%d pairs, %d mirrors = %d fights/stride) | load=%.2f ms\n",
				fight_meta.n_cast_profiles,
				fight_meta.n_realms, fight_meta.n_rungs_per_realm,
				fight_meta.n_lib_arts, fight_meta.n_lib_items, fight_meta.n_lib_effects,
				fight_meta.n_pair_jobs, fight_meta.n_mirror_jobs, fight_meta.n_panel_jobs,
				fight_meta.n_stride_pair_jobs, fight_meta.n_stride_mirror_jobs,
				fight_meta.n_stride_pair_jobs + fight_meta.n_stride_mirror_jobs,
				fight_meta.load_ms);
	}

	// 2. Optional Season-0 golden parity verification
	if (do_verify_golden) {
		int rc = verify_golden(snap, *world_shared, fight_shared.get(), n_threads);
		if (rc != 0) {
			return rc;
		}
	}

	if (!do_soak) {
		return 0;
	}

	const int32_t eff_threads = std::min<int32_t>(n_threads, n_seeds);
	const simcli::FightSharedData *fight_ptr = ratings_on ? fight_shared.get() : nullptr;

	// 3. Single-seed detailed breakdown (Seed = snap.seed_val, 1T world + 1T fight_core for exact 1T baseline match)
	std::printf("\n=== SINGLE-SEED %d-SEASON SOAK (seed=%llu, ratings=%s, stride=%d, fights/stride=%d) ===\n",
			n_seasons,
			static_cast<unsigned long long>(snap.seed_val),
			ratings_on ? "on" : "off",
			ratings_stride,
			(ratings_on && fight_shared) ? (fight_meta.n_stride_pair_jobs + fight_meta.n_stride_mirror_jobs) : 0);
	simcli::SeedRunStats s0 = simcli::run_world_seed(
			snap, *world_shared, fight_ptr,
			snap.seed_val, n_seasons, ratings_on, ratings_stride, 1, true);
	s0.times.travel_build = travel_build_ms;

	const double s0_sec = s0.times.total_loop / 1000.0;
	const double s_per_sec = (s0_sec > 0.0) ? (static_cast<double>(n_seasons) / s0_sec) : 0.0;
	const double sp_soak = (s0_sec > 0.0) ? (GODOT_SOAK_BASELINE_S / s0_sec) : 0.0;
	const double sp_ticker = (s0_sec > 0.0) ? (GODOT_TICKER_BASELINE_S / s0_sec) : 0.0;

	std::printf("Single-seed (1T): total=%.2f ms (%.3f s) | %.1f seasons/sec | %.4f ms/season | vs 473.57s Godot soak=%.1fx | vs 186.61s Godot ticker=%.1fx\n",
			s0.times.total_loop, s0_sec, s_per_sec, s0.times.total_loop / static_cast<double>(n_seasons),
			sp_soak, sp_ticker);
	std::printf("  Digest : world=0x%016llx fight=0x%016llx combined=0x%016llx\n",
			static_cast<unsigned long long>(s0.world_digest),
			static_cast<unsigned long long>(s0.fight_digest),
			static_cast<unsigned long long>(s0.combined_digest));
	auto print_stage = [&](const char *name, double ms) {
		const double pct = (s0.times.total_loop > 0.0) ? (100.0 * ms / s0.times.total_loop) : 0.0;
		std::printf("  %-20s %8.2f ms   %7.4f ms/season   (%5.1f%%)\n",
				name, ms, ms / static_cast<double>(n_seasons), pct);
	};
	print_stage("geo", s0.times.geo);
	print_stage("economy", s0.times.economy);
	print_stage("people", s0.times.people);
	print_stage("money", s0.times.money);
	print_stage("misc", s0.times.misc);
	print_stage("agency", s0.times.agency);
	print_stage("dao_do_tree", s0.times.dao_do_tree);
	print_stage("ratings_fight_core", s0.times.ratings_fight_core);
	std::printf("  Counters: ev_hits=%lld deaths_reborn=%lld stage_ups=%lld bts=%lld eval_due=%lld coloc_trigs=%lld att_chg=%lld tree_path=%lld rating_batches=%lld rating_fights=%lld\n",
			static_cast<long long>(s0.total_event_hits),
			static_cast<long long>(s0.total_deaths_reborn),
			static_cast<long long>(s0.total_stage_ups),
			static_cast<long long>(s0.total_breakthroughs),
			static_cast<long long>(s0.total_eval_due),
			static_cast<long long>(s0.total_coloc_trigs),
			static_cast<long long>(s0.total_att_changes),
			static_cast<long long>(s0.total_tree_path_len),
			static_cast<long long>(s0.total_rating_batches),
			static_cast<long long>(s0.total_rating_fights));

	// 4. Multi-seed 1T baseline (exact reference digests for 1T == NT verification)
	std::vector<uint64_t> digests_1t(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<uint64_t> world_1t(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<uint64_t> fight_1t(static_cast<size_t>(n_seeds), 0ULL);
	auto t1_start = std::chrono::steady_clock::now();
	for (int32_t k = 0; k < n_seeds; ++k) {
		const uint64_t sv = snap.seed_val + static_cast<uint64_t>(k);
		simcli::SeedRunStats rs = simcli::run_world_seed(
				snap, *world_shared, fight_ptr, sv, n_seasons, ratings_on, ratings_stride, 1, false);
		digests_1t[static_cast<size_t>(k)] = rs.combined_digest;
		world_1t[static_cast<size_t>(k)] = rs.world_digest;
		fight_1t[static_cast<size_t>(k)] = rs.fight_digest;
	}
	const double ms_1t = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t1_start).count();
	if (digests_1t[0] != s0.combined_digest) {
		std::fprintf(stderr, "FAIL: seed[0] non-determinism between single-seed and 1T multi-seed run\n");
		return 1;
	}

	// 5. Multi-seed NT parallel run (inner fight threads = 1 to avoid T x T oversubscription and preserve exact parity)
	std::vector<uint64_t> digests_nt(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<uint64_t> world_nt(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<uint64_t> fight_nt(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(eff_threads));
	auto tn_start = std::chrono::steady_clock::now();
	for (int32_t t = 0; t < eff_threads; ++t) {
		workers.emplace_back([&, t]() {
			for (int32_t k = t; k < n_seeds; k += eff_threads) {
				const uint64_t sv = snap.seed_val + static_cast<uint64_t>(k);
				simcli::SeedRunStats rs = simcli::run_world_seed(
						snap, *world_shared, fight_ptr, sv, n_seasons, ratings_on, ratings_stride, 1, false);
				digests_nt[static_cast<size_t>(k)] = rs.combined_digest;
				world_nt[static_cast<size_t>(k)] = rs.world_digest;
				fight_nt[static_cast<size_t>(k)] = rs.fight_digest;
			}
		});
	}
	for (auto &w : workers) {
		w.join();
	}
	const double ms_nt = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - tn_start).count();

	int32_t matched = 0;
	for (int32_t k = 0; k < n_seeds; ++k) {
		const size_t uk = static_cast<size_t>(k);
		if (digests_1t[uk] == digests_nt[uk] && world_1t[uk] == world_nt[uk] && fight_1t[uk] == fight_nt[uk]) {
			++matched;
		} else {
			std::fprintf(stderr, "FAIL: seed %d digest mismatch 1T=0x%016llx vs %dT=0x%016llx\n",
					k, static_cast<unsigned long long>(digests_1t[uk]),
					eff_threads, static_cast<unsigned long long>(digests_nt[uk]));
		}
	}
	if (matched != n_seeds) {
		std::fprintf(stderr, "[FAIL] 1T vs %dT determinism failed (%d/%d matched)\n", eff_threads, matched, n_seeds);
		return 1;
	}

	const double ms_per_seed_1t = ms_1t / static_cast<double>(n_seeds);
	const double ms_per_seed_nt = ms_nt / static_cast<double>(n_seeds);
	const double seeds_per_sec_1t = static_cast<double>(n_seeds) * 1000.0 / ms_1t;
	const double seeds_per_sec_nt = static_cast<double>(n_seeds) * 1000.0 / ms_nt;
	const double seeds_per_hr_nt = seeds_per_sec_nt * 3600.0;
	const double mt_scale = (ms_nt > 0.0) ? (ms_1t / ms_nt) : 0.0;
	const double agg_speedup_soak = (ms_per_seed_nt > 0.0) ? ((GODOT_SOAK_BASELINE_S * 1000.0) / ms_per_seed_nt) : 0.0;
	const double agg_speedup_ticker = (ms_per_seed_nt > 0.0) ? ((GODOT_TICKER_BASELINE_S * 1000.0) / ms_per_seed_nt) : 0.0;

	std::printf("\n=== MULTI-SEED %d-THREAD THROUGHPUT (%d seeds x %d seasons, ratings=%s, fights/stride=%d) ===\n",
			eff_threads, n_seeds, n_seasons, ratings_on ? "on" : "off",
			(ratings_on && fight_shared) ? (fight_meta.n_stride_pair_jobs + fight_meta.n_stride_mirror_jobs) : 0);
	std::printf("Multi-seed  1-thread : total=%9.2f ms | %8.2f ms/200y-seed | %6.2f seeds/sec\n",
			ms_1t, ms_per_seed_1t, seeds_per_sec_1t);
	std::printf("Multi-seed %2d-thread : total=%9.2f ms | %8.2f ms/200y-seed | %6.2f seeds/sec | %8.1f seeds/hour | MT scaling=%.2fx\n",
			eff_threads, ms_nt, ms_per_seed_nt, seeds_per_sec_nt, seeds_per_hr_nt, mt_scale);
	std::printf("Aggregate speedup    : vs 473.57s Godot soak = %.1fx | vs 186.61s Godot ticker = %.1fx\n",
			agg_speedup_soak, agg_speedup_ticker);
	std::printf("[PASS] 1T == %dT deterministic digests EXACT MATCH (%d/%d seeds)\n", eff_threads, matched, n_seeds);
	std::printf("NOTE (D-OPT-06): Reports C++17 Full-World Kernel + FightCore Soak throughput on real Seed-11 Y1200 topology (excludes GDScript glue steps such as S8 narrative/auctions/news). FightCore stride timing measures C++ combat execution ONLY -- NOT GDScript compile_ms, plan_ms, refresh_ms, or upsert_ms.\n");
	return 0;
}
