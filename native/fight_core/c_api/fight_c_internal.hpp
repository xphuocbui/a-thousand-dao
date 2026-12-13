#pragma once

#include "fight_c_api.h"
#include "mini_json.hpp"

#include "../src/fight_engine.hpp"
#include "../src/pack_common.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>
#include <vector>

struct FcConstants {
	fc::Constants k;
};

struct FcProfile {
	fc::Profile p;
	std::unordered_map<uint64_t, std::string> hash_names;
};

namespace fc_capi {

inline char *dup_str(const std::string &s) {
	char *out = static_cast<char *>(std::malloc(s.size() + 1));
	if (out != nullptr) {
		std::memcpy(out, s.data(), s.size());
		out[s.size()] = '\0';
	}
	return out;
}

inline void clear_err(char **err_out) {
	if (err_out != nullptr) {
		*err_out = nullptr;
	}
}

inline void set_err(char **err_out, const std::string &msg) {
	if (err_out != nullptr) {
		*err_out = dup_str(msg);
	}
}

inline double round2(double x) {
	double y = std::round(x * 100.0) / 100.0;
	return y == 0.0 ? 0.0 : y;
}

inline void collect_hash_names(const fc::json::JsonVal &v, std::unordered_map<uint64_t, std::string> &dst) {
	if (v.type == fc::json::JsonVal::Type::OBJECT) {
		for (const auto &kv : v.obj) {
			if (kv.second.type == fc::json::JsonVal::Type::STRING && !kv.second.sval.empty()) {
				if (kv.first == "id" || kv.first == "cid" || kv.first == "art_id" || kv.first == "group"
						|| kv.first == "source" || kv.first == "spend" || kv.first == "param"
						|| kv.first == "movement_counter") {
					dst.emplace(fc::fnv1a_64(kv.second.sval), kv.second.sval);
				}
			} else if (kv.second.type == fc::json::JsonVal::Type::OBJECT
					|| kv.second.type == fc::json::JsonVal::Type::ARRAY) {
				collect_hash_names(kv.second, dst);
			}
		}
	} else if (v.type == fc::json::JsonVal::Type::ARRAY) {
		for (const auto &elem : v.arr) {
			collect_hash_names(elem, dst);
		}
	}
}

inline bool parse_setup_json(const fc::Constants &k, const char *setup_json, fc::Setup &out, std::string &err) {
	out = fc::Setup();
	if (setup_json == nullptr || setup_json[0] == '\0') {
		return true;
	}
	fc::json::JsonVal val;
	if (!fc::json::parse_json(setup_json, val, err)) {
		return false;
	}
	if (val.type == fc::json::JsonVal::Type::NIL) {
		return true;
	}
	if (val.type != fc::json::JsonVal::Type::OBJECT) {
		err = "setup_json must be a JSON object or null";
		return false;
	}
	out = fc::pack::unpack_setup<fc::json::JsonValAdapter>(k, val);
	return true;
}

inline void fill_side_summary(fc::Fight &f, fc::Side &s, FcSideSummary &out) {
	out.hp = s.hp;
	out.hp_max = s.hp_max;
	out.qi = s.qi;
	out.qi_max = f.qi_max(s);
	out.qi_base = s.qi_base;
	out.dealt = s.dealt;
	out.spent = s.spent;
	out.fat = s.fat;
	out.healed = s.healed;
	out.ward_paid = s.ward_paid;
	out.dry_at = s.dry_at_ms;
	out.down = s.down ? 1 : 0;
	out.fled = s.fled ? 1 : 0;
	out.crossed = s.crossed ? 1 : 0;
	out.pb_charges_used = s.pb_charges_used;
	out.pb_blood_hp_paid = s.pb_blood_hp_paid;
}

inline void write_log_row(fc::json::JsonWriter &w, const fc::LogRow &r) {
	static const char *kKinds[] = {
		"pulse", "art", "hit", "tick", "qi_tick", "stacks", "status", "soul", "cleanse", "effect", "bank", "cull",
		"down", "reflect", "return", "escape", "step", "empower", "feed", "movement", "meter", "tal_ward", "pb_start",
		"pb_interrupt", "fatigue", "evade", "rhythm", "miss"
	};
	w.begin_arr();
	int kind_idx = (r.kind >= 0 && r.kind < static_cast<int>(sizeof(kKinds) / sizeof(kKinds[0]))) ? r.kind : 0;
	w.val_str(kKinds[kind_idx]);
	w.val_int(r.t);
	w.val_char(r.side);
	switch (r.kind) {
		case fc::LK_HIT:
		case fc::LK_EVADE:
		case fc::LK_MISS:
			w.val_str(r.hit_kind);
			w.val_str(r.name);
			break;
		case fc::LK_STACKS:
		case fc::LK_STATUS:
			w.val_char(r.other);
			w.val_str(r.name);
			break;
		case fc::LK_ART:
		case fc::LK_TICK:
		case fc::LK_QI_TICK:
		case fc::LK_SOUL:
		case fc::LK_EFFECT:
		case fc::LK_BANK:
		case fc::LK_DOWN:
		case fc::LK_ESCAPE:
		case fc::LK_STEP:
		case fc::LK_EMPOWER:
		case fc::LK_FEED:
		case fc::LK_MOVEMENT:
		case fc::LK_METER:
		case fc::LK_TAL_WARD:
		case fc::LK_PB_START:
		case fc::LK_PB_INTERRUPT:
		case fc::LK_RHYTHM:
			w.val_str(r.name);
			break;
		default:
			break;
	}
	for (int i = 0; i < r.nv; i++) {
		w.val_double(r.v[i]);
	}
	w.end_arr();
}

inline void write_side_art_miss_summary(fc::json::JsonWriter &w, const fc::Side &s) {
	w.begin_obj();
	if (!s.art_misses.empty()) {
		std::vector<std::string> art_keys;
		art_keys.reserve(s.art_misses.size());
		for (const auto &kv : s.art_misses) {
			art_keys.push_back(kv.first);
		}
		std::sort(art_keys.begin(), art_keys.end());
		for (const std::string &ak : art_keys) {
			const fc::Side::ArtMissEntry &ent = s.art_misses.at(ak);
			w.key(ak);
			w.begin_obj();
			w.kv_int("first_t_ms", ent.first_t_ms);
			w.kv_str("first_reason", ent.first_reason);
			w.key("by_reason");
			w.begin_obj();
			std::vector<std::string> r_keys;
			r_keys.reserve(ent.by_reason.size());
			for (const auto &rkv : ent.by_reason) {
				r_keys.push_back(rkv.first);
			}
			std::sort(r_keys.begin(), r_keys.end());
			for (const std::string &rk : r_keys) {
				w.kv_int(rk.c_str(), ent.by_reason.at(rk));
			}
			w.end_obj();
			w.end_obj();
		}
	}
	w.end_obj();
}

inline void write_int_map(fc::json::JsonWriter &w, const std::unordered_map<std::string, int> &m) {
	w.begin_obj();
	for (const auto &kv : m) {
		w.key(kv.first);
		w.val_int(kv.second);
	}
	w.end_obj();
}

inline void write_side_meters_float(fc::json::JsonWriter &w, const fc::Side &s) {
	w.begin_obj();
	if (s.p != nullptr) {
		for (size_t i = 0; i < s.p->meters.size() && i < s.meters.size(); i++) {
			w.key(s.p->meters[i].id);
			w.val_double(static_cast<double>(s.meters[i]) / 1000.0);
		}
	}
	w.end_obj();
}

inline void write_side_talisman_usages(fc::json::JsonWriter &w, const fc::Side &s) {
	w.begin_arr();
	for (const fc::Side::TalismanUsageRecord &rec : fc::collect_side_talisman_usages(s)) {
		w.begin_obj();
		w.kv_int("slot", static_cast<int64_t>(rec.slot));
		w.kv_str("art_id", rec.art_id);
		w.kv_str("template", rec.tpl);
		w.kv_int("tier", rec.tier);
		w.kv_bool("free_slot", rec.free_slot);
		w.kv_int("fired", rec.fired);
		w.kv_int("stock_start", rec.stock_start);
		w.kv_int("stock_left", rec.stock_left);
		w.end_obj();
	}
	w.end_arr();
}

inline void write_side_talisman_reasons(fc::json::JsonWriter &w, const fc::Side &s) {
	w.begin_arr();
	for (const std::string &rsn : s.talisman_non_fire_reasons) {
		w.val_str(rsn);
	}
	w.end_arr();
}

inline void write_side_end_json(fc::json::JsonWriter &w, fc::Fight &f, fc::Side &s, int32_t flags) {
	w.begin_obj();
	w.kv_double("hp", s.hp);
	w.kv_double("hp_max", s.hp_max);
	w.kv_double("qi", s.qi);
	w.kv_double("qi_max", f.qi_max(s));
	w.kv_double("qi_base", s.qi_base);
	w.kv_double("dealt", s.dealt);
	w.kv_double("spent", s.spent);
	w.kv_double("fat", s.fat);
	w.kv_double("healed", s.healed);
	w.kv_double("ward_paid", s.ward_paid);
	w.kv_int("dry_at_ms", s.dry_at_ms);
	w.key("dry_at");
	if (s.dry_at_ms < 0) {
		w.val_null();
	} else {
		w.val_double(static_cast<double>(s.dry_at_ms) / 1000.0);
	}
	w.key("fired");
	w.begin_arr();
	for (int fv : s.fired) {
		w.val_int(fv);
	}
	w.end_arr();
	w.kv_bool("down", s.down);
	w.kv_bool("fled", s.fled);
	w.kv_bool("crossed", s.crossed);
	w.kv_int("wound", 0);
	w.key("meters");
	write_side_meters_float(w, s);
	w.kv_int("pb_charges_used", s.pb_charges_used);
	w.kv_double("pb_blood_hp_paid", s.pb_blood_hp_paid);
	if ((flags & FC_FLAG_TELEMETRY) != 0) {
		w.key("clipped");
		write_int_map(w, s.clipped);
		w.key("engine_counts");
		write_int_map(w, s.engine_counts);
		w.key("effect_counts");
		write_int_map(w, s.effect_counts);
	}
	w.end_obj();
}

#ifdef FC_PROBE_ENABLED
inline void write_replay_log_json(fc::json::JsonWriter &w, const fc::Fight &f) {
	w.begin_arr();
	for (const fc::ReplayLogEntry &rec : f.replay_log) {
		w.begin_obj();
		w.kv_int("t", rec.t_ms);
		w.kv_str("side", rec.side_idx == 0 ? "A" : "B");
		w.kv_str("ev", rec.ev_name);
		if (rec.kind == fc::RLK_EVENT) {
			if (rec.has_art_id) {
				w.kv_str("art_id", rec.art_id);
			}
			if (rec.has_step) {
				w.kv_double("step", rec.step);
			}
			if (rec.has_amount) {
				w.kv_double("amount", round2(rec.amount));
			}
			if (rec.has_crit) {
				w.kv_bool("crit", rec.crit);
			}
			if (rec.has_dtype) {
				w.kv_str("dtype", rec.dtype);
			}
			if (rec.has_element) {
				w.kv_str("element", rec.element);
			}
			if (rec.has_status) {
				w.kv_str("status", rec.status);
			}
			if (rec.has_stacks) {
				w.kv_double("stacks", round2(rec.stacks));
			}
			if (rec.has_slot) {
				w.kv_int("slot", rec.slot);
			}
			if (rec.has_cost) {
				w.kv_double("cost", round2(rec.cost));
			}
		} else if (rec.kind == fc::RLK_EFFECT) {
			w.kv_str("id", rec.id);
			w.kv_str("on", rec.on_name);
			w.kv_str("src", rec.src);
		} else if (rec.kind == fc::RLK_DEFEND) {
			w.kv_str("from", rec.from_idx == 0 ? "A" : "B");
			w.kv_str("art_id", rec.art_id);
			w.kv_str("dtype", rec.dtype);
			w.kv_double("raw", round2(rec.raw));
			w.kv_double("ward_sh", round2(rec.ward_sh));
			w.kv_double("body", round2(rec.body_taken));
			w.kv_double("hp", round2(rec.hp_taken));
			w.kv_double("drain", round2(rec.drain));
		}
		w.end_obj();
	}
	w.end_arr();
}

inline void write_replay_side_snap_json(fc::json::JsonWriter &w, const fc::Constants &k, const fc::ReplaySideSnap &sn) {
	w.begin_obj();
	w.kv_double("hp", round2(sn.hp));
	w.kv_double("body", round2(sn.body));
	w.kv_double("qi", round2(sn.qi));
	w.kv_double("qm", round2(sn.qm));

	w.key("wsh");
	w.begin_arr();
	for (const fc::ReplayWshEntry &ws : sn.wsh) {
		w.begin_arr();
		w.val_double(round2(ws.left));
		w.val_double(round2(ws.cap));
		w.end_arr();
	}
	w.end_arr();

	w.key("buffs");
	w.begin_arr();
	for (const fc::ReplayStackEntry &b : sn.buffs) {
		w.begin_arr();
		w.val_str((b.el >= 0 && static_cast<size_t>(b.el) < k.el_names.size()) ? k.el_names[static_cast<size_t>(b.el)]
				: std::string());
		w.val_double(b.n);
		w.end_arr();
	}
	w.end_arr();

	w.key("debuffs");
	w.begin_arr();
	for (const fc::ReplayStackEntry &d : sn.debuffs) {
		w.begin_arr();
		w.val_str((d.el >= 0 && static_cast<size_t>(d.el) < k.el_names.size()) ? k.el_names[static_cast<size_t>(d.el)]
				: std::string());
		w.val_double(d.n);
		w.end_arr();
	}
	w.end_arr();

	w.key("st");
	w.begin_obj();
	for (const fc::ReplayStatusEntry &st : sn.statuses) {
		if (st.sid >= 0 && static_cast<size_t>(st.sid) < k.status.size()) {
			w.key(k.status[static_cast<size_t>(st.sid)].name);
			w.val_double(st.stacks);
		}
	}
	w.end_obj();

	w.key("ct");
	w.begin_obj();
	for (const fc::ReplayCounterEntry &ct : sn.counters) {
		w.key(ct.id);
		w.val_double(round2(ct.val));
	}
	w.end_obj();

	w.key("ready");
	w.begin_arr();
	for (int64_t r : sn.ready) {
		w.val_int(r);
	}
	w.end_arr();

	w.key("step");
	w.begin_arr();
	for (int stp : sn.step) {
		w.val_int(stp);
	}
	w.end_arr();

	w.key("ch");
	w.begin_arr();
	for (int ch : sn.charges) {
		w.val_int(ch);
	}
	w.end_arr();

	w.kv_str("state", sn.state);
	w.kv_bool("down", sn.down);
	w.end_obj();
}

inline void write_replay_snaps_json(fc::json::JsonWriter &w, const fc::Fight &f) {
	w.begin_arr();
	for (const fc::ReplaySnap &sn : f.replay_snaps) {
		w.begin_obj();
		w.kv_int("t", sn.t_ms);
		w.key("A");
		write_replay_side_snap_json(w, f.k, sn.a);
		w.key("B");
		write_replay_side_snap_json(w, f.k, sn.b);
		w.end_obj();
	}
	w.end_arr();
}
#endif // FC_PROBE_ENABLED

inline void write_result_json(fc::json::JsonWriter &w, fc::Fight &f, const fc::Result &res, int32_t flags) {
	const char *win_str = "draw";
	if (res.ending == 2) {
		win_str = "flight";
	} else if (res.timed_out) {
		win_str = "time";
	} else if (res.winner == 0) {
		win_str = "A";
	} else if (res.winner == 1) {
		win_str = "B";
	}
	const char *fled_str = res.fled_side == 3 ? "both"
			: (res.fled_side == 1 ? "a" : (res.fled_side == 2 ? "b" : "none"));

	w.begin_obj();
	w.kv_int("winner", res.winner);
	w.kv_str("win", win_str);
	w.kv_int("ending", res.ending);
	w.kv_bool("timed_out", res.timed_out);
	w.kv_str("fled_side", fled_str);
	w.kv_int("deciding_layer", res.deciding_layer);
	w.kv_int("t_ms", res.t_ms);
	w.kv_double("seconds", static_cast<double>(res.t_ms) / 1000.0);

	w.key("a_end");
	write_side_end_json(w, f, f.a, flags);
	w.key("b_end");
	write_side_end_json(w, f, f.b, flags);

	w.key("meters_a");
	write_side_meters_float(w, f.a);
	w.key("meters_b");
	write_side_meters_float(w, f.b);

	w.key("talisman_usages");
	w.begin_obj();
	w.key("A");
	write_side_talisman_usages(w, f.a);
	w.key("B");
	write_side_talisman_usages(w, f.b);
	w.end_obj();

	w.key("phu_bao_charges_used");
	w.begin_obj();
	w.kv_int("A", f.a.pb_charges_used);
	w.kv_int("B", f.b.pb_charges_used);
	w.end_obj();

	w.key("blood_essence_hp_paid");
	w.begin_obj();
	w.kv_double("A", f.a.pb_blood_hp_paid);
	w.kv_double("B", f.b.pb_blood_hp_paid);
	w.end_obj();

	w.key("talisman_non_fire_reasons");
	w.begin_obj();
	w.key("A");
	write_side_talisman_reasons(w, f.a);
	w.key("B");
	write_side_talisman_reasons(w, f.b);
	w.end_obj();

	w.key("life_costs");
	w.begin_obj();
	w.kv_double("A", f.a.life_cost_years);
	w.kv_double("B", f.b.life_cost_years);
	w.end_obj();

	w.key("last_seen_foe_art_id");
	w.begin_obj();
	w.kv_str("A", f.a.last_seen_foe_art_id);
	w.kv_str("B", f.b.last_seen_foe_art_id);
	w.end_obj();

	if ((flags & FC_FLAG_LOG) != 0) {
		w.key("plog");
		w.begin_arr();
		for (const fc::LogRow &r : res.log) {
			write_log_row(w, r);
		}
		w.end_arr();

		w.key("art_miss_summary");
		w.begin_obj();
		w.key("A");
		write_side_art_miss_summary(w, f.a);
		w.key("B");
		write_side_art_miss_summary(w, f.b);
		w.end_obj();
	}

	if ((flags & FC_FLAG_TELEMETRY) != 0) {
		w.key("clipped");
		w.begin_obj();
		w.key("A");
		write_int_map(w, f.a.clipped);
		w.key("B");
		write_int_map(w, f.b.clipped);
		w.end_obj();

		w.key("engine_counts");
		w.begin_obj();
		w.key("A");
		write_int_map(w, f.a.engine_counts);
		w.key("B");
		write_int_map(w, f.b.engine_counts);
		w.end_obj();

		w.key("effect_counts");
		w.begin_obj();
		w.key("A");
		write_int_map(w, f.a.effect_counts);
		w.key("B");
		write_int_map(w, f.b.effect_counts);
		w.end_obj();
	}

#ifdef FC_PROBE_ENABLED
	if ((flags & FC_FLAG_REPLAY) != 0) {
		w.key("replay_log");
		write_replay_log_json(w, f);
		w.key("replay_snaps");
		write_replay_snaps_json(w, f);
	}
#endif

	w.end_obj();
}

} // namespace fc_capi
