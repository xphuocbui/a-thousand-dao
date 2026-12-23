class_name QueryGrandSim
extends RefCounted
## High-speed cached Grand-Sim v2 read-only query collaborator behind [GameQuery]
## (`ADR-0006`, `ADR-0010`, `ADR-0017` 2026-12-16 Addendum; `#50`, `#51`, `#52`).
##
## Guarantees:
## - ZERO `WorldDB` mutations and ZERO `session.rng` draws (`ADR-0002`, `ADR-0006`).
## - ZERO `static var` mutable caches (`ADR-0006`, `AC-GL-30`): all ephemeral caches live strictly
##   inside non-serialized `GameSession._read_cache["_grand_sim_cache"]`, keyed by
##   `(world_id, state_revision)` and automatically cleared on revision bump, world switch, or
##   [method clear_caches].
## - Every returned Dictionary / Array is deep-copied before handoff to callers.

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _QueryChronicle := preload("res://src/gameplay/session/query_chronicle.gd")
const _DaoLineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")
const _StorytellerRules := preload("res://src/gameplay/world/storyteller_rules.gd")

## Default rows per page for [method find_characters].
const FINDER_PAGE_SIZE: int = 50
## Hard upper bound on page size for [method find_characters].
const FINDER_MAX_PAGE_SIZE: int = 200
## Maximum cached query responses retained inside `_grand_sim_cache["pages"]`.
const MAX_CACHED_RESULTS: int = 48

## Canonical 4 new Grand-Sim v2 strategic map lenses.
const GRAND_SIM_LENSES := [
	"sect_realms",
	"live_dramas",
	"titans_relics",
	"legacy_ruins",
]

## Deterministic high-contrast Okabe-Ito-safe campaign washes for political sect territories.
const _SECT_PALETTE_HEX: Array[String] = [
	"#C23B22",
	"#005F99",
	"#007B5F",
	"#9A6300",
	"#8F3A73",
	"#2B6CA3",
	"#4A6B3E",
	"#A64A2E",
	"#5E3E78",
	"#2E6E5E",
	"#8B2E24",
	"#3B4F7A",
	"#6B5A32",
	"#7D3554",
	"#3E6B4F",
	"#966B36",
]

## Sino-Han calligraphic seal characters for the 6 Dynamic Named Ages (numeric modifiers
## come exclusively from `GameData.dynamic_ages()`, localized labels from `l10n/{en,vi}/dynamic_ages.json`).
const _DYNAMIC_ERA_HAN := {
	"great_compact": "大約太平",
	"warring_sects": "亂世宗門",
	"immortal_ascendance": "仙道興盛",
	"golden_trade": "商道繁榮",
	"demon_tide": "魔潮侵襲",
	"waning_qi": "靈氣衰微",
}

const _DEFAULT_REALM_LIFESPAN: PackedFloat32Array = [90.0, 180.0, 360.0, 720.0, 1440.0]
const _SEASON_LABELS_EN: PackedStringArray = ["Spring", "Summer", "Autumn", "Winter"]
const _SEASON_LABELS_VI: PackedStringArray = ["Xuân", "Hạ", "Thu", "Đông"]

## Zero-I/O localized short labels keyed 1:1 to the 8 real emergent arc families
## (`assets/data/npc_emergent_arcs.json` / `NpcArcEngine.FAMILIES`) and the 6 real 2-beat
## personal milestone kinds (`NpcMilestones.ALL_KINDS`) so hot queries never parse
## `prose_composer.json` (135 KB) from disk (`ADR-0010`).
const _ARC_FAMILY_LABELS := {
	"en": {
		"blood_vendetta": "Blood Vendetta",
		"forbidden_bond": "Forbidden Bond",
		"relic_scramble": "Relic Scramble",
		"mentor_betrayal": "Mentor Betrayal",
		"prodigy_rivalry": "Prodigy Rivalry",
		"sect_schism": "Sect Schism",
		"fallen_sect_revival": "Fallen Sect Revival",
		"hermit_inheritance": "Hermit Inheritance",
	},
	"vi": {
		"blood_vendetta": "Huyết Hải Thâm Thù",
		"forbidden_bond": "Nghiệt Duyên Cấm Kỵ",
		"relic_scramble": "Tranh Đoạt Dị Bảo",
		"mentor_betrayal": "Sư Môn Phản Bội",
		"prodigy_rivalry": "Thiên Kiêu Tranh Phong",
		"sect_schism": "Tông Môn Phân Liệt",
		"fallen_sect_revival": "Phục Hưng Cổ Phái",
		"hermit_inheritance": "Truyền Thừa Ẩn Sĩ",
	},
}

const _ARC_FAMILY_ALIASES := {
	"vengeance": "blood_vendetta",
	"revenge": "blood_vendetta",
	"forbidden_romance": "forbidden_bond",
	"romance": "forbidden_bond",
	"relic_hunt": "relic_scramble",
	"sect_coup": "sect_schism",
	"schism": "sect_schism",
	"rivalry": "prodigy_rivalry",
	"inheritance": "hermit_inheritance",
}

const _MILESTONE_LABELS := {
	"en": {
		"forge_signature_art_or_relic": "Signature Creation",
		"take_protege": "Taking a Protégé",
		"usurp_elder_seat": "Elder Seat Challenge",
		"found_branch_clan": "Branch Clan Founding",
		"seclusion_trial": "Seclusion Trial",
		"ruin_pilgrimage": "Ruin Pilgrimage",
		"avenge_fallen_kin": "Avenge Fallen Kin",
		"claim_sect_elder_seat": "Claim Sect Elder Seat",
		"alchemy_grand_concoction": "Grand Alchemy Concoction",
		"pilgrimage_holy_peak": "Holy Peak Pilgrimage",
	},
	"vi": {
		"forge_signature_art_or_relic": "Tự Sáng Tuyệt Học Pháp Bảo",
		"take_protege": "Thu Đồ Truyền Đạo",
		"usurp_elder_seat": "Tranh Đoạt Trưởng Lão Vị",
		"found_branch_clan": "Khai Lập Chi Tộc",
		"seclusion_trial": "Bế Quan Lịch Luyện",
		"ruin_pilgrimage": "Thám Hiểm Di Tích",
		"avenge_fallen_kin": "Báo Thù Huyết Thân",
		"claim_sect_elder_seat": "Tranh Vị Trưởng Lão",
		"alchemy_grand_concoction": "Luyện Chế Cực Phẩm Linh Đan",
		"pilgrimage_holy_peak": "Hành Hương Thánh Phong",
	},
}

## Bidirectional case-and-diacritic character classes for single-pass native C++ PCRE2 search
## matching `TextNorm.fold()` across NFC & NFD Vietnamese + ASCII corpora with ZERO bulk copy.
const _VI_REGEX_CLASS := {
	"a": "[aAàÀáÁạẠảẢãÃâÂầẦấẤậẬẩẨẫẪăĂằẰắẮặẶẳẲẵẴ]",
	"e": "[eEèÈéÉẹẸẻẺẽẼêÊềỀếẾệỆểỂễỄ]",
	"i": "[iIìÌíÍịỊỉỈĩĨ]",
	"o": "[oOòÒóÓọỌỏỎõÕôÔồỒốỐộỘổỔỗỖơƠờỜớỚợỢởỞỡỠ]",
	"u": "[uUùÙúÚụỤủỦũŨưƯừỪứỨựỰửỬữỮ]",
	"y": "[yYỳỲýÝỵỴỷỶỹỸ]",
	"d": "[dDđĐ]",
}

## Exact 67 lowercase Vietnamese non-ASCII letters matching `TextNorm._VI_FOLD_MAP` (for name sort).
const _VI_FOLD_GROUPS := [
	["a", ["à", "á", "ạ", "ả", "ã", "â", "ầ", "ấ", "ậ", "ẩ", "ẫ", "ă", "ằ", "ắ", "ặ", "ẳ", "ẵ"]],
	["e", ["è", "é", "ẹ", "ẻ", "ẽ", "ê", "ề", "ế", "ệ", "ể", "ễ"]],
	["i", ["ì", "í", "ị", "ỉ", "ĩ"]],
	["o", ["ò", "ó", "ọ", "ỏ", "õ", "ô", "ồ", "ố", "ộ", "ổ", "ỗ", "ơ", "ờ", "ớ", "ợ", "ở", "ỡ"]],
	["u", ["ù", "ú", "ụ", "ủ", "ũ", "ư", "ừ", "ứ", "ự", "ử", "ữ"]],
	["y", ["ỳ", "ý", "ỵ", "ỷ", "ỹ"]],
	["d", ["đ"]],
]

## Combining marks in Unicode U+0300..U+0323 used to detect NFD Vietnamese strings in native C++.
const _NFD_PROBES: PackedStringArray = [
	"\u0300", "\u0301", "\u0302", "\u0303", "\u0306", "\u0309", "\u031B", "\u0323",
]


## Clears all ephemeral Grand-Sim v2 query caches on [param s] (safe no-op when `s == null`).
static func clear_caches(s: Object = null) -> void:
	if s == null:
		return
	var rc_v: Variant = s.get("_read_cache")
	if rc_v is Dictionary:
		(rc_v as Dictionary).erase("_grand_sim_cache")


# --- 1. High-Speed Paginated Character Finder (< 8 ms cold / < 0.5 ms cached) ---


## Read-only. Continent-wide cultivator search & directory (`CharacterFinderWindow`, `#50` / `#51`,
## `ADR-0017` 2026-12-16 Addendum). Uses a lean per-`(world_id, state_revision)` flat index
## with native C++ `PackedInt64Array` / `PackedStringArray` sorting and native C++ bulk
## `TextNorm.fold()` Vietnamese/English diacritic-insensitive matching.
## Always returns a deep copy (`50` rows/page by default).
static func find_characters(
	s: GameSession, filters: Dictionary = {}, sort: Dictionary = {}, page: int = 0
) -> Dictionary:
	var req_page: int = maxi(0, page)
	var page_size: int = clampi(int(filters.get("page_size", FINDER_PAGE_SIZE)), 1, FINDER_MAX_PAGE_SIZE)
	if s == null or s.db == null:
		return {
			"total_count": 0,
			"page": req_page,
			"page_size": page_size,
			"total_pages": 0,
			"rows": [],
		}

	var preset: String = str(filters.get("preset", "")).strip_edges().to_lower()
	var living_only: bool = bool(filters.get("living_only", true))
	if preset in ["top_titans", "rising_prodigies", "in_active_drama", "free_agents"]:
		living_only = true
	var realm_min: int = int(filters.get("realm_min", -1))
	var realm_max: int = int(filters.get("realm_max", -1))
	var sect_filter: String = str(filters.get("sect_id", "")).strip_edges()
	var trait_filter: String = str(filters.get("trait", "")).strip_edges().to_lower()
	if trait_filter == "all" or trait_filter == "any":
		trait_filter = ""
	var drama_only: bool = bool(filters.get("drama_only", false))
	var has_in_arc_f: bool = filters.has("in_arc")
	var in_arc_f: bool = bool(filters.get("in_arc", false))
	var has_unmarried_f: bool = filters.has("unmarried")
	var unmarried_f: bool = bool(filters.get("unmarried", false))
	var watched_only: bool = bool(filters.get("watched_only", false))
	var raw_search: String = str(filters.get("search_text", filters.get("search", filters.get("query", "")))).strip_edges()
	var folded_search: String = TextNorm.fold(raw_search) if not raw_search.is_empty() else ""

	var sort_by: String = str(sort.get("by", sort.get("field", "realm_power"))).strip_edges().to_lower()
	if sort_by == "" or sort_by == "power" or sort_by == "realm":
		sort_by = "realm_power"
	elif sort_by in ["rising", "rising_fastest", "momentum_score"]:
		sort_by = "momentum"
	if not (sort_by in ["realm_power", "age", "memories", "name", "momentum"]):
		sort_by = "realm_power"
	var default_dir: String = "asc" if sort_by == "name" else "desc"
	var sort_dir: String = str(sort.get("dir", sort.get("order", default_dir))).strip_edges().to_lower()
	if sort_dir != "asc" and sort_dir != "desc":
		sort_dir = default_dir
	var sort_asc: bool = sort_dir == "asc"

	var loc_opt: Variant = filters.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(loc_opt if loc_opt is Object else null)
	var locale_code: String = _resolve_locale(filters, provider)
	var is_obs: bool = _is_observer_mode(s)
	var is_sb: bool = _is_sandbox_mode(s)
	var omniscient: bool = is_obs or is_sb

	var cache: Dictionary = _session_cache(s)
	var page_cache: Dictionary = cache["pages"] as Dictionary
	var page_key: String = "fc|%d|%s|%d|%d|%s|%s|%d|%d|%d|%d|%d|%d|%s|%s|%s|%d|%d|%s|%d" % [
		1 if living_only else 0,
		preset,
		realm_min,
		realm_max,
		sect_filter,
		trait_filter,
		1 if drama_only else 0,
		1 if has_in_arc_f else 0,
		1 if in_arc_f else 0,
		1 if has_unmarried_f else 0,
		1 if unmarried_f else 0,
		1 if watched_only else 0,
		folded_search,
		sort_by,
		sort_dir,
		req_page,
		page_size,
		locale_code,
		1 if omniscient else 0,
	]
	var hit_v: Variant = page_cache.get(page_key, null)
	if hit_v is Dictionary:
		return (hit_v as Dictionary).duplicate(true)

	var idx: Dictionary = _get_or_build_character_index(s, cache, living_only)
	var n: int = int(idx["count"])
	if n == 0:
		var empty_res := {
			"total_count": 0,
			"page": req_page,
			"page_size": page_size,
			"total_pages": 0,
			"rows": [],
		}
		_put_page_cache(page_cache, page_key, empty_res)
		return empty_res.duplicate(true)

	var recs: Array = idx["recs"] as Array
	var buckets: Array = idx["buckets"] as Array

	var need_search: bool = not folded_search.is_empty()
	var need_name_sort: bool = sort_by == "name"
	var need_trait: bool = not trait_filter.is_empty()
	var sect_loose_only: bool = sect_filter == "__loose__" or sect_filter == "loose" or sect_filter == "none"
	var has_sect_filter: bool = not sect_filter.is_empty()
	var is_default_sort: bool = sort_by == "realm_power" and not sort_asc
	var start_idx: int = req_page * page_size
	var end_idx: int = start_idx + page_size

	var no_filters: bool = (
		preset == ""
		and realm_min < 0
		and realm_max < 0
		and not has_sect_filter
		and not need_trait
		and not drama_only
		and not has_in_arc_f
		and not has_unmarried_f
		and not watched_only
		and not need_search
	)

	var page_indices := PackedInt32Array()
	var page_realms := PackedInt32Array()
	var page_powers := PackedFloat64Array()
	var total_count: int = 0
	var dao_lu_map: Dictionary = {}
	var has_dao_lu_map: bool = false

	if no_filters and is_default_sort:
		# Ultra-fast O(top_buckets) lazy path: sorts ONLY the realm buckets intersecting [start_idx, end_idx)!
		total_count = n
		if start_idx < n:
			var seen_b: int = 0
			for r in range(7, -1, -1):
				var b_raw: Array = buckets[r] as Array
				var b_sz: int = b_raw.size()
				if b_sz == 0:
					continue
				if seen_b + b_sz <= start_idx:
					seen_b += b_sz
					continue
				var sb: PackedInt64Array = _get_sorted_bucket(idx, s.db, r)
				var lo_k: int = maxi(0, start_idx - seen_b)
				var hi_k: int = mini(b_sz, end_idx - seen_b)
				for k in range(lo_k, hi_k):
					var sk: int = sb[k]
					page_indices.append(sk & 0x3FFFFF)
					page_realms.append(r)
					page_powers.append(float(0x3FFFFFFF - ((sk >> 22) & 0x3FFFFFFF)) * 0.1)
				seen_b += b_sz
				if seen_b >= end_idx:
					break
	else:
		# Lazy auxiliary structures built ONLY when a query actually needs them.
		var arc_info_by_pid: Dictionary = _get_arc_info_map(s.db, cache) if (preset == "in_active_drama" or has_in_arc_f or drama_only or sort_by == "momentum") else {}
		var feud_by_pid: Dictionary = _get_recent_feud_set(s.db, cache, s.year) if drama_only else {}
		var star_by_pid: Dictionary = _get_watched_star_map(s.db, cache) if watched_only else {}
		if preset == "free_agents" or has_unmarried_f:
			dao_lu_map = _get_dao_lu_set(s.db, cache)
			has_dao_lu_map = true
		var folded_names: PackedStringArray = PackedStringArray()
		var name_hits: Dictionary = {}
		var matching_sects: Dictionary = {}
		var matching_places: Dictionary = {}
		if need_search:
			name_hits = _search_raw_blob_hits(idx, folded_search)
			var folded_sects: Dictionary = _get_or_build_folded_sects(s.db, cache)
			for fsid in folded_sects:
				if (folded_sects[fsid] as String).contains(folded_search):
					matching_sects[fsid] = true
			var folded_places: Dictionary = _get_or_build_folded_places(s.db, cache)
			for fpid in folded_places:
				if (folded_places[fpid] as String).contains(folded_search):
					matching_places[fpid] = true
		if need_name_sort:
			folded_names = _get_or_build_folded_names(idx)

		var has_dirty_age: bool = false
		var s2_ages: PackedFloat64Array = PackedFloat64Array()
		var s2_dirty: PackedByteArray = PackedByteArray()
		var pslot: Dictionary = {}
		if preset == "rising_prodigies" or sort_by == "age" or sort_by == "momentum":
			has_dirty_age = s.db.has_dirty_ages()
			if has_dirty_age:
				s2_ages = s.db.s2_age_view()
				var raw_d_age: Variant = s.db.get("_s2_age_dirty")
				if raw_d_age is PackedByteArray:
					s2_dirty = raw_d_age as PackedByteArray
				else:
					has_dirty_age = false
				pslot = s.db.person_slots_view()

		var is_top_titans: bool = preset == "top_titans"
		var is_prodigies: bool = preset == "rising_prodigies"
		var is_drama: bool = preset == "in_active_drama"
		var is_free: bool = preset == "free_agents"
		var has_match_sects: bool = not matching_sects.is_empty()
		var has_match_places: bool = not matching_places.is_empty()
		var search_name_only_empty: bool = need_search and name_hits.is_empty() and not has_match_sects and not has_match_places

		var matched_sk := PackedInt64Array()
		var need_pid_in_loop: bool = is_prodigies or is_drama or is_free or drama_only or has_in_arc_f or has_unmarried_f or watched_only
		var r_lo: int = clampi(realm_min, 0, 7) if realm_min >= 0 else 0
		var r_hi: int = clampi(realm_max, 0, 7) if realm_max >= 0 else 7
		var cur_yr: int = s.year

		if not search_name_only_empty:
			if need_search and not has_match_sects and not has_match_places and name_hits.size() <= 256 and not is_top_titans:
				# Direct O(name_hits) path: skips scanning all 5,120 NPCs completely!
				var ratings_tbl_s: Dictionary = s.db.table_view(RatingService.TABLE)
				var has_r_s: bool = not ratings_tbl_s.is_empty()
				var valid_realm: PackedByteArray = idx["valid_realm"] as PackedByteArray
				var vr_sz: int = valid_realm.size()
				for hit_k in name_hits:
					var i: int = int(hit_k)
					if i < 0 or i >= vr_sz:
						continue
					var r_i: int = valid_realm[i]
					if r_i == 255:
						continue
					var p: Dictionary = recs[i] as Dictionary
					if r_i < r_lo or r_i > r_hi:
						continue
					var pid: String = str(p["id"]) if need_pid_in_loop else ""
					if not _row_passes_filters(
						p, pid, r_i, cur_yr,
						is_prodigies, is_drama, is_free, drama_only,
						has_sect_filter, sect_loose_only, sect_filter,
						has_in_arc_f, in_arc_f, has_unmarried_f, unmarried_f,
						watched_only, need_trait, trait_filter,
						arc_info_by_pid, feud_by_pid, star_by_pid, dao_lu_map,
						has_dirty_age, s2_ages, s2_dirty, pslot
					):
						continue
					var p_score: float = _person_power_fast(p, r_i, ratings_tbl_s, has_r_s)
					var p_int: int = clampi(int(p_score * 10.0 + 0.5), 0, 0x3FFFFFFF)
					matched_sk.append(((7 - r_i) << 54) | ((0x3FFFFFFF - p_int) << 22) | i)
				if is_default_sort:
					matched_sk.sort()
					total_count = matched_sk.size()
					var lim_s: int = mini(end_idx, total_count)
					for k in range(start_idx, lim_s):
						var sk_h: int = matched_sk[k]
						page_indices.append(sk_h & 0x3FFFFF)
						page_realms.append(7 - ((sk_h >> 54) & 7))
						page_powers.append(float(0x3FFFFFFF - ((sk_h >> 22) & 0x3FFFFFFF)) * 0.1)
				else:
					matched_sk.sort()
			else:
				# Realm-bucket scan from highest realm to lowest, sorting only buckets actually entered!
				var ord_seen: int = 0
				var need_bucket_power: bool = is_default_sort or is_top_titans or sort_by == "realm_power"
				var ratings_tbl_fb: Dictionary = s.db.table_view(RatingService.TABLE) if not need_bucket_power else {}
				var has_r_fb: bool = not ratings_tbl_fb.is_empty()
				for r in range(r_hi, r_lo - 1, -1):
					var b_raw: Array = buckets[r] as Array
					var b_sz: int = b_raw.size()
					if b_sz == 0:
						continue
					if is_top_titans and r < 3 and ord_seen >= 50:
						break
					if need_bucket_power:
						var sb: PackedInt64Array = _get_sorted_bucket(idx, s.db, r)
						var r_inv_bits: int = (7 - r) << 54
						for bk in b_sz:
							if is_top_titans and r < 3 and ord_seen >= 50:
								break
							ord_seen += 1
							var sk_b: int = sb[bk]
							var i: int = sk_b & 0x3FFFFF
							var p: Dictionary = recs[i] as Dictionary
							if need_search:
								if not name_hits.has(i):
									var hit_sp: bool = false
									if has_match_sects:
										var sv_s: Variant = p.get("sect_id", "")
										if sv_s is String and matching_sects.has(sv_s):
											hit_sp = true
									if not hit_sp and has_match_places:
										var pv_s: Variant = p.get("location_id", "")
										if pv_s is String and matching_places.has(pv_s):
											hit_sp = true
									if not hit_sp:
										continue
							var pid: String = str(p["id"]) if need_pid_in_loop else ""
							if not _row_passes_filters(
								p, pid, r, cur_yr,
								is_prodigies, is_drama, is_free, drama_only,
								has_sect_filter, sect_loose_only, sect_filter,
								has_in_arc_f, in_arc_f, has_unmarried_f, unmarried_f,
								watched_only, need_trait, trait_filter,
								arc_info_by_pid, feud_by_pid, star_by_pid, dao_lu_map,
								has_dirty_age, s2_ages, s2_dirty, pslot
							):
								continue
							if is_default_sort:
								if total_count >= start_idx and total_count < end_idx:
									page_indices.append(i)
									page_realms.append(r)
									page_powers.append(float(0x3FFFFFFF - ((sk_b >> 22) & 0x3FFFFFFF)) * 0.1)
								total_count += 1
							else:
								matched_sk.append(r_inv_bits | sk_b)
					else:
						var r_inv_bits2: int = (7 - r) << 54
						for bk in b_sz:
							var i: int = int(b_raw[bk])
							var p: Dictionary = recs[i] as Dictionary
							if need_search:
								if not name_hits.has(i):
									var hit_sp2: bool = false
									if has_match_sects:
										var sv_s2: Variant = p.get("sect_id", "")
										if sv_s2 is String and matching_sects.has(sv_s2):
											hit_sp2 = true
									if not hit_sp2 and has_match_places:
										var pv_s2: Variant = p.get("location_id", "")
										if pv_s2 is String and matching_places.has(pv_s2):
											hit_sp2 = true
									if not hit_sp2:
										continue
							var pid: String = str(p["id"]) if need_pid_in_loop else ""
							if not _row_passes_filters(
								p, pid, r, cur_yr,
								is_prodigies, is_drama, is_free, drama_only,
								has_sect_filter, sect_loose_only, sect_filter,
								has_in_arc_f, in_arc_f, has_unmarried_f, unmarried_f,
								watched_only, need_trait, trait_filter,
								arc_info_by_pid, feud_by_pid, star_by_pid, dao_lu_map,
								has_dirty_age, s2_ages, s2_dirty, pslot
							):
								continue
							var p_score2: float = _person_power_fast(p, r, ratings_tbl_fb, has_r_fb)
							var p_int2: int = clampi(int(p_score2 * 10.0 + 0.5), 0, 0x3FFFFFFF)
							matched_sk.append(r_inv_bits2 | ((0x3FFFFFFF - p_int2) << 22) | i)

		if not is_default_sort:
			total_count = matched_sk.size()
			if total_count > 0 and start_idx < total_count:
				var slice_end: int = mini(end_idx, total_count)
				if sort_by == "realm_power" and sort_asc:
					# `matched_sk` is already sorted descending by (realm, power); reverse slice!
					for k in range(start_idx, slice_end):
						var sk_r: int = matched_sk[total_count - 1 - k]
						page_indices.append(sk_r & 0x3FFFFF)
						page_realms.append(7 - ((sk_r >> 54) & 7))
						page_powers.append(float(0x3FFFFFFF - ((sk_r >> 22) & 0x3FFFFFFF)) * 0.1)
				elif sort_by == "name":
					var skeys := PackedStringArray()
					skeys.resize(total_count)
					for mi in total_count:
						var ci: int = matched_sk[mi] & 0x3FFFFF
						skeys[mi] = "%s\u0001%07d" % [folded_names[ci], mi]
					skeys.sort()
					for k in range(start_idx, slice_end):
						var pos_k: int = k if sort_asc else (total_count - 1 - k)
						var mi_k: int = int(skeys[pos_k].get_slice("\u0001", 1))
						var sk_m: int = matched_sk[mi_k]
						page_indices.append(sk_m & 0x3FFFFF)
						page_realms.append(7 - ((sk_m >> 54) & 7))
						page_powers.append(float(0x3FFFFFFF - ((sk_m >> 22) & 0x3FFFFFFF)) * 0.1)
				else:
					var ikeys := PackedInt64Array()
					ikeys.resize(total_count)
					if sort_by == "age":
						for mi in total_count:
							var ci: int = matched_sk[mi] & 0x3FFFFF
							var p_age: Dictionary = recs[ci] as Dictionary
							var av: float = _person_age_fast(p_age, str(p_age["id"]), has_dirty_age, s2_ages, s2_dirty, pslot)
							var aq: int = clampi(int(round(av * 10.0)), 0, 0x3FFFFFFF)
							var k_age: int = aq if sort_asc else (0x3FFFFFFF - aq)
							ikeys[mi] = (k_age << 22) | (mi & 0x3FFFFF)
					elif sort_by == "momentum":
						var ratings_tbl_m: Dictionary = s.db.table_view(RatingService.TABLE)
						var has_r_m: bool = not ratings_tbl_m.is_empty()
						for mi in total_count:
							var sk_mo: int = matched_sk[mi]
							var ci: int = sk_mo & 0x3FFFFF
							var r_mo: int = 7 - ((sk_mo >> 54) & 7)
							var p_mo: Dictionary = recs[ci] as Dictionary
							var pid_mo: String = str(p_mo["id"])
							var av_mo: float = _person_age_fast(p_mo, pid_mo, has_dirty_age, s2_ages, s2_dirty, pslot)
							var m_score: float = _compute_momentum_score(
								p_mo, pid_mo, r_mo, av_mo, cur_yr, ratings_tbl_m, has_r_m, arc_info_by_pid
							)
							var mq_i: int = clampi(int(round(m_score * 10.0)), 0, 0x3FFFFFFF)
							var k_mo: int = mq_i if sort_asc else (0x3FFFFFFF - mq_i)
							ikeys[mi] = (k_mo << 22) | (mi & 0x3FFFFF)
					else:
						for mi in total_count:
							var sk_mi: int = matched_sk[mi]
							var ci: int = sk_mi & 0x3FFFFF
							var m_v: Variant = (recs[ci] as Dictionary).get("memories", null)
							var mq: int = clampi((m_v as Array).size() if m_v is Array else 0, 0, 0xFFFF)
							var rq: int = 7 - ((sk_mi >> 54) & 7)
							var k_mem: int = mq if sort_asc else (0xFFFF - mq)
							var k_r: int = rq if sort_asc else (7 - rq)
							ikeys[mi] = (k_mem << 30) | (k_r << 24) | (mi & 0x3FFFFF)
					ikeys.sort()
					for k in range(start_idx, slice_end):
						var mi_k2: int = int(ikeys[k] & 0x3FFFFF)
						var sk_m2: int = matched_sk[mi_k2]
						page_indices.append(sk_m2 & 0x3FFFFF)
						page_realms.append(7 - ((sk_m2 >> 54) & 7))
						page_powers.append(float(0x3FFFFFFF - ((sk_m2 >> 22) & 0x3FFFFFFF)) * 0.1)

	# Build rich deep-copied row DTOs strictly for the <= 50 rows on this page (ZERO disk I/O).
	var sect_tbl: Dictionary = s.db.table_view("sects")
	var places_tbl: Dictionary = s.db.table_view("places")
	var people_tbl: Dictionary = s.db.table_view("people")
	var arc_info_map: Dictionary = _get_arc_info_map(s.db, cache)
	var star_map: Dictionary = _get_watched_star_map(s.db, cache)
	var tie_idx_ready: bool = s.db.is_tie_index_ready()
	if not has_dao_lu_map and not tie_idx_ready:
		dao_lu_map = _get_dao_lu_set(s.db, cache)
		has_dao_lu_map = true
	var rank_map: Dictionary = _ensure_top_ranks(idx, s.db)
	var realm_lifespans: PackedFloat32Array = _realm_lifespans(s.gd)
	var rl_sz: int = realm_lifespans.size()
	var has_dirty_age_r: bool = s.db.has_dirty_ages()
	var s2_ages_r: PackedFloat64Array = s.db.s2_age_view() if has_dirty_age_r else PackedFloat64Array()
	var raw_d_age_r: Variant = s.db.get("_s2_age_dirty") if has_dirty_age_r else null
	var s2_dirty_r: PackedByteArray = (raw_d_age_r as PackedByteArray) if (raw_d_age_r is PackedByteArray) else PackedByteArray()
	if has_dirty_age_r and s2_dirty_r.is_empty():
		has_dirty_age_r = false
	var pslot_r: Dictionary = s.db.person_slots_view() if has_dirty_age_r else {}
	var is_vi_fc: bool = locale_code.begins_with("vi")
	var loose_label: String = _l10n_t(provider, "ui.sect.loose", "Tán Tu" if is_vi_fc else "Rogue Cultivator")
	var short_bank: Dictionary = {
		"families": _ARC_FAMILY_LABELS["vi" if is_vi_fc else "en"],
		"milestones": _MILESTONE_LABELS["vi" if is_vi_fc else "en"],
	}
	var now_s: int = s.season_index()
	var now_y: int = s.year
	var ratings_tbl_dto: Dictionary = s.db.table_view(RatingService.TABLE)
	var has_ratings_dto: bool = not ratings_tbl_dto.is_empty()
	var has_feud_dto_map: bool = drama_only or (cache.get("feud_by_pid", null) is Dictionary) or not tie_idx_ready
	var feud_dto_map: Dictionary = _get_recent_feud_set(s.db, cache, now_y) if has_feud_dto_map else {}
	var rows: Array[Dictionary] = []

	for row_k in page_indices.size():
		var ci: int = page_indices[row_k]
		var p: Dictionary = recs[ci] as Dictionary
		var pid: String = str(p["id"])
		var is_alive: bool = p.get("alive", true) == true
		var is_dead: bool = not is_alive
		var r_idx: int = page_realms[row_k]
		var p_pow: float = page_powers[row_k]
		var stg: int = int(p.get("stage", 0))
		var sid: String = str(p.get("sect_id", "")).strip_edges()
		var srec_v: Variant = sect_tbl.get(sid, null) if sid != "" else null
		var srec: Dictionary = srec_v as Dictionary if srec_v is Dictionary else {}
		var sect_name: String = str(srec.get("name", sid)) if not srec.is_empty() else loose_label
		var pl_id: String = str(p.get("location_id", "")).strip_edges()
		var pl_v: Variant = places_tbl.get(pl_id, null) if pl_id != "" else null
		var place_name: String = str((pl_v as Dictionary).get("name", pl_id)) if pl_v is Dictionary else ""

		var age_v: float = _person_age_fast(p, pid, has_dirty_age_r and is_alive, s2_ages_r, s2_dirty_r, pslot_r)
		var span_v: float
		var raw_span: Variant = p.get("lifespan", null)
		if raw_span != null and float(raw_span) > 0.0:
			span_v = float(raw_span)
		else:
			var base_span: float = realm_lifespans[clampi(r_idx, 0, rl_sz - 1)] if rl_sz > 0 else 90.0
			span_v = maxf(1.0, base_span + float(p.get("lifespan_bonus", 0.0)))

		var ag_v: Variant = p.get("agent", null)
		var ag: Dictionary = ag_v as Dictionary if ag_v is Dictionary else {}
		var has_arc: bool = arc_info_map.has(pid) or (not ag.is_empty() and str(ag.get("arc_id", "")) != "")
		var msd_v: Variant = ag.get("milestone", null) if not ag.is_empty() else null
		var has_ms: bool = msd_v is Dictionary and not (msd_v as Dictionary).is_empty()
		var can_see_ag: bool = omniscient or _can_see_npc_agency_fast(s, p)

		var arc_id: String = ""
		var arc_label: String = ""
		if has_arc and can_see_ag:
			var ainfo_v: Variant = arc_info_map.get(pid, null)
			if ainfo_v is Dictionary:
				var ainfo: Dictionary = ainfo_v as Dictionary
				arc_id = str(ainfo.get("arc_id", ""))
				arc_label = _format_arc_short_label(ainfo, short_bank, is_vi_fc)
			elif not ag.is_empty():
				arc_id = str(ag.get("arc_id", ""))
		var ms_label: String = ""
		if has_ms and can_see_ag:
			ms_label = _format_milestone_short_label(msd_v as Dictionary, now_s, short_bank, is_vi_fc)

		var mems_v: Variant = p.get("memories", null)
		var mem_cnt: int = (mems_v as Array).size() if mems_v is Array else 0
		var r_label: String = _QueryChronicle.format_realm_label(s.gd, r_idx, stg, not is_vi_fc)
		var traits_out: Array[String] = _extract_trait_ids(p)
		var pf: Dictionary = _QCommon.portrait_fields(s.gd, p, srec) if s.gd != null else {}
		var is_watched: bool = star_map.has(pid) or p.get("observer_watched") == true
		var is_married: bool = (
			_person_is_married(p, pid, dao_lu_map)
			if has_dao_lu_map
			else _person_is_married_indexed(p, pid, s.db, people_tbl)
		)

		var mom_score: float = _compute_momentum_score(
			p, pid, r_idx, age_v, now_y, ratings_tbl_dto, has_ratings_dto, arc_info_map
		)
		var has_dr: bool = (
			_person_has_drama(p, pid, now_y, arc_info_map, feud_dto_map)
			if has_feud_dto_map
			else _person_has_drama_indexed(p, pid, now_y, arc_info_map, s.db)
		)
		var mom_reason: String = _compute_momentum_reason(
			p, pid, r_idx, age_v, now_y, ratings_tbl_dto, has_ratings_dto, arc_info_map,
			has_arc, has_ms, has_dr, provider, locale_code
		)
		var drama_label: String = ""
		if has_dr and arc_label == "" and ms_label == "":
			drama_label = _compute_drama_label(
				p, pid, now_y, feud_dto_map, has_feud_dto_map, s.db, provider, locale_code, is_vi_fc
			)
		rows.append({
			"id": pid,
			"person_id": pid,
			"name": str(p.get("name", pid)),
			"alive": is_alive,
			"dead": is_dead,
			"realm_index": r_idx,
			"stage": stg,
			"realm_label": r_label,
			"power_score": p_pow,
			"momentum_score": mom_score,
			"momentum_reason": mom_reason,
			"has_drama": has_dr,
			"drama_label": drama_label,
			"rating_rank": int(rank_map.get(ci, -1)),
			"age": age_v,
			"lifespan": span_v,
			"sect_id": sid,
			"sect_name": sect_name,
			"sect_rank": str(p.get("sect_rank", "")),
			"place_id": pl_id,
			"place_name": place_name,
			"in_arc": has_arc,
			"active_arc_id": arc_id,
			"active_arc_label": arc_label,
			"has_milestone": has_ms,
			"active_milestone_label": ms_label,
			"memory_count": mem_cnt,
			"unmarried": not is_married,
			"watched": is_watched,
			"star_level": int(star_map.get(pid, 2 if is_watched else 0)),
			"cast_key": str(p.get("cast_key", "")),
			"traits": traits_out,
			"portrait_fields": pf,
		})

	var total_pages: int = ceili(float(total_count) / float(page_size)) if total_count > 0 else 0
	var out := {
		"total_count": total_count,
		"page": req_page,
		"page_size": page_size,
		"total_pages": total_pages,
		"rows": rows,
	}
	_put_page_cache(page_cache, page_key, out)
	return out.duplicate(true)


# --- 2. World Ledgers Tab VI "ledger" (< 3 ms) --------------------------------


## Read-only. Serves `WorldLegendsWindow` Tab VI (`"ledger"`) and the Z1 Dynamic Era Pill
## in one cached deep-copy call (`< 3 ms`, `ADR-0017` 2026-12-16 Addendum, `#52`).
## Defensively hydrates additive defaults for legacy `SAVE_VERSION = 3` saves lacking v2 keys.
static func world_ledgers_ledger_tab(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null:
		return _empty_ledger_tab()

	var loc_opt: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(loc_opt if loc_opt is Object else null)
	var locale_code: String = _resolve_locale(opts, provider)
	var lineages_lim: int = clampi(int(opts.get("lineages_limit", 32)), 1, 128)
	var cache: Dictionary = _session_cache(s)
	var page_cache: Dictionary = cache["pages"] as Dictionary
	var cache_key: String = "ledger|%s|%d" % [locale_code, lineages_lim]
	var hit_v: Variant = page_cache.get(cache_key, null)
	if hit_v is Dictionary:
		return (hit_v as Dictionary).duplicate(true)

	var db: WorldDB = s.db
	var w_rec: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var sects_tbl: Dictionary = db.table_view("sects")
	var places_tbl: Dictionary = db.table_view("places")
	var people_tbl: Dictionary = db.table_view("people")
	var is_vi: bool = locale_code.begins_with("vi")
	var prose_bank: Dictionary = {}
	var da_cfg: Dictionary = _dynamic_ages_cfg(s.gd)
	var da_l10n: Dictionary = _load_dynamic_ages_l10n(cache, provider, locale_code)
	var arch_by_id: Dictionary = da_cfg.get("archetypes_by_id", {}) as Dictionary if da_cfg.get("archetypes_by_id") is Dictionary else {}
	var init_era_id: String = str(da_cfg.get("initial_era_id", "great_compact")).strip_edges()
	if init_era_id == "":
		init_era_id = "great_compact"

	# 1. Dynamic Eras + Active Era DTO (modifiers read directly from `gd.dynamic_ages()`).
	var active_era_id: String = str(w_rec.get("active_era_id", init_era_id)).strip_edges()
	if active_era_id == "":
		active_era_id = init_era_id
	var active_start_yr: int = int(w_rec.get("active_era_start_year", 1200))

	var raw_dyn_eras: Array = []
	if w_rec.get("dynamic_eras") is Array and not (w_rec["dynamic_eras"] as Array).is_empty():
		raw_dyn_eras = w_rec["dynamic_eras"] as Array
	elif w_rec.get("eras") is Array:
		raw_dyn_eras = w_rec["eras"] as Array

	var eras_out: Array[Dictionary] = []
	var active_era_dto: Dictionary = {}
	for raw_e in raw_dyn_eras:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var eid: String = str(ed.get("id", ed.get("era_id", ""))).strip_edges()
		var arch_id: String = str(ed.get("archetype_id", ed.get("archetype", eid))).strip_edges().to_lower()
		var era_l10n: Dictionary = _localized_era_record(arch_id, da_l10n)
		var s_yr: int = int(ed.get("start_year", ed.get("from", 1200)))
		var e_yr: int = int(ed.get("end_year", ed.get("to", -1)))
		var era_label: String = _localized_era_name(arch_id, ed, era_l10n, prose_bank, is_vi)
		var mods: Dictionary = (
			(ed["modifiers"] as Dictionary).duplicate(true)
			if ed.get("modifiers") is Dictionary and not (ed["modifiers"] as Dictionary).is_empty()
			else _era_modifiers_for(da_cfg, arch_id)
		)
		var yrs_active: int = maxi(0, (s.year if e_yr < 0 else e_yr) - s_yr)
		var row_e := {
			"id": eid if eid != "" else arch_id,
			"archetype_id": arch_id if arch_id != "" else init_era_id,
			"name": era_label,
			"short_name": str(era_l10n.get("short_name", era_label)),
			"name_hv": str(ed.get("name_hv", era_l10n.get("subtitle", ""))),
			"name_han": (str(ed.get("name_han", _DYNAMIC_ERA_HAN.get(arch_id, ""))) if is_vi else ""),
			"desc": str(era_l10n.get("desc", "")),
			"modifier_summary": str(era_l10n.get("modifier_summary", "")),
			"start_year": s_yr,
			"end_year": e_yr,
			"years_active": yrs_active,
			"trigger_reason": str(ed.get("trigger_reason", "")),
			"modifiers": mods,
		}
		eras_out.append(row_e)
		if (eid == active_era_id or arch_id == active_era_id) and e_yr < 0:
			active_era_dto = row_e.duplicate(true)
		elif active_era_dto.is_empty() and (eid == active_era_id or arch_id == active_era_id):
			active_era_dto = row_e.duplicate(true)

	if active_era_dto.is_empty():
		var arch_fb: String = active_era_id.to_lower()
		if not arch_by_id.has(arch_fb):
			arch_fb = init_era_id
		var era_l10n_fb: Dictionary = _localized_era_record(arch_fb, da_l10n)
		var fb_label: String = _localized_era_name(arch_fb, {}, era_l10n_fb, prose_bank, is_vi)
		active_era_dto = {
			"id": active_era_id,
			"archetype_id": arch_fb,
			"name": fb_label,
			"short_name": str(era_l10n_fb.get("short_name", fb_label)),
			"name_hv": str(era_l10n_fb.get("subtitle", "")),
			"name_han": (str(_DYNAMIC_ERA_HAN.get(arch_fb, "")) if is_vi else ""),
			"desc": str(era_l10n_fb.get("desc", "")),
			"modifier_summary": str(era_l10n_fb.get("modifier_summary", "")),
			"start_year": active_start_yr,
			"end_year": -1,
			"years_active": maxi(0, s.year - active_start_yr),
			"trigger_reason": "",
			"modifiers": _era_modifiers_for(da_cfg, arch_fb),
		}

	# 2. Great Powers DTO (defensively supporting both `ranked` and `rankings`).
	var gp_raw: Dictionary = w_rec.get("great_powers", {}) as Dictionary if w_rec.get("great_powers") is Dictionary else {}
	var gp_list_raw: Array = []
	if gp_raw.get("ranked") is Array:
		gp_list_raw = gp_raw["ranked"] as Array
	elif gp_raw.get("rankings") is Array:
		gp_list_raw = gp_raw["rankings"] as Array
	var gp_ranked: Array[Dictionary] = []
	for idx_g in gp_list_raw.size():
		var rv: Variant = gp_list_raw[idx_g]
		if not (rv is Dictionary):
			continue
		var gd_r: Dictionary = rv as Dictionary
		var sid: String = str(gd_r.get("sect_id", "")).strip_edges()
		var srec_v: Variant = sects_tbl.get(sid, null)
		var srec: Dictionary = srec_v as Dictionary if srec_v is Dictionary else {}
		var sname: String = str(srec.get("name", sid))
		gp_ranked.append({
			"sect_id": sid,
			"sect_name": sname,
			"color": _sect_color_for_id(sid),
			"rank": int(gd_r.get("rank", idx_g + 1)),
			"power_score": float(gd_r.get("power_score", 0.0)),
			"regions": int(gd_r.get("regions", Array(srec.get("regions", [])).size())),
			"members": int(gd_r.get("members", Array(srec.get("members", [])).size())),
			"treasury": float(gd_r.get("treasury", float(srec.get("treasury", 0.0)))),
		})
	var gp_streaks: Dictionary = (gp_raw["streaks"] as Dictionary).duplicate(true) if gp_raw.get("streaks") is Dictionary else {}
	var gp_history: Array = (gp_raw["history"] as Array).duplicate(true) if gp_raw.get("history") is Array else []
	var great_powers_dto := {
		"ranked": gp_ranked,
		"streaks": gp_streaks,
		"hegemon_id": str(gp_raw.get("hegemon_id", "")).strip_edges(),
		"hegemony_ratio": float(gp_raw.get("hegemony_ratio", 1.0)),
		"history": gp_history,
	}

	# 3. Permanent Ruins DTO.
	var ruins_out: Array[Dictionary] = []
	var raw_ruins: Array = w_rec.get("ruins", []) as Array if w_rec.get("ruins") is Array else []
	for raw_ru in raw_ruins:
		if not (raw_ru is Dictionary):
			continue
		var ru: Dictionary = raw_ru as Dictionary
		var rid: String = str(ru.get("id", ru.get("ruin_id", ""))).strip_edges()
		var rpid: String = str(ru.get("place_id", "")).strip_edges()
		var pl_v: Variant = places_tbl.get(rpid, null)
		var pname: String = str((pl_v as Dictionary).get("name", rpid)) if pl_v is Dictionary else rpid
		var src_sid: String = str(ru.get("source_sect_id", ru.get("origin_sect_id", ""))).strip_edges()
		var src_pid: String = str(ru.get("source_person_id", ru.get("origin_person_id", ""))).strip_edges()
		var src_sname: String = str((sects_tbl.get(src_sid, {}) as Dictionary).get("name", src_sid)) if src_sid != "" and sects_tbl.get(src_sid) is Dictionary else ""
		var src_pname: String = str((people_tbl.get(src_pid, {}) as Dictionary).get("name", src_pid)) if src_pid != "" and people_tbl.get(src_pid) is Dictionary else ""
		var t_parts: Dictionary = (ru["title_parts"] as Dictionary).duplicate(true) if ru.get("title_parts") is Dictionary else {}
		var r_kind: String = _normalize_ruin_kind(str(ru.get("kind", "sect_fall")))
		var r_status: String = str(ru.get("status", "ruined")).strip_edges()
		var r_title: String = _localized_ruin_title(ru, pname, src_sname, src_pname, r_kind, is_vi, da_l10n)
		ruins_out.append({
			"id": rid,
			"place_id": rpid,
			"place_name": pname,
			"kind": r_kind,
			"status": r_status,
			"map_active": bool(ru.get("map_active", true)),
			"year": int(ru.get("year", ru.get("created_year", 1200))),
			"source_sect_id": src_sid,
			"source_sect_name": src_sname,
			"source_person_id": src_pid,
			"source_person_name": src_pname,
			"stash_acct": str(ru.get("stash_acct", "")),
			"salvage_eligible": bool(ru.get("salvage_eligible", false)),
			"delve_count": int(ru.get("delve_count", 0)),
			"title_parts": t_parts,
			"title": r_title,
		})

	# 4. Top Dao Lineages DTO (sorted by renown_points desc, renown desc, id asc).
	var dao_lineages_top: Array[Dictionary] = []
	var lins_raw: Dictionary = w_rec.get("dao_lineages", {}) as Dictionary if w_rec.get("dao_lineages") is Dictionary else {}
	if not lins_raw.is_empty():
		var lin_arr: Array[Dictionary] = []
		for raw_lid in lins_raw:
			var lv: Variant = lins_raw[raw_lid]
			if not (lv is Dictionary):
				continue
			var ld: Dictionary = lv as Dictionary
			var lid: String = str(ld.get("id", raw_lid))
			var fid: String = str(ld.get("founder_id", "")).strip_edges()
			var hid: String = str(ld.get("heir_id", "")).strip_edges()
			var lsid: String = str(ld.get("sect_id", "")).strip_edges()
			var fname: String = str((people_tbl.get(fid, {}) as Dictionary).get("name", fid)) if fid != "" and people_tbl.get(fid) is Dictionary else ""
			var hname: String = str((people_tbl.get(hid, {}) as Dictionary).get("name", hid)) if hid != "" and people_tbl.get(hid) is Dictionary else ""
			var lsname: String = str((sects_tbl.get(lsid, {}) as Dictionary).get("name", lsid)) if lsid != "" and sects_tbl.get(lsid) is Dictionary else ""
			var living_cnt: int = 0
			var mems: Array = Array(ld.get("member_ids", []))
			for rm in mems:
				var mp_v: Variant = people_tbl.get(str(rm), null)
				if mp_v is Dictionary and bool((mp_v as Dictionary).get("alive", false)):
					living_cnt += 1
			var disp_name: String = _localized_lineage_name(ld, fname, prose_bank, is_vi)
			lin_arr.append({
				"id": lid,
				"name": disp_name,
				"kind": str(ld.get("kind", _DaoLineages.KIND_BLOOD)),
				"founder_id": fid,
				"founder_name": fname,
				"heir_id": hid,
				"heir_name": hname,
				"founded_year": int(ld.get("founded_year", 1200)),
				"sect_id": lsid,
				"sect_name": lsname,
				"renown": int(ld.get("renown", 0)),
				"renown_points": float(ld.get("renown_points", 0.0)),
				"cult_bonus": float(ld.get("cult_bonus", 0.0)),
				"bt_bonus": float(ld.get("bt_bonus", 0.0)),
				"blessed": bool(ld.get("blessed", false)),
				"living_members": living_cnt,
				"member_count": mems.size(),
			})
		lin_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: float = float(a["renown_points"])
			var pb: float = float(b["renown_points"])
			if not is_equal_approx(pa, pb):
				return pa > pb
			var ra: int = int(a["renown"])
			var rb: int = int(b["renown"])
			if ra != rb:
				return ra > rb
			return str(a["id"]) < str(b["id"])
		)
		var take_n: int = mini(lin_arr.size(), lineages_lim)
		for li in take_n:
			dao_lineages_top.append(lin_arr[li])

	# 5. Columnar Annual Series (defensively normalizing `years`/`year`, `era_ids`/`era_id`,
	#    and `resolution_years` for 5-year downsampled vs 1-year annual segments).
	var as_raw: Dictionary = w_rec.get("annual_series", {}) as Dictionary if w_rec.get("annual_series") is Dictionary else {}
	var years_col: Array = _arr_copy(as_raw.get("years", as_raw.get("year", [])))
	var era_ids_col: Array = _arr_copy(as_raw.get("era_ids", as_raw.get("era_id", [])))
	var resolution_col: Array[int] = _resolve_series_resolution_years(as_raw, years_col)
	var annual_series_dto := {
		"years": years_col,
		"resolution_years": resolution_col,
		"living_pop": _arr_copy(as_raw.get("living_pop", [])),
		"realm_counts": _arr_copy(as_raw.get("realm_counts", [])),
		"births": _arr_copy(as_raw.get("births", [])),
		"deaths_nat": _arr_copy(as_raw.get("deaths_nat", [])),
		"deaths_viol": _arr_copy(as_raw.get("deaths_viol", [])),
		"money_supply": _arr_copy(as_raw.get("money_supply", [])),
		"gdp_turnover": _arr_copy(as_raw.get("gdp_turnover", [])),
		"avg_price_idx": _arr_copy(as_raw.get("avg_price_idx", [])),
		"commons_min_cover": _arr_copy(as_raw.get("commons_min_cover", [])),
		"auction_vol": _arr_copy(as_raw.get("auction_vol", [])),
		"active_wars": _arr_copy(as_raw.get("active_wars", [])),
		"active_arcs": _arr_copy(as_raw.get("active_arcs", [])),
		"era_ids": era_ids_col,
		"top_sects": _arr_copy(as_raw.get("top_sects", [])),
	}

	# 6. Storyteller Rules (read-only deep copy with safe 1.0 defaults on legacy saves).
	var rules_dto: Dictionary = _StorytellerRules.get_rules(db, s.gd).duplicate(true)

	var out := {
		"tab": "ledger",
		"year": s.year,
		"season": s.season,
		"state_revision": s.state_revision,
		"active_era": active_era_dto,
		"eras": eras_out,
		"great_powers": great_powers_dto,
		"ruins": ruins_out,
		"dao_lineages_top": dao_lineages_top,
		"annual_series": annual_series_dto,
		"storyteller_rules": rules_dto,
	}
	_put_page_cache(page_cache, cache_key, out)
	return out.duplicate(true)


# --- 3. 4 Strategic Grand-Sim v2 Map Lenses (< 5 ms per lens) -----------------


## Read-only. Cached strategic map lens overlay DTO (`< 5 ms` per lens, `ADR-0017` 2026-12-16
## Addendum) for `"sect_realms"`, `"live_dramas"`, `"titans_relics"`, and `"legacy_ruins"`.
## Returns deep-copied `{lens_id, state_revision, places: {place_id -> {tint, score, pin_kind,
## ref_id, label, count}}, legend: Array}`.
static func map_lens_data(s: GameSession, lens_id: String, opts: Dictionary = {}) -> Dictionary:
	var clean_lens: String = lens_id.strip_edges().to_lower()
	if s == null or s.db == null or clean_lens == "":
		return {
			"lens_id": clean_lens,
			"state_revision": s.state_revision if s != null else 0,
			"places": {},
			"legend": [],
		}

	var is_obs: bool = _is_observer_mode(s)
	var is_sb: bool = _is_sandbox_mode(s)
	var omniscient: bool = is_obs or is_sb
	var loc_opt: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(loc_opt if loc_opt is Object else null)
	var locale_code: String = _resolve_locale(opts, provider)
	var is_vi: bool = locale_code.begins_with("vi")
	var is_cb: bool = (
		bool(opts.get("colorblind", false))
		or bool(opts.get("colourblind", false))
		or bool(opts.get("cb", false))
	)

	var cache: Dictionary = _session_cache(s)
	var lens_cache: Dictionary = cache["lenses"] as Dictionary
	var cache_key: String = "%s|%d|%s|%d" % [clean_lens, 1 if omniscient else 0, locale_code, 1 if is_cb else 0]
	var hit_v: Variant = lens_cache.get(cache_key, null)
	if hit_v is Dictionary:
		return (hit_v as Dictionary).duplicate(true)

	var out: Dictionary
	match clean_lens:
		"sect_realms":
			out = _build_lens_sect_realms(s, cache, omniscient, provider, locale_code, is_cb)
		"live_dramas":
			out = _build_lens_live_dramas(s, cache, omniscient, provider, locale_code, is_vi, is_cb)
		"titans_relics":
			out = _build_lens_titans_relics(s, cache, omniscient, provider, locale_code, is_cb)
		"legacy_ruins":
			out = _build_lens_legacy_ruins(s, cache, omniscient, provider, locale_code, is_vi, is_cb)
		_:
			out = {
				"lens_id": clean_lens,
				"state_revision": s.state_revision,
				"places": {},
				"legend": [],
			}

	lens_cache[cache_key] = out.duplicate(true)
	return out.duplicate(true)


static func _lens_color(normal_hex: String, cb_hex: String, is_cb: bool) -> Color:
	return Color(cb_hex) if is_cb else Color(normal_hex)


static func _build_lens_sect_realms(
	s: GameSession, cache: Dictionary, omniscient: bool, provider: Object, locale_code: String, is_cb: bool
) -> Dictionary:
	var db: WorldDB = s.db
	var sects_tbl: Dictionary = db.table_view("sects")
	var regions_tbl: Dictionary = db.table_view("regions")
	var places_tbl: Dictionary = db.table_view("places")
	var w_led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)

	var gp_rank_by_sect: Dictionary = {}
	var gp_raw: Dictionary = w_led.get("great_powers", {}) as Dictionary if w_led.get("great_powers") is Dictionary else {}
	var gp_list: Array = []
	if gp_raw.get("ranked") is Array:
		gp_list = gp_raw["ranked"] as Array
	elif gp_raw.get("rankings") is Array:
		gp_list = gp_raw["rankings"] as Array
	for gi in gp_list.size():
		var rv: Variant = gp_list[gi]
		if rv is Dictionary:
			var gsid: String = str((rv as Dictionary).get("sect_id", "")).strip_edges()
			if gsid != "":
				gp_rank_by_sect[gsid] = int((rv as Dictionary).get("rank", gi + 1))

	var region_holder: Dictionary = {}
	for raw_rid in regions_tbl:
		var rg_v: Variant = regions_tbl[raw_rid]
		if rg_v is Dictionary:
			var rg: Dictionary = rg_v as Dictionary
			var hid: String = str(rg.get("holder", rg.get("holder_id", ""))).strip_edges()
			if hid != "":
				region_holder[str(raw_rid)] = hid

	var sect_name_by_id: Dictionary = {}
	var sect_hq_by_id: Dictionary = {}
	var sect_color_by_id: Dictionary = {}
	var sect_active: Dictionary = {}
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if not (sv is Dictionary):
			continue
		var sd: Dictionary = sv as Dictionary
		var sid: String = str(raw_sid)
		sect_name_by_id[sid] = str(sd.get("name", sid))
		sect_hq_by_id[sid] = str(sd.get("hq_place_id", "")).strip_edges()
		sect_color_by_id[sid] = _sect_color_for_id(sid)
		sect_active[sid] = str(sd.get("status", "active")) != "fallen"

	var places_out: Dictionary = {}
	var place_counts_by_sect: Dictionary = {}
	var know: Variant = s.knowledge if not omniscient else null
	var p_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""

	for raw_pid in places_tbl:
		var pv: Variant = places_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if not omniscient and not _place_visible_fast(p, str(raw_pid), know, p_loc):
			continue
		var pid: String = str(raw_pid)
		var sid: String = str(p.get("sect_id", "")).strip_edges()
		if sid == "":
			sid = str(p.get("holder", "")).strip_edges()
		if sid == "":
			var rid: String = str(p.get("region_id", "")).strip_edges()
			if rid != "":
				sid = str(region_holder.get(rid, ""))
		if sid == "" or not bool(sect_active.get(sid, true)):
			continue
		var col: Color = sect_color_by_id.get(sid, _sect_color_for_id(sid)) as Color
		var gp_r: int = int(gp_rank_by_sect.get(sid, 0))
		var is_hq: bool = str(sect_hq_by_id.get(sid, "")) == pid
		var pin_k: String = ""
		var lbl: String = str(sect_name_by_id.get(sid, sid))
		var sc: float = 0.35
		if gp_r >= 1 and gp_r <= 6:
			sc = float(7 - gp_r) / 6.0
			if is_hq:
				pin_k = "great_power"
				lbl = "#%d %s" % [gp_r, lbl]
		elif is_hq:
			pin_k = "sect_seat"
			sc = 0.5
		places_out[pid] = {
			"tint": col,
			"score": sc,
			"pin_kind": pin_k,
			"ref_id": sid,
			"label": lbl,
			"count": 1,
		}
		place_counts_by_sect[sid] = int(place_counts_by_sect.get(sid, 0)) + 1

	var legend: Array[Dictionary] = []
	var seen_leg: Dictionary = {}
	for gi2 in gp_list.size():
		var rv2: Variant = gp_list[gi2]
		if not (rv2 is Dictionary):
			continue
		var gsid2: String = str((rv2 as Dictionary).get("sect_id", "")).strip_edges()
		if gsid2 == "" or seen_leg.has(gsid2):
			continue
		seen_leg[gsid2] = true
		var rnk2: int = int((rv2 as Dictionary).get("rank", gi2 + 1))
		var g_col: Color = sect_color_by_id.get(gsid2, _sect_color_for_id(gsid2)) as Color
		legend.append({
			"id": gsid2,
			"label": "#%d %s" % [rnk2, str(sect_name_by_id.get(gsid2, gsid2))],
			"label_key": "ui.map_lens.legend.great_power",
			"color": g_col,
			"cb_color": g_col,
			"pin_kind": "great_power",
		})
	if legend.size() < 9:
		var extra_sids: Array[String] = []
		for sid_e in place_counts_by_sect:
			if not seen_leg.has(sid_e):
				extra_sids.append(str(sid_e))
		extra_sids.sort_custom(func(a: String, b: String) -> bool:
			var ca: int = int(place_counts_by_sect.get(a, 0))
			var cb: int = int(place_counts_by_sect.get(b, 0))
			if ca != cb:
				return ca > cb
			return a < b
		)
		for esid in extra_sids:
			if legend.size() >= 9:
				break
			var e_col: Color = sect_color_by_id.get(esid, _sect_color_for_id(esid)) as Color
			legend.append({
				"id": esid,
				"label": str(sect_name_by_id.get(esid, esid)),
				"label_key": "ui.map_lens.legend.sect_territory",
				"color": e_col,
				"cb_color": e_col,
				"pin_kind": "sect_seat",
			})
	if legend.is_empty():
		legend.append({
			"id": "sect_realms",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.sect_territory", "Sect Territory", "Cương Vực Tông Môn"
			),
			"label_key": "ui.map_lens.legend.sect_territory",
			"color": _lens_color("#247BA0", "#56B4E9", is_cb),
			"cb_color": Color("#56B4E9"),
			"pin_kind": "great_power",
		})

	return {
		"lens_id": "sect_realms",
		"state_revision": s.state_revision,
		"places": places_out,
		"legend": legend,
	}


static func _build_lens_live_dramas(
	s: GameSession, cache: Dictionary, omniscient: bool, provider: Object, locale_code: String, is_vi: bool, is_cb: bool
) -> Dictionary:
	var db: WorldDB = s.db
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var prose_bank: Dictionary = {
		"families": _ARC_FAMILY_LABELS["vi" if is_vi else "en"],
		"milestones": _MILESTONE_LABELS["vi" if is_vi else "en"],
	}
	var places_out: Dictionary = {}
	var know: Variant = s.knowledge if not omniscient else null
	var p_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""

	# 1. Active Emergent Arcs (`world:w_npc_arcs`).
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var raw_arcs: Array = arcs_rec.get("active", []) as Array if arcs_rec.get("active") is Array else []
	for raw_a in raw_arcs:
		if not (raw_a is Dictionary):
			continue
		var arc: Dictionary = raw_a as Dictionary
		var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
		if aid == "":
			continue
		var pl_id: String = str(arc.get("place_id", "")).strip_edges()
		var visible_arc: bool = omniscient
		var roles_v: Variant = arc.get("roles", null)
		if roles_v is Dictionary:
			for rv in (roles_v as Dictionary).values():
				var rpid: String = str(rv).strip_edges()
				if rpid == "":
					continue
				var rp_v: Variant = people_tbl.get(rpid, null)
				if rp_v is Dictionary:
					if not visible_arc and _can_see_npc_agency_fast(s, rp_v as Dictionary):
						visible_arc = true
					if pl_id == "":
						pl_id = str((rp_v as Dictionary).get("location_id", "")).strip_edges()
		if not visible_arc or pl_id == "" or not places_tbl.has(pl_id):
			continue
		var stg: int = clampi(int(arc.get("stage", 1)), 1, 4)
		var sc: float = clampf(float(stg) * 0.25, 0.25, 1.0)
		var tint_c: Color = (
			_lens_color("#7B3FA0", "#CC79A7", is_cb)
			if stg >= 3
			else _lens_color("#9B59B6", "#CC79A7", is_cb)
		)
		var fam: String = str(arc.get("family", "")).strip_edges().to_lower()
		var lbl: String = _format_arc_short_label({"family": fam, "stage": stg, "title": str(arc.get("title", ""))}, prose_bank, is_vi)
		_merge_lens_pin(places_out, pl_id, tint_c, sc, "arc", aid, lbl, 3)

	# 2. Active Sect Wars (`world:w_wars`).
	var wars_rec: Dictionary = db.peek_record("world", SectPolitics.WARS)
	var raw_wars: Array = wars_rec.get("wars", []) as Array if wars_rec.get("wars") is Array else []
	for raw_w in raw_wars:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		if bool(wd.get("ended", false)) or str(wd.get("status", "active")).strip_edges().to_lower() != "active":
			continue
		var wid: String = str(wd.get("id", "")).strip_edges()
		var sa: String = str(wd.get("a", "")).strip_edges()
		var sd: String = str(wd.get("d", "")).strip_edges()
		var na: String = str((sects_tbl.get(sa, {}) as Dictionary).get("name", sa)) if sects_tbl.get(sa) is Dictionary else sa
		var nd: String = str((sects_tbl.get(sd, {}) as Dictionary).get("name", sd)) if sects_tbl.get(sd) is Dictionary else sd
		var wlbl: String = "%s vs %s" % [na, nd] if (na != "" and nd != "") else wid
		for sid_w in [sa, sd]:
			if sid_w == "" or not (sects_tbl.get(sid_w) is Dictionary):
				continue
			var hq_id: String = str((sects_tbl[sid_w] as Dictionary).get("hq_place_id", "")).strip_edges()
			if hq_id == "" or not places_tbl.has(hq_id):
				continue
			if not omniscient and not _place_visible_fast(places_tbl[hq_id] as Dictionary, hq_id, know, p_loc):
				continue
			_merge_lens_pin(places_out, hq_id, _lens_color("#C42B23", "#D55E00", is_cb), 0.85, "war", wid, wlbl, 2)

	# 3. Active 2-Beat Personal Milestones (`agent.milestone`).
	var living_src: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
	var now_s: int = s.season_index()
	for raw_p in living_src:
		var p: Dictionary = raw_p as Dictionary
		var ag_v: Variant = p.get("agent", null)
		if not (ag_v is Dictionary):
			continue
		var ms_v: Variant = (ag_v as Dictionary).get("milestone", null)
		if not (ms_v is Dictionary) or (ms_v as Dictionary).is_empty():
			continue
		if p.get("alive") != true or p.get("is_beast") == true:
			continue
		if not omniscient and not _can_see_npc_agency_fast(s, p):
			continue
		var msd: Dictionary = ms_v as Dictionary
		var pl_m: String = str(msd.get("place_id", p.get("location_id", ""))).strip_edges()
		if pl_m == "" or not places_tbl.has(pl_m):
			continue
		var pid_m: String = str(p.get("id", ""))
		var pname_m: String = str(p.get("name", pid_m))
		var mlbl: String = "%s · %s" % [pname_m, _format_milestone_short_label(msd, now_s, prose_bank, is_vi)]
		_merge_lens_pin(places_out, pl_m, _lens_color("#1D6FA5", "#0072B2", is_cb), 0.55, "milestone", pid_m, mlbl, 1)

	for k in places_out:
		(places_out[k] as Dictionary).erase("_prio")

	var legend: Array[Dictionary] = [
		{
			"id": "arc",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.active_arc", "Active Drama Arc", "Biến Cố Đang Diễn Ra"
			),
			"label_key": "ui.map_lens.legend.active_arc",
			"color": _lens_color("#7B3FA0", "#CC79A7", is_cb),
			"cb_color": Color("#CC79A7"),
			"pin_kind": "arc",
		},
		{
			"id": "duel_hotspot",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.duel_hotspot", "Duel Hotspot", "Điểm Nóng Tỷ Thí"
			),
			"label_key": "ui.map_lens.legend.duel_hotspot",
			"color": _lens_color("#D48A1E", "#E69F00", is_cb),
			"cb_color": Color("#E69F00"),
			"pin_kind": "duel_hotspot",
		},
		{
			"id": "war",
			"label": _lens_legend_label(
				cache, provider, locale_code, "pin_war", "Active Sect War Front", "Chiến Tuyến Tông Môn"
			),
			"label_key": "pin_war",
			"color": _lens_color("#C42B23", "#D55E00", is_cb),
			"cb_color": Color("#D55E00"),
			"pin_kind": "war",
		},
		{
			"id": "milestone",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.active_milestone", "Active Ambition", "Hoài Bão Đang Theo Đuổi"
			),
			"label_key": "ui.map_lens.legend.active_milestone",
			"color": _lens_color("#1D6FA5", "#0072B2", is_cb),
			"cb_color": Color("#0072B2"),
			"pin_kind": "milestone",
		},
	]
	return {
		"lens_id": "live_dramas",
		"state_revision": s.state_revision,
		"places": places_out,
		"legend": legend,
	}


static func _build_lens_titans_relics(
	s: GameSession, cache: Dictionary, omniscient: bool, provider: Object, locale_code: String, is_cb: bool
) -> Dictionary:
	var db: WorldDB = s.db
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var items_tbl: Dictionary = db.table_view("items")
	var places_out: Dictionary = {}
	var know: Variant = s.knowledge if not omniscient else null
	var p_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""

	# 1. Living Nguyên Anh (realm_index == 3) & Hóa Thần (realm_index >= 4) titans.
	var living_src: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
	for raw_p in living_src:
		var p: Dictionary = raw_p as Dictionary
		var r_idx: int = int(p.get("realm_index", 0))
		if r_idx < 3:
			continue
		if p.get("alive") != true or p.get("is_beast") == true:
			continue
		var pl_id: String = str(p.get("location_id", "")).strip_edges()
		if pl_id == "" or not places_tbl.has(pl_id):
			continue
		if not omniscient and not _place_visible_fast(places_tbl[pl_id] as Dictionary, pl_id, know, p_loc):
			continue
		var pid: String = str(p.get("id", ""))
		var pname: String = str(p.get("name", pid))
		if r_idx >= 4:
			_merge_lens_pin(places_out, pl_id, _lens_color("#C4451C", "#B8142A", is_cb), 1.0, "ht_titan", pid, pname, 4)
		else:
			_merge_lens_pin(places_out, pl_id, _lens_color("#6E4898", "#642CA9", is_cb), 0.75, "na_titan", pid, pname, 2)

	# 2. Unowned map relic lures + legendary/named/divine relics.
	for raw_iid in items_tbl:
		var iv: Variant = items_tbl[raw_iid]
		if not (iv is Dictionary):
			continue
		var it: Dictionary = iv as Dictionary
		var owner_id: String = str(it.get("owner_id", "")).strip_edges()
		var item_place: String = str(it.get("place_id", it.get("location_id", ""))).strip_edges()
		var rarity: int = int(it.get("rarity", 0))
		var is_named: bool = str(it.get("named", "")).strip_edges() != ""
		var is_divine: bool = bool(it.get("divine_touched", false))
		var is_unowned_lure: bool = owner_id == "" and item_place != ""
		var is_legendary: bool = rarity >= 5 or is_named or is_divine
		if not is_unowned_lure and not is_legendary:
			continue
		var pl_r: String = item_place
		if pl_r == "" and owner_id != "":
			var own_v: Variant = people_tbl.get(owner_id, null)
			if own_v is Dictionary and bool((own_v as Dictionary).get("alive", false)):
				pl_r = str((own_v as Dictionary).get("location_id", "")).strip_edges()
		if pl_r == "" or not places_tbl.has(pl_r):
			continue
		if not omniscient and not _place_visible_fast(places_tbl[pl_r] as Dictionary, pl_r, know, p_loc):
			continue
		var iid: String = str(raw_iid)
		var iname: String = ItemFactory.localize_item_name(it, provider, locale_code, str(it.get("named", "")), db)
		if iname == "":
			iname = str(it.get("name", it.get("named", iid))).strip_edges()
		var r_kind: String = "relic_lure" if is_unowned_lure else "relic"
		var r_prio: int = 3 if is_unowned_lure else 1
		var r_score: float = 0.9 if is_unowned_lure else 0.65
		var r_tint: Color = (
			_lens_color("#0096A6", "#56B4E9", is_cb)
			if is_unowned_lure
			else _lens_color("#D4A017", "#F2D600", is_cb)
		)
		var r_label: String = iname
		if r_label == "":
			r_label = (
				_lens_legend_label(
					cache, provider, locale_code, "ui.map_lens.legend.relic_lure", "Relic Lure", "Mồi Bảo Vật"
				)
				if is_unowned_lure
				else _lens_legend_label(
					cache, provider, locale_code, "ui.map_lens.legend.legendary_relic", "Legendary Relic", "Chí Bảo Truyền Thế"
				)
			)
		_merge_lens_pin(places_out, pl_r, r_tint, r_score, r_kind, iid, r_label, r_prio)

	for k in places_out:
		(places_out[k] as Dictionary).erase("_prio")

	var legend: Array[Dictionary] = [
		{
			"id": "ht_titan",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.soul_formation_titan", "Deity Transformation Titan", "Hóa Thần Cự Phách"
			),
			"label_key": "ui.map_lens.legend.soul_formation_titan",
			"color": _lens_color("#C4451C", "#B8142A", is_cb),
			"cb_color": Color("#B8142A"),
			"pin_kind": "ht_titan",
		},
		{
			"id": "na_titan",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.nascent_soul", "Nascent Soul", "Nguyên Anh"
			),
			"label_key": "ui.map_lens.legend.nascent_soul",
			"color": _lens_color("#6E4898", "#642CA9", is_cb),
			"cb_color": Color("#642CA9"),
			"pin_kind": "na_titan",
		},
		{
			"id": "relic",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.legendary_relic", "Legendary Relic", "Chí Bảo Truyền Thế"
			),
			"label_key": "ui.map_lens.legend.legendary_relic",
			"color": _lens_color("#D4A017", "#F2D600", is_cb),
			"cb_color": Color("#F2D600"),
			"pin_kind": "relic",
		},
		{
			"id": "relic_lure",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.relic_lure", "Relic Lure", "Mồi Nhử Bảo Vật"
			),
			"label_key": "ui.map_lens.legend.relic_lure",
			"color": _lens_color("#0096A6", "#56B4E9", is_cb),
			"cb_color": Color("#56B4E9"),
			"pin_kind": "relic_lure",
		},
	]
	return {
		"lens_id": "titans_relics",
		"state_revision": s.state_revision,
		"places": places_out,
		"legend": legend,
	}


static func _build_lens_legacy_ruins(
	s: GameSession, cache: Dictionary, omniscient: bool, provider: Object, locale_code: String, is_vi: bool, is_cb: bool
) -> Dictionary:
	var db: WorldDB = s.db
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var people_tbl: Dictionary = db.table_view("people")
	var w_led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var da_cfg: Dictionary = _dynamic_ages_cfg(s.gd)
	var da_l10n: Dictionary = _load_dynamic_ages_l10n(cache, provider, locale_code)
	var map_cap: int = maxi(1, int(da_cfg.get("ruin_map_cap", 64)))
	var prose_bank: Dictionary = {}
	var places_out: Dictionary = {}
	var know: Variant = s.knowledge if not omniscient else null
	var p_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""

	# 1. Active Permanent Ruins from `w_world_ledgers.ruins` (strictly skipping `map_active == false`
	#    evicted ruins and honoring the `<= 64` map cap).
	var evicted_ruin_places: Dictionary = {}
	var active_ruin_places: Dictionary = {}
	var ruin_pin_places: Dictionary = {}
	var raw_ruins: Array = w_led.get("ruins", []) as Array if w_led.get("ruins") is Array else []
	for raw_ru in raw_ruins:
		if not (raw_ru is Dictionary):
			continue
		var ru: Dictionary = raw_ru as Dictionary
		var rpid: String = str(ru.get("place_id", "")).strip_edges()
		if rpid == "" or not places_tbl.has(rpid):
			continue
		if not bool(ru.get("map_active", true)):
			evicted_ruin_places[rpid] = true
			continue
		var rstatus: String = str(ru.get("status", "ruined")).strip_edges()
		if rstatus != "ruined" and rstatus != "scarred_landmark":
			continue
		active_ruin_places[rpid] = true
		if not ruin_pin_places.has(rpid) and ruin_pin_places.size() >= map_cap:
			continue
		if not omniscient and not _place_visible_fast(places_tbl[rpid] as Dictionary, rpid, know, p_loc):
			continue
		var rid: String = str(ru.get("id", ru.get("ruin_id", rpid))).strip_edges()
		var pname: String = str((places_tbl[rpid] as Dictionary).get("name", rpid))
		var src_sid: String = str(ru.get("source_sect_id", ru.get("origin_sect_id", ""))).strip_edges()
		var src_pid: String = str(ru.get("source_person_id", ru.get("origin_person_id", ""))).strip_edges()
		var src_sname: String = str((sects_tbl.get(src_sid, {}) as Dictionary).get("name", src_sid)) if src_sid != "" and sects_tbl.get(src_sid) is Dictionary else ""
		var src_pname: String = str((people_tbl.get(src_pid, {}) as Dictionary).get("name", src_pid)) if src_pid != "" and people_tbl.get(src_pid) is Dictionary else ""
		var rkind: String = _normalize_ruin_kind(str(ru.get("kind", "sect_fall")))
		var rlbl: String = _localized_ruin_title(ru, pname, src_sname, src_pname, rkind, is_vi, da_l10n)
		var col: Color = (
			_lens_color("#84191B", "#D55E00", is_cb)
			if rstatus == "ruined"
			else _lens_color("#8E6B3E", "#F0E442", is_cb)
		)
		var rpin: String = "ruin" if rstatus == "ruined" else "scarred_landmark"
		var sc: float = 1.0 if rkind in ["sect_fall", "ht_fall", "god_shatter"] else 0.75
		ruin_pin_places[rpid] = true
		_merge_lens_pin(places_out, rpid, col, sc, rpin, rid, rlbl, 3)

	# Fallback scan for legacy/place-only ruined landmarks — NEVER re-pin evicted (`map_active == false`) ruins.
	for raw_pid in places_tbl:
		var pv: Variant = places_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		var st_s: String = str(p.get("status", "")).strip_edges()
		if st_s != "ruined" and st_s != "scarred_landmark":
			continue
		var pid: String = str(raw_pid)
		if places_out.has(pid) or evicted_ruin_places.has(pid) or active_ruin_places.has(pid):
			continue
		if ruin_pin_places.size() >= map_cap:
			break
		if not omniscient and not _place_visible_fast(p, pid, know, p_loc):
			continue
		ruin_pin_places[pid] = true
		var col2: Color = (
			_lens_color("#84191B", "#D55E00", is_cb)
			if st_s == "ruined"
			else _lens_color("#8E6B3E", "#F0E442", is_cb)
		)
		var rpin2: String = "ruin" if st_s == "ruined" else "scarred_landmark"
		_merge_lens_pin(places_out, pid, col2, 0.85, rpin2, pid, str(p.get("name", pid)), 3)

	# 2. Ancestral Dao Lineage seats (`w_world_ledgers.dao_lineages`).
	var lins_raw: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}
	for raw_lid in lins_raw:
		var lv: Variant = lins_raw[raw_lid]
		if not (lv is Dictionary):
			continue
		var ld: Dictionary = lv as Dictionary
		var lid: String = str(ld.get("id", raw_lid)).strip_edges()
		var seat_pl: String = ""
		var lsid: String = str(ld.get("sect_id", "")).strip_edges()
		if lsid != "" and sects_tbl.get(lsid) is Dictionary:
			seat_pl = str((sects_tbl[lsid] as Dictionary).get("hq_place_id", "")).strip_edges()
		var fid: String = str(ld.get("founder_id", "")).strip_edges()
		var fname: String = ""
		if fid != "" and people_tbl.get(fid) is Dictionary:
			var frec: Dictionary = people_tbl[fid] as Dictionary
			fname = str(frec.get("name", fid))
			if seat_pl == "":
				seat_pl = str(frec.get("home_id", frec.get("location_id", ""))).strip_edges()
		if seat_pl == "" or not places_tbl.has(seat_pl):
			continue
		if not omniscient and not _place_visible_fast(places_tbl[seat_pl] as Dictionary, seat_pl, know, p_loc):
			continue
		var r_tier: int = clampi(int(ld.get("renown", 0)), 0, 3)
		var l_lbl: String = _localized_lineage_name(ld, fname, prose_bank, is_vi)
		_merge_lens_pin(places_out, seat_pl, _lens_color("#247BA0", "#56B4E9", is_cb), clampf(float(r_tier + 1) * 0.25, 0.25, 1.0), "lineage_seat", lid, l_lbl, 1)

	for k in places_out:
		(places_out[k] as Dictionary).erase("_prio")

	var legend: Array[Dictionary] = [
		{
			"id": "ruin",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.permanent_ruin", "Permanent Ruin", "Di Tích Vĩnh Viễn"
			),
			"label_key": "ui.map_lens.legend.permanent_ruin",
			"color": _lens_color("#84191B", "#D55E00", is_cb),
			"cb_color": Color("#D55E00"),
			"pin_kind": "ruin",
		},
		{
			"id": "scarred_landmark",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.scarred_landmark", "Scarred Landmark", "Chiến Tích Cổ Xưa"
			),
			"label_key": "ui.map_lens.legend.scarred_landmark",
			"color": _lens_color("#8E6B3E", "#F0E442", is_cb),
			"cb_color": Color("#F0E442"),
			"pin_kind": "scarred_landmark",
		},
		{
			"id": "lineage_seat",
			"label": _lens_legend_label(
				cache, provider, locale_code, "ui.map_lens.legend.lineage_seat", "Dao Lineage Seat", "Tổ Đình Đạo Thống"
			),
			"label_key": "ui.map_lens.legend.lineage_seat",
			"color": _lens_color("#247BA0", "#56B4E9", is_cb),
			"cb_color": Color("#56B4E9"),
			"pin_kind": "lineage_seat",
		},
	]
	return {
		"lens_id": "legacy_ruins",
		"state_revision": s.state_revision,
		"places": places_out,
		"legend": legend,
	}


# --- 4. Character Biography v2 (Memories + 2-Beat Ambition + 3-Gen Tree) ------


## Read-only. Returns Grand-Sim v2 Biography enrichment DTO for [param pid]:
## `{found, person_id, memories (<= 16 localized via ProseComposer), active_milestone (2-beat
## Ambition strip DTO), lineage_tree (3-gen Blood / Su Mon tree), dao_lineage, su_mon_lineage,
## lineage_bonus}`. Strictly deep-copied and cached per `(world_id, state_revision)`.
static func character_biography_v2(
	s: GameSession, pid: String, opts: Dictionary = {}
) -> Dictionary:
	var clean_pid: String = pid.strip_edges()
	var empty_out := {
		"found": false,
		"person_id": clean_pid,
		"memories": [],
		"life_ledger": [],
		"timeline": [],
		"omitted_faded_ties_count": 0,
		"signature_forged_item_name": "",
		"founded_branch_clan": false,
		"active_milestone": {
			"active": false,
			"visible": false,
			"kind": "",
			"label": "",
			"intent_text": "",
			"progress": 0,
			"duration": 0,
			"started_season": -1,
			"resolve_season": -1,
			"seasons_remaining": 0,
			"creation_name": "",
			"target_id": "",
			"target_name": "",
			"place_id": "",
			"place_name": "",
			"can_meddle": false,
		},
		"lineage_tree": _DaoLineages.build_3gen_tree(null, ""),
		"dao_lineage": {},
		"su_mon_lineage": {},
		"lineage_bonus": {"cult_bonus": 0.0, "bt_bonus": 0.0},
	}
	if s == null or s.db == null or clean_pid == "":
		return empty_out

	var db: WorldDB = s.db
	var p: Dictionary = db.peek_record("people", clean_pid)
	if p.is_empty():
		return empty_out

	var is_obs: bool = _is_observer_mode(s)
	var is_sb: bool = _is_sandbox_mode(s)
	var omniscient: bool = is_obs or is_sb
	var loc_opt: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(loc_opt if loc_opt is Object else null)
	var locale_code: String = _resolve_locale(opts, provider)
	var is_vi: bool = locale_code.begins_with("vi")

	var cache: Dictionary = _session_cache(s)
	var page_cache: Dictionary = cache["pages"] as Dictionary
	var raw_ll_sz: int = (p["life_ledger"] as Array).size() if p.get("life_ledger") is Array else 0
	var cache_key: String = "bio_v2|%s|%d|%s|%d|%d" % [clean_pid, 1 if omniscient else 0, locale_code, raw_ll_sz, db.count("events")]
	var hit_v: Variant = page_cache.get(cache_key, null)
	if hit_v is Dictionary:
		return (hit_v as Dictionary).duplicate(true)

	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var items_tbl: Dictionary = db.table_view("items")
	var prose_bank: Dictionary = _load_prose_records(provider, locale_code)
	var actor_name: String = str(p.get("name", clean_pid))
	var realm_idx: int = int(p.get("realm_index", 0))
	var explicit_loc: String = str(opts.get("locale", "")).strip_edges()
	var loc_override: String = explicit_loc if explicit_loc != "" else (locale_code if provider == null else "")

	# 1. Structured Memories (<= 16), newest-first, localized via ProseComposer.
	var memories_out: Array[Dictionary] = []
	var raw_mems: Array = p.get("memories", []) as Array if p.get("memories") is Array else []
	var mem_tuples: Array[Dictionary] = []
	for mi in raw_mems.size():
		var mv: Variant = raw_mems[mi]
		if mv is Dictionary:
			var md: Dictionary = mv as Dictionary
			mem_tuples.append({
				"idx": mi,
				"yr": int(md.get("yr", 1200)),
				"s": clampi(int(md.get("s", 0)), 0, 3),
				"raw": md,
			})
	mem_tuples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a["yr"])
		var yb: int = int(b["yr"])
		if ya != yb:
			return ya > yb
		var sa: int = int(a["s"])
		var sb: int = int(b["s"])
		if sa != sb:
			return sa > sb
		return int(a["idx"]) > int(b["idx"])
	)
	var mem_cap: int = 16
	var mem_dedupe_ctx: Dictionary = {
		"max_coda_repeat": 1,
		"max_core_repeat": 1,
		"max_inflect_repeat": 1,
		"max_open_repeat": 1,
		"max_cause_repeat": 1,
	}
	var seen_mem_texts: Dictionary = {}
	var seen_mem_cores: Dictionary = {}
	for i in mem_tuples.size():
		if memories_out.size() >= mem_cap:
			break
		var mt: Dictionary = mem_tuples[i]
		var md: Dictionary = mt["raw"] as Dictionary
		var m_yr: int = int(mt["yr"])
		var m_s: int = int(mt["s"])
		var m_kind: String = str(md.get("kind", "")).strip_edges()
		var m_ref: String = str(md.get("ref_id", "")).strip_edges()
		var m_params: Dictionary = (md["params"] as Dictionary).duplicate(true) if md.get("params") is Dictionary else {}
		var slots: Dictionary = m_params.duplicate(true)
		slots["actor"] = actor_name
		slots["mem_kind"] = m_kind
		slots["kind"] = m_kind
		slots["lethal"] = bool(md.get("lethal", m_params.get("lethal", false)))
		if bool(md.get("renewed_bond", m_params.get("renewed_bond", false))):
			slots["renewed_bond"] = true
		# Only pass historical realm when explicitly recorded on the memory entry (or intrinsic to
		# Deity Transformation ascension/fall); set empty `"realm"` otherwise so `ProseComposer`
		# does NOT leak the character's current realm onto older historical memories.
		if md.has("realm_index") and md.get("realm_index") != null:
			slots["realm_index"] = int(md.get("realm_index", 0))
		elif m_params.has("realm_index") and m_params.get("realm_index") != null:
			slots["realm_index"] = int(m_params.get("realm_index", 0))
		elif m_params.has("realm") and str(m_params.get("realm", "")).strip_edges() != "":
			slots["realm"] = m_params.get("realm")
		elif m_kind == "ht_ascended" or m_kind == "ht_fallen":
			slots["realm_index"] = 4
		else:
			slots.erase("realm_index")
			slots["realm"] = ""
		if not slots.has("target"):
			for cand_k in ["other_name", "other", "other_id", "partner_name", "partner", "partner_id", "target_id"]:
				if not slots.has(cand_k):
					continue
				var cv: String = str(slots[cand_k]).strip_edges()
				if cv == "":
					continue
				if people_tbl.get(cv) is Dictionary:
					slots["target"] = str((people_tbl[cv] as Dictionary).get("name", cv))
					break
				elif not cand_k.ends_with("_id"):
					slots["target"] = cv
					break
		if m_ref != "":
			if people_tbl.get(m_ref) is Dictionary and not slots.has("target"):
				slots["target"] = str((people_tbl[m_ref] as Dictionary).get("name", m_ref))
			elif places_tbl.get(m_ref) is Dictionary and not slots.has("place"):
				slots["place"] = str((places_tbl[m_ref] as Dictionary).get("name", m_ref))
			elif sects_tbl.get(m_ref) is Dictionary and not slots.has("sect"):
				slots["sect"] = str((sects_tbl[m_ref] as Dictionary).get("name", m_ref))
			elif items_tbl.get(m_ref) is Dictionary and not slots.has("item"):
				var it_rec: Dictionary = items_tbl[m_ref] as Dictionary
				slots["item"] = ItemFactory.localize_item_name(it_rec, provider, locale_code, str(it_rec.get("named_key", "")), db)
		if slots.has("item"):
			var raw_it_s: String = str(slots["item"]).strip_edges()
			if raw_it_s != "":
				slots["item"] = ItemFactory.localize_item_name(raw_it_s, provider, locale_code, str(slots.get("named_key", "")), db)
		if slots.has("place_id") and not slots.has("place"):
			var pl_r: String = str(slots["place_id"])
			if places_tbl.get(pl_r) is Dictionary:
				slots["place"] = str((places_tbl[pl_r] as Dictionary).get("name", pl_r))
		if slots.has("sect_id") and not slots.has("sect"):
			var sc_r: String = str(slots["sect_id"])
			if sects_tbl.get(sc_r) is Dictionary:
				slots["sect"] = str((sects_tbl[sc_r] as Dictionary).get("name", sc_r))
		var mem_eid: String = "mem:%s:%d:%d:%s:%s" % [clean_pid, m_yr, m_s, m_kind, m_ref]
		var mem_meta: Dictionary = ProseComposer.compose_debug_indices(
			provider, "memory_entry", slots, mem_eid, loc_override, mem_dedupe_ctx
		)
		var text_str: String = str(mem_meta.get("text", ""))
		if text_str.is_empty():
			text_str = "%s — %s" % [actor_name, m_kind.replace("_", " ").capitalize()]
		# Deduplicate any memory row with an identical rendered text or identical rendered core text
		# within the same character's Biography v2 panel.
		var core_sig_raw: String = str(mem_meta.get("core_tpl", "")).strip_edges()
		var core_sig: String = ""
		if not core_sig_raw.is_empty():
			core_sig = (
				core_sig_raw
				.replace("{actor}", actor_name)
				.replace("{target}", str(slots.get("target", "")))
				.replace("{place}", str(slots.get("place", "")))
				.replace("{sect}", str(slots.get("sect", "")))
				.replace("{other_sect}", str(slots.get("other_sect", "")))
				.replace("{item}", str(slots.get("item", "")))
				.replace("{lineage}", str(slots.get("lineage", "")))
				.replace("{title}", str(slots.get("title", "")))
				.replace("{era}", str(slots.get("era", "")))
				.strip_edges()
				.to_lower()
			)
		var norm_txt_key: String = text_str.strip_edges().to_lower()
		if seen_mem_texts.has(norm_txt_key):
			continue
		if core_sig != "" and seen_mem_cores.has(core_sig):
			continue
		seen_mem_texts[norm_txt_key] = true
		if core_sig != "":
			seen_mem_cores[core_sig] = true
		var s_lbl: String = _SEASON_LABELS_VI[m_s] if is_vi else _SEASON_LABELS_EN[m_s]
		memories_out.append({
			"yr": m_yr,
			"s": m_s,
			"season_label": s_lbl,
			"kind": m_kind,
			"ref_id": m_ref,
			"text": text_str,
			"coda_direction": str(mem_meta.get("coda_direction", "")),
			"params": m_params,
		})

	# 2. Active 2-Beat Personal Milestone (Ambition strip DTO).
	var can_see_ag: bool = omniscient or _can_see_npc_agency_fast(s, p)
	var active_ms: Dictionary = (empty_out["active_milestone"] as Dictionary).duplicate(true)
	active_ms["visible"] = can_see_ag
	active_ms["can_meddle"] = omniscient
	if can_see_ag:
		var ag_v: Variant = p.get("agent", null)
		if ag_v is Dictionary and (ag_v as Dictionary).get("milestone") is Dictionary:
			var msd: Dictionary = (ag_v as Dictionary)["milestone"] as Dictionary
			if not msd.is_empty():
				var mk: String = str(msd.get("kind", "")).strip_edges()
				var now_s: int = s.season_index()
				var st_s: int = int(msd.get("started_season", now_s))
				var res_s: int = int(msd.get("resolve_season", st_s + 4))
				var dur: int = maxi(1, res_s - st_s)
				var prog: int = clampi(now_s - st_s, 0, dur)
				var rem_s: int = maxi(0, res_s - now_s)
				var creation_name: String = _resolve_milestone_creation_name(msd, actor_name, prose_bank)
				var m_tid: String = str(msd.get("target_id", "")).strip_edges()
				var m_tname: String = ""
				if m_tid != "":
					if people_tbl.get(m_tid) is Dictionary:
						m_tname = str((people_tbl[m_tid] as Dictionary).get("name", m_tid))
					elif places_tbl.get(m_tid) is Dictionary:
						m_tname = str((places_tbl[m_tid] as Dictionary).get("name", m_tid))
				var m_plid: String = str(msd.get("place_id", p.get("location_id", ""))).strip_edges()
				var m_plname: String = str((places_tbl[m_plid] as Dictionary).get("name", m_plid)) if (m_plid != "" and places_tbl.get(m_plid) is Dictionary) else ""
				var m_label: String = _format_milestone_short_label(msd, now_s, prose_bank, is_vi)
				var m_slots := {
					"actor": actor_name,
					"kind": mk,
					"realm_index": realm_idx,
				}
				if m_plname != "":
					m_slots["place"] = m_plname
				if m_tname != "":
					m_slots["target"] = m_tname
				if msd.get("name_parts") is Dictionary:
					m_slots["name_parts"] = (msd["name_parts"] as Dictionary).duplicate(true)
				if msd.get("lineage_parts") is Dictionary:
					m_slots["lineage_parts"] = (msd["lineage_parts"] as Dictionary).duplicate(true)
				var intent_txt: String = ProseComposer.compose_for_locale(
					provider, "milestone_intent", m_slots, "ms:%s:%d:%s" % [clean_pid, st_s, mk], loc_override
				)
				active_ms = {
					"active": true,
					"visible": true,
					"kind": mk,
					"label": m_label,
					"intent_text": intent_txt,
					"progress": prog,
					"duration": dur,
					"started_season": st_s,
					"resolve_season": res_s,
					"seasons_remaining": rem_s,
					"creation_name": creation_name,
					"target_id": m_tid,
					"target_name": m_tname,
					"place_id": m_plid,
					"place_name": m_plname,
					"can_meddle": omniscient,
				}

	# 3. 3-Generation Blood / Su Mon Tree via DaoLineages.build_3gen_tree + enrichment.
	var tree_dto: Dictionary = _DaoLineages.build_3gen_tree(db, clean_pid)
	var is_en_bio: bool = not is_vi
	_enrich_tree_node(tree_dto.get("subject", null), s.gd, sects_tbl, is_en_bio, people_tbl)
	var blood_d: Dictionary = tree_dto.get("blood", {}) as Dictionary
	for bk in ["grandparents", "parents", "siblings", "children", "grandchildren"]:
		for nd in Array(blood_d.get(bk, [])): _enrich_tree_node(nd, s.gd, sects_tbl, is_en_bio, people_tbl)
	var sm_d: Dictionary = tree_dto.get("su_mon", {}) as Dictionary
	for sk in ["grandmasters", "masters", "disciples", "granddisciples"]:
		for nd2 in Array(sm_d.get(sk, [])): _enrich_tree_node(nd2, s.gd, sects_tbl, is_en_bio, people_tbl)

	var primary_lin: Dictionary = _enrich_lineage_summary(tree_dto.get("lineage", {}) as Dictionary, people_tbl, sects_tbl, prose_bank)
	var sumon_lin: Dictionary = _enrich_lineage_summary(tree_dto.get("su_mon_lineage", {}) as Dictionary, people_tbl, sects_tbl, prose_bank)
	var bonus_dto: Dictionary = (tree_dto.get("bonus", {"cult_bonus": 0.0, "bt_bonus": 0.0}) as Dictionary).duplicate(true)

	# 4. Merged Permanent Life Ledger + Live Biography Timeline (Backlog #3: gap-free, deduped,
	#    no noisy passive `faded` tie stubs, adjacent succession dedupe, bare `npc_event` stubs expanded, localized item names).
	var raw_live_evs: Array = _QueryChronicle._collect_person_events(db, clean_pid)
	var merged_evs: Array = _QueryChronicle._merge_life_ledger_into_events(db, p, clean_pid, raw_live_evs)
	merged_evs = _QueryChronicle._dedupe_adjacent_succession_events(merged_evs)
	var timeline_out: Array[Dictionary] = []
	var omitted_faded_count: int = 0
	var opts_with_loc: Dictionary = opts.duplicate(false)
	if not opts_with_loc.has("locale"):
		opts_with_loc["locale"] = locale_code
	opts_with_loc["_dedupe_ctx"] = ProseComposer.new_dedupe_ctx("biography")
	var known_partners: Dictionary = _QueryChronicle._seed_known_bio_partners(db, p, clean_pid)
	for raw_ev in merged_evs:
		if not (raw_ev is Dictionary):
			continue
		var evd: Dictionary = raw_ev as Dictionary
		if _QueryChronicle._is_noisy_faded_tie_end(evd):
			omitted_faded_count += 1
			continue
		if _QueryChronicle._is_multi_sect_pact_without_actor(evd, clean_pid, actor_name, is_en_bio):
			continue
		var ev_data: Dictionary = evd.get("data", {}) as Dictionary if evd.get("data") is Dictionary else {}
		var ev_people: Array = evd.get("people", []) as Array if evd.get("people") is Array else []
		var other_pid: String = ""
		for pp_v in ev_people:
			var pp_s: String = str(pp_v).strip_edges()
			if pp_s != "" and pp_s != clean_pid:
				other_pid = pp_s
				break
		if str(evd.get("type", "")).strip_edges().to_lower() == "tie_end" and other_pid != "" and not known_partners.has(other_pid):
			omitted_faded_count += 1
			continue
		var ev_for_render: Dictionary = _QueryChronicle._apply_renewed_bond_flag_ro(evd, other_pid, known_partners)
		var ev_y: int = int(evd.get("year", 0))
		var ev_sn: int = clampi(int(evd.get("season", 0)), 0, 3)
		var ev_meta: Dictionary = _QueryChronicle._render_event_display_with_meta(db, ev_for_render, opts_with_loc, locale_code, is_en_bio)
		var ev_text: String = str(ev_meta.get("text", ""))
		if ev_text == "":
			continue
		if other_pid != "":
			known_partners[other_pid] = true
		var ev_places: Array = evd.get("places", []) as Array if evd.get("places") is Array else []
		var it_disp: String = ""
		var raw_it_n: String = str(ev_data.get("item_name", "")).strip_edges()
		if raw_it_n != "":
			it_disp = ItemFactory.localize_item_name(raw_it_n, provider, locale_code, str(ev_data.get("named_key", "")), db)
		var sn_lbl: String = _SEASON_LABELS_VI[ev_sn] if is_vi else _SEASON_LABELS_EN[ev_sn]
		timeline_out.append({
			"id": str(evd.get("id", "")),
			"year": ev_y,
			"season": ev_sn,
			"season_label": sn_lbl,
			"kind": str(evd.get("type", "")),
			"text": ev_text,
			"coda_direction": str((ev_meta.get("template_ids", {}) as Dictionary).get("coda_direction", "")) if ev_meta.get("template_ids") is Dictionary else "",
			"source": (
				"life_ledger"
				if bool(evd.get("_from_life_ledger", ev_data.get("_from_life_ledger", ev_data.get("from_life_ledger", false))))
				else "event"
			),
			"importance_tier": _QueryChronicle.event_importance_tier(evd),
			"place_id": str(ev_places[0]) if not ev_places.is_empty() else "",
			"other_id": other_pid,
			"item_name": it_disp,
		})

	var sig_forged_name: String = _QueryChronicle.resolve_signature_forged_item_name(db, p, clean_pid, opts_with_loc, locale_code)
	var founded_branch: bool = _QueryChronicle.has_founded_branch_clan(db, p, clean_pid)

	var out := {
		"found": true,
		"person_id": clean_pid,
		"memories": memories_out,
		"life_ledger": timeline_out,
		"timeline": timeline_out.duplicate(true),
		"omitted_faded_ties_count": omitted_faded_count,
		"signature_forged_item_name": sig_forged_name,
		"founded_branch_clan": founded_branch,
		"active_milestone": active_ms,
		"lineage_tree": tree_dto,
		"dao_lineage": primary_lin,
		"su_mon_lineage": sumon_lin,
		"lineage_bonus": bonus_dto,
	}
	_put_page_cache(page_cache, cache_key, out)
	return out.duplicate(true)


# --- Internal Cache & Lean Flat Index Builders --------------------------------


static func _session_cache(s: GameSession) -> Dictionary:
	var wid: int = s.db.get_instance_id() if s.db != null else 0
	var rev: int = s.state_revision
	var existing_v: Variant = s.cache_get("_grand_sim_cache", null)
	if existing_v is Dictionary:
		var existing: Dictionary = existing_v as Dictionary
		if int(existing.get("_wid", -1)) == wid and int(existing.get("_rev", -1)) == rev:
			return existing
	var fresh := {
		"_wid": wid,
		"_rev": rev,
		"pages": {},
		"lenses": {},
		"char_idx_living": null,
		"char_idx_all": null,
		"folded_sects": null,
		"folded_places": null,
		"arc_info_by_pid": null,
		"feud_by_pid": null,
		"star_by_pid": null,
		"dao_lu_set": null,
	}
	s.cache_put("_grand_sim_cache", fresh)
	return fresh


static func _put_page_cache(page_cache: Dictionary, key: String, val: Dictionary) -> void:
	while not page_cache.has(key) and page_cache.size() >= MAX_CACHED_RESULTS:
		var oldest: Variant = page_cache.keys()[0]
		page_cache.erase(oldest)
	page_cache[key] = val


## Builds the lean per-`(world_id, state_revision)` realm-bucketed index in a single pass with
## ONLY 2–3 dict reads per NPC (zero `power`/`ratings`/`id` reads and zero 5k sort on cold open).
## Each realm bucket (`0..7`) is lazily power-sorted on demand by [method _get_sorted_bucket],
## keeping cold open comfortably under ~2–3 ms on 5,000+ living NPCs even under CPU contention.
static func _get_or_build_character_index(
	s: GameSession, cache: Dictionary, living_only: bool
) -> Dictionary:
	var slot_key: String = "char_idx_living" if living_only else "char_idx_all"
	var cached_v: Variant = cache.get(slot_key, null)
	if cached_v is Dictionary:
		return cached_v as Dictionary

	var db: WorldDB = s.db
	var use_living_fast: bool = living_only and db.is_living_index_ready()
	var b0: Array = []
	var b1: Array = []
	var b2: Array = []
	var b3: Array = []
	var b4: Array = []
	var b5: Array = []
	var b6: Array = []
	var b7: Array = []
	var buckets: Array = [b0, b1, b2, b3, b4, b5, b6, b7]
	var recs: Array
	var valid_realm := PackedByteArray()
	var out_n: int = 0

	var raw_flags: Variant = db.get("_s2_flags")
	var raw_realm: Variant = db.get("_s2_realm")
	var realm_is_i32: bool = raw_realm is PackedInt32Array
	var realm_is_u8: bool = raw_realm is PackedByteArray
	var can_use_soa: bool = (
		use_living_fast
		and db.are_person_slots_ready()
		and bool(db.get("_s2_soa_ready"))
		and bool(db.get("_living_slots_ok"))
		and raw_flags is PackedByteArray
		and (realm_is_i32 or realm_is_u8)
	)
	if can_use_soa:
		recs = db.slot_records_view()
		var cap_soa_chk: int = recs.size()
		var s2_flags_chk: PackedByteArray = raw_flags as PackedByteArray
		var realm_sz_chk: int = (
			(raw_realm as PackedInt32Array).size()
			if realm_is_i32
			else (raw_realm as PackedByteArray).size()
		)
		if s2_flags_chk.size() < cap_soa_chk or realm_sz_chk < cap_soa_chk:
			can_use_soa = false
	if can_use_soa:
		var cap_soa: int = recs.size()
		valid_realm.resize(cap_soa)
		valid_realm.fill(255)
		var lslots: PackedInt32Array = db.living_slots_view()
		var s2_flags: PackedByteArray = raw_flags as PackedByteArray
		if realm_is_i32:
			var s2_realm_i32: PackedInt32Array = raw_realm as PackedInt32Array
			for sl in lslots:
				if sl < 0 or sl >= cap_soa:
					continue
				var fl: int = s2_flags[sl]
				if (fl & WorldDB.S2_FLAG_ALIVE) == 0 or (fl & WorldDB.S2_FLAG_IS_BEAST) != 0:
					continue
				var r_idx: int = clampi(s2_realm_i32[sl], 0, 7)
				if r_idx == 0:
					b0.append(sl)
					valid_realm[sl] = 0
				elif r_idx == 1:
					b1.append(sl)
					valid_realm[sl] = 1
				elif r_idx == 2:
					b2.append(sl)
					valid_realm[sl] = 2
				elif r_idx == 3:
					b3.append(sl)
					valid_realm[sl] = 3
				elif r_idx == 4:
					b4.append(sl)
					valid_realm[sl] = 4
				else:
					(buckets[r_idx] as Array).append(sl)
					valid_realm[sl] = r_idx
				out_n += 1
		else:
			var s2_realm_u8: PackedByteArray = raw_realm as PackedByteArray
			for sl in lslots:
				if sl < 0 or sl >= cap_soa:
					continue
				var fl: int = s2_flags[sl]
				if (fl & WorldDB.S2_FLAG_ALIVE) == 0 or (fl & WorldDB.S2_FLAG_IS_BEAST) != 0:
					continue
				var r_idx: int = clampi(int(s2_realm_u8[sl]), 0, 7)
				if r_idx == 0:
					b0.append(sl)
					valid_realm[sl] = 0
				elif r_idx == 1:
					b1.append(sl)
					valid_realm[sl] = 1
				elif r_idx == 2:
					b2.append(sl)
					valid_realm[sl] = 2
				elif r_idx == 3:
					b3.append(sl)
					valid_realm[sl] = 3
				elif r_idx == 4:
					b4.append(sl)
					valid_realm[sl] = 4
				else:
					(buckets[r_idx] as Array).append(sl)
					valid_realm[sl] = r_idx
				out_n += 1
	else:
		var src_tbl: Dictionary = db.living_table_view() if use_living_fast else db.table_view("people")
		recs = src_tbl.values()
		var cap_n: int = recs.size()
		valid_realm.resize(cap_n)
		valid_realm.fill(255)
		var i: int = 0
		if living_only and not use_living_fast:
			for raw_p in recs:
				var p: Dictionary = raw_p as Dictionary
				if p.get("alive", true) and not p.get("is_beast"):
					var r_idx: int = int(p.get("realm_index", 0))
					if r_idx == 0:
						b0.append(i)
						valid_realm[i] = 0
					elif r_idx == 1:
						b1.append(i)
						valid_realm[i] = 1
					elif r_idx == 2:
						b2.append(i)
						valid_realm[i] = 2
					elif r_idx == 3:
						b3.append(i)
						valid_realm[i] = 3
					elif r_idx == 4:
						b4.append(i)
						valid_realm[i] = 4
					else:
						var rc: int = 0 if r_idx < 0 else (7 if r_idx > 7 else r_idx)
						(buckets[rc] as Array).append(i)
						valid_realm[i] = rc
					out_n += 1
				i += 1
		else:
			for raw_p in recs:
				var p: Dictionary = raw_p as Dictionary
				if not p.get("is_beast"):
					var r_idx: int = int(p.get("realm_index", 0))
					if r_idx == 0:
						b0.append(i)
						valid_realm[i] = 0
					elif r_idx == 1:
						b1.append(i)
						valid_realm[i] = 1
					elif r_idx == 2:
						b2.append(i)
						valid_realm[i] = 2
					elif r_idx == 3:
						b3.append(i)
						valid_realm[i] = 3
					elif r_idx == 4:
						b4.append(i)
						valid_realm[i] = 4
					else:
						var rc: int = 0 if r_idx < 0 else (7 if r_idx > 7 else r_idx)
						(buckets[rc] as Array).append(i)
						valid_realm[i] = rc
					out_n += 1
				i += 1

	var sorted_buckets: Array = [
		PackedInt64Array(), PackedInt64Array(), PackedInt64Array(), PackedInt64Array(),
		PackedInt64Array(), PackedInt64Array(), PackedInt64Array(), PackedInt64Array(),
	]
	var bucket_sorted := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])

	var built := {
		"count": out_n,
		"recs": recs,
		"buckets": buckets,
		"valid_realm": valid_realm,
		"sorted_buckets": sorted_buckets,
		"bucket_sorted": bucket_sorted,
		"rank_by_idx": {},
		"rank_ready": false,
		"raw_blob": "",
		"raw_blob_ready": false,
		"raw_blob_nfd": false,
		"folded_blob": "",
		"folded_blob_ready": false,
		"folded_names": PackedStringArray(),
	}
	cache[slot_key] = built
	return built


## Lazily scores and sorts a single realm bucket [param r_idx] descending by `power_score`
## (`((0x3FFFFFFF - p_int) << 22) | src_idx`), caching the result per `state_revision`.
static func _get_sorted_bucket(idx: Dictionary, db: WorldDB, r_idx: int) -> PackedInt64Array:
	var flags: PackedByteArray = idx["bucket_sorted"]
	var sorted_buckets: Array = idx["sorted_buckets"] as Array
	if flags[r_idx] == 1:
		return sorted_buckets[r_idx] as PackedInt64Array
	idx["bucket_sorted"] = PackedByteArray()
	var b_raw: Array = (idx["buckets"] as Array)[r_idx] as Array
	var b_sz: int = b_raw.size()
	var sb := PackedInt64Array()
	if b_sz > 0:
		sb.resize(b_sz)
		var recs: Array = idx["recs"] as Array
		var ratings_tbl: Dictionary = db.table_view(RatingService.TABLE)
		var has_ratings: bool = not ratings_tbl.is_empty()
		var fallback_pow: float = float(r_idx + 1) * 100.0
		if has_ratings:
			for k in b_sz:
				var i: int = int(b_raw[k])
				var p: Dictionary = recs[i] as Dictionary
				var p_score: float = 0.0
				var r_rec_v: Variant = ratings_tbl.get(p["id"])
				if r_rec_v != null:
					var r_rec: Dictionary = r_rec_v as Dictionary
					p_score = float(r_rec.get("base", 0.0)) + float(r_rec.get("offset", 0.0))
				if p_score <= 0.0:
					var raw_pow: Variant = p.get("power")
					p_score = float(raw_pow) if raw_pow != null else fallback_pow
				var p_int: int = clampi(int(p_score * 10.0 + 0.5), 0, 0x3FFFFFFF)
				sb[k] = ((0x3FFFFFFF - p_int) << 22) | i
		else:
			for k in b_sz:
				var i: int = int(b_raw[k])
				var p: Dictionary = recs[i] as Dictionary
				var raw_pow: Variant = p.get("power")
				var p_score: float = float(raw_pow) if raw_pow != null else fallback_pow
				var p_int: int = clampi(int(p_score * 10.0 + 0.5), 0, 0x3FFFFFFF)
				sb[k] = ((0x3FFFFFFF - p_int) << 22) | i
		sb.sort()
	sorted_buckets[r_idx] = sb
	flags[r_idx] = 1
	idx["bucket_sorted"] = flags
	return sb


## Computes top-50 global rank badges across the highest populated realm buckets only.
static func _ensure_top_ranks(idx: Dictionary, db: WorldDB) -> Dictionary:
	if bool(idx.get("rank_ready", false)):
		return idx["rank_by_idx"] as Dictionary
	var ranks: Dictionary = {}
	var buckets: Array = idx["buckets"] as Array
	var rank_no: int = 1
	for r in range(7, -1, -1):
		var b_raw: Array = buckets[r] as Array
		if b_raw.is_empty():
			continue
		var sb: PackedInt64Array = _get_sorted_bucket(idx, db, r)
		var take: int = mini(sb.size(), 51 - rank_no)
		for k in take:
			ranks[int(sb[k] & 0x3FFFFF)] = rank_no
			rank_no += 1
		if rank_no > 50:
			break
	idx["rank_by_idx"] = ranks
	idx["rank_ready"] = true
	return ranks


static func _person_power_fast(
	p: Dictionary, r_idx: int, ratings_tbl: Dictionary, has_ratings: bool
) -> float:
	if has_ratings:
		var r_rec_v: Variant = ratings_tbl.get(p["id"])
		if r_rec_v != null:
			var r_rec: Dictionary = r_rec_v as Dictionary
			var p_s: float = float(r_rec.get("base", 0.0)) + float(r_rec.get("offset", 0.0))
			if p_s > 0.0:
				return p_s
	var raw_pow: Variant = p.get("power")
	return float(raw_pow) if raw_pow != null else float(r_idx + 1) * 100.0


static func _row_passes_filters(
	p: Dictionary,
	pid: String,
	r_i: int,
	cur_yr: int,
	is_prodigies: bool,
	is_drama: bool,
	is_free: bool,
	drama_only: bool,
	has_sect_filter: bool,
	sect_loose_only: bool,
	sect_filter: String,
	has_in_arc_f: bool,
	in_arc_f: bool,
	has_unmarried_f: bool,
	unmarried_f: bool,
	watched_only: bool,
	need_trait: bool,
	trait_filter: String,
	arc_info_by_pid: Dictionary,
	feud_by_pid: Dictionary,
	star_by_pid: Dictionary,
	dao_lu_map: Dictionary,
	has_dirty_age: bool,
	s2_ages: PackedFloat64Array,
	s2_dirty: PackedByteArray,
	pslot: Dictionary
) -> bool:
	if is_prodigies:
		var ok_pr: bool = p.get("evergreen_prodigy") == true
		if not ok_pr:
			var age_pr: float = _person_age_fast(p, pid, has_dirty_age, s2_ages, s2_dirty, pslot)
			ok_pr = (
				(age_pr <= 60.0 and r_i >= 1)
				or (age_pr <= 120.0 and r_i >= 2)
				or float(p.get("potential", p.get("talent_score", 0.0))) >= 0.72
			)
		if not ok_pr:
			return false
	elif is_drama:
		var in_d: bool = arc_info_by_pid.has(pid)
		if not in_d:
			var ag_v: Variant = p.get("agent", null)
			if ag_v is Dictionary:
				var ag_d: Dictionary = ag_v as Dictionary
				var ag_aid: Variant = ag_d.get("arc_id", "")
				if ag_aid is String and not (ag_aid as String).is_empty():
					in_d = true
				else:
					var ms_v: Variant = ag_d.get("milestone", null)
					if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
						in_d = true
		if not in_d:
			return false
	elif is_free:
		var sid_v: Variant = p.get("sect_id", "")
		var has_no_sect: bool = not (sid_v is String) or (sid_v as String).is_empty()
		if not has_no_sect:
			if _person_is_married(p, pid, dao_lu_map):
				return false

	if drama_only:
		if not _person_has_drama(p, pid, cur_yr, arc_info_by_pid, feud_by_pid):
			return false

	if has_sect_filter:
		var sid_f: Variant = p.get("sect_id", "")
		var sid_s: String = sid_f as String if sid_f is String else ""
		if sect_loose_only:
			if not sid_s.is_empty():
				return false
		elif sid_s != sect_filter:
			return false

	if has_in_arc_f:
		var has_a: bool = arc_info_by_pid.has(pid)
		if not has_a:
			var ag_a: Variant = p.get("agent", null)
			if ag_a is Dictionary:
				var aid_a: Variant = (ag_a as Dictionary).get("arc_id", "")
				has_a = aid_a is String and not (aid_a as String).is_empty()
		if has_a != in_arc_f:
			return false

	if has_unmarried_f:
		var is_unm: bool = not _person_is_married(p, pid, dao_lu_map)
		if is_unm != unmarried_f:
			return false

	if watched_only:
		if not star_by_pid.has(pid) and p.get("observer_watched") != true:
			return false

	if need_trait:
		if not _person_has_trait(p, trait_filter):
			return false

	return true


## Computes deterministic `"Rising Fastest"` momentum score (`Backlog #9`):
## rewards young realm-for-age velocity, high potential/prodigy flags, recent breakthroughs &
## defining `life_ledger` / memory beats, positive rating delta, and active arcs/milestones —
## while dampening stagnant old titans so rising youths & breakout contenders surface first.
static func _compute_momentum_score(
	p: Dictionary,
	pid: String,
	r_idx: int,
	age_v: float,
	now_y: int,
	ratings_tbl: Dictionary,
	has_ratings: bool,
	arc_info_by_pid: Dictionary
) -> float:
	var eff_age: float = maxf(16.0, age_v)
	var stg: float = clampf(float(p.get("stage", 0)), 0.0, 3.0)
	var realm_progress: float = float(r_idx) + 0.5 + stg * 0.22
	var velocity: float = realm_progress * (65.0 / eff_age) * 22.0

	var pot: float = clampf(float(p.get("potential", p.get("talent_score", 0.0))), 0.0, 1.5)
	var talent_bonus: float = pot * 30.0
	if p.get("evergreen_prodigy") == true:
		talent_bonus += 18.0
	if eff_age <= 45.0 and r_idx >= 1:
		talent_bonus += 16.0
	elif eff_age <= 90.0 and r_idx >= 2:
		talent_bonus += 12.0

	var rating_bonus: float = 0.0
	if has_ratings:
		var r_rec_v: Variant = ratings_tbl.get(pid)
		if r_rec_v is Dictionary:
			var r_rec: Dictionary = r_rec_v as Dictionary
			rating_bonus += clampf(float(r_rec.get("offset", 0.0)), -15.0, 80.0) * 0.65
			rating_bonus += clampf(float(r_rec.get("delta", 0.0)), 0.0, 60.0) * 0.85
	var p_delta: float = float(p.get("rating_delta", p.get("recent_rating_delta", 0.0)))
	if p_delta > 0.0:
		rating_bonus += clampf(p_delta, 0.0, 60.0) * 0.85

	var agency_bonus: float = 0.0
	var has_arc: bool = arc_info_by_pid.has(pid)
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag_d: Dictionary = ag_v as Dictionary
		var aid_v: Variant = ag_d.get("arc_id", "")
		if not has_arc and aid_v is String and not (aid_v as String).is_empty():
			has_arc = true
		var ms_v: Variant = ag_d.get("milestone", null)
		if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
			agency_bonus += 18.0
	if has_arc:
		agency_bonus += 22.0

	var recent_bonus: float = 0.0
	var saw_recent_bt: bool = false
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			var ey: int = int(ed.get("y", ed.get("year", -9999)))
			if now_y - ey > 15 or ey > now_y + 1:
				continue
			var ek: String = str(ed.get("kind", "")).strip_edges().to_lower()
			if ek in ["breakthrough", "realm_breakthrough", "tick_breakthrough", "ht_ascended"]:
				recent_bonus += 28.0
				saw_recent_bt = true
			elif ek in [
				"relic_forged", "forged_relic", "forged_art", "relic_claimed", "lineage_founded",
				"arc_climax", "elder_coup", "usurped_elder", "claim_sect_elder_seat",
				"avenge_fallen_kin", "alchemy_grand_concoction", "pilgrimage_holy_peak",
				"duel_upset", "duel_lethal",
			]:
				recent_bonus += 16.0
			else:
				recent_bonus += 6.0
	var mem_v: Variant = p.get("memories", null)
	if mem_v is Array:
		for raw_m in mem_v as Array:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var my: int = int(md.get("yr", -9999))
			if now_y - my > 15 or my > now_y + 1:
				continue
			var mk: String = str(md.get("kind", "")).strip_edges().to_lower()
			if mk == "realm_breakthrough":
				if not saw_recent_bt:
					recent_bonus += 26.0
					saw_recent_bt = true
			elif mk in ["relic_claim", "arc_climax", "milestone_complete", "betrayal", "duel_upset"]:
				recent_bonus += 12.0
			else:
				recent_bonus += 4.0
	var last_bt_y: int = int(p.get("last_breakthrough_year", -9999))
	if not saw_recent_bt and last_bt_y > 0 and (now_y - last_bt_y) <= 12:
		recent_bonus += 26.0
	recent_bonus = minf(recent_bonus, 95.0)

	var total: float = velocity + talent_bonus + rating_bonus + agency_bonus + recent_bonus
	if eff_age > 200.0 and recent_bonus <= 0.0 and agency_bonus <= 0.0:
		total *= 0.35
	return round(maxf(0.0, total) * 10.0) * 0.1


## Computes a concise, localized `"Why Rising"` explanation badge (`momentum_reason`, Cycle 3 C3-C / Claude #10)
## directly from the same momentum signals used by [method _compute_momentum_score] (zero extra DB scans).
static func _compute_momentum_reason(
	p: Dictionary,
	pid: String,
	r_idx: int,
	age_v: float,
	now_y: int,
	ratings_tbl: Dictionary,
	has_ratings: bool,
	arc_info_by_pid: Dictionary,
	has_arc: bool,
	has_ms: bool,
	has_dr: bool,
	provider: Object,
	locale_code: String
) -> String:
	var eff_age: float = maxf(16.0, age_v)
	var stg: float = clampf(float(p.get("stage", 0)), 0.0, 3.0)
	var velocity: float = (float(r_idx) + 0.5 + stg * 0.22) * (65.0 / eff_age) * 22.0
	var pot: float = clampf(float(p.get("potential", p.get("talent_score", 0.0))), 0.0, 1.5)
	var is_prodigy: bool = p.get("evergreen_prodigy") == true or (eff_age <= 55.0 and r_idx >= 1) or pot >= 0.80

	var saw_recent_bt: bool = false
	var saw_recent_feat: bool = false
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			var ey: int = int(ed.get("y", ed.get("year", -9999)))
			if now_y - ey > 15 or ey > now_y + 1:
				continue
			var ek: String = str(ed.get("kind", "")).strip_edges().to_lower()
			if ek in ["breakthrough", "realm_breakthrough", "tick_breakthrough", "ht_ascended"]:
				saw_recent_bt = true
			elif ek in [
				"relic_forged", "forged_relic", "forged_art", "relic_claimed", "lineage_founded",
				"arc_climax", "elder_coup", "usurped_elder", "claim_sect_elder_seat",
				"avenge_fallen_kin", "alchemy_grand_concoction", "pilgrimage_holy_peak",
				"duel_upset", "duel_lethal",
			]:
				saw_recent_feat = true
	if not saw_recent_bt:
		var mem_v: Variant = p.get("memories", null)
		if mem_v is Array:
			for raw_m in mem_v as Array:
				if not (raw_m is Dictionary):
					continue
				var md: Dictionary = raw_m as Dictionary
				var my: int = int(md.get("yr", -9999))
				if now_y - my > 15 or my > now_y + 1:
					continue
				var mk: String = str(md.get("kind", "")).strip_edges().to_lower()
				if mk == "realm_breakthrough":
					saw_recent_bt = true
				elif mk in ["relic_claim", "arc_climax", "milestone_complete", "duel_upset"]:
					saw_recent_feat = true
	var last_bt_y: int = int(p.get("last_breakthrough_year", -9999))
	if not saw_recent_bt and last_bt_y > 0 and (now_y - last_bt_y) <= 12:
		saw_recent_bt = true

	var rating_surge: float = maxf(0.0, float(p.get("rating_delta", p.get("recent_rating_delta", 0.0))))
	if has_ratings:
		var r_rec_v: Variant = ratings_tbl.get(pid)
		if r_rec_v is Dictionary:
			var r_rec: Dictionary = r_rec_v as Dictionary
			rating_surge = maxf(rating_surge, float(r_rec.get("delta", 0.0)))
			rating_surge = maxf(rating_surge, float(r_rec.get("offset", 0.0)) * 0.7)

	var in_active_drama: bool = has_arc or has_ms or has_dr or arc_info_by_pid.has(pid)

	if saw_recent_bt and is_prodigy:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.breakthrough_prodigy", locale_code, "Breakthrough Prodigy", "Thiên Kiêu Đột Phá"
		)
	if saw_recent_bt:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.rapid_realm_gain", locale_code, "Rapid Realm Gain", "Đột Phá Thần Tốc"
		)
	if in_active_drama:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.active_drama_rising", locale_code, "Active Drama · Rising", "Tâm Điểm Biến Cố"
		)
	if rating_surge >= 18.0:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.rating_surge", locale_code, "Soaring Renown", "Thanh Danh Tăng Vọt"
		)
	if is_prodigy or velocity >= 55.0:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.young_prodigy", locale_code, "Young Prodigy", "Thiếu Niên Anh Kiệt"
		)
	if saw_recent_feat:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.recent_feats", locale_code, "Recent Exploits", "Chiến Tích Gần Đây"
		)
	if eff_age > 200.0:
		return _l10n_t_for_locale(
			provider, "ui.finder.momentum.steady_cultivator", locale_code, "Steady Cultivator", "Tu Hành Ổn Định"
		)
	return _l10n_t_for_locale(
		provider, "ui.finder.momentum.rising_contender", locale_code, "Rising Contender", "Hậu Bối Trỗi Dậy"
	)


static func _person_has_drama_core(
	p: Dictionary, pid: String, now_y: int, arc_info_by_pid: Dictionary
) -> bool:
	if arc_info_by_pid.has(pid):
		return true
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag_d: Dictionary = ag_v as Dictionary
		var aid_v: Variant = ag_d.get("arc_id", "")
		if aid_v is String and not (aid_v as String).is_empty():
			return true
		var ms_v: Variant = ag_d.get("milestone", null)
		if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
			return true
	var lfy: int = int(p.get("last_feud_year", -9999))
	if lfy > 0 and (now_y - lfy) <= 10:
		return true
	var lby: int = int(p.get("last_betrayal_year", -9999))
	if lby > 0 and (now_y - lby) <= 10:
		return true
	var mem_v: Variant = p.get("memories", null)
	if mem_v is Array:
		for raw_m in mem_v as Array:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var my: int = int(md.get("yr", -9999))
			if now_y - my > 10:
				continue
			var mk: String = str(md.get("kind", "")).strip_edges().to_lower()
			if mk in ["betrayal", "mentor_betrayal", "feud", "blood_vendetta", "duel_loss", "bereavement", "arc_climax", "sect_expulsion"]:
				return true
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			var ey: int = int(ed.get("y", ed.get("year", -9999)))
			if now_y - ey > 10:
				continue
			var ek: String = str(ed.get("kind", "")).strip_edges().to_lower()
			if ek in ["betrayal", "mentor_betrayal", "feud", "duel_lethal", "elder_coup", "arc_climax", "avenge_fallen_kin", "bereavement"]:
				return true
	return false


static func _person_has_drama(
	p: Dictionary, pid: String, now_y: int, arc_info_by_pid: Dictionary, feud_by_pid: Dictionary
) -> bool:
	if feud_by_pid.has(pid):
		return true
	return _person_has_drama_core(p, pid, now_y, arc_info_by_pid)


static func _person_has_drama_indexed(
	p: Dictionary, pid: String, now_y: int, arc_info_by_pid: Dictionary, db: WorldDB
) -> bool:
	if _person_has_drama_core(p, pid, now_y, arc_info_by_pid):
		return true
	var hooks: Dictionary = db.hook_ties_view_of(pid)
	for raw_t in hooks.values():
		if not (raw_t is Dictionary):
			continue
		if _tie_is_recent_feud(raw_t as Dictionary, now_y):
			return true
	return false


static func _compute_drama_label(
	p: Dictionary,
	pid: String,
	now_y: int,
	feud_by_pid: Dictionary,
	has_feud_map: bool,
	db: WorldDB,
	provider: Object,
	locale_code: String,
	is_vi: bool
) -> String:
	var has_betrayal: bool = false
	var has_feud: bool = false
	var lby: int = int(p.get("last_betrayal_year", -9999))
	if lby > 0 and (now_y - lby) <= 10:
		has_betrayal = true
	var lfy: int = int(p.get("last_feud_year", -9999))
	if lfy > 0 and (now_y - lfy) <= 10:
		has_feud = true
	if not has_betrayal:
		var mem_v: Variant = p.get("memories", null)
		if mem_v is Array:
			for raw_m in mem_v as Array:
				if not (raw_m is Dictionary):
					continue
				var md: Dictionary = raw_m as Dictionary
				var my: int = int(md.get("yr", -9999))
				if now_y - my > 10:
					continue
				var mk: String = str(md.get("kind", "")).strip_edges().to_lower()
				if mk in ["betrayal", "mentor_betrayal"]:
					has_betrayal = true
					break
				if mk in ["feud", "blood_vendetta"]:
					has_feud = true
	if not has_betrayal:
		var ll_v: Variant = p.get("life_ledger", null)
		if ll_v is Array:
			for raw_e in ll_v as Array:
				if not (raw_e is Dictionary):
					continue
				var ed: Dictionary = raw_e as Dictionary
				var ey: int = int(ed.get("y", ed.get("year", -9999)))
				if now_y - ey > 10:
					continue
				var ek: String = str(ed.get("kind", "")).strip_edges().to_lower()
				if ek in ["betrayal", "mentor_betrayal"]:
					has_betrayal = true
					break
				if ek in ["feud", "avenge_fallen_kin"]:
					has_feud = true
	if has_betrayal:
		return _l10n_t_for_locale(
			provider, "ui.finder.drama.recent_betrayal", locale_code, "Recent Betrayal", "Phản Bội Gần Đây"
		)
	if not has_feud:
		if has_feud_map:
			has_feud = feud_by_pid.has(pid)
		elif db != null:
			var hooks: Dictionary = db.hook_ties_view_of(pid)
			for raw_t in hooks.values():
				if raw_t is Dictionary and _tie_is_recent_feud(raw_t as Dictionary, now_y):
					has_feud = true
					break
	if has_feud:
		return _l10n_t_for_locale(
			provider, "ui.finder.drama.active_feud", locale_code, "Active Feud", "Thù Oán"
		)
	return _l10n_t_for_locale(
		provider, "ui.finder.drama.recent_clash", locale_code, "Recent Clash", "Giao Tranh Gần Đây"
	)


static func _l10n_t_for_locale(
	provider: Object, key: String, locale_code: String, fb_en: String, fb_vi: String
) -> String:
	var is_vi: bool = locale_code.begins_with("vi")
	if provider != null and provider.has_method(&"has_key") and bool(provider.call(&"has_key", key)):
		var active_loc: String = (
			str(provider.call(&"active_locale")).strip_edges().to_lower()
			if provider.has_method(&"active_locale")
			else ""
		)
		var want_lang: String = locale_code.to_lower().get_slice("_", 0).get_slice("-", 0)
		var active_lang: String = active_loc.get_slice("_", 0).get_slice("-", 0)
		if active_loc == "" or active_lang == want_lang or (locale_code == "en_pseudo" and active_loc == "en_pseudo"):
			var tr_v: String = str(provider.call(&"t", key)).strip_edges()
			if tr_v != "" and not tr_v.begins_with("[MISSING:"):
				return tr_v
	return fb_vi if is_vi else fb_en


static func _tie_is_recent_feud(td: Dictionary, now_y: int) -> bool:
	var pin_v: Variant = td.get("pin", null)
	var has_feud_pin: bool = false
	if pin_v is Dictionary:
		var pd: Dictionary = pin_v as Dictionary
		if pd.has("feud") or pd.has("blood_feud") or pd.has("betrayed") or pd.has("nemesis"):
			has_feud_pin = true
	if not has_feud_pin:
		var k_s: String = str(td.get("kind", "")).strip_edges().to_lower()
		if k_s in ["feud", "blood_feud", "betrayal", "nemesis"]:
			has_feud_pin = true
	if not has_feud_pin:
		return false
	var fy: int = int(td.get("updated_year", td.get("created_year", td.get("year", -1))))
	if fy > 0 and (now_y - fy) > 10:
		return false
	return true


static func _get_recent_feud_set(db: WorldDB, cache: Dictionary, now_y: int) -> Dictionary:
	var cached_v: Variant = cache.get("feud_by_pid", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var feud_set: Dictionary = {}
	var ties_tbl: Dictionary = db.table_view("ties")
	for raw_t in ties_tbl.values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		if not _tie_is_recent_feud(td, now_y):
			continue
		var ta: String = str(td.get("a", "")).strip_edges()
		var tb: String = str(td.get("b", "")).strip_edges()
		if ta != "":
			feud_set[ta] = true
		if tb != "":
			feud_set[tb] = true
	cache["feud_by_pid"] = feud_set
	return feud_set


## Builds the raw `"\n"`-joined name blob ONCE per revision (ZERO bulk lowercase/replace copies)
## and probes for NFD combining marks in native C++.
static func _ensure_raw_blob(idx: Dictionary) -> String:
	if bool(idx.get("raw_blob_ready", false)):
		return idx["raw_blob"] as String
	var recs: Array = idx["recs"] as Array
	var cap_n: int = recs.size()
	if cap_n == 0:
		idx["raw_blob"] = ""
		idx["raw_blob_ready"] = true
		idx["raw_blob_nfd"] = false
		return ""
	var raw_names := PackedStringArray()
	raw_names.resize(cap_n)
	for i in cap_n:
		var nm_v: Variant = (recs[i] as Dictionary).get("name", "")
		raw_names[i] = nm_v as String if nm_v is String else str(nm_v)
	var blob: String = "\n".join(raw_names)
	var has_nfd: bool = false
	for mark in _NFD_PROBES:
		if blob.find(mark) >= 0:
			has_nfd = true
			break
	idx["raw_blob"] = blob
	idx["raw_blob_ready"] = true
	idx["raw_blob_nfd"] = has_nfd
	return blob


## Converts an already `TextNorm.fold()`-ed ASCII query into a case-and-diacritic-insensitive
## PCRE2 pattern matching both NFC & optional NFD Vietnamese letters within a single line.
static func _folded_to_vi_regex(folded_query: String, allow_nfd: bool) -> String:
	var nfd_tail: String = "[\\x{0300}-\\x{036F}]*" if allow_nfd else ""
	var parts := PackedStringArray()
	var n: int = folded_query.length()
	parts.resize(n)
	for i in n:
		var ch: String = folded_query.substr(i, 1)
		if ch == " ":
			parts[i] = "[ \\t]+"
		elif _VI_REGEX_CLASS.has(ch):
			parts[i] = str(_VI_REGEX_CLASS[ch]) + nfd_tail
		else:
			var code: int = ch.unicode_at(0)
			if code >= 97 and code <= 122:
				parts[i] = "[" + ch + ch.to_upper() + "]" + nfd_tail
			elif (code >= 48 and code <= 57) or ch == "_":
				parts[i] = ch
			else:
				parts[i] = "\\" + ch
	return "".join(parts)


## Runs a single-pass native C++ PCRE2 diacritic-insensitive search across all names in `raw_blob`
## (~0.2 ms on 5,120 NPCs, ZERO bulk string replacement copies!).
static func _search_raw_blob_hits(idx: Dictionary, folded_query: String) -> Dictionary:
	var hits: Dictionary = {}
	if folded_query.is_empty():
		return hits
	var raw_blob: String = _ensure_raw_blob(idx)
	if raw_blob.is_empty():
		return hits
	var allow_nfd: bool = bool(idx.get("raw_blob_nfd", false))
	var re := RegEx.new()
	var pattern: String = _folded_to_vi_regex(folded_query, allow_nfd)
	if re.compile(pattern) == OK:
		var matches: Array[RegExMatch] = re.search_all(raw_blob)
		var prev_pos: int = 0
		var line_no: int = 0
		for mm in matches:
			var st: int = mm.get_start()
			if st >= prev_pos:
				line_no += raw_blob.count("\n", prev_pos, st)
				prev_pos = st
			hits[line_no] = true
		return hits
	# Defensive fallback if query contained exotic syntax.
	var folded_blob: String = _get_or_build_folded_blob(idx)
	var pos: int = folded_blob.find(folded_query, 0)
	var p2: int = 0
	var ln2: int = 0
	while pos >= 0:
		ln2 += folded_blob.count("\n", p2, pos)
		hits[ln2] = true
		var nl: int = folded_blob.find("\n", pos)
		if nl < 0:
			break
		p2 = nl + 1
		ln2 += 1
		pos = folded_blob.find(folded_query, p2)
	return hits


## Lazily builds a single `"\n"`-joined folded name blob (only used for `sort_by == "name"` or fallback).
static func _get_or_build_folded_blob(idx: Dictionary) -> String:
	if bool(idx.get("folded_blob_ready", false)):
		return idx["folded_blob"] as String
	var raw_blob: String = _ensure_raw_blob(idx)
	if raw_blob.is_empty():
		idx["folded_blob"] = ""
		idx["folded_blob_ready"] = true
		return ""
	var blob: String = _fold_blob_string(raw_blob, bool(idx.get("raw_blob_nfd", false)))
	idx["folded_blob"] = blob
	idx["folded_blob_ready"] = true
	return blob


## Lazily splits `folded_blob` into `folded_names` only when sorting by name.
static func _get_or_build_folded_names(idx: Dictionary) -> PackedStringArray:
	var existing: PackedStringArray = idx["folded_names"] as PackedStringArray
	var recs: Array = idx["recs"] as Array
	var cap_n: int = recs.size()
	if existing.size() == cap_n:
		return existing
	var blob: String = _get_or_build_folded_blob(idx)
	var folded: PackedStringArray = blob.split("\n", true) if cap_n > 0 else PackedStringArray()
	idx["folded_names"] = folded
	return folded


static func _fold_blob_string(raw_blob: String, has_nfd: bool) -> String:
	if raw_blob.is_empty():
		return ""
	if has_nfd:
		var lines: PackedStringArray = raw_blob.split("\n", true)
		for i in lines.size():
			lines[i] = TextNorm.fold(lines[i])
		return "\n".join(lines)
	var blob: String = raw_blob.to_lower()
	for grp in _VI_FOLD_GROUPS:
		var target: String = str(grp[0])
		for src in grp[1] as Array:
			var ch: String = str(src)
			if blob.find(ch) >= 0:
				blob = blob.replace(ch, target)
	return blob


static func _bulk_fold_names(raw_names: PackedStringArray) -> PackedStringArray:
	if raw_names.is_empty():
		return PackedStringArray()
	var blob: String = "\n".join(raw_names)
	var has_nfd: bool = false
	for mark in _NFD_PROBES:
		if blob.find(mark) >= 0:
			has_nfd = true
			break
	return _fold_blob_string(blob, has_nfd).split("\n", true)


static func _get_or_build_folded_sects(db: WorldDB, cache: Dictionary) -> Dictionary:
	var cached_v: Variant = cache.get("folded_sects", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var out: Dictionary = {}
	var sects_tbl: Dictionary = db.table_view("sects")
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if sv is Dictionary:
			out[str(raw_sid)] = TextNorm.fold(str((sv as Dictionary).get("name", raw_sid)))
	cache["folded_sects"] = out
	return out


static func _get_or_build_folded_places(db: WorldDB, cache: Dictionary) -> Dictionary:
	var cached_v: Variant = cache.get("folded_places", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var places_tbl: Dictionary = db.table_view("places")
	var keys: Array = places_tbl.keys()
	var raw_names := PackedStringArray()
	raw_names.resize(keys.size())
	for i in keys.size():
		var pv: Variant = places_tbl[keys[i]]
		raw_names[i] = str((pv as Dictionary).get("name", keys[i])) if pv is Dictionary else ""
	var folded: PackedStringArray = _bulk_fold_names(raw_names)
	var out: Dictionary = {}
	for i in keys.size():
		out[str(keys[i])] = folded[i]
	cache["folded_places"] = out
	return out


static func _get_arc_info_map(db: WorldDB, cache: Dictionary) -> Dictionary:
	var cached_v: Variant = cache.get("arc_info_by_pid", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var arc_info_by_pid: Dictionary = {}
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	if arcs_rec.get("active") is Array:
		for raw_a in arcs_rec["active"] as Array:
			if not (raw_a is Dictionary):
				continue
			var arc: Dictionary = raw_a as Dictionary
			var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
			if aid == "":
				continue
			var info := {
				"arc_id": aid,
				"family": str(arc.get("family", "")).strip_edges().to_lower(),
				"stage": clampi(int(arc.get("stage", 1)), 1, 4),
				"title": str(arc.get("title", "")).strip_edges(),
			}
			var roles_v: Variant = arc.get("roles", null)
			if roles_v is Dictionary:
				for rv in (roles_v as Dictionary).values():
					var rpid: String = str(rv).strip_edges()
					if rpid != "" and not arc_info_by_pid.has(rpid):
						arc_info_by_pid[rpid] = info
	cache["arc_info_by_pid"] = arc_info_by_pid
	return arc_info_by_pid


static func _get_watched_star_map(db: WorldDB, cache: Dictionary) -> Dictionary:
	var cached_v: Variant = cache.get("star_by_pid", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var star_by_pid: Dictionary = {}
	var obs_rec: Dictionary = db.peek_record("world", GameSession.OBSERVER_STATE_RECORD_ID)
	if obs_rec.get("watchlist_npcs") is Array:
		for raw_w in obs_rec["watchlist_npcs"] as Array:
			if raw_w is Dictionary:
				var wpid: String = str((raw_w as Dictionary).get("pid", "")).strip_edges()
				if wpid != "":
					star_by_pid[wpid] = int((raw_w as Dictionary).get("star_level", (raw_w as Dictionary).get("star", 2)))
			elif raw_w is String and not (raw_w as String).is_empty():
				star_by_pid[raw_w as String] = 2
	cache["star_by_pid"] = star_by_pid
	return star_by_pid


static func _get_dao_lu_set(db: WorldDB, cache: Dictionary) -> Dictionary:
	var cached_v: Variant = cache.get("dao_lu_set", null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var dao_lu_set: Dictionary = {}
	var people_tbl: Dictionary = db.table_view("people")
	var ties_tbl: Dictionary = db.table_view("ties")
	for raw_t in ties_tbl.values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pin_v: Variant = td.get("pin", null)
		if pin_v is Dictionary and (pin_v as Dictionary).has("dao_lu"):
			var ta: String = str(td.get("a", ""))
			var tb: String = str(td.get("b", ""))
			var pa_v: Variant = people_tbl.get(ta, null)
			var pb_v: Variant = people_tbl.get(tb, null)
			if (
				pa_v is Dictionary and bool((pa_v as Dictionary).get("alive", false))
				and pb_v is Dictionary and bool((pb_v as Dictionary).get("alive", false))
			):
				dao_lu_set[ta] = true
				dao_lu_set[tb] = true
	cache["dao_lu_set"] = dao_lu_set
	return dao_lu_set


static func _realm_lifespans(gd: GameData) -> PackedFloat32Array:
	var out: PackedFloat32Array = _DEFAULT_REALM_LIFESPAN.duplicate()
	if gd != null:
		var rdefs: Array = gd.realms()
		if not rdefs.is_empty():
			out.resize(rdefs.size())
			for ri in rdefs.size():
				var rd_v: Variant = rdefs[ri]
				if rd_v is Dictionary:
					out[ri] = float((rd_v as Dictionary).get("lifespan", _DEFAULT_REALM_LIFESPAN[mini(ri, _DEFAULT_REALM_LIFESPAN.size() - 1)]))
				else:
					out[ri] = _DEFAULT_REALM_LIFESPAN[mini(ri, _DEFAULT_REALM_LIFESPAN.size() - 1)]
	return out


static func _person_age_fast(
	p: Dictionary,
	pid: String,
	has_dirty_age: bool,
	s2_ages: PackedFloat64Array,
	s2_dirty: PackedByteArray,
	pslot: Dictionary
) -> float:
	if has_dirty_age:
		var sl_v: Variant = pslot.get(pid, null)
		if sl_v != null:
			var sl: int = int(sl_v)
			if sl >= 0 and sl < s2_dirty.size() and s2_dirty[sl] == 1 and sl < s2_ages.size():
				return float(s2_ages[sl])
	return float(p.get("age", 20.0))


static func _person_is_married(p: Dictionary, pid: String, dao_lu_set: Dictionary) -> bool:
	if dao_lu_set.has(pid):
		return true
	if p.get("marital_status", "") == "married":
		return true
	var dl_v: Variant = p.get("dao_lu", "")
	if dl_v is String and not (dl_v as String).is_empty():
		return true
	var sp_v: Variant = p.get("spouse_id", "")
	return sp_v is String and not (sp_v as String).is_empty()


static func _person_is_married_indexed(
	p: Dictionary, pid: String, db: WorldDB, people_tbl: Dictionary
) -> bool:
	if p.get("marital_status", "") == "married":
		return true
	var dl_v: Variant = p.get("dao_lu", "")
	if dl_v is String and not (dl_v as String).is_empty():
		return true
	var sp_v: Variant = p.get("spouse_id", "")
	if sp_v is String and not (sp_v as String).is_empty():
		return true
	var hooks: Dictionary = db.hook_ties_view_of(pid)
	for raw_t in hooks.values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pin_v: Variant = td.get("pin", null)
		if pin_v is Dictionary and (pin_v as Dictionary).has("dao_lu"):
			var other_id: String = str(td.get("b", "")) if str(td.get("a", "")) == pid else str(td.get("a", ""))
			var other_v: Variant = people_tbl.get(other_id, null)
			if other_v is Dictionary and bool((other_v as Dictionary).get("alive", false)):
				return true
	return false


static func _get_cached_prose_bank(cache: Dictionary, provider: Object, locale_code: String) -> Dictionary:
	var pkey: String = "prose_" + locale_code
	var pv: Variant = cache.get(pkey, null)
	if pv is Dictionary:
		return pv as Dictionary
	var loaded: Dictionary = _load_prose_records(provider, locale_code)
	cache[pkey] = loaded
	return loaded


# --- Internal Helpers ---------------------------------------------------------


static func _is_observer_mode(s: GameSession) -> bool:
	if s == null:
		return false
	if s.player == null:
		return true
	return s.is_observer_mode()


static func _is_sandbox_mode(s: GameSession) -> bool:
	if s == null:
		return false
	return s.is_sandbox_mode()


static func _can_see_npc_agency_fast(s: GameSession, rec: Dictionary) -> bool:
	if s == null or rec.is_empty():
		return false
	if _is_observer_mode(s) or _is_sandbox_mode(s) or s.player == null:
		return true
	var pid: String = str(rec.get("id", ""))
	if pid == str(s.player.id):
		return true
	if int(rec.get("attitude", 0)) >= 30:
		return true
	if s.knowledge != null and s.knowledge.has_method(&"has_fresh_rumour"):
		return bool(s.knowledge.call(&"has_fresh_rumour", pid, s.season_index(), 8))
	return false


static func _place_visible_fast(p: Dictionary, pid: String, know: Variant, player_loc: String) -> bool:
	if bool(p.get("hidden", false)):
		return false
	if know == null or pid == player_loc:
		return true
	if know is Object and (know as Object).has_method(&"knows_place"):
		return bool((know as Object).call(&"knows_place", pid))
	return true


static func _merge_lens_pin(
	places_out: Dictionary,
	place_id: String,
	tint: Color,
	score: float,
	pin_kind: String,
	ref_id: String,
	label: String,
	prio: int
) -> void:
	var hex_str: String = "#" + tint.to_html(false).to_upper()
	if not places_out.has(place_id):
		places_out[place_id] = {
			"tint": tint,
			"color_hex": hex_str,
			"score": score,
			"pin_kind": pin_kind,
			"ref_id": ref_id,
			"label": label,
			"count": 1,
			"_prio": prio,
		}
		return
	var cur: Dictionary = places_out[place_id] as Dictionary
	cur["count"] = int(cur.get("count", 1)) + 1
	var cur_p: int = int(cur.get("_prio", 0))
	if prio > cur_p or (prio == cur_p and score > float(cur.get("score", 0.0))):
		cur["tint"] = tint
		cur["color_hex"] = hex_str
		cur["score"] = score
		cur["pin_kind"] = pin_kind
		cur["ref_id"] = ref_id
		cur["label"] = label
		cur["_prio"] = prio


static func _sect_color_for_id(sect_id: String) -> Color:
	var h: int = 2166136261
	var s: String = sect_id.strip_edges().to_lower()
	for i in s.length():
		h = int((h ^ s.unicode_at(i)) * 16777619) & 0x7fffffff
	return Color(_SECT_PALETTE_HEX[posmod(h, _SECT_PALETTE_HEX.size())])


static func _person_has_trait(p: Dictionary, trait_lower: String) -> bool:
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for item in raw_list as Array:
					var tid: String = (
						str((item as Dictionary).get("id", "")) if item is Dictionary else str(item)
					).strip_edges().to_lower()
					if tid == trait_lower:
						return true
			elif raw_list is Dictionary:
				if str((raw_list as Dictionary).get("id", "")).strip_edges().to_lower() == trait_lower:
					return true
	var t_arr: Variant = p.get("traits", null)
	if t_arr is Array:
		for item2 in t_arr as Array:
			var tid2: String = (
				str((item2 as Dictionary).get("id", "")) if item2 is Dictionary else str(item2)
			).strip_edges().to_lower()
			if tid2 == trait_lower:
				return true
	return false


static func _extract_trait_ids(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for item in raw_list as Array:
					var tid: String = (
						str((item as Dictionary).get("id", "")) if item is Dictionary else str(item)
					).strip_edges()
					if tid != "" and not seen.has(tid):
						seen[tid] = true
						out.append(tid)
			elif raw_list is Dictionary:
				var tid_d: String = str((raw_list as Dictionary).get("id", "")).strip_edges()
				if tid_d != "" and not seen.has(tid_d):
					seen[tid_d] = true
					out.append(tid_d)
	var t_arr: Variant = p.get("traits", null)
	if t_arr is Array:
		for item2 in t_arr as Array:
			var tid2: String = (
				str((item2 as Dictionary).get("id", "")) if item2 is Dictionary else str(item2)
			).strip_edges()
			if tid2 != "" and not seen.has(tid2):
				seen[tid2] = true
				out.append(tid2)
	return out


static func _resolve_locale(opts: Dictionary, provider: Object) -> String:
	var explicit: String = str(opts.get("locale", "")).strip_edges().to_lower()
	if explicit != "":
		return explicit
	if provider != null and provider.has_method(&"active_locale"):
		var loc_s: String = str(provider.call(&"active_locale")).strip_edges().to_lower()
		if loc_s != "":
			return loc_s
	var ts_loc: String = TranslationServer.get_locale().strip_edges().to_lower()
	return ts_loc if ts_loc != "" else "en"


static func _l10n_t(provider: Object, key: String, fallback: String) -> String:
	if provider != null and provider.has_method(&"has_key") and bool(provider.call(&"has_key", key)):
		return str(provider.call(&"t", key))
	return fallback


static func _load_prose_records(provider: Object, locale_code: String) -> Dictionary:
	var doc: Dictionary = ProseComposer._load_bank_doc(provider, locale_code)
	return doc.get("records", {}) as Dictionary if doc.get("records") is Dictionary else {}


static func _format_arc_short_label(ainfo: Dictionary, prose_bank: Dictionary, is_vi: bool = false) -> String:
	var title: String = str(ainfo.get("title", "")).strip_edges()
	var fam: String = str(ainfo.get("family", "")).strip_edges().to_lower()
	if _ARC_FAMILY_ALIASES.has(fam):
		fam = str(_ARC_FAMILY_ALIASES[fam])
	var stg: int = clampi(int(ainfo.get("stage", 1)), 1, 4)
	if title == "":
		var fams: Dictionary = prose_bank.get("families", {}) as Dictionary if prose_bank.get("families") is Dictionary else {}
		if fams.has(fam) and str(fams[fam]).strip_edges() != "":
			title = str(fams[fam]).strip_edges()
		else:
			var fallback_map: Dictionary = _ARC_FAMILY_LABELS["vi" if is_vi else "en"] as Dictionary
			title = str(fallback_map.get(fam, fam.replace("_", " ").capitalize()))
	return "%s (%d/4)" % [title, stg]


static func _format_milestone_short_label(
	msd: Dictionary, now_s: int, prose_bank: Dictionary, is_vi: bool = false
) -> String:
	var mk: String = str(msd.get("kind", "")).strip_edges().to_lower()
	var m_bank: Dictionary = prose_bank.get("milestones", {}) as Dictionary if prose_bank.get("milestones") is Dictionary else {}
	var base_lbl: String = ""
	if m_bank.has(mk) and str(m_bank[mk]).strip_edges() != "":
		base_lbl = str(m_bank[mk]).strip_edges()
	else:
		var fallback_map: Dictionary = _MILESTONE_LABELS["vi" if is_vi else "en"] as Dictionary
		base_lbl = str(fallback_map.get(mk, mk.replace("_", " ").capitalize()))
	var st_s: int = int(msd.get("started_season", now_s))
	var res_s: int = int(msd.get("resolve_season", st_s + 4))
	var dur: int = maxi(1, res_s - st_s)
	var prog: int = clampi(now_s - st_s, 0, dur)
	return "%s (%d/%d)" % [base_lbl, prog, dur]


static func _dynamic_ages_cfg(gd: GameData) -> Dictionary:
	return _DynamicAges.config(gd)


static func _era_modifiers_for(da_cfg: Dictionary, arch_id: String) -> Dictionary:
	var clean_id: String = arch_id.strip_edges().to_lower()
	var by_id_v: Variant = da_cfg.get("archetypes_by_id", null)
	if by_id_v is Dictionary and (by_id_v as Dictionary).has(clean_id):
		var ad_v: Variant = (by_id_v as Dictionary)[clean_id]
		if ad_v is Dictionary and (ad_v as Dictionary).get("modifiers") is Dictionary:
			return ((ad_v as Dictionary)["modifiers"] as Dictionary).duplicate(true)
	var archs_v: Variant = da_cfg.get("archetypes", null)
	if archs_v is Array:
		for raw_a in archs_v as Array:
			if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")).strip_edges().to_lower() == clean_id:
				if (raw_a as Dictionary).get("modifiers") is Dictionary:
					return ((raw_a as Dictionary)["modifiers"] as Dictionary).duplicate(true)
	var fb_cfg: Dictionary = _DynamicAges.config(null)
	var fb_by_id: Dictionary = fb_cfg.get("archetypes_by_id", {}) as Dictionary
	if fb_by_id.has(clean_id) and (fb_by_id[clean_id] as Dictionary).get("modifiers") is Dictionary:
		return ((fb_by_id[clean_id] as Dictionary)["modifiers"] as Dictionary).duplicate(true)
	return {}


static func _load_dynamic_ages_l10n(cache: Dictionary, provider: Object, locale_code: String) -> Dictionary:
	var backing: String = "en"
	if locale_code == "en_pseudo":
		backing = "en"
	elif locale_code.begins_with("vi"):
		backing = "vi"
	elif locale_code.begins_with("en"):
		backing = "en"
	elif locale_code != "":
		backing = locale_code.get_slice("_", 0).get_slice("-", 0)
	var ckey: String = "l10n_dynamic_ages_" + backing
	var cached_v: Variant = cache.get(ckey, null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var recs: Dictionary = {}
	if provider != null and provider.has_method(&"load_overlay_document"):
		var doc_v: Variant = provider.call(&"load_overlay_document", "dynamic_ages", backing)
		if doc_v is Dictionary and (doc_v as Dictionary).get("records") is Dictionary:
			recs = (doc_v as Dictionary)["records"] as Dictionary
	if recs.is_empty():
		var try_locs: Array[String] = [backing]
		if backing != "en":
			try_locs.append("en")
		for code in try_locs:
			var path: String = "res://assets/data/l10n/%s/dynamic_ages.json" % code
			if FileAccess.file_exists(path):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
				if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
					recs = (parsed as Dictionary)["records"] as Dictionary
					break
	cache[ckey] = recs
	return recs


static func _load_map_lenses_l10n(cache: Dictionary, provider: Object, locale_code: String) -> Dictionary:
	var backing: String = "en"
	if locale_code == "en_pseudo":
		backing = "en"
	elif locale_code.begins_with("vi"):
		backing = "vi"
	elif locale_code.begins_with("en"):
		backing = "en"
	elif locale_code != "":
		backing = locale_code.get_slice("_", 0).get_slice("-", 0)
	var ckey: String = "l10n_map_lenses_v2_" + backing
	var cached_v: Variant = cache.get(ckey, null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var recs: Dictionary = {}
	if provider != null and provider.has_method(&"load_overlay_document"):
		var doc_v: Variant = provider.call(&"load_overlay_document", "map_lenses_v2", backing)
		if doc_v is Dictionary and (doc_v as Dictionary).get("records") is Dictionary:
			recs = (doc_v as Dictionary)["records"] as Dictionary
	if recs.is_empty():
		var try_locs: Array[String] = [backing]
		if backing != "en":
			try_locs.append("en")
		for code in try_locs:
			var path: String = "res://assets/data/l10n/%s/map_lenses_v2.json" % code
			if FileAccess.file_exists(path):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
				if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
					recs = (parsed as Dictionary)["records"] as Dictionary
					break
	cache[ckey] = recs
	return recs


static func _lens_legend_label(
	cache: Dictionary,
	provider: Object,
	locale_code: String,
	key: String,
	fallback_en: String,
	fallback_vi: String
) -> String:
	var is_pseudo: bool = locale_code == "en_pseudo"
	var recs: Dictionary = _load_map_lenses_l10n(cache, provider, locale_code)
	var rec_v: Variant = recs.get(key, null)
	var hit: String = ""
	if rec_v is Dictionary:
		hit = str((rec_v as Dictionary).get("name", (rec_v as Dictionary).get("label", ""))).strip_edges()
	elif rec_v is String:
		hit = str(rec_v).strip_edges()
	if hit == "" and provider != null and provider.has_method(&"t"):
		var active_loc: String = (
			str(provider.call(&"active_locale")).strip_edges().to_lower()
			if provider.has_method(&"active_locale")
			else ""
		)
		var want_lang: String = locale_code.to_lower().get_slice("_", 0).get_slice("-", 0)
		var active_lang: String = active_loc.get_slice("_", 0).get_slice("-", 0)
		if active_loc == "" or active_lang == want_lang or (is_pseudo and active_loc == "en_pseudo"):
			var has_k: bool = (
				bool(provider.call(&"has_key", key)) if provider.has_method(&"has_key") else true
			)
			if has_k:
				var t_val: String = str(provider.call(&"t", key)).strip_edges()
				if t_val != "" and t_val != key and not t_val.begins_with("[MISSING:"):
					return t_val
	if hit != "":
		if is_pseudo and provider != null and provider.has_method(&"pseudo_transform"):
			return str(provider.call(&"pseudo_transform", hit))
		return hit
	return fallback_vi if locale_code.begins_with("vi") else fallback_en


static func _localized_era_record(arch_id: String, da_l10n: Dictionary) -> Dictionary:
	var rec_v: Variant = da_l10n.get(arch_id, null)
	return rec_v as Dictionary if rec_v is Dictionary else {}


static func _normalize_ruin_kind(raw_kind: String) -> String:
	var k: String = raw_kind.strip_edges().to_lower()
	match k:
		"sect_fall", "fallen_great_sect":
			return "sect_fall"
		"mega_battle":
			return "mega_battle"
		"ht_fall", "hoa_than_fall":
			return "ht_fall"
		"god_shatter":
			return "god_shatter"
	return k if k != "" else "sect_fall"


static func _resolve_series_resolution_years(as_raw: Dictionary, years_col: Array) -> Array[int]:
	var n: int = years_col.size()
	var out: Array[int] = []
	if n == 0:
		return out
	out.resize(n)
	var raw_res_v: Variant = as_raw.get("resolution_years", null)
	var raw_res: Array = raw_res_v as Array if raw_res_v is Array else []
	var raw_n: int = raw_res.size()
	for i in n:
		if i < raw_n:
			out[i] = maxi(1, int(raw_res[i]))
		elif n == 1:
			out[i] = 1
		elif i + 1 < n:
			var diff_next: int = maxi(1, int(years_col[i + 1]) - int(years_col[i]))
			if i > 0 and diff_next > 1 and diff_next < 5:
				var diff_prev: int = maxi(1, int(years_col[i]) - int(years_col[i - 1]))
				out[i] = diff_prev if diff_prev >= 5 else diff_next
			else:
				out[i] = diff_next
		else:
			out[i] = maxi(1, int(years_col[i]) - int(years_col[i - 1]))
	return out


static func _resolve_milestone_creation_name(
	msd: Dictionary, actor_name: String, prose_bank: Dictionary
) -> String:
	var explicit: String = str(msd.get("creation_name", "")).strip_edges()
	if explicit != "":
		return explicit
	var np_v: Variant = msd.get("name_parts", null)
	if np_v is Dictionary and not (np_v as Dictionary).is_empty():
		return ProseComposer._resolve_name_parts(prose_bank, np_v as Dictionary)
	var lp_v: Variant = msd.get("lineage_parts", null)
	if lp_v is Dictionary and not (lp_v as Dictionary).is_empty():
		return ProseComposer._resolve_lineage_parts(prose_bank, lp_v as Dictionary, actor_name)
	return ""


static func _localized_era_name(
	arch_id: String, ed: Dictionary, era_l10n: Dictionary, prose_bank: Dictionary, is_vi: bool
) -> String:
	if is_vi and str(ed.get("name_vi", "")).strip_edges() != "":
		return str(ed["name_vi"]).strip_edges()
	if not is_vi and str(ed.get("name_en", "")).strip_edges() != "":
		return str(ed["name_en"]).strip_edges()
	var l10n_nm: String = str(era_l10n.get("name", "")).strip_edges()
	if l10n_nm != "":
		return l10n_nm
	var eras_b: Dictionary = prose_bank.get("eras", {}) as Dictionary if prose_bank.get("eras") is Dictionary else {}
	if eras_b.has(arch_id) and str(eras_b[arch_id]).strip_edges() != "":
		return str(eras_b[arch_id]).strip_edges()
	return str(ed.get("name", arch_id.replace("_", " ").capitalize()))


static func _localized_ruin_title(
	ru: Dictionary,
	place_name: String,
	src_sect: String,
	src_person: String,
	kind: String,
	is_vi: bool,
	da_l10n: Dictionary = {}
) -> String:
	if is_vi and str(ru.get("name_vi", "")).strip_edges() != "":
		return str(ru["name_vi"]).strip_edges()
	if not is_vi and str(ru.get("name_en", "")).strip_edges() != "":
		return str(ru["name_en"]).strip_edges()
	var norm_kind: String = _normalize_ruin_kind(kind)
	var sect_lbl: String = src_sect if src_sect != "" else place_name
	var actor_lbl: String = src_person if src_person != "" else place_name
	var tpl_key: String = "ruin_title_" + norm_kind
	var tpl_rec_v: Variant = da_l10n.get(tpl_key, null)
	if tpl_rec_v is Dictionary:
		var tpl_s: String = str((tpl_rec_v as Dictionary).get("name", "")).strip_edges()
		if tpl_s != "":
			return (
				tpl_s
				.replace("{sect}", sect_lbl)
				.replace("{actor}", actor_lbl)
				.replace("{place}", place_name)
			)
	match norm_kind:
		"sect_fall":
			return ("Di Chỉ %s" % sect_lbl) if is_vi else ("Ruins of %s" % sect_lbl)
		"mega_battle":
			return ("Chiến Trường %s" % place_name) if is_vi else ("Battlefield of %s" % place_name)
		"ht_fall":
			return ("Nơi %s Vẫn Lạc" % actor_lbl) if is_vi else ("Fall of %s" % actor_lbl)
		"god_shatter":
			return ("Phế Tích Sơn Môn %s" % sect_lbl) if is_vi else ("Shattered Gate of %s" % sect_lbl)
		_:
			return ("Di Tích %s" % place_name) if is_vi else ("Ruins of %s" % place_name)


static func _localized_lineage_name(
	ld: Dictionary, founder_name: String, prose_bank: Dictionary, is_vi: bool = false
) -> String:
	var lp_v: Variant = ld.get("lineage_parts", null)
	if not prose_bank.is_empty() and lp_v is Dictionary and not (lp_v as Dictionary).is_empty():
		var resolved: String = ProseComposer._resolve_lineage_parts(prose_bank, lp_v as Dictionary, founder_name)
		if resolved != "":
			return resolved
	var raw_nm: String = str(ld.get("name", "")).strip_edges()
	if raw_nm != "":
		if not is_vi:
			if raw_nm.ends_with(" Nhất Mạch"):
				return "%s Dao Lineage" % raw_nm.trim_suffix(" Nhất Mạch").strip_edges()
			if raw_nm.ends_with(" nhất mạch"):
				return "%s Dao Lineage" % raw_nm.trim_suffix(" nhất mạch").strip_edges()
			if raw_nm.begins_with("Đạo Thống "):
				return "%s Dao Lineage" % raw_nm.trim_prefix("Đạo Thống ").strip_edges()
			if raw_nm.begins_with("Gia Tộc "):
				return "House of %s" % raw_nm.trim_prefix("Gia Tộc ").strip_edges()
		return raw_nm
	if founder_name != "":
		var kind_s: String = str(ld.get("kind", "blood")).strip_edges().to_lower()
		if kind_s == "su_mon":
			return ("Đạo Thống %s" % founder_name) if is_vi else ("%s Dao Lineage" % founder_name)
		var surname: String = _DaoLineages.extract_surname(founder_name)
		var house_tok: String = surname if surname != "" else founder_name
		return ("Gia Tộc %s" % house_tok) if is_vi else ("House of %s" % house_tok)
	return str(ld.get("id", ""))


static func _enrich_tree_node(nd_v: Variant, gd: GameData, sects_tbl: Dictionary, is_en: bool = false, people_tbl: Dictionary = {}) -> void:
	if not (nd_v is Dictionary): return
	var nd: Dictionary = nd_v as Dictionary
	var r_idx: int = int(nd.get("realm_index", 0))
	nd["realm_label"] = _QueryChronicle.format_realm_label(gd, r_idx, 0, is_en)
	var sid: String = str(nd.get("sect_id", "")).strip_edges()
	var srec: Dictionary = sects_tbl[sid] as Dictionary if (sid != "" and sects_tbl.get(sid) is Dictionary) else {}
	nd["sect_name"] = str(srec.get("name", sid)) if not srec.is_empty() else ""
	var nid: String = str(nd.get("id", "")).strip_edges()
	if gd != null and nid != "" and people_tbl.get(nid) is Dictionary:
		var prec: Dictionary = people_tbl[nid] as Dictionary
		var pf: Dictionary = _QCommon.portrait_fields(gd, prec, srec)
		nd["portrait_fields"] = pf; nd["portrait"] = pf.duplicate(false); nd["sex"] = str(pf.get("sex", "m")); nd["gender"] = str(prec.get("gender", "")); nd["age"] = int(pf.get("age", 16)); nd["lifespan_frac"] = float(pf.get("lifespan_frac", 0.0)); nd["aged_old"] = bool(pf.get("aged_old", false)); nd["look"] = str(pf.get("look", "prime")); nd["dress"] = str(pf.get("dress", "loose")); nd["tier"] = str(pf.get("tier", "low")); nd["cast_key"] = str(pf.get("cast", "")); nd["base_stage"] = int(pf.get("base_stage", 0))


static func _enrich_lineage_summary(
	lin: Dictionary, people_tbl: Dictionary, sects_tbl: Dictionary, prose_bank: Dictionary
) -> Dictionary:
	if lin.is_empty():
		return {}
	var out: Dictionary = lin.duplicate(true)
	var fid: String = str(out.get("founder_id", "")).strip_edges()
	var hid: String = str(out.get("heir_id", "")).strip_edges()
	var lsid: String = str(out.get("sect_id", "")).strip_edges()
	var fname: String = str((people_tbl.get(fid, {}) as Dictionary).get("name", fid)) if fid != "" and people_tbl.get(fid) is Dictionary else ""
	var hname: String = str((people_tbl.get(hid, {}) as Dictionary).get("name", hid)) if hid != "" and people_tbl.get(hid) is Dictionary else ""
	var sname: String = str((sects_tbl.get(lsid, {}) as Dictionary).get("name", lsid)) if lsid != "" and sects_tbl.get(lsid) is Dictionary else ""
	out["founder_name"] = fname
	out["heir_name"] = hname
	out["sect_name"] = sname
	out["name"] = _localized_lineage_name(out, fname, prose_bank)
	return out


static func _arr_copy(v: Variant) -> Array:
	return (v as Array).duplicate(true) if v is Array else []


static func _empty_ledger_tab() -> Dictionary:
	return {
		"tab": "ledger",
		"year": 1200,
		"season": 0,
		"state_revision": 0,
		"active_era": {
			"id": "great_compact",
			"archetype_id": "great_compact",
			"name": "Age of the Great Compact",
			"short_name": "Great Compact",
			"name_hv": "Đại Ước Thái Bình",
			"name_han": "",
			"desc": "",
			"modifier_summary": "",
			"start_year": 1200,
			"end_year": -1,
			"years_active": 0,
			"trigger_reason": "",
			"modifiers": _era_modifiers_for(_dynamic_ages_cfg(null), "great_compact"),
		},
		"eras": [],
		"great_powers": {
			"ranked": [],
			"streaks": {},
			"hegemon_id": "",
			"hegemony_ratio": 1.0,
			"history": [],
		},
		"ruins": [],
		"dao_lineages_top": [],
		"annual_series": {
			"years": [],
			"resolution_years": [],
			"living_pop": [],
			"realm_counts": [],
			"births": [],
			"deaths_nat": [],
			"deaths_viol": [],
			"money_supply": [],
			"gdp_turnover": [],
			"avg_price_idx": [],
			"commons_min_cover": [],
			"auction_vol": [],
			"active_wars": [],
			"active_arcs": [],
			"era_ids": [],
			"top_sects": [],
		},
		"storyteller_rules": _StorytellerRules.default_rules(),
	}
