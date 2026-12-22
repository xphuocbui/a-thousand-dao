extends RefCounted
## Pure-GDScript packing, validation, and writeback helpers for native `CraftEconomy.settle`
## inside [WorldEconomy]._season_native_tail (W8-WIRE-2).
##
## Keeps [WorldEconomy] within its file-size ratchet while matching [CraftEconomy].settle
## field-for-field with reusable zero-allocation flow buffers and zero external `db._*` accesses.

static var _mcc_imp_flow := PackedFloat64Array()
static var _mcc_exp_flow := PackedFloat64Array()


## Returns a [PackedByteArray] of length `markets.size()` (`1` for each market with a non-empty
## `"crafted"` block) when at least one market is eligible for native C++ Stage 2
## `CraftEconomy.settle`, or an empty [PackedByteArray] otherwise.
##
## Falls back cleanly (returns an empty array) if any non-empty crafted block deviates from the
## cached dense schema or realm config, so raw markets still run natively and GDScript
## [CraftEconomy].settle handles the crafted classes safely.
static func prepare_craft_flags(
	markets: Array,
	cc_list: Array,
	cc_kind: PackedInt32Array,
	ck_names: PackedStringArray,
	n_realms: int,
	tp_size: int,
	gd_realms_count: int
) -> PackedByteArray:
	var n_markets: int = markets.size()
	var flags := PackedByteArray()
	flags.resize(n_markets)
	flags.fill(0)
	var n_cc: int = cc_list.size()
	var n_ck: int = ck_names.size()
	var schema_ok: bool = (
		n_cc > 0
		and n_ck > 0
		and cc_kind.size() >= n_cc
		and n_realms > 0
		and tp_size >= n_realms
		and maxi(1, gd_realms_count) >= n_realms
	)
	var any_has_crafted: bool = false
	for mi in n_markets:
		var m_v: Variant = markets[mi]
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		if not m.has("crafted"):
			continue
		var m_cr_v: Variant = m.get("crafted")
		if not (m_cr_v is Dictionary):
			return PackedByteArray()
		var m_cr: Dictionary = m_cr_v as Dictionary
		if m_cr.is_empty():
			continue
		if not schema_ok or m_cr.size() != n_cc:
			return PackedByteArray()
		for cci in n_cc:
			var cc_v: Variant = m_cr.get(str(cc_list[cci]))
			var cki: int = cc_kind[cci]
			if not (cc_v is Dictionary) or cki < 0 or cki >= n_ck:
				return PackedByteArray()
			if str((cc_v as Dictionary).get("kind", "")) != ck_names[cki]:
				return PackedByteArray()
		flags[mi] = 1
		any_has_crafted = true
	return flags if any_has_crafted else PackedByteArray()


## Packs non-zero inter-market crafted flows (`imp_flow` / `exp_flow`) from eligible markets into
## reusable flat buffers and attaches `"mcc_imp_flow"` and `"mcc_exp_flow"` to [param params].
## Returns `true` when at least one non-zero flow was packed.
static func pack_crafted_flows(
	markets: Array, m_has_crafted: PackedByteArray, cc_list: Array, mcc_sz: int, params: Dictionary
) -> bool:
	var n_markets: int = markets.size()
	var n_cc: int = cc_list.size()
	var has_flow: bool = false
	for mi in n_markets:
		if m_has_crafted[mi] == 0:
			continue
		var m_cr: Dictionary = (markets[mi] as Dictionary).crafted
		var mcc_base: int = mi * n_cc
		for cci in n_cc:
			var cc: Dictionary = m_cr[str(cc_list[cci])]
			var imp_v: float = float(cc.get("imp_flow", 0.0))
			var exp_v: float = float(cc.get("exp_flow", 0.0))
			if imp_v != 0.0 or exp_v != 0.0:
				if not has_flow:
					if _mcc_imp_flow.size() < mcc_sz:
						_mcc_imp_flow.resize(mcc_sz)
						_mcc_exp_flow.resize(mcc_sz)
					_mcc_imp_flow.fill(0.0)
					_mcc_exp_flow.fill(0.0)
					has_flow = true
				var idx: int = mcc_base + cci
				_mcc_imp_flow[idx] = imp_v
				_mcc_exp_flow[idx] = exp_v
	if has_flow:
		params["mcc_imp_flow"] = _mcc_imp_flow
		params["mcc_exp_flow"] = _mcc_exp_flow
	return has_flow


## Writes back every field mutated by [CraftEconomy].settle for one eligible market from native
## Stage 2 outputs (`p`, `cover`, `s`, `d`, `imp`, `exp`, `imp_flow`, `exp_flow`, `stock`, `plan`,
## `plan_ref`, `fill`).
static func writeback_crafted_market(
	m_cr: Dictionary,
	cc_list: Array,
	mcc_base: int,
	mcc_p_new: PackedFloat64Array,
	mcc_cover_new: PackedFloat64Array,
	mcc_s_new: PackedFloat64Array,
	mcc_d_new: PackedFloat64Array,
	mcc_stock_new: PackedFloat64Array,
	mcc_plan_new: PackedFloat64Array,
	mcc_plan_ref_new: PackedFloat64Array,
	mcc_fill_new: PackedFloat64Array,
	has_flows: bool
) -> void:
	for cci in cc_list.size():
		var cc: Dictionary = m_cr[str(cc_list[cci])]
		var idx: int = mcc_base + cci
		cc.p = mcc_p_new[idx]
		cc.cover = mcc_cover_new[idx]
		cc.s = mcc_s_new[idx]
		cc.d = mcc_d_new[idx]
		cc["imp"] = _mcc_imp_flow[idx] if has_flows else 0.0
		cc["exp"] = _mcc_exp_flow[idx] if has_flows else 0.0
		cc["imp_flow"] = 0.0
		cc["exp_flow"] = 0.0
		cc.stock = mcc_stock_new[idx]
		cc.plan = mcc_plan_new[idx]
		cc.plan_ref = mcc_plan_ref_new[idx]
		cc.fill = mcc_fill_new[idx]


## Quantizes a region `price_index` / `p_loc` dictionary to 4 decimal places (`round(v * 10000.0) / 10000.0`),
## clamping raw class prices inward to the quantized `[p_q * (1 - loc_band), p_q * (1 + loc_band)]` band
## when [param loc_band] >= 0 and `m_classes` contains the class, so independent rounding of `c.p` and
## `p_loc[cid]` never pushes a local price outside `loc_band` (while preserving 4-decimal JSON parity).
static func quantize_local_prices(prices: Dictionary, m_classes: Variant, loc_band: float) -> void:
	var clamp_classes: bool = loc_band >= 0.0 and m_classes is Dictionary
	var cls_d: Dictionary = m_classes as Dictionary if clamp_classes else {}
	for pk in prices.keys():
		var qv: float = round(float(prices[pk]) * 10000.0) / 10000.0
		if clamp_classes:
			var cv: Variant = cls_d.get(pk)
			if cv is Dictionary:
				var p_q: float = float((cv as Dictionary).get("p", 1.0))
				var lo_q: float = ceil(p_q * (1.0 - loc_band) * 10000.0 - 1e-9) / 10000.0
				var hi_q: float = floor(p_q * (1.0 + loc_band) * 10000.0 + 1e-9) / 10000.0
				qv = p_q if lo_q > hi_q else clampf(qv, lo_q, hi_q)
		prices[pk] = qv
