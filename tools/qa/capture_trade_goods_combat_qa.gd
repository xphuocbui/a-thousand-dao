extends SceneTree
## Single-window live runtime visual QA screenshot capture for:
## 1) ProvinceWindow rich trade-goods Economy view + Stat_main_good
## 2) MapScreen Goods map mode (province tints, cutout icons, Goods legend)
## 3) EconomyWindow Trade Goods Ledger + Good Detail Dossier
## 4) EconomyWindow Regional Markets tab
## 5) MarketWindow Buy tab showing raw herbs/materials as backgroundless cutouts + MarketWorldEconomyBtn
## 6) FightScreen active backgroundless element buffs/debuffs + core statuses (incl. veiled in BUFFS)
##
## Usage (single windowed launch):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1600x900 --path . -s tools/qa/capture_trade_goods_combat_qa.gd
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1600x900 --path . -s tools/qa/capture_trade_goods_combat_qa.gd -- --fight-only

const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const OUT_DIR := "res://production/qa/evidence"


func _is_fight_only() -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--fight-only":
			return true
	for a in OS.get_cmdline_args():
		if a == "--fight-only":
			return true
	return false


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _hide_hints(ms: Control) -> void:
	if ms._centre != null:
		ms._centre.visible = false
	if ms._hint_banner != null:
		ms._hint_banner.clear_hint()
		ms._hint_banner.visible = false
	if ms._tips != null:
		ms._tips.close_all()


func _save_shot(filename: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("QA_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


func _run() -> void:
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("Failed to load %s" % MAP_SCENE_PATH)
		quit(1)
		return
	var ms: Control = packed.instantiate() as Control
	ms._args = PackedStringArray(["--windowed-run", "--ratings-off", "--world-cache", "--locale=en"])
	root.add_child(ms)

	# Wait for world creation/cache load to complete.
	var waited: int = 0
	while (ms.session == null or ms._loading.visible or ms._job.is_running()) and waited < 3600:
		await process_frame
		waited += 1
	if ms.session == null:
		printerr("MapScreen failed to initialize session within timeout")
		quit(1)
		return

	await _frames(8)
	ms._apply_accessibility(true, false)
	ms._refresh()
	await _frames(4)
	_hide_hints(ms)
	var here: Dictionary = GameQuery.here(ms.session)
	var here_pid: String = str(here.get("id", ""))
	var fight_only: bool = _is_fight_only()

	if not fight_only:
		# ------------------------------------------------------------------
		# 1) ProvinceWindow: rich settlement province with specialty & multi-class production
		# ------------------------------------------------------------------
		var provs: Array = GameQuery.provinces(ms.session)
		var best_pid: int = 0
		var best_score: int = -1
		var best_prov_name: String = ""
		var inspected: int = 0
		for r_v in provs:
			if not (r_v is Dictionary):
				continue
			var r: Dictionary = r_v as Dictionary
			if str(r.get("kind", "")) != "settlement":
				continue
			var pid_i: int = int(r.get("id", 0))
			if pid_i <= 0:
				continue
			inspected += 1
			if inspected > 60:
				break
			var full_p: Dictionary = GameQuery.province(ms.session, pid_i)
			var st: Dictionary = Dictionary(full_p.get("stats", {}))
			var prod: Dictionary = Dictionary(st.get("production", {}))
			var pgoods: Array = Array(st.get("production_goods", []))
			if prod.is_empty() or pgoods.is_empty():
				continue
			var has_spec: bool = false
			for g_v in pgoods:
				if g_v is Dictionary and bool((g_v as Dictionary).get("is_specialty", false)):
					has_spec = true
					break
			var score: int = (1000 if has_spec else 0) + prod.size() * 50 + mini(pgoods.size(), 8) * 15
			if str(st.get("main_good_item", "")) != "":
				score += 50
			if score > best_score:
				best_score = score
				best_pid = pid_i
				best_prov_name = str(full_p.get("name", ""))

		if best_pid > 0:
			ms._open_province(best_pid)
			await _frames(6)
			var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
			if pw != null:
				pw.jump_to("economy")
				await _frames(4)
				var econ_hdr: Control = pw.body.find_child("EconomyHeaderRow", true, false) as Control
				if econ_hdr != null and pw.scroll != null:
					var rel_y: float = econ_hdr.get_global_rect().position.y - pw.scroll.get_global_rect().position.y + float(pw.scroll.scroll_vertical)
					pw.scroll.scroll_vertical = maxi(0, int(rel_y) - 10)
				await _frames(4)
			_hide_hints(ms)
			print("QA_INFO shot1 province=%d (%s) score=%d" % [best_pid, best_prov_name, best_score])
		await _save_shot("qa-trade-goods-province-view.png")

		# ------------------------------------------------------------------
		# 2) MapScreen: Goods map mode moderately zoomed so borders, tints, cutout icons & legend show cleanly
		# ------------------------------------------------------------------
		ms._win.close_panel()
		ms._panel.close_panel()
		ms._places.close_panel()
		ms._set_province_mode("goods")
		await _frames(3)
		ms._map.zoom_fit()
		var aim_tile := Vector2(-1, -1)
		if here.has("tile"):
			aim_tile = Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5)
		if aim_tile.x >= 0.0:
			ms._map.set_region_zoom(true, aim_tile)
			ms._map.zoom_by(6.8 / maxf(0.1, ms._map.tile_scale()))
		ms._refresh()
		_hide_hints(ms)
		await _frames(6)
		var hi_waited: int = 0
		while ms._map.hi_probe().active and (int(ms._map.hi_probe().pending) > 0 or hi_waited < 3) and hi_waited < 240:
			await process_frame
			hi_waited += 1
		await _frames(4)
		_hide_hints(ms)
		print("QA_INFO shot2 map_mode=goods tile_scale=%.2f icons=%d" % [ms._map.tile_scale(), ms._map.goods_icon_draw_plan().size()])
		await _save_shot("qa-trade-goods-map-mode.png")

		# Restore terrain mode behind subsequent windows
		ms._set_province_mode("")
		ms._map.zoom_fit()
		await _frames(3)

		# ------------------------------------------------------------------
		# 3) EconomyWindow: Trade Goods Ledger tab with populated Good Detail Dossier
		# ------------------------------------------------------------------
		var econ_v: Dictionary = GameQuery.economy_view(ms.session)
		var best_gid: String = ""
		var best_gscore: int = -1
		for g_v in Array(econ_v.get("goods", [])):
			if not (g_v is Dictionary):
				continue
			var g: Dictionary = g_v as Dictionary
			var tp: int = Array(g.get("top_provinces", [])).size()
			var mp: int = Array(g.get("market_prices", [])).size()
			var cu: int = Array(g.get("used_in_crafts", [])).size()
			var gscore: int = (200 if bool(g.get("is_specialty", false)) else 0) + mini(tp, 5) * 30 + mini(mp, 5) * 20 + mini(cu, 4) * 40
			if float(g.get("world_output", 0.0)) > 0.0:
				gscore += 100
			if gscore > best_gscore:
				best_gscore = gscore
				best_gid = str(g.get("id", ""))

		ms._open_window("economy", "good:" + best_gid, "", ms._end_turn)
		await _frames(6)
		_hide_hints(ms)
		print("QA_INFO shot3 economy_goods selected=%s score=%d" % [best_gid, best_gscore])
		await _save_shot("qa-trade-goods-economy-goods.png")

		# ------------------------------------------------------------------
		# 4) EconomyWindow: Regional Markets tab
		# ------------------------------------------------------------------
		var ew: EconomyWindow = ms._win.window("economy") as EconomyWindow
		if ew != null:
			ew.set_tab("markets")
			ms._win.sync_title()
			await _frames(6)
		_hide_hints(ms)
		print("QA_INFO shot4 economy_markets count=%d" % Array(econ_v.get("markets", [])).size())
		await _save_shot("qa-trade-goods-economy-markets.png")

		# ------------------------------------------------------------------
		# 5) MarketWindow: Buy tab filtered to raw materials (or herbs) proving backgroundless cutouts + MarketWorldEconomyBtn
		# ------------------------------------------------------------------
		var chosen_market_place: String = ""
		var chosen_mv: Dictionary = {}
		var best_raw_count: int = -1
		var candidate_places: Array[String] = []
		if here_pid != "":
			candidate_places.append(here_pid)
		for pl_v in GameQuery.known_places(ms.session):
			if pl_v is Dictionary:
				var pid_s: String = str((pl_v as Dictionary).get("id", ""))
				if pid_s != "" and not candidate_places.has(pid_s):
					candidate_places.append(pid_s)
		for pid_s in candidate_places:
			var mv: Dictionary = GameQuery.market_view(ms.session, pid_s)
			if mv.is_empty():
				continue
			var buy_arr: Array = Array(mv.get("buy", []))
			var herbs_n: int = 0
			var mats_n: int = 0
			for it_v in buy_arr:
				if it_v is Dictionary:
					var k_s: String = str((it_v as Dictionary).get("kind", ""))
					if k_s == "herb":
						herbs_n += 1
					elif k_s == "material":
						mats_n += 1
			var rc: int = mats_n * 3 + herbs_n * 2 + (50 if (herbs_n > 0 and mats_n > 0) else 0)
			if rc > best_raw_count:
				best_raw_count = rc
				chosen_market_place = pid_s
				chosen_mv = mv

		ms._open_window("market", chosen_market_place, "buy", ms._end_turn)
		await _frames(5)
		var mw: MarketWindow = ms._win.window("market") as MarketWindow
		if mw != null:
			var buy_items: Array = Array(chosen_mv.get("buy", []))
			var mat_count: int = 0
			var herb_count: int = 0
			var first_mat_id: String = ""
			var first_herb_id: String = ""
			for it_v in buy_items:
				if it_v is Dictionary:
					var it_d: Dictionary = it_v as Dictionary
					var k_s: String = str(it_d.get("kind", ""))
					if k_s == "material":
						mat_count += 1
						if first_mat_id == "":
							first_mat_id = str(it_d.get("id", ""))
					elif k_s == "herb":
						herb_count += 1
						if first_herb_id == "":
							first_herb_id = str(it_d.get("id", ""))
			var target_cat: String = "material" if mat_count >= herb_count and first_mat_id != "" else ("herb" if first_herb_id != "" else "all")
			var target_item_id: String = first_mat_id if target_cat == "material" else first_herb_id
			if target_cat != "all":
				mw._category = target_cat
				mw.call("_rebuild")
				await _frames(3)
			if target_item_id != "":
				mw.select_item(target_item_id, "buy")
			await _frames(5)
			_hide_hints(ms)
			print("QA_INFO shot5 market_place=%s cat=%s mats=%d herbs=%d selected=%s" % [chosen_market_place, target_cat, mat_count, herb_count, target_item_id])
		await _save_shot("qa-trade-goods-market-window.png")

	# ------------------------------------------------------------------
	# 6) FightScreen: Clean borderless/arrow-free element buffs & debuffs with counts below,
	#    restored original status icons, and populated WARDS & ITEMS (wards + slotted_combat + slotted_phu_bao)
	# ------------------------------------------------------------------
	ms._win.close_panel()
	await _frames(2)
	var p_info: Dictionary = GameQuery.player(ms.session)
	var p_portrait: Dictionary = Dictionary(p_info.get("portrait", {})) if p_info.get("portrait", null) is Dictionary else {}
	var foe_portrait: Dictionary = {}
	var near_people: Array = GameQuery.people_at(ms.session, here_pid)
	for np_v in near_people:
		if np_v is Dictionary and (np_v as Dictionary).get("portrait", null) is Dictionary:
			var pd: Dictionary = (np_v as Dictionary).get("portrait", {}) as Dictionary
			if not pd.is_empty():
				foe_portrait = pd
				break
	var side_a_dict := {
		"name": "Lâm Phong",
		"realm": "Kết Đan · Tầng 5",
		"arts": [
			{"id": "art_dark_veil", "name": "U Minh Dẫn Ảnh", "cd": 3.0, "element": "dark"},
			{"id": "art_flame_sword", "name": "Xích Diễm Kiếm Quyết", "cd": 2.4, "element": "fire"},
			{"id": "art_thunder_seal", "name": "Cửu Tiêu Lôi Ấn", "cd": 4.2, "element": "thunder"},
		],
		"wards": [
			{"id": "body-vajra-shell", "model": "shield", "cost": 120.0, "drain": 8.0, "cooldown": 10.0, "up": 6.0, "shield": 640.0, "block": 0.12, "evade": 0.0},
			{"id": "phoenix-shell", "model": "aura", "cost": 150.0, "drain": 10.0, "cooldown": 12.0, "up": 8.0, "shield": 480.0, "block": 0.08, "evade": 0.04},
		],
		"slotted_combat": [
			{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 3, "uses": 3, "element": "earth"},
			{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "remaining": 2, "uses": 2, "element": "fire"},
			{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "remaining": 1, "uses": 1, "element": "wind"},
		],
		"slotted_phu_bao": {
			"item_id": "pb_qa_demo",
			"name": "Thanh Long Kiếm Phù Bảo",
			"tier": 3,
			"owner_realm": 2,
			"charges": 2,
			"start_charges": 2,
			"max_charges": 3,
			"gap": 1,
			"armed": true,
		},
		"sheet": {"ward_pts": 1120.0, "ward_layer": 2, "drain": 18.0, "resist": {}, "soul_res": 0.18, "divine_sense": 42.0, "crit_mult": 1.65, "hregen": 12.0, "healing": 1.0, "power": "Kết Đan Trung Kỳ"},
		"block": 0.20,
		"evade": 0.14,
		"crit": 0.22,
	}
	if not p_portrait.is_empty():
		side_a_dict["portrait"] = p_portrait
	var side_b_dict := {
		"name": "Huyền Sát Trưởng Lão",
		"realm": "Kết Đan · Tầng 7",
		"arts": [
			{"id": "art_frost_lance", "name": "Hàn Băng Thương", "cd": 2.8, "element": "ice"},
			{"id": "art_ghost_flame", "name": "U Hồn Quỷ Hỏa", "cd": 3.6, "element": "dark"},
		],
		"wards": [
			{"id": "ice-glacier-shell", "model": "shield", "cost": 140.0, "drain": 9.0, "cooldown": 11.0, "up": 7.0, "shield": 720.0, "block": 0.10, "evade": 0.0},
		],
		"slotted_combat": [
			{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2, "uses": 2, "element": "earth"},
			{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "remaining": 3, "uses": 3, "element": "fire"},
		],
		"sheet": {"ward_pts": 720.0, "ward_layer": 1, "drain": 9.0, "resist": {}, "soul_res": 0.14, "divine_sense": 46.0, "crit_mult": 1.55, "hregen": 10.0, "healing": 1.0, "power": "Kết Đan Hậu Kỳ"},
		"block": 0.15,
		"evade": 0.11,
		"crit": 0.19,
	}
	if not foe_portrait.is_empty():
		side_b_dict["portrait"] = foe_portrait
	var fight_demo := {
		"a": side_a_dict,
		"b": side_b_dict,
		"rows": [
			{"kind": "pulse", "t_ms": 0, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [2840.0, 1420.0]},
			{"kind": "pulse", "t_ms": 0, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [3150.0, 1680.0]},
			# Side A Element Buffs: dark, fire, wood, thunder, metal
			{"kind": "stacks", "t_ms": 400, "side": "A", "other": "A", "art": "dark", "hit_kind": "", "values": [4.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 400, "side": "A", "other": "A", "art": "fire", "hit_kind": "", "values": [5.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 400, "side": "A", "other": "A", "art": "wood", "hit_kind": "", "values": [3.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 400, "side": "A", "other": "A", "art": "thunder", "hit_kind": "", "values": [2.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 400, "side": "A", "other": "A", "art": "metal", "hit_kind": "", "values": [3.0, 12000.0, 1.0]},
			# Side A Element Debuffs + restored original status icons
			{"kind": "stacks", "t_ms": 600, "side": "B", "other": "A", "art": "ice", "hit_kind": "", "values": [2.0, 12000.0, 0.0]},
			{"kind": "stacks", "t_ms": 600, "side": "B", "other": "A", "art": "earth", "hit_kind": "", "values": [2.0, 12000.0, 0.0]},
			{"kind": "status", "t_ms": 700, "side": "B", "other": "A", "art": "bleed", "hit_kind": "", "values": [3.0, 12000.0]},
			{"kind": "status", "t_ms": 700, "side": "B", "other": "A", "art": "sundered", "hit_kind": "", "values": [1.0, 12000.0]},
			# Side B Element Buffs + Element Debuffs (dark, ice, fire, metal)
			{"kind": "stacks", "t_ms": 500, "side": "B", "other": "B", "art": "water", "hit_kind": "", "values": [3.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "B", "other": "B", "art": "wind", "hit_kind": "", "values": [2.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": 800, "side": "A", "other": "B", "art": "dark", "hit_kind": "", "values": [4.0, 12000.0, 0.0]},
			{"kind": "stacks", "t_ms": 800, "side": "A", "other": "B", "art": "ice", "hit_kind": "", "values": [3.0, 12000.0, 0.0]},
			{"kind": "stacks", "t_ms": 800, "side": "A", "other": "B", "art": "fire", "hit_kind": "", "values": [5.0, 12000.0, 0.0]},
			{"kind": "stacks", "t_ms": 800, "side": "A", "other": "B", "art": "metal", "hit_kind": "", "values": [2.0, 12000.0, 0.0]},
			# Side B Restored Original Status Icons (bleed, sundered, stagnation, slowed_time, silence)
			{"kind": "status", "t_ms": 900, "side": "A", "other": "B", "art": "bleed", "hit_kind": "", "values": [4.0, 12000.0]},
			{"kind": "status", "t_ms": 900, "side": "A", "other": "B", "art": "sundered", "hit_kind": "", "values": [2.0, 12000.0]},
			{"kind": "status", "t_ms": 900, "side": "A", "other": "B", "art": "stagnation", "hit_kind": "", "values": [2.0, 12000.0]},
			{"kind": "status", "t_ms": 900, "side": "A", "other": "B", "art": "slowed_time", "hit_kind": "", "values": [2.0, 12000.0]},
			{"kind": "status", "t_ms": 900, "side": "A", "other": "B", "art": "silence", "hit_kind": "", "values": [1.0, 12000.0]},
			# Combat exchange lines & updated HP/Qi pulse
			{"kind": "hit", "t_ms": 1400, "side": "A", "other": "B", "art": "art_flame_sword", "hit_kind": "crit", "values": [465.0, 120.0]},
			{"kind": "hit", "t_ms": 1900, "side": "B", "other": "A", "art": "art_ghost_flame", "hit_kind": "hit", "values": [280.0, 95.0]},
			{"kind": "pulse", "t_ms": 2200, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [2560.0, 1290.0]},
			{"kind": "pulse", "t_ms": 2200, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [2410.0, 1480.0]},
			{"kind": "down", "t_ms": 14000, "side": "B", "other": "", "art": "", "hit_kind": "", "values": []},
		],
	}
	ms._fight.open_fight(fight_demo, "Practice")
	ms._fight.call("_seek", 2500.0)
	_hide_hints(ms)
	await _frames(6)
	print("QA_INFO shot6 fight_screen A_buffs=%d A_status=%d B_debuffs=%d B_status=%d" % [
		ms._fight._cols["A"].buffs.get_child_count(),
		ms._fight._cols["A"].status.get_child_count(),
		ms._fight._cols["B"].debuffs.get_child_count(),
		ms._fight._cols["B"].status.get_child_count(),
	])
	await _save_shot("qa-combat-status-icons-fight.png")

	ms.session.shutdown()
	quit(0)
