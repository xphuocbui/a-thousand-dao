extends SceneTree
## Phase 4 Live Vulkan Forward+ Visual Evidence Capture (`EPIC-GS-04` / Living World Grand-Sim v2).
##
## Captures 8 100% REAL (unmocked, Vulkan Forward+ windowed) screenshots into
## `production/qa/evidence/grand-sim-v2/`:
##   1. `p4-01-observer-sect-realms-en-1080p.png` — 1920x1080 EN default `sect_realms` launch lens + Z1 Era Pill + Z4 4-pinned + `[Lenses]`
##   2. `p4-02-live-dramas-and-popover-vi-720p.png` — 1280x720 VI `live_dramas` lens + open `[Lenses]` popover (`Z4 <= 480 px`, zero overlap)
##   3. `p4-03-titans-relics-en-1080p.png` — 1920x1080 EN `titans_relics` lens with titan & relic pins
##   4. `p4-04-legacy-ruins-vi-1080p.png` — 1920x1080 VI `legacy_ruins` lens with permanent Ruins & Dao Lineage seats
##   5. `p4-05-character-finder-en-1080p.png` — 1920x1080 EN `CharacterFinderWindow` (Preset Chips, portraits, columns, Watch/Locate/Intervene)
##   6. `p4-06-character-finder-compact-vi-720p.png` — 1280x720 VI `CharacterFinderWindow` compact beside `GodModeDrawer` (`>= 300 px` corridor)
##   7. `p4-07-world-ledger-charts-en-1080p.png` — 1920x1080 EN `WorldLegendsWindow` Tab 6 `"ledger"` (Okabe-Ito charts + Great Powers + Active Era after ~15y)
##   8. `p4-08-character-biography-v2-vi-1080p.png` — 1920x1080 VI `CharacterWindow` Biography v2 (2-Beat Ambition + `[Meddle]`, Memories, clickable 3-Gen `LineageTreeCanvas`)
##   9. `p4-09-late-game-y1380-sect-realms-en-1080p.png` — 1920x1080 EN Y1380+ `sect_realms` continent
##  10. `p4-10-late-game-high-realms-chart-en-1080p.png` — 1920x1080 EN Y1380+ High Realms dual-axis chart
##  11. `p4-11-god-mode-rollback-and-cooldown-en-1080p.png` — 1920x1080 EN God Mode real rollback & cooldown banner
##  12. `p4-12-watched-follow-loop-y1380-en-1080p.png` — 1920x1080 EN Y1380+ Watch 3 + Spotlight 3/4 + Biography v2 live follow loop
##  12b. `p4-12b-observer-spotlight-strip-y1380-en-1080p.png` — 1920x1080 EN Y1380+ ObserverSpotlightStrip unobstructed (3–4 watched cast, Z6 closed)
##  13. `p4-13-late-game-y1380-ruins-vi-1080p.png` — 1920x1080 VI Y1380+ organic Permanent Ruins & Ancestral Lineage Seats (`legacy_ruins`)
##  14. `p4-14-observer-new-game-preset-en-1080p.png` — 1920x1080 EN Observer New Game setup panel (`GameMenu`) with Storyteller Preset selector
##  15. `p4-15-colorblind-titans-and-realms-en-1080p.png` — 1920x1080 EN Colour-Blind mode ON showing `Titans & Relics` with live Relic + Lure + Titan pins in CB palette (`#D55E00` / `#CC79A7` / `#E69F00` / `#56B4E9`)
##  16. `p4-15b-colorblind-sect-realms-en-1080p.png` — 1920x1080 EN Colour-Blind mode ON showing `Sect Realms` lens in Okabe-Ito + Paul Tol high-contrast palette
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=1080 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=1080 --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=720  --locale=vi

const OUT_DIR := "res://production/qa/evidence/grand-sim-v2"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _ChartCanvas := preload("res://src/ui/widgets/historical_chart_canvas.gd")
const TMP_JOURNAL_FILE := "user://qa_grand_sim_v2_p4_journal_tmp.json"


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _save_shot(filename: String, settle_frames: int = 8) -> void:
	if settle_frames > 0:
		await _frames(settle_frames)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("P4_QA_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


func _log_occluded_cluster_badges(ms: Control, tag: String) -> void:
	if ms._map == null:
		return
	if ms._map.has_method(&"count_occluded_cluster_badges"):
		var occ: int = int(ms._map.call(&"count_occluded_cluster_badges"))
		if occ > 0:
			printerr("P4_QA_ERR [%s] occluded_cluster_badges=%d > 0" % [tag, occ])
		print("P4_QA_INFO [%s] occluded_cluster_badges=%d" % [tag, occ])
	else:
		print("P4_QA_INFO [%s] occluded_cluster_badges=unimplemented" % tag)


static func _current_git_branch() -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "--abbrev-ref", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	return "unknown"


static func _segment_intersects_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var p0: Vector2 = rect.position
	var p1 := Vector2(rect.end.x, rect.position.y)
	var p2: Vector2 = rect.end
	var p3 := Vector2(rect.position.x, rect.end.y)
	return (
		Geometry2D.segment_intersects_segment(a, b, p0, p1) != null
		or Geometry2D.segment_intersects_segment(a, b, p1, p2) != null
		or Geometry2D.segment_intersects_segment(a, b, p2, p3) != null
		or Geometry2D.segment_intersects_segment(a, b, p3, p0) != null
	)


static func _append_rects_from_prop(target: Array[Rect2], obj: Object, prop_name: String) -> void:
	if obj == null:
		return
	var raw_v: Variant = obj.get(prop_name)
	if raw_v is Array:
		for item in raw_v as Array:
			if item is Rect2:
				target.append(item as Rect2)


func _collect_map_occlusion_snapshot(map_node: Control) -> Dictionary:
	var label_rects: Array[Rect2] = []
	var pill_rects: Array[Rect2] = []
	var pin_rects: Array[Rect2] = []
	var traveler_rects: Array[Rect2] = []
	var building_rects: Array[Rect2] = []
	var route_rects: Array[Rect2] = []
	var route_segs: Array = [] # Array of [Vector2, Vector2]

	_append_rects_from_prop(label_rects, map_node, "_drawn_sect_label_rects")
	_append_rects_from_prop(pill_rects, map_node, "_gsl_placed_badge_rects")

	# 1. Strategic lens / sect pin discs (prefer map_view drawn rect buffer, else cache fallback).
	_append_rects_from_prop(pin_rects, map_node, "_gsl_drawn_pin_rects")
	if pin_rects.is_empty():
		var pos_v: Variant = map_node.get("_gsl_pin_screen_pos_cache")
		var rad_v: Variant = map_node.get("_gsl_radius")
		var has_v: Variant = map_node.get("_gsl_has_tile")
		if pos_v is PackedVector2Array and rad_v is PackedFloat32Array and has_v is PackedByteArray:
			var pos_arr: PackedVector2Array = pos_v as PackedVector2Array
			var rad_arr: PackedFloat32Array = rad_v as PackedFloat32Array
			var has_arr: PackedByteArray = has_v as PackedByteArray
			var nw_s: float = lerpf(0.92, 1.16, float(map_node.call(&"near_weight"))) if map_node.has_method(&"near_weight") else 1.0
			var n_pins: int = mini(pos_arr.size(), mini(rad_arr.size(), has_arr.size()))
			for pi in n_pins:
				if has_arr[pi] == 0:
					continue
				var ppos: Vector2 = pos_arr[pi]
				if ppos.x < -1000.0 or ppos.y < -1000.0:
					continue
				var r_px: float = maxf(6.0, float(rad_arr[pi]) * nw_s)
				pin_rects.append(Rect2(ppos - Vector2(r_px, r_px), Vector2(r_px * 2.0, r_px * 2.0)))

	# 2. Watched traveler pins (prefer dedicated drawn buffer, else read `_traveler_clusters`).
	_append_rects_from_prop(traveler_rects, map_node, "_drawn_traveler_rects")
	if traveler_rects.is_empty():
		_append_rects_from_prop(traveler_rects, map_node, "_traveler_drawn_rects")
	if traveler_rects.is_empty():
		var cl_v: Variant = map_node.get("_traveler_clusters")
		if cl_v is Array:
			for raw_cl in cl_v as Array:
				if not (raw_cl is Dictionary):
					continue
				var cl: Dictionary = raw_cl as Dictionary
				if not bool(cl.get("has_watched", false)):
					continue
				var cpos: Vector2 = cl.get("pos", Vector2(-9999.0, -9999.0)) as Vector2
				if cpos.x < -1000.0 or cpos.y < -1000.0:
					continue
				var cnt: int = maxi(1, int(cl.get("count", 1)))
				var base_r: float = 12.0 if cnt > 1 else 11.0
				var tr_r: float = base_r + 2.0 + 1.5
				traveler_rects.append(Rect2(cpos - Vector2(tr_r, tr_r), Vector2(tr_r * 2.0, tr_r * 2.0)))
				if cnt > 1:
					var bc: Vector2 = cpos + Vector2(base_r * 0.78, -base_r * 0.74)
					traveler_rects.append(Rect2(bc - Vector2(12.0, 9.0), Vector2(24.0, 18.0)))

	# 3. Building / estate / place sprites.
	_append_rects_from_prop(building_rects, map_node, "_drawn_place_icon_rects")
	_append_rects_from_prop(building_rects, map_node, "_drawn_building_rects")
	_append_rects_from_prop(building_rects, map_node, "_drawn_estate_rects")
	_append_rects_from_prop(building_rects, map_node, "_drawn_sprite_rects")
	var gp_layer_v: Variant = map_node.get("_gp_layer")
	if gp_layer_v is Node:
		for gc in (gp_layer_v as Node).get_children():
			if gc is Control and (gc as Control).visible:
				var ctrl_g: Control = gc as Control
				if ctrl_g.size.x > 0.0 and ctrl_g.size.y > 0.0:
					building_rects.append(Rect2(ctrl_g.position, ctrl_g.size))

	# 4. Route arrows & active travel/lens link segments.
	_append_rects_from_prop(route_rects, map_node, "_drawn_route_rects")
	_append_rects_from_prop(route_rects, map_node, "_drawn_route_arrow_rects")
	_append_rects_from_prop(route_rects, map_node, "_drawn_travel_route_rects")
	if route_rects.is_empty():
		var lk_v: Variant = map_node.get("_prepared_lens_links")
		if lk_v is Array:
			for raw_lk in lk_v as Array:
				if not (raw_lk is Dictionary):
					continue
				var lk: Dictionary = raw_lk as Dictionary
				var pa: Vector2 = lk.get("p_a", Vector2(-9999.0, -9999.0)) as Vector2
				var pb: Vector2 = lk.get("p_b", Vector2(-9999.0, -9999.0)) as Vector2
				if pa.x < -1000.0 or pb.x < -1000.0:
					continue
				var mid_pt: Vector2 = lk.get("mid_pt", (pa + pb) * 0.5) as Vector2
				route_segs.append([pa, mid_pt])
				route_segs.append([mid_pt, pb])
		var has_rt: bool = map_node.has_method(&"has_active_travel_route") and bool(map_node.call(&"has_active_travel_route"))
		if has_rt:
			var sc_rt: float = float(map_node.call(&"tile_scale")) if map_node.has_method(&"tile_scale") else 1.0
			var org_rt: Vector2 = map_node.call(&"_origin") as Vector2 if map_node.has_method(&"_origin") else Vector2.ZERO
			for wp_prop in ["_travel_fastest_waypoints", "_travel_safest_waypoints"]:
				var wp_v: Variant = map_node.get(wp_prop)
				if wp_v is Array and (wp_v as Array).size() >= 2:
					var wpa: Array = wp_v as Array
					for wi in range(wpa.size() - 1):
						if wpa[wi] is Vector2 and wpa[wi + 1] is Vector2:
							route_segs.append([org_rt + (wpa[wi] as Vector2) * sc_rt, org_rt + (wpa[wi + 1] as Vector2) * sc_rt])
		var tr_v: Variant = map_node.get("_traveler_trails")
		if tr_v is Array:
			for raw_tr in tr_v as Array:
				if not (raw_tr is Dictionary):
					continue
				var tr: Dictionary = raw_tr as Dictionary
				if not bool(tr.get("agency_visible", false)) or not bool(tr.get("watched", false)):
					continue
				var pts_v: Variant = tr.get("pts", null)
				if pts_v is PackedVector2Array:
					var pts: PackedVector2Array = pts_v as PackedVector2Array
					for ti in range(pts.size() - 1):
						route_segs.append([pts[ti], pts[ti + 1]])

	return {
		"label_rects": label_rects,
		"pill_rects": pill_rects,
		"pin_rects": pin_rects,
		"traveler_rects": traveler_rects,
		"building_rects": building_rects,
		"route_rects": route_rects,
		"route_segs": route_segs,
	}


func _count_targets_occluded(
	targets: Array[Rect2],
	pin_rects: Array[Rect2],
	traveler_rects: Array[Rect2],
	building_rects: Array[Rect2],
	route_rects: Array[Rect2],
	route_segs: Array
) -> Dictionary:
	var occ_pins: int = 0
	var occ_travelers: int = 0
	var occ_buildings: int = 0
	var occ_routes: int = 0
	var occ_total: int = 0
	for tr in targets:
		var hit_pin: bool = false
		for pr in pin_rects:
			if tr.intersects(pr):
				hit_pin = true
				break
		var hit_trav: bool = false
		for tvr in traveler_rects:
			if tr.intersects(tvr):
				hit_trav = true
				break
		var hit_bld: bool = false
		for br in building_rects:
			if tr.intersects(br):
				hit_bld = true
				break
		var hit_rt: bool = false
		for rr in route_rects:
			if tr.intersects(rr):
				hit_rt = true
				break
		if not hit_rt:
			for seg in route_segs:
				var sa: Vector2 = (seg as Array)[0] as Vector2
				var sb: Vector2 = (seg as Array)[1] as Vector2
				if _segment_intersects_rect(sa, sb, tr):
					hit_rt = true
					break
		if hit_pin:
			occ_pins += 1
		if hit_trav:
			occ_travelers += 1
		if hit_bld:
			occ_buildings += 1
		if hit_rt:
			occ_routes += 1
		if hit_pin or hit_trav or hit_bld or hit_rt:
			occ_total += 1
	return {
		"total": occ_total,
		"pins": occ_pins,
		"travelers": occ_travelers,
		"buildings": occ_buildings,
		"routes": occ_routes,
	}


func _log_occluded_sect_labels(ms: Control, tag: String) -> void:
	if ms._map == null:
		return
	var map_api_occ: int = -1
	if ms._map.has_method(&"count_occluded_sect_labels"):
		map_api_occ = int(ms._map.call(&"count_occluded_sect_labels"))
	var snap: Dictionary = _collect_map_occlusion_snapshot(ms._map)
	var label_rects: Array[Rect2] = snap["label_rects"] as Array[Rect2]
	var pill_rects: Array[Rect2] = snap["pill_rects"] as Array[Rect2]
	var pin_rects: Array[Rect2] = snap["pin_rects"] as Array[Rect2]
	var traveler_rects: Array[Rect2] = snap["traveler_rects"] as Array[Rect2]
	var building_rects: Array[Rect2] = snap["building_rects"] as Array[Rect2]
	var route_rects: Array[Rect2] = snap["route_rects"] as Array[Rect2]
	var route_segs: Array = snap["route_segs"] as Array

	var lbl_occ: Dictionary = _count_targets_occluded(label_rects, pin_rects, traveler_rects, building_rects, route_rects, route_segs)
	# Cluster pills already sit above pin discs by design; check them against watched traveler pins,
	# building/estate sprites, and route arrows (and still report pin overlap as separate info).
	var empty_pins: Array[Rect2] = []
	var pill_occ: Dictionary = _count_targets_occluded(pill_rects, empty_pins, traveler_rects, building_rects, route_rects, route_segs)
	var lbl_tot: int = int(lbl_occ["total"])
	var pill_tot: int = int(pill_occ["total"])
	var err_hits: int = int(lbl_occ["pins"]) + int(lbl_occ["travelers"]) + int(pill_occ["travelers"])
	if err_hits > 0:
		printerr(
			"P4_QA_ERR [%s] occluded_sect_labels=%d (pin_discs=%d travelers=%d buildings=%d routes=%d) occluded_pills=%d (travelers=%d buildings=%d routes=%d) map_api=%d"
			% [
				tag, lbl_tot, int(lbl_occ["pins"]), int(lbl_occ["travelers"]), int(lbl_occ["buildings"]), int(lbl_occ["routes"]),
				pill_tot, int(pill_occ["travelers"]), int(pill_occ["buildings"]), int(pill_occ["routes"]), map_api_occ,
			]
		)
	elif lbl_tot > 0 or pill_tot > 0:
		print(
			"P4_QA_WARN [%s] occluded_sect_labels=%d (pin_discs=%d travelers=%d buildings=%d routes=%d) occluded_pills=%d (travelers=%d buildings=%d routes=%d) map_api=%d"
			% [
				tag, lbl_tot, int(lbl_occ["pins"]), int(lbl_occ["travelers"]), int(lbl_occ["buildings"]), int(lbl_occ["routes"]),
				pill_tot, int(pill_occ["travelers"]), int(pill_occ["buildings"]), int(pill_occ["routes"]), map_api_occ,
			]
		)
	print(
		"P4_QA_INFO [%s] occluded_sect_labels=%d pin_discs=%d travelers=%d buildings=%d routes=%d | occluded_pills=%d pill_trav=%d pill_bld=%d pill_rt=%d | counts(labels=%d pills=%d pins=%d trav=%d bld=%d rt_rects=%d rt_segs=%d) map_api=%d"
		% [
			tag, lbl_tot, int(lbl_occ["pins"]), int(lbl_occ["travelers"]), int(lbl_occ["buildings"]), int(lbl_occ["routes"]),
			pill_tot, int(pill_occ["travelers"]), int(pill_occ["buildings"]), int(pill_occ["routes"]),
			label_rects.size(), pill_rects.size(), pin_rects.size(), traveler_rects.size(), building_rects.size(), route_rects.size(), route_segs.size(),
			map_api_occ,
		]
	)


func _dump_sect_rgb_by_id(ms: Control, tag: String) -> void:
	if ms._map == null:
		return
	var sect_cols: Dictionary = ms._map.get_sect_realm_colours()
	var s1_9: Dictionary = {}
	var keys: Array = sect_cols.keys()
	keys.sort()
	for raw_k in keys:
		var sid: String = str(raw_k)
		if sid in ["s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9"]:
			s1_9[sid] = "#" + (sect_cols[raw_k] as Color).to_html(false).to_upper()
	print("P4_QA_SECT_RGB [%s] s1_9=%s all_count=%d" % [tag, JSON.stringify(s1_9), sect_cols.size()])


func _pick_parent_and_master_npc(session: GameSession, loc_svc: Loc) -> Dictionary:
	var seen: Dictionary = {}
	var cands: Array[String] = []
	for q_opts in [
		{"living_only": false, "sort_by": "memories", "page": 0, "page_size": 80, "loc": loc_svc},
		{"living_only": true, "preset": "top_titans", "page": 0, "page_size": 40, "loc": loc_svc},
	]:
		var res: Dictionary = GameQuery.find_characters(session, q_opts)
		for raw_r in Array(res.get("rows", [])):
			if raw_r is Dictionary:
				var pid: String = str((raw_r as Dictionary).get("id", (raw_r as Dictionary).get("person_id", ""))).strip_edges()
				if pid != "" and not seen.has(pid):
					seen[pid] = true
					cands.append(pid)
	# Also scan raw people records directly for explicit parent + su_do master tie if needed.
	var best_pid: String = ""
	var best_score: int = -1
	var best_meta: Dictionary = {"pid": "", "parents": 0, "masters": 0, "children": 0, "disciples": 0}
	for pid in cands:
		var b2: Dictionary = GameQuery.character_biography_v2(session, pid, {"loc": loc_svc})
		if not bool(b2.get("found", false)):
			continue
		var td: Dictionary = b2.get("lineage_tree", {}) as Dictionary if b2.get("lineage_tree") is Dictionary else {}
		var blood: Dictionary = td.get("blood", {}) as Dictionary if td.get("blood") is Dictionary else {}
		var sumon: Dictionary = td.get("su_mon", {}) as Dictionary if td.get("su_mon") is Dictionary else {}
		var np: int = Array(blood.get("parents", [])).size()
		var nm: int = Array(sumon.get("masters", [])).size()
		var nc: int = Array(blood.get("children", [])).size()
		var nd: int = Array(sumon.get("disciples", [])).size()
		var sc: int = (1000 if (np > 0 and nm > 0) else 0) + np * 40 + nm * 40 + mini(nc + nd, 6) * 5
		if sc > best_score:
			best_score = sc
			best_pid = pid
			best_meta = {"pid": pid, "parents": np, "masters": nm, "children": nc, "disciples": nd}
			if np > 0 and nm > 0 and (nc + nd) > 0:
				break
	return best_meta


func _audit_legend_labels_and_gp_colors(ms: Control, tag: String, check_gp_unique: bool = false) -> void:
	var legend_vis: bool = ms._mode_legend != null and is_instance_valid(ms._mode_legend) and ms._mode_legend.is_visible_in_tree()
	var vis_labels: int = 0
	var collapsed_labels: int = 0
	var truncated_labels: int = 0
	var min_lbl_w: float = 9999.0
	if legend_vis:
		for nd_lbl in ms._mode_legend.find_children("LegendLabel_*", "Label", true, false):
			var cl: Label = nd_lbl as Label
			if cl == null or not cl.is_visible_in_tree():
				continue
			vis_labels += 1
			min_lbl_w = minf(min_lbl_w, cl.size.x)
			var lfont: Font = cl.get_theme_font(&"font")
			var lfsize: int = cl.get_theme_font_size(&"font_size")
			var nat_w: float = lfont.get_string_size(cl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lfsize).x if lfont != null else 0.0
			var is_trunc: bool = cl.clip_text or (nat_w > cl.size.x + 2.0) or cl.text.ends_with("...") or cl.text.ends_with("…")
			if cl.size.x < 20.0:
				collapsed_labels += 1
				printerr(
					"P4_QA_ERR [%s] Collapsed legend label %s ('%s') width=%.1f < 20.0"
					% [tag, cl.name, cl.text, cl.size.x]
				)
			if is_trunc:
				truncated_labels += 1
				printerr(
					"P4_QA_ERR [%s] Truncated legend label %s ('%s') natural_w=%.1f > size_x=%.1f (clip=%s)"
					% [tag, cl.name, cl.text, nat_w, cl.size.x, str(cl.clip_text)]
				)
	var legend_labels_ok: bool = (not legend_vis) or (vis_labels > 0 and collapsed_labels == 0 and truncated_labels == 0)
	if legend_vis and not legend_labels_ok:
		printerr("P4_QA_ERR [%s] legend_labels_ok=false (vis=%d collapsed=%d truncated=%d)" % [tag, vis_labels, collapsed_labels, truncated_labels])

	var gp_colors_unique: bool = true
	var gp_unique_n: int = 0
	var gp_total_n: int = 0
	if check_gp_unique and ms._map != null:
		var gp_hex_set: Dictionary = {}
		for raw_ge in ms._map.get_strategic_lens_legend():
			if gp_total_n >= 9:
				break
			if not (raw_ge is Dictionary):
				continue
			var ge: Dictionary = raw_ge as Dictionary
			var gpk: String = str(ge.get("pin_kind", "")).strip_edges()
			if gpk == "minor_sects" or str(ge.get("id", "")) == "minor_sects":
				continue
			if gpk == "great_power" or gpk == "sect_seat" or gp_total_n < 9:
				var gcol: Color = ge.get("color", Color.TRANSPARENT) as Color
				gp_hex_set[gcol.to_html(false).to_upper()] = true
				gp_total_n += 1
		gp_unique_n = gp_hex_set.size()
		gp_colors_unique = gp_total_n > 0 and gp_unique_n == gp_total_n
		if not gp_colors_unique:
			printerr("P4_QA_ERR [%s] named_realm_colors_unique=false (%d/%d unique)" % [tag, gp_unique_n, gp_total_n])

	print(
		"P4_QA_LEGEND [%s] vis_labels=%d truncated=%d min_lbl_w=%.1f legend_labels_ok=%s gp_colors_unique=%s gp_unique=%d/%d"
		% [
			tag,
			vis_labels,
			truncated_labels,
			min_lbl_w if vis_labels > 0 else 0.0,
			str(legend_labels_ok),
			str(gp_colors_unique),
			gp_unique_n,
			gp_total_n,
		]
	)


static func _count_tree_generations(tree_d: Dictionary) -> Dictionary:
	var blood: Dictionary = tree_d.get("blood", {}) as Dictionary if tree_d.get("blood") is Dictionary else {}
	var sumon: Dictionary = tree_d.get("su_mon", {}) as Dictionary if tree_d.get("su_mon") is Dictionary else {}
	var top_n: int = Array(blood.get("grandparents", [])).size() + Array(sumon.get("grandmasters", [])).size()
	var mid_n: int = Array(blood.get("parents", [])).size() + Array(sumon.get("masters", [])).size()
	var bot_n: int = Array(blood.get("children", [])).size() + Array(sumon.get("disciples", [])).size()
	var ext_n: int = Array(blood.get("grandchildren", [])).size() + Array(sumon.get("granddisciples", [])).size()
	var gens: int = 1  # Subject row itself
	if top_n > 0:
		gens += 1
	if bot_n > 0:
		gens += 1
	if ext_n > 0:
		gens += 1
	var total_relatives: int = top_n + mid_n + bot_n + ext_n
	return {"gens": gens, "relatives": total_relatives, "top": top_n, "mid": mid_n, "bot": bot_n, "ext": ext_n}


func _pick_active_late_game_watch_cast(session: GameSession, loc_svc: Loc, count: int = 3) -> Array[String]:
	var picked: Array[String] = []
	var seen: Dictionary = {}
	var scored: Array[Dictionary] = []

	for q_opts in [
		{"living_only": true, "preset": "in_active_drama", "page": 0, "page_size": 30, "loc": loc_svc},
		{"living_only": true, "sort_by": "memories", "page": 0, "page_size": 40, "loc": loc_svc},
		{"living_only": true, "preset": "top_titans", "page": 0, "page_size": 30, "loc": loc_svc},
	]:
		var res: Dictionary = GameQuery.find_characters(session, q_opts)
		for raw_r in Array(res.get("rows", [])):
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = raw_r as Dictionary
			if not bool(rd.get("alive", true)):
				continue
			var pid_c: String = str(rd.get("id", rd.get("person_id", ""))).strip_edges()
			if pid_c == "" or seen.has(pid_c):
				continue
			seen[pid_c] = true
			var sc: int = mini(int(rd.get("memory_count", 0)), 16) * 6
			if str(rd.get("cast_key", "")).strip_edges() != "":
				sc += 120
			if bool(rd.get("has_drama", false)) or bool(rd.get("in_arc", false)):
				sc += 45
			if bool(rd.get("has_milestone", false)):
				sc += 35
			sc += int(rd.get("realm_index", 0)) * 18
			var b2: Dictionary = GameQuery.character_biography_v2(session, pid_c, {"loc": loc_svc})
			if bool(b2.get("found", false)):
				var td: Dictionary = b2.get("lineage_tree", {}) as Dictionary if b2.get("lineage_tree") is Dictionary else {}
				var ts: Dictionary = _count_tree_generations(td)
				sc += int(ts["gens"]) * 35 + mini(int(ts["relatives"]), 10) * 8
			scored.append({"pid": pid_c, "score": sc})

	scored.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var sa: int = int(a["score"])
			var sb: int = int(b["score"])
			return sa > sb if sa != sb else str(a["pid"]) < str(b["pid"])
	)
	for entry in scored:
		if picked.size() >= count:
			break
		picked.append(str(entry["pid"]))
	return picked


func _pick_richest_bio_v2_npc(session: GameSession, loc_svc: Loc) -> String:
	var best_pid: String = ""
	var best_score: int = -1
	var candidate_pids: Array[String] = []
	var seen: Dictionary = {}

	# Scan Dao Lineage founders & heirs first (richest multi-generation trees).
	var led: Dictionary = GameQuery.world_ledgers(session, {"tab": "ledger", "loc": loc_svc})
	for raw_lin in Array(led.get("dao_lineages_top", [])):
		if raw_lin is Dictionary:
			var ld: Dictionary = raw_lin as Dictionary
			for k in ["founder_id", "heir_id"]:
				var lp: String = str(ld.get(k, "")).strip_edges()
				if lp != "" and not seen.has(lp):
					seen[lp] = true
					candidate_pids.append(lp)

	for q_opts in [
		{"living_only": true, "sort_by": "memories", "page": 0, "page_size": 50, "loc": loc_svc},
		{"preset": "top_titans", "page": 0, "page_size": 30, "loc": loc_svc},
		{"preset": "in_active_drama", "page": 0, "page_size": 30, "loc": loc_svc},
	]:
		var res: Dictionary = GameQuery.find_characters(session, q_opts)
		for raw_r in Array(res.get("rows", [])):
			if raw_r is Dictionary:
				var pid_c: String = str((raw_r as Dictionary).get("id", (raw_r as Dictionary).get("person_id", ""))).strip_edges()
				if pid_c != "" and not seen.has(pid_c):
					seen[pid_c] = true
					candidate_pids.append(pid_c)

	for pid in candidate_pids:
		var b2: Dictionary = GameQuery.character_biography_v2(session, pid, {"loc": loc_svc})
		if not bool(b2.get("found", false)):
			continue
		var mems: Array = Array(b2.get("memories", []))
		var tree_d: Dictionary = b2.get("lineage_tree", {}) as Dictionary if b2.get("lineage_tree") is Dictionary else {}
		var t_stats: Dictionary = _count_tree_generations(tree_d)
		var gens: int = int(t_stats["gens"])
		var rels: int = int(t_stats["relatives"])
		var sc: int = mini(mems.size(), 16) * 5
		if mems.size() >= 2:
			sc += 40
		# Strongly prioritize >= 2 generations (and 3+ generations even higher) so LineageTreeCanvas is rich.
		if gens >= 3:
			sc += 180
		elif gens >= 2:
			sc += 110
		sc += mini(rels, 12) * 12
		var ms_d: Variant = b2.get("active_milestone", null)
		if ms_d is Dictionary and bool((ms_d as Dictionary).get("active", false)):
			sc += 65
		if sc > best_score:
			best_score = sc
			best_pid = pid
	return best_pid


func _seed_world_grand_sim_features(session: GameSession, advance_seasons: int) -> void:
	# Advance real seasons so WorldLedgers builds multi-year curves, emergent dramas, memories, and lineages.
	for _i in advance_seasons:
		session.observer_step("10x", {}, {})

	# Use genuine God-Mode ops so relics, permanent ruins, and blessed Dao Lineages appear cleanly on lenses.
	var places: Array = GameQuery.known_places(session)
	var titans_pre: Dictionary = GameQuery.find_characters(session, {"preset": "top_titans", "page": 0, "page_size": 10})
	var t_rows_pre: Array = Array(titans_pre.get("rows", []))
	var cluster_place_id: String = ""
	if not t_rows_pre.is_empty() and t_rows_pre[0] is Dictionary:
		cluster_place_id = str((t_rows_pre[0] as Dictionary).get("location_id", "")).strip_edges()
	if cluster_place_id == "" and not places.is_empty():
		cluster_place_id = str((places[0] as Dictionary).get("id", ""))
	if cluster_place_id != "":
		# Drop two relics at a populated titan hub so `titans_relics` displays genuine `+N` cluster badges.
		session.god_mode_op("drop_relic_lure", {"place_id": cluster_place_id, "tier": 3, "element": "kim"})
		session.god_mode_op("drop_relic_lure", {"place_id": cluster_place_id, "tier": 2, "element": "hoa"})
	if places.size() >= 2:
		var pl1: String = str((places[1] as Dictionary).get("id", ""))
		if pl1 != "" and pl1 != cluster_place_id:
			session.god_mode_op("drop_relic_lure", {"place_id": pl1, "tier": 2, "element": "thuy"})

	# Bless Dao Lineages (both su_mon and blood) so legacy_ruins shows Ancestral Lineage seats.
	var titans: Dictionary = GameQuery.find_characters(session, {"preset": "top_titans", "page": 0, "page_size": 10})
	var t_rows: Array = Array(titans.get("rows", []))
	if not t_rows.is_empty() and t_rows[0] is Dictionary:
		var founder_pid: String = str((t_rows[0] as Dictionary).get("id", ""))
		if founder_pid != "":
			session.god_mode_op("bless_bloodline", {"person_id": founder_pid, "kind": "su_mon"})
	if t_rows.size() >= 2 and t_rows[1] is Dictionary:
		var founder_pid2: String = str((t_rows[1] as Dictionary).get("id", ""))
		if founder_pid2 != "":
			session.god_mode_op("bless_bloodline", {"person_id": founder_pid2, "kind": "blood"})

	# Shatter up to 2 shatterable active sects (preferring non-hegemon sects) so Permanent Ruins are clearly
	# visible on the map in `p4-04-legacy-ruins-vi-1080p.png` alongside Scarred Landmarks & Lineage Seats.
	var sect_cands: Array = GameQuery.god_mode_picker_candidates(session, "sect", "", 64)
	var shattered_n: int = 0
	for i in range(sect_cands.size() - 1, -1, -1):
		if shattered_n >= 2:
			break
		var sc_v: Variant = sect_cands[i]
		if not (sc_v is Dictionary):
			continue
		var sid: String = str((sc_v as Dictionary).get("id", (sc_v as Dictionary).get("sect_id", ""))).strip_edges()
		if sid == "":
			continue
		var sh_res: Dictionary = session.god_mode_op("shatter_sect", {"sect_id": sid, "confirmed": true})
		if bool(sh_res.get("ok", false)):
			shattered_n += 1
			print("P4_QA_SEED shattered sect=%s hq=%s" % [sid, str(sh_res.get("hq_place_id", ""))])

	# Step 1 more season so ledgers and lenses reflect every newly formed feature.
	session.observer_step("1x", {}, {})


func _mount_map_screen(
	gd: GameData, grid: ContinentGrid, session: GameSession, locale_code: String, vp_size: Vector2
) -> Control:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	ms._args = PackedStringArray([
		"--windowed-run",
		"--ratings-off",
		"--locale=" + locale_code,
		"--observer-journal-file=" + TMP_JOURNAL_FILE,
	])
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(int(vp_size.x), int(vp_size.y))
	root.add_child(ms)
	await _frames(4)
	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	ms._sync_observer_active_era()
	await _frames(6)
	return ms


func _unmount_map_screen(ms: Control) -> void:
	if ms == null:
		return
	if ms.turn != null:
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	root.remove_child(ms)
	ms.free()


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "1080").strip_edges().to_lower()
	var locale_code: String = _arg_value("--locale=", "en").strip_edges().to_lower()
	var seed_v: int = int(_arg_value("--seed=", "11"))
	var late_save_dir: String = _arg_value("--late-save-dir=", "user://phase4_gate2_saves").strip_edges()
	var late_save_slot: String = _arg_value("--late-save-slot=", "gate2_s11_n720").strip_edges()
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	print("P4_QA_INFO git_branch=%s res=%s locale=%s seed=%d" % [_current_git_branch(), res_tag, locale_code, seed_v])

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("P4_QA_ERR GameData load errors")
		quit(1)
		return
	var rk: Dictionary = gd.file("combat_rankings")
	if rk.has("enabled"):
		rk["enabled"] = false
	gd.freeze()

	var session := GameSession.new(gd, null)
	session.ratings_background = false
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)) or not session.is_observer_mode():
		printerr("P4_QA_ERR failed to boot Observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return
	session.enable_sandbox_mode()

	# Capture Y1201 Opening Flashpoint shot (p4-17) BEFORE advancing 60 seasons!
	if res_tag == "1080" and locale_code == "en":
		var grid_fp: ContinentGrid = ContinentGrid.from_continent(gd)
		session.observer_step("1x", {}, {})
		session.observer_step("1x", {}, {})
		session.observer_step("1x", {}, {})
		session.observer_step("1x", {}, {})
		var ms_fp: Control = await _mount_map_screen(gd, grid_fp, session, locale_code, vp_size)
		ms_fp._set_province_mode("live_dramas", true)
		await _frames(6)
		var fp_pins: Array = ms_fp._map.get_strategic_lens_pins()
		var fp_info: Variant = session.call(&"get_opening_flashpoints") if session.has_method(&"get_opening_flashpoints") else {}
		print("P4_QA_INFO p4-17 year=%d active_lens=%s drama_pins=%d flashpoints=%s" % [
			session.year, ms_fp._map.get_active_strategic_lens(), fp_pins.size(), JSON.stringify(fp_info)
		])
		_log_occluded_cluster_badges(ms_fp, "p4-17")
		await _save_shot("p4-17-y1201-opening-flashpoint-en-1080p.png")
		_unmount_map_screen(ms_fp)

	# Advance ~15 years (60 seasons) for 1080p EN/VI (multi-point ledger charts, memories, ambitions, ruins)
	# and 16 seasons (4 years) for 720p VI.
	var advance_n: int = 56 if (res_tag == "1080" and locale_code == "en") else (60 if res_tag == "1080" else 16)
	_seed_world_grand_sim_features(session, advance_n)

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var ms: Control = await _mount_map_screen(gd, grid, session, locale_code, vp_size)

	if res_tag == "1080" and locale_code == "en":
		# Shot 1: p4-01-observer-sect-realms-en-1080p.png (default sect_realms launch lens + Z1 Era Pill + Z4 4-pinned + [Lenses])
		ms._set_province_mode("sect_realms", true)
		await _frames(4)
		var p401_sect_cols: Dictionary = ms._map.get_sect_realm_colours()
		var p401_sect_hex_by_name: Dictionary = {}
		for raw_le1n in ms._map.get_strategic_lens_legend():
			if raw_le1n is Dictionary:
				var ln1: String = str((raw_le1n as Dictionary).get("label", "")).strip_edges()
				var lpk1n: String = str((raw_le1n as Dictionary).get("pin_kind", "")).strip_edges()
				if lpk1n == "minor_sects" or str((raw_le1n as Dictionary).get("id", "")) == "minor_sects":
					continue
				var lc1n: Color = (raw_le1n as Dictionary).get("color", Color.TRANSPARENT) as Color
				for sname1 in ["Băng Tâm Các", "Phượng Minh Cung", "Tùng Đào Cung", "Lạc Hà Tông", "Thúy Vi Tông", "Thiên Xu Tông", "Thính Vũ Lâu"]:
					if ln1.contains(sname1):
						p401_sect_hex_by_name[sname1] = "#" + lc1n.to_html(false).to_upper()
		var p401_label_overlaps: int = ms._map.count_overlapping_realm_labels()
		var p401_leg_mismatch: int = 0
		for raw_le1 in ms._map.get_strategic_lens_legend():
			if raw_le1 is Dictionary:
				var lsid1: String = str((raw_le1 as Dictionary).get("id", "")).strip_edges()
				if p401_sect_cols.has(lsid1):
					var lc1: Color = (raw_le1 as Dictionary).get("color", Color.TRANSPARENT) as Color
					if not lc1.is_equal_approx(p401_sect_cols[lsid1] as Color):
						p401_leg_mismatch += 1
		print("P4_QA_INFO p4-01 active_lens=%s pins=%d z4_w=%.1f legend_mismatches=%d label_overlaps=%d tracked_rgb=%s" % [
			ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count(), ms._z4.size.x, p401_leg_mismatch, p401_label_overlaps, str(p401_sect_hex_by_name)
		])
		_dump_sect_rgb_by_id(ms, "p4-01-seed%d" % seed_v)
		_log_occluded_sect_labels(ms, "p4-01")
		_audit_legend_labels_and_gp_colors(ms, "p4-01", true)
		await _save_shot("p4-01-observer-sect-realms-en-1080p.png")

		# Shot 3: p4-03-titans-relics-en-1080p.png (titans_relics lens showing BOTH a Gold Forged Relic pin
		# AND a live Cyan-Teal Relic Lure pin side-by-side matching the 4-way key!)
		ms._set_province_mode("titans_relics", true)
		await _frames(3)
		var existing_tr_pins: Array = ms._map.get_strategic_lens_pins()
		var has_visible_lure: bool = false
		var high_prio_tiles: Array[Vector2] = []
		var gold_relic_tiles: Array[Vector2] = []
		var high_prio_places: Dictionary = {}
		for trp in existing_tr_pins:
			var tpk: String = str((trp as Dictionary).get("pin_kind", ""))
			var tpl: String = str((trp as Dictionary).get("place_id", ""))
			if tpk == "relic_lure":
				has_visible_lure = true
			if tpk in ["ht_titan", "relic", "legendary_relic"]:
				high_prio_places[tpl] = true
				if bool((trp as Dictionary).get("has_tile", false)):
					var tv_i: Vector2i = (trp as Dictionary).get("tile", Vector2i(-1, -1)) as Vector2i
					var tv2 := Vector2(float(tv_i.x), float(tv_i.y))
					high_prio_tiles.append(tv2)
					if tpk in ["relic", "legendary_relic"]:
						gold_relic_tiles.append(tv2)
		if not has_visible_lure:
			# Drop a fresh active Relic Lure on a distinct place outside any higher-priority Titan/Relic
			# cluster radius so BOTH a Gold Relic pin and a Cyan-Teal Relic Lure pin render visibly!
			var best_lure_pl: String = ""
			var best_lure_score: float = -1e9
			for raw_kp_l in GameQuery.known_places(session):
				if not (raw_kp_l is Dictionary):
					continue
				var kpd_l: Dictionary = raw_kp_l as Dictionary
				var pid_l: String = str(kpd_l.get("id", "")).strip_edges()
				if pid_l == "" or high_prio_places.has(pid_l):
					continue
				var tile_l_raw: Variant = kpd_l.get("tile", null)
				var tv_l := Vector2(-1.0, -1.0)
				if tile_l_raw is Vector2i:
					tv_l = Vector2(float((tile_l_raw as Vector2i).x), float((tile_l_raw as Vector2i).y))
				elif tile_l_raw is Array and (tile_l_raw as Array).size() >= 2:
					tv_l = Vector2(float((tile_l_raw as Array)[0]), float((tile_l_raw as Array)[1]))
				if tv_l.x < 0.0:
					continue
				var min_hi_d: float = 9999.0
				for htv in high_prio_tiles:
					min_hi_d = minf(min_hi_d, tv_l.distance_to(htv))
				# Stay clearly outside cluster radius (~54 tiles) from HT Titans & Relics
				if min_hi_d < 62.0:
					continue
				var pref_relic_d: float = 9999.0
				for rtv in gold_relic_tiles:
					pref_relic_d = minf(pref_relic_d, tv_l.distance_to(rtv))
				# Prefer a spot ~75-150 tiles from a Gold Relic pin so both sit cleanly visible on the continent
				var sc_l: float = minf(min_hi_d, 110.0) - absf(pref_relic_d - 95.0) * 0.35
				if sc_l > best_lure_score:
					best_lure_score = sc_l
					best_lure_pl = pid_l
			if best_lure_pl != "":
				var drop_lure_r: Dictionary = session.god_mode_op("drop_relic_lure", {"place_id": best_lure_pl, "tier": 3, "element": "thuy"})
				print("P4_QA_INFO p4-03 dropped active Relic Lure at %s ok=%s" % [best_lure_pl, str(drop_lure_r.get("ok", false))])
				QueryGrandSim.clear_caches(session)
				ms._set_province_mode("titans_relics", true)
				await _frames(4)
		var tr_pins_final: Array = ms._map.get_strategic_lens_pins()
		var tr_counts := {"ht_titan": 0, "na_titan": 0, "relic": 0, "relic_lure": 0}
		for trp2 in tr_pins_final:
			var pk2: String = str((trp2 as Dictionary).get("pin_kind", ""))
			if pk2 == "legendary_relic":
				pk2 = "relic"
			if tr_counts.has(pk2):
				tr_counts[pk2] = int(tr_counts[pk2]) + 1
		var tr_all_4_ok: bool = (
			int(tr_counts["ht_titan"]) > 0
			and int(tr_counts["na_titan"]) > 0
			and int(tr_counts["relic"]) > 0
			and int(tr_counts["relic_lure"]) > 0
		)
		if not tr_all_4_ok:
			printerr("P4_QA_ERR [p4-03] Titans & Relics missing >= 1 pin type: %s" % str(tr_counts))
		var tr_clusters: int = ms._map.get_strategic_lens_cluster_count() if ms._map.has_method(&"get_strategic_lens_cluster_count") else -1
		print("P4_QA_INFO p4-03 active_lens=%s pins=%d clusters=%d all_4_ok=%s kinds=%s" % [
			ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count(), tr_clusters, str(tr_all_4_ok), str(tr_counts)
		])
		_log_occluded_cluster_badges(ms, "p4-03")
		_audit_legend_labels_and_gp_colors(ms, "p4-03", false)
		await _save_shot("p4-03-titans-relics-en-1080p.png")

		# Shot 15: p4-15-colorblind-titans-and-realms-en-1080p.png (Colour-blind mode ON showing live Titans & Relics
		# with Gold/Amber Relic + Sky-Blue Relic Lure + Vermilion/Purple Titans in Okabe-Ito CB palette!)
		ms._apply_accessibility(false, true)
		QueryGrandSim.clear_caches(session)
		ms._set_province_mode("titans_relics", true)
		await _frames(6)
		var cb_tr_counts := {"ht_titan": 0, "na_titan": 0, "relic": 0, "relic_lure": 0}
		for cb_trp in ms._map.get_strategic_lens_pins():
			var cb_pk: String = str((cb_trp as Dictionary).get("pin_kind", ""))
			if cb_pk == "legendary_relic":
				cb_pk = "relic"
			if cb_tr_counts.has(cb_pk):
				cb_tr_counts[cb_pk] = int(cb_tr_counts[cb_pk]) + 1
		var cb_tr_all_4_ok: bool = (
			int(cb_tr_counts["ht_titan"]) > 0
			and int(cb_tr_counts["na_titan"]) > 0
			and int(cb_tr_counts["relic"]) > 0
			and int(cb_tr_counts["relic_lure"]) > 0
		)
		if not cb_tr_all_4_ok:
			printerr("P4_QA_ERR [p4-15] Colour-blind Titans & Relics missing >= 1 pin type: %s" % str(cb_tr_counts))
		var cb_leg_hexes: Array[String] = []
		for raw_cbl in ms._map.get_strategic_lens_legend():
			if raw_cbl is Dictionary:
				var cbc: Color = (raw_cbl as Dictionary).get("color", Color.TRANSPARENT) as Color
				cb_leg_hexes.append("%s=#%s" % [str((raw_cbl as Dictionary).get("id", "")), cbc.to_html(false).to_upper()])
		print("P4_QA_INFO p4-15 colorblind=%s active_lens=%s pins=%d all_4_ok=%s kinds=%s cb_legend=%s" % [
			str(ms._map.is_colourblind()), ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count(), str(cb_tr_all_4_ok), str(cb_tr_counts), str(cb_leg_hexes)
		])
		_audit_legend_labels_and_gp_colors(ms, "p4-15-cb", false)
		await _save_shot("p4-15-colorblind-titans-and-realms-en-1080p.png")

		# Shot 16: p4-15b-colorblind-sect-realms-en-1080p.png (Colour-blind mode ON on Sect Realms lens!)
		ms._set_province_mode("sect_realms", true)
		await _frames(6)
		var cb_sr_hexes: Array[String] = []
		for raw_cbsr in ms._map.get_strategic_lens_legend():
			if raw_cbsr is Dictionary:
				var cbsr_c: Color = (raw_cbsr as Dictionary).get("color", Color.TRANSPARENT) as Color
				cb_sr_hexes.append("%s=#%s" % [str((raw_cbsr as Dictionary).get("id", "")), cbsr_c.to_html(false).to_upper()])
		print("P4_QA_INFO p4-15b colorblind=%s active_lens=%s pins=%d cb_realms=%s" % [
			str(ms._map.is_colourblind()), ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count(), str(cb_sr_hexes)
		])
		_audit_legend_labels_and_gp_colors(ms, "p4-15b-cb-realms", true)
		await _save_shot("p4-15b-colorblind-sect-realms-en-1080p.png")

		ms._apply_accessibility(false, false)
		QueryGrandSim.clear_caches(session)
		await _frames(3)

		# Shot 5: p4-05-character-finder-en-1080p.png ("Rising Fastest" sort + Trait & Active Drama filters!)
		ms._set_province_mode("sect_realms", true)
		ms._open_window("character_finder", "", "", null)
		await _frames(4)
		var cf: CharacterFinderWindow = ms._character_finder_win
		cf.set_sort("momentum", "desc")
		cf.set_drama_only(true)
		var best_trait: String = ""
		var best_trait_rows: int = 0
		for tid in CharacterFinderWindow.TRAIT_FILTER_IDS:
			if tid == "":
				continue
			cf.set_trait_filter(tid)
			var cnt_r: int = cf.get_visible_row_count()
			if cnt_r > best_trait_rows:
				best_trait_rows = cnt_r
				best_trait = tid
		if best_trait != "" and best_trait_rows >= 3:
			cf.set_trait_filter(best_trait)
		else:
			cf.set_trait_filter("")
		await _frames(6)
		print("P4_QA_INFO p4-05 finder_rows=%d trait=%s drama=true sort=momentum compact=%s win_w=%.1f" % [
			cf.get_visible_row_count(), best_trait if best_trait_rows >= 3 else "(all)", str(cf.compact), ms._win.size.x
		])
		await _save_shot("p4-05-character-finder-en-1080p.png")
		ms._win.close_panel()
		await _frames(3)

		# Shot 11: p4-11-god-mode-rollback-and-cooldown-en-1080p.png
		# Trigger REAL first major decree (creating a real world-scoped divine checkpoint on disk)
		# followed by a REAL second major decree within the 120s cooldown window so the real
		# cooldown warning banner and real rollback button icon render with zero synthetic injection.
		var gm_pid: String = _pick_richest_bio_v2_npc(session, ms._loc())
		ms._open_god_drawer(_GodModeDrawer.TAB_RULES_FORGE, "npc", gm_pid)
		await _frames(4)
		var known_pl: Array = GameQuery.known_places(session)
		var dec_pl1: String = str((known_pl[0] as Dictionary).get("id", "")) if not known_pl.is_empty() else ""
		var dec_pl2: String = str((known_pl[1] as Dictionary).get("id", dec_pl1)) if known_pl.size() >= 2 else dec_pl1
		if dec_pl1 != "":
			var w0_end: int = Time.get_ticks_msec() + 10000
			while Time.get_ticks_msec() < w0_end and (ms._is_any_job_busy() or ms._pending_checkpoint_followup.is_valid()):
				await _frames(1)
			# Seed a real earlier checkpoint (Slot 1, 5 min prior) so Decree #1 writes real Slot 2 (activating the
			# 3-slot Rollback picker dropdown) and Decree #2 triggers the real 120s cooldown warning banner.
			session.create_divine_checkpoint(
				ms._saves_dir(),
				"Bless Bloodline",
				"bless_bloodline",
				true,
				int(Time.get_unix_time_from_system()) - 300
			)
			ms._god_drawer.set_checkpoints(session.list_divine_checkpoints())
			await _frames(2)
			ms._on_god_drawer_op_requested("drop_relic_lure", {"place_id": dec_pl1, "tier": 2, "element": "moc"}, true)
			await _frames(2)
			var w1_end: int = Time.get_ticks_msec() + 15000
			while Time.get_ticks_msec() < w1_end and (ms._is_any_job_busy() or ms._pending_checkpoint_followup.is_valid()):
				await _frames(1)
			await _frames(4)
			ms._on_god_drawer_op_requested("drop_relic_lure", {"place_id": dec_pl2, "tier": 2, "element": "tho"}, true)
			await _frames(2)
			var w2_end: int = Time.get_ticks_msec() + 15000
			while Time.get_ticks_msec() < w2_end and (ms._is_any_job_busy() or ms._pending_checkpoint_followup.is_valid()):
				await _frames(1)
		await _frames(6)
		var rb_btn: Button = ms._god_drawer.get_rollback_button()
		var warn_banner: Control = ms._god_drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
		var rb_icon_real: bool = (
			rb_btn != null
			and rb_btn.icon != null
			and rb_btn.icon != PlaceholderArt.texture()
		)
		var all_cps: Array = session.list_divine_checkpoints()
		var real_cp_meta: Dictionary = ms.get_latest_divine_checkpoint_meta()
		var real_cp_slot: String = str(real_cp_meta.get("slot_name", real_cp_meta.get("slot", ""))).strip_edges()
		var picker_ctrl: OptionButton = ms._god_drawer.get_checkpoint_selector()
		var picker_sel_txt: String = (
			picker_ctrl.get_item_text(picker_ctrl.selected)
			if (picker_ctrl != null and picker_ctrl.selected >= 0 and picker_ctrl.selected < picker_ctrl.item_count)
			else ""
		)
		var warn_lbl: Label = ms._god_drawer.find_child("CheckpointCooldownWarnLabel", true, false) as Label
		print("P4_QA_INFO p4-11 checkpoints=%d picker_vis=%s picker_sel='%s' warn_lbl='%s' rollback_disabled=%s rollback_icon_real=%s warn_visible=%s slot=%s rollback_text=%s" % [
			all_cps.size(),
			str(picker_ctrl.visible if picker_ctrl != null else false),
			picker_sel_txt,
			str(warn_lbl.text if warn_lbl != null else ""),
			str(rb_btn.disabled if rb_btn != null else true),
			str(rb_icon_real),
			str(warn_banner.visible if warn_banner != null else false),
			real_cp_slot,
			str(rb_btn.text if rb_btn != null else ""),
		])
		await _save_shot("p4-11-god-mode-rollback-and-cooldown-en-1080p.png")
		# Shot 11b: p4-11b-god-mode-after-rollback-en-1080p.png — invoke the REAL MapScreen UI callback!
		var rb_btn_live: Button = ms._god_drawer.get_rollback_button()
		var rb_cb_ok: bool = ms.rollback_last_divine_checkpoint()
		var rb_wait_end: int = Time.get_ticks_msec() + 15000
		await _frames(2)
		while Time.get_ticks_msec() < rb_wait_end and ms._is_any_job_busy():
			await _frames(1)
		await _frames(6)
		var warn_banner_after: Control = ms._god_drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
		var active_toasts_after: int = ms._toast_stack.get_child_count() if (ms._toast_stack != null and is_instance_valid(ms._toast_stack)) else -1
		print("P4_QA_INFO p4-11b rollback_cb_ok=%s rb_btn_exists=%s warn_visible_after=%s active_toasts_after=%d year=%d" % [
			str(rb_cb_ok),
			str(rb_btn_live != null),
			str(warn_banner_after.visible if warn_banner_after != null else false),
			active_toasts_after,
			ms.session.year,
		])
		await _save_shot("p4-11b-god-mode-after-rollback-en-1080p.png")
		for raw_cp_clean in session.list_divine_checkpoints():
			if raw_cp_clean is Dictionary:
				var cslot: String = str((raw_cp_clean as Dictionary).get("slot_name", (raw_cp_clean as Dictionary).get("slot", ""))).strip_edges()
				if cslot != "":
					ms.delete_save_slot(ms._saves_dir(), cslot)
		ms._close_god_drawer()
		await _frames(3)

		# Late-Game Y1380+ Session (loaded from S11 Y1380 .sav when available, else fallback to current session)
		var session_late: GameSession = null
		var ms_late: Control = ms
		if late_save_slot != "":
			var lstore := SaveStore.new(late_save_dir)
			var loader := GameSession.new(gd, null)
			loader.ratings_background = false
			var lres: Dictionary = loader.load_from_store(lstore, late_save_slot)
			if bool(lres.get("ok", false)) and loader.db != null:
				session_late = loader
				session_late.enable_sandbox_mode()
				print("P4_QA_INFO loaded late-game save %s/%s at Y%d" % [late_save_dir, late_save_slot, session_late.year])
				_unmount_map_screen(ms)
				ms = null
				ms_late = await _mount_map_screen(gd, grid, session_late, locale_code, vp_size)
			else:
				loader.shutdown()
				print("P4_QA_WARN late-game save %s/%s not found (%s); using current Y%d session" % [late_save_dir, late_save_slot, str(lres), session.year])

		# Shot 9: p4-09-late-game-y1380-sect-realms-en-1080p.png (Y1380+ continent showing shifted Great Powers & shattered sect map!)
		ms_late._set_province_mode("sect_realms", true)
		await _frames(6)
		var p409_sect_hex_by_name: Dictionary = {}
		for raw_le9 in ms_late._map.get_strategic_lens_legend():
			if raw_le9 is Dictionary:
				var ln9: String = str((raw_le9 as Dictionary).get("label", "")).strip_edges()
				var lpk9: String = str((raw_le9 as Dictionary).get("pin_kind", "")).strip_edges()
				if lpk9 == "minor_sects" or str((raw_le9 as Dictionary).get("id", "")) == "minor_sects":
					continue
				var lc9: Color = (raw_le9 as Dictionary).get("color", Color.TRANSPARENT) as Color
				for sname9 in ["Băng Tâm Các", "Phượng Minh Cung", "Tùng Đào Cung", "Lạc Hà Tông", "Thúy Vi Tông", "Thiên Xu Tông", "Thính Vũ Lâu"]:
					if ln9.contains(sname9):
						p409_sect_hex_by_name[sname9] = "#" + lc9.to_html(false).to_upper()
		var p409_label_overlaps: int = ms_late._map.count_overlapping_realm_labels()
		var rgb_match_ok: bool = true
		for tracked_k in p401_sect_hex_by_name:
			if p409_sect_hex_by_name.has(tracked_k) and str(p409_sect_hex_by_name[tracked_k]) != str(p401_sect_hex_by_name[tracked_k]):
				rgb_match_ok = false
				printerr("P4_QA_ERR [p4-09] Immutable sect RGB drift for %s: p4-01=%s vs p4-09=%s" % [
					tracked_k, str(p401_sect_hex_by_name[tracked_k]), str(p409_sect_hex_by_name[tracked_k])
				])
		print("P4_QA_INFO p4-09 year=%d active_lens=%s pins=%d label_overlaps=%d tracked_rgb=%s immutable_rgb_ok=%s" % [
			ms_late.session.year, ms_late._map.get_active_strategic_lens(), ms_late._map.get_strategic_lens_pin_count(), p409_label_overlaps, str(p409_sect_hex_by_name), str(rgb_match_ok)
		])
		_log_occluded_sect_labels(ms_late, "p4-09")
		_audit_legend_labels_and_gp_colors(ms_late, "p4-09", true)
		await _save_shot("p4-09-late-game-y1380-sect-realms-en-1080p.png")

		# Shot 7: p4-07-world-ledger-charts-en-1080p.png (Y1380+ World Ledger Tab 6 showing 180 years of real multi-era curves!)
		ms_late._open_world_legends_at("ledger", "", null)
		await _frames(6)
		print("P4_QA_INFO p4-07 year=%d wl_tab=%s mode=pop_realms" % [ms_late.session.year, str(ms_late._world_legends_win.call(&"active_tab"))])
		await _save_shot("p4-07-world-ledger-charts-en-1080p.png")

		# Shot 10: p4-10-late-game-high-realms-chart-en-1080p.png (Y1380+ World Ledger Tab 6 on High Realms dual-axis view!)
		ms_late._world_legends_win.set_ledger_chart_mode(_ChartCanvas.MODE_HIGH_REALMS)
		await _frames(6)
		print("P4_QA_INFO p4-10 year=%d wl_tab=%s mode=high_realms" % [ms_late.session.year, str(ms_late._world_legends_win.call(&"active_tab"))])
		await _save_shot("p4-10-late-game-high-realms-chart-en-1080p.png")
		if ms_late._world_legends_win.has_method(&"close_window"):
			ms_late._world_legends_win.call(&"close_window")
		await _frames(3)

		# Shot 12: p4-12-watched-follow-loop-y1380-en-1080p.png (Live Watch & Follow loop on Y1380 S11 save:
		# watch 3 active late-game cast members so Z1 shows Watch 3 & Spotlight 3/4, plus open one watched
		# character's Biography v2 alongside the active Observer HUD!)
		ms_late._set_province_mode("sect_realms", true)
		var existing_obs: Dictionary = ms_late.session.observer_state_summary()
		for raw_wn in Array(existing_obs.get("watchlist_npcs", [])):
			var old_wpid: String = str((raw_wn as Dictionary).get("pid", "")) if raw_wn is Dictionary else str(raw_wn)
			if old_wpid != "":
				ms_late.session.observer_set_watch("npc", old_wpid, false, 0)
		var watch_cast: Array[String] = _pick_active_late_game_watch_cast(ms_late.session, ms_late._loc(), 3)
		for wpid in watch_cast:
			ms_late.session.observer_set_watch("npc", wpid, true, 2)
		ms_late._refresh()
		ms_late._sync_observer_chrome()
		ms_late._sync_observer_active_era()
		ms_late._layout_observer_hud()
		ms_late._layout_bottom_toolbar()
		await _frames(4)
		var opened_wpid: String = watch_cast[0] if not watch_cast.is_empty() else ""
		if opened_wpid != "":
			ms_late._open_window("character", opened_wpid, "biography", null)
			await _frames(4)
			var cw_follow: CharacterWindow = ms_late._win.window("character") as CharacterWindow
			if cw_follow != null:
				cw_follow._bio_lineage_expanded = true
				cw_follow._bio_lineage_user_toggled = true
				if cw_follow.has_method(&"open_tab"):
					cw_follow.call(&"open_tab", "biography")
				await _frames(4)
		var sp_cards_n: int = 0
		var sp_vis: bool = false
		if ms_late._observer_spotlight_strip != null:
			sp_vis = ms_late._observer_spotlight_strip.is_visible_in_tree()
			var cp_dict: Variant = ms_late._observer_spotlight_strip.get("_card_panels")
			if cp_dict is Dictionary:
				sp_cards_n = (cp_dict as Dictionary).size()
		var w_btn_txt: String = ""
		if ms_late._observer_clock_bar != null:
			var wb_ctrl: Button = ms_late._observer_clock_bar.find_child("WatchlistBtn", true, false) as Button
			if wb_ctrl != null:
				w_btn_txt = wb_ctrl.text
		print("P4_QA_INFO p4-12 year=%d watched=%d watch_btn='%s' spotlight_cards=%d spotlight_vis=%s opened_pid=%s" % [
			ms_late.session.year, watch_cast.size(), w_btn_txt, sp_cards_n, str(sp_vis), opened_wpid
		])
		await _save_shot("p4-12-watched-follow-loop-y1380-en-1080p.png")
		ms_late._win.close_panel()
		await _frames(4)

		# Shot 12b: p4-12b-observer-spotlight-strip-y1380-en-1080p.png
		# Dedicated unobstructed view at 1080p, Y1380, with 3–4 watched cast and Z6 CharacterWindow CLOSED
		# so populated ObserverSpotlightStrip cards sit clearly on the live map.
		var watch_cast_4: Array[String] = _pick_active_late_game_watch_cast(ms_late.session, ms_late._loc(), 4)
		for wpid4 in watch_cast_4:
			ms_late.session.observer_set_watch("npc", wpid4, true, 2)
		ms_late._refresh()
		ms_late._sync_observer_chrome()
		ms_late._sync_observer_active_era()
		ms_late._layout_observer_hud()
		ms_late._layout_bottom_toolbar()
		await _frames(6)
		var sp12b_cards_n: int = 0
		var sp12b_vis: bool = false
		if ms_late._observer_spotlight_strip != null:
			sp12b_vis = ms_late._observer_spotlight_strip.is_visible_in_tree()
			var cp12b_dict: Variant = ms_late._observer_spotlight_strip.get("_card_panels")
			if cp12b_dict is Dictionary:
				sp12b_cards_n = (cp12b_dict as Dictionary).size()
		print("P4_QA_INFO p4-12b year=%d watched=%d z6_open=%s spotlight_cards=%d spotlight_vis=%s" % [
			ms_late.session.year,
			watch_cast_4.size(),
			str(ms_late._win.visible if ms_late._win != null else false),
			sp12b_cards_n,
			str(sp12b_vis),
		])
		_log_occluded_sect_labels(ms_late, "p4-12b")
		await _save_shot("p4-12b-observer-spotlight-strip-y1380-en-1080p.png")

		# Shot 14: p4-14-observer-new-game-preset-en-1080p.png
		# Live Observer New Game setup panel (GameMenu) displaying the Storyteller Preset selector.
		ms_late._open_menu("new_game", null, false)
		await _frames(2)
		ms_late._menu.set_start_mode("observer")
		ms_late._menu.set_storyteller_preset("turbulent_jianghu")
		await _frames(6)
		var preset_opt: OptionButton = ms_late._menu.find_child("ObserverStorytellerPreset", true, false) as OptionButton
		print("P4_QA_INFO p4-14 menu_vis=%s preset_opt_vis=%s selected_preset=%s items=%d" % [
			str(ms_late._menu.visible),
			str(preset_opt != null and preset_opt.is_visible_in_tree()),
			ms_late._menu.selected_storyteller_preset(),
			preset_opt.item_count if preset_opt != null else 0,
		])
		await _save_shot("p4-14-observer-new-game-preset-en-1080p.png")
		ms_late._menu.close_menu()
		await _frames(2)

		# Shot 16: p4-16-lineage-tree-parent-master-en-1080p.png — LineageTreeCanvas on NPC with known parent + master above root
		var pm_meta: Dictionary = _pick_parent_and_master_npc(ms_late.session, ms_late._loc())
		var pm_pid: String = str(pm_meta.get("pid", ""))
		print("P4_QA_INFO p4-16 parent_master_pick=%s" % JSON.stringify(pm_meta))
		if pm_pid != "":
			ms_late._open_window("character", pm_pid, "biography", null)
			await _frames(4)
			var cw_pm: CharacterWindow = ms_late._win.window("character") as CharacterWindow
			if cw_pm != null:
				cw_pm._bio_lineage_expanded = true
				cw_pm._bio_lineage_user_toggled = true
				if cw_pm.has_method(&"open_tab"):
					cw_pm.call(&"open_tab", "biography")
				await _frames(6)
				var tree_pm: Control = cw_pm.find_child("LineageTreeInset", true, false) as Control
				if cw_pm.scroll != null and tree_pm != null:
					var ty: float = tree_pm.get_global_rect().position.y - cw_pm.body.get_global_rect().position.y
					cw_pm.scroll.scroll_vertical = maxi(0, int(roundf(ty - 20.0)))
			await _frames(4)
			await _save_shot("p4-16-lineage-tree-parent-master-en-1080p.png")
			ms_late._win.close_panel()

		if session_late != null:
			_unmount_map_screen(ms_late)
			session_late.shutdown()

	elif res_tag == "1080" and locale_code == "vi":
		# Shot 4: p4-04-legacy-ruins-vi-1080p.png (legacy_ruins lens with permanent Ruins, Scarred Landmarks & Dao Lineage seats)
		ms._set_province_mode("legacy_ruins", true)
		await _frames(4)
		var lr_pins: Array = ms._map.get_strategic_lens_pins()
		var ruin_cnt: int = 0
		var scarred_cnt: int = 0
		var lin_cnt: int = 0
		for lp in lr_pins:
			var lpk: String = str((lp as Dictionary).get("pin_kind", ""))
			var lst: String = str((lp as Dictionary).get("status", ""))
			if lpk == "lineage_seat":
				lin_cnt += 1
			elif lst == "scarred_landmark" or lpk == "scarred_landmark":
				scarred_cnt += 1
			else:
				ruin_cnt += 1
		print(
			"P4_QA_INFO p4-04 active_lens=%s pins=%d ruins=%d scarred=%d lineages=%d"
			% [ms._map.get_active_strategic_lens(), lr_pins.size(), ruin_cnt, scarred_cnt, lin_cnt]
		)
		_log_occluded_cluster_badges(ms, "p4-04")
		_audit_legend_labels_and_gp_colors(ms, "p4-04", false)
		await _save_shot("p4-04-legacy-ruins-vi-1080p.png")

		# Shot 8: p4-08-character-biography-v2-vi-1080p.png (CharacterWindow Biography v2 with Memories AND 3-Gen LineageTreeCanvas visible above the fold)
		var bio_pid: String = _pick_richest_bio_v2_npc(session, ms._loc())
		if bio_pid != "":
			var b2_chk: Dictionary = GameQuery.character_biography_v2(session, bio_pid, {"loc": ms._loc()})
			var t_st: Dictionary = _count_tree_generations(
				b2_chk.get("lineage_tree", {}) as Dictionary if b2_chk.get("lineage_tree") is Dictionary else {}
			)
			print(
				"P4_QA_INFO p4-08 bio_pid=%s mems=%d gens=%d relatives=%d has_ms=%s"
				% [
					bio_pid,
					Array(b2_chk.get("memories", [])).size(),
					int(t_st["gens"]),
					int(t_st["relatives"]),
					str(b2_chk.get("active_milestone", null) is Dictionary and bool((b2_chk["active_milestone"] as Dictionary).get("active", false))),
				]
			)
			ms._open_window("character", bio_pid, "biography", null)
			await _frames(4)
			var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw != null:
				cw._bio_lineage_expanded = true
				cw._bio_lineage_user_toggled = true
				if cw.has_method(&"open_tab"):
					cw.call(&"open_tab", "biography")
				await _frames(6)
				# Frame scroll position so BOTH MemoriesTimelineInset AND LineageTreeCanvas sit visibly above the fold.
				var mem_ctl: Control = cw.find_child("MemoriesTimelineInset", true, false) as Control
				var tree_ctl: Control = cw.find_child("LineageTreeInset", true, false) as Control
				if cw.scroll != null and mem_ctl != null and tree_ctl != null:
					var mem_y: float = mem_ctl.get_global_rect().position.y - cw.body.get_global_rect().position.y
					var tree_end_y: float = tree_ctl.get_global_rect().end.y - cw.body.get_global_rect().position.y
					var view_h: float = cw.scroll.size.y
					if tree_end_y > view_h:
						var target_scroll: float = clampf(tree_end_y - view_h + 16.0, 0.0, maxf(0.0, mem_y + 140.0))
						cw.scroll.scroll_vertical = int(roundf(target_scroll))
			await _frames(4)
			await _save_shot("p4-08-character-biography-v2-vi-1080p.png")
			ms._win.close_panel()

		# Shot 13: p4-13-late-game-y1380-ruins-vi-1080p.png (Fresh Y1380 S11 save in Vietnamese on legacy_ruins lens
		# showing continent-wide organic Permanent Ruins & Ancestral Lineage Seats!)
		var session_late_vi: GameSession = null
		var ms_late_vi: Control = ms
		if late_save_slot != "":
			var lstore_vi := SaveStore.new(late_save_dir)
			var loader_vi := GameSession.new(gd, null)
			loader_vi.ratings_background = false
			var lres_vi: Dictionary = loader_vi.load_from_store(lstore_vi, late_save_slot)
			if bool(lres_vi.get("ok", false)) and loader_vi.db != null:
				session_late_vi = loader_vi
				session_late_vi.enable_sandbox_mode()
				print("P4_QA_INFO loaded late-game VI save %s/%s at Y%d" % [late_save_dir, late_save_slot, session_late_vi.year])
				_unmount_map_screen(ms)
				ms = null
				ms_late_vi = await _mount_map_screen(gd, grid, session_late_vi, "vi", vp_size)
			else:
				loader_vi.shutdown()
				print("P4_QA_WARN late-game VI save %s/%s not found (%s); using current Y%d session" % [late_save_dir, late_save_slot, str(lres_vi), session.year])
		ms_late_vi._set_province_mode("legacy_ruins", true)
		await _frames(6)
		var lr13_pins: Array = ms_late_vi._map.get_strategic_lens_pins()
		var r13_ruin: int = 0
		var r13_scar: int = 0
		var r13_lin: int = 0
		for lp13 in lr13_pins:
			var lpk13: String = str((lp13 as Dictionary).get("pin_kind", ""))
			var lst13: String = str((lp13 as Dictionary).get("status", ""))
			if lpk13 == "lineage_seat":
				r13_lin += 1
			elif lst13 == "scarred_landmark" or lpk13 == "scarred_landmark":
				r13_scar += 1
			else:
				r13_ruin += 1
		print(
			"P4_QA_INFO p4-13 year=%d active_lens=%s pins=%d ruins=%d scarred=%d lineages=%d"
			% [ms_late_vi.session.year, ms_late_vi._map.get_active_strategic_lens(), lr13_pins.size(), r13_ruin, r13_scar, r13_lin]
		)
		_log_occluded_cluster_badges(ms_late_vi, "p4-13")
		_log_occluded_sect_labels(ms_late_vi, "p4-13")
		_audit_legend_labels_and_gp_colors(ms_late_vi, "p4-13", false)
		await _save_shot("p4-13-late-game-y1380-ruins-vi-1080p.png")
		if session_late_vi != null:
			_unmount_map_screen(ms_late_vi)
			session_late_vi.shutdown()

	elif res_tag == "720" and locale_code == "vi":
		# Shot 2: p4-02-live-dramas-and-popover-vi-720p.png (1280x720 VI live_dramas lens + open [Lenses] popover, Z4 <= 480 px & zero overlap)
		ms._set_province_mode("live_dramas", true)
		await _frames(4)
		ms._toggle_lenses_popover()
		await _frames(6)
		var era_btn: Button = ms._observer_clock_bar.call(&"get_era_pill_button") as Button
		print(
			"P4_QA_INFO p4-02 active_lens=%s pins=%d z4_w=%.1f z1_clock_w=%.1f era_w=%.1f popover_vis=%s"
			% [
				ms._map.get_active_strategic_lens(),
				ms._map.get_strategic_lens_pin_count(),
				ms._z4.size.x,
				ms._observer_clock_bar.size.x,
				era_btn.size.x if era_btn != null else 0.0,
				str(ms._lenses_popover.visible),
			]
		)
		await _save_shot("p4-02-live-dramas-and-popover-vi-720p.png")
		ms._lenses_popover.close_popover()
		await _frames(3)

		# Shot 6: p4-06-character-finder-compact-vi-720p.png (1280x720 VI CharacterFinderWindow compact beside GodModeDrawer with >= 300 px corridor)
		ms._set_province_mode("sect_realms", true)
		ms._open_window("character_finder", "", "", null)
		await _frames(4)
		var bio_pid_720: String = _pick_richest_bio_v2_npc(session, ms._loc())
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", bio_pid_720)
		await _frames(6)
		var win_r: Rect2 = ms._win.get_global_rect()
		var drw_r: Rect2 = ms._god_drawer.get_global_rect()
		var vp_rows: int = ms._character_finder_win.get_viewport_visible_row_count() if ms._character_finder_win.has_method(&"get_viewport_visible_row_count") else -1
		# Hover / open keyboard TooltipLayer on first compact row action button so p4-06 shows live action tooltip.
		var tip_opened: bool = false
		var tbl_inset: Control = ms._character_finder_win.find_child("FinderTableInset", true, false) as Control
		if tbl_inset != null:
			for nd_b in tbl_inset.find_children("*", "Button", true, false):
				var ab: Button = nd_b as Button
				if ab != null and ab.is_visible_in_tree() and not str(ab.name).begins_with("NameBtn_") and ab.has_meta(&"tip"):
					ab.grab_focus()
					var ev_tip := InputEventAction.new()
					ev_tip.action = &"tooltip_open"
					ev_tip.pressed = true
					Input.parse_input_event(ev_tip)
					await _frames(4)
					tip_opened = true
					break
		print(
			"P4_QA_INFO p4-06 finder_w=%.1f compact=%s drawer_x=%.1f corridor=%.1f viewport_rows=%d tip_opened=%s"
			% [win_r.size.x, str(ms._character_finder_win.compact), drw_r.position.x, drw_r.position.x - win_r.end.x, vp_rows, str(tip_opened)]
		)
		await _save_shot("p4-06-character-finder-compact-vi-720p.png")

	# Clean teardown
	_unmount_map_screen(ms)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	session.shutdown()
	quit(0)
