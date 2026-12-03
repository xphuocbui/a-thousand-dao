#pragma once

#include "fight_engine.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <condition_variable>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

namespace fc {

// Pure C++17 native rating batch engine (Tier 1 Item 1; Godot-free, -fno-exceptions clean).
// Zero global/static threads: all std::thread workers are strictly stack-scoped to each batch call
// so Windows DllMain loader-lock deadlocks are structurally impossible.

// Exact match to RngUtils.stable_hash() (src/core/random/rng_utils.gd:125-129): 32-bit FNV-1a over UTF-8 bytes.
inline uint32_t fnv1a_32(const char *data, size_t len) {
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < len; i++) {
		h = (h ^ static_cast<uint32_t>(static_cast<uint8_t>(data[i]))) * 16777619u;
	}
	return h;
}

// Exact match to RatingService.panel_core() probe base seed: "rankp:<game_seed>:<season>:<fid>:<realm>:<k>".
inline int64_t panel_probe_base_seed(int64_t game_seed, int64_t season, const std::string &fid, int realm, int k) {
	std::string key;
	key.reserve(48 + fid.size());
	key += "rankp:";
	key += std::to_string(game_seed);
	key += ':';
	key += std::to_string(season);
	key += ':';
	key += fid;
	key += ':';
	key += std::to_string(realm);
	key += ':';
	key += std::to_string(k);
	return static_cast<int64_t>(fnv1a_32(key.data(), key.size()));
}

// Exact match to FightResult.win_code() + RatingService.fight_score().
inline double fight_score_from_result(const Result &res, bool as_a) {
	if (res.timed_out || res.ending == 2) {
		return 0.5;
	}
	if (res.winner == 0) {
		return as_a ? 1.0 : 0.0;
	}
	if (res.winner == 1) {
		return as_a ? 0.0 : 1.0;
	}
	return 0.5;
}

// Mirror duel output matching MarketAuctions.run_mirror_duel() in un-swapped (A, B) coordinates.
// win_code: 0 = "A", 1 = "B", 2 = "D", 255 = skipped/cancelled.
struct MirrorOut {
	uint8_t win_code = 255;
	double a_hp_frac = 0.0;
	double b_hp_frac = 0.0;
};

inline MirrorOut mirror_from_fight(const Fight &f, const Result &res, bool swap_sides) {
	MirrorOut out;
	const Side &end_a = swap_sides ? f.b : f.a;
	const Side &end_b = swap_sides ? f.a : f.b;
	out.win_code = 2; // "D"
	if (swap_sides) {
		if (res.winner == 0) {
			out.win_code = 1; // "B"
		} else if (res.winner == 1) {
			out.win_code = 0; // "A"
		}
	} else {
		if (res.winner == 1) {
			out.win_code = 1; // "B"
		} else if (res.winner == 0) {
			out.win_code = 0; // "A"
		}
	}
	auto clamp01 = [](double v) -> double {
		return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
	};
	out.a_hp_frac = clamp01(end_a.hp / fmax_(1.0, end_a.hp_max));
	out.b_hp_frac = clamp01(end_b.hp / fmax_(1.0, end_b.hp_max));
	return out;
}

// Exact match to RatingLadder.rung_profile() scaling (src/gameplay/combat/ranking/rating_ladder.gd:90-96).
inline Profile scale_profile_rung(const Profile &base, double g) {
	Profile out = base;
	out.stage_mult *= g;
	out.n_body *= g;
	out.n_qi *= g;
	out.block /= g;
	out.body_block /= g;
	return out;
}

// Immutable pre-scaled ladder rungs for all realms (safe to read concurrently from worker threads).
struct LadderData {
	int k_min = 0;
	int k_max = 0;
	int rung_div = 1;
	std::vector<std::vector<double>> ladders;  // [realm][k - k_min]
	std::vector<std::vector<Profile>> rungs;   // [realm][k - k_min]

	int realm_count() const {
		return static_cast<int>(ladders.size());
	}

	const Profile &rung_profile(int realm, int k) const {
		return at_checked(at_checked(rungs, static_cast<size_t>(realm)), static_cast<size_t>(k - k_min));
	}

	const std::vector<double> &ladder_row(int realm) const {
		return at_checked(ladders, static_cast<size_t>(realm));
	}
};

inline bool build_ladder_data(const std::vector<const Profile *> &typical_profiles,
		const std::vector<std::vector<double>> &ladders, int k_min, int k_max, int rung_div, LadderData &out,
		std::string &err) {
	if (k_min > k_max) {
		err = "k_min must be <= k_max";
		return false;
	}
	if (rung_div <= 0) {
		err = "rung_div must be >= 1";
		return false;
	}
	if (typical_profiles.empty() || typical_profiles.size() != ladders.size()) {
		err = "typical_profiles and ladders must be non-empty and have matching realm count";
		return false;
	}
	const size_t n_rungs = static_cast<size_t>(k_max - k_min + 1);
	for (size_t r = 0; r < ladders.size(); r++) {
		if (typical_profiles[r] == nullptr) {
			err = "null typical profile for realm " + std::to_string(r);
			return false;
		}
		if (ladders[r].size() != n_rungs) {
			err = "ladder row size mismatch for realm " + std::to_string(r);
			return false;
		}
	}

	out.k_min = k_min;
	out.k_max = k_max;
	out.rung_div = rung_div;
	out.ladders = ladders;
	out.rungs.clear();
	out.rungs.resize(typical_profiles.size());
	const double denom = 2.0 * static_cast<double>(rung_div);
	for (size_t r = 0; r < typical_profiles.size(); r++) {
		out.rungs[r].reserve(n_rungs);
		const Profile &base = *typical_profiles[r];
		for (int k = k_min; k <= k_max; k++) {
			const double g = std::pow(2.0, static_cast<double>(k) / denom);
			out.rungs[r].push_back(scale_profile_rung(base, g));
		}
	}
	return true;
}

// ------------------------------------------------------------ PanelSearch exact C++17 port
inline double expected_score(double ra, double rb) {
	return 1.0 / (1.0 + std::pow(10.0, (rb - ra) / 400.0));
}

struct PanelProbeOut {
	int k = 0;
	int fights = 0;
	double score = 0.0;
};

struct PanelKnobs {
	int warm_step = 16;
	int cold_step = 64;
	int probe_fights = 8;
	int coarse_probe_fights = 4;
	int coarse_bracket = 32;
	double prior_games = 1.0;
};

struct PanelJobIn {
	const Profile *profile = nullptr;
	std::string id;
	int realm = 0;
	bool warm = false;
	int start_k = 0;
	bool coarse = false;
	std::unordered_map<int, int> counts;
};

struct PanelJobOut {
	bool completed = false;
	double base = 0.0;
	int fights = 0;
	std::vector<PanelProbeOut> probes;
	std::unordered_map<int, int> counts;
};

// Exact match to PanelSearch.solve_base() (src/gameplay/combat/ranking/panel_search.gd:25-40).
inline double solve_base(const std::vector<PanelProbeOut> &probes, double start_rating,
		const std::vector<double> &ladder_row, int k_min, double prior) {
	constexpr int BISECT_STEPS = 60;
	double lo = ladder_row.front() - 2000.0;
	double hi = ladder_row.back() + 2000.0;
	double want = prior * 0.5;
	for (const PanelProbeOut &p : probes) {
		want += p.score;
	}
	for (int i = 0; i < BISECT_STEPS; i++) {
		const double mid = (lo + hi) / 2.0;
		double got = prior * expected_score(mid, start_rating);
		for (const PanelProbeOut &p : probes) {
			got += static_cast<double>(p.fights) * expected_score(mid, ladder_row[static_cast<size_t>(p.k - k_min)]);
		}
		if (got < want) {
			lo = mid;
		} else {
			hi = mid;
		}
	}
	return (lo + hi) / 2.0;
}

// Step-by-step state machine matching PanelSearch.walk() (src/gameplay/combat/ranking/panel_search.gd:65-91).
// Shared identically by inline, panel-parallel, and probe-fight-parallel execution paths.
struct PanelWalkState {
	enum Phase { PHASE_INIT = 0, PHASE_STEP = 1, PHASE_BISECT = 2, PHASE_DONE = 3 };

	Phase phase = PHASE_INIT;
	int k_min = 0;
	int k_max = 0;
	int start_k = 0;
	int step = 1;
	int bracket_stop = 1;
	int fights = 1;
	int cur_k = 0;
	bool has_win = false;
	bool has_loss = false;
	int last_win = 0;
	int last_loss = 0;

	void init(int p_k_min, int p_k_max, int p_start_k, int p_step, int p_bracket_stop, int p_fights) {
		phase = PHASE_INIT;
		k_min = p_k_min;
		k_max = p_k_max;
		start_k = p_start_k;
		step = p_step;
		bracket_stop = p_bracket_stop;
		fights = p_fights;
		cur_k = p_start_k;
		has_win = false;
		has_loss = false;
		last_win = 0;
		last_loss = 0;
	}

	bool done() const {
		return phase == PHASE_DONE;
	}

	int clamp_k(int v) const {
		if (v < k_min) {
			return k_min;
		}
		if (v > k_max) {
			return k_max;
		}
		return v;
	}

	void enter_bisect() {
		if (has_win && has_loss && last_loss > last_win && (last_loss - last_win > bracket_stop)) {
			phase = PHASE_BISECT;
			cur_k = static_cast<int>(std::floor(static_cast<double>(last_win + last_loss) / 2.0));
		} else {
			phase = PHASE_DONE;
		}
	}

	void advance(double score) {
		const bool won = score > (static_cast<double>(fights) / 2.0);
		if (phase == PHASE_INIT) {
			if (won) {
				has_win = true;
				last_win = cur_k;
			} else {
				has_loss = true;
				last_loss = cur_k;
			}
			phase = PHASE_STEP;
			const int nk = clamp_k(cur_k + (won ? step : -step));
			if (nk == cur_k) {
				enter_bisect();
			} else {
				cur_k = nk;
			}
			return;
		}
		if (phase == PHASE_STEP) {
			if (won) {
				if (!has_win || cur_k > last_win) {
					has_win = true;
					last_win = cur_k;
				}
			} else {
				if (!has_loss || cur_k < last_loss) {
					has_loss = true;
					last_loss = cur_k;
				}
			}
			if ((has_win && has_loss && last_loss > last_win) || cur_k == k_min || cur_k == k_max) {
				enter_bisect();
				return;
			}
			step *= 2;
			const int nk = clamp_k(cur_k + (won ? step : -step));
			if (nk == cur_k) {
				enter_bisect();
			} else {
				cur_k = nk;
			}
			return;
		}
		if (phase == PHASE_BISECT) {
			if (won) {
				last_win = cur_k;
			} else {
				last_loss = cur_k;
			}
			if (last_loss - last_win > bracket_stop) {
				cur_k = static_cast<int>(std::floor(static_cast<double>(last_win + last_loss) / 2.0));
			} else {
				phase = PHASE_DONE;
			}
		}
	}
};

// Thread count resolution:
// - requested == 1 -> 1 (inline, zero threads spawned)
// - requested <= 0 -> clamp(hardware_concurrency() - 1, 1, 16) (leaves 1 core for UI/main loop)
// - requested > 0  -> clamp(requested, 1, 32)
inline int resolve_thread_budget(int requested) {
	if (requested == 1) {
		return 1;
	}
	if (requested <= 0) {
		const unsigned int hw = std::thread::hardware_concurrency();
		const int def_n = (hw > 1u) ? static_cast<int>(hw) - 1 : 1;
		return std::max(1, std::min(16, def_n));
	}
	return std::max(1, std::min(32, requested));
}

// ------------------------------------------------------------ Batch runners

inline void run_pairs_batch(const Constants &k, const std::vector<const Profile *> &profiles, const int32_t *a_idx,
		const int32_t *b_idx, const int64_t *seeds, const uint8_t *as_a, size_t n, int threads,
		const std::atomic<bool> *cancel_flag, std::vector<double> &out_scores) {
	out_scores.assign(n, -1.0);
	if (n == 0) {
		return;
	}
	if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_acquire)) {
		return;
	}
	const int budget = resolve_thread_budget(threads);
	const int n_threads = static_cast<int>(std::min<size_t>(static_cast<size_t>(budget), n));

	if (n_threads <= 1) {
		Fight f(k);
		FightOptions opt;
		for (size_t i = 0; i < n; i++) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				break;
			}
			const bool side_a = (as_a[i] != 0);
			const Profile &pa = side_a ? *profiles[static_cast<size_t>(a_idx[i])] : *profiles[static_cast<size_t>(b_idx[i])];
			const Profile &pb = side_a ? *profiles[static_cast<size_t>(b_idx[i])] : *profiles[static_cast<size_t>(a_idx[i])];
			f.init(pa, pb, seeds[i], opt);
			const Result res = f.run();
			out_scores[i] = fight_score_from_result(res, side_a);
		}
		return;
	}

	constexpr size_t CHUNK = 4;
	std::atomic<size_t> cursor{ 0 };
	auto worker_fn = [&]() {
		Fight f(k);
		FightOptions opt;
		while (true) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				return;
			}
			const size_t start = cursor.fetch_add(CHUNK, std::memory_order_relaxed);
			if (start >= n) {
				return;
			}
			const size_t end = std::min(n, start + CHUNK);
			for (size_t i = start; i < end; i++) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					return;
				}
				const bool side_a = (as_a[i] != 0);
				const Profile &pa = side_a ? *profiles[static_cast<size_t>(a_idx[i])]
										   : *profiles[static_cast<size_t>(b_idx[i])];
				const Profile &pb = side_a ? *profiles[static_cast<size_t>(b_idx[i])]
										   : *profiles[static_cast<size_t>(a_idx[i])];
				f.init(pa, pb, seeds[i], opt);
				const Result res = f.run();
				out_scores[i] = fight_score_from_result(res, side_a);
			}
		}
	};

	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(n_threads - 1));
	for (int t = 1; t < n_threads; t++) {
		workers.emplace_back(worker_fn);
	}
	worker_fn();
	for (std::thread &th : workers) {
		th.join();
	}
}

inline void run_mirrors_batch(const Constants &k, const std::vector<const Profile *> &profiles, const int32_t *a_idx,
		const int32_t *b_idx, const int64_t *seeds, const uint8_t *swap_sides, size_t n, int threads,
		const std::atomic<bool> *cancel_flag, std::vector<MirrorOut> &out_mirrors) {
	out_mirrors.assign(n, MirrorOut{});
	if (n == 0) {
		return;
	}
	if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_acquire)) {
		return;
	}
	const int budget = resolve_thread_budget(threads);
	const int n_threads = static_cast<int>(std::min<size_t>(static_cast<size_t>(budget), n));

	if (n_threads <= 1) {
		Fight f(k);
		FightOptions opt;
		for (size_t i = 0; i < n; i++) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				break;
			}
			const bool sw = (swap_sides[i] != 0);
			const Profile &pa = sw ? *profiles[static_cast<size_t>(b_idx[i])] : *profiles[static_cast<size_t>(a_idx[i])];
			const Profile &pb = sw ? *profiles[static_cast<size_t>(a_idx[i])] : *profiles[static_cast<size_t>(b_idx[i])];
			f.init(pa, pb, seeds[i], opt);
			const Result res = f.run();
			out_mirrors[i] = mirror_from_fight(f, res, sw);
		}
		return;
	}

	constexpr size_t CHUNK = 4;
	std::atomic<size_t> cursor{ 0 };
	auto worker_fn = [&]() {
		Fight f(k);
		FightOptions opt;
		while (true) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				return;
			}
			const size_t start = cursor.fetch_add(CHUNK, std::memory_order_relaxed);
			if (start >= n) {
				return;
			}
			const size_t end = std::min(n, start + CHUNK);
			for (size_t i = start; i < end; i++) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					return;
				}
				const bool sw = (swap_sides[i] != 0);
				const Profile &pa = sw ? *profiles[static_cast<size_t>(b_idx[i])]
									   : *profiles[static_cast<size_t>(a_idx[i])];
				const Profile &pb = sw ? *profiles[static_cast<size_t>(a_idx[i])]
									   : *profiles[static_cast<size_t>(b_idx[i])];
				f.init(pa, pb, seeds[i], opt);
				const Result res = f.run();
				out_mirrors[i] = mirror_from_fight(f, res, sw);
			}
		}
	};

	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(n_threads - 1));
	for (int t = 1; t < n_threads; t++) {
		workers.emplace_back(worker_fn);
	}
	worker_fn();
	for (std::thread &th : workers) {
		th.join();
	}
}

namespace detail {

inline void run_single_panel_inline(Fight &f, const FightOptions &opt, const LadderData &ladder, const PanelJobIn &job,
		const PanelKnobs &knobs, int64_t game_seed, int64_t season, const std::atomic<bool> *cancel_flag,
		PanelJobOut &out) {
	const int step0 = job.warm ? knobs.warm_step : knobs.cold_step;
	const int fights = job.coarse ? knobs.coarse_probe_fights : knobs.probe_fights;
	const int stop = job.coarse ? knobs.coarse_bracket : 1;

	PanelWalkState walk;
	walk.init(ladder.k_min, ladder.k_max, job.start_k, step0, stop, fights);

	std::unordered_map<int, int> counts = job.counts;
	std::vector<PanelProbeOut> probes;
	probes.reserve(16);
	int total_fights = 0;

	while (!walk.done()) {
		if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
			out.completed = false;
			return;
		}
		const int rk = walk.cur_k;
		const Profile &rung = ladder.rung_profile(job.realm, rk);
		const int64_t base_seed = panel_probe_base_seed(game_seed, season, job.id, job.realm, rk);
		int &cnt = counts[rk];
		const int idx0 = cnt;
		double s = 0.0;
		for (int i = 0; i < fights; i++) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				out.completed = false;
				return;
			}
			const bool as_a = (i % 2 == 0);
			const Profile &pa = as_a ? *job.profile : rung;
			const Profile &pb = as_a ? rung : *job.profile;
			f.init(pa, pb, base_seed + static_cast<int64_t>(idx0 + i), opt);
			const Result res = f.run();
			s += fight_score_from_result(res, as_a);
		}
		cnt = idx0 + fights;
		probes.push_back(PanelProbeOut{ rk, fights, s });
		total_fights += fights;
		walk.advance(s);
	}

	const std::vector<double> &lad = ladder.ladder_row(job.realm);
	const double start_rating = lad[static_cast<size_t>(job.start_k - ladder.k_min)];
	out.base = solve_base(probes, start_rating, lad, ladder.k_min, knobs.prior_games);
	out.fights = total_fights;
	out.probes = std::move(probes);
	out.counts = std::move(counts);
	out.completed = true;
}

struct ProbeFightTask {
	const Profile *a = nullptr;
	const Profile *b = nullptr;
	int64_t seed = 0;
	bool as_a = true;
	double *out_score = nullptr;
};

// Stack-scoped worker team for lockstep probe-fight parallelization when jobs.size() < n_threads.
// Created on the stack inside run_panels_batch and joined unconditionally in ~ScopedProbeTeam().
struct ScopedProbeTeam {
	const Constants &k;
	const std::atomic<bool> *cancel_flag = nullptr;
	Fight main_fight;
	FightOptions main_opt;

	std::mutex mtx;
	std::condition_variable cv_start;
	std::condition_variable cv_done;
	std::vector<std::thread> workers;

	const ProbeFightTask *tasks = nullptr;
	size_t n_tasks = 0;
	std::atomic<size_t> cursor{ 0 };
	uint64_t generation = 0;
	size_t active_workers = 0;
	bool stop = false;

	ScopedProbeTeam(const Constants &kk, int total_threads, const std::atomic<bool> *cancel)
			: k(kk), cancel_flag(cancel), main_fight(kk) {
		const int bg = std::max(0, total_threads - 1);
		workers.reserve(static_cast<size_t>(bg));
		for (int i = 0; i < bg; i++) {
			workers.emplace_back([this]() { worker_loop(); });
		}
	}

	~ScopedProbeTeam() {
		{
			std::lock_guard<std::mutex> lk(mtx);
			stop = true;
		}
		cv_start.notify_all();
		for (std::thread &th : workers) {
			if (th.joinable()) {
				th.join();
			}
		}
	}

	void run_slice(Fight &f, const FightOptions &opt) {
		while (true) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				return;
			}
			const size_t i = cursor.fetch_add(1, std::memory_order_relaxed);
			if (i >= n_tasks) {
				return;
			}
			const ProbeFightTask &t = tasks[i];
			f.init(*t.a, *t.b, t.seed, opt);
			const Result res = f.run();
			*t.out_score = fight_score_from_result(res, t.as_a);
		}
	}

	void worker_loop() {
		Fight f(k);
		FightOptions opt;
		uint64_t my_gen = 0;
		while (true) {
			{
				std::unique_lock<std::mutex> lk(mtx);
				cv_start.wait(lk, [&]() { return stop || generation != my_gen; });
				if (stop) {
					return;
				}
				my_gen = generation;
			}
			run_slice(f, opt);
			{
				std::lock_guard<std::mutex> lk(mtx);
				if (--active_workers == 0) {
					cv_done.notify_one();
				}
			}
		}
	}

	void dispatch_wave(const std::vector<ProbeFightTask> &wave) {
		if (wave.empty()) {
			return;
		}
		tasks = wave.data();
		n_tasks = wave.size();
		cursor.store(0, std::memory_order_relaxed);
		if (!workers.empty()) {
			{
				std::lock_guard<std::mutex> lk(mtx);
				active_workers = workers.size();
				generation++;
			}
			cv_start.notify_all();
		}
		run_slice(main_fight, main_opt);
		if (!workers.empty()) {
			std::unique_lock<std::mutex> lk(mtx);
			cv_done.wait(lk, [&]() { return active_workers == 0; });
		}
	}
};

} // namespace detail

inline void run_panels_batch(const Constants &k, const LadderData &ladder, const std::vector<PanelJobIn> &jobs,
		const PanelKnobs &knobs, int64_t game_seed, int64_t season, int threads,
		const std::atomic<bool> *cancel_flag, std::vector<PanelJobOut> &out) {
	const size_t n = jobs.size();
	out.assign(n, PanelJobOut{});
	if (n == 0) {
		return;
	}
	if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_acquire)) {
		return;
	}

	const int n_threads = resolve_thread_budget(threads);

	// Case A: inline single-threaded execution (zero threads spawned).
	if (n_threads <= 1) {
		Fight f(k);
		FightOptions opt;
		for (size_t i = 0; i < n; i++) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				break;
			}
			detail::run_single_panel_inline(f, opt, ladder, jobs[i], knobs, game_seed, season, cancel_flag, out[i]);
		}
		return;
	}

	// Case B: panel-level atomic work-stealing when there are at least n_threads panels.
	if (n >= static_cast<size_t>(n_threads)) {
		std::atomic<size_t> cursor{ 0 };
		auto worker_fn = [&]() {
			Fight f(k);
			FightOptions opt;
			while (true) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					return;
				}
				const size_t idx = cursor.fetch_add(1, std::memory_order_relaxed);
				if (idx >= n) {
					return;
				}
				detail::run_single_panel_inline(f, opt, ladder, jobs[idx], knobs, game_seed, season, cancel_flag,
						out[idx]);
			}
		};

		std::vector<std::thread> workers;
		workers.reserve(static_cast<size_t>(n_threads - 1));
		for (int t = 1; t < n_threads; t++) {
			workers.emplace_back(worker_fn);
		}
		worker_fn();
		for (std::thread &th : workers) {
			th.join();
		}
		return;
	}

	// Case C: jobs.size() < n_threads (e.g. single player panel or tiny tail wave).
	// Run all active panels' current probes in lockstep waves across a stack-scoped worker team,
	// with pre-assigned seeds base_seed + idx0 + i and fixed-order score summation (bit-identical).
	struct ActivePanel {
		PanelWalkState walk;
		std::unordered_map<int, int> counts;
		std::vector<PanelProbeOut> probes;
		int total_fights = 0;
		size_t score_offset = 0;
		int wave_rk = 0;
		int wave_idx0 = 0;
		bool in_wave = false;
	};

	std::vector<ActivePanel> states(n);
	size_t max_wave_fights = 0;
	for (size_t j = 0; j < n; j++) {
		const PanelJobIn &job = jobs[j];
		const int step0 = job.warm ? knobs.warm_step : knobs.cold_step;
		const int fights = job.coarse ? knobs.coarse_probe_fights : knobs.probe_fights;
		const int stop = job.coarse ? knobs.coarse_bracket : 1;
		states[j].walk.init(ladder.k_min, ladder.k_max, job.start_k, step0, stop, fights);
		states[j].counts = job.counts;
		states[j].probes.reserve(16);
		max_wave_fights += static_cast<size_t>(std::max(1, fights));
	}

	const int team_threads = static_cast<int>(std::min<size_t>(static_cast<size_t>(n_threads), max_wave_fights));
	detail::ScopedProbeTeam team(k, team_threads, cancel_flag);

	std::vector<double> wave_scores;
	std::vector<detail::ProbeFightTask> wave_tasks;
	wave_scores.reserve(max_wave_fights);
	wave_tasks.reserve(max_wave_fights);

	while (true) {
		if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
			break;
		}
		wave_scores.clear();
		wave_tasks.clear();
		size_t total_slots = 0;
		for (size_t j = 0; j < n; j++) {
			ActivePanel &ap = states[j];
			if (ap.walk.done()) {
				ap.in_wave = false;
				continue;
			}
			ap.in_wave = true;
			ap.score_offset = total_slots;
			ap.wave_rk = ap.walk.cur_k;
			ap.wave_idx0 = ap.counts[ap.wave_rk];
			total_slots += static_cast<size_t>(ap.walk.fights);
		}
		if (total_slots == 0) {
			break;
		}
		wave_scores.assign(total_slots, 0.0);
		for (size_t j = 0; j < n; j++) {
			ActivePanel &ap = states[j];
			if (!ap.in_wave) {
				continue;
			}
			const PanelJobIn &job = jobs[j];
			const Profile &rung = ladder.rung_profile(job.realm, ap.wave_rk);
			const int64_t base_seed = panel_probe_base_seed(game_seed, season, job.id, job.realm, ap.wave_rk);
			const int fights = ap.walk.fights;
			for (int i = 0; i < fights; i++) {
				const bool as_a = (i % 2 == 0);
				detail::ProbeFightTask task;
				task.a = as_a ? job.profile : &rung;
				task.b = as_a ? &rung : job.profile;
				task.seed = base_seed + static_cast<int64_t>(ap.wave_idx0 + i);
				task.as_a = as_a;
				task.out_score = &wave_scores[ap.score_offset + static_cast<size_t>(i)];
				wave_tasks.push_back(task);
			}
		}

		team.dispatch_wave(wave_tasks);

		if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
			break;
		}

		for (size_t j = 0; j < n; j++) {
			ActivePanel &ap = states[j];
			if (!ap.in_wave) {
				continue;
			}
			const int fights = ap.walk.fights;
			double s = 0.0;
			for (int i = 0; i < fights; i++) {
				s += wave_scores[ap.score_offset + static_cast<size_t>(i)];
			}
			ap.counts[ap.wave_rk] = ap.wave_idx0 + fights;
			ap.probes.push_back(PanelProbeOut{ ap.wave_rk, fights, s });
			ap.total_fights += fights;
			ap.walk.advance(s);
		}
	}

	if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
		return;
	}

	for (size_t j = 0; j < n; j++) {
		ActivePanel &ap = states[j];
		if (!ap.walk.done()) {
			continue;
		}
		const PanelJobIn &job = jobs[j];
		const std::vector<double> &lad = ladder.ladder_row(job.realm);
		const double start_rating = lad[static_cast<size_t>(job.start_k - ladder.k_min)];
		out[j].base = solve_base(ap.probes, start_rating, lad, ladder.k_min, knobs.prior_games);
		out[j].fights = ap.total_fights;
		out[j].probes = std::move(ap.probes);
		out[j].counts = std::move(ap.counts);
		out[j].completed = true;
	}
}

} // namespace fc
