extends DaoTestSuite
## Unit tests for TerrainView (`src/ui/map/terrain_view.gd`, AC-4).

const _TerrainView := preload("res://src/ui/map/terrain_view.gd")
const _TerrainShader := preload("res://src/ui/map/canvas_map_terrain.gdshader")


func _write_text(path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert_true(f != null, "failed to write text: " + abs_p)
	if f != null:
		f.store_string(text)
		f.close()


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert_true(f != null, "failed to write bytes: " + abs_p)
	if f != null:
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
	var bad_dir: String = make_tmp_dir("bad_meta")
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
	assert_true(FileAccess.file_exists("res://assets/map/terrain/meta.json"), "shipped terrain meta.json must exist")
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


func test_gzip_and_raw_bin_loading_are_bit_identical() -> void:
	var tmp_dir: String = make_tmp_dir("gzip_parity")
	var cases: Array[Array] = [
		["r8", 8, 6, Image.FORMAT_R8, 1],
		["rg8", 8, 6, Image.FORMAT_RG8, 2],
		["rf", 8, 6, Image.FORMAT_RF, 4],
	]
	for spec in cases:
		var tag: String = str(spec[0])
		var w: int = int(spec[1])
		var h: int = int(spec[2])
		var fmt: int = int(spec[3])
		var bpp: int = int(spec[4])
		var raw := PackedByteArray()
		raw.resize(w * h * bpp)
		for i in raw.size():
			raw[i] = (i * 37 + 13) & 0xFF
		var gz: PackedByteArray = raw.compress(FileAccess.COMPRESSION_GZIP)
		assert_true(gz.size() >= 2 and gz[0] == 0x1f and gz[1] == 0x8b, "%s gzip starts with RFC 1952 magic" % tag)
		var raw_path: String = tmp_dir + "/%s_raw.bin" % tag
		var gz_path: String = tmp_dir + "/%s_gz.bin" % tag
		_write_bytes(raw_path, raw)
		_write_bytes(gz_path, gz)
		var tex_raw: ImageTexture = TerrainView._raw(raw_path, w, h, fmt)
		var tex_gz: ImageTexture = TerrainView._raw(gz_path, w, h, fmt)
		assert_true(tex_raw != null, "%s raw raster loads" % tag)
		assert_true(tex_gz != null, "%s gzip raster loads" % tag)
		assert_eq(tex_gz.get_image().get_data(), tex_raw.get_image().get_data(), "%s gzip and raw rasters are bit-identical" % tag)

	if FileAccess.file_exists("res://assets/map/terrain/meta.json"):
		var tv: TerrainView = auto_free(_TerrainView.new())
		assert_true(tv.load_data("res://assets/map/terrain", {}), "shipped gzipped terrain loads without painted_land knob")
		assert_false(tv.is_painted(), "is_painted() returns false when painted_land uniform is unset/false")
		assert_true(tv.load_data("res://assets/map/terrain", {"painted_land": true}), "shipped gzipped terrain loads with painted_land=true")
		assert_true(tv.is_painted(), "is_painted() returns true when painted_land uniform is true")


func test_terrain_shader_removes_dead_uniforms_and_guards_branches_and_hdr() -> void:
	assert_true(_TerrainShader != null, "terrain shader resource loads")
	var code: String = _TerrainShader.code
	assert_false(code.contains("rect_size"), "dead uniform rect_size removed")
	assert_false(code.contains("relief_scale"), "dead uniform relief_scale removed")
	assert_false(code.contains("light_dir"), "dead uniform light_dir removed")
	assert_true(code.contains("if (!painted_land)"), "procedural land fetches gated by !painted_land")
	assert_true(code.contains("if (water_cov > 0.001)"), "water shading gated by water coverage")
	assert_true(code.contains("if (water_motion > 0.0)"), "second animated water fetch gated by water_motion > 0.0")
	assert_true(code.contains("pow(max("), "pow() base clamped away from zero")
	assert_true(code.contains("max(px_per_tile, 1e-4)"), "px_per_tile division guarded")
	assert_true(code.contains("max(fine, vec2(1e-4))"), "fine division guarded")
	assert_true(code.contains("max(tex_tiles, 1e-4)"), "tex_tiles division guarded")
	assert_true(code.contains("max(grid, vec2(1e-4))"), "grid division guarded")
	assert_true(code.contains("clamp(col, vec3(0.0), vec3(1.0))"), "Forward+ HDR output clamped to [0, 1]")


func test_terrain_view_extends_control_and_decorrelates_noise_channels() -> void:
	var tv: TerrainView = auto_free(TerrainView.new())
	assert_true(tv is Control, "TerrainView extends Control")
	var ctrl: Control = tv
	assert_false(ctrl is ColorRect, "TerrainView no longer extends ColorRect")
	assert_false(tv.is_class("ColorRect"), "TerrainView is_class ColorRect is false")

	var noise_tex: ImageTexture = TerrainView._decorrelated_noise_texture()
	assert_true(noise_tex != null, "decorrelated noise texture builds synchronously")
	var img: Image = noise_tex.get_image()
	assert_true(img != null and not img.is_empty(), "noise texture has readable image")
	assert_eq(img.get_format(), Image.FORMAT_RGB8, "noise texture has 3 independent RGB8 channels")
	var diff_rg: int = 0
	var diff_gb: int = 0
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			var c: Color = img.get_pixel(x, y)
			if absf(c.r - c.g) > 0.02:
				diff_rg += 1
			if absf(c.g - c.b) > 0.02:
				diff_gb += 1
	assert_true(diff_rg > 50 and diff_gb > 50, "RGB noise channels are decorrelated across pixels (rg=%d, gb=%d)" % [diff_rg, diff_gb])


func test_terrain_view_rejects_malformed_json_missing_and_truncated_raw_files() -> void:
	var tv: TerrainView = auto_free(TerrainView.new())
	assert_false(tv.load_data("user://nonexistent_terrain_dir_story008"), "missing terrain directory fails cleanly")
	assert_false(tv.is_ready(), "is_ready stays false on missing directory")

	# Direct _raw() guards: missing file, truncated file, invalid dims
	var tmp_dir: String = make_tmp_dir("raw_guards")
	var missing_tex: ImageTexture = TerrainView._raw(tmp_dir + "/missing.bin", 4, 4, Image.FORMAT_R8)
	assert_true(missing_tex == null, "_raw returns null for missing file")

	var trunc_path: String = tmp_dir + "/truncated.bin"
	_write_bytes(trunc_path, PackedByteArray([1, 2, 3]))
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_R8) == null, "_raw rejects truncated R8 file")
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_RF) == null, "_raw rejects truncated RF file")
	assert_true(TerrainView._raw(trunc_path, 0, 4, Image.FORMAT_R8) == null, "_raw rejects zero width")

	# Corrupt JSON, non-Dictionary JSON, and zero dimensions fail cleanly
	var bad_json_dir: String = make_tmp_dir("bad_json")
	_write_text(bad_json_dir + "/meta.json", "{corrupt json")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "corrupt meta.json returns empty dict without crashing")
	assert_false(tv.load_data(bad_json_dir), "load_data rejects corrupt meta directory")

	_write_text(bad_json_dir + "/meta.json", "[1, 2, 3]")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "non-Dictionary meta.json returns empty dict")

	_write_text(bad_json_dir + "/meta.json", "{\"width\": 0, \"height\": 16}")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "zero-width meta.json returns empty dict")

	# Live terrain load check (shipped terrain data must be present)
	assert_true(FileAccess.file_exists("res://assets/map/terrain/meta.json"), "shipped terrain meta.json must exist")
	var ok: bool = tv.load_data("res://assets/map/terrain", {"painted_land": true})
	assert_true(ok and tv.is_ready(), "shipped terrain data loads cleanly")
	assert_true(tv.is_painted(), "painted_land knob takes effect")
	tv.set_view(Vector2(10, 20), 12.0, Vector2(540, 360))
	var mat := tv.material as ShaderMaterial
	assert_eq(mat.get_shader_parameter("rect_size"), null, "set_view no longer sets removed rect_size uniform")
