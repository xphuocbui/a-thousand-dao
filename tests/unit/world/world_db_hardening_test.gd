extends DaoTestSuite
## Track 2A Lane 4: WorldDB P0 hardening verification per design/gdd/world-database.md,
## ADR-0011 (Save Format & WorldDB Persistence), and ADR-0014 (World Scale & Simulation Budget).


func _make_hook_db() -> WorldDB:
	var db := WorldDB.new()
	for i in range(1, 7):
		db.put("people", {"id": "p%d" % i, "alive": true, "name": "Person %d" % i})
	db.add("ties", {"id": "t1", "a": "p1", "b": "p2", "pin": {"su_do": "p1"}})
	db.add("ties", {"id": "t2", "a": "p3", "b": "p4", "pin": {"dao_lu": true}})
	db.add("ties", {"id": "t3", "a": "p5", "b": "p6", "pin": {"kin": true}})
	return db


func test_build_tie_index_is_pure_read_and_preserves_pre_warmup_marks_ac_wd_10b() -> void:
	var src := _make_hook_db()
	var dump: Dictionary = src.to_dict()

	# (a) First tie reads after from_dict() must NEVER write _hook_dirty (no dirty-all storm).
	var db := WorldDB.from_dict(dump)
	assert_eq(db.hook_ties().size(), 2, "two hook ties rebuilt lazily")
	assert_eq(db.ties_of("p1").size(), 1, "ties_of works after pure rebuild")
	assert_false(db.tie_between("p3", "p4").is_empty(), "tie_between works after pure rebuild")
	assert_eq(db.take_hook_dirty(), [], "reads after from_dict must leave _hook_dirty empty")

	# (b) Explicit mark_hook_dirty() before warm-up must survive _build_tie_index().
	var db2 := WorldDB.from_dict(dump)
	db2.mark_hook_dirty("p6")
	assert_eq(db2.hook_ties().size(), 2, "warm-up after mark_hook_dirty")
	assert_eq(db2.take_hook_dirty(), ["p6"], "pre-warm-up mark survives pure rebuild")
	assert_eq(db2.take_hook_dirty(), [], "take_hook_dirty clears marks")


func test_pre_warmup_hook_tie_mutations_mark_hook_dirty_ac_wd_10b() -> void:
	var dump: Dictionary = _make_hook_db().to_dict()

	# (a) remove("ties", tid) before any tie read marks both endpoints.
	var db_rm := WorldDB.from_dict(dump)
	db_rm.remove("ties", "t1")
	var dirty_rm: Array = db_rm.take_hook_dirty()
	dirty_rm.sort()
	assert_eq(dirty_rm, ["p1", "p2"], "pre-warm-up remove marks su_do endpoints")

	# (b) unpin via duplicate + put before any tie read marks both endpoints.
	var db_put := WorldDB.from_dict(dump)
	var copy: Dictionary = db_put.get_record("ties", "t2").duplicate(true)
	copy["pin"] = {}
	db_put.put("ties", copy)
	var dirty_put: Array = db_put.take_hook_dirty()
	dirty_put.sort()
	assert_eq(dirty_put, ["p3", "p4"], "pre-warm-up unpin put marks dao_lu endpoints")

	# (c) live-dict in-place unpin + put before any tie read STILL marks both endpoints.
	var db_live := WorldDB.from_dict(dump)
	var live_t: Dictionary = db_live.get_record("ties", "t1")
	live_t["pin"] = {}
	db_live.put("ties", live_t)
	var dirty_live: Array = db_live.take_hook_dirty()
	dirty_live.sort()
	assert_eq(dirty_live, ["p1", "p2"], "pre-warm-up live-dict unpin still marks old endpoints")

	# (d) pre-warm-up add of a new hook tie marks both endpoints; non-hook kin tie marks nobody.
	var db_add := WorldDB.from_dict(dump)
	db_add.add("ties", {"a": "p5", "b": "p6", "pin": {"kin": true}})
	db_add.remove("ties", "t3")
	assert_eq(db_add.take_hook_dirty(), [], "non-hook ties never mark _hook_dirty")
	db_add.add("ties", {"a": "p2", "b": "p5", "pin": {"su_do": "p2"}})
	var dirty_add: Array = db_add.take_hook_dirty()
	dirty_add.sort()
	assert_eq(dirty_add, ["p2", "p5"], "pre-warm-up hook add marks endpoints")


func test_live_dict_put_and_remove_prevent_ord_crash_and_ghosts_ac_wd_18b() -> void:
	var db := WorldDB.new()
	var i1: String = db.add("items", {"owner_id": "p1", "name": "Sword"})
	var i2: String = db.add("items", {"owner_id": "p1", "name": "Bottle"})
	var i3: String = db.add("items", {"owner_id": "p1", "name": "Manual"})
	var t1: String = db.add("ties", {"a": "p1", "b": "p2", "pin": {"su_do": "p1"}})

	# Warm both indexes and drain warm-up state.
	assert_eq(db.items_of("p1").size(), 3, "owner index warmed")
	assert_eq(db.ties_of("p1").size(), 1, "tie index warmed")
	db.take_hook_dirty()

	# Mutate live item dict in place -> put() -> remove(), then read old owner (must not crash _ord[a]).
	var it: Dictionary = db.get_record("items", i1)
	it["owner_id"] = "p3"
	db.put("items", it)
	assert_eq(db.items_of("p1").map(func(x): return str(x.id)), [i2, i3], "old owner has no ghost after live put")
	assert_eq(db.items_of("p3").map(func(x): return str(x.id)), [i1], "new owner sees moved item")
	db.remove("items", i1)
	assert_eq(db.items_of("p1").map(func(x): return str(x.id)), [i2, i3], "no _ord crash on old owner after remove")
	assert_eq(db.items_of("p3"), [], "new owner bucket cleared after remove")

	# Out-of-band live mutation followed directly by remove() must also leave old owner clean.
	db.get_record("items", i2)["owner_id"] = "p9"
	db.remove("items", i2)
	assert_eq(db.items_of("p1").map(func(x): return str(x.id)), [i3], "out-of-band mutation + remove leaves no ghost")

	# Mutate live tie dict in place (endpoint + pin) -> put().
	var live_tie: Dictionary = db.tie_between("p1", "p2")
	live_tie["b"] = "p4"
	live_tie["pin"] = {}
	db.put("ties", live_tie)
	assert_eq(db.ties_of("p2"), [], "old endpoint p2 has zero ghost ties")
	assert_eq(db.ties_of_any("p2"), [], "ties_of_any(p2) has zero ghosts")
	assert_true(db.tie_between("p1", "p2").is_empty(), "old pair key evicted")
	assert_eq(str(db.tie_between("p1", "p4").get("id", "")), t1, "new pair key indexed")
	assert_eq(db.hook_ties(), [], "unpinned tie removed from hook index")
	var dirty: Array = db.take_hook_dirty()
	dirty.sort()
	assert_eq(dirty, ["p1", "p2"], "old hook endpoints marked dirty on live-dict unpin/retarget")


func test_items_of_cyclic_containment_and_mismatched_key_terminate_cleanly() -> void:
	var db := WorldDB.new()
	var i1: String = db.add("items", {"owner_id": ""})
	db.set_owner(db.get_record("items", i1), i1)   # self-referential containment
	var i2: String = db.add("items", {"owner_id": ""})
	var i3: String = db.add("items", {"owner_id": ""})
	db.set_owner(db.get_record("items", i2), i3)
	db.set_owner(db.get_record("items", i3), i2)   # 2-cycle containment
	assert_eq(db.items_of(i1).map(func(x): return str(x.id)), [i1], "self-owned item terminates")
	assert_eq(db.items_of(i2).map(func(x): return str(x.id)), [i3], "cycle member 1 terminates")
	assert_eq(db.items_of(i3).map(func(x): return str(x.id)), [i2], "cycle member 2 terminates")

	# Inject mismatched table key vs record.id directly (previously caused infinite recursion).
	db._tables["items"]["corrupt_key"] = {"id": "i9999", "owner_id": "p1"}
	db._ix_on = false
	var res: Array = db.items_of("p1")
	assert_eq(res.size(), 1, "mismatched key terminates without stack overflow")


func test_malformed_records_and_invalid_table_ops_fail_closed_ac_wd_02b() -> void:
	var db := WorldDB.new()
	db.add("people", {"name": "A"})
	db.add("people", {"name": "B"})

	# Invalid table / missing-id writes fail closed without crashing.
	assert_eq(db.add("unknown_table", {}), "", "add on unknown table returns empty string")
	db.put("unknown_table", {"id": "p1"})
	db.put("people", {"name": "no_id"})
	db.put("people", {"id": ""})
	db.remove("unknown_table", "p1")
	assert_eq(db.count("people"), 2, "people count unchanged after invalid ops")

	# Malformed records lacking 'id' never crash index rebuilds or helpers.
	db._tables["people"]["p_bad"] = {"name": "Nameless", "parent_id": "p1"}
	db._tables["items"]["i_bad"] = {"owner_id": "p1"}
	db._tables["ties"]["t_bad"] = {"a": "p1", "b": "p2", "pin": {"su_do": "p1"}}
	db._tables["events"]["e_bad"] = {"people": ["p1"], "places": [], "items": []}
	db._living_ok = false
	db._ix_on = false
	db._tie_on = false
	db._kids_on = false
	assert_eq(db.living().size(), 3, "living rebuild handles record missing id")
	assert_eq(db.items_of("p1").size(), 1, "items_of rebuild handles record missing id")
	assert_eq(db.items_on_death("p1", "l1"), [""], "items_on_death safely converts missing id to empty string")
	assert_eq(db.children_of("p1"), ["p_bad"], "children_of rebuild handles record missing id")
	assert_eq(db.ties_of("p1").size(), 1, "ties_of rebuild handles record missing id")
	var reloaded := WorldDB.from_dict(db.to_dict())
	assert_eq(reloaded.events_of("p1").size(), 1, "from_dict event index handles record missing id")

	# table_of() rejects signed and zero-padded numbers while keeping canonical numeric ids.
	assert_eq(db.table_of("p0"), "people", "p0 valid")
	assert_eq(db.table_of("p42"), "people", "p42 valid")
	assert_eq(db.table_of("p-1"), "", "signed negative rejected")
	assert_eq(db.table_of("p+1"), "", "signed positive rejected")
	assert_eq(db.table_of("p007"), "", "zero-padded rejected")


func test_preassigned_numeric_id_advances_next_id_ac_wd_19() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p5", "name": "PreAssignedPut"})
	assert_eq(db.add("people", {"name": "AutoAfterPut"}), "p6", "put(p5) advances next_id to p6")

	db.add("provinces", {"id": "v1", "name": "Prov1"})
	db.add("provinces", {"id": "v12", "name": "Prov12"})
	assert_eq(db.add("provinces", {"name": "AutoProv"}), "v13", "add(v12) advances next_id to v13")
	assert_eq(str(db.get_record("provinces", "v1").get("name", "")), "Prov1", "v1 preserved intact")

	# Custom non-numeric and signed IDs must NOT disturb numeric auto-ID sequence.
	assert_eq(db.add("people", {"id": "p_custom", "name": "Custom"}), "p_custom", "custom id preserved")
	db.put("people", {"id": "p-99", "name": "Signed"})
	assert_eq(db.add("people", {"name": "NextAuto"}), "p7", "non-canonical ids do not bump next_id")


func test_children_of_unifies_alive_default_and_cleans_kids_ix_ac_wd_11b() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p1", "alive": true})
	db.put("people", {"id": "p2", "parent_id": "p1"})                  # omitted alive -> true (matches living())
	db.put("people", {"id": "p3", "parent_id": "p1", "alive": true})
	db.put("people", {"id": "p4", "parent_id": "p1", "alive": false})
	db.put("people", {"id": "p5", "parent_id": null, "alive": true})   # explicit null must not stringify to "<null>"
	db.put("people", {"id": "p8", "alive": true})
	db.put("people", {"id": "p9", "alive": true})

	var kids0: Array = db.children_of("p1")
	kids0.sort()
	assert_eq(kids0, ["p2", "p3"], "omitted alive treated as living, matching living()")
	assert_eq(db.children_of("<null>"), [], "parent_id: null does not pollute '<null>' bucket")

	# Removing p3 evicts it from p1's bucket, even if later re-inserted under p8.
	db.remove("people", "p3")
	assert_eq(db.children_of("p1"), ["p2"], "removed child evicted from _kids_ix")
	db.put("people", {"id": "p3", "parent_id": "p8", "alive": true})
	assert_eq(db.children_of("p1"), ["p2"], "re-inserted p3 under p8 never reappears under p1")
	assert_eq(db.children_of("p8"), ["p3"], "p3 appears under p8")

	# Reparenting p2 via live-dict mutation + put() evicts p2 from p1 and moves to p9.
	var p2: Dictionary = db.get_record("people", "p2")
	p2["parent_id"] = "p9"
	db.put("people", p2)
	assert_eq(db.children_of("p1"), [], "reparented p2 removed from old parent p1")
	assert_eq(db.children_of("p9"), ["p2"], "reparented p2 appears under new parent p9")

	# note_child() also evicts prior parent when moving child.
	db.get_record("people", "p2")["parent_id"] = "p8"
	db.note_child("p8", "p2")
	assert_eq(db.children_of("p9"), [], "note_child evicts prior parent p9")
	var kids8: Array = db.children_of("p8")
	kids8.sort()
	assert_eq(kids8, ["p2", "p3"], "p2 moved cleanly under p8")


func test_log_event_deep_copies_data_and_dedups_event_index_ac_wd_12b() -> void:
	var db := WorldDB.new()
	var payload := {"amount": 10, "nested": {"tags": ["a"]}}
	var eid: String = db.log_event(300, 0, "test", "msg", ["p1", "p1", ""], ["p1", "l1", ""], ["l1", "i1"], payload)

	# Caller mutations after logging must never alter stored event data.
	payload["amount"] = 999
	payload["nested"]["tags"].append("tampered")
	var stored: Dictionary = db.get_record("events", eid)
	assert_eq(int(stored.data.amount), 10, "top-level data field isolated")
	assert_eq(stored.data.nested.tags, ["a"], "nested data array isolated")

	# Entity index must deduplicate refs and ignore empty strings.
	assert_eq(db.events_of("p1").size(), 1, "p1 indexed once despite appearing 3 times")
	assert_eq(db.events_of("l1").size(), 1, "l1 indexed once across places and items")
	assert_eq(db.events_of("i1").size(), 1, "i1 indexed once")
	assert_eq(db.events_of(""), [], "empty ref never indexed")

	# Reloading via from_dict() preserves deduplication and empty-ref filtering.
	var reloaded := WorldDB.from_dict(db.to_dict())
	assert_eq(reloaded.events_of("p1").size(), 1, "reloaded p1 indexed once")
	assert_eq(reloaded.events_of(""), [], "reloaded empty ref never indexed")


func test_from_dict_deep_copies_and_validates_structure_ac_wd_13b() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p1", "name": "Original", "alive": true, "meta": {"rank": 1}})
	var dump: Dictionary = db.to_dict()

	# Default copy_tables = true isolates restored DB from post-load input mutations.
	var db_copy := WorldDB.from_dict(dump)
	dump["tables"]["people"]["p1"]["name"] = "Tampered"
	dump["tables"]["people"]["p1"]["meta"]["rank"] = 99
	assert_eq(str(db_copy.get_record("people", "p1").get("name", "")), "Original", "copy_tables=true isolates top-level fields")
	assert_eq(int(db_copy.get_record("people", "p1").meta.rank), 1, "copy_tables=true isolates nested dicts")

	# Explicit copy_tables = false succeeds and restores records cleanly.
	var dump2: Dictionary = db_copy.to_dict()
	var db_nocopy := WorldDB.from_dict(dump2, false)
	assert_eq(str(db_nocopy.get_record("people", "p1").get("name", "")), "Original", "copy_tables=false restores records")

	# Malformed tables and non-Dictionary records are validated and skipped safely.
	var bad_dump := {
		"tables": {
			"people": "not_a_dict",
			"items": {
				"i1": 12345,
				"i2": {"id": "i2", "owner_id": "p1"},
			},
			"events": {
				"e1": "corrupt_event",
				"e2": {"id": "e2", "people": ["p1"], "places": [], "items": []},
			},
		},
		"next_id": {"people": null, "items": "7"},
	}
	var db_bad := WorldDB.from_dict(bad_dump)
	assert_eq(db_bad.count("people"), 0, "non-dict table skipped cleanly")
	assert_eq(db_bad.count("items"), 1, "non-dict record skipped while valid record kept")
	assert_true(db_bad.has_record("items", "i2"), "valid item i2 preserved")
	assert_eq(db_bad.events_of("p1").size(), 1, "valid event e2 indexed")
	assert_eq(db_bad.take_hook_dirty(), [], "_hook_dirty starts empty after from_dict")
	assert_false(db_bad._living_ok, "_living_ok reset for lazy rebuild")
	assert_false(db_bad._ix_on, "_ix_on reset for lazy rebuild")
	assert_false(db_bad._tie_on, "_tie_on reset for lazy rebuild")
	assert_false(db_bad._kids_on, "_kids_on reset for lazy rebuild")


func test_prune_events_cleans_index_and_preserves_ties_ac_wd_16b() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p1", "alive": true})
	db.put("people", {"id": "p2", "alive": true})
	var e1: String = db.log_event(100, 0, "old_non_news", "old 1", ["p1", "p2"], ["l1"], [])
	var e2: String = db.log_event(101, 0, "old_news", "old 2", ["p2"], [], ["i1"], {"news": true})
	var e3: String = db.log_event(200, 0, "keep_news", "new 1", ["p1"], ["l1"], [], {"news": true})
	var e4: String = db.log_event(201, 0, "chronicle", "keep 2", ["p1"], [], [])

	# Tie record carrying rule 1b cause payload referencing pruned event e1.
	var cause_payload := {"kind": "event", "event": e1, "detail": "slain_kin"}
	db.add("ties", {
		"a": "p1", "b": "p2",
		"soft": {"kind": "enmity", "dir": {"p1": {"s": 5000, "set": 400, "cause": cause_payload.duplicate(true)}}},
	})

	# Prune e1 (duplicated in input) and e2, plus missing/empty ids.
	var pruned: int = db.prune_events([e1, e1, e2, "e9999", ""])
	assert_eq(pruned, 2, "prune_events returns exact count of removed events")
	assert_eq(db.count("events"), 2, "events table shrunk by pruned count")
	assert_false(db.has_record("events", e1), "e1 removed")
	assert_false(db.has_record("events", e2), "e2 removed")
	assert_true(db.has_record("events", e3) and db.has_record("events", e4), "surviving events intact")

	# _event_index tombstones removed and emptied entity buckets erased cleanly.
	assert_eq(db.events_of("p1").map(func(x): return str(x.id)), [e3, e4], "p1 retains only surviving events")
	assert_eq(db.events_of("l1").map(func(x): return str(x.id)), [e3], "l1 retains only e3")
	assert_eq(db.events_of("p2"), [], "p2 has no remaining events")
	assert_eq(db.events_of("i1"), [], "i1 has no remaining events")
	assert_false(db._event_index.has("p2"), "empty p2 bucket erased from _event_index")
	assert_false(db._event_index.has("i1"), "empty i1 bucket erased from _event_index")
	assert_eq(db._event_index["p1"], [e3, e4], "no tombstones left in p1 _event_index bucket")

	# Ties cause payload MUST remain completely untouched.
	var tie: Dictionary = db.tie_between("p1", "p2")
	assert_eq(tie.soft.dir["p1"].cause, cause_payload, "ties cause payload untouched by prune_events")


func _median_living_usec(db: WorldDB, batches: int = 7, calls_per_batch: int = 10) -> float:
	var samples: Array = []
	for _b in batches:
		var t0: int = Time.get_ticks_usec()
		for _c in calls_per_batch:
			var arr: Array = db.living()
			assert_eq(arr.size(), 5000, "living count remains 5000")
		samples.append(float(Time.get_ticks_usec() - t0) / float(calls_per_batch))
	samples.sort()
	return float(samples[batches / 2])


func test_living_dead_bloat_scaling_ac_wd_17() -> void:
	var db_clean := WorldDB.new()
	for i in 5000:
		db_clean.add("people", {"alive": true, "name": "L%d" % i})
	assert_eq(db_clean.living().size(), 5000, "warm clean world")

	var db_bloat := WorldDB.new()
	for i in 5000:
		db_bloat.add("people", {"alive": true, "name": "L%d" % i})
	for i in 14000:
		db_bloat.add("people", {"alive": false, "name": "D%d" % i})
	for i in 1000:
		var pid: String = db_bloat.add("people", {"alive": true, "name": "K%d" % i})
		db_bloat.get_record("people", pid)["alive"] = false
	assert_eq(db_bloat.count("people"), 20000, "5000 living + 15000 dead")
	assert_eq(db_bloat.living().size(), 5000, "warm bloated world prunes in-place deaths")

	var clean_us: float = _median_living_usec(db_clean)
	var bloat_us: float = _median_living_usec(db_bloat)
	var ratio: float = bloat_us / maxf(clean_us, 1.0)
	assert_true(ratio < 2.5, "living() dead-bloat ratio (L=5000, D=15000 vs D=0) must be < 2.5x; got %.2fx (%.1f us vs %.1f us)" % [ratio, bloat_us, clean_us])
