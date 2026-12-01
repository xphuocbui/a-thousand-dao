#include "fight_c_internal.hpp"

#include <algorithm>
#include <cstdlib>
#include <new>
#include <string>

extern "C" {

FC_API int32_t fc_api_version(void) {
	return FC_API_VERSION;
}

FC_API void fc_free_str(char *s) {
	std::free(s);
}

FC_API FcConstants *fc_pack_constants_json(const char *json, char **err_out) {
	fc_capi::clear_err(err_out);
	fc::json::JsonVal root;
	std::string err;
	if (!fc::json::parse_json(json, root, err)) {
		fc_capi::set_err(err_out, err);
		return nullptr;
	}
	if (root.type != fc::json::JsonVal::Type::OBJECT) {
		fc_capi::set_err(err_out, "constants JSON must be an object");
		return nullptr;
	}
	FcConstants *h = new (std::nothrow) FcConstants();
	if (h == nullptr) {
		fc_capi::set_err(err_out, "out of memory");
		return nullptr;
	}
	if (!fc::pack::unpack_constants<fc::json::JsonValAdapter>(root, h->k, err)) {
		delete h;
		fc_capi::set_err(err_out, err);
		return nullptr;
	}
	return h;
}

FC_API void fc_free_constants(FcConstants *k) {
	delete k;
}

FC_API FcProfile *fc_pack_profile_json(const FcConstants *k, const char *json, char **err_out) {
	fc_capi::clear_err(err_out);
	if (k == nullptr) {
		fc_capi::set_err(err_out, "constants handle is null");
		return nullptr;
	}
	fc::json::JsonVal root;
	std::string err;
	if (!fc::json::parse_json(json, root, err)) {
		fc_capi::set_err(err_out, err);
		return nullptr;
	}
	if (root.type != fc::json::JsonVal::Type::OBJECT) {
		fc_capi::set_err(err_out, "profile JSON must be an object");
		return nullptr;
	}
	FcProfile *h = new (std::nothrow) FcProfile();
	if (h == nullptr) {
		fc_capi::set_err(err_out, "out of memory");
		return nullptr;
	}
	if (!fc::pack::unpack_profile<fc::json::JsonValAdapter>(k->k, root, h->p, err)) {
		delete h;
		fc_capi::set_err(err_out, err);
		return nullptr;
	}
	fc_capi::collect_hash_names(root, h->hash_names);
	return h;
}

FC_API void fc_free_profile(FcProfile *p) {
	delete p;
}

FC_API int32_t fc_run_fast(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed,
		int32_t fixed_order,
		const char *setup_json,
		FcRunSummary *out,
		char **err_out) {
	fc_capi::clear_err(err_out);
	if (a == nullptr || b == nullptr || k == nullptr || out == nullptr) {
		fc_capi::set_err(err_out, "null handle or output pointer");
		return -1;
	}
	fc::FightOptions opt;
	opt.fixed_order = (fixed_order != 0);
	opt.log_enabled = false;
	opt.track_telemetry = false;
	std::string err;
	if (!fc_capi::parse_setup_json(k->k, setup_json, opt.setup, err)) {
		fc_capi::set_err(err_out, err);
		return -1;
	}
	fc::Fight f(a->p, b->p, k->k, seed, opt);
	fc::Result res = f.run();

	out->winner = res.winner;
	out->ending = res.ending;
	out->timed_out = res.timed_out ? 1 : 0;
	out->fled_side = res.fled_side;
	out->deciding_layer = res.deciding_layer;
	out->t_ms = res.t_ms;
	fc_capi::fill_side_summary(f, f.a, out->a);
	fc_capi::fill_side_summary(f, f.b, out->b);
	return 0;
}

FC_API int32_t fc_run_batch(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed0,
		int32_t count,
		int32_t alternate_sides,
		int32_t fixed_order,
		const char *setup_json,
		FcBatchStats *out,
		char **err_out) {
	fc_capi::clear_err(err_out);
	if (a == nullptr || b == nullptr || k == nullptr || out == nullptr) {
		fc_capi::set_err(err_out, "null handle or output pointer");
		return -1;
	}
	if (count < 0) {
		fc_capi::set_err(err_out, "count must be >= 0");
		return -1;
	}
	fc::FightOptions opt;
	opt.fixed_order = (fixed_order != 0);
	opt.log_enabled = false;
	opt.track_telemetry = false;
	std::string err;
	if (!fc_capi::parse_setup_json(k->k, setup_json, opt.setup, err)) {
		fc_capi::set_err(err_out, err);
		return -1;
	}

	out->n_fights = count;
	out->wins_a = 0;
	out->wins_b = 0;
	out->draws = 0;
	out->timeouts = 0;
	out->flights = 0;
	out->sum_t_sec = 0.0;
	out->sum_hp_left_share_a = 0.0;
	out->sum_fat_a = 0.0;

	if (count == 0) {
		return 0;
	}

	fc::Fight f(a->p, b->p, k->k, seed0, opt);
	for (int32_t i = 0; i < count; i++) {
		bool swapped = (alternate_sides != 0) && ((i & 1) != 0);
		if (i > 0) {
			if (swapped) {
				f.init(b->p, a->p, seed0 + static_cast<int64_t>(i), opt);
			} else {
				f.init(a->p, b->p, seed0 + static_cast<int64_t>(i), opt);
			}
		}
		fc::Result res = f.run();
		if (res.ending == 2) {
			out->flights++;
		} else if (res.timed_out) {
			out->timeouts++;
		} else if (res.winner == 0) {
			if (swapped) {
				out->wins_b++;
			} else {
				out->wins_a++;
			}
		} else if (res.winner == 1) {
			if (swapped) {
				out->wins_a++;
			} else {
				out->wins_b++;
			}
		} else {
			out->draws++;
		}
		out->sum_t_sec += static_cast<double>(res.t_ms) / 1000.0;
		const fc::Side &sa = swapped ? f.b : f.a;
		if (sa.hp_max > 0.0) {
			out->sum_hp_left_share_a += std::max(0.0, sa.hp) / sa.hp_max;
		}
		out->sum_fat_a += sa.fat;
	}
	return 0;
}

FC_API char *fc_run_json(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed,
		int32_t fixed_order,
		const char *setup_json,
		int32_t flags,
		char **err_out) {
	fc_capi::clear_err(err_out);
	if (a == nullptr || b == nullptr || k == nullptr) {
		fc_capi::set_err(err_out, "null handle");
		return nullptr;
	}
	fc::FightOptions opt;
	opt.fixed_order = (fixed_order != 0);
	opt.log_enabled = ((flags & FC_FLAG_LOG) != 0);
	opt.track_telemetry = ((flags & FC_FLAG_TELEMETRY) != 0);
#ifdef FC_PROBE_ENABLED
	opt.record_replay = ((flags & FC_FLAG_REPLAY) != 0);
#else
	if ((flags & FC_FLAG_REPLAY) != 0) {
		fc_capi::set_err(err_out, "FC_FLAG_REPLAY requires FC_PROBE_ENABLED build");
		return nullptr;
	}
#endif
	std::string err;
	if (!fc_capi::parse_setup_json(k->k, setup_json, opt.setup, err)) {
		fc_capi::set_err(err_out, err);
		return nullptr;
	}

	fc::Fight f(a->p, b->p, k->k, seed, opt);
	fc::Result res = f.run();

	fc::json::JsonWriter w(4096);
	fc_capi::write_result_json(w, f, res, flags);
	char *out = fc_capi::dup_str(w.buf);
	if (out == nullptr) {
		fc_capi::set_err(err_out, "out of memory");
	}
	return out;
}

} // extern "C"
