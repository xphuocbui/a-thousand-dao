class_name UiThemeAssets
extends RefCounted
## HiDPI (`2x`) UI theme texture resolver and nine-slice StyleBox helper (`FP-69` / `UV-13`).
##
## When [UiScale] content scale is `>= 1.5` (e.g. `2560x1440` at 150% or `3840x2160` at 100%+),
## resolves crisp shipped `2x` UI chrome masters (`assets/ui/frames/*.png`, `plaques/*.png`,
## `bars/*.png`, `ornaments/*.png`, `topbar/*.png`, or `@2x` variants) with automatic clean fallback
## to `1x` assets if any `2x` file is absent. Pure presentation helper (`ADR-0006`).

## Minimum [UiScale] content scale factor at which `2x` theme textures are selected.
const HIDPI_SCALE_THRESHOLD := 1.5
## Resource root for kit.json relative UI texture paths.
const UI_ASSET_ROOT := "res://assets/ui/"

static var _tex_cache: Dictionary = {}


## Custom HiDPI nine-slice [StyleBox] that draws a `2x` source [Texture2D] at exact `1x` logical
## border sizes (`texture_margin_*`), delivering native 2x pixel sharpness under `content_scale_factor >= 1.5`
## without doubling border thickness in layout coordinates.
class HiDpiNineSliceStyleBox:
	extends StyleBox

	## The `2x` (or `1x` fallback) texture drawn across the 9-patch regions.
	@export var texture: Texture2D = null
	## Source pixel scale relative to logical layout coordinates (`2.0` for 2x masters, `1.0` for 1x).
	@export var source_scale: float = 2.0
	## Logical `1x` nine-slice border margins (source pixels = logical margin * source_scale).
	@export var texture_margin_left: float = 0.0
	@export var texture_margin_top: float = 0.0
	@export var texture_margin_right: float = 0.0
	@export var texture_margin_bottom: float = 0.0
	## Optional tint multiplier (matching [member StyleBoxTexture.modulate_color]).
	@export var modulate_color: Color = Color.WHITE
	## When false, omits the stretched center patch (frame-only chrome).
	@export var draw_center: bool = true

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		if texture == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var tex_sz: Vector2 = texture.get_size()
		if tex_sz.x <= 0.0 or tex_sz.y <= 0.0:
			return
		var sc: float = maxf(1.0, source_scale)
		var sl: float = clampf(texture_margin_left * sc, 0.0, tex_sz.x * 0.5)
		var sr: float = clampf(texture_margin_right * sc, 0.0, tex_sz.x - sl)
		var st: float = clampf(texture_margin_top * sc, 0.0, tex_sz.y * 0.5)
		var sb: float = clampf(texture_margin_bottom * sc, 0.0, tex_sz.y - st)
		var smw: float = maxf(0.0, tex_sz.x - sl - sr)
		var smh: float = maxf(0.0, tex_sz.y - st - sb)

		var dl: float = texture_margin_left
		var dr: float = texture_margin_right
		var dt: float = texture_margin_top
		var db: float = texture_margin_bottom
		if dl + dr > rect.size.x and (dl + dr) > 0.0:
			var fx: float = rect.size.x / (dl + dr)
			dl *= fx
			dr *= fx
		if dt + db > rect.size.y and (dt + db) > 0.0:
			var fy: float = rect.size.y / (dt + db)
			dt *= fy
			db *= fy
		var dmw: float = maxf(0.0, rect.size.x - dl - dr)
		var dmh: float = maxf(0.0, rect.size.y - dt - db)

		var tex_rid: RID = texture.get_rid()
		var sx: Array[float] = [0.0, sl, sl + smw]
		var sw: Array[float] = [sl, smw, sr]
		var sy: Array[float] = [0.0, st, st + smh]
		var sh: Array[float] = [st, smh, sb]
		var dx: Array[float] = [rect.position.x, rect.position.x + dl, rect.position.x + dl + dmw]
		var dw: Array[float] = [dl, dmw, dr]
		var dy: Array[float] = [rect.position.y, rect.position.y + dt, rect.position.y + dt + dmh]
		var dh: Array[float] = [dt, dmh, db]

		for row in 3:
			if dh[row] <= 0.001 or sh[row] <= 0.001:
				continue
			for col in 3:
				if row == 1 and col == 1 and not draw_center:
					continue
				if dw[col] <= 0.001 or sw[col] <= 0.001:
					continue
				RenderingServer.canvas_item_add_texture_rect_region(
					to_canvas_item,
					Rect2(dx[col], dy[row], dw[col], dh[row]),
					tex_rid,
					Rect2(sx[col], sy[row], sw[col], sh[row]),
					modulate_color
				)


## True when [param scale_factor] meets or exceeds the `2x` HiDPI threshold (`1.5`).
static func use_hidpi(scale_factor: float) -> bool:
	return scale_factor >= HIDPI_SCALE_THRESHOLD - 1e-4


## Convenience wrapper returning [method UiScale.factor] for a window size and scale setting.
static func scale_factor_for(setting_pct: int, width: int, height: int) -> float:
	return UiScale.factor(setting_pct, width, height)


## True when a window of [param width]x[param height] at [param setting_pct]% should select `2x` UI textures.
static func should_use_hidpi_for_window(setting_pct: int, width: int, height: int) -> bool:
	return use_hidpi(UiScale.factor(setting_pct, width, height))


## Returns the active main window's [member Window.content_scale_factor] (or `1.0` in headless/detached contexts).
static func active_scale_factor() -> float:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root_win: Window = (ml as SceneTree).root
		if root_win != null and root_win.content_scale_factor > 0.0:
			return root_win.content_scale_factor
	return 1.0


## Converts a `2x` UI asset path (`foo.png`) to its `1x` sibling (`foo_1x.png`), preserving already-`_1x` paths.
static func to_1x_path(path: String) -> String:
	if path == "":
		return ""
	var base: String = path.get_basename()
	var ext: String = path.get_extension()
	if base.ends_with("_1x"):
		return path
	if base.ends_with("@2x"):
		base = base.substr(0, base.length() - 3)
	return "%s_1x.%s" % [base, ext] if ext != "" else (base + "_1x")


## Derives candidate `2x` asset paths from [param path] (handling both `foo_1x.png -> foo.png` and `foo@2x.png`).
static func candidate_2x_paths(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if path == "":
		return out
	var base: String = path.get_basename()
	var ext: String = path.get_extension()
	var dot_ext: String = ("." + ext) if ext != "" else ""
	if base.ends_with("_1x"):
		var stem: String = base.substr(0, base.length() - 3)
		out.append(stem + dot_ext)
		out.append(stem + "@2x" + dot_ext)
	elif base.ends_with("@2x"):
		out.append(path)
		out.append(base.substr(0, base.length() - 3) + dot_ext)
	else:
		out.append(base + "@2x" + dot_ext)
		out.append(path)
	return out


## Resolves the best resource path (`res://...`) for [param path] at [param scale_factor], selecting the `2x`
## asset when `scale_factor >= 1.5` and cleanly falling back to `1x` (or the given path) if any `2x` file is absent.
## [param exists_fn] can be injected in unit tests to override [method ResourceLoader.exists].
static func resolve_texture_path(
	path: String, scale_factor: float = -1.0, exists_fn: Callable = Callable()
) -> Dictionary:
	var eff_scale: float = active_scale_factor() if scale_factor < 0.0 else scale_factor
	var full: String = path if (path == "" or path.begins_with("res://")) else (UI_ASSET_ROOT + path)
	if full == "":
		return {"path": "", "is_2x": false, "scale_factor": eff_scale}
	var check := func(candidate: String) -> bool:
		return bool(exists_fn.call(candidate)) if exists_fn.is_valid() else ResourceLoader.exists(candidate)
	if use_hidpi(eff_scale):
		for cand in candidate_2x_paths(full):
			if check.call(cand):
				return {"path": cand, "is_2x": true, "scale_factor": eff_scale}
	var one_x: String = to_1x_path(full)
	if check.call(one_x):
		return {"path": one_x, "is_2x": false, "scale_factor": eff_scale}
	if check.call(full):
		var inferred_2x: bool = not full.get_basename().ends_with("_1x")
		return {"path": full, "is_2x": inferred_2x, "scale_factor": eff_scale}
	return {"path": "", "is_2x": false, "scale_factor": eff_scale}


## Loads and caches the appropriate `2x` or `1x` [Texture2D] for [param path] at [param scale_factor].
## Pass an [Array] in [param errors] to receive missing-texture diagnostics by reference.
static func load_texture(
	path: String, scale_factor: float = -1.0, errors: Variant = null
) -> Texture2D:
	var resolved: Dictionary = resolve_texture_path(path, scale_factor)
	var rpath: String = str(resolved.get("path", ""))
	if rpath == "":
		var err_msg: String = "texture missing: " + path
		if errors is Array:
			(errors as Array).append(err_msg)
		elif errors is PackedStringArray:
			push_warning(err_msg)
		return null
	if _tex_cache.has(rpath):
		return _tex_cache[rpath] as Texture2D
	var tex: Texture2D = load(rpath) as Texture2D
	if tex != null:
		_tex_cache[rpath] = tex
	return tex


## Resolves all `topbar` chrome texture paths (`strip`, `cartouche`, `socket`, `divider`) in [param topbar_cfg]
## to their `2x` masters when `scale_factor >= 1.5` (with automatic `1x` fallback).
static func resolve_topbar_paths(
	topbar_cfg: Dictionary, scale_factor: float = -1.0, exists_fn: Callable = Callable()
) -> Dictionary:
	var out: Dictionary = {}
	for key in ["strip", "cartouche", "socket", "divider"]:
		var raw: String = str(topbar_cfg.get(key, ""))
		if raw != "":
			var info: Dictionary = resolve_texture_path(raw, scale_factor, exists_fn)
			out[key] = str(info.get("path", raw))
	return out


## Builds a nine-slice [StyleBox] for a `kit.json` [param piece] at [param scale_factor]:
## uses [HiDpiNineSliceStyleBox] with the `2x` master when `scale_factor >= 1.5` and the `2x` file exists,
## otherwise builds a standard `1x` [StyleBoxTexture] (or flat [StyleBoxFlat] fallback if missing).
## Pass an [Array] in [param errors] to receive missing-texture diagnostics by reference.
static func build_nine_slice(
	piece: Dictionary,
	fallback: Color,
	pad: float,
	scale_factor: float = -1.0,
	errors: Variant = null,
	draw_center_flag: bool = true
) -> StyleBox:
	var file_rel: String = str(piece.get("file", ""))
	var resolved: Dictionary = resolve_texture_path(file_rel, scale_factor)
	var rpath: String = str(resolved.get("path", ""))
	var is_2x: bool = bool(resolved.get("is_2x", false))
	var tex: Texture2D = null
	if rpath != "":
		if _tex_cache.has(rpath):
			tex = _tex_cache[rpath] as Texture2D
		elif ResourceLoader.exists(rpath):
			tex = load(rpath) as Texture2D
			if tex != null:
				_tex_cache[rpath] = tex
	if tex == null:
		if file_rel != "":
			var err_msg: String = "texture missing: " + (UI_ASSET_ROOT + file_rel)
			if errors is Array:
				(errors as Array).append(err_msg)
			elif errors is PackedStringArray:
				push_warning(err_msg)
		var flat := StyleBoxFlat.new()
		flat.bg_color = fallback
		flat.set_content_margin_all(pad)
		return flat
	var m: Array = piece.get("margins", [0, 0, 0, 0])
	var ml: float = float(m[0]) / 2.0
	var mt: float = float(m[1]) / 2.0
	var mr: float = float(m[2]) / 2.0
	var mb: float = float(m[3]) / 2.0
	if is_2x:
		var hi := HiDpiNineSliceStyleBox.new()
		hi.texture = tex
		hi.source_scale = 2.0
		hi.texture_margin_left = ml
		hi.texture_margin_top = mt
		hi.texture_margin_right = mr
		hi.texture_margin_bottom = mb
		hi.draw_center = draw_center_flag
		hi.content_margin_left = maxf(pad, float(m[0]) / 4.0)
		hi.content_margin_right = maxf(pad, float(m[2]) / 4.0)
		hi.content_margin_top = pad
		hi.content_margin_bottom = pad
		return hi
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = ml
	sb.texture_margin_top = mt
	sb.texture_margin_right = mr
	sb.texture_margin_bottom = mb
	sb.draw_center = draw_center_flag
	sb.content_margin_left = maxf(pad, float(m[0]) / 4.0)
	sb.content_margin_right = maxf(pad, float(m[2]) / 4.0)
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


## Clears the static loaded-texture cache (for test isolation or hot-reload).
static func clear_cache() -> void:
	_tex_cache.clear()
