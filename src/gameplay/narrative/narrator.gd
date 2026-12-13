class_name Narrator
extends RefCounted
## The storyteller. Chooses between the LLM and the templated fallback for events, narration, NPC conversation and the closing chronicle. The LLM never decides

var _gd: GameData
var _db: WorldDB
var _llm: LlmService
var _templates: EventTemplateSource
var _validator: EventValidator


func _init(
	gd: GameData, db: WorldDB, llm: LlmService, templates: EventTemplateSource, validator: EventValidator
) -> void:
	_gd = gd
	_db = db
	_llm = llm
	_templates = templates
	_validator = validator


## Generates and validates an event. Tries the LLM first when available, then templates.
func generate_event(ctx: Dictionary, rng: RandomNumberGenerator, template_id: String = "") -> Dictionary:
	var llm_error: String = ""
	if template_id == "" and _llm.use("events"):
		var r: Dictionary = _llm.json_call(_llm.prompt("event_system"), EventContext.for_prompt(ctx))
		if r.ok:
			var norm: Dictionary = _validator.normalize(r.data, ctx, rng, "llm", {"env": _templates.env_from_ctx(ctx)})
			if norm.ok:
				norm["source"] = "llm"
				norm["llm_error"] = ""
				norm["ms"] = r.ms
				return norm
			llm_error = "LLM event rejected: %s" % norm.error
		else:
			llm_error = "LLM call failed: %s" % r.error
	var raw: Dictionary = _templates.generate(ctx, rng, template_id)
	if raw.is_empty():
		return {"ok": false, "event": {}, "warnings": [], "source": "none", "llm_error": llm_error, "ms": 0}
	var res: Dictionary = _validator.normalize(
		raw, ctx, rng, str(raw.source), {"env": _templates.env_for_filled(ctx, raw)}
	)
	res["source"] = str(raw.source)
	res["llm_error"] = llm_error
	res["ms"] = 0
	return res


## Narrates a resolved choice. Returns {text, source, faithful, stray, error}.
func narrate(event: Dictionary, choice_index: int, result: Dictionary) -> Dictionary:
	var choice: Dictionary = event.choices[choice_index]
	var facts := (
		"Event: %s\n%s\nPlayer chose: %s\nCheck: %s\nOutcome: %s\nEffects: %s"
		% [event.title, event.text, choice.label, result.check_line, result.outcome_text, "; ".join(result.lines)]
	)
	var fallback: String = str(result.outcome_text)
	if _llm.use("narration"):
		var r: Dictionary = _llm.text_call(_llm.prompt("narrate_system"), facts)
		if r.ok and r.text != "":
			var stray: Array = stray_numbers(r.text, facts)
			if stray.is_empty():
				return {"text": r.text, "source": "llm", "faithful": true, "stray": [], "error": ""}
			return {
				"text": fallback,
				"source": "template",
				"faithful": false,
				"stray": stray,
				"error": "LLM narration invented numbers %s; used template" % str(stray)
			}
		return {
			"text": fallback,
			"source": "template",
			"faithful": true,
			"stray": [],
			"error": "LLM narration failed: %s" % r.error
		}
	return {"text": fallback, "source": "template", "faithful": true, "stray": [], "error": ""}


## Conversation with an NPC. Returns {reply, rumor_id, attitude_change, source, error}.
func talk(npc: Dictionary, ctx: Dictionary, player_line: String, rng: RandomNumberGenerator) -> Dictionary:
	var history: Array = _db.events_of(npc.id).slice(-5).map(func(e): return {"year": int(e.year), "text": e.text})
	var sect: Dictionary = _db.get_record("sects", str(npc.sect_id))
	var record := {
		"you":
		{
			"id": npc.id,
			"name": npc.name,
			"realm": _gd.realm_label(int(npc.realm_index), int(npc.stage)),
			"archetype": _gd.archetype(str(npc.archetype)).get("name", npc.archetype),
			"sect": sect.get("name", ""),
			"traits": EventContext.trait_names(npc.get("traits", []), _gd),
			"attitude_to_player": int(npc.get("attitude", 0)),
			"age": int(npc.age),
			"history": history
		},
		"player": ctx.player,
		"place": ctx.place,
		"others_here": ctx.npcs_here.filter(func(o): return o.id != npc.id),
		"recent_history": ctx.recent_events,
		"player_says": player_line,
	}
	if _llm.use("talk"):
		var r: Dictionary = _llm.json_call(_llm.prompt("talk_system"), record)
		if r.ok:
			var reply: String = EventValidator.clamp_text(r.data.get("reply", ""), int(_gd.budgets().max_text_chars))
			var rumor: String = str(r.data.get("rumor_entity_id", ""))
			if rumor != "" and _db.lookup(rumor).is_empty():
				rumor = ""
			var att: int = clampi(int(r.data.get("attitude_change", 0)), -10, 10)
			if reply != "":
				return {"reply": reply, "rumor_id": rumor, "attitude_change": att, "source": "llm", "error": ""}
		return _talk_template(npc, ctx, rng, "LLM talk failed: %s" % r.error)
	return _talk_template(npc, ctx, rng, "")


## Closing chronicle entry for a finished life.
func epitaph(facts: String) -> Dictionary:
	if _llm.use("epitaph"):
		var r: Dictionary = _llm.text_call(_llm.prompt("epitaph_system"), facts)
		if r.ok and r.text != "" and stray_numbers(r.text, facts).is_empty():
			return {"text": r.text, "source": "llm"}
	return {"text": facts, "source": "template"}


## Numbers that appear in [param text] but not in [param facts].
static func stray_numbers(text: String, facts: String) -> Array:
	var rx := RegEx.new()
	rx.compile("\\d+")
	var allowed: Dictionary = {}
	for m in rx.search_all(facts):
		allowed[m.get_string()] = true
	var stray: Array = []
	for m in rx.search_all(text):
		if not allowed.has(m.get_string()):
			stray.append(m.get_string())
	return stray


## Returns the gender-aware Vietnamese third-person pronoun for [param npc] ("Nàng" for female,
## "Hắn" for male, "Người ấy" when gender/sex is unspecified or neutral), matching [DialogueVoice].
static func third_person_pronoun_vi(npc: Dictionary) -> String:
	var raw: String = str(npc.get("gender", npc.get("sex", ""))).strip_edges().to_lower()
	if raw == "female" or raw == "f" or raw == "nữ" or raw == "nu":
		return "Nàng"
	if raw == "male" or raw == "m" or raw == "nam":
		return "Hắn"
	return "Người ấy"


## Returns the gender-aware English third-person pronoun ("She", "He", or "They") for [param npc].
static func third_person_pronoun_en(npc: Dictionary) -> String:
	var raw: String = str(npc.get("gender", npc.get("sex", ""))).strip_edges().to_lower()
	if raw == "female" or raw == "f" or raw == "nữ" or raw == "nu":
		return "She"
	if raw == "male" or raw == "m" or raw == "nam":
		return "He"
	return "They"


## Returns the gender-aware Chinese third-person pronoun ("她", "他", or "那人") for [param npc].
static func third_person_pronoun_zh(npc: Dictionary) -> String:
	var raw: String = str(npc.get("gender", npc.get("sex", ""))).strip_edges().to_lower()
	if raw == "female" or raw == "f" or raw == "nữ" or raw == "nu":
		return "她"
	if raw == "male" or raw == "m" or raw == "nam":
		return "他"
	return "那人"


static func _active_locale(ctx: Dictionary) -> String:
	var loc: String = str(ctx.get("locale", "")).strip_edges().to_lower()
	if loc != "":
		return loc
	var ui_dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
	if ui_dom != null:
		var probe: String = String(ui_dom.translate(&"history.interaction_meet"))
		if probe != "" and probe != "history.interaction_meet":
			var ts_loc: String = TranslationServer.get_locale().strip_edges().to_lower()
			if ts_loc != "":
				return ts_loc
	return "vi"


func _talk_template(npc: Dictionary, ctx: Dictionary, rng: RandomNumberGenerator, error: String) -> Dictionary:
	var loc: String = _active_locale(ctx)
	var is_vi: bool = loc.begins_with("vi")
	var is_zh: bool = loc.begins_with("zh")
	var att: int = int(npc.get("attitude", 0))
	var npc_name: String = str(npc.get("name", ""))
	var player_rec: Dictionary = Dictionary(ctx.get("player", {}))
	var pid: String = str(player_rec.get("id", ""))
	if pid != "" and _db != null:
		var db_p: Dictionary = _db.peek_record("people", pid)
		if not db_p.is_empty():
			player_rec = db_p
	var now_s: int = int(ctx.get("now_season", int(ctx.get("year", 0)) * 4 + int(ctx.get("season", 0))))
	var raw_lines_v: Variant = ctx.get("raw_lines", null)
	var greeting: String = ""
	if _gd != null and _gd.registry.has_file(DialogueVoice.LINES_FILE) and (is_vi or raw_lines_v != null):
		var voice: Dictionary = DialogueVoice.pick_line(
			_gd,
			_db,
			npc,
			player_rec,
			"greet",
			"accept",
			{},
			int(ctx.get("seed_value", 0)),
			now_s,
			raw_lines_v,
			{"locale": loc}
		)
		var voice_text: String = str(voice.get("text", "")).strip_edges()
		if voice_text != "":
			if npc_name != "" and not voice_text.contains(npc_name):
				greeting = ('%s道：“%s”' if is_zh else '%s: "%s"') % [npc_name, voice_text]
			else:
				greeting = voice_text
	if greeting == "":
		if is_vi:
			if att >= 30:
				greeting = '%s mỉm cười: "Đạo hữu lại tới, mời ngồi."' % npc_name
			elif att <= -30:
				greeting = "%s lạnh lùng liếc ngươi, không nói một lời." % npc_name
			else:
				greeting = '%s chắp tay: "Đạo hữu có việc gì?"' % npc_name
		elif is_zh:
			if att >= 30:
				greeting = '%s含笑拱手：“道友又来了，请坐。”' % npc_name
			elif att <= -30:
				greeting = "%s冷冷瞥了你一眼，一言不发。" % npc_name
			else:
				greeting = '%s拱手道：“道友有何指教？”' % npc_name
		else:
			if att >= 30:
				greeting = '%s smiles warmly: "Welcome back, fellow Daoist—please, take a seat."' % npc_name
			elif att <= -30:
				greeting = "%s casts a cold glance your way and says nothing." % npc_name
			else:
				greeting = '%s cups hands in greeting: "What brings you here, fellow Daoist?"' % npc_name
	var rumor_id: String = ""
	var rumor_text: String = ""
	var pool: Array = _db.events_of(npc.id) + _db.events_of(str(npc.sect_id))
	if not pool.is_empty() and att > -30:
		var e: Dictionary = RngUtils.pick(rng, pool)
		rumor_text = str(e.get("text", ""))
		if is_vi:
			greeting += ' %s kể: "%s"' % [third_person_pronoun_vi(npc), rumor_text]
		elif is_zh:
			greeting += ' %s说道：“%s”' % [third_person_pronoun_zh(npc), rumor_text]
		else:
			var pron_en: String = third_person_pronoun_en(npc)
			var verb_en: String = "share" if pron_en == "They" else "shares"
			greeting += ' %s %s: "%s"' % [pron_en, verb_en, rumor_text]
		rumor_id = str(e.id)
	return {
		"reply": greeting,
		"rumor_id": rumor_id,
		"attitude_change": 1 if att > -30 else 0,
		"locale": loc,
		"text_key": "talk.rumour" if rumor_id != "" else "talk.greet",
		"text_params": {"npc": npc_name, "rumour": rumor_text},
		"source": "template",
		"error": error
	}
