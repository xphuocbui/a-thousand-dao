class_name TerminalViews
extends RefCounted
## Text renderers for the debug terminal. Each returns an Array of lines and never changes game state. Colour comes from [TerminalIO.paint] (element ANSI codes in data).

## Display width of every boxed view (columns).
const WIDTH := 78
## ANSI codes used by the views (element colours come from data).
const C_BOLD := "1"
const C_DIM := "2"
const C_RED := "31"
const C_GREEN := "32"
const C_YELLOW := "33"
const C_CYAN := "36"
const C_MAGENTA := "35"
const SEVERITY_STYLE := {"urgent": ["‼", "1;31"], "warn": ["!", "33"], "goal": ["➤", "36"], "tip": ["·", "2"]}


## Heads-up display: who, when, where, progress bars and the most pressing goals.
static func hud(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var prog: Dictionary = Advisor.progress(s)
	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var lines: Array = []
	lines.append(rule(io, "%s · %s · %s" % [c.name, s.clock_label(), place.get("name", "?")], "━"))
	var tv_frac: float = clampf(c.tu_vi / maxf(float(prog.requirement), 1.0), 0.0, 1.0)
	var eta: String
	if bool(prog.bottleneck):
		eta = io.paint("BÌNH CẢNH", "1;33")
	elif int(prog.seasons_to_stage) >= 0:
		eta = (
			"+%.1f/season, next level in %s"
			% [prog.rate, _seasons_text(int(prog.seasons_to_stage), int(gd.cultivation_rules().seasons_per_year))]
		)
	else:
		eta = "no progress here"
	lines.append(
		(
			" %s  %s %.0f/%.0f  %s"
			% [
				io.paint("%-22s" % level_text(gd, c), C_BOLD),
				bar(io, tv_frac, 16, C_CYAN, true),
				c.tu_vi,
				prog.requirement,
				eta
			]
		)
	)
	var age_frac: float = clampf(c.age / maxf(life, 1.0), 0.0, 1.0)
	var age_col: String = C_GREEN if age_frac < 0.6 else (C_YELLOW if age_frac < 0.85 else C_RED)
	var kh_col: String = C_RED if c.vitality < 0.3 else (C_YELLOW if c.vitality < 0.6 else C_GREEN)
	var extras: PackedStringArray = []
	extras.append("LT %d" % c.linh_thach)
	extras.append(str(s.player_power().text))
	if c.tree_points > 0:
		extras.append(io.paint("%d Đạo Đồ pt" % c.tree_points, C_MAGENTA))
	if c.dan_doc >= 1.0:
		extras.append("Đan độc %.0f" % c.dan_doc)
	if c.tam_ma >= 1.0:
		extras.append("Tâm ma %.0f" % c.tam_ma)
	lines.append(
		(
			" Tuổi %3d/%-4d %s  Khí huyết %s %3d%%  %s"
			% [
				int(c.age),
				int(life),
				bar(io, age_frac, 10, age_col, true),
				bar(io, c.vitality, 10, kh_col, true),
				int(c.vitality * 100.0),
				" · ".join(extras)
			]
		)
	)
	var shown: int = 0
	for g in Advisor.goals(s):
		if g.severity == "tip" or g.id == "event" or shown >= 2:
			continue
		lines.append_array(goal_lines(io, g))
		shown += 1
	lines.append_array(bottleneck(s, io))
	return lines


## A goal as one or more wrapped lines with its severity marker.
static func goal_lines(io: TerminalIO, g: Dictionary) -> Array:
	var st: Array = SEVERITY_STYLE.get(g.severity, ["·", ""])
	var hint: String = ("  → " + io.paint(g.command, C_BOLD)) if g.command != "" else ""
	var wrapped: Array = wrap_text(str(g.text), WIDTH - 4)
	var out: Array = []
	for i in wrapped.size():
		var head: String = (" %s " % io.paint(st[0], st[1])) if i == 0 else "   "
		out.append(
			(
				head
				+ io.paint(wrapped[i], st[1] if g.severity != "tip" else "")
				+ (hint if i == wrapped.size() - 1 else "")
			)
		)
	return out


## Every goal, most severe first ('goals' command).
static func goals(s: GameSession, io: TerminalIO) -> Array:
	var gl: Array = Advisor.goals(s)
	if gl.is_empty():
		return ["Nothing pressing. Cultivate, explore, or plan your Đạo Đồ."]
	var lines: Array = [io.paint("What matters now", C_BOLD)]
	for g in gl:
		lines.append_array(goal_lines(io, g))
	return lines


## Numbered menu. Goal entries get a line each, the rest share two columns.
static func menu(io: TerminalIO, actions: Array) -> Array:
	if actions.is_empty():
		return []
	var lines: Array = []
	var row: PackedStringArray = []
	for i in actions.size():
		var a: Dictionary = actions[i]
		var num: String = io.paint("%2d" % (i + 1), C_BOLD)
		if a.group == "goal" or a.group == "event":
			if not row.is_empty():
				lines.append(" ".join(row))
				row.clear()
			lines.append(" %s %s" % [num, io.paint(str(a.label), C_CYAN) if a.group == "goal" else str(a.label)])
			continue
		var label: String = str(a.label)
		if label.length() > 34:
			label = label.substr(0, 33) + "…"
		row.append(" %s %s" % [num, label + " ".repeat(maxi(34 - label.length(), 0))])
		if row.size() == 2:
			lines.append(" ".join(row).strip_edges(false, true))
			row.clear()
	if not row.is_empty():
		lines.append(" ".join(row).strip_edges(false, true))
	lines.append(io.paint(" Type a number, or any command ('help'). Enter shows this menu again.", C_DIM))
	return lines


## What the last command changed, as one or more wrapped lines.
static func changes(io: TerminalIO, diff: Array) -> Array:
	if diff.is_empty():
		return []
	var parts: PackedStringArray = []
	for ch in diff:
		var col: String = ""
		match str(ch.key):
			"time":
				col = C_DIM
			"realm", "skill_dan_dao", "items_gained":
				col = C_GREEN
			"items_lost":
				col = C_YELLOW
			"alive":
				col = "1;31"
			"location":
				col = C_CYAN
			_:
				if typeof(ch.from) in [TYPE_FLOAT, TYPE_INT] and typeof(ch.to) in [TYPE_FLOAT, TYPE_INT]:
					var good: bool = float(ch.to) > float(ch.from)
					if str(ch.key) in ["dan_doc", "tam_ma"]:
						good = not good
					col = C_GREEN if good else C_RED
		parts.append(io.paint(str(ch.text), col))
	var plain: PackedStringArray = []
	for ch in diff:
		plain.append(str(ch.text))
	# Wrap on the plain text, then paint each chunk (colours never split mid-word).
	var lines: Array = []
	var cur: PackedStringArray = []
	var width: int = 2
	for i in parts.size():
		var w: int = plain[i].length() + 3
		if width + w > WIDTH and not cur.is_empty():
			lines.append(
				" " + io.paint("Δ", C_BOLD) + " " + " · ".join(cur) if lines.is_empty() else "   " + " · ".join(cur)
			)
			cur.clear()
			width = 2
		cur.append(parts[i])
		width += w
	if not cur.is_empty():
		lines.append(
			" " + io.paint("Δ", C_BOLD) + " " + " · ".join(cur) if lines.is_empty() else "   " + " · ".join(cur)
		)
	return lines


## A horizontal rule with a title (plain title in [member TerminalIO.json_mode]).
static func rule(io: TerminalIO, title: String, ch: String = "─") -> String:
	if io != null and io.json_mode:
		return title
	var head: String = ch.repeat(2) + " " + title + " "
	return io.paint(head + ch.repeat(maxi(WIDTH - head.length(), 3)), C_DIM if ch == "─" else "")


## A filled bar of [param width] cells for a 0..1 fraction. [param stacked] uses shorter glyphs so bars on consecutive lines stay visually separate.
static func bar(io: TerminalIO, frac: float, width: int, ansi: String, stacked: bool = false) -> String:
	if width <= 0:
		return ""
	var f: float = clampf(frac, 0.0, 1.0)
	var full: int = int(roundf(f * float(width)))
	if f > 0.0 and full == 0:
		full = 1
	full = mini(full, width)
	var fill: String = "▆" if stacked else "█"
	var empty: String = "▁" if stacked else "░"
	return io.paint(fill.repeat(full), ansi) + io.paint(empty.repeat(width - full), C_DIM)


## ANSI colour for a 1-100 value by its grade band (Hạ red ... Thiên magenta).
static func grade_color(gd: GameData, value: float) -> String:
	var bands: Array = gd.attributes().get("grade_bands", [])
	var palette: Array = [C_RED, C_YELLOW, C_GREEN, C_CYAN, C_MAGENTA]
	for i in bands.size():
		if value <= float(bands[i].max):
			return palette[mini(i, palette.size() - 1)]
	return C_MAGENTA


## Word-wraps text to [param width] columns (keeps existing line breaks).
static func wrap_text(text: String, width: int) -> Array:
	var out: Array = []
	for para in text.split("\n"):
		var line: String = ""
		for word in para.split(" ", false):
			if line == "":
				line = word
			elif line.length() + 1 + word.length() <= width:
				line += " " + word
			else:
				out.append(line)
				line = word
		out.append(line)
	return out


static func _seasons_text(n: int, per_year: int) -> String:
	var py: int = maxi(per_year, 1)
	if n <= py:
		return "%d season%s" % [n, "" if n == 1 else "s"]
	return "%.1f years" % (float(n) / float(py))


## Short one-line status for the prompt area.
static func status_line(s: GameSession) -> String:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var tag: String = ""
	if s.life_over or not c.alive:
		tag = " | SUCCESSION" if s.playthrough_status == KarmicRules.STATUS_SUCCESSION else " | ENDED"
	elif s.has_pending_event():
		tag = " | EVENT"
	elif s.has_pending_mercy():
		tag = " | MERCY"
	return (
		"[%s | %s | %s %.0f/%.0f | tuổi %d/%d | KH %d%% | LT %d | %s%s]"
		% [
			s.clock_label(),
			c.name,
			s.gd.realm_label(c.realm_index, c.stage),
			c.tu_vi,
			CultivationRules.level_requirement(c, s.gd),
			int(c.age),
			int(CultivationRules.lifespan(c, s.gd, sh).total),
			int(c.vitality * 100.0),
			c.linh_thach,
			place.get("name", "?"),
			tag
		]
	)


## The root with a bar per element and any variants: the sheet's and the birth card's block.
static func root_block(gd: GameData, c: Character, io: TerminalIO) -> Array:
	var lines: Array = []
	lines.append(
		(
			io.paint(" ROOT [linh căn]", C_BOLD)
			+ (
				"  %s — curve row %d, now x%.2f vs a single root"
				% [c.linh_can.tier_name(gd), c.linh_can.n_eff(gd), CultivationRules.curve_factor(c, gd)]
			)
		)
	)
	for e in gd.element_cycle():
		var p: float = c.linh_can.purity(e)
		var el: Dictionary = gd.element(e)
		var name_txt: String = elem(io, gd, e, "%-4s" % gd.element_name(e))
		var val: String = (
			("%3s %-8s" % [LinhCan.fmt(p), gd.grade_name(p)]) if p > 0.0 else io.paint("  —         ", C_DIM)
		)
		var role: String = io.paint(str(el.get("role_desc", "")), C_DIM if p <= 0.0 else "")
		lines.append("   %s %s %s %s" % [name_txt, bar(io, p / 100.0, 20, str(el.get("ansi", "")), true), val, role])
	for def in gd.variant_defs():
		if c.linh_can.variants.has(def.id):
			var line_txt: PackedStringArray = []
			for l in c.linh_can.variant_lines(gd, str(def.id)):
				line_txt.append(gd.format_mod(str(l.stat), float(l.value)))
			lines.append(
				(
					"   %s %s  (%s)  %s"
					% [
						io.paint(gd.element_label(str(def.id)), C_MAGENTA),
						LinhCan.fmt(c.linh_can.purity(str(def.id))),
						def.origin,
						", ".join(line_txt)
					]
				)
			)
	return lines


## The six talents with bars, coloured by grade.
static func talent_block(gd: GameData, c: Character, sh: StatSheet, io: TerminalIO) -> Array:
	var lines: Array = []
	lines.append(io.paint(" THIÊN PHÚ", C_BOLD))
	var defs: Array = gd.thien_phu_defs()
	var cells: Array = []
	for def in defs:
		var v: float = sh.effective(def.id, c)
		var bonus: int = int(v) - c.base_stat(def.id)
		var bonus_txt: String = io.paint("%+d" % bonus, C_GREEN if bonus > 0 else C_RED) if bonus != 0 else "  "
		cells.append(
			(
				"%-9s %s %3d %-8s%s"
				% [
					def.name,
					bar(io, v / 100.0, 10, grade_color(gd, v), true),
					int(v),
					io.paint("%-8s" % gd.grade_name(v), grade_color(gd, v)),
					bonus_txt
				]
			)
		)
	for i in range(0, cells.size(), 2):
		lines.append(
			("   " + cells[i] + ("   " + cells[i + 1] if i + 1 < cells.size() else "")).strip_edges(false, true)
		)
	return lines


## The card shown while a character is being made, before the world exists.
static func birth_card(gd: GameData, c: Character, io: TerminalIO) -> Array:
	var sh := StatSheet.build(c, gd, null, null)
	var lines: Array = []
	if io == null or not io.json_mode:
		lines.append("")
	lines.append(rule(io, "%s — %s" % [c.name, gd.origin(c.origin).get("name", "")], "━"))
	lines.append("")
	lines.append_array(root_block(gd, c, io))
	lines.append("")
	lines.append_array(talent_block(gd, c, sh, io))
	lines.append("")
	lines.append(
		" Linh thạch %s · more elements: slower now, much faster later" % io.paint(str(c.linh_thach), C_YELLOW)
	)
	if io == null or not io.json_mode:
		lines.append("━".repeat(WIDTH))
	return lines


## Full character sheet (game-concept.md § Character Stats example layout).
static func sheet(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var lines: Array = []
	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var origin: Dictionary = gd.origin(c.origin)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	lines.append(rule(io, "%s — %s%s" % [c.name, level_text(gd, c), "" if c.alive else " (đã mất)"], "━"))
	lines.append(
		(
			" Tuổi %d / %d · Xuất thân %s · Tông môn %s%s · %s"
			% [
				int(c.age),
				int(life),
				origin.get("name", c.origin),
				sect.get("name", "—"),
				(" (%s)" % s.sect_members.rank_name(c.sect_rank)) if c.sect_rank != "" else "",
				"Thiên Định (achievements on)" if c.birth_mode == "thien_dinh" else "Tự Định (casual)"
			]
		)
	)
	lines.append("")
	lines.append_array(root_block(gd, c, io))
	lines.append("")
	lines.append_array(talent_block(gd, c, sh, io))
	lines.append("")
	var kh: float = CharacterRules.khi_huyet_max(c, gd, sh).total
	lines.append(
		(
			io.paint(" TRẠNG THÁI", C_BOLD)
			+ (
				" Linh lực %.0f · Thần thức %.0f · Khí huyết %.0f/%.0f"
				% [
					CharacterRules.linh_luc(c, gd, sh).total,
					CharacterRules.than_thuc(c, gd, sh).total,
					kh * c.vitality,
					kh
				]
			)
		)
	)
	lines.append(
		(
			"            Đan độc %.0f (pills -%d%%) · Tâm ma %.0f (backlash %.0f%%) · Linh thạch %d"
			% [c.dan_doc, int(c.dan_doc), c.tam_ma, CultivationRules.backlash_chance(c, gd, sh).total, c.linh_thach]
		)
	)
	var cur_place: Dictionary = s.db.get_record("places", c.location_id)
	var rate: float = (
		CultivationRules
		. rate_per_season(
			c,
			gd,
			s.db,
			sh,
			LandQi.effective_base_density(cur_place),
			false,
			cur_place.get("qi", {}),
			c.location_id,
			LandQi.divine_mult(cur_place)
		)
		. total
	)
	lines.append(io.paint(" CÔNG PHÁP", C_BOLD) + "  %s" % CongPhap.speed_factor(c, gd).label)
	lines.append("            tu vi %.1f per season here ('explain rate')" % rate)
	var skills: PackedStringArray = []
	for k in c.skills.keys():
		skills.append("%s level %d" % [k, int(c.skills[k].level)])
	lines.append(
		(
			io.paint(" ĐẠO NGHỆ", C_BOLD)
			+ "   %s" % (", ".join(skills) if not skills.is_empty() else "none yet (practice raises them)")
		)
	)
	var power: Dictionary = CombatPower.compute(c, gd, s.db, sh)
	lines.append(
		(
			io.paint(" CHIẾN LỰC", C_BOLD)
			+ (
				"  %.0f = offense %.0f + defense %.0f · extra slots %d/%d ('explain power')"
				% [power.total, power.offense, power.defense, power.extra_used, power.extra_limit]
			)
		)
	)
	lines.append(
		(
			io.paint(" ĐẠO ĐỒ", C_BOLD)
			+ "  %d đạo văn open, %d point(s) unspent ('tree')" % [c.tree_nodes.size(), c.tree_points]
		)
	)
	if not c.perks.is_empty():
		var pk: PackedStringArray = []
		for id in c.perks:
			var p: Dictionary = ProgressionEdges.perk(gd, str(id))
			pk.append("%s — %s" % [p.get("name", id), p.get("desc", "")])
		lines.append(io.paint(" THIÊN MỆNH", C_BOLD) + " " + "; ".join(pk))
	elif not s.edge:
		lines.append(io.paint(" THIÊN MỆNH", C_BOLD) + io.paint(" none (a life without the edge)", C_DIM))
	lines.append(
		io.paint(
			" 'explain <stat>' breaks down any number: rate, power, life, breakthrough, ngo_tinh, attack_pct …", C_DIM
		)
	)
	return lines


## 'explain power' with ratings on (Power Rankings Formulas A, D, E): rating = base + offset, state, rated fights, the
static func power_lines(s: GameSession) -> Array:
	if s == null or s.player == null or s.ratings == null:
		return []
	var shown: Dictionary = s.player_power()
	var pdict: Dictionary = s.player.to_dict()
	var rec: Dictionary = s.ratings.peek_person(pdict)
	var stored: Dictionary = s.db.get_record(RatingService.TABLE, s.player.id)
	var r: float = float(rec.base) + float(rec.offset)
	var lad: RatingLadder = s.ratings.ladder
	var max_realm: int = maxi(0, lad.anchors.size() - 1)
	var raw_realm: int = (
		int(stored.get("realm", s.player.realm_index))
		if not stored.is_empty() and str(rec.state) != RatingService.PROVISIONAL
		else s.player.realm_index
	)
	var realm: int = clampi(raw_realm, 0, max_realm)
	var n_fights: int = int(stored.get("n", 0))
	var anchor: float = float(lad.anchors[realm]) if realm < lad.anchors.size() else 0.0
	var rung_factor: float = pow(2.0, 1.0 / float(lad.rung_div)) if float(lad.rung_div) > 0.0 else 1.0
	var lines: Array = [
		"Power %s  (Power Rankings: the power number of your rating)" % str(shown.text).trim_prefix("power ")
	]
	lines.append(
		(
			"  rating %.1f = base %.1f (ladder panel) + offset %+.1f (from %d rated fights)"
			% [r, float(rec.base), float(rec.offset), n_fights]
		)
	)
	lines.append(
		(
			"  state %s%s"
			% [
				str(rec.state),
				(
					"  (a provisional rating from your realm and stage until your first panel at this realm)"
					if str(rec.state) == RatingService.PROVISIONAL
					else ""
				)
			]
		)
	)
	lines.append(
		(
			"  %s's typical fighter rates %.0f and shows power %s; each realm is ×10 power"
			% [s.gd.realm(realm).name, anchor, GameSession._thousands(lad.power_number(anchor))]
		)
	)
	lines.append(
		(
			"  your rating is %+.0f from it, rung %d of the realm's ladder (each rung is ×%.3f strength)"
			% [r - anchor, lad.nearest_rung(realm, r), rung_factor]
		)
	)
	return lines


## Power Rankings rule 9: a realm's ranking ([param which] a realm number 0-4 or name; "" the player's realm; "top"
static func rankings(s: GameSession, which: String) -> Array:
	if not s.ratings_on():
		return ["Power Rankings is off (combat_rankings.json enabled is false)."]
	var max_realm: int = maxi(0, s.gd.realms().size() - 1)
	var realms: Array = [clampi(s.player.realm_index, 0, max_realm)]
	var title: String = "%s ranking" % s.gd.realm(int(realms[0])).name
	var w_clean: String = which.strip_edges()
	if w_clean == "top":
		realms = RatingService.top_realms(s.gd)
		title = "Vấn Đỉnh Bảng (the Summit-Asking List)"
	elif w_clean.is_valid_int():
		var r_idx: int = int(w_clean)
		if r_idx < 0 or r_idx > max_realm:
			return ["Usage: rankings [0-%d|realm name|top]" % max_realm]
		realms = [r_idx]
		title = "%s ranking" % s.gd.realm(r_idx).name
	elif w_clean != "":
		var matched: bool = false
		for r in s.gd.realms().size():
			if WorldDB.fold(str(s.gd.realm(r).name)).contains(WorldDB.fold(w_clean)):
				realms = [r]
				title = "%s ranking" % s.gd.realm(r).name
				matched = true
				break
		if not matched:
			return ["Unknown realm '%s'. Usage: rankings [0-%d|realm name|top]" % [w_clean, max_realm]]
	var rows: Array = []
	var me: Dictionary = s.player.to_dict()
	for p in s.db.living():
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var is_me: bool = str(p.id) == s.player.id
		if bool(p.get("is_player", false)) and not is_me:
			continue
		var src: Dictionary = me if is_me else p
		if not realms.has(int(src.get("realm_index", 0))):
			continue
		var rec: Dictionary = s.ratings.peek_person(src)
		if str(rec.state) == RatingService.GONE:
			continue
		var stored: Dictionary = s.db.get_record(RatingService.TABLE, str(p.id))
		var r_val: float = float(rec.base) + float(rec.offset)
		rows.append(
			{
				"id": str(p.id),
				"rating": r_val,
				"power": s.ratings.ladder.power_number(r_val),
				"state": str(rec.state),
				"n": int(stored.get("n", 0)),
				"age": float(src.get("age", 0.0))
			}
		)
	rows.sort_custom(
		func(x, y):
			if x.rating != y.rating:
				return x.rating > y.rating
			if x.n != y.n:
				return x.n > y.n
			if x.age != y.age:
				return x.age > y.age
			return RatingService.id_less(x.id, y.id)
	)
	var lines: Array = ["%s: %d listed" % [title, rows.size()]]
	var mine: int = -1
	for i in rows.size():
		if rows[i].id == s.player.id:
			mine = i
	for i in rows.size():
		if i >= 20 and absi(i - mine) > 2:
			continue
		var row: Dictionary = rows[i]
		var p: Dictionary = me if row.id == s.player.id else s.db.peek_record("people", row.id)
		lines.append(
			(
				"  %4d. %-6s %-20s %-22s power %10s  rating %8.1f  %s%s"
				% [
					i + 1,
					row.id,
					str(p.get("name", "")),
					s.gd.realm_label(int(p.realm_index), int(p.stage)),
					GameSession._thousands(int(row.power)),
					float(row.rating),
					"" if row.state == RatingService.RATED else "[%s] " % row.state,
					"<- you" if row.id == s.player.id else ""
				]
			)
		)
	if not s.last_rating_batch.is_empty():
		var b: Dictionary = s.last_rating_batch
		lines.append(
			(
				"  last season batch: %d of %d panels (%d fights), %d of %d pair fights"
				% [int(b.panels), int(b.queued), int(b.panel_fights), int(b.pair_fights), int(b.pairs)]
			)
		)
	return lines


## The authored continent, read only (assets/data/world_continent.json): [param args] [] the regions and great sects; [region id] that region's places; ["place", id] one place and its
static func continent(s: GameSession, args: Array) -> Array:
	var cd := ContinentData.from_game_data(s.gd)
	if not cd.errors.is_empty():
		return ["The continent data has problems:"] + Array(cd.errors).slice(0, 10)
	var lines: Array = []
	var gs: Dictionary = cd.great_sects
	if args.is_empty():
		lines.append(
			(
				"The continent: %d regions, %d great and %d minor sects, %d places, %d routes."
				% [cd.regions.size(), gs.size(), cd.minor_sects.size(), cd.places.size(), cd.routes.size()]
			)
		)
		var keys: Array = gs.keys()
		keys.sort_custom(
			func(x, y):
				return int(gs[x].tier) < int(gs[y].tier) or (int(gs[x].tier) == int(gs[y].tier) and str(x) < str(y))
		)
		for key in keys:
			var g: Dictionary = gs[key]
			var vassals: int = cd.minor_sects.values().filter(func(m): return str(m.lord) == key).size()
			lines.append(
				(
					"  %-14s tier %d  seat %-22s regions %s  vassals %d"
					% [
						str(g.name),
						int(g.tier),
						str(cd.places[int(g.seat)].name),
						", ".join((g.regions as Array).map(func(r): return str(int(r)))),
						vassals
					]
				)
			)
		lines.append("Regions:")
		var ids: Array = cd.regions.keys()
		ids.sort()
		for id in ids:
			var r: Dictionary = cd.regions[id]
			var n: int = cd.places.values().filter(func(p): return int(p.region) == id).size()
			lines.append(
				(
					"  %2d %-18s %-14s %3d places"
					% [id, str(r.name), str(gs.get(str(r.holder), {}).get("name", r.holder)), n]
				)
			)
		lines.append(
			"'continent <region id>' lists a region's places; 'continent place <id>' shows a place and its routes."
		)
		return lines
	if str(args[0]) == "place":
		if args.size() < 2 or not str(args[1]).strip_edges().is_valid_int():
			return ["Usage: continent place <id> (id must be an integer)."]
		var pid: int = int(str(args[1]).strip_edges())
		if not cd.places.has(pid):
			return ["No place %d." % pid]
		var p: Dictionary = cd.places[pid]
		lines.append(
			(
				"%s [%d] %s, %s, region %d %s, held by %s"
				% [
					str(p.name),
					pid,
					str(p.kind),
					str(p.get("biome", "")),
					int(p.region),
					str(cd.regions[int(p.region)].name),
					str((gs.get(str(p.holder), cd.minor_sects.get(str(p.holder), {}))).get("name", "no one"))
				]
			)
		)
		if str(p.get("gloss", "")) != "":
			lines.append("  %s %s" % [str(p.get("name_han", "")), str(p.gloss)])
		var grid := ContinentGrid.from_continent(s.gd)
		if grid.errors.is_empty() and p.has("tile") and (p.tile is Array) and (p.tile as Array).size() >= 2:
			var x: int = int(p.tile[0])
			var y: int = int(p.tile[1])
			var mix: Array = grid.biome_mix(x, y).map(
				func(part): return "%s %d%%" % [grid.biome_name(int(part[0])), int(part[1])]
			)
			lines.append(
				(
					"  tile %d,%d: %s; %d m, %.1f °C, %d mm rain"
					% [x, y, ", ".join(mix), grid.elevation_m(x, y), grid.temperature_c(x, y), grid.rainfall_mm(x, y)]
				)
			)
		elif not grid.errors.is_empty():
			lines.append("  (tile grid unavailable: %s)" % grid.errors[0])
		var travel: Dictionary = s.gd.file("travel_rules")
		var tsp: float = s.sheet().total("travel_speed_pct") if s.player != null else 0.0
		for r in cd.neighbours(pid):
			lines.append(
				(
					"  -> %-4d %-22s %-5s %6.0f km  %.2f seasons"
					% [
						int(r.to),
						str(cd.places[int(r.to)].name),
						str(r.kind),
						float(r.km),
						ContinentData.trip_seasons(r, travel, tsp)
					]
				)
			)
		if cd.neighbours(pid).is_empty():
			lines.append("  no road or sea lane reaches it")
		return lines
	if not str(args[0]).strip_edges().is_valid_int():
		return ["Usage: continent [region id | place <id>] (region id must be an integer)."]
	var rid: int = int(str(args[0]).strip_edges())
	if not cd.regions.has(rid):
		return ["No region %s." % str(args[0])]
	var reg: Dictionary = cd.regions[rid]
	lines.append(
		(
			"%s (%s) %s, held by %s"
			% [
				str(reg.name),
				str(reg.get("name_han", "")),
				str(reg.get("gloss", "")),
				str(gs.get(str(reg.holder), {}).get("name", reg.holder))
			]
		)
	)
	var here: Array = cd.places.values().filter(func(p): return int(p.region) == rid)
	var rank := func(p: Dictionary) -> int:
		var i: int = ContinentData.SETTLED.find(str(p.kind))
		return i if i >= 0 else ContinentData.SETTLED.size()  # wild and sacred places after the settlements
	here.sort_custom(
		func(x, y): return rank.call(x) < rank.call(y) if rank.call(x) != rank.call(y) else int(x.id) < int(y.id)
	)
	for p in here:
		lines.append("  %-4d %-11s %-24s %s" % [int(p.id), str(p.kind), str(p.name), str(p.get("gloss", ""))])
	return lines


## Breakdown of any derived number or stat key.
static func explain(s: GameSession, what: String, io: TerminalIO = null) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var cur_place: Dictionary = s.db.get_record("places", c.location_id)
	var density: float = LandQi.effective_base_density(cur_place)
	match what:
		"rate", "tu_vi", "cultivation":
			return Array(
				(
					CultivationRules
					. rate_per_season(
						c,
						gd,
						s.db,
						sh,
						density,
						false,
						cur_place.get("qi", {}),
						c.location_id,
						LandQi.divine_mult(cur_place)
					)
					. lines()
				)
			)
		"power", "chien_luc":
			if s.ratings_on():
				return power_lines(s) + [""] + Array(CombatPower.compute(c, gd, s.db, sh).lines)
			return Array(CombatPower.compute(c, gd, s.db, sh).lines)
		"life", "lifespan", "tho_nguyen":
			return Array(CultivationRules.lifespan(c, gd, sh).lines())
		"than_thuc":
			return Array(CharacterRules.than_thuc(c, gd, sh).lines())
		"khi_huyet":
			return Array(CharacterRules.khi_huyet_max(c, gd, sh).lines())
		"linh_luc":
			return Array(CharacterRules.linh_luc(c, gd, sh).lines())
		"herb", "herb_growth":
			return Array(CharacterRules.herb_growth(c, gd, sh).lines())
		"plots", "field":
			return Array(CharacterRules.field_plots(c, gd, sh).lines())
		"dan_doc":
			return Array(CharacterRules.dan_doc_decay(c, gd, sh).lines())
		"mission":
			return Array(CharacterRules.mission_income(c, gd, sh).lines())
		"breakthrough", "bt":
			return (
				Array(CultivationRules.breakthrough_chance(c, gd, sh, 0).lines())
				+ ["(shown with a phẩm 0 pill; without one the base is lower)"]
			)
		"backlash":
			return Array(CultivationRules.backlash_chance(c, gd, sh).lines())
		"refine", "luyen_khi":
			return (
				Array(s.refinery.success_chance(c, sh, c.realm_index).lines())
				+ ["(%s; fuel per design: 'refine' lists them)" % gd.artifact_tier(c.realm_index).name]
			)
		"upkeep", "formation":
			return formations(s, io if io != null else TerminalIO.new())
	for def in gd.thien_phu_defs():
		if what == def.id:
			return Array(sh.explain_thien_phu(def.id, c, def.name).lines())
	var src: Array = sh.sources(what)
	if src.is_empty():
		return [
			(
				"No modifiers for '%s'. Try: rate, power, life, than_thuc, khi_huyet, linh_luc, herb, plots, dan_doc, mission, breakthrough, backlash, a thiên phú id, or a stat key (%s)."
				% [what, ", ".join(sh.stat_keys())]
			)
		]
	var lines: Array = ["%s = %.2f" % [what, sh.total(what)]]
	for m in src:
		lines.append("    %+.2f  %s" % [float(m.value), m.source])
	return lines


## Thành tựu: every achievement grouped by the 6 canonical categories, with tags, eligibility
static func achievements(s: GameSession, book: Achievements, io: TerminalIO) -> Array:
	if book == null or book.store == null:
		return [io.paint("Thành tựu", C_BOLD) + " · unavailable"]
	var lines: Array = []
	var notice: String = book.store.take_notice()
	if notice != "":
		lines.append(io.paint("  ! " + notice, C_YELLOW))
	var all: Array = book.all()
	var got: int = (
		all.filter(func(a): return a is Dictionary and book.store.has(str((a as Dictionary).get("id", "")))).size()
	)
	lines.append(io.paint("Thành tựu", C_BOLD) + " · %d / %d earned across lives" % [got, all.size()])
	if s != null and s.player != null:
		if not Achievements.enabled_for(s.player):
			lines.append(io.paint("  This is a Tự Định (casual) life: it earns none.", C_YELLOW))
		if s.cheated:
			lines.append(
				io.paint("  Debug commands / buildgen / --set were used in this life: it earns none.", C_YELLOW)
			)
		if s.death_reloaded:
			(
				lines
				. append(
					(
						io
						. paint(
							"  One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked.",
							C_YELLOW
						)
					)
				)
			)
		if s.playthrough_mode == KarmicRules.MODE_CONTINUE:
			lines.append(
				io.paint("  Continue mode playthrough: [One Life] prestige achievements are unavailable.", C_YELLOW)
			)
		if not s.tribulation_enabled:
			(
				lines
				. append(
					(
						io
						. paint(
							"  Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked.",
							C_YELLOW
						)
					)
				)
			)
	var by_cat: Dictionary = {}
	var cat_order: Array = []
	for raw_c in book.categories():
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary
			var cid: String = str(cd.get("id", ""))
			if cid != "":
				cat_order.append(cd)
				by_cat[cid] = []
	var uncategorized: Array = []
	for raw_a in all:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var cid: String = str(a.get("category", ""))
		if by_cat.has(cid):
			(by_cat[cid] as Array).append(a)
		else:
			uncategorized.append(a)
	if not uncategorized.is_empty():
		cat_order.append({"id": "_other", "name": "Other"})
		by_cat["_other"] = uncategorized
	for raw_c in cat_order:
		var cd: Dictionary = raw_c as Dictionary
		var cid: String = str(cd.get("id", ""))
		var items: Array = Array(by_cat.get(cid, []))
		var cat_got: int = items.filter(func(a): return book.store.has(str((a as Dictionary).get("id", "")))).size()
		lines.append("")
		lines.append(io.paint("  %s (%d / %d)" % [str(cd.get("name", cid)), cat_got, items.size()], C_BOLD))
		for raw_a in items:
			var a: Dictionary = raw_a as Dictionary
			var aid: String = str(a.get("id", ""))
			var tags: PackedStringArray = []
			if bool(a.get("one_life", false)):
				tags.append("[One Life]")
			if bool(a.get("requires_tribulation", false)):
				tags.append("[Tribulation]")
			var tag_str: String = (" " + " ".join(tags)) if not tags.is_empty() else ""
			if book.store.has(aid):
				var info: Dictionary = Dictionary(book.store.earned.get(aid, {}))
				(
					lines
					. append(
						(
							"    %s %-22s %s%s  (%s, năm %d, tuổi %d)"
							% [
								io.paint("★", "1;35"),
								str(a.get("name", aid)),
								str(a.get("desc", "")),
								tag_str,
								str(info.get("life", "?")),
								int(info.get("year", 0)),
								int(info.get("age", 0)),
							]
						)
					)
				)
			else:
				lines.append(
					io.paint("    · %-22s %s%s" % [str(a.get("name", aid)), str(a.get("desc", "")), tag_str], C_DIM)
				)
	return lines


## Linh thú: owned beasts with realm, power share, loyalty and feeding.
static func beasts(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var k: BeastKeeper = s.beasts
	var sh: StatSheet = s.sheet()
	var lines: Array = [
		(
			io.paint("Linh thú", C_BOLD)
			+ (
				" · %d / %d kept (Thần hồn) · Ngự thú level %d · feeding %d LT/year"
				% [c.beasts.size(), k.capacity(c, sh), c.skill_level(str(k.config().skill)), k.feed_cost(c)]
			)
		)
	]
	var owned: Array = k.owned_peek(c)
	if owned.is_empty():
		lines.append(
			io.paint(
				(
					"  None yet. Beat a yêu thú in an event and you may tame it (%.0f%% now)."
					% (k.tame_chance(c, sh, "").total * 100.0)
				),
				C_DIM
			)
		)
	var share: float = float(k.config().get("power_share", k.config().get("beast_base_share", 0.35)))
	for b in owned:
		var loy_max: float = maxf(float(k.config().loyalty.max), 1.0)
		var loy: float = float(b.get("loyalty", 0)) / loy_max
		var col: String = C_GREEN if loy >= 0.6 else (C_YELLOW if loy >= 0.3 else C_RED)
		var bp: String = (
			str(s.power_of_person(str(b.id)).text)
			if s.ratings_on()
			else "chiến lực %6.0f (+%.0f to yours)" % [float(b.get("power", 0.0)), float(b.get("power", 0.0)) * share]
		)
		lines.append(
			(
				"  %-6s %-18s %-22s %s  loyalty %s %d"
				% [
					b.id,
					b.name,
					s.gd.realm_label(int(b.realm_index), int(b.stage)),
					bp,
					bar(io, loy, 10, col, true),
					int(b.get("loyalty", 0))
				]
			)
		)
	lines.append(
		io.paint(
			" Beasts grow every season, fight beside you, and leave if left hungry. 'release <id>' lets one go.", C_DIM
		)
	)
	return lines


## Trận pháp at the động phủ: levels, effects, next cost, upkeep.
static func formations(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var f: Formations = s.formations
	var skill_id: String = str(f.config().skill)
	var cut: float = clampf(c.linh_can.purity("tho") * float(f.config().tho_upkeep_cut_per_purity), 0.0, 0.9)
	var lines: Array = [
		(
			io.paint("Trận pháp at %s" % s.db.get_record("places", c.home_id).get("name", "?"), C_BOLD)
			+ (
				" · Trận pháp level %d · upkeep %d LT/year (Thổ cuts %d%%)"
				% [c.skill_level(skill_id), f.upkeep(c), int(cut * 100.0)]
			)
		)
	]
	for d in f.config().formations:
		var lv: int = f.level(c, d.id)
		var cost: Dictionary = f.build_cost(d.id, lv + 1)
		var now: String = (
			s.gd.format_mod(str(d.stat), float(d.per_level) * float(lv)) if lv > 0 else io.paint("not built", C_DIM)
		)
		var where: String = " (at home)" if str(d.applies) == "home" else ""
		var max_lv: float = maxf(float(d.max_level), 1.0)
		var next: String = (
			"max"
			if lv >= int(d.max_level)
			else "next %d LT + %d material(s) ≥ rarity %d" % [int(cost.lt), int(cost.materials), int(cost.rarity)]
		)
		lines.append(
			(
				"  %-15s %s %d/%d  %s%s · %s"
				% [d.name, bar(io, float(lv) / max_lv, 5, C_MAGENTA, true), lv, int(d.max_level), now, where, next]
			)
		)
		lines.append(io.paint("                  " + str(d.desc), C_DIM))
	lines.append(
		io.paint(
			" 'formation build <id>' at home, one season. Unpaid upkeep lowers a formation one level a year.", C_DIM
		)
	)
	return lines


## Inventory grouped by kind.
static func inventory(s: GameSession) -> Array:
	var lines: Array = ["Linh thạch: %d" % s.player.linh_thach]
	var groups: Dictionary = {}
	for it in s.db.items_of(s.player.id):
		if it.kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		if not groups.has(it.kind):
			groups[it.kind] = []
		groups[it.kind].append(it)
	var titles := {
		"treasure": "Bảo vật",
		"cong_phap": "Công pháp",
		"artifact": "Pháp bảo",
		"pill": "Đan dược",
		"talisman": "Phù lục (used automatically)",
		"herb": "Linh thảo (harvested)",
		"material": "Tài liệu"
	}
	for k in ["treasure", "cong_phap", "artifact", "pill", "talisman", "herb", "material"]:
		if not groups.has(k):
			continue
		lines.append(titles[k] + ":")
		for it in groups[k]:
			var mark: String = ""
			if s.player.techniques.has(str(it.get("tech_id", ""))):
				mark = " [known]"
			elif s.player.equipped.has(it.id):
				mark = " [equipped]"
			lines.append("  %-6s %s%s" % [it.id, s.items.describe(it), mark])
	return lines


## "Luyện Khí Trung kỳ L5 (tầng 5)": realm, stage, level and the Qi Refining layer.
static func level_text(gd: GameData, c: Character) -> String:
	var layer: int = Ladder.layer_of_level(gd, c.level)
	return "%s L%d%s" % [gd.realm_label(c.realm_index, c.stage), c.level, " (tầng %d)" % layer if layer > 0 else ""]


## The bottleneck panel, shown at great perfection (canh-gioi.md UI Requirements).
static func bottleneck(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	if not CultivationRules.at_great_perfection(c, gd):
		return []
	var sh: StatSheet = s.sheet()
	var bar_cost: float = Ladder.bar_cost(gd, c.realm_index)
	var odds: Dictionary = Advisor.breakthrough_odds(s)
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, gd, s.local_density(sh))
	var lines: Array = [
		(
			io.paint(" BOTTLENECK", "1;33")
			+ "  bar %.0f / %.0f%s" % [c.tu_vi, bar_cost, " (full)" if CultivationRules.at_bottleneck(c, gd) else ""]
		)
	]
	if str(cond.text) != "":
		lines.append("   condition %s: %s" % ["met" if bool(cond.met) else "NOT MET", cond.text])
	lines.append(
		(
			"   pill: %s"
			% (
				("%s, quality %d" % [odds.pill.name, int(odds.pill.quality)])
				if not odds.pill.is_empty()
				else "none held"
			)
		)
	)
	var talisman: String = (
		"used this breakthrough" if c.talisman_used else ("available" if s.talisman_available() else "none held")
	)
	lines.append("   talisman: %s" % talisman)
	lines.append(
		(
			"   attempts this step: %d pill (next insight +%.2f), %d/%d bare"
			% [
				c.attempt_log.size(),
				CultivationRules.failure_insight(gd, c.failed_pills) * CultivationRules.gate_factor(c, gd),
				c.bare_attempts,
				int(gd.ladder().bare_attempt_cap)
			]
		)
	)
	lines.append("   qi deviation if this fails: %.0f%%" % CultivationRules.backlash_chance(c, gd, sh).total)
	lines.append(
		(
			"   this attempt: %.1f%% (%s)"
			% [float(odds.chance) * 100.0, "pill" if not odds.pill.is_empty() and bool(cond.met) else "bare"]
		)
	)
	if TribulationRules.should_trigger(gd, c.realm_index, s.tribulation_enabled):
		var tk_step: Dictionary = TribulationRules.step_for(gd, c.realm_index)
		var wcnt: int = int(tk_step.get("wave_count", TribulationRules.config(gd).get("wave_count", 3)))
		lines.append(io.paint("   tribulation: ACTIVE — %d waves (losing any wave is death)" % wcnt, "1;31"))
	return lines


## Known techniques with layers, mastery and slots. Row numbers feed the 'slot' command.
static func techniques(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var lines: Array = [rule(io, "Techniques [công pháp]", "─")]
	var row: int = 1
	for key in c.techniques.keys():
		var e: Dictionary = c.techniques[key]
		var slot: String = ""
		if key == c.main_tech:
			slot = "[main]"
		elif key == c.second_tech:
			slot = "[second]"
		elif c.aux_tech.has(key):
			slot = "[aux%d]" % (c.aux_tech.find(key) + 1)
		var next: int = int(e.layer) + 1
		var prog: String = "great completion"
		if next <= int(e.def.layers):
			prog = (
				"mastery %.1f/%.1f%s"
				% [
					float(e.mastery),
					CongPhap.layer_cost(gd, e.def, next, c.realm_index),
					" (gated: needs a higher realm)" if CongPhap.gated(c, next) else ""
				]
			)
		var usable: String = "" if CongPhap.usable(c, e.def) else " UNUSABLE"
		lines.append(
			(
				"  %2d %-24s %-6s layer %d/%d  %s %s%s"
				% [row, e.def.name, e.def.tech_kind, int(e.layer), int(e.def.layers), prog, slot, usable]
			)
		)
		row += 1
	var f: Dictionary = CongPhap.speed_factor(c, gd)
	var ngo: float = s.sheet().effective("ngo_tinh", c)
	lines.append(
		(
			"  Speed factor x%.2f: %s · technique power %.2f (Ngộ tính %d)"
			% [f.mult, f.label, CongPhap.tech_power(c, gd, ngo), int(ngo)]
		)
	)
	return lines


## The herb field with ages and ripeness for each recipe ingredient.
static func field(s: GameSession) -> Array:
	var sh: StatSheet = s.sheet()
	var c: Character = s.player
	var planted: Dictionary = s.field.planted(c)
	var n: int = s.field.plot_count(c, sh)
	var lines: Array = [
		(
			"Linh điền at %s: %d plots, growth x%.2f per season-year ('explain herb')"
			% [s.db.get_record("places", c.home_id).get("name", "?"), n, CharacterRules.herb_growth(c, s.gd, sh).total]
		)
	]
	for i in n:
		if not planted.has(i):
			lines.append("  [%d] empty" % i)
			continue
		var h: Dictionary = planted[i]
		var uses: PackedStringArray = []
		for r in s.gd.recipes():
			for ing in r.ingredients:
				if not Alchemy.is_herb_entry(ing):
					if ItemFactory.herb_elements(s.gd.herb(str(h.template))).has(str(ing.element)):
						uses.append("%s (%s)" % [r.name, Alchemy.entry_label(s.gd, ing)])
					continue
				if ing.herb == h.template:
					var left: float = s.field.years_until(c, sh, h, float(ing.min_age))
					uses.append("%s %s" % [r.name, "READY" if left <= 0.0 else "in %.1f y" % left])
		lines.append("  [%d] %-6s %s | %s" % [i, h.id, s.items.describe(h), ", ".join(uses)])
	lines.append(
		(
			"Seeds for sale anywhere: "
			+ ", ".join(
				s.field.seed_catalog(s.player.realm_index).map(
					func(h): return "%s (%s, %d LT)" % [h.id, h.name, int(h.seed_price)]
				)
			)
		)
	)
	return lines


## Recipes with ingredient availability and success chance.
static func recipes(s: GameSession) -> Array:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var lines: Array = ["Đan Đạo level %d. 'craft <recipe id>' takes one season." % c.skill_level(Alchemy.SKILL)]
	for r in s.gd.recipes():
		var plan: Dictionary = s.alchemy.find_ingredients(c, r)
		var ing: PackedStringArray = []
		for i in r.ingredients:
			ing.append(Alchemy.entry_label(s.gd, i))
		lines.append(
			(
				"  %-17s %-18s lvl %d  %3.0f%%  %s  %s"
				% [
					r.id,
					r.name,
					int(r.min_level),
					s.alchemy.success_chance(c, sh, r).total,
					"HAVE" if plan.ok else "need " + ", ".join(plan.missing),
					"| " + str(r.desc)
				]
			)
		)
		lines.append("      ingredients: " + ", ".join(ing))
	return lines


## Current place: description, people, roads, market hint.
static func here(s: GameSession) -> Array:
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	var region: Dictionary = s.db.get_record("regions", place.region_id)
	var lines: Array = [
		(
			"%s (%s) — %s, %s. Linh khí %.2f, danger %d%s%s"
			% [
				place.name,
				place.id,
				s.gd.place_type(place.type).suffix,
				region.get("name", ""),
				LandQi.effective_base_density(place),
				int(place.danger),
				", market" if place.market else "",
				", bounties" if place.bounties else ""
			]
		)
	]
	if place.sect_id != "":
		lines.append("  Headquarters of %s" % s.db.get_record("sects", place.sect_id).name)
	if s.player.home_id == place.id:
		lines.append("  Your động phủ is here.")
	lines.append_array(stat_block(s, place))
	var people: Array = s.db.find(
		"people", func(p): return p.alive and not p.get("is_player", false) and str(p.location_id) == place.id
	)
	lines.append("People here (%d):" % people.size())
	for p in people.slice(0, 15):
		lines.append("  " + person_line(s, p))
	if people.size() > 15:
		lines.append("  ... 'db people %s' lists all" % place.id)
	lines.append("Roads:")
	for l in place.links:
		var to: Dictionary = s.db.get_record("places", l.to)
		lines.append(
			(
				"  -> %-5s %s (%.2f season%s%s)"
				% [
					l.to,
					to.name,
					float(l.seasons),
					"s" if float(l.seasons) != 1.0 else "",
					(", " + str(l.kind)) if l.has("kind") else ""
				]
			)
		)
	return lines


## Travel & Map rule 7: a place's stat block (its tile part and qi, climate, layer 3, the land match for the player,
static func stat_block(s: GameSession, place: Dictionary) -> Array:
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return []
	var out: Array = []
	var shares: PackedStringArray = []
	for e in ["moc", "hoa", "tho", "kim", "thuy"]:
		shares.append("%s %d" % [s.gd.element_name(e), int(round(float(qi.shares.get(e, 0.0))))])
	var var_text: PackedStringArray = []
	for v in qi.get("variants", {}):
		var_text.append("%s %.1f" % [v, float(qi.variants[v])])
	var tile: Array = place.get("tile", [0, 0])
	out.append(
		(
			"  Land: %s (tile %d,%d), land density %.2f, shares %s%s"
			% [
				str(qi.get("part_biome", "")).replace("_", " "),
				int(tile[0]),
				int(tile[1]),
				LandQi.effective_base_density(place, true),
				", ".join(shares),
				(", variants " + ", ".join(var_text)) if not var_text.is_empty() else ""
			]
		)
	)
	if place.has("temp_c"):
		out.append("  Climate: %.1f C, %d mm a year" % [float(place.temp_c), int(place.rain_mm)])
	for item in LandQi.active_layer3(qi):
		out.append(
			(
				"  Layer 3: %s, density +%.2f%s"
				% [item.name, float(item.dD), (", pushes " + str(item.push)) if not item.push.is_empty() else ""]
			)
		)
	var sh: StatSheet = s.sheet()
	var place_eff_d: float = LandQi.effective_base_density(place)
	var st: Dictionary = LandQi.stacked_density(
		s.gd,
		s.player,
		qi,
		place_eff_d,
		sh.total("density_bonus"),
		sh.total("home_array_density"),
		sh.total("formation_power_pct"),
		s.db,
		str(place.get("id", "")),
		LandQi.divine_mult(place)
	)
	out.append(
		(
			"  Density for you: %.2f (place %.2f%s); land match for you: x%.3f"
			% [
				float(st.total),
				place_eff_d,
				(", " + ", ".join(PackedStringArray(st.lines))) if not st.lines.is_empty() else "",
				LandQi.land_match(s.player, s.gd, qi).total
			]
		)
	)
	var site: Dictionary = place.get("site", {})
	if not site.is_empty():
		out.append(
			(
				"  Site: %s (%s), reserve %d%%, last season %d units"
				% [
					str(site.resource),
					str(site.grade),
					int(round(100.0 * float(site.reserve) / maxf(1.0, float(site.reserve_max)))),
					int(site.get("last_output", 0))
				]
			)
		)
	return out


## World map as a list of regions and their places with roads.
static func map(s: GameSession) -> Array:
	var lines: Array = []
	var unknown: int = 0
	for r in s.db.all("regions"):
		lines.append("%s (%s)" % [r.name, r.id])
		for pid in r.places:
			var p: Dictionary = s.db.get_record("places", pid)
			if s.knowledge != null and not s.knowledge.knows_place(str(pid)):
				if not bool(p.get("hidden", false)):
					unknown += 1
				continue
			var roads: PackedStringArray = []
			for l in p.links:
				roads.append("%s(%.2f)" % [l.to, float(l.seasons)])
			var marks: String = ""
			if pid == s.player.location_id:
				marks += " <YOU>"
			if pid == s.player.home_id:
				marks += " <HOME>"
			lines.append(
				(
					"  %-5s %-24s lk %.2f dg %d%s%s  roads: %s%s"
					% [
						pid,
						p.name,
						LandQi.effective_base_density(p),
						int(p.danger),
						" M" if p.market else "",
						" S" if p.sect_id != "" else "",
						", ".join(roads),
						marks
					]
				)
			)
	if unknown > 0:
		lines.append("(%d more places you have not seen or heard of; travel and talk reveal them.)" % unknown)
	(
		lines
		. append(
			"M = market, S = sect headquarters, lk = linh khí density, dg = danger, roads in seasons (Formula D). 'go <place id or name>' travels by the quickest way to any place you know."
		)
	)
	return lines


## One-line person summary.
static func person_line(s: GameSession, p: Dictionary) -> String:
	var sect: Dictionary = s.db.get_record("sects", str(p.get("sect_id", "")))
	var tags: PackedStringArray = []
	if p.get("is_beast", false):
		tags.append("yêu thú")
	else:
		tags.append(s.gd.archetype(str(p.archetype)).get("name", p.archetype))
	if not sect.is_empty():
		tags.append(sect.name)
	if not p.alive:
		tags.append("đã mất (%s)" % p.get("death_cause", ""))
	return (
		"%-6s %-20s %-22s %s | %s | attitude %d"
		% [
			p.id,
			p.name,
			s.gd.realm_label(int(p.realm_index), int(p.stage)),
			", ".join(tags),
			str(s.power_of_person(str(p.id)).text),
			int(p.get("attitude", 0))
		]
	)


## Full record of any entity id, with its history.
static func show(s: GameSession, id: String) -> Array:
	if id == "w_meta":  # World Generation Core Rule 10: the ledger of rolled hidden spots is never shown
		var meta: Dictionary = s.db.get_record("world", "w_meta")
		return [
			(
				"The built world: builder %s, data %s, map %s, seed %s; the ledger of %d rolled hidden spots and reserves is never shown."
				% [
					meta.get("builder", "?"),
					meta.get("data_version", "?"),
					meta.get("map_version", "?"),
					meta.get("seed", "?"),
					Dictionary(meta.get("ledger", {})).size()
				]
			)
		]
	var rec: Dictionary = s.db.lookup(id)
	if rec.is_empty():
		return ["No record %s." % id]
	var t: String = s.db.table_of(id)
	var lines: Array = []
	match t:
		"people":
			lines.append(person_line(s, rec))
			var c := Character.from_dict(rec)
			lines.append("  age %d, linh căn %s" % [int(c.age), c.linh_can.describe(s.gd)])
			var tp: PackedStringArray = []
			for k in c.thien_phu.keys():
				tp.append("%s %d" % [k, int(c.thien_phu[k])])
			lines.append("  thiên phú " + ", ".join(tp))
			lines.append("  traits: %s" % ", ".join(NpcTraits.held(rec).map(func(x): return _trait_name(s, str(x)))))
			if not rec.get("is_player", false) and not rec.get("is_beast", false):
				var step: Breakdown = ProgressionEdges.npc_step_chance(rec, s.gd, s.db)
				var why: PackedStringArray = []
				for st in step.steps:
					if str(st.op) == "+":
						why.append(str(st.label))
				lines.append(
					(
						"  breakthrough odds %.0f%% (%s)"
						% [step.total * 100.0, ", ".join(why) if not why.is_empty() else "no edge"]
					)
				)
			if c.master_id != "":
				lines.append("  master: %s" % s.db.peek_record("people", c.master_id).get("name", c.master_id))
			for it in s.db.items_of(id):
				lines.append(
					"  owns %-6s %s%s" % [it.id, s.items.describe(it), " [equipped]" if c.equipped.has(it.id) else ""]
				)
			lines.append("  created by: %s" % rec.get("created_by", "?"))
		"items":
			lines.append("%s %s" % [id, s.items.describe(rec)])
			var owner: Dictionary = s.db.lookup(str(rec.get("owner_id", "")))
			lines.append(
				(
					"  owner: %s %s%s"
					% [rec.get("owner_id", ""), owner.get("name", ""), " (lost here)" if rec.get("lost", false) else ""]
				)
			)
		"sects":
			lines.append(
				(
					"%s %s — %s, specialty %s, %s"
					% [id, rec.name, rec.alignment_name, s.gd.archetype(rec.specialty).get("name", ""), rec.status]
				)
			)
			lines.append(
				(
					"  headquarters %s, founded năm %d"
					% [s.db.get_record("places", rec.hq_place_id).get("name", ""), int(rec.founded_year)]
				)
			)
			var members: Array = (
				rec
				. members
				. map(func(m): return s.db.peek_record("people", m))
				. filter(func(m): return not m.is_empty() and m.alive)
			)
			lines.append("  living members: %d" % members.size())
			for m in members.slice(0, 12):
				lines.append("    %s [%s]" % [person_line(s, m), m.get("sect_rank", "")])
		"places":
			lines.append(
				"%s %s (%s) density %.2f danger %d"
				% [id, rec.name, rec.type, LandQi.effective_base_density(rec), int(rec.danger)]
			)
		"events":
			lines.append("năm %d: %s" % [int(rec.year), rec.text])
			if rec.data.has("narration"):
				lines.append("  " + str(rec.data.narration))
			for e in rec.data.get("effects", []):
				lines.append("    " + str(e))
			return lines
		_:
			lines.append(JSON.stringify(rec, "  "))
	var hist: Array = s.db.events_of(id)
	if not hist.is_empty():
		lines.append("  history (%d):" % hist.size())
		for e in hist.slice(-12):
			lines.append("    năm %d: %s" % [int(e.year), e.text])
	return lines


## Lines describing a pending event with each choice's odds.
static func event(s: GameSession, io: TerminalIO = null) -> Array:
	if io == null:
		io = TerminalIO.new()
	if not s.has_pending_event():
		return ["No event is waiting."]
	var ev: Dictionary = s.pending_event
	var src: String = str(s.pending_meta.get("source", ""))
	var lines: Array = [""]
	lines.append(
		(
			io.paint("╔══ ", C_YELLOW)
			+ io.paint(str(ev.title), "1;33")
			+ io.paint(
				" " + "═".repeat(maxi(WIDTH - 6 - str(ev.title).length() - src.length() - 4, 3)) + " [" + src + "]",
				C_YELLOW
			)
		)
	)
	for l in wrap_text(str(ev.text), WIDTH - 4):
		lines.append(io.paint("║ ", C_YELLOW) + l)
	lines.append(io.paint("║", C_YELLOW))
	for i in ev.choices.size():
		var ch: Dictionary = ev.choices[i]
		var o: Dictionary = Advisor.choice_odds(s, i)
		var cost: PackedStringArray = []
		for fx in ch.always:
			if fx.type == "linh_thach":
				cost.append("%+d LT" % int(fx.amount))
		var label: String = "%d) %s" % [i + 1, ch.label]
		var detail: String
		if float(o.chance) >= 0.0:
			var pct: float = float(o.chance)
			var col: String = C_GREEN if pct >= 0.65 else (C_YELLOW if pct >= 0.4 else C_RED)
			detail = "%s %s %s" % [bar(io, pct, 10, col), io.paint("%3.0f%%" % (pct * 100.0), col), o.text]
		else:
			detail = io.paint("certain", C_DIM)
		if not cost.is_empty():
			detail += "  cost " + ", ".join(cost)
		if not bool(o.ok):
			lines.append(io.paint("║  ", C_YELLOW) + io.paint(label + "  — " + str(o.reason), C_DIM))
			continue
		lines.append(io.paint("║  ", C_YELLOW) + io.paint(label, C_BOLD))
		lines.append(io.paint("║       ", C_YELLOW) + detail)
		if s.player.has_capability(18):
			lines.append(
				io.paint("║       ", C_YELLOW) + io.paint("on success: %s" % str(ch.success.get("text", "")), C_DIM)
			)
			lines.append(
				(
					io.paint("║       ", C_YELLOW)
					+ io.paint("on failure: %s" % str(ch.get("failure", {}).get("text", "")), C_DIM)
				)
			)
	var warnings: Array = s.pending_meta.get("warnings", [])
	if not warnings.is_empty():
		for w in wrap_text("engine adjustments: " + "; ".join(warnings), WIDTH - 4):
			lines.append(io.paint("║ ", C_YELLOW) + io.paint(w, C_DIM))
	if str(s.pending_meta.get("llm_error", "")) != "":
		lines.append(io.paint("║ ", C_YELLOW) + io.paint(str(s.pending_meta.llm_error), C_DIM))
	lines.append(io.paint("╚═ ", C_YELLOW) + "type 1-%d to choose" % ev.choices.size())
	return lines


## Đạo Đồ summary: start, points, the next point sources, capabilities, and the frontier with each node's value
static func tree_summary(s: GameSession, io: TerminalIO) -> Array:
	var c: Character = s.player
	var t: DaoDoTree = s.tree
	var sid: int = t.start_of_character(c)
	var caps: String = (
		", ".join(c.capabilities.map(func(id): return str(s.gd.capability(int(id)).get("name", id))))
		if not c.capabilities.is_empty()
		else "none"
	)
	var lines: Array = [
		(
			"Đạo Đồ (%d đạo văn on the map). Start: %s (#%d). Capabilities: %s."
			% [t.size(), str(t.node(sid).get("name", "none")), sid, caps]
		)
	]
	var spent: int = maxi(0, c.tree_nodes.size() - 1)
	lines.append(
		(
			"%d open (%d points spent), %d unspent points. %s"
			% [c.tree_nodes.size(), spent, c.tree_points, next_points_line(s.gd, c)]
		)
	)
	var gate: bool = t.gate_open(c.linh_can, s.gd)
	lines.append(
		(
			"Chaos land: %s."
			% (
				"open to your root"
				if gate
				else (
					"closed (needs Primordial Chaos or all five base elements above %s)"
					% LinhCan.fmt(float(s.gd.tree_config().chaos_gate_purity))
				)
			)
		)
	)
	lines.append(
		"Commands: tree map | tree node <id> | tree alloc <id> | tree go <id> | tree targets | tree start <element>"
	)
	lines.append("Openable now:")
	for nid in t.frontier(c, s.gd):
		var nd: Dictionary = t.node(nid)
		var ok: Dictionary = t.can_allocate(c, nid, s.gd)
		lines.append(
			(
				"  #%-4d %-28s %-8s %s%s"
				% [
					nid,
					nd.name,
					nd.kind,
					t.describe_mods(nid, c.linh_can, s.gd),
					"" if ok.ok or c.tree_points <= 0 else "  (" + ok.reason + ")"
				]
			)
		)
	return lines


## The next point sources from the character's level (AC-KMD-56): the next level, the next small breakthrough and the
static func next_points_line(gd: GameData, c: Character) -> String:
	var parts: PackedStringArray = []
	var top: int = Ladder.clamp_level(gd, 1 << 20)
	var nxt: int = c.level_peak + 1
	if nxt > top:
		return ""
	parts.append("level %d +1" % nxt)
	var lv: int = nxt
	while lv <= top and parts.size() < 3:
		var extra: int = Ladder.points_total(gd, lv) - Ladder.points_total(gd, lv - 1)
		var r: int = Ladder.realm_of_level(gd, lv)
		if r != Ladder.realm_of_level(gd, lv - 1):
			parts.append("%s breakthrough +%d" % [gd.realm(r).get("name", "?"), extra])
		elif extra > 1:
			parts.append("%s +%d" % [gd.realm_label(r, Ladder.stage_of_level(gd, lv)), extra - 1])
		lv += 1
	return "Next: " + ", ".join(parts)


## Every notable and keystone the character can reach, with the cost in points to open its route.
static func tree_targets(s: GameSession) -> Array:
	var c: Character = s.player
	var t: DaoDoTree = s.tree
	var dist: Dictionary = t.distances(c, s.gd)
	var rows: Array = []
	for nd in t.nodes.values():
		if not (str(nd.kind) in ["notable", "keystone"]) or c.tree_nodes.has(nd.id) or not dist.has(int(nd.id)):
			continue
		var cost: int = int(dist[int(nd.id)])
		rows.append(
			{
				"cost": cost,
				"id": int(nd.id),
				"line":
				(
					"  #%-4d cost %3d  %-30s %-8s %s"
					% [nd.id, cost, nd.name, nd.kind, t.describe_mods(nd.id, c.linh_can, s.gd)]
				)
			}
		)
	rows.sort_custom(func(a, b): return a.id < b.id if a.cost == b.cost else a.cost < b.cost)
	return (
		["Notables and keystones by distance ('tree go <id>' opens the whole path):"]
		+ rows.slice(0, 60).map(func(r): return r.line)
	)


## One node in detail.
static func tree_node(s: GameSession, nid: int) -> Array:
	var t: DaoDoTree = s.tree
	var nd: Dictionary = t.node(nid)
	if nd.is_empty():
		return ["No đạo văn #%d." % nid]
	var c: Character = s.player
	var path: Array = t.path_to(c, s.gd, nid)
	var where: String = str(nd.get("area", "exact"))
	return (
		[
			(
				"#%d %s — %s, area %s%s%s"
				% [
					nid,
					nd.name,
					nd.kind,
					where,
					", Chaos land (gated)" if bool(nd.gated) else "",
					" [OPEN]" if c.tree_nodes.has(nid) else ""
				]
			),
			"  bonus: %s" % t.describe_mods(nid, c.linh_can, s.gd),
			"  links: %s" % ", ".join(nd.links.map(func(x): return "#%d" % int(x))),
			(
				""
				if c.tree_nodes.has(nid)
				else (
					(
						"  path from your open đạo văn: %s (%d points)"
						% [", ".join(path.map(func(x): return "#%d" % int(x))), path.size()]
					)
					if not path.is_empty()
					else (
						"  no route: %s"
						% (
							"behind the Chaos gate"
							if bool(nd.gated) and not t.gate_open(c.linh_can, s.gd)
							else (
								"a capability notable on it needs %s"
								% s.gd.realm(int(s.gd.tree_config().cap_realm_min)).get("name", "?")
							)
						)
					)
				)
			),
		]
		. filter(func(l): return l != "")
	)


## ASCII map of the drawn tree from its positions, centred on the character's start (or the whole map with
static func tree_map(s: GameSession, io: TerminalIO, whole: bool = false) -> Array:
	var t: DaoDoTree = s.tree
	var c: Character = s.player
	var w: int = 79
	var h: int = 41
	var grid: Array = []
	var colors: Array = []
	for y in h:
		var row: Array = []
		var crow: Array = []
		for x in w:
			row.append(" ")
			crow.append("")
		grid.append(row)
		colors.append(crow)
	var sid: int = t.start_of_character(c)
	var cx: float = 0.0 if whole or sid < 0 else float(t.node(sid).x)
	var cy: float = 0.0 if whole or sid < 0 else float(t.node(sid).y)
	var span: float = 120.0 if whole else 30.0
	var frontier: Array = t.frontier(c, s.gd)
	var gate: bool = t.gate_open(c.linh_can, s.gd)
	var rank := {" ": 0, ".": 1, "-": 1, "~": 1, "o": 2, "N": 3, "K": 4, "S": 5, "+": 6, "#": 7, "@": 8}
	for nd in t.nodes.values():
		var x: int = int(roundf(float(w) / 2.0 + (float(nd.x) - cx) / span * float(w) / 2.0))
		var y: int = int(roundf(float(h) / 2.0 - (float(nd.y) - cy) / span * float(h) / 2.0))
		if x < 0 or x >= w or y < 0 or y >= h:
			continue
		var ch: String = "."
		match str(nd.kind):
			"start":
				ch = "S"
			"road":
				ch = "-"
			"notable":
				ch = "N"
			"keystone":
				ch = "K"
		if bool(nd.gated) and not gate and ch == ".":
			ch = "~"
		if int(nd.id) == sid:
			ch = "@"
		elif c.tree_nodes.has(nd.id):
			ch = "#"
		elif frontier.has(nd.id):
			ch = "+"
		if rank.get(ch, 0) >= rank.get(grid[y][x], 0):
			grid[y][x] = ch
			var ids: Array = Array(nd.get("area_ids", []))
			colors[y][x] = str(s.gd.element(str(ids[0])).get("ansi", "")) if not ids.is_empty() else ""
	var lines: Array = []
	for y in h:
		var line := ""
		for x in w:
			line += io.paint(grid[y][x], colors[y][x]) if grid[y][x] != " " else " "
		lines.append(line.trim_suffix(" ") if not io.color else line)
	lines.append(
		"@ your start  # open  + openable  S start  N notable  K keystone  - road  . đạo văn  ~ Chaos land (closed)"
	)
	lines.append("%s; 'tree map all' shows the whole map." % ("The whole map" if whole else "Around your start"))
	return lines


## Element-coloured text.
static func elem(io: TerminalIO, gd: GameData, element_id: String, text: String) -> String:
	return io.paint(text, str(gd.element(element_id).get("ansi", "")))


static func _trait_name(s: GameSession, trait_id: String) -> String:
	if s != null and s.gd != null and s.gd.registry.has_file(NpcTraits.FILE):
		var td: Dictionary = NpcTraits.catalogue(s.gd).get("by_id", {}).get(trait_id, {})
		if not td.is_empty():
			var nm: String = str(td.get("name_vi", ""))
			return nm if nm != "" else str(td.get("name", trait_id))
	return trait_id


## The last event fight's timeline (ADR-0001 step 4): the result, then its last [param n] log rows as
static func fight_log(s: GameSession, io: TerminalIO, n: int) -> Array:
	var r: FightResult = s.resolver.last_fight
	if r == null:
		return [
			io.paint(
				"No event fight yet (set combat_rules.json fight_engine.enabled to true to run real fights).", C_DIM
			)
		]
	var names: Array = s.resolver.last_fight_names
	var name_a: String = str(names[0]) if names.size() > 0 else "A"
	var name_b: String = str(names[1]) if names.size() > 1 else "B"
	var lines: Array = [
		(
			io.paint("Fight: %s (A) vs %s (B)" % [name_a, name_b], C_BOLD)
			+ " · %.1f s · %s · %d rows" % [r.seconds, r.win_code(), r.log_rows.size()]
		)
	]
	var start: int = maxi(0, r.log_rows.size() - maxi(1, n))
	for i in range(start, r.log_rows.size()):
		var row: Array = r.log_rows[i].to_array()
		var parts: PackedStringArray = []
		for j in range(3, row.size()):
			parts.append("%.1f" % row[j] if (row[j] is float) else str(row[j]))
		lines.append("%7.2f  %s  %-7s %s" % [float(row[1]) / 1000.0, str(row[2]), str(row[0]), " ".join(parts)])
	return lines


## Human-readable deciding layer name for a tribulation wave summary.
static func tribulation_deciding_layer(layer: int) -> String:
	match layer:
		0:
			return "Body (Physical)"
		1:
			return "Qi (Elemental)"
		2:
			return "Soul"
		3:
			return "Fatigue"
		-1:
			return "None / Draw"
	return "Layer %d" % layer


static func _tk_pct(share: float) -> String:
	var pct: float = clampf(share, 0.0, 1.0) * 100.0
	if absf(pct - roundf(pct)) < 0.05:
		return "%d%%" % int(roundf(pct))
	return "%.1f%%" % pct


static func _tk_mod_line(m: Dictionary) -> String:
	var stat: String = str(m.get("stat", ""))
	var val: float = float(m.get("value", 0.0))
	var num_s: String = ("%+d" % int(roundf(val))) if absf(val - roundf(val)) < 0.01 else ("%+.1f" % val)
	var suffix: String = "%" if stat.ends_with("_pct") else ""
	return "%s%s %s" % [num_s, suffix, stat]


## Formats the Heavenly Tribulation attempt confirmation screen from a read-only preview snapshot
static func tribulation_preview(preview: Dictionary, io: TerminalIO = null, odds: Dictionary = {}) -> Array:
	if io == null:
		io = TerminalIO.new()
	if preview.is_empty():
		return ["No Heavenly Tribulation preview available."]
	var lines: Array = []
	var wave_count: int = int(preview.get("wave_count", 3))
	var step_name: String = str(preview.get("step_name", ""))
	var hdr_title: String = (
		"%s — CONFIRMATION" % step_name.to_upper()
		if step_name != ""
		else "HEAVENLY TRIBULATION (THIÊN KIẾP) — CONFIRMATION"
	)
	lines.append(rule(io, hdr_title, "━"))
	lines.append(
		io.paint(
			" WARNING: Clearing all %d waves enters the next realm; losing any wave is DEATH." % wave_count, "1;31"
		)
	)
	if not odds.is_empty():
		var ch: float = float(odds.get("chance", 0.0))
		var pct: float = clampf(ch, 0.0, 1.0) * 100.0
		var pill_d: Dictionary = odds.get("pill", {}) if odds.get("pill") is Dictionary else {}
		var pill_txt: String = (
			("%s (quality %d)" % [str(pill_d.get("name", "")), int(pill_d.get("quality", 0))])
			if not pill_d.is_empty()
			else str(odds.get("pill_name", "none (bare)"))
		)
		lines.append(" Breakthrough roll: %.1f%% · Pill: %s" % [pct, pill_txt])
		if odds.has("backlash"):
			lines.append(" Qi deviation if roll fails: %.0f%%" % float(odds.get("backlash", 0.0)))
	elif preview.has("chance"):
		var ch2: float = float(preview.get("chance", 0.0))
		var pct2: float = clampf(ch2, 0.0, 1.0) * 100.0
		lines.append(" Breakthrough roll: %.1f%%" % pct2)
	lines.append(" Waves: %d (Foreseen · no healing between waves · health carries exactly)" % wave_count)
	if bool(preview.get("has_escape_art", false)):
		var warn: String = str(
			preview.get(
				"escape_warning", "Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation."
			)
		)
		lines.append(io.paint(" WARNING (Escape Art): %s" % warn, "1;33"))
	var setup: Dictionary = preview.get("setup", {}) if preview.get("setup") is Dictionary else {}
	if not setup.is_empty():
		lines.append(io.paint(" YOUR SETUP (locked on confirm):", C_BOLD))
		var diag: String = str(setup.get("diagram_id", ""))
		var arts: Array = Array(setup.get("arts", []))
		var ptags: Array = Array(setup.get("place_tags", []))
		var tag_list: PackedStringArray = []
		for pt in ptags:
			tag_list.append(str(pt))
		if not tag_list.has("tribulation"):
			tag_list.append("tribulation")
		lines.append(
			(
				"   Realm: %s · Vitality: %s · Formation: %s"
				% [
					str(setup.get("realm_label", "?")),
					_tk_pct(float(setup.get("vitality", 1.0))),
					diag if diag != "" else "Plain Row"
				]
			)
		)
		lines.append("   Ground tags: %s" % ", ".join(tag_list))
		lines.append(
			(
				"   Arts (%d): %s"
				% [arts.size(), ", ".join(arts.map(func(a): return str(a))) if not arts.is_empty() else "none"]
			)
		)
		var tals: Dictionary = setup.get("talismans", {}) if setup.get("talismans") is Dictionary else {}
		if not tals.is_empty():
			var tparts: PackedStringArray = []
			for tk in tals.keys():
				tparts.append("%s x%d" % [str(tk), int(tals[tk])])
			lines.append("   Prepared talismans: %s" % ", ".join(tparts))
	var pool: Array = Array(preview.get("pool", []))
	lines.append(
		io.paint(
			" BOSS POOL (%d bosses · %d drawn weighted without replacement; draw hidden):" % [pool.size(), wave_count],
			C_BOLD
		)
	)
	var total_w: float = 0.0
	for raw_b in pool:
		if raw_b is Dictionary:
			total_w += maxf(0.0, float((raw_b as Dictionary).get("weight", 0.0)))
	for raw_b in pool:
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var w: float = maxf(0.0, float(b.get("weight", 0.0)))
		var share_s: String = _tk_pct(w / total_w) if total_w > 0.0 else "—"
		var b_arts: Array = Array(b.get("arts", []))
		var shares: Dictionary = b.get("off_shares", {}) if b.get("off_shares") is Dictionary else {}
		var resist: Dictionary = b.get("resist", {}) if b.get("resist") is Dictionary else {}
		lines.append(
			(
				"   • %s [%s] weight %.1f (%s) · pool x%.2f · Off %.0f / eHP %.0f"
				% [
					str(b.get("name", b.get("id", "?"))),
					str(b.get("main_kind", "")),
					w,
					share_s,
					float(b.get("boss_pool_mult", 1.0)),
					float(b.get("off_estimate", 0.0)),
					float(b.get("ehp_estimate", 0.0))
				]
			)
		)
		if not shares.is_empty():
			lines.append(
				(
					"       Offence shares: body %s, qi %s, soul %s"
					% [
						_tk_pct(float(shares.get("body", 0.0))),
						_tk_pct(float(shares.get("qi", 0.0))),
						_tk_pct(float(shares.get("soul", 0.0)))
					]
				)
			)
		var res_parts: PackedStringArray = []
		for rk in resist.keys():
			res_parts.append("%s %+.0f" % [str(rk), float(resist[rk])])
		lines.append(
			(
				"       Arts: %s%s"
				% [
					", ".join(b_arts.map(func(a): return str(a))) if not b_arts.is_empty() else "none",
					(" · Resist: " + ", ".join(res_parts)) if not res_parts.is_empty() else ""
				]
			)
		)
		var btact: String = str(b.get("tactical_note", ""))
		if btact != "":
			lines.append("       Counter: %s" % btact)
		var rew_lbl: String = str(b.get("reward_label", ""))
		if rew_lbl != "":
			lines.append("       Reward offer: %s" % rew_lbl)
	lines.append(io.paint(" Draw: hidden until each wave begins (no boss pre-rolled).", C_DIM))
	return lines


## Read-only convenience wrapper formatting [method GameQuery.tribulation_preview] and current breakthrough odds.
static func tribulation_preview_for(s: GameSession, io: TerminalIO = null) -> Array:
	if io == null:
		io = TerminalIO.new()
	if s == null:
		return ["No active session."]
	var prev: Dictionary = GameQuery.tribulation_preview(s)
	var odds: Dictionary = Advisor.breakthrough_odds(s) if s.player != null else {}
	if s.player != null and not odds.is_empty():
		odds = odds.duplicate(true)
		odds["backlash"] = CultivationRules.backlash_chance(s.player, s.gd, s.sheet()).total
	return tribulation_preview(prev, io, odds)


## Canonical single-wave header line (AC-TK-82): "Wave k / N — <Boss> | Start HP X% · Qi Y%".
static func tribulation_wave_header(wave: Dictionary, wave_count: int, io: TerminalIO = null) -> String:
	if io == null:
		io = TerminalIO.new()
	var k: int = int(wave.get("wave", 1))
	var n: int = maxi(wave_count, k)
	var bname: String = str(wave.get("boss_name", wave.get("boss_id", "?")))
	var text: String = (
		"Wave %d / %d — %s | Start HP %s · Qi %s"
		% [k, n, bname, _tk_pct(float(wave.get("start_h", 1.0))), _tk_pct(float(wave.get("start_q", 1.0)))]
	)
	return io.paint(text, C_BOLD)


## Formats one tribulation wave's header and fight summary lines (ending, time, HP/Qi remaining, deciding layer).
static func tribulation_wave_summary(wave: Dictionary, wave_count: int, io: TerminalIO = null) -> Array:
	if io == null:
		io = TerminalIO.new()
	var lines: Array = [tribulation_wave_header(wave, wave_count, io)]
	var cleared: bool = bool(wave.get("cleared", false))
	var status_s: String = io.paint("CLEARED", C_GREEN) if cleared else io.paint("FAILED", "1;31")
	var hp_end: float = float(wave.get("health_end", 0.0))
	var hp_max: float = float(wave.get("health_max", 0.0))
	var qi_end: float = float(wave.get("qi_end", 0.0))
	var qi_max: float = float(wave.get("qi_max", 0.0))
	var layer: int = int(wave.get("deciding_layer", -1))
	lines.append(
		(
			"  %s · ending %s · %.1f s · HP %.0f/%.0f · Qi %.0f/%.0f · deciding layer: %s"
			% [
				status_s,
				str(wave.get("ending", "")),
				float(wave.get("seconds", 0.0)),
				hp_end,
				hp_max,
				qi_end,
				qi_max,
				tribulation_deciding_layer(layer)
			]
		)
	)
	for note in Array(wave.get("notes", [])):
		lines.append(io.paint("  note: " + str(note), C_DIM))
	return lines


## Formats a complete Heavenly Tribulation result snapshot (AC-TK-82, AC-TK-83): ordered wave headers,
static func tribulation_result(result: Dictionary, io: TerminalIO = null) -> Array:
	if io == null:
		io = TerminalIO.new()
	if result.is_empty():
		return ["No Heavenly Tribulation result recorded."]
	var waves: Array = Array(result.get("waves", []))
	var wave_count: int = int(result.get("wave_count", waves.size()))
	var waves_cleared: int = int(result.get("waves_cleared", 0))
	var survived: bool = bool(result.get("survived", false))
	var lines: Array = []
	var title: String = (
		("HEAVENLY TRIBULATION — SURVIVED (%d/%d)" % [waves_cleared, wave_count])
		if survived
		else ("HEAVENLY TRIBULATION — FAILED (%d/%d)" % [waves_cleared, wave_count])
	)
	lines.append(rule(io, title, "━"))
	for raw_w in waves:
		if raw_w is Dictionary:
			lines.append_array(tribulation_wave_summary(raw_w as Dictionary, wave_count, io))
	if survived:
		var pend: Dictionary = result.get("pending_reward", {}) if result.get("pending_reward") is Dictionary else {}
		var buff: Dictionary = result.get("tempered_buff", {}) if result.get("tempered_buff") is Dictionary else {}
		if buff.is_empty() and pend.get("buff") is Dictionary:
			buff = pend.buff
		var b_src: String = str(buff.get("source", "tribulation_tempered"))
		var b_lbl: String = str(buff.get("label", "Thiên Kiếp tôi luyện (Tribulation-Tempered)"))
		var mod_parts: PackedStringArray = []
		for raw_m in Array(buff.get("mods", [])):
			if raw_m is Dictionary:
				mod_parts.append(_tk_mod_line(raw_m as Dictionary))
		lines.append(
			(
				io.paint(" LASTING BUFF: %s [%s]" % [b_lbl, b_src], C_GREEN)
				+ ((" — " + ", ".join(mod_parts)) if not mod_parts.is_empty() else "")
			)
		)
		var choices: Array = Array(pend.get("choices", []))
		if choices.is_empty() and not bool(result.get("reward_claimed", false)):
			choices = Array(result.get("reward_choices", []))
		if not choices.is_empty():
			lines.append(io.paint(" REWARD CHOICES (pick one):", C_BOLD))
			for i in choices.size():
				if choices[i] is Dictionary:
					var ch: Dictionary = choices[i] as Dictionary
					lines.append(
						(
							"   %d) %s [%s · qty %d · rarity %d]"
							% [
								i + 1,
								str(ch.get("label", ch.get("template", "?"))),
								str(ch.get("kind", "item")),
								int(ch.get("qty", 1)),
								int(ch.get("rarity", 1))
							]
						)
					)
			lines.append(io.paint(" Claim with: tribulation reward <n>", C_DIM))
	else:
		var fw: int = int(result.get("fatal_wave", waves_cleared + 1))
		var fb: Dictionary = result.get("fatal_boss", {}) if result.get("fatal_boss") is Dictionary else {}
		var fb_name: String = str(fb.get("name", fb.get("id", "?")))
		var last_layer: int = (
			int((waves[-1] as Dictionary).get("deciding_layer", -1))
			if (not waves.is_empty() and waves[-1] is Dictionary)
			else -1
		)
		lines.append(
			io.paint(
				(
					" RESULT: Fallen on Wave %d against %s (ending: %s, deciding layer: %s)."
					% [fw, fb_name, str(result.get("fail_reason", "failed")), tribulation_deciding_layer(last_layer)]
				),
				"1;31"
			)
		)
		lines.append(" No lasting buff or reward granted.")
	return lines


## Read-only convenience wrapper formatting [method GameQuery.tribulation_result].
static func tribulation_result_for(s: GameSession, io: TerminalIO = null) -> Array:
	if io == null:
		io = TerminalIO.new()
	if s == null:
		return ["No active session."]
	return tribulation_result(GameQuery.tribulation_result(s), io)
