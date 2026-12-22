// Isolated `fight_core` runner TU.
// COMPILE FLAGS: `-I../fight_core/src -I../fight_core/c_api` ONLY (NEVER `-I../world_core/src`, isolating `pcg32.hpp`).
// ZERO `godot-cpp` dependencies.

#include "sim_types.hpp"

#include "build_compiler.hpp"
#include "mini_json.hpp"
#include "pack_common.hpp"
#include "rating_batch.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <limits>
#include <memory>
#include <string>
#include <vector>

namespace simcli {

struct FightSharedData {
	int64_t game_seed = 11;
	int64_t season = 0;
	fc::Constants k;
	fc::build::LibraryData lib;
	fc::LadderData ladder;
	fc::PanelKnobs knobs;

	std::vector<fc::Profile> cast_profiles;
	std::vector<const fc::Profile *> cast_ptrs;
	std::vector<std::string> cast_ids;
	std::vector<int32_t> cast_realms;

	// Season-0 golden & stride pair jobs
	std::vector<int32_t> pair_a;
	std::vector<int32_t> pair_b;
	std::vector<int64_t> pair_seeds;
	std::vector<uint8_t> pair_as_a;

	// Season-0 golden & stride mirror jobs
	std::vector<int32_t> mir_a;
	std::vector<int32_t> mir_b;
	std::vector<int64_t> mir_seeds;
	std::vector<uint8_t> mir_swap;

	// Season-0 golden panel jobs (shared across golden and stride runs)
	std::vector<fc::PanelJobIn> panel_jobs;

	// Optional scaled stride workloads (leaving golden pair_*/mir_* untouched for --verify-golden)
	bool use_stride_pairs = false;
	std::vector<int32_t> stride_pair_a;
	std::vector<int32_t> stride_pair_b;
	std::vector<int64_t> stride_pair_seeds;
	std::vector<uint8_t> stride_pair_as_a;

	bool use_stride_mirrors = false;
	std::vector<int32_t> stride_mir_a;
	std::vector<int32_t> stride_mir_b;
	std::vector<int64_t> stride_mir_seeds;
	std::vector<uint8_t> stride_mir_swap;

	// Persistent thread pool used ONLY when running a single-seed multi-threaded batch (`threads > 1`).
	mutable fc::BatchThreadPool pool;

	~FightSharedData() {
		pool.shutdown();
	}
};

void FightSharedDeleter::operator()(FightSharedData *p) const {
	delete p;
}

namespace {

bool read_i64(const fc::json::JsonVal &v, int64_t &out) {
	if (v.type == fc::json::JsonVal::Type::INT) {
		out = v.ival;
		return true;
	}
	if (v.type == fc::json::JsonVal::Type::DOUBLE) {
		if (!std::isfinite(v.dval) || std::floor(v.dval) != v.dval ||
				v.dval < static_cast<double>(std::numeric_limits<int64_t>::min()) ||
				v.dval >= 9223372036854775808.0) {
			return false;
		}
		out = static_cast<int64_t>(v.dval);
		return true;
	}
	return false;
}

bool read_f64(const fc::json::JsonVal &v, double &out) {
	if (v.type == fc::json::JsonVal::Type::DOUBLE) {
		out = v.dval;
		return true;
	}
	if (v.type == fc::json::JsonVal::Type::INT) {
		out = static_cast<double>(v.ival);
		return true;
	}
	return false;
}

bool read_bool(const fc::json::JsonVal &v, bool &out) {
	if (v.type == fc::json::JsonVal::Type::BOOL) {
		out = v.bval;
		return true;
	}
	if (v.type == fc::json::JsonVal::Type::INT) {
		out = v.ival != 0;
		return true;
	}
	return false;
}

bool read_i32_arr(const fc::json::JsonVal *v, std::vector<int32_t> &out) {
	out.clear();
	if (v == nullptr || v->type != fc::json::JsonVal::Type::ARRAY) return false;
	out.reserve(v->arr.size());
	for (const auto &el : v->arr) {
		int64_t iv = 0;
		if (!read_i64(el, iv)) return false;
		if (iv < static_cast<int64_t>(std::numeric_limits<int32_t>::min()) ||
				iv > static_cast<int64_t>(std::numeric_limits<int32_t>::max())) {
			return false;
		}
		out.push_back(static_cast<int32_t>(iv));
	}
	return true;
}

bool read_i64_arr(const fc::json::JsonVal *v, std::vector<int64_t> &out) {
	out.clear();
	if (v == nullptr || v->type != fc::json::JsonVal::Type::ARRAY) return false;
	out.reserve(v->arr.size());
	for (const auto &el : v->arr) {
		int64_t iv = 0;
		if (!read_i64(el, iv)) return false;
		out.push_back(iv);
	}
	return true;
}

bool read_u8_arr(const fc::json::JsonVal *v, std::vector<uint8_t> &out) {
	out.clear();
	if (v == nullptr || v->type != fc::json::JsonVal::Type::ARRAY) return false;
	out.reserve(v->arr.size());
	for (const auto &el : v->arr) {
		bool bv = false;
		int64_t iv = 0;
		if (read_bool(el, bv)) {
			out.push_back(bv ? uint8_t{ 1 } : uint8_t{ 0 });
		} else if (read_i64(el, iv)) {
			out.push_back(iv != 0 ? uint8_t{ 1 } : uint8_t{ 0 });
		} else {
			return false;
		}
	}
	return true;
}

uint64_t hash_pairs_out(const std::vector<double> &scores) {
	return fnv64_vec(FNV64_OFFSET, scores);
}

uint64_t hash_mirrors_out(const std::vector<fc::MirrorOut> &mirrors) {
	uint64_t h = FNV64_OFFSET;
	const uint32_t n = static_cast<uint32_t>(mirrors.size());
	h = fnv64_pod(h, n);
	for (const auto &m : mirrors) {
		h = fnv64_pod(h, m.win_code);
		h = fnv64_pod(h, m.a_hp_frac);
		h = fnv64_pod(h, m.b_hp_frac);
	}
	return h;
}

uint64_t hash_panels_out(const std::vector<fc::PanelJobOut> &panels, int64_t &out_total_fights) {
	uint64_t h = FNV64_OFFSET;
	const uint32_t n = static_cast<uint32_t>(panels.size());
	h = fnv64_pod(h, n);
	out_total_fights = 0;
	for (const auto &po : panels) {
		const uint8_t comp = po.completed ? uint8_t{ 1 } : uint8_t{ 0 };
		const int32_t fights = static_cast<int32_t>(po.fights);
		out_total_fights += static_cast<int64_t>(fights);
		h = fnv64_pod(h, comp);
		h = fnv64_pod(h, po.base);
		h = fnv64_pod(h, fights);
		const uint32_t np = static_cast<uint32_t>(po.probes.size());
		h = fnv64_pod(h, np);
		for (const auto &pr : po.probes) {
			const int32_t pk = static_cast<int32_t>(pr.k);
			const int32_t pf = static_cast<int32_t>(pr.fights);
			h = fnv64_pod(h, pk);
			h = fnv64_pod(h, pf);
			h = fnv64_pod(h, pr.score);
		}
	}
	return h;
}

} // namespace

FightSharedPtr build_fight_shared(const std::string &fight_json, FightBundleMeta &out_meta, std::string &err) {
	out_meta = FightBundleMeta{};
	auto t0 = std::chrono::steady_clock::now();

	fc::json::JsonVal root;
	if (!fc::json::parse_json(fight_json.c_str(), root, err)) {
		err = "fight_json parse failed: " + err;
		return nullptr;
	}
	if (root.type != fc::json::JsonVal::Type::OBJECT) {
		err = "fight_json root must be JSON object";
		return nullptr;
	}

	FightSharedPtr sh(new FightSharedData());
	if (const auto *gs = root.find("game_seed")) read_i64(*gs, sh->game_seed);
	if (const auto *sn = root.find("season")) read_i64(*sn, sh->season);

	// 1. Unpack fc::Constants
	const auto *jk = root.find("constants");
	if (jk == nullptr) {
		err = "fight_json missing 'constants'";
		return nullptr;
	}
	if (!fc::pack::unpack_constants<fc::json::JsonValAdapter>(*jk, sh->k, err)) {
		err = "unpack_constants failed: " + err;
		return nullptr;
	}

	// 2. Unpack fc::build::LibraryData (CombatLibrary)
	const auto *jlib = root.find("library");
	if (jlib == nullptr) {
		err = "fight_json missing 'library'";
		return nullptr;
	}
	if (!fc::build::unpack_library<fc::json::JsonValAdapter>(sh->k, *jlib, sh->lib, err)) {
		err = "unpack_library failed: " + err;
		return nullptr;
	}
	out_meta.n_lib_arts = static_cast<int32_t>(sh->lib.arts.size());
	out_meta.n_lib_items = static_cast<int32_t>(sh->lib.items.size());
	out_meta.n_lib_effects = static_cast<int32_t>(sh->lib.effects.size());

	// 3. Unpack fc::LadderData
	const auto *jlad = root.find("ladder");
	if (jlad == nullptr || jlad->type != fc::json::JsonVal::Type::OBJECT) {
		err = "fight_json missing 'ladder'";
		return nullptr;
	}
	int64_t k_min = -256, k_max = 416, rung_div = 32;
	auto parse_lad_int = [&](const char *key, int64_t &dst) -> bool {
		const auto *v = jlad->find(key);
		if (v == nullptr) return true;
		if (!read_i64(*v, dst) ||
				dst < static_cast<int64_t>(std::numeric_limits<int>::min()) ||
				dst > static_cast<int64_t>(std::numeric_limits<int>::max())) {
			err = std::string("fight_json ladder.") + key + " must be a 32-bit integer";
			return false;
		}
		return true;
	};
	if (!parse_lad_int("k_min", k_min) ||
			!parse_lad_int("k_max", k_max) ||
			!parse_lad_int("rung_div", rung_div)) {
		return nullptr;
	}
	if (k_max < k_min || rung_div <= 0) {
		err = "fight_json ladder requires k_max >= k_min and rung_div > 0";
		return nullptr;
	}

	const auto *jtyps = jlad->find("typical_profiles");
	const auto *jlads = jlad->find("ladders");
	if (jtyps == nullptr || jtyps->type != fc::json::JsonVal::Type::ARRAY ||
			jlads == nullptr || jlads->type != fc::json::JsonVal::Type::ARRAY ||
			jtyps->arr.size() != jlads->arr.size() || jtyps->arr.empty()) {
		err = "fight_json ladder typical_profiles / ladders mismatch";
		return nullptr;
	}
	const size_t n_realms = jtyps->arr.size();
	std::vector<fc::Profile> typ_storage(n_realms);
	std::vector<const fc::Profile *> typ_ptrs(n_realms, nullptr);
	std::vector<std::vector<double>> ladder_rows(n_realms);
	for (size_t r = 0; r < n_realms; ++r) {
		if (!fc::pack::unpack_profile<fc::json::JsonValAdapter>(sh->k, jtyps->arr[r], typ_storage[r], err)) {
			err = "unpack typical profile realm " + std::to_string(r) + " failed: " + err;
			return nullptr;
		}
		typ_ptrs[r] = &typ_storage[r];
		if (jlads->arr[r].type != fc::json::JsonVal::Type::ARRAY) {
			err = "ladder row " + std::to_string(r) + " is not an array";
			return nullptr;
		}
		ladder_rows[r].reserve(jlads->arr[r].arr.size());
		for (const auto &rv : jlads->arr[r].arr) {
			double d = 0.0;
			if (!read_f64(rv, d) || !std::isfinite(d)) {
				err = "non-numeric or non-finite ladder rating";
				return nullptr;
			}
			ladder_rows[r].push_back(d);
		}
	}
	if (!fc::build_ladder_data(
				typ_ptrs, ladder_rows,
				static_cast<int>(k_min), static_cast<int>(k_max), static_cast<int>(rung_div),
				sh->ladder, err)) {
		err = "build_ladder_data failed: " + err;
		return nullptr;
	}
	out_meta.n_realms = static_cast<int32_t>(n_realms);
	out_meta.n_rungs_per_realm = static_cast<int32_t>(k_max - k_min + 1);

	// 4. PanelKnobs (strictly validated: positive integer steps/fights/brackets, finite non-negative prior_games)
	if (const auto *jkn = root.find("knobs"); jkn != nullptr) {
		if (jkn->type != fc::json::JsonVal::Type::OBJECT) {
			err = "fight_json 'knobs' must be a JSON object";
			return nullptr;
		}
		auto parse_pos_int = [&](const char *key, int &dst) -> bool {
			const auto *v = jkn->find(key);
			if (v == nullptr) return true;
			int64_t iv = 0;
			if (!read_i64(*v, iv) || iv < 1 || iv > static_cast<int64_t>(std::numeric_limits<int>::max())) {
				err = std::string("fight_json knobs.") + key + " must be an integer >= 1";
				return false;
			}
			dst = static_cast<int>(iv);
			return true;
		};
		if (!parse_pos_int("warm_step", sh->knobs.warm_step) ||
				!parse_pos_int("cold_step", sh->knobs.cold_step) ||
				!parse_pos_int("probe_fights", sh->knobs.probe_fights) ||
				!parse_pos_int("coarse_probe_fights", sh->knobs.coarse_probe_fights) ||
				!parse_pos_int("coarse_bracket", sh->knobs.coarse_bracket)) {
			return nullptr;
		}
		if (const auto *v = jkn->find("prior_games"); v != nullptr) {
			double dv = 0.0;
			if (!read_f64(*v, dv) || !std::isfinite(dv) || dv < 0.0) {
				err = "fight_json knobs.prior_games must be finite and >= 0.0";
				return nullptr;
			}
			sh->knobs.prior_games = dv;
		}
	}
	if (sh->knobs.warm_step < 1 || sh->knobs.cold_step < 1 ||
			sh->knobs.probe_fights < 1 || sh->knobs.coarse_probe_fights < 1 ||
			sh->knobs.coarse_bracket < 1 ||
			!std::isfinite(sh->knobs.prior_games) || sh->knobs.prior_games < 0.0) {
		err = "fight_json knobs failed bounds validation";
		return nullptr;
	}

	// 5. Compile real Seed-11 cast fighters via fc::build::compile_build_file (or unpack_profile fallback)
	const auto *jcast = root.find("cast_fighters");
	if (jcast == nullptr || jcast->type != fc::json::JsonVal::Type::ARRAY || jcast->arr.empty()) {
		err = "fight_json missing non-empty 'cast_fighters'";
		return nullptr;
	}
	sh->cast_profiles.resize(jcast->arr.size());
	sh->cast_ptrs.resize(jcast->arr.size(), nullptr);
	sh->cast_ids.resize(jcast->arr.size());
	sh->cast_realms.resize(jcast->arr.size(), 0);
	for (size_t i = 0; i < jcast->arr.size(); ++i) {
		const auto &entry = jcast->arr[i];
		if (entry.type != fc::json::JsonVal::Type::OBJECT) {
			err = "cast_fighters[" + std::to_string(i) + "] is not an object";
			return nullptr;
		}
		if (const auto *vid = entry.find("id"); vid && vid->type == fc::json::JsonVal::Type::STRING) {
			sh->cast_ids[i] = vid->sval;
		} else {
			sh->cast_ids[i] = "cast_" + std::to_string(i);
		}
		int64_t rl = 0;
		if (const auto *vrl = entry.find("realm")) read_i64(*vrl, rl);
		sh->cast_realms[i] = static_cast<int32_t>(rl);

		if (const auto *vbf = entry.find("build_file")) {
			if (!fc::build::compile_build_file<fc::json::JsonValAdapter>(sh->k, sh->lib, *vbf, sh->cast_profiles[i], err)) {
				err = "compile_build_file failed for " + sh->cast_ids[i] + ": " + err;
				return nullptr;
			}
		} else if (const auto *vp = entry.find("profile")) {
			if (!fc::pack::unpack_profile<fc::json::JsonValAdapter>(sh->k, *vp, sh->cast_profiles[i], err)) {
				err = "unpack_profile failed for " + sh->cast_ids[i] + ": " + err;
				return nullptr;
			}
		} else {
			err = "cast_fighters[" + std::to_string(i) + "] missing build_file/profile";
			return nullptr;
		}
		sh->cast_ptrs[i] = &sh->cast_profiles[i];
	}
	out_meta.n_cast_profiles = static_cast<int32_t>(sh->cast_profiles.size());
	const int32_t n_cast = out_meta.n_cast_profiles;

	// 6. Pair jobs
	if (const auto *jp = root.find("pair_jobs"); jp != nullptr) {
		if (jp->type != fc::json::JsonVal::Type::OBJECT) {
			err = "fight_json 'pair_jobs' must be a JSON object";
			return nullptr;
		}
		if (!read_i32_arr(jp->find("a_idx"), sh->pair_a) ||
				!read_i32_arr(jp->find("b_idx"), sh->pair_b) ||
				!read_i64_arr(jp->find("seeds"), sh->pair_seeds) ||
				!read_u8_arr(jp->find("as_a"), sh->pair_as_a)) {
			err = "invalid pair_jobs arrays";
			return nullptr;
		}
		if (sh->pair_a.size() != sh->pair_b.size() || sh->pair_a.size() != sh->pair_seeds.size() ||
				sh->pair_a.size() != sh->pair_as_a.size()) {
			err = "pair_jobs length mismatch";
			return nullptr;
		}
		for (size_t i = 0; i < sh->pair_a.size(); ++i) {
			if (sh->pair_a[i] < 0 || sh->pair_a[i] >= n_cast || sh->pair_b[i] < 0 || sh->pair_b[i] >= n_cast) {
				err = "pair_jobs fighter index out of bounds";
				return nullptr;
			}
		}
	}
	out_meta.n_pair_jobs = static_cast<int32_t>(sh->pair_a.size());

	// 7. Mirror jobs
	if (const auto *jm = root.find("mirror_jobs"); jm != nullptr) {
		if (jm->type != fc::json::JsonVal::Type::OBJECT) {
			err = "fight_json 'mirror_jobs' must be a JSON object";
			return nullptr;
		}
		if (!read_i32_arr(jm->find("a_idx"), sh->mir_a) ||
				!read_i32_arr(jm->find("b_idx"), sh->mir_b) ||
				!read_i64_arr(jm->find("seeds"), sh->mir_seeds) ||
				!read_u8_arr(jm->find("swap_sides"), sh->mir_swap)) {
			err = "invalid mirror_jobs arrays";
			return nullptr;
		}
		if (sh->mir_a.size() != sh->mir_b.size() || sh->mir_a.size() != sh->mir_seeds.size() ||
				sh->mir_a.size() != sh->mir_swap.size()) {
			err = "mirror_jobs length mismatch";
			return nullptr;
		}
		for (size_t i = 0; i < sh->mir_a.size(); ++i) {
			if (sh->mir_a[i] < 0 || sh->mir_a[i] >= n_cast || sh->mir_b[i] < 0 || sh->mir_b[i] >= n_cast) {
				err = "mirror_jobs fighter index out of bounds";
				return nullptr;
			}
		}
	}
	out_meta.n_mirror_jobs = static_cast<int32_t>(sh->mir_a.size());

	// 8. Panel jobs
	if (const auto *jpan = root.find("panel_jobs"); jpan != nullptr) {
		if (jpan->type != fc::json::JsonVal::Type::ARRAY) {
			err = "fight_json 'panel_jobs' must be a JSON array";
			return nullptr;
		}
		const int64_t n_ladder_realms = static_cast<int64_t>(sh->ladder.realm_count());
		const int64_t lad_k_min = static_cast<int64_t>(sh->ladder.k_min);
		const int64_t lad_k_max = static_cast<int64_t>(sh->ladder.k_max);
		sh->panel_jobs.reserve(jpan->arr.size());
		for (size_t i = 0; i < jpan->arr.size(); ++i) {
			const auto &pj = jpan->arr[i];
			if (pj.type != fc::json::JsonVal::Type::OBJECT) {
				err = "panel_jobs[" + std::to_string(i) + "] is not an object";
				return nullptr;
			}
			int64_t pidx = -1, realm = -1, start_k = 0;
			bool warm = false, coarse = false;
			if (!pj.find("prof_idx") || !read_i64(*pj.find("prof_idx"), pidx) || pidx < 0 || pidx >= n_cast) {
				err = "panel_jobs[" + std::to_string(i) + "] invalid prof_idx";
				return nullptr;
			}
			const auto *v_realm = pj.find("realm");
			if (v_realm == nullptr || !read_i64(*v_realm, realm) || realm < 0 || realm >= n_ladder_realms) {
				err = "panel_jobs[" + std::to_string(i) + "] realm out of bounds (" + std::to_string(realm) +
						", valid [0, " + std::to_string(n_ladder_realms) + "))";
				return nullptr;
			}
			if (const auto *v_sk = pj.find("start_k"); v_sk != nullptr && !read_i64(*v_sk, start_k)) {
				err = "panel_jobs[" + std::to_string(i) + "] non-integer start_k";
				return nullptr;
			}
			if (start_k < lad_k_min || start_k > lad_k_max) {
				err = "panel_jobs[" + std::to_string(i) + "] start_k out of bounds (" + std::to_string(start_k) +
						", valid [" + std::to_string(lad_k_min) + ", " + std::to_string(lad_k_max) + "])";
				return nullptr;
			}
			if (const auto *v_w = pj.find("warm"); v_w != nullptr && !read_bool(*v_w, warm)) {
				err = "panel_jobs[" + std::to_string(i) + "] invalid warm flag";
				return nullptr;
			}
			if (const auto *v_c = pj.find("coarse"); v_c != nullptr && !read_bool(*v_c, coarse)) {
				err = "panel_jobs[" + std::to_string(i) + "] invalid coarse flag";
				return nullptr;
			}
			fc::PanelJobIn job;
			job.profile = sh->cast_ptrs[static_cast<size_t>(pidx)];
			if (const auto *vid = pj.find("id"); vid && vid->type == fc::json::JsonVal::Type::STRING) {
				job.id = vid->sval;
			} else {
				job.id = sh->cast_ids[static_cast<size_t>(pidx)];
			}
			job.realm = static_cast<int>(realm);
			job.warm = warm;
			job.start_k = static_cast<int>(start_k);
			job.coarse = coarse;
			sh->panel_jobs.push_back(std::move(job));
		}
	}
	out_meta.n_panel_jobs = static_cast<int32_t>(sh->panel_jobs.size());
	out_meta.n_stride_pair_jobs = out_meta.n_pair_jobs;
	out_meta.n_stride_mirror_jobs = out_meta.n_mirror_jobs;
	out_meta.load_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
	return sh;
}

bool configure_fight_stride_scale(
		FightSharedData &shared,
		const FightStrideConfig &cfg,
		FightBundleMeta &io_meta,
		std::string &err) {
	if (!cfg.override_pairs && !cfg.override_mirrors) {
		return true;
	}
	if (cfg.override_pairs && cfg.pairs < 0) {
		err = "stride pair count must be >= 0";
		return false;
	}
	if (cfg.override_mirrors && cfg.mirrors < 0) {
		err = "stride mirror count must be >= 0";
		return false;
	}
	const int32_t n_cast = static_cast<int32_t>(shared.cast_ptrs.size());
	if ((cfg.override_pairs && cfg.pairs > 0 && n_cast == 0) ||
			(cfg.override_mirrors && cfg.mirrors > 0 && n_cast == 0)) {
		err = "cannot build stride jobs with zero cast profiles";
		return false;
	}

	// Group cast indices by realm in deterministic insertion order so full-scale strides
	// execute realistic same-realm bouts whenever a realm has >= 2 cast fighters.
	std::vector<int32_t> realm_keys;
	std::vector<std::vector<int32_t>> realm_buckets;
	std::vector<size_t> cast_bucket(static_cast<size_t>(n_cast), 0);
	std::vector<size_t> cast_bucket_pos(static_cast<size_t>(n_cast), 0);
	for (int32_t idx = 0; idx < n_cast; ++idx) {
		const int32_t rl = shared.cast_realms[static_cast<size_t>(idx)];
		size_t bi = realm_keys.size();
		for (size_t k = 0; k < realm_keys.size(); ++k) {
			if (realm_keys[k] == rl) {
				bi = k;
				break;
			}
		}
		if (bi == realm_keys.size()) {
			realm_keys.push_back(rl);
			realm_buckets.emplace_back();
		}
		cast_bucket[static_cast<size_t>(idx)] = bi;
		cast_bucket_pos[static_cast<size_t>(idx)] = realm_buckets[bi].size();
		realm_buckets[bi].push_back(idx);
	}

	auto pick_opponent = [&](int32_t ai, int32_t job_i, int32_t step_bias) -> int32_t {
		const auto &bkt = realm_buckets[cast_bucket[static_cast<size_t>(ai)]];
		if (bkt.size() >= 2) {
			const size_t pos_a = cast_bucket_pos[static_cast<size_t>(ai)];
			const size_t span = bkt.size() - 1;
			const size_t off = 1 + ((static_cast<size_t>(job_i / n_cast) + static_cast<size_t>(step_bias)) % span);
			return bkt[(pos_a + off) % bkt.size()];
		}
		if (n_cast > 1) {
			const int32_t span = n_cast - 1;
			const int32_t off = 1 + ((job_i / n_cast + step_bias) % span);
			return (ai + off) % n_cast;
		}
		return 0;
	};

	auto make_job_seed = [&](const char *tag, int32_t ai, int32_t bi, int32_t job_i) -> int64_t {
		uint64_t h = FNV64_OFFSET;
		h = fnv64_bytes(tag, std::strlen(tag), h);
		h = fnv64_pod(h, shared.game_seed);
		h = fnv64_pod(h, shared.season);
		h = fnv64_pod(h, ai);
		h = fnv64_pod(h, bi);
		h = fnv64_pod(h, job_i);
		return static_cast<int64_t>(h & 0x7fffffffULL);
	};

	if (cfg.override_pairs) {
		const size_t n = static_cast<size_t>(cfg.pairs);
		shared.stride_pair_a.resize(n);
		shared.stride_pair_b.resize(n);
		shared.stride_pair_seeds.resize(n);
		shared.stride_pair_as_a.resize(n);
		for (int32_t i = 0; i < cfg.pairs; ++i) {
			const int32_t ai = i % n_cast;
			const int32_t bi = pick_opponent(ai, i, 0);
			const size_t ui = static_cast<size_t>(i);
			shared.stride_pair_a[ui] = ai;
			shared.stride_pair_b[ui] = bi;
			shared.stride_pair_seeds[ui] = make_job_seed("stride_pair:", ai, bi, i);
			shared.stride_pair_as_a[ui] = static_cast<uint8_t>(i & 1);
		}
		shared.use_stride_pairs = true;
		io_meta.n_stride_pair_jobs = cfg.pairs;
	}

	if (cfg.override_mirrors) {
		const size_t n = static_cast<size_t>(cfg.mirrors);
		shared.stride_mir_a.resize(n);
		shared.stride_mir_b.resize(n);
		shared.stride_mir_seeds.resize(n);
		shared.stride_mir_swap.resize(n);
		for (int32_t i = 0; i < cfg.mirrors; ++i) {
			const int32_t ai = static_cast<int32_t>((static_cast<int64_t>(i) * 3) % n_cast);
			const int32_t bi = pick_opponent(ai, i, 1);
			const size_t ui = static_cast<size_t>(i);
			shared.stride_mir_a[ui] = ai;
			shared.stride_mir_b[ui] = bi;
			shared.stride_mir_seeds[ui] = make_job_seed("stride_mir:", ai, bi, i);
			shared.stride_mir_swap[ui] = static_cast<uint8_t>(i & 1);
		}
		shared.use_stride_mirrors = true;
		io_meta.n_stride_mirror_jobs = cfg.mirrors;
	}
	return true;
}

bool run_fight_golden(const FightSharedData &shared, int threads, FightGoldenReport &out, std::string &err) {
	(void)err;
	out = FightGoldenReport{};
	fc::BatchThreadPool *pool = (threads > 1) ? &shared.pool : nullptr;

	std::vector<double> pair_scores;
	fc::run_pairs_batch(
			shared.k, shared.cast_ptrs,
			shared.pair_a.data(), shared.pair_b.data(),
			shared.pair_seeds.data(), shared.pair_as_a.data(),
			shared.pair_a.size(), threads, nullptr, pair_scores, pool);
	out.n_pairs = static_cast<int64_t>(pair_scores.size());
	out.pairs_hash = hash_pairs_out(pair_scores);

	std::vector<fc::MirrorOut> mirrors;
	fc::run_mirrors_batch(
			shared.k, shared.cast_ptrs,
			shared.mir_a.data(), shared.mir_b.data(),
			shared.mir_seeds.data(), shared.mir_swap.data(),
			shared.mir_a.size(), threads, nullptr, mirrors, pool);
	out.n_mirrors = static_cast<int64_t>(mirrors.size());
	out.mirrors_hash = hash_mirrors_out(mirrors);

	std::vector<fc::PanelJobOut> panels;
	fc::run_panels_batch(
			shared.k, shared.ladder, shared.panel_jobs, shared.knobs,
			shared.game_seed, shared.season, threads, nullptr, panels, pool);
	out.n_panels = static_cast<int64_t>(panels.size());
	out.panels_hash = hash_panels_out(panels, out.total_panel_fights);
	return true;
}

FightStrideResult run_fight_stride(
		const FightSharedData &shared,
		uint64_t seed_val,
		int32_t season_idx,
		int threads,
		bool include_panels) {
	FightStrideResult res;
	auto t0 = std::chrono::steady_clock::now();
	fc::BatchThreadPool *pool = (threads > 1) ? &shared.pool : nullptr;

	const int64_t seed_delta = static_cast<int64_t>(seed_val * 1000003ULL + static_cast<uint64_t>(season_idx) * 97ULL);

	// 1. Pair batch with deterministic per-(seed, season) seeds
	const auto &pa = shared.use_stride_pairs ? shared.stride_pair_a : shared.pair_a;
	const auto &pb = shared.use_stride_pairs ? shared.stride_pair_b : shared.pair_b;
	const auto &ps = shared.use_stride_pairs ? shared.stride_pair_seeds : shared.pair_seeds;
	const auto &paa = shared.use_stride_pairs ? shared.stride_pair_as_a : shared.pair_as_a;
	if (!pa.empty()) {
		std::vector<int64_t> seeds(ps.size());
		for (size_t i = 0; i < seeds.size(); ++i) {
			seeds[i] = ps[i] ^ seed_delta;
		}
		std::vector<double> scores;
		fc::run_pairs_batch(
				shared.k, shared.cast_ptrs,
				pa.data(), pb.data(),
				seeds.data(), paa.data(),
				pa.size(), threads, nullptr, scores, pool);
		res.digest = fnv64_pod(res.digest, hash_pairs_out(scores));
		res.total_fights += static_cast<int64_t>(scores.size());
	}

	// 2. Mirror batch with deterministic per-(seed, season) seeds
	const auto &ma = shared.use_stride_mirrors ? shared.stride_mir_a : shared.mir_a;
	const auto &mb = shared.use_stride_mirrors ? shared.stride_mir_b : shared.mir_b;
	const auto &ms = shared.use_stride_mirrors ? shared.stride_mir_seeds : shared.mir_seeds;
	const auto &msw = shared.use_stride_mirrors ? shared.stride_mir_swap : shared.mir_swap;
	if (!ma.empty()) {
		std::vector<int64_t> seeds(ms.size());
		for (size_t i = 0; i < seeds.size(); ++i) {
			seeds[i] = ms[i] ^ seed_delta;
		}
		std::vector<fc::MirrorOut> mirrors;
		fc::run_mirrors_batch(
				shared.k, shared.cast_ptrs,
				ma.data(), mb.data(),
				seeds.data(), msw.data(),
				ma.size(), threads, nullptr, mirrors, pool);
		res.digest = fnv64_pod(res.digest, hash_mirrors_out(mirrors));
		res.total_fights += static_cast<int64_t>(mirrors.size());
	}

	// 3. Periodic real-ladder panel search batch
	if (include_panels && !shared.panel_jobs.empty()) {
		std::vector<fc::PanelJobOut> panels;
		fc::run_panels_batch(
				shared.k, shared.ladder, shared.panel_jobs, shared.knobs,
				static_cast<int64_t>(seed_val), static_cast<int64_t>(season_idx),
				threads, nullptr, panels, pool);
		int64_t pf = 0;
		res.digest = fnv64_pod(res.digest, hash_panels_out(panels, pf));
		res.total_fights += pf;
	}

	res.exec_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
	return res;
}

} // namespace simcli
