#include "fight_probe.h"

#ifdef DEBUG_ENABLED

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <algorithm>

using namespace godot;

namespace {

inline String probe_to_utf8(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

inline std::string probe_from_utf8(const String &s) {
	CharString cs = s.utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

bool probe_parse_reading_key(const std::string &s, fc::ReadKeyId &out) {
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

int find_counter_idx(const fc::Side &s, uint64_t cid_hash) {
	for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
		if (s.p->counter_defs[i].id_hash == cid_hash) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

std::unordered_map<std::string, int> build_counter_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.counter_defs.size(); i++) {
		out[p.counter_defs[i].id] = static_cast<int>(i);
	}
	return out;
}

std::unordered_map<std::string, int> build_state_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.states.size(); i++) {
		out[p.states[i].id] = static_cast<int>(i);
	}
	return out;
}

std::unordered_map<std::string, int> build_meter_index(const fc::Profile &p) {
	std::unordered_map<std::string, int> out;
	for (size_t i = 0; i < p.meters.size(); i++) {
		out[p.meters[i].id] = static_cast<int>(i);
	}
	return out;
}

} // namespace

void FightProbe::_bind_methods() {
	ClassDB::bind_method(D_METHOD("create", "na", "nb", "nk", "seed", "fixed_order", "setup", "log_enabled"),
			&FightProbe::create);
	ClassDB::bind_method(D_METHOD("run"), &FightProbe::run);
	ClassDB::bind_method(D_METHOD("log_rows"), &FightProbe::log_rows);
	ClassDB::bind_method(D_METHOD("get_error"), &FightProbe::get_error);

	ClassDB::bind_method(D_METHOD("get_t"), &FightProbe::get_t);
	ClassDB::bind_method(D_METHOD("set_t", "ms"), &FightProbe::set_t);
	ClassDB::bind_method(D_METHOD("set_no_heal", "v"), &FightProbe::set_no_heal);
	ClassDB::bind_method(D_METHOD("set_tags", "tags"), &FightProbe::set_tags);
	ClassDB::bind_method(D_METHOD("get_rng_state"), &FightProbe::get_rng_state);
	ClassDB::bind_method(D_METHOD("set_rng_seed", "seed"), &FightProbe::set_rng_seed);

	ClassDB::bind_method(D_METHOD("get_side_state", "si"), &FightProbe::get_side_state);
	ClassDB::bind_method(D_METHOD("set_side_hp", "si", "v"), &FightProbe::set_side_hp);
	ClassDB::bind_method(D_METHOD("set_side_hp_max", "si", "v"), &FightProbe::set_side_hp_max);
	ClassDB::bind_method(D_METHOD("set_side_qi", "si", "v"), &FightProbe::set_side_qi);
	ClassDB::bind_method(D_METHOD("set_side_down", "si", "v"), &FightProbe::set_side_down);
	ClassDB::bind_method(D_METHOD("set_side_ready", "si", "slot", "ms"), &FightProbe::set_side_ready);
	ClassDB::bind_method(D_METHOD("set_side_basic_ready", "si", "ms"), &FightProbe::set_side_basic_ready);
	ClassDB::bind_method(D_METHOD("set_side_comp_ready", "si", "idx", "ms"), &FightProbe::set_side_comp_ready);
	ClassDB::bind_method(D_METHOD("set_side_t_act", "si", "ms"), &FightProbe::set_side_t_act);
	ClassDB::bind_method(D_METHOD("set_side_t_move", "si", "ms"), &FightProbe::set_side_t_move);
	ClassDB::bind_method(D_METHOD("set_side_direct_dmg", "si", "v"), &FightProbe::set_side_direct_dmg);
	ClassDB::bind_method(D_METHOD("set_side_last_art", "si", "slot"), &FightProbe::set_side_last_art);
	ClassDB::bind_method(D_METHOD("set_side_shield_left", "si", "idx", "v"), &FightProbe::set_side_shield_left);
	ClassDB::bind_method(D_METHOD("set_side_body_bar", "si", "v"), &FightProbe::set_side_body_bar);
	ClassDB::bind_method(D_METHOD("set_side_protect_swap", "si", "el", "swap_buff"),
			&FightProbe::set_side_protect_swap);
	ClassDB::bind_method(D_METHOD("clear_side_debuffs", "si"), &FightProbe::clear_side_debuffs);
	ClassDB::bind_method(D_METHOD("clear_side_statuses", "si"), &FightProbe::clear_side_statuses);

	ClassDB::bind_method(D_METHOD("pulse", "si"), &FightProbe::pulse);
	ClassDB::bind_method(D_METHOD("act", "si"), &FightProbe::act);
	ClassDB::bind_method(
			D_METHOD("hit", "att_i", "dfn_i", "c", "dtype", "art_idx", "kind", "trig", "extra_tags", "pass_shields",
					"comp_id"),
			&FightProbe::hit, DEFVAL(-1), DEFVAL(String("art")), DEFVAL(false), DEFVAL(PackedStringArray()),
			DEFVAL(false), DEFVAL(String("")));
	ClassDB::bind_method(D_METHOD("defend", "att_i", "dfn_i", "amt", "dtype", "art_idx", "is_tick", "is_companion"),
			&FightProbe::defend, DEFVAL(-1), DEFVAL(false), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("extra_wards", "si", "dtype", "hit_id", "is_companion"), &FightProbe::extra_wards,
			DEFVAL(false));
	ClassDB::bind_method(D_METHOD("tick", "src_i", "tgt_i", "amt", "dtype", "sid"), &FightProbe::tick);
	ClassDB::bind_method(D_METHOD("soul_hit", "att_i", "dfn_i", "art_idx"), &FightProbe::soul_hit);
	ClassDB::bind_method(D_METHOD("heal", "si", "amt", "source", "ignore_taken"), &FightProbe::heal,
			DEFVAL(String("")), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("pay", "si", "art_idx"), &FightProbe::pay);
	ClassDB::bind_method(D_METHOD("add_stacks", "src_i", "tgt_i", "el", "n", "dur", "is_buff", "mark"),
			&FightProbe::add_stacks, DEFVAL(String("")));
	ClassDB::bind_method(D_METHOD("apply_status", "src_i", "tgt_i", "spec_dict"), &FightProbe::apply_status);
	ClassDB::bind_method(D_METHOD("cleanse", "si", "n", "el"), &FightProbe::cleanse, DEFVAL(String("")));
	ClassDB::bind_method(D_METHOD("cast_wards", "si"), &FightProbe::cast_wards);
	ClassDB::bind_method(D_METHOD("evade_chance", "att_i", "dfn_i"), &FightProbe::evade_chance);
	ClassDB::bind_method(D_METHOD("crit_chance", "att_i", "dfn_i"), &FightProbe::crit_chance);
	ClassDB::bind_method(D_METHOD("slow", "si"), &FightProbe::slow);
	ClassDB::bind_method(D_METHOD("layers_m", "si", "art_idx"), &FightProbe::layers_m, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("supp", "att_i", "dfn_i", "pierce"), &FightProbe::supp, DEFVAL(0.0));
	ClassDB::bind_method(D_METHOD("art_speed", "si", "art_idx"), &FightProbe::art_speed);
	ClassDB::bind_method(D_METHOD("feed", "si", "art_idx"), &FightProbe::feed);
	ClassDB::bind_method(D_METHOD("stop_clock", "si", "ms"), &FightProbe::stop_clock);
	ClassDB::bind_method(D_METHOD("talisman_cleanse", "si", "art_idx"), &FightProbe::talisman_cleanse);
	ClassDB::bind_method(D_METHOD("fire_phu_bao_strike", "att_i", "dfn_i"), &FightProbe::fire_phu_bao_strike);
	ClassDB::bind_method(D_METHOD("try_start_pb", "si", "foe_i"), &FightProbe::try_start_pb);
	ClassDB::bind_method(D_METHOD("bsum", "si", "key"), &FightProbe::bsum);
	ClassDB::bind_method(D_METHOD("dsum", "si", "key"), &FightProbe::dsum);
	ClassDB::bind_method(D_METHOD("escape_rolls"), &FightProbe::escape_rolls);
	ClassDB::bind_method(D_METHOD("defeat_check"), &FightProbe::defeat_check);

	// Slice 2-5 white-box inspection & entry-point bindings
	ClassDB::bind_method(D_METHOD("m", "si", "key", "ctx"), &FightProbe::m, DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("reading", "si", "key"), &FightProbe::reading);
	ClassDB::bind_method(D_METHOD("lost_last", "si", "pool", "window_ms"), &FightProbe::lost_last);
	ClassDB::bind_method(D_METHOD("charge_hours", "si", "cid", "this_hour"), &FightProbe::charge_hours, DEFVAL(false));
	ClassDB::bind_method(D_METHOD("upkeep", "si", "cid"), &FightProbe::upkeep);
	ClassDB::bind_method(D_METHOD("move_own_debuffs", "si", "per"), &FightProbe::move_own_debuffs);
	ClassDB::bind_method(D_METHOD("counted_curses", "holder_i", "target_i"), &FightProbe::counted_curses);
	ClassDB::bind_method(D_METHOD("fire_event", "si", "ev_name", "ev"), &FightProbe::fire_event, DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("spend_banked", "si", "ev_name", "ev"), &FightProbe::spend_banked,
			DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("run_actions", "si", "packed_actions", "ev"), &FightProbe::run_actions,
			DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("eval_read", "si", "packed_read", "ev"), &FightProbe::eval_read,
			DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("holds", "si", "packed_conds", "ev"), &FightProbe::holds, DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("matches", "filt", "ctx"), &FightProbe::matches);

	ClassDB::bind_method(D_METHOD("get_counter", "si", "cid"), &FightProbe::get_counter);
	ClassDB::bind_method(D_METHOD("set_counter", "si", "cid", "val"), &FightProbe::set_counter);
	ClassDB::bind_method(D_METHOD("get_counter_times", "si", "cid"), &FightProbe::get_counter_times);
	ClassDB::bind_method(D_METHOD("set_counter_times", "si", "cid", "times"), &FightProbe::set_counter_times);
	ClassDB::bind_method(D_METHOD("get_fire_log", "si"), &FightProbe::get_fire_log);
	ClassDB::bind_method(D_METHOD("set_fire_log", "si", "entries"), &FightProbe::set_fire_log);

	ClassDB::bind_method(D_METHOD("get_meters", "si"), &FightProbe::get_meters);
	ClassDB::bind_method(D_METHOD("get_sward", "si"), &FightProbe::get_sward);
	ClassDB::bind_method(D_METHOD("get_decoys", "si"), &FightProbe::get_decoys);
	ClassDB::bind_method(D_METHOD("get_soul_charges", "si"), &FightProbe::get_soul_charges);
	ClassDB::bind_method(D_METHOD("get_curse_charges", "si"), &FightProbe::get_curse_charges);
	ClassDB::bind_method(D_METHOD("get_summons", "si"), &FightProbe::get_summons);
	ClassDB::bind_method(D_METHOD("get_statuses", "si"), &FightProbe::get_statuses);
	ClassDB::bind_method(D_METHOD("get_buffs", "si"), &FightProbe::get_buffs);
	ClassDB::bind_method(D_METHOD("get_debuffs", "si"), &FightProbe::get_debuffs);
}

bool FightProbe::create(const Ref<NativeProfile> &na, const Ref<NativeProfile> &nb, const Ref<NativeConstants> &nk,
		int64_t seed, bool fixed_order, const Dictionary &setup, bool log_enabled) {
	last_error = String();
	extra_tag_names.clear();
	extra_hash_names.clear();
	if (na.is_null() || nb.is_null() || nk.is_null() || !na->error.is_empty() || !nb->error.is_empty()
			|| !nk->error.is_empty()) {
		last_error = "a handle is missing or broken";
		fight.reset();
		return false;
	}
	ref_a = na;
	ref_b = nb;
	ref_k = nk;
	fc::FightOptions opt;
	opt.fixed_order = fixed_order;
	opt.log_enabled = log_enabled;
	opt.setup = fc_bridge::unpack_setup(ref_k->k, setup);
	fight = std::make_unique<fc::Fight>(ref_a->p, ref_b->p, ref_k->k, seed, opt);
	return true;
}

Dictionary FightProbe::run() {
	if (!fight) {
		Dictionary err;
		err["error"] = "probe not initialized";
		return err;
	}
	fc::Result res = fight->run();
	return fc_bridge::result_to_dict(*fight, res, fight->log_enabled);
}

Array FightProbe::log_rows() const {
	Array rows;
	if (!fight) {
		return rows;
	}
	for (const fc::LogRow &r : fight->log) {
		rows.push_back(fc_bridge::row_to_array(r));
	}
	return rows;
}

int64_t FightProbe::get_t() const {
	return fight ? fight->t : 0;
}

void FightProbe::set_t(int64_t ms) {
	if (fight) {
		fight->t = ms;
	}
}

void FightProbe::set_no_heal(bool v) {
	if (fight) {
		fight->no_heal = v;
	}
}

void FightProbe::set_tags(const PackedStringArray &tags) {
	if (!fight) {
		return;
	}
	fight->tags.clear();
	fight->tags.reserve(static_cast<size_t>(tags.size()));
	for (int64_t i = 0; i < tags.size(); i++) {
		std::string ts = probe_from_utf8(tags[i]);
		if (ts.empty()) {
			continue;
		}
		int32_t tid = fight->k.intern_tag(ts);
		if (tid != fc::TAG_NONE) {
			if (tid < 0) {
				extra_tag_names[tid] = ts;
			}
			if (std::find(fight->tags.begin(), fight->tags.end(), tid) == fight->tags.end()) {
				fight->tags.push_back(tid);
			}
		}
	}
}

int64_t FightProbe::get_rng_state() const {
	return fight ? static_cast<int64_t>(fight->rng.state) : 0;
}

void FightProbe::set_rng_seed(int64_t seed) {
	if (fight) {
		fight->rng.seed(static_cast<uint64_t>(seed));
	}
}

String FightProbe::resolve_tag_name(int32_t tid) const {
	if (tid == fc::TAG_NONE || !ref_k.is_valid()) {
		return String();
	}
	const std::string &dense = ref_k->k.tag_name(tid);
	if (!dense.empty()) {
		return probe_to_utf8(dense);
	}
	if (tid == ref_k->k.tag_talisman) {
		return String("talisman");
	}
	if (tid == ref_k->k.tag_rekindled) {
		return String("rekindled");
	}
	if (tid == ref_k->k.tag_movement) {
		return String("movement");
	}
	auto it = extra_tag_names.find(tid);
	if (it != extra_tag_names.end()) {
		return probe_to_utf8(it->second);
	}
	return String();
}

String FightProbe::resolve_hash_name(const fc::Side &s, uint64_t h) const {
	if (h == 0ULL || h == fc::EMPTY_STR_HASH) {
		return String();
	}
	if (s.p != nullptr) {
		for (const fc::ArtDef &art : s.arts()) {
			if (art.id_hash == h) {
				return probe_to_utf8(art.id);
			}
			if (art.group_hash == h) {
				return probe_to_utf8(art.group);
			}
		}
		for (const fc::ArtDef &art : s.p->alt_arts) {
			if (art.id_hash == h) {
				return probe_to_utf8(art.id);
			}
			if (art.group_hash == h) {
				return probe_to_utf8(art.group);
			}
		}
	}
	auto it = extra_hash_names.find(h);
	if (it != extra_hash_names.end()) {
		return probe_to_utf8(it->second);
	}
	return String();
}

Array FightProbe::pack_batches(const std::vector<fc::StackBatch> &lst) const {
	Array arr;
	if (!fight) {
		return arr;
	}
	const fc::Constants &k = fight->k;
	for (const fc::StackBatch &b : lst) {
		Dictionary bd;
		bd["el"] = probe_to_utf8(fc::at_checked(k.el_names, static_cast<size_t>(b.el)));
		bd["n"] = b.n;
		bd["until"] = b.until;
		bd["src_idx"] = b.src_idx;
		bd["length"] = b.length;
		bd["power"] = b.power;
		bd["mark"] = resolve_tag_name(b.mark);
		arr.push_back(bd);
	}
	return arr;
}

Dictionary FightProbe::pack_statuses(const fc::Side &s) const {
	Dictionary statuses;
	if (!fight) {
		return statuses;
	}
	const fc::Constants &k = fight->k;
	for (int i = 0; i < s.n_order; i++) {
		int sid = s.order[i];
		const fc::StatusState &stt = s.sts[sid];
		if (!stt.present) {
			continue;
		}
		Dictionary sd;
		sd["stacks"] = stt.stacks;
		sd["until"] = stt.until;
		sd["src_idx"] = stt.src_idx;
		sd["layer"] = stt.layer;
		sd["crossing"] = stt.crossing;
		sd["no_lockout"] = stt.no_lockout;
		sd["fast"] = stt.fast;
		if (stt.cleanse_resist > 0.0) {
			sd["cleanse_resist"] = stt.cleanse_resist;
		}
		sd["tag"] = stt.has_tag ? resolve_tag_name(stt.tag) : String();
		if (!stt.by_dtype.empty()) {
			Dictionary bd;
			for (const fc::StatusState::DtypeEntry &de : stt.by_dtype) {
				if (de.dtype >= 0 && static_cast<size_t>(de.dtype) < k.dt_names.size()) {
					Dictionary ded;
					ded["stacks"] = de.stacks;
					ded["until"] = de.until;
					bd[probe_to_utf8(k.dt_names[static_cast<size_t>(de.dtype)])] = ded;
				}
			}
			sd["by_dtype"] = bd;
		}
		if (stt.stored != 0.0 || sid == k.sid_internal_injury) {
			sd["stored"] = stt.stored;
			sd["every"] = stt.every;
			sd["next_release"] = stt.next_release;
		}
		if (!stt.each.empty()) {
			Array each_arr;
			for (const fc::StatusState::StackTimer &bt : stt.each) {
				Dictionary ed;
				ed["stacks"] = bt.stacks;
				ed["until"] = bt.until;
				each_arr.push_back(ed);
			}
			sd["each"] = each_arr;
		}
		statuses[probe_to_utf8(k.status[static_cast<size_t>(sid)].name)] = sd;
	}
	return statuses;
}

Dictionary FightProbe::get_side_state(int si) {
	Dictionary d;
	if (!valid_side(si)) {
		return d;
	}
	fc::Side &s = fight->side(si);
	const fc::Constants &k = fight->k;

	d["label"] = String::chr(s.label);
	d["hp"] = s.hp;
	d["hp_max"] = s.hp_max;
	d["qi"] = s.qi;
	d["qi_max"] = fight->qi_max(s);
	d["qi_use"] = fight->qi_use(s);
	d["qi_base"] = s.qi_base;
	d["u"] = s.u;
	d["u_att"] = s.u_att;
	d["g"] = s.g;

	PackedInt64Array ready;
	ready.resize(static_cast<int64_t>(s.ready.size()));
	for (size_t i = 0; i < s.ready.size(); i++) {
		ready[static_cast<int64_t>(i)] = s.ready[i];
	}
	d["ready"] = ready;

	PackedInt32Array charges;
	charges.resize(static_cast<int64_t>(s.charges.size()));
	for (size_t i = 0; i < s.charges.size(); i++) {
		charges[static_cast<int64_t>(i)] = s.charges[i];
	}
	d["charges"] = charges;

	PackedInt32Array fired;
	fired.resize(static_cast<int64_t>(s.fired.size()));
	for (size_t i = 0; i < s.fired.size(); i++) {
		fired[static_cast<int64_t>(i)] = s.fired[i];
	}
	d["fired"] = fired;

	PackedInt32Array step;
	step.resize(static_cast<int64_t>(s.step.size()));
	for (size_t i = 0; i < s.step.size(); i++) {
		step[static_cast<int64_t>(i)] = s.step[i];
	}
	d["step"] = step;

	d["basic_ready"] = s.basic_ready;
	PackedInt64Array comp_ready;
	comp_ready.resize(static_cast<int64_t>(s.comp_ready.size()));
	for (size_t i = 0; i < s.comp_ready.size(); i++) {
		comp_ready[static_cast<int64_t>(i)] = s.comp_ready[i];
	}
	d["comp_ready"] = comp_ready;

	d["down"] = s.down;
	d["fled"] = s.fled;
	d["crossed"] = s.crossed;
	d["body_bar"] = s.body_bar;
	d["sward"] = s.sward;

	Array wshields;
	for (const fc::ShieldState &w : s.wshields) {
		Dictionary wd;
		wd["size"] = w.def.size;
		wd["standing"] = w.def.standing;
		wd["pieces"] = w.def.pieces;
		wd["floor_share"] = w.def.floor_share;
		wd["left"] = w.left;
		wd["quiet_since"] = w.quiet_since;
		wd["pieces_left"] = w.pieces_left;
		wshields.push_back(wd);
	}
	d["wshields"] = wshields;

	Array xwards;
	for (const fc::WardState &xw : s.xwards) {
		Dictionary xd;
		xd["model"] = xw.def ? xw.def->model : -1;
		xd["up"] = xw.up;
		xd["until"] = xw.until;
		xd["ready"] = xw.ready;
		xd["paid_hit"] = xw.paid_hit;
		xwards.push_back(xd);
	}
	d["xwards"] = xwards;

	d["buffs"] = pack_batches(s.buffs);
	d["debuffs"] = pack_batches(s.debuffs);
	d["statuses"] = pack_statuses(s);

	Dictionary lockouts;
	for (size_t sid = 0; sid < k.status.size(); sid++) {
		if (s.lockouts[sid] >= 0) {
			lockouts[probe_to_utf8(k.status[sid].name)] = s.lockouts[sid];
		}
	}
	d["lockouts"] = lockouts;

	d["sward_peak"] = s.sward_peak;
	d["decoys"] = s.decoys;
	d["avoided"] = s.avoided;
	d["refusals_left"] = s.refusals_left;
	d["reflected"] = s.reflected;
	d["state"] = s.state_idx >= 0 ? probe_to_utf8(s.p->states[static_cast<size_t>(s.state_idx)].id) : String();
	Array active_states;
	for (int si = 0; si < s.n_active_states; si++) {
		int sidx = s.active_states[si];
		if (sidx >= 0 && static_cast<size_t>(sidx) < s.p->states.size()) {
			active_states.push_back(probe_to_utf8(s.p->states[static_cast<size_t>(sidx)].id));
		}
	}
	d["active_states"] = active_states;
	d["stagger_pool"] = s.stagger_pool;
	d["state_since"] = s.state_since;
	d["pill_used"] = s.pill_used;
	d["pills_left"] = s.pills_left;
	d["pill_doubled"] = s.pill_doubled;
	d["soul_bar_share"] = s.soul_bar_share;
	d["held_rest_charge"] = s.held_rest_charge;
	d["life_cost_years"] = s.life_cost_years;
	d["window_on"] = s.window_on;
	d["banked_count"] = static_cast<int>(s.banked.size());
	d["trig_dmg"] = s.trig_dmg;
	d["trig_count"] = s.trig_count;
	d["last_art"] = s.last_art;
	d["pb_ready"] = s.pb_ready;
	d["pb_windup_until"] = s.pb_windup_until;
	d["pb_uses_left"] = s.pb_uses_left;
	d["pb_charges_used"] = s.pb_charges_used;
	d["pb_blood_hp_paid"] = s.pb_blood_hp_paid;
	PackedStringArray pb_reasons;
	pb_reasons.resize(static_cast<int64_t>(s.pb_non_fire_reasons.size()));
	for (size_t i = 0; i < s.pb_non_fire_reasons.size(); i++) {
		pb_reasons[static_cast<int64_t>(i)] = probe_to_utf8(s.pb_non_fire_reasons[i]);
	}
	d["pb_non_fire_reasons"] = pb_reasons;
	d["meters"] = get_meters(si);
	d["soul_charges"] = get_soul_charges(si);
	d["curse_charges"] = get_curse_charges(si);
	d["summons"] = get_summons(si);

	Dictionary counters;
	for (size_t ci = 0; ci < s.p->counter_defs.size(); ci++) {
		const fc::CounterDef &cd = s.p->counter_defs[ci];
		String cname = probe_to_utf8(cd.id);
		if (cd.each_for != 0.0) {
			auto &times = fc::at_checked(s.counter_times, ci);
			fc::EffectRunner::prune_live_times(times, fight->t);
			counters[cname] = static_cast<double>(times.size());
		} else {
			counters[cname] = fc::at_checked(s.counters, ci);
		}
	}
	for (const fc::ExtraCounter &ec : s.extra_counters) {
		auto it = extra_hash_names.find(ec.id_hash);
		if (it != extra_hash_names.end()) {
			counters[probe_to_utf8(it->second)] = ec.val;
		}
	}
	d["counters"] = counters;

	d["tam_ma"] = s.tam_ma;
	d["ts_spent"] = s.ts_spent;
	d["soul_ready"] = s.soul_ready;
	d["dealt"] = s.dealt;
	d["direct_dmg"] = s.direct_dmg;
	d["spent"] = s.spent;
	d["fat"] = s.fat;
	d["healed"] = s.healed;
	d["ward_paid"] = s.ward_paid;
	d["last_cost"] = s.last_cost;
	d["hp_paid"] = s.hp_paid;
	d["channel_until"] = s.channel_until;
	d["channel_e"] = s.channel_e;
	d["t_act"] = s.t_act;
	d["t_move"] = s.t_move;
	d["last_hit_t"] = s.last_hit_t;
	d["using_alt_loadout"] = s.using_alt_loadout;
	d["last_seen_foe_art_id"] = probe_to_utf8(s.last_seen_foe_art_id);
	d["deferred_hp_cost"] = s.deferred_hp_cost;
	PackedStringArray art_ids_arr;
	const auto &live_a = s.arts();
	art_ids_arr.resize(static_cast<int64_t>(live_a.size()));
	for (size_t i = 0; i < live_a.size(); i++) {
		art_ids_arr[static_cast<int64_t>(i)] = probe_to_utf8(live_a[i].id);
	}
	d["art_ids"] = art_ids_arr;
	PackedInt32Array art_rem_arr;
	art_rem_arr.resize(static_cast<int64_t>(s.art_removed.size()));
	for (size_t i = 0; i < s.art_removed.size(); i++) {
		art_rem_arr[static_cast<int64_t>(i)] = static_cast<int32_t>(s.art_removed[i]);
	}
	d["art_removed"] = art_rem_arr;
	Array gtags_arr;
	for (const fc::TimedTag &tt : s.ground_tags) {
		if (tt.until_ms < 0 || tt.until_ms > fight->t) {
			Dictionary gt;
			gt["tag_id"] = tt.tag_id;
			gt["tag"] = resolve_tag_name(tt.tag_id);
			gt["until_ms"] = tt.until_ms;
			gtags_arr.push_back(gt);
		}
	}
	d["ground_tags"] = gtags_arr;
	return d;
}

void FightProbe::set_side_hp(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).hp = v;
	}
}

void FightProbe::set_side_hp_max(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).hp_max = v;
	}
}

void FightProbe::set_side_qi(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).qi = v;
	}
}

void FightProbe::set_side_down(int si, bool v) {
	if (valid_side(si)) {
		fight->side(si).down = v;
	}
}

void FightProbe::set_side_ready(int si, int slot, int64_t ms) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	if (slot >= 0 && static_cast<size_t>(slot) < s.ready.size()) {
		s.ready[static_cast<size_t>(slot)] = ms;
	}
}

void FightProbe::set_side_basic_ready(int si, int64_t ms) {
	if (valid_side(si)) {
		fight->side(si).basic_ready = ms;
	}
}

void FightProbe::set_side_comp_ready(int si, int idx, int64_t ms) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	if (idx >= 0 && static_cast<size_t>(idx) < s.comp_ready.size()) {
		s.comp_ready[static_cast<size_t>(idx)] = ms;
	}
}

void FightProbe::set_side_t_act(int si, int64_t ms) {
	if (valid_side(si)) {
		fight->side(si).t_act = ms;
	}
}

void FightProbe::set_side_t_move(int si, int64_t ms) {
	if (valid_side(si)) {
		fight->side(si).t_move = ms;
	}
}

void FightProbe::set_side_direct_dmg(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).direct_dmg = v;
	}
}

void FightProbe::set_side_last_art(int si, int slot) {
	if (valid_side(si)) {
		fight->side(si).last_art = slot;
	}
}

void FightProbe::set_side_shield_left(int si, int idx, double v) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	if (idx >= 0 && static_cast<size_t>(idx) < s.wshields.size()) {
		s.wshields[static_cast<size_t>(idx)].left = v;
	}
}

void FightProbe::set_side_body_bar(int si, double v) {
	if (valid_side(si)) {
		fc::Side &s = fight->side(si);
		s.body_bar = v;
		if (v > 0.0) {
			s.has_body_shield = true;
		}
	}
}

void FightProbe::set_side_protect_swap(int si, const String &el, bool swap_buff) {
	if (!valid_side(si)) {
		return;
	}
	int e = fc_bridge::index_of_name(fight->k.el_names, el);
	if (e >= 0) {
		fc::ProtectRule &pr = fc::at_checked(fight->side(si).protect, static_cast<size_t>(e));
		pr.swap_buff = swap_buff;
		if (swap_buff) {
			pr.active = true;
		} else if (!pr.has_for_first) {
			pr.active = false;
		}
	}
}

void FightProbe::clear_side_debuffs(int si) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	s.debuffs.clear();
	fight->touch_debuffs(s);
}

void FightProbe::clear_side_statuses(int si) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	for (int i = 0; i < fc::MAXST; i++) {
		s.sts[i] = fc::StatusState();
		s.order[i] = -1;
	}
	s.n_order = 0;
}

void FightProbe::pulse(int si) {
	if (valid_side(si)) {
		fight->pulse(fight->side(si));
	}
}

void FightProbe::act(int si) {
	if (valid_side(si)) {
		fight->act(fight->side(si));
	}
}

double FightProbe::hit(int att_i, int dfn_i, double c, const String &dtype, int art_idx, const String &kind, bool trig,
		const PackedStringArray &extra_tags, bool pass_shields, const String &comp_id) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	int dt = fc_bridge::index_of_name(fight->k.dt_names, dtype);
	if (dt < 0) {
		last_error = String("hit: unknown dtype: ") + dtype;
		return 0.0;
	}
	fc::Side &att = fight->side(att_i);
	fc::Side &dfn = fight->side(dfn_i);
	const fc::ArtDef *art = nullptr;
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < att.arts().size()) {
		art = &att.arts()[static_cast<size_t>(art_idx)];
	}
	int hk = fc::HK_ART;
	if (kind == "basic") {
		hk = fc::HK_BASIC;
	} else if (kind == "companion") {
		hk = fc::HK_COMPANION;
	} else if (kind == "trigger") {
		hk = fc::HK_TRIGGER;
	} else if (kind == "phu_bao") {
		hk = fc::HK_PHU_BAO;
	}
	std::vector<int32_t> ctags_vec;
	if (extra_tags.size() > 0) {
		ctags_vec.reserve(static_cast<size_t>(extra_tags.size()));
		for (int64_t i = 0; i < extra_tags.size(); i++) {
			std::string ts = probe_from_utf8(extra_tags[i]);
			int32_t tid = fight->k.intern_tag(ts);
			if (tid != fc::TAG_NONE) {
				if (tid < 0) {
					extra_tag_names[tid] = ts;
				}
				ctags_vec.push_back(tid);
			}
		}
	}
	std::string cid_str = comp_id.is_empty() ? std::string() : probe_from_utf8(comp_id);
	return fight->hit(att, dfn, c, dt, art, hk, trig, cid_str.empty() ? nullptr : &cid_str, pass_shields,
			ctags_vec.empty() ? nullptr : &ctags_vec);
}

double FightProbe::defend(int att_i, int dfn_i, double amt, const String &dtype, int art_idx, bool is_tick,
		bool is_companion) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	int dt = fc_bridge::index_of_name(fight->k.dt_names, dtype);
	if (dt < 0) {
		last_error = String("defend: unknown dtype: ") + dtype;
		return 0.0;
	}
	fc::Side &att = fight->side(att_i);
	fc::Side &dfn = fight->side(dfn_i);
	const fc::ArtDef *art = nullptr;
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < att.arts().size()) {
		art = &att.arts()[static_cast<size_t>(art_idx)];
	}
	return fight->defend(att, dfn, amt, dt, art, is_tick, is_companion, false, nullptr);
}

Dictionary FightProbe::extra_wards(int si, const String &dtype, int64_t hit_id, bool is_companion) {
	Dictionary out;
	out["count"] = 0;
	out["pts"] = PackedFloat64Array();
	if (!valid_side(si)) {
		return out;
	}
	int dt = fc_bridge::index_of_name(fight->k.dt_names, dtype);
	if (dt < 0) {
		last_error = String("extra_wards: unknown dtype: ") + dtype;
		return out;
	}
	fc::ExtraWardHits met = fight->extra_wards(fight->side(si), dt, hit_id, is_companion);
	out["count"] = static_cast<int>(met.size());
	PackedFloat64Array pts;
	pts.resize(static_cast<int64_t>(met.size()));
	for (size_t i = 0; i < met.size(); i++) {
		pts[static_cast<int64_t>(i)] = met.pts(i);
	}
	out["pts"] = pts;
	return out;
}

double FightProbe::tick(int src_i, int tgt_i, double amt, const String &dtype, const String &sid) {
	if (!valid_side(src_i) || !valid_side(tgt_i)) {
		return 0.0;
	}
	int dt = fc_bridge::index_of_name(fight->k.dt_names, dtype);
	if (dt < 0) {
		last_error = String("tick: unknown dtype: ") + dtype;
		return 0.0;
	}
	std::string sid_str = probe_from_utf8(sid);
	return fight->tick(fight->side(src_i), fight->side(tgt_i), amt, dt, sid_str);
}

double FightProbe::soul_hit(int att_i, int dfn_i, int art_idx) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	fc::Side &att = fight->side(att_i);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= att.arts().size()) {
		last_error = "soul_hit: art_idx out of range";
		return 0.0;
	}
	return fight->soul_hit(att, fight->side(dfn_i), att.arts()[static_cast<size_t>(art_idx)]);
}

double FightProbe::heal(int si, double amt, const String &source, bool ignore_taken) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	double before = s.healed;
	CharString cs = source.utf8();
	fight->heal(s, amt, cs.get_data(), ignore_taken);
	return s.healed - before;
}

bool FightProbe::pay(int si, int art_idx) {
	if (!valid_side(si)) {
		return false;
	}
	fc::Side &s = fight->side(si);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.arts().size()) {
		last_error = "pay: art_idx out of range";
		return false;
	}
	return fight->pay(s, s.arts()[static_cast<size_t>(art_idx)]);
}

void FightProbe::add_stacks(int src_i, int tgt_i, const String &el, double n, double dur, bool is_buff,
		const String &mark) {
	if (!valid_side(src_i) || !valid_side(tgt_i)) {
		return;
	}
	int e = fc_bridge::index_of_name(fight->k.el_names, el);
	if (e < 0) {
		last_error = String("add_stacks: unknown element: ") + el;
		return;
	}
	int32_t mark_id = fc::TAG_NONE;
	if (!mark.is_empty()) {
		std::string ms_str = probe_from_utf8(mark);
		mark_id = fight->k.intern_tag(ms_str);
		if (mark_id < 0 && mark_id != fc::TAG_NONE) {
			extra_tag_names[mark_id] = ms_str;
		}
	}
	fight->add_stacks(fight->side(src_i), fight->side(tgt_i), e, n, dur, is_buff, mark_id, false);
}

bool FightProbe::apply_status(int src_i, int tgt_i, const Dictionary &spec_dict) {
	if (!valid_side(src_i) || !valid_side(tgt_i)) {
		return false;
	}
	fc::StatusSpec sp;
	String serr;
	if (!fc_bridge::unpack_status_spec(fight->k, spec_dict, sp, serr, true)) {
		last_error = serr;
		return false;
	}
	if (sp.has_tag && sp.tag < 0 && sp.tag != fc::TAG_NONE) {
		if (spec_dict.has("tag")) {
			extra_tag_names[sp.tag] = probe_from_utf8(String(spec_dict["tag"]));
		} else if (spec_dict.has("extra") && spec_dict["extra"].get_type() == Variant::DICTIONARY) {
			Dictionary ex = spec_dict["extra"];
			if (ex.has("tag")) {
				extra_tag_names[sp.tag] = probe_from_utf8(String(ex["tag"]));
			}
		}
	}
	return fight->apply_status(fight->side(src_i), fight->side(tgt_i), sp, false);
}

double FightProbe::cleanse(int si, int n, const String &el) {
	if (!valid_side(si)) {
		return 0.0;
	}
	int e = -1;
	if (!el.is_empty()) {
		e = fc_bridge::index_of_name(fight->k.el_names, el);
		if (e < 0) {
			last_error = String("cleanse: unknown element: ") + el;
			return 0.0;
		}
	}
	return fight->cleanse(fight->side(si), n, e);
}

void FightProbe::cast_wards(int si) {
	if (valid_side(si)) {
		fight->cast_wards(fight->side(si));
	}
}

double FightProbe::evade_chance(int att_i, int dfn_i) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	return fight->evade_chance(fight->side(att_i), fight->side(dfn_i));
}

double FightProbe::crit_chance(int att_i, int dfn_i) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	return fight->crit_chance(fight->side(att_i), fight->side(dfn_i));
}

double FightProbe::slow(int si) {
	if (!valid_side(si)) {
		return 1.0;
	}
	return fight->slow(fight->side(si));
}

double FightProbe::layers_m(int si, int art_idx) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	const fc::ArtDef *art = nullptr;
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < s.arts().size()) {
		art = &s.arts()[static_cast<size_t>(art_idx)];
	}
	return fight->layers_m(s, art);
}

double FightProbe::supp(int att_i, int dfn_i, double pierce) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 1.0;
	}
	return fight->supp(fight->side(att_i), fight->side(dfn_i), pierce);
}

double FightProbe::art_speed(int si, int art_idx) {
	if (!valid_side(si)) {
		return 1.0;
	}
	fc::Side &s = fight->side(si);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.arts().size()) {
		last_error = "art_speed: art_idx out of range";
		return 1.0;
	}
	return fight->art_speed(s, s.arts()[static_cast<size_t>(art_idx)]);
}

void FightProbe::feed(int si, int art_idx) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.arts().size()) {
		last_error = "feed: art_idx out of range";
		return;
	}
	fight->feed(s, static_cast<size_t>(art_idx));
}

void FightProbe::stop_clock(int si, int64_t ms) {
	if (valid_side(si)) {
		fight->stop_clock(fight->side(si), ms);
	}
}

double FightProbe::talisman_cleanse(int si, int art_idx) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.arts().size()) {
		last_error = "talisman_cleanse: art_idx out of range";
		return 0.0;
	}
	return fight->talisman_cleanse(s, s.arts()[static_cast<size_t>(art_idx)]);
}

double FightProbe::fire_phu_bao_strike(int att_i, int dfn_i) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	return fight->fire_phu_bao_strike(fight->side(att_i), fight->side(dfn_i));
}

void FightProbe::try_start_pb(int si, int foe_i) {
	if (!valid_side(si) || !valid_side(foe_i)) {
		return;
	}
	fight->try_start_pb(fight->side(si), fight->side(foe_i));
}

double FightProbe::bsum(int si, const String &key) {
	if (!valid_side(si)) {
		return 0.0;
	}
	int bk = fc_bridge::buff_key_id(key);
	if (bk < 0) {
		return 0.0;
	}
	return fight->bsum(fight->side(si), bk);
}

double FightProbe::dsum(int si, const String &key) {
	if (!valid_side(si)) {
		return 0.0;
	}
	int dk = fc_bridge::debuff_key_id(key);
	if (dk < 0) {
		return 0.0;
	}
	return fight->dsum(fight->side(si), dk);
}

void FightProbe::escape_rolls() {
	if (fight) {
		fight->escape_rolls();
	}
}

void FightProbe::defeat_check() {
	if (fight) {
		fight->defeat_check();
	}
}

double FightProbe::m(int si, const String &key, const Dictionary &ctx) {
	if (!valid_side(si)) {
		return 0.0;
	}
	std::string ks = probe_from_utf8(key);
	fc::ModKeyId mk = fc::MK_L1;
	if (!fc::pack::parse_mod_key(ks, mk)) {
		last_error = String("m: unknown mod key: ") + key;
		return 0.0;
	}
	if (ctx.is_empty()) {
		return fight->m(fight->side(si), mk, nullptr);
	}
	fc::Context c;
	fc_bridge::unpack_context(fight->k, ctx, c, &extra_tag_names);
	return fight->m(fight->side(si), mk, &c);
}

double FightProbe::reading(int si, const String &key) {
	if (!valid_side(si)) {
		return 0.0;
	}
	std::string ks = probe_from_utf8(key);
	fc::ReadKeyId rk = fc::RK_COMPOSED;
	if (!probe_parse_reading_key(ks, rk)) {
		last_error = String("reading: unknown reading key: ") + key;
		return 0.0;
	}
	return fight->reading(fight->side(si), rk);
}

double FightProbe::lost_last(int si, const String &pool, int64_t window_ms) {
	if (!valid_side(si)) {
		return 0.0;
	}
	bool is_hp = (pool == "hp");
	return fight->lost_last(fight->side(si), is_hp, window_ms);
}

double FightProbe::charge_hours(int si, const String &cid, bool this_hour) {
	if (!valid_side(si)) {
		return 0.0;
	}
	std::string cs = probe_from_utf8(cid);
	uint64_t h = fc::fnv1a_64(cs);
	return fight->charge_hours(fight->side(si), -1, h, this_hour);
}

void FightProbe::upkeep(int si, const String &cid) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	std::string cs = probe_from_utf8(cid);
	int ci = find_counter_idx(s, fc::fnv1a_64(cs));
	if (ci < 0) {
		last_error = String("upkeep: unknown counter: ") + cid;
		return;
	}
	fight->upkeep(s, static_cast<size_t>(ci));
}

void FightProbe::move_own_debuffs(int si, double per) {
	if (valid_side(si)) {
		fight->move_own_debuffs(fight->side(si), per);
	}
}

int FightProbe::counted_curses(int holder_i, int target_i) {
	if (!valid_side(holder_i) || !valid_side(target_i)) {
		return 0;
	}
	return fight->counted_curses(fight->side(holder_i), fight->side(target_i));
}

void FightProbe::fire_event(int si, const String &ev_name, const Dictionary &ev) {
	if (!valid_side(si)) {
		return;
	}
	std::string es = probe_from_utf8(ev_name);
	fc::EventId ev_id = fc::EV_ALWAYS;
	if (!fc::pack::parse_event_id(es, ev_id)) {
		last_error = String("fire_event: unknown event: ") + ev_name;
		return;
	}
	fc::Context ctx;
	if (!ev.is_empty()) {
		fc_bridge::unpack_context(fight->k, ev, ctx, &extra_tag_names);
	}
	fight->fire_event(fight->side(si), ev_id, ctx);
}

void FightProbe::spend_banked(int si, const String &ev_name, const Dictionary &ev) {
	if (!valid_side(si)) {
		return;
	}
	std::string es = probe_from_utf8(ev_name);
	fc::EventId ev_id = fc::EV_ALWAYS;
	if (!fc::pack::parse_event_id(es, ev_id)) {
		last_error = String("spend_banked: unknown event: ") + ev_name;
		return;
	}
	fc::Context ctx;
	if (!ev.is_empty()) {
		fc_bridge::unpack_context(fight->k, ev, ctx, &extra_tag_names);
	}
	fc::EffectRunner::spend_banked(*fight, fight->side(si), ev_id, ctx);
}

void FightProbe::run_actions(int si, const Array &packed_actions, const Dictionary &ev) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	const fc::Profile &p = *s.p;
	auto counter_index = build_counter_index(p);
	auto state_index = build_state_index(p);
	auto meter_index = build_meter_index(p);

	std::vector<fc::ActionDef> actions;
	actions.reserve(static_cast<size_t>(packed_actions.size()));
	for (int i = 0; i < packed_actions.size(); i++) {
		if (packed_actions[i].get_type() != Variant::DICTIONARY) {
			last_error = "run_actions: action entry must be a Dictionary";
			return;
		}
		fc::ActionDef act;
		String aerr;
		if (!fc_bridge::unpack_action(fight->k, counter_index, state_index, meter_index, packed_actions[i], act,
					aerr)) {
			last_error = String("run_actions: ") + aerr;
			return;
		}
		actions.push_back(std::move(act));
	}
	fc::EffectDef tmp_eff;
	tmp_eff.id = "t";
	tmp_eff.id_hash = fc::fnv1a_64(tmp_eff.id);
	tmp_eff.on = fc::EV_ALWAYS;
	fc::Context ev_ctx;
	if (!ev.is_empty()) {
		fc_bridge::unpack_context(fight->k, ev, ev_ctx, &extra_tag_names);
	}
	fc::EffectRunner::run(*fight, s, tmp_eff, actions, 1.0, ev_ctx, false);
}

double FightProbe::eval_read(int si, const Dictionary &packed_read, const Dictionary &ev) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	auto counter_index = build_counter_index(*s.p);
	fc::ReadDef rdef;
	String rerr;
	if (!fc_bridge::unpack_read(fight->k, counter_index, packed_read, rdef, rerr)) {
		last_error = String("eval_read: ") + rerr;
		return 0.0;
	}
	if (ev.is_empty()) {
		return fc::EffectRunner::read(*fight, s, rdef, nullptr);
	}
	fc::Context ev_ctx;
	fc_bridge::unpack_context(fight->k, ev, ev_ctx, &extra_tag_names);
	return fc::EffectRunner::read(*fight, s, rdef, &ev_ctx);
}

bool FightProbe::holds(int si, const Array &packed_conds, const Dictionary &ev) {
	if (!valid_side(si)) {
		return false;
	}
	fc::Side &s = fight->side(si);
	auto counter_index = build_counter_index(*s.p);
	std::vector<fc::CondDef> conds;
	conds.reserve(static_cast<size_t>(packed_conds.size()));
	for (int i = 0; i < packed_conds.size(); i++) {
		if (packed_conds[i].get_type() != Variant::DICTIONARY) {
			last_error = "holds: cond entry must be a Dictionary";
			return false;
		}
		fc::CondDef cd;
		String cerr;
		if (!fc_bridge::unpack_cond(fight->k, counter_index, packed_conds[i], cd, cerr)) {
			last_error = String("holds: ") + cerr;
			return false;
		}
		conds.push_back(std::move(cd));
	}
	if (ev.is_empty()) {
		return fc::EffectRunner::holds(*fight, s, conds, nullptr);
	}
	fc::Context ev_ctx;
	fc_bridge::unpack_context(fight->k, ev, ev_ctx, &extra_tag_names);
	return fc::EffectRunner::holds(*fight, s, conds, &ev_ctx);
}

bool FightProbe::matches(const Dictionary &filt, const Dictionary &ctx) {
	if (!fight) {
		return false;
	}
	fc::FilterDef fdef;
	String ferr;
	if (!fc_bridge::unpack_filter(fight->k, filt, fdef, ferr)) {
		last_error = String("matches: ") + ferr;
		return false;
	}
	if (ctx.is_empty()) {
		return fc::EffectRunner::matches(fight->k, fdef, nullptr);
	}
	fc::Context c;
	fc_bridge::unpack_context(fight->k, ctx, c, &extra_tag_names);
	return fc::EffectRunner::matches(fight->k, fdef, &c);
}

double FightProbe::get_counter(int si, const String &cid) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	std::string cs = probe_from_utf8(cid);
	uint64_t h = fc::fnv1a_64(cs);
	int ci = find_counter_idx(s, h);
	if (ci >= 0) {
		const fc::CounterDef &cd = fc::at_checked(s.p->counter_defs, static_cast<size_t>(ci));
		if (cd.each_for != 0.0) {
			auto &times = fc::at_checked(s.counter_times, static_cast<size_t>(ci));
			fc::EffectRunner::prune_live_times(times, fight->t);
			return static_cast<double>(times.size());
		}
		return fc::at_checked(s.counters, static_cast<size_t>(ci));
	}
	for (const fc::ExtraCounter &ec : s.extra_counters) {
		if (ec.id_hash == h) {
			return ec.val;
		}
	}
	return 0.0;
}

void FightProbe::set_counter(int si, const String &cid, double val) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	std::string cs = probe_from_utf8(cid);
	uint64_t h = fc::fnv1a_64(cs);
	int ci = find_counter_idx(s, h);
	if (ci >= 0) {
		fc::at_checked(s.counters, static_cast<size_t>(ci)) = val;
		return;
	}
	extra_hash_names[h] = cs;
	for (fc::ExtraCounter &ec : s.extra_counters) {
		if (ec.id_hash == h) {
			ec.val = val;
			return;
		}
	}
	s.extra_counters.push_back(fc::ExtraCounter{ h, val });
}

PackedInt64Array FightProbe::get_counter_times(int si, const String &cid) {
	PackedInt64Array out;
	if (!valid_side(si)) {
		return out;
	}
	fc::Side &s = fight->side(si);
	std::string cs = probe_from_utf8(cid);
	int ci = find_counter_idx(s, fc::fnv1a_64(cs));
	if (ci < 0 || static_cast<size_t>(ci) >= s.counter_times.size()) {
		return out;
	}
	const auto &times = s.counter_times[static_cast<size_t>(ci)];
	out.resize(static_cast<int64_t>(times.size()));
	for (size_t i = 0; i < times.size(); i++) {
		out[static_cast<int64_t>(i)] = times[i];
	}
	return out;
}

void FightProbe::set_counter_times(int si, const String &cid, const PackedInt64Array &times) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	std::string cs = probe_from_utf8(cid);
	int ci = find_counter_idx(s, fc::fnv1a_64(cs));
	if (ci < 0 || static_cast<size_t>(ci) >= s.counter_times.size()) {
		last_error = String("set_counter_times: unknown counter: ") + cid;
		return;
	}
	auto &dst = s.counter_times[static_cast<size_t>(ci)];
	dst.clear();
	dst.reserve(static_cast<size_t>(times.size()));
	for (int64_t i = 0; i < times.size(); i++) {
		dst.push_back(times[i]);
	}
}

Array FightProbe::get_fire_log(int si) {
	Array out;
	if (!valid_side(si)) {
		return out;
	}
	const fc::Side &s = fight->side(si);
	for (const fc::FireLogEntry &fl : s.fire_log) {
		Dictionary d;
		d["t"] = fl.t;
		d["art_id"] = resolve_hash_name(s, fl.art_id_hash);
		d["group"] = resolve_hash_name(s, fl.group_hash);
		PackedStringArray tags;
		tags.resize(static_cast<int64_t>(fl.n_tags));
		for (int i = 0; i < fl.n_tags; i++) {
			tags[static_cast<int64_t>(i)] = resolve_tag_name(fl.tags[i]);
		}
		d["tags"] = tags;
		out.push_back(d);
	}
	return out;
}

void FightProbe::set_fire_log(int si, const Array &entries) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	s.fire_log.clear();
	s.fire_log.reserve(static_cast<size_t>(entries.size()));
	auto add_tags = [&](const Variant &tv, fc::FireLogEntry &fl) {
		if (tv.get_type() == Variant::ARRAY) {
			Array ta = tv;
			for (int j = 0; j < ta.size() && fl.n_tags < fc::MAX_CTX_TAGS; j++) {
				std::string ts = probe_from_utf8(String(ta[j]));
				int32_t tid = fight->k.intern_tag(ts);
				if (tid != fc::TAG_NONE) {
					if (tid < 0) {
						extra_tag_names[tid] = ts;
					}
					fl.tags[fl.n_tags++] = tid;
				}
			}
		} else if (tv.get_type() == Variant::PACKED_STRING_ARRAY) {
			PackedStringArray ta = tv;
			for (int j = 0; j < ta.size() && fl.n_tags < fc::MAX_CTX_TAGS; j++) {
				std::string ts = probe_from_utf8(ta[j]);
				int32_t tid = fight->k.intern_tag(ts);
				if (tid != fc::TAG_NONE) {
					if (tid < 0) {
						extra_tag_names[tid] = ts;
					}
					fl.tags[fl.n_tags++] = tid;
				}
			}
		}
	};
	for (int i = 0; i < entries.size(); i++) {
		fc::FireLogEntry fl;
		fl.art_id_hash = fc::EMPTY_STR_HASH;
		fl.group_hash = fc::EMPTY_STR_HASH;
		if (entries[i].get_type() == Variant::DICTIONARY) {
			Dictionary ed = entries[i];
			fl.t = ed.has("t") ? static_cast<int64_t>(ed["t"]) : 0;
			if (ed.has("art_id") && ed["art_id"].get_type() != Variant::NIL) {
				std::string aid = probe_from_utf8(String(ed["art_id"]));
				fl.art_id_hash = fc::fnv1a_64(aid);
				if (!aid.empty()) {
					extra_hash_names[fl.art_id_hash] = aid;
				}
			}
			if (ed.has("group") && ed["group"].get_type() != Variant::NIL) {
				std::string grp = probe_from_utf8(String(ed["group"]));
				fl.group_hash = fc::fnv1a_64(grp);
				if (!grp.empty()) {
					extra_hash_names[fl.group_hash] = grp;
				}
			}
			if (ed.has("tags") && ed["tags"].get_type() != Variant::NIL) {
				add_tags(ed["tags"], fl);
			}
			s.fire_log.push_back(fl);
		} else if (entries[i].get_type() == Variant::ARRAY) {
			// Matches GDScript FighterState.fire_log row layout: [t, art_id, tags, group].
			Array ea = entries[i];
			if (ea.size() >= 2) {
				fl.t = static_cast<int64_t>(ea[0]);
				std::string aid = probe_from_utf8(String(ea[1]));
				fl.art_id_hash = fc::fnv1a_64(aid);
				if (!aid.empty()) {
					extra_hash_names[fl.art_id_hash] = aid;
				}
				if (ea.size() >= 3 && ea[2].get_type() != Variant::NIL) {
					add_tags(ea[2], fl);
				}
				if (ea.size() >= 4 && ea[3].get_type() != Variant::NIL) {
					std::string grp = probe_from_utf8(String(ea[3]));
					fl.group_hash = fc::fnv1a_64(grp);
					if (!grp.empty()) {
						extra_hash_names[fl.group_hash] = grp;
					}
				}
				s.fire_log.push_back(fl);
			}
		}
	}
}

Dictionary FightProbe::get_meters(int si) {
	Dictionary out;
	if (!valid_side(si)) {
		return out;
	}
	const fc::Side &s = fight->side(si);
	for (size_t i = 0; i < s.p->meters.size() && i < s.meters.size(); i++) {
		const std::string &mid = s.p->meters[i].id;
		out[probe_to_utf8(mid)] = static_cast<int64_t>(s.meters[i]);
	}
	return out;
}

double FightProbe::get_sward(int si) {
	return valid_side(si) ? fight->side(si).sward : 0.0;
}

int FightProbe::get_decoys(int si) {
	return valid_side(si) ? fight->side(si).decoys : 0;
}

PackedInt64Array FightProbe::get_soul_charges(int si) {
	PackedInt64Array out;
	if (!valid_side(si)) {
		return out;
	}
	const auto &sc = fight->side(si).soul_charges;
	out.resize(static_cast<int64_t>(sc.size()));
	for (size_t i = 0; i < sc.size(); i++) {
		out[static_cast<int64_t>(i)] = sc[i];
	}
	return out;
}

PackedInt64Array FightProbe::get_curse_charges(int si) {
	PackedInt64Array out;
	if (!valid_side(si)) {
		return out;
	}
	const auto &cc = fight->side(si).curse_charges;
	out.resize(static_cast<int64_t>(cc.size()));
	for (size_t i = 0; i < cc.size(); i++) {
		out[static_cast<int64_t>(i)] = cc[i];
	}
	return out;
}

Array FightProbe::get_summons(int si) {
	Array out;
	if (!valid_side(si)) {
		return out;
	}
	const fc::Side &s = fight->side(si);
	const fc::Constants &k = fight->k;
	for (const fc::SummonState &sm : s.summons) {
		Dictionary d;
		d["id"] = static_cast<int64_t>(sm.id);
		d["c"] = sm.c;
		d["dtype"] = (sm.dtype >= 0 && static_cast<size_t>(sm.dtype) < k.dt_names.size())
				? probe_to_utf8(k.dt_names[static_cast<size_t>(sm.dtype)])
				: String();
		d["cd_ms"] = sm.cd_ms;
		d["next_ms"] = sm.next_ms;
		d["until_ms"] = sm.until_ms;
		d["base_cd"] = sm.base_cd;
		out.push_back(d);
	}
	return out;
}

Dictionary FightProbe::get_statuses(int si) {
	if (!valid_side(si)) {
		return Dictionary();
	}
	return pack_statuses(fight->side(si));
}

Array FightProbe::get_buffs(int si) {
	if (!valid_side(si)) {
		return Array();
	}
	return pack_batches(fight->side(si).buffs);
}

Array FightProbe::get_debuffs(int si) {
	if (!valid_side(si)) {
		return Array();
	}
	return pack_batches(fight->side(si).debuffs);
}

#endif // DEBUG_ENABLED
