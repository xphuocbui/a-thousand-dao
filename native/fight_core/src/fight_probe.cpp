#include "fight_probe.h"

#ifdef DEBUG_ENABLED

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

using namespace godot;

namespace {

bool probe_parse_event_id(const std::string &s, fc::EventId &out) {
	static const struct {
		const char *name;
		fc::EventId id;
	} kEvents[] = {
		{ "always", fc::EV_ALWAYS },
		{ "fight_start", fc::EV_FIGHT_START },
		{ "pulse", fc::EV_PULSE },
		{ "art_fired", fc::EV_ART_FIRED },
		{ "hit_landed", fc::EV_HIT_LANDED },
		{ "crit", fc::EV_CRIT },
		{ "evaded", fc::EV_EVADED },
		{ "was_evaded", fc::EV_WAS_EVADED },
		{ "was_hit", fc::EV_WAS_HIT },
		{ "hit_stopped", fc::EV_HIT_STOPPED },
		{ "tick_dealt", fc::EV_TICK_DEALT },
		{ "tick_taken", fc::EV_TICK_TAKEN },
		{ "heal_restored", fc::EV_HEAL_RESTORED },
		{ "healed", fc::EV_HEAL_RESTORED },
		{ "heal_overflow", fc::EV_HEAL_OVERFLOW },
		{ "overflow", fc::EV_OVERFLOW },
		{ "foe_ward_paid", fc::EV_FOE_WARD_PAID },
		{ "foe_cost_extra", fc::EV_FOE_COST_EXTRA },
		{ "shield_broken", fc::EV_SHIELD_BROKEN },
		{ "status_applied", fc::EV_STATUS_APPLIED },
		{ "cleansed", fc::EV_CLEANSED },
		{ "soul_hit", fc::EV_SOUL_HIT },
		{ "buff_gained", fc::EV_BUFF_GAINED },
		{ "batch_ended", fc::EV_BATCH_ENDED },
		{ "batch_expired", fc::EV_BATCH_ENDED },
		{ "blocked", fc::EV_BLOCKED },
		{ "ward_absorbed", fc::EV_WARD_ABSORBED },
		{ "wounded", fc::EV_WOUNDED },
		{ "broken", fc::EV_BROKEN },
		{ "escape_failed", fc::EV_ESCAPE_FAILED },
		{ "qi_drained", fc::EV_QI_DRAINED },
		{ "down", fc::EV_DOWN },
		{ "refused", fc::EV_REFUSED },
		{ "step_unlocked", fc::EV_STEP_UNLOCKED },
		{ "empowered", fc::EV_EMPOWERED },
		{ "kill", fc::EV_KILL },
		{ "pill_burned", fc::EV_PILL_BURNED },
		{ "soul_taken", fc::EV_SOUL_TAKEN },
		{ "decoy_struck", fc::EV_DECOY_STRUCK },
	};
	for (const auto &e : kEvents) {
		if (s == e.name) {
			out = e.id;
			return true;
		}
	}
	return false;
}

bool probe_parse_mod_key(const std::string &s, fc::ModKeyId &out) {
	static const struct {
		const char *name;
		fc::ModKeyId id;
	} kModKeys[] = {
		{ "L1", fc::MK_L1 },
		{ "L2", fc::MK_L2 },
		{ "L3", fc::MK_L3 },
		{ "L4", fc::MK_L4 },
		{ "L5", fc::MK_L5 },
		{ "dmg_more", fc::MK_DMG_MORE },
		{ "crit", fc::MK_CRIT },
		{ "crit_mult", fc::MK_CRIT_MULT },
		{ "evade", fc::MK_EVADE },
		{ "acc", fc::MK_ACC },
		{ "resist", fc::MK_RESIST },
		{ "pen", fc::MK_PEN },
		{ "pierce", fc::MK_PIERCE },
		{ "block", fc::MK_BLOCK },
		{ "tick_block", fc::MK_TICK_BLOCK },
		{ "bypass", fc::MK_BYPASS },
		{ "ward_bill", fc::MK_WARD_BILL },
		{ "art_speed", fc::MK_ART_SPEED },
		{ "basic_speed", fc::MK_BASIC_SPEED },
		{ "opening_haste", fc::MK_OPENING_HASTE },
		{ "basic_coef", fc::MK_BASIC_COEF },
		{ "cost_red", fc::MK_COST_RED },
		{ "hp_cost_red", fc::MK_HP_COST_RED },
		{ "art_cost_hp", fc::MK_ART_COST_HP },
		{ "blood_cast", fc::MK_BLOOD_CAST },
		{ "shield_pays", fc::MK_SHIELD_PAYS },
		{ "regen", fc::MK_REGEN },
		{ "no_regen", fc::MK_NO_REGEN },
		{ "hregen", fc::MK_HREGEN },
		{ "hregen_inc", fc::MK_HREGEN_INC },
		{ "healing", fc::MK_HEALING },
		{ "heal_taken", fc::MK_HEAL_TAKEN },
		{ "heal_cap", fc::MK_HEAL_CAP },
		{ "gain_on_hit", fc::MK_GAIN_ON_HIT },
		{ "leech_qi", fc::MK_LEECH_QI },
		{ "leech_hp", fc::MK_LEECH_HP },
		{ "dampen_taken", fc::MK_DAMPEN_TAKEN },
		{ "soul_res", fc::MK_SOUL_RES },
		{ "foe_soul_res", fc::MK_FOE_SOUL_RES },
		{ "x_soul", fc::MK_X_SOUL },
		{ "stack_grant", fc::MK_STACK_GRANT },
		{ "stack_dur", fc::MK_STACK_DUR },
		{ "status_dur", fc::MK_STATUS_DUR },
		{ "status_resist", fc::MK_STATUS_RESIST },
		{ "timer_resist", fc::MK_TIMER_RESIST },
		{ "curse_effect", fc::MK_CURSE_EFFECT },
		{ "curse_fast", fc::MK_CURSE_FAST },
		{ "companion_speed", fc::MK_COMPANION_SPEED },
		{ "companion_power", fc::MK_COMPANION_POWER },
		{ "shield_hold", fc::MK_SHIELD_HOLD },
		{ "qi_on_crit", fc::MK_QI_ON_CRIT },
		{ "cast_ward_dur", fc::MK_CAST_WARD_DUR },
		{ "escape", fc::MK_ESCAPE },
		{ "lock", fc::MK_LOCK },
		{ "talisman_fast", fc::MK_TALISMAN_FAST },
		{ "ward_pct", fc::MK_WARD_PCT },
		{ "no_block", fc::MK_NO_BLOCK },
		{ "ignore_block", fc::MK_IGNORE_BLOCK },
		{ "no_body_shield", fc::MK_NO_BODY_SHIELD },
		{ "no_evade", fc::MK_NO_EVADE },
		{ "no_gain_on_hit", fc::MK_NO_GAIN_ON_HIT },
		{ "sure_crit", fc::MK_SURE_CRIT },
		{ "crit_cap_to", fc::MK_CRIT_CAP_TO },
		{ "speed_locked", fc::MK_SPEED_LOCKED },
		{ "overheat", fc::MK_OVERHEAT },
		{ "status_immune", fc::MK_STATUS_IMMUNE },
		{ "tick_to_heal", fc::MK_TICK_TO_HEAL },
		{ "counted_crit", fc::MK_COUNTED_CRIT },
		{ "delay_immune", fc::MK_DELAY_IMMUNE },
		{ "reflect_first", fc::MK_REFLECT_FIRST },
		{ "stack_more", fc::MK_STACK_MORE },
		{ "unmoved", fc::MK_UNMOVED },
		{ "counted_curse_per", fc::MK_COUNTED_CURSE_PER },
		{ "next_art_cost", fc::MK_NEXT_ART_COST },
		{ "ward_fixed", fc::MK_WARD_FIXED },
		{ "soul_reflect", fc::MK_SOUL_REFLECT },
		{ "curse_reflect", fc::MK_CURSE_REFLECT },
	};
	for (const auto &m : kModKeys) {
		if (s == m.name) {
			out = m.id;
			return true;
		}
	}
	return false;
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

bool probe_parse_ctx_kind(const std::string &s, int &out) {
	if (s == "art") {
		out = fc::CK_ART;
	} else if (s == "basic") {
		out = fc::CK_BASIC;
	} else if (s == "companion") {
		out = fc::CK_COMPANION;
	} else if (s == "trigger") {
		out = fc::CK_TRIGGER;
	} else if (s == "buff") {
		out = fc::CK_BUFF;
	} else if (s == "debuff") {
		out = fc::CK_DEBUFF;
	} else if (s == "curse") {
		out = fc::CK_CURSE;
	} else if (s == "tick") {
		out = fc::CK_TICK;
	} else if (s == "pulse") {
		out = fc::CK_PULSE;
	} else if (s == "phu_bao") {
		out = fc::CK_PHU_BAO;
	} else {
		return false;
	}
	return true;
}

void probe_unpack_context(const fc::Constants &k, const Dictionary &d, fc::Context &out,
		std::unordered_map<int32_t, std::string> &extra_tag_names) {
	out = fc::Context();
	if (d.has("dtype") && d["dtype"].get_type() != Variant::NIL) {
		int dt = fc_bridge::index_of_name(k.dt_names, String(d["dtype"]));
		if (dt >= 0) {
			out.dtype = dt;
		}
	}
	if (d.has("element") && d["element"].get_type() != Variant::NIL) {
		int el = fc_bridge::index_of_name(k.el_names, String(d["element"]));
		if (el >= 0) {
			out.element = el;
			out.has_element = true;
		}
	}
	if (d.has("kind") && d["kind"].get_type() != Variant::NIL) {
		int ck = fc::CK_NONE;
		if (probe_parse_ctx_kind(String(d["kind"]).utf8().get_data(), ck)) {
			out.kind = ck;
		}
	}
	if (d.has("status") && d["status"].get_type() != Variant::NIL) {
		std::string sv = String(d["status"]).utf8().get_data();
		out.status_hash = fc::fnv1a_64(sv);
	}
	if (d.has("art_id") && d["art_id"].get_type() != Variant::NIL) {
		std::string sv = String(d["art_id"]).utf8().get_data();
		out.art_id_hash = fc::fnv1a_64(sv);
	}
	if (d.has("source") && d["source"].get_type() != Variant::NIL) {
		std::string sv = String(d["source"]).utf8().get_data();
		out.source_hash = fc::fnv1a_64(sv);
	}
	if (d.has("group") && d["group"].get_type() != Variant::NIL) {
		std::string sv = String(d["group"]).utf8().get_data();
		out.group_hash = fc::fnv1a_64(sv);
	}
	if (d.has("is_crit") && d["is_crit"].get_type() != Variant::NIL) {
		out.is_crit = static_cast<bool>(d["is_crit"]);
	} else if (d.has("crit") && d["crit"].get_type() != Variant::NIL) {
		out.is_crit = static_cast<bool>(d["crit"]);
	}
	if (d.has("stopped") && d["stopped"].get_type() != Variant::NIL) {
		out.stopped = static_cast<bool>(d["stopped"]);
	}
	if (d.has("emitted") && d["emitted"].get_type() != Variant::NIL) {
		out.emitted = static_cast<bool>(d["emitted"]);
	}
	if (d.has("pass_shields") && d["pass_shields"].get_type() != Variant::NIL) {
		out.pass_shields = static_cast<bool>(d["pass_shields"]);
	}
	if (d.has("strip") && d["strip"].get_type() != Variant::NIL) {
		out.strip = static_cast<bool>(d["strip"]);
	}
	if (d.has("tags") && d["tags"].get_type() != Variant::NIL) {
		Variant tv = d["tags"];
		if (tv.get_type() == Variant::ARRAY) {
			Array ta = tv;
			for (int i = 0; i < ta.size(); i++) {
				std::string ts = String(ta[i]).utf8().get_data();
				int32_t tid = k.intern_tag(ts);
				if (tid < 0 && tid != fc::TAG_NONE) {
					extra_tag_names[tid] = ts;
				}
				out.add_tag(tid);
			}
		} else if (tv.get_type() == Variant::PACKED_STRING_ARRAY) {
			PackedStringArray ta = tv;
			for (int i = 0; i < ta.size(); i++) {
				std::string ts = ta[i].utf8().get_data();
				int32_t tid = k.intern_tag(ts);
				if (tid < 0 && tid != fc::TAG_NONE) {
					extra_tag_names[tid] = ts;
				}
				out.add_tag(tid);
			}
		}
	}
	auto read_num = [&](const char *key, double &dst) {
		String sk(key);
		if (d.has(sk) && d[sk].get_type() != Variant::NIL) {
			dst = static_cast<double>(d[sk]);
		}
	};
	read_num("amount", out.amount);
	read_num("share", out.share);
	read_num("overflow", out.overflow);
	read_num("cost", out.cost);
	read_num("hp_paid_share", out.hp_paid_share);
	read_num("stacks", out.stacks);
	read_num("qi", out.qi);
	read_num("rekindled", out.rekindled);
	read_num("stance_ward", out.stance_ward);
	read_num("talisman_ward", out.talisman_ward);
	read_num("in_turn", out.in_turn);
	read_num("movement", out.movement);
	read_num("step", out.step);
	read_num("grade", out.grade);
	read_num("failed", out.failed);
	read_num("reflected", out.reflected);
	if (d.has("slot") && d["slot"].get_type() != Variant::NIL) {
		out.slot = static_cast<int>(d["slot"]);
	}
}

int find_counter_idx(const fc::Side &s, uint64_t cid_hash) {
	for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
		if (s.p->counter_defs[i].id_hash == cid_hash) {
			return static_cast<int>(i);
		}
	}
	return -1;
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

	ClassDB::bind_method(D_METHOD("get_side_state", "si"), &FightProbe::get_side_state);
	ClassDB::bind_method(D_METHOD("set_side_hp", "si", "v"), &FightProbe::set_side_hp);
	ClassDB::bind_method(D_METHOD("set_side_qi", "si", "v"), &FightProbe::set_side_qi);
	ClassDB::bind_method(D_METHOD("set_side_ready", "si", "slot", "ms"), &FightProbe::set_side_ready);
	ClassDB::bind_method(D_METHOD("set_side_basic_ready", "si", "ms"), &FightProbe::set_side_basic_ready);
	ClassDB::bind_method(D_METHOD("set_side_shield_left", "si", "idx", "v"), &FightProbe::set_side_shield_left);
	ClassDB::bind_method(D_METHOD("set_side_body_bar", "si", "v"), &FightProbe::set_side_body_bar);
	ClassDB::bind_method(D_METHOD("set_side_protect_swap", "si", "el", "swap_buff"),
			&FightProbe::set_side_protect_swap);

	ClassDB::bind_method(D_METHOD("pulse", "si"), &FightProbe::pulse);
	ClassDB::bind_method(D_METHOD("act", "si"), &FightProbe::act);
	ClassDB::bind_method(D_METHOD("hit", "att_i", "dfn_i", "c", "dtype", "art_idx", "kind", "trig"), &FightProbe::hit,
			DEFVAL(-1), DEFVAL(String("art")), DEFVAL(false));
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

String FightProbe::resolve_tag_name(int32_t tid) const {
	if (tid == fc::TAG_NONE || !ref_k.is_valid()) {
		return String();
	}
	const std::string &dense = ref_k->k.tag_name(tid);
	if (!dense.empty()) {
		return String::utf8(dense.c_str(), static_cast<int64_t>(dense.size()));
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
		return String::utf8(it->second.c_str(), static_cast<int64_t>(it->second.size()));
	}
	return String();
}

String FightProbe::resolve_hash_name(const fc::Side &s, uint64_t h) const {
	if (h == 0ULL || h == fc::EMPTY_STR_HASH) {
		return String();
	}
	if (s.p != nullptr) {
		for (const fc::ArtDef &art : s.p->arts) {
			if (art.id_hash == h) {
				return String::utf8(art.id.c_str(), static_cast<int64_t>(art.id.size()));
			}
			if (art.group_hash == h) {
				return String::utf8(art.group.c_str(), static_cast<int64_t>(art.group.size()));
			}
		}
	}
	auto it = extra_hash_names.find(h);
	if (it != extra_hash_names.end()) {
		return String::utf8(it->second.c_str(), static_cast<int64_t>(it->second.size()));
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
		bd["el"] = String(fc::at_checked(k.el_names, static_cast<size_t>(b.el)).c_str());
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
		sd["tag"] = stt.has_tag ? resolve_tag_name(stt.tag) : String();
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
		statuses[String(k.status[static_cast<size_t>(sid)].name.c_str())] = sd;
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
			lockouts[String(k.status[sid].name.c_str())] = s.lockouts[sid];
		}
	}
	d["lockouts"] = lockouts;

	d["sward_peak"] = s.sward_peak;
	d["decoys"] = s.decoys;
	d["avoided"] = s.avoided;
	d["refusals_left"] = s.refusals_left;
	d["reflected"] = s.reflected;
	d["state"] = s.state_idx >= 0
			? String::utf8(s.p->states[static_cast<size_t>(s.state_idx)].id.c_str(),
					  static_cast<int64_t>(s.p->states[static_cast<size_t>(s.state_idx)].id.size()))
			: String();
	d["state_since"] = s.state_since;
	d["pill_used"] = s.pill_used;
	d["window_on"] = s.window_on;
	d["pb_charges_used"] = s.pb_charges_used;
	d["pb_blood_hp_paid"] = s.pb_blood_hp_paid;
	d["meters"] = get_meters(si);
	d["soul_charges"] = get_soul_charges(si);
	d["curse_charges"] = get_curse_charges(si);
	d["summons"] = get_summons(si);

	Dictionary counters;
	for (size_t ci = 0; ci < s.p->counter_defs.size(); ci++) {
		const fc::CounterDef &cd = s.p->counter_defs[ci];
		String cname = String::utf8(cd.id.c_str(), static_cast<int64_t>(cd.id.size()));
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
			counters[String::utf8(it->second.c_str(), static_cast<int64_t>(it->second.size()))] = ec.val;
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
	return d;
}

void FightProbe::set_side_hp(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).hp = v;
	}
}

void FightProbe::set_side_qi(int si, double v) {
	if (valid_side(si)) {
		fight->side(si).qi = v;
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
		fight->side(si).body_bar = v;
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

double FightProbe::hit(int att_i, int dfn_i, double c, const String &dtype, int art_idx, const String &kind,
		bool trig) {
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
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < att.p->arts.size()) {
		art = &att.p->arts[static_cast<size_t>(art_idx)];
	}
	int hk = fc::HK_ART;
	if (kind == "basic") {
		hk = fc::HK_BASIC;
	} else if (kind == "companion") {
		hk = fc::HK_COMPANION;
	} else if (kind == "trigger") {
		hk = fc::HK_TRIGGER;
	}
	return fight->hit(att, dfn, c, dt, art, hk, trig, nullptr, false);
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
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < att.p->arts.size()) {
		art = &att.p->arts[static_cast<size_t>(art_idx)];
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
	std::string sid_str = sid.utf8().get_data();
	return fight->tick(fight->side(src_i), fight->side(tgt_i), amt, dt, sid_str);
}

double FightProbe::soul_hit(int att_i, int dfn_i, int art_idx) {
	if (!valid_side(att_i) || !valid_side(dfn_i)) {
		return 0.0;
	}
	fc::Side &att = fight->side(att_i);
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= att.p->arts.size()) {
		last_error = "soul_hit: art_idx out of range";
		return 0.0;
	}
	return fight->soul_hit(att, fight->side(dfn_i), att.p->arts[static_cast<size_t>(art_idx)]);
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
	if (art_idx < 0 || static_cast<size_t>(art_idx) >= s.p->arts.size()) {
		last_error = "pay: art_idx out of range";
		return false;
	}
	return fight->pay(s, s.p->arts[static_cast<size_t>(art_idx)]);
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
		std::string ms_str = mark.utf8().get_data();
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
			extra_tag_names[sp.tag] = String(spec_dict["tag"]).utf8().get_data();
		} else if (spec_dict.has("extra") && spec_dict["extra"].get_type() == Variant::DICTIONARY) {
			Dictionary ex = spec_dict["extra"];
			if (ex.has("tag")) {
				extra_tag_names[sp.tag] = String(ex["tag"]).utf8().get_data();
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
	if (art_idx >= 0 && static_cast<size_t>(art_idx) < s.p->arts.size()) {
		art = &s.p->arts[static_cast<size_t>(art_idx)];
	}
	return fight->layers_m(s, art);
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
	std::string ks = key.utf8().get_data();
	fc::ModKeyId mk = fc::MK_L1;
	if (!probe_parse_mod_key(ks, mk)) {
		last_error = String("m: unknown mod key: ") + key;
		return 0.0;
	}
	if (ctx.is_empty()) {
		return fight->m(fight->side(si), mk, nullptr);
	}
	fc::Context c;
	probe_unpack_context(fight->k, ctx, c, extra_tag_names);
	return fight->m(fight->side(si), mk, &c);
}

double FightProbe::reading(int si, const String &key) {
	if (!valid_side(si)) {
		return 0.0;
	}
	std::string ks = key.utf8().get_data();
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
	std::string cs = cid.utf8().get_data();
	uint64_t h = fc::fnv1a_64(cs);
	return fight->charge_hours(fight->side(si), -1, h, this_hour);
}

void FightProbe::upkeep(int si, const String &cid) {
	if (!valid_side(si)) {
		return;
	}
	fc::Side &s = fight->side(si);
	std::string cs = cid.utf8().get_data();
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
	std::string es = ev_name.utf8().get_data();
	fc::EventId ev_id = fc::EV_ALWAYS;
	if (!probe_parse_event_id(es, ev_id)) {
		last_error = String("fire_event: unknown event: ") + ev_name;
		return;
	}
	fc::Context ctx;
	if (!ev.is_empty()) {
		probe_unpack_context(fight->k, ev, ctx, extra_tag_names);
	}
	fight->fire_event(fight->side(si), ev_id, ctx);
}

void FightProbe::spend_banked(int si, const String &ev_name, const Dictionary &ev) {
	if (!valid_side(si)) {
		return;
	}
	std::string es = ev_name.utf8().get_data();
	fc::EventId ev_id = fc::EV_ALWAYS;
	if (!probe_parse_event_id(es, ev_id)) {
		last_error = String("spend_banked: unknown event: ") + ev_name;
		return;
	}
	fc::Context ctx;
	if (!ev.is_empty()) {
		probe_unpack_context(fight->k, ev, ctx, extra_tag_names);
	}
	fc::EffectRunner::spend_banked(*fight, fight->side(si), ev_id, ctx);
}

double FightProbe::get_counter(int si, const String &cid) {
	if (!valid_side(si)) {
		return 0.0;
	}
	fc::Side &s = fight->side(si);
	std::string cs = cid.utf8().get_data();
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
	std::string cs = cid.utf8().get_data();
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
	std::string cs = cid.utf8().get_data();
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
	std::string cs = cid.utf8().get_data();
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
				std::string ts = String(ta[j]).utf8().get_data();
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
				std::string ts = ta[j].utf8().get_data();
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
				std::string aid = String(ed["art_id"]).utf8().get_data();
				fl.art_id_hash = fc::fnv1a_64(aid);
				if (!aid.empty()) {
					extra_hash_names[fl.art_id_hash] = aid;
				}
			}
			if (ed.has("group") && ed["group"].get_type() != Variant::NIL) {
				std::string grp = String(ed["group"]).utf8().get_data();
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
				std::string aid = String(ea[1]).utf8().get_data();
				fl.art_id_hash = fc::fnv1a_64(aid);
				if (!aid.empty()) {
					extra_hash_names[fl.art_id_hash] = aid;
				}
				if (ea.size() >= 3 && ea[2].get_type() != Variant::NIL) {
					add_tags(ea[2], fl);
				}
				if (ea.size() >= 4 && ea[3].get_type() != Variant::NIL) {
					std::string grp = String(ea[3]).utf8().get_data();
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
		out[String::utf8(mid.c_str(), static_cast<int64_t>(mid.size()))] = static_cast<int64_t>(s.meters[i]);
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
				? String(k.dt_names[static_cast<size_t>(sm.dtype)].c_str())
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
