class_name WorldDB
extends RefCounted
## The world database: every person, sect, place, region, item and event, keyed by id.
## This is the single source of truth the engine, the LLM context and the terminal's
## `db` commands read from (pillar: A World That Remembers).
##
## Tables and id prefixes:
##   people "p", sects "s", places "l", regions "r", items "i", events "e".
## Records are plain Dictionaries so the whole database serializes to JSON.
##
## Usage:
## [codeblock]
## var db := WorldDB.new()
## var pid: String = db.add("people", {"name": "Hàn Lập Phong"})
## var eid: String = db.log_event(300, 0, "breakthrough", "…", [pid], [], [])
## for e in db.events_of(pid): print(e.text)
## [/codeblock]

signal record_added(table: String, record_id: String)
signal event_logged(event_id: String)

const _TextNorm := preload("res://src/core/text_norm.gd")

## "ratings" holds Power Rankings records under their person's id (RatingService); "standing" holds each (sect, person)
## record of Sects & Missions under "<sect id>:<person id>" (SectMembers). Neither prefix is ever generated. "world" holds
## the built world's own record "w_meta" (WorldBuilder: builder, data and map versions, seed, and the never-shown ledger
## of rolled hidden spots, World Generation Core Rules 10 and 13). "money" holds the commons and lost-stash pools and the
## season's money books (MoneyLedger, Regional Economy & Trade Formula H); "markets" one record per great sect's market
## (WorldEconomy, rules 1-11). "ties" holds NPC Relationships' records, one per pair (Ties; npc-relationships.md
## rule 1), indexed from both people.
const TABLES := {"people": "p", "sects": "s", "places": "l", "regions": "r", "items": "i", "events": "e", "ratings": "q",
	"standing": "y", "world": "w", "money": "m", "markets": "k", "ties": "t", "provinces": "v",
	"event_flags": "f", "event_followups": "u", "event_stories": "a", "event_meta": "g",
	"quests": "d", "quest_boards": "b", "quest_meta": "h"}

var _tables: Dictionary = {}
var _next_id: Dictionary = {}
## Entity id -> Array of event ids that mention it.
var _event_index: Dictionary = {}
## The living people (id -> record) in the people table's insertion order; the dead drop out when [method living]
## next reads them. Rebuilt from the table when an edit could break the order (a revived or re-added record, a load).
var _living: Dictionary = {}
var _living_ok: bool = true
## The owner index: owner id -> {item id: true}, with each item's place in the table so [method items_of] keeps table
## order, plus inverse lookup `_item_owner_of` (item id -> indexed owner id) so live-Dictionary mutations before
## [method put] or [method remove] cannot orphan stale owner buckets. Built on first use (and after a load).
var _owner_ix: Dictionary = {}
var _item_owner_of: Dictionary = {}
var _ord: Dictionary = {}
var _ord_next: int = 0
var _ix_on: bool = false
## The tie index (NPC Relationships rule 1): person id -> {tie record id: true}, "<lower id>|<higher id>" -> the
## pair's record id, and inverse `_tie_meta` (tie id -> [a, b, is_hook]) so live-Dictionary mutations before
## [method put] or [method remove] cleanly evict old endpoints and hooks. Built on first use and after a load.
var _tie_ix: Dictionary = {}
var _tie_pair: Dictionary = {}
var _tie_hook: Dictionary = {}   # the hook index (rule 15a): records holding sư đồ or đạo lữ
var _tie_meta: Dictionary = {}   # tie id -> [a, b, is_hook] inverse map for safe drop & dirty tracking
var _hook_dirty: Dictionary = {}   # people whose hook rows may have changed (TieTick.hook_pass)
var _kids_ix: Dictionary = {}   # parent id -> [child ids] (children_of)
var _parent_of: Dictionary = {}   # child id -> indexed parent id (inverse map for _kids_ix)
var _kids_on: bool = false
var _tie_on: bool = false


func _init() -> void:
	for t in TABLES.keys():
		_tables[t] = {}
		_next_id[t] = 1


## Inserts a record, assigning an id unless the record already has one. Returns the id (or "" on invalid table).
func add(table: String, record: Dictionary) -> String:
	if not TABLES.has(table):
		push_error("WorldDB.add: unknown table %s" % table)
		return ""
	var rid: String = _str_field(record, "id")
	if rid == "":
		var nid: int = int(_next_id[table])
		var pref: String = str(TABLES[table])
		rid = "%s%d" % [pref, nid]
		while _tables[table].has(rid):
			nid += 1
			rid = "%s%d" % [pref, nid]
		_next_id[table] = nid + 1
		record["id"] = rid
	else:
		_bump_next_id(table, rid)
	if table == "people":
		_note_person(rid, record)
	elif table == "items" and _ix_on:
		_ix_drop(rid)
		_ix_set(rid, _str_field(record, "owner_id"))
	elif table == "ties":
		_note_tie_write(rid, record)
	_tables[table][rid] = record
	record_added.emit(table, rid)
	return rid


## Replaces a record (same id). Fails closed with an error if the table is unknown or record lacks a non-empty id.
func put(table: String, record: Dictionary) -> void:
	if not TABLES.has(table):
		push_error("WorldDB.put: unknown table %s" % table)
		return
	var rid: String = _str_field(record, "id")
	if rid == "":
		push_error("WorldDB.put: missing or empty id for table %s" % table)
		return
	_bump_next_id(table, rid)
	if table == "people":
		_note_person(rid, record)
	elif table == "items" and _ix_on:
		_ix_drop(rid)
		_ix_set(rid, _str_field(record, "owner_id"))
	elif table == "ties":
		_note_tie_write(rid, record)
	_tables[table][rid] = record


# Keeps the living view and parent-child index in step with an add or put of person [param rid] (called before the table write).
func _note_person(rid: String, record: Dictionary) -> void:
	if _kids_on:
		_kids_set(rid, _str_field(record, "parent_id"))
	if not _living_ok:
		return
	var alive: bool = bool(record.get("alive", true))
	if _living.has(rid):
		if alive:
			_living[rid] = record   # same place in the order
		else:
			_living.erase(rid)
	elif _tables.people.has(rid):
		if alive:   # a record that was dead (or never living) comes back: the order needs a rebuild
			_living_ok = false
	elif alive:
		_living[rid] = record


## The living people (records whose alive is not false), in the people table's insertion order: what a scan of
## [method all] that skips the dead sees, without walking the dead. A fresh Array each call.
func living() -> Array:
	if not _living_ok:
		_living = {}
		for key in _tables.people:
			var r: Variant = _tables.people[key]
			if r is Dictionary and bool((r as Dictionary).get("alive", true)):
				_living[str(key)] = r
		_living_ok = true
	var out: Array = []
	var dead: Array = []
	for rid in _living:
		var r: Dictionary = _living[rid]
		if bool(r.get("alive", true)):
			out.append(r)
		else:
			dead.append(rid)
	for rid in dead:
		_living.erase(rid)
	return out


## Record by id, or an empty Dictionary.
func get_record(table: String, record_id: String) -> Dictionary:
	var rec: Variant = _tables.get(table, {}).get(record_id, {})
	return rec if rec is Dictionary else {}


## True if the table has this id.
func has_record(table: String, record_id: String) -> bool:
	return _tables.get(table, {}).has(record_id)


## Finds the table an id belongs to by its prefix ("" if unknown). Rejects signed or zero-padded numeric suffixes.
func table_of(record_id: String) -> String:
	for t in TABLES.keys():
		var pref: String = str(TABLES[t])
		if record_id.begins_with(pref) and _is_canonical_id_num(record_id.substr(pref.length())):
			return t
	return ""


## Any record by id regardless of table.
func lookup(record_id: String) -> Dictionary:
	var t: String = table_of(record_id)
	return {} if t == "" else get_record(t, record_id)


## All records of a table, in insertion order.
func all(table: String) -> Array:
	return _tables.get(table, {}).values()


## Number of records in a table.
func count(table: String) -> int:
	return _tables.get(table, {}).size()


## Records for which [param predicate] returns true.
func find(table: String, predicate: Callable) -> Array:
	var out: Array = []
	for r in _tables.get(table, {}).values():
		if predicate.call(r):
			out.append(r)
	return out


## Case-insensitive name search across a table (matches with or without diacritics stripped).
func search(table: String, text: String) -> Array:
	var needle: String = fold(text)
	return find(table, func(r): return fold(_str_field(r, "name")).contains(needle) or _str_field(r, "id") == text)


## Removes a record (items consumed, etc.). Fails closed with an error on unknown tables.
func remove(table: String, record_id: String) -> void:
	if not TABLES.has(table):
		push_error("WorldDB.remove: unknown table %s" % table)
		return
	if table == "items" and _ix_on:
		_ix_drop(record_id)
		_ord.erase(record_id)
	elif table == "ties":
		_note_tie_remove(record_id)
	elif table == "events":
		_unindex_event(record_id)
	_tables[table].erase(record_id)
	if table == "people":
		_living.erase(record_id)
		if _kids_on:
			_kids_drop(record_id)


# --- Items ------------------------------------------------------------------------

## Items owned by an entity id, in table order (read from the owner index).
## Bounded to at most one rebuild retry so corrupted keys or cyclic ownership can never recurse unboundedly.
func items_of(owner_id: String) -> Array:
	if not _ix_on:
		_build_owner_index()
	for _attempt in 2:
		var ids: Array = Dictionary(_owner_ix.get(owner_id, {})).keys()
		if ids.size() > 1:
			ids.sort_custom(func(a, b): return int(_ord.get(a, 0)) < int(_ord.get(b, 0)))
		var out: Array = []
		var stale: bool = false
		var seen: Dictionary = {}
		for iid in ids:
			var sid: String = str(iid)
			if seen.has(sid):
				continue
			seen[sid] = true
			var r: Dictionary = get_record("items", sid)
			if r.is_empty() or _str_field(r, "owner_id") != owner_id:   # an owner set by hand: rebuild and answer once
				stale = true
				break
			out.append(r)
		if not stale:
			return out
		if _attempt == 0:
			_build_owner_index()
	return []


func _build_owner_index() -> void:
	_owner_ix = {}
	_item_owner_of = {}
	_ord = {}
	_ord_next = 0
	for key in _tables.items:
		var r: Variant = _tables.items[key]
		if not (r is Dictionary):
			continue
		var rid: String = str(key)
		_ord[rid] = _ord_next
		_ord_next += 1
		_ix_set(rid, _str_field(r as Dictionary, "owner_id"))
	_ix_on = true


## Sets stored item [param item]'s owner to [param owner_id] and keeps the owner index in step (no other field changes;
## [method give_item] also clears Lost).
func set_owner(item: Dictionary, owner_id: String) -> void:
	var iid: String = _str_field(item, "id")
	if _ix_on and iid != "":
		_ix_drop(iid)
		if _tables.items.has(iid):
			_ix_set(iid, owner_id)
	item["owner_id"] = owner_id


func _ix_set(item_id: String, owner: String) -> void:
	if not _ord.has(item_id):
		_ord[item_id] = _ord_next
		_ord_next += 1
	if not _owner_ix.has(owner):
		_owner_ix[owner] = {}
	_owner_ix[owner][item_id] = true
	_item_owner_of[item_id] = owner


func _ix_drop(item_id: String) -> void:
	if _item_owner_of.has(item_id):
		var prev_owner: String = str(_item_owner_of[item_id])
		_item_owner_of.erase(item_id)
		if _owner_ix.has(prev_owner):
			_owner_ix[prev_owner].erase(item_id)
			if Dictionary(_owner_ix[prev_owner]).is_empty():
				_owner_ix.erase(prev_owner)
		return
	var old: Dictionary = get_record("items", item_id)
	if old.is_empty():
		return
	var o: String = _str_field(old, "owner_id")
	if _owner_ix.has(o):
		_owner_ix[o].erase(item_id)
		if Dictionary(_owner_ix[o]).is_empty():
			_owner_ix.erase(o)


## Sets an item's owner (transfer). Returns false if the item is missing.
func give_item(item_id: String, owner_id: String) -> bool:
	var item: Dictionary = get_record("items", item_id)
	if item.is_empty():
		return false
	set_owner(item, owner_id)
	if table_of(owner_id) != "places":   # a person or a market takes it: it is no longer Lost (rule 14 decay)
		item.erase("lost")
		item.erase("lost_since")
	return true


## Moves a dead person's items (item-database.md rule 14): unbound items go to [param killer_id] if there is one,
## else to [param heir_id] (a close relationship or the sect successor: see Inheritance), else they are Lost at
## [param place_id]; bound items are always Lost there. The system resolving the death calls this. Clears the dead
## person's `equipped` list. Returns the ids moved.
func items_on_death(person_id: String, place_id: String, killer_id: String = "", heir_id: String = "") -> Array:
	var moved: Array = []
	var taker: String = killer_id if killer_id != "" else heir_id
	for item in items_of(person_id):
		var to_taker: bool = taker != "" and not bool(item.get("bound", false))
		set_owner(item, taker if to_taker else place_id)
		item.erase("lost")
		item.erase("lost_since")
		if not to_taker:
			item["lost"] = true
		moved.append(_str_field(item, "id"))
	var person: Dictionary = get_record("people", person_id)
	if not person.is_empty():
		person["equipped"] = []
		person["equip_slots"] = {}
	return moved


# --- Ties -------------------------------------------------------------------------

## NPC Relationships: the tie records person [param person_id] is part of, in record-id order (a fresh Array).
func ties_of(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var ids: Array = Dictionary(_tie_ix.get(person_id, {})).keys()
	if ids.size() > 1:
		ids.sort_custom(func(x, y):
			var sx: String = str(x)
			var sy: String = str(y)
			var nx: int = int(sx.substr(1)) if sx.length() > 1 and sx.substr(1).is_valid_int() else 0
			var ny: int = int(sy.substr(1)) if sy.length() > 1 and sy.substr(1).is_valid_int() else 0
			return nx < ny if nx != ny else sx < sy
		)
	var out: Array = []
	for rid in ids:
		var rec: Dictionary = get_record("ties", str(rid))
		if not rec.is_empty():
			out.append(rec)
	return out


## [method ties_of] in no set order (faster; for passes whose result does not depend on the order).
func ties_of_any(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var out: Array = []
	for rid in Dictionary(_tie_ix.get(person_id, {})):
		var rec: Dictionary = get_record("ties", str(rid))
		if not rec.is_empty():
			out.append(rec)
	return out


## The living people whose parent is [param parent_id] (Families; NPC Relationships rule 13's children). Uses the same
## omitted-alive default (true) as [method living]. The index is built lazily and kept in step by [method note_child],
## [method add], [method put], and [method remove].
func children_of(parent_id: String) -> Array:
	if not _kids_on:
		_build_kids_index()
	var out: Array = []
	for k in _kids_ix.get(parent_id, []):
		var cid: String = str(k)
		var p: Dictionary = get_record("people", cid)
		if not p.is_empty() and bool(p.get("alive", true)):
			out.append(cid)
	return out


## Families.link: [param child_id] is now [param parent_id]'s child (evicting any prior parent bucket when reparented).
func note_child(parent_id: String, child_id: String) -> void:
	if not _kids_on or child_id == "":
		return
	_kids_set(child_id, parent_id)


func _build_kids_index() -> void:
	_kids_ix = {}
	_parent_of = {}
	for key in _tables.get("people", {}):
		var p: Variant = _tables.people[key]
		if not (p is Dictionary):
			continue
		var par: String = _str_field(p as Dictionary, "parent_id")
		if par != "":
			var cid: String = str(key)
			if not _kids_ix.has(par):
				_kids_ix[par] = []
			_kids_ix[par].append(cid)
			_parent_of[cid] = par
	_kids_on = true


func _kids_set(child_id: String, parent_id: String) -> void:
	if _parent_of.has(child_id):
		var old_parent: String = str(_parent_of[child_id])
		if old_parent == parent_id:
			if parent_id != "":
				if not _kids_ix.has(parent_id):
					_kids_ix[parent_id] = []
				if not Array(_kids_ix[parent_id]).has(child_id):
					_kids_ix[parent_id].append(child_id)
			return
		_kids_drop(child_id)
	if parent_id != "":
		if not _kids_ix.has(parent_id):
			_kids_ix[parent_id] = []
		if not Array(_kids_ix[parent_id]).has(child_id):
			_kids_ix[parent_id].append(child_id)
		_parent_of[child_id] = parent_id


func _kids_drop(child_id: String) -> void:
	if not _parent_of.has(child_id):
		return
	var old_parent: String = str(_parent_of[child_id])
	_parent_of.erase(child_id)
	if _kids_ix.has(old_parent):
		var bucket: Array = _kids_ix[old_parent]
		bucket.erase(child_id)
		if bucket.is_empty():
			_kids_ix.erase(old_parent)


## The tie record between [param a] and [param b], or an empty Dictionary.
func tie_between(a: String, b: String) -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	var rid: String = str(_tie_pair.get(tie_key(a, b), ""))
	return {} if rid == "" else get_record("ties", rid)


## The hook index (NPC Relationships rule 15a): the records holding sư đồ or đạo lữ, in the order they joined the
## index (table order after a load); the hook pass writes per person, so the order changes no result.
func hook_ties() -> Array:
	if not _tie_on:
		_build_tie_index()
	var out: Array = []
	for rid in _tie_hook:
		var rec: Dictionary = get_record("ties", str(rid))
		if not rec.is_empty():
			out.append(rec)
	return out


## The pair key of a tie record: the two ids, the lower first.
static func tie_key(a: String, b: String) -> String:
	return "%s|%s" % ([a, b] if a < b else [b, a])


## NPC Relationships rule 15a, incremental hook pass: marks [param pid]'s master and đạo lữ rows for a recompute (a
## realm or a place changed). Records with sư đồ or đạo lữ mark both people whenever they are written or dropped,
## even before the tie index has been lazily warmed.
func mark_hook_dirty(pid: String) -> void:
	if pid != "":
		_hook_dirty[pid] = true


## The people marked since the last call (and clears the marks).
func take_hook_dirty() -> Array:
	var out: Array = _hook_dirty.keys()
	_hook_dirty = {}
	return out


static func _is_hook_tie(r: Dictionary) -> bool:
	var pin: Variant = r.get("pin", null)
	if not (pin is Dictionary):
		return false
	var pd: Dictionary = pin
	return pd.has("su_do") or pd.has("dao_lu")


func _mark_hook_endpoints(a: String, b: String) -> void:
	if a != "":
		_hook_dirty[a] = true
	if b != "":
		_hook_dirty[b] = true


func _note_tie_write(rid: String, record: Dictionary) -> void:
	if _tie_on:
		_tie_drop(rid, true)
		_tie_set(rid, record, true)
		return
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		if bool(prev[2]):
			_mark_hook_endpoints(str(prev[0]), str(prev[1]))
	else:
		var old: Dictionary = get_record("ties", rid)
		if not old.is_empty() and _is_hook_tie(old):
			_mark_hook_endpoints(_str_field(old, "a"), _str_field(old, "b"))
	var a: String = _str_field(record, "a")
	var b: String = _str_field(record, "b")
	var is_hook: bool = _is_hook_tie(record)
	if is_hook:
		_mark_hook_endpoints(a, b)
	_tie_meta[rid] = [a, b, is_hook]


func _note_tie_remove(rid: String) -> void:
	if _tie_on:
		_tie_drop(rid, true)
		return
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		if bool(prev[2]):
			_mark_hook_endpoints(str(prev[0]), str(prev[1]))
		_tie_meta.erase(rid)
		return
	var old: Dictionary = get_record("ties", rid)
	if not old.is_empty() and _is_hook_tie(old):
		_mark_hook_endpoints(_str_field(old, "a"), _str_field(old, "b"))


# Pure read rebuild: never mutates _hook_dirty so post-load reads do not trigger a dirty-all storm (AC-WD-10b).
func _build_tie_index() -> void:
	_tie_ix = {}
	_tie_pair = {}
	_tie_hook = {}
	_tie_meta = {}
	for key in _tables.ties:
		var r: Variant = _tables.ties[key]
		if not (r is Dictionary):
			continue
		_tie_set(str(key), r as Dictionary, false)
	_tie_on = true


func _tie_set(rid: String, r: Dictionary, mark_dirty: bool = true) -> void:
	var a: String = _str_field(r, "a")
	var b: String = _str_field(r, "b")
	for pid in [a, b]:
		if pid == "":
			continue
		if not _tie_ix.has(pid):
			_tie_ix[pid] = {}
		_tie_ix[pid][rid] = true
	if a != "" or b != "":
		_tie_pair[tie_key(a, b)] = rid
	var is_hook: bool = _is_hook_tie(r)
	if is_hook:
		_tie_hook[rid] = true
		if mark_dirty:
			_mark_hook_endpoints(a, b)
	_tie_meta[rid] = [a, b, is_hook]


func _tie_drop(rid: String, mark_dirty: bool = true) -> void:
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		var old_a: String = str(prev[0])
		var old_b: String = str(prev[1])
		var old_hook: bool = bool(prev[2])
		_tie_meta.erase(rid)
		for pid in [old_a, old_b]:
			if pid != "" and _tie_ix.has(pid):
				_tie_ix[pid].erase(rid)
				if Dictionary(_tie_ix[pid]).is_empty():
					_tie_ix.erase(pid)
		if old_a != "" or old_b != "":
			var pk: String = tie_key(old_a, old_b)
			if str(_tie_pair.get(pk, "")) == rid:
				_tie_pair.erase(pk)
		if old_hook and mark_dirty:
			_mark_hook_endpoints(old_a, old_b)
		_tie_hook.erase(rid)
		return
	var old: Dictionary = get_record("ties", rid)
	if old.is_empty():
		return
	var oa: String = _str_field(old, "a")
	var ob: String = _str_field(old, "b")
	for pid in [oa, ob]:
		if pid != "" and _tie_ix.has(pid):
			_tie_ix[pid].erase(rid)
			if Dictionary(_tie_ix[pid]).is_empty():
				_tie_ix.erase(pid)
	if oa != "" or ob != "":
		var pk2: String = tie_key(oa, ob)
		if str(_tie_pair.get(pk2, "")) == rid:
			_tie_pair.erase(pk2)
	if _tie_hook.has(rid) and mark_dirty:
		_mark_hook_endpoints(oa, ob)
	_tie_hook.erase(rid)


# --- Events -----------------------------------------------------------------------

## Appends a history/story event and indexes it by every unique non-empty participant, place and item.
## [param data] is deep-copied so post-call caller mutations cannot rewrite stored history.
func log_event(year: int, season: int, type: String, text: String, people: Array, places: Array, items: Array, data: Dictionary = {}) -> String:
	var rec := {
		"year": year, "season": season, "type": type, "text": text,
		"people": people.duplicate(true), "places": places.duplicate(true), "items": items.duplicate(true),
		"data": data.duplicate(true),
	}
	var eid: String = add("events", rec)
	_index_event_refs(eid, people, places, items)
	event_logged.emit(eid)
	return eid


## Events mentioning an entity, oldest first.
func events_of(entity_id: String) -> Array:
	var out: Array = []
	for eid in _event_index.get(entity_id, []):
		var e: Dictionary = get_record("events", str(eid))
		if not e.is_empty():
			out.append(e)
	return out


## The most recent [param n] events overall.
func recent_events(n: int) -> Array:
	var all_events: Array = all("events")
	return all_events.slice(maxi(0, all_events.size() - n))


## Removes matching event records from the events table and cleans all tombstones from `_event_index`
## (erasing emptied entity buckets). Never modifies `ties` records or their cause payloads (ADR-0011, ADR-0014).
## Returns the exact number of event records pruned.
func prune_events(event_ids: Array) -> int:
	if event_ids.is_empty():
		return 0
	var events_tbl: Dictionary = _tables.events
	var pruned_set: Dictionary = {}
	var affected_entities: Dictionary = {}
	var pruned_count: int = 0
	for raw_id in event_ids:
		if raw_id == null:
			continue
		var eid: String = str(raw_id)
		if eid == "" or pruned_set.has(eid):
			continue
		if not events_tbl.has(eid):
			continue
		var ev: Variant = events_tbl[eid]
		if ev is Dictionary:
			var ed: Dictionary = ev
			for field in ["people", "places", "items"]:
				var refs: Variant = ed.get(field, null)
				if refs is Array:
					for r in refs:
						if r != null:
							var ref_s: String = str(r)
							if ref_s != "":
								affected_entities[ref_s] = true
		events_tbl.erase(eid)
		pruned_set[eid] = true
		pruned_count += 1
	if pruned_count == 0:
		return 0
	for ent_id in affected_entities:
		if not _event_index.has(ent_id):
			continue
		var bucket: Array = _event_index[ent_id]
		var kept: Array = []
		for raw_eid in bucket:
			var bid: String = str(raw_eid)
			if not pruned_set.has(bid) and events_tbl.has(bid):
				kept.append(bid)
		if kept.is_empty():
			_event_index.erase(ent_id)
		else:
			_event_index[ent_id] = kept
	return pruned_count


# --- Serialization ----------------------------------------------------------------

## Whole database as a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	return {"tables": _tables.duplicate(true), "next_id": _next_id.duplicate()}


## Restores from [method to_dict] output and rebuilds the event index.
## Defaults [param copy_tables] to true so caller mutations after restoration cannot alias live records;
## disk-load paths owning freshly parsed JSON may pass false to avoid peak RAM duplication (ADR-0011 D4).
## Validates every table and record is a Dictionary before populating `_tables`.
static func from_dict(d: Dictionary, copy_tables: bool = true) -> WorldDB:
	var db := WorldDB.new()
	var raw_tables_v: Variant = d.get("tables", null)
	if raw_tables_v != null and not (raw_tables_v is Dictionary):
		push_error("WorldDB.from_dict: 'tables' must be a Dictionary")
	elif raw_tables_v is Dictionary:
		var raw_tables: Dictionary = raw_tables_v
		var validated: Dictionary = {}
		for t in TABLES.keys():
			if not raw_tables.has(t):
				validated[t] = {}
				continue
			var raw_tbl_v: Variant = raw_tables[t]
			if not (raw_tbl_v is Dictionary):
				push_error("WorldDB.from_dict: table '%s' must be a Dictionary" % t)
				validated[t] = {}
				continue
			var raw_tbl: Dictionary = raw_tbl_v
			var has_invalid_rec: bool = false
			for k in raw_tbl:
				if not (raw_tbl[k] is Dictionary):
					push_error("WorldDB.from_dict: non-Dictionary record '%s' in table '%s'" % [str(k), t])
					has_invalid_rec = true
			if not has_invalid_rec:
				validated[t] = raw_tbl.duplicate(true) if copy_tables else raw_tbl
			else:
				var clean: Dictionary = {}
				for k in raw_tbl:
					if raw_tbl[k] is Dictionary:
						clean[k] = (raw_tbl[k] as Dictionary).duplicate(true) if copy_tables else raw_tbl[k]
				validated[t] = clean
		for t in TABLES.keys():
			db._tables[t] = validated[t]
	db._living_ok = false   # rebuilt lazily on first use, as are owner, tie and kids indexes
	db._ix_on = false
	db._tie_on = false
	db._kids_on = false
	db._hook_dirty = {}
	var nid_v: Variant = d.get("next_id", {})
	var nid: Dictionary = nid_v if nid_v is Dictionary else {}
	for t in TABLES.keys():
		var nv: Variant = nid.get(t, 1)
		if nv is int or nv is float:
			db._next_id[t] = maxi(1, int(nv))
		elif nv is String and (nv as String).is_valid_int():
			db._next_id[t] = maxi(1, (nv as String).to_int())
		else:
			db._next_id[t] = 1
	for key in db._tables.ties:
		var tr: Variant = db._tables.ties[key]
		if tr is Dictionary and _is_hook_tie(tr as Dictionary):
			var td: Dictionary = tr
			db._tie_meta[str(key)] = [_str_field(td, "a"), _str_field(td, "b"), true]
	for key in db._tables.events:
		var ev: Variant = db._tables.events[key]
		if not (ev is Dictionary):
			continue
		var ed: Dictionary = ev
		var p_arr: Array = ed.get("people", []) if ed.get("people", null) is Array else []
		var l_arr: Array = ed.get("places", []) if ed.get("places", null) is Array else []
		var i_arr: Array = ed.get("items", []) if ed.get("items", null) is Array else []
		db._index_event_refs(str(key), p_arr, l_arr, i_arr)
	return db


func _index_event_refs(event_id: String, people: Array, places: Array, items: Array) -> void:
	if event_id == "":
		return
	var seen: Dictionary = {}
	for arr in [people, places, items]:
		for raw_ref in arr:
			if raw_ref == null:
				continue
			var ref: String = str(raw_ref)
			if ref == "" or seen.has(ref):
				continue
			seen[ref] = true
			_index_event(ref, event_id)


func _index_event(entity_id: String, event_id: String) -> void:
	if entity_id == "" or event_id == "":
		return
	if not _event_index.has(entity_id):
		_event_index[entity_id] = []
	var bucket: Array = _event_index[entity_id]
	if bucket.is_empty() or str(bucket[bucket.size() - 1]) != event_id:
		bucket.append(event_id)


func _unindex_event(event_id: String) -> void:
	var ev: Dictionary = get_record("events", event_id)
	if ev.is_empty():
		return
	var seen: Dictionary = {}
	for field in ["people", "places", "items"]:
		var refs: Variant = ev.get(field, null)
		if not (refs is Array):
			continue
		for raw_ref in refs:
			if raw_ref == null:
				continue
			var ref: String = str(raw_ref)
			if ref == "" or seen.has(ref):
				continue
			seen[ref] = true
			if _event_index.has(ref):
				var bucket: Array = _event_index[ref]
				bucket.erase(event_id)
				if bucket.is_empty():
					_event_index.erase(ref)


func _bump_next_id(table: String, rid: String) -> void:
	var pref: String = str(TABLES.get(table, ""))
	if pref == "" or not rid.begins_with(pref):
		return
	var suffix: String = rid.substr(pref.length())
	if _is_canonical_id_num(suffix):
		var n: int = suffix.to_int()
		if n >= int(_next_id.get(table, 1)):
			_next_id[table] = n + 1


static func _is_canonical_id_num(s: String) -> bool:
	var n: int = s.length()
	if n == 0 or n > 15:
		return false
	if n > 1 and s.unicode_at(0) == 48:
		return false
	for i in n:
		var c: int = s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return true


static func _str_field(d: Dictionary, key: String) -> String:
	var v: Variant = d.get(key, null)
	return "" if v == null else str(v)


## Lower-case text with Vietnamese diacritics removed, for forgiving search.
## Delegates to [method TextNorm.fold] (kept for backward compatibility).
static func fold(text: String) -> String:
	return _TextNorm.fold(text)
