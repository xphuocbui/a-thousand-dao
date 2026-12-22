#pragma once

#include "defence_path.hpp"
#include "effect_runner.hpp"
#include "pcg32.hpp"
#include "types.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <initializer_list>
#include <string>
#include <utility>
#include <vector>

namespace fc {

// Resets a Side workspace to its exact default-constructed state while retaining vector capacities.
// Audited field-for-field against fc::Side in types.hpp so zero stale state can leak across reused Fight instances.
inline void reset_side(Side &s) {
	s.p = nullptr;
	s.label = 'A';
	s.idx = 0;
	s.u = 0.0;
	s.u_att = 0.0;
	s.g = 0.0;
	s.hp_max = 0.0;
	s.qi_base = 0.0;
	s.hp = 0.0;
	s.qi = 0.0;
	s.reserve_keep = 1.0;
	s.ready.clear();
	s.charges.clear();
	s.fired.clear();
	s.step.clear();
	s.arts_ptr = nullptr;
	s.live_arts.clear();
	s.art_removed.clear();
	s.art_locked.clear();
	s.art_copied.clear();
	s.art_half_first_cd.clear();
	s.using_alt_loadout = false;
	s.max_art_slots = 0;
	s.last_seen_foe_art_id.clear();
	s.ground_tags.clear();
	s.deferred_hp_cost = 0.0;
	s.deferred_hp_blood = false;
	s.art_stock.clear();
	s.tal_extra_fired.clear();
	s.pre_swap_talisman_usages.clear();
	s.tal_shields.clear();
	s.next_tal_shield_uid = 1;
	s.has_talisman_cleanse = false;
	s.status_seq = 0;
	s.next_status_uid = 1;
	s.next_status_timer_id = 1;
	s.pb_armed = false;
	s.pb_ready_cd_ms = 0;
	s.pb_uses_left = 0;
	s.pb_ready = -1;
	s.pb_windup_until = -1;
	s.pb_charges_used = 0;
	s.pb_blood_hp_paid = 0.0;
	s.pb_non_fire_reasons.clear();
	s.talisman_non_fire_reasons.clear();
	s.basic_ready = 0;
	s.comp_ready.clear();
	s.down = false;
	s.fled = false;
	s.crossed = false;
	s.body_bar = 0.0;
	s.sward = 0.0;
	s.sward_peak = 0.0;
	s.wshields.clear();
	s.xwards.clear();
	s.next_bar_id = 1;
	s.next_batch_id = 1;
	s.buffs.clear();
	s.debuffs.clear();
	// Sparse status reset: only clear StatusState slots present in order[0..n_order-1]
	// (removed statuses are already reset by erase_status_no_lockout) and lockouts touched via lockout_mask.
	for (int i = 0; i < s.n_order; i++) {
		const int sid = s.order[i];
		if (sid >= 0 && sid < MAXST) {
			StatusState &st = s.sts[sid];
			st.present = false;
			st.uid = 0;
			st.stacks = 0.0;
			st.until = -1;
			st.src_idx = 0;
			st.has_tag = false;
			st.tag = TAG_NONE;
			st.layer = 4;
			st.crossing = false;
			st.no_lockout = false;
			st.fast = false;
			st.cleanse_resist = 0.0;
			st.base_stacks = 0.0;
			st.base_until = -1;
			st.by_dtype.clear();
			st.stored = 0.0;
			st.every = 3.0;
			st.next_release = 0;
			st.each.clear();
			st.clock.clear();
			st.applied_ms = 0;
			st.seq = 0;
		}
		s.order[i] = -1;
	}
	s.n_order = 0;
	if (s.lockout_mask != 0ULL) {
		uint64_t lmask = s.lockout_mask;
		while (lmask != 0ULL) {
#if defined(__GNUC__) || defined(__clang__)
			const int sid = __builtin_ctzll(lmask);
			lmask &= lmask - 1ULL;
#else
			const uint64_t lsb = lmask & (~lmask + 1ULL);
			int sid = 0;
			uint64_t tmp = lsb;
			while (tmp > 1ULL) {
				tmp >>= 1;
				sid++;
			}
			lmask ^= lsb;
#endif
			s.lockouts[sid] = -1;
		}
		s.lockout_mask = 0ULL;
	}
	s.tam_ma = 0.0;
	s.ts_spent = 0.0;
	s.soul_ready = 0;
	s.dealt = 0.0;
	s.direct_dmg = 0.0;
	s.trig_dmg = 0.0;
	s.trig_count = 0;
	s.decoys = 0;
	s.avoided = 0;
	s.spent = 0.0;
	s.qi_spent_pulse = 0.0;
	s.hesitate_count = 0;
	s.fat = 0.0;
	s.healed = 0.0;
	s.ward_paid = 0.0;
	s.last_cost = 0.0;
	s.hp_paid = 0.0;
	s.dry_at_ms = -1;
	s.channel_until = -1;
	s.channel_e = 0.0;
	s.t_act = -1;
	s.t_move = -1;
	s.last_hit_t = 0;
	s.last_rhythm_state = -1;
	s.art_misses.clear();
	s.pill_used = false;
	s.pills_left = 0;
	s.pill_doubled = false;
	s.belt_pill_used = false;
	s.soul_bar_share = 1.0;
	s.dealt_soul = false;
	s.has_non_rolled_payoff = false;
	s.held_rest_counter_idx = -1;
	s.held_rest_charge = 0.0;
	s.held_rest_active_bonus = 0.0;
	s.life_cost_years = 0.0;
	s.meters.clear();
	s.window_on = false;
	s.window_until = 0;
	s.window_next = 0;
	s.window_every = 0;
	s.window_spec.seconds = 0.0;
	s.window_spec.every = 1.0;
	s.window_spec.spend_hash = 0;
	s.window_spec.spend_counter_idx = -1;
	s.window_spec.hits.clear();
	s.window_used = false;
	s.loss_log.clear();
	s.loss_prev_hp = 0.0;
	s.loss_prev_qi = 0.0;
	s.has_loss_prev = false;
	s.next_cost.clear();
	s.nc_idx = -1;
	s.soul_charges.clear();
	s.curse_charges.clear();
	for (int i = 0; i < MAXEL; i++) {
		s.protect[i] = ProtectRule();
	}
	for (int i = 0; i < NBK; i++) {
		s.bc[i] = 0.0;
	}
	s.bc_ok = false;
	for (int i = 0; i < NDK; i++) {
		s.dc[i] = 0.0;
	}
	s.dc_ok = false;
	s.eff_state.clear();
	s.eff_pulse_n.clear();
	s.temp_mods.clear();
	s.banked.clear();
	s.counters.clear();
	for (auto &ct : s.counter_times) {
		ct.clear();
	}
	s.counter_times.clear();
	s.extra_counters.clear();
	s.fire_log.clear();
	s.has_cur_ev = false;
	s.cur_ev = Context();
	s.last_art = -1;
	s.state_idx = -1;
	s.state_hash = EMPTY_STR_HASH;
	s.state_since = 0;
	for (int i = 0; i < Side::MAX_ACTIVE_STATES; i++) {
		s.active_states[i] = -1;
	}
	s.n_active_states = 0;
	s.active_states_mask = 0ULL;
	s.stagger_pool = 0.0;
	s.stagger_buckets[0] = 0.0;
	s.stagger_buckets[1] = 0.0;
	s.stagger_buckets[2] = 0.0;
	s.stagger_buckets[3] = 0.0;
	s.in_foe_debuff_read = false;
	s.in_art_speed_deficit_read = false;
	s.in_overcap_res_read = false;
	s.delays.clear();
	s.summons.clear();
	s.next_summon_id = 1;
	s.refusals_left = 1;
	s.reflected = false;
	s.crit_meter = 0;
	s.in_more = false;
	s.has_body_shield = false;
	s.layer_read_mask = 0;
	s.art_soul_ready.clear();
	s.mods_ver = 0;
	s.live_mask_ver = -1;
	s.live_mask[0] = 0ULL;
	s.live_mask[1] = 0ULL;
	if (!s.clipped.empty()) {
		s.clipped.clear();
	}
	if (!s.engine_counts.empty()) {
		s.engine_counts.clear();
	}
	if (!s.effect_counts.empty()) {
		s.effect_counts.clear();
	}
}

// Modular production fight engine (Slice 0 + Slice 1 + Slice 2; ADR-0015).
// Pure C++17: zero OS/Time/engine calls, zero static mutable state, -fno-exceptions clean, double arithmetic only.
// Both FightCore::run() and DEBUG_ENABLED FightProbe call the exact same public methods on fc::Fight.
class Fight {
public:
	const Constants &k;
	Side a;
	Side b;
	int64_t t = 0;
	Pcg32 rng;
	int64_t hit_id = 0;
	int depth = 0;
	int64_t ev_count = 0;
	bool fx = false;
	bool no_heal = false;
	bool fixed_order = false;
	bool log_enabled = false;
	bool track_telemetry = false;
#ifdef FC_PROBE_ENABLED
	bool record_events = false;
	bool record_replay = false;
	std::vector<EventTraceEntry> event_trace;
	std::vector<ReplayLogEntry> replay_log;
	std::vector<ReplaySnap> replay_snaps;
	std::vector<std::pair<std::string, std::string>> replay_ev_stack;
#endif
	std::vector<int32_t> tags;
	int last_dmg_layer[2] = { -1, -1 };
	uint32_t loadout_gen[2] = { 0u, 0u };
	struct ArtMissTrack {
		std::string last_reason;
		int emitted = 0;
	};
	std::unordered_map<std::string, ArtMissTrack> art_miss_track[2];
	std::vector<LogRow> log;
	struct DotGroupScratch {
		int src_idx = 0;
		int el = 0;
		double c = 0.0;
		double power = 0.0;
	};
	struct DotBatchRef {
		uint64_t id = 0;
		int group_idx = 0;
	};
	DotGroupScratch dot_groups_scratch[2 * MAXEL];
	std::vector<DotBatchRef> dot_batch_refs_scratch;

	explicit Fight(const Constants &kk) : k(kk) {}

	Fight(const Profile &pa, const Profile &pb, const Constants &kk, int64_t seed, const FightOptions &opt) : k(kk) {
		init(pa, pb, seed, opt);
	}

	// Resets both sides and fight-level state while keeping vector capacities for workspace reuse across batch fights.
	void reset() {
		reset_side(a);
		reset_side(b);
		t = 0;
		hit_id = 0;
		depth = 0;
		ev_count = 0;
		fx = false;
		no_heal = false;
		fixed_order = false;
		log_enabled = false;
		track_telemetry = false;
		last_dmg_layer[0] = -1;
		last_dmg_layer[1] = -1;
		loadout_gen[0] = 0u;
		loadout_gen[1] = 0u;
		art_miss_track[0].clear();
		art_miss_track[1].clear();
		tags.clear();
		log.clear();
#ifdef FC_PROBE_ENABLED
		record_events = false;
		record_replay = false;
		event_trace.clear();
		replay_log.clear();
		replay_snaps.clear();
		replay_ev_stack.clear();
#endif
	}

	// ------------------------------------------------------------ initialisation & setup
	void init(const Profile &pa, const Profile &pb, int64_t seed, const FightOptions &opt) {
		reset_side(a);
		reset_side(b);
		t = 0;
		hit_id = 0;
		depth = 0;
		ev_count = 0;
		last_dmg_layer[0] = -1;
		last_dmg_layer[1] = -1;
		loadout_gen[0] = 0u;
		loadout_gen[1] = 0u;
		art_miss_track[0].clear();
		art_miss_track[1].clear();
		log.clear();

		rng.seed(static_cast<uint64_t>(seed));
		fixed_order = opt.fixed_order;
		log_enabled = opt.log_enabled;
		track_telemetry = opt.track_telemetry;
		no_heal = opt.setup.no_heal;
		if (opt.setup.tags.empty()) {
			tags.clear();
		} else {
			tags = opt.setup.tags;
		}

		fx = !pa.effects.empty() || !pb.effects.empty() || pa.has_art_guards || pb.has_art_guards
				|| pa.has_art_steps_or_empower || pb.has_art_steps_or_empower || pa.has_art_movements
				|| pb.has_art_movements || pa.has_phu_bao_conds || pb.has_phu_bao_conds;
#ifdef FC_PROBE_ENABLED
		record_events = opt.record_events;
		record_replay = opt.record_replay;
		event_trace.clear();
		replay_log.clear();
		replay_snaps.clear();
		replay_ev_stack.clear();
		if (record_events || record_replay) {
			fx = true;
		}
#endif

		init_side(a, pa, 'A', 0);
		init_side(b, pb, 'B', 1);
		open(a);
		open(b);

		// Starting shares replace the full start for side A (CombatService.resolve / Combat Formulas A).
		if (opt.setup.start_health_share != 1.0 || opt.setup.start_qi_share != 1.0) {
			a.hp = a.hp_max * opt.setup.start_health_share;
			a.qi = qi_use(a) * opt.setup.start_qi_share;
		}
	}

	// ------------------------------------------------------------ full fight loop
	Result run() {
		int64_t next_pulse = k.pulse_ms;
		int64_t limit = k.time_limit_ms;
		if (fx) {
			Context start_ev;
			fire_event(a, EV_FIGHT_START, start_ev);
			fire_event(b, EV_FIGHT_START, start_ev);
		}
		if (log_enabled) {
			maybe_log_rhythm(a);
			maybe_log_rhythm(b);
		}
		while (true) {
			int64_t tn = next_pulse;
			tn = earliest(a, tn);
			tn = earliest(b, tn);
			if (tn > limit) {
				break;
			}
			t = tn;
			if (t >= next_pulse) {
				if (a_first()) {
					pulse(a);
					pulse(b);
				} else {
					pulse(b);
					pulse(a);
				}
				if (log_enabled) {
					maybe_log_rhythm(a);
					maybe_log_rhythm(b);
				}
				next_pulse += k.pulse_ms;
			}
			if (a_first()) {
				act(a);
				act(b);
			} else {
				act(b);
				act(a);
			}
			if (log_enabled) {
				maybe_log_rhythm(a);
				maybe_log_rhythm(b);
			}
			escape_rolls();
			if (a.dry_at_ms < 0 && a.qi < 0.05 * qi_max(a)) {
				a.dry_at_ms = t;
			}
			if (b.dry_at_ms < 0 && b.qi < 0.05 * qi_max(b)) {
				b.dry_at_ms = t;
			}
			if (a.fled) {
				check_pb_interrupt(a);
			}
			if (b.fled) {
				check_pb_interrupt(b);
			}
			if (a.fled || b.fled) {
				break;
			}
			defeat_check();
			if (a.down) {
				check_pb_interrupt(a);
			}
			if (b.down) {
				check_pb_interrupt(b);
			}
			if (a.down || b.down) {
				break;
			}
		}
		finalize_talisman_reasons(a);
		finalize_talisman_reasons(b);
		return result();
	}

	// ------------------------------------------------------------ Effect queries & events
	bool has_mods(const Side &s) const {
		return s.p->has_any_always || !s.temp_mods.empty() || !s.banked.empty() || s.state_idx >= 0;
	}

	bool may_mod(const Side &s, ModKeyId key) const {
		const int ki = static_cast<int>(key);
		const int w = ki >> 6;
		const uint64_t bit = uint64_t(1) << (ki & 63);
		if ((s.p->always_mask[w] & bit) != 0ULL) {
			return true;
		}
		if (s.temp_mods.empty() && s.banked.empty() && s.state_idx < 0) {
			return false;
		}
		s.refresh_live_mask();
		return (s.live_mask[w] & bit) != 0ULL;
	}

	double m(Side &s, ModKeyId key, const Context *ctx = nullptr) {
		const int ki = static_cast<int>(key);
		const int w = ki >> 6;
		const uint64_t bit = uint64_t(1) << (ki & 63);
		const bool has_always = (s.p->always_mask[w] & bit) != 0ULL;
		bool has_live = false;
		if (!s.temp_mods.empty() || !s.banked.empty() || s.state_idx >= 0) {
			s.refresh_live_mask();
			has_live = (s.live_mask[w] & bit) != 0ULL;
		}
		if (!has_always) {
			if (!has_live) {
				return 0.0;
			}
			return EffectRunner::mod(*this, s, key, ctx);
		}
		if (!has_live) {
			const ModSplitMeta &sp = at_checked(s.p->always_splits, static_cast<size_t>(ki));
			if (sp.all_unfiltered_fixed) {
				return sp.unfiltered_sum;
			}
			if (ctx == nullptr && sp.all_fixed) {
				return sp.null_ctx_sum;
			}
		}
		return EffectRunner::mod(*this, s, key, ctx);
	}

	bool listens(const Side &s, EventId ev_id) const {
#ifdef FC_PROBE_ENABLED
		if (record_events || record_replay) {
			return true;
		}
#endif
		return (s.p->listener_mask & (uint64_t(1) << static_cast<int>(ev_id))) != 0ULL;
	}

	void fire_event(Side &s, EventId ev_id, const Context &ev) {
		if (listens(s, ev_id)) {
			EffectRunner::fire(*this, s, ev_id, ev);
		}
	}

	void log_effect(int kind, const Side &s, const std::string &eid, std::initializer_list<double> vals) {
		if (log_enabled) {
			log_row(kind, s, nullptr, eid, vals);
		}
	}

	double shield_hold(Side &s) {
		return fmax_(0.0, 1.0 + m(s, MK_SHIELD_HOLD, nullptr));
	}

	// Formations rule 6 (fight.gd:353-364): firing slot i reduces cooling target timers,
	// floored at cooldown_min_ms and never raising a timer already below it; skips already-ready targets (rem <= 0).
	void feed(Side &s, size_t i) {
		const auto &sarts = s.arts();
		for (const FeedDef &fd : s.p->feeds) {
			if (fd.from_slot != static_cast<int>(i)) {
				continue;
			}
			size_t j = static_cast<size_t>(fd.to_slot);
			if (j >= sarts.size() || j >= s.ready.size() || (j < s.art_removed.size() && s.art_removed[j] != 0)) {
				continue;
			}
			int64_t rem = at_checked(s.ready, j) - t;
			if (rem <= 0) {
				continue;
			}
			int64_t new_rem = std::min(rem, std::max(rem - fd.ms, k.cooldown_min_ms));
			at_checked(s.ready, j) = t + new_rem;
			if (log_enabled) {
				log_row(LK_FEED, s, nullptr, at_checked(sarts, j).id,
						{ static_cast<double>(i), static_cast<double>(j), static_cast<double>(rem - new_rem) });
			}
		}
	}

	double maybe_snap_cd(Side &s, const ArtDef &art, double cd) {
		if (has_mods(s) && may_mod(s, MK_SNAP_CD_TO_PULSE)) {
			double tol = m(s, MK_SNAP_CD_TO_PULSE, &art.ctx);
			if (tol > 0.0 && k.pulse > 0.0) {
				double nearest = fmax_(1.0, std::floor(cd / k.pulse + 0.5)) * k.pulse;
				if (std::fabs(cd - nearest) <= tol * nearest + 1e-9) {
					cd = fmax_(k.cooldown_min, nearest);
				}
			}
		}
		return cd;
	}

	std::vector<ArtDef> &ensure_mutable_arts(Side &s) {
		if (s.arts_ptr != &s.live_arts) {
			const auto &cur = s.arts();
			s.live_arts.reserve(std::max<size_t>(static_cast<size_t>(std::max(0, s.max_art_slots)) + 2, cur.size() + 4));
			s.live_arts = cur;
			s.arts_ptr = &s.live_arts;
		}
		return s.live_arts;
	}

	void swap_loadout(Side &s) {
		{
			const auto &pre_arts = s.arts();
			for (size_t i = 0; i < pre_arts.size(); i++) {
				const ArtDef &art = pre_arts[i];
				if (!art.is_talisman) {
					continue;
				}
				int fired_n = (i < s.fired.size() ? s.fired[i] : 0)
						+ (i < s.tal_extra_fired.size() ? s.tal_extra_fired[i] : 0);
				if (fired_n <= 0) {
					continue;
				}
				int slot_i = static_cast<int>(i);
				int stock_left = (i < s.art_stock.size()) ? s.art_stock[i] : art.talisman_stock;
				bool merged = false;
				for (Side::TalismanUsageRecord &rec : s.pre_swap_talisman_usages) {
					if (rec.slot == slot_i && rec.art_id_hash == art.id_hash && rec.tier == art.talisman_tier
							&& rec.free_slot == art.talisman_free_slot) {
						rec.fired += fired_n;
						rec.stock_left = (rec.stock_start >= 0) ? std::max(0, rec.stock_start - rec.fired) : stock_left;
						merged = true;
						break;
					}
				}
				if (!merged) {
					Side::TalismanUsageRecord rec;
					rec.slot = slot_i;
					rec.art_id = art.id;
					rec.art_id_hash = art.id_hash;
					rec.tpl = art.talisman_template.empty() ? art.id : art.talisman_template;
					rec.tier = art.talisman_tier;
					rec.free_slot = art.talisman_free_slot;
					rec.fired = fired_n;
					rec.stock_start = art.talisman_stock;
					rec.stock_left = stock_left;
					s.pre_swap_talisman_usages.push_back(std::move(rec));
				}
			}
		}
		at_checked(loadout_gen, static_cast<size_t>(s.idx)) += 1u;
		s.using_alt_loadout = !s.using_alt_loadout;
		if (s.using_alt_loadout && !s.p->alt_arts.empty()) {
			s.live_arts = s.p->alt_arts;
			s.arts_ptr = &s.live_arts;
		} else if (!s.using_alt_loadout) {
			s.arts_ptr = &s.p->arts;
			s.live_arts.clear();
		}
		const auto &cur = s.arts();
		const size_t n = cur.size();
		s.ready.assign(n, 0);
		s.art_soul_ready.assign(n, 0);
		s.charges.assign(n, 0);
		s.fired.assign(n, 0);
		s.step.assign(n, 0);
		s.art_stock.assign(n, -1);
		s.tal_extra_fired.assign(n, 0);
		s.art_removed.assign(n, 0);
		s.art_locked.assign(n, 0);
		s.art_copied.assign(n, 0);
		s.art_half_first_cd.assign(n, 0);
		s.has_talisman_cleanse = false;
		double sl = slow(s);
		for (size_t i = 0; i < n; i++) {
			const ArtDef &art = cur[i];
			s.charges[i] = art.charges;
			int stock_rem = art.talisman_stock;
			if (art.is_talisman && stock_rem >= 0) {
				int slot_i = static_cast<int>(i);
				for (const Side::TalismanUsageRecord &rec : s.pre_swap_talisman_usages) {
					if (rec.slot == slot_i && rec.art_id_hash == art.id_hash && rec.tier == art.talisman_tier
							&& rec.free_slot == art.talisman_free_slot) {
						stock_rem = std::max(0, stock_rem - rec.fired);
						break;
					}
				}
			}
			s.art_stock[i] = stock_rem;
			if (art.talisman_cleanse_share > 0.0) {
				s.has_talisman_cleanse = true;
			}
			double cd = fmax_(k.cooldown_min, art.cd / art_speed(s, art)) * sl;
			if (art.is_talisman && art.talisman_cost_cd_mult != 1.0) {
				cd = cd * art.talisman_cost_cd_mult;
			}
			cd = maybe_snap_cd(s, art, cd);
			s.ready[i] = t + ms(cd);
		}
		s.last_art = -1;
		refresh_non_rolled_payoff(s);
	}

	void remove_art(Side &s, double min_cd, int preferred_slot, double refund_qi_share) {
		const auto &cur = s.arts();
		const size_t n = cur.size();
		if (n == 0) {
			return;
		}
		int idx = -1;
		auto is_valid = [&](int cand) -> bool {
			if (cand < 0 || static_cast<size_t>(cand) >= n) {
				return false;
			}
			size_t ucand = static_cast<size_t>(cand);
			if (ucand < s.art_removed.size() && s.art_removed[ucand] != 0) {
				return false;
			}
			return cur[ucand].cd + 1e-9 >= min_cd;
		};
		if (is_valid(preferred_slot)) {
			idx = preferred_slot;
		}
		if (idx < 0 && s.p != nullptr) {
			static const int32_t kSacKey = life_key_hash("prep.ky_go_sacrifice");
			for (const auto &kv : s.p->life) {
				if (kv.first == kSacKey) {
					int pslot = static_cast<int>(std::floor(kv.second + 0.5));
					if (is_valid(pslot)) {
						idx = pslot;
					}
					break;
				}
			}
		}
		if (idx < 0) {
			for (size_t i = 0; i < n; i++) {
				if (is_valid(static_cast<int>(i))) {
					idx = static_cast<int>(i);
					break;
				}
			}
		}
		if (idx < 0) {
			return;
		}
		size_t uidx = static_cast<size_t>(idx);
		if (s.art_removed.size() < n) {
			s.art_removed.resize(n, 0);
		}
		s.art_removed[uidx] = 1;
		s.ready[uidx] = (static_cast<int64_t>(1) << 60);
		if (refund_qi_share > 0.0) {
			s.qi = fmin_(qi_use(s), s.qi + refund_qi_share * qi_max(s));
		}
		refresh_non_rolled_payoff(s);
	}

	void copy_foe_art(Side &s, int ev_slot, double dmg_mult, bool half_first_cd, double free_cost_cap, bool lock_one) {
		Side &foe = foe_of(s);
		const auto &farts = foe.arts();
		int fslot = (ev_slot >= 0 && static_cast<size_t>(ev_slot) < farts.size()) ? ev_slot : foe.last_art;
		if (fslot < 0 || static_cast<size_t>(fslot) >= farts.size()) {
			return;
		}
		const ArtDef &src = farts[static_cast<size_t>(fslot)];
		if (src.is_talisman || src.has_talisman_tag || src.escape > 0.0) {
			return;
		}
		if (k.tag_ward != TAG_NONE && std::find(src.tags.begin(), src.tags.end(), k.tag_ward) != src.tags.end()) {
			return;
		}
		const auto &cur = s.arts();
		int active_ord = 0;
		bool any_locked = false;
		int oldest_copied = -1;
		for (size_t j = 0; j < cur.size(); j++) {
			if (j < s.art_removed.size() && s.art_removed[j] != 0) {
				continue;
			}
			if (cur[j].id_hash == src.id_hash) {
				return;
			}
			if (!cur[j].talisman_free_slot && cur[j].free_slot_kind.empty()) {
				active_ord++;
			}
			if (j < s.art_locked.size() && s.art_locked[j] != 0) {
				any_locked = true;
			}
			if (oldest_copied < 0 && j < s.art_copied.size() && s.art_copied[j] != 0
					&& !(j < s.art_locked.size() && s.art_locked[j] != 0)) {
				oldest_copied = static_cast<int>(j);
			}
		}
		ArtDef cp = src.copy_for_firing();
		cp.m_mult *= dmg_mult;
		cp.free_slot_kind.clear();
		cp.talisman_free_slot = false;
		if (free_cost_cap > 0.0 && cp.cost * k.cost_scale <= free_cost_cap + 1e-9) {
			cp.cost = 0.0;
		}
		rebuild_art_ctx(cp, k);
		double cd = fmax_(k.cooldown_min, cp.cd / art_speed(s, cp)) * slow(s);
		cd = maybe_snap_cd(s, cp, cd);
		if (half_first_cd) {
			cd = fmax_(k.cooldown_min, cd * 0.5);
		}
		int64_t ready_at = t + ms(cd);
		bool do_lock = lock_one && !any_locked;
		if (active_ord < s.max_art_slots) {
			auto &live = ensure_mutable_arts(s);
			live.push_back(std::move(cp));
			s.ready.push_back(ready_at);
			s.charges.push_back(live.back().charges);
			s.fired.push_back(0);
			s.step.push_back(0);
			s.art_stock.push_back(-1);
			s.tal_extra_fired.push_back(0);
			s.art_soul_ready.push_back(0);
			s.art_removed.push_back(0);
			s.art_copied.push_back(1);
			s.art_locked.push_back(do_lock ? 1 : 0);
			s.art_half_first_cd.push_back(half_first_cd ? 1 : 0);
		} else if (oldest_copied >= 0) {
			auto &live = ensure_mutable_arts(s);
			size_t uj = static_cast<size_t>(oldest_copied);
			live[uj] = std::move(cp);
			s.ready[uj] = ready_at;
			s.charges[uj] = live[uj].charges;
			s.fired[uj] = 0;
			s.step[uj] = 0;
			s.art_stock[uj] = -1;
			s.tal_extra_fired[uj] = 0;
			s.art_soul_ready[uj] = 0;
			s.art_removed[uj] = 0;
			s.art_copied[uj] = 1;
			s.art_locked[uj] = do_lock ? 1 : 0;
			s.art_half_first_cd[uj] = half_first_cd ? 1 : 0;
		}
		refresh_non_rolled_payoff(s);
	}

	void refresh_non_rolled_payoff(Side &s) const {
		s.has_non_rolled_payoff = false;
		const auto &sarts = s.arts();
		for (size_t i = 0; i < sarts.size(); i++) {
			if (i < s.art_removed.size() && s.art_removed[i] != 0) {
				continue;
			}
			const ArtDef &a = sarts[i];
			if (!a.is_common_rolled && (a.c > 0.0 || a.soul_pct > 0.0)) {
				s.has_non_rolled_payoff = true;
				return;
			}
		}
	}

	bool is_in_held_rest(const Side &s) const {
		return s.held_rest_counter_idx >= 0
				&& static_cast<size_t>(s.held_rest_counter_idx) < s.counters.size()
				&& s.counters[static_cast<size_t>(s.held_rest_counter_idx)] >= 1.0;
	}

	double get_live_counter_val(const Side &s, uint64_t cid_hash) const {
		if (cid_hash == 0ULL || s.p == nullptr) {
			return 0.0;
		}
		for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
			if (s.p->counter_defs[i].id_hash == cid_hash) {
				if (s.p->counter_defs[i].each_for != 0.0) {
					int live = 0;
					for (int64_t u : at_checked(s.counter_times, i)) {
						if (u > t) {
							live++;
						}
					}
					return static_cast<double>(live);
				}
				return at_checked(s.counters, i);
			}
		}
		for (const ExtraCounter &ec : s.extra_counters) {
			if (ec.id_hash == cid_hash) {
				return ec.val;
			}
		}
		return 0.0;
	}

	bool has_active_empower_charge(const Side &s) const {
		static const uint64_t kThirdPriceHits = fnv1a_64("third_price_hits");
		static const uint64_t kSilentPlace = fnv1a_64("silent_place");
		static const uint64_t kAssayCrit = fnv1a_64("assay_crit");
		static const uint64_t kPlArmed = fnv1a_64("pl_armed");
		static const uint64_t kPlActive = fnv1a_64("pl_active");
		if (get_live_counter_val(s, kThirdPriceHits) >= 1.0 || get_live_counter_val(s, kSilentPlace) >= 1.0
				|| get_live_counter_val(s, kAssayCrit) >= 1.0 || get_live_counter_val(s, kPlArmed) >= 1.0
				|| get_live_counter_val(s, kPlActive) >= 1.0) {
			return true;
		}
		for (const Banked &bk : s.banked) {
			const EffectDef &e = at_checked(s.p->effects, bk.eff_idx);
			if (e.held_until == EV_ART_FIRED) {
				return true;
			}
		}
		return false;
	}

	double art_speed(Side &s, const ArtDef &art) {
		if (m(s, MK_SPEED_LOCKED, nullptr) > 0.0) {
			return 1.0;
		}
		return fmax_(0.01,
				1.0 + bsum(s, B_SPEED) + s.p->art_speed_pct / 100.0 + m(s, MK_ART_SPEED, &art.ctx) / 100.0
						+ art.node_speed_pct / 100.0 - status_art_speed_down(s));
	}

	double overheat(Side &s, const ArtDef *art, const Context *ctx) {
		double cap = m(s, MK_OVERHEAT, ctx);
		if (cap <= 0.0 || art == nullptr || art->cd <= 0.0) {
			return 0.0;
		}
		double clipped = (art_speed(s, *art) - art->cd / k.cooldown_min) * 100.0;
		return fmin_(cap, fmax_(0.0, clipped));
	}

	void erase_status_no_lockout(Side &s, int sid) {
		StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
		if (!stt.present) {
			return;
		}
		stt = StatusState();
		for (int i = 0; i < s.n_order; i++) {
			if (at_checked(s.order, static_cast<size_t>(i)) == sid) {
				for (int j = i; j + 1 < s.n_order; j++) {
					at_checked(s.order, static_cast<size_t>(j)) = at_checked(s.order, static_cast<size_t>(j + 1));
				}
				s.n_order--;
				at_checked(s.order, static_cast<size_t>(s.n_order)) = -1;
				break;
			}
		}
	}

	// ------------------------------------------------------------ side & stack queries
	Side &side(int i) {
#ifdef DEBUG_ENABLED
		if (i != 0 && i != 1) {
			std::abort();
		}
#endif
		return i == 0 ? a : b;
	}

	const Side &side(int i) const {
#ifdef DEBUG_ENABLED
		if (i != 0 && i != 1) {
			std::abort();
		}
#endif
		return i == 0 ? a : b;
	}

	Side &foe_of(Side &s) {
		return &s == &a ? b : a;
	}

	double st(const Side &s, int sid) const {
		return s.st(sid);
	}

	bool statuses_empty(const Side &s) const {
		return s.statuses_empty();
	}

	// Sum of buff stat [key] over buff stacks (recomputed after any touch_buffs(), or live when stack_more exists).
	double bsum(Side &s, int key) {
		if (s.buffs.empty()) {
			return 0.0;
		}
		if (s.p->has_stack_more) {
			return bsum_live(s, key);
		}
		if (!s.bc_ok) {
			for (int kk = 0; kk < NBK; kk++) {
				double tot = 0.0;
				for (const StackBatch &x : s.buffs) {
					tot += at_checked(k.buff_tab, static_cast<size_t>(x.el))[kk] * x.n * x.power;
					if (s.p->has_alias) {
						for (int el2 : at_checked(s.p->alias, static_cast<size_t>(x.el))) {
							tot += at_checked(k.buff_tab, static_cast<size_t>(el2))[kk] * x.n * x.power;
						}
					}
				}
				at_checked(s.bc, static_cast<size_t>(kk)) = tot;
			}
			s.bc_ok = true;
		}
		return at_checked(s.bc, static_cast<size_t>(key));
	}

	// bsum with stack_more read live (Rising Tide): guarded by s.in_more so stack_more's own conditions
	// read the stacks without re-entering stack_more (matches FighterState._bsum_live in fighter_state.gd:496-522).
	double bsum_live(Side &s, int key) {
		const bool use_more = !s.in_more;
		double tot = 0.0;
		bool more_set[MAXEL] = {};
		double more_val[MAXEL] = {};
		for (const StackBatch &x : s.buffs) {
			double more = 1.0;
			if (use_more) {
				if (at_checked(more_set, static_cast<size_t>(x.el))) {
					more = at_checked(more_val, static_cast<size_t>(x.el));
				} else {
					s.in_more = true;
					Context mctx;
					mctx.element = x.el;
					mctx.has_element = true;
					mctx.kind = CK_BUFF;
					more = fmax_(0.0, 1.0 + m(s, MK_STACK_MORE, &mctx));
					s.in_more = false;
					at_checked(more_set, static_cast<size_t>(x.el)) = true;
					at_checked(more_val, static_cast<size_t>(x.el)) = more;
				}
			}
			tot += at_checked(k.buff_tab, static_cast<size_t>(x.el))[key] * x.n * x.power * more;
			if (s.p->has_alias) {
				for (int el2 : at_checked(s.p->alias, static_cast<size_t>(x.el))) {
					tot += at_checked(k.buff_tab, static_cast<size_t>(el2))[key] * x.n * x.power * more;
				}
			}
		}
		return tot;
	}

	// Gives [s] a stolen buff batch of [n] stacks shaped like [x] (strip steal; fight.gd:248-257).
	void steal_batch(Side &s, const StackBatch &x, double n) {
		StackBatch nb;
		nb.id = s.next_batch_id++;
		nb.el = x.el;
		nb.n = n;
		nb.until = x.until;
		nb.src_idx = s.idx;
		nb.length = (x.until == -1) ? -1 : (x.until - t);
		nb.mark = TAG_NONE;
		nb.power = at_checked(s.p->stack_power[0], static_cast<size_t>(x.el));
		nb.last_grow_ms = t;
		nb.fading = false;
		s.buffs.push_back(nb);
		touch_buffs(s);
	}

	static int64_t sort_key(const StackBatch &x) {
		return x.until != -1 ? x.until : (static_cast<int64_t>(1) << 40);
	}

	static void sort_by_until(std::vector<StackBatch> &v) {
		std::stable_sort(v.begin(), v.end(), [](const StackBatch &p, const StackBatch &q) {
			return sort_key(p) < sort_key(q);
		});
	}

	// Sum of debuff stat [key] over debuff stacks (recomputed after any touch_debuffs()).
	double dsum(Side &s, int key) {
		if (s.debuffs.empty()) {
			return 0.0;
		}
		if (!s.dc_ok) {
			for (int kk = 0; kk < NDK; kk++) {
				double tot = 0.0;
				for (const StackBatch &x : s.debuffs) {
					tot += at_checked(k.debuff_tab, static_cast<size_t>(x.el))[kk] * x.n * x.power;
				}
				at_checked(s.dc, static_cast<size_t>(kk)) = tot;
			}
			s.dc_ok = true;
		}
		return at_checked(s.dc, static_cast<size_t>(key));
	}

	void touch_buffs(Side &s) {
		s.bc_ok = false;
	}

	void touch_debuffs(Side &s) {
		s.dc_ok = false;
	}

	double qi_max(Side &s) {
		return s.qi_base * (1.0 + bsum(s, B_QI_MAX));
	}

	double qi_use(Side &s) {
		return qi_max(s) * s.reserve_keep;
	}

	Context build_status_ctx(const StatusDef &d, const StatusSpec *spec = nullptr) const {
		Context sctx;
		sctx.status_hash = d.name_hash;
		sctx.kind = d.is_curse ? CK_CURSE : (d.is_buff ? CK_BUFF : CK_TICK);
		sctx.dtype = (spec != nullptr && spec->dtype >= 0) ? spec->dtype : d.dtype;
		sctx.add_tag(d.is_curse ? k.tag_curse : (d.is_buff ? k.tag_buff : k.tag_tick));
		sctx.add_tag(d.tag_id);
		for (int32_t etag : d.extra_tags) {
			sctx.add_tag(etag);
		}
		if (spec != nullptr && spec->has_tag && spec->tag != TAG_NONE) {
			sctx.add_tag(spec->tag);
		}
		return sctx;
	}

	double curse_scale_src(Side &tgt, int sid, int src_idx) {
		(void)tgt;
		if (sid < 0 || src_idx < 0 || src_idx > 1) {
			return 1.0;
		}
		Side &src = side(src_idx);
		if (!has_mods(src)) {
			return 1.0;
		}
		if (!fx) {
			return fmax_(0.0, 1.0 + m(src, MK_CURSE_EFFECT, nullptr) / 100.0);
		}
		const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
		Context sctx = build_status_ctx(d, nullptr);
		return fmax_(0.0, 1.0 + m(src, MK_CURSE_EFFECT, &sctx) / 100.0);
	}

	double curse_scale(Side &tgt, int sid) {
		if (sid < 0) {
			return 1.0;
		}
		const StatusState &stt = at_checked(tgt.sts, static_cast<size_t>(sid));
		if (!stt.present) {
			return 1.0;
		}
		return curse_scale_src(tgt, sid, stt.src_idx);
	}

	double soul_res(Side &att, Side &dfn) {
		double ss_n = st(dfn, k.sid_slackened);
		double ss_pts = ss_n > 0.0 ? ss_n * k.slackened_soul_res * curse_scale(dfn, k.sid_slackened) : 0.0;
		return dfn.p->soul_res + m(dfn, MK_SOUL_RES, nullptr) + ss_pts + m(att, MK_FOE_SOUL_RES, nullptr);
	}

	double status_art_speed_down(Side &s) {
		if (statuses_empty(s)) {
			return 0.0;
		}
		double tot = 0.0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.art_speed_down != 0.0) {
				tot += d.art_speed_down * stt.stacks * (d.is_curse ? curse_scale(s, sid) : 1.0);
			}
		}
		return tot;
	}

	double status_acc_down(Side &s) {
		if (statuses_empty(s)) {
			return 0.0;
		}
		double tot = 0.0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.acc_down != 0.0) {
				tot += d.acc_down * stt.stacks * (d.is_curse ? curse_scale(s, sid) : 1.0);
			}
		}
		return tot;
	}

	double status_foe_acc_down(Side &s) {
		if (statuses_empty(s)) {
			return 0.0;
		}
		double tot = 0.0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.foe_acc_down != 0.0) {
				tot += d.foe_acc_down * stt.stacks * (d.is_curse ? curse_scale(s, sid) : 1.0);
			}
		}
		return tot;
	}

	double status_evade_down(Side &s) {
		if (statuses_empty(s)) {
			return 0.0;
		}
		double tot = 0.0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.evade_down != 0.0) {
				tot += d.evade_down * stt.stacks * (d.is_curse ? curse_scale(s, sid) : 1.0);
			}
		}
		return tot;
	}

	double status_crit_down(Side &s) {
		if (statuses_empty(s)) {
			return 0.0;
		}
		double tot = 0.0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.crit_down != 0.0) {
				tot += d.crit_down * stt.stacks * (d.is_curse ? curse_scale(s, sid) : 1.0);
			}
		}
		return tot;
	}

	bool has_off_guard(const Side &s) const {
		if (statuses_empty(s)) {
			return false;
		}
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (stt.present && stt.stacks > 0.0 && at_checked(k.status, static_cast<size_t>(sid)).off_guard) {
				return true;
			}
		}
		return false;
	}

	bool has_no_flee(const Side &s) const {
		if (statuses_empty(s)) {
			return false;
		}
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (stt.present && stt.stacks > 0.0 && at_checked(k.status, static_cast<size_t>(sid)).no_flee) {
				return true;
			}
		}
		return false;
	}

	double status_cleanse_resist(Side &tgt, int sid) {
		if (sid < 0) {
			return 0.0;
		}
		const StatusState &stt = at_checked(tgt.sts, static_cast<size_t>(sid));
		if (!stt.present) {
			return 0.0;
		}
		double cr = stt.cleanse_resist;
		if (stt.src_idx >= 0 && stt.src_idx <= 1) {
			Side &src = side(stt.src_idx);
			if (has_mods(src) && may_mod(src, MK_CLEANSE_RESIST)) {
				const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
				Context sctx = build_status_ctx(d, nullptr);
				if (stt.has_tag && stt.tag != TAG_NONE) {
					sctx.add_tag(stt.tag);
				}
				cr += m(src, MK_CLEANSE_RESIST, &sctx);
			}
		}
		return fmin_(1.0, fmax_(0.0, cr));
	}

	void end_own_hit_statuses(Side &att) {
		if (statuses_empty(att)) {
			return;
		}
		int to_end[MAXST];
		int n_end = 0;
		for (int i = 0; i < att.n_order; i++) {
			int sid = at_checked(att.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(att.sts, static_cast<size_t>(sid));
			if (stt.present && stt.stacks > 0.0 && at_checked(k.status, static_cast<size_t>(sid)).ends_on_own_hit) {
				to_end[n_end++] = sid;
			}
		}
		for (int i = 0; i < n_end; i++) {
			end_status(att, to_end[i], true);
		}
	}

	double basic_cd(Side &s) {
		return fmax_(k.cooldown_min,
				k.basic_cooldown / (1.0 + (s.p->basic_speed_pct + m(s, MK_BASIC_SPEED, nullptr)) / 100.0));
	}

	double slow(Side &s) {
		if (statuses_empty(s)) {
			return 1.0;
		}
		double n = fmin_(st(s, k.sid_slowed), static_cast<double>(k.slowed_cap));
		double resist = 1.0 - (s.p->timer_resist + m(s, MK_TIMER_RESIST, nullptr)) / 100.0;
		double out = 1.0 + k.slowed_time_pct * n * (n > 0.0 ? curse_scale(s, k.sid_slowed) : 1.0) * resist;
		if (k.sid_drunk >= 0) {
			double dk = st(s, k.sid_drunk);
			if (dk > 0.0) {
				out += at_checked(k.status, static_cast<size_t>(k.sid_drunk)).slow_per_stack * dk
						* curse_scale(s, k.sid_drunk) * resist;
			}
		}
		return out;
	}

	// R15d: reads side x's pre-cap layer total for layer_idx in 0..4 (L1..L5) with per-layer re-entrancy guard.
	double read_layer(Side &x, int layer_idx, const Context *ctx = nullptr) {
		if (layer_idx < 0 || layer_idx >= MAX_LAYERS) {
			return 0.0;
		}
		uint8_t bit = static_cast<uint8_t>(1u << layer_idx);
		if ((x.layer_read_mask & bit) != 0u) {
			return 0.0;
		}
		x.layer_read_mask |= bit;
		static constexpr ModKeyId LKEYS[MAX_LAYERS] = { MK_L1, MK_L2, MK_L3, MK_L4, MK_L5 };
		double base = x.p->has_layers ? x.p->layers[layer_idx] : 0.0;
		double mod_v = has_mods(x) ? m(x, LKEYS[layer_idx], ctx) : 0.0;
		x.layer_read_mask &= static_cast<uint8_t>(~bit);
		return base + mod_v;
	}

	// R10: argmin defender live resistance across non-soul, non-elem damage types (deterministic DTYPES index tie-break).
	// Read-only: does NOT charge per-hit ward fees.
	int least_resisted_dtype(Side &dfn) {
		const Profile &dp = *dfn.p;
		bool dm = has_mods(dfn);
		double rw = dfn.qi > 0.0 ? dp.ward_pts * dp.ward_layer : 0.0;
		if (rw != 0.0 && dm) {
			rw = dp.ward_pts * dp.ward_layer * fmax_(0.0, 1.0 + m(dfn, MK_WARD_PCT, nullptr) / 100.0);
		}
		int best_dt = k.dt_phys;
		double best_r = 1e300;
		bool found = false;
		for (int dt = 0; dt < k.ndt; dt++) {
			if (dt == k.dt_soul || dt == k.dt_elem) {
				continue;
			}
			double ro = dp.body_pts * dp.bs_mult + at_checked(dp.resist, static_cast<size_t>(dt));
			if (dm) {
				Context dt_ctx;
				dt_ctx.dtype = dt;
				ro += m(dfn, MK_RESIST, &dt_ctx);
			}
			if (!dfn.statuses_empty()) {
				for (int i = 0; i < dfn.n_order; i++) {
					int sid = at_checked(dfn.order, static_cast<size_t>(i));
					const StatusState &stt = at_checked(dfn.sts, static_cast<size_t>(sid));
					if (!stt.present || stt.stacks <= 0.0) {
						continue;
					}
					const StatusDef &d_st = at_checked(k.status, static_cast<size_t>(sid));
					if (d_st.res_pts != 0.0) {
						if (stt.by_dtype.empty()) {
							ro += stt.stacks * d_st.res_pts * (d_st.is_curse ? curse_scale(dfn, sid) : 1.0);
						} else {
							if (stt.base_stacks > 0.0) {
								ro += stt.base_stacks * d_st.res_pts * (d_st.is_curse ? curse_scale(dfn, sid) : 1.0);
							}
							for (const StatusState::DtypeEntry &de : stt.by_dtype) {
								if (de.stacks > 0.0 && de.dtype == dt) {
									ro += de.stacks * d_st.res_pts
											* (d_st.is_curse ? curse_scale_src(dfn, sid, de.src_idx) : 1.0);
								}
							}
						}
					}
					if (d_st.res_all != 0.0) {
						ro += stt.stacks * d_st.res_all * (d_st.is_curse ? curse_scale(dfn, sid) : 1.0);
					}
				}
			}
			double x_sum = 0.0;
			for (const WardState &xw : dfn.xwards) {
				const WardDef &w = *xw.def;
				if (!xw.up || (w.model != WM_RESERVED && dfn.qi <= 0.0)) {
					continue;
				}
				double pts = at_checked(w.payload, static_cast<size_t>(dt)) + w.payload_all;
				if (pts > 0.0) {
					x_sum += pts * dp.ward_layer;
				}
			}
			double r_dt = rw + ro + x_sum;
			if (!found || r_dt < best_r - 1e-12) {
				best_r = r_dt;
				best_dt = dt;
				found = true;
			}
		}
		return best_dt;
	}

	double speed_buff_pct(Side &s) {
		return bsum(s, B_SPEED) * 100.0;
	}

	double qi_max_buff_share(Side &s) {
		return bsum(s, B_QI_MAX);
	}

	double critdmg_taken_debuff(Side &s) {
		return dsum(s, D_CRITDMG_TAKEN);
	}

	// Sprint 3 (E1): Overcapped resistance points above 300.0 (75% mitigation threshold).
	// Read-only, guarded by Side::in_overcap_res_read in EffectRunner::read().
	double overcap_res(Side &dfn, int dt) {
		static constexpr double kResCapPts = 300.0;
		const Profile &dp = *dfn.p;
		bool dm = has_mods(dfn);
		auto calc_one = [&](int d_idx) -> double {
			if (d_idx < 0 || d_idx >= k.ndt) {
				return 0.0;
			}
			double r_dt = dp.body_pts * dp.bs_mult + at_checked(dp.resist, static_cast<size_t>(d_idx));
			if (dm && may_mod(dfn, MK_RESIST)) {
				Context dt_ctx;
				dt_ctx.dtype = d_idx;
				r_dt += m(dfn, MK_RESIST, &dt_ctx);
			}
			return fmax_(0.0, r_dt - kResCapPts);
		};
		if (dt >= 0) {
			return calc_one(dt);
		}
		double sum = 0.0;
		for (int d_idx = 0; d_idx < k.ndt; d_idx++) {
			if (d_idx == k.dt_soul || d_idx == k.dt_elem) {
				continue;
			}
			sum += calc_one(d_idx);
		}
		return sum;
	}

	double layers_m(Side &s, const ArtDef *art, const Context *ctx = nullptr) {
		double mm = art != nullptr ? art->m_mult : 1.0;
		int seal = (st(s, k.sid_sealed) > 0.0) ? at_checked(s.sts, static_cast<size_t>(k.sid_sealed)).layer : -1;
		bool sealed_bites = seal >= 0 && s.p->has_layers;
		bool hm = has_mods(s);
		Side &foe = foe_of(s);
		double foe_clip = (has_mods(foe) && may_mod(foe, MK_FOE_LAYER_CLIP))
				? m(foe, MK_FOE_LAYER_CLIP, nullptr)
				: 0.0;
		bool clip_active = foe_clip > 0.0;
		if (!hm && !sealed_bites && !clip_active) {
			return s.p->m * mm;
		}
		double adds[MAX_LAYERS] = { 0.0, 0.0, 0.0, 0.0, 0.0 };
		bool any = false;
		if (hm) {
			static constexpr ModKeyId LKEYS[MAX_LAYERS] = { MK_L1, MK_L2, MK_L3, MK_L4, MK_L5 };
			for (int i = 0; i < MAX_LAYERS; i++) {
				double v = m(s, LKEYS[i], ctx);
				adds[i] = v;
				if (v != 0.0) {
					any = true;
				}
			}
			bool no_cond_l5 = may_mod(s, MK_NO_CONDITIONAL_L5) && m(s, MK_NO_CONDITIONAL_L5, nullptr) > 0.0;
			if (!no_cond_l5) {
				double heat = overheat(s, art, ctx);
				if (heat != 0.0) {
					adds[4] += heat;
					any = true;
				}
			}
		}
		if (!any && !sealed_bites && !clip_active) {
			return s.p->m * mm;
		}
		static constexpr double ZERO_LAYERS[MAX_LAYERS] = { 0.0, 0.0, 0.0, 0.0, 0.0 };
		const double *base = s.p->has_layers ? s.p->layers : ZERO_LAYERS;
		double nu[MAX_LAYERS];
		for (int i = 0; i < MAX_LAYERS; i++) {
			nu[i] = base[i] + adds[i];
		}
		if (clip_active) {
			static const char *kLayerNamesClip[MAX_LAYERS] = { "L1", "L2", "L3", "L4", "L5" };
			for (int i = 0; i < MAX_LAYERS; i++) {
				double foe_raw = fmax_(0.0, read_layer(foe, i, nullptr));
				double foe_cap = fmin_(foe_raw, k.layer_caps[i]);
				double limit = foe_clip * foe_cap;
				if (nu[i] > limit) {
					nu[i] = limit;
					if (track_telemetry) {
						s.clipped[kLayerNamesClip[i]] += 1;
					}
				}
			}
		}
		if (track_telemetry) {
			static const char *kLayerNames[MAX_LAYERS] = { "L1", "L2", "L3", "L4", "L5" };
			for (int i = 0; i < MAX_LAYERS; i++) {
				if (nu[i] > k.layer_caps[i]) {
					s.clipped[kLayerNames[i]] += 1;
				}
			}
		}
		return s.p->m * mm * m_of(nu, seal) / m_of(base, -1);
	}

	double supp(const Side &att, const Side &dfn, double pierce = 0.0) const {
		int gap = std::min(std::max(0, dfn.p->realm - att.p->realm), k.max_supp_gap());
		return 1.0 - at_checked(k.supp, static_cast<size_t>(gap)) * (1.0 - fmin_(k.pierce_cap, fmax_(0.0, pierce)));
	}

	double evade_chance(Side &att, Side &dfn) {
		if (has_off_guard(dfn)) {
			return 0.0;
		}
		double w_ev = 0.0;
		for (const WardState &xw : dfn.xwards) {
			if (xw.up && (xw.def->model == WM_RESERVED || dfn.qi > 0.0)) {
				w_ev += xw.def->evade;
			}
		}
		w_ev /= 100.0;
		if (has_mods(dfn) && m(dfn, MK_NO_EVADE, nullptr) > 0.0) {
			return 0.0;
		}
		double ev_m = has_mods(dfn) ? m(dfn, MK_EVADE, nullptr) : 0.0;
		double acc_m = has_mods(att) ? m(att, MK_ACC, nullptr) : 0.0;
		double st_acc_down = status_acc_down(att) + status_foe_acc_down(dfn);
		double st_ev_down = status_evade_down(dfn);
		double p_ev = dfn.p->evade + w_ev + bsum(dfn, B_EVADE) + ev_m / 100.0 - dsum(dfn, D_EVADE_DOWN) - st_ev_down
				- (att.p->acc + acc_m / 100.0 + bsum(att, B_ACC) - dsum(att, D_ACC_DOWN)) + st_acc_down;
		return fmin_(k.evade_cap, fmax_(0.0, p_ev));
	}

	double crit_chance(Side &att, Side &dfn, const Context *ctx = nullptr) {
		double crit_m = has_mods(att) ? m(att, MK_CRIT, ctx) : 0.0;
		double cap = k.crit_cap;
		if (has_mods(att)) {
			double cap_to = m(att, MK_CRIT_CAP_TO, nullptr);
			if (cap_to > 0.0) {
				cap = fmin_(cap, cap_to);
			}
		}
		double st_cd = status_crit_down(att);
		return fmin_(cap, att.p->crit + crit_m / 100.0 + bsum(att, B_CRIT) + dsum(dfn, D_CRIT_TAKEN) - st_cd);
	}

	// ------------------------------------------------------------ pulse (Option B: d8c2871ea, fight.gd:448-758)
	void pulse(Side &s) {
		if (s.window_on) {
			return;
		}
		// Element ticks (Burn, Poison): one tick per (src_idx, el) in first-batch encounter order;
		// live y.n > 0 summed at tick time; skip if <= 0; xs[0].power fixed for the fight.
		if (!s.debuffs.empty()) {
			int n_groups = 0;
			dot_batch_refs_scratch.clear();
			for (const StackBatch &x : s.debuffs) {
				double cv = at_checked(k.tick_c, static_cast<size_t>(x.el));
				if (cv == 0.0) {
					continue;
				}
				int gi = -1;
				for (int j = 0; j < n_groups; j++) {
					if (dot_groups_scratch[j].src_idx == x.src_idx && dot_groups_scratch[j].el == x.el) {
						gi = j;
						break;
					}
				}
				if (gi < 0) {
					gi = n_groups++;
					dot_groups_scratch[gi].src_idx = x.src_idx;
					dot_groups_scratch[gi].el = x.el;
					dot_groups_scratch[gi].c = cv;
					dot_groups_scratch[gi].power = x.power;
				}
				dot_batch_refs_scratch.push_back(DotBatchRef{ x.id, gi });
			}
			for (int gi = 0; gi < n_groups; gi++) {
				const DotGroupScratch &g = dot_groups_scratch[gi];
				double nsum = 0.0;
				for (const DotBatchRef &br : dot_batch_refs_scratch) {
					if (br.group_idx != gi) {
						continue;
					}
					for (const StackBatch &y : s.debuffs) {
						if (y.id == br.id) {
							if (y.n > 0.0) {
								nsum += y.n;
							}
							break;
						}
					}
				}
				if (nsum <= 0.0) {
					continue;
				}
				Side &src = side(g.src_idx);
				double pierce = m(src, MK_PIERCE, nullptr);
				int gap = std::min(std::max(0, s.p->realm - src.p->realm), k.max_supp_gap());
				double amount = src.u_att * g.c * nsum * src.p->m * (1.0 + bsum(src, B_DMG))
						* (1.0 - at_checked(k.supp, static_cast<size_t>(gap))
								* (1.0 - fmin_(k.pierce_cap, fmax_(0.0, pierce / 100.0))))
						* g.power;
				tick(src, s, amount, at_checked(k.tick_dt, static_cast<size_t>(g.el)),
						at_checked(k.el_names, static_cast<size_t>(g.el)), g.el);
			}
		}

		// Status ticks
		if (!statuses_empty(s)) {
			int keys[MAXST];
			int nkeys = s.n_order;
			for (int i = 0; i < nkeys; i++) {
				keys[i] = at_checked(s.order, static_cast<size_t>(i));
			}
			for (int i = 0; i < nkeys; i++) {
				int sid = keys[i];
				StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
				if (!stt.present) {
					continue;
				}
				const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
				if (d.is_tick && stt.stacks > 0.0) {
					Side &src2 = side(stt.src_idx);
					double amount2 = (d.qi_pct > 0.0)
							? (qi_max(s) * d.qi_pct * stt.stacks)
							: (src2.u_att * d.c_tick * stt.stacks * src2.p->m
									  * supp(src2, s, m(src2, MK_PIERCE, nullptr) / 100.0));
					if (d.on_qi) {
						s.qi = fmax_(0.0, s.qi - amount2);
						src2.dealt += amount2;
						if (log_enabled) {
							log_row(LK_QI_TICK, src2, nullptr, d.name, { amount2, s.hp, s.qi });
						}
					} else {
						tick(src2, s, amount2, d.dtype, d.name, -1);
					}
					if (d.has_standing && d.standing != 0.0) {
						double fee = d.standing * qi_max(src2);
						if (src2.qi < fee) {
							stt.stacks = 0.0;
						} else {
							src2.qi -= fee;
						}
					}
				}
			}
		}

		// Stored damage released (R26 Internal Injury; fight.gd:583-591)
		if (k.sid_internal_injury >= 0) {
			StatusState &inj = at_checked(s.sts, static_cast<size_t>(k.sid_internal_injury));
			if (inj.present && inj.stored > 0.0 && t >= inj.next_release) {
				double amt = inj.stored;
				inj.stored = 0.0;
				inj.next_release = t + ms(inj.every);
				s.hp -= amt;
				side(inj.src_idx).dealt += amt;
				note_dmg(s, 0);
			}
		}

		// Sprint 3 (C14): Damage stagger pool drains smoothly across 4 pulses (4.0s).
		if (s.stagger_pool > 1e-12) {
			double tick_amt = s.stagger_buckets[0];
			s.stagger_buckets[0] = s.stagger_buckets[1];
			s.stagger_buckets[1] = s.stagger_buckets[2];
			s.stagger_buckets[2] = s.stagger_buckets[3];
			s.stagger_buckets[3] = 0.0;
			s.stagger_pool = s.stagger_buckets[0] + s.stagger_buckets[1] + s.stagger_buckets[2] + s.stagger_buckets[3];
			if (s.stagger_pool <= 1e-12) {
				s.stagger_pool = 0.0;
			}
			if (tick_amt > 0.0) {
				s.hp -= tick_amt;
				foe_of(s).dealt += tick_amt;
				note_dmg(s, 0);
				if (!s.crossed && s.hp <= k.broken_threshold * s.hp_max) {
					check_cross(s, Context{});
				}
			}
		}

		// Regeneration; Stagnation dampens both pools; overflow raised
		double stag_n = st(s, k.sid_stagnation);
		double stag = 1.0 + stag_n * k.stagnation_dampen * (stag_n > 0.0 ? curse_scale(s, k.sid_stagnation) : 1.0) / 100.0;
		double kk = k.regen_k;
		double bonus = s.p->regen_bonus + bsum(s, B_REGEN) + m(s, MK_REGEN, nullptr);
		double regen = qi_max(s) * (k.regen_base + kk * std::log(1.0 + fmax_(0.0, bonus) / kk)) / stag;
		if (m(s, MK_NO_REGEN, nullptr) > 0.0) {
			regen = 0.0;
		}
		double room = qi_use(s) - s.qi;
		if (regen > room && listens(s, EV_OVERFLOW)) {
			Context oev;
			oev.amount = regen - room;
			oev.share = (regen - room) / qi_max(s);
			fire_event(s, EV_OVERFLOW, oev);
		}
		s.qi = fmin_(qi_use(s), s.qi + regen);
		double hreg = s.hp_max * (s.p->hregen + bsum(s, B_HREGEN) + m(s, MK_HREGEN, nullptr)) * s.p->bs_mult / stag
				* (1.0 + m(s, MK_HREGEN_INC, nullptr) / 100.0);
		if (hreg > 0.0) {
			heal(s, hreg, "regen", false);
		}

		// Cleansing ward
		int n_cl = s.p->cleanse_pulse;
		while (n_cl > 0 && !s.debuffs.empty()) {
			sort_by_until(s.debuffs);
			int j_cl = -1;
			for (size_t ix = 0; ix < s.debuffs.size(); ix++) {
				if (!held_fast(s.debuffs[ix])) {
					j_cl = static_cast<int>(ix);
					break;
				}
			}
			if (j_cl < 0) {
				break;
			}
			double fee_cl = s.p->cleanse_cost * qi_max(s);
			if (s.qi < fee_cl) {
				break;
			}
			s.qi -= fee_cl;
			StackBatch &target_b = at_checked(s.debuffs, static_cast<size_t>(j_cl));
			target_b.n -= 1.0;
			if (target_b.n <= 0.0) {
				s.debuffs.erase(s.debuffs.begin() + j_cl);
			}
			touch_debuffs(s);
			n_cl -= 1;
		}
		if (s.p->cleanse_share != 0.0) {
			std::vector<StackBatch> kept;
			kept.reserve(s.debuffs.size());
			for (StackBatch &x : s.debuffs) {
				if (!held_fast(x)) {
					x.n *= (1.0 - s.p->cleanse_share);
				}
				if (x.n >= k.cleanse_min_stacks) {
					kept.push_back(x);
				}
			}
			s.debuffs = std::move(kept);
			touch_debuffs(s);
		}

		// R37 Clot: drain deferred net HP art costs at pulse
		if (s.deferred_hp_cost > 0.0) {
			if (s.deferred_hp_blood) {
				s.hp -= s.deferred_hp_cost;
			} else {
				double floor_hp = fmin_(s.hp, k.pay_keep_health);
				s.hp = fmax_(floor_hp, s.hp - s.deferred_hp_cost);
			}
			s.deferred_hp_cost = 0.0;
			s.deferred_hp_blood = false;
		}

		// Fatigue
		if (t >= k.fatigue_start_ms) {
			int64_t nf = static_cast<int64_t>(std::llround(static_cast<double>(t - k.fatigue_start_ms) / 1000.0));
			double f = s.u * k.fatigue_units * std::pow(static_cast<double>(1 + nf), k.fatigue_pow)
					* (k.fatigue_by_realm ? s.g : 1.0);
			s.hp -= f;
			s.fat += f;
			if (f > 0.0) {
				note_dmg(s, 3);
				if (log_enabled) {
					log_row(LK_FATIGUE, s, nullptr, "", { f, s.hp, s.fat });
				}
			}
		}

		// R35: Self-growing debuff batches (Spreading Growth: +g every 2 pulses when batch >= 5 stacks)
		if (!s.debuffs.empty()) {
			bool grown = false;
			for (StackBatch &x : s.debuffs) {
				if (x.n >= 5.0 && (x.until == -1 || x.until > t)) {
					Side &src_x = side(x.src_idx);
					if (has_mods(src_x) && may_mod(src_x, MK_BATCH_GROW) && (t - x.last_grow_ms) >= 2 * k.pulse_ms) {
						Context bctx;
						bctx.element = x.el;
						bctx.has_element = true;
						bctx.kind = CK_DEBUFF;
						double g_val = m(src_x, MK_BATCH_GROW, &bctx);
						if (g_val > 0.0) {
							x.n += g_val;
							x.last_grow_ms = t;
							grown = true;
						}
					}
				}
			}
			if (grown) {
				touch_debuffs(s);
			}
		}

		// Expiries: stack batches, then statuses, then timed mods & ground tags
		if (!s.buffs.empty()) {
			bool may_flat = has_mods(s) && may_mod(s, MK_BATCH_DECAY_FLAT);
			bool may_share = has_mods(s) && may_mod(s, MK_BATCH_DECAY_SHARE);
			bool want_buff_ev = s.p->has_buff_batch_ended_listener || may_flat || may_share;
			if (!want_buff_ev) {
				size_t before = s.buffs.size();
				s.buffs.erase(std::remove_if(s.buffs.begin(), s.buffs.end(),
									  [&](const StackBatch &x) { return !(x.until == -1 || x.until > t); }),
						s.buffs.end());
				if (s.buffs.size() != before) {
					touch_buffs(s);
				}
			} else {
				struct BuffEndedEv {
					int el;
					double lost;
					int32_t mark;
				};
				std::vector<BuffEndedEv> ended_buffs;
				std::vector<StackBatch> kept_buffs;
				kept_buffs.reserve(s.buffs.size());
				bool changed = false;
				for (StackBatch &x : s.buffs) {
					if (x.until == -1 || x.until > t) {
						kept_buffs.push_back(x);
						continue;
					}
					Context bctx;
					bctx.element = x.el;
					bctx.has_element = true;
					bctx.kind = CK_BUFF;
					double ds = may_share ? m(s, MK_BATCH_DECAY_SHARE, &bctx) : 0.0;
					double df = may_flat ? m(s, MK_BATCH_DECAY_FLAT, &bctx) : 0.0;
					if (ds > 0.0 || df > 0.0) {
						x.fading = true;
						double lost = (ds > 0.0) ? fmin_(x.n, fmax_(1.0, std::ceil(x.n * ds))) : fmin_(x.n, df);
						x.n -= lost;
						changed = true;
						if (lost > 0.0) {
							ended_buffs.push_back(BuffEndedEv{ x.el, lost, x.mark });
						}
						if (x.n > 1e-9) {
							kept_buffs.push_back(x);
						}
					} else {
						changed = true;
						if (x.n > 0.0 && s.p->has_buff_batch_ended_listener) {
							ended_buffs.push_back(BuffEndedEv{ x.el, x.n, x.mark });
						}
					}
				}
				if (changed) {
					s.buffs = std::move(kept_buffs);
					touch_buffs(s);
				}
				if (!ended_buffs.empty() && listens(s, EV_BATCH_ENDED)) {
					for (const BuffEndedEv &eb : ended_buffs) {
						Context bev;
						bev.element = eb.el;
						bev.has_element = true;
						bev.stacks = eb.lost;
						bev.kind = CK_BUFF;
						bev.rekindled = (eb.mark == k.tag_rekindled) ? 1.0 : 0.0;
						fire_event(s, EV_BATCH_ENDED, bev);
					}
				}
			}
		}
		if (!s.debuffs.empty()) {
			bool any_batch_ended = a.p->has_batch_ended_listener || b.p->has_batch_ended_listener;
#ifdef FC_PROBE_ENABLED
			if (record_events || record_replay) {
				any_batch_ended = true;
			}
#endif
			if (any_batch_ended) {
				std::vector<StackBatch> ended;
				for (const StackBatch &x : s.debuffs) {
					if (x.until != -1 && x.until <= t) {
						ended.push_back(x);
					}
				}
				if (!ended.empty()) {
					s.debuffs.erase(std::remove_if(s.debuffs.begin(), s.debuffs.end(),
											[&](const StackBatch &x) { return !(x.until == -1 || x.until > t); }),
							s.debuffs.end());
					touch_debuffs(s);
					for (const StackBatch &x : ended) {
						if (x.n > 0.0) {
							Side &src_x = side(x.src_idx);
							if (listens(src_x, EV_BATCH_ENDED)) {
								Context bev;
								bev.element = x.el;
								bev.has_element = true;
								bev.stacks = x.n;
								bev.kind = CK_DEBUFF;
								bev.rekindled = (x.mark == k.tag_rekindled) ? 1.0 : 0.0;
								fire_event(src_x, EV_BATCH_ENDED, bev);
							}
						}
					}
				}
			} else {
				size_t before = s.debuffs.size();
				s.debuffs.erase(std::remove_if(s.debuffs.begin(), s.debuffs.end(),
										[&](const StackBatch &x) { return !(x.until == -1 || x.until > t); }),
						s.debuffs.end());
				if (s.debuffs.size() != before) {
					touch_debuffs(s);
				}
			}
		}
		if (!statuses_empty(s)) {
			int keys[MAXST];
			int nkeys = s.n_order;
			for (int i = 0; i < nkeys; i++) {
				keys[i] = at_checked(s.order, static_cast<size_t>(i));
			}
			for (int i = 0; i < nkeys; i++) {
				int sid = keys[i];
				StatusState &stt2 = at_checked(s.sts, static_cast<size_t>(sid));
				if (!stt2.present) {
					continue;
				}
				if (!stt2.each.empty()) {
					std::vector<StatusState::StackTimer> keep_e;
					keep_e.reserve(stt2.each.size());
					double n_e = 0.0;
					int64_t last_e = 0;
					bool open_e = false;
					for (const StatusState::StackTimer &bt : stt2.each) {
						if (bt.until < 0 || bt.until > t) {
							keep_e.push_back(bt);
							n_e += bt.stacks;
							if (bt.until < 0) {
								open_e = true;
							} else {
								last_e = std::max(last_e, bt.until);
							}
						}
					}
					stt2.each = std::move(keep_e);
					stt2.stacks = n_e;
					if (stt2.each.empty()) {
						end_status(s, sid, false);
					} else {
						stt2.until = open_e ? -1 : last_e;
					}
					continue;
				}
				if (!stt2.by_dtype.empty()) {
					if (stt2.base_stacks > 0.0 && stt2.base_until != -1 && stt2.base_until <= t) {
						stt2.base_stacks = 0.0;
						stt2.base_until = -1;
					}
					std::vector<StatusState::DtypeEntry> keep_d;
					keep_d.reserve(stt2.by_dtype.size());
					double n_d = stt2.base_stacks;
					int64_t last_d = (stt2.base_stacks > 0.0 && stt2.base_until >= 0) ? stt2.base_until : 0;
					bool open_d = (stt2.base_stacks > 0.0 && stt2.base_until < 0);
					for (const StatusState::DtypeEntry &de : stt2.by_dtype) {
						if (de.until < 0 || de.until > t) {
							keep_d.push_back(de);
							n_d += de.stacks;
							if (de.until < 0) {
								open_d = true;
							} else {
								last_d = std::max(last_d, de.until);
							}
						}
					}
					stt2.by_dtype = std::move(keep_d);
					stt2.stacks = n_d;
					if (stt2.stacks <= 0.0) {
						end_status(s, sid, false);
					} else {
						stt2.until = open_d ? -1 : last_d;
					}
					continue;
				}
				if (stt2.until != -1 && stt2.until <= t) {
					end_status(s, sid, false);
				}
			}
		}
		if (!s.temp_mods.empty()) {
			s.temp_mods.erase(std::remove_if(s.temp_mods.begin(), s.temp_mods.end(),
									  [&](const TempMod &tm) { return !(tm.until > t); }),
					s.temp_mods.end());
			s.mods_ver += 1;
		}
		if (!s.ground_tags.empty()) {
			size_t before_gt = s.ground_tags.size();
			s.ground_tags.erase(std::remove_if(s.ground_tags.begin(), s.ground_tags.end(),
										[&](const TimedTag &gt) { return gt.until_ms >= 0 && gt.until_ms <= t; }),
					s.ground_tags.end());
			if (s.ground_tags.size() != before_gt) {
				s.mods_ver += 1;
			}
		}

		// Self-counter decay & upkeep
		for (size_t ci = 0; ci < s.p->counter_defs.size(); ci++) {
			const CounterDef &cd = s.p->counter_defs[ci];
			if (cd.decay_per_pulse != 0.0) {
				at_checked(s.counters, ci) = fmax_(0.0, at_checked(s.counters, ci) - cd.decay_per_pulse);
			}
			if (cd.decay_share != 0.0) {
				at_checked(s.counters, ci) = at_checked(s.counters, ci) * fmax_(0.0, 1.0 - cd.decay_share);
			}
			if (cd.has_upkeep) {
				upkeep(s, ci);
			}
		}

		if (!s.crossed && s.hp <= k.broken_threshold * s.hp_max) {
			Context cev;
			cev.kind = CK_PULSE;
			check_cross(s, cev);
		}
		if (s.has_loss_prev) {
			s.loss_log.push_back(LossLogEntry{ t, fmax_(0.0, s.loss_prev_hp - s.hp), fmax_(0.0, s.loss_prev_qi - s.qi) });
			size_t dst = 0;
			for (size_t i = 0; i < s.loss_log.size(); i++) {
				if (t - s.loss_log[i].t < k.lost_last_keep_ms) {
					if (dst != i) {
						s.loss_log[dst] = s.loss_log[i];
					}
					dst++;
				}
			}
			s.loss_log.resize(dst);
		}
		s.loss_prev_hp = s.hp;
		s.loss_prev_qi = s.qi;
		s.has_loss_prev = true;

		// Per-pulse resets
		s.trig_count = 0;
		s.trig_dmg = 0.0;
		s.direct_dmg = 0.0;
		s.avoided = 0;
		s.qi_spent_pulse = 0.0;
		for (EffectLimitState &es : s.eff_state) {
			es.pulse = 0;
		}
		for (double &pn : s.eff_pulse_n) {
			pn = 0.0;
		}

		// Ward shield recharge
		for (ShieldState &w : s.wshields) {
			double cap = w.def.size * s.qi_base;
			if (w.def.standing && t - w.quiet_since >= k.recharge_delay_ms && w.left < cap) {
				double prev_left = w.left;
				w.left = fmin_(cap, w.left + k.shield_recharge * cap);
				if (w.def.pieces > 1) {
					w.pieces_left = std::min(w.def.pieces, w.pieces_left + 1);
				}
				if (log_enabled && w.left > prev_left + 1e-9) {
					log_row(LK_EFFECT, s, nullptr,
							"ward_raise:standing:" + std::to_string(w.bar_id),
							{ w.left, -1.0, static_cast<double>(w.bar_id), cap, prev_left <= 1e-9 ? 1.0 : 0.0 });
				}
			}
		}
		if (log_enabled) {
			log_row(LK_PULSE, s, nullptr, "", { s.hp, s.qi });
		}
		// 0.3 Rest-as-Charge: each second rested in held_rest banks +30% MORE damage onto next [song] art
		if (is_in_held_rest(s)) {
			s.held_rest_charge += 0.30 * (static_cast<double>(k.pulse_ms) / 1000.0);
		}
		if (listens(s, EV_PULSE)) {
			Context pev;
			fire_event(s, EV_PULSE, pev);
		}
	}

	// ------------------------------------------------------------ world-depth helpers (Slice 5; fight.gd:788-1114)
	std::vector<ClockRec> stop_clock(Side &s, int64_t d) {
		std::vector<ClockRec> rec;
		if (d <= 0) {
			return rec;
		}
		for (size_t i = 0; i < s.ready.size(); i++) {
			s.ready[i] = std::max(s.ready[i], t) + d;
			rec.push_back(ClockRec{ CLK_READY, static_cast<uint64_t>(i), 0, -1, s.ready[i] });
		}
		for (size_t i = 0; i < s.comp_ready.size(); i++) {
			s.comp_ready[i] = std::max(s.comp_ready[i], t) + d;
			rec.push_back(ClockRec{ CLK_COMP_READY, static_cast<uint64_t>(i), 0, -1, s.comp_ready[i] });
		}
		s.basic_ready = std::max(s.basic_ready, t) + d;
		rec.push_back(ClockRec{ CLK_BASIC_READY, 0, 0, -1, s.basic_ready });
		s.soul_ready = std::max(s.soul_ready, t) + d;
		rec.push_back(ClockRec{ CLK_SOUL_READY, 0, 0, -1, s.soul_ready });
		for (size_t i = 0; i < s.art_soul_ready.size(); i++) {
			s.art_soul_ready[i] = std::max(s.art_soul_ready[i], t) + d;
			rec.push_back(ClockRec{ CLK_ART_SOUL_READY, static_cast<uint64_t>(i), 0, -1, s.art_soul_ready[i] });
		}
		if (s.pb_ready >= 0 && s.pb_uses_left > 0 && s.pb_windup_until < 0) {
			s.pb_ready = std::max(s.pb_ready, t) + d;
			rec.push_back(ClockRec{ CLK_PB_READY, 0, 0, -1, s.pb_ready });
		}
		for (TalShieldState &ts : s.tal_shields) {
			ts.until += d;
			rec.push_back(ClockRec{ CLK_TAL_SHIELD_UNTIL, ts.uid, 0, -1, ts.until });
		}
		for (SummonState &sm : s.summons) {
			sm.next_ms += d;
			rec.push_back(ClockRec{ CLK_SUMMON_NEXT, sm.id, 0, -1, sm.next_ms });
			sm.until_ms += d;
			rec.push_back(ClockRec{ CLK_SUMMON_UNTIL, sm.id, 0, -1, sm.until_ms });
		}
		for (StackBatch &x : s.buffs) {
			if (x.until >= 0) {
				x.until += d;
				rec.push_back(ClockRec{ CLK_BUFF_UNTIL, x.id, 0, -1, x.until });
			}
		}
		for (StackBatch &x : s.debuffs) {
			if (x.until >= 0) {
				x.until += d;
				rec.push_back(ClockRec{ CLK_DEBUFF_UNTIL, x.id, 0, -1, x.until });
			}
		}
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present) {
				continue;
			}
			if (stt.until >= 0) {
				stt.until += d;
				rec.push_back(ClockRec{ CLK_STATUS_UNTIL, stt.uid, 0, sid, stt.until });
			}
			if (stt.base_stacks > 0.0 && stt.base_until >= 0) {
				stt.base_until += d;
				rec.push_back(ClockRec{ CLK_STATUS_BASE_UNTIL, stt.uid, 0, sid, stt.base_until });
			}
			for (StatusState::DtypeEntry &de : stt.by_dtype) {
				if (de.until >= 0) {
					de.until += d;
					rec.push_back(ClockRec{ CLK_STATUS_DTYPE_UNTIL, static_cast<uint64_t>(de.dtype), stt.uid, sid, de.until });
				}
			}
			for (StatusState::StackTimer &bt : stt.each) {
				if (bt.until >= 0) {
					bt.until += d;
					rec.push_back(ClockRec{ CLK_STATUS_EACH, bt.id, stt.uid, sid, bt.until });
				}
			}
		}
		// counter_times are shifted forward by d, intentionally NOT recorded for restart_clock (fight.gd:827-831).
		for (auto &times : s.counter_times) {
			for (int64_t &u : times) {
				u += d;
			}
		}
		return rec;
	}

	void restart_clock(Side &s, const std::vector<ClockRec> &rec, int64_t left) {
		for (const ClockRec &r : rec) {
			int64_t back = std::max(t, r.val - left);
			switch (r.kind) {
				case CLK_READY:
					if (r.id < s.ready.size() && s.ready[static_cast<size_t>(r.id)] == r.val) {
						s.ready[static_cast<size_t>(r.id)] = back;
					}
					break;
				case CLK_COMP_READY:
					if (r.id < s.comp_ready.size() && s.comp_ready[static_cast<size_t>(r.id)] == r.val) {
						s.comp_ready[static_cast<size_t>(r.id)] = back;
					}
					break;
				case CLK_BASIC_READY:
					if (s.basic_ready == r.val) {
						s.basic_ready = back;
					}
					break;
				case CLK_SOUL_READY:
					if (s.soul_ready == r.val) {
						s.soul_ready = back;
					}
					break;
				case CLK_ART_SOUL_READY:
					if (r.id < s.art_soul_ready.size() && s.art_soul_ready[static_cast<size_t>(r.id)] == r.val) {
						s.art_soul_ready[static_cast<size_t>(r.id)] = back;
					}
					break;
				case CLK_PB_READY:
					if (s.pb_ready == r.val) {
						s.pb_ready = back;
					}
					break;
				case CLK_TAL_SHIELD_UNTIL:
					for (TalShieldState &ts : s.tal_shields) {
						if (ts.uid == r.id) {
							if (ts.until == r.val) {
								ts.until = back;
							}
							break;
						}
					}
					break;
				case CLK_SUMMON_NEXT:
					for (SummonState &sm : s.summons) {
						if (sm.id == r.id) {
							if (sm.next_ms == r.val) {
								sm.next_ms = back;
							}
							break;
						}
					}
					break;
				case CLK_SUMMON_UNTIL:
					for (SummonState &sm : s.summons) {
						if (sm.id == r.id) {
							if (sm.until_ms == r.val) {
								sm.until_ms = back;
							}
							break;
						}
					}
					break;
				case CLK_BUFF_UNTIL:
					for (StackBatch &x : s.buffs) {
						if (x.id == r.id) {
							if (x.until == r.val) {
								x.until = back;
							}
							break;
						}
					}
					break;
				case CLK_DEBUFF_UNTIL:
					for (StackBatch &x : s.debuffs) {
						if (x.id == r.id) {
							if (x.until == r.val) {
								x.until = back;
							}
							break;
						}
					}
					break;
				case CLK_STATUS_UNTIL:
					if (r.sid >= 0) {
						StatusState &stt = at_checked(s.sts, static_cast<size_t>(r.sid));
						if (stt.present && stt.uid == r.id && stt.until == r.val) {
							stt.until = back;
						}
					}
					break;
				case CLK_STATUS_EACH:
					if (r.sid >= 0) {
						StatusState &stt = at_checked(s.sts, static_cast<size_t>(r.sid));
						if (stt.present && stt.uid == r.uid2) {
							for (StatusState::StackTimer &bt : stt.each) {
								if (bt.id == r.id) {
									if (bt.until == r.val) {
										bt.until = back;
									}
									break;
								}
							}
						}
					}
					break;
				case CLK_STATUS_BASE_UNTIL:
					if (r.sid >= 0) {
						StatusState &stt = at_checked(s.sts, static_cast<size_t>(r.sid));
						if (stt.present && stt.uid == r.id && stt.base_until == r.val) {
							stt.base_until = back;
						}
					}
					break;
				case CLK_STATUS_DTYPE_UNTIL:
					if (r.sid >= 0) {
						StatusState &stt = at_checked(s.sts, static_cast<size_t>(r.sid));
						if (stt.present && stt.uid == r.uid2) {
							for (StatusState::DtypeEntry &de : stt.by_dtype) {
								if (static_cast<uint64_t>(de.dtype) == r.id) {
									if (de.until == r.val) {
										de.until = back;
									}
									break;
								}
							}
						}
					}
					break;
			}
		}
	}

	static int64_t batch_start(const StackBatch &x) {
		return (x.until != -1 && x.length != -1) ? (x.until - x.length) : -1;
	}

	int64_t status_end(const Side &s, int sid) const {
		int64_t u = at_checked(s.sts, static_cast<size_t>(sid)).until;
		return u >= 0 ? u : (static_cast<int64_t>(1) << 40);
	}

	void move_own_debuffs(Side &s, double per) {
		Side &o = foe_of(s);
		double fee = per * qi_max(s);
		std::vector<size_t> idxs(s.debuffs.size());
		for (size_t i = 0; i < idxs.size(); i++) {
			idxs[i] = i;
		}
		std::stable_sort(idxs.begin(), idxs.end(), [&](size_t ia, size_t ib) {
			return batch_start(s.debuffs[ia]) < batch_start(s.debuffs[ib]);
		});
		bool stop = false;
		for (size_t idx : idxs) {
			StackBatch &x = s.debuffs[idx];
			double can = (fee <= 0.0) ? x.n : fmin_(x.n, std::floor(s.qi / fee + 1e-9));
			if (can <= 0.0) {
				stop = true;
				break;
			}
			s.qi -= can * fee;
			StackBatch nb;
			nb.id = o.next_batch_id++;
			nb.el = x.el;
			nb.n = can;
			nb.until = x.until;
			nb.src_idx = s.idx;
			nb.length = x.length;
			nb.mark = TAG_NONE;
			nb.power = at_checked(s.p->stack_power[1], static_cast<size_t>(x.el));
			o.debuffs.push_back(nb);
			x.n -= can;
			if (x.n > 0.0) {
				stop = true;
				break;
			}
		}
		s.debuffs.erase(std::remove_if(s.debuffs.begin(), s.debuffs.end(),
								[](const StackBatch &y) { return y.n <= 0.0; }),
				s.debuffs.end());
		touch_debuffs(s);
		touch_debuffs(o);
		if (stop) {
			return;
		}
		std::vector<int> sids;
		sids.reserve(static_cast<size_t>(s.n_order));
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			if (sid != k.sid_internal_injury && at_checked(s.sts, static_cast<size_t>(sid)).present
					&& !at_checked(k.status, static_cast<size_t>(sid)).is_buff) {
				sids.push_back(sid);
			}
		}
		std::sort(sids.begin(), sids.end(), [&](int a1, int b1) {
			int64_t ea = status_end(s, a1);
			int64_t eb = status_end(s, b1);
			if (ea != eb) {
				return ea < eb;
			}
			return at_checked(k.status, static_cast<size_t>(a1)).name
					< at_checked(k.status, static_cast<size_t>(b1)).name;
		});
		for (int sid : sids) {
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			double cost = stt.stacks * fee;
			if (cost > s.qi + 1e-9) {
				return;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			StatusState &ot = at_checked(o.sts, static_cast<size_t>(sid));
			if (d.is_curse && !ot.present) {
				int live = 0;
				for (int i = 0; i < o.n_order; i++) {
					int other = at_checked(o.order, static_cast<size_t>(i));
					if (other != k.sid_internal_injury && at_checked(k.status, static_cast<size_t>(other)).is_curse) {
						live++;
					}
				}
				if (live >= k.curse_slots) {
					continue;
				}
			}
			s.qi -= cost;
			if (ot.present) {
				if (d.stack_timers || !ot.each.empty() || !stt.each.empty()) {
					if (ot.each.empty() && ot.stacks > 0.0) {
						StatusState::StackTimer obt;
						obt.stacks = ot.stacks;
						obt.until = ot.until;
						obt.id = o.next_status_timer_id++;
						ot.each.push_back(obt);
					}
					if (!stt.each.empty()) {
						ot.each.reserve(ot.each.size() + stt.each.size());
						for (const StatusState::StackTimer &bt : stt.each) {
							StatusState::StackTimer nbt;
							nbt.stacks = bt.stacks;
							nbt.until = bt.until;
							nbt.id = o.next_status_timer_id++;
							ot.each.push_back(nbt);
						}
					} else if (stt.stacks > 0.0) {
						StatusState::StackTimer nbt;
						nbt.stacks = stt.stacks;
						nbt.until = stt.until;
						nbt.id = o.next_status_timer_id++;
						ot.each.push_back(nbt);
					}
					double n_s = 0.0;
					int64_t last_s = 0;
					bool open_s = false;
					for (const StatusState::StackTimer &b : ot.each) {
						n_s += b.stacks;
						if (b.until < 0) {
							open_s = true;
						} else {
							last_s = std::max(last_s, b.until);
						}
					}
					ot.stacks = !d.has_cap ? n_s : fmin_(d.cap, n_s);
					ot.until = open_s ? -1 : last_s;
				} else if (!ot.by_dtype.empty() || !stt.by_dtype.empty()) {
					if (ot.by_dtype.empty() && ot.stacks > 0.0) {
						ot.base_stacks = ot.stacks;
						ot.base_until = ot.until;
					}
					double in_base_stacks = !stt.by_dtype.empty() ? stt.base_stacks : stt.stacks;
					int64_t in_base_until = !stt.by_dtype.empty() ? stt.base_until : stt.until;
					if (in_base_stacks > 0.0) {
						bool had_base = (ot.base_stacks > 0.0);
						ot.base_stacks = !d.has_cap ? (ot.base_stacks + in_base_stacks)
													: fmin_(d.cap, ot.base_stacks + in_base_stacks);
						if (!had_base) {
							ot.base_until = in_base_until;
						} else if (ot.base_until < 0 || in_base_until < 0) {
							ot.base_until = -1;
						} else {
							ot.base_until = std::max(ot.base_until, in_base_until);
						}
					}
					for (const StatusState::DtypeEntry &de : stt.by_dtype) {
						StatusState::DtypeEntry *found = nullptr;
						for (StatusState::DtypeEntry &ode : ot.by_dtype) {
							if (ode.dtype == de.dtype) {
								found = &ode;
								break;
							}
						}
						if (found != nullptr) {
							found->stacks = !d.has_cap ? (found->stacks + de.stacks)
													   : fmin_(d.cap, found->stacks + de.stacks);
							if (found->until < 0 || de.until < 0) {
								found->until = -1;
							} else {
								found->until = std::max(found->until, de.until);
							}
							found->src_idx = s.idx;
						} else {
							StatusState::DtypeEntry nde = de;
							nde.stacks = !d.has_cap ? de.stacks : fmin_(d.cap, de.stacks);
							nde.src_idx = s.idx;
							ot.by_dtype.push_back(nde);
						}
					}
					double n_tot = ot.base_stacks;
					int64_t last_u = (ot.base_stacks > 0.0 && ot.base_until >= 0) ? ot.base_until : 0;
					bool open_u = (ot.base_stacks > 0.0 && ot.base_until < 0);
					for (const StatusState::DtypeEntry &de : ot.by_dtype) {
						n_tot += de.stacks;
						if (de.until < 0) {
							open_u = true;
						} else {
							last_u = std::max(last_u, de.until);
						}
					}
					ot.stacks = n_tot;
					ot.until = open_u ? -1 : last_u;
				} else {
					ot.stacks = !d.has_cap ? (ot.stacks + stt.stacks) : fmin_(d.cap, ot.stacks + stt.stacks);
					if (ot.until < 0 || stt.until < 0) {
						ot.until = -1;
					} else {
						ot.until = std::max(ot.until, stt.until);
					}
				}
				if (stt.cleanse_resist > ot.cleanse_resist) {
					ot.cleanse_resist = stt.cleanse_resist;
				}
				if (!ot.has_tag && stt.has_tag) {
					ot.has_tag = true;
					ot.tag = stt.tag;
				}
				ot.src_idx = s.idx;
			} else {
				StatusState mv;
				mv.present = true;
				mv.uid = o.next_status_uid++;
				mv.stacks = stt.stacks;
				mv.until = stt.until;
				mv.src_idx = s.idx;
				mv.has_tag = stt.has_tag;
				mv.tag = stt.tag;
				mv.layer = stt.layer;
				mv.crossing = stt.crossing;
				mv.no_lockout = stt.no_lockout;
				mv.cleanse_resist = stt.cleanse_resist;
				mv.base_stacks = stt.base_stacks;
				mv.base_until = stt.base_until;
				mv.by_dtype = stt.by_dtype;
				for (StatusState::DtypeEntry &de : mv.by_dtype) {
					de.src_idx = s.idx;
				}
				mv.stored = stt.stored;
				mv.every = stt.every;
				mv.next_release = stt.next_release;
				mv.each.reserve(stt.each.size());
				for (const StatusState::StackTimer &bt : stt.each) {
					StatusState::StackTimer nbt;
					nbt.stacks = bt.stacks;
					nbt.until = bt.until;
					nbt.id = o.next_status_timer_id++;
					mv.each.push_back(nbt);
				}
				ot = std::move(mv);
				at_checked(o.order, static_cast<size_t>(o.n_order++)) = sid;
			}
			erase_status_no_lockout(s, sid);
		}
	}

	int counted_curses(Side &holder, Side &x) {
		if (&x == &holder || !has_mods(holder) || !may_mod(holder, MK_COUNTED_CURSE_PER)) {
			return 0;
		}
		bool seen[MAXEL] = {};
		for (const StackBatch &d : x.debuffs) {
			seen[static_cast<size_t>(d.el)] = true;
		}
		int n = 0;
		int me = holder.idx;
		for (int el = 0; el < k.nel; el++) {
			if (!seen[el]) {
				continue;
			}
			Context ectx;
			ectx.element = el;
			ectx.has_element = true;
			double per = m(holder, MK_COUNTED_CURSE_PER, &ectx);
			if (per > 0.0) {
				double tot = 0.0;
				for (const StackBatch &d : x.debuffs) {
					if (d.el == el && d.src_idx == me) {
						tot += d.n;
					}
				}
				n += static_cast<int>(std::floor(tot / per));
			}
		}
		return n;
	}

	bool stance_is_composed(const Side &s) const {
		for (int i = 0; i < s.n_active_states; i++) {
			int idx = s.active_states[i];
			if (idx >= 0 && at_checked(s.p->states, static_cast<size_t>(idx)).is_composed) {
				return true;
			}
		}
		return false;
	}

	bool stance_is_pressing(const Side &s) const {
		for (int i = 0; i < s.n_active_states; i++) {
			int idx = s.active_states[i];
			if (idx >= 0 && at_checked(s.p->states, static_cast<size_t>(idx)).is_pressing) {
				return true;
			}
		}
		return false;
	}

	bool stance_is_field(const Side &s) const {
		for (int i = 0; i < s.n_active_states; i++) {
			int idx = s.active_states[i];
			if (idx >= 0 && at_checked(s.p->states, static_cast<size_t>(idx)).is_field) {
				return true;
			}
		}
		return false;
	}

	bool is_composed(const Side &s) const {
		return stance_is_composed(s) || (t - std::max<int64_t>(s.t_act, 0) >= k.composed_after_ms);
	}

	double reading(Side &x, ReadKeyId key) {
		switch (key) {
			case RK_COMPOSED:
				return is_composed(x) ? 1.0 : 0.0;
			case RK_COMPOSED_TIME:
				if (stance_is_composed(x)) {
					return static_cast<double>(t - x.state_since) / 1000.0;
				}
				return static_cast<double>(std::max<int64_t>(0, t - (std::max<int64_t>(x.t_act, 0) + k.composed_after_ms)))
						/ 1000.0;
			case RK_PRESSING: {
				if (is_composed(x)) {
					return 0.0;
				}
				bool moved = x.t_move >= 0 && (t - x.t_move < k.pressing_after_ms);
				return (stance_is_pressing(x) || moved) ? 1.0 : 0.0;
			}
			case RK_FOE_PRESSED: {
				Side &o = foe_of(x);
				return (o.t_act >= 0 && (t - o.t_act < k.act_window_ms)) ? 1.0 : 0.0;
			}
			case RK_SINCE_ACT:
				return static_cast<double>(t - std::max<int64_t>(x.t_act, 0)) / 1000.0;
			case RK_FIELD_UP:
				return (x.p->formation_standing || stance_is_field(x)) ? 1.0 : 0.0;
			case RK_BROKEN:
				return foe_of(x).crossed ? 1.0 : 0.0;
			case RK_WOUNDED:
				return x.crossed ? 1.0 : 0.0;
			default:
				return 0.0;
		}
	}

	double lost_last(const Side &s, bool is_hp, int64_t window) const {
		double tot = 0.0;
		for (const LossLogEntry &x : s.loss_log) {
			if (t - x.t < window) {
				tot += is_hp ? x.hp_loss : x.qi_loss;
			}
		}
		if (s.has_loss_prev) {
			tot += fmax_(0.0, is_hp ? (s.loss_prev_hp - s.hp) : (s.loss_prev_qi - s.qi));
		}
		return tot;
	}

	double charge_hours(const Side &s, int ci, uint64_t cid_hash, bool this_hour) const {
		if (ci < 0) {
			for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
				if (s.p->counter_defs[i].id_hash == cid_hash) {
					ci = static_cast<int>(i);
					break;
				}
			}
		}
		if (ci < 0) {
			return 0.0;
		}
		const CounterDef &cdef = at_checked(s.p->counter_defs, static_cast<size_t>(ci));
		if (cdef.each_for == 0.0) {
			return 0.0;
		}
		int64_t each = ms(cdef.each_for);
		int64_t now_h = t / k.fight_hour_ms;
		int now_n = 0;
		std::vector<int64_t> hours;
		const auto &times = at_checked(s.counter_times, static_cast<size_t>(ci));
		for (int64_t u : times) {
			if (u > t) {
				int64_t h = (u - each) / k.fight_hour_ms;
				if (std::find(hours.begin(), hours.end(), h) == hours.end()) {
					hours.push_back(h);
				}
				if (h == now_h) {
					now_n++;
				}
			}
		}
		return this_hour ? static_cast<double>(now_n) : static_cast<double>(hours.size());
	}

	void upkeep(Side &s, size_t ci) {
		const CounterDef &cdef = at_checked(s.p->counter_defs, ci);
		bool charged = (cdef.each_for != 0.0);
		double n = 0.0;
		if (charged) {
			auto &times = at_checked(s.counter_times, ci);
			EffectRunner::prune_live_times(times, t);
			std::sort(times.begin(), times.end());
			n = static_cast<double>(times.size());
		} else {
			n = at_checked(s.counters, ci);
		}
		if (n <= 0.0) {
			return;
		}
		bool qi = cdef.upkeep_is_qi;
		double cost = cdef.upkeep_per_stack * (qi ? qi_max(s) : s.hp_max);
		double have = qi ? s.qi : (s.hp - k.pay_keep_health);
		double keep = (cost <= 0.0 || have >= n * cost) ? n : std::floor(fmax_(0.0, have) / cost);
		double paid = keep * cost;
		if (qi) {
			s.qi -= paid;
		} else {
			s.hp -= paid;
		}
		if (keep < n) {
			if (charged) {
				auto &times = at_checked(s.counter_times, ci);
				size_t drop = std::min(times.size(), static_cast<size_t>(static_cast<int>(n - keep)));
				times.erase(times.begin(), times.begin() + static_cast<std::ptrdiff_t>(drop));
			}
			at_checked(s.counters, ci) = keep;
		}
	}

	bool caster_held(Side &s) {
		Side &o = foe_of(s);
		if (o.statuses_empty()) {
			return false;
		}
		int me = s.idx;
		for (int i = 0; i < o.n_order; i++) {
			int sid = at_checked(o.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(o.sts, static_cast<size_t>(sid));
			if (stt.present && stt.src_idx == me && stt.stacks > 0.0
					&& at_checked(k.status, static_cast<size_t>(sid)).holds_caster) {
				return true;
			}
		}
		return false;
	}

	// ------------------------------------------------------------ heal
	void heal(Side &s, double amount, const char *source = "", bool ignore_taken = false) {
		if (s.window_on) {
			return;
		}
		if (no_heal) {
			return;
		}
		amount *= 1.0 + s.p->healing + m(s, MK_HEALING, nullptr) / 100.0;
		if (!ignore_taken) {
			amount *= fmax_(1.0 - k.curse_heal_taken_max, 1.0 + m(s, MK_HEAL_TAKEN, nullptr) / 100.0);
			amount /= 1.0 + dsum(s, D_HEAL_TAKEN_DOWN);
		}
		if (st(s, k.sid_withering) > 0.0) {
			double w_eff = fmax_(-k.curse_heal_taken_max, k.withering_heal_taken * curse_scale(s, k.sid_withering));
			amount *= 1.0 + w_eff;
			const StatusState &w = at_checked(s.sts, static_cast<size_t>(k.sid_withering));
			if (w.crossing) {
				s.hp -= amount;
				side(w.src_idx).dealt += amount;
				return;
			}
		}
		double top = s.hp_max;
		double cap = m(s, MK_HEAL_CAP, nullptr);
		if (cap > 0.0) {
			top = fmin_(top, cap * s.hp_max);
		}
		double got = fmin_(amount, top - s.hp);
		double ov = amount - fmax_(0.0, got);
		if (got > 0.0) {
			s.hp += got;
			s.healed += got;
			if (listens(s, EV_HEAL_RESTORED)) {
				Context ev = s.has_cur_ev ? s.cur_ev : Context{};
				ev.amount = got;
				ev.share = got / s.hp_max;
				ev.overflow = fmax_(0.0, ov);
				if (source != nullptr && source[0] != '\0') {
					ev.source_hash = fnv1a_64(source);
				}
				fire_event(s, EV_HEAL_RESTORED, ev);
			}
		}
		if (ov > 0.0 && listens(s, EV_HEAL_OVERFLOW)) {
			Context ev_ov = s.has_cur_ev ? s.cur_ev : Context{};
			ev_ov.amount = ov;
			ev_ov.share = ov / s.hp_max;
			if (source != nullptr && source[0] != '\0') {
				ev_ov.source_hash = fnv1a_64(source);
			}
			fire_event(s, EV_HEAL_OVERFLOW, ev_ov);
		}
	}

	// ------------------------------------------------------------ act
	void act(Side &s) {
		if (s.down) {
			return;
		}
		if (s.window_on) {
			bool has_spend = (s.window_spec.spend_hash != 0ULL);
			while (t >= s.window_next && s.window_next <= s.window_until
					&& !(has_spend
							&& get_counter_val(s, s.window_spec.spend_counter_idx, s.window_spec.spend_hash) <= 0.0)) {
				if (s.window_every <= 0) {
					break;
				}
				for (const WindowHit &wh : s.window_spec.hits) {
					hit(s, foe_of(s), wh.c, wh.dtype, nullptr, HK_TRIGGER, true, nullptr, false);
				}
				if (has_spend) {
					dec_counter_val(s, s.window_spec.spend_counter_idx, s.window_spec.spend_hash);
				}
				s.window_next += s.window_every;
			}
			return;
		}
		if (!s.xwards.empty()) {
			cast_wards(s);
		}
		Side &o = foe_of(s);
		if (s.pb_windup_until >= 0) {
			resolve_pb_windup(s, o);
		}
		const Profile &p = *s.p;
		double speed_base = 1.0 + bsum(s, B_SPEED) + p.art_speed_pct / 100.0 - status_art_speed_down(s);
		bool stopped = !s.statuses_empty()
				&& ((k.sid_sleep >= 0 && st(s, k.sid_sleep) > 0.0)
						|| (k.sid_charmed >= 0 && st(s, k.sid_charmed) > 0.0));
		bool held = caster_held(s);
		for (size_t i = 0; i < s.arts().size(); i++) {
			if (i < s.art_removed.size() && s.art_removed[i] != 0) {
				continue;
			}
			if (t < at_checked(s.ready, i)) {
				continue;
			}
			const uint32_t iter_loadout_gen = at_checked(loadout_gen, static_cast<size_t>(s.idx));
			const ArtDef &slot_art = at_checked(s.arts(), i);
			if (at_checked(s.art_stock, i) == 0) {
				add_unique_reason(s.talisman_non_fire_reasons, "Stock exhausted");
				record_art_miss(s, slot_art, "stock_empty");
				continue;
			}
			if (slot_art.escape != 0.0 && s.channel_until >= 0) {
				record_art_miss(s, slot_art, "channeling");
				continue;
			}
			if (stopped) {
				record_art_miss(s, slot_art, "stopped");
				continue;
			}
			if (held && (slot_art.c != 0.0 || slot_art.soul_pct != 0.0 || slot_art.soul_part != 0.0)) {
				record_art_miss(s, slot_art, "held");
				continue;
			}
			bool art_suppressed = false;
			for (int si = 0; si < s.n_active_states; si++) {
				int sidx = s.active_states[si];
				if (sidx < 0) {
					continue;
				}
				const StateDef &sd = at_checked(p.states, static_cast<size_t>(sidx));
				if (!sd.suppress_art_hashes.empty()
						&& std::find(sd.suppress_art_hashes.begin(), sd.suppress_art_hashes.end(), slot_art.id_hash)
								!= sd.suppress_art_hashes.end()) {
					art_suppressed = true;
					break;
				}
			}
			if (art_suppressed) {
				record_art_miss(s, slot_art, "suppressed");
				continue;
			}
			if (!slot_art.tags.empty() && st(s, k.sid_silence) > 0.0) {
				const StatusState &sil = at_checked(s.sts, static_cast<size_t>(k.sid_silence));
				if (sil.has_tag && sil.tag != TAG_NONE
						&& std::find(slot_art.tags.begin(), slot_art.tags.end(), sil.tag) != slot_art.tags.end()) {
					record_art_miss(s, slot_art, "silenced");
					continue;
				}
			}
			if (!slot_art.guards.empty() && !EffectRunner::holds(*this, s, slot_art.guards, nullptr)) {
				record_art_miss(s, slot_art, "guard");
				continue;
			}
			// 0.3 Voluntary held_rest silence: hold [song] arts (other than the-held-rest itself) while resting
			static const uint64_t kTheHeldRestHash = fnv1a_64("the-held-rest");
			static const uint64_t kCoinShotHash = fnv1a_64("coin-shot");
			static const uint64_t kDeepLakeHash = fnv1a_64("deep-lake-stance");
			static const uint64_t kDeepLakeStateHash = fnv1a_64("deep-lake");
			static const uint64_t kTideHash = fnv1a_64("tide");
			static const uint64_t kMarchingDirgeHash = fnv1a_64("marching-dirge");
			static const uint64_t kMarchStateHash = fnv1a_64("march");
			static const uint64_t kMeasureHash = fnv1a_64("measure");
			static const uint64_t kWhenTheSeasonComesHash = fnv1a_64("when-the-season-comes");
			static const uint64_t kBankTheFurnaceHash = fnv1a_64("bank-the-furnace");
			static const uint64_t kPlantTheSteleHash = fnv1a_64("plant-the-stele");
			static const uint64_t kSteleHash = fnv1a_64("stele");
			static const uint64_t kSteleLongHash = fnv1a_64("stele_long");
			if (is_in_held_rest(s) && slot_art.id_hash != kTheHeldRestHash && k.tag_song != TAG_NONE
					&& std::find(slot_art.tags.begin(), slot_art.tags.end(), k.tag_song) != slot_art.tags.end()) {
				record_art_miss(s, slot_art, "held_rest");
				continue;
			}
			// Council P1-2 (Q1): when an art slot carries an explicit user-configured guard, bypass hardcoded 0.4 AI Guard.
			if (!slot_art.has_user_guard) {
				// 0.4 AI Guard: 1.0s coin-shot / cheap costed rolled strike mana floor (< 35% qi)
				if ((slot_art.id_hash == kCoinShotHash || (slot_art.is_common_rolled && slot_art.cd <= 1.05))
						&& slot_art.cost > 0.0 && s.qi < 0.35 * qi_max(s)) {
					record_art_miss(s, slot_art, "ai_guard");
					continue;
				}
				// 0.4 AI Guard: defer cheap rolled vanilla strikes while an empower charge is held and a non-rolled payoff is within 1.5s
				if (slot_art.is_common_rolled && slot_art.cd <= 2.5 + 1e-9 && s.has_non_rolled_payoff
						&& has_active_empower_charge(s)) {
					bool payoff_soon = false;
					const auto &all_arts = s.arts();
					for (size_t j = 0; j < all_arts.size(); j++) {
						if (j == i || (j < s.art_removed.size() && s.art_removed[j] != 0)) {
							continue;
						}
						const ArtDef &other = all_arts[j];
						if (!other.is_common_rolled && (other.c > 0.0 || other.soul_pct > 0.0)
								&& at_checked(s.ready, j) <= t + 1500) {
							payoff_soon = true;
							break;
						}
					}
					if (payoff_soon) {
						record_art_miss(s, slot_art, "ai_guard");
						continue;
					}
				}
				// 0.4 AI Guard: hold toggle-exit stances until breakpoint or >= 6s elapsed
				if (slot_art.id_hash == kDeepLakeHash && s.has_active_state_hash(kDeepLakeStateHash)) {
					bool deep_ready = (get_live_counter_val(s, kTideHash) >= 5.0)
							|| (k.el_water >= 0 && EffectRunner::count_buffs(s, k.el_water) >= 6.0)
							|| (s.hp <= 0.5 * s.hp_max) || ((t - s.state_since) >= 6000);
					if (!deep_ready) {
						record_art_miss(s, slot_art, "ai_guard");
						continue;
					}
				}
				if (slot_art.id_hash == kMarchingDirgeHash && s.has_active_state_hash(kMarchStateHash)) {
					bool march_ready = (get_live_counter_val(s, kMeasureHash) >= 4.0) || ((t - s.state_since) >= 6000);
					if (!march_ready) {
						record_art_miss(s, slot_art, "ai_guard");
						continue;
					}
				}
				// 0.4 AI Guard: hold stack-wiping heals until own_hp_share <= 0.65
				if ((slot_art.id_hash == kWhenTheSeasonComesHash || slot_art.id_hash == kBankTheFurnaceHash)
						&& s.hp > 0.65 * s.hp_max) {
					record_art_miss(s, slot_art, "ai_guard");
					continue;
				}
				// 0.4 AI Guard: cap plant-the-stele once >= 3 Steles active OR own_qi_share < 0.35
				if (slot_art.id_hash == kPlantTheSteleHash) {
					double active_steles = get_live_counter_val(s, kSteleHash) + get_live_counter_val(s, kSteleLongHash);
					if (active_steles >= 3.0 || s.qi < 0.35 * qi_max(s)) {
						record_art_miss(s, slot_art, "ai_guard");
						continue;
					}
				}
			}
			if (slot_art.soul_pct != 0.0) {
				bool per_art_soul = has_mods(s) && m(s, MK_SOUL_LOCKOUT_PER_ART, nullptr) > 0.0;
				int64_t sr_t = per_art_soul ? at_checked(s.art_soul_ready, i) : s.soul_ready;
				if (t < sr_t) {
					record_art_miss(s, slot_art, "soul_locked");
					continue;
				}
			}
			int state_ov_el = -1;
			for (int si = s.n_active_states - 1; si >= 0; si--) {
				int sidx = s.active_states[si];
				if (sidx >= 0) {
					int ov = at_checked(p.states, static_cast<size_t>(sidx)).override_element;
					if (ov >= 0) {
						state_ov_el = ov;
						break;
					}
				}
			}
			ArtDef pay_art_storage;
			const ArtDef *pay_art_ptr = &slot_art;
			if (state_ov_el >= 0 && slot_art.element != state_ov_el) {
				pay_art_storage = slot_art.copy_for_firing();
				pay_art_storage.element = state_ov_el;
				rebuild_art_ctx(pay_art_storage, k);
				pay_art_ptr = &pay_art_storage;
			}
			// Counted hesitation (e.g., Afraid: 1-in-4 delays next art by 0.5 s via R1 delay_timer falloff/resist)
			if (!s.statuses_empty()) {
				int hes_every = 0;
				double hes_delay = 0.0;
				for (int hi = 0; hi < s.n_order; hi++) {
					int hsid = at_checked(s.order, static_cast<size_t>(hi));
					const StatusState &hst = at_checked(s.sts, static_cast<size_t>(hsid));
					if (!hst.present || hst.stacks <= 0.0) {
						continue;
					}
					const StatusDef &hd = at_checked(k.status, static_cast<size_t>(hsid));
					if (hd.hesitate_every > 0 && hd.hesitate_delay > 0.0) {
						hes_every = hd.hesitate_every;
						hes_delay = hd.hesitate_delay;
						break;
					}
				}
				if (hes_every > 0 && pay(s, *pay_art_ptr, true)) {
					s.hesitate_count += 1;
					if (s.hesitate_count >= hes_every) {
						s.hesitate_count = 0;
						if (m(s, MK_DELAY_IMMUNE, nullptr) <= 0.0) {
							size_t dst = 0;
							for (size_t di = 0; di < s.delays.size(); di++) {
								if (t - s.delays[di] < k.delay_window_ms) {
									s.delays[dst++] = s.delays[di];
								}
							}
							s.delays.resize(dst);
							double tr_m = m(s, MK_TIMER_RESIST, nullptr);
							double by = hes_delay * std::pow(k.delay_falloff, static_cast<double>(s.delays.size()))
									* fmax_(0.0, 1.0 - (s.p->timer_resist + tr_m) / 100.0);
							s.delays.push_back(t);
							int64_t delta_ms = ms(by);
							if (delta_ms > 0) {
								at_checked(s.ready, i) = t + delta_ms;
								record_art_miss(s, slot_art, "hesitated");
								continue;
							}
						}
					}
				}
			}
			ArtDef base_art_copy;
			const bool slot_from_live = (s.arts_ptr == &s.live_arts);
			if (slot_from_live) {
				base_art_copy = slot_art;
			}
			const ArtDef &base_art = slot_from_live ? base_art_copy : slot_art;
			if (pay_art_ptr == &slot_art) {
				pay_art_ptr = &base_art;
			}
			const char *pay_fail_reason = nullptr;
			if (!pay(s, *pay_art_ptr, false, log_enabled ? &pay_fail_reason : nullptr)) {
				if (log_enabled) {
					record_art_miss(s, slot_art, pay_fail_reason != nullptr ? pay_fail_reason : "oom");
				}
				continue;
			}
			if (s.nc_idx >= 0) {
				s.next_cost.erase(s.next_cost.begin() + static_cast<std::ptrdiff_t>(s.nc_idx));
				s.nc_idx = -1;
			}
			const bool swapped_in_pay = (at_checked(loadout_gen, static_cast<size_t>(s.idx)) != iter_loadout_gen);
			const uint64_t base_id_hash = base_art.id_hash;
			ArtDef shaped_storage;
			const ArtDef *art_ptr = &base_art;
			if (!base_art.steps.empty() || !base_art.empower.empty()) {
				shaped_storage = shape(s, i, base_art, !swapped_in_pay);
				art_ptr = &shaped_storage;
			}
			const bool swapped_in_shape = (at_checked(loadout_gen, static_cast<size_t>(s.idx)) != iter_loadout_gen);
			int post_ov_el = -1;
			for (int si = s.n_active_states - 1; si >= 0; si--) {
				int sidx = s.active_states[si];
				if (sidx >= 0) {
					int ov = at_checked(p.states, static_cast<size_t>(sidx)).override_element;
					if (ov >= 0) {
						post_ov_el = ov;
						break;
					}
				}
			}
			if (post_ov_el >= 0 && art_ptr->element != post_ov_el) {
				if (art_ptr == &base_art) {
					shaped_storage = base_art.copy_for_firing();
					art_ptr = &shaped_storage;
				}
				shaped_storage.element = post_ov_el;
				rebuild_art_ctx(shaped_storage, k);
			}
			const ArtDef &art = *art_ptr;
			double speed = (m(s, MK_SPEED_LOCKED, nullptr) > 0.0)
					? 1.0
					: fmax_(0.01, speed_base + m(s, MK_ART_SPEED, &art.ctx) / 100.0 + art.node_speed_pct / 100.0);
			for (EffectLimitState &es : s.eff_state) {
				es.firing = 0;
			}
			double cd = fmax_(k.cooldown_min, art.cd / speed) * slow(s);
			if (art.is_talisman && art.talisman_cost_cd_mult != 1.0) {
				cd = cd * art.talisman_cost_cd_mult;
			}
			cd = maybe_snap_cd(s, art, cd);
			if (!swapped_in_shape && i < s.arts().size()) {
				if (i < s.art_half_first_cd.size() && s.art_half_first_cd[i] != 0) {
					s.art_half_first_cd[i] = 0;
				}
				int &ch = at_checked(s.charges, i);
				ch -= 1;
				if (ch > 0) {
					at_checked(s.ready, i) = t + k.cooldown_min_ms;
				} else {
					at_checked(s.ready, i) = t + ms(cd);
					ch = art.charges;
				}
				if (at_checked(s.art_stock, i) > 0) {
					at_checked(s.art_stock, i) -= 1;
				}
				at_checked(s.fired, i) += 1;
				if (!p.feeds.empty()) {
					feed(s, i);
				}
			}
			if (fx) {
				FireLogEntry fl;
				fl.t = t;
				fl.art_id_hash = base_id_hash;
				fl.group_hash = art.group_hash;
				fl.n_tags = std::min(static_cast<int>(art.tags.size()), MAX_CTX_TAGS);
				for (int ti = 0; ti < fl.n_tags; ti++) {
					fl.tags[ti] = art.tags[static_cast<size_t>(ti)];
				}
				s.fire_log.push_back(fl);
				s.fire_log.erase(std::remove_if(s.fire_log.begin(), s.fire_log.end(),
										 [&](const FireLogEntry &row) { return t - row.t > k.fire_log_ms; }),
						s.fire_log.end());
			}
			if (art.soul_pct != 0.0 || art.soul_part != 0.0) {
				int64_t until_sr = t + k.soul_lockout_ms;
				if (!swapped_in_shape && i < s.art_soul_ready.size()) {
					at_checked(s.art_soul_ready, i) = until_sr;
				}
				if (!(has_mods(s) && m(s, MK_SOUL_LOCKOUT_PER_ART, nullptr) > 0.0)) {
					s.soul_ready = until_sr;
				}
			}
			if (art.buff_n != 0.0) {
				add_stacks(s, s, art.element, art.buff_n, art.buff_dur, true);
			}
			if (art.cleanse != 0) {
				cleanse(s, art.cleanse);
			}
			if (art.talisman_cleanse_share > 0.0 || art.talisman_cleanse_curses > 0) {
				talisman_cleanse(s, art);
			}
			if (art.talisman_ward_s > 0.0) {
				int64_t until_w = t + ms(art.talisman_ward_dur);
				size_t dst = 0;
				for (size_t i = 0; i < s.tal_shields.size(); i++) {
					TalShieldState &ts = s.tal_shields[i];
					if (ts.id_hash != art.id_hash && ts.until > t && ts.left > 0.0) {
						if (dst != i) {
							s.tal_shields[dst] = std::move(ts);
						}
						dst++;
					}
				}
				s.tal_shields.resize(dst);
				TalShieldState nts;
				nts.uid = s.next_tal_shield_uid++;
				nts.id = art.id;
				nts.id_hash = art.id_hash;
				nts.left = art.talisman_ward_s;
				nts.until = until_w;
				s.tal_shields.push_back(std::move(nts));
				if (log_enabled) {
					log_row(LK_TAL_WARD, s, nullptr, art.id, { art.talisman_ward_s, static_cast<double>(until_w) });
				}
			}
			if (art.heal != 0.0) {
				double got0 = s.healed;
				heal(s, s.u_att * art.heal * k.health_mult);
				if (s.healed > got0) {
					s.qi = fmin_(qi_use(s), s.qi + s.last_cost);
				}
			}
			if (art.qi_restore != 0.0) {
				s.qi = fmin_(qi_use(s), s.qi + art.qi_restore * qi_max(s));
			}
			if (log_enabled) {
				auto it_tr = art_miss_track[s.idx].find(art.id);
				if (it_tr != art_miss_track[s.idx].end()) {
					it_tr->second.last_reason.clear();
				}
				log_row(LK_ART, s, nullptr, art.id, { s.last_cost, s.hp, s.qi });
			}
			Context ev;
			if (fx) {
				ev = art.ctx;
				ev.slot = static_cast<int>(i);
				ev.cost = s.last_cost;
				ev.hp_paid_share = s.hp_paid / s.hp_max;
			}
			s.has_cur_ev = fx;
			s.cur_ev = ev;
			if (at_checked(loadout_gen, static_cast<size_t>(s.idx)) == iter_loadout_gen && i < s.arts().size()) {
				s.last_art = static_cast<int>(i);
			}
			if (!art.is_common_rolled && (art.c != 0.0 || art.soul_pct != 0.0 || art.soul_part != 0.0 || art.is_movement)) {
				s.t_act = t;
			}
			if (art.is_movement) {
				s.t_move = t;
			}
			if (art.escape != 0.0) {
				int64_t chan = (has_mods(s) && m(s, MK_ESCAPE_INSTANT, nullptr) > 0.0) ? 0 : k.escape_channel_ms;
				s.channel_until = t + chan;
				s.channel_e = art.escape;
			}
			if (!base_art.movements.empty()) {
				int nxt_m = static_cast<int>(get_counter_val(s, base_art.movement_counter_idx,
									base_art.movement_counter_hash))
						+ 1;
				const ArtMovementDef *mv_ptr = nullptr;
				for (const ArtMovementDef &mv : base_art.movements) {
					if (mv.n == nxt_m) {
						mv_ptr = &mv;
						break;
					}
				}
				ev.in_turn = (mv_ptr == nullptr) ? 0.0 : 1.0;
				ev.movement = (mv_ptr == nullptr) ? 0.0 : static_cast<double>(nxt_m);
				s.cur_ev = ev;
				if (mv_ptr != nullptr) {
					if (log_enabled) {
						log_row(LK_MOVEMENT, s, nullptr, art.id, { static_cast<double>(nxt_m) });
					}
					EffectRunner::run(*this, s, mv_ptr->pseudo_effect, mv_ptr->actions, 1.0, ev, false);
				}
			}
			if (!art.id.empty() && o.last_seen_foe_art_id != art.id) {
				o.last_seen_foe_art_id = art.id;
			}
			// 0.3 Rest-as-Charge release onto next damaging/soul/finale [song] art
			bool applied_rest_charge = false;
			if (s.held_rest_charge > 0.0 && art.id_hash != kTheHeldRestHash && k.tag_song != TAG_NONE
					&& std::find(art.tags.begin(), art.tags.end(), k.tag_song) != art.tags.end()
					&& (art.c != 0.0 || art.soul_pct != 0.0 || (art.id_hash == kMarchingDirgeHash && s.state_idx >= 0))) {
				s.held_rest_active_bonus = s.held_rest_charge;
				s.held_rest_charge = 0.0;
				applied_rest_charge = true;
			}
			if (fx) {
				fire_event(s, EV_ART_FIRED, ev);
				if (listens(o, EV_FOE_ART_FIRED)) {
					fire_event(o, EV_FOE_ART_FIRED, ev);
				}
			}
			// Self-echo curse (R26 Possessed): foe's next fired damaging art also hits itself for self_echo_share then consumes it
			double echo_share = 0.0;
			int echo_src_idx = o.idx;
			if ((art.soul_pct != 0.0 || art.c != 0.0) && !s.statuses_empty()) {
				int echo_sids[MAXST];
				int n_echo = 0;
				for (int ei = 0; ei < s.n_order; ei++) {
					int esid = at_checked(s.order, static_cast<size_t>(ei));
					const StatusState &est = at_checked(s.sts, static_cast<size_t>(esid));
					if (!est.present || est.stacks <= 0.0) {
						continue;
					}
					const StatusDef &ed = at_checked(k.status, static_cast<size_t>(esid));
					if (ed.self_echo_share > 0.0) {
						echo_share += ed.self_echo_share * est.stacks * (ed.is_curse ? curse_scale(s, esid) : 1.0);
						echo_src_idx = est.src_idx;
						echo_sids[n_echo++] = esid;
					}
				}
				for (int ei = 0; ei < n_echo; ei++) {
					end_status(s, echo_sids[ei], true);
				}
			}
			if (art.soul_pct != 0.0) {
				soul_hit(s, o, art);
				if (echo_share > 0.0 && !s.window_on) {
					double ds_s = s.p->divine_sense * (1.0 - s.ts_spent);
					double sr_s = soul_res(s, s);
					double rho_s = sr_s >= 0.0 ? 1.0 / (1.0 + sr_s / 100.0) : (1.0 + std::fabs(sr_s) / 100.0);
					if (ds_s > 0.0 && rho_s >= k.rho_min) {
						double pct_s = fmin_(art.soul_pct * echo_share
										* (1.0 + (s.p->x_soul + m(s, MK_X_SOUL, &art.ctx)) / 100.0)
										* std::pow(rho_s, k.soul_beta),
								k.soul_cap);
						double lh_s = pct_s * s.hp_max * (1.0 + dsum(s, D_CHAOS_SOUL_TAKEN));
						double lq_s = pct_s * qi_max(s) * (1.0 + dsum(s, D_CHAOS_SOUL_TAKEN));
						s.hp -= lh_s;
						s.qi = fmax_(0.0, s.qi - lq_s);
						if (lh_s > 0.0) {
							note_dmg(s, 2);
							side(echo_src_idx).dealt += lh_s;
						}
						if (!s.crossed && s.hp <= k.broken_threshold * s.hp_max) {
							Context cev;
							cev.dtype = k.dt_soul;
							cev.kind = CK_TRIGGER;
							check_cross(s, cev);
						}
					}
				}
			} else if (art.c != 0.0) {
				if (art.split.empty()) {
					hit(s, o, art.c, art.dtype, &art, HK_ART, false, nullptr);
				} else {
					for (double sh : art.split) {
						hit(s, o, art.c * sh, art.dtype, &art, HK_ART, false, nullptr);
					}
				}
				if (echo_share > 0.0 && !s.window_on) {
					double total_c = art.c;
					if (!art.split.empty()) {
						double sh_sum = 0.0;
						for (double sh : art.split) {
							sh_sum += sh;
						}
						total_c = art.c * sh_sum;
					}
					int echo_dt = (art.dtype == k.dt_elem && art.element >= 0
										  && at_checked(k.elem_dt, static_cast<size_t>(art.element)) >= 0)
							? at_checked(k.elem_dt, static_cast<size_t>(art.element))
							: art.dtype;
					bool sm = has_mods(s);
					bool phys_e = (echo_dt == k.dt_phys);
					const Context *ectx_p = fx ? &art.ctx : nullptr;
					double u_e = (art.is_talisman && art.talisman_tier >= 0)
							? (at_checked(k.u, static_cast<size_t>(art.talisman_tier))
									  * (art.talisman_tier == s.p->realm ? s.p->stage_mult : 1.0))
							: s.u_att;
					double more_e = 1.0 + bsum(s, B_DMG) + (phys_e ? (bsum(s, B_DMG_PHYS) + dsum(s, D_PHYS_TAKEN)) : 0.0);
					more_e *= 1.0 + (sm ? m(s, MK_DMG_MORE, ectx_p) : 0.0);
					double mm_e = layers_m(s, &art, ectx_p);
					double d_echo = u_e * total_c * echo_share * mm_e * more_e;
					double damp_e = (phys_e ? bsum(s, B_PHYS_DAMPEN) : 0.0)
							+ (sm ? m(s, MK_DAMPEN_TAKEN, ectx_p) : 0.0) / 100.0;
					if (damp_e != 0.0) {
						d_echo /= 1.0 + damp_e;
					}
					hit_id += 1;
					Context echo_ctx;
					echo_ctx.dtype = echo_dt;
					echo_ctx.kind = CK_TRIGGER;
					Side &possessor = side(echo_src_idx);
					double got_e = defend_ctx(possessor, s, d_echo, echo_dt, nullptr, echo_ctx, false, false);
					if (got_e > 0.0) {
						note_dmg(s, layer_of(k, echo_dt));
						possessor.dealt += got_e;
					}
					if (!s.crossed && s.hp <= k.broken_threshold * s.hp_max) {
						check_cross(s, echo_ctx);
					}
				}
			}
			if (applied_rest_charge) {
				s.held_rest_active_bonus = 0.0;
			}
			if (!s.banked.empty() && !(art.is_common_rolled && art.cd <= 2.5 + 1e-9 && s.has_non_rolled_payoff)) {
				EffectRunner::spend_banked(*this, s, EV_ART_FIRED, ev);
			}
			s.has_cur_ev = false;
			if (at_checked(loadout_gen, static_cast<size_t>(s.idx)) != iter_loadout_gen) {
				break;
			}
		}
		while (t >= s.basic_ready) {
			if (!(stopped || held)) {
				hit(s, o, 1.0 + p.basic_coef_add + m(s, MK_BASIC_COEF, nullptr), k.dt_phys, nullptr, HK_BASIC, false,
						nullptr);
			}
			s.basic_ready += ms(basic_cd(s) * slow(s));
		}
		double cp_mult = fmax_(0.0, 1.0 + m(s, MK_COMPANION_POWER, nullptr) / 100.0);
		double cs = fmax_(0.01, 1.0 + m(s, MK_COMPANION_SPEED, nullptr) / 100.0);
		if (!s.summons.empty()) {
			std::vector<uint64_t> sm_ids;
			sm_ids.reserve(s.summons.size());
			for (const SummonState &sm : s.summons) {
				sm_ids.push_back(sm.id);
			}
			for (uint64_t sm_id : sm_ids) {
				auto find_sm = [&]() -> int {
					for (size_t si = 0; si < s.summons.size(); si++) {
						if (s.summons[si].id == sm_id) {
							return static_cast<int>(si);
						}
					}
					return -1;
				};
				int si = find_sm();
				if (si < 0) {
					continue;
				}
				while (t >= s.summons[static_cast<size_t>(si)].next_ms
						&& s.summons[static_cast<size_t>(si)].next_ms < s.summons[static_cast<size_t>(si)].until_ms) {
					if (s.down) {
						break;
					}
					double sm_c = s.summons[static_cast<size_t>(si)].c;
					int sm_dt = s.summons[static_cast<size_t>(si)].dtype;
					double base_cd = s.summons[static_cast<size_t>(si)].base_cd;
					double c_sm = fmax_(0.0, sm_c * cp_mult);
					hit(s, o, c_sm, sm_dt, nullptr, HK_COMPANION, false, nullptr, false, nullptr);
					si = find_sm();
					if (si < 0) {
						break;
					}
					s.summons[static_cast<size_t>(si)].next_ms += ms(fmax_(k.cooldown_min, base_cd / cs));
				}
				si = find_sm();
				if (si >= 0 && t >= s.summons[static_cast<size_t>(si)].until_ms) {
					s.summons.erase(s.summons.begin() + static_cast<std::ptrdiff_t>(si));
				}
			}
		}
		for (size_t j = 0; j < p.companions.size(); j++) {
			const CompanionDef &comp = at_checked(p.companions, j);
			while (t >= at_checked(s.comp_ready, j)) {
				if (s.down) {
					break;
				}
				double c_comp = fmax_(0.0, comp.c * cp_mult);
				hit(s, o, c_comp, comp.dtype, nullptr, HK_COMPANION, false, &comp.comp_id, false, &comp.tags);
				double ccd = comp.cd / cs;
				at_checked(s.comp_ready, j) += ms(fmax_(k.cooldown_min, ccd));
			}
		}
		if (p.phu_bao.present && s.pb_armed && s.pb_uses_left > 0 && s.pb_windup_until < 0 && !s.down) {
			try_start_pb(s, o);
		}
	}

	// ------------------------------------------------------------ shape & step_health (Slice 4; fight.gd:1346-1387)
	// Multi-step art progression and empower overrides applied right after pay().
	ArtDef shape(Side &s, size_t slot_idx, const ArtDef &base_art_in, bool allow_step_write = true) {
		ArtDef base_art_copy;
		const ArtDef &base_art = (s.arts_ptr == &s.live_arts) ? (base_art_copy = base_art_in) : base_art_in;
		const uint32_t orig_loadout_gen = at_checked(loadout_gen, static_cast<size_t>(s.idx));
		ArtDef fired = base_art.copy_for_firing();
		if (!base_art.steps.empty()) {
			int nxt = (allow_step_write && slot_idx < s.step.size()) ? (at_checked(s.step, slot_idx) + 1) : 1;
			if (nxt <= static_cast<int>(base_art.steps.size())
					&& EffectRunner::holds(*this, s, base_art.steps[static_cast<size_t>(nxt - 1)].conds, nullptr)
					&& step_health(s, base_art, base_art.steps[static_cast<size_t>(nxt - 1)], false)) {
				const ArtStepDef &sd = base_art.steps[static_cast<size_t>(nxt - 1)];
				step_health(s, base_art, sd, true);
				fired = *sd.art;
				if (!sd.pay.empty()) {
					Context pev;
					pev.art_id_hash = base_art.id_hash;
					EffectRunner::run(*this, s, sd.pay_effect, sd.pay, 1.0, pev, false);
				}
				if (allow_step_write && at_checked(loadout_gen, static_cast<size_t>(s.idx)) == orig_loadout_gen
						&& slot_idx < s.step.size()) {
					at_checked(s.step, slot_idx) = (nxt < static_cast<int>(base_art.steps.size())) ? nxt : 0;
				}
				if (log_enabled) {
					log_row(LK_STEP, s, nullptr, base_art.id, { static_cast<double>(nxt) });
				}
				if (track_telemetry) {
					s.engine_counts["step_unlocked|" + base_art.id + "|" + std::to_string(nxt)] += 1;
				}
				if (listens(s, EV_STEP_UNLOCKED)) {
					Context sev;
					sev.art_id_hash = base_art.id_hash;
					sev.step = static_cast<double>(nxt);
					fire_event(s, EV_STEP_UNLOCKED, sev);
				}
			} else {
				if (allow_step_write && at_checked(loadout_gen, static_cast<size_t>(s.idx)) == orig_loadout_gen
						&& slot_idx < s.step.size()) {
					at_checked(s.step, slot_idx) = 0;
				}
			}
		}
		for (const ArtEmpowerDef &em : base_art.empower) {
			if (EffectRunner::holds(*this, s, em.conds, nullptr)) {
				if (!em.pay.empty()) {
					Context pev;
					pev.art_id_hash = base_art.id_hash;
					EffectRunner::run(*this, s, em.pay_effect, em.pay, 1.0, pev, false);
				}
				apply_override(fired, em.ov, k);
				if (log_enabled) {
					log_row(LK_EMPOWER, s, nullptr, base_art.id, {});
				}
				if (track_telemetry) {
					s.engine_counts["empowered|" + base_art.id] += 1;
				}
				if (listens(s, EV_EMPOWERED)) {
					Context eev;
					eev.art_id_hash = base_art.id_hash;
					fire_event(s, EV_EMPOWERED, eev);
				}
			}
		}
		return fired;
	}

	// A step's own health cost (fight.gd:1376-1387): accumulates into s.hp_paid on top of pay().
	bool step_health(Side &s, const ArtDef &art, const ArtStepDef &sd, bool do_pay) {
		if (sd.hp_cost == 0.0) {
			return true;
		}
		double need = sd.hp_cost * s.hp_max * (1.0 - fmin_(1.0, m(s, MK_HP_COST_RED, &art.ctx)));
		double from_shield = (m(s, MK_SHIELD_PAYS, nullptr) > 0.0) ? fmin_(s.body_bar, need) : 0.0;
		if (s.hp - (need - from_shield) < k.pay_keep_health) {
			return false;
		}
		if (do_pay) {
			s.body_bar -= from_shield;
			s.hp -= (need - from_shield);
			s.hp_paid += need;
		}
		return true;
	}

	// ------------------------------------------------------------ pay
	bool pay(Side &s, const ArtDef &art, bool dry_run = false, const char **fail_reason = nullptr) {
		const Profile &p = *s.p;
		if (!dry_run) {
			s.hp_paid = 0.0;
		}
		double hb_n = st(s, k.sid_heavy);
		double hb_up = hb_n > 0.0 ? fmin_(k.curse_cost_raise_max, hb_n * k.heavy_cost_up * curse_scale(s, k.sid_heavy)) : 0.0;
		double cost_up = (1.0 + dsum(s, D_COST_UP)) * (1.0 + hb_up);
		double cost = art.cost * k.cost_scale * (1.0 - fmin_(k.cost_red_cap, p.cost_red + m(s, MK_COST_RED, &art.ctx)))
				* cost_up * s.qi_base * (1.0 + art.node_cost_pct / 100.0);
		int nc_match = -1;
		for (size_t j = 0; j < s.next_cost.size(); j++) {
			if (EffectRunner::matches(k, s.next_cost[j].filt, &art.ctx)) {
				nc_match = static_cast<int>(j);
				break;
			}
		}
		if (!dry_run) {
			s.nc_idx = nc_match;
		}
		if (nc_match >= 0) {
			cost *= at_checked(s.next_cost, static_cast<size_t>(nc_match)).mult;
		}
		if (art.pool == POOL_TAM_MA) {
			double need = cost / qi_max(s) * 100.0;
			if (s.tam_ma < need) {
				if (fail_reason != nullptr) {
					*fail_reason = "pool_empty";
				}
				return false;
			}
			if (!dry_run) {
				s.tam_ma -= need;
				s.last_cost = 0.0;
			}
			return true;
		}
		if (art.pool == POOL_THAN_THUC) {
			double share = cost / qi_max(s);
			double ds = p.divine_sense * (1.0 - s.ts_spent);
			if (ds <= share * p.divine_sense) {
				if (fail_reason != nullptr) {
					*fail_reason = "pool_empty";
				}
				return false;
			}
			if (!dry_run) {
				s.ts_spent += share;
				s.last_cost = 0.0;
			}
			return true;
		}
		double hp_red = 1.0 - fmin_(1.0, m(s, MK_HP_COST_RED, &art.ctx));
		bool shield_pays = m(s, MK_SHIELD_PAYS, nullptr) > 0.0;
		if (art.hp_cost != 0.0 && s.hp - art.hp_cost * hp_red * s.hp_max < k.pay_keep_health && !shield_pays) {
			if (fail_reason != nullptr) {
				*fail_reason = "low_hp";
			}
			return false;
		}
		double qi_part = cost * (1.0 - p.hp_pay);
		double hp_part = cost * p.hp_pay * (s.hp_max / s.qi_base);
		double x_hp = m(s, MK_ART_COST_HP, &art.ctx);
		if (x_hp > 0.0) {
			double shifted = qi_part - qi_part / (1.0 + x_hp / 100.0);
			qi_part -= shifted;
			hp_part += shifted;
		}
		bool blood = s.qi + 1e-6 < qi_part && m(s, MK_BLOOD_CAST, nullptr) > 0.0;
		if (blood) {
			hp_part += qi_part - fmax_(0.0, s.qi);
			qi_part = fmax_(0.0, s.qi);
		}
		if (s.qi + 1e-6 < qi_part) {
			if (fail_reason != nullptr) {
				*fail_reason = "oom";
			}
			return false;
		}
		// Per-pulse qi spend cap curse (e.g., Sealed Qi: 0.08 of qi_max per pulse)
		if (qi_part > 0.0 && !s.statuses_empty()) {
			double cap_share = -1.0;
			for (int ci = 0; ci < s.n_order; ci++) {
				int csid = at_checked(s.order, static_cast<size_t>(ci));
				const StatusState &cst = at_checked(s.sts, static_cast<size_t>(csid));
				if (!cst.present || cst.stacks <= 0.0) {
					continue;
				}
				double cs = at_checked(k.status, static_cast<size_t>(csid)).qi_spend_cap_pulse;
				if (cs > 0.0) {
					cap_share = (cap_share < 0.0) ? cs : fmin_(cap_share, cs);
				}
			}
			if (cap_share > 0.0 && s.qi_spent_pulse + qi_part > cap_share * qi_max(s) + 1e-9) {
				if (fail_reason != nullptr) {
					*fail_reason = "sealed_qi";
				}
				return false;
			}
		}
		double hp_total = (hp_part + art.hp_cost * s.hp_max) * hp_red;
		double from_shield = shield_pays ? fmin_(s.body_bar, hp_total) : 0.0;
		double hp_net = hp_total - from_shield;
		if (hp_net > 0.0 && s.hp - s.deferred_hp_cost - hp_net < k.pay_keep_health && !blood) {
			if (fail_reason != nullptr) {
				*fail_reason = "low_hp";
			}
			return false;
		}
		if (dry_run) {
			return true;
		}
		s.qi -= qi_part;
		s.qi_spent_pulse += qi_part;
		s.body_bar -= from_shield;
		if (hp_net > 0.0 && has_mods(s) && may_mod(s, MK_COST_OVER_PULSE)
				&& m(s, MK_COST_OVER_PULSE, &art.ctx) > 0.0) {
			s.deferred_hp_cost += hp_net;
			if (blood) {
				s.deferred_hp_blood = true;
			}
		} else {
			s.hp -= hp_net;
		}
		s.hp_paid = hp_total;
		Side &foe = foe_of(s);
		if (listens(foe, EV_FOE_COST_EXTRA) && qi_part > 0.0 && k.el_ice >= 0) {
			double ice = 0.0;
			double ice_cu = at_checked(k.debuff_tab, static_cast<size_t>(k.el_ice))[D_COST_UP];
			for (const StackBatch &x : s.debuffs) {
				if (x.el == k.el_ice) {
					ice += ice_cu * x.n * x.power;
				}
			}
			if (ice > 0.0) {
				Context fev;
				fev.amount = qi_part * ice / (1.0 + dsum(s, D_COST_UP));
				fire_event(foe, EV_FOE_COST_EXTRA, fev);
			}
		}
		s.spent += qi_part;
		s.last_cost = qi_part;
		return true;
	}

	// ------------------------------------------------------------ defence path wrappers
	ExtraWardHits extra_wards(Side &dfn, int dtype, int64_t hit_id_arg, bool is_companion = false) {
		return fc::extra_wards(dfn, dtype, hit_id_arg, is_companion, [this](Side &s) { return qi_max(s); });
	}

	double defend_ctx(Side &att, Side &dfn, double amount, int dtype, const ArtDef *art, Context &ctx, bool is_tick,
			bool is_companion, HitDefendTelemetry *tel = nullptr) {
		// 0.3 Rest-as-Charge: +35% damage reduction while in voluntary held_rest silence
		if (is_in_held_rest(dfn)) {
			amount *= 0.65;
		}
#ifdef FC_PROBE_ENABLED
		if (record_replay) {
			double wl_before = 0.0;
			for (const ShieldState &w : dfn.wshields) {
				wl_before += w.left;
			}
			double hp_before = dfn.hp;
			double body_before = dfn.body_bar;
			double qi_before = dfn.qi;
			double out = fc::defend(*this, att, dfn, amount, dtype, art, ctx, is_tick, is_companion, tel);
			double wl_after = 0.0;
			for (const ShieldState &w : dfn.wshields) {
				wl_after += w.left;
			}
			ReplayLogEntry rec;
			rec.kind = RLK_DEFEND;
			rec.t_ms = t;
			rec.side_idx = dfn.idx;
			rec.from_idx = att.idx;
			rec.ev_name = "defend";
			rec.art_id = art != nullptr ? art->id : (is_tick ? "tick" : "basic");
			rec.has_art_id = true;
			rec.dtype = (dtype >= 0 && static_cast<size_t>(dtype) < k.dt_names.size())
					? k.dt_names[static_cast<size_t>(dtype)]
					: std::string();
			rec.has_dtype = true;
			rec.raw = amount;
			rec.ward_sh = wl_before - wl_after;
			rec.body_taken = body_before - dfn.body_bar;
			rec.hp_taken = hp_before - dfn.hp;
			rec.drain = fmax_(0.0, qi_before - dfn.qi);
			replay_log.push_back(std::move(rec));
			return out;
		}
#endif
		return fc::defend(*this, att, dfn, amount, dtype, art, ctx, is_tick, is_companion, tel);
	}

	double defend(Side &att, Side &dfn, double amount, int dtype, const ArtDef *art, bool is_tick, bool is_companion,
			bool pass_shields = false, bool *out_stopped = nullptr) {
		Context ctx;
		ctx.dtype = dtype;
		ctx.pass_shields = pass_shields;
		double dealt = defend_ctx(att, dfn, amount, dtype, art, ctx, is_tick, is_companion);
		if (out_stopped != nullptr) {
			*out_stopped = ctx.stopped;
		}
		return dealt;
	}

	// ------------------------------------------------------------ hit, tick, soul_hit
	double hit(Side &att, Side &dfn, double c, int dtype, const ArtDef *art, int kind, bool trig = false,
			const std::string *comp_id = nullptr, bool pass_shields = false,
			const std::vector<int32_t> *ctags = nullptr) {
		if (dfn.window_on) {
			return 0.0;
		}
		Context ctx;
		if (fx) {
			if (art != nullptr) {
				ctx = art->ctx;
				ctx.dtype = dtype;
			} else {
				ctx.dtype = dtype;
				ctx.element = 0;
				ctx.has_element = true;
				ctx.kind = hit_kind_to_ctx_kind(kind);
				ctx.add_tag(hit_kind_tag(kind));
				if (ctags != nullptr) {
					for (int32_t tid : *ctags) {
						ctx.add_tag(tid);
					}
				}
				ctx.art_id_hash = (comp_id != nullptr && !comp_id->empty())
						? fnv1a_64(*comp_id)
						: fnv1a_64(hit_kind_cstr(kind));
			}
		}
		if (pass_shields) {
			ctx.pass_shields = true;
		}
		const Context *ctx_p = fx ? &ctx : nullptr;
		bool am = has_mods(att);
		bool dm = has_mods(dfn);

		// Avoid (Combat R6): untargetable and decoys absorb incoming non-tick/non-soul hits within avoid_budget.
		if (!trig && dtype != k.dt_soul && dm && may_mod(dfn, MK_UNTARGETABLE)
				&& m(dfn, MK_UNTARGETABLE, nullptr) > 0.0 && dfn.avoided < k.avoid_budget) {
			dfn.avoided += 1;
			if (log_enabled) {
				const char *hk = hit_kind_cstr(kind);
				std::string id = art != nullptr ? art->id
						: ((comp_id != nullptr && !comp_id->empty()) ? *comp_id : std::string(hk));
				log_row(LK_EVADE, dfn, "untargetable", id, {});
			}
			return 0.0;
		}
		if (!trig && kind != HK_COMPANION && dfn.decoys > 0 && dfn.avoided < k.avoid_budget) {
			dfn.decoys -= 1;
			dfn.avoided += 1;
			if (log_enabled) {
				const char *hk = hit_kind_cstr(kind);
				std::string id = art != nullptr ? art->id
						: ((comp_id != nullptr && !comp_id->empty()) ? *comp_id : std::string(hk));
				log_row(LK_EVADE, dfn, "decoy", id, {});
			}
			if (listens(dfn, EV_DECOY_STRUCK)) {
				Context dev;
				dev.kind = hit_kind_to_ctx_kind(kind);
				dev.art_id_hash = (art != nullptr)
						? art->id_hash
						: ((comp_id != nullptr && !comp_id->empty()) ? fnv1a_64(*comp_id)
																	 : fnv1a_64(hit_kind_cstr(kind)));
				fire_event(dfn, EV_DECOY_STRUCK, dev);
			}
			return 0.0;
		}

		double u_hit = (art != nullptr && art->is_talisman && art->talisman_tier >= 0)
				? (at_checked(k.u, static_cast<size_t>(art->talisman_tier))
						  * (art->talisman_tier == att.p->realm ? att.p->stage_mult : 1.0))
				: att.u_att;

		// Returning Wave: the first hit taken does no harm and strikes the attacker at full damage, once a fight
		if (!trig && !dfn.reflected && dm && m(dfn, MK_REFLECT_FIRST, nullptr) > 0.0) {
			dfn.reflected = true;
			double back = layers_m(att, art, ctx_p);
			double d0 = u_hit * c * back * supp(att, dfn, m(att, MK_PIERCE, nullptr) / 100.0);
			Context rctx = ctx;
			if (!fx) {
				rctx.dtype = dtype;
			}
			rctx.kind = CK_TRIGGER;
			double got_r = defend_ctx(dfn, att, d0, dtype, nullptr, rctx, false, false);
			dfn.dealt += got_r;
			if (log_enabled) {
				log_row(LK_REFLECT, dfn, nullptr, "", { d0, got_r, att.hp, att.qi });
			}
			return 0.0;
		}

		// Evade, then crit: both rolls are drawn whenever they apply.
		// Off Guard / Hooked: evade counts as 0, with NO RNG draw!
		if (!has_off_guard(dfn) && static_cast<double>(rng.randf()) < evade_chance(att, dfn)) {
			dfn.t_act = t;
			dfn.t_move = t;
			if (log_enabled) {
				const char *hk = hit_kind_cstr(kind);
				std::string id = art != nullptr ? art->id
						: ((comp_id != nullptr && !comp_id->empty()) ? *comp_id : std::string(hk));
				log_row(LK_EVADE, dfn, "evade", id, {});
			}
			if (fx) {
				fire_event(dfn, EV_EVADED, ctx);
				fire_event(att, EV_WAS_EVADED, ctx);
			}
			return 0.0;
		}
		if (kind != HK_COMPANION) {
			end_own_hit_statuses(att);
		}
		dfn.last_hit_t = t;
		double wake_cut = 0.0;
		if (!dfn.statuses_empty()) {
			if (k.sid_sleep >= 0 && st(dfn, k.sid_sleep) > 0.0) {
				wake_cut = at_checked(k.status, static_cast<size_t>(k.sid_sleep)).wake_cut;
				end_status(dfn, k.sid_sleep, true);
			}
			if (k.sid_charmed >= 0) {
				const StatusState &ch_s = at_checked(dfn.sts, static_cast<size_t>(k.sid_charmed));
				if (ch_s.present && ch_s.src_idx == att.idx && kind != HK_COMPANION) {
					end_status(dfn, k.sid_charmed, true);
				}
			}
		}
		bool is_crit = false;
		bool trig_crit_ok = trig && am && may_mod(att, MK_TRIGGER_CAN_CRIT)
				&& m(att, MK_TRIGGER_CAN_CRIT, ctx_p) > 0.0;
		if (kind != HK_COMPANION && (!trig || trig_crit_ok)) {
			double ch = crit_chance(att, dfn, ctx_p);
			if (am && m(att, MK_COUNTED_CRIT, nullptr) > 0.0) {
				att.crit_meter += static_cast<int64_t>(std::floor(fmax_(0.0, ch) * 1000.0 + 0.5));
				if (att.crit_meter >= 1000) {
					att.crit_meter -= 1000;
					is_crit = true;
				}
			} else {
				is_crit = static_cast<double>(rng.randf()) < ch;
			}
			if (am && m(att, MK_SURE_CRIT, ctx_p) > 0.0) {
				is_crit = true;
			}
		}
		if (fx) {
			ctx.is_crit = is_crit;
		}
		double crit = is_crit
				? (att.p->crit_mult + (am ? m(att, MK_CRIT_MULT, ctx_p) : 0.0) / 100.0 + dsum(dfn, D_CRITDMG_TAKEN))
				: 1.0;
		bool phys = dtype == k.dt_phys;
		double more = 1.0 + bsum(att, B_DMG) + (phys ? (bsum(att, B_DMG_PHYS) + dsum(dfn, D_PHYS_TAKEN)) : 0.0);
		more *= 1.0 + (am ? m(att, MK_DMG_MORE, ctx_p) : 0.0);
		// Sprint 3 (C13 Spiritual Aid): scale player arts by fraction of companion_power.
		if (kind != HK_COMPANION && am && may_mod(att, MK_COMPANION_TO_PLAYER_PCT)) {
			double share = fmax_(0.0, m(att, MK_COMPANION_TO_PLAYER_PCT, ctx_p));
			if (share > 0.0) {
				double cp = fmax_(0.0, m(att, MK_COMPANION_POWER, nullptr)) / 100.0;
				if (cp > 0.0) {
					more *= 1.0 + share * cp;
				}
			}
		}
		if (att.held_rest_active_bonus != 0.0) {
			more *= 1.0 + att.held_rest_active_bonus;
		}
		double mm = layers_m(att, art, ctx_p);
		double d = u_hit * c * mm * crit * more * supp(att, dfn, (am ? m(att, MK_PIERCE, nullptr) : 0.0) / 100.0);
		if (wake_cut != 0.0) {
			d *= 1.0 - wake_cut;
		}
		if (art != nullptr && k.el_water >= 0 && art->element == k.el_water && k.sid_drunk >= 0) {
			const StatusDef &dk_def = at_checked(k.status, static_cast<size_t>(k.sid_drunk));
			if (st(dfn, k.sid_drunk) >= dk_def.water_taken_at) {
				d *= 1.0 + dk_def.water_taken * curse_scale(dfn, k.sid_drunk);
			}
		}
		if (!(am && may_mod(att, MK_IGNORE_DAMPEN) && m(att, MK_IGNORE_DAMPEN, ctx_p) > 0.0)) {
			double damp = (phys ? bsum(dfn, B_PHYS_DAMPEN) : 0.0) + (dm ? m(dfn, MK_DAMPEN_TAKEN, ctx_p) : 0.0) / 100.0;
			if (damp != 0.0) {
				d /= 1.0 + damp;
			}
		}
		// R6 companion_sink: when defender has an active companion or summon and avoid budget remains, divert share of d.
		if (!trig && dtype != k.dt_soul && dm && may_mod(dfn, MK_COMPANION_SINK) && dfn.avoided < k.avoid_budget
				&& (!dfn.p->companions.empty() || !dfn.summons.empty())) {
			double sink = fmin_(1.0, fmax_(0.0, m(dfn, MK_COMPANION_SINK, ctx_p)));
			if (sink > 0.0) {
				dfn.avoided += 1;
				d *= (1.0 - sink);
			}
		}
		double d_in = d;
		double soul_d = 0.0;
		if (art != nullptr && art->soul_part != 0.0) {
			soul_d = d * art->soul_part;
			d -= soul_d;
			double x_s = att.p->x_soul + (am ? m(att, MK_X_SOUL, ctx_p) : 0.0);
			if (x_s != 0.0) {
				soul_d *= fmax_(0.0, 1.0 + x_s / 100.0);
			}
		}
		hit_id += 1;
		bool is_comp = kind == HK_COMPANION;
		double conv_share = (art != nullptr) ? art->convert_share : 0.0;
		int conv_to = (art != nullptr) ? art->convert_to : -1;
		double clr = (am && may_mod(att, MK_CONVERT_LEAST_RESISTED))
				? fmin_(1.0, fmax_(0.0, m(att, MK_CONVERT_LEAST_RESISTED, ctx_p)))
				: 0.0;
		if (conv_share != 0.0 && conv_to == DT_LEAST_RESISTED) {
			conv_to = least_resisted_dtype(dfn);
		}
		HitDefendTelemetry hit_tel;
		HitDefendTelemetry *tel_p = log_enabled ? &hit_tel : nullptr;
		double dealt = 0.0;
		if (clr > 0.0 && conv_share == 0.0) {
			int lr_dt = least_resisted_dtype(dfn);
			double cd_part = d * clr;
			if (d - cd_part > 1e-12) {
				dealt += defend_ctx(att, dfn, d - cd_part, dtype, art, ctx, false, is_comp, tel_p);
			}
			Context ctx2 = fx ? ctx : Context{};
			if (fx) {
				ctx2.dtype = lr_dt;
			}
			if (pass_shields) {
				ctx2.pass_shields = true;
			}
			dealt += defend_ctx(att, dfn, cd_part, lr_dt, art, ctx2, false, is_comp, tel_p);
		} else if (conv_share != 0.0) {
			double cd_part = d * conv_share;
			double main_part = d - cd_part;
			if (clr > 0.0) {
				int lr_dt = least_resisted_dtype(dfn);
				if (main_part >= cd_part) {
					double shifted = main_part * clr;
					if (main_part - shifted > 1e-12) {
						dealt += defend_ctx(att, dfn, main_part - shifted, dtype, art, ctx, false, is_comp, tel_p);
					}
					Context ctx2 = fx ? ctx : Context{};
					if (fx) {
						ctx2.dtype = conv_to;
					}
					if (pass_shields) {
						ctx2.pass_shields = true;
					}
					dealt += defend_ctx(att, dfn, cd_part, conv_to, art, ctx2, false, is_comp, tel_p);
					Context ctx3 = fx ? ctx : Context{};
					if (fx) {
						ctx3.dtype = lr_dt;
					}
					if (pass_shields) {
						ctx3.pass_shields = true;
					}
					dealt += defend_ctx(att, dfn, shifted, lr_dt, art, ctx3, false, is_comp, tel_p);
				} else {
					double shifted = cd_part * clr;
					dealt += defend_ctx(att, dfn, main_part, dtype, art, ctx, false, is_comp, tel_p);
					if (cd_part - shifted > 1e-12) {
						Context ctx2 = fx ? ctx : Context{};
						if (fx) {
							ctx2.dtype = conv_to;
						}
						if (pass_shields) {
							ctx2.pass_shields = true;
						}
						dealt += defend_ctx(att, dfn, cd_part - shifted, conv_to, art, ctx2, false, is_comp, tel_p);
					}
					Context ctx3 = fx ? ctx : Context{};
					if (fx) {
						ctx3.dtype = lr_dt;
					}
					if (pass_shields) {
						ctx3.pass_shields = true;
					}
					dealt += defend_ctx(att, dfn, shifted, lr_dt, art, ctx3, false, is_comp, tel_p);
				}
			} else {
				if (main_part > 1e-12 || conv_share < 1.0 - 1e-12) {
					dealt = defend_ctx(att, dfn, main_part, dtype, art, ctx, false, is_comp, tel_p);
				}
				Context ctx2 = fx ? ctx : Context{};
				if (fx) {
					ctx2.dtype = conv_to;
				}
				if (pass_shields) {
					ctx2.pass_shields = true;
				}
				dealt += defend_ctx(att, dfn, cd_part, conv_to, art, ctx2, false, is_comp, tel_p);
			}
		} else {
			dealt = defend_ctx(att, dfn, d, dtype, art, ctx, false, is_comp, tel_p);
		}
		// Sprint 3 (C16 Untaught Root Surge): grant extra elemental damage of untaught variant root on physical hits.
		if (att.p->untaught_variant_elem >= 0 && dtype == k.dt_phys && kind != HK_COMPANION && am
				&& may_mod(att, MK_UNTAUGHT_VARIANT_EXTRA)) {
			double ex_sh = fmax_(0.0, m(att, MK_UNTAUGHT_VARIANT_EXTRA, ctx_p));
			if (ex_sh > 0.0) {
				int ex_dt = at_checked(k.elem_dt, static_cast<size_t>(att.p->untaught_variant_elem));
				if (ex_dt >= 0) {
					Context ex_ctx = fx ? ctx : Context{};
					if (fx) {
						ex_ctx.dtype = ex_dt;
						ex_ctx.element = att.p->untaught_variant_elem;
						ex_ctx.has_element = true;
					}
					if (pass_shields) {
						ex_ctx.pass_shields = true;
					}
					dealt += defend_ctx(att, dfn, d * ex_sh, ex_dt, art, ex_ctx, false, is_comp, tel_p);
				}
			}
		}
		if (soul_d != 0.0) {
			double sr = soul_res(att, dfn);
			double sd = sr >= 0.0 ? soul_d / (1.0 + sr / 100.0) : soul_d * (1.0 + std::fabs(sr) / 100.0);
			sd *= 1.0 + dsum(dfn, D_CHAOS_SOUL_TAKEN);
			if (sd > 0.0) {
				att.dealt_soul = true;
				dfn.soul_bar_share = fmax_(0.0, dfn.soul_bar_share - sd / dfn.hp_max);
			}
			double bsoak_soul = fc::apply_body_soul_soak(*this, dfn, sd, &ctx);
			if (log_enabled) {
				hit_tel.body_sh += bsoak_soul;
			}
			dfn.hp -= sd;
			dealt += sd;
		}
		if (dtype == k.dt_soul && dealt > 0.0) {
			att.dealt_soul = true;
			dfn.soul_bar_share = fmax_(0.0, dfn.soul_bar_share - dealt / dfn.hp_max);
		}
		// R26 sweep_wards: on landed hit, deal sweep_share * d_in to every active ward shield on defender.
		if (am && d_in > 0.0 && may_mod(att, MK_SWEEP_WARDS)) {
			double sw = fmin_(1.0, fmax_(0.0, m(att, MK_SWEEP_WARDS, ctx_p)));
			if (sw > 0.0) {
				double sw_amt = sw * d_in;
				bool nw_sw = false;
				if (dm && may_mod(dfn, MK_SHIELD_NO_WEAR)) {
					Context nw_ctx = ctx;
					int eff_sw_dt = (dtype == k.dt_elem && art != nullptr)
							? at_checked(k.elem_dt, static_cast<size_t>(art->element))
							: dtype;
					nw_ctx.dtype = (eff_sw_dt >= 0) ? eff_sw_dt : dtype;
					nw_sw = m(dfn, MK_SHIELD_NO_WEAR, &nw_ctx) > 0.0;
				}
				if (!nw_sw) {
					for (ShieldState &w : dfn.wshields) {
						if (w.left <= 0.0) {
							continue;
						}
						double take = fmin_(sw_amt, w.left);
						w.left -= take;
						w.quiet_since = t;
						if (w.left <= 1e-9) {
							w.left = 0.0;
							if (listens(dfn, EV_SHIELD_BROKEN)) {
								Context sev;
								fire_event(dfn, EV_SHIELD_BROKEN, sev);
							}
						}
					}
					if (!dfn.tal_shields.empty()) {
						size_t dst = 0;
						int broken_count = 0;
						for (size_t i = 0; i < dfn.tal_shields.size(); i++) {
							TalShieldState &ts = dfn.tal_shields[i];
							if (ts.until <= t || ts.left <= 0.0) {
								continue;
							}
							double take = fmin_(sw_amt, ts.left);
							ts.left -= take;
							if (ts.left <= 1e-9) {
								ts.left = 0.0;
								broken_count++;
							}
							if (ts.left > 0.0) {
								if (dst != i) {
									dfn.tal_shields[dst] = std::move(ts);
								}
								dst++;
							}
						}
						dfn.tal_shields.resize(dst);
						if (broken_count > 0 && listens(dfn, EV_SHIELD_BROKEN)) {
							for (int bi = 0; bi < broken_count; bi++) {
								Context sev;
								sev.talisman_ward = 1.0;
								fire_event(dfn, EV_SHIELD_BROKEN, sev);
							}
						}
					}
					if (dfn.sward > 0.0 && !(dm && m(dfn, MK_WARD_FIXED, nullptr) > 0.0)) {
						double take = fmin_(sw_amt, dfn.sward);
						dfn.sward -= take;
						if (dfn.sward <= 1e-9) {
							dfn.sward = 0.0;
							if (listens(dfn, EV_SHIELD_BROKEN)) {
								Context sev;
								sev.stance_ward = 1.0;
								fire_event(dfn, EV_SHIELD_BROKEN, sev);
							}
						}
					}
				}
			}
		}
		// R28 max_hit_hp_share: clamp single-hit health loss to share * dfn.hp_max.
		if (dealt > 0.0 && dm && may_mod(dfn, MK_MAX_HIT_HP_SHARE)) {
			double max_sh = m(dfn, MK_MAX_HIT_HP_SHARE, nullptr);
			if (max_sh > 0.0) {
				double cap_hp = fmin_(1.0, max_sh) * dfn.hp_max;
				if (dealt > cap_hp) {
					dfn.hp += (dealt - cap_hp);
					dealt = cap_hp;
				}
			}
		}
		// Sprint 3 (C14 Blood-Debt Petrification): deflect share of direct hit damage into a 4.0s stagger DoT pool.
		if (dealt > 0.0 && dm && may_mod(dfn, MK_DAMAGE_STAGGER_PCT)) {
			double stag_sh = fmin_(0.75, fmax_(0.0, m(dfn, MK_DAMAGE_STAGGER_PCT, ctx_p)));
			if (stag_sh > 0.0) {
				double stag = dealt * stag_sh;
				dfn.hp += stag;
				dealt -= stag;
				double quarter = stag * 0.25;
				dfn.stagger_buckets[0] += quarter;
				dfn.stagger_buckets[1] += quarter;
				dfn.stagger_buckets[2] += quarter;
				dfn.stagger_buckets[3] += quarter;
				dfn.stagger_pool += stag;
			}
		}
		if (dealt > 0.0) {
			note_dmg(dfn, (dtype == k.dt_soul || (soul_d > 0.0 && dealt <= soul_d + 1e-9)) ? 2 : layer_of(k, dtype));
		}
		att.dealt += dealt;
		if (trig) {
			att.trig_dmg += dealt;
		} else {
			att.direct_dmg += dealt;
		}
		bool is_tal = (art != nullptr && art->is_talisman);
		double on_hit = (is_comp || is_tal || (am && m(att, MK_NO_GAIN_ON_HIT, nullptr) > 0.0))
				? 0.0
				: att.p->gain_on_hit + (am ? m(att, MK_GAIN_ON_HIT, nullptr) : 0.0) / 100.0;
		double lqi = is_tal ? 0.0 : (att.p->leech_qi + (am ? m(att, MK_LEECH_QI, nullptr) : 0.0) / 100.0) * dealt;
		double gain = on_hit * qi_max(att) + lqi;
		att.qi = fmin_(qi_use(att), att.qi + gain);
		double lh = att.p->leech_hp + (am ? m(att, MK_LEECH_HP, nullptr) : 0.0) / 100.0;
		if (lh != 0.0) {
			heal(att, lh * dealt, "leech", false);
		}
		if (log_enabled) {
			const char *hk = hit_kind_cstr(kind);
			std::string id = art != nullptr ? art->id
					: ((comp_id != nullptr && !comp_id->empty()) ? *comp_id : std::string(hk));
			log_row(LK_HIT, att, hk, id,
					{ d_in, dealt, dfn.hp, dfn.qi, att.hp, att.qi, is_crit ? 1.0 : 0.0, hit_tel.ward_sh,
							hit_tel.body_sh, hit_tel.ward_drain });
		}
		if (art != nullptr && art->debuff_n != 0.0) {
			int32_t mark = art->has_talisman_tag ? k.tag_talisman : TAG_NONE;
			add_stacks(att, dfn, art->element, art->debuff_n, art->debuff_dur, false, mark);
		}
		if (art != nullptr) {
			for (const StatusSpec &spec : art->statuses) {
				apply_status(att, dfn, spec);
			}
		}
		if (!dfn.crossed && dfn.hp <= k.broken_threshold * dfn.hp_max) {
			Context cev = fx ? ctx : Context{};
			if (fx) {
				cev.amount = dealt;
				cev.is_crit = is_crit;
				cev.cost = (kind == HK_ART && !trig) ? att.last_cost : 0.0;
			}
			check_cross(dfn, cev);
		}
		if (fx && (!trig || depth < k.trig_depth)) {
			Context ev = ctx;
			ev.amount = dealt;
			ev.is_crit = is_crit;
			ev.cost = (kind == HK_ART && !trig) ? att.last_cost : 0.0;
			bool foe_on_hit_blocked = dm && may_mod(dfn, MK_IMMUNE_FOE_ON_HIT)
					&& m(dfn, MK_IMMUNE_FOE_ON_HIT, nullptr) > 0.0;
			if (!foe_on_hit_blocked) {
				fire_event(att, EV_HIT_LANDED, ev);
			}
			if (is_crit) {
				if (!is_tal) {
					double qc = m(att, MK_QI_ON_CRIT, &ctx) / 100.0;
					if (qc != 0.0) {
						att.qi = fmin_(qi_use(att), att.qi + qc * qi_max(att));
					}
				}
				if (!foe_on_hit_blocked) {
					fire_event(att, EV_CRIT, ev);
				}
			}
			fire_event(dfn, EV_WAS_HIT, ev);
			if (ev.stopped) {
				fire_event(dfn, EV_HIT_STOPPED, ev);
			}
			if ((kind == HK_ART || kind == HK_BASIC) && !att.banked.empty()) {
				EffectRunner::spend_banked(*this, att, EV_HIT_LANDED, ev);
			}
		}
		return dealt;
	}

	double tick(Side &src, Side &s, double amount, int dtype, const std::string &sid, int el_idx = -2) {
		if (el_idx == -2) {
			el_idx = -1;
			for (int e = 0; e < k.nel; e++) {
				if (k.el_names[static_cast<size_t>(e)] == sid) {
					el_idx = e;
					break;
				}
			}
		}
		hit_id += 1;
		// R24 tick_evade (Phong Eye of Calm): percentage points 0..100 of evade_chance applied to ticks (0 RNG draws when inactive).
		if (has_mods(s) && may_mod(s, MK_TICK_EVADE) && !has_off_guard(s)) {
			double te = m(s, MK_TICK_EVADE, nullptr);
			if (te > 0.0) {
				double ev_p = evade_chance(src, s) * fmin_(1.0, te / 100.0);
				if (ev_p > 0.0 && static_cast<double>(rng.randf()) < ev_p) {
					s.t_act = t;
					s.t_move = t;
					if (fx) {
						Context tev;
						tev.dtype = dtype;
						tev.status_hash = fnv1a_64(sid);
						tev.element = el_idx >= 0 ? el_idx : 0;
						tev.has_element = true;
						tev.kind = CK_TICK;
						fire_event(s, EV_EVADED, tev);
						fire_event(src, EV_WAS_EVADED, tev);
					}
					return 0.0;
				}
			}
		}
		double dealt = 0.0;
		double tc = 0.0;
		if (has_mods(s) && may_mod(s, MK_TICK_TO_HEAL)) {
			Context tctx;
			tctx.element = el_idx >= 0 ? el_idx : 0;
			tctx.has_element = true;
			tctx.status_hash = fnv1a_64(sid);
			tctx.dtype = dtype;
			tc = m(s, MK_TICK_TO_HEAL, &tctx);
		}
		if (tc > 0.0) {
			heal(s, amount * fmin_(1.0, tc / 100.0), "tick", false);
		} else {
			Context tick_ctx;
			tick_ctx.dtype = dtype;
			tick_ctx.status_hash = fnv1a_64(sid);
			tick_ctx.element = el_idx >= 0 ? el_idx : 0;
			tick_ctx.has_element = true;
			tick_ctx.kind = CK_TICK;
			dealt = defend_ctx(src, s, amount, dtype, nullptr, tick_ctx, true, false);
		}
		if (dealt > 0.0) {
			note_dmg(s, layer_of(k, dtype));
		}
		src.dealt += dealt;
		// R37 Demon Body: leech_hp and leech_qi apply on tick damage dealt
		if (dealt > 0.0 && has_mods(src) && may_mod(src, MK_LEECH_ON_TICKS)
				&& m(src, MK_LEECH_ON_TICKS, nullptr) > 0.0) {
			double lqi_t = (src.p->leech_qi + m(src, MK_LEECH_QI, nullptr) / 100.0) * dealt;
			if (lqi_t != 0.0) {
				src.qi = fmin_(qi_use(src), src.qi + lqi_t);
			}
			double lh_t = src.p->leech_hp + m(src, MK_LEECH_HP, nullptr) / 100.0;
			if (lh_t != 0.0) {
				heal(src, lh_t * dealt, "leech", false);
			}
		}
		if (log_enabled) {
			log_row(LK_TICK, src, nullptr, sid, { amount, dealt, s.hp, s.qi });
		}
		if (listens(src, EV_TICK_DEALT)) {
			Context tev;
			tev.amount = dealt;
			tev.status_hash = fnv1a_64(sid);
			tev.element = el_idx >= 0 ? el_idx : 0;
			tev.has_element = true;
			tev.dtype = dtype;
			fire_event(src, EV_TICK_DEALT, tev);
		}
		if (listens(s, EV_TICK_TAKEN)) {
			Context tev;
			tev.amount = dealt;
			tev.status_hash = fnv1a_64(sid);
			tev.element = el_idx >= 0 ? el_idx : 0;
			tev.has_element = true;
			tev.dtype = dtype;
			fire_event(s, EV_TICK_TAKEN, tev);
		}
		if (!s.crossed && s.hp <= k.broken_threshold * s.hp_max) {
			Context cev;
			cev.status_hash = fnv1a_64(sid);
			cev.kind = CK_TICK;
			check_cross(s, cev);
		}
		return dealt;
	}

	double soul_hit(Side &att, Side &dfn, const ArtDef &art) {
		if (dfn.window_on) {
			return 0.0;
		}
		double ds_att = att.p->divine_sense * (1.0 - att.ts_spent);
		double ds_def = dfn.p->divine_sense * (1.0 - dfn.ts_spent);
		double sr = soul_res(att, dfn);
		double rho = sr >= 0.0 ? ds_att / (ds_def * (1.0 + sr / 100.0))
							   : ds_att * (1.0 + std::fabs(sr) / 100.0) / ds_def;
		if (rho < k.rho_min) {
			return 0.0;
		}
		double pct = fmin_(art.soul_pct * (1.0 + att.held_rest_active_bonus)
						* (1.0 + (att.p->x_soul + m(att, MK_X_SOUL, &art.ctx)) / 100.0)
						* std::pow(rho, k.soul_beta) * supp(att, dfn, m(att, MK_PIERCE, nullptr) / 100.0),
				k.soul_cap);
		double lh = pct * dfn.hp_max;
		double lq = pct * qi_max(dfn);
		if (!dfn.soul_charges.empty()) {
			std::vector<int64_t> live;
			for (int64_t u : dfn.soul_charges) {
				if (u > t) {
					live.push_back(u);
				}
			}
			std::sort(live.begin(), live.end());
			if (!live.empty()) {
				live.erase(live.begin());
				dfn.soul_charges = std::move(live);
				Context rctx;
				rctx.dtype = k.dt_cold;
				rctx.kind = CK_TRIGGER;
				double got_s = defend_ctx(dfn, att, lh, k.dt_cold, nullptr, rctx, false, false);
				dfn.dealt += got_s;
				if (listens(dfn, EV_SOUL_TAKEN)) {
					Context stev;
					stev.amount = lh;
					stev.art_id_hash = art.id_hash;
					for (int32_t tid : art.tags) {
						stev.add_tag(tid);
					}
					stev.reflected = 1.0;
					fire_event(dfn, EV_SOUL_TAKEN, stev);
				}
				return 0.0;
			}
			dfn.soul_charges = std::move(live);
		}
		double cs_mult = 1.0 + dsum(dfn, D_CHAOS_SOUL_TAKEN);
		lh *= cs_mult;
		lq *= cs_mult;
		if (pct * cs_mult > 0.0) {
			att.dealt_soul = true;
			dfn.soul_bar_share = fmax_(0.0, dfn.soul_bar_share - pct * cs_mult);
		}
		fc::apply_body_soul_soak(*this, dfn, lh, &art.ctx);
		if (lh > 0.0 && has_mods(dfn) && may_mod(dfn, MK_MAX_HIT_HP_SHARE)) {
			double max_sh = m(dfn, MK_MAX_HIT_HP_SHARE, nullptr);
			if (max_sh > 0.0) {
				double cap_hp = fmin_(1.0, max_sh) * dfn.hp_max;
				if (lh > cap_hp) {
					lh = cap_hp;
				}
			}
		}
		dfn.hp -= lh;
		dfn.qi = fmax_(0.0, dfn.qi - lq);
		if (lh > 0.0) {
			end_own_hit_statuses(att);
			note_dmg(dfn, 2);
		}
		att.dealt += lh;
		att.direct_dmg += lh;
		if (!dfn.crossed && (dfn.hp <= k.broken_threshold * dfn.hp_max || dfn.soul_bar_share <= k.broken_threshold)) {
			Context cev = art.ctx;
			cev.amount = lh;
			cev.dtype = k.dt_soul;
			cev.kind = CK_ART;
			check_cross(dfn, cev);
		}
		if (log_enabled) {
			log_row(LK_SOUL, att, nullptr, art.id, { lh, lq, dfn.hp, dfn.qi });
		}
		if (listens(att, EV_SOUL_HIT)) {
			Context sev = art.ctx;
			sev.amount = lh;
			sev.qi = lq;
			sev.dtype = k.dt_soul;
			sev.kind = CK_ART;
			fire_event(att, EV_SOUL_HIT, sev);
		}
		if (listens(dfn, EV_SOUL_TAKEN)) {
			Context stev;
			stev.amount = lh;
			stev.art_id_hash = art.id_hash;
			for (int32_t tid : art.tags) {
				stev.add_tag(tid);
			}
			stev.reflected = 0.0;
			fire_event(dfn, EV_SOUL_TAKEN, stev);
		}
		return lh;
	}

	// ------------------------------------------------------------ stacks (Option A: d8c2871ea, fight.gd:1893-1979)
	void add_stacks(Side &src, Side &target, int el, double n, double dur, bool is_buff, int32_t mark = TAG_NONE,
			bool is_companion = false) {
		if (n == 0.0) {
			return;
		}
		int ki = is_buff ? 0 : 1;
		if (!is_companion && has_mods(src) && may_mod(src, MK_STACK_GRANT)) {
			Context sctx;
			sctx.element = el;
			sctx.has_element = true;
			sctx.kind = is_buff ? CK_BUFF : CK_DEBUFF;
			n += static_cast<double>(static_cast<int64_t>(m(src, MK_STACK_GRANT, &sctx)));
		}
		if (dur >= 0.0 && src.p->stack_dur_has) {
			dur = dur * (1.0 + at_checked(src.p->stack_dur_pct[ki], static_cast<size_t>(el)) / 100.0);
		}
		if (dur >= 0.0 && has_mods(src) && may_mod(src, MK_STACK_DUR)) {
			Context sctx;
			sctx.element = el;
			sctx.has_element = true;
			sctx.kind = is_buff ? CK_BUFF : CK_DEBUFF;
			dur = dur * fmax_(0.0, 1.0 + m(src, MK_STACK_DUR, &sctx) / 100.0);
		}
		int64_t until = dur < 0.0 ? -1 : t + ms(fmax_(k.min_batch, dur));
		StackBatch batch;
		batch.id = target.next_batch_id++;
		batch.el = el;
		batch.n = n;
		batch.until = until;
		batch.src_idx = src.idx;
		batch.length = until == -1 ? -1 : until - t;
		batch.mark = mark;
		batch.last_grow_ms = t;
		batch.fading = false;
		const Profile *pp = is_buff ? target.p : src.p;
		batch.power = at_checked(pp->stack_power[ki], static_cast<size_t>(el));

		if (is_buff) {
			if (!merge_last(target, batch, false)) {
				target.buffs.push_back(batch);
				touch_buffs(target);
			}
			if (log_enabled) {
				log_row(LK_STACKS, src, nullptr, at_checked(k.el_names, static_cast<size_t>(el)),
						{ n, static_cast<double>(until), 1.0 }, target.label);
			}
			if (listens(target, EV_BUFF_GAINED)) {
				Context bev;
				bev.element = el;
				bev.has_element = true;
				bev.stacks = n;
				fire_event(target, EV_BUFF_GAINED, bev);
			}
		} else {
			if (!merge_last(target, batch, true)) {
				target.debuffs.push_back(batch);
				touch_debuffs(target);
			}
			if (log_enabled) {
				log_row(LK_STACKS, src, nullptr, at_checked(k.el_names, static_cast<size_t>(el)),
						{ n, static_cast<double>(until), 0.0 }, target.label);
			}
			if (listens(src, EV_STATUS_APPLIED)) {
				Context sev;
				sev.element = el;
				sev.has_element = true;
				sev.stacks = n;
				fire_event(src, EV_STATUS_APPLIED, sev);
			}
		}
	}

	bool merge_last(Side &target, const StackBatch &x, bool is_debuff) {
		std::vector<StackBatch> &lst = is_debuff ? target.debuffs : target.buffs;
		if (lst.empty()) {
			return false;
		}
		StackBatch &y = lst.back();
		if (y.el != x.el || y.src_idx != x.src_idx || y.until != x.until || y.length != x.length || y.power != x.power) {
			return false;
		}
		if (!(y.n > 0.0 && x.n > 0.0)) {
			return false;
		}
		if (is_debuff) {
			if (y.mark != x.mark || std::floor(y.n) != y.n || std::floor(x.n) != x.n || target.p->cleanse_share != 0.0
					|| target.has_talisman_cleanse) {
				return false;
			}
			Side &src = side(x.src_idx);
			if (has_mods(src) && may_mod(src, MK_BATCH_GROW)) {
				return false;
			}
			Side *sides[2] = { &src, &target };
			for (Side *sd : sides) {
				if (sd->p->has_batch_ended_listener) {
					return false;
				}
				const ProtectRule &pr = at_checked(sd->protect, static_cast<size_t>(x.el));
				if (pr.active && pr.swap_buff) {
					return false;
				}
			}
			y.n += x.n;
			touch_debuffs(target);
		} else {
			if (target.p->has_buff_batch_ended_listener
					|| (has_mods(target) && (may_mod(target, MK_BATCH_DECAY_FLAT) || may_mod(target, MK_BATCH_DECAY_SHARE)))) {
				return false;
			}
			y.n += x.n;
			touch_buffs(target);
		}
		return true;
	}

	// ------------------------------------------------------------ statuses, cleanse, wards
	bool apply_status(Side &src, Side &target, const StatusSpec &spec, bool reflected = false) {
		int sid = spec.sid;
		if (sid == k.sid_internal_injury) {
			StatusState &ii = at_checked(target.sts, static_cast<size_t>(sid));
			if (!ii.present) {
				ii = StatusState();
				ii.present = true;
				ii.uid = target.next_status_uid++;
				ii.stacks = 1.0;
				ii.src_idx = src.idx;
				ii.until = -1;
				at_checked(target.order, static_cast<size_t>(target.n_order++)) = sid;
			}
			ii.every = spec.has_every ? spec.every : k.injury_every;
			return true;
		}
		const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
		bool is_curse = d.is_curse;
		Context sctx = build_status_ctx(d, &spec);
		const Context *sctx_p = &sctx;
		const bool self_applied = (&src == &target);
		if (!self_applied && has_mods(target) && may_mod(target, MK_STATUS_IMMUNE)) {
			if (m(target, MK_STATUS_IMMUNE, sctx_p) > 0.0) {
				return false;
			}
		}
		if (t < at_checked(target.lockouts, static_cast<size_t>(sid))) {
			return false;
		}
		if (d.stacking_none && st(target, sid) > 0.0) {
			return false;
		}
		if (!reflected) {
			double chance = spec.chance;
			if (chance <= 0.0) {
				return false;
			}
			if (has_mods(src) && may_mod(src, MK_STATUS_CHANCE)) {
				chance = fmax_(0.0, chance + m(src, MK_STATUS_CHANCE, sctx_p) / 100.0);
				if (chance <= 0.0) {
					return false;
				}
			}
			// 0.3 Self-debuff resist bypass: caster's own status_resist_pct never resists self-applied statuses
			double resist = self_applied ? 0.0 : (m(target, MK_STATUS_RESIST, sctx_p) / 100.0);
			if (!(chance >= 1.0 && resist <= 0.0)) {
				if (static_cast<double>(rng.randf())
						>= fmin_(k.status_chance_max, fmax_(k.status_chance_min, chance * (1.0 - resist)))) {
					return false;
				}
			}
		}
		if (is_curse && !at_checked(target.sts, static_cast<size_t>(sid)).present) {
			int live = 0;
			for (int i = 0; i < target.n_order; i++) {
				int other_sid = at_checked(target.order, static_cast<size_t>(i));
				if (at_checked(k.status, static_cast<size_t>(other_sid)).is_curse) {
					live++;
				}
			}
			if (live >= k.curse_slots) {
				return false;
			}
		}
		// Curse reflect (A Fair Copy): reflects incoming foe curse back onto caster with reflected=true (no chance draw, no bounce).
		if (is_curse && !reflected && &src != &target && !target.curse_charges.empty()) {
			size_t dst = 0;
			for (size_t i = 0; i < target.curse_charges.size(); i++) {
				if (target.curse_charges[i] > t) {
					target.curse_charges[dst++] = target.curse_charges[i];
				}
			}
			target.curse_charges.resize(dst);
			if (!target.curse_charges.empty()) {
				std::sort(target.curse_charges.begin(), target.curse_charges.end());
				target.curse_charges.erase(target.curse_charges.begin());
				apply_status(target, src, spec, true);
				return false;
			}
		}
		bool has_dur = spec.dur_mode == 2 || (spec.dur_mode == 0 && d.has_dur);
		double dur = spec.dur_mode == 2 ? spec.dur : ((spec.dur_mode == 0 && d.has_dur) ? d.dur : 0.0);
		if (has_dur) {
			dur = dur * (1.0 + m(src, MK_STATUS_DUR, sctx_p) / 100.0);
		}
		if (has_dur && is_curse) {
			dur = fmax_(1.0, fmin_(k.curse_duration_max, dur));
		}
		if (has_dur && d.falloff) {
			size_t dst = 0;
			for (size_t i = 0; i < target.delays.size(); i++) {
				if (t - target.delays[i] < k.delay_window_ms) {
					target.delays[dst++] = target.delays[i];
				}
			}
			target.delays.resize(dst);
			dur = dur * std::pow(k.delay_falloff, static_cast<double>(target.delays.size()));
			target.delays.push_back(t);
		}
		if (has_dur && d.timer_resisted) {
			dur = fmax_(1.0, dur * (1.0 - (target.p->timer_resist + m(target, MK_TIMER_RESIST, nullptr)) / 100.0));
		}
		bool has_cap = spec.cap_mode == 2 || (spec.cap_mode == 0 && d.has_cap);
		double cap = spec.cap_mode == 2 ? spec.cap : ((spec.cap_mode == 0 && d.has_cap) ? d.cap : 0.0);
		bool do_dur_stack = (spec.has_dur_stack && spec.dur_stack)
				|| (has_mods(src) && may_mod(src, MK_STATUS_DUR_STACK) && m(src, MK_STATUS_DUR_STACK, sctx_p) > 0.0);
		StatusState &stt = at_checked(target.sts, static_cast<size_t>(sid));
		bool was_present = stt.present;
		int64_t prev_until = stt.until;
		if (!stt.present) {
			stt = StatusState();
			stt.present = true;
			stt.uid = target.next_status_uid++;
			stt.applied_ms = t;
			stt.seq = target.status_seq++;
			at_checked(target.order, static_cast<size_t>(target.n_order++)) = sid;
		}
		stt.src_idx = src.idx;
		if (is_curse && has_mods(src) && m(src, MK_CURSE_FAST, sctx_p) >= 1.0) {
			stt.fast = true;
		}
		if (spec.has_cleanse_resist) {
			double cr = fmin_(1.0, fmax_(0.0, spec.cleanse_resist));
			if (cr > stt.cleanse_resist) {
				stt.cleanse_resist = cr;
			}
		}
		auto calc_until = [&](bool existed, int64_t old_until) -> int64_t {
			if (!has_dur) {
				return -1;
			}
			int64_t add_ms = ms(dur);
			if (do_dur_stack && existed && old_until > t) {
				int64_t nu = old_until + add_ms;
				if (is_curse) {
					int64_t cap_u = t + ms(k.curse_duration_max);
					if (nu > cap_u) {
						nu = cap_u;
					}
				}
				return nu;
			}
			return t + add_ms;
		};
		auto sync_dtype_summary = [&]() {
			double n_tot = stt.base_stacks;
			int64_t last_u = (stt.base_stacks > 0.0 && stt.base_until >= 0) ? stt.base_until : 0;
			bool open_u = (stt.base_stacks > 0.0 && stt.base_until < 0);
			for (const StatusState::DtypeEntry &de : stt.by_dtype) {
				n_tot += de.stacks;
				if (de.until < 0) {
					open_u = true;
				} else {
					last_u = std::max(last_u, de.until);
				}
			}
			stt.stacks = n_tot;
			stt.until = open_u ? -1 : last_u;
		};
		if (d.stack_timers) {
			StatusState::StackTimer bt;
			bt.stacks = spec.stacks;
			bt.until = !has_dur ? -1 : t + ms(dur);
			bt.id = target.next_status_timer_id++;
			stt.each.push_back(bt);
			double n_s = 0.0;
			int64_t last_s = 0;
			bool open_s = false;
			for (const StatusState::StackTimer &b : stt.each) {
				n_s += b.stacks;
				if (b.until < 0) {
					open_s = true;
				} else {
					last_s = std::max(last_s, b.until);
				}
			}
			stt.stacks = n_s;
			stt.until = open_s ? -1 : last_s;
		} else if (spec.dtype >= 0) {
			if (was_present && stt.by_dtype.empty() && stt.stacks > 0.0) {
				stt.base_stacks = stt.stacks;
				stt.base_until = prev_until;
			}
			StatusState::DtypeEntry *found = nullptr;
			for (StatusState::DtypeEntry &de : stt.by_dtype) {
				if (de.dtype == spec.dtype) {
					found = &de;
					break;
				}
			}
			if (found == nullptr) {
				StatusState::DtypeEntry nde;
				nde.dtype = spec.dtype;
				nde.stacks = !has_cap ? spec.stacks : fmin_(cap, spec.stacks);
				nde.until = calc_until(false, -1);
				nde.src_idx = src.idx;
				stt.by_dtype.push_back(nde);
			} else {
				found->stacks = !has_cap ? (found->stacks + spec.stacks) : fmin_(cap, found->stacks + spec.stacks);
				found->until = calc_until(true, found->until);
				found->src_idx = src.idx;
			}
			sync_dtype_summary();
		} else if (!stt.by_dtype.empty()) {
			bool base_existed = (stt.base_stacks > 0.0);
			stt.base_stacks = !has_cap ? (stt.base_stacks + spec.stacks) : fmin_(cap, stt.base_stacks + spec.stacks);
			stt.base_until = calc_until(base_existed, stt.base_until);
			sync_dtype_summary();
		} else {
			stt.stacks = !has_cap ? stt.stacks + spec.stacks : fmin_(cap, stt.stacks + spec.stacks);
			if (spec.has_tag) {
				stt.has_tag = true;
				stt.tag = spec.tag;
			}
			if ((sid == k.sid_silence || sid == k.sid_charmed || sid == k.sid_sleep) && target.pb_windup_until >= 0) {
				check_pb_interrupt(target);
			}
			if (has_dur && d.clock_stop) {
				stt.clock = stop_clock(target, ms(dur));
			}
			stt.until = calc_until(was_present, prev_until);
		}
		if (spec.has_layer) {
			stt.layer = spec.layer;
		}
		if (spec.has_tag) {
			stt.has_tag = true;
			stt.tag = spec.tag;
		}
		if (spec.has_crossing) {
			stt.crossing = spec.crossing;
		}
		if (spec.has_no_lockout) {
			stt.no_lockout = spec.no_lockout;
		}
		if ((sid == k.sid_silence || sid == k.sid_charmed || sid == k.sid_sleep) && target.pb_windup_until >= 0) {
			check_pb_interrupt(target);
		}
		if (log_enabled) {
			log_row(LK_STATUS, src, nullptr, d.name, { stt.stacks, static_cast<double>(stt.until) }, target.label);
		}
		if (listens(src, EV_STATUS_APPLIED)) {
			Context sev;
			sev.status_hash = d.name_hash;
			sev.stacks = spec.stacks;
			fire_event(src, EV_STATUS_APPLIED, sev);
		}
		return true;
	}

	double cleanse(Side &s, int n, int el = -1) {
		double removed = 0.0;
		double left = static_cast<double>(n);
		sort_by_until(s.debuffs);
		size_t i = 0;
		while (left > 0.0 && i < s.debuffs.size()) {
			StackBatch &x = at_checked(s.debuffs, i);
			if (el >= 0 && x.el != el) {
				i += 1;
				continue;
			}
			if (held_fast(x)) {
				i += 1;
				continue;
			}
			Side &owner = side(x.src_idx);
			const ProtectRule &guard = at_checked(owner.protect, static_cast<size_t>(x.el));
			if (guard.active) {
				int64_t started = (x.until != -1 && x.length != -1) ? (x.until - x.length) : -1;
				if (!guard.has_for_first || started == -1 || (t - started < ms(guard.for_first))) {
					if (guard.swap_buff) {
						double lose = fmin_(left, EffectRunner::count_buffs(owner, x.el));
						std::vector<size_t> mine;
						for (size_t bi = 0; bi < owner.buffs.size(); bi++) {
							if (owner.buffs[bi].el == x.el) {
								mine.push_back(bi);
							}
						}
						std::stable_sort(mine.begin(), mine.end(), [&](size_t ia, size_t ib) {
							return sort_key(owner.buffs[ia]) < sort_key(owner.buffs[ib]);
						});
						for (size_t bi : mine) {
							StackBatch &y = owner.buffs[bi];
							double ky = fmin_(lose, y.n);
							y.n -= ky;
							lose -= ky;
						}
						owner.buffs.erase(std::remove_if(owner.buffs.begin(), owner.buffs.end(),
												  [](const StackBatch &y) { return y.n <= 0.0; }),
								owner.buffs.end());
						touch_buffs(owner);
					}
					i += 1;
					continue;
				}
			}
			double take = fmin_(left, x.n);
			x.n -= take;
			left -= take;
			removed += take;
			if (x.n <= 0.0) {
				s.debuffs.erase(s.debuffs.begin() + static_cast<std::ptrdiff_t>(i));
			} else {
				i += 1;
			}
		}
		touch_debuffs(s);
		if (log_enabled && removed != 0.0) {
			log_row(LK_CLEANSE, s, nullptr, "", { removed });
		}
		if (removed != 0.0) {
			Side &foe = foe_of(s);
			if (listens(foe, EV_CLEANSED)) {
				Context cev;
				cev.amount = removed;
				fire_event(foe, EV_CLEANSED, cev);
			}
		}
		return removed;
	}

	void cast_wards(Side &s) {
		for (WardState &xw : s.xwards) {
			const WardDef &w = *xw.def;
			if (w.model != WM_CAST) {
				continue;
			}
			if (xw.up && t >= xw.until) {
				xw.up = false;
				if (xw.bar_id >= 0) {
					for (size_t i = 0; i < s.wshields.size(); i++) {
						if (s.wshields[i].bar_id == xw.bar_id) {
							s.wshields.erase(s.wshields.begin() + static_cast<std::ptrdiff_t>(i));
							break;
						}
					}
				}
				xw.bar_id = -1;
			}
			if (!xw.up && t >= xw.ready) {
				double cost = w.cost * s.qi_base;
				if (s.qi + 1e-9 < cost) {
					continue;
				}
				s.qi -= cost;
				s.spent += cost;
				double scale_w = fmax_(0.0, 1.0 + m(s, MK_CAST_WARD_DUR, nullptr) / 100.0);
				int64_t dur_ms = w.up < w.cooldown ? std::min(ms(w.cooldown) - 1, ms(w.up * scale_w)) : ms(w.up * scale_w);
				xw.up = true;
				xw.until = t + std::max<int64_t>(0, dur_ms);
				xw.ready = t + ms(w.cooldown);
				if (w.shield != 0.0) {
					ShieldState bar;
					bar.def.size = w.shield;
					bar.def.standing = false;
					bar.left = w.shield * s.qi_base;
					bar.quiet_since = t;
					bar.bar_id = s.next_bar_id++;
					xw.bar_id = bar.bar_id;
					s.wshields.push_back(bar);
					if (log_enabled) {
						log_row(LK_EFFECT, s, nullptr,
								"ward_raise:sh:" + std::to_string(bar.bar_id),
								{ bar.left, static_cast<double>(xw.until), static_cast<double>(bar.bar_id), bar.left, 1.0 });
					}
				}
			}
		}
	}

	// ------------------------------------------------------------ M1 Talismans & Phu Bao (story-004; fight.gd:2220-2564)
	bool debuff_cleanse_locked(const StackBatch &x) {
		if (held_fast(x)) {
			return true;
		}
		Side &owner = side(x.src_idx);
		const ProtectRule &guard = at_checked(owner.protect, static_cast<size_t>(x.el));
		if (guard.active) {
			int64_t started = (x.until != -1 && x.length != -1) ? (x.until - x.length) : -1;
			if (!guard.has_for_first || started == -1 || (t - started < ms(guard.for_first))) {
				return true;
			}
		}
		return false;
	}

	int cleansable_count(Side &s) {
		int cnt = 0;
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			if (sid == k.sid_internal_injury) {
				continue;
			}
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0 || stt.fast || status_cleanse_resist(s, sid) >= 1.0 - 1e-9) {
				continue;
			}
			const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
			if (d.is_curse) {
				cnt += 1;
			} else if (d.is_tick && stt.stacks >= 1.0 - 1e-9) {
				cnt += 1;
			}
		}
		for (const StackBatch &x : s.debuffs) {
			if (x.n >= 1.0 - 1e-9 && !debuff_cleanse_locked(x)) {
				cnt += 1;
			}
		}
		return cnt;
	}

	double talisman_cleanse(Side &s, const ArtDef &art) {
		int tier = art.talisman_tier >= 0 ? art.talisman_tier : s.p->realm;
		double share = art.talisman_cleanse_share;
		int curses_n = art.talisman_cleanse_curses;
		double total_removed = 0.0;
		// 1. Oldest-first cleansable curse removal
		if (curses_n > 0) {
			struct CurseCand {
				int64_t applied_ms;
				int64_t seq;
				int sid;
			};
			std::vector<CurseCand> cands;
			cands.reserve(static_cast<size_t>(s.n_order));
			for (int i = 0; i < s.n_order; i++) {
				int sid = at_checked(s.order, static_cast<size_t>(i));
				if (sid == k.sid_internal_injury) {
					continue;
				}
				const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
				if (!stt.present || stt.stacks <= 0.0 || stt.fast) {
					continue;
				}
				if (at_checked(k.status, static_cast<size_t>(sid)).is_curse) {
					cands.push_back(CurseCand{ stt.applied_ms, stt.seq, sid });
				}
			}
			std::sort(cands.begin(), cands.end(), [&](const CurseCand &p1, const CurseCand &p2) {
				if (p1.applied_ms != p2.applied_ms) {
					return p1.applied_ms < p2.applied_ms;
				}
				if (p1.seq != p2.seq) {
					return p1.seq < p2.seq;
				}
				return at_checked(k.status, static_cast<size_t>(p1.sid)).name
						< at_checked(k.status, static_cast<size_t>(p2.sid)).name;
			});
			int limit_c = std::min(curses_n, static_cast<int>(cands.size()));
			for (int ci = 0; ci < limit_c; ci++) {
				int sid_c = cands[static_cast<size_t>(ci)].sid;
				const StatusState &stt_c = at_checked(s.sts, static_cast<size_t>(sid_c));
				int r_src = (stt_c.src_idx >= 0 && stt_c.src_idx <= 1) ? side(stt_c.src_idx).p->realm : 0;
				int gap = std::min(std::max(0, r_src - tier), k.max_supp_gap());
				double cr_c = status_cleanse_resist(s, sid_c);
				double sp = (1.0 - at_checked(k.supp, static_cast<size_t>(gap))) * (1.0 - cr_c);
				if (sp > 1e-9 && (sp >= 1.0 - 1e-9 || static_cast<double>(rng.randf()) < sp)) {
					end_status(s, sid_c, true);
					total_removed += 1.0;
				}
			}
		}
		// 2. Per-batch debuff & tick stack stripping in sorted (effect_id, applied_ms, batch_index) order
		if (share > 0.0) {
			struct StripEnt {
				const std::string *name;
				int64_t started;
				size_t batch_idx;
				int kind_e; // 0: debuff batch, 1: tick status
				int sid;
			};
			std::vector<StripEnt> entries;
			entries.reserve(s.debuffs.size() + static_cast<size_t>(s.n_order));
			for (size_t idx = 0; idx < s.debuffs.size(); idx++) {
				const StackBatch &x = s.debuffs[idx];
				if (x.n < 1.0 - 1e-9 || debuff_cleanse_locked(x)) {
					continue;
				}
				int64_t started = (x.until != -1 && x.length != -1) ? (x.until - x.length) : 0;
				entries.push_back(StripEnt{ &at_checked(k.el_names, static_cast<size_t>(x.el)), started, idx, 0, -1 });
			}
			for (int i = 0; i < s.n_order; i++) {
				int sid = at_checked(s.order, static_cast<size_t>(i));
				if (sid == k.sid_internal_injury) {
					continue;
				}
				const StatusState &stt2 = at_checked(s.sts, static_cast<size_t>(sid));
				if (!stt2.present || stt2.stacks < 1.0 - 1e-9 || stt2.fast) {
					continue;
				}
				const StatusDef &d2 = at_checked(k.status, static_cast<size_t>(sid));
				if (d2.is_tick) {
					entries.push_back(StripEnt{ &d2.name, stt2.applied_ms, 0, 1, sid });
				}
			}
			std::sort(entries.begin(), entries.end(), [](const StripEnt &p1, const StripEnt &p2) {
				if (*p1.name != *p2.name) {
					return *p1.name < *p2.name;
				}
				if (p1.started != p2.started) {
					return p1.started < p2.started;
				}
				return p1.batch_idx < p2.batch_idx;
			});
			for (const StripEnt &ent : entries) {
				if (ent.kind_e == 0) {
					StackBatch &x2 = at_checked(s.debuffs, ent.batch_idx);
					int r_src2 = (x2.src_idx >= 0 && x2.src_idx <= 1) ? side(x2.src_idx).p->realm : 0;
					int gap2 = std::min(std::max(0, r_src2 - tier), k.max_supp_gap());
					double sp2 = 1.0 - at_checked(k.supp, static_cast<size_t>(gap2));
					double xv = share * sp2 * x2.n;
					int fl = static_cast<int>(std::floor(xv + 1e-9));
					double frac = fmax_(0.0, xv - static_cast<double>(fl));
					int extra = (frac > 1e-6 && static_cast<double>(rng.randf()) < frac) ? 1 : 0;
					double rem = fmin_(x2.n, static_cast<double>(fl + extra));
					if (rem > 0.0) {
						x2.n -= rem;
						total_removed += rem;
					}
				} else {
					StatusState &stt_t = at_checked(s.sts, static_cast<size_t>(ent.sid));
					if (!stt_t.present || stt_t.stacks <= 0.0) {
						continue;
					}
					int r_src3 = (stt_t.src_idx >= 0 && stt_t.src_idx <= 1) ? side(stt_t.src_idx).p->realm : 0;
					int gap3 = std::min(std::max(0, r_src3 - tier), k.max_supp_gap());
					double cr_t = status_cleanse_resist(s, ent.sid);
					double sp3 = (1.0 - at_checked(k.supp, static_cast<size_t>(gap3))) * (1.0 - cr_t);
					double xv2 = share * sp3 * stt_t.stacks;
					int fl2 = static_cast<int>(std::floor(xv2 + 1e-9));
					double frac2 = fmax_(0.0, xv2 - static_cast<double>(fl2));
					int extra2 = (frac2 > 1e-6 && static_cast<double>(rng.randf()) < frac2) ? 1 : 0;
					double rem2 = fmin_(stt_t.stacks, static_cast<double>(fl2 + extra2));
					if (rem2 > 0.0) {
						stt_t.stacks -= rem2;
						total_removed += rem2;
						if (stt_t.stacks <= 1e-9) {
							end_status(s, ent.sid, true);
						}
					}
				}
			}
			s.debuffs.erase(std::remove_if(s.debuffs.begin(), s.debuffs.end(),
									[](const StackBatch &x3) { return !(x3.n > 1e-9); }),
					s.debuffs.end());
			touch_debuffs(s);
		}
		if (log_enabled && total_removed > 0.0) {
			log_row(LK_CLEANSE, s, nullptr, "", { total_removed });
		}
		if (total_removed > 0.0) {
			Side &foe = foe_of(s);
			if (listens(foe, EV_CLEANSED)) {
				Context cev;
				cev.amount = total_removed;
				fire_event(foe, EV_CLEANSED, cev);
			}
		}
		return total_removed;
	}

	static void add_unique_reason(std::vector<std::string> &dst, const std::string &reason) {
		if (std::find(dst.begin(), dst.end(), reason) == dst.end()) {
			dst.push_back(reason);
		}
	}

	bool pb_curse_blocked(const Side &s) const {
		if ((k.sid_charmed >= 0 && st(s, k.sid_charmed) > 0.0)
				|| (k.sid_sleep >= 0 && st(s, k.sid_sleep) > 0.0)) {
			return true;
		}
		if (k.sid_silence >= 0 && st(s, k.sid_silence) > 0.0) {
			const StatusState &sil = at_checked(s.sts, static_cast<size_t>(k.sid_silence));
			if (!sil.has_tag || sil.tag == TAG_NONE) {
				return true;
			}
			const auto &pb_tags = s.p->phu_bao.tags;
			if (std::find(pb_tags.begin(), pb_tags.end(), sil.tag) != pb_tags.end()) {
				return true;
			}
		}
		return false;
	}

	void record_pb_reason(Side &s, const std::string &reason) {
		add_unique_reason(s.pb_non_fire_reasons, reason);
		add_unique_reason(s.talisman_non_fire_reasons, reason);
	}

	bool check_pb_interrupt(Side &s) {
		if (s.pb_windup_until < 0) {
			return false;
		}
		if (s.down || s.fled || pb_curse_blocked(s)) {
			s.pb_windup_until = -1;
			s.pb_ready = t + s.pb_ready_cd_ms;
			record_pb_reason(s, "Interrupted during windup");
			if (log_enabled) {
				log_row(LK_PB_INTERRUPT, s, nullptr, s.p->phu_bao.id, { static_cast<double>(s.pb_ready) });
			}
			return true;
		}
		return false;
	}

	void resolve_pb_windup(Side &s, Side &o) {
		if (s.pb_windup_until < 0) {
			return;
		}
		if (check_pb_interrupt(s)) {
			return;
		}
		if (t >= s.pb_windup_until) {
			s.pb_windup_until = -1;
			fire_phu_bao_strike(s, o);
			s.pb_uses_left -= 1;
			s.pb_charges_used += 1;
			s.pb_ready = s.pb_uses_left > 0 ? (t + s.pb_ready_cd_ms) : -1;
		}
	}

	void try_start_pb(Side &s, Side &o) {
		const PhuBaoDef &pb = s.p->phu_bao;
		if (s.pb_ready < 0 || t < s.pb_ready) {
			return;
		}
		if (!pb.gate_conds.empty() && !EffectRunner::holds(*this, s, pb.gate_conds, nullptr)) {
			return;
		}
		if (!pb.guards.empty() && !EffectRunner::holds(*this, s, pb.guards, nullptr)) {
			return;
		}
		if (pb_curse_blocked(s)) {
			record_pb_reason(s, "Blocked by Curse (Silence / Charmed / Sleep)");
			return;
		}
		double qi_share = pb.qi_share;
		double blood_ratio = pb.blood_ratio;
		double qi_paid = 0.0;
		double hp_need = 0.0;
		if (qi_share > 0.0) {
			double qi_u = qi_use(s);
			double qi_cost = qi_share * qi_u;
			qi_paid = fmin_(fmax_(0.0, s.qi), qi_cost);
			double shortfall = fmax_(0.0, qi_cost - qi_paid);
			hp_need = (shortfall <= 1e-6) ? 0.0 : blood_ratio * (shortfall / fmax_(1e-6, qi_u)) * s.hp_max;
			if (shortfall > 1e-6 && (s.hp - 1.0) < (hp_need - 1e-6)) {
				record_pb_reason(s, "Insufficient Spiritual Power / Health for Blood-Essence");
				return;
			}
			s.qi = fmax_(0.0, s.qi - qi_paid);
			s.spent += qi_paid;
			if (hp_need > 0.0) {
				s.hp = fmax_(1.0, s.hp - hp_need);
				s.pb_blood_hp_paid += hp_need;
			}
		}
		if (pb.windup_ms <= 0) {
			fire_phu_bao_strike(s, o);
			s.pb_uses_left -= 1;
			s.pb_charges_used += 1;
			s.pb_ready = s.pb_uses_left > 0 ? (t + s.pb_ready_cd_ms) : -1;
		} else {
			s.pb_windup_until = t + pb.windup_ms;
			if (log_enabled) {
				log_row(LK_PB_START, s, nullptr, pb.id,
						{ qi_paid, hp_need, static_cast<double>(s.pb_windup_until) });
			}
		}
	}

	double fire_phu_bao_strike(Side &att, Side &dfn) {
		if (dfn.window_on) {
			return 0.0;
		}
		const PhuBaoDef &pb = att.p->phu_bao;
		int pb_tier = pb.tier;
		double c_pb = pb.c_pb;
		double m_pb = pb.m_pb;
		double neg_mult = fmax_(0.50, pb.neg_dmg_mult);
		int gap = std::min(std::max(0, dfn.p->realm - pb_tier), k.max_supp_gap());
		double sp = 1.0 - at_checked(k.supp, static_cast<size_t>(gap));
		double base = at_checked(k.u, static_cast<size_t>(pb_tier)) * 1.0 * c_pb;
		bool dm = has_mods(dfn);
		double total_dealt = 0.0;
		for (const PhuBaoPart &part : pb.parts) {
			Context ctx;
			ctx.dtype = part.dtype;
			ctx.element = part.element;
			ctx.has_element = true;
			ctx.kind = CK_PHU_BAO;
			ctx.art_id_hash = pb.id_hash;
			ctx.is_crit = false;
			for (int32_t tid : pb.tags) {
				ctx.add_tag(tid);
			}
			// Evade check (accuracy = 0; 0 RNG draws when effective evade <= 0)
			double w_ev = 0.0;
			for (const WardState &xw : dfn.xwards) {
				if (xw.up && (xw.def->model == WM_RESERVED || dfn.qi > 0.0)) {
					w_ev += xw.def->evade;
				}
			}
			w_ev /= 100.0;
			double p_ev = 0.0;
			if (!(dm && m(dfn, MK_NO_EVADE, nullptr) > 0.0) && !has_off_guard(dfn)) {
				double ev_m = dm ? m(dfn, MK_EVADE, nullptr) : 0.0;
				p_ev = fmin_(k.evade_cap,
						fmax_(0.0,
								dfn.p->evade + w_ev + bsum(dfn, B_EVADE) + ev_m / 100.0 - dsum(dfn, D_EVADE_DOWN)
										- status_evade_down(dfn) + status_foe_acc_down(dfn)));
			}
			if (p_ev > 0.0 && static_cast<double>(rng.randf()) < p_ev) {
				dfn.t_act = t;
				dfn.t_move = t;
				fire_event(dfn, EV_EVADED, ctx);
				fire_event(att, EV_WAS_EVADED, ctx);
				continue;
			}
			end_own_hit_statuses(att);
			dfn.last_hit_t = t;
			double wake_cut = 0.0;
			if (!dfn.statuses_empty()) {
				if (k.sid_sleep >= 0 && st(dfn, k.sid_sleep) > 0.0) {
					wake_cut = at_checked(k.status, static_cast<size_t>(k.sid_sleep)).wake_cut;
					end_status(dfn, k.sid_sleep, true);
				}
				if (k.sid_charmed >= 0) {
					const StatusState &ch_st = at_checked(dfn.sts, static_cast<size_t>(k.sid_charmed));
					if (ch_st.present && ch_st.src_idx == att.idx) {
						end_status(dfn, k.sid_charmed, true);
					}
				}
			}
			double d = base * part.share * m_pb * sp * neg_mult;
			if (wake_cut != 0.0) {
				d *= 1.0 - wake_cut;
			}
			bool phys = (part.dtype == k.dt_phys);
			double damp = (phys ? bsum(dfn, B_PHYS_DAMPEN) : 0.0) + (dm ? m(dfn, MK_DAMPEN_TAKEN, &ctx) : 0.0) / 100.0;
			if (damp != 0.0) {
				d /= 1.0 + damp;
			}
			double d_in = d;
			hit_id += 1;
			double dealt = defend_ctx(att, dfn, d, part.dtype, nullptr, ctx, false, false);
			if (dealt > 0.0 && dm && may_mod(dfn, MK_MAX_HIT_HP_SHARE)) {
				double max_sh = m(dfn, MK_MAX_HIT_HP_SHARE, nullptr);
				if (max_sh > 0.0) {
					double cap_hp = fmin_(1.0, max_sh) * dfn.hp_max;
					if (dealt > cap_hp) {
						dfn.hp += (dealt - cap_hp);
						dealt = cap_hp;
					}
				}
			}
			if (dealt > 0.0) {
				note_dmg(dfn, layer_of(k, part.dtype));
			}
			att.dealt += dealt;
			att.direct_dmg += dealt;
			total_dealt += dealt;
			if (log_enabled) {
				log_row(LK_HIT, att, "phu_bao", pb.id, { d_in, dealt, dfn.hp, dfn.qi, att.hp, att.qi });
			}
			Context ev = ctx;
			ev.amount = dealt;
			ev.cost = 0.0;
			if (!dfn.crossed && dfn.hp <= k.broken_threshold * dfn.hp_max) {
				check_cross(dfn, ev);
			}
			if (!(dm && may_mod(dfn, MK_IMMUNE_FOE_ON_HIT) && m(dfn, MK_IMMUNE_FOE_ON_HIT, nullptr) > 0.0)) {
				fire_event(att, EV_HIT_LANDED, ev);
			}
			fire_event(dfn, EV_WAS_HIT, ev);
			if (ev.stopped) {
				fire_event(dfn, EV_HIT_STOPPED, ev);
			}
		}
		return total_dealt;
	}

	void finalize_talisman_reasons(Side &s) {
		if (s.p->phu_bao.present && s.pb_charges_used == 0) {
			if (!s.pb_armed) {
				record_pb_reason(s, s.p->phu_bao.unarmed_reason);
			} else if (s.pb_non_fire_reasons.empty()) {
				if (s.pb_ready >= 0 && t < s.pb_ready) {
					record_pb_reason(s, "Readiness timer not elapsed");
				} else {
					record_pb_reason(s, "Guard not met");
				}
			}
		}
		const auto &sarts = s.arts();
		for (size_t i = 0; i < sarts.size(); i++) {
			const ArtDef &art = sarts[i];
			if (!art.is_talisman) {
				continue;
			}
			if (art.talisman_stock == 0 || at_checked(s.art_stock, i) == 0) {
				add_unique_reason(s.talisman_non_fire_reasons, "Stock exhausted");
			} else if (at_checked(s.fired, i) + at_checked(s.tal_extra_fired, i) == 0) {
				std::string rsn;
				if (t < at_checked(s.ready, i)) {
					rsn = "Readiness timer not elapsed";
				} else {
					bool curse_blk = (k.sid_sleep >= 0 && st(s, k.sid_sleep) > 0.0)
							|| (k.sid_charmed >= 0 && st(s, k.sid_charmed) > 0.0);
					if (!curse_blk && !art.tags.empty() && k.sid_silence >= 0 && st(s, k.sid_silence) > 0.0) {
						const StatusState &sil = at_checked(s.sts, static_cast<size_t>(k.sid_silence));
						if (!sil.has_tag || sil.tag == TAG_NONE
								|| std::find(art.tags.begin(), art.tags.end(), sil.tag) != art.tags.end()) {
							curse_blk = true;
						}
					}
					rsn = curse_blk ? "Blocked by Curse (Silence / Charmed / Sleep)" : "Guard not met";
				}
				add_unique_reason(s.talisman_non_fire_reasons, rsn);
			}
		}
	}

	// ------------------------------------------------------------ escape & Down step & result
	void escape_rolls() {
		for (int i = 0; i < 2; i++) {
			Side &s = i == 0 ? a : b;
			if (s.channel_until < 0 || t < s.channel_until) {
				continue;
			}
			s.channel_until = -1;
			if (s.hp <= 0.0) {
				continue;
			}
			Side &o = foe_of(s);
			bool ok = false;
			if (!has_no_flee(s)) {
				if (has_mods(s) && may_mod(s, MK_ESCAPE_SURE) && m(s, MK_ESCAPE_SURE, nullptr) > 0.0) {
					ok = true;
				} else {
					double lock = m(o, MK_LOCK, nullptr) > 0.0 ? 1.0 : 0.0;
					double p = fmin_(k.escape_max, fmax_(k.escape_min,
							s.channel_e + k.escape_realm_step * static_cast<double>(s.p->realm - o.p->realm)
									- k.escape_lock_penalty * lock + m(s, MK_ESCAPE, nullptr) / 100.0));
					ok = static_cast<double>(rng.randf()) < p;
				}
			}
			if (log_enabled) {
				log_row(LK_ESCAPE, s, nullptr, ok ? "fled" : "failed", {});
			}
			if (ok) {
				s.fled = true;
			} else if (listens(s, EV_ESCAPE_FAILED)) {
				Context eev;
				fire_event(s, EV_ESCAPE_FAILED, eev);
			}
		}
	}

	void defeat_check() {
		// Step 1: culls (fight.gd:2233-2243)
		for (int i = 0; i < 2; i++) {
			Side &s = (i == 0) ? a : b;
			if (s.hp > 0.0) {
				Side &foe = foe_of(s);
				for (const CullEntry &ce : foe.p->culls) {
					const EffectDef &e = at_checked(foe.p->effects, ce.eff_idx);
					if (s.hp <= ce.threshold * s.hp_max
							&& (e.conds.empty() || EffectRunner::holds(*this, foe, e.conds, nullptr))) {
						s.hp = 0.0;
						if (log_enabled) {
							log_row(LK_CULL, s, nullptr, "", {});
						}
					}
				}
			}
		}
		// Step 2: collect downs BEFORE resolving any refusal / window / last_act / down
		bool downs[2] = { a.hp <= 0.0 && !a.window_on, b.hp <= 0.0 && !b.window_on };
		// Step 3: resolve each side in downs
		for (int i = 0; i < 2; i++) {
			if (!downs[i]) {
				continue;
			}
			Side &s = (i == 0) ? a : b;
			Context empty_ev;
			const EffectDef *refuse = nullptr;
			for (const EffectDef &e : s.p->effects) {
				if (e.on == EV_DOWN && EffectRunner::allowed(*this, s, e)
						&& (e.conds.empty() || EffectRunner::holds(*this, s, e.conds, &empty_ev))) {
					bool has_refuse = false;
					for (const ActionDef &act_def : e.actions) {
						if (act_def.verb == V_REFUSE_DOWN) {
							has_refuse = true;
							break;
						}
					}
					if (has_refuse) {
						refuse = &e;
						break;
					}
				}
			}
			bool foe_blocks_refusal = has_mods(foe_of(s)) && may_mod(foe_of(s), MK_FOE_NO_REFUSAL)
					&& m(foe_of(s), MK_FOE_NO_REFUSAL, nullptr) > 0.0;
			if (refuse != nullptr && s.refusals_left > 0 && !foe_blocks_refusal) {
				EffectRunner::mark(*this, s, *refuse);
				s.refusals_left -= 1;
				double share_rd = 0.0;
				bool found_rd = false;
				bool has_rest = false;
				for (const ActionDef &act_def : refuse->actions) {
					if (act_def.verb == V_REFUSE_DOWN) {
						if (!found_rd) {
							share_rd = act_def.share;
							found_rd = true;
						}
					} else {
						has_rest = true;
					}
				}
				s.hp = (share_rd != 0.0) ? (share_rd * s.hp_max) : k.refuse_down_health;
				if (log_enabled) {
					log_row(LK_DOWN, s, nullptr, "refused", {});
				}
				if (has_rest) {
					depth += 1;
					EffectRunner::run(*this, s, *refuse, refuse->actions,
							EffectRunner::scale(*this, s, *refuse, &empty_ev), empty_ev, false);
					depth -= 1;
				}
				EffectRunner::fire(*this, s, EV_REFUSED, empty_ev);
				continue;
			}
			const EffectDef *win_e = nullptr;
			const ActionDef *win_act = nullptr;
			if (!s.window_used) {
				for (const EffectDef &e : s.p->effects) {
					for (const ActionDef &act_def : e.actions) {
						if (act_def.verb == V_LAST_ACT_WINDOW && EffectRunner::allowed(*this, s, e)) {
							win_e = &e;
							win_act = &act_def;
							break;
						}
					}
					if (win_e != nullptr) {
						break;
					}
				}
			}
			if (win_e != nullptr && ms(win_act->window_spec.every) > 0) {
				EffectRunner::mark(*this, s, *win_e);
				s.window_used = true;
				s.window_on = true;
				s.window_spec = win_act->window_spec;
				s.window_every = ms(s.window_spec.every);
				s.window_until = t + ms(s.window_spec.seconds);
				s.window_next = t + s.window_every;
				if (log_enabled) {
					log_row(LK_DOWN, s, nullptr, "window", {});
				}
				continue;
			}
			for (const EffectDef &e : s.p->effects) {
				for (const ActionDef &act_def : e.actions) {
					if (act_def.verb == V_LAST_ACT && EffectRunner::allowed(*this, s, e)) {
						EffectRunner::mark(*this, s, e);
						hit(s, foe_of(s), act_def.c, act_def.dtype, nullptr, HK_TRIGGER, true, nullptr, false);
					}
				}
			}
			EffectRunner::fire(*this, s, EV_DOWN, empty_ev);
			s.down = true;
			if (log_enabled) {
				log_row(LK_DOWN, s, nullptr, "down", {});
			}
		}
		// Step 4: resolve window sides and catch any side killed by a foe's last_act or down event
		for (int i = 0; i < 2; i++) {
			Side &s = (i == 0) ? a : b;
			if (s.window_on) {
				bool has_spend = (s.window_spec.spend_hash != 0ULL);
				double spend_v = has_spend
						? get_counter_val(s, s.window_spec.spend_counter_idx, s.window_spec.spend_hash)
						: 1.0;
				if (foe_of(s).down) {
					s.down = true;
				} else if (t >= s.window_until || (has_spend && spend_v <= 0.0)) {
					s.down = true;
					if (log_enabled) {
						log_row(LK_DOWN, s, nullptr, "down", {});
					}
				}
				continue;
			}
			if (!s.down && s.hp <= 0.0) {
				s.down = true;
			}
		}
#ifdef FC_PROBE_ENABLED
		if (record_replay) {
			capture_replay_snap();
		}
#endif
	}

#ifdef FC_PROBE_ENABLED
	std::string resolve_art_id_name(uint64_t h) const {
		if (h == 0ULL || h == EMPTY_STR_HASH) {
			return std::string();
		}
		const Profile *profs[2] = { a.p, b.p };
		for (int pi = 0; pi < 2; pi++) {
			const Profile *p = profs[pi];
			if (p == nullptr) {
				continue;
			}
			for (const ArtDef &art : p->arts) {
				if (art.id_hash == h) {
					return art.id;
				}
			}
			for (const ArtDef &art : p->alt_arts) {
				if (art.id_hash == h) {
					return art.id;
				}
			}
			if (p->phu_bao.present && p->phu_bao.id_hash == h) {
				return p->phu_bao.id;
			}
			for (const CompanionDef &comp : p->companions) {
				if (!comp.comp_id.empty() && fnv1a_64(comp.comp_id) == h) {
					return comp.comp_id;
				}
			}
		}
		static const char *kKindNames[] = { "art", "basic", "companion", "trigger", "phu_bao" };
		for (const char *kn : kKindNames) {
			if (fnv1a_64(kn) == h) {
				return std::string(kn);
			}
		}
		return std::string();
	}

	std::string resolve_status_name(uint64_t h) const {
		if (h == 0ULL || h == EMPTY_STR_HASH) {
			return std::string();
		}
		for (const StatusDef &sd : k.status) {
			if (sd.name_hash == h) {
				return sd.name;
			}
		}
		return std::string();
	}

	void on_probe_event(const Side &s, EventId ev_id, const Context &ev) {
		EventTraceEntry entry;
		entry.t_ms = t;
		entry.side_idx = s.idx;
		entry.ev_id = ev_id;
		entry.event_name = event_id_cstr(ev_id);
		entry.ctx = ev;
		event_trace.push_back(std::move(entry));
	}

	void on_replay_event_push(const Side &s, EventId ev_id, const Context &ev) {
		const char *ename = event_id_cstr(ev_id);
		std::string art_str = resolve_art_id_name(ev.art_id_hash);
		std::string st_str = resolve_status_name(ev.status_hash);
		if (ev_id != EV_ALWAYS && ev_id != EV_PULSE && ev_id != EV_FIGHT_START) {
			ReplayLogEntry rec;
			rec.kind = RLK_EVENT;
			rec.t_ms = t;
			rec.side_idx = s.idx;
			rec.ev_name = ename;
			if (!art_str.empty()) {
				rec.has_art_id = true;
				rec.art_id = art_str;
			}
			if (ev_id == EV_STEP_UNLOCKED) {
				rec.has_step = true;
				rec.step = ev.step;
			}
			if (ev.amount != 0.0 || ev_id == EV_HIT_LANDED || ev_id == EV_WAS_HIT || ev_id == EV_CRIT
					|| ev_id == EV_HIT_STOPPED || ev_id == EV_TICK_DEALT || ev_id == EV_TICK_TAKEN
					|| ev_id == EV_HEAL_RESTORED || ev_id == EV_HEAL_OVERFLOW || ev_id == EV_OVERFLOW
					|| ev_id == EV_SOUL_HIT || ev_id == EV_SOUL_TAKEN || ev_id == EV_BLOCKED
					|| ev_id == EV_WARD_ABSORBED || ev_id == EV_CLEANSED || ev_id == EV_FOE_WARD_PAID
					|| ev_id == EV_FOE_COST_EXTRA || ev_id == EV_QI_DRAINED) {
				rec.has_amount = true;
				rec.amount = ev.amount;
			}
			if (ev_id == EV_HIT_LANDED || ev_id == EV_CRIT || ev_id == EV_WAS_HIT || ev_id == EV_HIT_STOPPED) {
				rec.has_crit = true;
				rec.crit = ev.is_crit;
			}
			if (ev.dtype >= 0 && static_cast<size_t>(ev.dtype) < k.dt_names.size()) {
				rec.has_dtype = true;
				rec.dtype = k.dt_names[static_cast<size_t>(ev.dtype)];
			}
			if (ev.has_element && ev.element >= 0 && static_cast<size_t>(ev.element) < k.el_names.size()) {
				rec.has_element = true;
				rec.element = k.el_names[static_cast<size_t>(ev.element)];
			}
			if (!st_str.empty()) {
				rec.has_status = true;
				rec.status = st_str;
			}
			if (ev.stacks != 0.0 || ev_id == EV_BUFF_GAINED || ev_id == EV_STATUS_APPLIED
					|| ev_id == EV_BATCH_ENDED) {
				rec.has_stacks = true;
				rec.stacks = ev.stacks;
			}
			if (ev.slot >= 0) {
				rec.has_slot = true;
				rec.slot = ev.slot;
			}
			if (ev.cost != 0.0 || ev_id == EV_ART_FIRED || ev_id == EV_HIT_LANDED || ev_id == EV_WAS_HIT
					|| ev_id == EV_CRIT) {
				rec.has_cost = true;
				rec.cost = ev.cost;
			}
			replay_log.push_back(std::move(rec));
		}
		replay_ev_stack.emplace_back(std::string(ename), !art_str.empty() ? art_str : st_str);
	}

	void on_replay_event_pop() {
		if (!replay_ev_stack.empty()) {
			replay_ev_stack.pop_back();
		}
	}

	void on_replay_mark(const Side &s, const EffectDef &e) {
		ReplayLogEntry rec;
		rec.kind = RLK_EFFECT;
		rec.t_ms = t;
		rec.side_idx = s.idx;
		rec.ev_name = "effect";
		rec.id = e.id;
		if (!replay_ev_stack.empty()) {
			rec.on_name = replay_ev_stack.back().first;
			rec.src = replay_ev_stack.back().second;
		}
		replay_log.push_back(std::move(rec));
	}

	ReplaySideSnap capture_side_snap(Side &s) {
		ReplaySideSnap snap;
		snap.hp = fmax_(0.0, s.hp);
		snap.body = s.body_bar;
		snap.qi = s.qi;
		snap.qm = qi_max(s);
		snap.wsh.reserve(s.wshields.size());
		for (const ShieldState &w : s.wshields) {
			snap.wsh.push_back(ReplayWshEntry{ w.left, w.def.size * s.qi_base });
		}
		snap.buffs.reserve(s.buffs.size());
		for (const StackBatch &b_item : s.buffs) {
			snap.buffs.push_back(ReplayStackEntry{ b_item.el, b_item.n });
		}
		snap.debuffs.reserve(s.debuffs.size());
		for (const StackBatch &d_item : s.debuffs) {
			snap.debuffs.push_back(ReplayStackEntry{ d_item.el, d_item.n });
		}
		for (int i = 0; i < s.n_order; i++) {
			int sid = at_checked(s.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
			if (stt.present && stt.stacks > 0.0) {
				snap.statuses.push_back(ReplayStatusEntry{ sid, stt.stacks });
			}
		}
		if (s.p != nullptr) {
			for (size_t ci = 0; ci < s.p->counter_defs.size(); ci++) {
				const CounterDef &cd = s.p->counter_defs[ci];
				double val = 0.0;
				if (cd.each_for != 0.0) {
					auto &times = at_checked(s.counter_times, ci);
					EffectRunner::prune_live_times(times, t);
					val = static_cast<double>(times.size());
				} else {
					val = at_checked(s.counters, ci);
				}
				if (val != 0.0) {
					snap.counters.push_back(ReplayCounterEntry{ cd.id, val });
				}
			}
			if (s.state_idx >= 0 && static_cast<size_t>(s.state_idx) < s.p->states.size()) {
				snap.state = s.p->states[static_cast<size_t>(s.state_idx)].id;
			}
		}
		snap.ready = s.ready;
		snap.step = s.step;
		snap.charges = s.charges;
		snap.down = s.down;
		return snap;
	}

	void capture_replay_snap() {
		ReplaySnap snap;
		snap.t_ms = t;
		snap.a = capture_side_snap(a);
		snap.b = capture_side_snap(b);
		replay_snaps.push_back(std::move(snap));
	}
#endif // FC_PROBE_ENABLED

	Result result() const {
		Result r;
		r.t_ms = t;
		if (a.fled || b.fled) {
			if (a.fled && !b.fled && b.hp <= 0.0) {
				r.winner = 0;
				r.ending = 0;
			} else if (b.fled && !a.fled && a.hp <= 0.0) {
				r.winner = 1;
				r.ending = 0;
			} else {
				r.winner = 2;
				r.ending = 2;
			}
		} else if (a.down && b.down) {
			r.winner = 2;
			r.ending = 1;
		} else if (b.down) {
			r.winner = 0;
			r.ending = 0;
		} else if (a.down) {
			r.winner = 1;
			r.ending = 0;
		} else {
			r.winner = 2;
			r.ending = 1;
			r.timed_out = true;
		}
		r.fled_side = (a.fled && b.fled) ? 3 : (a.fled ? 1 : (b.fled ? 2 : 0));
		if (r.ending == 0) {
			r.deciding_layer = r.winner == 0 ? last_dmg_layer[1] : last_dmg_layer[0];
		}
		if (log_enabled) {
			r.log = log;
		}
		return r;
	}

private:
	int32_t hit_kind_tag(int hk) const {
		switch (hk) {
			case HK_ART: return k.tag_art;
			case HK_BASIC: return k.tag_basic;
			case HK_COMPANION: return k.tag_companion;
			case HK_TRIGGER: return k.tag_trigger;
			default: return TAG_NONE;
		}
	}

	void init_side(Side &s, const Profile &p, char label, int idx) {
		s.p = &p;
		s.label = label;
		s.idx = idx;
		s.tam_ma = p.tam_ma;
		s.u = at_checked(k.u, static_cast<size_t>(p.realm));
		s.u_att = s.u * p.stage_mult;
		s.g = at_checked(k.realm_def, static_cast<size_t>(p.realm));
		s.hp_max = k.health_units * s.u * p.n_body * k.health_mult * s.g;
		s.qi_base = k.qi_units * s.u * p.n_qi;
		s.reserve_keep = 1.0 - fmin_(k.reserve_cap, p.reserved);
		s.hp = s.hp_max;
		s.qi = s.qi_base * s.reserve_keep;

		s.arts_ptr = &p.arts;
		s.live_arts.clear();
		s.using_alt_loadout = false;
		size_t n = p.arts.size();
		s.max_art_slots = p.max_art_slots > 0 ? p.max_art_slots
				: std::max(static_cast<int>(n), (p.realm >= 0 && p.realm <= k.max_realm()) ? (3 + p.realm) : static_cast<int>(n));
		s.ready.assign(n, 0);
		s.art_soul_ready.assign(n, 0);
		s.charges.assign(n, 0);
		s.fired.assign(n, 0);
		s.step.assign(n, 0);
		s.art_stock.assign(n, -1);
		s.tal_extra_fired.assign(n, 0);
		s.art_removed.assign(n, 0);
		s.art_locked.assign(n, 0);
		s.art_copied.assign(n, 0);
		s.art_half_first_cd.assign(n, 0);
		s.last_seen_foe_art_id.clear();
		s.ground_tags.clear();
		s.deferred_hp_cost = 0.0;
		s.deferred_hp_blood = false;
		s.has_talisman_cleanse = false;
		for (size_t i = 0; i < n; i++) {
			s.charges[i] = p.arts[i].charges;
			s.art_stock[i] = p.arts[i].talisman_stock;
			if (p.arts[i].talisman_cleanse_share > 0.0) {
				s.has_talisman_cleanse = true;
			}
		}
		if (p.phu_bao.present) {
			s.pb_armed = p.phu_bao.armed;
			s.pb_ready_cd_ms = p.phu_bao.ready_cd_ms;
			s.pb_uses_left = s.pb_armed ? p.phu_bao.uses_per_fight : 0;
			s.pb_ready = (s.pb_armed && s.pb_uses_left > 0) ? s.pb_ready_cd_ms : -1;
			if (!s.pb_armed) {
				s.pb_non_fire_reasons.push_back(p.phu_bao.unarmed_reason);
				s.talisman_non_fire_reasons.push_back(p.phu_bao.unarmed_reason);
			}
		}
		s.comp_ready.assign(p.companions.size(), 0);
		if (!p.meters.empty()) {
			s.meters.resize(p.meters.size(), 0);
			for (size_t i = 0; i < p.meters.size(); i++) {
				s.meters[i] = static_cast<int64_t>(std::floor(p.meters[i].start * 1000.0 + 0.5));
			}
		}
		s.body_bar = p.body_shield * s.hp_max;
		s.has_body_shield = p.body_shield > 0.0;
		s.layer_read_mask = 0;
		s.buffs.reserve(16);
		s.debuffs.reserve(16);
		s.wshields.reserve(p.shields.size() + p.wards.size() + 4);
		for (const ShieldDef &sd : p.shields) {
			ShieldState sh;
			sh.def = sd;
			sh.left = sd.size * s.qi_base * (sd.pieces != 0 ? 1.0 : 0.0);
			sh.pieces_left = sd.pieces;
			sh.bar_id = s.next_bar_id++;
			s.wshields.push_back(sh);
		}
		s.xwards.reserve(p.wards.size());
		for (const WardDef &wd : p.wards) {
			WardState ws;
			ws.def = &wd;
			ws.up = wd.model != WM_CAST;
			if (wd.shield != 0.0 && wd.model != WM_CAST) {
				ShieldState bar;
				bar.def.size = wd.shield;
				bar.left = wd.shield * s.qi_base;
				bar.bar_id = s.next_bar_id++;
				s.wshields.push_back(bar);
			}
			s.xwards.push_back(ws);
		}

		// Slice 2 runtime Effect storage (zero allocation when profile has no effects/counters)
		if (p.n_unique_eids > 0) {
			s.eff_state.assign(p.n_unique_eids, EffectLimitState{});
			s.eff_pulse_n.assign(p.n_unique_eids, 0.0);
		}
		if (!p.counter_defs.empty()) {
			s.counters.assign(p.counter_defs.size(), 0.0);
			s.counter_times.assign(p.counter_defs.size(), {});
		}
		s.mods_ver = 0;
		s.live_mask_ver = -1;
		s.has_cur_ev = false;
		s.last_art = -1;
		s.clear_active_states(0);
		if (!p.state_start_indices.empty()) {
			for (int sidx : p.state_start_indices) {
				s.enter_state(sidx, false, 0);
			}
		} else if (p.state_start_idx >= 0) {
			s.enter_state(p.state_start_idx, false, 0);
		}
		s.state_since = 0;
		s.stagger_pool = 0.0;
		s.stagger_buckets[0] = 0.0;
		s.stagger_buckets[1] = 0.0;
		s.stagger_buckets[2] = 0.0;
		s.stagger_buckets[3] = 0.0;
		s.in_foe_debuff_read = false;
		s.in_art_speed_deficit_read = false;
		s.in_overcap_res_read = false;
		s.refusals_left = p.refusals;
		s.reflected = false;
		s.crit_meter = 0;
		s.in_more = false;
		s.next_summon_id = 1;
		s.pills_left = p.has_pill ? std::max(1, p.pill_count) : 0;
		s.belt_pill_used = false;
		s.soul_bar_share = 1.0;
		s.dealt_soul = false;
		s.held_rest_charge = 0.0;
		s.held_rest_active_bonus = 0.0;
		s.held_rest_counter_idx = -1;
		static const uint64_t kHeldRestCounterHash = fnv1a_64("held_rest");
		for (size_t ci = 0; ci < p.counter_defs.size(); ci++) {
			if (p.counter_defs[ci].id_hash == kHeldRestCounterHash) {
				s.held_rest_counter_idx = static_cast<int>(ci);
				break;
			}
		}
		refresh_non_rolled_payoff(s);
	}

	void open(Side &s) {
		const Profile &p = *s.p;
		const auto &sarts = s.arts();
		double min_first = 1e30;
		size_t fastest_idx = sarts.size();
		for (size_t i = 0; i < sarts.size(); i++) {
			const ArtDef &art = sarts[i];
			double hz = (m(s, MK_SPEED_LOCKED, nullptr) > 0.0)
					? 1.0
					: 1.0 + (p.art_speed_pct + m(s, MK_ART_SPEED, &art.ctx) + art.node_speed_pct) / 100.0;
			double cd = fmax_(k.cooldown_min, art.cd / hz);
			if (art.is_talisman && art.talisman_cost_cd_mult != 1.0) {
				cd = cd * art.talisman_cost_cd_mult;
			}
			cd = maybe_snap_cd(s, art, cd);
			double first = fmax_(k.cooldown_min,
					cd / (1.0 + (p.opening_haste_pct + m(s, MK_OPENING_HASTE, nullptr)) / 100.0));
			s.ready[i] = ms(first);
			if (art.escape <= 0.0 && first < min_first) {
				min_first = first;
				fastest_idx = i;
			}
		}
		// MP-15 (SB-06 Phase 1): start each fighter's fastest active non-escape art at 0.45x initial CD.
		if (fastest_idx < sarts.size()) {
			s.ready[fastest_idx] = ms(fmax_(k.cooldown_min, min_first * 0.45));
		}
		s.basic_ready = ms(basic_cd(s));
		double cs_open = fmax_(0.01, 1.0 + m(s, MK_COMPANION_SPEED, nullptr) / 100.0);
		for (size_t j = 0; j < p.companions.size(); j++) {
			s.comp_ready[j] = ms(fmax_(k.cooldown_min, p.companions[j].cd / cs_open));
		}
		s.body_bar *= shield_hold(s);
	}

	bool a_first() {
		if (fixed_order) {
			return true;
		}
		return static_cast<double>(rng.randf()) < 0.5;
	}

	double m_of(const double *x, int seal) const {
		double prod = 1.0;
		for (int i = 0; i < MAX_LAYERS; i++) {
			double xi = x[i];
			if (i == 0 && xi > k.l1_soft[0]) {
				xi = k.l1_soft[0] + k.l1_soft[1] * (xi - k.l1_soft[0]);
			}
			if (seal >= 0 && i >= 1 && i == seal) {
				xi = 0.0;
			}
			prod *= 1.0 + fmin_(xi, k.layer_caps[i]) / 100.0;
		}
		return prod;
	}

	bool held_fast(const StackBatch &x) {
		if (x.mark != k.tag_talisman) {
			return false;
		}
		Side &owner = side(x.src_idx);
		return has_mods(owner) && m(owner, MK_TALISMAN_FAST, nullptr) > 0.0;
	}

	static int layer_of(const Constants &k, int dtype) {
		if (dtype == k.dt_phys) {
			return 0;
		}
		if (dtype == k.dt_soul) {
			return 2;
		}
		return 1;
	}

	void note_dmg(Side &target, int layer) {
		at_checked(last_dmg_layer, static_cast<size_t>(target.idx)) = layer;
	}

	void log_row_at(int64_t at_t, int kind, const Side &s, const char *hit_kind, const std::string &name,
			std::initializer_list<double> vals, char other = 0) {
		LogRow r;
		r.kind = kind;
		r.t = at_t;
		r.side = s.label;
		r.other = other;
		r.hit_kind = hit_kind != nullptr ? hit_kind : "";
		r.name = name;
		r.nv = 0;
		for (double v : vals) {
			at_checked(r.v, static_cast<size_t>(r.nv++)) = v;
		}
		log.push_back(std::move(r));
	}

	void log_row(int kind, const Side &s, const char *hit_kind, const std::string &name,
			std::initializer_list<double> vals, char other = 0) {
		log_row_at(t, kind, s, hit_kind, name, vals, other);
	}

	int8_t rhythm_state_of(const Side &s) const {
		if (is_composed(s)) {
			return 2; // composed
		}
		bool moved = s.t_move >= 0 && (t - s.t_move < k.pressing_after_ms);
		if (stance_is_pressing(s) || moved) {
			return 1; // pressing
		}
		return 0; // neutral
	}

	void maybe_log_rhythm(Side &s) {
		if (!log_enabled) {
			return;
		}
		int8_t cur = rhythm_state_of(s);
		if (cur != s.last_rhythm_state) {
			int8_t prev = s.last_rhythm_state;
			s.last_rhythm_state = cur;
			if (prev < 0 && cur == 0) {
				return;
			}
			int64_t log_t = t;
			if (cur == 2 && !stance_is_composed(s)) {
				int64_t thresh = std::max<int64_t>(s.t_act, 0) + k.composed_after_ms;
				if (thresh < log_t) {
					log_t = thresh;
				}
			} else if (prev == 1 && cur == 0 && s.t_move >= 0) {
				int64_t thresh = s.t_move + k.pressing_after_ms;
				if (thresh < log_t && thresh >= s.state_since) {
					log_t = thresh;
				}
			}
			const char *state_name = (cur == 2) ? "composed" : ((cur == 1) ? "pressing" : "neutral");
			log_row_at(log_t, LK_RHYTHM, s, nullptr, state_name,
					{ static_cast<double>(cur), static_cast<double>(prev < 0 ? 0 : prev) });
		}
	}

	void record_art_miss(Side &s, const ArtDef &art, const char *reason) {
		if (!log_enabled) {
			return;
		}
		Side::ArtMissEntry &entry = s.art_misses[art.id];
		if (entry.art_id.empty()) {
			entry.art_id = art.id;
		}
		int &cnt = entry.by_reason[reason];
		cnt += 1;
		if (entry.first_t_ms < 0) {
			entry.first_t_ms = t;
			entry.first_reason = reason;
		}
		ArtMissTrack &tr = art_miss_track[s.idx][art.id];
		static constexpr int MAX_MISS_ROWS_PER_ART = 6;
		const bool reason_changed = (tr.last_reason != reason);
		if (cnt == 1 || (reason_changed && tr.emitted < MAX_MISS_ROWS_PER_ART)) {
			tr.last_reason = reason;
			tr.emitted += 1;
			log_row(LK_MISS, s, reason, art.id, { static_cast<double>(cnt) });
		}
	}

	void check_cross(Side &s, const Context &ev) {
		if (s.crossed || s.hp > k.broken_threshold * s.hp_max) {
			return;
		}
		s.crossed = true;
		if (fx) {
			fire_event(s, EV_WOUNDED, ev);
			fire_event(foe_of(s), EV_BROKEN, ev);
		}
	}

	double get_counter_val(const Side &s, int ci, uint64_t cid_hash) const {
		if (ci >= 0 && static_cast<size_t>(ci) < s.counters.size()) {
			return s.counters[static_cast<size_t>(ci)];
		}
		if (cid_hash != 0ULL) {
			for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
				if (s.p->counter_defs[i].id_hash == cid_hash) {
					return s.counters[i];
				}
			}
			for (const ExtraCounter &ec : s.extra_counters) {
				if (ec.id_hash == cid_hash) {
					return ec.val;
				}
			}
		}
		return 0.0;
	}

	void dec_counter_val(Side &s, int ci, uint64_t cid_hash) {
		if (ci >= 0 && static_cast<size_t>(ci) < s.counters.size()) {
			s.counters[static_cast<size_t>(ci)] = fmax_(0.0, s.counters[static_cast<size_t>(ci)] - 1.0);
			return;
		}
		if (cid_hash != 0ULL) {
			for (size_t i = 0; i < s.p->counter_defs.size(); i++) {
				if (s.p->counter_defs[i].id_hash == cid_hash) {
					s.counters[i] = fmax_(0.0, s.counters[i] - 1.0);
					return;
				}
			}
			for (ExtraCounter &ec : s.extra_counters) {
				if (ec.id_hash == cid_hash) {
					ec.val = fmax_(0.0, ec.val - 1.0);
					return;
				}
			}
		}
	}

	int64_t earliest(const Side &s, int64_t tn) const {
		if (s.channel_until >= t && s.channel_until < tn) {
			tn = s.channel_until;
		}
		if (s.window_on) {
			if (s.window_next >= t && s.window_next < tn) {
				tn = s.window_next;
			}
			return tn;
		}
		for (size_t i = 0; i < s.ready.size(); i++) {
			if (at_checked(s.art_stock, i) == 0) {
				continue;
			}
			int64_t r = s.ready[i];
			if (r > t && r < tn) {
				tn = r;
			}
		}
		if (s.basic_ready >= t && s.basic_ready < tn) {
			tn = s.basic_ready;
		}
		for (int64_t c : s.comp_ready) {
			if (c > t && c < tn) {
				tn = c;
			}
		}
		if (s.pb_windup_until >= t && s.pb_windup_until < tn) {
			tn = s.pb_windup_until;
		} else if (s.pb_windup_until < 0 && s.pb_ready > t && s.pb_uses_left > 0 && s.pb_ready < tn) {
			tn = s.pb_ready;
		}
		return tn;
	}

	void end_status(Side &s, int sid, bool early = false) {
		StatusState &stt = at_checked(s.sts, static_cast<size_t>(sid));
		if (!stt.present) {
			return;
		}
		bool no_lockout = stt.no_lockout;
		int64_t until = stt.until;
		std::vector<ClockRec> clock_rec;
		if (early && !stt.clock.empty() && until >= 0 && until > t) {
			clock_rec = std::move(stt.clock);
		}
		erase_status_no_lockout(s, sid);
		const StatusDef &d = at_checked(k.status, static_cast<size_t>(sid));
		if (d.has_lockout && d.lockout != 0.0 && !no_lockout) {
			at_checked(s.lockouts, static_cast<size_t>(sid)) = t + ms(d.lockout);
			if (sid >= 0 && sid < MAXST) {
				s.lockout_mask |= (uint64_t(1) << sid);
			}
		}
		if (!clock_rec.empty()) {
			restart_clock(s, clock_rec, until - t);
		}
	}
};

} // namespace fc
