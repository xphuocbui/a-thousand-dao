class_name Codex
extends RefCounted
## Pure domain rules for the 10-book Codex (Thiên Thư) over [GameData] and [CodexStore].

const CONFIG_FILE := "meta_codex"
const BOOK_RECIPES := "recipes"
const BOOK_VARIANTS := "variants"
const BOOK_SECRETS := "secrets"
const BOOK_CAST := "cast"
const BOOK_HISTORY := "history"
const BOOK_TECHNIQUES := "techniques"
const BOOK_ITEMS := "items"
const BOOK_BEASTS := "beasts"
const BOOK_HERBS := "herbs"
const BOOK_LIVES := "lives"

const ALL_BOOKS: Array[String] = [
	BOOK_RECIPES,
	BOOK_VARIANTS,
	BOOK_SECRETS,
	BOOK_CAST,
	BOOK_HISTORY,
	BOOK_TECHNIQUES,
	BOOK_ITEMS,
	BOOK_BEASTS,
	BOOK_HERBS,
	BOOK_LIVES
]

var _gd: GameData
## Backing profile store (defaults to pure in-memory when omitted).
var store: CodexStore


func _init(gd: GameData, codex_store: CodexStore = null) -> void:
	_gd = gd
	store = codex_store if codex_store != null else CodexStore.new()


## All 10 book metadata definitions from `meta_codex.json`.
func books_meta() -> Array:
	return _gd.file(CONFIG_FILE).get("books", [])


## Book metadata dictionary for [param book_id], or {}.
func book_meta(book_id: String) -> Dictionary:
	for b in books_meta():
		if str(b.get("id", "")) == book_id:
			return b
	return {}


## Rule 9 / ADR-0017 writing gate: only Fated-birth (`thien_dinh`) lives that are not `cheated`
## and not in Observer or Sandbox mode (`observer_or_sandbox == false`) write to profile [CodexStore].
static func can_write(c: Character, cheated: bool, observer_or_sandbox: bool = false) -> bool:
	if observer_or_sandbox:
		return false
	return c != null and c.birth_mode == "thien_dinh" and not cheated


## Records a seen or known discovery in [param book] for [param entry_id].
func record(
	book: String,
	entry_id: String,
	level: String,
	c: Character,
	cheated: bool,
	year: int,
	observer_or_sandbox: bool = false
) -> bool:
	if book == "" or book == BOOK_LIVES or entry_id == "":
		return false
	if not can_write(c, cheated, observer_or_sandbox):
		return false
	var res: Dictionary = store.promote(book, entry_id, level, {"year": year, "life": c.name})
	if not bool(res.get("newly_known", false)):
		return false
	var meta: Dictionary = book_meta(book)
	return bool(meta.get("counts_for_karma", true))


## Records a fixed-cast member's fate from the current life (gated by Rule 9 / ADR-0017).
func record_cast_fate(
	cast_key: String, fate_entry: Dictionary, c: Character, cheated: bool, observer_or_sandbox: bool = false
) -> bool:
	if cast_key == "" or not can_write(c, cheated, observer_or_sandbox):
		return false
	return store.add_cast_fate(cast_key, fate_entry)


## Writes a Lives chronicle entry on death for mortal lives (blocked in Observer and Sandbox modes, ADR-0017).
func record_life(
	s: GameSession, cause: String, mode_override: String = "", playthrough_id_override: String = ""
) -> Dictionary:
	if s == null or s.player == null:
		return {}
	if (
		(s.has_method("is_sandbox_mode") and bool(s.call("is_sandbox_mode")))
		or (s.has_method("is_observer_mode") and bool(s.call("is_observer_mode")))
	):
		return {}
	var c: Character = s.player
	var pid: String = playthrough_id_override
	if pid == "":
		var raw_pid: Variant = s.get("playthrough_id")
		if raw_pid != null and str(raw_pid) != "":
			pid = str(raw_pid)
		elif s.has_meta("playthrough_id"):
			pid = str(s.get_meta("playthrough_id"))
	var pmode: String = mode_override
	if pmode == "":
		var raw_mode: Variant = s.get("playthrough_mode")
		if raw_mode != null and str(raw_mode) != "":
			pmode = str(raw_mode)
		elif s.has_meta("playthrough_mode"):
			pmode = str(s.get_meta("playthrough_mode"))
		else:
			pmode = "one_life"
	var summary_parts: PackedStringArray = PackedStringArray()
	if s.db != null and c.id != "":
		var evs: Array = s.db.events_of(c.id)
		var tail: Array = evs.slice(maxi(0, evs.size() - 5))
		for e in tail:
			var t: String = str(Dictionary(e).get("text", "")).strip_edges()
			if t != "":
				summary_parts.append(t)
	var rec := {
		"playthrough_id": pid,
		"mode": pmode,
		"name": c.name,
		"gender": c.gender,
		"origin": c.origin,
		"birth_mode": c.birth_mode,
		"realm_index": c.realm_index,
		"realm_label": _gd.realm_label(c.realm_index, c.stage),
		"age": c.age,
		"year": s.year,
		"cause": cause,
		"epitaph": s.epitaph_text,
		"chronicle_summary": "\n".join(summary_parts),
		"cheated": s.cheated,
	}
	store.add_life(rec)
	return rec


## Writes a pre-built Lives record directly to the store (Rule 9; blocked for Sandbox/Observer records, ADR-0017).
func record_life_data(life_rec: Dictionary) -> Dictionary:
	if (
		bool(life_rec.get("sandbox_mode", false))
		or str(life_rec.get("mode", "")) == "observer"
		or str(life_rec.get("playthrough_status", "")) == "observer"
	):
		return {}
	var rec: Dictionary = life_rec.duplicate(true)
	store.add_life(rec)
	return rec


## True if [param entry_id] in [param book] is at least "seen".
func is_seen(book: String, entry_id: String) -> bool:
	var lv: String = store.level_of(book, entry_id)
	return lv == CodexStore.LEVEL_SEEN or lv == CodexStore.LEVEL_KNOWN


## True if [param entry_id] in [param book] is "known".
func is_known(book: String, entry_id: String) -> bool:
	return store.level_of(book, entry_id) == CodexStore.LEVEL_KNOWN


## True if recipe [param recipe_id] is known in the Codex (remembered across lives, AC-CK-13).
func is_recipe_known(recipe_id: String) -> bool:
	return is_known(BOOK_RECIPES, recipe_id)


## Alias for [method is_recipe_known] used by craft lists to mark remembered recipes (Rule 10).
func is_recipe_remembered(recipe_id: String) -> bool:
	return is_recipe_known(recipe_id)


## True if talisman pattern [param pattern_id] is known in the Codex (Talismans rule 6).
func is_talisman_pattern_known(pattern_id: String) -> bool:
	return is_known(BOOK_RECIPES, pattern_id)


## Records a discovered talisman pattern [param pattern_id] as known in the Codex (gated by Rule 9 / ADR-0017).
func record_talisman_pattern(
	pattern_id: String, c: Character, cheated: bool, year: int, observer_or_sandbox: bool = false
) -> bool:
	return record(BOOK_RECIPES, pattern_id, CodexStore.LEVEL_KNOWN, c, cheated, year, observer_or_sandbox)


## All currently authored alchemy recipes known in the Codex, each marked `"remembered": true`.
func remembered_recipes() -> Array:
	var out: Array = []
	for r in _gd.recipes():
		var rid: String = str(r.get("id", ""))
		if rid != "" and is_recipe_known(rid):
			var copy: Dictionary = r.duplicate(true)
			copy["remembered"] = true
			out.append(copy)
	return out


## True if chronicle/history event [param event_id] has been learned or uncovered in the Codex
func is_history_uncovered(event_id: String) -> bool:
	return is_seen(BOOK_HISTORY, event_id)


## Variant root view respecting Rule 8: "seen" reveals description only; "known" also reveals
func variant_info(variant_id: String) -> Dictionary:
	var lv: String = store.level_of(BOOK_VARIANTS, variant_id)
	var def: Dictionary = _gd.variant(variant_id)
	if lv == CodexStore.LEVEL_NONE or def.is_empty():
		return {}
	var known: bool = lv == CodexStore.LEVEL_KNOWN
	return {
		"id": variant_id,
		"level": lv,
		"name": str(def.get("name", variant_id)),
		"name_en": str(def.get("name_en", "")),
		"desc": str(def.get("desc", "")),
		"formation_known": known,
		"origin": str(def.get("origin", "")) if known else "",
		"requires": Array(def.get("requires", [])).duplicate() if known else [],
	}


## Returns ALL authored candidate sites for hidden place [param slot_id] when it is "known"
func hidden_place_candidates(slot_id: String) -> Array:
	if not is_known(BOOK_SECRETS, slot_id):
		return []
	var slot_rec: Dictionary = _authored_secret(slot_id)
	if slot_rec.is_empty():
		return []
	var region_names: Dictionary = _region_name_map()
	var cands: Array = Array(slot_rec.get("candidates", []))
	var regions: Array = Array(slot_rec.get("regions", []))
	var single_region: int = int(slot_rec.get("region", -1))
	var out: Array = []
	for i in cands.size():
		var rid: int = int(regions[i]) if i < regions.size() else single_region
		var tile_raw: Variant = cands[i]
		var tile: Array = (
			[int(tile_raw[0]), int(tile_raw[1])]
			if typeof(tile_raw) == TYPE_ARRAY and Array(tile_raw).size() >= 2
			else []
		)
		out.append({"index": i, "region_id": rid, "region_name": str(region_names.get(rid, "")), "tile": tile})
	return out


## Deduplicated candidate regions for a known hidden place [param slot_id] (for rumour lists).
func hidden_place_candidate_regions(slot_id: String) -> Array:
	var seen_rids: Dictionary = {}
	var out: Array = []
	for c in hidden_place_candidates(slot_id):
		var rid: int = int(c.get("region_id", -1))
		if rid >= 0 and not seen_rids.has(rid):
			seen_rids[rid] = true
			out.append({"region_id": rid, "region_name": str(c.get("region_name", ""))})
	return out


## Visible entries for [param book], filtered against current authored [GameData] catalogues.
func visible_entries(book: String) -> Array:
	if book == BOOK_LIVES:
		return store.lives.duplicate(true)
	var authored: Dictionary = _authored_catalogue(book)
	var stored: Dictionary = store.entries_in(book)
	var ids: Array = stored.keys()
	ids.sort()
	var out: Array = []
	for raw_id in ids:
		var eid: String = str(raw_id)
		var arec: Dictionary = authored.get(eid, {})
		if arec.is_empty() and book == BOOK_SECRETS:
			arec = _legacy_secret_catalogue_entry(eid)
		if arec.is_empty():
			continue
		var srec: Dictionary = Dictionary(stored[eid])
		var lv: String = str(srec.get("level", CodexStore.LEVEL_NONE))
		if lv == CodexStore.LEVEL_NONE:
			continue
		var title_str: String = str(arec.get("title", eid))
		var desc_str: String = str(arec.get("desc", ""))
		if book == BOOK_SECRETS and lv != CodexStore.LEVEL_KNOWN:
			var gen_t: String = str(arec.get("generic_title", "")).strip_edges()
			var gen_d: String = str(arec.get("generic_desc", "")).strip_edges()
			if gen_t != "":
				title_str = gen_t
			if gen_d != "":
				desc_str = gen_d
		var item := {
			"id": eid,
			"book": book,
			"level": lv,
			"title": title_str,
			"desc": desc_str,
			"first_year": int(srec.get("first_year", 0)),
			"first_life": str(srec.get("first_life", "")),
		}
		var entry_effect: String = str(arec.get("effect", "")).strip_edges()
		if entry_effect != "":
			item["effect"] = entry_effect
		for meta_k in [
			"source_domain",
			"pb_tier",
			"secret_kind",
			"secret_region",
			"secret_family",
			"authored_name",
			"authored_lore",
			"name_han",
			"origin_id",
			"element_id",
			"mount_eligible",
		]:
			if arec.has(meta_k):
				item[meta_k] = arec[meta_k]
		if book == BOOK_VARIANTS:
			var vinfo: Dictionary = variant_info(eid)
			item["formation_known"] = bool(vinfo.get("formation_known", false))
			item["origin"] = str(vinfo.get("origin", ""))
			item["requires"] = Array(vinfo.get("requires", []))
		elif book == BOOK_SECRETS and lv == CodexStore.LEVEL_KNOWN:
			item["candidates"] = hidden_place_candidates(eid)
			item["candidate_regions"] = hidden_place_candidate_regions(eid)
		elif book == BOOK_CAST:
			item["fates"] = Array(srec.get("fates", [])).duplicate(true)
		elif book == BOOK_HISTORY:
			item["event_year"] = int(arec.get("year", 0))
			item["text_vi"] = str(arec.get("text_vi", ""))
			item["text_en"] = str(arec.get("text_en", ""))
		out.append(item)
	return out


static func _find_legacy_tile_secret(wh: Dictionary, slot_id: String) -> Dictionary:
	var raw_leg: Variant = wh.get("legacy_tile_secrets", null)
	if raw_leg is Array:
		for raw_r in raw_leg as Array:
			if raw_r is Dictionary and str((raw_r as Dictionary).get("slot", "")) == slot_id:
				return raw_r as Dictionary
	elif raw_leg is Dictionary:
		var leg_d: Dictionary = raw_leg as Dictionary
		if leg_d.has(slot_id) and leg_d[slot_id] is Dictionary:
			return leg_d[slot_id] as Dictionary
	return {}


func _legacy_secret_catalogue_entry(slot_id: String) -> Dictionary:
	if not _gd.registry.has_file("world_history"):
		return {}
	var wh: Dictionary = _gd.file("world_history")
	var ts: Dictionary = _find_legacy_tile_secret(wh, slot_id)
	if ts.is_empty():
		return {}
	var reg_names: Dictionary = _region_name_map()
	var tkind: String = str(ts.get("kind", ""))
	var tkind_lbl: String = _secret_kind_label(tkind)
	var treg_lbl: String = _secret_region_label(ts, reg_names)
	var gen_t: String = "%s — %s" % [tkind_lbl, treg_lbl] if treg_lbl != "" else tkind_lbl
	var gen_d: String = _secret_fallback_desc(tkind, treg_lbl)
	var authored_name: String = str(ts.get("name", "")).strip_edges()
	var authored_lore: String = _strip_internal_refs(str(ts.get("lore", "")))
	return {
		"title": authored_name if authored_name != "" else gen_t,
		"desc": authored_lore if authored_lore != "" else gen_d,
		"generic_title": gen_t,
		"generic_desc": gen_d,
		"secret_kind": tkind,
		"secret_region": treg_lbl,
		"secret_family": "tile_secret",
		"authored_name": authored_name,
		"authored_lore": authored_lore,
		"name_han": str(ts.get("name_han", "")).strip_edges(),
		"origin_id": "",
	}


func _authored_secret(slot_id: String) -> Dictionary:
	if not _gd.registry.has_file("world_history"):
		return {}
	var wh: Dictionary = _gd.file("world_history")
	for rec in wh.get("hidden_slots", []):
		if str(rec.get("slot", "")) == slot_id:
			return rec
	for rec in wh.get("tile_secrets", []):
		if str(rec.get("slot", "")) == slot_id:
			return rec
	return _find_legacy_tile_secret(wh, slot_id)


func _region_name_map() -> Dictionary:
	var out: Dictionary = {}
	if not _gd.registry.has_file("world_continent"):
		return out
	for r in _gd.file("world_continent").get("regions", []):
		out[int(r.get("id", -1))] = str(r.get("name", ""))
	return out


func _authored_catalogue(book: String) -> Dictionary:
	var out: Dictionary = {}
	match book:
		BOOK_RECIPES:
			for r in _gd.recipes():
				out[str(r.get("id", ""))] = {
					"title": str(r.get("name", r.get("id", ""))),
					"desc": str(r.get("desc", "")),
					"source_domain": "items_recipes",
				}
			if _gd.registry.has_file("crafting_talismans"):
				var ct: Dictionary = _gd.file("crafting_talismans")
				for t in ct.get("talismans", []):
					out[str(t.get("id", ""))] = {
						"title": str(t.get("name", t.get("id", ""))),
						"desc": str(t.get("desc", "")),
						"source_domain": "crafting_talismans",
					}
				var pb_cfg: Dictionary = ct.get("phu_bao", {})
				var pb_min_r: int = int(pb_cfg.get("min_realm", 2))
				var pb_rarities: Array = ct.get("phu_bao_pattern_rarities", [4, 5, 6])
				for i in pb_rarities.size():
					var pb_tier: int = pb_min_r + i
					var pb_pid: String = "phu_bao_t%d" % pb_tier
					out[pb_pid] = {
						"title": "Phù Bảo Đồ Phổ (T%d)" % pb_tier,
						"desc": "Talisman Treasure (Phù Bảo) sealing pattern for Tier %d." % pb_tier,
						"pb_tier": pb_tier,
					}
			if _gd.registry.has_file("crafting_formations"):
				for fm in _gd.file("crafting_formations").get("formations", []):
					out[str(fm.get("id", ""))] = {
						"title": str(fm.get("name", fm.get("id", ""))),
						"desc": str(fm.get("desc", "")),
						"source_domain": "crafting_formations",
					}
			for b in _gd.artifacts_file().get("bases", []):
				out[str(b.get("id", ""))] = {
					"title": str(b.get("name", b.get("id", ""))),
					"desc": str(b.get("desc", "")),
					"source_domain": "items_artifacts",
				}
		BOOK_VARIANTS:
			for v in _gd.variant_defs():
				out[str(v.get("id", ""))] = {
					"title": _gd.element_label(str(v.get("id", ""))),
					"desc": str(v.get("desc", "")),
					"source_domain": "character_elements",
				}
		BOOK_SECRETS:
			if _gd.registry.has_file("world_history"):
				var wh: Dictionary = _gd.file("world_history")
				var reg_names: Dictionary = _region_name_map()
				var ev_texts: Dictionary = _history_event_text_map(wh)
				for s in wh.get("hidden_slots", []):
					var sid: String = str(s.get("slot", ""))
					var kind: String = str(s.get("kind", ""))
					var kind_lbl: String = _secret_kind_label(kind)
					var reg_lbl: String = _secret_region_label(s, reg_names)
					var origin_id: String = str(s.get("origin", "")).strip_edges()
					var origin_desc: String = str(ev_texts.get(origin_id, "")).strip_edges()
					if origin_desc == "":
						origin_desc = _secret_fallback_desc(kind, reg_lbl)
					var gen_t: String = "%s — %s" % [kind_lbl, reg_lbl] if reg_lbl != "" else kind_lbl
					var gen_d: String = _strip_internal_refs(origin_desc)
					var authored_name: String = str(s.get("name", "")).strip_edges()
					var authored_lore: String = _strip_internal_refs(str(s.get("lore", "")))
					out[sid] = {
						"title": authored_name if authored_name != "" else gen_t,
						"desc": authored_lore if authored_lore != "" else gen_d,
						"generic_title": gen_t,
						"generic_desc": gen_d,
						"secret_kind": kind,
						"secret_region": reg_lbl,
						"secret_family": "hidden_slot",
						"authored_name": authored_name,
						"authored_lore": authored_lore,
						"name_han": str(s.get("name_han", "")).strip_edges(),
						"origin_id": origin_id,
					}
				for ts in wh.get("tile_secrets", []):
					var tsid: String = str(ts.get("slot", ""))
					var tkind: String = str(ts.get("kind", ""))
					var tkind_lbl: String = _secret_kind_label(tkind)
					var treg_lbl: String = _secret_region_label(ts, reg_names)
					var tgen_t: String = "%s — %s" % [tkind_lbl, treg_lbl] if treg_lbl != "" else tkind_lbl
					var tgen_d: String = _secret_fallback_desc(tkind, treg_lbl)
					var t_authored_name: String = str(ts.get("name", "")).strip_edges()
					var t_authored_lore: String = _strip_internal_refs(str(ts.get("lore", "")))
					out[tsid] = {
						"title": t_authored_name if t_authored_name != "" else tgen_t,
						"desc": t_authored_lore if t_authored_lore != "" else tgen_d,
						"generic_title": tgen_t,
						"generic_desc": tgen_d,
						"secret_kind": tkind,
						"secret_region": treg_lbl,
						"secret_family": "tile_secret",
						"authored_name": t_authored_name,
						"authored_lore": t_authored_lore,
						"name_han": str(ts.get("name_han", "")).strip_edges(),
						"origin_id": "",
					}
		BOOK_CAST:
			if _gd.registry.has_file("world_history"):
				for p in _gd.file("world_history").get("people", []):
					var pk: String = str(p.get("key", ""))
					var pname: String = str(p.get("name", pk)).strip_edges()
					var role_txt: String = _strip_internal_refs(str(p.get("role", "")))
					var bio_txt: String = _strip_internal_refs(str(p.get("appearance", "")))
					var gloss_txt: String = _strip_internal_refs(str(p.get("gloss", "")))
					var parts: PackedStringArray = PackedStringArray()
					if role_txt != "":
						parts.append(role_txt)
					if bio_txt != "" and bio_txt != role_txt:
						parts.append(bio_txt)
					elif parts.is_empty() and gloss_txt != "":
						parts.append(gloss_txt)
					out[pk] = {
						"title": pname if pname != "" else pk,
						"desc": " — ".join(parts) if not parts.is_empty() else "",
						"source_domain": "world_history",
					}
		BOOK_HISTORY:
			if _gd.registry.has_file("world_history"):
				for e in _gd.file("world_history").get("events", []):
					var eid: String = str(e.get("id", ""))
					var text_vi: String = str(e.get("text_vi", ""))
					var text_en: String = str(e.get("text_en", ""))
					out[eid] = {
						"title": eid,
						"year": int(e.get("year", 0)),
						"text_vi": text_vi,
						"text_en": text_en,
						"desc": text_en if text_en != "" else text_vi
					}
		BOOK_TECHNIQUES:
			for t in _gd.cong_phap_file().get("templates", []):
				var tid: String = str(t.get("id", ""))
				out[tid] = {
					"title": str(t.get("name", tid)),
					"desc": str(t.get("desc", "")),
					"source_domain": "items_cong_phap",
				}
		BOOK_ITEMS:
			for n in _gd.named_items():
				var nid: String = str(n.get("id", ""))
				out[nid] = {
					"title": str(n.get("name", nid)),
					"desc": str(n.get("desc", "")),
					"source_domain": "items_named",
				}
			if _gd.registry.has_file("world_history"):
				for l in _gd.file("world_history").get("legendary_items", []):
					var lk: String = str(l.get("key", ""))
					out[lk] = {
						"title": str(l.get("name", lk)),
						"desc": str(l.get("story", l.get("gloss", ""))),
						"source_domain": "world_history",
					}
			if _gd.registry.has_file("items_treasures"):
				for tr in _gd.file("items_treasures").get("treasures", []):
					var trid: String = str(tr.get("id", ""))
					out[trid] = {
						"title": str(tr.get("name", trid)),
						"desc": str(tr.get("desc", "")),
						"source_domain": "items_treasures",
					}
		BOOK_BEASTS:
			if _gd.registry.has_file("world_history"):
				for b in _gd.file("world_history").get("beasts", []):
					var bk: String = str(b.get("key", ""))
					var bname: String = str(b.get("name_hv", bk)).strip_edges()
					var bgloss: String = _strip_internal_refs(str(b.get("gloss", "")))
					var btitle: String = (
						"%s — %s" % [bname, bgloss]
						if (bgloss != "" and bgloss.to_lower() != bname.to_lower())
						else bname
					)
					var bdesc: String = _strip_internal_refs(str(b.get("backstory", "")))
					if bdesc == "":
						bdesc = _strip_internal_refs(str(b.get("appearance", "")))
					if bdesc == "":
						var bond_v: Variant = b.get("bond", {})
						if bond_v is Dictionary:
							bdesc = _strip_internal_refs(str((bond_v as Dictionary).get("rule", "")))
					out[bk] = {"title": btitle, "desc": bdesc, "source_domain": "world_history"}
			if _gd.registry.has_file("creatures_linh_thu"):
				var fams: Dictionary = _gd.file("creatures_linh_thu").get("beast_families", {})
				for fid in fams:
					var fd: Dictionary = fams[fid]
					var fkey: String = "family:" + str(fid)
					var fname_vi: String = str(fd.get("name_vi", "")).strip_edges()
					var fname_en: String = str(fd.get("name", "")).strip_edges()
					var ftitle: String = (
						"%s — %s" % [fname_vi, fname_en]
						if (fname_vi != "" and fname_en != "" and fname_vi != fname_en)
						else (fname_vi if fname_vi != "" else (fname_en if fname_en != "" else str(fid)))
					)
					var fel_id: String = str(fd.get("default_element", "")).strip_edges()
					var fel_lbl: String = _gd.element_label(fel_id) if fel_id != "" else ""
					var is_mount: bool = bool(fd.get("mount_eligible", false))
					var mount_note: String = ", mount-capable" if is_mount else ""
					var fdesc: String = (
						"Spirit Beast lineage (%s affinity%s)." % [fel_lbl, mount_note]
						if fel_lbl != ""
						else "Spirit Beast lineage%s." % (" (mount-capable)" if is_mount else "")
					)
					out[fkey] = {
						"title": ftitle,
						"desc": fdesc,
						"source_domain": "creatures_linh_thu",
						"element_id": fel_id,
						"mount_eligible": is_mount,
					}
			if _gd.registry.has_file("creatures_linh_trung"):
				var sp_map: Dictionary = _gd.file("creatures_linh_trung").get("species", {})
				for sid in sp_map:
					var sd: Dictionary = sp_map[sid]
					var skey: String = "insect:" + str(sid)
					var sname_vi: String = str(sd.get("name_vi", "")).strip_edges()
					var sname_en: String = str(sd.get("name", "")).strip_edges()
					var stitle: String = (
						"%s — %s" % [sname_vi, sname_en]
						if (sname_vi != "" and sname_en != "" and sname_vi != sname_en)
						else (sname_vi if sname_vi != "" else (sname_en if sname_en != "" else str(sid)))
					)
					var sel_id: String = str(sd.get("element", "")).strip_edges()
					var sel_lbl: String = _gd.element_label(sel_id) if sel_id != "" else ""
					var sdesc: String = (
						"Spirit Insect colony species (%s affinity)." % sel_lbl
						if sel_lbl != ""
						else "Spirit Insect colony species."
					)
					out[skey] = {
						"title": stitle,
						"desc": sdesc,
						"source_domain": "creatures_linh_trung",
						"element_id": sel_id,
					}
		BOOK_HERBS:
			for h in _gd.herbs():
				var hid: String = str(h.get("id", ""))
				out[hid] = {
					"title": str(h.get("name", hid)),
					"desc": str(h.get("desc", "")),
					"source_domain": "items_herbs",
				}
	out.erase("")
	return out


static func _history_event_text_map(wh: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for e in wh.get("events", []):
		if not (e is Dictionary):
			continue
		var ed: Dictionary = e
		var eid: String = str(ed.get("id", "")).strip_edges()
		if eid == "":
			continue
		var txt: String = str(ed.get("text_en", "")).strip_edges()
		if txt == "":
			txt = str(ed.get("text_vi", "")).strip_edges()
		if txt != "":
			out[eid] = txt
	return out


static func _secret_kind_label(kind: String) -> String:
	match kind.strip_edges().to_lower():
		"secret_realm":
			return "Secret Realm (Bí Cảnh)"
		"ruin":
			return "Ancient Ruin (Cổ Di Tích)"
		"abode":
			return "Hidden Cave Abode (Ẩn Động Phủ)"
		"blessed_large":
			return "Great Blessed Land (Đại Phúc Địa)"
		"blessed_small":
			return "Blessed Land (Phúc Địa)"
		"pocket vein":
			return "Pocket Spirit Vein (Tán Linh Mạch)"
		"rare herb patch":
			return "Rare Spirit Herb Patch (Linh Thảo Ẩn Mạch)"
		"buried cache":
			return "Buried Cultivator Cache (Cổ Tàng Bảo)"
		"hidden spring":
			return "Hidden Spirit Spring (Ẩn Linh Tuyền)"
	return kind.replace("_", " ").capitalize()


static func _secret_region_label(rec: Dictionary, region_names: Dictionary) -> String:
	var seen: Dictionary = {}
	var names: PackedStringArray = PackedStringArray()
	var regs: Array = Array(rec.get("regions", []))
	if regs.is_empty() and rec.has("region"):
		regs = [rec.get("region")]
	for raw_r in regs:
		var rid: int = int(raw_r)
		if rid <= 0 or seen.has(rid):
			continue
		seen[rid] = true
		var rname: String = str(region_names.get(rid, "")).strip_edges()
		if rname != "":
			names.append(rname)
	return ", ".join(names)


static func _secret_fallback_desc(kind: String, region_label: String) -> String:
	var where: String = ("within %s" % region_label) if region_label != "" else "across the continent"
	match kind.strip_edges().to_lower():
		"secret_realm":
			return "A sealed pocket realm rumoured to open %s." % where
		"ruin":
			return "Weathered remnants of an elder sect or stronghold hidden %s." % where
		"abode":
			return "A concealed cultivator's cave abode tucked away %s." % where
		"blessed_large":
			return "A major spirit-vein blessed land hidden %s." % where
		"blessed_small":
			return "A quiet minor blessed land sheltered %s." % where
		"pocket vein":
			return "A concealed pocket spirit vein rumoured %s." % where
		"rare herb patch":
			return "A wild cluster of rare spirit herbs growing unseen %s." % where
		"buried cache":
			return "A forgotten cultivator's cache buried %s." % where
		"hidden spring":
			return "A secluded spirit spring welling up %s." % where
	return "A hidden site rumoured %s." % where


static var _internal_ref_re: RegEx = null


static func _strip_internal_refs(text: String) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	if _internal_ref_re == null:
		_internal_ref_re = RegEx.new()
		_internal_ref_re.compile("\\s*\\((?:[A-Z]\\d{3}|N-[a-z0-9_]+-\\d+|[a-z0-9_]+\\.md[^)]*)\\)")
	return _internal_ref_re.sub(s, "", true).strip_edges()
