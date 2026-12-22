// Standalone Godot-free smoke test for rating_batch.hpp: pairs, mirrors, the ladder and panels, on 1 and 4 threads.
// tools/qa/native_smoke.py writes its three input files, builds it and runs it. CI's sanitizer job
// uses --sanitize; tools/check.py builds it plain, so a changed signature in rating_batch.hpp fails before a push.
#include "mini_json.hpp"
#include "pack_common.hpp"
#include "rating_batch.hpp"
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

static std::string read_all(const std::string &path) {
	std::ifstream ifs(path);
	std::ostringstream oss;
	oss << ifs.rdbuf();
	return oss.str();
}

static void die(const char *msg) {
	std::fprintf(stderr, "FAIL: %s\n", msg);
	std::exit(1);
}

// A ladder of evenly spaced ratings over rungs k_min..k_max for both profiles.
static fc::LadderData make_ladder(const std::vector<const fc::Profile *> &typicals, int k_min, int k_max) {
	std::vector<double> row;
	for (int rk = k_min; rk <= k_max; rk++) {
		row.push_back(1000.0 + 120.0 * static_cast<double>(rk));
	}
	const std::vector<std::vector<double>> rows(typicals.size(), row);
	fc::LadderData lad;
	std::string err;
	if (!fc::build_ladder_data(typicals, rows, k_min, k_max, 4, lad, err)) {
		die(err.c_str());
	}
	return lad;
}

int main(int argc, char **argv) {
	if (argc < 2) {
		die("missing dir arg");
	}
	std::string dir = argv[1];
	fc::json::JsonVal jk, ja, jb;
	std::string err;
	if (!fc::json::parse_json(read_all(dir + "/constants.json").c_str(), jk, err)) die(err.c_str());
	if (!fc::json::parse_json(read_all(dir + "/prof_a.json").c_str(), ja, err)) die(err.c_str());
	if (!fc::json::parse_json(read_all(dir + "/prof_b.json").c_str(), jb, err)) die(err.c_str());

	fc::Constants k;
	fc::Profile pa, pb;
	if (!fc::pack::unpack_constants<fc::json::JsonValAdapter>(jk, k, err)) die(err.c_str());
	if (!fc::pack::unpack_profile<fc::json::JsonValAdapter>(k, ja, pa, err)) die(err.c_str());
	if (!fc::pack::unpack_profile<fc::json::JsonValAdapter>(k, jb, pb, err)) die(err.c_str());

	std::vector<const fc::Profile *> profs = { &pa, &pb };
	constexpr size_t N = 24;
	std::vector<int32_t> a_idx(N), b_idx(N);
	std::vector<int64_t> seeds(N);
	std::vector<uint8_t> flags(N);
	for (size_t i = 0; i < N; i++) {
		a_idx[i] = static_cast<int32_t>(i & 1u);
		b_idx[i] = static_cast<int32_t>((i + 1u) & 1u);
		seeds[i] = 10000 + static_cast<int64_t>(i * 17);
		flags[i] = static_cast<uint8_t>(i & 1u);
	}

	std::vector<double> p1, p4, p4_pool;
	fc::BatchThreadPool pool;
	fc::run_pairs_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 1, nullptr, p1);
	fc::run_pairs_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 4, nullptr, p4);
	fc::run_pairs_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 4, nullptr, p4_pool, &pool);
	if (p1 != p4 || p1 != p4_pool) die("run_pairs_batch 1T vs 4T/pool mismatch");

	std::vector<fc::MirrorOut> m1, m4, m4_pool;
	fc::run_mirrors_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 1, nullptr, m1);
	fc::run_mirrors_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 4, nullptr, m4);
	fc::run_mirrors_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), N, 4, nullptr, m4_pool,
			&pool);
	if (m1.size() != N || m4.size() != N || m4_pool.size() != N) die("run_mirrors_batch size mismatch");
	for (size_t i = 0; i < N; i++) {
		if (m1[i].win_code != m4[i].win_code || m1[i].a_hp_frac != m4[i].a_hp_frac || m1[i].b_hp_frac != m4[i].b_hp_frac
				|| m1[i].win_code != m4_pool[i].win_code || m1[i].a_hp_frac != m4_pool[i].a_hp_frac
				|| m1[i].b_hp_frac != m4_pool[i].b_hp_frac) {
			die("run_mirrors_batch 1T vs 4T/pool mismatch");
		}
	}

	// The symmetric default and an uneven range: combat_rankings.json ships k_min -256, k_max 416.
	const std::vector<fc::LadderData> ladders = { make_ladder(profs, -16, 16), make_ladder(profs, -8, 16) };

	fc::PanelKnobs knobs;
	knobs.warm_step = 4;
	knobs.cold_step = 8;
	knobs.probe_fights = 4;
	knobs.coarse_probe_fights = 2;
	knobs.coarse_bracket = 4;
	knobs.prior_games = 1.0;

	std::vector<fc::PanelJobIn> jobs(6);
	for (size_t j = 0; j < jobs.size(); j++) {
		jobs[j].profile = (j % 2 == 0) ? &pa : &pb;
		jobs[j].id = "asan_p" + std::to_string(j);
		jobs[j].realm = static_cast<int>(j % 2);
		jobs[j].warm = (j % 2 == 1);
		jobs[j].start_k = (j % 2 == 1) ? -3 : 0;
		jobs[j].coarse = (j % 3 == 0);
	}

	// Case C (1 panel, pooled & ScopedProbeTeam) and Case B (6 panels, work-stealing)
	for (const fc::LadderData &lad : ladders) {
		for (size_t cnt : { size_t(1), size_t(6) }) {
			std::vector<fc::PanelJobIn> sub(jobs.begin(), jobs.begin() + static_cast<ptrdiff_t>(cnt));
			std::vector<fc::PanelJobOut> o1, o4, o4_pool;
			fc::run_panels_batch(k, lad, sub, knobs, 42, 7, 1, nullptr, o1);
			fc::run_panels_batch(k, lad, sub, knobs, 42, 7, 4, nullptr, o4);
			fc::run_panels_batch(k, lad, sub, knobs, 42, 7, 4, nullptr, o4_pool, &pool);
			if (o1.size() != cnt || o4.size() != cnt || o4_pool.size() != cnt) die("run_panels_batch size mismatch");
			for (size_t j = 0; j < cnt; j++) {
				if (!o1[j].completed || !o4[j].completed || !o4_pool[j].completed || o1[j].base != o4[j].base
						|| o1[j].base != o4_pool[j].base || o1[j].fights != o4[j].fights
						|| o1[j].fights != o4_pool[j].fights || o1[j].counts != o4[j].counts
						|| o1[j].counts != o4_pool[j].counts || o1[j].probes.size() != o4[j].probes.size()
						|| o1[j].probes.size() != o4_pool[j].probes.size()) {
					die("run_panels_batch 1T vs 4T/pool mismatch");
				}
				for (size_t pi = 0; pi < o1[j].probes.size(); pi++) {
					const fc::PanelProbeOut &p1_probe = o1[j].probes[pi];
					const fc::PanelProbeOut &p4_probe = o4[j].probes[pi];
					const fc::PanelProbeOut &pp_probe = o4_pool[j].probes[pi];
					if (p1_probe.k != p4_probe.k || p1_probe.fights != p4_probe.fights
							|| p1_probe.score != p4_probe.score || p1_probe.k != pp_probe.k
							|| p1_probe.fights != pp_probe.fights || p1_probe.score != pp_probe.score) {
						die("run_panels_batch 1T vs 4T/pool probe mismatch");
					}
					if (p1_probe.k < lad.k_min || p1_probe.k > lad.k_max) die("a panel probe left the ladder");
				}
			}
		}
	}

	// FighterRegistry LRU cap, stale handle rejection, world isolation, and resolve_pair_batch check
	{
		fc::FighterRegistry reg(4);
		auto spa = std::make_shared<fc::Profile>(pa);
		auto spb = std::make_shared<fc::Profile>(pb);
		int32_t h1 = reg.upsert(10, 1001ULL, spa);
		int32_t h2 = reg.upsert(10, 1002ULL, spb);
		int32_t h3 = reg.upsert(20, 1001ULL, spa); // same key_hash, different world_id
		int32_t h4 = reg.upsert(20, 1004ULL, spb);
		if (h1 <= 0 || h2 <= 0 || h3 <= 0 || h4 <= 0 || h1 == h3 || reg.size() != 4) {
			die("FighterRegistry insert/world-isolation failed");
		}
		// Touch h1 so h2 becomes LRU victim, then insert a 5th entry to evict h2.
		if (reg.upsert(10, 1001ULL, nullptr) != h1) die("FighterRegistry probe lookup failed");
		int32_t h5 = reg.upsert(10, 1005ULL, spa);
		if (h5 <= 0 || reg.size() != 4 || reg.resolve(h2) != nullptr || !reg.resolve(h1)) {
			die("FighterRegistry LRU eviction failed");
		}
		std::vector<std::shared_ptr<const fc::Profile>> ka;
		std::vector<const fc::Profile *> rptrs;
		std::vector<int32_t> rai, rbi;
		std::vector<int32_t> ah = { h1, h5 };
		std::vector<int32_t> bh = { h3, h4 };
		if (!reg.resolve_pair_batch(ah.data(), bh.data(), 2, ka, rptrs, rai, rbi) || rptrs.size() != 4) {
			die("FighterRegistry resolve_pair_batch failed");
		}
		std::vector<int32_t> bad_h = { h2, h1 };
		if (reg.resolve_pair_batch(bad_h.data(), bh.data(), 2, ka, rptrs, rai, rbi)) {
			die("FighterRegistry failed to reject evicted handle");
		}
		if (reg.clear_world(20) != 2 || reg.size() != 2 || reg.resolve(h3) != nullptr || !reg.resolve(h1)) {
			die("FighterRegistry clear_world(20) failed");
		}
		if (reg.clear_world(-1) != 2 || reg.size() != 0) die("FighterRegistry clear_world(-1) failed");
	}

	// Sparse reset_side hygiene: dirty newly-added fields (active_states, stagger, belt_pill_used, recursion guards, lockout_mask)
	{
		fc::Side dirty;
		dirty.active_states[0] = 2;
		dirty.active_states[1] = 3;
		dirty.n_active_states = 2;
		dirty.active_states_mask = 12ULL;
		dirty.stagger_pool = 50.0;
		dirty.stagger_buckets[0] = 12.5;
		dirty.stagger_buckets[3] = 12.5;
		dirty.belt_pill_used = true;
		dirty.in_foe_debuff_read = true;
		dirty.in_art_speed_deficit_read = true;
		dirty.in_overcap_res_read = true;
		dirty.lockouts[5] = 9999;
		dirty.lockout_mask = (1ULL << 5);
		dirty.sts[3].present = true;
		dirty.sts[3].stacks = 7.0;
		dirty.order[0] = 3;
		dirty.n_order = 1;
		fc::reset_side(dirty);
		if (dirty.n_active_states != 0 || dirty.active_states[0] != -1 || dirty.active_states_mask != 0ULL
				|| dirty.stagger_pool != 0.0 || dirty.stagger_buckets[0] != 0.0 || dirty.stagger_buckets[3] != 0.0
				|| dirty.belt_pill_used || dirty.in_foe_debuff_read || dirty.in_art_speed_deficit_read
				|| dirty.in_overcap_res_read || dirty.lockouts[5] != -1 || dirty.lockout_mask != 0ULL
				|| dirty.n_order != 0 || dirty.sts[3].present || dirty.order[0] != -1) {
			die("sparse reset_side hygiene check failed");
		}
	}

	pool.shutdown();

	// Cooperative cancellation check on all 3 batch runners
	std::atomic<bool> cancel{ true };
	std::vector<double> cp;
	std::vector<fc::MirrorOut> cm;
	std::vector<fc::PanelJobOut> cpan;
	fc::run_pairs_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), 4, 4, &cancel, cp);
	fc::run_mirrors_batch(k, profs, a_idx.data(), b_idx.data(), seeds.data(), flags.data(), 4, 4, &cancel, cm);
	fc::run_panels_batch(k, ladders[0], jobs, knobs, 42, 7, 4, &cancel, cpan);
	if (cp.size() != 4 || cp[0] >= 0.0 || cm.size() != 4 || cm[0].win_code != 255
			|| cpan.size() != 6 || cpan[0].completed) {
		die("cooperative cancellation check failed");
	}

	// Streaming pair_seed_prefix / pair_seed_from_prefix parity vs full string fnv1a_32
	{
		const uint32_t pre = fc::pair_seed_prefix(-123456789LL, 5600);
		const std::string a_id = "p42";
		const std::string b_id = "p1009";
		const int64_t fast_s = fc::pair_seed_from_prefix(pre, a_id.data(), a_id.size(), b_id.data(), b_id.size(), 3);
		const std::string full_k = "rankf:-123456789:5600:p42:p1009:3";
		const int64_t ref_s = static_cast<int64_t>(fc::fnv1a_32(full_k.data(), full_k.size()));
		if (fast_s != ref_s) {
			die("pair_seed_from_prefix mismatch vs fnv1a_32");
		}
	}

	std::printf("RatingBatch smoke PASS: 24 pairs + 24 mirrors + (1 & 6) panels on 2 ladders 1T==4T==pool + registry + reset_side + cancel + pair_seed\n");
	return 0;
}
