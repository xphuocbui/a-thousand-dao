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
## (rule 21); none exist until pacts and vassalage are built. Returns the change made.
func change_standing(sect_id: String, person_id: String, e: float) -> float:
	var rec: Dictionary = record(sect_id, person_id)
	var d: float = standing_step(float(rec.standing), e)
	rec["standing"] = float(rec.standing) + d
	return d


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
## so no pre-transfer authored title leaks into the destination sect.
func transfer_sect(c: Character, to_sect: Dictionary, new_rank: String = "", new_authored_rank: String = "") -> void:
	if c == null or to_sect.is_empty():
		return
	var old_sid: String = c.sect_id
	if old_sid != "" and old_sid != str(to_sect.id) and _db != null:
		var old_sect: Dictionary = _db.get_record("sects", old_sid)
		if not old_sect.is_empty() and old_sect.get("members") is Array:
			(old_sect.members as Array).erase(c.id)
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
	if to_sect.get("members") is Array and not (to_sect.members as Array).has(c.id):
		(to_sect.members as Array).append(c.id)
	record(str(to_sect.id), c.id)


## Updates a `people` record's mechanical [param new_sect_rank] and clears/updates its `authored_rank`.
func set_member_rank(person_rec: Dictionary, new_sect_rank: String, new_authored_rank: String = "") -> void:
	if person_rec.is_empty():
		return
	sync_rank_transition(person_rec, str(person_rec.get("sect_id", "")), new_sect_rank, new_authored_rank)


## Steps a sitting head down into emeritus status (`sect_rank = "truong_lao"`, `authored_rank = "retired_head"`).
func retire_head(person_rec: Dictionary, sect_rec: Dictionary = {}) -> void:
	if person_rec.is_empty():
		return
	sync_rank_transition(person_rec, str(person_rec.get("sect_id", "")), "truong_lao", "retired_head")
	if not sect_rec.is_empty() and str(sect_rec.get("leader_id", "")) == str(person_rec.get("id", "")):
		sect_rec["leader_id"] = ""


## How rank [param rank] is shown (sects_members.json rank_names, or suffix-derived leader title when [param sect_name] is given).
func rank_name(rank: String, sect_name: String = "") -> String:
	if rank == "tong_chu" and sect_name.strip_edges() != "":
		return leader_title_for_sect(_gd, sect_name)
	return str(config().get("rank_names", {}).get(rank, _FALLBACK_RANK_NAMES.get(rank, rank)))


## Instance convenience wrapper around [method display_rank_for] for [param person_rec] and [param sect_rec].
func display_rank_name(person_rec: Dictionary, sect_rec: Dictionary = {}, locale: String = "") -> String:
	return display_rank_for(_gd, person_rec, sect_rec, locale)


## The rank after [param rank] on the ladder, or "" at the top.
func next_rank(rank: String) -> String:
	var ladder: Array = _gd.world_gen().sects.rank_ladder
	var i: int = ladder.find(rank)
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
## set to at most the ceiling (hostile at the threshold). Returns {ok, lines}.
func leave(c: Character, desert: bool) -> Dictionary:
	if c.sect_id == "":
		return {"ok": false, "lines": ["You belong to no sect."]}
	var sect: Dictionary = _db.get_record("sects", c.sect_id)
	var sname: String = str(sect.get("name", c.sect_id))
	var lines: Array = []
	if desert:
		var d: Dictionary = config().desertion
		change_standing(c.sect_id, c.id, float(d.fall))
		var rec: Dictionary = record(c.sect_id, c.id)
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
		(sect.members as Array).erase(c.id)
	c.sect_id = ""
	c.sect_rank = ""
	_sync_character_authored_rank(c, "")
	return {"ok": true, "lines": lines}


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
