extends DaoTestSuite
## Unit & integration tests for [DebugConsole] (Paradox/CK3-style Backtick developer console)
## and its [MapScreen] + [FightScreen] modal gating integration.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _DebugConsole := preload("res://src/ui/debug/debug_console.gd")

static var _cached_fight_theme: Theme = null


static func _fight_theme(gd: GameData) -> Theme:
	if _cached_fight_theme == null:
		var hud: Dictionary = gd.file("ui_hud")
		_cached_fight_theme = RosewoodTheme.build(hud.get("theme", {})).theme
	return _cached_fight_theme


class _StubHost:
	extends Control
	var fight: FightScreen = null
	var audio: AudioManager = null
	var opened_screens: Array[String] = []
	var refreshed: int = 0
	var focused_places: Array[String] = []
	var shown_events: int = 0
	var last_fight_dto: Dictionary = {}
	var last_fight_situation: String = ""

	func debug_fight_screen() -> FightScreen:
		return fight

	func audio_manager() -> AudioManager:
		return audio

	func debug_open_fight(dto: Dictionary, situation: String) -> void:
		last_fight_dto = dto
		last_fight_situation = situation
		if fight != null:
			fight.open_fight(dto, situation)

	func debug_open_screen(screen_name: String) -> Dictionary:
		opened_screens.append(screen_name)
		return {"ok": true, "output": "Opened %s." % screen_name}

	func debug_show_pending_event() -> void:
		shown_events += 1

	func debug_focus_place(place_id: String) -> void:
		focused_places.append(place_id)

	func _refresh() -> void:
		refreshed += 1


func _make_harness() -> Dictionary:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(cached_small_session(4242))
	var host: _StubHost = auto_free(_StubHost.new())
	host.size = Vector2(1280, 720)
	add_child(host)

	var audio: AudioManager = auto_free(AudioManager.new())
	audio.configure(gd.file("audio_config") if gd.registry.has_file("audio_config") else {})
	host.add_child(audio)
	host.audio = audio

	var fs: FightScreen = auto_free(FightScreen.new())
	var hud: Dictionary = gd.file("ui_hud")
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(_fight_theme(gd), "", "")
	fs.set_audio_manager(audio)
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1280, 720)
	host.add_child(fs)
	host.fight = fs

	var console: _DebugConsole = auto_free(_DebugConsole.new())
	console.configure(host, func() -> GameSession: return s, gd)
	console.set_enabled(true)
	host.add_child(console)
	fs.modal_open_check = func() -> bool: return console.is_open()

	return {"gd": gd, "session": s, "host": host, "fight": fs, "audio": audio, "console": console}


static func _key_event(phys_key: Key, unicode_val: int = 0) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = phys_key
	ev.keycode = phys_key
	ev.unicode = unicode_val
	ev.pressed = true
	return ev


func test_help_clear_state_and_list_commands() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console

	var cmds: PackedStringArray = console.available_commands()
	for expected in ["help", "clear", "state", "open", "event", "fight", "vfx", "ward", "realm", "stones", "add_stones", "dao_points", "mastery_points", "heal", "tp", "flag", "advance", "audio", "give_item"]:
		assert_true(cmds.has(expected), "available_commands() contains '%s'" % expected)

	var r_help: Dictionary = console.execute("help")
	assert_true(r_help.ok, "help returns ok")
	assert_eq(r_help.cmd, "help", "help returns cmd")
	assert_true(str(r_help.output).contains("Combat & VFX/SFX"), "help groups commands by category")

	var r_help_one: Dictionary = console.execute("help vfx")
	assert_true(r_help_one.ok and str(r_help_one.output).contains("vfx <art_id"), "help <cmd> shows usage")

	var r_state: Dictionary = console.execute("state")
	assert_true(r_state.ok, "state returns ok")
	assert_true(str(r_state.output).contains("Player:"), "state prints player line")
	assert_true(str(r_state.output).contains("Clock:"), "state prints world clock")

	var r_whoami: Dictionary = console.execute("whoami")
	assert_true(r_whoami.ok and str(r_whoami.output).contains("Location:"), "whoami aliases state")

	var r_open_list: Dictionary = console.execute("open list")
	assert_true(r_open_list.ok and str(r_open_list.output).contains("dao_do") and str(r_open_list.output).contains("tribulation"), "open list lists valid screen targets")

	var r_ev_list: Dictionary = console.execute("event list")
	assert_true(r_ev_list.ok and str(r_ev_list.output).contains("[story]"), "event list searches stories and templates")

	var r_vfx_list: Dictionary = console.execute("vfx list")
	assert_true(r_vfx_list.ok and str(r_vfx_list.output).contains("of 668"), "vfx list covers all 668 arts")

	var r_tp_list: Dictionary = console.execute("tp list")
	assert_true(r_tp_list.ok and str(r_tp_list.output).contains("Places"), "tp list returns places")

	var r_clear: Dictionary = console.execute("clear")
	assert_true(r_clear.ok, "clear returns ok")
	assert_eq(console.log_text(), "", "clear empties console log")


func test_state_mutation_commands_stones_realm_heal_tp_flag_give_item_and_advance() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var s: GameSession = h.session
	var host: _StubHost = h.host

	# stones & add_stones
	var r_st: Dictionary = console.execute("stones 5000")
	assert_true(r_st.ok, "stones sets exact amount")
	assert_eq(s.player.linh_thach, 5000, "player.linh_thach set to 5000")
	var r_add: Dictionary = console.execute("add_stones 250")
	assert_true(r_add.ok, "add_stones adds delta")
	assert_eq(s.player.linh_thach, 5250, "player.linh_thach incremented to 5250")

	# realm
	var r_rlm: Dictionary = console.execute("realm 3 2")
	assert_true(r_rlm.ok, "realm 3 2 succeeds")
	assert_eq(s.player.realm_index, 2, "realm 3 maps to realm_index 2 (Kết Đan)")
	assert_eq(s.player.stage, 2, "stage set to 2 (Hậu Kỳ)")

	var r_rlm_name: Dictionary = console.execute("realm hoa_than peak")
	assert_true(r_rlm_name.ok, "realm hoa_than peak succeeds")
	assert_eq(s.player.realm_index, 4, "realm hoa_than maps to realm_index 4")
	assert_eq(s.player.stage, 3, "peak maps to stage 3")

	# heal
	s.player.vitality = 0.25
	s.player.dan_doc = 40.0
	s.player.tam_ma = 30.0
	var r_heal: Dictionary = console.execute("heal")
	assert_true(r_heal.ok, "heal succeeds")
	assert_near(s.player.vitality, 1.0, 0.001, "heal restores vitality to 1.0")
	assert_near(s.player.dan_doc, 0.0, 0.001, "heal clears dan_doc")
	assert_near(s.player.tam_ma, 0.0, 0.001, "heal clears tam_ma")

	# flag set / get / list / clear
	var r_fset: Dictionary = console.execute("flag set dbg_quest_ready 7")
	assert_true(r_fset.ok, "flag set succeeds")
	var r_fget: Dictionary = console.execute("flag get dbg_quest_ready")
	assert_true(r_fget.ok and str(r_fget.output).contains("= 7"), "flag get reads back value 7")
	var r_flist: Dictionary = console.execute("flag list")
	assert_true(r_flist.ok and str(r_flist.output).contains("dbg_quest_ready"), "flag list displays active flag")
	var r_fclr: Dictionary = console.execute("flag clear dbg_quest_ready")
	assert_true(r_fclr.ok, "flag clear succeeds")
	var r_fget2: Dictionary = console.execute("flag get dbg_quest_ready")
	assert_true(r_fget2.ok and str(r_fget2.output).contains("not set"), "flag get confirms cleared flag")

	# tp
	var places: Array = s.db.all("places")
	var target_place_id: String = ""
	for pl in places:
		if str(pl.get("id", "")) != s.player.location_id:
			target_place_id = str(pl.get("id", ""))
			break
	assert_true(target_place_id != "", "world has another place to teleport to")
	var r_tp: Dictionary = console.execute("tp " + target_place_id)
	assert_true(r_tp.ok, "tp to place_id succeeds")
	assert_eq(s.player.location_id, target_place_id, "player.location_id updated")
	assert_true(host.focused_places.has(target_place_id), "host camera focused teleported place")

	# give_item
	var before_items: int = s.db.find("items", func(it): return str(it.get("owner_id", "")) == s.player.id).size()
	var r_give: Dictionary = console.execute("give_item hoa_cau 3")
	assert_true(r_give.ok, "give_item hoa_cau 3 succeeds")
	var after_items: int = s.db.find("items", func(it): return str(it.get("owner_id", "")) == s.player.id).size()
	assert_eq(after_items, before_items + 1, "item stack added to player inventory")

	# event trigger
	var tpl_id: String = str(Array(h.gd.file("events_templates").get("templates", []))[0].get("id", ""))
	var r_ev: Dictionary = console.execute("event " + tpl_id)
	assert_true(r_ev.ok, "event <template_id> triggers pending_event: %s" % str(r_ev.output))
	assert_true(s.has_pending_event(), "session.pending_event is populated")
	assert_true(host.shown_events >= 1, "host notified to open live Event Card")

	# clear pending event and test advance
	s.pending_event = {}
	var before_season: int = s.season_index()
	var r_adv: Dictionary = console.execute("advance 2")
	assert_true(r_adv.ok, "advance 2 succeeds: %s" % str(r_adv.output))
	assert_true(s.season_index() > before_season, "advance moved world clock forward")

	# audio commands
	var r_aud: Dictionary = console.execute("audio status")
	assert_true(r_aud.ok and str(r_aud.output).contains("Audio status:"), "audio status works")
	assert_true(console.execute("audio ui button_click").ok, "audio ui cue works")
	assert_true(console.execute("audio sfx turn_settle").ok, "audio sfx cue works")
	assert_true(console.execute("audio skip").ok, "audio skip works")


func test_fight_tier3_vfx_and_ward_commands() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight

	# VFX & Ward refuse cleanly before FightScreen opens
	assert_false(console.execute("vfx corona-lance-of-totality").ok, "vfx requires FightScreen open")
	assert_false(console.execute("ward shatter A").ok, "ward requires FightScreen open")

	# Launch Tier-3 showcase duel
	var r_f3: Dictionary = console.execute("fight tier3")
	assert_true(r_f3.ok, "fight tier3 succeeds: %s" % str(r_f3.output))
	assert_true(fs.visible, "FightScreen is visible after fight tier3")
	await get_tree().process_frame

	# Trigger specific Tier-3 art VFX + SFX live
	var r_vfx: Dictionary = console.execute("vfx corona-lance-of-totality A")
	assert_true(r_vfx.ok, "vfx corona-lance-of-totality succeeds: %s" % str(r_vfx.output))
	assert_true(str(r_vfx.output).contains("tier=3"), "Tier-3 art reported as tier=3: %s" % str(r_vfx.output))

	# Trigger tribulation VFX
	var r_vtrib: Dictionary = console.execute("vfx tribulation B")
	assert_true(r_vtrib.ok and str(r_vtrib.output).contains("tribulation_strike"), "vfx tribulation succeeds")

	# Trigger Option B Ward states: raise -> absorb -> crack -> shatter -> clear
	assert_true(console.execute("ward raise A").ok, "ward raise A succeeds")
	assert_true(bool(fs.vfx_layer().ward_state("A").get("active", false)), "Ward A active after raise")
	assert_true(console.execute("ward absorb A").ok, "ward absorb A succeeds")
	assert_true(console.execute("ward crack A").ok, "ward crack A succeeds")
	assert_near(float(fs.vfx_layer().ward_state("A").get("ratio", 1.0)), 0.20, 0.02, "Ward A ratio set to 0.20 on crack")
	assert_true(console.execute("ward shatter A").ok, "ward shatter A succeeds")
	assert_false(bool(fs.vfx_layer().ward_state("A").get("active", true)), "Ward A inactive after shatter")
	assert_true(console.execute("ward clear A").ok, "ward clear A succeeds")

	# Launch Stacked Wards showcase duel
	var r_fwards: Dictionary = console.execute("fight wards")
	assert_true(r_fwards.ok and fs.visible, "fight wards opens FightScreen: %s" % str(r_fwards.output))
	await get_tree().process_frame
	assert_eq(fs.vfx_layer().active_ward_count("A"), 2, "fight wards starts Side A with 2 standing wards")
	assert_eq(fs.vfx_layer().active_ward_count("B"), 2, "fight wards starts Side B with 2 standing wards")
	fs._seek(1000.0)
	assert_eq(fs.vfx_layer().active_ward_count("A"), 3, "fight wards stacks kim_cuong talisman on Side A (3 layers)")

	# Launch Tribulation showcase wave
	var r_ftrib: Dictionary = console.execute("fight tribulation")
	assert_true(r_ftrib.ok and fs.visible, "fight tribulation opens FightScreen")
	assert_eq(fs.duel_backdrop_mode(), "tribulation", "fight tribulation activates tribulation backdrop mode")


func test_fight_dummy_modes_and_autocomplete() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host
	var gd: GameData = h.gd
	var vfx_arts: Dictionary = Dictionary(gd.file("vfx_recipes").get("arts", {}))

	# Help text documents fight dummy
	var r_help_f: Dictionary = console.execute("help fight")
	assert_true(r_help_f.ok, "help fight succeeds")
	assert_true(str(r_help_f.output).contains("dummy"), "help fight mentions dummy mode")

	# Tab autocomplete: fight d -> fight dummy, and second-arg completions
	var ac_dummy: Dictionary = console.autocomplete("fight d")
	assert_eq(str(ac_dummy.completed), "fight dummy", "Tab autocompletes 'fight d' -> 'fight dummy'")

	var ac_dummy_fire: Dictionary = console.autocomplete("fight dummy f")
	assert_eq(str(ac_dummy_fire.completed), "fight dummy fire", "Tab autocompletes 'fight dummy f' -> 'fight dummy fire'")

	var ac_dummy_all: Dictionary = console.autocomplete("fight dummy ")
	var all_matches: PackedStringArray = ac_dummy_all.matches
	for expected_mode in ["all", "tier1", "tier2", "tier3", "tier3_all", "fire", "ice", "earth", "metal", "wood", "water", "wind", "thunder", "chaos", "soul", "phys"]:
		assert_true(all_matches.has(expected_mode), "fight dummy Tab candidates include '%s'" % expected_mode)
	var ac_t3_all: Dictionary = console.autocomplete("fight dummy tier3_")
	assert_eq(str(ac_t3_all.completed), "fight dummy tier3_all", "Tab autocompletes 'fight dummy tier3_' -> 'fight dummy tier3_all'")

	# 1. Default `fight dummy` (all mode — 20 curated arts across tiers/elements)
	var r_all: Dictionary = console.execute("fight dummy")
	assert_true(r_all.ok, "fight dummy succeeds: %s" % str(r_all.output))
	assert_true(fs.visible, "FightScreen opens on fight dummy")
	await get_tree().process_frame

	var dto_all: Dictionary = host.last_fight_dto
	var side_a_all: Dictionary = Dictionary(dto_all.get("a", {}))
	var side_b_all: Dictionary = Dictionary(dto_all.get("b", {}))
	assert_eq(str(side_b_all.get("name", "")), "Training Dummy (Mộc Nhân Trụ)", "Side B is Training Dummy (Mộc Nhân Trụ)")
	var dummy_portrait_dict: Dictionary = Dictionary(side_b_all.get("portrait", {}))
	assert_eq(str(dummy_portrait_dict.get("path", "")), "res://assets/portraits/training_dummy.webp", "Side B portrait points to training_dummy.webp")
	var dummy_tex: Texture2D = PortraitPicker.texture_for(dummy_portrait_dict)
	assert_true(dummy_tex != null, "PortraitPicker.texture_for(dummy_side['portrait']) resolves non-null Training Dummy texture")
	assert_true(float(side_b_all.get("hp_max", 0.0)) >= 999999999.0, "Side B hp_max >= 999,999,999")
	assert_true(float(fs._pb.max_hp["B"]) >= 999999999.0, "FightPlayback max_hp['B'] >= 999,999,999")
	assert_true(Array(side_b_all.get("arts", [])).is_empty(), "Training Dummy has zero offensive arts")

	var arts_all: Array = Array(side_a_all.get("arts", []))
	assert_eq(arts_all.size(), 20, "fight dummy (all) loads 20 distinct real arts")
	var rows_all: Array = Array(dto_all.get("rows", []))
	var art_times_all: Array[int] = []
	var has_ward_raise: bool = false
	var has_ward_absorb: bool = false
	var has_ward_shatter: bool = false
	var dummy_down: bool = false
	for raw_r in rows_all:
		var r: Dictionary = raw_r as Dictionary
		var kind: String = str(r.get("kind", ""))
		if kind == "art" and str(r.get("side", "")) == "A":
			art_times_all.append(int(r.get("t_ms", 0)))
		elif kind == "ward_raise" and str(r.get("side", "")) == "B":
			has_ward_raise = true
		elif kind == "ward_absorb" and str(r.get("side", "")) == "B":
			has_ward_absorb = true
		elif kind == "ward_shatter" and str(r.get("side", "")) == "B":
			has_ward_shatter = true
		elif kind == "down" and str(r.get("side", "")) == "B":
			dummy_down = true
	assert_true(art_times_all.size() >= 12, "At least 12 arts fire across the dummy timeline")
	assert_eq(art_times_all.size(), arts_all.size(), "Every slotted art fires on the timeline")
	for i in range(1, art_times_all.size()):
		assert_true(art_times_all[i] - art_times_all[i - 1] >= 2200, "Arts spaced by >= 2200 ms")
	assert_true(fs._pb.end_ms - art_times_all[art_times_all.size() - 1] >= 2000, "Clean >= 2s tail buffer after final art")
	assert_true(has_ward_raise and has_ward_absorb and has_ward_shatter, "Dummy showcases ward raise, absorb, and shatter")
	assert_false(dummy_down, "Training Dummy never dies (no down row)")
	var end_st: Dictionary = fs._pb.state_at(float(fs._pb.end_ms))
	assert_true(float(end_st.sides["B"].hp) > 999000000.0, "Training Dummy remains alive with >999M HP at end")

	# 2. `fight dummy tier3` (16 Tier-3 Ultimates)
	var r_t3: Dictionary = console.execute("fight dummy tier3")
	assert_true(r_t3.ok, "fight dummy tier3 succeeds: %s" % str(r_t3.output))
	assert_true(fs.visible, "FightScreen opens on fight dummy tier3")
	var dto_t3: Dictionary = host.last_fight_dto
	assert_eq(str(Dictionary(dto_t3.get("b", {})).get("name", "")), "Training Dummy (Mộc Nhân Trụ)", "tier3 dummy name matches")
	assert_true(float(Dictionary(dto_t3.get("b", {})).get("hp_max", 0.0)) >= 999999999.0, "tier3 dummy hp_max >= 999,999,999")
	var arts_t3: Array = Array(Dictionary(dto_t3.get("a", {})).get("arts", []))
	assert_eq(arts_t3.size(), 16, "fight dummy tier3 loads 16 Tier-3 Ultimates")
	for a3 in arts_t3:
		var aid3: String = str((a3 as Dictionary).get("id", ""))
		assert_eq(int(Dictionary(vfx_arts.get(aid3, {})).get("tier", -1)), 3, "tier3 art '%s' has tier == 3" % aid3)

	# 3. `fight dummy fire` (16 Fire arts sorted Tier 1 -> Tier 2 -> Tier 3)
	var r_fire: Dictionary = console.execute("fight dummy fire")
	assert_true(r_fire.ok, "fight dummy fire succeeds: %s" % str(r_fire.output))
	assert_true(fs.visible, "FightScreen opens on fight dummy fire")
	var dto_fire: Dictionary = host.last_fight_dto
	assert_eq(str(Dictionary(dto_fire.get("b", {})).get("name", "")), "Training Dummy (Mộc Nhân Trụ)", "fire dummy name matches")
	assert_true(float(Dictionary(dto_fire.get("b", {})).get("hp_max", 0.0)) >= 999999999.0, "fire dummy hp_max >= 999,999,999")
	var arts_fire: Array = Array(Dictionary(dto_fire.get("a", {})).get("arts", []))
	assert_eq(arts_fire.size(), 16, "fight dummy fire loads 16 fire arts")
	var prev_tier: int = 0
	for af in arts_fire:
		var aidf: String = str((af as Dictionary).get("id", ""))
		var vrf: Dictionary = Dictionary(vfx_arts.get(aidf, {}))
		assert_eq(str(vrf.get("element", "")), "fire", "fire art '%s' has element == fire" % aidf)
		var tf: int = int(vrf.get("tier", 1))
		assert_true(tf >= prev_tier, "fire arts sorted non-decreasing by tier (%d >= %d)" % [tf, prev_tier])
		prev_tier = tf

	# 4. `fight dummy tier2` and `fight dummy tier1` also work cleanly
	assert_true(console.execute("fight dummy tier2").ok, "fight dummy tier2 succeeds")
	assert_eq(Array(Dictionary(host.last_fight_dto.get("a", {})).get("arts", [])).size(), 16, "tier2 loads 16 arts")
	assert_true(console.execute("fight dummy tier1").ok, "fight dummy tier1 succeeds")
	assert_eq(Array(Dictionary(host.last_fight_dto.get("a", {})).get("arts", [])).size(), 16, "tier1 loads 16 arts")

	# 4b. `fight dummy tier3_all` queues ALL 57 Tier-3 Ultimates in sorted order spaced 2,400 ms apart
	var r_t3_all: Dictionary = console.execute("fight dummy tier3_all")
	assert_true(r_t3_all.ok, "fight dummy tier3_all succeeds: %s" % str(r_t3_all.output))
	var dto_t3_all: Dictionary = host.last_fight_dto
	var arts_t3_all: Array = Array(Dictionary(dto_t3_all.get("a", {})).get("arts", []))
	assert_eq(arts_t3_all.size(), 57, "fight dummy tier3_all queues all 57 Tier-3 Ultimate arts")
	var prev_id_t3: String = ""
	for a3_all in arts_t3_all:
		var aid3a: String = str((a3_all as Dictionary).get("id", ""))
		assert_eq(int(Dictionary(vfx_arts.get(aid3a, {})).get("tier", -1)), 3, "tier3_all art '%s' has tier == 3" % aid3a)
		assert_true(prev_id_t3 == "" or aid3a > prev_id_t3, "tier3_all arts are in sorted order (%s > %s)" % [aid3a, prev_id_t3])
		prev_id_t3 = aid3a
	var art_times_t3_all: Array[int] = []
	for raw_r3 in Array(dto_t3_all.get("rows", [])):
		var r3: Dictionary = raw_r3 as Dictionary
		if str(r3.get("kind", "")) == "art" and str(r3.get("side", "")) == "A":
			art_times_t3_all.append(int(r3.get("t_ms", 0)))
	assert_eq(art_times_t3_all.size(), 57, "All 57 Tier-3 arts fire on timeline")
	for i in range(1, art_times_t3_all.size()):
		assert_eq(art_times_t3_all[i] - art_times_t3_all[i - 1], 2400, "tier3_all arts spaced cleanly 2,400 ms apart")

	# 5. Unknown mode returns clean error
	var r_bad: Dictionary = console.execute("fight dummy nonexistent_element")
	assert_false(r_bad.ok, "fight dummy rejects unknown mode cleanly")


func test_fight_clash_simultaneous_waves_and_autocomplete() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host
	var gd: GameData = h.gd
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var vfx_arts: Dictionary = Dictionary(gd.file("vfx_recipes").get("arts", {}))

	# Help text documents fight clash
	var r_help_f: Dictionary = console.execute("help fight")
	assert_true(r_help_f.ok, "help fight succeeds")
	assert_true(str(r_help_f.output).contains("clash"), "help fight mentions clash mode")

	# Tab autocomplete: fight cl -> fight clash, fight c -> fight clash (compare removed)
	var ac_clash: Dictionary = console.autocomplete("fight cl")
	assert_eq(str(ac_clash.completed), "fight clash", "Tab autocompletes 'fight cl' -> 'fight clash'")
	var ac_c: Dictionary = console.autocomplete("fight c")
	assert_eq(str(ac_c.completed), "fight clash", "Tab autocompletes 'fight c' -> 'fight clash'")

	# Execute `fight clash`
	var r_clash: Dictionary = console.execute("fight clash")
	assert_true(r_clash.ok, "fight clash succeeds: %s" % str(r_clash.output))
	assert_true(fs.visible, "FightScreen opens on fight clash")
	await get_tree().process_frame

	var dto: Dictionary = host.last_fight_dto
	var side_a: Dictionary = Dictionary(dto.get("a", {}))
	var side_b: Dictionary = Dictionary(dto.get("b", {}))

	# Both sides have infinite vitality (>= 999,999,999 HP) and painted portraits
	assert_true(float(side_a.get("hp_max", 0.0)) >= 999999999.0, "Side A hp_max >= 999,999,999")
	assert_true(float(side_b.get("hp_max", 0.0)) >= 999999999.0, "Side B hp_max >= 999,999,999")
	assert_true(float(fs._pb.max_hp["A"]) >= 999999999.0, "FightPlayback max_hp['A'] >= 999,999,999")
	assert_true(float(fs._pb.max_hp["B"]) >= 999999999.0, "FightPlayback max_hp['B'] >= 999,999,999")
	var rival_portrait: Dictionary = Dictionary(side_b.get("portrait", {}))
	assert_eq(str(rival_portrait.get("path", "")), "res://assets/portraits/training_dummy.webp", "Side B portrait uses training_dummy.webp")
	assert_true(PortraitPicker.texture_for(rival_portrait) != null, "Side B rival portrait resolves non-null texture")

	# Both sides load 12-16 valid real arts, Formation diagrams, active wards, and companions
	var arts_a: Array = Array(side_a.get("arts", []))
	var arts_b: Array = Array(side_b.get("arts", []))
	assert_true(arts_a.size() >= 12 and arts_a.size() <= 16, "Side A loads 12-16 arts (got %d)" % arts_a.size())
	assert_true(arts_b.size() >= 12 and arts_b.size() <= 16, "Side B loads 12-16 arts (got %d)" % arts_b.size())
	assert_eq(Array(Dictionary(side_a.get("diagram", {})).get("nodes", [])).size(), arts_a.size(), "Side A diagram matches loaded arts")
	assert_eq(Array(Dictionary(side_b.get("diagram", {})).get("nodes", [])).size(), arts_b.size(), "Side B diagram matches loaded arts")
	assert_false(Array(side_a.get("wards", [])).is_empty(), "Side A has active ward")
	assert_false(Array(side_b.get("wards", [])).is_empty(), "Side B has active ward")
	assert_false(Array(side_a.get("companions", [])).is_empty(), "Side A has companion")
	assert_false(Array(side_b.get("companions", [])).is_empty(), "Side B has companion")
	for raw_art in arts_a + arts_b:
		var aid: String = str((raw_art as Dictionary).get("id", ""))
		assert_true(lib_arts.has(aid), "Clash art '%s' exists in combat_library" % aid)
		assert_true(vfx_arts.has(aid), "Clash art '%s' exists in vfx_recipes" % aid)

	# Inspect timeline rows for simultaneous crossfire, paired art/hit timestamps, wards, companions, tribulation
	var rows: Array = Array(dto.get("rows", []))
	var art_events: Array[Dictionary] = []
	var hit_keys: Dictionary = {}
	var prev_t_ms: int = -1
	var ward_raised := {"A": false, "B": false}
	var ward_absorbed := {"A": false, "B": false}
	var ward_shattered := {"A": false, "B": false}
	var comp_hit := {"A": false, "B": false}
	var has_tribulation: bool = false
	var any_down: bool = false
	var last_action_ms: int = 0

	for raw_r in rows:
		var r: Dictionary = raw_r as Dictionary
		var t_ms: int = int(r.get("t_ms", 0))
		assert_true(t_ms >= prev_t_ms, "Clash timeline rows stay non-decreasing in t_ms (%d >= %d)" % [t_ms, prev_t_ms])
		prev_t_ms = t_ms
		var kind: String = str(r.get("kind", ""))
		var side: String = str(r.get("side", ""))
		var art_id: String = str(r.get("art", ""))
		if kind == "art":
			art_events.append({"t_ms": t_ms, "side": side, "art": art_id})
			last_action_ms = maxi(last_action_ms, t_ms)
		elif kind == "hit":
			if str(r.get("hit_kind", "")) == "companion":
				comp_hit[side] = true
			else:
				hit_keys["%s|%s|%d" % [side, art_id, t_ms]] = true
			last_action_ms = maxi(last_action_ms, t_ms)
		elif kind == "ward_raise":
			ward_raised[side] = true
		elif kind == "ward_absorb":
			ward_absorbed[side] = true
		elif kind == "ward_shatter":
			ward_shattered[side] = true
		elif kind == "tribulation_strike":
			has_tribulation = true
			last_action_ms = maxi(last_action_ms, t_ms)
		elif kind == "down":
			any_down = true

	# Every art cast has an exact-timestamp paired hit row (no double VFX dispatch)
	for ae in art_events:
		var k: String = "%s|%s|%d" % [str(ae.side), str(ae.art), int(ae.t_ms)]
		assert_true(hit_keys.has(k), "Art '%s' on Side %s at %d ms has paired hit at exact t_ms" % [str(ae.art), str(ae.side), int(ae.t_ms)])

	# Both sides fire multiple arts at overlapping/identical timestamps (<= 150 ms apart across A and B)
	var a_times: Array[int] = []
	var b_times: Array[int] = []
	for ae in art_events:
		if str(ae.side) == "A":
			a_times.append(int(ae.t_ms))
		elif str(ae.side) == "B":
			b_times.append(int(ae.t_ms))
	assert_true(a_times.size() >= 16, "Side A fires >= 16 arts across clash waves (got %d)" % a_times.size())
	assert_true(b_times.size() >= 16, "Side B fires >= 16 arts across clash waves (got %d)" % b_times.size())

	var overlap_pairs: int = 0
	for ta in a_times:
		for tb in b_times:
			if absi(ta - tb) <= 150:
				overlap_pairs += 1
				break
	assert_true(overlap_pairs >= 12, "Both sides fire multiple arts within <= 150 ms of each other (got %d)" % overlap_pairs)

	# Sliding 300 ms window check: >= 4 arts firing across BOTH sides (and climax >= 6 arts)
	var max_both_sides_in_300ms: int = 0
	for i in art_events.size():
		var t0: int = int(art_events[i].t_ms)
		var cnt_a: int = 0
		var cnt_b: int = 0
		for j in range(i, art_events.size()):
			if int(art_events[j].t_ms) - t0 > 300:
				break
			if str(art_events[j].side) == "A":
				cnt_a += 1
			elif str(art_events[j].side) == "B":
				cnt_b += 1
		if cnt_a > 0 and cnt_b > 0:
			max_both_sides_in_300ms = maxi(max_both_sides_in_300ms, cnt_a + cnt_b)
	assert_true(max_both_sides_in_300ms >= 6, "Peak simultaneous barrage fires >= 6 arts across both sides within 300 ms (got %d)" % max_both_sides_in_300ms)

	# Dual wards, companions, tribulation, survival & clean tail buffer
	assert_true(bool(ward_raised["A"]) and bool(ward_raised["B"]), "Both sides raise wards")
	assert_true(bool(ward_absorbed["A"]) and bool(ward_absorbed["B"]), "Both sides trigger ward_absorb")
	assert_true(bool(ward_shattered["A"]) and bool(ward_shattered["B"]), "Both sides trigger ward_shatter")
	assert_true(bool(comp_hit["A"]) and bool(comp_hit["B"]), "Both sides trigger companion strikes")
	assert_true(has_tribulation, "Clash finale includes tribulation_strike")
	assert_false(any_down, "Neither side dies during clash stress test")
	assert_true(fs._pb.end_ms - last_action_ms >= 2000, "Clean >= 2s tail buffer after final strike")
	var end_st: Dictionary = fs._pb.state_at(float(fs._pb.end_ms))
	assert_true(float(end_st.sides["A"].hp) > 999000000.0, "Side A stays alive with >999M HP at end")
	assert_true(float(end_st.sides["B"].hp) > 999000000.0, "Side B stays alive with >999M HP at end")


func test_autocomplete_history_backtick_toggle_and_fight_modal_gating() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight

	# Tab autocomplete: command name & arguments
	var ac_cmd: Dictionary = console.autocomplete("add_")
	assert_eq(str(ac_cmd.completed), "add_stones ", "Tab autocompletes unique command prefix")

	var ac_screen: Dictionary = console.autocomplete("open dao_")
	assert_eq(str(ac_screen.completed), "open dao_do", "Tab autocompletes screen name")

	var ac_art: Dictionary = console.autocomplete("vfx corona-lance")
	assert_eq(str(ac_art.completed), "vfx corona-lance-of-totality", "Tab autocompletes art ID")

	var ac_ward: Dictionary = console.autocomplete("ward shat")
	assert_eq(str(ac_ward.completed), "ward shatter", "Tab autocompletes ward action")

	# Backtick toggle opens & closes without injecting '`' into LineEdit
	assert_false(console.is_open(), "Console starts closed")
	var bt_ev: InputEventKey = _key_event(KEY_QUOTELEFT, 96)
	assert_true(console.handle_key_event(bt_ev), "Backtick event handled")
	assert_true(console.is_open(), "Backtick opens console")
	assert_false(console.input_line_edit().text.contains("`"), "Backtick character never typed into LineEdit")

	# Command history navigation with Up / Down
	console.execute("stones 100")
	console.execute("state")
	console.input_line_edit().text = "draft"
	assert_true(console.handle_key_event(_key_event(KEY_UP)), "Up handled")
	assert_eq(console.input_line_edit().text, "state", "First Up recalls latest command")
	assert_true(console.handle_key_event(_key_event(KEY_UP)), "Second Up handled")
	assert_eq(console.input_line_edit().text, "stones 100", "Second Up recalls previous command")
	assert_true(console.handle_key_event(_key_event(KEY_DOWN)), "Down handled")
	assert_eq(console.input_line_edit().text, "state", "Down moves forward in history")
	assert_true(console.handle_key_event(_key_event(KEY_DOWN)), "Second Down handled")
	assert_eq(console.input_line_edit().text, "draft", "Down past end restores typed draft")

	# Modal gating: while FightScreen AND DebugConsole are open, S / L / Space MUST NOT fire FightScreen hotkeys!
	console.execute("fight tier3")
	await get_tree().process_frame
	assert_true(fs.visible and console.is_open(), "Both FightScreen and DebugConsole are open")
	assert_false(fs.is_log_open(), "LogDrawer starts closed")
	assert_false(fs.ended(), "Fight starts at t=0 (not skipped)")

	fs._input(_key_event(KEY_S, 115))
	fs._input(_key_event(KEY_L, 108))
	fs._input(_key_event(KEY_SPACE, 32))
	assert_false(fs.ended(), "Typing S while console open MUST NOT skip FightScreen")
	assert_false(fs.is_log_open(), "Typing L while console open MUST NOT toggle FightScreen LogDrawer")

	# Esc closes console cleanly
	assert_true(console.handle_key_event(_key_event(KEY_ESCAPE)), "Esc handled while console open")
	assert_false(console.is_open(), "Esc closes console")

	# Once console is closed, FightScreen hotkeys work normally again
	fs._input(_key_event(KEY_L, 108))
	assert_true(fs.is_log_open(), "L toggles FightScreen LogDrawer once console is closed")

	# Disabled console ignores backtick
	console.set_enabled(false)
	assert_false(console.handle_key_event(bt_ev), "Disabled console ignores backtick")
	assert_false(console.is_open(), "Disabled console remains closed")


func test_map_screen_mounts_debug_console_and_gates_hotkeys() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(cached_small_session(4242))
	var ms: Control = auto_free(_MapScreen.new())
	ms._args = PackedStringArray(["--windowed-run", "--debug-console", "--locale=en"])
	ms.gd = gd
	ms.session = s
	add_child(ms)
	await get_tree().process_frame

	var dc: _DebugConsole = ms.debug_console()
	assert_true(dc != null and is_instance_valid(dc), "MapScreen exposes valid debug_console()")
	assert_eq(dc.z_index, 100, "DebugConsole z_index == 100")
	assert_true(dc.is_enabled(), "DebugConsole enabled with --debug-console / debug build")
	assert_false(dc.is_open(), "DebugConsole starts closed on MapScreen")

	# Open via MapScreen._input(KEY_QUOTELEFT)
	ms._input(_key_event(KEY_QUOTELEFT, 96))
	assert_true(dc.is_open(), "Backtick toggles DebugConsole open via MapScreen._input")

	# Verify open command works on real MapScreen
	var r_open: Dictionary = dc.execute("open character")
	assert_true(r_open.ok, "open character works on live MapScreen: %s" % str(r_open.output))

	# Verify FightScreen modal_open_check on real MapScreen respects DebugConsole
	var r_f: Dictionary = dc.execute("fight tier3")
	assert_true(r_f.ok, "fight tier3 works on live MapScreen")
	var fight_node: FightScreen = ms.debug_fight_screen()
	assert_true(fight_node.visible, "Real MapScreen FightScreen opened")
	fight_node._input(_key_event(KEY_S, 115))
	assert_false(fight_node.ended(), "Real MapScreen FightScreen blocks S hotkey while DebugConsole is open")

	# Close via Backtick
	ms._input(_key_event(KEY_QUOTELEFT, 96))
	assert_false(dc.is_open(), "Backtick closes DebugConsole via MapScreen._input")


func test_fight_support_showcase_and_autocomplete() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host
	var gd: GameData = h.gd
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var vfx_arts: Dictionary = Dictionary(gd.file("vfx_recipes").get("arts", {}))

	# Help text documents fight support and no longer lists removed temporary `compare` mode
	var r_help: Dictionary = console.execute("help fight")
	assert_true(r_help.ok, "help fight succeeds")
	assert_true(str(r_help.output).contains("support"), "help fight mentions support mode")
	assert_false(str(r_help.output).contains("compare"), "help fight no longer advertises removed compare mode")

	# Tab autocomplete: fight s -> fight support; `compare` removed from fight & fight dummy candidates
	var ac_sup: Dictionary = console.autocomplete("fight s")
	assert_eq(str(ac_sup.completed), "fight support", "Tab autocompletes 'fight s' -> 'fight support'")
	assert_false((console.autocomplete("fight ").matches as PackedStringArray).has("compare"), "'compare' removed from fight autocomplete")
	assert_false((console.autocomplete("fight dummy ").matches as PackedStringArray).has("compare"), "'compare' removed from fight dummy autocomplete")
	assert_true(console.available_commands().has("vfx_flipbook"), "vfx_flipbook command remains intact for manual audition")

	# Execute `fight support`
	var r_sup: Dictionary = console.execute("fight support")
	assert_true(r_sup.ok, "fight support succeeds: %s" % str(r_sup.output))
	assert_true(fs.visible, "FightScreen opens on fight support")
	await get_tree().process_frame

	var dto: Dictionary = host.last_fight_dto
	var side_a: Dictionary = Dictionary(dto.get("a", {}))
	var side_b: Dictionary = Dictionary(dto.get("b", {}))
	assert_true(float(side_a.get("hp_max", 0.0)) >= 999999999.0, "Side A hp_max >= 999,999,999")
	assert_true(float(side_b.get("hp_max", 0.0)) >= 999999999.0, "Side B hp_max >= 999,999,999")
	assert_eq(str(Dictionary(side_b.get("portrait", {})).get("path", "")), "res://assets/portraits/training_dummy.webp", "Side B uses training_dummy.webp")

	var expected_arts: Array[String] = [
		"apricot-second-spring", "bend-not-break", "bank-the-furnace", "cold-night-lamp",
		"bank-the-kiln-stance", "bark-closes", "crucible-guard",
		"bark-mantle", "bind-the-flame",
		"bell-of-waking", "call-the-grain-rain",
		"a-thousand-years", "cold-ledger", "autumn-comes",
	]
	var loaded_ids: Dictionary = {}
	for raw_a in Array(side_a.get("arts", [])):
		var aid: String = str((raw_a as Dictionary).get("id", ""))
		loaded_ids[aid] = true
		assert_true(lib_arts.has(aid), "Support art '%s' exists in combat_library" % aid)
		assert_true(vfx_arts.has(aid), "Support art '%s' exists in vfx_recipes" % aid)
	for req_id in expected_arts:
		assert_true(loaded_ids.has(req_id), "Support showcase includes '%s'" % req_id)

	var seen_kinds: Dictionary = {}
	var prev_t: int = -1
	var long_lived_count: int = 0
	var dummy_afflicted_a: bool = false
	for raw_r in Array(dto.get("rows", [])):
		var r: Dictionary = raw_r as Dictionary
		var tm: int = int(r.get("t_ms", 0))
		assert_true(tm >= prev_t, "Support timeline non-decreasing (%d >= %d)" % [tm, prev_t])
		prev_t = tm
		var rk: String = str(r.get("kind", ""))
		seen_kinds[rk] = true
		if rk in ["stacks", "status"]:
			var vals: Array = Array(r.get("values", []))
			if vals.size() >= 2 and (float(vals[1]) - float(tm)) >= 6000.0:
				long_lived_count += 1
			if str(r.get("side", "")) == "B" and str(r.get("other", "")) == "A":
				dummy_afflicted_a = true
	for req_kind in ["art", "stacks", "empower", "cleanse", "status", "tick", "qi_tick", "soul", "reflect", "return"]:
		assert_true(seen_kinds.has(req_kind), "Support showcase contains '%s' event row" % req_kind)
	assert_true(long_lived_count >= 9, "Support showcase uses generous >= 6000 ms durations for lingering statuses/buffs (got %d)" % long_lived_count)
	assert_true(dummy_afflicted_a, "Support showcase has Training Dummy afflict Side A prior to Cleanse")

	# Verify all 4 distinct Heal Flipbooks (+450 / +520 / +610 / +480) plus apricot-second-spring's 5x +85 HoT pulses produce green floating popups!
	for hcheck in [
		[950.0, "+450"],
		[1950.0, "+85"],
		[2750.0, "+520"],
		[4550.0, "+610"],
		[6350.0, "+480"],
	]:
		fs._seek(float(hcheck[0]))
		var hfloats: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return bool(x.is_heal))
		assert_true(hfloats.size() >= 1, "Support showcase emits green heal popup at t=%.0f ms" % float(hcheck[0]))
		var matched_heal: Dictionary = {}
		for hf in hfloats:
			if str(hf.text) == str(hcheck[1]):
				matched_heal = hf
				break
		assert_false(matched_heal.is_empty(), "Heal popup at t=%.0f ms includes '%s'" % [float(hcheck[0]), str(hcheck[1])])
		assert_eq((matched_heal.color as Color).to_html(false), Color("#5EE37B").to_html(false), "Heal popup uses #5EE37B jade-green")

	# Forward playback steps through heals and stances cleanly at 1.0x (disable default Auto-Pace)
	fs.set_auto_pace(false)
	fs._seek(0.0)
	fs._toggle()
	fs._process(1.2)  # crosses 900 ms apricot-second-spring (4x4 heal flipbook, 0 offensive projectiles!)
	assert_eq(fs.vfx_layer().active_projectile_count(), 0, "apricot-second-spring in fight support fires 0 projectiles at Dummy")
	assert_eq(fs.vfx_layer().active_flipbook_count(), 1, "apricot-second-spring plays 4x4 heal flipbook")
	fs._seek(7900.0)
	fs._toggle()
	fs._process(0.8)  # crosses 8200 ms bank-the-kiln-stance -> activates Portrait-Frame-Native Stance Bed
	assert_true(fs.vfx_layer().active_stance_side("A"), "bank-the-kiln-stance activates persistent Stance Bed on Side A")

	# Simultaneous 6+ State Stackable Coexistence Window on Side A (t = 17,200 ms):
	# Ward + Stance + Buff (5 Swords) + Burn + Frost + Bind + Curse ALL active simultaneously!
	fs._seek(17200.0)
	var sup_a_stack: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	assert_true(bool(fs.vfx_layer().ward_state("A").get("active", false)), "At t=17.2s Side A has active Option B Ward frame")
	assert_true(bool(sup_a_stack["stance"]), "At t=17.2s Side A holds active Stance bottom bed")
	assert_true(float(sup_a_stack["buff"]) > 0.0, "At t=17.2s Side A holds active Buff 5-Sword Halo")
	assert_true(float(sup_a_stack["burn"]) > 0.0, "At t=17.2s Side A holds active Burn outer flanks")
	assert_true(float(sup_a_stack["frost"]) > 0.0, "At t=17.2s Side A holds active Frost upper corners")
	assert_true(float(sup_a_stack["bind"]) > 0.0, "At t=17.2s Side A holds active Bind lower-chest chains")
	assert_true(float(sup_a_stack["curse"]) > 0.0, "At t=17.2s Side A holds active Curse soul wisps")

	# Past Cleanse at t = 19,600 ms: Golden Temple Bell strips Burn/Frost/Bind/Curse while Buff Swords keep gleaming (and crucible-guard expired cleanly at 17.4s after its real 5.0s window)!
	fs._seek(19600.0)
	var sup_a_cln: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	assert_near(float(sup_a_cln["burn"]), 0.0, 0.001, "At t=19.6s Cleanse extinguishes Side A burn")
	assert_near(float(sup_a_cln["frost"]), 0.0, 0.001, "At t=19.6s Cleanse extinguishes Side A frost")
	assert_near(float(sup_a_cln["bind"]), 0.0, 0.001, "At t=19.6s Cleanse extinguishes Side A bind")
	assert_near(float(sup_a_cln["curse"]), 0.0, 0.001, "At t=19.6s Cleanse extinguishes Side A curse")
	assert_true(float(sup_a_cln["buff"]) > 0.0, "At t=19.6s Buff 5-Sword Halo keeps gleaming after Cleanse")
	assert_false(bool(sup_a_cln["stance"]), "At t=19.6s timed crucible-guard (5.0s from 12.4s) has cleanly expired")

	# Scrub into Side B's stacked affliction window (27,600 ms: curse + frost + burn + bind all lingering!)
	fs._seek(27600.0)
	var sup_b_aff: Dictionary = fs.vfx_layer().persistent_effect_summary("B")
	assert_true(float(sup_b_aff["curse"]) > 0.0 and float(sup_b_aff["frost"]) > 0.0 and float(sup_b_aff["burn"]) > 0.0 and float(sup_b_aff["bind"]) > 0.0, "At t=27.6s Side B visibly holds lingering curse, frost, burn, and bind auras")
	assert_true(int(sup_b_aff["node_count"]) >= 6, "Side B mounts latched chains, seal lock & elemental motes (got %d)" % int(sup_b_aff["node_count"]))

	fs._seek(0.0)
	assert_false(fs.vfx_layer().active_stance_side("A"), "_seek() clears persistent Stance Bed cleanly")
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("A")["node_count"]), 0, "_seek(0) clears all Side A lingering visuals")
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("B")["node_count"]), 0, "_seek(0) clears all Side B lingering visuals")


func test_fight_variety_modes_and_autocomplete() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host
	var gd: GameData = h.gd
	var vfx_arts: Dictionary = Dictionary(gd.file("vfx_recipes").get("arts", {}))

	# Help text documents fight variety
	var r_help: Dictionary = console.execute("help fight")
	assert_true(r_help.ok and str(r_help.output).contains("variety"), "help fight mentions variety mode")

	# Tab autocomplete: fight v -> fight variety, and second-arg candidates
	var ac_var: Dictionary = console.autocomplete("fight v")
	assert_eq(str(ac_var.completed), "fight variety", "Tab autocompletes 'fight v' -> 'fight variety'")

	var ac_var_tal: Dictionary = console.autocomplete("fight variety tal")
	assert_eq(str(ac_var_tal.completed), "fight variety talismans", "Tab autocompletes 'fight variety tal' -> 'fight variety talismans'")

	var ac_var_all: PackedStringArray = console.autocomplete("fight variety ").matches
	for expected_mode in ["wood", "fire", "water", "earth", "metal", "ice", "wind", "thunder", "soul", "chaos", "phys", "support", "tier2", "tier3", "talismans"]:
		assert_true(ac_var_all.has(expected_mode), "fight variety Tab candidates include '%s'" % expected_mode)

	# 1. `fight variety wood` (14 Wood arts spaced 1,650 ms apart vs Infinite-HP Dummy)
	var r_wood: Dictionary = console.execute("fight variety wood")
	assert_true(r_wood.ok, "fight variety wood succeeds: %s" % str(r_wood.output))
	assert_true(fs.visible, "FightScreen opens on fight variety wood")
	await get_tree().process_frame

	var dto_w: Dictionary = host.last_fight_dto
	assert_eq(str(Dictionary(dto_w.get("b", {})).get("name", "")), "Training Dummy (Mộc Nhân Trụ)", "Variety wood uses Training Dummy")
	assert_true(float(Dictionary(dto_w.get("b", {})).get("hp_max", 0.0)) >= 999999999.0, "Variety wood dummy HP >= 999,999,999")
	var arts_w: Array = Array(Dictionary(dto_w.get("a", {})).get("arts", []))
	assert_eq(arts_w.size(), 14, "fight variety wood loads exactly 14 Wood arts")
	for aw in arts_w:
		var aidw: String = str((aw as Dictionary).get("id", ""))
		assert_eq(str(Dictionary(vfx_arts.get(aidw, {})).get("element", "")), "wood", "variety wood art '%s' has element == wood" % aidw)
	var art_ts_w: Array[int] = []
	for raw_rw in Array(dto_w.get("rows", [])):
		var rw: Dictionary = raw_rw as Dictionary
		if str(rw.get("kind", "")) == "art":
			art_ts_w.append(int(rw.get("t_ms", 0)))
	assert_eq(art_ts_w.size(), 14, "All 14 wood arts fire on timeline")
	for i in range(1, art_ts_w.size()):
		assert_eq(art_ts_w[i] - art_ts_w[i - 1], 1650, "Wood variety arts spaced cleanly 1,650 ms apart")

	# 2. `fight variety talismans` (12 slotted talismans + pb_start/pb_interrupt + sealed-art Phù Bảo strike)
	var r_tal: Dictionary = console.execute("fight variety talismans")
	assert_true(r_tal.ok, "fight variety talismans succeeds: %s" % str(r_tal.output))
	assert_true(fs.visible, "FightScreen opens on fight variety talismans")
	await get_tree().process_frame

	var dto_t: Dictionary = host.last_fight_dto
	assert_eq(int(dto_t.get("variety_count", 0)), 14, "fight variety talismans schedules 14 abilities")
	var saw_tal_art: int = 0
	var saw_pb_start: bool = false
	var saw_pb_int: bool = false
	var saw_pb_hit: bool = false
	for raw_rt in Array(dto_t.get("rows", [])):
		var rt: Dictionary = raw_rt as Dictionary
		var rk: String = str(rt.get("kind", ""))
		if rk == "art" and str(rt.get("art", "")).begins_with("tal:"):
			saw_tal_art += 1
		elif rk == "pb_start":
			saw_pb_start = true
		elif rk == "pb_interrupt":
			saw_pb_int = true
		elif rk == "hit" and str(rt.get("hit_kind", "")) == "phu_bao":
			saw_pb_hit = true
	assert_eq(saw_tal_art, 12, "talismans variety fires all 12 slotted talismans")
	assert_true(saw_pb_start and saw_pb_int and saw_pb_hit, "talismans variety showcases pb_start, pb_interrupt, and sealed-art Phù Bảo strike")

	# Forward playback steps through talisman + Phù Bảo dispatch cleanly
	fs._seek(0.0)
	fs._toggle()
	fs._process(1.2)
	assert_true(fs.vfx_layer().active_beat_count() > 0, "Forward playback dispatches talisman VFX cleanly")
	fs._seek(0.0)

	# 2b. Optional `all` 3rd argument on `fight variety <mode> all` uncaps 14-art limit (capped at 60)
	var ac_var_all_arg: Dictionary = console.autocomplete("fight variety tier3 a")
	assert_eq(str(ac_var_all_arg.completed), "fight variety tier3 all", "Tab autocompletes 'fight variety tier3 a' -> 'fight variety tier3 all'")
	var r_v_t3_all: Dictionary = console.execute("fight variety tier3 all")
	assert_true(r_v_t3_all.ok, "fight variety tier3 all succeeds: %s" % str(r_v_t3_all.output))
	assert_eq(int(host.last_fight_dto.get("variety_count", 0)), 57, "fight variety tier3 all queues all 57 Tier-3 arts")
	var r_v_fire_all: Dictionary = console.execute("fight variety fire all")
	assert_true(r_v_fire_all.ok, "fight variety fire all succeeds: %s" % str(r_v_fire_all.output))
	var fire_all_cnt: int = int(host.last_fight_dto.get("variety_count", 0))
	assert_true(fire_all_cnt > 14 and fire_all_cnt <= 60, "fight variety fire all uncaps 14-art limit cleanly (got %d, <= 60)" % fire_all_cnt)

	# 3. Unknown variety mode returns clean error
	assert_false(console.execute("fight variety bogus_mode").ok, "fight variety rejects unknown mode cleanly")


func test_fight_tribulation_list_and_boss_launch() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host
	var gd: GameData = h.gd

	var raw_bosses: Array = Array(gd.file("tribulation_bosses").get("bosses", []))
	assert_eq(raw_bosses.size(), 23, "tribulation_bosses.json contains all 23 bosses (15 standard + 8 Lv 110 Ascension)")

	# 1. `fight tribulation list` returns all 23 bosses without error
	var r_list: Dictionary = console.execute("fight tribulation list")
	assert_true(r_list.ok, "fight tribulation list succeeds: %s" % str(r_list.output))
	var list_out: String = str(r_list.output)
	assert_true(list_out.contains("23 total"), "fight tribulation list reports 23 total bosses")
	for raw_b in raw_bosses:
		var bid: String = str((raw_b as Dictionary).get("id", ""))
		assert_true(list_out.contains(bid), "fight tribulation list includes boss '%s'" % bid)

	# 2. Exact boss_id launch: `fight tribulation tk_huyen_bang_loi`
	var r_hb: Dictionary = console.execute("fight tribulation tk_huyen_bang_loi")
	assert_true(r_hb.ok, "fight tribulation tk_huyen_bang_loi succeeds: %s" % str(r_hb.output))
	assert_true(fs.visible, "FightScreen opens on fight tribulation tk_huyen_bang_loi")
	await get_tree().process_frame

	var dto_hb: Dictionary = host.last_fight_dto
	assert_true(bool(dto_hb.get("is_tribulation", false)), "tk_huyen_bang_loi fight sets is_tribulation == true")
	assert_eq(str(dto_hb.get("boss_id", "")), "tk_huyen_bang_loi", "tk_huyen_bang_loi fight sets boss_id")
	assert_eq(
		str(Dictionary(Dictionary(dto_hb.get("b", {})).get("portrait", {})).get("tribulation", "")),
		"tk_huyen_bang_loi",
		"tk_huyen_bang_loi side B portrait.tribulation matches boss_id"
	)

	# 3. Substring match launch: `fight tribulation kim_loi_ton` -> `tk_kim_loi_ton`
	var r_kl: Dictionary = console.execute("fight tribulation kim_loi_ton")
	assert_true(r_kl.ok, "fight tribulation kim_loi_ton succeeds: %s" % str(r_kl.output))
	assert_true(fs.visible, "FightScreen opens on fight tribulation kim_loi_ton")
	await get_tree().process_frame

	var dto_kl: Dictionary = host.last_fight_dto
	assert_true(bool(dto_kl.get("is_tribulation", false)), "kim_loi_ton fight sets is_tribulation == true")
	assert_eq(str(dto_kl.get("boss_id", "")), "tk_kim_loi_ton", "kim_loi_ton substring resolves to tk_kim_loi_ton")
	assert_eq(
		str(Dictionary(Dictionary(dto_kl.get("b", {})).get("portrait", {})).get("tribulation", "")),
		"tk_kim_loi_ton",
		"kim_loi_ton side B portrait.tribulation matches tk_kim_loi_ton"
	)


func test_fight_polish_showcase_and_autocomplete() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var fs: FightScreen = h.fight
	var host: _StubHost = h.host

	# Help text and Tab autocomplete register `fight polish`
	var r_help: Dictionary = console.execute("help fight")
	assert_true(r_help.ok and str(r_help.output).contains("polish"), "help fight mentions polish showcase")
	var ac_p: Dictionary = console.autocomplete("fight p")
	assert_eq(str(ac_p.completed), "fight polish", "Tab autocompletes 'fight p' -> 'fight polish'")

	# Execute `fight polish`
	var r_pol: Dictionary = console.execute("fight polish")
	assert_true(r_pol.ok, "fight polish succeeds: %s" % str(r_pol.output))
	assert_true(fs.visible, "FightScreen opens on fight polish")
	await get_tree().process_frame

	var dto: Dictionary = host.last_fight_dto
	assert_true(float(dto.get("seconds", 0.0)) >= 7.5 and float(dto.get("seconds", 0.0)) <= 9.0, "fight polish runs ~8 seconds")
	assert_eq(fs.vfx_layer().active_arena_weather(), "snow", "fight polish activates matchup-reactive 'snow' arena weather")

	# Verify timeline exercises all Combat A event kinds
	var seen_kinds: Dictionary = {}
	var comp_sides: Dictionary = {}
	for raw_r in Array(dto.get("rows", [])):
		var r: Dictionary = raw_r as Dictionary
		var rk: String = str(r.get("kind", ""))
		seen_kinds[rk] = true
		if rk == "hit" and str(r.get("hit_kind", "")) == "companion":
			comp_sides[str(r.get("side", ""))] = str(r.get("art", ""))
	for req_k in ["status", "feed", "bank", "step", "empower", "movement", "pb_start", "pb_interrupt", "heal", "escape", "cull"]:
		assert_true(seen_kinds.has(req_k), "fight polish includes '%s' row" % req_k)
	assert_eq(str(comp_sides.get("A", "")), "water_dragon_seal", "Side A dispatches Dragon companion strike")
	assert_eq(str(comp_sides.get("B", "")), "bich_doc", "Side B dispatches Insect Swarm companion strike")

	# Scrub to t = 700 ms -> persistent portrait status auras active on both sides (Burn/Frost/Sealed on B, Empowered on A)
	fs._seek(700.0)
	assert_eq(fs.vfx_layer().active_status_auras("B"), ["burn", "frost", "sealed_bound"], "Side B shows persistent Burn/Frost/Sealed auras")
	assert_true(fs.vfx_layer().active_status_auras("A").has("empowered"), "Side A shows persistent Empowered aura")

	# Forward playback through pb_start (3800 ms) -> floating seal active -> pb_interrupt (4600 ms) -> seal snaps in two!
	fs._seek(3600.0)
	fs._toggle()
	fs._process(0.5)  # 4100 ms: crosses pb_start
	assert_true(fs.vfx_layer().has_active_pb_seal("B"), "Forward playback mounts floating Phù Bảo channel seal on Side B")
	fs._process(0.7)  # 4800 ms: crosses pb_interrupt
	assert_false(fs.vfx_layer().has_active_pb_seal("B"), "pb_interrupt clears floating seal and snaps it in two")

	# Forward playback across Dragon companion strike (2300 ms) & Cull execute (7400 ms)
	fs._seek(2100.0)
	fs._toggle()
	fs._process(0.35)  # 2450 ms: crosses Dragon companion strike
	assert_true(fs.vfx_layer().active_beat_count() > 0, "Dragon companion strike schedules active VFX beats")
	fs._seek(7200.0)
	fs._toggle()
	fs._process(0.35)  # 7550 ms: crosses Cull execute
	assert_true(fs.vfx_layer().active_beat_count() > 0, "Cull execute schedules cross-slash + seal VFX")


func test_dao_points_and_dp_alias() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var s: GameSession = h.session
	var host: _StubHost = h.host

	var before_pts: int = int(GameQuery.dao_do(s).get("points", 0))
	var r_add: Dictionary = console.execute("dao_points 25")
	assert_true(r_add.ok, "dao_points 25 succeeds: %s" % str(r_add.output))
	assert_eq(int(GameQuery.dao_do(s).get("points", -1)), before_pts + 25, "GameQuery.dao_do().points increased by 25")
	assert_true(host.refreshed >= 1, "host refreshed after dao_points")

	var r_dp: Dictionary = console.execute("dp 10")
	assert_true(r_dp.ok, "dp 10 alias succeeds: %s" % str(r_dp.output))
	assert_eq(int(GameQuery.dao_do(s).get("points", -1)), before_pts + 35, "dp 10 increased GameQuery.dao_do().points by 10")

	var r_clamp: Dictionary = console.execute("dp -9999")
	assert_true(r_clamp.ok, "negative delta clamps safely")
	assert_eq(int(GameQuery.dao_do(s).get("points", -1)), 0, "available points never go negative")

	var r_missing: Dictionary = console.execute("dao_points")
	assert_false(r_missing.ok, "missing arg returns ok = false")
	assert_true(str(r_missing.output).contains("Usage: dao_points <delta>"), "missing arg prints usage")

	var r_bad: Dictionary = console.execute("dp not_a_number")
	assert_false(r_bad.ok, "invalid arg returns ok = false")
	assert_true(str(r_bad.output).contains("Usage: dao_points <delta>"), "invalid arg prints usage")


func test_mastery_points_and_mp_alias() -> void:
	var h: Dictionary = _make_harness()
	var console: _DebugConsole = h.console
	var s: GameSession = h.session
	var host: _StubHost = h.host

	var q0: Dictionary = GameQuery.dao_do(s)
	var before_budget: int = int(q0.get("mastery_budget", 0))
	var before_rem: int = int(q0.get("mastery_remaining", 0))
	var before_bonus: int = s.player.bonus_mastery_points

	var r_add: Dictionary = console.execute("mastery_points 5")
	assert_true(r_add.ok, "mastery_points 5 succeeds: %s" % str(r_add.output))
	var q1: Dictionary = GameQuery.dao_do(s)
	assert_eq(s.player.bonus_mastery_points, before_bonus + 5, "bonus_mastery_points increased by 5")
	assert_eq(int(q1.get("mastery_budget", -1)), before_budget + 5, "GameQuery.dao_do().mastery_budget increased by 5")
	assert_eq(int(q1.get("mastery_remaining", -1)), before_rem + 5, "GameQuery.dao_do().mastery_remaining increased by 5")
	assert_true(s.cheated, "mastery_points marks session cheated")
	assert_true(host.refreshed >= 1, "host refreshed after mastery_points")

	var r_mp: Dictionary = console.execute("mp 3")
	assert_true(r_mp.ok, "mp 3 alias succeeds: %s" % str(r_mp.output))
	var q2: Dictionary = GameQuery.dao_do(s)
	assert_eq(s.player.bonus_mastery_points, before_bonus + 8, "mp 3 increased bonus_mastery_points by 3")
	assert_eq(int(q2.get("mastery_budget", -1)), before_budget + 8, "GameQuery.dao_do().mastery_budget increased by 8 total")
	assert_eq(int(q2.get("mastery_remaining", -1)), before_rem + 8, "GameQuery.dao_do().mastery_remaining increased by 8 total")

	var r_clamp: Dictionary = console.execute("mp -9999")
	assert_true(r_clamp.ok, "negative delta clamps safely")
	var q3: Dictionary = GameQuery.dao_do(s)
	assert_eq(s.player.bonus_mastery_points, 0, "bonus_mastery_points clamps >= 0 when nothing spent")
	assert_eq(int(q3.get("mastery_budget", -1)), before_budget, "budget returns to realm-derived baseline")
	assert_eq(int(q3.get("mastery_remaining", -1)), before_rem, "remaining returns to realm-derived baseline")

	# Also verify clamp respects spent masteries (total >= spent).
	s.player.dao_do_masteries["999"] = "fire_cluster_amp"
	var r_grant2: Dictionary = console.execute("mp 4")
	assert_true(r_grant2.ok, "mp 4 succeeds with 1 spent mastery")
	var r_clamp_spent: Dictionary = console.execute("mp -9999")
	assert_true(r_clamp_spent.ok, "negative delta with spent mastery clamps safely")
	var spent_now: int = DaoDoMastery.points_spent(s.player)
	var q4: Dictionary = GameQuery.dao_do(s)
	assert_true(int(q4.get("mastery_budget", 0)) >= spent_now, "mastery_budget never drops below spent")
	assert_true(s.player.bonus_mastery_points >= 0, "bonus_mastery_points never negative")
	s.player.dao_do_masteries.erase("999")
	s.player.bonus_mastery_points = 0

	var r_missing: Dictionary = console.execute("mastery_points")
	assert_false(r_missing.ok, "missing arg returns ok = false")
	assert_true(str(r_missing.output).contains("Usage: mastery_points <delta>"), "missing arg prints usage")

	var r_bad: Dictionary = console.execute("mp not_a_number")
	assert_false(r_bad.ok, "invalid arg returns ok = false")
	assert_true(str(r_bad.output).contains("Usage: mastery_points <delta>"), "invalid arg prints usage")


func test_debug_console_ops_guards_clamping_cheat_latch_and_error_dicts() -> void:
	var gd: GameData = TestFixtures.small_game_data()

	# 1. Null-session guards return safe error dicts / empty values without throwing
	assert_false(DebugConsoleOps.has_player(null), "has_player(null) is false")
	assert_false(bool(DebugConsoleOps.player_status(null).get("has_player", true)), "player_status(null) reports has_player=false")
	assert_eq(DebugConsoleOps.pick_npc_id(null, "random"), "", "pick_npc_id(null) returns empty string")
	for pair in [
		["state_lines", DebugConsoleOps.state_lines(null, gd)],
		["trigger_event_or_story", DebugConsoleOps.trigger_event_or_story(null, "any_ev")],
		["set_realm", DebugConsoleOps.set_realm(null, gd, 1, 0)],
		["set_stones", DebugConsoleOps.set_stones(null, 50, false)],
		["add_dao_points", DebugConsoleOps.add_dao_points(null, 5)],
		["add_mastery_points", DebugConsoleOps.add_mastery_points(null, 5)],
		["heal_player", DebugConsoleOps.heal_player(null, gd)],
		["list_places", DebugConsoleOps.list_places(null, "", 10)],
		["teleport_player", DebugConsoleOps.teleport_player(null, "l1")],
		["flag_op", DebugConsoleOps.flag_op(null, "list", "", null, 10)],
		["spawn_item", DebugConsoleOps.spawn_item(null, gd, "hoa_cau", 1)],
		["list_tribulation_bosses(null,null)", DebugConsoleOps.list_tribulation_bosses(null, null)],
		["build_tribulation_fight(null,null)", DebugConsoleOps.build_tribulation_fight(null, "random", null)],
	]:
		var res_null: Dictionary = pair[1] as Dictionary
		assert_err(res_null, "DebugConsoleOps.%s guards null session" % str(pair[0]))
		assert_true(str(res_null.get("error", "")) != "", "DebugConsoleOps.%s includes non-empty error message" % str(pair[0]))

	# 2. Fast minimal_session (<1ms) for clamping, cheat latch, and unknown-target error dicts
	var db: WorldDB = TestFixtures.minimal_world([
		{"id": "l1", "name": "Origin Town", "kind": "town", "type": "thanh"},
		{"id": "l2", "name": "Jade Valley", "kind": "market", "type": "thi"},
	])
	var s: GameSession = track_session(TestFixtures.minimal_session(909, db, gd))
	assert_false(s.cheated, "fresh session starts with cheated == false")

	# Read-only queries do not latch s.cheated
	assert_ok(DebugConsoleOps.state_lines(s, gd), "state_lines succeeds on minimal_session")
	assert_ok(DebugConsoleOps.list_places(s, "", 10), "list_places succeeds on minimal_session")
	assert_true(bool(DebugConsoleOps.player_status(s).get("has_player", false)), "player_status reports has_player=true")
	assert_false(s.cheated, "read-only DebugConsoleOps leave cheated == false")

	# 3. Non-negative clamping for set_stones, add_dao_points, add_mastery_points + cheated latch
	var r_neg_set: Dictionary = DebugConsoleOps.set_stones(s, -500, false)
	assert_ok(r_neg_set, "set_stones negative absolute clamps cleanly")
	assert_eq(int(r_neg_set.get("cur", -1)), 0, "set_stones clamps negative value to 0")
	assert_eq(s.player.linh_thach, 0, "player.linh_thach clamped to 0")
	assert_true(s.cheated, "set_stones latches s.cheated = true")

	assert_ok(DebugConsoleOps.set_stones(s, 120, false), "set_stones 120 succeeds")
	var r_neg_delta: Dictionary = DebugConsoleOps.set_stones(s, -999, true)
	assert_ok(r_neg_delta, "set_stones negative delta clamps cleanly")
	assert_eq(int(r_neg_delta.get("cur", -1)), 0, "set_stones delta clamps to 0")

	s.cheated = false
	var dp_before: int = s.player.tree_points
	var r_dp_add: Dictionary = DebugConsoleOps.add_dao_points(s, 15)
	assert_ok(r_dp_add, "add_dao_points(+15) succeeds")
	assert_eq(int(r_dp_add.get("after", -1)), dp_before + 15, "add_dao_points increments tree_points")
	assert_true(s.cheated, "add_dao_points latches s.cheated = true")
	var r_dp_clamp: Dictionary = DebugConsoleOps.add_dao_points(s, -99999)
	assert_ok(r_dp_clamp, "add_dao_points large negative clamps cleanly")
	assert_eq(int(r_dp_clamp.get("after", -1)), 0, "add_dao_points clamps tree_points to 0")
	assert_eq(s.player.tree_points, 0, "player.tree_points never negative")

	s.cheated = false
	var r_mp_clamp: Dictionary = DebugConsoleOps.add_mastery_points(s, -50)
	assert_ok(r_mp_clamp, "add_mastery_points negative clamps cleanly")
	assert_eq(int(r_mp_clamp.get("after", -1)), 0, "add_mastery_points clamps bonus_mastery_points to 0")
	assert_true(s.cheated, "add_mastery_points latches s.cheated = true")

	# 4. Mutating ops latch s.cheated = true
	s.cheated = false
	assert_ok(DebugConsoleOps.set_realm(s, gd, 1, 1), "set_realm succeeds")
	assert_true(s.cheated, "set_realm latches s.cheated = true")

	s.cheated = false
	assert_ok(DebugConsoleOps.heal_player(s, gd), "heal_player succeeds")
	assert_true(s.cheated, "heal_player latches s.cheated = true")

	s.cheated = false
	assert_ok(DebugConsoleOps.teleport_player(s, "l2"), "teleport_player to l2 succeeds")
	assert_eq(s.player.location_id, "l2", "teleport_player updates player.location_id")
	assert_true(s.cheated, "teleport_player latches s.cheated = true")

	s.cheated = false
	assert_ok(DebugConsoleOps.flag_op(s, "set", "ops_test_flag", 42, 10), "flag_op set succeeds")
	assert_true(s.cheated, "flag_op set latches s.cheated = true")

	s.cheated = false
	assert_ok(DebugConsoleOps.spawn_item(s, gd, "hoa_cau", 2), "spawn_item hoa_cau succeeds")
	assert_true(s.cheated, "spawn_item latches s.cheated = true")

	# 5. Unknown item / place / boss / flag subcommand return graceful error dicts without latching cheated
	s.cheated = false
	var r_unk_item: Dictionary = DebugConsoleOps.spawn_item(s, gd, "__no_such_item_xyz__", 1)
	assert_err(r_unk_item, "unknown item returns ok=false")
	assert_true(str(r_unk_item.get("error", "")).contains("Unknown item"), "unknown item error explains failure")

	var r_unk_place: Dictionary = DebugConsoleOps.teleport_player(s, "__no_such_place_xyz__")
	assert_err(r_unk_place, "unknown place returns ok=false")
	assert_true(str(r_unk_place.get("error", "")).contains("No place or province"), "unknown place error explains failure")

	var r_unk_boss: Dictionary = DebugConsoleOps.build_tribulation_fight(s, "__no_such_boss_xyz__", gd)
	assert_err(r_unk_boss, "unknown tribulation boss returns ok=false")
	assert_true(str(r_unk_boss.get("error", "")).contains("No tribulation boss"), "unknown boss error explains failure")

	var r_unk_flag: Dictionary = DebugConsoleOps.flag_op(s, "bogus_sub", "k", 1, 10)
	assert_err(r_unk_flag, "unknown flag subcommand returns ok=false")
	assert_true(str(r_unk_flag.get("error", "")).contains("Unknown flag subcommand"), "unknown flag subcommand error explains failure")

	assert_false(s.cheated, "graceful lookup errors do not latch s.cheated")


