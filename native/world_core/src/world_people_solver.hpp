#pragma once

#include "fnv1a.hpp"
#include "pcg32.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <vector>

namespace wc {

// Kernel 5: WorldTicker S2_people dense linear scan over WorldDB People SoA with exact Godot PCG32
//           state handoff, same-season beast-owner death tracking, and sect-leader checkpointing.
// Kernel 6: TalentPlace.recompute() two-pass mean_raw / mean_s over WorldDB People SoA.
// 100% Godot-free C++17 header (-fno-exceptions, -ffp-contract=off).

static constexpr uint8_t PPL_FLAG_ALIVE          = 1u << 0; // b0: alive
static constexpr uint8_t PPL_FLAG_IS_PLAYER      = 1u << 1; // b1: is_player
static constexpr uint8_t PPL_FLAG_IS_BEAST       = 1u << 2; // b2: is_beast
static constexpr uint8_t PPL_FLAG_HAS_WANING     = 1u << 3; // b3: has_waning
static constexpr uint8_t PPL_FLAG_IS_CAST        = 1u << 4; // b4: is_cast (has("cast_key"))
static constexpr uint8_t PPL_FLAG_IS_SECT_LEADER = 1u << 5; // b5: is_sect_leader
static constexpr uint8_t PPL_FLAG_HAS_ATT_OR_MET = 1u << 6; // b6: has_attitude_or_met
static constexpr uint8_t PPL_FLAG_HAS_NATAL_CF   = 1u << 7; // b7: has_natal_cf

static constexpr int32_t PPL_OWNER_NONE    = -1; // wild beast (owner_id == "")
static constexpr int32_t PPL_OWNER_PLAYER  = -2; // player-owned beast (skip before aging)
static constexpr int32_t PPL_OWNER_MISSING = -3; // non-empty owner_id absent from people table

namespace detail {

inline double ppl_clamp_d(double v, double lo, double hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int32_t ppl_clamp_i32(int32_t v, int32_t lo, int32_t hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

// Bit-identical to Godot Math::is_equal_approx(a, 1.0) with CMP_EPSILON = 1e-5.
inline bool ppl_approx_one(double a) {
	if (a == 1.0) {
		return true;
	}
	double tol = 1e-5 * std::fabs(a);
	if (tol < 1e-5) {
		tol = 1e-5;
	}
	return std::fabs(a - 1.0) < tol;
}

// Mirrors WorldTickerS2.effective_fated_bt_prob(base_p, bt_mult).
inline double effective_fated_bt_prob(double base_p, double bt_mult) {
	if (ppl_approx_one(bt_mult)) {
		return base_p;
	}
	const double bm = bt_mult > 0.0 ? bt_mult : 0.0;
	return ppl_clamp_d(base_p * bm, 0.0, 1.0);
}

// Mirrors WorldTickerS2.effective_lifespan_for_mortality(base_lifespan, mort_mult).
inline double effective_lifespan_for_mortality(double base_lifespan, double mort_mult) {
	if (ppl_approx_one(mort_mult)) {
		return base_lifespan;
	}
	const double factor = ppl_clamp_d(1.0 - 0.12 * (mort_mult - 1.0), 0.75, 1.25);
	const double scaled = base_lifespan * factor;
	return scaled > 1.0 ? scaled : 1.0;
}

// Mirrors WorldTickerS2.organic_mortality_hazard_prob(mort_mult, is_waning, base_lifespan).
inline double organic_mortality_hazard_prob(double mort_mult, bool is_waning, double base_lifespan = 150.0) {
	if (mort_mult <= 1.0) {
		return 0.0;
	}
	const double base_rate = is_waning ? 0.015 : 0.0025;
	const double denom = base_lifespan > 120.0 ? base_lifespan : 120.0;
	const double life_scale = is_waning ? 1.0 : ppl_clamp_d(150.0 / denom, 0.06, 1.0);
	return ppl_clamp_d((mort_mult - 1.0) * base_rate * life_scale, 0.0, 0.25);
}

// Living World Tick Rule 23 / Formula B2: strictly monotone asymptotic NPC NA->HT breakthrough dampener (player-exempt).
inline double ht_breakthrough_dampener(int32_t living_ht, bool bypass_caps, double damp_at_5, double damp_at_6) {
	if (bypass_caps || living_ht < 5) {
		return 1.0;
	}
	const double d5 = ppl_clamp_d(damp_at_5, 0.0, 1.0);
	if (living_ht == 5) {
		return d5;
	}
	const double d6 = ppl_clamp_d(damp_at_6, 0.0, d5);
	if (living_ht == 6) {
		return d6;
	}
	const double floor_v = std::min(0.01, d6 * 0.1);
	const double v = d6 * std::pow(0.25, static_cast<double>(living_ht - 6));
	return v > floor_v ? v : floor_v;
}

// Cycle 11/12: live fated TC->KD breakthrough multiplier keeping all mid-run & end-of-run KD
// checkpoints inside [198, 242] (220 +- 10%) without mutating kd_thermostat_mult().
// Early Y1200-Y1245 ceiling (205 ramping to 222 across Y1235-Y1245) absorbs the ~47 scripted KD
// promotions clustered in Y1209-Y1230 so zero Y1230 overshoots (>242) occur on Peaceful/Standard.
inline double kd_fated_bt_mult(int32_t living_kd, int32_t abs_season = -1) {
	if (abs_season >= 4800 && abs_season < 4980) {
		double ceil_kd = 205.0;
		if (abs_season > 4940) {
			ceil_kd = 205.0 + 17.0 * (static_cast<double>(abs_season - 4940) / 40.0);
		}
		const double kd_d = static_cast<double>(living_kd);
		if (kd_d >= ceil_kd) {
			return 0.0;
		}
		const double taper_lo = std::max(201.0, ceil_kd - 6.0);
		if (kd_d >= taper_lo) {
			return ((ceil_kd - kd_d) / std::max(1.0, ceil_kd - taper_lo)) * 0.25;
		}
		if (kd_d >= 201.0) {
			return 0.25 + 0.75 * ((taper_lo - kd_d) / std::max(1.0, taper_lo - 201.0));
		}
		const double d_e = kd_d > 1.0 ? kd_d : 1.0;
		return ppl_clamp_d(std::pow(201.0 / d_e, 6.0), 1.0, 3.0);
	}
	if (living_kd >= 222) {
		return 0.0;
	}
	if (living_kd >= 214) {
		return ((222.0 - static_cast<double>(living_kd)) / 8.0) * 0.25;
	}
	if (living_kd > 208) {
		return 1.0 - (static_cast<double>(living_kd) - 208.0) * 0.125;
	}
	if (living_kd >= 206) {
		return 1.0;
	}
	const double d = static_cast<double>(living_kd > 1 ? living_kd : 1);
	return ppl_clamp_d(std::pow(206.0 / d, 6.0), 1.0, 3.0);
}

// Cycle 11: live fated NA->HT floor protection keeping living_ht buffered above 2 (>= 3)
// without altering ht_breakthrough_dampener() unit contracts.
inline double ht_floor_bt_mult(int32_t living_ht) {
	if (living_ht <= 2) {
		return 12.0;
	}
	if (living_ht == 3) {
		return 4.0;
	}
	return 1.0;
}

// Cycle 12: gentle late-age Hoa Than (realm >= 4) heavenly-tribulation turnover hazard.
// Strictly gated on living_ht >= 4 and mort_mult <= 1.25 (high-mortality presets already have
// organic mortality hazard) so HT min >= 3 is preserved while Standard/Peaceful see healthy turnover.
inline double ht_late_age_tribulation_prob(double new_age, double eff_lifespan, double mort_mult, int32_t living_ht) {
	if (living_ht < 4 || mort_mult > 1.25 || eff_lifespan <= 1.0) {
		return 0.0;
	}
	const double age_frac = new_age / eff_lifespan;
	if (age_frac < 0.62) {
		return 0.0;
	}
	const double ramp = ppl_clamp_d((age_frac - 0.62) / 0.25, 0.0, 1.5);
	const double m_scale = ppl_clamp_d(0.55 + 0.45 * mort_mult, 0.55, 1.15);
	const double pop_boost = (living_ht >= 5) ? 1.25 : 1.0;
	return ppl_clamp_d(0.0040 * ramp * m_scale * pop_boost, 0.0, 0.04);
}

// Cycle 12: gentle twilight-age Ket Dan (realm == 2, age_frac >= 0.72) overcrowding tribulation valve.
// Strictly gated on living_kd >= 230 so Y1230 scripted surges stay <= 242 without touching young cast or steady state.
inline double kd_overcrowd_late_age_prob(double new_age, double eff_lifespan, int32_t living_kd) {
	if (living_kd < 230 || eff_lifespan <= 1.0) {
		return 0.0;
	}
	const double age_frac = new_age / eff_lifespan;
	if (age_frac < 0.72) {
		return 0.0;
	}
	const double age_ramp = ppl_clamp_d((age_frac - 0.72) / 0.20, 0.25, 1.5);
	const double excess = static_cast<double>(living_kd - 229);
	return ppl_clamp_d(0.0025 * excess * age_ramp, 0.0, 0.08);
}

} // namespace detail

// =================================================================================================
// Kernel 5: solve_s2_people_batch
// =================================================================================================

struct S2PeopleInputs {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_realms = 0;
	int32_t n_sects = 0;
	int32_t n_places = 0;
	int32_t n_regs = 0;
	int32_t n_pe_gates = 0;
	int32_t curve_lut_len = 0;

	// Active living slots in exact WorldDB._living insertion order.
	const int32_t *living_slots = nullptr;       // [n_living]

	// Slot-indexed WorldDB People SoA arrays (length n_slots).
	const double *age = nullptr;                 // [n_slots]
	const uint8_t *flags = nullptr;              // [n_slots]
	const int32_t *realm = nullptr;              // [n_slots]
	const int32_t *stage = nullptr;              // [n_slots]
	const int32_t *n_eff = nullptr;              // [n_slots]
	const int32_t *sect_idx = nullptr;           // [n_slots] (-1 = loose)
	const int32_t *place_idx = nullptr;          // [n_slots] (-1 = none)
	const int32_t *reg_idx = nullptr;            // [n_slots] (-1 = none)
	const int32_t *owner_slot = nullptr;         // [n_slots] (-1 none, -2 player, -3 missing, >=0 slot)
	const int32_t *parent_slot = nullptr;        // [n_slots] optional (-1 = none)
	const double *lifespan_bonus = nullptr;      // [n_slots] optional
	const double *perk_life_mult = nullptr;      // [n_slots] optional (default 1.0)
	const int32_t *min_trait_expire = nullptr;   // [n_slots] optional (INT32_MAX if none)
	const double *tie_cult_pct = nullptr;        // [n_slots] optional
	const double *prov_sb_mult = nullptr;        // [n_slots] optional (default 1.0)
	const int32_t *bt_fate_realm = nullptr;      // [n_slots] (-1 if none)
	const uint8_t *bt_fate_ok = nullptr;         // [n_slots] (0 or 1)
	const int32_t *authored_fate = nullptr;      // [n_slots] optional (2 bits per realm: 0=none, 1=false, 2=true)
	const double *edge_score_base = nullptr;     // [n_slots] optional
	const double *cap_p_step_add = nullptr;      // [n_slots] optional
	const double *econ_mult_by_slot = nullptr;   // [n_slots] optional (< 0.0 -> fallback to prov_sb_mult)

	// Read-only LUTs.
	const double *curve_lut = nullptr;           // [curve_lut_len]
	const double *sect_seat_q = nullptr;         // [n_sects] (< 0.0 -> no seat, fallback to place_q)
	const double *place_q = nullptr;             // [n_places]
	const double *sect_med_bonus = nullptr;      // [n_sects] optional
	const double *realm_lifespans = nullptr;     // [n_realms]
	const double *beast_lifespans = nullptr;     // [n_realms]
	const int32_t *realm_max_stages = nullptr;   // [n_realms]
	const double *pe_gate_lo = nullptr;          // [n_pe_gates]
	const double *pe_gate_hi = nullptr;          // [n_pe_gates]
	const double *pe_gate_pow = nullptr;         // [n_pe_gates]

	// Exact Godot RandomNumberGenerator PCG32 state.
	uint64_t rng_state = 0;

	// Season scalars.
	double season_years = 0.25;
	int32_t abs_season = 0;
	double stage_chance = 0.0;
	const double *stage_chance_by_realm = nullptr; // [n_stage_chance_realms] optional per-realm override
	int32_t n_stage_chance_realms = 0;
	double waning_share = 0.10;
	double fated_bt_p = 0.0;
	double lifespan_frac = 0.15;
	double tp_gamma = 0.5;
	double tp_inv_mean_raw = 1.0;
	double tp_inv_mean_s = 1.0;
	double tp_m_lo = 0.5;
	double tp_m_hi = 2.0;
	double fam_min_age = 34.0;
	int32_t start_idx = 0;
	int32_t living_ht = -1; // < 0 => count living non-player non-beast realm>=4 before loop
	double ht_damp_at_5 = 0.35;
	double ht_damp_at_6 = 0.10;
	bool ht_bypass_caps = false;
	bool tp_use_formula = true;
	bool has_traits_file = true;
	bool track_families = true;
	// Storyteller & Dynamic Age S2 dials (1.0 => exact legacy fast path).
	double mort_mult = 1.0;
	double bt_mult = 1.0;
	uint32_t mort_pfx_h = 0u;
	// Optional UTF-8 person ID table (populated only when mort_mult > 1.0).
	const uint8_t *pid_bytes = nullptr;
	const int32_t *pid_off = nullptr;            // [n_slots] (-1 if unset)
	const int32_t *pid_len = nullptr;            // [n_slots]

	// Optional zero-copy in-place mutable buffers (length n_slots, refcount == 1).
	// When all 6 are non-null, solve_s2_people_batch mutates living slots directly without
	// copying n_slots (including 10k+ dead slots) into or out of S2PeopleOutputs.
	double *inplace_age = nullptr;
	uint8_t *inplace_flags = nullptr;
	int32_t *inplace_realm = nullptr;
	int32_t *inplace_stage = nullptr;
	int32_t *inplace_bt_fate_realm = nullptr;
	uint8_t *inplace_bt_fate_ok = nullptr;
	bool sparse_commit = false;
};

struct S2PeopleOutputs {
	// Updated slot arrays (length n_slots).
	std::vector<double> age;
	std::vector<uint8_t> flags;
	std::vector<int32_t> realm;
	std::vector<int32_t> stage;
	std::vector<int32_t> bt_fate_realm;
	std::vector<uint8_t> bt_fate_ok;

	// Sparse event lists (emitted in exact living_slots visitation order).
	std::vector<int32_t> fade_slots;
	std::vector<int32_t> death_slots;
	std::vector<int32_t> waning_slots;
	std::vector<uint8_t> waning_new_bit;
	std::vector<double> waning_lifespan;
	std::vector<int32_t> beast_orphan_slots;
	std::vector<int32_t> new_bt_fate_slots;
	std::vector<int32_t> new_bt_fate_realm;
	std::vector<uint8_t> new_bt_fate_ok;
	std::vector<uint8_t> new_bt_fate_authored;
	std::vector<int32_t> stage_up_slots;
	std::vector<int32_t> breakthrough_slots;
	// Packed visitation-order op stream: (sub_idx << 3) | kind (0=fade..6=bt).
	std::vector<int32_t> sparse_ops;

	// Pre-packed downstream SoA arrays for S3/S4/S5/S6/S7.
	std::vector<int32_t> soa_slot;
	std::vector<int32_t> soa_rl;
	std::vector<int32_t> soa_sect;
	std::vector<int32_t> soa_reg;
	std::vector<int32_t> soa_s5;
	std::vector<int32_t> soa_r5;
	std::vector<int32_t> loose_slots;
	std::vector<int32_t> beast_slots;
	std::vector<int32_t> fam_eligible_slots;
	std::vector<int32_t> fam_child_slots;
	std::vector<int32_t> fam_parent_slots;
	std::vector<int32_t> reg_heads_flat;     // [n_regs * n_realms]
	std::vector<int32_t> reg_np_heads_flat;  // [n_regs * n_realms]
	std::vector<int32_t> reg_pop_flat;       // [n_regs]
	std::vector<int32_t> sect_heads_flat;    // [n_sects * n_realms]

	int32_t cultivators = 0;
	int32_t out_living_ht = 0;
	uint64_t out_rng_state = 0;
	int32_t resume_idx = -1; // -1 = finished; >= 0 = next living_slots index after sect-leader death
};

inline void solve_s2_people_batch(const S2PeopleInputs &in, S2PeopleOutputs &out) {
	const int32_t n_slots = in.n_slots;
	const int32_t n_living = in.n_living;
	const int32_t n_regs = in.n_regs > 0 ? in.n_regs : 0;
	const int32_t n_sects = in.n_sects > 0 ? in.n_sects : 0;

	out.fade_slots.clear();
	out.death_slots.clear();
	out.waning_slots.clear();
	out.waning_new_bit.clear();
	out.waning_lifespan.clear();
	out.beast_orphan_slots.clear();
	out.new_bt_fate_slots.clear();
	out.new_bt_fate_realm.clear();
	out.new_bt_fate_ok.clear();
	out.new_bt_fate_authored.clear();
	out.stage_up_slots.clear();
	out.breakthrough_slots.clear();
	out.sparse_ops.clear();

	out.soa_slot.clear();
	out.soa_rl.clear();
	out.soa_sect.clear();
	out.soa_reg.clear();
	out.soa_s5.clear();
	out.soa_r5.clear();
	out.loose_slots.clear();
	out.beast_slots.clear();
	out.fam_eligible_slots.clear();
	out.fam_child_slots.clear();
	out.fam_parent_slots.clear();

	out.cultivators = 0;
	out.out_living_ht = in.living_ht >= 0 ? in.living_ht : 0;
	out.out_rng_state = in.rng_state;
	out.resume_idx = -1;

	const int32_t stride_r = (in.n_realms > 0) ? in.n_realms : 5;
	if (in.n_slots < 0 || in.n_sects < 0 || in.n_regs < 0 || in.n_realms < 0) {
		out.reg_heads_flat.clear();
		out.reg_np_heads_flat.clear();
		out.reg_pop_flat.clear();
		out.sect_heads_flat.clear();
		out.age.clear();
		out.flags.clear();
		out.realm.clear();
		out.stage.clear();
		out.bt_fate_realm.clear();
		out.bt_fate_ok.clear();
		return;
	}

	out.reg_heads_flat.assign(static_cast<size_t>(n_regs) * static_cast<size_t>(stride_r), 0);
	out.reg_np_heads_flat.assign(static_cast<size_t>(n_regs) * static_cast<size_t>(stride_r), 0);
	out.reg_pop_flat.assign(static_cast<size_t>(n_regs), 0);
	out.sect_heads_flat.assign(static_cast<size_t>(n_sects) * static_cast<size_t>(stride_r), 0);

	if (n_slots <= 0) {
		out.age.clear();
		out.flags.clear();
		out.realm.clear();
		out.stage.clear();
		out.bt_fate_realm.clear();
		out.bt_fate_ok.clear();
		return;
	}

	const bool use_inplace = (
			in.inplace_age != nullptr &&
			in.inplace_flags != nullptr &&
			in.inplace_realm != nullptr &&
			in.inplace_stage != nullptr &&
			in.inplace_bt_fate_realm != nullptr &&
			in.inplace_bt_fate_ok != nullptr);
	const bool age_inplace = (in.inplace_age != nullptr);
	const bool sc = !use_inplace && in.sparse_commit;

	if (!use_inplace) {
		const size_t uslots = static_cast<size_t>(n_slots);
		if (!age_inplace) {
			out.age.resize(uslots);
		}
		out.flags.resize(uslots);
		out.realm.resize(uslots);
		if (!sc) {
			out.stage.resize(uslots);
			out.bt_fate_realm.resize(uslots);
			out.bt_fate_ok.resize(uslots);
		}

		if (!age_inplace) {
			if (in.age != nullptr) {
				std::memcpy(out.age.data(), in.age, uslots * sizeof(double));
			} else {
				std::fill(out.age.begin(), out.age.end(), 0.0);
			}
		}
		if (in.flags != nullptr) {
			std::memcpy(out.flags.data(), in.flags, uslots * sizeof(uint8_t));
		} else {
			std::fill(out.flags.begin(), out.flags.end(), uint8_t{0});
		}
		if (in.realm != nullptr) {
			std::memcpy(out.realm.data(), in.realm, uslots * sizeof(int32_t));
		} else {
			std::fill(out.realm.begin(), out.realm.end(), 0);
		}
		if (!sc) {
			if (in.stage != nullptr) {
				std::memcpy(out.stage.data(), in.stage, uslots * sizeof(int32_t));
			} else {
				std::fill(out.stage.begin(), out.stage.end(), 0);
			}
			if (in.bt_fate_realm != nullptr) {
				std::memcpy(out.bt_fate_realm.data(), in.bt_fate_realm, uslots * sizeof(int32_t));
			} else {
				std::fill(out.bt_fate_realm.begin(), out.bt_fate_realm.end(), -1);
			}
			if (in.bt_fate_ok != nullptr) {
				std::memcpy(out.bt_fate_ok.data(), in.bt_fate_ok, uslots * sizeof(uint8_t));
			} else {
				std::fill(out.bt_fate_ok.begin(), out.bt_fate_ok.end(), uint8_t{0});
			}
		}
	}

	const int32_t start = in.start_idx > 0 ? in.start_idx : 0;
	if (n_living <= 0 || start >= n_living || in.living_slots == nullptr || in.n_realms <= 0 ||
			in.realm_lifespans == nullptr || in.beast_lifespans == nullptr || in.realm_max_stages == nullptr) {
		return;
	}

	const size_t est = static_cast<size_t>(n_living - start);
	if (out.soa_slot.capacity() < est) {
		out.soa_slot.reserve(est);
		out.soa_rl.reserve(est);
		out.soa_sect.reserve(est);
		out.soa_reg.reserve(est);
		out.soa_s5.reserve(est);
		out.soa_r5.reserve(est);
	}

	Pcg32 pcg;
	pcg.state = in.rng_state;
	pcg.inc = (Pcg32::DEFAULT_INC << 1u) | 1u;

	const bool tp_is_sqrt = std::fabs(in.tp_gamma - 0.5) < 1e-9;
	const bool mort_is_one = detail::ppl_approx_one(in.mort_mult);
	const bool mort_gt_one = in.mort_mult > 1.0;
	const double mort_life_factor = mort_is_one
			? 1.0
			: detail::ppl_clamp_d(1.0 - 0.12 * (in.mort_mult - 1.0), 0.75, 1.25);
	const double haz_p_waning = mort_gt_one ? detail::organic_mortality_hazard_prob(in.mort_mult, true) : 0.0;
	const bool has_pid_tbl = (in.pid_bytes != nullptr && in.pid_off != nullptr && in.pid_len != nullptr);
	const bool has_mort_pid_tbl = mort_gt_one && has_pid_tbl;
	const uint32_t ht_trib_pfx_h = (in.mort_pfx_h != 0u)
			? fnv1a_continue(in.mort_pfx_h, reinterpret_cast<const uint8_t *>("ht:"), 3u)
			: 0u;
	const uint32_t kd_trib_pfx_h = (in.mort_pfx_h != 0u)
			? fnv1a_continue(in.mort_pfx_h, reinterpret_cast<const uint8_t *>("kd:"), 3u)
			: 0u;
	const bool bt_is_one = detail::ppl_approx_one(in.bt_mult);
	const double eff_fated_bt_p = detail::effective_fated_bt_prob(in.fated_bt_p, in.bt_mult);

	double *age_w = age_inplace ? in.inplace_age : out.age.data();
	uint8_t *flags_w = use_inplace ? in.inplace_flags : out.flags.data();
	int32_t *realm_w = use_inplace ? in.inplace_realm : out.realm.data();
	int32_t *stage_w = use_inplace ? in.inplace_stage : (sc ? nullptr : out.stage.data());
	int32_t *bt_r_w = use_inplace ? in.inplace_bt_fate_realm : (sc ? nullptr : out.bt_fate_realm.data());
	uint8_t *bt_ok_w = use_inplace ? in.inplace_bt_fate_ok : (sc ? nullptr : out.bt_fate_ok.data());
	const int32_t *stage_r = sc ? in.stage : stage_w;
	const int32_t *bt_r_r = sc ? in.bt_fate_realm : bt_r_w;
	const uint8_t *bt_ok_r = sc ? in.bt_fate_ok : bt_ok_w;

	int32_t living_ht = in.living_ht;
	int32_t living_kd = 0;
	int32_t total_living_np = 0;
	{
		const bool need_ht = (living_ht < 0);
		if (need_ht) {
			living_ht = 0;
		}
		for (int32_t hi = 0; hi < n_living; ++hi) {
			const int32_t hsl = in.living_slots[hi];
			if (hsl < 0 || hsl >= n_slots) {
				continue;
			}
			const uint8_t hfl = flags_w[hsl];
			if ((hfl & PPL_FLAG_ALIVE) != 0u && (hfl & PPL_FLAG_IS_PLAYER) == 0u &&
					(hfl & PPL_FLAG_IS_BEAST) == 0u) {
				total_living_np += 1;
				const int32_t hrl = realm_w[hsl];
				if (hrl == 2) {
					living_kd += 1;
				} else if (need_ht && hrl >= 4) {
					living_ht += 1;
				}
			}
		}
	}
	const bool apply_live_macro_band = (total_living_np >= 2000 && !in.ht_bypass_caps);
	out.out_living_ht = living_ht;

	for (int32_t i = start; i < n_living; ++i) {
		const int32_t sl = in.living_slots[i];
		if (sl < 0 || sl >= n_slots) {
			continue;
		}
		uint8_t fl = flags_w[sl];
		if ((fl & PPL_FLAG_ALIVE) == 0u) {
			continue;
		}
		const bool is_beast = (fl & PPL_FLAG_IS_BEAST) != 0u;
		const bool is_player = (fl & PPL_FLAG_IS_PLAYER) != 0u;

		if (is_player) {
			if (!is_beast && in.reg_idx != nullptr) {
				const int32_t p_ridx = in.reg_idx[sl];
				if (p_ridx >= 0 && p_ridx < n_regs) {
					const int32_t p_rl = detail::ppl_clamp_i32(realm_w[sl], 0, stride_r - 1);
					out.reg_heads_flat[static_cast<size_t>(p_ridx) * static_cast<size_t>(stride_r) + static_cast<size_t>(p_rl)] += 1;
					out.reg_pop_flat[static_cast<size_t>(p_ridx)] += 1;
				}
			}
			continue;
		}

		// ADR-0014 / Spirit Beasts #19: skip player-owned beasts strictly before aging/growth.
		const int32_t o_slot = in.owner_slot != nullptr ? in.owner_slot[sl] : PPL_OWNER_NONE;
		if (is_beast && o_slot == PPL_OWNER_PLAYER) {
			continue;
		}

		// Resolve econ_mult (from WorldMoney SoA cache if available, else prov * stone_boost fallback).
		double em_v = in.prov_sb_mult != nullptr ? in.prov_sb_mult[sl] : 1.0;
		if (!is_beast && in.econ_mult_by_slot != nullptr) {
			const double cached_em = in.econ_mult_by_slot[sl];
			if (cached_em >= 0.0) {
				em_v = cached_em;
			}
		}

		// Age increment.
		const double new_age = age_w[sl] + in.season_years;
		age_w[sl] = new_age;

		// NPC Traits fade trigger check (exact match to world_ticker.gd:478-493).
		if (in.min_trait_expire != nullptr && in.min_trait_expire[sl] <= in.abs_season) {
			const int32_t sub_idx = static_cast<int32_t>(out.fade_slots.size());
			out.fade_slots.push_back(sl);
			out.sparse_ops.push_back((sub_idx << 3) | 0);
		}

		// Lifespan calculation (base + curved lifespan_bonus + perk lifespan_pct multiplier).
		int32_t realm_index = realm_w[sl];
		const int32_t stage = stage_r != nullptr ? stage_r[sl] : 0;
		const int32_t r_clamped = detail::ppl_clamp_i32(realm_index, 0, in.n_realms - 1);
		const double base_life = is_beast ? in.beast_lifespans[r_clamped] : in.realm_lifespans[r_clamped];
		double lifespan = base_life;
		if (in.lifespan_bonus != nullptr) {
			const double lb = in.lifespan_bonus[sl];
			if (lb > 0.0) {
				const double k = in.lifespan_frac * in.realm_lifespans[r_clamped];
				const double curved = (k > 0.0) ? (k * std::log(1.0 + lb / k)) : lb;
				lifespan = base_life + curved;
			}
		}
		if (!is_beast && in.perk_life_mult != nullptr) {
			const double pm = in.perk_life_mult[sl];
			if (pm != 1.0) {
				lifespan *= pm;
			}
		}

		// Effective lifespan & organic mortality hazard (Storyteller mortality_mult).
		const double eff_lifespan = mort_is_one
				? lifespan
				: ((lifespan * mort_life_factor) > 1.0 ? (lifespan * mort_life_factor) : 1.0);
		const bool should_wane = (eff_lifespan - new_age) <= in.waning_share * eff_lifespan + 1e-6;
		bool should_die = (new_age >= eff_lifespan);
		if (!should_die && !is_beast && has_mort_pid_tbl) {
			const double haz_p = should_wane
					? haz_p_waning
					: detail::organic_mortality_hazard_prob(in.mort_mult, false, lifespan);
			if (haz_p > 0.0) {
				const int32_t poff = in.pid_off[sl];
				const int32_t plen = in.pid_len[sl];
				if (poff >= 0 && plen >= 0) {
					const uint32_t h = fnv1a_continue(in.mort_pfx_h, in.pid_bytes + poff, static_cast<size_t>(plen));
					Pcg32 mort_rng;
					mort_rng.seed(static_cast<uint64_t>(h));
					if (static_cast<double>(mort_rng.randf()) < haz_p) {
						should_die = true;
					}
				}
			}
		}
		if (!should_die && !is_beast && realm_index >= 4 && apply_live_macro_band && has_pid_tbl && ht_trib_pfx_h != 0u) {
			const double ht_trib_p = detail::ht_late_age_tribulation_prob(new_age, eff_lifespan, in.mort_mult, living_ht);
			if (ht_trib_p > 0.0) {
				const int32_t poff = in.pid_off[sl];
				const int32_t plen = in.pid_len[sl];
				if (poff >= 0 && plen >= 0) {
					const uint32_t h_ht = fnv1a_continue(ht_trib_pfx_h, in.pid_bytes + poff, static_cast<size_t>(plen));
					Pcg32 ht_rng;
					ht_rng.seed(static_cast<uint64_t>(h_ht));
					if (static_cast<double>(ht_rng.randf()) < ht_trib_p) {
						should_die = true;
					}
				}
			}
		}
		if (!should_die && !is_beast && realm_index == 2 && apply_live_macro_band && has_pid_tbl && kd_trib_pfx_h != 0u) {
			const double kd_trib_p = detail::kd_overcrowd_late_age_prob(new_age, eff_lifespan, living_kd);
			if (kd_trib_p > 0.0) {
				const int32_t poff = in.pid_off[sl];
				const int32_t plen = in.pid_len[sl];
				if (poff >= 0 && plen >= 0) {
					const uint32_t h_kd = fnv1a_continue(kd_trib_pfx_h, in.pid_bytes + poff, static_cast<size_t>(plen));
					Pcg32 kd_rng;
					kd_rng.seed(static_cast<uint64_t>(h_kd));
					if (static_cast<double>(kd_rng.randf()) < kd_trib_p) {
						should_die = true;
					}
				}
			}
		}

		// Old-age / organic-mortality death check.
		if (should_die) {
			flags_w[sl] = static_cast<uint8_t>(fl & ~PPL_FLAG_ALIVE);
			const int32_t sub_idx = static_cast<int32_t>(out.death_slots.size());
			out.death_slots.push_back(sl);
			out.sparse_ops.push_back((sub_idx << 3) | 1);
			if (!is_beast && realm_index == 2 && living_kd > 0) {
				living_kd -= 1;
			}
			if (!is_beast && realm_index >= 4 && living_ht > 0) {
				living_ht -= 1;
			}
			if (!is_beast && (fl & PPL_FLAG_IS_SECT_LEADER) != 0u) {
				// Sect leader died: checkpoint PCG32 state so GDScript promotes successor before later rolls.
				out.out_rng_state = pcg.state;
				out.out_living_ht = living_ht;
				out.resume_idx = (i + 1 < n_living) ? (i + 1) : -1;
				return;
			}
			continue;
		}

		// Waning years check (exact match to world_ticker.gd:516-527).
		if (!is_beast && in.has_traits_file) {
			const bool has_waning = (fl & PPL_FLAG_HAS_WANING) != 0u;
			if (should_wane != has_waning) {
				if (should_wane) {
					fl = static_cast<uint8_t>(fl | PPL_FLAG_HAS_WANING);
				} else {
					fl = static_cast<uint8_t>(fl & ~PPL_FLAG_HAS_WANING);
				}
				flags_w[sl] = fl;
				const int32_t sub_idx = static_cast<int32_t>(out.waning_slots.size());
				out.waning_slots.push_back(sl);
				out.waning_new_bit.push_back(should_wane ? 1u : 0u);
				out.waning_lifespan.push_back(eff_lifespan);
				out.sparse_ops.push_back((sub_idx << 3) | 2);
			}
		}

		// Cultivator count vs Spirit Beast owner liveness check (handles same-season owner death).
		int32_t beast_owner_realm = 0;
		if (!is_beast) {
			out.cultivators += 1;
		} else {
			if (o_slot == PPL_OWNER_NONE) {
				continue;
			}
			if (o_slot < 0 || o_slot >= n_slots || (flags_w[o_slot] & PPL_FLAG_ALIVE) == 0u) {
				const int32_t sub_idx = static_cast<int32_t>(out.beast_orphan_slots.size());
				out.beast_orphan_slots.push_back(sl);
				out.sparse_ops.push_back((sub_idx << 3) | 3);
				continue;
			}
			beast_owner_realm = realm_w[o_slot];
		}

		const int32_t raw_s_idx = in.sect_idx != nullptr ? in.sect_idx[sl] : -1;
		const int32_t s_idx = (raw_s_idx >= 0 && raw_s_idx < n_sects) ? raw_s_idx : -1;

		// Stage progression vs Breakthrough check (exact match to world_ticker.gd:548-637).
		if (stage < in.realm_max_stages[r_clamped]) {
			const double tie_pct = in.tie_cult_pct != nullptr ? in.tie_cult_pct[sl] : 0.0;
			double tp_mult = 1.0;
			if (!is_beast) {
				if (!in.tp_use_formula) {
					tp_mult = in.tp_inv_mean_s;
				} else {
					const int32_t ne = in.n_eff != nullptr ? in.n_eff[sl] : 0;
					const int32_t st_c = detail::ppl_clamp_i32(stage, 0, 3);
					const int32_t lut_i = (ne * in.n_realms + r_clamped) * 4 + st_c;
					const double root_f = (ne >= 0 && in.curve_lut != nullptr && lut_i >= 0 && lut_i < in.curve_lut_len)
							? in.curve_lut[lut_i]
							: 1.0;
					double q_clamped = 1.0;
					double ssq_f = (s_idx >= 0 && in.sect_seat_q != nullptr) ? in.sect_seat_q[s_idx] : -1.0;
					if (ssq_f >= 0.0) {
						q_clamped = ssq_f > 0.1 ? ssq_f : 0.1;
					} else {
						const int32_t p_idx = in.place_idx != nullptr ? in.place_idx[sl] : -1;
						const double qf = (p_idx >= 0 && p_idx < in.n_places && in.place_q != nullptr)
								? in.place_q[p_idx]
								: 1.0;
						q_clamped = qf > 0.1 ? qf : 0.1;
					}
					const double rq = root_f * q_clamped;
					const double ratio_tp = (rq > 1e-9 ? rq : 1e-9) * in.tp_inv_mean_raw;
					const double s_val = tp_is_sqrt ? std::sqrt(ratio_tp) : std::pow(ratio_tp, in.tp_gamma);
					tp_mult = detail::ppl_clamp_d(s_val, in.tp_m_lo, in.tp_m_hi) * in.tp_inv_mean_s;
				}
			}
			const double sc_base = (in.stage_chance_by_realm != nullptr && in.n_stage_chance_realms > 0)
					? in.stage_chance_by_realm[std::clamp(realm_index, int32_t{0}, in.n_stage_chance_realms - 1)]
					: in.stage_chance;
			const double p_stage = std::min(sc_base * tp_mult, 1.0);
			// RNG draw site #1: stage progression roll.
			if (static_cast<double>(pcg.randf()) < p_stage * em_v * (1.0 + tie_pct * 0.01)) {
				if (stage_w != nullptr) {
					stage_w[sl] = stage + 1;
				}
				const int32_t sub_idx = static_cast<int32_t>(out.stage_up_slots.size());
				out.stage_up_slots.push_back(sl);
				out.sparse_ops.push_back((sub_idx << 3) | 5);
			}
		} else if (realm_index < in.n_realms - 1) {
			const int32_t max_r_allowed = is_beast
					? std::min(in.n_realms - 1, beast_owner_realm + 1)
					: (in.n_realms - 1);
			if (realm_index < max_r_allowed) {
				bool fate_ok = false;
				if (bt_r_r != nullptr && bt_r_r[sl] == realm_index) {
					fate_ok = (bt_ok_r != nullptr && bt_ok_r[sl] != 0u);
				} else {
					uint32_t auth_code = 0u;
					if (!is_beast && in.authored_fate != nullptr && realm_index >= 0 && realm_index < 16) {
						auth_code = (static_cast<uint32_t>(in.authored_fate[sl]) >> (realm_index * 2)) & 3u;
					}
					uint8_t is_auth = 0u;
					if (auth_code == 1u || auth_code == 2u) {
						fate_ok = (auth_code == 2u);
						is_auth = 1u;
					} else {
						double step_p = 0.0;
						if (in.n_pe_gates > 0 && in.pe_gate_lo != nullptr && in.pe_gate_hi != nullptr && in.pe_gate_pow != nullptr) {
							const int32_t gi = detail::ppl_clamp_i32(realm_index, 0, in.n_pe_gates - 1);
							const double lo = in.pe_gate_lo[gi];
							const double hi = in.pe_gate_hi[gi];
							double total = lo;
							const double score_total = in.edge_score_base != nullptr ? in.edge_score_base[sl] : 0.0;
							const double e_clamped = std::min(score_total, 1.0);
							if (e_clamped > 0.0) {
								total += std::pow(e_clamped, in.pe_gate_pow[gi]) * (hi - lo);
							}
							if (in.cap_p_step_add != nullptr) {
								const double c_add = in.cap_p_step_add[sl];
								if (c_add != 0.0) {
									total += c_add;
								}
							}
							if (s_idx >= 0 && in.sect_med_bonus != nullptr) {
								const double mb = in.sect_med_bonus[s_idx];
								if (mb != 0.0) {
									total += mb;
								}
							}
							step_p = detail::ppl_clamp_d(total, lo, hi);
						}
						if (!bt_is_one) {
							step_p = detail::ppl_clamp_d(step_p * in.bt_mult, 0.0, 1.0);
						}
						if (!is_beast && realm_index == 3 && apply_live_macro_band && living_ht <= 3) {
							step_p = detail::ppl_clamp_d(step_p * (living_ht <= 2 ? 4.0 : 2.0), 0.0, 1.0);
						}
						// RNG draw site #2: fresh bt_fate roll.
						fate_ok = (static_cast<double>(pcg.randf()) < step_p);
					}
					if (bt_r_w != nullptr) {
						bt_r_w[sl] = realm_index;
					}
					if (bt_ok_w != nullptr) {
						bt_ok_w[sl] = fate_ok ? 1u : 0u;
					}
					const int32_t sub_idx = static_cast<int32_t>(out.new_bt_fate_slots.size());
					out.new_bt_fate_slots.push_back(sl);
					out.new_bt_fate_realm.push_back(realm_index);
					out.new_bt_fate_ok.push_back(fate_ok ? 1u : 0u);
					out.new_bt_fate_authored.push_back(is_auth);
					out.sparse_ops.push_back((sub_idx << 3) | 4);
				}
				// RNG draw site #3: fated breakthrough attempt (short-circuited when !fate_ok).
				// Living World Tick Rule 23 / Formula B2: asymptotic HT >= 5 NPC dampener + Cycle 11 live KD band / HT floor.
				double eff_bt_p = eff_fated_bt_p;
				if (!is_beast && realm_index == 1 && apply_live_macro_band) {
					eff_bt_p = detail::ppl_clamp_d(eff_fated_bt_p * detail::kd_fated_bt_mult(living_kd, in.abs_season), 0.0, 1.0);
				} else if (!is_beast && realm_index == 3) {
					const double ht_fl = apply_live_macro_band ? detail::ht_floor_bt_mult(living_ht) : 1.0;
					eff_bt_p = detail::ppl_clamp_d(
							eff_fated_bt_p * detail::ht_breakthrough_dampener(living_ht, in.ht_bypass_caps, in.ht_damp_at_5, in.ht_damp_at_6) * ht_fl,
							0.0,
							1.0);
				}
				if (fate_ok && static_cast<double>(pcg.randf()) < eff_bt_p) {
					realm_index += 1;
					realm_w[sl] = realm_index;
					if (stage_w != nullptr) {
						stage_w[sl] = 0;
					}
					const int32_t sub_idx = static_cast<int32_t>(out.breakthrough_slots.size());
					out.breakthrough_slots.push_back(sl);
					out.sparse_ops.push_back((sub_idx << 3) | 6);
					if (!is_beast && realm_index == 2) {
						living_kd += 1;
					} else if (!is_beast && realm_index == 3 && living_kd > 0) {
						living_kd -= 1;
					} else if (!is_beast && realm_index == 4) {
						living_ht += 1;
					}
				}
			}
		}

		// Pack downstream SoA arrays, headcounts, and family prebuild tables.
		if (is_beast) {
			out.beast_slots.push_back(sl);
		} else {
			const int32_t final_rl = detail::ppl_clamp_i32(realm_index, 0, stride_r - 1);
			const int32_t raw_r_idx = in.reg_idx != nullptr ? in.reg_idx[sl] : -1;
			const int32_t r_idx = (raw_r_idx >= 0 && raw_r_idx < n_regs) ? raw_r_idx : -1;
			int32_t r5_v = -1;
			if (r_idx >= 0) {
				r5_v = r_idx * stride_r + final_rl;
				out.reg_heads_flat[static_cast<size_t>(r5_v)] += 1;
				out.reg_np_heads_flat[static_cast<size_t>(r5_v)] += 1;
				out.reg_pop_flat[static_cast<size_t>(r_idx)] += 1;
			}
			int32_t s5_v = 0;
			if (s_idx >= 0) {
				const int32_t sb_i = s_idx * stride_r + final_rl;
				out.sect_heads_flat[static_cast<size_t>(sb_i)] += 1;
				s5_v = sb_i + 1;
			} else {
				out.loose_slots.push_back(sl);
			}
			out.soa_slot.push_back(sl);
			out.soa_rl.push_back(final_rl);
			out.soa_sect.push_back(s_idx);
			out.soa_reg.push_back(r_idx);
			out.soa_s5.push_back(s5_v);
			out.soa_r5.push_back(r5_v);

			if (in.track_families) {
				if (in.parent_slot != nullptr) {
					const int32_t par_sl = in.parent_slot[sl];
					if (par_sl >= 0) {
						out.fam_child_slots.push_back(sl);
						out.fam_parent_slots.push_back(par_sl);
					}
				}
				if (new_age >= in.fam_min_age && (fl & PPL_FLAG_IS_CAST) == 0u) {
					out.fam_eligible_slots.push_back(sl);
				}
			}
		}
	}

	out.out_rng_state = pcg.state;
	out.out_living_ht = living_ht;
	out.resume_idx = -1;
}

// =================================================================================================
// Kernel 6: solve_recompute_talent_place
// =================================================================================================

struct TalentPlaceInputs {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_sects = 0;
	int32_t n_places = 0;
	int32_t r_count = 0;
	int32_t curve_lut_len = 0;

	const int32_t *living_slots = nullptr; // [n_living]
	const uint8_t *flags = nullptr;        // [n_slots]
	const int32_t *n_eff = nullptr;        // [n_slots]
	const int32_t *realm = nullptr;        // [n_slots]
	const int32_t *stage = nullptr;        // [n_slots]
	const int32_t *sect_idx = nullptr;     // [n_slots]
	const int32_t *place_idx = nullptr;    // [n_slots]

	const double *curve_lut = nullptr;     // [curve_lut_len]
	const double *sect_seat_q = nullptr;   // [n_sects] (< 0.0 -> fallback to place_q)
	const double *place_q = nullptr;       // [n_places]

	double gamma = 0.5;
	double m_lo = 0.5;
	double m_hi = 2.0;
};

struct TalentPlaceOutputs {
	double mean_raw = 1.0;
	double mean_s = 1.0;
	int32_t n = 0;
	std::vector<double> raws_scratch;
};

inline void solve_recompute_talent_place(const TalentPlaceInputs &in, TalentPlaceOutputs &out) {
	out.mean_raw = 1.0;
	out.mean_s = 1.0;
	out.n = 0;
	out.raws_scratch.clear();

	if (in.n_slots <= 0 || in.n_living <= 0 || in.r_count <= 0 ||
			in.living_slots == nullptr || in.flags == nullptr || in.realm == nullptr || in.stage == nullptr) {
		return;
	}

	if (out.raws_scratch.capacity() < static_cast<size_t>(in.n_living)) {
		out.raws_scratch.reserve(static_cast<size_t>(in.n_living));
	}

	double sum_r = 0.0;
	const uint8_t skip_mask = static_cast<uint8_t>(PPL_FLAG_IS_BEAST | PPL_FLAG_IS_PLAYER);

	// Pass 1: compute raw_i = root_i * max(q_i, 0.1) over living non-beast non-player NPCs.
	for (int32_t i = 0; i < in.n_living; ++i) {
		const int32_t sl = in.living_slots[i];
		if (sl < 0 || sl >= in.n_slots) {
			continue;
		}
		const uint8_t fl = in.flags[sl];
		if ((fl & PPL_FLAG_ALIVE) == 0u || (fl & skip_mask) != 0u) {
			continue;
		}
		const int32_t ne = in.n_eff != nullptr ? in.n_eff[sl] : 0;
		const int32_t ri = detail::ppl_clamp_i32(in.realm[sl], 0, in.r_count - 1);
		const int32_t st = detail::ppl_clamp_i32(in.stage[sl], 0, 3);
		const int32_t lut_i = (ne * in.r_count + ri) * 4 + st;
		const double root_f = (ne >= 0 && in.curve_lut != nullptr && lut_i >= 0 && lut_i < in.curve_lut_len)
				? in.curve_lut[lut_i]
				: 1.0;

		const int32_t s_idx = in.sect_idx != nullptr ? in.sect_idx[sl] : -1;
		double q_clamped = 1.0;
		const double ssq_f = (s_idx >= 0 && s_idx < in.n_sects && in.sect_seat_q != nullptr)
				? in.sect_seat_q[s_idx]
				: -1.0;
		if (ssq_f >= 0.0) {
			q_clamped = ssq_f > 0.1 ? ssq_f : 0.1;
		} else {
			const int32_t p_idx = in.place_idx != nullptr ? in.place_idx[sl] : -1;
			const double qf = (p_idx >= 0 && p_idx < in.n_places && in.place_q != nullptr)
					? in.place_q[p_idx]
					: 1.0;
			q_clamped = qf > 0.1 ? qf : 0.1;
		}

		const double rv = root_f * q_clamped;
		out.raws_scratch.push_back(rv);
		sum_r += rv;
	}

	const int32_t n = static_cast<int32_t>(out.raws_scratch.size());
	out.n = n;
	if (n <= 0) {
		return;
	}

	// Pass 2: mean_raw and mean_s = max(sum_s / n, 1e-9).
	const double mean_r = sum_r / static_cast<double>(n);
	out.mean_raw = mean_r;
	const double inv_mr = (mean_r > 0.0) ? (1.0 / mean_r) : 1.0;
	const bool is_sq = std::fabs(in.gamma - 0.5) < 1e-9;

	double sum_s = 0.0;
	if (in.gamma <= 0.0 || mean_r <= 0.0) {
		sum_s = static_cast<double>(n);
	} else if (is_sq) {
		for (int32_t i = 0; i < n; ++i) {
			const double rv = out.raws_scratch[static_cast<size_t>(i)];
			const double ratio = (rv > 1e-9 ? rv : 1e-9) * inv_mr;
			sum_s += detail::ppl_clamp_d(std::sqrt(ratio), in.m_lo, in.m_hi);
		}
	} else {
		for (int32_t i = 0; i < n; ++i) {
			const double rv = out.raws_scratch[static_cast<size_t>(i)];
			const double ratio = (rv > 1e-9 ? rv : 1e-9) * inv_mr;
			sum_s += detail::ppl_clamp_d(std::pow(ratio, in.gamma), in.m_lo, in.m_hi);
		}
	}
	const double ms = sum_s / static_cast<double>(n);
	out.mean_s = ms > 1e-9 ? ms : 1e-9;
}

} // namespace wc
