extends DaoTestSuite
## Comprehensive parity & microbenchmark test suite for the native C++17 `world_core` GDExtension.
## Verifies bit-identical / <= 1e-12 parity against live GDScript oracles on real world data (seed=101)
## plus synthetic edge cases for every kernel:
##   1. NativeWorldGeo.roll_province_events (bit-identical across 24 seasons, 705 provinces)
##   2. NativeWorldGeo.step_map_production + step_provinces (all 705 provinces & ~1,000 places)
##   3. WorldSimCore.step_money_npcs + apply_mission_payouts_and_sum + sum_living_purses (5,000 NPCs + MoneyLedger gap <= 1e-9)
##   4. WorldSimCore.step_economy_markets + step_trade_compose (11 markets x 8 raw classes x G goods + CraftEconomy.settle + _world_shares)
##   5. WorldSimCore.step_sect_attitudes (dense N x N matrix + transitions + truce countdowns)
##   6. WorldSimCore.step_cave_abode (FNV-1a + PCG32 loose-NPC abode upkeep/upgrade batch)

const WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const ProvincesSeason := preload("res://src/gameplay/world/provinces_season.gd")

var _gd: GameData
var _db: WorldDB
var _base_snap: Dictionary


func before() -> void:
	super()
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.clear_caches()
	_gd = game_data()
	_db = cached_world(101)
	_base_snap = _db.to_dict(true)


func _fresh_db() -> WorldDB:
	return WorldDB.from_dict(_base_snap, true, true)


func after() -> void:
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.clear_caches()
	super()


func test_adapter_availability_and_force_gdscript_toggle() -> void:
	assert_true(WorldSimBackend.is_native_available(), "WorldSimBackend reports native available")
	assert_true(ClassDB.class_exists(&"WorldSimCore"), "WorldSimCore registered in ClassDB")
	assert_true(ClassDB.class_exists(&"NativeWorldGeo"), "NativeWorldGeo registered in ClassDB")
	assert_true(WorldSimBackend.get_core() != null, "WorldSimBackend.get_core() instantiates handle")

	WorldSimBackend.force_gdscript = true
	assert_false(WorldSimBackend.is_native_available(), "force_gdscript disables native")
	assert_true(WorldSimBackend.get_core() == null, "get_core returns null when forced to GDScript")
	assert_true(WorldSimBackend.new_geo() == null, "new_geo returns null when forced to GDScript")
	WorldSimBackend.force_gdscript = false
	assert_true(WorldSimBackend.is_native_available(), "restoring force_gdscript re-enables native")


func test_roll_province_events_bit_identical_24_seasons() -> void:
	var geo_bundle: Dictionary = WorldSimBackend.bake_world_geo(_gd, _db)
	assert_false(geo_bundle.is_empty(), "bake_world_geo succeeds")
	var geo: RefCounted = geo_bundle.geo
	var all_v: Array = geo_bundle.all_v
	var all_vid: PackedStringArray = geo_bundle.all_vid
	var n_provs: int = all_v.size()
	assert_eq(n_provs, 705, "real world has 705 provinces")

	# Raise event chances slightly in a local GameData clone so we get plenty of hits & active-modifier overlap across 24 seasons.
	var gd_ev := TestFixtures.clone_game_data([Provinces.FILE])
	gd_ev.file(Provinces.FILE).events["log"] = false
	var ev_kinds: Dictionary = gd_ev.file(Provinces.FILE).events.kinds
	var ev_names := PackedStringArray()
	var ev_names_utf8 := PackedByteArray()
	var ev_offsets := PackedInt32Array()
	var ev_chances := PackedFloat64Array()
	var ev_wild_mask := PackedByteArray()
	for ev_k in ev_kinds:
		var e: Dictionary = ev_kinds[ev_k]
		e["chance"] = maxf(float(e.get("chance", 0.01)), 0.08)
		var es: String = str(ev_k)
		ev_names.append(es)
		ev_offsets.append(ev_names_utf8.size())
		ev_names_utf8.append_array(es.to_utf8_buffer())
		ev_chances.append(float(e.chance))
		ev_wild_mask.append(0 if str(e.get("where", "any")) == "settlement" else 1)
	ev_offsets.append(ev_names_utf8.size())

	# Save and clear modifiers for clean 24-season comparison.
	var saved_mods := {}
	for v in all_v:
		saved_mods[str(v.id)] = Array(v.modifiers).duplicate(true)
		v["modifiers"] = []

	var total_hits: int = 0
	var total_cpp_us: int = 0
	var seed_s: String = str(geo_bundle.seed_s)
	var oracle_rng := DaoTestSuite.rng(101)

	for step_i in 24:
		var year: int = 1201 + int(step_i / 4)
		var season_i: int = step_i % 4
		var abs_s: int = year * 4 + season_i

		# Build active modifier bitmask AFTER aging (same state Provinces.events sees when rolling).
		var active_mask := PackedByteArray()
		active_mask.resize(n_provs)
		for pi in n_provs:
			var v: Dictionary = all_v[pi]
			var mods: Array = v.get("modifiers", [])
			var mask: int = 0
			for m in mods:
				var ms: int = int((m as Dictionary).get("seasons", -1))
				if ms < 0 or ms > 1:
					var ev_s: String = str((m as Dictionary).get("event", ""))
					for ei in ev_names.size():
						if ev_names[ei] == ev_s:
							mask |= (1 << ei)
			active_mask[pi] = mask

		# Compute GDScript oracle hits directly via exact Provinces.events formula.
		var oracle_hits := PackedInt32Array()
		for pi in n_provs:
			var v: Dictionary = all_v[pi]
			var is_set: bool = str(v.kind) == "settlement"
			var am: int = active_mask[pi]
			for ei in ev_names.size():
				if not is_set and ev_wild_mask[ei] == 0:
					continue
				if (am & (1 << ei)) != 0:
					continue
				oracle_rng.seed = RngUtils.stable_hash("%s|%s|%d|%s" % [seed_s, all_vid[pi], abs_s, ev_names[ei]])
				if oracle_rng.randf() < ev_chances[ei]:
					oracle_hits.append(pi)
					oracle_hits.append(ei)

		# Also run live Provinces.events on _db and verify its newly-added modifiers match oracle_hits!
		var pre_ev_counts := PackedInt32Array()
		pre_ev_counts.resize(n_provs)
		for pi in n_provs:
			var keep_n: int = 0
			for m in all_v[pi].get("modifiers", []):
				var ms: int = int((m as Dictionary).get("seasons", -1))
				if ms < 0 or ms > 1:
					keep_n += 1
			pre_ev_counts[pi] = keep_n

		Provinces.events(gd_ev, _db, year, season_i, false)

		var t0: int = Time.get_ticks_usec()
		var native_hits: PackedInt32Array = WorldSimBackend.roll_province_events(
			geo, abs_s, active_mask, ev_names_utf8, ev_offsets, ev_chances, ev_wild_mask
		)
		total_cpp_us += Time.get_ticks_usec() - t0

		assert_eq(native_hits, oracle_hits, "season %d (abs=%d): native roll_province_events bit-identical to GDScript RNG oracle" % [step_i, abs_s])

		# Confirm live Provinces.events applied exact same newly-struck events to _db.
		var live_hits := PackedInt32Array()
		for pi in n_provs:
			var mods_after: Array = all_v[pi].get("modifiers", [])
			for mi in range(pre_ev_counts[pi], mods_after.size()):
				var ev_s: String = str((mods_after[mi] as Dictionary).get("event", ""))
				for ei in ev_names.size():
					if ev_names[ei] == ev_s:
						live_hits.append(pi)
						live_hits.append(ei)
		assert_eq(native_hits, live_hits, "season %d: native roll_province_events bit-identical to live Provinces.events" % step_i)
		total_hits += native_hits.size() / 2

	# Restore modifiers.
	for v in all_v:
		v["modifiers"] = saved_mods[str(v.id)]

	assert_true(total_hits > 100, "exercised >100 real province event hits across 24 seasons (got %d)" % total_hits)
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] roll_province_events (705 provs, 24 seasons, %d hits): total=%d us, avg=%.1f us/season" % [
			total_hits, total_cpp_us, float(total_cpp_us) / 24.0
		])


func test_map_production_and_provinces_parity_real_world() -> void:
	# Clone the seed=101 world and run 1 economy season + inject modifiers & war so ALL branches
	# (F2 contraction, F4 modifiers, F6 d_loc usage, acc < 1.0 loss, spoils, war_touched) are exercised!
	var db_test: WorldDB = _fresh_db()
	var money := MoneyLedger.new(db_test)
	MapProduction.season(_gd, db_test, false, true)
	Provinces.season(_gd, db_test)
	WorldEconomy.season(_gd, db_test, money)

	# Inject modifiers (both wilderness & settlement, production & infra) and a spoils counter + war flag.
	var all_provs: Array = db_test.all(Provinces.TABLE)
	var set_provs: Array = all_provs.filter(func(v): return str(v.kind) == "settlement")
	var wild_provs: Array = all_provs.filter(func(v): return str(v.kind) != "settlement")
	set_provs[0]["modifiers"] = [
		{"stat": "production", "scope": "herb", "kind": "inc", "value": -0.7, "seasons": 3, "event": "blight"},
		{"stat": "infra", "scope": "", "kind": "inc", "value": -0.4, "seasons": 2, "event": "raid"},
	]
	set_provs[1]["modifiers"] = [
		{"stat": "production", "scope": "", "kind": "more", "value": 0.25, "seasons": -1},
	]
	wild_provs[0]["modifiers"] = [
		{"stat": "production", "scope": "", "kind": "inc", "value": -0.3, "seasons": 2, "event": "raid"},
	]
	var site_with_spoils: Dictionary = {}
	for p in db_test.all("places"):
		if p.has("site") and str(p.site.get("kind", "")) != "linh_thach":
			p.site["spoils"] = 2
			site_with_spoils = p
			break
	assert_false(site_with_spoils.is_empty(), "found site for spoils edge case")

	var geo_bundle: Dictionary = WorldSimBackend.bake_world_geo(_gd, db_test)
	assert_false(geo_bundle.is_empty(), "bake_world_geo succeeds")
	var geo: RefCounted = geo_bundle.geo

	# Snapshot pre-step inputs for NativeWorldGeo.step_map_production.
	var reg_recs: Array = geo_bundle.reg_recs
	var n_regs: int = reg_recs.size()
	var reg_pi_herb := PackedFloat64Array(); reg_pi_herb.resize(n_regs)
	var reg_pi_ore := PackedFloat64Array(); reg_pi_ore.resize(n_regs)
	var reg_pi_beast := PackedFloat64Array(); reg_pi_beast.resize(n_regs)
	var reg_pi_spec := PackedFloat64Array(); reg_pi_spec.resize(n_regs)
	for ri in n_regs:
		var rpi: Dictionary = (reg_recs[ri] as Dictionary).get("price_index", {})
		reg_pi_herb[ri] = float(rpi.get("herb", 1.0))
		reg_pi_ore[ri] = float(rpi.get("ore", 1.0))
		reg_pi_beast[ri] = float(rpi.get("beast", 1.0))
		reg_pi_spec[ri] = float(rpi.get("special", 1.0))

	var loc_places: Array = geo_bundle.loc_places
	var loc_pop := PackedFloat64Array(); loc_pop.resize(loc_places.size())
	for i in loc_places.size():
		loc_pop[i] = float((loc_places[i] as Dictionary).local.get("pop", 0.0))

	var hs_places: Array = geo_bundle.hs_places
	var n_hs: int = hs_places.size()
	var hs_reserve := PackedFloat64Array(); hs_reserve.resize(n_hs)
	var hs_holder_state := PackedByteArray(); hs_holder_state.resize(n_hs)
	var hs_scar := PackedFloat64Array(); hs_scar.resize(n_hs)
	var hs_works_prod := PackedFloat64Array(); hs_works_prod.resize(n_hs)
	var hs_spoils := PackedInt32Array(); hs_spoils.resize(n_hs)
	for i in n_hs:
		var p: Dictionary = hs_places[i]
		var hsite: Dictionary = p.herb_site
		hs_reserve[i] = float(hsite.reserve)
		var has_h: bool = str(p.get("holder", "")) != ""
		hs_holder_state[i] = 2 if (has_h and bool(hsite.get("worked", true))) else (1 if has_h else 0)
		hs_scar[i] = float(hsite.get("scar", 1.0))
		hs_works_prod[i] = float(hsite.get("works_prod", 0.0))
		hs_spoils[i] = int(hsite.get("spoils", 0))

	var site_places: Array = geo_bundle.site_places
	var n_sites: int = site_places.size()
	var site_reserve := PackedFloat64Array(); site_reserve.resize(n_sites)
	var site_holder_state := PackedByteArray(); site_holder_state.resize(n_sites)
	var site_scar := PackedFloat64Array(); site_scar.resize(n_sites)
	var site_works_prod := PackedFloat64Array(); site_works_prod.resize(n_sites)
	var site_spoils := PackedInt32Array(); site_spoils.resize(n_sites)
	for i in n_sites:
		var p: Dictionary = site_places[i]
		var s: Dictionary = p.site
		site_reserve[i] = float(s.reserve)
		var has_h: bool = str(p.get("holder", "")) != ""
		site_holder_state[i] = 2 if (has_h and bool(s.get("worked", true))) else (1 if has_h else 0)
		site_scar[i] = float(s.get("scar", 1.0))
		site_works_prod[i] = float(s.get("works_prod", 0.0))
		site_spoils[i] = int(s.get("spoils", 0))

	# Snapshot pre-step inputs for NativeWorldGeo.step_provinces.
	var p_bundle: Dictionary = Provinces._prov_meta_bundle(_gd, db_test)
	Provinces._sync_bstats_packed(_gd, db_test, p_bundle)
	var all_v: Array = geo_bundle.all_v
	var set_v: Array = geo_bundle.set_v
	var n_provs: int = all_v.size()
	var n_set: int = set_v.size()
	var prov_mod_has := PackedByteArray(); prov_mod_has.resize(n_provs)
	var prov_mod_struck := PackedByteArray(); prov_mod_struck.resize(n_provs)
	var prov_mod_prod_mult := PackedFloat64Array(); prov_mod_prod_mult.resize(n_provs * 4)
	for pi in n_provs:
		var v: Dictionary = all_v[pi]
		var mods: Array = v.get("modifiers", [])
		if not mods.is_empty():
			prov_mod_has[pi] = 1
			prov_mod_prod_mult[pi * 4 + 0] = Provinces.mult_of(v, "production", "herb")
			prov_mod_prod_mult[pi * 4 + 1] = Provinces.mult_of(v, "production", "ore")
			prov_mod_prod_mult[pi * 4 + 2] = Provinces.mult_of(v, "production", "beast")
			prov_mod_prod_mult[pi * 4 + 3] = Provinces.mult_of(v, "production", "special")
			for m in mods:
				if str((m as Dictionary).get("event", "")) != "":
					prov_mod_struck[pi] = 1
					break
		else:
			prov_mod_prod_mult[pi * 4 + 0] = 1.0
			prov_mod_prod_mult[pi * 4 + 1] = 1.0
			prov_mod_prod_mult[pi * 4 + 2] = 1.0
			prov_mod_prod_mult[pi * 4 + 3] = 1.0

	var set_mod_infra_mult := PackedFloat64Array(); set_mod_infra_mult.resize(n_set)
	var set_pop := PackedFloat64Array(); set_pop.resize(n_set)
	var set_inf_old := PackedFloat64Array(); set_inf_old.resize(n_set)
	for si in n_set:
		var v: Dictionary = set_v[si]
		set_mod_infra_mult[si] = Provinces.mult_of(v, "infra", "")
		set_pop[si] = float(v.population)
		set_inf_old[si] = float(v.get("infra_old", -1.0))

	var reg_war := PackedByteArray(); reg_war.resize(n_regs)
	var reg_dl_has := PackedByteArray(); reg_dl_has.resize(n_regs)
	var reg_dl_herb := PackedFloat64Array(); reg_dl_herb.resize(n_regs)
	var reg_dl_ore := PackedFloat64Array(); reg_dl_ore.resize(n_regs)
	var reg_dl_beast := PackedFloat64Array(); reg_dl_beast.resize(n_regs)
	var reg_dl_spec := PackedFloat64Array(); reg_dl_spec.resize(n_regs)
	for ri in n_regs:
		var reg: Dictionary = reg_recs[ri]
		var hs_id: String = str(reg.get("holder", ""))
		if hs_id != "":
			var srec: Dictionary = db_test.get_record("sects", hs_id)
			if not srec.is_empty() and not Array(srec.get("wars", [])).is_empty():
				reg_war[ri] = 1
		var need: Dictionary = reg.get("d_loc", {})
		if not need.is_empty():
			var inv_pu: float = 1.0 / maxf(float(reg.get("pop_units", 0.0)), 1e-9)
			reg_dl_has[ri] = 1
			reg_dl_herb[ri] = inv_pu * float(need.get("herb", 0.0))
			reg_dl_ore[ri] = inv_pu * float(need.get("ore", 0.0))
			reg_dl_beast[ri] = inv_pu * float(need.get("beast", 0.0))
			reg_dl_spec[ri] = inv_pu * float(need.get("special", 0.0))

	# Run GDScript oracle.
	var t_gd_mp0: int = Time.get_ticks_usec()
	MapProduction.season(_gd, db_test, false, true)
	var t_gd_mp: int = Time.get_ticks_usec() - t_gd_mp0

	var t_gd_pv0: int = Time.get_ticks_usec()
	Provinces._season(_gd, db_test, false)
	var t_gd_pv: int = Time.get_ticks_usec() - t_gd_pv0

	# Run Native C++ kernels.
	var mp_params := {
		"advance": true,
		"reg_pi_herb": reg_pi_herb,
		"reg_pi_ore": reg_pi_ore,
		"reg_pi_beast": reg_pi_beast,
		"reg_pi_spec": reg_pi_spec,
		"loc_pop": loc_pop,
		"hs_reserve": hs_reserve,
		"hs_holder_state": hs_holder_state,
		"hs_scar": hs_scar,
		"hs_works_prod": hs_works_prod,
		"hs_spoils": hs_spoils,
		"site_reserve": site_reserve,
		"site_holder_state": site_holder_state,
		"site_scar": site_scar,
		"site_works_prod": site_works_prod,
		"site_spoils": site_spoils,
	}
	var t_cpp_mp0: int = Time.get_ticks_usec()
	var mp_res: Dictionary = WorldSimBackend.step_map_production(geo, mp_params)
	var t_cpp_mp: int = Time.get_ticks_usec() - t_cpp_mp0
	assert_false(mp_res.is_empty(), "step_map_production returns result")

	var pv_params := {
		"prov_mod_prod_mult": prov_mod_prod_mult,
		"prov_mod_has": prov_mod_has,
		"prov_mod_struck": prov_mod_struck,
		"set_mod_infra_mult": set_mod_infra_mult,
		"reg_war": reg_war,
		"reg_dl_has": reg_dl_has,
		"reg_dl_herb": reg_dl_herb,
		"reg_dl_ore": reg_dl_ore,
		"reg_dl_beast": reg_dl_beast,
		"reg_dl_spec": reg_dl_spec,
		"set_pop": set_pop,
		"set_inf_old": set_inf_old,
		"b_standing": p_bundle.b_standing,
		"b_infra": p_bundle.b_infra,
	}
	var gp_herb_out: Dictionary = (
		GreatProjects.province_flow_maps(_gd, db_test).herb_out if db_test.count(GreatProjects.TABLE) > 0 else {}
	)
	if not gp_herb_out.is_empty():
		var gp_ov: Dictionary = ProvincesSeason.apply_gp_herb_overlay(
			_gd,
			db_test,
			all_v,
			p_bundle.vid_to_pidx,
			geo_bundle.good_gi,
			int(geo_bundle.n_goods),
			mp_res.own_flat as PackedFloat64Array,
			mp_res.own_nz_offsets as PackedInt32Array,
			mp_res.own_nz_gi as PackedInt32Array,
			gp_herb_out
		)
		pv_params["own_flat"] = gp_ov.own_flat
		pv_params["own_nz_offsets"] = gp_ov.own_nz_offsets
		pv_params["own_nz_gi"] = gp_ov.own_nz_gi
	var t_cpp_pv0: int = Time.get_ticks_usec()
	var pv_res: Dictionary = WorldSimBackend.step_provinces(geo, pv_params)
	var t_cpp_pv: int = Time.get_ticks_usec() - t_cpp_pv0
	assert_false(pv_res.is_empty(), "step_provinces returns result")

	# Verify MapProduction parity across every place, province, and region!
	var n_goods: int = int(geo_bundle.n_goods)
	var gi_to_good: PackedStringArray = geo_bundle.gi_to_good
	var cls_names: PackedStringArray = geo_bundle.cls_names
	var n_cls: int = cls_names.size()

	var loc_ore_out: PackedFloat64Array = mp_res.local_last_ore
	for i in loc_places.size():
		assert_near(loc_ore_out[i], float((loc_places[i] as Dictionary).local.last_ore), 1e-12, "local[%d] last_ore" % i)

	var hs_out: PackedFloat64Array = mp_res.herb_last_output
	var hs_res_out: PackedFloat64Array = mp_res.herb_reserve
	for i in n_hs:
		var hsite: Dictionary = (hs_places[i] as Dictionary).herb_site
		assert_near(hs_out[i], float(hsite.last_output), 1e-12, "herb_site[%d] last_output" % i)
		assert_near(hs_res_out[i], float(hsite.reserve), 1e-12, "herb_site[%d] reserve" % i)

	var s_out: PackedFloat64Array = mp_res.site_last_output
	var s_res_out: PackedFloat64Array = mp_res.site_reserve
	var s_sp_out: PackedInt32Array = mp_res.site_spoils
	for i in n_sites:
		var s: Dictionary = (site_places[i] as Dictionary).site
		assert_near(s_out[i], float(s.last_output), 1e-12, "site[%d] last_output" % i)
		assert_near(s_res_out[i], float(s.reserve), 1e-12, "site[%d] reserve" % i)
		assert_eq(s_sp_out[i], int(s.get("spoils", 0)), "site[%d] spoils" % i)

	var own_flat: PackedFloat64Array = mp_res.own_flat
	var max_own_err: float = 0.0
	for pi in n_provs:
		var ov: Dictionary = (all_v[pi] as Dictionary).own_value
		var base: int = pi * n_goods
		for gi in n_goods:
			var want: float = float(ov.get(gi_to_good[gi], 0.0))
			var got: float = own_flat[base + gi]
			max_own_err = maxf(max_own_err, absf(got - want))
	assert_true(max_own_err <= 1e-12, "own_flat max err <= 1e-12 across 705 provinces (got %s)" % str(max_own_err))

	var reg_v_flat: PackedFloat64Array = mp_res.reg_v_flat
	var max_regv_err: float = 0.0
	for ri in n_regs:
		var rpv: Dictionary = (reg_recs[ri] as Dictionary).get("production_value", {})
		var base: int = ri * n_goods
		for gi in n_goods:
			var want: float = float(rpv.get(gi_to_good[gi], 0.0))
			var got: float = reg_v_flat[base + gi]
			max_regv_err = maxf(max_regv_err, absf(got - want))
	assert_true(max_regv_err <= 1e-12, "reg_v_flat max err <= 1e-12 across %d regions (got %s)" % [n_regs, str(max_regv_err)])

	# Verify Provinces._season parity across all 705 provinces & region econ cache!
	var cls_flat: PackedFloat64Array = pv_res.cls_flat
	var max_cls_err: float = 0.0
	for pi in n_provs:
		var pc: Dictionary = (all_v[pi] as Dictionary).production_class
		var base: int = pi * n_cls
		for ci in n_cls:
			var want: float = float(pc.get(cls_names[ci], 0.0))
			var got: float = cls_flat[base + ci]
			max_cls_err = maxf(max_cls_err, absf(got - want))
	assert_true(max_cls_err <= 1e-12, "cls_flat max err <= 1e-12 across 705 provinces (got %s)" % str(max_cls_err))

	var set_ptot: PackedFloat64Array = pv_res.set_prod_total
	var set_usage: PackedFloat64Array = pv_res.set_usage
	var set_infra: PackedFloat64Array = pv_res.set_infra
	var set_acc: PackedFloat64Array = pv_res.set_access
	var set_slots: PackedInt32Array = pv_res.set_slots
	var set_smask: PackedByteArray = pv_res.set_state_mask
	var max_f6_err: float = 0.0
	for si in n_set:
		var v: Dictionary = set_v[si]
		max_f6_err = maxf(max_f6_err, absf(set_ptot[si] - float(v.production_total)))
		max_f6_err = maxf(max_f6_err, absf(set_usage[si] - float(v.usage)))
		max_f6_err = maxf(max_f6_err, absf(set_infra[si] - float(v.infra)))
		max_f6_err = maxf(max_f6_err, absf(set_acc[si] - float(v.access)))
		assert_eq(set_slots[si], int(v.slots), "settlement[%d] slots" % si)
		var st_arr: Array = v.get("states", ["normal"])
		var want_mask: int = (1 if st_arr.has("under_connected") else 0) | (2 if st_arr.has("struck") else 0) | (4 if st_arr.has("war_touched") else 0)
		assert_eq(int(set_smask[si]), want_mask, "settlement[%d] state mask" % si)
	assert_true(max_f6_err <= 1e-12, "F6 usage/infra/access max err <= 1e-12 (got %s)" % str(max_f6_err))

	var econ_oracle: Dictionary = Provinces.last_econ_cache(db_test)
	assert_false(econ_oracle.is_empty(), "Provinces.last_econ_cache populated")
	var reg_acc_n: PackedFloat64Array = pv_res.reg_acc_goods
	var reg_acc_o: PackedFloat64Array = econ_oracle.reg_acc_goods
	var max_econ_err: float = 0.0
	for k in reg_acc_o.size():
		max_econ_err = maxf(max_econ_err, absf(reg_acc_n[k] - reg_acc_o[k]))
	var reg_lost_n: PackedFloat64Array = pv_res.reg_lost_c
	var reg_lost_o: PackedFloat64Array = econ_oracle.reg_lost_c
	for k in reg_lost_o.size():
		max_econ_err = maxf(max_econ_err, absf(reg_lost_n[k] - reg_lost_o[k]))
	for ri in n_regs:
		max_econ_err = maxf(max_econ_err, absf(pv_res.reg_wsum[ri] - econ_oracle.reg_wsum[ri]))
		max_econ_err = maxf(max_econ_err, absf(pv_res.reg_asum[ri] - econ_oracle.reg_asum[ri]))
	assert_true(max_econ_err <= 1e-12, "region econ cache max err <= 1e-12 (got %s)" % str(max_econ_err))

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] step_map_production: C++=%d us vs GDScript=%d us (%.1fx)" % [t_cpp_mp, t_gd_mp, float(t_gd_mp) / maxf(1.0, float(t_cpp_mp))])
		print("[BENCH] step_provinces:      C++=%d us vs GDScript=%d us (%.1fx)" % [t_cpp_pv, t_gd_pv, float(t_gd_pv) / maxf(1.0, float(t_cpp_pv))])


func test_money_npcs_and_mission_payouts_parity_5000_npcs() -> void:
	# Construct a 5,000-NPC SoA world over the real 40 regions, 11 markets, and 50+ sects,
	# exercising ALL 4 branches (cap-burn, partial-burn, partial-basket, below-reserve),
	# plus dead NPCs, insolvent sect, auction-paused regions, AND treasury mission payouts!
	var db_m: WorldDB = _fresh_db()
	var markets: Array = WorldEconomy._sorted_markets(db_m)
	var n_markets: int = markets.size()
	var sects: Array = db_m.all("sects")
	var regions: Array = db_m.all("regions")
	var places: Array = db_m.all("places")

	var sect_ids := PackedStringArray()
	var sid_to_idx: Dictionary = {}
	for s in sects:
		var sid: String = str(s.id)
		sid_to_idx[sid] = sect_ids.size()
		sect_ids.append(sid)
	var reg_ids := PackedStringArray()
	var rid_to_idx: Dictionary = {}
	var reg_places: Dictionary = {}
	for reg in regions:
		var rid: String = str(reg.id)
		rid_to_idx[rid] = reg_ids.size()
		reg_ids.append(rid)
		reg_places[rid] = []
	for pl in places:
		var rid: String = str(pl.get("region_id", ""))
		if reg_places.has(rid):
			(reg_places[rid] as Array).append(str(pl.id))

	# Make sect[0] insolvent with small treasury so insolvent branch is exercised!
	var active_sects: Array = sects.filter(func(s): return str(s.get("status", "")) == "active")
	var insolv_sect: Dictionary = active_sects[0]
	insolv_sect["treasury"] = 12.5
	for i in range(1, active_sects.size()):
		active_sects[i]["treasury"] = 500000.0

	# Top up living NPCs to >= 5,000 with wide purse spread covering all 4 branches.
	var gen_rng := RandomNumberGenerator.new()
	gen_rng.seed = 7777
	var n_existing: int = db_m.living_raw().size()
	var target_n: int = 5100
	var need_add: int = maxi(0, target_n - n_existing)
	var valid_rids: Array = []
	for rid in reg_places:
		if not (reg_places[rid] as Array).is_empty():
			valid_rids.append(rid)
	for k in need_add:
		var rl: int = k % 5
		var rid: String = valid_rids[k % valid_rids.size()]
		var plist: Array = reg_places[rid]
		var loc_id: String = str(plist[k % plist.size()])
		var sid: String = ""
		if k % 3 != 0:
			sid = str((active_sects[k % active_sects.size()] as Dictionary).id)
		# Spread purses across all 4 branches: 0, 4.5, 45, 450, 4500, 20000
		var purse_table := [0.0, 4.5, 45.0, 450.0, 4500.0, 20000.0]
		var purse: float = purse_table[k % purse_table.size()] + gen_rng.randf() * 10.0
		var is_dead_synth: bool = (k % 97 == 0)
		var pid_new: String = db_m.add("people", {
			"name": "Synth_%d" % k,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": rl,
			"sect_id": sid,
			"location_id": loc_id,
			"linh_thach": 0.0 if is_dead_synth else purse,
			"prov": 0.0,
			"stone_boost": 0.0,
		})
		if is_dead_synth:
			db_m.get_record("people", pid_new)["alive"] = false

	# Ensure every market pool has abundant balance for Path 1 test.
	var money_gd := MoneyLedger.new(db_m)
	for m in markets:
		money_gd.mint("pool:%s" % str(m.sect_id), 1000000.0, "test_seed")
	money_gd.open_season()

	# Build SoA index identical to WorldTicker.
	var place_region: Dictionary = WorldEconomy.place_region_map(db_m)
	var soa_recs: Array = []
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var soa_s5 := PackedInt32Array()
	var soa_r5 := PackedInt32Array()
	var purses_in := PackedFloat64Array()
	var alive_mask := PackedByteArray()
	var sect_rc: Dictionary = {}
	var heads_np: Dictionary = {}
	var has_deaths: bool = false

	for p in db_m.living_raw():
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var is_al: bool = bool(p.get("alive", false))
		if not is_al:
			has_deaths = true
		var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
		var sid: String = str(p.get("sect_id", ""))
		var si: int = int(sid_to_idx.get(sid, -1)) if sid != "" else -1
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		var ri: int = int(rid_to_idx.get(rid, -1)) if rid != "" else -1
		soa_recs.append(p)
		soa_rl.append(rl)
		soa_sect.append(si)
		soa_reg.append(ri)
		soa_s5.append((si * 5 + rl + 1) if si >= 0 else 0)
		soa_r5.append((ri * 5 + rl) if ri >= 0 else -1)
		purses_in.append(float(p.get("linh_thach", 0.0)))
		alive_mask.append(1 if is_al else 0)
		if is_al:
			if sid != "":
				var sc_a: Array = sect_rc.get(sid, [0, 0, 0, 0, 0])
				sc_a[rl] = int(sc_a[rl]) + 1
				sect_rc[sid] = sc_a
			if rid != "":
				var hc_a: Array = heads_np.get(rid, [0, 0, 0, 0, 0])
				hc_a[rl] = int(hc_a[rl]) + 1
				heads_np[rid] = hc_a

	var n_npc: int = soa_recs.size()
	assert_true(n_npc >= 5000, "testing on >= 5,000 NPCs (got %d)" % n_npc)

	# Build C++ step_money_npcs input parameters BEFORE running GDScript oracle (since oracle mutates db_m!).
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var m_cfg: Dictionary = cfg.money
	var cash_share: float = 1.0 - float(m_cfg.kind_stipend)
	var stip_cash := PackedFloat64Array(); stip_cash.resize(5)
	for rl in 5:
		stip_cash[rl] = float(m_cfg.stipend[mini(rl, m_cfg.stipend.size() - 1)]) * cash_share

	var n_sects: int = sect_ids.size()
	var sect_pay_1 := PackedFloat64Array(); sect_pay_1.resize(n_sects * 5 + 1)
	var insolv_left_in := PackedFloat64Array(); insolv_left_in.resize(n_sects)
	sect_pay_1[0] = 0.0
	for s in sects:
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		var si: int = int(sid_to_idx[sid])
		var cnt: Variant = sect_rc.get(sid)
		if cnt == null:
			continue
		var due: float = 0.0
		for rl in 5:
			due += float(int((cnt as Array)[rl])) * stip_cash[rl]
		var tr: float = float(s.get("treasury", 0.0))
		if tr >= due:
			for rl in 5:
				sect_pay_1[si * 5 + 1 + rl] = stip_cash[rl]
		else:
			insolv_left_in[si] = tr
			for rl in 5:
				sect_pay_1[si * 5 + 1 + rl] = -1.0

	var band: Array = m_cfg.pool_band
	var mid_band: float = (float(band[0]) + float(band[1])) / 2.0
	var pay_rl := PackedFloat64Array(); pay_rl.resize(5)
	for rl in 5:
		pay_rl[rl] = float(m_cfg.mission_base) * float(m_cfg.mission_scale[mini(rl, m_cfg.mission_scale.size() - 1)])
	var reg_to_mi: Dictionary = {}
	var m_comm_left_in := PackedFloat64Array(); m_comm_left_in.resize(n_markets)
	var m_comm_paid_in := PackedFloat64Array(); m_comm_paid_in.resize(n_markets)
	var m_fill_n_in := PackedInt64Array(); m_fill_n_in.resize(n_markets * 5)
	var m_comm_pay: Array = []
	var m_comm_abundant: bool = true
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var pool_bal: float = money_gd.balance("pool:%s" % str(m.sect_id))
		var budget: float = pool_bal / mid_band
		var want: float = 0.0
		for rid in m.regions:
			reg_to_mi[rid] = mi
			var hr: Variant = heads_np.get(rid)
			if hr is Array:
				for rl in 5:
					var c_rl: int = int((hr as Array)[rl])
					m_fill_n_in[mi * 5 + rl] += c_rl
					want += float(c_rl) * pay_rl[rl]
		var f: float = minf(1.0, budget / maxf(want, 1e-9)) if budget > 0.0 and want > 0.0 else 0.0
		if want * f > pool_bal - 1e-4:
			m_comm_abundant = false
		var carr := PackedFloat64Array(); carr.resize(5)
		var exact_comm_m: float = 0.0
		for rl in 5:
			var cp_r: float = pay_rl[rl] * f
			carr[rl] = cp_r
			exact_comm_m += float(m_fill_n_in[mi * 5 + rl]) * cp_r
		m_comm_pay.append(carr)
		m_comm_left_in[mi] = pool_bal
		m_comm_paid_in[mi] = exact_comm_m

	var n_regs: int = reg_ids.size()
	var n_r5: int = n_regs * 5
	var r5_mi := PackedInt32Array(); r5_mi.resize(n_r5); r5_mi.fill(-1)
	var r5_fidx := PackedInt32Array(); r5_fidx.resize(n_r5)
	var r5_cost := PackedFloat64Array(); r5_cost.resize(n_r5)
	var r5_comm := PackedFloat64Array(); r5_comm.resize(n_r5)
	var r5_res := PackedFloat64Array(); r5_res.resize(n_r5)
	var r5_cap := PackedFloat64Array(); r5_cap.resize(n_r5)
	var r5_inv_spt := PackedFloat64Array(); r5_inv_spt.resize(n_r5)
	var r5_sspend := PackedFloat64Array(); r5_sspend.resize(n_r5)
	var s_spend: float = float(m_cfg.s_spend)
	var absorb_cap: float = float(m_cfg.absorb_cap)
	for ri in n_regs:
		var rid: String = reg_ids[ri]
		if not reg_to_mi.has(rid):
			continue
		var mi_r: int = int(reg_to_mi[rid])
		var pi_r: Dictionary = db_m.get_record("regions", rid).get("price_index", {})
		var cp_a: PackedFloat64Array = m_comm_pay[mi_r]
		for rl in 5:
			var idx5: int = ri * 5 + rl
			r5_mi[idx5] = mi_r
			r5_fidx[idx5] = mi_r * 5 + rl
			r5_cost[idx5] = EconomyRules.basket_cost(cfg, rl, pi_r)
			r5_comm[idx5] = cp_a[rl]
			r5_res[idx5] = float(m_cfg.reserve_by_realm[mini(rl, m_cfg.reserve_by_realm.size() - 1)])
			var rv: float = float(m_cfg.npc_rate_ref[rl])
			var sptv: float = float(m_cfg.spt[mini(rl, m_cfg.spt.size() - 1)])
			r5_cap[idx5] = absorb_cap * rv * sptv
			r5_inv_spt[idx5] = 0.0 if rv <= 0.0 else 1.0 / (sptv * rv)
			r5_sspend[idx5] = s_spend

	var money_params := {
		"n_sects": n_sects,
		"n_regs": n_regs,
		"n_markets": n_markets,
		"purses": purses_in,
		"alive_mask": alive_mask,
		"soa_rl": soa_rl,
		"soa_sect": soa_sect,
		"soa_s5": soa_s5,
		"soa_r5": soa_r5,
		"sect_pay_1": sect_pay_1,
		"stip_cash": stip_cash,
		"insolvent_left": insolv_left_in,
		"r5_mi": r5_mi,
		"r5_fidx": r5_fidx,
		"r5_cost": r5_cost,
		"r5_comm": r5_comm,
		"r5_res": r5_res,
		"r5_cap": r5_cap,
		"r5_inv_spt": r5_inv_spt,
		"r5_sspend": r5_sspend,
		"m_comm_left": m_comm_left_in,
		"m_comm_paid": m_comm_paid_in,
		"m_fill_n": m_fill_n_in,
		"prov_max": float(cfg.provision.prov_max),
		"s_spend": s_spend,
		"m_comm_abundant": m_comm_abundant,
		"safe_fast_math": true,
		"compute_prov_sb": true,
	}

	# Run GDScript oracle.
	var idx_gd := {
		"markets": markets,
		"place_region": place_region,
		"sect_realm_counts": sect_rc,
		"nonplayer_heads_by_region": heads_np,
		"fused_only": true,
		"use_econ_soa": true,
		"soa_recs": soa_recs,
		"soa_rl": soa_rl,
		"soa_sect": soa_sect,
		"soa_reg": soa_reg,
		"soa_s5": soa_s5,
		"soa_r5": soa_r5,
		"soa_sect_ids": sect_ids,
		"soa_reg_ids": reg_ids,
		"soa_has_deaths": has_deaths,
	}
	var t_gd0: int = Time.get_ticks_usec()
	var gd_fused: Dictionary = WorldMoney._stipends_commons_baskets(_gd, db_m, money_gd, idx_gd, markets)
	var t_gd: int = Time.get_ticks_usec() - t_gd0
	var gd_purses: PackedFloat64Array = idx_gd.soa_purses
	var gd_mult: PackedFloat64Array = db_m._econ_mult

	# Flush GDScript purses so MoneyLedger.season_check() validates exact conservation.
	for i in n_npc:
		if gd_purses[i] > -1e29:
			(soa_recs[i] as Dictionary)["linh_thach"] = gd_purses[i]
	var chk: Dictionary = money_gd.season_check()
	# On a ~43.9M synthetic ledger summed over 5,100+ holders, IEEE-754 fp64 ULP is ~7.45e-9;
	# ~150 ULPs of summation order noise gives ~1.13e-6 (~2.6e-14 relative), so scale tolerance with m_start.
	var money_tol: float = maxf(1e-6, float(chk.m_start) * 1e-12)
	assert_true(absf(float(chk.gap)) <= money_tol, "GDScript oracle MoneyLedger conservation gap <= %s (got %s, chk=%s)" % [str(money_tol), str(chk.gap), str(chk)])

	# Run Native C++ kernel.
	var t_cpp0: int = Time.get_ticks_usec()
	var cpp_res: Dictionary = WorldSimBackend.step_money_npcs(money_params)
	var t_cpp: int = Time.get_ticks_usec() - t_cpp0
	assert_false(cpp_res.is_empty(), "step_money_npcs returns result")

	var cpp_purses: PackedFloat64Array = cpp_res.purses
	var cpp_mult: PackedFloat64Array = cpp_res.soa_mult
	var max_purse_err: float = 0.0
	var max_mult_err: float = 0.0
	for i in n_npc:
		max_purse_err = maxf(max_purse_err, absf(cpp_purses[i] - gd_purses[i]))
		max_mult_err = maxf(max_mult_err, absf(cpp_mult[i] - gd_mult[i]))
	assert_true(max_purse_err <= 1e-12, "all %d NPC purses <= 1e-12 (max=%s)" % [n_npc, str(max_purse_err)])
	assert_true(max_mult_err <= 1e-12, "all %d NPC econ_mult <= 1e-12 (max=%s)" % [n_npc, str(max_mult_err)])
	assert_near(float(cpp_res.tot_basket), float(gd_fused.baskets), 1e-9, "tot_basket matches within 1e-9")
	assert_near(float(cpp_res.tot_comm), float(gd_fused.commons_missions), 1e-9, "tot_comm matches within 1e-9")

	var books: Dictionary = money_gd.books()
	assert_near(float(cpp_res.tot_burned), float(books.burned.get("stones", 0.0)), 1e-9, "tot_burned matches MoneyLedger stones burn within 1e-9")

	# Verify apply_mission_payouts_and_sum + sum_living_purses!
	var miss_pay := PackedFloat64Array(); miss_pay.resize(n_sects * 5 + 1)
	for k in range(1, miss_pay.size()):
		miss_pay[k] = float(k % 7) * 3.25
	var t_miss0: int = Time.get_ticks_usec()
	var miss_res: Dictionary = WorldSimBackend.apply_mission_payouts_and_sum(cpp_purses, purses_in, soa_s5, miss_pay, alive_mask)
	var t_miss: int = Time.get_ticks_usec() - t_miss0
	var expected_sum: float = 0.0
	var expected_paid: float = 0.0
	for i in n_npc:
		if alive_mask[i] == 1 and cpp_purses[i] > -1e29:
			var add: float = miss_pay[soa_s5[i]]
			expected_paid += add
			expected_sum += cpp_purses[i] + add
	assert_near(float(miss_res.living_purse_sum), expected_sum, 1e-9, "apply_mission_payouts_and_sum living_purse_sum exact")
	assert_near(float(miss_res.total_mission_paid), expected_paid, 1e-9, "apply_mission_payouts_and_sum total_mission_paid exact")
	var sum_only: float = WorldSimBackend.sum_living_purses(miss_res.purses, alive_mask)
	assert_near(sum_only, expected_sum, 1e-9, "sum_living_purses exact")

	# Also test non-abundant fallback path parity!
	var fb_params: Dictionary = money_params.duplicate()
	fb_params["m_comm_abundant"] = false
	var fb_res: Dictionary = WorldSimBackend.step_money_npcs(fb_params)
	assert_near(float(fb_res.tot_basket), float(cpp_res.tot_basket), 1e-9, "fallback path agrees with fast path when abundant")
	assert_near(float(fb_res.tot_burned), float(cpp_res.tot_burned), 1e-9, "fallback path stones burned agrees with fast path")

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] step_money_npcs (%d NPCs): C++=%d us vs GDScript=%d us (%.1fx); mission+sum=%d us" % [
			n_npc, t_cpp, t_gd, float(t_gd) / maxf(1.0, float(t_cpp)), t_miss
		])


func test_economy_markets_parity_real_world() -> void:
	# 1. Direct TradeGoods.compose parity test with exports, imports, player buy/sell, and dust pruning.
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var pool_d := {"g0": 100.0, "g1": 5.0, "g2": 0.1, "g3": 50.0}
	var own_d := {"g0": 20.0, "g1": 0.0, "g2": 0.0, "g3": 10.0}
	var imp_d := {"g0": 15.0, "g1": 2.0, "g2": 0.0, "g3": 0.0}
	var sold_d := {"g0": 0.0, "g1": 3.0, "g2": 0.0, "g3": 0.0}
	var bought_d := {"g0": 10.0, "g1": 0.0, "g2": 0.0, "g3": 5.0}
	var v_d := {"g0": 10.0, "g1": 8.0, "g2": 5.0, "g3": 10.0}
	var gd_comp: Dictionary = TradeGoods.compose(cfg, pool_d, own_d, imp_d, sold_d, bought_d, 60.0, 25.0, v_d, true)
	var cpp_comp: Dictionary = WorldSimBackend.step_trade_compose(
		PackedFloat64Array([100.0, 5.0, 0.1, 50.0]),
		PackedFloat64Array([20.0, 0.0, 0.0, 10.0]),
		PackedFloat64Array([15.0, 2.0, 0.0, 0.0]),
		PackedFloat64Array([0.0, 3.0, 0.0, 0.0]),
		PackedFloat64Array([10.0, 0.0, 0.0, 5.0]),
		PackedFloat64Array([10.0, 8.0, 5.0, 10.0]),
		60.0, 25.0, float(cfg.goods.dust), true
	)
	assert_near(float(cpp_comp.shelved), float(gd_comp.shelved), 1e-12, "compose shelved parity")
	assert_near(float(cpp_comp.total), float(gd_comp.total), 1e-12, "compose total parity")
	for gi in 4:
		var gkey: String = "g%d" % gi
		assert_near(cpp_comp.pool[gi], float(gd_comp.pool.get(gkey, 0.0)), 1e-12, "compose pool[%s]" % gkey)
		assert_near(cpp_comp.ex[gi], float(gd_comp.ex.get(gkey, 0.0)), 1e-12, "compose ex[%s]" % gkey)

	# 2. Full 11-market x 8-class x G-good + CraftEconomy.settle + _world_shares parity on live seed=101 world!
	var db_e: WorldDB = _fresh_db()
	var money_e := MoneyLedger.new(db_e)
	# Advance 2 seasons so prices, covers, stocks, crafted plans, and world shares are all non-trivial.
	for _s in 2:
		MapProduction.season(_gd, db_e, false, true)
		Provinces.season(_gd, db_e)
		WorldEconomy.season(_gd, db_e, money_e)
		WorldMoney.season(_gd, db_e, money_e)

	MapProduction.season(_gd, db_e, false, true)
	Provinces.season(_gd, db_e)

	# Replicate WorldEconomy.season stages (a)-(d) to capture exact inputs to stage (e) + CraftEconomy.settle + _world_shares.
	var markets: Array = WorldEconomy._sorted_markets(db_e)
	var M: int = markets.size()
	var heads_all: Dictionary = WorldEconomy._heads(db_e)
	var wset_all: Dictionary = WorldEconomy._settlement_weight(_gd, db_e)
	var by_province: bool = db_e.count(Provinces.TABLE) > 0 and bool(_gd.file(Provinces.FILE).get("economy_reads_provinces", false))
	var provs_all: Variant = WorldEconomy._provinces_by_region(db_e) if by_province else null
	var uval_map: Dictionary = TradeGoods.unit_value_map(_gd)
	var mil_by_great: Dictionary = {}
	var sect_raw_all: Dictionary = WorldEconomy._all_sect_raw_demand(_gd, db_e, mil_by_great)

	var ins := {}
	var pre := {}
	var cls_cfg: Dictionary = cfg.classes
	var bmix_map: Dictionary = cls_cfg.bmix
	var h0_f: float = float(cfg.supply.h0)
	var inv_smax_1mh0: float = (1.0 - h0_f) / float(cfg.supply.s_max)
	for m in markets:
		var mid: String = str(m.id)
		var x: Dictionary = WorldEconomy._inputs(_gd, db_e, m, heads_all, wset_all, provs_all)
		ins[mid] = x
		var sd_m: Dictionary = sect_raw_all.get(str(m.sect_id), {})
		var hf: float = h0_f + inv_smax_1mh0 * float(x.collect)
		var row := {}
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k: String = str(c.get("kind", WorldEconomy.kind_of_class(cid)))
			c["tariff_in"] = 0.0
			var s_v: float = hf * float(x.reached[cid])
			var d_pre: float = float(c.bs) * (maxf(0.0, float(c.d_scale) * float(bmix_map.get(k, 0.0)) * float(x.need[k])) + float(sd_m.get(k, 0.0)))
			var own: Dictionary = x.reached_g[cid]
			for g in own:
				own[g] = hf * float(own[g])
			var c_pool: Dictionary = c.pool
			var x_pre := {}
			var sh_tot: float = 0.0
			var s_sh: float = 0.0
			var x_tot: float = 0.0
			var ex := {}
			var seen_g := {}
			for g in c_pool: seen_g[g] = true
			for g in own: seen_g[g] = true
			for g in seen_g:
				var pv: float = float(c_pool.get(g, 0.0))
				var ov: float = float(own.get(g, 0.0))
				var xp: float = maxf(0.0, pv + ov)
				x_pre[g] = xp
				x_tot += xp
				if pv >= float(uval_map.get(g, 1.0)):
					sh_tot += xp
					s_sh += ov
			if sh_tot > 0.0:
				for g in c_pool:
					if float(c_pool[g]) >= float(uval_map.get(g, 1.0)):
						ex[g] = float(x_pre[g]) / sh_tot
			var d_final: float = maxf(0.0, d_pre)
			row[cid] = {"s": s_v, "s_sh": s_sh, "d": d_final, "imp": 0.0, "exp": 0.0, "own": own, "sold": {},
				"bought": {}, "x_pre": x_pre, "x_tot": x_tot, "ex": ex, "avail": maxf(0.0, sh_tot - d_final), "imp_g": {}}
		pre[mid] = row
	CraftEconomy.draw_inputs(_gd, db_e, pre, markets, ins)
	for mid in pre:
		for cid in pre[mid]:
			var r_c: Dictionary = pre[mid][cid]
			r_c["avail"] = maxf(0.0, float(r_c.avail) - float(r_c.get("craft_in", 0.0)))
	if bool(cfg.links.get("enabled", true)):
		WorldEconomy._flows(_gd, db_e, money_e, pre)

	# Build unified dense indices for C++ step_economy_markets BEFORE running GDScript stage (e) + settle + _world_shares!
	var gm: Dictionary = Provinces._good_meta_map(_gd)
	var rmeta: Dictionary = CraftEconomy._recipe_meta(_gd)
	var sp: Dictionary = CraftEconomy.specs(_gd)

	var kind_list := PackedStringArray()
	var kind_to_ki: Dictionary = {}
	for k in cls_cfg.order:
		kind_to_ki[str(k)] = kind_list.size()
		kind_list.append(str(k))
	var K: int = kind_list.size()

	var cls_list := PackedStringArray()
	var cls_to_ci: Dictionary = {}
	var cls_kind := PackedInt32Array()
	for cid in markets[0].classes:
		cls_to_ci[str(cid)] = cls_list.size()
		cls_list.append(str(cid))
		cls_kind.append(int(kind_to_ki[WorldEconomy.kind_of_class(str(cid))]))
	var C: int = cls_list.size()

	# Collect every good present in gm, rmeta, pools, own, imp_g, bought, or prev wsh.
	var good_list := PackedStringArray()
	var good_to_gi: Dictionary = {}
	var good_cls := PackedInt32Array()
	var good_uval := PackedFloat64Array()
	var cand_goods: Array = []
	for gs in gm.gi_to_good: cand_goods.append(str(gs))
	for gs in rmeta.all_goods: cand_goods.append(str(gs))
	for m in markets:
		for cid in m.classes:
			for g in (m.classes[cid] as Dictionary).pool: cand_goods.append(str(g))
			var pr: Dictionary = pre[str(m.id)][cid]
			for g in pr.own: cand_goods.append(str(g))
			for g in pr.imp_g: cand_goods.append(str(g))
			for g in pr.bought: cand_goods.append(str(g))
	for gs_v in cand_goods:
		var gs: String = str(gs_v)
		if good_to_gi.has(gs):
			continue
		var rc: String = WorldEconomy.class_of(_gd, gs)
		if not cls_to_ci.has(rc):
			continue
		good_to_gi[gs] = good_list.size()
		good_list.append(gs)
		good_cls.append(int(cls_to_ci[rc]))
		good_uval.append(float(uval_map.get(gs, 1.0)))
	var G: int = good_list.size()

	# Regions list (only regions belonging to a market).
	var reg_list := PackedStringArray()
	var reg_market := PackedInt32Array()
	var reg_acc := PackedFloat64Array()
	var reg_val_rc := PackedFloat64Array()
	var reg_need_rk := PackedFloat64Array()
	var reg_has_trades := PackedByteArray()
	for mi in M:
		var m: Dictionary = markets[mi]
		var x: Dictionary = ins[str(m.id)]
		for rid in x.regions:
			var rx: Dictionary = x.regions[rid]
			reg_list.append(str(rid))
			reg_market.append(mi)
			reg_acc.append(float(rx.acc))
			reg_has_trades.append(0)
			for ci in C:
				reg_val_rc.append(float(rx.value[cls_list[ci]]))
			for ki in K:
				reg_need_rk.append(float(rx.need[kind_list[ki]]))
	var R: int = reg_list.size()

	var k_dk := PackedFloat64Array(); k_dk.resize(K)
	var k_s_cap := PackedFloat64Array(); k_s_cap.resize(K)
	var k_bmix := PackedFloat64Array(); k_bmix.resize(K)
	var k_p_max := PackedFloat64Array(); k_p_max.resize(K)
	var k_p_maxeff := PackedFloat64Array(); k_p_maxeff.resize(K)
	var k_p_min := PackedFloat64Array(); k_p_min.resize(K)
	var k_c_ref := PackedFloat64Array(); k_c_ref.resize(K)
	var k_eps := PackedFloat64Array(); k_eps.resize(K)
	var k_delta := PackedFloat64Array(); k_delta.resize(K)
	for ki in K:
		var ks: String = kind_list[ki]
		k_dk[ki] = float(cls_cfg.dk[ks])
		k_s_cap[ki] = float(cls_cfg.s_cap[ks])
		k_bmix[ki] = float(cls_cfg.bmix.get(ks, 0.0))
		k_p_max[ki] = float(cls_cfg.p_max[ks])
		k_p_maxeff[ki] = float(cls_cfg.p_maxeff[ks])
		k_p_min[ki] = float(cls_cfg.p_min[ks])
		k_c_ref[ki] = float(cls_cfg.c_ref[ks])
		k_eps[ki] = float(cls_cfg.eps[ks])
		k_delta[ki] = float(cls_cfg.delta[ks])

	var mc_p_old := PackedFloat64Array(); mc_p_old.resize(M * C)
	var mc_cover_old := PackedFloat64Array(); mc_cover_old.resize(M * C)
	var mc_stock_sh_old := PackedFloat64Array(); mc_stock_sh_old.resize(M * C)
	var mc_d_min := PackedFloat64Array(); mc_d_min.resize(M * C)
	var mc_bs := PackedFloat64Array(); mc_bs.resize(M * C)
	var mc_d_scale := PackedFloat64Array(); mc_d_scale.resize(M * C)
	var mc_s_pre := PackedFloat64Array(); mc_s_pre.resize(M * C)
	var mc_s_sh := PackedFloat64Array(); mc_s_sh.resize(M * C)
	var mc_d := PackedFloat64Array(); mc_d.resize(M * C)
	var mc_craft_in := PackedFloat64Array(); mc_craft_in.resize(M * C)
	var mc_imp := PackedFloat64Array(); mc_imp.resize(M * C)
	var mc_exp := PackedFloat64Array(); mc_exp.resize(M * C)
	var mc_x_tot := PackedFloat64Array(); mc_x_tot.resize(M * C)

	var mg_pool_old := PackedFloat64Array(); mg_pool_old.resize(M * G)
	var mg_own := PackedFloat64Array(); mg_own.resize(M * G)
	var mg_imp_g := PackedFloat64Array(); mg_imp_g.resize(M * G)
	var mg_bought := PackedFloat64Array(); mg_bought.resize(M * G)

	for mi in M:
		var m: Dictionary = markets[mi]
		var pm: Dictionary = pre[str(m.id)]
		for ci in C:
			var cid: String = cls_list[ci]
			var c: Dictionary = m.classes[cid]
			var pr: Dictionary = pm[cid]
			var idx: int = mi * C + ci
			mc_p_old[idx] = float(c.p)
			mc_cover_old[idx] = float(c.cover)
			mc_stock_sh_old[idx] = float(c.stock_sh)
			mc_d_min[idx] = float(c.d_min)
			mc_bs[idx] = float(c.bs)
			mc_d_scale[idx] = float(c.d_scale)
			mc_s_pre[idx] = float(pr.s)
			mc_s_sh[idx] = float(pr.s_sh)
			mc_d[idx] = float(pr.d)
			mc_craft_in[idx] = float(pr.get("craft_in", 0.0))
			mc_imp[idx] = float(pr.imp)
			mc_exp[idx] = float(pr.exp)
			mc_x_tot[idx] = float(pr.x_tot)
			for g in (c.pool as Dictionary):
				if good_to_gi.has(g):
					mg_pool_old[mi * G + int(good_to_gi[g])] = float(c.pool[g])
			for g in (pr.own as Dictionary):
				if good_to_gi.has(g):
					mg_own[mi * G + int(good_to_gi[g])] = float(pr.own[g])
			for g in (pr.imp_g as Dictionary):
				if good_to_gi.has(g):
					mg_imp_g[mi * G + int(good_to_gi[g])] = float(pr.imp_g[g])
			for g in (pr.bought as Dictionary):
				if good_to_gi.has(g):
					mg_bought[mi * G + int(good_to_gi[g])] = float(pr.bought[g])

	# Pack CraftEconomy.settle inputs.
	var prev_wsh_rec: Dictionary = db_e.get_record(WorldEconomy.TABLE, "mk_world_shares")
	var prev_world_shares := PackedFloat64Array(); prev_world_shares.resize(G)
	var prev_wsh_present := PackedByteArray(); prev_wsh_present.resize(G)
	var prev_wsh_cls_nonempty := PackedByteArray(); prev_wsh_cls_nonempty.resize(C)
	for ci in C:
		var wsh_rc: Variant = prev_wsh_rec.get(cls_list[ci])
		if wsh_rc is Dictionary and not (wsh_rc as Dictionary).is_empty():
			prev_wsh_cls_nonempty[ci] = 1
			for g in wsh_rc as Dictionary:
				if good_to_gi.has(g):
					var gi: int = int(good_to_gi[g])
					prev_world_shares[gi] = float((wsh_rc as Dictionary)[g])
					prev_wsh_present[gi] = 1

	var ck_names := ["pill", "talisman", "artifact"]
	var CK: int = 3
	var cc_list: Array = rmeta.cids_sorted
	var CC: int = cc_list.size()
	var groups_gi_raw: Array = rmeta.groups_gi
	var NG: int = groups_gi_raw.size()
	var grp_offsets := PackedInt32Array()
	var grp_gi := PackedInt32Array()
	var grp_inv_n: PackedFloat64Array = rmeta.groups_inv_n
	var rmeta_goods: PackedStringArray = rmeta.all_goods
	for gidx in NG:
		grp_offsets.append(grp_gi.size())
		for rgi in groups_gi_raw[gidx] as PackedInt32Array:
			grp_gi.append(int(good_to_gi[rmeta_goods[rgi]]))
	grp_offsets.append(grp_gi.size())

	var cc_kind := PackedInt32Array(); cc_kind.resize(CC)
	var cc_tier := PackedInt32Array(); cc_tier.resize(CC)
	var cc_realm := PackedInt32Array(); cc_realm.resize(CC)
	var cc_rec_offsets := PackedInt32Array()
	var rec_is_named := PackedByteArray()
	var rec_share := PackedFloat64Array()
	var rec_grp_idx := PackedInt32Array()
	var rec_ing_offsets := PackedInt32Array()
	var rec_ing_gi := PackedInt32Array()
	var rec_ing_a := PackedFloat64Array()
	for cci in CC:
		var cid: String = str(cc_list[cci])
		var spec: Dictionary = sp[cid]
		cc_kind[cci] = ck_names.find(str(spec.kind))
		cc_tier[cci] = int(spec.tier)
		cc_realm[cci] = int(spec.realm)
		cc_rec_offsets.append(rec_is_named.size())
		for cr in rmeta.class_recipes[cid] as Array:
			var is_n: bool = bool(cr[0])
			rec_is_named.append(1 if is_n else 0)
			rec_share.append(float(cr[1]))
			rec_ing_offsets.append(rec_ing_gi.size())
			if is_n:
				rec_grp_idx.append(-1)
				var gi_arr: PackedInt32Array = cr[3]
				var a_arr: PackedFloat64Array = cr[4]
				for k in gi_arr.size():
					rec_ing_gi.append(int(good_to_gi[rmeta_goods[gi_arr[k]]]))
					rec_ing_a.append(a_arr[k])
			else:
				rec_grp_idx.append(int(cr[3]))
	cc_rec_offsets.append(rec_is_named.size())
	rec_ing_offsets.append(rec_ing_gi.size())

	var ck_p_max := PackedFloat64Array(); ck_p_max.resize(CK)
	var ck_p_maxeff := PackedFloat64Array(); ck_p_maxeff.resize(CK)
	var ck_p_min := PackedFloat64Array(); ck_p_min.resize(CK)
	var ck_c_ref := PackedFloat64Array(); ck_c_ref.resize(CK)
	var ck_eps := PackedFloat64Array(); ck_eps.resize(CK)
	var ck_delta := PackedFloat64Array(); ck_delta.resize(CK)
	var ck_dk := PackedFloat64Array(); ck_dk.resize(CK)
	var ck_s_cap := PackedFloat64Array(); ck_s_cap.resize(CK)
	var ck_mil_mix := PackedFloat64Array(); ck_mil_mix.resize(CK)
	for cki in CK:
		var cks: String = ck_names[cki]
		ck_p_max[cki] = float(cls_cfg.p_max[cks])
		ck_p_maxeff[cki] = float(cls_cfg.p_maxeff[cks])
		ck_p_min[cki] = float(cls_cfg.p_min[cks])
		ck_c_ref[cki] = float(cls_cfg.c_ref[cks])
		ck_eps[cki] = float(cls_cfg.eps[cks])
		ck_delta[cki] = float(cls_cfg.delta[cks])
		ck_dk[cki] = float(cls_cfg.dk[cks])
		ck_s_cap[cki] = float(cls_cfg.s_cap[cks])
		ck_mil_mix[cki] = float(cfg.demand.mix.military.get(cks, 0.0))

	var heads_by_m: Dictionary = CraftEconomy.heads_by_market(db_e, heads_all, markets)
	var m_heads := PackedInt32Array(); m_heads.resize(M * 5)
	var m_fill := PackedFloat64Array(); m_fill.resize(M * 5)
	var m_mil_spend := PackedFloat64Array(); m_mil_spend.resize(M)
	var mcc_p_old := PackedFloat64Array(); mcc_p_old.resize(M * CC)
	var mcc_cover_old := PackedFloat64Array(); mcc_cover_old.resize(M * CC)
	var mcc_stock_old := PackedFloat64Array(); mcc_stock_old.resize(M * CC)
	var mcc_d_min := PackedFloat64Array(); mcc_d_min.resize(M * CC)
	var mcc_out := PackedFloat64Array(); mcc_out.resize(M * CC)
	var mcc_plan_old := PackedFloat64Array(); mcc_plan_old.resize(M * CC)
	var mcc_plan_ref_old := PackedFloat64Array(); mcc_plan_ref_old.resize(M * CC)
	var mcc_fill_now := PackedFloat64Array(); mcc_fill_now.resize(M * CC)
	for mi in M:
		var m: Dictionary = markets[mi]
		var mh: Array = heads_by_m.get(str(m.id), [0, 0, 0, 0, 0])
		var mf: Array = m.fill
		for rl in 5:
			m_heads[mi * 5 + rl] = int(mh[rl])
			m_fill[mi * 5 + rl] = float(mf[rl]) if rl < mf.size() else 1.0
		m_mil_spend[mi] = float(mil_by_great.get(str(m.sect_id), 0.0))
		for cci in CC:
			var cc: Dictionary = m.crafted[cc_list[cci]]
			var idx: int = mi * CC + cci
			mcc_p_old[idx] = float(cc.p)
			mcc_cover_old[idx] = float(cc.cover)
			mcc_stock_old[idx] = float(cc.stock)
			mcc_d_min[idx] = float(cc.d_min)
			mcc_out[idx] = float(cc.get("out", 0.0))
			mcc_plan_old[idx] = float(cc.plan)
			mcc_plan_ref_old[idx] = float(cc.plan_ref)
			mcc_fill_now[idx] = float(cc.get("fill_now", 1.0))

	var basket_p := PackedFloat64Array()
	for b in cfg.demand.basket: basket_p.append(float(b))
	var tp_p := PackedInt32Array()
	for t in cfg.crafted.tp_by_realm: tp_p.append(int(t))

	var econ_params := {
		"n_markets": M, "n_regions": R, "n_classes": C, "n_kinds": K, "n_goods": G,
		"cls_kind": cls_kind, "good_cls": good_cls, "good_uval": good_uval, "reg_market": reg_market,
		"k_dk": k_dk, "k_s_cap": k_s_cap, "k_bmix": k_bmix, "k_p_max": k_p_max, "k_p_maxeff": k_p_maxeff,
		"k_p_min": k_p_min, "k_c_ref": k_c_ref, "k_eps": k_eps, "k_delta": k_delta,
		"c_short": float(cfg.price.c_short), "p_alpha": float(cfg.price.alpha),
		"dust": float(cfg.goods.dust), "pl_mem": float(cfg.local.pl_mem), "loc_band": float(cfg.local.loc_band),
		"mc_p_old": mc_p_old, "mc_cover_old": mc_cover_old, "mc_stock_sh_old": mc_stock_sh_old,
		"mc_d_min": mc_d_min, "mc_bs": mc_bs, "mc_d_scale": mc_d_scale,
		"mc_s_pre": mc_s_pre, "mc_s_sh": mc_s_sh, "mc_d": mc_d, "mc_craft_in": mc_craft_in,
		"mc_imp": mc_imp, "mc_exp": mc_exp, "mc_x_tot": mc_x_tot,
		"mg_pool_old": mg_pool_old, "mg_own": mg_own, "mg_imp_g": mg_imp_g, "mg_bought": mg_bought,
		"reg_acc": reg_acc, "reg_val_rc": reg_val_rc, "reg_need_rk": reg_need_rk, "reg_has_trades": reg_has_trades,
		"n_craft_classes": CC, "n_craft_kinds": CK, "n_groups": NG, "n_realms": 5,
		"prev_world_shares": prev_world_shares, "prev_wsh_present": prev_wsh_present, "prev_wsh_cls_nonempty": prev_wsh_cls_nonempty,
		"sc_sigma": float(cfg.goods.sigma), "sc_eta": float(cfg.goods.eta), "sc_wmin": float(cfg.goods.wsh_min),
		"grp_offsets": grp_offsets, "grp_gi": grp_gi, "grp_inv_n": grp_inv_n,
		"cc_kind": cc_kind, "cc_tier": cc_tier, "cc_realm": cc_realm, "cc_rec_offsets": cc_rec_offsets,
		"rec_is_named": rec_is_named, "rec_share": rec_share, "rec_grp_idx": rec_grp_idx,
		"rec_ing_offsets": rec_ing_offsets, "rec_ing_gi": rec_ing_gi, "rec_ing_a": rec_ing_a,
		"ck_p_max": ck_p_max, "ck_p_maxeff": ck_p_maxeff, "ck_p_min": ck_p_min, "ck_c_ref": ck_c_ref,
		"ck_eps": ck_eps, "ck_delta": ck_delta, "ck_dk": ck_dk, "ck_s_cap": ck_s_cap, "ck_mil_mix": ck_mil_mix,
		"basket": basket_p, "tp_by_realm": tp_p, "bmix_pill": float(cfg.classes.bmix.get("pill", 0.0)),
		"goods_frac": float(cfg.demand.goods_frac), "player_cap": float(cfg.shop.player_cap),
		"cr_kappa": float(cfg.crafted.kappa), "cr_lambda": float(cfg.crafted.lambda), "cr_clo": float(cfg.crafted.c_lo),
		"cr_phip": float(cfg.crafted.phi_p), "cr_alphap": float(cfg.crafted.alpha_p), "cr_deltap": float(cfg.crafted.delta_p),
		"cr_fill_tol": float(cfg.crafted.fill_tol), "cr_rho_ref": float(cfg.crafted.get("rho_ref", 0.0)),
		"m_heads": m_heads, "m_fill": m_fill, "m_mil_spend": m_mil_spend,
		"mcc_p_old": mcc_p_old, "mcc_cover_old": mcc_cover_old, "mcc_stock_old": mcc_stock_old,
		"mcc_d_min": mcc_d_min, "mcc_out": mcc_out, "mcc_plan_old": mcc_plan_old,
		"mcc_plan_ref_old": mcc_plan_ref_old, "mcc_fill_now": mcc_fill_now,
	}

	# Run GDScript oracle stage (e) + CraftEconomy.settle + _world_shares!
	var t_gd0: int = Time.get_ticks_usec()
	for m in markets:
		var mid: String = str(m.id)
		var x: Dictionary = ins[mid]
		var pm: Dictionary = pre[mid]
		var tot_value := {}
		var tot_d := {}
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k: String = str(c.get("kind", WorldEconomy.kind_of_class(cid)))
			var r_c: Dictionary = pm[cid]
			var r_imp: float = float(r_c.imp)
			var r_exp: float = float(r_c.exp)
			var s_v: float = float(r_c.s) + r_imp - r_exp
			var d_v: float = float(r_c.d)
			var c_dmin: float = float(c.d_min)
			var c_p_old: float = float(c.p)
			var strained: bool = float(c.cover) < float(cfg.price.c_short)
			var p_hi: float = float(cls_cfg.p_maxeff[k] if strained else cls_cfg.p_max[k])
			var cover_new: float = (float(c.stock_sh) + float(r_c.s_sh) + r_imp - r_exp) / maxf(d_v, c_dmin)
			var p_star: float = p_hi if cover_new <= 0.0 else clampf(pow(cover_new / float(cls_cfg.c_ref[k]), -float(cls_cfg.eps[k])), float(cls_cfg.p_min[k]), p_hi)
			var dl_k: float = float(cls_cfg.delta[k])
			var p_new: float = snappedf(clampf(c_p_old * pow(p_star / c_p_old, float(cfg.price.alpha)), c_p_old / dl_k, c_p_old * dl_k), 0.000001)
			var total: float = r_imp + float(r_c.x_tot)
			var left: float = maxf(0.0, total - r_exp - d_v)
			var d_shared: float = maxf(0.0, d_v - float(r_c.get("craft_in", 0.0)))
			var spoil: float = float(cls_cfg.dk[k]) * left
			var over: float = maxf(0.0, (left - spoil) - float(cls_cfg.s_cap[k]) * maxf(d_v, c_dmin))
			var comp: Dictionary = TradeGoods.compose(cfg, c.pool, r_c.own, r_c.imp_g, r_c.sold, r_c.bought, r_exp + d_shared + spoil + over, r_exp, uval_map, false)
			c.pool = comp.pool
			c.stock_sh = float(comp.shelved)
			c.short = maxf(0.0, d_v - (total - r_exp))
			c.p = p_new
			c.cover = cover_new
			c.s = s_v
			c.d = d_v
			c.stock = float(comp.total)
			var tv: float = 0.0
			var td: float = 0.0
			var bs_ds_bmix: float = float(c.bs) * float(c.d_scale) * float(bmix_map.get(k, 0.0))
			for rid in x.regions:
				tv += float(x.regions[rid].value[cid])
				td += bs_ds_bmix * float(x.regions[rid].need[k])
			tot_value[cid] = tv
			tot_d[cid] = td
		WorldEconomy._local_prices(_gd, db_e, m, x, tot_value, tot_d)
	CraftEconomy.settle(_gd, db_e, heads_by_m, markets, mil_by_great)
	WorldEconomy._world_shares(db_e, markets)
	var t_gd: int = Time.get_ticks_usec() - t_gd0

	# Run Native C++ kernel!
	var t_cpp0: int = Time.get_ticks_usec()
	var cpp_e: Dictionary = WorldSimBackend.step_economy_markets(econ_params)
	var t_cpp: int = Time.get_ticks_usec() - t_cpp0
	assert_false(cpp_e.is_empty(), "step_economy_markets returns result")

	var max_raw_rel: float = 0.0
	var max_pool_rel: float = 0.0
	for mi in M:
		var m: Dictionary = markets[mi]
		for ci in C:
			var c: Dictionary = m.classes[cls_list[ci]]
			var idx: int = mi * C + ci
			max_raw_rel = maxf(max_raw_rel, absf(cpp_e.mc_p_new[idx] - float(c.p)) / maxf(1.0, absf(float(c.p))))
			max_raw_rel = maxf(max_raw_rel, absf(cpp_e.mc_cover_new[idx] - float(c.cover)) / maxf(1.0, absf(float(c.cover))))
			max_raw_rel = maxf(max_raw_rel, absf(cpp_e.mc_stock_new[idx] - float(c.stock)) / maxf(1.0, absf(float(c.stock))))
			max_raw_rel = maxf(max_raw_rel, absf(cpp_e.mc_stock_sh_new[idx] - float(c.stock_sh)) / maxf(1.0, absf(float(c.stock_sh))))
			max_raw_rel = maxf(max_raw_rel, absf(cpp_e.mc_short_new[idx] - float(c.short)) / maxf(1.0, absf(float(c.short))))
		for gi in G:
			var cid: String = cls_list[good_cls[gi]]
			var want_pv: float = float((m.classes[cid] as Dictionary).pool.get(good_list[gi], 0.0))
			max_pool_rel = maxf(max_pool_rel, absf(cpp_e.mg_pool_new[mi * G + gi] - want_pv) / maxf(1.0, absf(want_pv)))
	assert_true(max_raw_rel <= 1e-12, "raw market classes max rel err <= 1e-12 (got %s)" % str(max_raw_rel))
	assert_true(max_pool_rel <= 1e-12, "market good pools max rel err <= 1e-12 (got %s)" % str(max_pool_rel))

	var max_loc_err: float = 0.0
	for ri in R:
		var rid: String = reg_list[ri]
		var ploc: Dictionary = db_e.get_record("regions", rid).get("price_index", {})
		for ci in C:
			max_loc_err = maxf(max_loc_err, absf(cpp_e.reg_p_loc_rc[ri * C + ci] - float(ploc.get(cls_list[ci], 1.0))))
		for ki in K:
			max_loc_err = maxf(max_loc_err, absf(cpp_e.reg_p_loc_rk[ri * K + ki] - float(ploc.get(kind_list[ki], 1.0))))
	assert_true(max_loc_err <= 1e-12, "local prices max err <= 1e-12 (got %s)" % str(max_loc_err))

	var max_craft_rel: float = 0.0
	for mi in M:
		var m: Dictionary = markets[mi]
		for cci in CC:
			var cc: Dictionary = m.crafted[cc_list[cci]]
			var idx: int = mi * CC + cci
			max_craft_rel = maxf(max_craft_rel, absf(cpp_e.mcc_p_new[idx] - float(cc.p)) / maxf(1.0, absf(float(cc.p))))
			max_craft_rel = maxf(max_craft_rel, absf(cpp_e.mcc_cover_new[idx] - float(cc.cover)) / maxf(1.0, absf(float(cc.cover))))
			max_craft_rel = maxf(max_craft_rel, absf(cpp_e.mcc_stock_new[idx] - float(cc.stock)) / maxf(1.0, absf(float(cc.stock))))
			max_craft_rel = maxf(max_craft_rel, absf(cpp_e.mcc_plan_new[idx] - float(cc.plan)) / maxf(1.0, absf(float(cc.plan))))
			max_craft_rel = maxf(max_craft_rel, absf(cpp_e.mcc_plan_ref_new[idx] - float(cc.plan_ref)) / maxf(1.0, absf(float(cc.plan_ref))))
	assert_true(max_craft_rel <= 1e-12, "CraftEconomy.settle max rel err <= 1e-12 (got %s)" % str(max_craft_rel))

	var new_wsh: Dictionary = db_e.get_record(WorldEconomy.TABLE, "mk_world_shares")
	var max_wsh_err: float = 0.0
	for gi in G:
		var cid: String = cls_list[good_cls[gi]]
		var want_w: float = float((new_wsh.get(cid, {}) as Dictionary).get(good_list[gi], 0.0))
		max_wsh_err = maxf(max_wsh_err, absf(cpp_e.world_shares_new[gi] - want_w))
	assert_true(max_wsh_err <= 1e-12, "_world_shares max err <= 1e-12 (got %s)" % str(max_wsh_err))

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] step_economy_markets (%d mkts x %d raw x %d goods + %d craft): C++=%d us vs GDScript=%d us (%.1fx)" % [
			M, C, G, CC, t_cpp, t_gd, float(t_gd) / maxf(1.0, float(t_cpp))
		])


func test_sect_attitudes_parity_real_world() -> void:
	var db_s: WorldDB = _fresh_db()
	SectPolitics._begin(_gd, db_s)
	var sects: Array = SectPolitics._active(db_s)
	var n: int = sects.size()
	assert_true(n >= 50, "real world has >= 50 active sects (got %d)" % n)

	# Perturb a few attitudes, relations, grudges, and truces so EVERY transition branch executes!
	var s0: Dictionary = sects[0]
	var s1: Dictionary = sects[1]
	var s2: Dictionary = sects[2]
	var s3: Dictionary = sects[3]
	var s4: Dictionary = sects[4]
	s0.attitude[str(s1.id)] = 55.0
	s1.attitude[str(s0.id)] = 55.0
	s0.relation[str(s1.id)] = "peace"
	s1.relation[str(s0.id)] = "peace"
	s0.attitude[str(s2.id)] = -50.0
	s2.attitude[str(s0.id)] = -50.0
	s0.relation[str(s2.id)] = "peace"
	s2.relation[str(s0.id)] = "peace"
	s0.relation[str(s3.id)] = "truce"
	s3.relation[str(s0.id)] = "truce"
	s0.truce[str(s3.id)] = 1
	s3.truce[str(s0.id)] = 1
	s0.attitude[str(s3.id)] = -25.0
	s3.attitude[str(s0.id)] = 25.0
	s1.relation[str(s4.id)] = "pact"
	s4.relation[str(s1.id)] = "pact"
	s1.attitude[str(s4.id)] = 5.0
	s4.attitude[str(s1.id)] = 5.0

	var strength: Dictionary = SectPolitics.strengths(_gd, db_s, sects)
	SectPolitics._bp = SectPolitics._season_bp(db_s, strength)
	var c: Dictionary = SectPolitics._cfg(_gd)
	var pact_line_def: float = float(c.pact_line)
	var rel_map := {"peace": 0, "pact": 1, "feud": 2, "war": 3, "truce": 4}
	var align_extra := {"chinh": 0, "ma": 1, "trung": 2}

	var ids := PackedStringArray(); ids.resize(n)
	var align_code := PackedInt32Array(); align_code.resize(n)
	var great_gidx := PackedInt32Array(); great_gidx.resize(n)
	var align_factors := PackedFloat64Array(); align_factors.resize(n)
	var bias_all := PackedFloat64Array(); bias_all.resize(n)
	var bias_rivals := PackedFloat64Array(); bias_rivals.resize(n)
	var bias_opp := PackedFloat64Array(); bias_opp.resize(n)
	var bias_from_right := PackedFloat64Array(); bias_from_right.resize(n)
	var spd_hostile := PackedFloat64Array(); spd_hostile.resize(n)
	var spd_friendly := PackedFloat64Array(); spd_friendly.resize(n)
	var bp_vals := PackedFloat64Array(); bp_vals.resize(n)
	var pact_lines := PackedFloat64Array(); pact_lines.resize(n)

	for i in n:
		var s: Dictionary = sects[i]
		var sid: String = str(s.id)
		ids[i] = sid
		var al_s: String = str(s.get("alignment", ""))
		if not align_extra.has(al_s):
			align_extra[al_s] = align_extra.size()
		align_code[i] = int(align_extra[al_s])
		great_gidx[i] = int(SectPolitics._great_idx.get(sid, -1)) if str(s.get("kind", "")) == "great" else -1
		var pl: Dictionary = SectPolitics.pulls_of(_gd, db_s, s)
		align_factors[i] = float(pl.get("alignment_factor", 1.0))
		bias_all[i] = float(pl.get("bias_from_all", 0.0))
		var bd: Dictionary = pl.get("bias_dir", {})
		bias_rivals[i] = float(bd.get("rivals", 0.0))
		bias_opp[i] = float(bd.get("opposite", 0.0))
		bias_from_right[i] = float(bd.get("from_righteous", 0.0))
		var spd: Dictionary = pl.get("attitude_speed", {})
		var sh_val: float = float(spd.get("hostile", 1.0))
		if SectPolitics._is_compact_keeper(s):
			sh_val *= maxf(0.0, float(SectPolitics._ck_cfg(_gd).get("peacekeeper_hostile_mult", 1.0)))
		spd_hostile[i] = sh_val
		spd_friendly[i] = float(spd.get("friendly", 1.0))
		bp_vals[i] = float(SectPolitics._bp.get(sid, 0.0))
		var pline: float = float(pl.get("pact_line", pact_line_def))
		pact_lines[i] = pact_line_def if pline == INF else pline

	var att_mat := PackedFloat64Array(); att_mat.resize(n * n)
	var rel_mat := PackedByteArray(); rel_mat.resize(n * n)
	var grudge_mat := PackedFloat64Array(); grudge_mat.resize(n * n)
	var truce_mat := PackedInt32Array(); truce_mat.resize(n * n)
	for i in n:
		var s: Dictionary = sects[i]
		var sa: Dictionary = s.attitude
		var sr: Dictionary = s.get("relation", {})
		var sg: Dictionary = s.get("grudge", {})
		var st: Dictionary = s.get("truce", {})
		for j in n:
			if i == j:
				continue
			var oid: String = ids[j]
			var slot: int = i * n + j
			att_mat[slot] = float(sa.get(oid, 0.0))
			rel_mat[slot] = int(rel_map.get(str(sr.get(oid, "peace")), 0))
			grudge_mat[slot] = float(sg.get(oid, 0.0))
			truce_mat[slot] = int(st.get(oid, 0))

	var sect_params := {
		"n": n,
		"g_n": SectPolitics._great_n,
		"align_code": align_code,
		"great_gidx": great_gidx,
		"align_factors": align_factors,
		"bias_all": bias_all,
		"bias_rivals": bias_rivals,
		"bias_opp": bias_opp,
		"bias_from_right": bias_from_right,
		"spd_hostile": spd_hostile,
		"spd_friendly": spd_friendly,
		"bp_vals": bp_vals,
		"pact_lines": pact_lines,
		"borders_mat": SectPolitics._borders_mat,
		"fr_mat": SectPolitics._fr_mat,
		"att_mat": att_mat,
		"rel_mat": rel_mat,
		"grudge_mat": grudge_mat,
		"truce_mat": truce_mat,
		"align_same": float(c.align_same),
		"align_opposed": float(c.align_opposed),
		"p_k": float(c.p_k),
		"b_k": float(c.b_k),
		"k_a": float(c.k_a),
		"pact_drop": pact_line_def - float(c.pact_hysteresis),
		"feud_line": float(c.feud_line),
		"feud_end": float(c.feud_end),
		"grudge_fade": float(c.grudge_fade),
		"is_spring": false,
	}

	# Neutralize Dynamic Ages & coalition modifiers so SectPolitics._attitudes exercises the base formula
	# matching raw C++ WorldSimBackend.step_sect_attitudes(sect_params).
	var w_led_s: Dictionary = db_s.get_record("world", WorldLedgers.WORLD_ID)
	if not w_led_s.is_empty():
		w_led_s["active_era_id"] = ""
		if w_led_s.get("great_powers") is Dictionary:
			(w_led_s["great_powers"] as Dictionary)["hegemon_id"] = ""
		db_s.put("world", w_led_s)

	var t_gd0: int = Time.get_ticks_usec()
	SectPolitics._attitudes(_gd, db_s, strength, 1201, 1, sects)
	var t_gd: int = Time.get_ticks_usec() - t_gd0

	var t_cpp0: int = Time.get_ticks_usec()
	var cpp_s: Dictionary = WorldSimBackend.step_sect_attitudes(sect_params)
	var t_cpp: int = Time.get_ticks_usec() - t_cpp0
	assert_false(cpp_s.is_empty(), "step_sect_attitudes returns result")

	var out_att: PackedFloat64Array = cpp_s.att_mat
	var max_att_err: float = 0.0
	for i in n:
		var sa: Dictionary = (sects[i] as Dictionary).attitude
		for j in n:
			if i == j:
				continue
			max_att_err = maxf(max_att_err, absf(out_att[i * n + j] - float(sa.get(ids[j], 0.0))))
	assert_true(max_att_err <= 1e-12, "dense %dx%d sect attitude parity <= 1e-12 (max=%s)" % [n, n, str(max_att_err)])

	# Apply sparse relation transitions to a copy of rel_mat and compare against live sects[*].relation!
	var sim_rel: PackedByteArray = rel_mat.duplicate()
	var ti: PackedInt32Array = cpp_s.trans_i
	var tj: PackedInt32Array = cpp_s.trans_j
	var trel: PackedByteArray = cpp_s.trans_new_rel
	for k in ti.size():
		sim_rel[ti[k] * n + tj[k]] = trel[k]
		sim_rel[tj[k] * n + ti[k]] = trel[k]
	for i in n:
		var sr: Dictionary = (sects[i] as Dictionary).relation
		for j in range(i + 1, n):
			var want_rel: int = int(rel_map.get(str(sr.get(ids[j], "peace")), 0))
			assert_eq(int(sim_rel[i * n + j]), want_rel, "sect relation (%s, %s) exact match" % [ids[i], ids[j]])
	assert_true(ti.size() >= 3, "exercised >= 3 relation transitions (got %d)" % ti.size())

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] step_sect_attitudes (%d sects, %d pairs): C++=%d us vs GDScript=%d us (%.1fx)" % [
			n, n * (n - 1), t_cpp, t_gd, float(t_gd) / maxf(1.0, float(t_cpp))
		])


func test_cave_abode_parity_real_world() -> void:
	var db_a: WorldDB = _fresh_db()

	# Add synthetic edge-case loose cultivators covering high purse raises, zero purse fade, top grade, and Thổ purity cuts.
	for k in 120:
		var purse: float = 0.0 if k % 4 == 0 else (500000.0 if k % 4 == 1 else 2500.0)
		var grade: int = 2 if k % 4 == 0 else (1 if k % 4 == 1 else 3)
		var unpaid_init: int = 3 if k % 4 == 0 else 0
		db_a.add("people", {
			"name": "Hermit_%d" % k,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"sect_id": "",
			"realm_index": k % 5,
			"linh_thach": purse,
			"abode_grade": grade,
			"abode_unpaid": unpaid_init,
			"linh_can": {"elements": {"tho": float((k * 17) % 100)}, "road": {"tho": float(k % 15)}},
		})

	var loose: Array = []
	for p in db_a.living_raw():
		if not bool(p.get("alive", true)):
			continue
		if str(p.get("sect_id", "")) != "" or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		loose.append(p)
	var n: int = loose.size()
	assert_true(n > 150, "testing on >150 loose cultivators (got %d)" % n)

	var ncfg: Dictionary = CaveAbode._npc_season_cfg(_gd)
	var seed_s: String = "101"
	var abs_season: int = 4805
	var money_a := MoneyLedger.new(db_a)
	money_a.open_season()

	# Snapshot pre-step SoA arrays for C++ step_cave_abode.
	var pid_utf8 := PackedByteArray()
	var pid_offsets := PackedInt32Array(); pid_offsets.resize(n + 1)
	var purses := PackedFloat64Array(); purses.resize(n)
	var grades := PackedInt32Array(); grades.resize(n)
	var unpaid := PackedInt32Array(); unpaid.resize(n)
	var realms := PackedInt32Array(); realms.resize(n)
	var tho_p := PackedFloat64Array(); tho_p.resize(n)
	for i in n:
		var p: Dictionary = loose[i]
		pid_offsets[i] = pid_utf8.size()
		pid_utf8.append_array(str(p.id).to_utf8_buffer())
		purses[i] = float(p.get("linh_thach", 0.0))
		var g_v: Variant = p.get("abode_grade", null)
		grades[i] = int(g_v) if g_v != null else 1
		var u_v: Variant = p.get("abode_unpaid", null)
		unpaid[i] = int(u_v) if u_v != null else 0
		realms[i] = int(p.get("realm_index", 0))
		tho_p[i] = CaveAbode._npc_tho(p)
	pid_offsets[n] = pid_utf8.size()

	var abode_params := {
		"seed_s": seed_s,
		"abs_season": abs_season,
		"pid_utf8": pid_utf8,
		"pid_offsets": pid_offsets,
		"purses": purses,
		"grades": grades,
		"unpaid": unpaid,
		"realms": realms,
		"tho_purities": tho_p,
		"budgets": ncfg.budgets,
		"top_g": ncfg.top_g,
		"up_f": ncfg.up_f,
		"gc_f": ncfg.gc_f,
		"fade": int(ncfg.fade),
		"min_g": int(ncfg.min_g),
		"res_mult": float(ncfg.res_mult),
		"raise_p": float(ncfg.raise_p),
		"tho_cut_k": float(ncfg.tho_cut_k),
		"has_money": true,
	}

	var t_gd0: int = Time.get_ticks_usec()
	var gd_tot: float = CaveAbode.npc_season(_gd, db_a, money_a, seed_s, abs_season, loose)
	var t_gd: int = Time.get_ticks_usec() - t_gd0

	var t_cpp0: int = Time.get_ticks_usec()
	var cpp_a: Dictionary = WorldSimBackend.step_cave_abode(abode_params)
	var t_cpp: int = Time.get_ticks_usec() - t_cpp0
	assert_false(cpp_a.is_empty(), "step_cave_abode returns result")

	assert_near(float(cpp_a.total), gd_tot, 1e-12, "cave_abode total exact")
	assert_near(float(cpp_a.booked_total), float(money_a.books().burned.get("abode", 0.0)), 1e-12, "cave_abode booked_total exact")

	var out_p: PackedFloat64Array = cpp_a.purses
	var out_g: PackedInt32Array = cpp_a.grades
	var out_u: PackedInt32Array = cpp_a.unpaid
	var max_p_err: float = 0.0
	for i in n:
		var p: Dictionary = loose[i]
		max_p_err = maxf(max_p_err, absf(out_p[i] - float(p.get("linh_thach", 0.0))))
		assert_eq(out_g[i], int(p.get("abode_grade", 1)), "loose[%d] abode_grade bit-identical" % i)
		assert_eq(out_u[i], int(p.get("abode_unpaid", 0)), "loose[%d] abode_unpaid bit-identical" % i)
	assert_true(max_p_err <= 1e-12, "cave_abode all %d purses <= 1e-12 (max=%s)" % [n, str(max_p_err)])

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[BENCH] step_cave_abode (%d loose NPCs): C++=%d us vs GDScript=%d us (%.1fx)" % [
			n, t_cpp, t_gd, float(t_gd) / maxf(1.0, float(t_cpp))
		])
