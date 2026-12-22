class_name RatingBgCompile
extends RefCounted
## Compact-snapshot background offload for [RatingService] compile & mirror build phases.
##
## Snapshots ONLY the target NPCs (~39-99), their equipped/auction items, companion beasts,
## minimal sect hall slices, and (when formations are present) home place records into an
## isolated private [WorldDB] on the main thread. The worker thread NEVER reads live [WorldDB],
## [RatingService], or unguarded [MarketEval] static caches. Finalist selection stays on the
## main thread; profile compilation, natal fast-patching, and mirror swap-build compilation run
## inside [method SeasonBatch.run]. Caches commit back to [RatingService] in `apply_batch()`.

const _Bidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")

const _EMPTY_DICT := {}
const _EMPTY_ARR := []
const _MIRROR_CACHE_CAP := 512
const _EPH_EXTRA_CACHE_CAP := 6144
const _SNAP_SHALLOW_ARRS := ["aux_tech", "equipped", "tree_nodes", "capabilities", "ways_unlocked", "perks", "traits", "beasts", "tags"]
const _SNAP_SHALLOW_DICTS := ["thien_phu", "equip_slots", "formations"]
const _SNAP_LC_DICTS := ["elements", "variants", "road"]
const _SNAP_DEEP_NONEMPTY := [
	"dao_do_masteries", "prep_choice_presets", "scripted_dao",
	"tie_rows", "tribulation_buffs", "quest_boons", "interaction_buffs", "season_buffs",
	"insect_colonies", "fight_meters", "interaction_flags", "flags",
	"diagram", "known_diagrams", "combat", "root",
]

static var _eph_extra_cache: Dictionary = {}  # service_id -> [WeakRef, db_id, {pid: Array}]


## Compact immutable snapshot and deferred compile queue attached to one [SeasonBatch].
## Never serialized into save files; dropped as soon as [method execute] completes (or cancels).
class Plan:
	extends RefCounted
	var snapshot_db: WorldDB = null
	var snapshot_items_tbl: Dictionary = {}
	var snap_people: Dictionary = {}
	var snap_items: Dictionary = {}
	var snap_sects: Dictionary = {}
	var snap_places: Dictionary = {}
	var compile_jobs: Array = []
	var job_by_id: Dictionary = {}
	var mirror_jobs: Array = []
	var core: Object = null
	var nk: RefCounted = null
	var nlib: RefCounted = null
	var gd: GameData = null
	var tree: DaoDoTree = null
	var spy: float = 4.0
	var season: int = 0
	var compiled_out: Dictionary = {}
	var mirror_baselines_out: Dictionary = {}
	var profiles_compiled: int = 0
	var profiles_natal_patched: int = 0
	var cache_misses: int = 0
	var cache_invalidations: int = 0
	var executed: bool = false

	func _init() -> void:
		snapshot_db = WorldDB.new()
		snap_people = snapshot_db.table_view("people")
		snap_items = snapshot_db.table_view("items")
		snap_sects = snapshot_db.table_view("sects")
		snap_places = snapshot_db.table_view("places")


## Returns true when deferred background compilation is strictly thread-safe for the given handles:
## frozen [param gd], native FightCore handles ready, preloaded [param tree], and standard
## [BuildGenerator.sheet_of] combat sheet path (custom test mocks stay synchronous).
static func can_offload(
	gd: GameData,
	sheet_fn: Callable,
	core: Object,
	nk: RefCounted,
	nlib: RefCounted,
	tree: DaoDoTree
) -> bool:
	if gd == null or not gd.is_frozen():
		return false
	if core == null or nk == null or nlib == null or tree == null:
		return false
	if not sheet_fn.is_valid():
		return false
	var obj: Object = sheet_fn.get_object()
	return obj is BuildGenerator and sheet_fn.get_method() == &"sheet_of"


## Creates a fresh [Plan] for [param season_key] if offloading is safe and no worker pool is active.
static func try_new_plan(service: RatingService, season_key: int, defer_compile: bool) -> Plan:
	if not defer_compile or service == null or service.worker_pool() != null:
		return null
	if not can_offload(
		service._gd,
		service.sheet_fn,
		service._plan_native_core,
		service._plan_native_k,
		service._plan_native_lib,
		service._plan_sheet_tree
	):
		return null
	var plan := Plan.new()
	plan.season = season_key
	return plan


## Full ephemeral key computation backing [method RatingService._compile_ephemeral_parts], caching
## formatted `[full_eph, nn_eph, nat_eff]` tuples per `(service, db_id, pid)` across strides.
static func compile_ephemeral_parts_full(service: RatingService, person: Dictionary) -> Array:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	if service._planning and service._plan_ephs.has(pid):
		return service._plan_ephs[pid] as Array
	var now_s: int = service._plan_now_s if service._planning else (Ties.now(service._db) if service._db != null else 0)
	var sects_tbl: Dictionary = service._plan_sects_tbl if service._planning else (service._db.table_view("sects") if service._db != null else _EMPTY_DICT)
	var res: Array = RatingNatalPatch.compile_ephemeral_parts(service, person, pid, now_s, sects_tbl)
	var tp_kv_q: int = 5000
	var raw_tp_e: Variant = person.get("thien_phu", null)
	if raw_tp_e is Dictionary:
		tp_kv_q = roundi(float((raw_tp_e as Dictionary).get("khi_van", 50.0)) * 100.0)
	var sid_v: Variant = person.get("sect_id", "")
	var sid_e: String = sid_v if sid_v is String else str(sid_v)
	var at_seat: int = 0
	if sid_e != "" and not sects_tbl.is_empty():
		var srec_ev: Variant = sects_tbl.get(sid_e, null)
		if srec_ev is Dictionary:
			var loc_ev: Variant = person.get("location_id", "")
			var hq_ev: Variant = (srec_ev as Dictionary).get("hq_place_id", "")
			if (loc_ev if loc_ev is String else str(loc_ev)) == (hq_ev if hq_ev is String else str(hq_ev)):
				at_seat = 1
	var age_q: int = 0
	var raw_wno_e: Variant = person.get("way_nodes_open", null)
	if raw_wno_e is Dictionary and (raw_wno_e as Dictionary).has("thoi"):
		age_q = roundi(float(person.get("age", 0.0)) * 4.0)
	var dan_doc_q: int = roundi(float(person.get("dan_doc", 0.0)) * 100.0)
	var tam_ma_q: int = 0
	var vit_cap4_q: int = 0
	var raw_caps_e: Variant = person.get("capabilities", null)
	if raw_caps_e is Array:
		var caps_ea: Array = raw_caps_e as Array
		if caps_ea.has(25):
			tam_ma_q = roundi(float(person.get("tam_ma", 0.0)) * 100.0)
		if caps_ea.has(4):
			vit_cap4_q = int(roundf(float(person.get("vitality", 1.0)) * 1000.0))
	var fm_h: int = 0
	var raw_fm_e: Variant = person.get("fight_meters", null)
	if raw_fm_e is Dictionary and not (raw_fm_e as Dictionary).is_empty():
		fm_h = (raw_fm_e as Dictionary).hash()
	elif raw_fm_e is Array and not (raw_fm_e as Array).is_empty():
		fm_h = (raw_fm_e as Array).hash()
	var base_nn: String = res[1] as String
	var nat_eff: int = int(res[2])
	if pid != "":
		var svc_id: int = service.get_instance_id()
		var db_id: int = service._db_id
		var bucket_v: Variant = _eph_extra_cache.get(svc_id, null)
		var b_map: Dictionary
		if bucket_v is Array and is_same(((bucket_v as Array)[0] as WeakRef).get_ref(), service) and int((bucket_v as Array)[1]) == db_id:
			b_map = (bucket_v as Array)[2] as Dictionary
		else:
			if _eph_extra_cache.size() >= 16:
				var dead_s: Array = []
				for sk in _eph_extra_cache:
					if ((_eph_extra_cache[sk] as Array)[0] as WeakRef).get_ref() == null:
						dead_s.append(sk)
				for sk in dead_s:
					_eph_extra_cache.erase(sk)
			b_map = {}
			_eph_extra_cache[svc_id] = [weakref(service), db_id, b_map]
		var prev_v: Variant = b_map.get(pid, null)
		if prev_v is Array:
			var pv: Array = prev_v as Array
			if (
				str(pv[0]) == base_nn
				and int(pv[1]) == tp_kv_q
				and int(pv[2]) == at_seat
				and int(pv[3]) == dan_doc_q
				and int(pv[4]) == tam_ma_q
				and int(pv[5]) == age_q
				and int(pv[6]) == vit_cap4_q
				and int(pv[7]) == fm_h
			):
				var hit_nn: String = pv[8] as String
				var hit_full: String
				if int(pv[9]) == nat_eff:
					hit_full = pv[10] as String
				else:
					hit_full = hit_nn if nat_eff == 0 else (hit_nn + ":" + str(nat_eff))
					pv[9] = nat_eff
					pv[10] = hit_full
				var hit_res := [hit_full, hit_nn, nat_eff]
				if service._planning:
					service._plan_ephs[pid] = hit_res
				return hit_res
		var nn_eph_c: String = "%s|%d|%d|%d|%d|%d|%d|%d" % [base_nn, tp_kv_q, at_seat, dan_doc_q, tam_ma_q, age_q, vit_cap4_q, fm_h]
		var full_eph_c: String = nn_eph_c if nat_eff == 0 else (nn_eph_c + ":" + str(nat_eff))
		if b_map.size() >= _EPH_EXTRA_CACHE_CAP and not b_map.has(pid):
			b_map.clear()
		b_map[pid] = [base_nn, tp_kv_q, at_seat, dan_doc_q, tam_ma_q, age_q, vit_cap4_q, fm_h, nn_eph_c, nat_eff, full_eph_c]
		var out_res := [full_eph_c, nn_eph_c, nat_eff]
		if service._planning:
			service._plan_ephs[pid] = out_res
		return out_res
	var nn_eph: String = "%s|%d|%d|%d|%d|%d|%d|%d" % [base_nn, tp_kv_q, at_seat, dan_doc_q, tam_ma_q, age_q, vit_cap4_q, fm_h]
	var full_eph: String = nn_eph if nat_eff == 0 else (nn_eph + ":" + str(nat_eff))
	return [full_eph, nn_eph, nat_eff]


static func _clone_person_for_compile(person: Dictionary) -> Dictionary:
	# Players use Character.from_dict including preset/talisman fields; preserve full deep isolation.
	if bool(person.get("is_player", false)):
		return person.duplicate(true)
	# Shallow copy preserves 100% of keys identically (zero missing-key risk in release_template)
	# while skipping deep-clones of irrelevant bulky keys (memory, agent, biography, visited) and
	# immutable technique `def` sub-dicts. Every mutable container read on the BG thread is isolated.
	var p_copy: Dictionary = person.duplicate(false)
	for k in _SNAP_SHALLOW_ARRS:
		if p_copy.has(k):
			var av: Variant = p_copy[k]
			if av is Array:
				p_copy[k] = _EMPTY_ARR if (av as Array).is_empty() else (av as Array).duplicate(false)
	for k in _SNAP_SHALLOW_DICTS:
		if p_copy.has(k):
			var dv: Variant = p_copy[k]
			if dv is Dictionary:
				p_copy[k] = _EMPTY_DICT if (dv as Dictionary).is_empty() else (dv as Dictionary).duplicate(false)
	for k in _SNAP_DEEP_NONEMPTY:
		if p_copy.has(k):
			var cv: Variant = p_copy[k]
			if cv is Dictionary:
				p_copy[k] = _EMPTY_DICT if (cv as Dictionary).is_empty() else (cv as Dictionary).duplicate(true)
			elif cv is Array:
				p_copy[k] = _EMPTY_ARR if (cv as Array).is_empty() else (cv as Array).duplicate(true)
	if p_copy.has("linh_can"):
		var lc_v: Variant = p_copy["linh_can"]
		if lc_v is Dictionary:
			if (lc_v as Dictionary).is_empty():
				p_copy["linh_can"] = _EMPTY_DICT
			else:
				var lc_copy: Dictionary = (lc_v as Dictionary).duplicate(false)
				for lk in _SNAP_LC_DICTS:
					if lc_copy.has(lk):
						var ldv: Variant = lc_copy[lk]
						if ldv is Dictionary:
							lc_copy[lk] = _EMPTY_DICT if (ldv as Dictionary).is_empty() else (ldv as Dictionary).duplicate(false)
				p_copy["linh_can"] = lc_copy
	if p_copy.has("techniques"):
		var tv: Variant = p_copy["techniques"]
		if tv is Dictionary:
			if (tv as Dictionary).is_empty():
				p_copy["techniques"] = _EMPTY_DICT
			else:
				var t_copy: Dictionary = (tv as Dictionary).duplicate(false)
				for tk in t_copy:
					var ent_v: Variant = t_copy[tk]
					if ent_v is Dictionary:
						t_copy[tk] = (ent_v as Dictionary).duplicate(false)
				p_copy["techniques"] = t_copy
	if p_copy.has("skills"):
		var sk_v: Variant = p_copy["skills"]
		if sk_v is Dictionary:
			if (sk_v as Dictionary).is_empty():
				p_copy["skills"] = _EMPTY_DICT
			else:
				var sk_copy: Dictionary = (sk_v as Dictionary).duplicate(false)
				for sk in sk_copy:
					var se_v: Variant = sk_copy[sk]
					if se_v is Dictionary:
						sk_copy[sk] = (se_v as Dictionary).duplicate(false)
				p_copy["skills"] = sk_copy
	if p_copy.has("way_nodes_open"):
		var wn_v: Variant = p_copy["way_nodes_open"]
		if wn_v is Dictionary:
			if (wn_v as Dictionary).is_empty():
				p_copy["way_nodes_open"] = _EMPTY_DICT
			else:
				var wn_copy: Dictionary = (wn_v as Dictionary).duplicate(false)
				for wk in wn_copy:
					var w_arr_v: Variant = wn_copy[wk]
					if w_arr_v is Array:
						wn_copy[wk] = _EMPTY_ARR if (w_arr_v as Array).is_empty() else (w_arr_v as Array).duplicate(false)
				p_copy["way_nodes_open"] = wn_copy
	if p_copy.has("side_tree_ranks"):
		var st_v: Variant = p_copy["side_tree_ranks"]
		if st_v is Dictionary:
			if (st_v as Dictionary).is_empty():
				p_copy["side_tree_ranks"] = _EMPTY_DICT
			else:
				var st_copy: Dictionary = (st_v as Dictionary).duplicate(false)
				for rk in st_copy:
					var rm_v: Variant = st_copy[rk]
					if rm_v is Dictionary:
						st_copy[rk] = _EMPTY_DICT if (rm_v as Dictionary).is_empty() else (rm_v as Dictionary).duplicate(false)
				p_copy["side_tree_ranks"] = st_copy
	if p_copy.has("npc_traits"):
		var nt_v: Variant = p_copy["npc_traits"]
		if nt_v is Dictionary:
			if (nt_v as Dictionary).is_empty():
				p_copy["npc_traits"] = _EMPTY_DICT
			else:
				var nt_copy: Dictionary = (nt_v as Dictionary).duplicate(false)
				for nk in nt_copy:
					var nv: Variant = nt_copy[nk]
					if nv is Array:
						if (nv as Array).is_empty():
							nt_copy[nk] = _EMPTY_ARR
						elif nk == "gained":
							nt_copy[nk] = (nv as Array).duplicate(true)
						else:
							nt_copy[nk] = (nv as Array).duplicate(false)
					elif nv is Dictionary:
						nt_copy[nk] = _EMPTY_DICT if (nv as Dictionary).is_empty() else (nv as Dictionary).duplicate(true)
				p_copy["npc_traits"] = nt_copy
	return p_copy


static func _snap_place_residence(qi_raw: Dictionary, qi_copy: Dictionary, pid: String) -> void:
	if pid == "":
		return
	var res_v: Variant = qi_raw.get("residences", null)
	if not (res_v is Dictionary) or (res_v as Dictionary).is_empty():
		return
	var rp_v: Variant = (res_v as Dictionary).get(pid, null)
	if not (rp_v is Dictionary) or (rp_v as Dictionary).is_empty():
		return
	var res_copy_v: Variant = qi_copy.get("residences", null)
	var res_copy: Dictionary
	if res_copy_v is Dictionary and not (res_copy_v as Dictionary).is_read_only():
		res_copy = res_copy_v as Dictionary
	else:
		res_copy = {}
		qi_copy["residences"] = res_copy
	if res_copy.has(pid):
		return
	var rp_copy: Dictionary = (rp_v as Dictionary).duplicate(false)
	var rdm_v: Variant = rp_copy.get("dormant", null)
	if rdm_v is Array:
		rp_copy["dormant"] = _EMPTY_ARR if (rdm_v as Array).is_empty() else (rdm_v as Array).duplicate(false)
	res_copy[pid] = rp_copy


static func _snap_item(plan: Plan, items_tbl: Dictionary, item_id: String) -> void:
	if item_id == "" or plan.snap_items.has(item_id):
		return
	var it_v: Variant = items_tbl.get(item_id, null)
	if it_v is Dictionary:
		# Shallow copy isolates all top-level item fields (owner_id, qty, reserved, destroyed_year,
		# attack, defense, affixes/modifiers/arts/roles replacement) while sharing immutable sub-arrays.
		var copy: Dictionary = (it_v as Dictionary).duplicate(false)
		copy["id"] = item_id
		plan.snap_items[item_id] = copy


## Copies [param person] and all combat-referenced records (equipped/natal items, optional
## [param extra_item_id], companion beasts, minimal sect hall slice, and home place residence slice
## when `formations` is non-empty) directly into [member Plan.snapshot_db]'s table views without
## unnecessary deep clones or `WorldDB.put()` indexing overhead.
static func snapshot_person(
	plan: Plan, live_db: WorldDB, person: Dictionary, extra_item_id: String = ""
) -> Dictionary:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	var items_tbl: Dictionary = live_db.table_view("items") if live_db != null else _EMPTY_DICT
	if extra_item_id != "":
		_snap_item(plan, items_tbl, extra_item_id)
	if pid != "" and plan.snap_people.has(pid):
		return plan.snap_people[pid] as Dictionary
	var p_copy: Dictionary = _clone_person_for_compile(person)
	if pid != "":
		p_copy["id"] = pid
		plan.snap_people[pid] = p_copy
	var eq_v: Variant = p_copy.get("equipped", null)
	if eq_v is Array:
		for raw_eid in eq_v as Array:
			_snap_item(plan, items_tbl, raw_eid if raw_eid is String else str(raw_eid))
	var nat_v: Variant = p_copy.get("natal_item_id", "")
	var nat_id: String = nat_v if nat_v is String else str(nat_v)
	if nat_id != "":
		_snap_item(plan, items_tbl, nat_id)
	var beasts_v: Variant = p_copy.get("beasts", null)
	if live_db != null and beasts_v is Array and not (beasts_v as Array).is_empty():
		var people_tbl: Dictionary = live_db.table_view("people")
		for raw_bid in beasts_v as Array:
			var bid: String = raw_bid if raw_bid is String else str(raw_bid)
			if bid == "" or plan.snap_people.has(bid):
				continue
			var b_v: Variant = people_tbl.get(bid, null)
			if b_v is Dictionary:
				var b_copy: Dictionary = _clone_person_for_compile(b_v as Dictionary)
				b_copy["id"] = bid
				plan.snap_people[bid] = b_copy
	var sid_v: Variant = p_copy.get("sect_id", "")
	var sid: String = sid_v if sid_v is String else str(sid_v)
	if live_db != null and sid != "" and not plan.snap_sects.has(sid):
		var s_v: Variant = live_db.table_view("sects").get(sid, null)
		if s_v is Dictionary:
			var sd: Dictionary = s_v as Dictionary
			var halls_v: Variant = sd.get("halls", null)
			var halls_copy: Dictionary = (
				_EMPTY_DICT
				if (not (halls_v is Dictionary) or (halls_v as Dictionary).is_empty())
				else (halls_v as Dictionary).duplicate(false)
			)
			plan.snap_sects[sid] = {
				"id": sid,
				"name": str(sd.get("name", "")),
				"hq_place_id": str(sd.get("hq_place_id", "")),
				"halls": halls_copy,
			}
	var fm_v: Variant = p_copy.get("formations", null)
	var hid_v: Variant = p_copy.get("home_id", "")
	var hid: String = hid_v if hid_v is String else str(hid_v)
	if live_db != null and hid != "" and fm_v is Dictionary and not (fm_v as Dictionary).is_empty():
		var pl_v: Variant = live_db.table_view("places").get(hid, null)
		if pl_v is Dictionary:
			var pl_raw: Dictionary = pl_v as Dictionary
			var qi_raw_v: Variant = pl_raw.get("qi", null)
			if not plan.snap_places.has(hid):
				var pl_copy: Dictionary = pl_raw.duplicate(false)
				pl_copy["id"] = hid
				if qi_raw_v is Dictionary and not (qi_raw_v as Dictionary).is_empty():
					var qi_raw: Dictionary = qi_raw_v as Dictionary
					var qi_copy: Dictionary = qi_raw.duplicate(false)
					var ab_v: Variant = qi_raw.get("abode", null)
					if ab_v is Dictionary:
						if (ab_v as Dictionary).is_empty():
							qi_copy["abode"] = _EMPTY_DICT
						else:
							var ab_copy: Dictionary = (ab_v as Dictionary).duplicate(false)
							var dm_v: Variant = ab_copy.get("dormant", null)
							if dm_v is Array:
								ab_copy["dormant"] = _EMPTY_ARR if (dm_v as Array).is_empty() else (dm_v as Array).duplicate(false)
							qi_copy["abode"] = ab_copy
					qi_copy["residences"] = {}
					_snap_place_residence(qi_raw, qi_copy, pid)
					pl_copy["qi"] = qi_copy
				plan.snap_places[hid] = pl_copy
			elif qi_raw_v is Dictionary and not (qi_raw_v as Dictionary).is_empty():
				var ex_pl: Dictionary = plan.snap_places[hid] as Dictionary
				var ex_qi_v: Variant = ex_pl.get("qi", null)
				if ex_qi_v is Dictionary and not (ex_qi_v as Dictionary).is_read_only():
					_snap_place_residence(qi_raw_v as Dictionary, ex_qi_v as Dictionary, pid)
	return p_copy


## Looks up [param person] in [param service]'s `_compiled` cache; on cache hit returns its profile
## immediately, otherwise enqueues a deduplicated natal-patch or full-compile job on [param plan]
## and returns `null`.
static func resolve_or_queue(service: RatingService, plan: Plan, person: Dictionary) -> RefCounted:
	var id_v: Variant = person.get("id", "")
	var id: String = id_v if id_v is String else str(id_v)
	var t_sg0: int = Time.get_ticks_usec()
	var sig: String = service.build_sig(person)
	var t_ep0: int = Time.get_ticks_usec()
	service._plan_sig_usec += t_ep0 - t_sg0
	var eph_parts: Array = service._compile_ephemeral_parts(person)
	service._plan_eph_usec += Time.get_ticks_usec() - t_ep0
	var eph: String = str(eph_parts[0])
	var non_natal_eph: String = str(eph_parts[1])
	var nat_eff: int = int(eph_parts[2])
	var hit: Dictionary = service._compiled.get(id, _EMPTY_DICT)
	if not hit.is_empty() and str(hit.sig) == sig and str(hit.get("eph", "")) == eph:
		service._plan_profiles_cache_hit += 1
		service.cache_hits += 1
		return hit.profile
	if id != "" and plan.job_by_id.has(id):
		return null
	if not hit.is_empty():
		plan.cache_invalidations += 1
	plan.cache_misses += 1
	var nn_sig: String = service._non_natal_build_sig(id, sig)
	var meta_v: Variant = hit.get("natal_meta", null)
	var can_patch: bool = false
	if (
		not hit.is_empty()
		and str(hit.get("non_natal_sig", "")) == nn_sig
		and str(hit.get("non_natal_eph", "")) == non_natal_eph
		and int(hit.get("nat_eff", -1)) != nat_eff
		and meta_v is Dictionary
		and not (meta_v as Dictionary).is_empty()
		and hit.get("build", null) is Dictionary
		and NativeFightPack.is_native_profile(hit.get("profile", null))
	):
		var meta_d: Dictionary = meta_v as Dictionary
		can_patch = bool(meta_d.get("can_patch", false))
		if can_patch and not bool(meta_d.get("noop", false)):
			var core_chk: Object = service._plan_native_core
			if core_chk == null or not core_chk.has_method(&"patch_natal_profile"):
				can_patch = false
			elif core_chk.has_method(&"inspect_profile_natal_fields"):
				var nf_v: Variant = core_chk.call(&"inspect_profile_natal_fields", hit["profile"])
				can_patch = nf_v is Dictionary and bool((nf_v as Dictionary).get("can_patch_natal", false))
		if can_patch and not bool(meta_d.get("noop", false)) and bool(meta_d.get("natal_is_body", false)):
			var vals_chk: Dictionary = RatingNatalPatch.compute_patched_values(meta_d, nat_eff)
			can_patch = (float(vals_chk.a_b) > 0.0) == bool(meta_d.get("had_body_dict", false))
	if can_patch:
		var p_job := {
			"kind": "patch",
			"id": id,
			"sig": sig,
			"nn_sig": nn_sig,
			"eph": eph,
			"nn_eph": non_natal_eph,
			"nat_eff": nat_eff,
			"base_hit": {
				"profile": hit["profile"],
				"build": hit["build"],
				"natal_meta": meta_v,
			},
		}
		plan.job_by_id[id] = p_job
		plan.compile_jobs.append(p_job)
		return null
	var p_snap: Dictionary = snapshot_person(plan, service._db, person)
	var f_job := {
		"kind": "full",
		"id": id,
		"sig": sig,
		"nn_sig": nn_sig,
		"eph": eph,
		"nn_eph": non_natal_eph,
		"nat_eff": nat_eff,
		"person_snap": p_snap,
	}
	plan.job_by_id[id] = f_job
	plan.compile_jobs.append(f_job)
	return null


## Plans a deferred Observer panel job without compiling on the main thread when [param plan] is active.
static func append_deferred_panel(
	service: RatingService,
	plan: Plan,
	b: SeasonBatch,
	x: Dictionary,
	xrec: Dictionary,
	coarse: bool,
	season_key: int
) -> bool:
	var prof: RefCounted = resolve_or_queue(service, plan, x)
	var sig: String = service.build_sig(x)
	var pj: SeasonBatch.PanelJob = service._queue_panel(xrec, prof, coarse, sig, season_key)
	b.panels.append(pj)
	return true


## Resolves pair fighter profiles into [param b_profs] using [param panel_profs] and [param plan],
## enqueueing cache misses for background compilation instead of compiling synchronously.
static func queue_pairs_deferred(
	service: RatingService,
	plan: Plan,
	b: SeasonBatch,
	by_id: Dictionary,
	panel_profs: Dictionary
) -> void:
	var b_profs: Dictionary = b.profiles
	for f in b.pairs:
		for fid in [f.a, f.b]:
			if b_profs.has(fid) or plan.job_by_id.has(fid):
				continue
			var pa: RefCounted = panel_profs.get(fid, null) as RefCounted
			if pa == null:
				pa = resolve_or_queue(service, plan, by_id[fid])
			if pa != null:
				b_profs[fid] = pa


static func _copy_baseline_immutable(bl: Dictionary) -> Dictionary:
	var out: Dictionary = bl.duplicate(false)
	out["db"] = null
	out["items_tbl"] = _EMPTY_DICT
	out.erase("c_base")
	return out


static func _build_artifact_mirror_bidx(
	auc_pool: Array, is_gs: bool, min_art_tier: int, min_art_af: int, res_f: PackedFloat64Array, r_max: int
) -> Dictionary:
	var cash_entries: Array = []
	var elders: Array = []
	for raw_npc in auc_pool:
		var npc: Dictionary = raw_npc as Dictionary
		var r_idx: int = int(npc.get("realm_index", 0))
		if r_idx < min_art_tier:
			continue
		var lt_v: Variant = npc.get("linh_thach")
		var purse: float = float(lt_v) if lt_v != null else 0.0
		var cm: int = maxi(0, int(floor(purse - res_f[clampi(r_idx, 0, r_max)])))
		var rk: Variant = npc.get("sect_rank", "") if is_gs else null
		var is_elder: bool = is_gs and (rk == "truong_lao" or rk == "tong_chu")
		var in_c: bool = cm >= min_art_af
		if not in_c and not is_elder:
			continue
		var nid_v: Variant = npc.get("id", "")
		var nid: String = nid_v as String if nid_v is String else str(nid_v)
		var ent := {
			"npc": npc,
			"nid": nid,
			"cash_max": cm,
			"realm": r_idx,
			"is_elder": is_elder,
			"sect_id": str(npc.get("sect_id", "")) if is_elder else "",
			"in_cash": in_c,
		}
		if in_c:
			cash_entries.append(ent)
		if is_elder:
			elders.append(ent)
	_FastHelpers.sort_cash_desc(cash_entries)
	return {
		"min_thresh": min_art_af,
		"is_gs": is_gs,
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": {},
		"consignor_npcs": {},
	}


static func _build_fast_gs_visitors_for_artifacts(
	db: WorldDB,
	auc: Dictionary,
	pool_ctx: Dictionary,
	min_tier: int,
	min_af: int,
	res_f: PackedFloat64Array,
	r_max: int
) -> Array:
	if not db.is_people_soa_ready():
		return _Bidding.great_seat_visitor_pool_cached(db, auc, 3, pool_ctx)
	db.flush_s2_dirty_queue()
	var slot_recs: Array = db.slot_records_view()
	var s2_flags: PackedByteArray = db.s2_flags_view()
	var s2_realm: PackedInt32Array = db.s2_realm_view()
	var n_slots: int = slot_recs.size()
	if n_slots == 0 or s2_flags.size() != n_slots or s2_realm.size() != n_slots:
		return _Bidding.great_seat_visitor_pool_cached(db, auc, 3, pool_ctx)
	var seat_rid: String = str(auc.get("region_id", ""))
	var msid: String = str(auc.get("market_sect_id", ""))
	var mkt_regions: Dictionary = {}
	if msid != "":
		var mr_v: Variant = db.peek_record(WorldEconomy.TABLE, WorldEconomy.market_id(msid)).get("regions", null)
		if mr_v is Dictionary:
			for rid_k in mr_v as Dictionary:
				mkt_regions[str(rid_k)] = true
	var has_mkt_regs: bool = not mkt_regions.is_empty()
	var place_reg: Dictionary = _Pool.place_cache_region_map
	var out: Array = []
	for sl in n_slots:
		if (s2_flags[sl] & 7) != 1:
			continue
		var r: int = s2_realm[sl]
		if r < min_tier:
			continue
		var p_v: Variant = slot_recs[sl]
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if p.is_empty() or not bool(p.get("alive", false)):
			continue
		var pid_v: Variant = p.get("id")
		if pid_v == null or (pid_v is String and (pid_v as String) == ""):
			continue
		var rk: Variant = p.get("sect_rank", "")
		var is_elder: bool = rk == "truong_lao" or rk == "tong_chu"
		if r < 4 and not is_elder:
			if not has_mkt_regs:
				continue
			var loc_v: Variant = p.get("location_id")
			var loc: String = loc_v as String if loc_v is String else ("" if loc_v == null else str(loc_v))
			var pr: String = str(place_reg.get(loc, ""))
			if pr == "" or pr == seat_rid or not mkt_regions.has(pr):
				continue
		if not is_elder:
			var lt_v: Variant = p.get("linh_thach")
			var purse: float = float(lt_v) if lt_v != null else 0.0
			if maxi(0, int(floor(purse - res_f[clampi(r, 0, r_max)]))) < min_af:
				continue
		out.append(p)
	return out


## Selects `T-2` auction mirror finalists on the main thread (keeping unguarded [MarketEval] caches
## strictly single-threaded), appends [SeasonBatch.MirrorEval] slots to [param batch], and enqueues
## immutable snapshot mirror-compile jobs onto [param plan] for background execution.
static func plan_mirrors_deferred(
	gd: GameData,
	db: WorldDB,
	service: RatingService,
	plan: Plan,
	batch: SeasonBatch
) -> int:
	if gd == null or db == null or service == null or plan == null or batch == null or db.count(_Pool.TABLE) == 0:
		return 0
	var target_fire: int = int(batch.season) + 2
	var items_tbl: Dictionary = db.table_view("items")
	var auc_entries: Array = []
	for a in _Pool.active_auctions(db):
		if str(a.get("status", "")) != "announced" or int(a.get("fire_season", -1)) != target_fire:
			continue
		var lots_raw: Variant = a.get("lots", null)
		if not (lots_raw is Array):
			continue
		var art_lots: Array = []
		var min_art_af: int = 999999999
		var min_art_tier: int = 999
		var max_art_tier: int = -1
		var min_gs_af: int = 999999999
		var min_gs_tier: int = 999
		for raw_lot in lots_raw as Array:
			if not (raw_lot is Dictionary):
				continue
			var lot: Dictionary = raw_lot as Dictionary
			if str(lot.get("status", "pending")) != "pending":
				continue
			var item_id: String = str(lot.get("item_id", ""))
			var item_v: Variant = items_tbl.get(item_id, null)
			if not (item_v is Dictionary):
				continue
			var item: Dictionary = item_v as Dictionary
			if str(item.get("kind", "")) != "artifact" or Market.is_npc_trade_banned(item):
				continue
			var v_app: int = int(lot["v_appraised"]) if int(lot.get("v_appraised", 0)) > 0 else _MarketAppraisal.v_appraised(gd, item)
			var af: int = int(floor(0.90 * float(maxi(maxi(1, int(lot.get("reserve", 1))), int(floor(0.55 * float(v_app)))))))
			var it_tier: int = int(item.get("tier", 0))
			art_lots.append([lot, item, item_id, it_tier, af])
			if af < min_art_af:
				min_art_af = af
			if it_tier < min_art_tier:
				min_art_tier = it_tier
			if it_tier > max_art_tier:
				max_art_tier = it_tier
			if it_tier >= 3:
				if af < min_gs_af:
					min_gs_af = af
				if it_tier < min_gs_tier:
					min_gs_tier = it_tier
		if not art_lots.is_empty():
			auc_entries.append([a, art_lots, min_art_af, min_art_tier, max_art_tier, min_gs_af, min_gs_tier])
	if auc_entries.is_empty():
		return 0
	auc_entries.sort_custom(func(x: Array, y: Array) -> bool: return str((x[0] as Dictionary).get("id", "")) < str((y[0] as Dictionary).get("id", "")))
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var game_seed: int = int(batch.game_seed)
	var wanted_regs_m: Dictionary = {}
	_Pool.ensure_place_cache(db)
	for ae in auc_entries:
		var a_w: Dictionary = (ae as Array)[0] as Dictionary
		_Pool.collect_allowed_regions(
			db,
			str(a_w.get("place_id", "")),
			str(a_w.get("region_id", "")),
			str(a_w.get("market_sect_id", "")),
			wanted_regs_m
		)
	var pool_ctx: Dictionary = {"wanted_regs": wanted_regs_m} if not wanted_regs_m.is_empty() else {}
	var npc_tags_cache: Dictionary = {}
	var npc_combat_cache: Dictionary = {}
	var reserve_arr: Array = _MarketEval.reserve_by_realm(gd)
	var res_f := PackedFloat64Array()
	res_f.resize(reserve_arr.size())
	for ri in reserve_arr.size():
		res_f[ri] = float(reserve_arr[ri])
	var r_max: int = maxi(0, res_f.size() - 1)
	var gs_budgets: Variant = null
	var plan_sig_cache: Dictionary = {}
	var baseline_cache: Dictionary = service._mirror_baseline_cache
	var added: int = 0
	for ae in auc_entries:
		var ae_arr: Array = ae as Array
		var auc: Dictionary = ae_arr[0] as Dictionary
		var art_lots: Array = ae_arr[1] as Array
		var min_art_af: int = int(ae_arr[2])
		var min_art_tier: int = int(ae_arr[3])
		var max_art_tier: int = int(ae_arr[4])
		var min_gs_af: int = int(ae_arr[5])
		var min_gs_tier: int = int(ae_arr[6])
		var auc_id: String = str(auc.get("id", ""))
		var eval_cache: Dictionary = (
			auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
		)
		var is_gs_a: bool = bool(auc.get("is_great_seat", false))
		var use_fast_bidx: bool = not res_f.is_empty()
		var auc_pool: Array = _Pool.regional_bidder_pool_ctx(db, auc, pool_ctx, not use_fast_bidx)
		var auc_bidx: Variant = (
			_build_artifact_mirror_bidx(auc_pool, is_gs_a, min_art_tier, min_art_af, res_f, r_max)
			if use_fast_bidx
			else _Pool.build_auction_budget_idx(gd, db, auc, Array(auc.get("lots", [])), 0, auc_pool, reserve_arr)
		)
		if is_gs_a and gs_budgets == null and (max_art_tier >= 3 or (auc_bidx is Dictionary and not ((auc_bidx as Dictionary)["elders"] as Array).is_empty())):
			gs_budgets = _Pool.init_sect_auction_budgets(gd, db, true)
		var gs_vis_m: Variant = null
		if is_gs_a and max_art_tier >= 3:
			gs_vis_m = (
				_build_fast_gs_visitors_for_artifacts(db, auc, pool_ctx, min_gs_tier, min_gs_af, res_f, r_max)
				if use_fast_bidx
				else _Bidding.great_seat_visitor_pool_cached(db, auc, 3, pool_ctx)
			)
		for al_v in art_lots:
			var al: Array = al_v as Array
			var lot: Dictionary = al[0] as Dictionary
			var item: Dictionary = al[1] as Dictionary
			var item_id: String = al[2] as String
			for fin in _Bidding.select_stage2a_finalists(gd, db, auc, lot, item, null, gs_budgets if is_gs_a else null, auc_pool, reserve_arr, null, npc_tags_cache, npc_combat_cache, auc_bidx, gs_vis_m):
				var npc_id: String = str(fin.npc_id)
				if eval_cache.has("%s|%s" % [npc_id, item_id]):
					continue
				var npc: Dictionary = fin.npc as Dictionary
				if npc.is_empty() or item_id == "" or not items_tbl.has(item_id):
					continue
				var mp: Array
				if plan_sig_cache.has(npc_id):
					mp = plan_sig_cache[npc_id] as Array
				else:
					mp = RatingNatalPatch.mirror_sig_parts(service, npc)
					plan_sig_cache[npc_id] = mp
				var cur_sig: String = str(mp[0])
				var cur_nn_sig: String = str(mp[1])
				var cur_nat_eff: int = int(mp[2])
				var npc_snap: Dictionary = snapshot_person(plan, db, npc, item_id)
				var exact_prof_a: RefCounted = null
				var exact_build_a: Dictionary = _EMPTY_DICT
				var exact_meta: Dictionary = _EMPTY_DICT
				var baseline_snap: Dictionary = _EMPTY_DICT
				var patch_hit: Dictionary = _EMPTY_DICT
				if baseline_cache.has(npc_id):
					var cached: Dictionary = baseline_cache[npc_id] as Dictionary
					var c_sig: String = str(cached.get("_sig", ""))
					var c_bl: Variant = cached.get("baseline", null)
					var c_ba: Variant = cached.get("build_a", cached.get("build", null))
					var c_pa: Variant = cached.get("prof_a", cached.get("profile", null))
					if c_sig == cur_sig and c_ba is Dictionary and not (c_ba as Dictionary).is_empty() and c_pa is RefCounted:
						exact_prof_a = c_pa as RefCounted
						exact_build_a = c_ba as Dictionary
						var cm_v: Variant = cached.get("_natal_meta", null)
						if cm_v is Dictionary:
							exact_meta = cm_v as Dictionary
						if c_bl is Dictionary and (c_bl as Dictionary).get("pre_sheet") is StatSheet:
							baseline_snap = _copy_baseline_immutable(c_bl as Dictionary)
					elif (
						cur_nn_sig != ""
						and str(cached.get("_nn_sig", "")) == cur_nn_sig
						and c_bl is Dictionary
						and (c_bl as Dictionary).get("pre_sheet") is StatSheet
					):
						baseline_snap = _copy_baseline_immutable(c_bl as Dictionary)
						var pm_v: Variant = cached.get("_natal_meta", null)
						if pm_v is Dictionary and not (pm_v as Dictionary).is_empty() and c_pa is RefCounted and c_ba is Dictionary:
							patch_hit = {"profile": c_pa, "build": c_ba, "natal_meta": pm_v}
				if exact_prof_a == null and service._compiled.has(npc_id):
					var ch: Dictionary = service._compiled[npc_id] as Dictionary
					var ch_full: String = "%s|%s" % [str(ch.get("sig", "")), str(ch.get("eph", ""))]
					var ch_nn: String = "%s|%s" % [str(ch.get("non_natal_sig", "")), str(ch.get("non_natal_eph", ""))]
					if ch_full == cur_sig and ch.get("profile") is RefCounted and ch.get("build") is Dictionary:
						exact_prof_a = ch["profile"] as RefCounted
						exact_build_a = ch["build"] as Dictionary
						var hm_v: Variant = ch.get("natal_meta", null)
						if hm_v is Dictionary:
							exact_meta = hm_v as Dictionary
					elif (
						patch_hit.is_empty()
						and cur_nn_sig != ""
						and ch_nn == cur_nn_sig
						and ch.get("profile") is RefCounted
						and ch.get("build") is Dictionary
						and ch.get("natal_meta") is Dictionary
						and not (ch["natal_meta"] as Dictionary).is_empty()
					):
						patch_hit = {"profile": ch["profile"], "build": ch["build"], "natal_meta": ch["natal_meta"]}
				if exact_prof_a != null:
					if not batch.profiles.has(npc_id):
						batch.profiles[npc_id] = exact_prof_a
					if not batch.builds.has(npc_id):
						batch.builds[npc_id] = exact_build_a
				plan.mirror_jobs.append({
					"npc_id": npc_id,
					"item_id": item_id,
					"id_b": "%s|m|%s" % [npc_id, item_id],
					"target_slot": str(fin.target_slot),
					"displaced_id": str(fin.displaced_id),
					"npc_snap": npc_snap,
					"cur_sig": cur_sig,
					"cur_nn_sig": cur_nn_sig,
					"cur_nat_eff": cur_nat_eff,
					"prof_a": exact_prof_a,
					"build_a": exact_build_a,
					"natal_meta": exact_meta,
					"baseline_snap": baseline_snap,
					"patch_hit": patch_hit,
				})
				for duel_idx in range(n_mirror):
					batch.add_mirror(
						auc_id,
						npc_id,
						item_id,
						duel_idx,
						int(service._stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])),
						duel_idx % 2 == 1
					)
					added += 1
	return added


## Captures immutable native/data references on the main thread right before launching the batch thread.
static func freeze_handles(plan: Plan, service: RatingService) -> void:
	plan.core = service._plan_native_core
	plan.nk = service._plan_native_k
	plan.nlib = service._plan_native_lib
	plan.gd = service._gd
	plan.tree = service._plan_sheet_tree
	plan.spy = service._spy
	plan.snapshot_db.put("world", {"id": "w_clock", "season": service._plan_now_s})
	plan.snapshot_items_tbl = plan.snapshot_db.table_view("items")


static func _compile_native(core: Object, nk: RefCounted, nlib: RefCounted, build: Dictionary) -> RefCounted:
	var np_v: Variant = core.call(&"compile_build_file", nk, nlib, build)
	if np_v is RefCounted:
		var np: RefCounted = np_v as RefCounted
		if str(np.call(&"get_error")) == "":
			return np
	return null


## Executes all deferred profile compiles, natal fast-patches, and mirror swap compiles strictly
## against [member Plan.snapshot_db] on the [SeasonBatch] worker thread.
static func execute(batch: SeasonBatch, plan: Plan) -> void:
	if plan == null or plan.executed or batch == null:
		return
	plan.executed = true
	var snap_db: WorldDB = plan.snapshot_db
	var items_tbl: Dictionary = plan.snapshot_items_tbl
	var gd: GameData = plan.gd
	var tree: DaoDoTree = plan.tree
	var core: Object = plan.core
	var nk: RefCounted = plan.nk
	var nlib: RefCounted = plan.nlib
	var spy: float = plan.spy
	var scratch := Character.new()
	scratch.linh_can = LinhCan.new()
	var failed_ids: Dictionary = {}
	var prep_rank := {"for_ranking": true, "sheet_held_ready": true, "items_tbl": items_tbl}
	var swap_opts := {"for_ranking": true, "include_diagram": true}

	# 1. Compile queued panel & pair fighters (deduplicated).
	for raw_job in plan.compile_jobs:
		if batch._cancelled:
			_release_snapshot(plan)
			RatingNatalPatch.clear_shallow_character(scratch)
			return
		var job: Dictionary = raw_job as Dictionary
		var fid: String = str(job["id"])
		if str(job["kind"]) == "patch":
			var patched: Dictionary = RatingNatalPatch.try_fast_patch(
				core, nk, nlib, job["base_hit"] as Dictionary, int(job["nat_eff"])
			)
			if bool(patched.get("ok", false)):
				plan.profiles_compiled += 1
				plan.profiles_natal_patched += 1
				plan.compiled_out[fid] = {
					"sig": str(job["sig"]),
					"non_natal_sig": str(job["nn_sig"]),
					"eph": str(job["eph"]),
					"non_natal_eph": str(job["nn_eph"]),
					"nat_eff": int(job["nat_eff"]),
					"profile": patched["profile"],
					"build": patched["build"],
					"natal_meta": patched["meta"],
					"compiled_at_season": plan.season,
				}
				continue
			# Fallback to full compile on snapshot if patch unexpectedly declined.
			var fb_snap: Dictionary = plan.snap_people.get(fid, _EMPTY_DICT) as Dictionary
			if fb_snap.is_empty():
				failed_ids[fid] = true
				continue
			job["person_snap"] = fb_snap
		var p_snap: Dictionary = job["person_snap"] as Dictionary
		var c: Character = RatingNatalPatch.shallow_character_for_compile(p_snap, scratch)
		var sh: StatSheet = StatSheet.build_combat(c, gd, snap_db, tree)
		var build: Dictionary = FighterCompiler.character_build_file(c, gd, snap_db, sh, [], prep_rank, tree)
		var pay: Dictionary = Diagrams.panel_payload(gd, c, sh)
		if not pay.is_empty():
			build["diagram"] = pay
		var np: RefCounted = _compile_native(core, nk, nlib, build)
		plan.profiles_compiled += 1
		if np == null:
			failed_ids[fid] = true
			continue
		var nat_eff: int = int(job["nat_eff"])
		var natal_meta: Dictionary = (
			RatingNatalPatch.build_meta(c, gd, snap_db, sh, build, nat_eff, spy, items_tbl)
			if (c.natal_item_id != "" and not c.natal_paused and not c.is_beast and NativeFightPack.is_native_profile(np))
			else _EMPTY_DICT
		)
		plan.compiled_out[fid] = {
			"sig": str(job["sig"]),
			"non_natal_sig": str(job["nn_sig"]),
			"eph": str(job["eph"]),
			"non_natal_eph": str(job["nn_eph"]),
			"nat_eff": nat_eff,
			"profile": np,
			"build": build,
			"natal_meta": natal_meta,
			"realm_index": c.realm_index,
			"compiled_at_season": plan.season,
		}
	RatingNatalPatch.clear_shallow_character(scratch)

	# Wire compiled profiles into panels & pairs (dropping any failed compiles in exact order).
	if not plan.compile_jobs.is_empty():
		var dropped_panels := false
		for pj in batch.panels:
			if pj.profile == null:
				var ent_v: Variant = plan.compiled_out.get(pj.id, null)
				if ent_v is Dictionary:
					pj.profile = (ent_v as Dictionary)["profile"] as RefCounted
				else:
					dropped_panels = true
		if dropped_panels:
			var kept_panels: Array[SeasonBatch.PanelJob] = []
			for pj in batch.panels:
				if pj.profile != null:
					kept_panels.append(pj)
			batch.panels = kept_panels
		var b_profs: Dictionary = batch.profiles
		for fid_c in plan.compiled_out:
			var ent_c: Dictionary = plan.compiled_out[fid_c] as Dictionary
			if not b_profs.has(fid_c):
				b_profs[fid_c] = ent_c["profile"]
		if not failed_ids.is_empty():
			var kept_pairs: Array[SeasonBatch.PairFight] = []
			for f in batch.pairs:
				if b_profs.has(f.a) and b_profs.has(f.b) and not failed_ids.has(f.a) and not failed_ids.has(f.b):
					kept_pairs.append(f)
			batch.pairs = kept_pairs

	# 2. Compile deferred mirror swap pairs on the private snapshot DB.
	var failed_mirrors: Dictionary = {}
	var local_bl: Dictionary = {}  # npc_id -> {baseline, build_a, prof_a, natal_meta}
	for raw_mj in plan.mirror_jobs:
		if batch._cancelled:
			_release_snapshot(plan)
			return
		var mj: Dictionary = raw_mj as Dictionary
		var npc_id: String = str(mj["npc_id"])
		var item_id: String = str(mj["item_id"])
		var id_b: String = str(mj["id_b"])
		var npc_snap: Dictionary = mj["npc_snap"] as Dictionary
		var cur_sig: String = str(mj["cur_sig"])
		var cur_nn_sig: String = str(mj["cur_nn_sig"])
		var cur_nat_eff: int = int(mj["cur_nat_eff"])
		var prof_a: RefCounted = mj["prof_a"] as RefCounted
		var build_a: Dictionary = mj["build_a"] as Dictionary
		var meta_a: Dictionary = mj["natal_meta"] as Dictionary
		var bl: Dictionary = {}
		if local_bl.has(npc_id):
			var lb: Dictionary = local_bl[npc_id] as Dictionary
			bl = lb["baseline"] as Dictionary
			prof_a = lb["prof_a"] as RefCounted
			build_a = lb["build_a"] as Dictionary
			meta_a = lb["natal_meta"] as Dictionary
		else:
			if prof_a == null and plan.compiled_out.has(npc_id):
				var co: Dictionary = plan.compiled_out[npc_id] as Dictionary
				var co_sig: String = "%s|%s" % [str(co.get("sig", "")), str(co.get("eph", ""))]
				if co_sig == cur_sig:
					prof_a = co["profile"] as RefCounted
					build_a = co["build"] as Dictionary
					meta_a = co.get("natal_meta", _EMPTY_DICT) as Dictionary
			var bl_snap: Dictionary = mj["baseline_snap"] as Dictionary
			if not bl_snap.is_empty():
				bl = bl_snap.duplicate(false)
				bl["db"] = snap_db
				bl["items_tbl"] = items_tbl
				bl["c_base"] = RatingNatalPatch.shallow_character_for_compile(npc_snap)
				if prof_a == null:
					var ph: Dictionary = mj["patch_hit"] as Dictionary
					if not ph.is_empty():
						var pm: Dictionary = RatingNatalPatch.try_fast_patch(core, nk, nlib, ph, cur_nat_eff)
						if bool(pm.get("ok", false)):
							prof_a = pm["profile"] as RefCounted
							build_a = pm["build"] as Dictionary
							meta_a = pm["meta"] as Dictionary
							plan.profiles_compiled += 1
							plan.profiles_natal_patched += 1
					if prof_a == null:
						build_a = FighterCompiler.character_build_file_with_item_swap(bl, "", "", "", swap_opts)
						prof_a = _compile_native(core, nk, nlib, build_a)
						plan.profiles_compiled += 1
				if prof_a != null:
					bl["build_a"] = build_a
			else:
				bl = FighterCompiler.build_swap_baseline(npc_snap, gd, snap_db, tree, swap_opts)
				if prof_a == null:
					build_a = bl["build_a"] as Dictionary
					prof_a = _compile_native(core, nk, nlib, build_a)
					plan.profiles_compiled += 1
				else:
					bl["build_a"] = build_a
			if prof_a == null:
				failed_mirrors[id_b] = true
				continue
			local_bl[npc_id] = {"baseline": bl, "build_a": build_a, "prof_a": prof_a, "natal_meta": meta_a}
		var build_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(
			bl, item_id, str(mj["target_slot"]), str(mj["displaced_id"]), swap_opts
		)
		var prof_b: RefCounted = _compile_native(core, nk, nlib, build_b)
		plan.profiles_compiled += 1
		if prof_b == null:
			failed_mirrors[id_b] = true
			continue
		if not batch.profiles.has(npc_id):
			batch.profiles[npc_id] = prof_a
		if not batch.builds.has(npc_id):
			batch.builds[npc_id] = build_a
		batch.profiles[id_b] = prof_b
		batch.builds[id_b] = build_b
		if not plan.mirror_baselines_out.has(npc_id):
			var bl_out: Dictionary = bl.duplicate(false)
			bl_out["db"] = null
			bl_out["items_tbl"] = _EMPTY_DICT
			var ent_m := {
				"baseline": bl_out,
				"build_a": build_a,
				"prof_a": prof_a,
				"_sig": cur_sig,
				"_nn_sig": cur_nn_sig,
				"_nat_eff": cur_nat_eff,
				"compiled_at_season": plan.season,
			}
			if not meta_a.is_empty():
				ent_m["_natal_meta"] = meta_a
			plan.mirror_baselines_out[npc_id] = ent_m

	if not failed_mirrors.is_empty():
		var kept_mirrors: Array[SeasonBatch.MirrorEval] = []
		for m in batch.mirrors:
			if not failed_mirrors.has(m.id_b) and batch.profiles.has(m.id_a) and batch.profiles.has(m.id_b):
				kept_mirrors.append(m)
		batch.mirrors = kept_mirrors

	batch.diag_profiles_compiled += plan.profiles_compiled
	batch.diag_profiles_natal_patched += plan.profiles_natal_patched
	_release_snapshot(plan)


static func _release_snapshot(plan: Plan) -> void:
	plan.snapshot_db = null
	plan.snapshot_items_tbl = _EMPTY_DICT
	plan.snap_people.clear()
	plan.snap_items.clear()
	plan.snap_sects.clear()
	plan.snap_places.clear()
	plan.compile_jobs.clear()
	plan.job_by_id.clear()
	plan.mirror_jobs.clear()
	plan.core = null
	plan.nk = null
	plan.nlib = null
	plan.gd = null
	plan.tree = null


## Commits freshly compiled profiles and mirror baselines back to [param service] on the main thread
## inside [method RatingService.apply_batch], never overwriting newer-season entries or dead NPCs.
static func commit_caches(service: RatingService, batch: SeasonBatch) -> void:
	if service == null or batch == null or not (batch.bg_compile is Plan):
		return
	var plan: Plan = batch.bg_compile as Plan
	batch.bg_compile = null
	if service._db == null or not plan.executed:
		return
	var people_tbl: Dictionary = service._db.table_view("people")
	var items_tbl: Dictionary = service._db.table_view("items")
	var b_season: int = batch.season
	var compiled: Dictionary = service._compiled
	for fid_v in plan.compiled_out:
		var fid: String = str(fid_v)
		var pv: Variant = people_tbl.get(fid, null)
		if not (pv is Dictionary) or (pv as Dictionary).get("alive", false) != true:
			continue
		var cur_v: Variant = compiled.get(fid, null)
		if cur_v is Dictionary and int((cur_v as Dictionary).get("compiled_at_season", -1)) > b_season:
			continue
		var src: Dictionary = plan.compiled_out[fid_v] as Dictionary
		var ent := {
			"sig": src["sig"],
			"non_natal_sig": src["non_natal_sig"],
			"eph": src["eph"],
			"non_natal_eph": src["non_natal_eph"],
			"nat_eff": src["nat_eff"],
			"profile": src["profile"],
			"compiled_at_season": b_season,
		}
		var nm_v: Variant = src.get("natal_meta", _EMPTY_DICT)
		if (nm_v is Dictionary and not (nm_v as Dictionary).is_empty()) or int(src.get("realm_index", 0)) >= 1 or compiled.size() < 256 or service.worker_pool() != null:
			ent["build"] = src["build"]
			ent["natal_meta"] = nm_v
		compiled[fid] = ent
	var bc: Dictionary = service._mirror_baseline_cache
	for mid_v in plan.mirror_baselines_out:
		var mid: String = str(mid_v)
		var pv_m: Variant = people_tbl.get(mid, null)
		if not (pv_m is Dictionary) or (pv_m as Dictionary).get("alive", false) != true:
			continue
		var cur_m: Variant = bc.get(mid, null)
		if cur_m is Dictionary and int((cur_m as Dictionary).get("compiled_at_season", -1)) > b_season:
			continue
		if bc.size() >= _MIRROR_CACHE_CAP and not bc.has(mid):
			var drop_dead: Array = []
			for ek in bc:
				var ep: Variant = people_tbl.get(ek, null)
				if not (ep is Dictionary) or (ep as Dictionary).get("alive", false) != true:
					drop_dead.append(ek)
			for dk in drop_dead:
				bc.erase(dk)
			if bc.size() >= _MIRROR_CACHE_CAP:
				continue
		var src_m: Dictionary = plan.mirror_baselines_out[mid_v] as Dictionary
		var bl_store: Dictionary = (src_m["baseline"] as Dictionary).duplicate(false)
		bl_store["db"] = service._db
		bl_store["items_tbl"] = items_tbl
		src_m["baseline"] = bl_store
		bc[mid] = src_m
	service.cache_misses += plan.cache_misses
	service.cache_invalidations += plan.cache_invalidations
	plan.compiled_out.clear()
	plan.mirror_baselines_out.clear()
