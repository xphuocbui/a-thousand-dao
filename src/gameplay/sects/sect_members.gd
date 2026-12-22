class_name SectMembers
extends RefCounted
## The member's side of Sects & Missions (design/gdd/sects.md rules 19-22, 25; Formulas F10, F12, F13): each sect's
## standing with a person and the contribution the person holds with it, joining, promotion, leaving and desertion,
## and what a sect mission adds on top of its linh thạch. Data: sects_members.json. Records live in the World DB's
## "standing" table under "<sect id>:<person id>" ({id, sect, person, standing, contribution}).
##
## Not built yet (they need systems that do not exist): the head seat (rule 28's open seat or trial), mission kinds
## and the board (rule 24, from sect state), F12's cash cap above Kết Đan (sect treasuries), F11's prices and F14's
## services (a sect store, arrays), the stance dials (rule 12: provisional defaults in data), and allies and vassals
## sharing a fall (no pacts or vassalage yet).
##
## Usage:
## [codeblock]
## var sm := SectMembers.new(gd, db)
## var ok: Dictionary = sm.can_join(player, sect)       # {ok, reasons}
## sm.join(player, sect)
## var r: Dictionary = sm.promote(player)                # {ok, lines}
## sm.change_standing(sect.id, player.id, sm.event("mission"))
## [/codeblock]

const TABLE := "standing"
const _SECTS_MEMBERS_PATH := "res://assets/data/sects_members.json"
const _FALLBACK_RANK_NAMES := {
	"tap_dich": "servitor disciple (tạp dịch)",
	"ngoai_mon": "outer disciple (ngoại môn)",
	"noi_mon": "inner disciple (nội môn)",
	"chap_su": "steward (chấp sự)",
	"chan_truyen": "core disciple (chân truyền)",
	"truong_lao": "elder (trưởng lão)",
	"khach_khanh": "guest elder (khách khanh)",
	"thai_thuong": "supreme elder (thái thượng trưởng lão)",
	"retired_head": "retired head (tông chủ thoái vị)",
	"tong_chu": "sect head (tông chủ)",
}
const _FALLBACK_RANK_TITLES := {
	"tap_dich": {"en": "Servitor Disciple", "vi": "Tạp Dịch"},
	"ngoai_mon": {"en": "Outer Disciple", "vi": "Ngoại Môn"},
	"noi_mon": {"en": "Inner Disciple", "vi": "Nội Môn"},
	"chap_su": {"en": "Steward", "vi": "Chấp Sự"},
	"chan_truyen": {"en": "Core Disciple", "vi": "Chân Truyền"},
	"truong_lao": {"en": "Elder", "vi": "Trưởng Lão"},
	"khach_khanh": {"en": "Guest Elder", "vi": "Khách Khanh"},
	"thai_thuong": {"en": "Supreme Elder", "vi": "Thái Thượng Trưởng Lão"},
	"retired_head": {"en": "Retired Head", "vi": "Tông Chủ Thoái Vị"},
	"tong_chu": {"en": "Sect Head", "vi": "Tông Chủ"},
}
const _RANK_SORT_ORDER := {
	"tap_dich": 0,
	"ngoai_mon": 1,
	"noi_mon": 2,
	"chap_su": 3,
	"chan_truyen": 4,
	"khach_khanh": 5,
	"truong_lao": 6,
	"thai_thuong": 7,
	"retired_head": 8,
	"tong_chu": 9,
}
## Maps authored NPC cast titles (`chan_truyen`, `chap_su`, `thai_thuong`, `retired_head`, `khach_khanh`, `tap_dich`)
## onto the canonical 4-step player promotion ladder (`ngoai_mon -> noi_mon -> truong_lao -> tong_chu`).
const _CANONICAL_LADDER_RANK := {
	"tap_dich": "ngoai_mon",
	"ngoai_mon": "ngoai_mon",
	"noi_mon": "noi_mon",
	"chap_su": "noi_mon",
	"chan_truyen": "noi_mon",
	"khach_khanh": "truong_lao",
	"truong_lao": "truong_lao",
	"thai_thuong": "truong_lao",
	"retired_head": "truong_lao",
	"tong_chu": "tong_chu",
}

static var _disk_cfg_cache: Dictionary = {}

var _gd: GameData
var _db: WorldDB


static func _cfg_or_disk(gd: GameData) -> Dictionary:
	if gd != null and gd.registry != null and gd.registry.has_file("sects_members"):
		return gd.file("sects_members")
	if _disk_cfg_cache.is_empty() and FileAccess.file_exists(_SECTS_MEMBERS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_SECTS_MEMBERS_PATH))
		if parsed is Dictionary:
			_disk_cfg_cache = parsed as Dictionary
	return _disk_cfg_cache


static func _norm_lang(locale: String) -> String:
	return locale.strip_edges().to_lower().get_slice("_", 0).get_slice("-", 0)


static func _is_female_sex(leader_sex: String) -> bool:
	var s: String = leader_sex.strip_edges().to_lower()
	return s == "f" or s == "female"


## Returns `{"en": ..., "vi": ..., "suffix": ...}` for the institutional suffix of [param sect_name]
## (e.g. `"Lê Hoa Am"` -> Abbess / Am Chủ, `"Vân Khởi Quán"` -> Abbot / Quán Chủ). Falls back to Tông.
## When [param leader_sex] is female (`"F"` / `"female"`), prefers an optional `"en_f"` title variant.
static func leader_title_pair(gd: GameData, sect_name: String, leader_sex: String = "") -> Dictionary:
	var table: Dictionary = Dictionary(_cfg_or_disk(gd).get("leader_title_by_suffix", {}))
	var clean: String = sect_name.strip_edges()
	var matched_suffix: String = ""
	if clean != "":
		var parts: PackedStringArray = clean.split(" ", false)
		var last_tok: String = parts[parts.size() - 1] if not parts.is_empty() else ""
		if last_tok != "" and table.has(last_tok):
			matched_suffix = last_tok
		else:
			for raw_suf in table.keys():
				var suf: String = str(raw_suf)
				if suf != "" and clean.ends_with(suf) and suf.length() > matched_suffix.length():
					matched_suffix = suf
	var want_female: bool = _is_female_sex(leader_sex)
	if matched_suffix != "" and table.get(matched_suffix) is Dictionary:
		var hit: Dictionary = table[matched_suffix] as Dictionary
		var en_title: String = str(hit.get("en", "Sect Head"))
		if want_female:
			var en_f: String = str(hit.get("en_f", "")).strip_edges()
			if en_f != "":
				en_title = en_f
		return {
			"en": en_title,
			"vi": str(hit.get("vi", "Tông Chủ")),
			"suffix": matched_suffix,
		}
	var def_entry: Dictionary = Dictionary(table.get("Tông", {}))
	var def_en: String = str(def_entry.get("en", "Sect Head"))
	if want_female:
		var def_en_f: String = str(def_entry.get("en_f", "")).strip_edges()
		if def_en_f != "":
			def_en = def_en_f
	return {
		"en": def_en,
		"vi": str(def_entry.get("vi", "Tông Chủ")),
		"suffix": "Tông",
	}


## Resolves the suffix-derived leader title for [param sect_name] in [param locale] (`"en"`, `"vi"`, or bilingual when empty).
## Optional [param leader_sex] selects gendered EN variants (`"F"` / `"female"` -> `"en_f"` when present).
static func leader_title_for_sect(
	gd: GameData, sect_name: String, locale: String = "", leader_sex: String = ""
) -> String:
	var pair: Dictionary = leader_title_pair(gd, sect_name, leader_sex)
	var lang: String = _norm_lang(locale)
	if lang != "" and pair.has(lang):
		var localized: String = str(pair.get(lang, "")).strip_edges()
		if localized != "":
			return localized
	if lang == "":
		return "%s (%s)" % [str(pair.get("en", "Sect Head")), str(pair.get("vi", "Tông Chủ"))]
	return str(pair.get("en", "Sect Head"))


## Resolves a localized display title for [param rank] (using suffix-derived leader titles when [param rank] is `"tong_chu"`).
static func rank_title(
	gd: GameData, rank: String, sect_name: String = "", locale: String = "", leader_sex: String = ""
) -> String:
	if rank == "tong_chu" and sect_name.strip_edges() != "":
		return leader_title_for_sect(gd, sect_name, locale, leader_sex)
	var c: Dictionary = _cfg_or_disk(gd)
	var titles: Dictionary = Dictionary(c.get("rank_titles", {}))
	var lang: String = _norm_lang(locale)
	var entry_v: Variant = titles.get(rank, _FALLBACK_RANK_TITLES.get(rank, null))
	if entry_v is Dictionary:
		var entry: Dictionary = entry_v as Dictionary
		if lang != "" and entry.has(lang):
			var localized: String = str(entry.get(lang, "")).strip_edges()
			if localized != "":
				return localized
		if lang == "":
			var en_t: String = str(entry.get("en", "")).strip_edges()
			var vi_t: String = str(entry.get("vi", "")).strip_edges()
			if en_t != "" and vi_t != "":
				return "%s (%s)" % [en_t, vi_t]
			if en_t != "":
				return en_t
	return str(Dictionary(c.get("rank_names", {})).get(rank, _FALLBACK_RANK_NAMES.get(rank, rank)))


## Returns the display-authoritative rank key for [param person_rec] within optional [param sect_rec]:
## returns `"tong_chu"` for the sitting sect head, `""` for a living loose cultivator, otherwise
## preserves `authored_rank` (`chap_su`, `tap_dich`, `chan_truyen`, `khach_khanh`, `thai_thuong`,
## `retired_head`, ...) before falling back to normalized `sect_rank`.
static func effective_rank_key(person_rec: Dictionary, sect_rec: Dictionary = {}) -> String:
	if person_rec.is_empty():
		return ""
	if (
		person_rec.has("sect_id")
		and str(person_rec.get("sect_id", "")).strip_edges() == ""
		and bool(person_rec.get("alive", true))
	):
		return ""
	if not sect_rec.is_empty():
		var lid: String = str(sect_rec.get("leader_id", "")).strip_edges()
		var pid: String = str(person_rec.get("id", "")).strip_edges()
		if lid != "" and pid != "" and lid == pid:
			return "tong_chu"
	var authored: String = str(person_rec.get("authored_rank", "")).strip_edges()
	if authored != "":
		return authored
	return str(person_rec.get("sect_rank", "")).strip_edges()


## Returns the roster sort rank index (`-1`..`9`) for [param rank_key] across all authored and ladder ranks.
static func rank_sort_order(rank_key: String) -> int:
	return int(_RANK_SORT_ORDER.get(rank_key.strip_edges(), -1))


## Maps any authored cast rank (`chan_truyen`, `chap_su`, `thai_thuong`, `retired_head`, `khach_khanh`,
## `tap_dich`) to its canonical player-ladder rank (`ngoai_mon`, `noi_mon`, `truong_lao`, `tong_chu`).
static func canonical_ladder_rank(rank_key: String) -> String:
	var clean: String = rank_key.strip_edges()
	return str(_CANONICAL_LADDER_RANK.get(clean, clean))


## Resolves the localized display rank title for [param person_rec] in [param sect_rec], preserving
## authored cast titles (`chap_su`, `tap_dich`, `chan_truyen`, `khach_khanh`, `thai_thuong`, `retired_head`)
## and suffix-derived head titles for the sitting leader.
static func display_rank_for(
	gd: GameData, person_rec: Dictionary, sect_rec: Dictionary = {}, locale: String = ""
) -> String:
	var rk: String = effective_rank_key(person_rec, sect_rec)
	if rk == "":
		return ""
	var sname: String = str(sect_rec.get("name", "")).strip_edges()
	var sex_s: String = str(person_rec.get("gender", person_rec.get("sex", ""))).strip_edges()
	return rank_title(gd, rk, sname, locale, sex_s)


## Updates a `people` record on sect rank change, retirement, or transfer so stale pre-transition
## `authored_rank` titles never persist.
static func sync_rank_transition(
	person_rec: Dictionary, new_sect_id: String, new_sect_rank: String, new_authored_rank: String = ""
) -> void:
	if person_rec.is_empty():
		return
	person_rec["sect_id"] = new_sect_id
	person_rec["sect_rank"] = new_sect_rank
	if new_sect_id == "" or new_sect_rank == "":
		person_rec["authored_rank"] = ""
	else:
		person_rec["authored_rank"] = new_authored_rank.strip_edges()


## Resolves the archetype preset key for [param sect] (checking `archetype`, `doctrine`, then `sect_archetypes[key]`).
static func archetype_for_sect(gd: GameData, sect: Dictionary) -> String:
	if sect.is_empty():
		return ""
	var c: Dictionary = _cfg_or_disk(gd)
	var presets: Dictionary = Dictionary(c.get("archetype_dials", {}))
	if presets.is_empty():
		return ""
	for cand in [
		str(sect.get("archetype", "")),
		str(sect.get("doctrine", "")),
		str(Dictionary(c.get("sect_archetypes", {})).get(str(sect.get("key", "")), "")),
	]:
		if cand != "" and presets.has(cand):
			return cand
	return ""


## Returns a fresh starting-dials Dictionary for [param sect], merging its archetype preset onto `default_dials`.
static func starting_dials_for_sect(gd: GameData, sect: Dictionary) -> Dictionary:
	var c: Dictionary = _cfg_or_disk(gd)
	var out: Dictionary = Dictionary(c.get("default_dials", {})).duplicate()
	var arch: String = archetype_for_sect(gd, sect)
	if arch != "":
		var preset_v: Variant = Dictionary(c.get("archetype_dials", {})).get(arch, null)
		if preset_v is Dictionary:
			for k in (preset_v as Dictionary).keys():
				out[k] = int((preset_v as Dictionary)[k])
	return out


## Returns the authored `sects_teaching.json["cong_phap"]` entries for fixed sect [param sect_key].
static func taught_cong_phap(gd: GameData, sect_key: String) -> Array:
	if gd == null or sect_key == "" or gd.registry == null or not gd.registry.has_file("sects_teaching"):
		return []
	return Array(Dictionary(gd.file("sects_teaching").get("cong_phap", {})).get(sect_key, []))


func _init(gd: GameData, db: WorldDB) -> void:
	_gd = gd
	_db = db


## sects_members.json.
func config() -> Dictionary:
	return _gd.file("sects_members")


## The (sect, person) record, created at standing 0 and no contribution when absent.
func record(sect_id: String, person_id: String) -> Dictionary:
	var id: String = "%s:%s" % [sect_id, person_id]
	var rec: Dictionary = _db.get_record(TABLE, id)
	if rec.is_empty():
		rec = {"id": id, "sect": sect_id, "person": person_id, "standing": 0.0, "contribution": 0}
		_db.put(TABLE, rec)
	return rec


## The sect's standing with the person (F10; 0 when they have never met).
func standing(sect_id: String, person_id: String) -> float:
	var rec: Dictionary = _db.get_record(TABLE, "%s:%s" % [sect_id, person_id])
	return 0.0 if rec.is_empty() else float(rec.standing)


## The contribution the person holds with the sect.
func contribution(sect_id: String, person_id: String) -> int:
	var rec: Dictionary = _db.get_record(TABLE, "%s:%s" % [sect_id, person_id])
	return 0 if rec.is_empty() else int(rec.contribution)


## F10's e for event [param kind] (sects_members.json standing_events).
func event(kind: String) -> float:
	return float(config().standing_events.get(kind, 0.0))


## F10: moves the standing by [param e]: a gain is smoothed by (1 - St / 100) while St >= 0, a fall is taken in
## full; the result stays within -100..100. Returns the change made.
static func standing_step(st: float, e: float) -> float:
	var d: float = e * (1.0 - st / 100.0) if (e > 0.0 and st >= 0.0) else e
	return clampf(st + d, -100.0, 100.0) - st


## Applies F10 to the (sect, person) record. Allies and vassals of the sect would take [code]ally_share[/code] of a fall
## (rule 21); none exist until pacts and vassalage are built. Also tracks Enforcement Hall warning flag when
## standing falls below `enforcement.warning_standing`. Returns the change made.
func change_standing(sect_id: String, person_id: String, e: float) -> float:
	var rec: Dictionary = record(sect_id, person_id)
	var d: float = standing_step(float(rec.standing), e)
	var new_st: float = float(rec.standing) + d
	rec["standing"] = new_st
	var warn_line: float = float(enforcement_config().get("warning_standing", -25.0))
	if new_st < warn_line:
		rec["enforcement_warning"] = true
	elif bool(rec.get("enforcement_warning", false)) and new_st >= warn_line:
		rec["enforcement_warning"] = false
	return d


## Data-driven Enforcement Hall (Chấp Pháp Đường) thresholds and atonement costs from `sects_members.json`.
func enforcement_config() -> Dictionary:
	return _enforcement_cfg(_gd)


static func _enforcement_cfg(gd: GameData) -> Dictionary:
	var fallback := {
		"warning_standing": -25.0,
		"expulsion_standing": -50.0,
		"expulsion_standing_cap": -50.0,
		"atonement_cooldown_seasons": 8,
		"atonement_stone_cost_base": 500,
		"atonement_stone_realm_mult": [1.0, 2.0, 4.0, 8.0, 16.0],
		"atonement_standing_reset": -20.0,
	}
	var raw: Variant = _cfg_or_disk(gd).get("enforcement", null)
	if raw is Dictionary:
		var out: Dictionary = fallback.duplicate()
		for k in (raw as Dictionary).keys():
			out[k] = (raw as Dictionary)[k]
		return out
	return fallback


## Whether [param person_id] currently carries an active Enforcement Hall warning from [param sect_id].
func has_enforcement_warning(sect_id: String, person_id: String) -> bool:
	var rec: Dictionary = _db.get_record(TABLE, "%s:%s" % [sect_id, person_id])
	if rec.is_empty():
		return false
	if bool(rec.get("enforcement_warning", false)):
		return true
	return float(rec.get("standing", 0.0)) < float(enforcement_config().get("warning_standing", -25.0))


## Whether [param person_id] is currently formally expelled from [param sect_id] by the Enforcement Hall.
func is_expelled(sect_id: String, person_id: String) -> bool:
	var rec: Dictionary = _db.get_record(TABLE, "%s:%s" % [sect_id, person_id])
	return false if rec.is_empty() else bool(rec.get("expelled_from_sect", false))


## Evaluates Enforcement Hall discipline for member [param c]:
## - Standing `< warning_standing` (`-25`): records a formal `enforcement_warning`.
## - Standing `< expulsion_standing` (`-50`) OR `opts.witnessed_sect_murder == true`: calls [method expel_member].
## Returns `{status: "clear" | "warning" | "expelled", warning, expelled, standing, lines, ...}`.
func evaluate_enforcement(c: Character, opts: Dictionary = {}) -> Dictionary:
	if c == null or c.sect_id == "":
		return {"status": "clear", "warning": false, "expelled": false, "standing": 0.0, "lines": []}
	var sid: String = c.sect_id
	var ecfg: Dictionary = enforcement_config()
	var warn_line: float = float(ecfg.get("warning_standing", -25.0))
	var expel_line: float = float(ecfg.get("expulsion_standing", -50.0))
	var st: float = standing(sid, c.id)
	var murdered: bool = bool(opts.get("witnessed_sect_murder", false))
	if murdered or st < expel_line:
		var why: String = str(opts.get("reason", "witnessed_sect_murder" if murdered else "standing_breach"))
		var ex: Dictionary = expel_member(c, why, opts)
		ex["status"] = "expelled"
		ex["warning"] = false
		ex["expelled"] = bool(ex.get("ok", false))
		ex["standing"] = standing(sid, c.id)
		return ex
	var rec: Dictionary = record(sid, c.id)
	if st < warn_line:
		rec["enforcement_warning"] = true
		if opts.has("season_idx"):
			rec["enforcement_warning_season"] = int(opts.get("season_idx", 0))
		_db.put(TABLE, rec)
		var sect: Dictionary = _db.peek_record("sects", sid)
		var sname: String = str(sect.get("name", sid))
		return {
			"status": "warning",
			"warning": true,
			"expelled": false,
			"standing": st,
			"sect_id": sid,
			"enforcement_warning": true,
			"lines":
			[
				(
					"The Enforcement Hall of %s issues a formal warning (standing %.0f < %.0f). Further infractions risk expulsion."
					% [sname, st, warn_line]
				)
			],
		}
	if bool(rec.get("enforcement_warning", false)):
		rec["enforcement_warning"] = false
		_db.put(TABLE, rec)
	return {"status": "clear", "warning": false, "expelled": false, "standing": st, "lines": []}


## Formally expels [param c] from their sect via the Enforcement Hall: strips rank, contribution, and sect access,
## records `expelled_from_sect` with a data-driven atonement cooldown & cost path, and logs a chronicle event.
func expel_member(c: Character, reason: String = "standing_breach", opts: Dictionary = {}) -> Dictionary:
	if c == null:
		return {"ok": false, "reason": "no_character", "lines": ["No member specified."]}
	var sid: String = c.sect_id if c.sect_id != "" else str(opts.get("sect_id", ""))
	if sid == "":
		return {"ok": false, "reason": "not_in_sect", "lines": ["Not a member of any sect."]}
	var ecfg: Dictionary = enforcement_config()
	var sect: Dictionary = _db.get_record("sects", sid)
	var sname: String = str(sect.get("name", sid))
	var now_s_idx: int = int(opts.get("season_idx", -1))
	if now_s_idx < 0 and (opts.has("year") or opts.has("season")):
		now_s_idx = MapChange.abs_season(int(opts.get("year", 0)), int(opts.get("season", 0)), _gd)
	var was_leader: bool = not sect.is_empty() and str(sect.get("leader_id", "")) == c.id
	if not sect.is_empty():
		if sect.get("members") is Array:
			(sect.members as Array).erase(c.id)
		_db.put("sects", sect)
	c.sect_id = ""
	c.sect_rank = ""
	_sync_character_authored_rank(c, "")
	if _db != null and c.id != "":
		var prec: Dictionary = _db.get_record("people", c.id)
		if not prec.is_empty():
			sync_rank_transition(prec, "", "", "")
			_db.put("people", prec)
	if was_leader and not sect.is_empty():
		_vacate_leader_and_succeed(sect, c.id, now_s_idx)
	var rec: Dictionary = record(sid, c.id)
	var cap_st: float = float(ecfg.get("expulsion_standing_cap", -50.0))
	rec["standing"] = minf(float(rec.get("standing", 0.0)), cap_st)
	rec["contribution"] = 0
	rec["enforcement_warning"] = false
	rec["expelled_from_sect"] = true
	rec["expulsion_reason"] = reason
	var eff_exp_season: int = now_s_idx if now_s_idx >= 0 else 0
	var cd_seasons: int = maxi(1, int(ecfg.get("atonement_cooldown_seasons", 8)))
	rec["expulsion_season"] = eff_exp_season
	rec["atonement_unlock_season"] = eff_exp_season + cd_seasons
	_db.put(TABLE, rec)
	var stone_cost: int = _atonement_stone_cost(c, ecfg)
	var year: int = int(opts.get("year", 0))
	var season_i: int = int(opts.get("season", 0))
	if _db != null:
		_db.log_event(
			year,
			season_i,
			"sect_expulsion",
			"Chấp Pháp Đường của %s trục xuất %s khỏi tông môn (%s)." % [sname, c.name, reason],
			[c.id, sid],
			[],
			[],
			{
				"newsworthy": true,
				"category": "sects",
				"sect_id": sid,
				"reason": reason,
				"text_key": "history.sect_expulsion",
				"text_params": {"actor": c.name, "sect": sname, "reason": reason},
			}
		)
	return {
		"ok": true,
		"sect_id": sid,
		"sect_name": sname,
		"reason": reason,
		"expelled_from_sect": true,
		"standing": float(rec["standing"]),
		"atonement_unlock_season": int(rec["atonement_unlock_season"]),
		"atonement_cooldown_seasons": cd_seasons,
		"atonement_stone_cost": stone_cost,
		"lines":
		[
			(
				"The Enforcement Hall expels you from %s (%s). Your rank and contribution are stripped; atonement opens in %d seasons (%d Spirit Stones)."
				% [sname, reason, cd_seasons, stone_cost]
			)
		],
	}


static func _atonement_stone_cost(c: Character, ecfg: Dictionary) -> int:
	var base_cost: float = float(ecfg.get("atonement_stone_cost_base", 500))
	var mults: Array = Array(ecfg.get("atonement_stone_realm_mult", [1.0, 2.0, 4.0, 8.0, 16.0]))
	var r_idx: int = clampi(c.realm_index if c != null else 0, 0, maxi(0, mults.size() - 1))
	var mult: float = float(mults[r_idx]) if not mults.is_empty() else 1.0
	return maxi(1, int(roundf(base_cost * mult)))


## Read-only status of the Enforcement Hall atonement path for [param c] with [param sect_id] at [param season_idx].
func atonement_info(c: Character, sect_id: String, season_idx: int = 0) -> Dictionary:
	if c == null or sect_id == "":
		return {"expelled": false, "can_atone": false, "cooldown_left": 0, "stone_cost": 0}
	var rec: Dictionary = _db.get_record(TABLE, "%s:%s" % [sect_id, c.id])
	if rec.is_empty() or not bool(rec.get("expelled_from_sect", false)):
		return {"expelled": false, "can_atone": false, "cooldown_left": 0, "stone_cost": 0}
	var ecfg: Dictionary = enforcement_config()
	var unlock: int = int(rec.get("atonement_unlock_season", 0))
	var cd_left: int = maxi(0, unlock - season_idx)
	var cost: int = _atonement_stone_cost(c, ecfg)
	var sect_peek: Dictionary = _db.peek_record("sects", sect_id)
	var base_reset: float = float(ecfg.get("atonement_standing_reset", -20.0))
	var rejoin_floor: float = maxf(recruit_line(sect_peek), 0.0) if not sect_peek.is_empty() else 0.0
	return {
		"expelled": true,
		"can_atone": cd_left == 0 and c.linh_thach >= cost,
		"cooldown_left": cd_left,
		"unlock_season": unlock,
		"stone_cost": cost,
		"reason": str(rec.get("expulsion_reason", "")),
		"standing_reset": maxf(base_reset, rejoin_floor),
	}


## Executes Enforcement Hall atonement for an expelled cultivator [param c] with [param sect_id]:
## enforces cooldown, transfers Spirit Stones to the sect treasury via [MoneyLedger] (`|gap| == 0`),
## clears `expelled_from_sect`, and resets standing to `atonement_standing_reset`.
func atone_expulsion(
	c: Character, sect_id: String, season_idx: int = 0, year: int = 0, season_i: int = 0
) -> Dictionary:
	if c == null or sect_id == "":
		return {"ok": false, "reason": "invalid_args", "lines": ["No sect specified."]}
	var info: Dictionary = atonement_info(c, sect_id, season_idx)
	if not bool(info.get("expelled", false)):
		return {"ok": false, "reason": "not_expelled", "lines": ["You are not expelled from this sect."]}
	var cd_left: int = int(info.get("cooldown_left", 0))
	if cd_left > 0:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_left,
			"lines": ["Atonement is not yet open (%d seasons remaining)." % cd_left],
		}
	var cost: int = int(info.get("stone_cost", 500))
	if c.linh_thach < cost:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"need": cost,
			"have": c.linh_thach,
			"lines": ["Atonement requires %d Spirit Stones (have %d)." % [cost, c.linh_thach]],
		}
	var paid: int = MoneyLedger.player_pay(_db, c, "sect:%s" % sect_id, float(cost), "sect_atonement")
	if cost > 0 and paid <= 0:
		return {
			"ok": false,
			"reason": "payment_failed",
			"need": cost,
			"paid": paid,
			"lines": ["Atonement payment could not be completed (need %d Spirit Stones)." % cost],
		}
	var rec: Dictionary = record(sect_id, c.id)
	var sect: Dictionary = _db.peek_record("sects", sect_id)
	var rejoin_floor: float = maxf(recruit_line(sect), 0.0) if not sect.is_empty() else 0.0
	var reset_st: float = maxf(float(info.get("standing_reset", -20.0)), rejoin_floor)
	rec["expelled_from_sect"] = false
	rec["enforcement_warning"] = false
	rec["expulsion_reason"] = ""
	rec["standing"] = maxf(float(rec.get("standing", -50.0)), reset_st)
	_db.put(TABLE, rec)
	var sname: String = str(sect.get("name", sect_id))
	_db.log_event(
		year,
		season_i,
		"sect_atonement",
		"%s nộp phạt chuộc lỗi trước Chấp Pháp Đường của %s." % [c.name, sname],
		[c.id, sect_id],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sect_id,
			"text_key": "history.sect_atonement",
			"text_params": {"actor": c.name, "sect": sname},
		}
	)
	return {
		"ok": true,
		"sect_id": sect_id,
		"stone_cost": cost,
		"new_standing": float(rec["standing"]),
		"lines":
		[
			(
				"You paid %d Spirit Stones in atonement to %s. Your expulsion is lifted (standing %.0f)."
				% [cost, sname, float(rec["standing"])]
			)
		],
	}


## The sect's recruit line: 20 - 10 x its Recruitment dial (F11; falls back to archetype / default_dials.recruitment).
func recruit_line(sect: Dictionary) -> float:
	var c: Dictionary = config()
	var dials: Variant = sect.get("dials", {}) if not sect.is_empty() else {}
	var fallback_dials: Dictionary = starting_dials_for_sect(_gd, sect)
	var fallback_rec: float = float(fallback_dials.get("recruitment", c.default_dials.recruitment))
	var rec_dial: float = (
		float((dials as Dictionary).get("recruitment", fallback_rec))
		if dials is Dictionary
		else fallback_rec
	)
	return float(c.recruit_line_base) - float(c.recruit_line_per_dial) * rec_dial


## Whether the sect treats the person as hostile (standing at or below Quests' hostile_threshold).
func hostile(sect_id: String, person_id: String) -> bool:
	return standing(sect_id, person_id) <= float(config().hostile_threshold)


## Rule 20: whether [param c] may join [param sect] now: no sect yet, at the sect's seat, the realm floor, and standing at
## least the recruit line (and not hostile). Returns {ok, reasons}.
func can_join(c: Character, sect: Dictionary) -> Dictionary:
	var reasons: Array = []
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return {"ok": false, "reasons": ["there is no such sect"]}
	if c.sect_id != "":
		reasons.append("you already belong to a sect (leave it first)")
	if c.location_id != str(sect.hq_place_id):
		reasons.append("a sect recruits only at its seat")
	if c.realm_index < int(config().join_realm_floor):
		reasons.append("your realm is below the sect's floor")
	if is_expelled(str(sect.id), c.id):
		reasons.append("you were expelled by the Enforcement Hall (seek atonement first)")
	var st: float = standing(str(sect.id), c.id)
	if st < recruit_line(sect) or hostile(str(sect.id), c.id):
		reasons.append("the sect's standing with you is %.0f, below its recruit line %.0f" % [st, recruit_line(sect)])
	if not SectAdmission.admits_outer(_gd, sect, c.linh_can):
		reasons.append(SectAdmission.refusal_reason(_gd, sect, c.linh_can, "ngoai_mon"))
	return {"ok": reasons.is_empty(), "reasons": reasons}


func _sync_character_authored_rank(c: Character, new_authored_rank: String = "") -> void:
	if c == null:
		return
	var clean: String = new_authored_rank.strip_edges()
	if "authored_rank" in c:
		c.set("authored_rank", clean)
	if _db != null and c.id != "":
		var prec: Dictionary = _db.get_record("people", c.id)
		if not prec.is_empty():
			prec["authored_rank"] = clean


## Rule 20: [param c] joins [param sect] as an outer disciple (the join rank). The caller checks [method can_join].
func join(c: Character, sect: Dictionary) -> void:
	c.sect_id = str(sect.id)
	c.sect_rank = str(_gd.session().sect.join_rank)
	_sync_character_authored_rank(c, "")
	if not (sect.members as Array).has(c.id):
		sect.members.append(c.id)
	record(str(sect.id), c.id)


## Transfers [param c] to [param to_sect] (removing from any prior sect) and resets/updates `authored_rank`
## so no pre-transfer authored title leaks into the destination sect. If [param c] was the sitting
## `tong_chu` of the prior sect, vacates its head seat and settles an eligible successor.
func transfer_sect(
	c: Character,
	to_sect: Dictionary,
	new_rank: String = "",
	new_authored_rank: String = "",
	season_idx: int = -1
) -> void:
	if c == null or to_sect.is_empty():
		return
	var old_sid: String = c.sect_id
	var old_sect: Dictionary = {}
	var was_old_leader: bool = false
	if old_sid != "" and old_sid != str(to_sect.id) and _db != null:
		old_sect = _db.get_record("sects", old_sid)
		if not old_sect.is_empty():
			if old_sect.get("members") is Array:
				(old_sect.members as Array).erase(c.id)
			was_old_leader = str(old_sect.get("leader_id", "")) == c.id
			_db.put("sects", old_sect)
	c.sect_id = str(to_sect.id)
	var eff_new_rank: String = (
		new_rank.strip_edges() if new_rank.strip_edges() != "" else str(_gd.session().sect.join_rank)
	)
	c.sect_rank = eff_new_rank
	_sync_character_authored_rank(c, new_authored_rank)
	if _db != null and c.id != "":
		var prec: Dictionary = _db.get_record("people", c.id)
		if not prec.is_empty():
			sync_rank_transition(prec, c.sect_id, c.sect_rank, new_authored_rank)
			_db.put("people", prec)
	if was_old_leader and not old_sect.is_empty():
		_vacate_leader_and_succeed(old_sect, c.id, season_idx)
	if to_sect.get("members") is Array and not (to_sect.members as Array).has(c.id):
		(to_sect.members as Array).append(c.id)
	record(str(to_sect.id), c.id)


## Updates a `people` record's mechanical [param new_sect_rank] and clears/updates its `authored_rank`.
func set_member_rank(person_rec: Dictionary, new_sect_rank: String, new_authored_rank: String = "") -> void:
	if person_rec.is_empty():
		return
	sync_rank_transition(person_rec, str(person_rec.get("sect_id", "")), new_sect_rank, new_authored_rank)
	var pid: String = str(person_rec.get("id", ""))
	if _db != null and pid != "" and is_same(_db.table_view("people").get(pid, null), person_rec):
		_db.mark_s2_dirty(pid)


## Steps a sitting head down into emeritus status (`sect_rank = "truong_lao"`, `authored_rank = "retired_head"`).
## When [param sect_rec] is supplied and belongs to this database, also records a Rule 28 opt-in
## `pending_head_succession` opportunity if an eligible player Elder is in the sect.
func retire_head(person_rec: Dictionary, sect_rec: Dictionary = {}, season_idx: int = -1) -> void:
	if person_rec.is_empty():
		return
	var prev_id: String = str(person_rec.get("id", ""))
	sync_rank_transition(person_rec, str(person_rec.get("sect_id", "")), "truong_lao", "retired_head")
	if _db != null and prev_id != "" and is_same(_db.table_view("people").get(prev_id, null), person_rec):
		_db.mark_s2_dirty(prev_id)
	if not sect_rec.is_empty() and str(sect_rec.get("leader_id", "")) == prev_id:
		sect_rec["leader_id"] = ""
		if _db != null and _gd != null:
			var contender: Dictionary = head_contender_for(_db, _gd, sect_rec, prev_id)
			var contender_id: String = str(contender.get("id", ""))
			Inheritance.record_head_succession_opportunity(
				_gd, _db, sect_rec, prev_id, contender_id, "head_retired", season_idx
			)
			_db.put("sects", sect_rec)


## How rank [param rank] is shown (sects_members.json rank_names, or suffix-derived leader title when [param sect_name] is given).
func rank_name(rank: String, sect_name: String = "") -> String:
	if rank == "tong_chu" and sect_name.strip_edges() != "":
		return leader_title_for_sect(_gd, sect_name)
	return str(config().get("rank_names", {}).get(rank, _FALLBACK_RANK_NAMES.get(rank, rank)))


## Instance convenience wrapper around [method display_rank_for] for [param person_rec] and [param sect_rec].
func display_rank_name(person_rec: Dictionary, sect_rec: Dictionary = {}, locale: String = "") -> String:
	return display_rank_for(_gd, person_rec, sect_rec, locale)


## The rank after [param rank] on the ladder, or "" at the top.
## Authored NPC ranks (such as `chan_truyen` -> `noi_mon`) map to their canonical ladder tier first.
func next_rank(rank: String) -> String:
	var ladder: Array = _gd.world_gen().sects.rank_ladder
	var canon: String = canonical_ladder_rank(rank)
	var i: int = ladder.find(canon)
	return str(ladder[i + 1]) if i >= 0 and i + 1 < ladder.size() else ""


## F13 for [param c]'s next rank: {rank, gate (or {} when promotion cannot reach it), missing: [reasons]}.
func promotion_needs(c: Character) -> Dictionary:
	var nxt: String = next_rank(c.sect_rank)
	var gate: Dictionary = config().promotion.get(nxt, {})
	var missing: Array = []
	if c.sect_id == "":
		missing.append("you belong to no sect")
	elif nxt == "":
		missing.append("you hold the highest rank")
	elif gate.is_empty():
		missing.append(
			(
				"the %s seat is not reached by promotion: it opens on the head's death or retreat, or by a trial"
				% rank_name(nxt)
			)
		)
	else:
		if c.realm_index < int(gate.realm):
			missing.append("realm %s needed" % _gd.realm(int(gate.realm)).name)
		var have: int = contribution(c.sect_id, c.id)
		if have < int(gate.contribution):
			missing.append("contribution %d of %d" % [have, int(gate.contribution)])
		var st: float = standing(c.sect_id, c.id)
		if st < float(gate.standing):
			missing.append("standing %.0f of %.0f" % [st, float(gate.standing)])
		if nxt in ["noi_mon", "truong_lao"]:
			var sect: Dictionary = _db.get_record("sects", c.sect_id)
			if not sect.is_empty() and not SectAdmission.admits_core(_gd, sect, c.linh_can):
				missing.append(SectAdmission.refusal_reason(_gd, sect, c.linh_can, nxt))
	return {"rank": nxt, "gate": gate, "missing": missing}


## F13: promotes [param c] one rank when it meets the gate, spending the contribution. Returns {ok, lines}.
func promote(c: Character) -> Dictionary:
	var need: Dictionary = promotion_needs(c)
	if not (need.missing as Array).is_empty():
		return {"ok": false, "lines": ["No promotion yet: %s." % "; ".join(need.missing)]}
	var rec: Dictionary = record(c.sect_id, c.id)
	rec["contribution"] = int(rec.contribution) - int(need.gate.contribution)
	c.sect_rank = str(need.rank)
	_sync_character_authored_rank(c, "")
	return {
		"ok": true,
		"lines":
		[
			(
				"Promoted to %s (%d contribution spent, %d left)."
				% [rank_name(str(need.rank)), int(need.gate.contribution), int(rec.contribution)]
			)
		]
	}


## Rule 22: [param c] leaves its sect on good terms, or deserts ([param desert]): F10's desertion fall, then standing
## set to at most the ceiling (hostile at the threshold). If [param c] was the sitting `tong_chu`, vacates the
## leader seat and appoints an eligible successor (or opens vacancy). Returns {ok, lines}.
func leave(c: Character, desert: bool, season_idx: int = -1) -> Dictionary:
	if c.sect_id == "":
		return {"ok": false, "lines": ["You belong to no sect."]}
	var old_sid: String = c.sect_id
	var sect: Dictionary = _db.get_record("sects", old_sid)
	var sname: String = str(sect.get("name", old_sid))
	var was_leader: bool = not sect.is_empty() and str(sect.get("leader_id", "")) == c.id
	var lines: Array = []
	if desert:
		var d: Dictionary = config().desertion
		change_standing(old_sid, c.id, float(d.fall))
		var rec: Dictionary = record(old_sid, c.id)
		rec["standing"] = minf(float(rec.standing), float(d.ceiling))
		lines.append(
			(
				"You desert %s. Its standing with you falls to %.0f: it now treats you as hostile."
				% [sname, float(rec.standing)]
			)
		)
	else:
		lines.append("You leave %s on good terms." % sname)
	if not sect.is_empty():
		if sect.get("members") is Array:
			(sect.members as Array).erase(c.id)
		_db.put("sects", sect)
	c.sect_id = ""
	c.sect_rank = ""
	_sync_character_authored_rank(c, "")
	if _db != null and c.id != "":
		var prec: Dictionary = _db.get_record("people", c.id)
		if not prec.is_empty():
			sync_rank_transition(prec, "", "", "")
			_db.put("people", prec)
	if was_leader and not sect.is_empty():
		_vacate_leader_and_succeed(sect, c.id, season_idx)
	return {"ok": true, "lines": lines}


func _vacate_leader_and_succeed(sect: Dictionary, departing_id: String, season_idx: int = -1) -> String:
	if _db == null or sect.is_empty() or departing_id == "":
		return ""
	var sid: String = str(sect.get("id", ""))
	if sid == "" or str(sect.get("leader_id", "")) != departing_id:
		return ""
	var dep_rec: Dictionary = _db.peek_record("people", departing_id)
	var stub: Dictionary = dep_rec.duplicate(false) if not dep_rec.is_empty() else {"id": departing_id}
	stub["id"] = departing_id
	stub["sect_id"] = sid
	if str(stub.get("sect_rank", "")) == "":
		stub["sect_rank"] = "tong_chu"
	var heir: String = Inheritance.settle_sect_leader(_gd, _db, stub, null, null, season_idx)
	var live_s: Dictionary = _db.get_record("sects", sid)
	if heir == "":
		if not live_s.is_empty():
			live_s["leader_id"] = ""
			_db.put("sects", live_s)
		sect["leader_id"] = ""
	else:
		if not live_s.is_empty() and not is_same(live_s, sect):
			sect["leader_id"] = str(live_s.get("leader_id", heir))
	return heir


## Rule 25, F10, F12: what a mission for [param c]'s own sect adds to its linh thạch [param cash]: contribution
## (c_share x cash, the cash cap above Kết Đan waiting on sect treasuries) and the mission's standing gain.
## Returns {contribution, standing}.
func mission_reward(c: Character, cash: int) -> Dictionary:
	if c == null or c.sect_id.is_empty():
		return {"contribution": 0, "standing": 0.0}
	var gain: int = int(roundf(float(config().contribution_per_cash) * float(cash)))
	var rec: Dictionary = record(c.sect_id, c.id)
	rec["contribution"] = int(rec.contribution) + gain
	return {"contribution": gain, "standing": change_standing(c.sect_id, c.id, event("mission"))}


# --- Rule 28 Opt-In Head Succession Trial (`tong_chu`) --------------------------------------------


## Returns the data-driven Rule 28 succession config from `sects_members.json["succession"]`.
static func succession_config(gd: GameData) -> Dictionary:
	return Inheritance.succession_config(gd)


## Finds the top living NPC Elder contender (or sitting head) for [param sect]'s head seat,
## excluding [param exclude_id] (typically the player or a retiring/dead head). Returns `{}` when uncontested.
static func head_contender_for(
	db: WorldDB, gd: GameData, sect: Dictionary, exclude_id: String = ""
) -> Dictionary:
	if db == null or sect.is_empty():
		return {}
	var sid: String = str(sect.get("id", ""))
	if sid == "":
		return {}
	var opp_v: Variant = sect.get("pending_head_succession", null)
	if opp_v is Dictionary and str((opp_v as Dictionary).get("status", "")) == "open":
		var opp_cid: String = str((opp_v as Dictionary).get("contender_id", ""))
		if opp_cid != "" and opp_cid != exclude_id:
			var crec: Dictionary = db.peek_record("people", opp_cid)
			if (
				not crec.is_empty()
				and bool(crec.get("alive", false))
				and not bool(crec.get("is_player", false))
				and str(crec.get("sect_id", "")) == sid
			):
				return crec
	var lid: String = str(sect.get("leader_id", ""))
	if lid != "" and lid != exclude_id:
		var lrec: Dictionary = db.peek_record("people", lid)
		if (
			not lrec.is_empty()
			and bool(lrec.get("alive", false))
			and not bool(lrec.get("is_player", false))
			and str(lrec.get("sect_id", "")) == sid
		):
			return lrec
	var best_elder: Dictionary = {}
	var best_any: Dictionary = {}
	for raw_mid in Array(sect.get("members", [])):
		var mid: String = str(raw_mid)
		if mid == "" or mid == exclude_id:
			continue
		var prec: Dictionary = db.peek_record("people", mid)
		if (
			prec.is_empty()
			or not bool(prec.get("alive", false))
			or bool(prec.get("is_player", false))
			or bool(prec.get("is_beast", false))
			or str(prec.get("sect_id", "")) != sid
		):
			continue
		var canon: String = canonical_ladder_rank(str(prec.get("sect_rank", "")))
		if canon == "truong_lao" or canon == "tong_chu":
			if best_elder.is_empty() or _person_stronger(prec, best_elder):
				best_elder = prec
		if best_any.is_empty() or _person_stronger(prec, best_any):
			best_any = prec
	return best_elder if not best_elder.is_empty() else best_any


static func _person_stronger(a: Dictionary, b: Dictionary) -> bool:
	var ra: int = int(a.get("realm_index", 0))
	var rb: int = int(b.get("realm_index", 0))
	if ra != rb:
		return ra > rb
	var sa: int = int(a.get("stage", 0))
	var sb: int = int(b.get("stage", 0))
	if sa != sb:
		return sa > sb
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _head_trial_season_idx(gd: GameData, opts: Dictionary, fallback: int = -1) -> int:
	if opts.has("season_idx"):
		return int(opts.get("season_idx", fallback))
	if opts.has("year") or opts.has("season"):
		var y: int = int(opts.get("year", 0))
		var s: int = int(opts.get("season", 0))
		return MapChange.abs_season(y, s, gd) if gd != null else (y * 4 + s)
	return fallback


## Rule 28: Checks whether [param c] is eligible to enter the opt-in `tong_chu` Head Succession Trial
## for [param sect]. Optional [param db] enables standing, contribution, hostility, cooldown, and top NPC
## contender lookup. Pass [param season_idx] (`>= 0`) to enforce `pending_head_succession.expires_season`
## and `head_trial_cd_until`. Pass `opts.allow_challenge_incumbent = true` to challenge a living incumbent
## outside an open succession window.
## Returns `{ok, reasons, open_succession, contender_id, contender_name, contender_realm, min_realm, min_standing, contribution_cost}`.
static func can_challenge_for_head(
	c: Character,
	sect: Dictionary,
	gd: GameData,
	db: WorldDB = null,
	season_idx: int = -1,
	opts: Dictionary = {}
) -> Dictionary:
	var scfg: Dictionary = succession_config(gd)
	var min_rank: String = str(scfg.get("min_rank", "truong_lao"))
	var min_realm: int = (
		int(scfg.get("min_realm_great", 3))
		if str(sect.get("kind", "")) == "great"
		else int(scfg.get("min_realm_minor", 2))
	)
	var min_standing: float = float(scfg.get("min_standing", 60.0))
	var min_contrib: int = int(scfg.get("min_contribution", scfg.get("trial_contribution_cost", 1500)))
	var trial_cost: int = int(scfg.get("trial_contribution_cost", min_contrib))
	var reasons: Array = []
	if c == null or sect.is_empty() or str(sect.get("status", "active")) != "active":
		return {
			"ok": false,
			"reasons": ["sect is unavailable"],
			"open_succession": false,
			"contender_id": "",
			"contender_name": "",
			"contender_realm": -1,
			"min_realm": min_realm,
			"min_standing": min_standing,
			"contribution_cost": trial_cost,
		}
	var sid: String = str(sect.get("id", ""))
	if c.sect_id != sid:
		reasons.append("you must belong to this sect")
	var canon_rank: String = canonical_ladder_rank(c.sect_rank)
	if canon_rank == "tong_chu":
		reasons.append("you already hold the Sect Head seat")
	elif canon_rank != min_rank:
		reasons.append("must hold %s rank" % rank_title(gd, min_rank, str(sect.get("name", ""))))
	if c.realm_index < min_realm:
		var rname: String = (
			str(gd.realm(min_realm).get("name", "realm %d" % min_realm))
			if gd != null
			else "realm %d" % min_realm
		)
		reasons.append("realm %s needed" % rname)
	if gd != null and not SectAdmission.admits_head(gd, sect, c.linh_can):
		reasons.append(SectAdmission.refusal_reason(gd, sect, c.linh_can, "tong_chu"))
	var opp_v: Variant = sect.get("pending_head_succession", null)
	var opp_expired: bool = false
	var open_opp: bool = false
	if opp_v is Dictionary:
		var opp_d: Dictionary = opp_v as Dictionary
		var status_open: bool = str(opp_d.get("status", "")) == "open"
		var pid_match: bool = (
			str(opp_d.get("player_id", "")) == ""
			or str(opp_d.get("player_id", "")) == c.id
		)
		if status_open and pid_match:
			var exp_s: int = int(opp_d.get("expires_season", -1))
			if season_idx >= 0 and exp_s >= 0 and season_idx > exp_s:
				opp_expired = true
			else:
				open_opp = true
	var lid: String = str(sect.get("leader_id", ""))
	var has_living_head: bool = false
	if lid != "" and lid != c.id:
		if db != null:
			var lrec: Dictionary = db.peek_record("people", lid)
			has_living_head = (
				not lrec.is_empty()
				and bool(lrec.get("alive", false))
				and str(lrec.get("sect_id", "")) == sid
			)
		else:
			has_living_head = true
	var allow_incumbent: bool = bool(opts.get("allow_challenge_incumbent", false))
	if opp_expired and not allow_incumbent:
		reasons.append("head succession opportunity has expired")
	elif has_living_head and not open_opp and not allow_incumbent:
		reasons.append("no open head succession (requires open succession or incumbent challenge)")
	var contender: Dictionary = {}
	if db != null:
		var st_rec: Dictionary = db.peek_record(TABLE, "%s:%s" % [sid, c.id])
		var st_val: float = float(st_rec.get("standing", 0.0))
		var have_cp: int = int(st_rec.get("contribution", 0))
		var hostile_thr: float = float(_cfg_or_disk(gd).get("hostile_threshold", -30.0))
		if bool(st_rec.get("expelled_from_sect", false)) or st_val <= hostile_thr:
			reasons.append("sect treats you as hostile or expelled")
		var cd_until: int = int(st_rec.get("head_trial_cd_until", -1))
		if season_idx >= 0 and cd_until > season_idx:
			reasons.append("head succession trial on cooldown (%d seasons left)" % (cd_until - season_idx))
		if st_val < min_standing:
			reasons.append("standing %.0f of %.0f" % [st_val, min_standing])
		if have_cp < min_contrib:
			reasons.append("contribution %d of %d" % [have_cp, min_contrib])
		contender = head_contender_for(db, gd, sect, c.id)
	return {
		"ok": reasons.is_empty(),
		"reasons": reasons,
		"open_succession": open_opp,
		"contender_id": str(contender.get("id", "")),
		"contender_name": str(contender.get("name", "")),
		"contender_realm": int(contender.get("realm_index", -1)) if not contender.is_empty() else -1,
		"min_realm": min_realm,
		"min_standing": min_standing,
		"contribution_cost": trial_cost,
	}


## Rule 28: Promotes [param c] to `tong_chu` (Sect Head) of [param sect] in [param db], stepping down any
## living previous head to `retired_head`, clearing `pending_head_succession`, spending trial contribution,
## and logging a `newsworthy` chronicle event. Unlocks `tong_chu` gates in `sects_teaching.json` and `SectPolitics`.
## Requires an open non-expired `pending_head_succession` (or vacant seat) unless `opts.allow_challenge_incumbent`
## or `opts.force` is explicitly set.
static func promote_to_head(
	c: Character, sect: Dictionary, db: WorldDB, gd: GameData = null, opts: Dictionary = {}
) -> Dictionary:
	if c == null or sect.is_empty() or db == null:
		return {"ok": false, "reason": "invalid_args", "lines": ["Cannot promote to Sect Head: missing arguments."]}
	var sid: String = str(sect.get("id", ""))
	if sid == "" or c.sect_id != sid:
		return {"ok": false, "reason": "not_in_sect", "lines": ["You must belong to this sect to claim its head seat."]}
	var eff_season: int = _head_trial_season_idx(gd, opts, -1)
	var check: Dictionary = can_challenge_for_head(c, sect, gd, db, eff_season, opts)
	if not bool(opts.get("force", false)) and not bool(check.get("ok", false)):
		return {
			"ok": false,
			"reason": "ineligible",
			"reasons": Array(check.get("reasons", [])),
			"lines": ["Cannot ascend to Sect Head: %s." % "; ".join(Array(check.get("reasons", [])))],
		}
	var cost: int = 0 if bool(opts.get("skip_cost", false)) else int(check.get("contribution_cost", 1500))
	var st_id: String = "%s:%s" % [sid, c.id]
	var mrec: Dictionary = db.get_record(TABLE, st_id)
	if mrec.is_empty():
		mrec = {"id": st_id, "sect": sid, "person": c.id, "standing": 0.0, "contribution": 0}
	if cost > 0:
		mrec["contribution"] = maxi(0, int(mrec.get("contribution", 0)) - cost)
		db.put(TABLE, mrec)
	var live_sect: Dictionary = db.get_record("sects", sid)
	if live_sect.is_empty():
		live_sect = sect
	var old_lid: String = str(live_sect.get("leader_id", ""))
	var eff_y_led: int = int(opts.get("year", 1200))
	var eff_sn_led: int = int(opts.get("season", 0))
	if not opts.has("year") and eff_season >= 0:
		@warning_ignore("integer_division")
		eff_y_led = int(eff_season / 4)
		eff_sn_led = posmod(eff_season, 4)
	if old_lid != "" and old_lid != c.id:
		var old_rec: Dictionary = db.get_record("people", old_lid)
		if not old_rec.is_empty() and bool(old_rec.get("alive", false)) and str(old_rec.get("sect_id", "")) == sid:
			sync_rank_transition(old_rec, sid, "truong_lao", "retired_head")
			NpcMemories.append_life_ledger_on_record(old_rec, {
				"y": eff_y_led,
				"sn": eff_sn_led,
				"kind": "sect_elder",
				"other_id": c.id,
				"other_name": c.name,
				"place_id": str(old_rec.get("location_id", "")),
				"sect_id": sid,
				"item_name": "",
				"detail": "retired_head",
				"ev_id": "retire_head:%s:%d:%d" % [old_lid, eff_y_led, eff_sn_led],
			})
			db.put("people", old_rec)
	c.sect_rank = "tong_chu"
	if "authored_rank" in c:
		c.set("authored_rank", "")
	var prec: Dictionary = db.get_record("people", c.id)
	if not prec.is_empty():
		sync_rank_transition(prec, sid, "tong_chu", "")
		NpcMemories.append_life_ledger_on_record(prec, {
			"y": eff_y_led,
			"sn": eff_sn_led,
			"kind": "sect_elder",
			"other_id": old_lid if old_lid != c.id else "",
			"other_name": "",
			"place_id": str(prec.get("location_id", "")),
			"sect_id": sid,
			"item_name": "",
			"detail": "succeeded:tong_chu",
			"ev_id": "tong_chu:%s:%d:%d" % [c.id, eff_y_led, eff_sn_led],
		})
		db.put("people", prec)
	live_sect["leader_id"] = c.id
	if live_sect.get("members") is Array and not (live_sect.members as Array).has(c.id):
		(live_sect.members as Array).append(c.id)
	live_sect.erase("pending_head_succession")
	live_sect["last_head_succession"] = {
		"winner_id": c.id,
		"previous_leader_id": old_lid,
		"contender_id": str(check.get("contender_id", "")),
		"method": str(opts.get("method", "succession_trial")),
	}
	db.put("sects", live_sect)
	if not is_same(live_sect, sect):
		sect["leader_id"] = c.id
		sect.erase("pending_head_succession")
	var sname: String = str(live_sect.get("name", sid))
	var head_title: String = rank_title(gd, "tong_chu", sname)
	var year: int = int(opts.get("year", 0))
	var season_i: int = int(opts.get("season", 0))
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_head_ascended",
		"%s vượt qua khảo nghiệm kế vị, trở thành %s của %s." % [c.name, head_title, sname],
		[c.id, sid],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"previous_leader_id": old_lid,
			"text_key": "history.sect_head_ascended",
			"text_params": {"actor": c.name, "title": head_title, "sect": sname},
		}
	)
	return {
		"ok": true,
		"sect_id": sid,
		"sect_name": sname,
		"new_rank": "tong_chu",
		"title": head_title,
		"previous_leader_id": old_lid,
		"contender_id": str(check.get("contender_id", "")),
		"contribution_spent": cost,
		"event_id": ev_id,
		"lines":
		[
			(
				"You prevailed in the Rule 28 Succession Trial and ascended as %s of %s (-%d contribution)."
				% [head_title, sname, cost]
			)
		],
	}


## Resolves the outcome of a Rule 28 Succession Trial bout ([param won] == true promotes player via
## [method promote_to_head]; false clears the pending opportunity, deducts 50% trial contribution,
## applies -10 standing, and records a 6-season challenge cooldown `head_trial_cd_until`).
static func resolve_head_trial(
	c: Character, sect: Dictionary, db: WorldDB, gd: GameData, won: bool, opts: Dictionary = {}
) -> Dictionary:
	if won:
		var res: Dictionary = promote_to_head(c, sect, db, gd, opts)
		res["won"] = true
		res["promoted"] = bool(res.get("ok", false))
		return res
	if c == null or sect.is_empty() or db == null:
		return {"ok": false, "won": false, "promoted": false, "lines": ["Trial could not be resolved."]}
	var sid: String = str(sect.get("id", ""))
	var live_sect: Dictionary = db.get_record("sects", sid)
	if live_sect.is_empty():
		live_sect = sect
	var contender: Dictionary = head_contender_for(db, gd, live_sect, c.id)
	var scfg: Dictionary = succession_config(gd)
	var trial_cost: int = int(scfg.get("trial_contribution_cost", scfg.get("min_contribution", 1500)))
	var fail_share: float = clampf(float(scfg.get("fail_contribution_share", 0.5)), 0.0, 1.0)
	var fail_contrib_cost: int = 0 if bool(opts.get("skip_cost", false)) else int(roundi(float(trial_cost) * fail_share))
	var fail_st_pen: float = float(scfg.get("fail_standing_penalty", -10.0))
	var fail_cd_seasons: int = maxi(1, int(scfg.get("fail_cooldown_seasons", 6)))
	var eff_season: int = _head_trial_season_idx(gd, opts, 0)
	var cd_until: int = eff_season + fail_cd_seasons
	var st_delta: float = 0.0
	var contrib_spent: int = 0
	if sid != "":
		var sm := SectMembers.new(gd, db)
		st_delta = sm.change_standing(sid, c.id, fail_st_pen)
		var mrec: Dictionary = sm.record(sid, c.id)
		var before_cp: int = int(mrec.get("contribution", 0))
		var after_cp: int = maxi(0, before_cp - fail_contrib_cost)
		contrib_spent = before_cp - after_cp
		mrec["contribution"] = after_cp
		mrec["head_trial_cd_until"] = cd_until
		db.put(TABLE, mrec)
	live_sect.erase("pending_head_succession")
	db.put("sects", live_sect)
	if not is_same(live_sect, sect):
		sect.erase("pending_head_succession")
	var cname: String = str(contender.get("name", "the rival Elder"))
	return {
		"ok": true,
		"won": false,
		"promoted": false,
		"contender_id": str(contender.get("id", "")),
		"contribution_lost": contrib_spent,
		"standing_delta": st_delta,
		"head_trial_cd_until": cd_until,
		"cooldown_seasons": fail_cd_seasons,
		"lines":
		[
			(
				"You fell short in the Succession Trial against %s (-%d contribution, %.0f standing; %d-season challenge cooldown)."
				% [cname, contrib_spent, st_delta, fail_cd_seasons]
			)
		],
	}


# --- Scripture Pavilion (`Tàng Kinh Các`) Catalog -------------------------------------------------


static func _pavilion_cfg(gd: GameData) -> Dictionary:
	var fallback := {
		"standing_by_rank": {"ngoai_mon": 0.0, "noi_mon": 15.0, "truong_lao": 40.0, "tong_chu": 60.0},
		"contrib_by_tier": [80, 220, 600, 1500, 3500],
		"value_to_contrib_ratio": 0.4,
	}
	var raw: Variant = _cfg_or_disk(gd).get("pavilion", null)
	if raw is Dictionary:
		var out: Dictionary = fallback.duplicate(true)
		for k in (raw as Dictionary).keys():
			out[k] = (raw as Dictionary)[k]
		return out
	return fallback


static func _character_knows_tech(c: Character, tech_id: String) -> bool:
	if c == null or tech_id == "":
		return false
	if c.techniques.has(tech_id):
		return true
	for raw_v in c.techniques.values():
		if raw_v is Dictionary:
			var def_d: Dictionary = Dictionary((raw_v as Dictionary).get("def", {}))
			if str(def_d.get("id", def_d.get("tech_id", ""))) == tech_id:
				return true
	return false


## Scripture Pavilion (`Tàng Kinh Các`) catalog for [param c] in [param sect]:
## calls `ItemFactory.sect_cong_phap_manuals` for the sect's authored Công Pháp lineage and annotates each
## manual with required rank, standing gate, contribution cost, eligibility, and `already_known` state.
## Pass optional [param db] to evaluate live standing, contribution affordability, and hostility/expulsion.
static func pavilion_manuals_for(
	c: Character, sect: Dictionary, gd: GameData, db: WorldDB = null
) -> Array:
	var out: Array = []
	if gd == null or sect.is_empty():
		return out
	var sid: String = str(sect.get("id", ""))
	var skey: String = str(sect.get("key", ""))
	if skey == "":
		skey = sid
	if skey == "":
		return out
	var factory := ItemFactory.new(gd)
	var manuals: Array = factory.sect_cong_phap_manuals(skey, "tong_chu")
	if manuals.is_empty():
		return out
	var teach_by_id: Dictionary = {}
	for raw_e in taught_cong_phap(gd, skey):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			teach_by_id[str(ed.get("id", ""))] = ed
	var pcfg: Dictionary = _pavilion_cfg(gd)
	var st_by_rank: Dictionary = Dictionary(pcfg.get("standing_by_rank", {}))
	var cp_by_tier: Array = Array(pcfg.get("contrib_by_tier", [80, 220, 600, 1500, 3500]))
	var val_ratio: float = float(pcfg.get("value_to_contrib_ratio", 0.4))
	var sname: String = str(sect.get("name", skey))
	var same_sect: bool = c != null and sid != "" and c.sect_id == sid
	var player_rank: String = canonical_ladder_rank(c.sect_rank) if (c != null and same_sect) else ""
	var have_st: float = 0.0
	var have_cp: int = 0
	var is_blocked_standing: bool = false
	var standing_checked: bool = false
	if db != null and c != null and sid != "":
		standing_checked = true
		var st_rec: Dictionary = db.peek_record(TABLE, "%s:%s" % [sid, c.id])
		have_st = float(st_rec.get("standing", 0.0))
		have_cp = int(st_rec.get("contribution", 0))
		var hostile_thr: float = float(_cfg_or_disk(gd).get("hostile_threshold", -30.0))
		is_blocked_standing = bool(st_rec.get("expelled_from_sect", false)) or have_st <= hostile_thr
	for raw_m in manuals:
		if not (raw_m is Dictionary):
			continue
		var manual: Dictionary = raw_m as Dictionary
		var tech_id: String = str(manual.get("tech_id", ""))
		var ed: Dictionary = Dictionary(teach_by_id.get(tech_id, {}))
		var req_rank: String = str(ed.get("rank", "ngoai_mon"))
		var req_standing: float = float(ed.get("standing", st_by_rank.get(req_rank, 0.0)))
		var tier: int = int(manual.get("tier", 0))
		var tier_floor: int = (
			int(cp_by_tier[clampi(tier, 0, cp_by_tier.size() - 1)]) if not cp_by_tier.is_empty() else 100
		)
		var contrib_cost: int = (
			int(ed["contribution"])
			if ed.has("contribution")
			else maxi(tier_floor, int(roundf(float(manual.get("value", 0)) * val_ratio)))
		)
		var rank_ok: bool = same_sect and Diagrams.rank_reaches(player_rank, req_rank)
		var standing_ok: bool = (not standing_checked) or (not is_blocked_standing and have_st >= req_standing)
		var affordable: bool = (not standing_checked) or (have_cp >= contrib_cost)
		var already_known: bool = _character_knows_tech(c, tech_id)
		var reasons: Array = []
		if not same_sect:
			reasons.append("must be a member of %s" % sname)
		if not rank_ok:
			reasons.append("requires %s rank" % rank_title(gd, req_rank, sname))
		if standing_checked and is_blocked_standing:
			reasons.append("sect treats you as hostile or expelled")
		elif standing_checked and have_st < req_standing:
			reasons.append("standing %.0f of %.0f" % [have_st, req_standing])
		if standing_checked and have_cp < contrib_cost:
			reasons.append("contribution %d of %d" % [have_cp, contrib_cost])
		if already_known:
			reasons.append("already learned")
		out.append(
			{
				"tech_id": tech_id,
				"name": str(manual.get("name", tech_id)),
				"tier": tier,
				"tier_name": str(manual.get("tier_name", "")),
				"tech_kind": str(manual.get("tech_kind", "")),
				"elements": Array(manual.get("names", [])).duplicate(),
				"required_rank": req_rank,
				"required_rank_name": rank_title(gd, req_rank, sname),
				"required_standing": req_standing,
				"contribution_cost": contrib_cost,
				"stone_cost": 0,
				"rank_ok": rank_ok,
				"standing_ok": standing_ok,
				"affordable": affordable,
				"standing_checked": standing_checked,
				"already_known": already_known,
				"eligible": same_sect and rank_ok and standing_ok and not already_known,
				"can_acquire": same_sect and rank_ok and standing_ok and affordable and not already_known,
				"reasons": reasons,
				"manual": manual,
			}
		)
	return out


## Returns true if [param c] is the Sovereign Head (`tong_chu`) of their active sect.
func is_sect_head(c: Character) -> bool:
	if c == null or c.sect_id == "" or _db == null:
		return false
	var srec: Dictionary = _db.peek_record("sects", c.sect_id)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return false
	return canonical_ladder_rank(c.sect_rank) == "tong_chu" or str(srec.get("leader_id", "")) == c.id


## Delegates to [method SectPolitics.pin_sovereign_priority] for Wave 2 UI/session convenience.
func pin_sovereign_priority(
	c: Character, pin_kind: String, target_id: String, year: int = 0, season_i: int = 0
) -> Dictionary:
	return SectPolitics.pin_sovereign_priority(_gd, _db, c, pin_kind, target_id, year, season_i)


## Delegates to [method SectPolitics.sovereign_treasury_copay_quote] for Wave 2 UI/session convenience.
func sovereign_treasury_copay_quote(c: Character, total_stone_cost: int, now_abs: int) -> Dictionary:
	return SectPolitics.sovereign_treasury_copay_quote(_gd, _db, c, total_stone_cost, now_abs)


## Delegates to [method SectPolitics.thien_xu_petition_readiness] for Wave 2 UI/session convenience.
func thien_xu_petition_readiness(target_sect_id: String) -> Dictionary:
	return SectPolitics.thien_xu_petition_readiness(_gd, _db, target_sect_id)
