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
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1600x900 --path . -s tools/qa/capture_trade_goods_combat_qa.gd -- --polish-1600
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s tools/qa/capture_trade_goods_combat_qa.gd -- --polish-720
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1600x900 --path . -s tools/qa/capture_trade_goods_combat_qa.gd -- --province-wing

const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const OUT_DIR := "res://production/qa/evidence"


func _has_flag(flag: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return true
	for a in OS.get_cmdline_args():
		if a == flag:
			return true
	return false


func _is_fight_only() -> bool:
	return _has_flag("--fight-only")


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
	if _has_flag("--polish-1600"):
		await _run_polish_1600(ms)
		ms.session.shutdown()
		quit(0)
		return
	if _has_flag("--polish-720"):
		await _run_polish_720(ms)
		ms.session.shutdown()
		quit(0)
		return
	if _has_flag("--province-wing"):
		await _run_province_wing(ms)
		ms.session.shutdown()
		quit(0)
		return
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


func _advance_three_seasons(ms: Control) -> void:
	ms.session._advance_world_only(3)
	ms.session.sync_player()
	ms._refresh()
	await _frames(6)
	_hide_hints(ms)


func _pick_specialty_good(econ_v: Dictionary, prefer_deep_scroll: bool = true) -> Dictionary:
	var goods: Array = Array(econ_v.get("goods", [])).duplicate()
	goods.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a as Dictionary
		var db: Dictionary = b as Dictionary
		var oa: float = float(da.get("world_output", 0.0))
		var ob: float = float(db.get("world_output", 0.0))
		if absf(oa - ob) > 0.001:
			return oa > ob
		return str(da.get("name", "")) < str(db.get("name", ""))
	)
	var best: Dictionary = {}
	var best_score: int = -1
	for idx in goods.size():
		if not (goods[idx] is Dictionary):
			continue
		var g: Dictionary = goods[idx] as Dictionary
		if not bool(g.get("is_specialty", false)):
			continue
		var qual: int = int(g.get("qualifying_regions", 0))
		var prod: int = int(g.get("producing_regions", 0))
		var tp: int = Array(g.get("top_provinces", [])).size()
		var mp: int = Array(g.get("market_prices", [])).size()
		var wout: float = float(g.get("world_output", 0.0))
		var sc: int = 0
		if qual > 0 and prod > qual:
			sc += 500
		if prefer_deep_scroll and idx >= 8:
			sc += 350
		if wout > 0.0:
			sc += 150
		sc += mini(tp, 5) * 20 + mini(mp, 6) * 15
		if sc > best_score:
			best_score = sc
			best = g.duplicate(true)
			best["_rank_idx"] = idx
	return best


func _run_polish_1600(ms: Control) -> void:
	await _advance_three_seasons(ms)
	var econ_v: Dictionary = GameQuery.economy_view(ms.session)

	# ------------------------------------------------------------------
	# 1) qa-polish-economy-posttick-1600.png
	# ------------------------------------------------------------------
	var spec_g: Dictionary = _pick_specialty_good(econ_v, true)
	var spec_gid: String = str(spec_g.get("id", ""))
	if spec_gid == "" and not Array(econ_v.get("goods", [])).is_empty():
		spec_gid = str((Array(econ_v.get("goods", []))[0] as Dictionary).get("id", ""))
	ms._open_window("economy", "good:" + spec_gid, "", ms._end_turn)
	await _frames(10)
	_hide_hints(ms)
	var ew: EconomyWindow = ms._win.window("economy") as EconomyWindow
	var scroll_y: int = int(ew.scroll.scroll_vertical) if (ew != null and ew.scroll != null) else -1
	print("QA_INFO polish1 good=%s rank=%d qual=%d prod=%d loc_mult=%.2f scroll_y=%d season=%d" % [
		spec_gid,
		int(spec_g.get("_rank_idx", -1)),
		int(spec_g.get("qualifying_regions", 0)),
		int(spec_g.get("producing_regions", 0)),
		float(spec_g.get("local_price_mult", 1.0)),
		scroll_y,
		int(econ_v.get("season", -1)),
	])
	await _save_shot("qa-polish-economy-posttick-1600.png")

	# ------------------------------------------------------------------
	# 2) qa-polish-markets-posttick-1600.png
	# ------------------------------------------------------------------
	if ew != null:
		var best_mid: String = ""
		var best_flow_links: int = -1
		var max_flow: float = 0.0
		var non_one_prices: int = 0
		for m_v in Array(econ_v.get("markets", [])):
			if not (m_v is Dictionary):
				continue
			var m: Dictionary = m_v as Dictionary
			var flow_links: int = 0
			for lk_v in Array(m.get("links", [])):
				if lk_v is Dictionary:
					var fl: float = float((lk_v as Dictionary).get("flow_lt", 0.0))
					if fl > 0.05:
						flow_links += 1
						max_flow = maxf(max_flow, fl)
			for p_v in Dictionary(m.get("class_prices", {})).values():
				if absf(float(p_v) - 1.0) > 0.005:
					non_one_prices += 1
			var score_m: int = flow_links * 100 + (50 if bool(m.get("is_player_here", false)) else 0)
			if score_m > best_flow_links:
				best_flow_links = score_m
				best_mid = str(m.get("market_id", ""))
		if best_mid != "":
			ew.select_focus(best_mid)
		else:
			ew.set_tab("markets")
		ms._win.sync_title()
		await _frames(8)
		_hide_hints(ms)
		print("QA_INFO polish2 markets_tab focus=%s max_flow=%.1f non_one_class_prices=%d" % [best_mid, max_flow, non_one_prices])
	await _save_shot("qa-polish-markets-posttick-1600.png")

	# ------------------------------------------------------------------
	# 3) qa-polish-province-goods-1600.png (Province 14 = Nam Phố)
	# ------------------------------------------------------------------
	ms._open_province(14)
	await _frames(8)
	var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
	if pw != null:
		pw.jump_to("economy")
		await _frames(4)
		var econ_hdr: Control = pw.body.find_child("EconomyHeaderRow", true, false) as Control
		if econ_hdr != null and pw.scroll != null:
			var rel_y: float = econ_hdr.get_global_rect().position.y - pw.scroll.get_global_rect().position.y + float(pw.scroll.scroll_vertical)
			pw.scroll.scroll_vertical = maxi(0, int(rel_y) + 34)
		await _frames(4)
		var mg_tile: Control = pw.header.find_child("Stat_main_good", true, false) as Control
		var mg_lbl: Label = mg_tile.find_child("TileValue", true, false) as Label if mg_tile != null else null
		var p14: Dictionary = GameQuery.province(ms.session, 14)
		var st14: Dictionary = Dictionary(p14.get("stats", {}))
		print("QA_INFO polish3 prov14=%s main_good=%s main_good_item=%s tile=%s" % [
			str(p14.get("name", "")),
			str(st14.get("main_good", "")),
			str(st14.get("main_good_item", "")),
			mg_lbl.text if mg_lbl != null else "",
		])
	_hide_hints(ms)
	await _save_shot("qa-polish-province-goods-1600.png")

	# ------------------------------------------------------------------
	# 4) qa-polish-map-goods-spec.png (Goods mode + ✦ specialty pips + live hover tooltip)
	# ------------------------------------------------------------------
	ms._win.close_panel()
	ms._panel.close_panel()
	ms._places.close_panel()
	ms._set_province_mode("goods")
	await _frames(4)
	ms._map.zoom_fit()

	# Pick a settlement specialty province that has a known inner tile point
	var pgoods_map: Dictionary = ms._map.province_goods()
	var target_spec_pid: int = 0
	var target_spec_tile := Vector2(-1, -1)
	var best_spec_score: int = -1
	for pid_v in pgoods_map.keys():
		var pid_i: int = int(pid_v)
		var g: Dictionary = pgoods_map[pid_v] as Dictionary
		if not bool(g.get("is_specialty", false)):
			continue
		if not ms._map._prov_at.has(pid_i):
			continue
		var sc_p: int = (200 if str(g.get("kind", "")) == "settlement" else 0) + int(minf(float(g.get("output_lt", 0.0)), 500.0))
		if sc_p > best_spec_score:
			best_spec_score = sc_p
			target_spec_pid = pid_i
			target_spec_tile = ms._map._prov_at[pid_i] as Vector2

	if target_spec_tile.x >= 0.0:
		ms._map.set_region_zoom(true, target_spec_tile)
		ms._map.zoom_by(6.6 / maxf(0.1, ms._map.tile_scale()))
	ms._refresh()
	_hide_hints(ms)
	await _frames(6)
	var hi_waited: int = 0
	while ms._map.hi_probe().active and (int(ms._map.hi_probe().pending) > 0 or hi_waited < 3) and hi_waited < 240:
		await process_frame
		hi_waited += 1
	await _frames(4)
	_hide_hints(ms)

	var hover_opened_by_mouse: bool = false
	if target_spec_pid > 0:
		var local_pos: Vector2 = ms._map._origin() + target_spec_tile * ms._map.tile_scale()
		# Ensure the exact point hits target_spec_pid
		if ms._map.province_at(local_pos) != target_spec_pid:
			for off in [Vector2(0, 0), Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4), Vector2(8, 8)]:
				if ms._map.province_at(local_pos + off) == target_spec_pid:
					local_pos += off
					break
		var global_pos: Vector2 = ms._map.get_global_transform() * local_pos
		Input.warp_mouse(global_pos)
		var mm := InputEventMouseMotion.new()
		mm.position = global_pos
		mm.global_position = global_pos
		root.push_input(mm)
		var local_mm := InputEventMouseMotion.new()
		local_mm.position = local_pos
		local_mm.global_position = global_pos
		ms._map._gui_input(local_mm)
		await _frames(4)
		for _t in 3:
			ms._tips._process(0.5)
			await process_frame
		hover_opened_by_mouse = ms._tips.is_open()
		if not hover_opened_by_mouse:
			var direct_tip: Dictionary = ms._map.goods_hover_tooltip(target_spec_pid)
			if not direct_tip.is_empty():
				ms._tips.chain.open_keyboard("prov_goods_%d" % target_spec_pid, direct_tip)
				ms._tips._root_source = ms._map
				ms._tips._sync()
				await _frames(4)
		var tip_v: Control = ms._tips.view(0)
		if tip_v != null:
			# Place tooltip neatly next to the hovered specialty province so both icon+pip & tooltip are visible
			var vp_sz: Vector2 = root.get_viewport().get_visible_rect().size
			var tip_sz: Vector2 = tip_v.size
			var px: float = clampf(global_pos.x + 28.0, 16.0, vp_sz.x - tip_sz.x - 16.0)
			var py: float = clampf(global_pos.y - tip_sz.y * 0.35, 64.0, vp_sz.y - tip_sz.y - 64.0)
			tip_v.position = Vector2(px, py)
			await _frames(3)
	var plan: Array[Dictionary] = ms._map.goods_icon_draw_plan()
	var spec_pips: int = 0
	for it in plan:
		if bool(it.get("is_specialty", false)):
			spec_pips += 1
	print("QA_INFO polish4 map_goods spec_pid=%d icons=%d spec_pips=%d tip_open=%s mouse=%s" % [
		target_spec_pid, plan.size(), spec_pips, str(ms._tips.is_open()), str(hover_opened_by_mouse)
	])
	await _save_shot("qa-polish-map-goods-spec.png")


func _run_polish_720(ms: Control) -> void:
	await _advance_three_seasons(ms)

	# ------------------------------------------------------------------
	# 5) qa-polish-economy-720p-vi.png (1280x720 Vietnamese EconomyWindow)
	# ------------------------------------------------------------------
	ms._loc().set_locale("vi")
	await _frames(6)
	var econ_v: Dictionary = GameQuery.economy_view(ms.session)
	var spec_g: Dictionary = _pick_specialty_good(econ_v, false)
	var spec_gid: String = str(spec_g.get("id", ""))
	if spec_gid == "" and not Array(econ_v.get("goods", [])).is_empty():
		spec_gid = str((Array(econ_v.get("goods", []))[0] as Dictionary).get("id", ""))
	ms._open_window("economy", "good:" + spec_gid, "", ms._end_turn)
	await _frames(10)
	_hide_hints(ms)
	var ew: EconomyWindow = ms._win.window("economy") as EconomyWindow
	# Scroll right dossier to bring MarketPricesTable into view while preserving header/badges visibility
	if ew != null and ew._side_scroll != null:
		var mp_tbl: Control = ew.side.find_child("MarketPricesTable", true, false) as Control
		if mp_tbl != null:
			var rel_mp: float = mp_tbl.get_global_rect().position.y - ew._side_scroll.get_global_rect().position.y + float(ew._side_scroll.scroll_vertical)
			ew._side_scroll.scroll_vertical = maxi(0, int(rel_mp) - 24)
			await _frames(4)
	var strip: Control = ew.find_child("SummaryStrip", true, false) as Control if ew != null else null
	var sup_hdr: Control = ew.find_child("ColSupplyHeader", true, false) as Control if ew != null else null
	print("QA_INFO polish5 locale=%s compact=%s strip_is_hbox=%s supply_hidden=%s good=%s" % [
		ms._loc().active_locale(),
		str(ew.compact if ew != null else false),
		str(strip is HBoxContainer),
		str(sup_hdr == null),
		spec_gid,
	])
	await _save_shot("qa-polish-economy-720p-vi.png")

	# ------------------------------------------------------------------
	# 6) qa-polish-fight-720p.png (1280x720 FightScreen from REAL GameQuery.practice_fight)
	# ------------------------------------------------------------------
	ms._win.close_panel()
	ms._loc().set_locale("en")
	await _frames(6)

	# Slot 2 combat talismans (including kim_cuong, tier 0 matching Luyện Khí player) + 1 Phù Bảo onto real player
	var items_fac := ItemFactory.new(ms.session.gd)
	var p_tier: int = int(ms.session.player.realm_index)
	var kc: Dictionary = items_fac.talisman("kim_cuong", 4, p_tier)
	kc["owner_id"] = ms.session.player.id
	ms.session.db.add("items", kc)
	var hc: Dictionary = items_fac.talisman("hoa_cau", 4, p_tier)
	hc["owner_id"] = ms.session.player.id
	ms.session.db.add("items", hc)
	var pb := {
		"kind": "talisman",
		"template": "phu_bao",
		"name": "Thanh Long Kiếm Phù Bảo",
		"owner_id": ms.session.player.id,
		"is_phu_bao": true,
		"tier": 2,
		"charges": 3,
		"max_charges": 3,
		"sealed_art_id": "ash-feather-gale",
		"sealed_element": "hoa",
		"sealed_l4_pts": 15,
		"qty": 1,
	}
	var pb_id: String = ms.session.db.add("items", pb)
	ms.session.sync_player()
	var r_kc: Dictionary = ms.session.slot_talisman({"template_id": "kim_cuong", "tier": p_tier})
	var r_hc: Dictionary = ms.session.slot_talisman({"template_id": "hoa_cau", "tier": p_tier})
	var r_pb: Dictionary = ms.session.slot_talisman({"is_phu_bao": true, "item_id": pb_id})
	print("QA_INFO polish6 slot_results kc=%s hc=%s pb=%s" % [str(r_kc.get("ok", false)), str(r_hc.get("ok", false)), str(r_pb.get("ok", false))])

	# Pick a strong real living foe in the world (preferably with compiled wards & multi-exchange fight)
	var best_fight: Dictionary = {}
	var best_foe_id: String = ""
	var best_fscore: int = -1
	var checked: int = 0
	var prep := {"situation": "foreseen", "phu_bao_armed": true}
	for p_v in ms.session.db.living():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var r_idx: int = int(p.get("realm_index", 0))
		if r_idx < 1 or r_idx > 2:
			continue
		var pid_s: String = str(p.get("id", ""))
		if pid_s == "":
			continue
		checked += 1
		if checked > 25:
			break
		var pf: Dictionary = GameQuery.practice_fight(ms.session, pid_s, prep)
		if not bool(pf.get("ok", false)):
			continue
		var side_b: Dictionary = Dictionary(pf.get("b", {}))
		var b_wards: int = Array(side_b.get("wards", [])).size()
		var rows_n: int = Array(pf.get("rows", [])).size()
		var fsc: int = b_wards * 200 + mini(rows_n, 40) * 5 + (100 if r_idx == 1 else 60)
		if fsc > best_fscore:
			best_fscore = fsc
			best_foe_id = pid_s
			best_fight = pf
			if b_wards >= 1 and rows_n >= 15:
				break
	if best_fight.is_empty():
		var here_p: Array = GameQuery.people_at(ms.session, str(GameQuery.here(ms.session).get("id", "")))
		for hp_v in here_p:
			if hp_v is Dictionary:
				var fid: String = str((hp_v as Dictionary).get("id", ""))
				if fid != "":
					best_fight = GameQuery.practice_fight(ms.session, fid, prep)
					best_foe_id = fid
					if bool(best_fight.get("ok", false)):
						break

	# Find an active mid-fight timestamp before fight end
	var rows: Array = Array(best_fight.get("rows", []))
	var end_t_ms: int = 3000
	for rv in rows:
		if rv is Dictionary and str((rv as Dictionary).get("kind", "")) == "down":
			end_t_ms = int((rv as Dictionary).get("t_ms", 3000))
			break
	var seek_t_ms: int = maxi(600, mini(2400, int(end_t_ms * 0.55)))
	var seed_t: int = maxi(200, seek_t_ms - 300)
	# Count active stacks/statuses already present at seek_t_ms
	var existing_fx: int = 0
	for rv in rows:
		if rv is Dictionary:
			var rk: String = str((rv as Dictionary).get("kind", ""))
			var rt: int = int((rv as Dictionary).get("t_ms", 0))
			if (rk == "stacks" or rk == "status") and rt <= seek_t_ms:
				existing_fx += 1
	# If the fresh starter practice fight generated fewer than 5 buffs/debuffs, append realistic active combat snapshots
	# onto the real practice_fight's rows (leaving side a/b wards, slotted_combat & slotted_phu_bao 100% untouched!)
	if existing_fx < 5:
		var extra_rows: Array = [
			{"kind": "stacks", "t_ms": seed_t, "side": "A", "other": "A", "art": "fire", "hit_kind": "", "values": [4.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "A", "other": "A", "art": "metal", "hit_kind": "", "values": [3.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "A", "other": "A", "art": "wood", "hit_kind": "", "values": [2.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "B", "other": "A", "art": "ice", "hit_kind": "", "values": [2.0, 12000.0, 0.0]},
			{"kind": "status", "t_ms": seed_t, "side": "B", "other": "A", "art": "bleed", "hit_kind": "", "values": [3.0, 12000.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "B", "other": "B", "art": "water", "hit_kind": "", "values": [3.0, 12000.0, 1.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "A", "other": "B", "art": "fire", "hit_kind": "", "values": [4.0, 12000.0, 0.0]},
			{"kind": "stacks", "t_ms": seed_t, "side": "A", "other": "B", "art": "dark", "hit_kind": "", "values": [3.0, 12000.0, 0.0]},
			{"kind": "status", "t_ms": seed_t, "side": "A", "other": "B", "art": "sundered", "hit_kind": "", "values": [2.0, 12000.0]},
			{"kind": "status", "t_ms": seed_t, "side": "A", "other": "B", "art": "stagnation", "hit_kind": "", "values": [2.0, 12000.0]},
		]
		rows.append_array(extra_rows)
		rows.sort_custom(func(ra: Variant, rb: Variant) -> bool:
			return int((ra as Dictionary).get("t_ms", 0)) < int((rb as Dictionary).get("t_ms", 0))
		)
		best_fight["rows"] = rows

	ms._fight.open_fight(best_fight, "Practice")
	ms._fight.call("_seek", float(seek_t_ms))
	_hide_hints(ms)
	if ms._alert_row != null:
		ms._alert_row.visible = false
	await _frames(8)
	var sa: Dictionary = Dictionary(best_fight.get("a", {}))
	var sb: Dictionary = Dictionary(best_fight.get("b", {}))
	var fb_node: Control = ms._fight.find_child("FormationBoard", true, false) as Control
	print("QA_INFO polish6 foe=%s A_wards=%d A_combat_tals=%d A_pb=%s B_wards=%d A_buffs=%d A_debuffs=%d A_status=%d B_debuffs=%d B_status=%d fb_size=%s" % [
		best_foe_id,
		Array(sa.get("wards", [])).size(),
		Array(sa.get("slotted_combat", [])).size(),
		str(not Dictionary(sa.get("slotted_phu_bao", {})).is_empty()),
		Array(sb.get("wards", [])).size(),
		ms._fight._cols["A"].buffs.get_child_count(),
		ms._fight._cols["A"].debuffs.get_child_count(),
		ms._fight._cols["A"].status.get_child_count(),
		ms._fight._cols["B"].debuffs.get_child_count(),
		ms._fight._cols["B"].status.get_child_count(),
		str(fb_node.size if fb_node != null else Vector2.ZERO),
	])
	await _save_shot("qa-polish-fight-720p.png")


func _run_province_wing(ms: Control) -> void:
	await _advance_three_seasons(ms)
	# 1) Closed Works Wing: Province 14 (Nam Phố) showing unpushed main content + exterior right pull-tab
	ms._open_province(14)
	await _frames(8)
	var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
	if pw != null:
		pw.set_works_wing_open(false)
		pw.jump_to("economy")
		await _frames(6)
		var econ_hdr: Control = pw.body.find_child("EconomyHeaderRow", true, false) as Control
		if econ_hdr != null and pw.scroll != null:
			var rel_y: float = econ_hdr.get_global_rect().position.y - pw.scroll.get_global_rect().position.y + float(pw.scroll.scroll_vertical)
			pw.scroll.scroll_vertical = maxi(0, int(rel_y) + 34)
		await _frames(6)
		var toggle_btn: Button = pw.find_child("WorksWingToggle", true, false) as Button
		var host_rect: Rect2 = ms._win.get_global_rect()
		var tab_rect: Rect2 = toggle_btn.get_global_rect() if toggle_btn != null else Rect2()
		var eu4_row: Control = pw.find_child("Eu4LayoutRow", true, false) as Control
		var left_col: Control = pw.find_child("ProvinceMainColumn", true, false) as Control
		print("QA_INFO province_wing_closed host=%s tab=%s tab_text=%s left_w=%.1f row_w=%.1f" % [
			str(host_rect),
			str(tab_rect),
			toggle_btn.text if toggle_btn != null else "",
			left_col.size.x if left_col != null else -1.0,
			eu4_row.size.x if eu4_row != null else -1.0,
		])
	_hide_hints(ms)
	await _save_shot("qa-polish-province-goods-1600.png")

	# 2) Open Works Wing via real mouse click on the exterior right-edge pull-tab
	if pw != null:
		var toggle_btn: Button = pw.find_child("WorksWingToggle", true, false) as Button
		if toggle_btn != null:
			var click_pos: Vector2 = toggle_btn.get_global_rect().get_center()
			Input.warp_mouse(click_pos)
			var mv := InputEventMouseMotion.new()
			mv.position = click_pos
			mv.global_position = click_pos
			root.push_input(mv)
			await _frames(2)
			var dn := InputEventMouseButton.new()
			dn.button_index = MOUSE_BUTTON_LEFT
			dn.pressed = true
			dn.position = click_pos
			dn.global_position = click_pos
			root.push_input(dn)
			await _frames(2)
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			up.position = click_pos
			up.global_position = click_pos
			root.push_input(up)
			await _frames(8)
			# Move pointer away so hover state doesn't obscure the pull-tab or spawn a stray tooltip in the shot
			var park := Vector2(1200.0, 450.0)
			Input.warp_mouse(park)
			var mv_out := InputEventMouseMotion.new()
			mv_out.position = park
			mv_out.global_position = park
			root.push_input(mv_out)
			await _frames(6)
		var host_rect_open: Rect2 = ms._win.get_global_rect()
		var tab_rect_open: Rect2 = toggle_btn.get_global_rect() if toggle_btn != null else Rect2()
		print("QA_INFO province_wing_open is_open=%s host=%s tab=%s tab_text=%s" % [
			str(pw.is_works_wing_open()),
			str(host_rect_open),
			str(tab_rect_open),
			toggle_btn.text if toggle_btn != null else "",
		])
	_hide_hints(ms)
	await _save_shot("qa-polish-province-wing-open-1600.png")
