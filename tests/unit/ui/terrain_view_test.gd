extends DaoTestSuite
## Unit tests for TerrainView (`src/ui/map/terrain_view.gd`, AC-4).

const _TerrainView := preload("res://src/ui/map/terrain_view.gd")

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_terrain_view_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return rel


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


static func _write_text(path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert(f != null, "failed to write text: " + abs_p)
	f.store_string(text)
	f.close()


static func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert(f != null, "failed to write bytes: " + abs_p)
	f.store_buffer(bytes)
	f.close()


func test_unloaded_fallback_and_malformed_json_or_missing_rasters() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var tv: TerrainView = _TerrainView.new()
	tv.size = Vector2(320, 240)
	add_child(tv)

	# Safe no-op calls before load_data
	assert_false(tv.is_ready())
	assert_false(tv.is_painted())
	tv.set_view(Vector2.ZERO, 8.0, Vector2(16, 16))
	tv.set_alive_time(1.5)
	tv.set_snow_shift(-5.0)
	tv.set_layers([])
	tv.queue_redraw()
	await get_tree().process_frame

	# Missing directory fails cleanly
	assert_false(tv.load_data("user://nonexistent_terrain_view_dir"), "missing directory returns false")
	assert_false(tv.is_ready())

	# Malformed meta.json variants fail cleanly
	var bad_dir: String = _make_tmp_dir("bad_meta")
	_write_text(bad_dir + "/meta.json", "{corrupt json")
	assert_true(TerrainView._parse_meta(bad_dir + "/meta.json").is_empty(), "corrupt JSON yields empty meta")
	assert_false(tv.load_data(bad_dir), "load_data returns false on corrupt JSON")

	_write_text(bad_dir + "/meta.json", "[1, 2, 3]")
	assert_true(TerrainView._parse_meta(bad_dir + "/meta.json").is_empty(), "non-Dictionary JSON yields empty meta")
	assert_false(tv.load_data(bad_dir), "load_data returns false on non-Dictionary meta.json")

	_write_text(bad_dir + "/meta.json", "{\"width\": 0, \"height\": 16}")
	assert_true(TerrainView._parse_meta(bad_dir + "/meta.json").is_empty(), "zero width yields empty meta")
	assert_false(tv.load_data(bad_dir), "load_data returns false on non-positive dimensions")

	# Valid meta.json but missing biomes_array.png / binary rasters fails cleanly
	_write_text(bad_dir + "/meta.json", "{\"width\": 4, \"height\": 4}")
	assert_eq(TerrainView._parse_meta(bad_dir + "/meta.json").get("width"), 4)
	assert_false(tv.load_data(bad_dir), "missing biomes_array.png and rasters returns false")

	# _raw() rejects missing, truncated, zero-dim, and unsupported formats safely
	var trunc_path: String = bad_dir + "/biome.bin"
	_write_bytes(trunc_path, PackedByteArray([1, 2, 3]))
	assert_true(TerrainView._raw(bad_dir + "/absent.bin", 4, 4, Image.FORMAT_R8) == null, "_raw null on missing raster")
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_R8) == null, "_raw null on truncated R8 raster")
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_RF) == null, "_raw null on truncated RF raster")
	assert_true(TerrainView._raw(trunc_path, 0, 4, Image.FORMAT_R8) == null, "_raw null on zero width")
	assert_true(TerrainView._raw(trunc_path, 1, 1, Image.FORMAT_DXT1) == null, "_raw null on unsupported format")

	remove_child(tv)
	tv.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "TerrainView malformed/fallback test leaves 0 orphan nodes")


func test_valid_terrain_load_knobs_uniforms_and_reload_failure_reset() -> void:
	if not FileAccess.file_exists("res://assets/map/terrain/meta.json"):
		return
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var svp := SubViewport.new()
	svp.size = Vector2i(320, 240)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var tv: TerrainView = _TerrainView.new()
	tv.size = Vector2(320, 240)
	svp.add_child(tv)

	var ok: bool = tv.load_data("res://assets/map/terrain", {
		"painted_land": true,
		"water_tint": "#1c4a6b",
		"tex_tiles": [8.0, 8.0],
		"_comment": "ignored",
		"enabled": true,
	})
	assert_true(ok, "valid terrain data loads cleanly")
	assert_true(tv.is_ready(), "is_ready is true after valid load")
	assert_true(tv.is_painted(), "painted_land knob applied")

	tv.set_view(Vector2(12.0, 24.0), 10.0, Vector2(540.0, 360.0))
	tv.set_alive_time(2.5)
	tv.set_snow_shift(-8.0)

	var mat := tv.material as ShaderMaterial
	assert_true(mat != null, "ShaderMaterial assigned")
	assert_eq(mat.get_shader_parameter("map_origin"), Vector2(12.0, 24.0))
	assert_near(float(mat.get_shader_parameter("px_per_tile")), 10.0, 1e-4)
	assert_eq(mat.get_shader_parameter("grid"), Vector2(540.0, 360.0))
	assert_near(float(mat.get_shader_parameter("alive_time")), 2.5, 1e-4)
	assert_near(float(mat.get_shader_parameter("snow_shift_c")), -8.0, 1e-4)
	assert_eq(mat.get_shader_parameter("tex_tiles"), Vector2(8.0, 8.0))

	# Painted layers draw cleanly inside SubViewport
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	tv.set_layers([[tex, Rect2(0, 0, 64, 64), null], [tex, Rect2(64, 0, 32, 32), Rect2(0, 0, 2, 2)]])
	await get_tree().process_frame

	# Failed subsequent load_data resets is_ready() back to false
	assert_false(tv.load_data("user://nonexistent_terrain_reload_dir"))
	assert_false(tv.is_ready(), "failed reload resets is_ready() to false")

	svp.remove_child(tv)
	tv.queue_free()
	remove_child(svp)
	svp.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "TerrainView valid load & reload reset leaves 0 orphan nodes")
