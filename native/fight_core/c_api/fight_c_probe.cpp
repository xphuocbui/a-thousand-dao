#include "fight_c_internal.hpp"

#include <algorithm>
#include <cstdint>
#include <memory>
#include <new>
#include <string>
#include <unordered_map>
#include <vector>

struct FcProbe {
	const FcProfile *pa = nullptr;
	const FcProfile *pb = nullptr;
	const FcConstants *pk = nullptr;
	int32_t flags = 0;
	std::unique_ptr<fc::Fight> fight;
	std::unordered_map<int32_t, std::string> extra_tag_names;
	std::unordered_map<uint64_t, std::string> extra_hash_names;
};

namespace {

using JVal = fc::json::JsonVal;
using JAdapter = fc::json::JsonValAdapter;
using JWriter = fc::json::JsonWriter;

inline bool parse_side_arg(const JVal &cmd, const char *key, int &out_si, std::string &err, int def = -1) {
	const JVal *v = cmd.find(key);
	if (v == nullptr || v->type == JVal::Type::NIL) {
		if (def >= 0) {
			out_si = def;
			return true;
		}
		err = std::string("missing side argument: ") + key;
		return false;
	}
	if (v->type == JVal::Type::INT || v->type == JVal::Type::DOUBLE) {
		int si = static_cast<int>(JAdapter::as_int(*v));
		if (si == 0 || si == 1) {
			out_si = si;
			return true;
		}
		err = std::string("invalid side index for ") + key + ": " + std::to_string(si);
		return false;
	}
	if (v->type == JVal::Type::STRING) {
		if (v->sval == "A" || v->sval == "a" || v->sval == "0") {
			out_si = 0;
			return true;
		}
		if (v->sval == "B" || v->sval == "b" || v->sval == "1") {
			out_si = 1;
			return true;
		}
		err = std::string("invalid side string for ") + key + ": " + v->sval;
		return false;
	}
	err = std::string("invalid side type for ") + key;
	return false;
}

inline double num_or(const JVal &d, const char *key, double def) {
	const JVal *v = d.find(key);
	if (v == nullptr || v->type == JVal::Type::NIL) {
		return def;
	}
	return JAdapter::as_double(*v);
}

inline int64_t int_or(const JVal &d, const char *key, int64_t def) {
	const JVal *v = d.find(key);
	if (v == nullptr || v->type == JVal::Type::NIL) {
		return def;
	}
	return JAdapter::as_int(*v);
}

inline bool bool_or(const JVal &d, const char *key, bool def) {
	const JVal *v = d.find(key);
	if (v == nullptr || v->type == JVal::Type::NIL) {
		return def;
	}
	return JAdapter::as_bool(*v);
}

inline std::string str_or(const JVal &d, const char *key, const std::string &def = std::string()) {
	const JVal *v = d.find(key);
	if (v == nullptr || v->type == JVal::Type::NIL) {
		return def;
	}
	return JAdapter::as_string(*v);
}

inline bool parse_reading_key(const std::string &s, fc::ReadKeyId &out) {
	if (s == "composed") {
		out = fc::RK_COMPOSED;
	} else if (s == "composed_time") {
		out = fc::RK_COMPOSED_TIME;
	} else if (s == "pressing") {
		out = fc::RK_PRESSING;
	} else if (s == "foe_pressed") {
		out = fc::RK_FOE_PRESSED;
	} else if (s == "since_act") {
		out = fc::RK_SINCE_ACT;
	} else if (s == "field_up") {
		out = fc::RK_FIELD_UP;
	} else if (s == "broken") {
		out = fc::RK_BROKEN;
	} else if (s == "wounded") {
		out = fc::RK_WOUNDED;
	} else {
		return false;
	}
	return true;
}

inline const char *ctx_kind_cstr(int ck) {
	switch (ck) {
		case fc::CK_ART: return "art";
		case fc::CK_BASIC: return "basic";
		case fc::CK_COMPANION: return "companion";
		case fc::CK_TRIGGER: return "trigger";
		case fc::CK_BUFF: return "buff";
		case fc::CK_DEBUFF: return "debuff";
		case fc::CK_CURSE: return "curse";
		case fc::CK_TICK: return "tick";
		case fc::CK_PULSE: return "pulse";
		case fc::CK_PHU_BAO: return "phu_bao";
		default: return "";
	}
}

inline int find_counter_idx(const fc::Side &s, uint64_t cid_hash) {
	for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
		if (s.p->counter_defs[i].id_hash == cid_hash) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

inline std::unordered_map<std::string, int> build_counter_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.counter_defs.size(); i++) {
		out[p.counter_defs[i].id] = static_cast<int>(i);
	}
	return out;
}

inline std::unordered_map<std::string, int> build_state_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.states.size(); i++) {
		out[p.states[i].id] = static_cast<int>(i);
	}
	return out;
}

inline std::unordered_map<std::string, int> build_meter_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.meters.size(); i++) {
		out[p.meters[i].id] = static_cast<int>(i);
	}
	return out;
}

inline std::string resolve_tag_name(const FcProbe &h, int32_t tid) {
	if (tid == fc::TAG_NONE || h.pk == nullptr) {
		return std::string();
	}
	const fc::Constants &k = h.pk->k;
	const std::string &dense = k.tag_name(tid);
	if (!dense.empty()) {
		return dense;
	}
	if (tid == k.tag_talisman) {
		return "talisman";
	}
	if (tid == k.tag_rekindled) {
		return "rekindled";
	}
	if (tid == k.tag_movement) {
		return "movement";
	}
	auto it = h.extra_tag_names.find(tid);
	if (it != h.extra_tag_names.end()) {
		return it->second;
	}
	return std::string();
}

inline std::string resolve_hash_name(const FcProbe &h, const fc::Side *s, uint64_t hv) {
	if (hv == 0ULL || hv == fc::EMPTY_STR_HASH) {
		return std::string();
	}
	if (s != nullptr && s->p != nullptr) {
		for (const fc::ArtDef &art : s->arts()) {
			if (art.id_hash == hv) {
				return art.id;
			}
			if (art.group_hash == hv) {
				return art.group;
			}
		}
		for (const fc::ArtDef &art : s->p->alt_arts) {
			if (art.id_hash == hv) {
				return art.id;
			}
			if (art.group_hash == hv) {
				return art.group;
			}
		}
		if (s->p->phu_bao.present && s->p->phu_bao.id_hash == hv) {
			return s->p->phu_bao.id;
		}
	}
	if (h.fight != nullptr) {
		const fc::Side *sides[2] = { &h.fight->a, &h.fight->b };
		for (int pi = 0; pi < 2; pi++) {
			const fc::Side *sd = sides[pi];
			const fc::Profile *p = sd->p;
			if (p == nullptr) {
				continue;
			}
			for (const fc::ArtDef &art : sd->arts()) {
				if (art.id_hash == hv) {
					return art.id;
				}
				if (art.group_hash == hv) {
					return art.group;
				}
			}
			for (const fc::ArtDef &art : p->alt_arts) {
				if (art.id_hash == hv) {
					return art.id;
				}
				if (art.group_hash == hv) {
					return art.group;
				}
			}
			for (const fc::CounterDef &cd : p->counter_defs) {
				if (cd.id_hash == hv) {
					return cd.id;
				}
			}
		}
		for (const fc::StatusDef &sd : h.fight->k.status) {
			if (sd.name_hash == hv) {
				return sd.name;
			}
		}
	}
	auto it = h.extra_hash_names.find(hv);
	if (it != h.extra_hash_names.end()) {
		return it->second;
	}
	return std::string();
}

inline bool resolve_art_arg(const FcProbe &h, const fc::Side &s, const JVal &cmd, fc::ArtDef &tmp_art,
		const fc::ArtDef *&out_art, std::string &err, bool require_art = false) {
	out_art = nullptr;
	const JVal *inline_art = cmd.find("art");
	if (inline_art != nullptr && inline_art->type == JVal::Type::OBJECT) {
		std::string aerr;
		if (!fc::pack::unpack_art_base<JAdapter>(h.fight->k, *inline_art, tmp_art, aerr)) {
			err = "inline art: " + aerr;
			return false;
		}
		out_art = &tmp_art;
		return true;
	}
	int art_idx = static_cast<int>(int_or(cmd, "art_idx", -1));
	if (art_idx >= 0) {
		if (static_cast<size_t>(art_idx) >= s.arts().size()) {
			err = "art_idx out of range";
			return false;
		}
		out_art = &s.arts()[static_cast<size_t>(art_idx)];
		return true;
	}
	if (require_art) {
		err = "missing art_idx or inline art";
		return false;
	}
	return true;
}

inline void write_batches(const FcProbe &h, JWriter &w, const std::vector<fc::StackBatch> &lst) {
	const fc::Constants &k = h.fight->k;
	w.begin_arr();
	for (const fc::StackBatch &b : lst) {
		w.begin_obj();
		w.kv_str("el", fc::at_checked(k.el_names, static_cast<size_t>(b.el)));
		w.kv_double("n", b.n);
		w.kv_int("until", b.until);
		w.kv_int("src_idx", b.src_idx);
		w.kv_int("length", b.length);
		w.kv_double("power", b.power);
		w.kv_str("mark", resolve_tag_name(h, b.mark));
		w.end_obj();
	}
	w.end_arr();
}

inline void write_statuses(const FcProbe &h, JWriter &w, const fc::Side &s) {
	const fc::Constants &k = h.fight->k;
	w.begin_obj();
	for (int i = 0; i < s.n_order; i++) {
		int sid = s.order[i];
		const fc::StatusState &stt = s.sts[sid];
		if (!stt.present) {
			continue;
		}
		w.key(k.status[static_cast<size_t>(sid)].name);
		w.begin_obj();
		w.kv_double("stacks", stt.stacks);
		w.kv_int("until", stt.until);
		w.kv_int("src_idx", stt.src_idx);
		w.kv_int("layer", stt.layer);
		w.kv_bool("crossing", stt.crossing);
		w.kv_bool("no_lockout", stt.no_lockout);
		w.kv_bool("fast", stt.fast);
		if (stt.cleanse_resist > 0.0) {
			w.kv_double("cleanse_resist", stt.cleanse_resist);
		}
		w.kv_str("tag", stt.has_tag ? resolve_tag_name(h, stt.tag) : std::string());
		if (!stt.by_dtype.empty()) {
			w.key("by_dtype");
			w.begin_obj();
			for (const fc::StatusState::DtypeEntry &de : stt.by_dtype) {
				if (de.dtype >= 0 && static_cast<size_t>(de.dtype) < k.dt_names.size()) {
					w.key(k.dt_names[static_cast<size_t>(de.dtype)]);
					w.begin_obj();
					w.kv_double("stacks", de.stacks);
					w.kv_int("until", de.until);
					w.end_obj();
				}
			}
			w.end_obj();
		}
		if (stt.stored != 0.0 || sid == k.sid_internal_injury) {
			w.kv_double("stored", stt.stored);
			w.kv_double("every", stt.every);
			w.kv_int("next_release", stt.next_release);
		}
		if (!stt.each.empty()) {
			w.key("each");
			w.begin_arr();
			for (const fc::StatusState::StackTimer &bt : stt.each) {
				w.begin_obj();
				w.kv_double("stacks", bt.stacks);
				w.kv_int("until", bt.until);
				w.end_obj();
			}
			w.end_arr();
		}
		w.end_obj();
	}
	w.end_obj();
}

inline void write_meters_permille(JWriter &w, const fc::Side &s) {
	w.begin_obj();
	if (s.p != nullptr) {
		for (size_t i = 0; i < s.p->meters.size() && i < s.meters.size(); i++) {
			w.key(s.p->meters[i].id);
			w.val_int(s.meters[i]);
		}
	}
	w.end_obj();
}

inline void write_summons(const FcProbe &h, JWriter &w, const fc::Side &s) {
	const fc::Constants &k = h.fight->k;
	w.begin_arr();
	for (const fc::SummonState &sm : s.summons) {
		w.begin_obj();
		w.kv_int("id", static_cast<int64_t>(sm.id));
		w.kv_double("c", sm.c);
		w.kv_str("dtype", (sm.dtype >= 0 && static_cast<size_t>(sm.dtype) < k.dt_names.size())
				? k.dt_names[static_cast<size_t>(sm.dtype)] : std::string());
		w.kv_int("cd_ms", sm.cd_ms);
		w.kv_int("next_ms", sm.next_ms);
		w.kv_int("until_ms", sm.until_ms);
		w.kv_double("base_cd", sm.base_cd);
		w.end_obj();
	}
	w.end_arr();
}

inline void write_fire_log(const FcProbe &h, JWriter &w, const fc::Side &s) {
	w.begin_arr();
	for (const fc::FireLogEntry &fl : s.fire_log) {
		w.begin_obj();
		w.kv_int("t", fl.t);
		w.kv_str("art_id", resolve_hash_name(h, &s, fl.art_id_hash));
		w.kv_str("group", resolve_hash_name(h, &s, fl.group_hash));
		w.key("tags");
		w.begin_arr();
		for (int i = 0; i < fl.n_tags; i++) {
			w.val_str(resolve_tag_name(h, fl.tags[i]));
		}
		w.end_arr();
		w.end_obj();
	}
	w.end_arr();
}

inline void write_side_state(const FcProbe &h, JWriter &w, fc::Side &s) {
	const fc::Constants &k = h.fight->k;
	w.begin_obj();
	w.kv_char("label", s.label);
	w.kv_double("hp", s.hp);
	w.kv_double("hp_max", s.hp_max);
	w.kv_double("qi", s.qi);
	w.kv_double("qi_max", h.fight->qi_max(s));
	w.kv_double("qi_use", h.fight->qi_use(s));
	w.kv_double("qi_base", s.qi_base);
	w.kv_double("u", s.u);
	w.kv_double("u_att", s.u_att);
	w.kv_double("U_att", s.u_att);
	w.kv_double("g", s.g);

	w.key("ready");
	w.begin_arr();
	for (int64_t r : s.ready) {
		w.val_int(r);
	}
	w.end_arr();

	w.key("charges");
	w.begin_arr();
	for (int c : s.charges) {
		w.val_int(c);
	}
	w.end_arr();

	w.key("fired");
	w.begin_arr();
	for (int fv : s.fired) {
		w.val_int(fv);
	}
	w.end_arr();

	w.key("step");
	w.begin_arr();
	for (int stp : s.step) {
		w.val_int(stp);
	}
	w.end_arr();

	w.key("art_stock");
	w.begin_arr();
	for (int stk : s.art_stock) {
		w.val_int(stk);
	}
	w.end_arr();

	w.kv_int("basic_ready", s.basic_ready);
	w.key("comp_ready");
	w.begin_arr();
	for (int64_t cr : s.comp_ready) {
		w.val_int(cr);
	}
	w.end_arr();

	w.kv_bool("down", s.down);
	w.kv_bool("fled", s.fled);
	w.kv_bool("crossed", s.crossed);
	w.kv_double("body_bar", s.body_bar);
	w.kv_double("sward", s.sward);
	w.kv_double("sward_peak", s.sward_peak);

	w.key("wshields");
	w.begin_arr();
	for (const fc::ShieldState &sh : s.wshields) {
		w.begin_obj();
		w.kv_double("size", sh.def.size);
		w.kv_bool("standing", sh.def.standing);
		w.kv_int("pieces", sh.def.pieces);
		w.kv_double("floor_share", sh.def.floor_share);
		w.kv_double("left", sh.left);
		w.kv_int("quiet_since", sh.quiet_since);
		w.kv_int("pieces_left", sh.pieces_left);
		w.end_obj();
	}
	w.end_arr();

	w.key("xwards");
	w.begin_arr();
	for (const fc::WardState &xw : s.xwards) {
		w.begin_obj();
		w.kv_int("model", xw.def ? xw.def->model : -1);
		w.kv_bool("up", xw.up);
		w.kv_int("until", xw.until);
		w.kv_int("ready", xw.ready);
		w.kv_int("paid_hit", xw.paid_hit);
		w.end_obj();
	}
	w.end_arr();

	w.key("buffs");
	write_batches(h, w, s.buffs);
	w.key("debuffs");
	write_batches(h, w, s.debuffs);
	w.key("statuses");
	write_statuses(h, w, s);

	w.key("lockouts");
	w.begin_obj();
	for (size_t sid = 0; sid < k.status.size(); sid++) {
		if (s.lockouts[sid] >= 0) {
			w.key(k.status[sid].name);
			w.val_int(s.lockouts[sid]);
		}
	}
	w.end_obj();

	w.kv_int("decoys", s.decoys);
	w.kv_int("avoided", s.avoided);
	w.kv_int("refusals_left", s.refusals_left);
	w.kv_bool("reflected", s.reflected);
	w.kv_str("state", s.state_idx >= 0 ? s.p->states[static_cast<size_t>(s.state_idx)].id : std::string());
	w.kv_int("state_since", s.state_since);
	w.kv_bool("pill_used", s.pill_used);
	w.kv_bool("pill_doubled", s.pill_doubled);
	w.kv_double("life_cost_years", s.life_cost_years);
	w.kv_bool("window_on", s.window_on);
	w.key("window");
	if (!s.window_on) {
		w.val_null();
	} else {
		w.begin_obj();
		w.kv_bool("on", true);
		w.kv_int("until", s.window_until);
		w.kv_int("next", s.window_next);
		w.kv_int("every", s.window_every);
		w.kv_bool("used", s.window_used);
		w.end_obj();
	}

	w.key("protect");
	w.begin_obj();
	for (int e = 0; e < k.nel && e < fc::MAXEL; e++) {
		const fc::ProtectRule &pr = s.protect[e];
		if (!pr.active) {
			continue;
		}
		w.key(k.el_names[static_cast<size_t>(e)]);
		w.begin_obj();
		w.kv_bool("active", pr.active);
		w.key("for_first");
		if (pr.has_for_first) {
			w.val_double(pr.for_first);
		} else {
			w.val_null();
		}
		w.kv_bool("swap_buff", pr.swap_buff);
		w.end_obj();
	}
	w.end_obj();

	w.key("banked");
	w.begin_arr();
	for (const fc::Banked &bk : s.banked) {
		w.begin_obj();
		if (s.p != nullptr && bk.eff_idx < s.p->effects.size()) {
			const fc::EffectDef &ed = s.p->effects[bk.eff_idx];
			w.kv_str("id", ed.id);
			w.kv_str("until", fc::event_id_cstr(ed.held_until));
		} else {
			w.kv_str("id", "");
			w.kv_str("until", "");
		}
		w.kv_double("n", bk.n);
		w.end_obj();
	}
	w.end_arr();
	w.kv_int("banked_count", static_cast<int64_t>(s.banked.size()));

	w.kv_double("trig_dmg", s.trig_dmg);
	w.kv_int("trig_count", s.trig_count);
	w.kv_int("last_art", s.last_art);
	w.kv_int("pb_ready", s.pb_ready);
	w.kv_int("pb_windup_until", s.pb_windup_until);
	w.kv_int("pb_uses_left", s.pb_uses_left);
	w.kv_int("pb_charges_used", s.pb_charges_used);
	w.kv_double("pb_blood_hp_paid", s.pb_blood_hp_paid);

	w.key("pb_non_fire_reasons");
	w.begin_arr();
	for (const std::string &rsn : s.pb_non_fire_reasons) {
		w.val_str(rsn);
	}
	w.end_arr();

	w.key("talisman_non_fire_reasons");
	w.begin_arr();
	for (const std::string &rsn : s.talisman_non_fire_reasons) {
		w.val_str(rsn);
	}
	w.end_arr();

	w.key("meters");
	write_meters_permille(w, s);

	w.key("soul_charges");
	w.begin_arr();
	for (int64_t sc : s.soul_charges) {
		w.val_int(sc);
	}
	w.end_arr();

	w.key("curse_charges");
	w.begin_arr();
	for (int64_t cc : s.curse_charges) {
		w.val_int(cc);
	}
	w.end_arr();

	w.key("summons");
	write_summons(h, w, s);

	w.key("counters");
	w.begin_obj();
	for (size_t ci = 0; ci < s.p->counter_defs.size(); ci++) {
		const fc::CounterDef &cd = s.p->counter_defs[ci];
		w.key(cd.id);
		if (cd.each_for != 0.0) {
			auto &times = fc::at_checked(s.counter_times, ci);
			fc::EffectRunner::prune_live_times(times, h.fight->t);
			w.val_double(static_cast<double>(times.size()));
		} else {
			w.val_double(fc::at_checked(s.counters, ci));
		}
	}
	for (const fc::ExtraCounter &ec : s.extra_counters) {
		std::string name = resolve_hash_name(h, &s, ec.id_hash);
		if (!name.empty()) {
			w.key(name);
			w.val_double(ec.val);
		}
	}
	w.end_obj();

	w.key("counter_times");
	w.begin_obj();
	for (size_t ci = 0; ci < s.p->counter_defs.size() && ci < s.counter_times.size(); ci++) {
		const fc::CounterDef &cd = s.p->counter_defs[ci];
		if (cd.each_for != 0.0 || !s.counter_times[ci].empty()) {
			w.key(cd.id);
			w.begin_arr();
			for (int64_t ts : s.counter_times[ci]) {
				w.val_int(ts);
			}
			w.end_arr();
		}
	}
	w.end_obj();

	w.key("fire_log");
	write_fire_log(h, w, s);

	w.kv_double("tam_ma", s.tam_ma);
	w.kv_double("ts_spent", s.ts_spent);
	w.kv_int("soul_ready", s.soul_ready);
	w.kv_double("dealt", s.dealt);
	w.kv_double("direct_dmg", s.direct_dmg);
	w.kv_double("spent", s.spent);
	w.kv_double("fat", s.fat);
	w.kv_double("healed", s.healed);
	w.kv_double("ward_paid", s.ward_paid);
	w.kv_double("last_cost", s.last_cost);
	w.kv_double("hp_paid", s.hp_paid);
	w.kv_int("dry_at_ms", s.dry_at_ms);
	w.kv_int("channel_until", s.channel_until);
	w.kv_double("channel_e", s.channel_e);
	w.kv_int("t_act", s.t_act);
	w.kv_int("t_move", s.t_move);
	w.kv_int("last_hit_t", s.last_hit_t);
	w.kv_bool("using_alt_loadout", s.using_alt_loadout);
	w.kv_str("last_seen_foe_art_id", s.last_seen_foe_art_id);
	w.kv_double("deferred_hp_cost", s.deferred_hp_cost);
	w.key("art_ids");
	w.begin_arr();
	for (const fc::ArtDef &a : s.arts()) {
		w.val_str(a.id);
	}
	w.end_arr();
	w.key("art_removed");
	w.begin_arr();
	for (uint8_t rem : s.art_removed) {
		w.val_int(static_cast<int64_t>(rem));
	}
	w.end_arr();
	w.key("ground_tags");
	w.begin_arr();
	for (const fc::TimedTag &tt : s.ground_tags) {
		if (tt.until_ms < 0 || tt.until_ms > h.fight->t) {
			w.begin_obj();
			w.kv_int("tag_id", tt.tag_id);
			w.kv_str("tag", resolve_tag_name(h, tt.tag_id));
			w.kv_int("until_ms", tt.until_ms);
			w.end_obj();
		}
	}
	w.end_arr();

	w.key("plog");
	w.begin_arr();
	for (const fc::LogRow &r : h.fight->log) {
		fc_capi::write_log_row(w, r);
	}
	w.end_arr();

	w.end_obj();
}

#ifdef FC_PROBE_ENABLED
inline void write_event_trace_ctx(const FcProbe &h, JWriter &w, const fc::Context &ctx) {
	const fc::Constants &k = h.fight->k;
	w.begin_obj();
	w.kv_double("amount", ctx.amount);
	w.kv_double("share", ctx.share);
	w.kv_double("overflow", ctx.overflow);
	w.kv_double("cost", ctx.cost);
	w.kv_double("hp_paid_share", ctx.hp_paid_share);
	w.kv_double("stacks", ctx.stacks);
	w.kv_double("qi", ctx.qi);
	w.kv_double("rekindled", ctx.rekindled);
	w.kv_double("stance_ward", ctx.stance_ward);
	w.kv_double("talisman_ward", ctx.talisman_ward);
	w.kv_double("in_turn", ctx.in_turn);
	w.kv_double("movement", ctx.movement);
	w.kv_double("step", ctx.step);
	w.kv_double("grade", ctx.grade);
	w.kv_double("failed", ctx.failed);
	w.kv_double("reflected", ctx.reflected);
	w.kv_int("slot", ctx.slot);
	w.kv_bool("is_crit", ctx.is_crit);
	w.kv_bool("crit", ctx.is_crit);
	w.kv_bool("stopped", ctx.stopped);
	w.kv_bool("emitted", ctx.emitted);
	w.kv_bool("pass_shields", ctx.pass_shields);
	w.kv_bool("strip", ctx.strip);
	if (ctx.dtype >= 0 && static_cast<size_t>(ctx.dtype) < k.dt_names.size()) {
		w.kv_str("dtype", k.dt_names[static_cast<size_t>(ctx.dtype)]);
	}
	if (ctx.has_element && ctx.element >= 0 && static_cast<size_t>(ctx.element) < k.el_names.size()) {
		w.kv_str("element", k.el_names[static_cast<size_t>(ctx.element)]);
	}
	if (ctx.kind != fc::CK_NONE) {
		w.kv_str("kind", ctx_kind_cstr(ctx.kind));
	}
	if (ctx.art_id_hash != 0ULL && ctx.art_id_hash != fc::EMPTY_STR_HASH) {
		std::string nm = h.fight->resolve_art_id_name(ctx.art_id_hash);
		if (nm.empty()) {
			nm = resolve_hash_name(h, nullptr, ctx.art_id_hash);
		}
		if (!nm.empty()) {
			w.kv_str("art_id", nm);
		}
	}
	if (ctx.status_hash != 0ULL && ctx.status_hash != fc::EMPTY_STR_HASH) {
		std::string nm = h.fight->resolve_status_name(ctx.status_hash);
		if (nm.empty()) {
			nm = resolve_hash_name(h, nullptr, ctx.status_hash);
		}
		if (!nm.empty()) {
			w.kv_str("status", nm);
		}
	}
	if (ctx.source_hash != 0ULL && ctx.source_hash != fc::EMPTY_STR_HASH) {
		std::string nm = resolve_hash_name(h, nullptr, ctx.source_hash);
		if (!nm.empty()) {
			w.kv_str("source", nm);
		}
	}
	if (ctx.group_hash != 0ULL && ctx.group_hash != fc::EMPTY_STR_HASH) {
		std::string nm = resolve_hash_name(h, nullptr, ctx.group_hash);
		if (!nm.empty()) {
			w.kv_str("group", nm);
		}
	}
	w.key("tags");
	w.begin_arr();
	for (int i = 0; i < ctx.n_tags; i++) {
		w.val_str(resolve_tag_name(h, ctx.tags[i]));
	}
	w.end_arr();
	w.end_obj();
}
#endif

inline bool set_batches(FcProbe &h, fc::Side &s, const JVal &arr, bool is_buff, std::string &err) {
	if (arr.type != JVal::Type::ARRAY) {
		err = "batches must be an array";
		return false;
	}
	auto &dst = is_buff ? s.buffs : s.debuffs;
	dst.clear();
	for (const JVal &item : arr.arr) {
		fc::StackBatch b;
		b.id = s.next_batch_id++;
		if (item.type == JVal::Type::OBJECT) {
			std::string el_s = str_or(item, "el");
			int e = fc::pack::index_of_name(h.fight->k.el_names, el_s);
			if (e < 0) {
				err = "unknown element in batch: " + el_s;
				return false;
			}
			b.el = e;
			b.n = num_or(item, "n", 1.0);
			const JVal *uv = item.find("until");
			b.until = (uv == nullptr || uv->type == JVal::Type::NIL) ? -1 : JAdapter::as_int(*uv);
			b.src_idx = static_cast<int>(int_or(item, "src_idx", is_buff ? s.idx : (1 - s.idx)));
			const JVal *lv = item.find("length");
			b.length = (lv == nullptr || lv->type == JVal::Type::NIL)
					? (b.until == -1 ? -1 : std::max<int64_t>(0, b.until - h.fight->t))
					: JAdapter::as_int(*lv);
			b.power = num_or(item, "power", s.p->stack_power[is_buff ? 0 : 1][e]);
			std::string mk = str_or(item, "mark");
			if (!mk.empty()) {
				b.mark = h.fight->k.intern_tag(mk);
				if (b.mark < 0 && b.mark != fc::TAG_NONE) {
					h.extra_tag_names[b.mark] = mk;
				}
			}
		} else if (item.type == JVal::Type::ARRAY && item.arr.size() >= 2) {
			// Supports Python engine.py tuple format: [el, n, until, src_idx, length]
			std::string el_s = JAdapter::as_string(item.arr[0]);
			int e = fc::pack::index_of_name(h.fight->k.el_names, el_s);
			if (e < 0) {
				err = "unknown element in batch: " + el_s;
				return false;
			}
			b.el = e;
			b.n = JAdapter::as_double(item.arr[1]);
			b.until = (item.arr.size() >= 3 && item.arr[2].type != JVal::Type::NIL)
					? JAdapter::as_int(item.arr[2])
					: -1;
			if (item.arr.size() >= 4 && item.arr[3].type != JVal::Type::NIL) {
				if (item.arr[3].type == JVal::Type::STRING) {
					b.src_idx = (item.arr[3].sval == "B" || item.arr[3].sval == "b") ? 1 : 0;
				} else {
					b.src_idx = static_cast<int>(JAdapter::as_int(item.arr[3]));
				}
			} else {
				b.src_idx = is_buff ? s.idx : (1 - s.idx);
			}
			b.length = (item.arr.size() >= 5 && item.arr[4].type != JVal::Type::NIL)
					? JAdapter::as_int(item.arr[4])
					: (b.until == -1 ? -1 : std::max<int64_t>(0, b.until - h.fight->t));
			b.power = s.p->stack_power[is_buff ? 0 : 1][e];
		} else {
			err = "batch entry must be an object or array";
			return false;
		}
		dst.push_back(b);
	}
	if (is_buff) {
		h.fight->touch_buffs(s);
	} else {
		h.fight->touch_debuffs(s);
	}
	return true;
}

inline void seed_common_hash_names(std::unordered_map<uint64_t, std::string> &dst) {
	static const char *kCommon[] = {
		"leech", "regen", "art", "basic", "companion", "trigger", "phu_bao", "tick", "pill", "ward", "cleanse",
		"heal", "drain", "reflect", "return"
	};
	for (const char *s : kCommon) {
		dst.emplace(fc::fnv1a_64(s), s);
	}
}

} // namespace

extern "C" {

FC_API FcProbe *fc_probe_create(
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
#endif
	std::string err;
	if (!fc_capi::parse_setup_json(k->k, setup_json, opt.setup, err)) {
		fc_capi::set_err(err_out, err);
		return nullptr;
	}

	FcProbe *h = new (std::nothrow) FcProbe();
	if (h == nullptr) {
		fc_capi::set_err(err_out, "out of memory");
		return nullptr;
	}
	h->pa = a;
	h->pb = b;
	h->pk = k;
	h->flags = flags;
	seed_common_hash_names(h->extra_hash_names);
	for (const auto &kv : a->hash_names) {
		h->extra_hash_names.emplace(kv.first, kv.second);
	}
	for (const auto &kv : b->hash_names) {
		h->extra_hash_names.emplace(kv.first, kv.second);
	}
	h->fight = std::make_unique<fc::Fight>(a->p, b->p, k->k, seed, opt);
	// Interactive probe callers may invoke read("own.since.*"), do(), or fire_event() on effect-less builds.
	h->fight->fx = true;
	return h;
}

FC_API void fc_probe_free(FcProbe *h) {
	delete h;
}

FC_API char *fc_probe_call(FcProbe *h, const char *cmd_json, char **err_out) {
	fc_capi::clear_err(err_out);
	if (h == nullptr || !h->fight) {
		fc_capi::set_err(err_out, "probe handle is null or uninitialized");
		return nullptr;
	}
	JVal cmd;
	std::string err;
	if (!fc::json::parse_json(cmd_json, cmd, err)) {
		fc_capi::set_err(err_out, err);
		return nullptr;
	}
	if (cmd.type != JVal::Type::OBJECT) {
		fc_capi::set_err(err_out, "probe command must be a JSON object");
		return nullptr;
	}
	std::string op = str_or(cmd, "op");
	if (op.empty()) {
		fc_capi::set_err(err_out, "probe command missing 'op'");
		return nullptr;
	}

	fc::Fight &f = *h->fight;
	JWriter w(512);
	w.begin_obj();
	w.kv_bool("ok", true);
	w.key("result");

	auto fail = [&](const std::string &msg) -> char * {
		fc_capi::set_err(err_out, msg);
		return nullptr;
	};

	auto finish = [&]() -> char * {
		w.end_obj();
		char *out = fc_capi::dup_str(w.buf);
		if (out == nullptr) {
			fc_capi::set_err(err_out, "out of memory");
		}
		return out;
	};

	// ---------------- Lifecycle / Run / Log / Clock / Tags ----------------
	if (op == "run") {
		fc::Result res = f.run();
		int32_t eff_flags = h->flags;
		if (f.log_enabled) {
			eff_flags |= FC_FLAG_LOG;
		}
		if (f.track_telemetry) {
			eff_flags |= FC_FLAG_TELEMETRY;
		}
#ifdef FC_PROBE_ENABLED
		if (f.record_replay) {
			eff_flags |= FC_FLAG_REPLAY;
		}
#endif
		fc_capi::write_result_json(w, f, res, eff_flags);
		return finish();
	}

	if (op == "log_rows" || op == "get_plog") {
		w.begin_arr();
		for (const fc::LogRow &r : f.log) {
			fc_capi::write_log_row(w, r);
		}
		w.end_arr();
		return finish();
	}

	if (op == "set_log_enabled") {
		f.log_enabled = bool_or(cmd, "value", bool_or(cmd, "enabled", true));
		w.val_null();
		return finish();
	}

	if (op == "clear_plog") {
		f.log.clear();
		w.val_null();
		return finish();
	}

	if (op == "get_t") {
		w.val_int(f.t);
		return finish();
	}

	if (op == "set_t" || op == "t") {
		if (cmd.find("ms") != nullptr) {
			f.t = int_or(cmd, "ms", 0);
		} else if (cmd.find("t") != nullptr) {
			f.t = int_or(cmd, "t", 0);
		} else {
			f.t = int_or(cmd, "value", 0);
		}
		w.val_null();
		return finish();
	}

	if (op == "set_no_heal") {
		f.no_heal = bool_or(cmd, "value", bool_or(cmd, "v", false));
		w.val_null();
		return finish();
	}

	if (op == "get_tags") {
		w.begin_arr();
		for (int32_t tid : f.tags) {
			w.val_str(resolve_tag_name(*h, tid));
		}
		w.end_arr();
		return finish();
	}

	if (op == "set_tags" || op == "tags") {
		const JVal *tv = cmd.find("tags");
		if (tv == nullptr) {
			tv = cmd.find("value");
		}
		if (tv == nullptr || tv->type != JVal::Type::ARRAY) {
			return fail("set_tags requires 'tags' array");
		}
		f.tags.clear();
		f.tags.reserve(tv->arr.size());
		for (const JVal &elem : tv->arr) {
			std::string ts = JAdapter::as_string(elem);
			if (ts.empty()) {
				continue;
			}
			int32_t tid = f.k.intern_tag(ts);
			if (tid != fc::TAG_NONE) {
				if (tid < 0) {
					h->extra_tag_names[tid] = ts;
				}
				if (std::find(f.tags.begin(), f.tags.end(), tid) == f.tags.end()) {
					f.tags.push_back(tid);
				}
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "reset_hit_id") {
		f.hit_id++;
		w.val_int(f.hit_id);
		return finish();
	}

	// ---------------- RNG & Event Trace ----------------
	if (op == "get_rng_state") {
		w.begin_obj();
		w.kv_str("state", std::to_string(f.rng.state));
		w.kv_str("inc", std::to_string(f.rng.inc));
#ifdef FC_PROBE_ENABLED
		w.kv_uint("draws", f.rng.draw_count());
		w.kv_uint("scripted_pos", static_cast<uint64_t>(f.rng.scripted_pos));
		w.kv_bool("underrun", f.rng.had_underrun());
#endif
		w.end_obj();
		return finish();
	}

	if (op == "rng_seed" || op == "set_rng_seed") {
		int64_t sd = int_or(cmd, "seed", int_or(cmd, "value", 0));
		f.rng.seed(static_cast<uint64_t>(sd));
		w.val_null();
		return finish();
	}

#ifdef FC_PROBE_ENABLED
	if (op == "rng_set_rolls") {
		const JVal *rv = cmd.find("rolls");
		if (rv == nullptr || rv->type != JVal::Type::ARRAY) {
			return fail("rng_set_rolls requires 'rolls' array");
		}
		std::vector<float> rolls;
		rolls.reserve(rv->arr.size());
		for (const JVal &elem : rv->arr) {
			rolls.push_back(static_cast<float>(JAdapter::as_double(elem)));
		}
		bool strict = bool_or(cmd, "strict", false);
		f.rng.set_scripted(rolls, strict);
		w.val_null();
		return finish();
	}

	if (op == "rng_clear_rolls") {
		f.rng.clear_scripted();
		w.val_null();
		return finish();
	}

	if (op == "rng_draws") {
		w.val_uint(f.rng.draw_count());
		return finish();
	}

	if (op == "rng_underrun") {
		w.val_bool(f.rng.had_underrun());
		return finish();
	}

	if (op == "event_trace_enable") {
		bool en = bool_or(cmd, "enabled", bool_or(cmd, "value", true));
		f.record_events = en;
		if (en) {
			f.fx = true;
		}
		w.val_null();
		return finish();
	}

	if (op == "get_event_trace") {
		w.begin_arr();
		for (const fc::EventTraceEntry &et : f.event_trace) {
			w.begin_obj();
			w.kv_int("t", et.t_ms);
			w.kv_str("side", et.side_idx == 0 ? "A" : "B");
			w.kv_int("side_idx", et.side_idx);
			w.kv_str("event", et.event_name);
			w.key("ev");
			write_event_trace_ctx(*h, w, et.ctx);
			w.end_obj();
		}
		w.end_arr();
		return finish();
	}

	if (op == "clear_event_trace") {
		f.event_trace.clear();
		w.val_null();
		return finish();
	}
#endif // FC_PROBE_ENABLED

	// ---------------- Side State Snapshot & Getters ----------------
	if (op == "get_side_state") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_side_state(*h, w, f.side(si));
		return finish();
	}

	if (op == "get_counter") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
		fc::Side &s = f.side(si);
		uint64_t hv = fc::fnv1a_64(cid);
		int ci = find_counter_idx(s, hv);
		double val = 0.0;
		if (ci >= 0) {
			const fc::CounterDef &cd = fc::at_checked(s.p->counter_defs, static_cast<size_t>(ci));
			if (cd.each_for != 0.0) {
				auto &times = fc::at_checked(s.counter_times, static_cast<size_t>(ci));
				fc::EffectRunner::prune_live_times(times, f.t);
				val = static_cast<double>(times.size());
			} else {
				val = fc::at_checked(s.counters, static_cast<size_t>(ci));
			}
		} else {
			for (const fc::ExtraCounter &ec : s.extra_counters) {
				if (ec.id_hash == hv) {
					val = ec.val;
					break;
				}
			}
		}
		w.val_double(val);
		return finish();
	}

	if (op == "get_counter_times") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
		fc::Side &s = f.side(si);
		int ci = find_counter_idx(s, fc::fnv1a_64(cid));
		w.begin_arr();
		if (ci >= 0 && static_cast<size_t>(ci) < s.counter_times.size()) {
			for (int64_t ts : s.counter_times[static_cast<size_t>(ci)]) {
				w.val_int(ts);
			}
		}
		w.end_arr();
		return finish();
	}

	if (op == "get_fire_log") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_fire_log(*h, w, f.side(si));
		return finish();
	}

	if (op == "get_meters") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_meters_permille(w, f.side(si));
		return finish();
	}

	if (op == "get_sward") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		w.val_double(f.side(si).sward);
		return finish();
	}

	if (op == "get_decoys") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		w.val_int(f.side(si).decoys);
		return finish();
	}

	if (op == "get_soul_charges") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		w.begin_arr();
		for (int64_t sc : f.side(si).soul_charges) {
			w.val_int(sc);
		}
		w.end_arr();
		return finish();
	}

	if (op == "get_curse_charges") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		w.begin_arr();
		for (int64_t cc : f.side(si).curse_charges) {
			w.val_int(cc);
		}
		w.end_arr();
		return finish();
	}

	if (op == "get_summons") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_summons(*h, w, f.side(si));
		return finish();
	}

	if (op == "get_statuses") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_statuses(*h, w, f.side(si));
		return finish();
	}

	if (op == "get_buffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_batches(*h, w, f.side(si).buffs);
		return finish();
	}

	if (op == "get_debuffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		write_batches(*h, w, f.side(si).debuffs);
		return finish();
	}

	// ---------------- Side State Setters ----------------
	if (op == "set_hp" || op == "set_side_hp" || op == "hp") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).hp = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		w.val_null();
		return finish();
	}

	if (op == "set_hp_max" || op == "set_side_hp_max" || op == "hp_max") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).hp_max = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		w.val_null();
		return finish();
	}

	if (op == "set_qi" || op == "set_side_qi" || op == "qi") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).qi = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		w.val_null();
		return finish();
	}

	if (op == "set_down" || op == "set_side_down" || op == "down") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).down = bool_or(cmd, "value", bool_or(cmd, "v", false));
		w.val_null();
		return finish();
	}

	if (op == "set_fled") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).fled = bool_or(cmd, "value", bool_or(cmd, "v", false));
		w.val_null();
		return finish();
	}

	if (op == "set_ready" || op == "set_side_ready" || op == "ready") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		const JVal *arr = cmd.find("ready");
		if (arr == nullptr) {
			const JVal *val = cmd.find("value");
			if (val != nullptr && val->type == JVal::Type::ARRAY) {
				arr = val;
			}
		}
		if (arr != nullptr && arr->type == JVal::Type::ARRAY) {
			for (size_t i = 0; i < arr->arr.size() && i < s.ready.size(); i++) {
				s.ready[i] = JAdapter::as_int(arr->arr[i]);
			}
		} else {
			int slot = static_cast<int>(int_or(cmd, "slot", 0));
			int64_t ms_v = int_or(cmd, "ms", int_or(cmd, "value", 0));
			if (slot >= 0 && static_cast<size_t>(slot) < s.ready.size()) {
				s.ready[static_cast<size_t>(slot)] = ms_v;
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_basic_ready" || op == "set_side_basic_ready" || op == "basic_ready") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).basic_ready = int_or(cmd, "ms", int_or(cmd, "value", 0));
		w.val_null();
		return finish();
	}

	if (op == "set_comp_ready" || op == "set_side_comp_ready" || op == "comp_ready") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		const JVal *arr = cmd.find("comp_ready");
		if (arr == nullptr) {
			const JVal *val = cmd.find("value");
			if (val != nullptr && val->type == JVal::Type::ARRAY) {
				arr = val;
			}
		}
		if (arr != nullptr && arr->type == JVal::Type::ARRAY) {
			for (size_t i = 0; i < arr->arr.size() && i < s.comp_ready.size(); i++) {
				s.comp_ready[i] = JAdapter::as_int(arr->arr[i]);
			}
		} else {
			int idx = static_cast<int>(int_or(cmd, "idx", 0));
			int64_t ms_v = int_or(cmd, "ms", int_or(cmd, "value", 0));
			if (idx >= 0 && static_cast<size_t>(idx) < s.comp_ready.size()) {
				s.comp_ready[static_cast<size_t>(idx)] = ms_v;
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_t_act" || op == "set_side_t_act" || op == "t_act") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).t_act = int_or(cmd, "ms", int_or(cmd, "value", -1));
		w.val_null();
		return finish();
	}

	if (op == "set_t_move" || op == "set_side_t_move" || op == "t_move") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).t_move = int_or(cmd, "ms", int_or(cmd, "value", -1));
		w.val_null();
		return finish();
	}

	if (op == "set_direct_dmg" || op == "set_side_direct_dmg" || op == "direct_dmg") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).direct_dmg = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		w.val_null();
		return finish();
	}

	if (op == "set_last_art" || op == "set_side_last_art" || op == "last_art") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).last_art = static_cast<int>(int_or(cmd, "slot", int_or(cmd, "value", -1)));
		w.val_null();
		return finish();
	}

	if (op == "set_decoys" || op == "decoys") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.side(si).decoys = static_cast<int>(int_or(cmd, "value", int_or(cmd, "v", 0)));
		w.val_null();
		return finish();
	}

	if (op == "set_window" || op == "window") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		const JVal *wv = cmd.find("window");
		if (wv != nullptr && wv->type == JVal::Type::NIL) {
			s.window_on = false;
		} else {
			const JVal &src = (wv != nullptr && wv->type == JVal::Type::OBJECT) ? *wv : cmd;
			s.window_on = bool_or(src, "on", true);
			if (src.find("until") != nullptr) {
				s.window_until = int_or(src, "until", s.window_until);
			}
			if (src.find("next") != nullptr) {
				s.window_next = int_or(src, "next", s.window_next);
			}
			if (src.find("every") != nullptr) {
				s.window_every = int_or(src, "every", s.window_every);
			}
			if (src.find("used") != nullptr) {
				s.window_used = bool_or(src, "used", s.window_used);
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_wshield_left" || op == "set_side_shield_left" || op == "wshield_left") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		int idx = static_cast<int>(int_or(cmd, "idx", 0));
		double v = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		if (idx >= 0 && static_cast<size_t>(idx) < s.wshields.size()) {
			s.wshields[static_cast<size_t>(idx)].left = v;
		}
		w.val_null();
		return finish();
	}

	if (op == "set_body_bar" || op == "set_side_body_bar") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		double bv = num_or(cmd, "value", num_or(cmd, "v", 0.0));
		fc::Side &bs = f.side(si);
		bs.body_bar = bv;
		if (bv > 0.0) {
			bs.has_body_shield = true;
		}
		w.val_null();
		return finish();
	}

	if (op == "set_protect" || op == "set_side_protect_swap" || op == "protect") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string el_s = str_or(cmd, "el");
		int e = fc::pack::index_of_name(f.k.el_names, el_s);
		if (e < 0) {
			return fail("set_protect: unknown element: " + el_s);
		}
		fc::ProtectRule &pr = fc::at_checked(f.side(si).protect, static_cast<size_t>(e));
		if (cmd.find("swap_buff") != nullptr) {
			pr.swap_buff = bool_or(cmd, "swap_buff", false);
		}
		const JVal *ff = cmd.find("for_first");
		if (ff != nullptr) {
			if (ff->type == JVal::Type::NIL) {
				pr.has_for_first = false;
				pr.for_first = 0.0;
			} else {
				pr.has_for_first = true;
				pr.for_first = JAdapter::as_double(*ff);
			}
		}
		if (cmd.find("active") != nullptr) {
			pr.active = bool_or(cmd, "active", false);
		} else {
			pr.active = pr.swap_buff || pr.has_for_first;
		}
		w.val_null();
		return finish();
	}

	if (op == "set_counter") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
		double val = num_or(cmd, "value", num_or(cmd, "val", 0.0));
		fc::Side &s = f.side(si);
		uint64_t hv = fc::fnv1a_64(cid);
		int ci = find_counter_idx(s, hv);
		if (ci >= 0) {
			fc::at_checked(s.counters, static_cast<size_t>(ci)) = val;
		} else {
			h->extra_hash_names[hv] = cid;
			bool found = false;
			for (fc::ExtraCounter &ec : s.extra_counters) {
				if (ec.id_hash == hv) {
					ec.val = val;
					found = true;
					break;
				}
			}
			if (!found) {
				s.extra_counters.push_back(fc::ExtraCounter{ hv, val });
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_counters" || op == "counters") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *cv = cmd.find("counters");
		if (cv == nullptr) {
			cv = cmd.find("value");
		}
		if (cv == nullptr || cv->type != JVal::Type::OBJECT) {
			return fail("set_counters requires 'counters' object");
		}
		fc::Side &s = f.side(si);
		for (const auto &kv : cv->obj) {
			uint64_t hv = fc::fnv1a_64(kv.first);
			double val = JAdapter::as_double(kv.second);
			int ci = find_counter_idx(s, hv);
			if (ci >= 0) {
				fc::at_checked(s.counters, static_cast<size_t>(ci)) = val;
			} else {
				h->extra_hash_names[hv] = kv.first;
				bool found = false;
				for (fc::ExtraCounter &ec : s.extra_counters) {
					if (ec.id_hash == hv) {
						ec.val = val;
						found = true;
						break;
					}
				}
				if (!found) {
					s.extra_counters.push_back(fc::ExtraCounter{ hv, val });
				}
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_counter_times" || op == "counter_times") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		const JVal *ct_map = cmd.find("counter_times");
		if (ct_map != nullptr && ct_map->type == JVal::Type::OBJECT) {
			for (const auto &kv : ct_map->obj) {
				int ci = find_counter_idx(s, fc::fnv1a_64(kv.first));
				if (ci < 0 || static_cast<size_t>(ci) >= s.counter_times.size()) {
					return fail("set_counter_times: unknown counter: " + kv.first);
				}
				if (kv.second.type != JVal::Type::ARRAY) {
					return fail("set_counter_times: times must be an array");
				}
				auto &dst = s.counter_times[static_cast<size_t>(ci)];
				dst.clear();
				for (const JVal &tv : kv.second.arr) {
					dst.push_back(JAdapter::as_int(tv));
				}
			}
		} else {
			std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
			const JVal *tv = cmd.find("times");
			if (tv == nullptr) {
				tv = cmd.find("value");
			}
			if (tv == nullptr || tv->type != JVal::Type::ARRAY) {
				return fail("set_counter_times requires 'times' array");
			}
			int ci = find_counter_idx(s, fc::fnv1a_64(cid));
			if (ci < 0 || static_cast<size_t>(ci) >= s.counter_times.size()) {
				return fail("set_counter_times: unknown counter: " + cid);
			}
			auto &dst = s.counter_times[static_cast<size_t>(ci)];
			dst.clear();
			dst.reserve(tv->arr.size());
			for (const JVal &elem : tv->arr) {
				dst.push_back(JAdapter::as_int(elem));
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "set_fire_log") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *ev = cmd.find("entries");
		if (ev == nullptr) {
			ev = cmd.find("fire_log");
		}
		if (ev == nullptr || ev->type != JVal::Type::ARRAY) {
			return fail("set_fire_log requires 'entries' array");
		}
		fc::Side &s = f.side(si);
		s.fire_log.clear();
		s.fire_log.reserve(ev->arr.size());
		auto add_tags = [&](const JVal &tv, fc::FireLogEntry &fl) {
			if (tv.type != JVal::Type::ARRAY) {
				return;
			}
			for (size_t j = 0; j < tv.arr.size() && fl.n_tags < fc::MAX_CTX_TAGS; j++) {
				std::string ts = JAdapter::as_string(tv.arr[j]);
				int32_t tid = f.k.intern_tag(ts);
				if (tid != fc::TAG_NONE) {
					if (tid < 0) {
						h->extra_tag_names[tid] = ts;
					}
					fl.tags[fl.n_tags++] = tid;
				}
			}
		};
		for (const JVal &entry : ev->arr) {
			fc::FireLogEntry fl;
			fl.art_id_hash = fc::EMPTY_STR_HASH;
			fl.group_hash = fc::EMPTY_STR_HASH;
			if (entry.type == JVal::Type::OBJECT) {
				fl.t = int_or(entry, "t", 0);
				std::string aid = str_or(entry, "art_id");
				if (!aid.empty()) {
					fl.art_id_hash = fc::fnv1a_64(aid);
					h->extra_hash_names[fl.art_id_hash] = aid;
				}
				std::string grp = str_or(entry, "group");
				if (!grp.empty()) {
					fl.group_hash = fc::fnv1a_64(grp);
					h->extra_hash_names[fl.group_hash] = grp;
				}
				const JVal *tv = entry.find("tags");
				if (tv != nullptr) {
					add_tags(*tv, fl);
				}
				s.fire_log.push_back(fl);
			} else if (entry.type == JVal::Type::ARRAY && entry.arr.size() >= 2) {
				fl.t = JAdapter::as_int(entry.arr[0]);
				std::string aid = JAdapter::as_string(entry.arr[1]);
				fl.art_id_hash = fc::fnv1a_64(aid);
				if (!aid.empty()) {
					h->extra_hash_names[fl.art_id_hash] = aid;
				}
				if (entry.arr.size() >= 3) {
					add_tags(entry.arr[2], fl);
				}
				if (entry.arr.size() >= 4 && entry.arr[3].type != JVal::Type::NIL) {
					std::string grp = JAdapter::as_string(entry.arr[3]);
					fl.group_hash = fc::fnv1a_64(grp);
					if (!grp.empty()) {
						h->extra_hash_names[fl.group_hash] = grp;
					}
				}
				s.fire_log.push_back(fl);
			}
		}
		w.val_null();
		return finish();
	}

	if (op == "clear_debuffs" || op == "clear_side_debuffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		s.debuffs.clear();
		f.touch_debuffs(s);
		w.val_null();
		return finish();
	}

	if (op == "clear_buffs" || op == "clear_side_buffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		s.buffs.clear();
		f.touch_buffs(s);
		w.val_null();
		return finish();
	}

	if (op == "clear_statuses" || op == "clear_side_statuses") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		for (int i = 0; i < fc::MAXST; i++) {
			s.sts[i] = fc::StatusState();
			s.order[i] = -1;
		}
		s.n_order = 0;
		w.val_null();
		return finish();
	}

	if (op == "set_buffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *bv = cmd.find("batches");
		if (bv == nullptr) {
			bv = cmd.find("buffs");
		}
		if (bv == nullptr) {
			return fail("set_buffs requires 'batches' array");
		}
		if (!set_batches(*h, f.side(si), *bv, true, err)) {
			return fail(err);
		}
		w.val_null();
		return finish();
	}

	if (op == "set_debuffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *dv = cmd.find("batches");
		if (dv == nullptr) {
			dv = cmd.find("debuffs");
		}
		if (dv == nullptr) {
			return fail("set_debuffs requires 'batches' array");
		}
		if (!set_batches(*h, f.side(si), *dv, false, err)) {
			return fail(err);
		}
		w.val_null();
		return finish();
	}

	if (op == "set_status") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string id_str = str_or(cmd, "id");
		int sid = fc::pack::index_of_status(f.k, id_str);
		if (sid < 0) {
			return fail("set_status: unknown status: " + id_str);
		}
		fc::Side &s = f.side(si);
		fc::StatusState &stt = fc::at_checked(s.sts, static_cast<size_t>(sid));
		bool was_present = stt.present;
		stt.present = true;
		if (!was_present) {
			stt.uid = s.next_status_uid++;
			stt.applied_ms = f.t;
			stt.seq = s.status_seq++;
			s.order[s.n_order++] = sid;
		}
		stt.stacks = num_or(cmd, "stacks", 1.0);
		const JVal *uv = cmd.find("until");
		if (uv != nullptr && uv->type != JVal::Type::NIL) {
			stt.until = JAdapter::as_int(*uv);
		} else if (!was_present) {
			stt.until = static_cast<int64_t>(1) << 40;
		}
		stt.src_idx = static_cast<int>(int_or(cmd, "src_idx", 1 - si));
		stt.layer = static_cast<int>(int_or(cmd, "layer", 4));
		stt.crossing = bool_or(cmd, "crossing", false);
		stt.no_lockout = bool_or(cmd, "no_lockout", false);
		stt.fast = bool_or(cmd, "fast", false);
		std::string tag_s = str_or(cmd, "tag");
		if (!tag_s.empty()) {
			stt.has_tag = true;
			stt.tag = f.k.intern_tag(tag_s);
			if (stt.tag < 0 && stt.tag != fc::TAG_NONE) {
				h->extra_tag_names[stt.tag] = tag_s;
			}
		}
		w.val_null();
		return finish();
	}

	// ---------------- Combat & Engine Methods ----------------
	if (op == "pulse") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.pulse(f.side(si));
		w.val_null();
		return finish();
	}

	if (op == "act") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.act(f.side(si));
		w.val_null();
		return finish();
	}

	if (op == "hit") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		double c = num_or(cmd, "c", 1.0);
		std::string dtype_s = str_or(cmd, "dtype", "phys");
		int dt = fc::pack::index_of_name(f.k.dt_names, dtype_s);
		if (dt < 0) {
			return fail("hit: unknown dtype: " + dtype_s);
		}
		fc::Side &att = f.side(att_i);
		fc::Side &dfn = f.side(dfn_i);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, att, cmd, tmp_art, art, err, false)) {
			return fail(err);
		}
		std::string kind_s = str_or(cmd, "kind", "art");
		int hk = fc::HK_ART;
		if (kind_s == "basic") {
			hk = fc::HK_BASIC;
		} else if (kind_s == "companion") {
			hk = fc::HK_COMPANION;
		} else if (kind_s == "trigger") {
			hk = fc::HK_TRIGGER;
		} else if (kind_s == "phu_bao") {
			hk = fc::HK_PHU_BAO;
		}
		bool trig = bool_or(cmd, "trig", false);
		bool pass_shields = bool_or(cmd, "pass_shields", false);
		std::string comp_id = str_or(cmd, "comp_id");
		if (!comp_id.empty()) {
			h->extra_hash_names[fc::fnv1a_64(comp_id)] = comp_id;
		}
		std::vector<int32_t> ctags_vec;
		const JVal *tv = cmd.find("extra_tags");
		if (tv == nullptr) {
			tv = cmd.find("ctags");
		}
		if (tv != nullptr && tv->type == JVal::Type::ARRAY) {
			ctags_vec.reserve(tv->arr.size());
			for (const JVal &elem : tv->arr) {
				std::string ts = JAdapter::as_string(elem);
				int32_t tid = f.k.intern_tag(ts);
				if (tid != fc::TAG_NONE) {
					if (tid < 0) {
						h->extra_tag_names[tid] = ts;
					}
					ctags_vec.push_back(tid);
				}
			}
		}
		double dmg = f.hit(att, dfn, c, dt, art, hk, trig, comp_id.empty() ? nullptr : &comp_id, pass_shields,
				ctags_vec.empty() ? nullptr : &ctags_vec);
		w.val_double(dmg);
		return finish();
	}

	if (op == "defend") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		double amt = num_or(cmd, "amt", num_or(cmd, "amount", 0.0));
		std::string dtype_s = str_or(cmd, "dtype", "phys");
		int dt = fc::pack::index_of_name(f.k.dt_names, dtype_s);
		if (dt < 0) {
			return fail("defend: unknown dtype: " + dtype_s);
		}
		fc::Side &att = f.side(att_i);
		fc::Side &dfn = f.side(dfn_i);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, att, cmd, tmp_art, art, err, false)) {
			return fail(err);
		}
		bool is_tick = bool_or(cmd, "is_tick", false);
		bool is_companion = bool_or(cmd, "is_companion", false);
		bool pass_shields = bool_or(cmd, "pass_shields", false);
		double dealt = 0.0;
		const JVal *ctx_v = cmd.find("ctx");
		if (ctx_v != nullptr && ctx_v->type == JVal::Type::OBJECT && !ctx_v->obj.empty()) {
			fc::Context ctx;
			fc::pack::unpack_context<JAdapter>(f.k, *ctx_v, ctx, &h->extra_tag_names);
			if (pass_shields) {
				ctx.pass_shields = true;
			}
			f.hit_id++;
			dealt = f.defend_ctx(att, dfn, amt, dt, art, ctx, is_tick, is_companion);
		} else {
			dealt = f.defend(att, dfn, amt, dt, art, is_tick, is_companion, pass_shields, nullptr);
		}
		w.val_double(dealt);
		return finish();
	}

	if (op == "extra_wards") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string dtype_s = str_or(cmd, "dtype", "phys");
		int dt = fc::pack::index_of_name(f.k.dt_names, dtype_s);
		if (dt < 0) {
			return fail("extra_wards: unknown dtype: " + dtype_s);
		}
		int64_t hid = int_or(cmd, "hit_id", f.hit_id);
		bool is_companion = bool_or(cmd, "is_companion", false);
		fc::ExtraWardHits met = f.extra_wards(f.side(si), dt, hid, is_companion);
		w.begin_obj();
		w.kv_int("count", static_cast<int64_t>(met.size()));
		w.key("pts");
		w.begin_arr();
		for (size_t i = 0; i < met.size(); i++) {
			w.val_double(met.pts(i));
		}
		w.end_arr();
		w.end_obj();
		return finish();
	}

	if (op == "tick") {
		int src_i = 0, tgt_i = 1;
		if (!parse_side_arg(cmd, "src", src_i, err) || !parse_side_arg(cmd, "tgt", tgt_i, err)) {
			return fail(err);
		}
		double amt = num_or(cmd, "amt", num_or(cmd, "amount", 0.0));
		std::string dtype_s = str_or(cmd, "dtype", "phys");
		int dt = fc::pack::index_of_name(f.k.dt_names, dtype_s);
		if (dt < 0) {
			return fail("tick: unknown dtype: " + dtype_s);
		}
		std::string sid_s = str_or(cmd, "sid");
		double dealt = f.tick(f.side(src_i), f.side(tgt_i), amt, dt, sid_s);
		w.val_double(dealt);
		return finish();
	}

	if (op == "soul_hit") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		fc::Side &att = f.side(att_i);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, att, cmd, tmp_art, art, err, true)) {
			return fail(err);
		}
		double dealt = f.soul_hit(att, f.side(dfn_i), *art);
		w.val_double(dealt);
		return finish();
	}

	if (op == "heal") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		double amt = num_or(cmd, "amt", num_or(cmd, "amount", 0.0));
		std::string source = str_or(cmd, "source");
		if (!source.empty()) {
			h->extra_hash_names[fc::fnv1a_64(source)] = source;
		}
		bool ignore_taken = bool_or(cmd, "ignore_taken", false);
		fc::Side &s = f.side(si);
		double before = s.healed;
		f.heal(s, amt, source.c_str(), ignore_taken);
		w.val_double(s.healed - before);
		return finish();
	}

	if (op == "pay") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, s, cmd, tmp_art, art, err, true)) {
			return fail(err);
		}
		w.val_bool(f.pay(s, *art));
		return finish();
	}

	if (op == "add_stacks") {
		int src_i = 0, tgt_i = 1;
		if (!parse_side_arg(cmd, "src", src_i, err) || !parse_side_arg(cmd, "tgt", tgt_i, err)) {
			return fail(err);
		}
		std::string el_s = str_or(cmd, "el");
		int e = fc::pack::index_of_name(f.k.el_names, el_s);
		if (e < 0) {
			return fail("add_stacks: unknown element: " + el_s);
		}
		double n = num_or(cmd, "n", 1.0);
		double dur = num_or(cmd, "dur", -1.0);
		bool is_buff = bool_or(cmd, "is_buff", bool_or(cmd, "buff", false));
		std::string mark_s = str_or(cmd, "mark");
		int32_t mark_id = fc::TAG_NONE;
		if (!mark_s.empty()) {
			mark_id = f.k.intern_tag(mark_s);
			if (mark_id < 0 && mark_id != fc::TAG_NONE) {
				h->extra_tag_names[mark_id] = mark_s;
			}
		}
		bool is_comp = bool_or(cmd, "is_companion", false);
		f.add_stacks(f.side(src_i), f.side(tgt_i), e, n, dur, is_buff, mark_id, is_comp);
		w.val_null();
		return finish();
	}

	if (op == "apply_status") {
		int src_i = 0, tgt_i = 1;
		if (!parse_side_arg(cmd, "src", src_i, err) || !parse_side_arg(cmd, "tgt", tgt_i, err)) {
			return fail(err);
		}
		const JVal *spec_v = cmd.find("spec");
		const JVal &sd = (spec_v != nullptr && spec_v->type == JVal::Type::OBJECT) ? *spec_v : cmd;
		fc::StatusSpec sp;
		std::string serr;
		if (!fc::pack::unpack_status_spec<JAdapter>(f.k, sd, sp, serr, true)) {
			return fail(serr);
		}
		if (sp.has_tag && sp.tag < 0 && sp.tag != fc::TAG_NONE) {
			std::string ts = str_or(sd, "tag");
			if (ts.empty()) {
				const JVal *ex = sd.find("extra");
				if (ex != nullptr && ex->type == JVal::Type::OBJECT) {
					ts = str_or(*ex, "tag");
				}
			}
			if (!ts.empty()) {
				h->extra_tag_names[sp.tag] = ts;
			}
		}
		w.val_bool(f.apply_status(f.side(src_i), f.side(tgt_i), sp, false));
		return finish();
	}

	if (op == "cleanse") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int n = static_cast<int>(int_or(cmd, "n", 1));
		std::string el_s = str_or(cmd, "el");
		int e = -1;
		if (!el_s.empty()) {
			e = fc::pack::index_of_name(f.k.el_names, el_s);
			if (e < 0) {
				return fail("cleanse: unknown element: " + el_s);
			}
		}
		w.val_double(f.cleanse(f.side(si), n, e));
		return finish();
	}

	if (op == "cast_wards") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		f.cast_wards(f.side(si));
		w.val_null();
		return finish();
	}

	if (op == "evade_chance") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		w.val_double(f.evade_chance(f.side(att_i), f.side(dfn_i)));
		return finish();
	}

	if (op == "crit_chance") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		w.val_double(f.crit_chance(f.side(att_i), f.side(dfn_i)));
		return finish();
	}

	if (op == "slow") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		w.val_double(f.slow(f.side(si)));
		return finish();
	}

	if (op == "layers_m") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, s, cmd, tmp_art, art, err, false)) {
			return fail(err);
		}
		w.val_double(f.layers_m(s, art));
		return finish();
	}

	if (op == "supp") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		double pierce = num_or(cmd, "pierce", 0.0);
		w.val_double(f.supp(f.side(att_i), f.side(dfn_i), pierce));
		return finish();
	}

	if (op == "art_speed") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, s, cmd, tmp_art, art, err, true)) {
			return fail(err);
		}
		w.val_double(f.art_speed(s, *art));
		return finish();
	}

	if (op == "feed") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int art_idx = static_cast<int>(int_or(cmd, "art_idx", -1));
		fc::Side &s = f.side(si);
		if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.arts().size()) {
			return fail("feed: art_idx out of range");
		}
		f.feed(s, static_cast<size_t>(art_idx));
		w.val_null();
		return finish();
	}

	if (op == "stop_clock") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int64_t ms_v = int_or(cmd, "ms", 0);
		f.stop_clock(f.side(si), ms_v);
		w.val_null();
		return finish();
	}

	if (op == "talisman_cleanse") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		fc::ArtDef tmp_art;
		const fc::ArtDef *art = nullptr;
		if (!resolve_art_arg(*h, s, cmd, tmp_art, art, err, true)) {
			return fail(err);
		}
		w.val_double(f.talisman_cleanse(s, *art));
		return finish();
	}

	if (op == "fire_phu_bao_strike") {
		int att_i = 0, dfn_i = 1;
		if (!parse_side_arg(cmd, "att", att_i, err) || !parse_side_arg(cmd, "dfn", dfn_i, err)) {
			return fail(err);
		}
		w.val_double(f.fire_phu_bao_strike(f.side(att_i), f.side(dfn_i)));
		return finish();
	}

	if (op == "try_start_pb") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int foe_i = 1 - si;
		if (!parse_side_arg(cmd, "foe", foe_i, err, 1 - si)) {
			return fail(err);
		}
		f.try_start_pb(f.side(si), f.side(foe_i));
		w.val_null();
		return finish();
	}

	if (op == "bsum") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int bk = fc::pack::buff_key_id(str_or(cmd, "key"));
		w.val_double(bk >= 0 ? f.bsum(f.side(si), bk) : 0.0);
		return finish();
	}

	if (op == "dsum") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		int dk = fc::pack::debuff_key_id(str_or(cmd, "key"));
		w.val_double(dk >= 0 ? f.dsum(f.side(si), dk) : 0.0);
		return finish();
	}

	if (op == "escape_rolls") {
		f.escape_rolls();
		w.val_null();
		return finish();
	}

	if (op == "defeat_check") {
		f.defeat_check();
		w.val_null();
		return finish();
	}

	if (op == "resistance") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string dtype_s = str_or(cmd, "dtype", "phys");
		int dt = fc::pack::index_of_name(f.k.dt_names, dtype_s);
		if (dt < 0) {
			return fail("resistance: unknown dtype: " + dtype_s);
		}
		bool qi_live = bool_or(cmd, "qi_live", true);
		fc::Side &dfn = f.side(si);
		const fc::Profile &dp = *dfn.p;
		bool dm = f.has_mods(dfn);
		double rw = (qi_live && dfn.qi > 0.0) ? dp.ward_pts * dp.ward_layer : 0.0;
		if (rw != 0.0 && dm) {
			rw = dp.ward_pts * dp.ward_layer * fc::fmax_(0.0, 1.0 + f.m(dfn, fc::MK_WARD_PCT, nullptr) / 100.0);
		}
		double ro = dp.body_pts * dp.bs_mult + fc::at_checked(dp.resist, static_cast<size_t>(dt));
		if (dm) {
			fc::Context dt_ctx;
			dt_ctx.dtype = dt;
			ro += f.m(dfn, fc::MK_RESIST, &dt_ctx);
		}
		if (!dfn.statuses_empty()) {
			double su_n = dfn.st(f.k.sid_sundered);
			double ex_n = dfn.st(f.k.sid_exposed);
			if (su_n > 0.0) {
				ro += su_n * f.k.sundered_res_pts * f.curse_scale(dfn, f.k.sid_sundered);
			}
			if (ex_n > 0.0) {
				ro += ex_n * f.k.exposed_res_all * f.curse_scale(dfn, f.k.sid_exposed);
			}
		}
		w.begin_obj();
		w.kv_double("rw", rw);
		w.kv_double("ro", ro);
		w.end_obj();
		return finish();
	}

	// ---------------- Effect Runner & White-Box Ops ----------------
	if (op == "m" || op == "mod") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string ks = str_or(cmd, "key");
		fc::ModKeyId mk = fc::MK_L1;
		if (!fc::pack::parse_mod_key(ks, mk)) {
			return fail("m: unknown mod key: " + ks);
		}
		const JVal *ctx_v = cmd.find("ctx");
		if (ctx_v == nullptr || ctx_v->type != JVal::Type::OBJECT || ctx_v->obj.empty()) {
			w.val_double(f.m(f.side(si), mk, nullptr));
		} else {
			fc::Context c;
			fc::pack::unpack_context<JAdapter>(f.k, *ctx_v, c, &h->extra_tag_names);
			w.val_double(f.m(f.side(si), mk, &c));
		}
		return finish();
	}

	if (op == "reading") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string ks = str_or(cmd, "key");
		fc::ReadKeyId rk = fc::RK_COMPOSED;
		if (!parse_reading_key(ks, rk)) {
			return fail("reading: unknown reading key: " + ks);
		}
		w.val_double(f.reading(f.side(si), rk));
		return finish();
	}

	if (op == "lost_last") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		bool is_hp = (str_or(cmd, "pool", "hp") == "hp");
		int64_t window_ms = int_or(cmd, "window_ms", 0);
		w.val_double(f.lost_last(f.side(si), is_hp, window_ms));
		return finish();
	}

	if (op == "charge_hours") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
		bool this_hour = bool_or(cmd, "this_hour", false);
		w.val_double(f.charge_hours(f.side(si), -1, fc::fnv1a_64(cid), this_hour));
		return finish();
	}

	if (op == "upkeep") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		fc::Side &s = f.side(si);
		std::string cid = str_or(cmd, "cid", str_or(cmd, "id"));
		int ci = find_counter_idx(s, fc::fnv1a_64(cid));
		if (ci < 0) {
			return fail("upkeep: unknown counter: " + cid);
		}
		f.upkeep(s, static_cast<size_t>(ci));
		w.val_null();
		return finish();
	}

	if (op == "move_own_debuffs") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		double per = num_or(cmd, "per", 0.0);
		f.move_own_debuffs(f.side(si), per);
		w.val_null();
		return finish();
	}

	if (op == "counted_curses") {
		int holder_i = 0, target_i = 1;
		if (!parse_side_arg(cmd, "holder", holder_i, err) || !parse_side_arg(cmd, "target", target_i, err)) {
			return fail(err);
		}
		w.val_int(f.counted_curses(f.side(holder_i), f.side(target_i)));
		return finish();
	}

	if (op == "fire_event") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string es = str_or(cmd, "event", str_or(cmd, "ev_name"));
		fc::EventId ev_id = fc::EV_ALWAYS;
		if (!fc::pack::parse_event_id(es, ev_id)) {
			return fail("fire_event: unknown event: " + es);
		}
		fc::Context ctx;
		const JVal *ev_v = cmd.find("ev");
		if (ev_v != nullptr && ev_v->type == JVal::Type::OBJECT && !ev_v->obj.empty()) {
			fc::pack::unpack_context<JAdapter>(f.k, *ev_v, ctx, &h->extra_tag_names);
			fc_capi::collect_hash_names(*ev_v, h->extra_hash_names);
		}
		f.fire_event(f.side(si), ev_id, ctx);
		w.val_null();
		return finish();
	}

	if (op == "spend_banked") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		std::string es = str_or(cmd, "event", str_or(cmd, "ev_name"));
		fc::EventId ev_id = fc::EV_ALWAYS;
		if (!fc::pack::parse_event_id(es, ev_id)) {
			return fail("spend_banked: unknown event: " + es);
		}
		fc::Context ctx;
		const JVal *ev_v = cmd.find("ev");
		if (ev_v != nullptr && ev_v->type == JVal::Type::OBJECT && !ev_v->obj.empty()) {
			fc::pack::unpack_context<JAdapter>(f.k, *ev_v, ctx, &h->extra_tag_names);
		}
		fc::EffectRunner::spend_banked(f, f.side(si), ev_id, ctx);
		w.val_null();
		return finish();
	}

	if (op == "do" || op == "run_actions") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *acts_v = cmd.find("actions");
		if (acts_v == nullptr || acts_v->type != JVal::Type::ARRAY) {
			return fail("run_actions requires 'actions' array");
		}
		fc::Side &s = f.side(si);
		const fc::Profile &p = *s.p;
		auto counter_index = build_counter_index(p);
		auto state_index = build_state_index(p);
		auto meter_index = build_meter_index(p);

		fc_capi::collect_hash_names(*acts_v, h->extra_hash_names);
		std::vector<fc::ActionDef> actions;
		actions.reserve(acts_v->arr.size());
		for (const JVal &av : acts_v->arr) {
			if (av.type != JVal::Type::OBJECT) {
				return fail("run_actions: action entry must be an object");
			}
			fc::ActionDef act;
			std::string aerr;
			if (!fc::pack::unpack_action<JAdapter>(f.k, counter_index, state_index, meter_index, av, act, aerr)) {
				return fail("run_actions: " + aerr);
			}
			actions.push_back(std::move(act));
		}
		fc::EffectDef tmp_eff;
		tmp_eff.id = str_or(cmd, "effect_id", "t");
		tmp_eff.id_hash = fc::fnv1a_64(tmp_eff.id);
		fc::EventId on_ev = fc::EV_ALWAYS;
		std::string on_s = str_or(cmd, "on", "always");
		if (fc::pack::parse_event_id(on_s, on_ev)) {
			tmp_eff.on = on_ev;
		}
		fc::Context ev_ctx;
		const JVal *ev_v = cmd.find("ev");
		if (ev_v != nullptr && ev_v->type == JVal::Type::OBJECT && !ev_v->obj.empty()) {
			fc::pack::unpack_context<JAdapter>(f.k, *ev_v, ev_ctx, &h->extra_tag_names);
			fc_capi::collect_hash_names(*ev_v, h->extra_hash_names);
		}
		double scale = num_or(cmd, "scale", 1.0);
		bool is_comp = bool_or(cmd, "is_companion", false);
		fc::EffectRunner::run(f, s, tmp_eff, actions, scale, ev_ctx, is_comp);
		w.val_null();
		return finish();
	}

	if (op == "read" || op == "eval_read") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *rd_v = cmd.find("read");
		if (rd_v == nullptr || rd_v->type != JVal::Type::OBJECT) {
			return fail("eval_read requires 'read' object");
		}
		fc::Side &s = f.side(si);
		auto counter_index = build_counter_index(*s.p);
		fc::ReadDef rdef;
		std::string rerr;
		if (!fc::pack::unpack_read<JAdapter>(f.k, counter_index, *rd_v, rdef, rerr)) {
			return fail("eval_read: " + rerr);
		}
		const JVal *ev_v = cmd.find("ev");
		if (ev_v == nullptr || ev_v->type != JVal::Type::OBJECT || ev_v->obj.empty()) {
			w.val_double(fc::EffectRunner::read(f, s, rdef, nullptr));
		} else {
			fc::Context ev_ctx;
			fc::pack::unpack_context<JAdapter>(f.k, *ev_v, ev_ctx, &h->extra_tag_names);
			w.val_double(fc::EffectRunner::read(f, s, rdef, &ev_ctx));
		}
		return finish();
	}

	if (op == "holds") {
		int si = 0;
		if (!parse_side_arg(cmd, "side", si, err)) {
			return fail(err);
		}
		const JVal *cs_v = cmd.find("conds");
		if (cs_v == nullptr || cs_v->type != JVal::Type::ARRAY) {
			return fail("holds requires 'conds' array");
		}
		fc::Side &s = f.side(si);
		auto counter_index = build_counter_index(*s.p);
		std::vector<fc::CondDef> conds;
		conds.reserve(cs_v->arr.size());
		for (const JVal &cv : cs_v->arr) {
			if (cv.type != JVal::Type::OBJECT) {
				return fail("holds: cond entry must be an object");
			}
			fc::CondDef cd;
			std::string cerr;
			if (!fc::pack::unpack_cond<JAdapter>(f.k, counter_index, cv, cd, cerr)) {
				return fail("holds: " + cerr);
			}
			conds.push_back(std::move(cd));
		}
		const JVal *ev_v = cmd.find("ev");
		if (ev_v == nullptr || ev_v->type != JVal::Type::OBJECT || ev_v->obj.empty()) {
			w.val_bool(fc::EffectRunner::holds(f, s, conds, nullptr));
		} else {
			fc::Context ev_ctx;
			fc::pack::unpack_context<JAdapter>(f.k, *ev_v, ev_ctx, &h->extra_tag_names);
			w.val_bool(fc::EffectRunner::holds(f, s, conds, &ev_ctx));
		}
		return finish();
	}

	if (op == "matches") {
		const JVal *fv = cmd.find("filter");
		if (fv == nullptr) {
			fv = cmd.find("filt");
		}
		if (fv == nullptr || fv->type != JVal::Type::OBJECT) {
			return fail("matches requires 'filter' object");
		}
		fc::FilterDef fdef;
		std::string ferr;
		if (!fc::pack::unpack_filter<JAdapter>(f.k, *fv, fdef, ferr)) {
			return fail("matches: " + ferr);
		}
		const JVal *ctx_v = cmd.find("ctx");
		if (ctx_v == nullptr || ctx_v->type != JVal::Type::OBJECT || ctx_v->obj.empty()) {
			w.val_bool(fc::EffectRunner::matches(f.k, fdef, nullptr));
		} else {
			fc::Context c;
			fc::pack::unpack_context<JAdapter>(f.k, *ctx_v, c, &h->extra_tag_names);
			w.val_bool(fc::EffectRunner::matches(f.k, fdef, &c));
		}
		return finish();
	}

	return fail("unknown probe op: " + op);
}

} // extern "C"
