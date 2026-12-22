#pragma once

#include "fight_engine.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <condition_variable>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <utility>
#include <vector>

namespace fc {

// Pure C++17 native rating batch engine (Godot-free, -fno-exceptions clean).
// Supports an optional caller-owned BatchThreadPool (cleanly shut down in uninitialize_fight_core()
// before Windows DllMain) with automatic lock-free fallback to stack-scoped std::thread workers
// whenever the pool is absent or contended by an overlapping batch.

// Cache-line aligned atomic work-stealing cursor (eliminates false sharing across worker threads).
struct alignas(64) AlignedCursor {
	std::atomic<size_t> val{ 0 };
};

// Exact match to RngUtils.stable_hash() (src/core/random/rng_utils.gd:125-129): 32-bit FNV-1a over UTF-8 bytes.
inline uint32_t fnv1a_32(const char *data, size_t len) {
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < len; i++) {
		h = (h ^ static_cast<uint32_t>(static_cast<uint8_t>(data[i]))) * 16777619u;
	}
	return h;
}

inline void fnv1a_32_update(uint32_t &h, const char *data, size_t len) {
	for (size_t i = 0; i < len; i++) {
		h = (h ^ static_cast<uint32_t>(static_cast<uint8_t>(data[i]))) * 16777619u;
	}
}

inline void fnv1a_32_update_i64(uint32_t &h, int64_t v) {
	char buf[24];
	char *p = buf + sizeof(buf);
	const bool neg = v < 0;
	uint64_t uv = neg ? (static_cast<uint64_t>(-(v + 1)) + 1ULL) : static_cast<uint64_t>(v);
	do {
		*--p = static_cast<char>('0' + (uv % 10ULL));
		uv /= 10ULL;
	} while (uv != 0ULL);
	if (neg) {
		*--p = '-';
	}
	fnv1a_32_update(h, p, static_cast<size_t>((buf + sizeof(buf)) - p));
}

// Zero-allocation streaming FNV-1a exact match to RatingService.panel_core() probe base seed:
// "rankp:<game_seed>:<season>:<fid>:<realm>:<k>".
inline int64_t panel_probe_base_seed(int64_t game_seed, int64_t season, const std::string &fid, int realm, int k) {
	uint32_t h = 2166136261u;
	fnv1a_32_update(h, "rankp:", 6);
	fnv1a_32_update_i64(h, game_seed);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, season);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update(h, fid.data(), fid.size());
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, static_cast<int64_t>(realm));
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, static_cast<int64_t>(k));
	return static_cast<int64_t>(h);
}

// Zero-allocation streaming FNV-1a exact match to SeasonBatch.PAIR_KEY:
// "rankf:<game_seed>:<season>:<lo_id>:<hi_id>:<index>".
inline uint32_t pair_seed_prefix(int64_t game_seed, int64_t season) {
	uint32_t h = 2166136261u;
	fnv1a_32_update(h, "rankf:", 6);
	fnv1a_32_update_i64(h, game_seed);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, season);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	return h;
}

inline int64_t pair_seed_from_prefix(uint32_t prefix_h, const char *a_data, size_t a_len,
		const char *b_data, size_t b_len, int32_t index) {
	uint32_t h = prefix_h;
	fnv1a_32_update(h, a_data, a_len);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update(h, b_data, b_len);
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, static_cast<int64_t>(index));
	return static_cast<int64_t>(h);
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
	out.natal_patch.can_patch = false;
	return out;
}

// Immutable pre-scaled ladder rungs for all realms (safe to read concurrently from worker threads).
struct LadderData {
	int k_min = 0;
	int k_max = 0;
	int rung_div = 1;
	std::vector<std::vector<double>> ladders; // [realm][k - k_min]
	std::vector<std::vector<Profile>> rungs;  // [realm][k - k_min]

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

// ------------------------------------------------------------ Persistent Worker Thread Pool

// Reusable worker thread pool retaining per-worker fc::Fight workspaces across batch calls.
// Must be explicitly shut down via shutdown() prior to DLL unload (called in uninitialize_fight_core()).
class BatchThreadPool {
public:
	using WorkFn = void (*)(void *ctx, Fight &f);

	struct Lease {
		BatchThreadPool *pool = nullptr;
		std::unique_lock<std::mutex> lock;

		Lease() = default;
		Lease(BatchThreadPool *p, std::unique_lock<std::mutex> &&lk) : pool(p), lock(std::move(lk)) {}
		Lease(Lease &&other) noexcept : pool(other.pool), lock(std::move(other.lock)) { other.pool = nullptr; }
		Lease &operator=(Lease &&other) noexcept {
			if (this != &other) {
				pool = other.pool;
				lock = std::move(other.lock);
				other.pool = nullptr;
			}
			return *this;
		}
		Lease(const Lease &) = delete;
		Lease &operator=(const Lease &) = delete;

		bool valid() const { return pool != nullptr && lock.owns_lock(); }

		Fight &main_fight(const Constants &k) {
			return ensure_fight(pool->main_fight_, pool->main_k_ptr_, pool->main_k_id_, k);
		}

		void ensure_workers(int bg_workers) {
			pool->ensure_workers_locked(bg_workers);
		}

		template <typename Fn>
		void run_parallel(int total_threads, const Constants &k, Fn &&fn) {
			const int bg = std::max(0, total_threads - 1);
			if (bg > 0) {
				pool->ensure_workers_locked(bg);
			}
			struct Bridge {
				Fn &f;
			};
			Bridge br{ fn };
			auto tramp = [](void *ctx, Fight &fight) {
				static_cast<Bridge *>(ctx)->f(fight);
			};
			pool->dispatch_locked(bg, k, tramp, &br);
		}
	};

	BatchThreadPool() = default;
	~BatchThreadPool() { shutdown(); }
	BatchThreadPool(const BatchThreadPool &) = delete;
	BatchThreadPool &operator=(const BatchThreadPool &) = delete;

	// Non-blocking acquisition: returns an invalid Lease if shut down or busy with another concurrent batch,
	// allowing callers to fall back immediately to stack-scoped workers with zero blocking.
	Lease try_acquire() {
		if (shutdown_flag_.load(std::memory_order_acquire)) {
			return Lease{};
		}
		std::unique_lock<std::mutex> lk(dispatch_mtx_, std::try_to_lock);
		if (!lk.owns_lock() || shutdown_flag_.load(std::memory_order_acquire)) {
			return Lease{};
		}
		return Lease(this, std::move(lk));
	}

	void shutdown() {
		shutdown_flag_.store(true, std::memory_order_release);
		std::lock_guard<std::mutex> dlk(dispatch_mtx_);
		{
			std::lock_guard<std::mutex> lk(mtx_);
			stop_ = true;
		}
		cv_start_.notify_all();
		for (auto &w : workers_) {
			if (w && w->th.joinable()) {
				w->th.join();
			}
		}
		workers_.clear();
		main_fight_.reset();
		main_k_ptr_ = nullptr;
		main_k_id_ = 0;
	}

private:
	struct WorkerSlot {
		std::thread th;
		std::unique_ptr<Fight> fight;
		const Constants *k_ptr = nullptr;
		uint64_t k_id = 0;
	};

	static Fight &ensure_fight(std::unique_ptr<Fight> &slot, const Constants *&k_ptr, uint64_t &k_id,
			const Constants &k) {
		if (!slot || k_ptr != &k || k_id != k.instance_id) {
			slot = std::make_unique<Fight>(k);
			k_ptr = &k;
			k_id = k.instance_id;
		}
		return *slot;
	}

	void ensure_workers_locked(int bg_workers) {
		const int capped = std::min(31, std::max(0, bg_workers));
		if (static_cast<int>(workers_.size()) >= capped) {
			return;
		}
		uint64_t init_gen = 0;
		{
			std::lock_guard<std::mutex> lk(mtx_);
			init_gen = generation_;
		}
		while (static_cast<int>(workers_.size()) < capped) {
			const int idx = static_cast<int>(workers_.size());
			auto slot = std::make_unique<WorkerSlot>();
			WorkerSlot *raw = slot.get();
			raw->th = std::thread([this, raw, idx, init_gen]() { worker_loop(raw, idx, init_gen); });
			workers_.push_back(std::move(slot));
		}
	}

	void worker_loop(WorkerSlot *slot, int idx, uint64_t my_gen) {
		while (true) {
			WorkFn fn = nullptr;
			void *ctx = nullptr;
			const Constants *kk = nullptr;
			{
				std::unique_lock<std::mutex> lk(mtx_);
				cv_start_.wait(lk, [&]() { return stop_ || (generation_ != my_gen && idx < active_count_); });
				if (stop_) {
					return;
				}
				my_gen = generation_;
				fn = cur_fn_;
				ctx = cur_ctx_;
				kk = cur_k_;
			}
			Fight &f = ensure_fight(slot->fight, slot->k_ptr, slot->k_id, *kk);
			fn(ctx, f);
			{
				std::lock_guard<std::mutex> lk(mtx_);
				if (--remaining_workers_ == 0) {
					cv_done_.notify_one();
				}
			}
		}
	}

	void dispatch_locked(int bg_workers, const Constants &k, WorkFn fn, void *ctx) {
		const int actual_bg = std::min(bg_workers, static_cast<int>(workers_.size()));
		if (actual_bg > 0) {
			{
				std::lock_guard<std::mutex> lk(mtx_);
				cur_fn_ = fn;
				cur_ctx_ = ctx;
				cur_k_ = &k;
				active_count_ = actual_bg;
				remaining_workers_ = actual_bg;
				generation_++;
			}
			cv_start_.notify_all();
		}
		Fight &mf = ensure_fight(main_fight_, main_k_ptr_, main_k_id_, k);
		fn(ctx, mf);
		if (actual_bg > 0) {
			std::unique_lock<std::mutex> lk(mtx_);
			cv_done_.wait(lk, [&]() { return remaining_workers_ == 0; });
			active_count_ = 0;
			cur_fn_ = nullptr;
			cur_ctx_ = nullptr;
			cur_k_ = nullptr;
		}
	}

	std::mutex dispatch_mtx_;
	std::mutex mtx_;
	std::condition_variable cv_start_;
	std::condition_variable cv_done_;
	std::vector<std::unique_ptr<WorkerSlot>> workers_;
	std::unique_ptr<Fight> main_fight_;
	const Constants *main_k_ptr_ = nullptr;
	uint64_t main_k_id_ = 0;
	WorkFn cur_fn_ = nullptr;
	void *cur_ctx_ = nullptr;
	const Constants *cur_k_ = nullptr;
	int active_count_ = 0;
	int remaining_workers_ = 0;
	uint64_t generation_ = 0;
	bool stop_ = false;
	std::atomic<bool> shutdown_flag_{ false };
};

// ------------------------------------------------------------ Persistent Native FighterRegistry

// Thread-safe LRU-capped registry of immutable fc::Profile instances keyed by (world_id, key_hash),
// addressed via compact generation-checked int32 handles so GDScript avoids re-marshaling cached fighters.
class FighterRegistry {
public:
	static constexpr size_t DEFAULT_CAP = 16384;
	static constexpr uint32_t SLOT_BITS = 14;
	static constexpr uint32_t SLOT_MASK = (1u << SLOT_BITS) - 1u;
	static constexpr uint32_t MAX_SLOTS = 1u << SLOT_BITS;
	static constexpr uint32_t GEN_MASK = 0xFFFFu;

	explicit FighterRegistry(size_t cap = DEFAULT_CAP)
			: cap_(std::max<size_t>(1, std::min<size_t>(cap, MAX_SLOTS))) {}

	// Inserts or updates (world_id, key_hash). If prof == nullptr, performs a probe-only lookup (0 if absent).
	int32_t upsert(int64_t world_id, uint64_t key_hash, std::shared_ptr<const Profile> prof) {
		std::lock_guard<std::mutex> lk(mtx_);
		const RegKey rk{ world_id, key_hash };
		auto it = key_to_slot_.find(rk);
		if (it != key_to_slot_.end()) {
			const uint32_t idx = it->second;
			Slot &s = slots_[idx];
			if (prof) {
				s.profile = std::move(prof);
			}
			touch_lru_locked(static_cast<int32_t>(idx));
			return make_handle(idx, s.gen);
		}
		if (!prof) {
			return 0;
		}
		uint32_t idx = 0;
		if (!free_slots_.empty()) {
			idx = free_slots_.back();
			free_slots_.pop_back();
		} else if (slots_.size() < cap_) {
			idx = static_cast<uint32_t>(slots_.size());
			slots_.push_back(Slot{});
		} else {
			idx = static_cast<uint32_t>(evict_lru_locked());
		}
		Slot &s = slots_[idx];
		s.occupied = true;
		s.world_id = world_id;
		s.key_hash = key_hash;
		s.profile = std::move(prof);
		key_to_slot_.emplace(rk, idx);
		link_head_locked(static_cast<int32_t>(idx));
		live_count_++;
		return make_handle(idx, s.gen);
	}

	// Resolves a single handle (returns empty shared_ptr on miss/eviction).
	std::shared_ptr<const Profile> resolve(int32_t handle) {
		std::lock_guard<std::mutex> lk(mtx_);
		Slot *s = lookup_slot_locked(handle);
		if (s == nullptr) {
			return {};
		}
		touch_lru_locked(static_cast<int32_t>(handle & SLOT_MASK));
		return s->profile;
	}

	// Resolves n handles under a single lock acquisition, deduplicating into keep_alive/ptrs and local_idx.
	bool resolve_batch(const int32_t *handles, size_t n, std::vector<std::shared_ptr<const Profile>> &keep_alive,
			std::vector<const Profile *> &ptrs, std::vector<int32_t> &local_idx) {
		keep_alive.clear();
		ptrs.clear();
		local_idx.resize(n);
		if (n == 0) {
			return true;
		}
		std::lock_guard<std::mutex> lk(mtx_);
		std::unordered_map<int32_t, int32_t> seen;
		seen.reserve(std::min<size_t>(n, 256));
		for (size_t i = 0; i < n; i++) {
			const int32_t h = handles[i];
			auto it = seen.find(h);
			if (it != seen.end()) {
				local_idx[i] = it->second;
				continue;
			}
			Slot *s = lookup_slot_locked(h);
			if (s == nullptr) {
				keep_alive.clear();
				ptrs.clear();
				local_idx.clear();
				return false;
			}
			touch_lru_locked(static_cast<int32_t>(h & SLOT_MASK));
			const int32_t li = static_cast<int32_t>(ptrs.size());
			seen.emplace(h, li);
			keep_alive.push_back(s->profile);
			ptrs.push_back(s->profile.get());
			local_idx[i] = li;
		}
		return true;
	}

	// Resolves n (a_handle, b_handle) pairs under a single lock acquisition.
	bool resolve_pair_batch(const int32_t *a_handles, const int32_t *b_handles, size_t n,
			std::vector<std::shared_ptr<const Profile>> &keep_alive, std::vector<const Profile *> &ptrs,
			std::vector<int32_t> &a_idx, std::vector<int32_t> &b_idx) {
		keep_alive.clear();
		ptrs.clear();
		a_idx.resize(n);
		b_idx.resize(n);
		if (n == 0) {
			return true;
		}
		std::lock_guard<std::mutex> lk(mtx_);
		std::unordered_map<int32_t, int32_t> seen;
		seen.reserve(std::min<size_t>(n * 2, 1024));
		auto resolve_one = [&](int32_t h, int32_t &out_li) -> bool {
			auto it = seen.find(h);
			if (it != seen.end()) {
				out_li = it->second;
				return true;
			}
			Slot *s = lookup_slot_locked(h);
			if (s == nullptr) {
				return false;
			}
			touch_lru_locked(static_cast<int32_t>(h & SLOT_MASK));
			const int32_t li = static_cast<int32_t>(ptrs.size());
			seen.emplace(h, li);
			keep_alive.push_back(s->profile);
			ptrs.push_back(s->profile.get());
			out_li = li;
			return true;
		};
		for (size_t i = 0; i < n; i++) {
			if (!resolve_one(a_handles[i], a_idx[i]) || !resolve_one(b_handles[i], b_idx[i])) {
				keep_alive.clear();
				ptrs.clear();
				a_idx.clear();
				b_idx.clear();
				return false;
			}
		}
		return true;
	}

	// Clears entries for world_id (or all worlds when world_id < 0). Returns count removed.
	int32_t clear_world(int64_t world_id) {
		std::lock_guard<std::mutex> lk(mtx_);
		int32_t removed = 0;
		if (world_id < 0) {
			removed = static_cast<int32_t>(live_count_);
			for (uint32_t i = 0; i < slots_.size(); i++) {
				Slot &s = slots_[i];
				if (s.occupied) {
					s.occupied = false;
					s.profile.reset();
					s.gen = next_gen(s.gen);
					s.lru_prev = -1;
					s.lru_next = -1;
					free_slots_.push_back(i);
				}
			}
			key_to_slot_.clear();
			lru_head_ = -1;
			lru_tail_ = -1;
			live_count_ = 0;
			return removed;
		}
		for (uint32_t i = 0; i < slots_.size(); i++) {
			Slot &s = slots_[i];
			if (s.occupied && s.world_id == world_id) {
				release_slot_locked(i);
				removed++;
			}
		}
		return removed;
	}

	size_t size() const {
		std::lock_guard<std::mutex> lk(mtx_);
		return live_count_;
	}

	size_t capacity() const { return cap_; }

private:
	struct RegKey {
		int64_t world_id = 0;
		uint64_t key_hash = 0;
		bool operator==(const RegKey &o) const { return world_id == o.world_id && key_hash == o.key_hash; }
	};

	struct RegKeyHash {
		size_t operator()(const RegKey &k) const noexcept {
			uint64_t x = static_cast<uint64_t>(k.world_id) * 0x9E3779B97F4A7C15ULL;
			x ^= k.key_hash + 0x9E3779B97F4A7C15ULL + (x << 6) + (x >> 2);
			return static_cast<size_t>(x);
		}
	};

	struct Slot {
		uint32_t gen = 1;
		bool occupied = false;
		int64_t world_id = 0;
		uint64_t key_hash = 0;
		int32_t lru_prev = -1;
		int32_t lru_next = -1;
		std::shared_ptr<const Profile> profile;
	};

	static uint32_t next_gen(uint32_t g) {
		uint32_t ng = (g + 1u) & GEN_MASK;
		return ng == 0u ? 1u : ng;
	}

	static int32_t make_handle(uint32_t idx, uint32_t gen) {
		return static_cast<int32_t>((gen << SLOT_BITS) | (idx & SLOT_MASK));
	}

	Slot *lookup_slot_locked(int32_t handle) {
		if (handle <= 0) {
			return nullptr;
		}
		const uint32_t u = static_cast<uint32_t>(handle);
		const uint32_t idx = u & SLOT_MASK;
		const uint32_t gen = (u >> SLOT_BITS) & GEN_MASK;
		if (gen == 0u || idx >= slots_.size()) {
			return nullptr;
		}
		Slot &s = slots_[idx];
		if (!s.occupied || s.gen != gen || !s.profile) {
			return nullptr;
		}
		return &s;
	}

	void unlink_lru_locked(int32_t idx) {
		Slot &s = slots_[static_cast<size_t>(idx)];
		if (s.lru_prev >= 0) {
			slots_[static_cast<size_t>(s.lru_prev)].lru_next = s.lru_next;
		} else if (lru_head_ == idx) {
			lru_head_ = s.lru_next;
		}
		if (s.lru_next >= 0) {
			slots_[static_cast<size_t>(s.lru_next)].lru_prev = s.lru_prev;
		} else if (lru_tail_ == idx) {
			lru_tail_ = s.lru_prev;
		}
		s.lru_prev = -1;
		s.lru_next = -1;
	}

	void link_head_locked(int32_t idx) {
		Slot &s = slots_[static_cast<size_t>(idx)];
		s.lru_prev = -1;
		s.lru_next = lru_head_;
		if (lru_head_ >= 0) {
			slots_[static_cast<size_t>(lru_head_)].lru_prev = idx;
		} else {
			lru_tail_ = idx;
		}
		lru_head_ = idx;
	}

	void touch_lru_locked(int32_t idx) {
		if (lru_head_ == idx) {
			return;
		}
		unlink_lru_locked(idx);
		link_head_locked(idx);
	}

	void release_slot_locked(uint32_t idx) {
		Slot &s = slots_[idx];
		if (!s.occupied) {
			return;
		}
		unlink_lru_locked(static_cast<int32_t>(idx));
		key_to_slot_.erase(RegKey{ s.world_id, s.key_hash });
		s.occupied = false;
		s.profile.reset();
		s.gen = next_gen(s.gen);
		free_slots_.push_back(idx);
		live_count_--;
	}

	int32_t evict_lru_locked() {
		const int32_t victim = lru_tail_;
		unlink_lru_locked(victim);
		Slot &s = slots_[static_cast<size_t>(victim)];
		key_to_slot_.erase(RegKey{ s.world_id, s.key_hash });
		s.occupied = false;
		s.profile.reset();
		s.gen = next_gen(s.gen);
		live_count_--;
		return victim;
	}

	size_t cap_ = DEFAULT_CAP;
	mutable std::mutex mtx_;
	std::vector<Slot> slots_;
	std::vector<uint32_t> free_slots_;
	std::unordered_map<RegKey, uint32_t, RegKeyHash> key_to_slot_;
	int32_t lru_head_ = -1;
	int32_t lru_tail_ = -1;
	size_t live_count_ = 0;
};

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

// Flat vector of (rung_k, fight_count) pairs replacing per-panel std::unordered_map<int, int>
// (typically 5-14 rungs per panel: zero hash-node heap allocations, preserves arbitrary preseeded keys).
using RungCountList = std::vector<std::pair<int, int>>;

inline int &rung_count_ref(RungCountList &counts, int rk) {
	for (auto &kv : counts) {
		if (kv.first == rk) {
			return kv.second;
		}
	}
	counts.emplace_back(rk, 0);
	return counts.back().second;
}

struct PanelJobIn {
	const Profile *profile = nullptr;
	std::string id;
	int realm = 0;
	bool warm = false;
	int start_k = 0;
	bool coarse = false;
	RungCountList counts;
};

struct PanelJobOut {
	bool completed = false;
	double base = 0.0;
	int fights = 0;
	std::vector<PanelProbeOut> probes;
	RungCountList counts;
};

// Exact match to PanelSearch.solve_base() (src/gameplay/combat/ranking/panel_search.gd:25-40).
// Note on majority early-exit: solve_base() uses EVERY probe's exact (fights, score) in the MLE equation
// (sum n_p E(R*, L_kp) + prior E(R*, start) = sum S_p + prior / 2), so every probe in PanelSearch.search()
// must run all `fights` to preserve 100% mathematically identical base ratings, probes, fights, and counts.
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
		const std::atomic<bool> *cancel_flag, std::vector<double> &out_scores, BatchThreadPool *pool = nullptr) {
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
		auto run_1t = [&](Fight &f) {
			FightOptions opt;
			for (size_t i = 0; i < n; i++) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					break;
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
		};
		BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
		if (lease.valid()) {
			run_1t(lease.main_fight(k));
		} else {
			Fight f(k);
			run_1t(f);
		}
		return;
	}

	constexpr size_t CHUNK = 8;
	AlignedCursor cursor;
	auto worker_body = [&](Fight &f) {
		FightOptions opt;
		while (true) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				return;
			}
			const size_t start = cursor.val.fetch_add(CHUNK, std::memory_order_relaxed);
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

	BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
	if (lease.valid()) {
		lease.run_parallel(n_threads, k, worker_body);
		return;
	}

	auto thread_entry = [&]() {
		Fight f(k);
		worker_body(f);
	};
	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(n_threads - 1));
	for (int t = 1; t < n_threads; t++) {
		workers.emplace_back(thread_entry);
	}
	thread_entry();
	for (std::thread &th : workers) {
		th.join();
	}
}

inline void run_mirrors_batch(const Constants &k, const std::vector<const Profile *> &profiles, const int32_t *a_idx,
		const int32_t *b_idx, const int64_t *seeds, const uint8_t *swap_sides, size_t n, int threads,
		const std::atomic<bool> *cancel_flag, std::vector<MirrorOut> &out_mirrors, BatchThreadPool *pool = nullptr) {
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
		auto run_1t = [&](Fight &f) {
			FightOptions opt;
			for (size_t i = 0; i < n; i++) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					break;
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
		};
		BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
		if (lease.valid()) {
			run_1t(lease.main_fight(k));
		} else {
			Fight f(k);
			run_1t(f);
		}
		return;
	}

	constexpr size_t CHUNK = 8;
	AlignedCursor cursor;
	auto worker_body = [&](Fight &f) {
		FightOptions opt;
		while (true) {
			if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
				return;
			}
			const size_t start = cursor.val.fetch_add(CHUNK, std::memory_order_relaxed);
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

	BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
	if (lease.valid()) {
		lease.run_parallel(n_threads, k, worker_body);
		return;
	}

	auto thread_entry = [&]() {
		Fight f(k);
		worker_body(f);
	};
	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(n_threads - 1));
	for (int t = 1; t < n_threads; t++) {
		workers.emplace_back(thread_entry);
	}
	thread_entry();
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

	RungCountList counts = job.counts;
	counts.reserve(job.counts.size() + 16);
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
		int &cnt = rung_count_ref(counts, rk);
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

// Stack-scoped fallback worker team for lockstep probe-fight parallelization when pool is absent or contended.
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
	AlignedCursor cursor;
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
			const size_t i = cursor.val.fetch_add(1, std::memory_order_relaxed);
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
		cursor.val.store(0, std::memory_order_relaxed);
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
		const std::atomic<bool> *cancel_flag, std::vector<PanelJobOut> &out, BatchThreadPool *pool = nullptr) {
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
		auto run_1t = [&](Fight &f) {
			FightOptions opt;
			for (size_t i = 0; i < n; i++) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					break;
				}
				detail::run_single_panel_inline(f, opt, ladder, jobs[i], knobs, game_seed, season, cancel_flag, out[i]);
			}
		};
		BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
		if (lease.valid()) {
			run_1t(lease.main_fight(k));
		} else {
			Fight f(k);
			run_1t(f);
		}
		return;
	}

	// Case B: panel-level atomic work-stealing when there are at least n_threads panels.
	if (n >= static_cast<size_t>(n_threads)) {
		AlignedCursor cursor;
		auto worker_body = [&](Fight &f) {
			FightOptions opt;
			while (true) {
				if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
					return;
				}
				const size_t idx = cursor.val.fetch_add(1, std::memory_order_relaxed);
				if (idx >= n) {
					return;
				}
				detail::run_single_panel_inline(f, opt, ladder, jobs[idx], knobs, game_seed, season, cancel_flag,
						out[idx]);
			}
		};

		BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
		if (lease.valid()) {
			lease.run_parallel(n_threads, k, worker_body);
			return;
		}

		auto thread_entry = [&]() {
			Fight f(k);
			worker_body(f);
		};
		std::vector<std::thread> workers;
		workers.reserve(static_cast<size_t>(n_threads - 1));
		for (int t = 1; t < n_threads; t++) {
			workers.emplace_back(thread_entry);
		}
		thread_entry();
		for (std::thread &th : workers) {
			th.join();
		}
		return;
	}

	// Case C: jobs.size() < n_threads (e.g. single player panel or tiny tail wave).
	// Run all active panels' current probes in lockstep waves across the persistent pool (or stack-scoped fallback),
	// with pre-assigned seeds base_seed + idx0 + i and fixed-order score summation (bit-identical).
	struct ActivePanel {
		PanelWalkState walk;
		RungCountList counts;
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
		states[j].counts.reserve(job.counts.size() + 16);
		states[j].probes.reserve(16);
		max_wave_fights += static_cast<size_t>(std::max(1, fights));
	}

	const int team_threads = static_cast<int>(std::min<size_t>(static_cast<size_t>(n_threads), max_wave_fights));
	BatchThreadPool::Lease lease = (pool != nullptr) ? pool->try_acquire() : BatchThreadPool::Lease{};
	std::unique_ptr<detail::ScopedProbeTeam> fallback_team;
	if (lease.valid()) {
		lease.ensure_workers(team_threads - 1);
	} else {
		fallback_team = std::make_unique<detail::ScopedProbeTeam>(k, team_threads, cancel_flag);
	}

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
			ap.wave_idx0 = rung_count_ref(ap.counts, ap.wave_rk);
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

		if (lease.valid()) {
			AlignedCursor wave_cursor;
			const size_t n_wave = wave_tasks.size();
			const detail::ProbeFightTask *wptr = wave_tasks.data();
			const int wave_threads = static_cast<int>(std::min<size_t>(static_cast<size_t>(team_threads), n_wave));
			lease.run_parallel(wave_threads, k, [&](Fight &f) {
				FightOptions opt;
				while (true) {
					if (cancel_flag != nullptr && cancel_flag->load(std::memory_order_relaxed)) {
						return;
					}
					const size_t i = wave_cursor.val.fetch_add(1, std::memory_order_relaxed);
					if (i >= n_wave) {
						return;
					}
					const detail::ProbeFightTask &t = wptr[i];
					f.init(*t.a, *t.b, t.seed, opt);
					const Result res = f.run();
					*t.out_score = fight_score_from_result(res, t.as_a);
				}
			});
		} else {
			fallback_team->dispatch_wave(wave_tasks);
		}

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
			rung_count_ref(ap.counts, ap.wave_rk) = ap.wave_idx0 + fights;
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
