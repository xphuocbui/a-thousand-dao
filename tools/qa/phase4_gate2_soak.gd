extends SceneTree
## Phase 4 Story 4.3 Gate 2 — Headless Observer Mode Soak, Census, Narrative Variety,
## Save-Size Byte Budget (Y0 / Y60 / Y100 / Y200), and Performance Profiling Harness
## (`AC-NA-07`, `AC-NA-12`, `AC-NA-15`, `AC-NA-17`).
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . \
##       -s res://tools/qa/phase4_gate2_soak.gd -- \
##       --seed 11 --seasons 800 --ratings on \
##       --save-checkpoints 0,240,400,800 \
##       --out-json res://production/qa/reports/tmp_seed11.json

const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")
const _Loc := preload("res://src/ui/l10n/loc.gd")
const _ProseComposer := preload("res://src/gameplay/world/prose_composer.gd")
const _ProseComposerBatch := preload("res://src/gameplay/world/prose_composer_batch.gd")
const _SaveBinaryCodec := preload("res://src/core/save/save_binary_codec.gd")
const _StorytellerRules := preload("res://src/gameplay/world/storyteller_rules.gd")
const _QueryChronicle := preload("res://src/gameplay/session/query_chronicle.gd")

static var _re_vi_dao: RegEx = null
static var _re_vi_dao_of: RegEx = null
static var _re_vi_dao_multi: RegEx = null
static var _re_double_ruin_en: RegEx = null
static var _re_double_ruin_vi: RegEx = null
static var _re_en_semi_ing: RegEx = null
static var _re_en_semi_gerund_cl: RegEx = null
static var _re_en_semi_past: RegEx = null
static var _re_en_semi_adv: RegEx = null
static var _re_en_semi_prep: RegEx = null
static var _re_en_finite_verb: RegEx = null
static var _re_en_double_through: RegEx = null
static var _re_en_chained_dash_part: RegEx = null
static var _re_en_double_along: RegEx = null
static var _re_en_double_responding: RegEx = null
static var _re_en_hardly_had: RegEx = null
static var _re_en_when: RegEx = null
static var _re_en_for_their_own: RegEx = null
static var _re_en_of_ruined_abode: RegEx = null

const _RAW_ID_RE_PATTERN := "\\b(?:arc|ruin|lin|war|iv|evt|ev)_[A-Za-z0-9_]+\\b"
const _RAW_REASON_RE_PATTERN := "\\b(?:partner_died|target_died|holder_died|natural_death|actor_died|actor_possessed|player_courting|soft_pivot|tick_duel_kill|tick_death|npc_agency_death|npc_event|tie_end|arc_climax|arc_stage|milestone_outcome|milestone_climax|relic_forged|relic_claimed|lineage_founded|sect_shattered|sect_schism)\\b"
const _VI_EN_ITEM_RE_PATTERN := "\\b(?:Hide of the|Sword Scripture|Palm Canon|Breath Sutra|Dao Mantra|Soul Method|Fist Manual|Sabre Form|Mind Codex|Jade Mirror|Bronze Bell|Spirit Cauldron|Starlight Seal|Crimson Blade|Azure Sword|Celestial Pagoda|Obsidian Banner|Ancient Relic|Legendary Artifact)\\b"
const _EN_SEMICOLON_PARTICIPLE_RE_PATTERN := ";\\s+(?:[A-Za-z]+ly\\s+)?[A-Za-z]+ing\\b"
const _EN_SEMICOLON_FRAG_ING_RE_PATTERN := "^(?:[a-z]+ly\\s+)?[a-z]+ing\\b"
const _EN_SEMICOLON_GERUND_CLAUSE_RE_PATTERN := "^[a-z]+ing\\s+(?:broke|erupted|raged|spread|ceased|ended|began|continued|followed|intensified|flared|subsided|resumed|cost|took|claimed|left|remained|was|were|had|has|have|is|are|grew|rose|fell|lasted|lingered|turned|settled|shifted|held|faded|vanished)\\b"
const _EN_SEMICOLON_FRAG_PAST_RE_PATTERN := "^(?:[a-z]+ly\\s+)?(?:[a-z]{3,}ed|[a-z]{3,}en|bound|born|borne|led|drawn|driven|forced|guided|shaped|marked|scarred|forged|tempered|spurred|roused|compelled|pushed|pulled|haunted|steeped|framed|torn|held|caught|pressed|struck|wounded|consumed|moved|stirred|left|kept|made|set|built|cast|sworn|sealed|carried|watched|followed|backed|aided|fueled|fuelled|cloaked|crowned|crushed|cursed|defined|denied|earned|etched|faced|filled|flanked|freed|frozen|gathered|granted|gripped|guarded|hardened|healed|hidden|hunted|kindled|locked|mourned|named|pledged|poised|praised|proven|quieted|raised|rallied|reduced|reforged|resolved|restored|reversed|rewarded|rooted|routed|ruled|saved|scorched|scorned|seated|spent|stained|steeled|stopped|strained|strengthened|stripped|stunned|subdued|summoned|sustained|swept|taught|thrown|tied|trapped|turned|united|urged|veiled|vowed|warned|weathered|weighed|witnessed|worn|woven|wrapped|written|yielded)\\s+(?:by|of|off|into|from|with|through|under|over|amid|amidst|against|upon|toward|towards|for|in|at|on|as|out|away|back|down|to)\\b"
const _EN_SEMICOLON_FRAG_ADVERB_RE_PATTERN := "^[a-z]+ly\\s+(?:[a-z]+ing|[a-z]{3,}ed|[a-z]{3,}en)\\b"
const _EN_SEMICOLON_FRAG_PREP_RE_PATTERN := "^(?:with|without|amid|amidst|despite|beneath|beyond|toward|towards|against|through|from|into|upon|under|over)\\b"
const _EN_FINITE_VERB_RE_PATTERN := "\\b(?:was|were|is|are|am|be|been|had|has|have|did|do|does|could|would|should|might|may|must|will|shall|can|began|became|fell|rose|came|went|took|gave|made|kept|held|lost|won|broke|built|stood|sat|ran|flew|grew|knew|saw|heard|felt|thought|spoke|swore|found|bore|drew|drove|struck|caught|shook|burned|returned|remained|endured|lingered|persisted|deepened|cooled|warmed|hardened|softened|shifted|turned|settled|lasted|vanished|scattered|yielded|faded|spread|echoed|followed|answered|waited|passed|closed|opened|ended|started|stopped|moved|stayed|died|lived|survived|succeeded|failed|waned|waxed|flared|subsided|agreed|nodded|refused|accepted|left|fled|arrived|departed|claimed|forged|sealed|struck|fell)\\b"
const _FIRST_MEETING_EN_MARKERS: PackedStringArray = [
	"new friendship",
	"struck up a friendship",
	"first met",
	"newly befriended",
	"became acquainted",
	"forged a new bond",
	"met for the first time",
	"new acquaintance",
]
const _FIRST_MEETING_VI_MARKERS: PackedStringArray = [
	"mới kết giao",
	"lần đầu gặp gỡ",
	"vừa quen biết",
	"kết bạn mới",
	"vừa làm quen",
	"tình bạn mới",
	"mới quen biết",
]
const _NON_DEATH_MEMORY_KINDS: PackedStringArray = [
	"betrayal",
	"coloc_betrayal",
	"rival_clash",
	"duel_win",
	"duel_won",
	"duel_loss",
	"duel_lost",
	"sect_join",
	"sect_defect",
	"sect_promotion",
	"sect_promoted",
	"sect_demoted",
	"demoted",
	"sect_elder",
	"sect_council",
	"sworn_bond",
	"marriage",
	"mentor_proud",
	"breakthrough",
	"milestone_complete",
	"forged_relic",
	"relic_forged",
	"forged_art",
	"lineage_founded",
	"ruin_delve",
	"trait_shift",
]
const _DECLINE_MEMORY_KINDS: PackedStringArray = [
	"betrayal",
	"coloc_betrayal",
	"rival_clash",
	"duel_loss",
	"duel_lost",
	"sect_defect",
	"sect_demoted",
	"demoted",
	"widowed",
	"bereavement",
	"death",
	"ruin_formed",
]
const _EN_DOUBLE_THROUGH_RE_PATTERN := "\\bthrough\\b[^.;!?—]*\\bthrough\\b"
const _EN_CHAINED_DASH_PARTICIPLE_RE_PATTERN := "—\\s+[A-Za-z]+ing\\b[^.;!?—]*,\\s+[A-Za-z]+ing\\b"
const _EN_DOUBLE_ALONG_RE_PATTERN := "\\balong\\b[^.;!?—]*\\balong\\b"
const _EN_DOUBLE_RESPONDING_RE_PATTERN := "\\bresponding\\b[^.;!?—]*\\bresponding\\b"
const _EN_FOR_THEIR_OWN_RE_PATTERN := "\\bfor their own\\b"
const _EN_OF_RUINED_ABODE_RE_PATTERN := "\\bof ruined abode\\b"
const _SAVE_HASH_SECTIONS: PackedStringArray = [
	"people",
	"sects",
	"regions",
	"markets",
	"ties",
	"events",
	"items",
	"lineages",
	"dynamic_ages",
]
const _TECH_NAME_SUFFIX_TOKENS: PackedStringArray = [
	"sabre form",
	"sword art",
	"sword scripture",
	"palm canon",
	"palm method",
	"breath sutra",
	"dao mantra",
	"soul method",
	"fist manual",
	"mind codex",
	"đao thức",
	"kiếm điển",
	"chưởng kinh",
	"thổ nạp quyết",
	"đạo chân ngôn",
	"thần hồn pháp",
	"quyền phổ",
	"tâm kinh",
]
const _FORGE_VERB_TOKENS: PackedStringArray = [
	"newly forged",
	"forged ",
	"raw ore",
	"master smiths",
	"anvil",
	"crucible",
	"khoáng thạch thô",
	"luyện khí sư",
	"pháp bảo vừa luyện thành",
	"rèn đúc",
]
const _POSITIVE_CODA_MARKERS: PackedStringArray = [
	"reputation already on the rise",
	"bright future",
	"ascending renown",
	"rising star",
	"steady ascent",
	"thanh danh vốn đang lên cao",
	"khẳng định bước tiến vững vàng",
]
const _PERSONAL_MORTALITY_CODA_MARKERS: PackedStringArray = [
	"no spirit pill could ever undo",
	"no elixir could reverse",
	"chẳng viên linh đan nào",
	"không đan dược nào cứu vãn",
]
const _HARBOR_OPENER_MARKERS: PackedStringArray = [
	"spirit-boat wharves",
	"ferry piers",
	"harbor lanterns",
	"bến linh thuyền",
	"bến đò",
]
const _INTERIOR_GATE_MARKERS: PackedStringArray = [
	"inside the mountain gate",
	"ancestral dais",
	"sovereign hall",
	"inner sanctuary",
	"bên trong sơn môn",
	"pháp đài tổ truyền",
	"chính điện",
]
const _VI_SLANG_LEAK_TOKENS: PackedStringArray = [
	"lật kèo",
	"khai hỏa",
]
const _PASSIVE_FADED_REASONS := {
	"faded": true,
	"evicted": true,
	"cancelled": true,
	"replaced": true,
	"dissolved": true,
}
const _VI_LOWER_DIACRITICS := "àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ"
const _VI_EN_ALLOWED_LOANWORDS := {
	"đạo": true,
	"đan": true,
	"khí": true,
	"protégé": true,
	"protégés": true,
}
const _VI_EN_ALLOWED_PHRASES: PackedStringArray = [
	"đạo lữ",
	"Đạo lữ",
	"Đạo Lữ",
	"Great Sect Tournament (Đại Hội Tông Môn)",
]
const _VI_REALM_AND_PROSE_LEAK_TOKENS: PackedStringArray = [
	"hóa thần",
	"nguyên anh",
	"kết đan",
	"trúc cơ",
	"luyện khí",
	"đại viên mãn",
	"sơ kỳ",
	"trung kỳ",
	"hậu kỳ",
	"đỉnh phong",
	"tán tu",
	"tông môn",
	"đạo thống",
	"linh thạch",
	"cảnh giới",
	"ký ức",
	"bí cảnh",
	"thiên kiếp",
	"phế động phủ",
	"động phủ của",
	"gia tộc",
	"chi tộc",
	"phản phệ",
	"nhất mạch",
	"huyết mạch",
	"sư môn",
	"cân bằng",
]
const _VI_DAO_CHARS := "ăâđêôơưĂÂĐÊÔƠƯáàảãạấầẩẫậắằẳẵặéèẻẽẹếềểễệíìỉĩịóòỏõọốồổỗộớờởỡợúùủũụứừửữựýỳỷỹỵÁÀẢÃẠẤẦẨẪẬẮẰẲẴẶÉÈẺẼẸẾỀỂỄỆÍÌỈĨỊÓÒỎÕỌỐỒỔỖỘỚỜỞỠỢÚÙỦŨỤỨỪỬỮỰÝỲỶỸỴ"

const _VI_FORBIDDEN_BARE_PARTICLES := {
	"chợt": true, "bỗng": true, "nay": true, "chính": true, "riêng": true, "tự": true,
	"lại": true, "vừa": true, "sớm": true, "kịp": true, "càng": true, "vẫn": true,
	"đích": true, "thẳng": true, "quyết": true, "lặng": true, "bèn": true, "liền": true,
	"mới": true, "đã": true, "khẽ": true, "đoạn": true, "thoắt": true, "ngầm": true,
	"hẳn": true, "tức": true, "đang": true, "cũng": true,
}

const _LIFE_BEAT_EVENT_TYPES := {
	"arc_stage": true,
	"arc_stage_advance": true,
	"arc_duel": true,
	"arc_climax": true,
	"arc_resolved": true,
	"arc_fallback_resolved": true,
	"milestone_outcome": true,
	"tick_duel_kill": true,
	"tick_breakthrough": true,
	"realm_breakthrough": true,
	"tick_npc_marriage": true,
	"sect_leader_changed": true,
	"sect_succession": true,
	"sect_promotion": true,
	"sect_elder": true,
	"lineage_founded": true,
	"ruin_delve": true,
	"ruin_formed": true,
	"cast_life": true,
	"betrayal": true,
	"coloc_betrayal": true,
	"sworn_bond": true,
	"widowed": true,
	"relic_forged": true,
	"relic_claimed": true,
	"artifact_looted": true,
}

const _WAR_END_EVENT_TYPES := {
	"sect_war_ended": true,
	"sect_war_won": true,
	"sect_war_failed": true,
	"sect_truce": true,
	"sect_treaty_signed": true,
	"war_ended": true,
	"war_end": true,
	"peace_treaty": true,
}

const _AP_WATCH_COUNTS := [0, 4, 16]
const _AP_WATCH_NONZERO := [4, 16]
const _AP_NPC_TRIGGER_KEYS := {
	"watched_npc_death": true,
	"watched_npc_duel": true,
	"watched_betrayal": true,
	"watched_milestone": true,
	"watched_npc_arc_climax": true,
	"watched_npc_realm_breakthrough": true,
	"watched_npc_major_bond": true,
}
const _AP_IGNORE_EMPTY_WL_KEYS := {
	"watched_sect_war_or_treaty": true,
	"watched_sect_succession_or_rebellion": true,
	"watched_arc_stage_advance": true,
	"run_until_target_reached": true,
}
const _AP_DUEL_CHECK_TYPES := {
	"tick_duel": true,
	"tick_duel_kill": true,
	"duel": true,
	"cast_life": true,
	"forced_duel": true,
	"coloc_duel": true,
	"arc_duel": true,
	"arc_climax": true,
}
const _AP_DUEL_LINK_TYPES := {
	"tick_duel_kill": true,
	"npc_agency_death": true,
	"sect_succession": true,
	"tick_succession": true,
}
const _AP_DATA_PERSON_KEYS: PackedStringArray = [
	"person_id", "pid", "a_id", "b_id", "betrayer", "betrayed",
	"victim_id", "dead_id", "loser", "loser_id", "actor_id", "target_id",
	"a", "b", "lead_a", "lead_b", "survivor", "fallen",
]
const _ARCH_EVENT_PERSON_KEYS: PackedStringArray = [
	"person_id", "a", "b", "winner", "winner_id", "loser", "loser_id",
	"actor_id", "target_id", "founder_id", "lead_a", "lead_b",
	"protege_id", "survivor_id", "fallen_id",
]

const _REL_WIDOW_TYPES := {
	"widowed": true,
	"divorced": true,
	"spouse_died": true,
	"bereavement": true,
}
const _REL_DEATH_TYPES := {
	"tick_death": true,
	"death": true,
	"npc_agency_death": true,
	"tick_duel_kill": true,
}
const _REL_TIE_END_REASONS := {
	"death": true,
	"partner_died": true,
	"target_died": true,
	"holder_died": true,
	"died": true,
	"natural_death": true,
	"divorced": true,
	"dissolved": true,
	"betrayed": true,
}
const _REL_SWORN_KINDS := {
	"sworn": true,
	"ket_nghia": true,
}
const _REL_MARRIAGE_TYPES := {
	"marriage": true,
	"tick_npc_marriage": true,
	"dao_lu": true,
}
const _REL_MARRIAGE_KINDS := {
	"dao_lu": true,
	"marriage": true,
	"spouse": true,
}
const _REL_DISCIPLE_TYPES := {
	"disciple": true,
	"took_protege": true,
}
const _REL_DISCIPLE_KINDS := {
	"su_do": true,
	"master_disciple": true,
}
const _REL_BOND_COMP_IDS := {
	"coloc_bond": true,
	"bond_formed": true,
}
const _REL_MS_OUTCOME_TYPES := {
	"milestone_climax": true,
	"milestone_outcome": true,
}
const _REL_MS_OUTCOME_COMPS := {
	"milestone_outcome": true,
	"milestone_complete": true,
}
const _REL_PARTNER_KEYS: PackedStringArray = [
	"a", "b", "actor_id", "target_id", "partner_id",
	"other_id", "protege_id", "disciple_id", "master_id", "spouse_id",
]
const _LEDGER_PARTNER_KEYS: PackedStringArray = [
	"other_id", "partner_id", "target_id", "actor_id",
]

const _FAMILIES: PackedStringArray = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const _TICK_STEPS: PackedStringArray = [
	"S1",
	"S2_spring",
	"S2_people",
	"S3_sects",
	"S4_admission",
	"S5_duels",
	"S6_map_prod",
	"S6_provinces",
	"S6_abode",
	"S6_beasts",
	"S7_economy",
	"S7_money",
	"S7a_money",
	"S7b_auctions",
	"S8_event_engine",
	"S8_scripted",
	"S8_cast_life",
	"S8_evergreen",
	"S8_marriages",
	"S8_3_agency",
	"S8_natal_sync",
	"S8b_ties",
	"S9_traits",
	"S10_news",
	"S10b_ages",
	"S11_prune",
	"TOTAL",
]


func _init() -> void:
	quit(run_from_args(OS.get_cmdline_user_args()))


## Entrypoint compatible with `AppBootstrap` (`-- --headless-qa=phase4_soak ...`)
## and standalone CLI (`-s res://tools/qa/phase4_gate2_soak.gd -- ...`).
static func run_from_args(args: PackedStringArray) -> int:
	if args.has("--release-smoke"):
		return _run_release_smoke(args)
	var cfg: Dictionary = _parse_args(args)
	if bool(cfg.get("god_rollback_soak", false)):
		return _run_god_rollback_soak(cfg)
	return _run(cfg)


static func _resolve_out_path(raw_path: String) -> String:
	var p: String = raw_path.strip_edges()
	if p == "":
		return ""
	var resolved: String = ProjectSettings.globalize_path(p)
	if not resolved.is_absolute_path():
		var cwd: DirAccess = DirAccess.open(".")
		if cwd != null:
			resolved = cwd.get_current_dir().path_join(resolved)
	return resolved


static func _arg(args: PackedStringArray, key: String, def: String) -> String:
	var i: int = args.find(key)
	if i >= 0 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return def


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var raw_seed: String = _arg(args, "--seed", "11")
	var raw_seasons: String = _arg(args, "--seasons", "800")
	var raw_ratings: String = _arg(args, "--ratings", "on").to_lower()
	var raw_ckpts: String = _arg(args, "--save-checkpoints", "0,240,400,800")
	var ckpts: Dictionary = {}
	if raw_ckpts != "" and raw_ckpts.to_lower() != "none":
		for part in raw_ckpts.split(",", false):
			var s_part: String = part.strip_edges()
			if s_part.is_valid_int():
				ckpts[int(s_part)] = true
	var raw_keep_at: String = _arg(args, "--keep-save-at", "-1")
	var keep_at_map: Dictionary = {}
	for kpart in raw_keep_at.split(",", false):
		var ks: String = kpart.strip_edges()
		if ks.is_valid_int() and int(ks) >= 0:
			keep_at_map[int(ks)] = true
	var raw_mode: String = _arg(args, "--mode", "").to_lower()
	if raw_mode == "":
		raw_mode = _arg(args, "--start-mode", "observer").to_lower()
	if raw_mode != "mortal":
		raw_mode = "observer"
	var raw_preset: String = _arg(args, "--preset", "standard").strip_edges().to_lower()
	var raw_hl_n: String = _arg(args, "--headline-samples", "50")
	var raw_verify_sr: String = _arg(args, "--verify-save-reload", "on").strip_edges().to_lower()
	var seasons_v: int = maxi(1, int(raw_seasons) if raw_seasons.is_valid_int() else 800)
	var raw_save_check: String = _arg(args, "--save-check", "on" if seasons_v >= 400 else "off").strip_edges().to_lower()
	var raw_rb_seeds: String = _arg(args, "--god-rollback-seeds", "11,23,37")
	var rb_seeds: Array[int] = []
	for rs_part in raw_rb_seeds.split(",", false):
		var rs_s: String = rs_part.strip_edges()
		if rs_s.is_valid_int():
			rb_seeds.append(int(rs_s))
	if rb_seeds.is_empty():
		rb_seeds = [int(raw_seed) if raw_seed.is_valid_int() else 11]
	var raw_rb_late_s: String = _arg(args, "--god-rollback-late-seasons", "720")
	var raw_rb_late_seed: String = _arg(args, "--god-rollback-late-seed", "11")
	var raw_rb_warmup_s: String = _arg(args, "--god-rollback-warmup-seasons", "8")
	var raw_rb_replay_s: String = _arg(args, "--god-rollback-replay-seasons", "8")
	var raw_rb_mode: String = _arg(args, "--god-rollback-mode", "all").strip_edges().to_lower()
	if raw_rb_mode != "warmup" and raw_rb_mode != "shard":
		raw_rb_mode = "all"
	var raw_rb_sh_idx: String = _arg(args, "--god-rollback-shard-index", "0")
	var raw_rb_sh_cnt: String = _arg(args, "--god-rollback-shard-count", "1")
	return {
		"seed": int(raw_seed) if raw_seed.is_valid_int() else 11,
		"seasons": seasons_v,
		"mode": raw_mode,
		"preset": raw_preset,
		"headline_samples": maxi(1, int(raw_hl_n) if raw_hl_n.is_valid_int() else 50),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"ratings_bg": args.has("--ratings-bg"),
		"start_mode": raw_mode,
		"save_checkpoints": ckpts,
		"save_check": raw_save_check == "on" or raw_save_check == "true" or raw_save_check == "1",
		"god_rollback_soak": args.has("--god-rollback-soak"),
		"god_rollback_seeds": rb_seeds,
		"god_rollback_late_seasons": maxi(0, int(raw_rb_late_s) if raw_rb_late_s.is_valid_int() else 720),
		"god_rollback_late_seed": int(raw_rb_late_seed) if raw_rb_late_seed.is_valid_int() else 11,
		"god_rollback_warmup_seasons": maxi(1, int(raw_rb_warmup_s) if raw_rb_warmup_s.is_valid_int() else 8),
		"god_rollback_replay_seasons": maxi(1, int(raw_rb_replay_s) if raw_rb_replay_s.is_valid_int() else 8),
		"god_rollback_mode": raw_rb_mode,
		"god_rollback_save_baseline": _arg(args, "--god-rollback-save-baseline", ""),
		"god_rollback_load_baseline": _arg(args, "--god-rollback-load-baseline", ""),
		"god_rollback_shard_index": int(raw_rb_sh_idx) if raw_rb_sh_idx.is_valid_int() else 0,
		"god_rollback_shard_count": maxi(1, int(raw_rb_sh_cnt) if raw_rb_sh_cnt.is_valid_int() else 1),
		"god_rollback_include_batch": args.has("--god-rollback-include-batch"),
		"god_rollback_include_eviction": args.has("--god-rollback-include-eviction"),
		"god_rollback_tag": _arg(args, "--god-rollback-tag", ""),
		"section_breakdown": args.has("--section-breakdown"),
		"keep_save_at": int(raw_keep_at) if raw_keep_at.is_valid_int() else -1,
		"keep_save_at_map": keep_at_map,
		"keep_save_dir": _arg(args, "--keep-save-dir", "user://phase4_gate2_saves"),
		"cp_dir": _arg(args, "--cp-dir", "user://phase4_gate2_god_rb_tmp"),
		"samples_md": _arg(args, "--samples-md", ""),
		"verify_save_reload": raw_verify_sr == "on" or raw_verify_sr == "true" or raw_verify_sr == "1",
		"out_json": _arg(args, "--out-json", ""),
		"git_head": _arg(args, "--git-head", ""),
		"git_tree": _arg(args, "--git-tree", ""),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _backend_kind() -> String:
	if WorldSimBackend.force_gdscript or OS.get_environment("WORLD_SIM_FORCE_GDSCRIPT") == "1":
		return "forced_gdscript"
	return "native" if WorldSimBackend.is_native_available() else "gdscript_oracle"


static func _compute_float_stats(vals: Array) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "mean": 0.0, "p5": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "min": 0.0, "max": 0.0}
	var sorted: Array = vals.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var sum_v: float = 0.0
	for v in sorted:
		sum_v += float(v)
	return {
		"n": n,
		"mean": snappedf(sum_v / float(n), 0.001),
		"p5": snappedf(float(sorted[clampi(int(floorf(0.05 * float(n))), 0, n - 1)]), 0.001),
		"p50": snappedf(float(sorted[clampi(int(floorf(0.50 * float(n))), 0, n - 1)]), 0.001),
		"p95": snappedf(float(sorted[clampi(int(floorf(0.95 * float(n))), 0, n - 1)]), 0.001),
		"p99": snappedf(float(sorted[clampi(int(floorf(0.99 * float(n))), 0, n - 1)]), 0.001),
		"min": snappedf(float(sorted[0]), 0.001),
		"max": snappedf(float(sorted[n - 1]), 0.001),
	}


static func _compute_int_stats(vals: Array) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "mean": 0.0, "min": 0, "p5": 0, "p50": 0, "p95": 0, "max": 0}
	var sorted: Array = vals.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var sum_v: int = 0
	for v in sorted:
		sum_v += int(v)
	return {
		"n": n,
		"mean": snappedf(float(sum_v) / float(n), 0.01),
		"min": int(sorted[0]),
		"p5": int(sorted[clampi(int(floorf(0.05 * float(n))), 0, n - 1)]),
		"p50": int(sorted[clampi(int(floorf(0.50 * float(n))), 0, n - 1)]),
		"p95": int(sorted[clampi(int(floorf(0.95 * float(n))), 0, n - 1)]),
		"max": int(sorted[n - 1]),
	}


static func _pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


static func _collect_census(
	gd: GameData, db: WorldDB, cur_year: int, flush_ages: bool = true, cached_living: Variant = null
) -> Dictionary:
	if flush_ages:
		db.flush_all_ages()
	var realms_n: int = gd.realms().size()
	var counts: Array = []
	counts.resize(realms_n)
	counts.fill(0)
	var living_total: int = 0
	var sect_members_total: int = 0
	var sect_members_at_hq: int = 0
	var post1349_explicit: int = 0
	var post1349_inferred: int = 0

	var hq_by_sid: Dictionary = {}
	var sects_tbl: Dictionary = db.table_view("sects")
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if sv is Dictionary:
			var hq_id: String = str((sv as Dictionary).get("hq_place_id", ""))
			if hq_id != "":
				hq_by_sid[str(raw_sid)] = hq_id

	var living_list: Array = (cached_living as Array) if (cached_living is Array) else db.living_raw()
	for raw_p in living_list:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		living_total += 1
		var r_idx: int = clampi(int(p.get("realm_index", 0)), 0, realms_n - 1)
		counts[r_idx] = int(counts[r_idx]) + 1
		var sid: String = str(p.get("sect_id", ""))
		if sid != "" and hq_by_sid.has(sid):
			sect_members_total += 1
			if str(p.get("location_id", "")) == str(hq_by_sid[sid]):
				sect_members_at_hq += 1
		if p.has("born_year") and int(p.get("born_year", 0)) >= 1350:
			post1349_explicit += 1
		var age_v: float = (
			float(p.get("age", 16.0))
			if flush_ages
			else db.s2_age_of(str(p.get("id", "")), float(p.get("age", 16.0)))
		)
		var eff_born: int = int(p.get("born_year", cur_year - int(floorf(age_v))))
		if eff_born >= 1350:
			post1349_inferred += 1

	var hq_pct: float = snappedf(100.0 * float(sect_members_at_hq) / float(sect_members_total), 0.1) if sect_members_total > 0 else 0.0
	return {
		"year": cur_year,
		"living_cultivators": living_total,
		"realms": counts,
		"luyen_khi": int(counts[0]) if counts.size() > 0 else 0,
		"truc_co": int(counts[1]) if counts.size() > 1 else 0,
		"ket_dan": int(counts[2]) if counts.size() > 2 else 0,
		"nguyen_anh": int(counts[3]) if counts.size() > 3 else 0,
		"hoa_than": int(counts[4]) if counts.size() > 4 else 0,
		"sect_members_at_hq": sect_members_at_hq,
		"sect_members_total": sect_members_total,
		"hq_member_pct": hq_pct,
		"living_post1349_explicit": post1349_explicit,
		"living_post1349_inferred": post1349_inferred,
		"events_count": db.count("events"),
		"ties_count": db.count("ties"),
		"people_total": db.count("people"),
		"items_count": db.count("items"),
		"active_arcs": (db.npc_arcs().get("active", []) as Array).size(),
	}


static func _build_mission_est_cfg(gd: GameData) -> Dictionary:
	if not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var m_cfg: Dictionary = cfg.money
	var band: Array = m_cfg.pool_band
	var mid_band: float = maxf(1.0, (float(band[0]) + float(band[1])) / 2.0)
	var m_base: float = float(m_cfg.mission_base)
	var m_scale: Array = m_cfg.mission_scale
	var m_scale_max: int = m_scale.size() - 1
	var pay_rl := PackedFloat64Array()
	pay_rl.resize(5)
	for rl in 5:
		pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])
	return {"mid_band": mid_band, "pay_rl": pay_rl}


static func _build_place_region_map(db: WorldDB) -> Dictionary:
	var m: Dictionary = {}
	var places_tbl: Dictionary = db.table_view("places")
	for pl_id in places_tbl:
		var pl_v: Variant = places_tbl[pl_id]
		if pl_v is Dictionary:
			var rid_v: Variant = (pl_v as Dictionary).get("region_id", "")
			m[pl_id as String if pl_id is String else str(pl_id)] = rid_v as String if rid_v is String else str(rid_v)
	return m


static func _build_place_region_index(db: WorldDB) -> Dictionary:
	var pr_map: Dictionary = {}
	var rid_to_ridx: Dictionary = {"": 0}
	var ridx_to_rid := PackedStringArray([""])
	var place_to_ridx: Dictionary = {}
	var places_tbl: Dictionary = db.table_view("places")
	for pl_id in places_tbl:
		var pl_v: Variant = places_tbl[pl_id]
		if not (pl_v is Dictionary):
			continue
		var pl_s: String = pl_id as String if pl_id is String else str(pl_id)
		var rid_v: Variant = (pl_v as Dictionary).get("region_id", "")
		var rid_s: String = rid_v as String if rid_v is String else str(rid_v)
		pr_map[pl_s] = rid_s
		var ridx: int = 0
		if rid_s != "":
			var existing_v: Variant = rid_to_ridx.get(rid_s, null)
			if existing_v != null:
				ridx = int(existing_v)
			else:
				ridx = ridx_to_rid.size()
				rid_to_ridx[rid_s] = ridx
				ridx_to_rid.append(rid_s)
		place_to_ridx[pl_s] = ridx
	return {
		"pr_map": pr_map,
		"place_to_ridx": place_to_ridx,
		"ridx_to_rid": ridx_to_rid,
	}


static func _pre_tick_mission_est(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	cached_pr_map: Dictionary = {},
	cached_cfg: Dictionary = {},
	cached_want_by_region: Variant = null,
	pre_markets: Variant = null
) -> Dictionary:
	var econ_cfg: Dictionary = cached_cfg if not cached_cfg.is_empty() else _build_mission_est_cfg(gd)
	if econ_cfg.is_empty():
		return {}
	var mid_band: float = float(econ_cfg["mid_band"])
	var pay_rl: PackedFloat64Array = econ_cfg["pay_rl"] as PackedFloat64Array

	var markets: Array = pre_markets as Array if pre_markets is Array else WorldEconomy._sorted_markets(db)
	if markets.is_empty():
		return {}
	var reg_to_msid: Dictionary = {}
	var pool_pre: Dictionary = {}
	var want_by_msid: Dictionary = {}
	for m in markets:
		var msid: String = str(m.sect_id)
		pool_pre[msid] = float(db.peek_record(MoneyLedger.TABLE, "pool:" + msid).get("balance", 0.0)) if db != null else money.balance("pool:" + msid)
		want_by_msid[msid] = 0.0
		for rid in m.regions:
			reg_to_msid[str(rid)] = msid

	if cached_want_by_region is Dictionary:
		var wbr: Dictionary = cached_want_by_region as Dictionary
		for rid_k in reg_to_msid:
			if wbr.has(rid_k):
				var msid_s: String = str(reg_to_msid[rid_k])
				want_by_msid[msid_s] = float(want_by_msid[msid_s]) + float(wbr[rid_k])
	else:
		var pr_map: Dictionary = cached_pr_map if not cached_pr_map.is_empty() else WorldEconomy.place_region_map(db)
		var lslots: PackedInt32Array = db.ensure_living_slots()
		var srecs: Array = db.slot_records_view()
		for sl in lslots:
			var pv: Variant = srecs[sl]
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var loc_v: Variant = p.get("location_id", "")
			var loc_s: String = loc_v as String if loc_v is String else str(loc_v)
			var rid_v: Variant = pr_map.get(loc_s, "")
			var rid: String = rid_v as String if rid_v is String else str(rid_v)
			var msid_v: Variant = reg_to_msid.get(rid, null)
			if msid_v != null:
				var msid_s: String = msid_v as String if msid_v is String else str(msid_v)
				var rl: int = int(p.get("realm_index", 0))
				if rl < 0:
					rl = 0
				elif rl > 4:
					rl = 4
				want_by_msid[msid_s] = float(want_by_msid[msid_s]) + pay_rl[rl]

	var mission_est: Dictionary = {}
	for msid in pool_pre:
		var budget: float = float(pool_pre[msid]) / mid_band
		mission_est[msid] = minf(budget, float(want_by_msid.get(msid, 0.0)))
	return mission_est


static func _json_utf8_size(v: Variant) -> int:
	return JSON.stringify(v, "", false, true).to_utf8_buffer().size()


static func _measure_save_checkpoint(
	gd: GameData,
	tree: DaoDoTree,
	session: GameSession,
	season_num: int,
	seed_v: int,
	keep_store_dir: String = "",
	include_sections: bool = false,
	out_doc_box: Array = [],
	capture_doc: bool = false
) -> Dictionary:
	var keep_file: bool = keep_store_dir != ""
	var store := SaveStore.new(keep_store_dir if keep_file else "user://phase4_gate2_tmp")
	var slot: String = (
		"gate2_s%d_n%d" % [seed_v, season_num]
		if keep_file
		else "gate2_s%d_n%d_pid%d" % [seed_v, season_num, OS.get_process_id()]
	)

	var doc: Dictionary = {}
	var ts0: int = Time.get_ticks_usec()
	var w_err: int
	if include_sections or capture_doc:
		if session.db == null or (session.player == null and not session.is_observer_mode()):
			w_err = ERR_INVALID_PARAMETER
		else:
			doc = _SessionPersistence.to_dict(session, false)
			if store.write_format == SaveStore.FORMAT_AUTO and store.compress_saves:
				w_err = store.write_binary(slot, doc)
			else:
				w_err = store.write(slot, doc)
	else:
		w_err = session.save_to_store(store, slot)
	var save_s: float = float(Time.get_ticks_usec() - ts0) / 1_000_000.0
	if capture_doc and not doc.is_empty():
		out_doc_box.append(doc)

	var ttdb_uncompressed_bytes: int = store.last_write_uncompressed_bytes
	var ttdb_stored_bytes: int = store.last_write_stored_bytes

	var llm_l := LlmService.new(gd)
	llm_l.enabled = false
	var loader := GameSession.new(gd, llm_l, tree)
	loader.ratings_background = false
	var tl0: int = Time.get_ticks_usec()
	var load_res: Dictionary = loader.load_from_store(store, slot)
	var load_s: float = float(Time.get_ticks_usec() - tl0) / 1_000_000.0
	var load_ok: bool = bool(load_res.get("ok", false))
	var active_loaded: int = (loader.db.npc_arcs().get("active", []) as Array).size() if (load_ok and loader.db != null) else -1
	var active_live: int = (session.db.npc_arcs().get("active", []) as Array).size()
	loader.shutdown()
	if not keep_file:
		store.delete(slot)

	# Separate binary TTDB sizes (`ttdb_uncompressed_bytes` / `ttdb_stored_bytes`) from UTF-8 JSON
	# section sizes. Reuse the already-serialized `doc` and sum exact JSON UTF-8 byte lengths in a
	# single per-section pass (zero second `to_dict()` call and zero full-DB `JSON.stringify(doc)`).
	var save_version: int = GameSession.SAVE_VERSION
	var full_json_bytes: int = 0
	var sections_bytes: Dictionary = {}
	var other_detail: Dictionary = {}
	if include_sections:
		if doc.is_empty():
			doc = _SessionPersistence.to_dict(session, false)
		save_version = int(doc.get("version", GameSession.SAVE_VERSION))
		var db_v: Variant = doc.get("db", null)
		var db_d: Dictionary = db_v as Dictionary if db_v is Dictionary else {}
		var tables_v: Variant = db_d.get("tables", null)
		var tables: Dictionary = tables_v as Dictionary if tables_v is Dictionary else {}
		var world_v: Variant = tables.get("world", null)
		var world_tbl: Dictionary = world_v as Dictionary if world_v is Dictionary else {}

		var b_people: int = 2
		var b_events: int = 2
		var b_ties: int = 2
		var b_items: int = 2
		var b_npc_arcs: int = 2
		var b_ledgers: int = 2
		var b_observer: int = 2
		var b_world_other: int = 0

		var b_world_json: int = 2
		var w_first: bool = true
		for wk in world_tbl:
			var wks: String = str(wk)
			var wb: int = _json_utf8_size(world_tbl[wk])
			if not w_first:
				b_world_json += 1
			w_first = false
			b_world_json += _json_utf8_size(wks) + 1 + wb
			if wks == WorldDB.NPC_ARCS_RECORD_ID:
				b_npc_arcs = wb
			elif wks == "w_world_ledgers":
				b_ledgers = wb
			elif wks == GameSession.OBSERVER_STATE_RECORD_ID:
				b_observer = wb
			else:
				b_world_other += wb + wks.to_utf8_buffer().size() + 4
		other_detail["world_other"] = b_world_other

		var b_tables_json: int = 2
		var t_first: bool = true
		for tname in tables:
			var ts: String = str(tname)
			var tb: int = b_world_json if (ts == "world" and tables[tname] is Dictionary) else _json_utf8_size(tables[tname])
			if not t_first:
				b_tables_json += 1
			t_first = false
			b_tables_json += _json_utf8_size(ts) + 1 + tb
			if ts == "people":
				b_people = tb
			elif ts == "events":
				b_events = tb
			elif ts == "ties":
				b_ties = tb
			elif ts == "items":
				b_items = tb
			elif ts != "world" and tb >= 10240:
				other_detail[ts] = tb

		var b_db_json: int = 2
		if db_v is Dictionary:
			var d_first: bool = true
			for dk in db_d:
				var dks: String = str(dk)
				var db_item_b: int = b_tables_json if (dks == "tables" and tables_v is Dictionary) else _json_utf8_size(db_d[dk])
				if not d_first:
					b_db_json += 1
				d_first = false
				b_db_json += _json_utf8_size(dks) + 1 + db_item_b

		full_json_bytes = 2
		var r_first: bool = true
		for rk in doc:
			var rks: String = str(rk)
			var rb: int = b_db_json if (rks == "db" and db_v is Dictionary) else _json_utf8_size(doc[rk])
			if not r_first:
				full_json_bytes += 1
			r_first = false
			full_json_bytes += _json_utf8_size(rks) + 1 + rb

		var tracked_sum: int = b_people + b_events + b_ties + b_items + b_npc_arcs + b_ledgers + b_observer
		var b_other: int = maxi(0, full_json_bytes - tracked_sum)
		sections_bytes = {
			"people": b_people,
			"events": b_events,
			"ties": b_ties,
			"items": b_items,
			"w_npc_arcs": b_npc_arcs,
			"w_world_ledgers": b_ledgers,
			"w_observer_state": b_observer,
			"other": b_other,
		}
	if not capture_doc:
		doc = {}

	var ttdb_uncompressed_mib: float = float(ttdb_uncompressed_bytes) / 1048576.0
	var ttdb_stored_mib: float = float(ttdb_stored_bytes) / 1048576.0
	var ttdb_compression_ratio: float = snappedf(float(ttdb_uncompressed_bytes) / maxf(1.0, float(ttdb_stored_bytes)), 0.01)
	var utf8_mib: float = float(full_json_bytes) / 1048576.0
	return {
		"season": season_num,
		"year": session.year,
		"save_version": save_version,
		"write_ok": w_err == OK,
		"load_ok": load_ok and active_loaded == active_live,
		"active_arcs_live": active_live,
		"active_arcs_loaded": active_loaded,
		"ttdb_uncompressed_bytes": ttdb_uncompressed_bytes,
		"ttdb_uncompressed_mib": snappedf(ttdb_uncompressed_mib, 0.001),
		"ttdb_stored_bytes": ttdb_stored_bytes,
		"ttdb_stored_mib": snappedf(ttdb_stored_mib, 0.001),
		"ttdb_compression_ratio": ttdb_compression_ratio,
		"store_utf8_bytes": ttdb_uncompressed_bytes,
		"gzip_bytes": ttdb_stored_bytes,
		"gzip_mib": snappedf(ttdb_stored_mib, 0.001),
		"utf8_bytes": full_json_bytes if include_sections else -1,
		"utf8_mib": snappedf(utf8_mib, 0.001) if include_sections else -1.0,
		"compression_ratio": snappedf(float(full_json_bytes) / maxf(1.0, float(ttdb_stored_bytes)), 0.01) if include_sections else ttdb_compression_ratio,
		"save_s": snappedf(save_s, 0.001),
		"load_s": snappedf(load_s, 0.001),
		"load_ms": snappedf(load_s * 1000.0, 0.1),
		"pass_utf8_le_25mib": (utf8_mib <= 25.0) if include_sections else null,
		"pass_utf8_le_45mib": (utf8_mib <= 45.0) if include_sections else null,
		"pass_gzip_le_12mib": ttdb_stored_mib <= 12.0,
		"pass_ttdb_stored_le_25mib": ttdb_stored_mib <= 25.0,
		"pass_load_le_2s": load_s <= 2.0,
		"sections_computed": include_sections,
		"sections_bytes": sections_bytes,
		"other_detail_bytes": other_detail,
	}


static func _clean_param_keys_sig(params: Dictionary) -> String:
	if params.is_empty():
		return "OK:"
	var keys: Array = []
	for k in params:
		var v: Variant = params[k]
		if not (v is String):
			return ""
		var vs: String = v as String
		if vs.is_empty() or vs.find("{") >= 0 or vs.find("[") >= 0 or vs.find("MISSING:") >= 0:
			return ""
		keys.append(k as String if k is String else str(k))
	keys.sort()
	return "OK:" + ",".join(keys)


static func _has_non_empty_array(d: Dictionary, key: String) -> bool:
	var v: Variant = d.get(key, null)
	return v is Array and not (v as Array).is_empty()


static func _has_ghost_token(text: String, token_re: RegEx) -> bool:
	return text.find("[MISSING:") >= 0 or (text.find("{") >= 0 and token_re.search(text) != null)


static func _capture_ratings_diag(session: GameSession) -> Dictionary:
	if session == null or session.ratings == null or not session.ratings.has_method("last_batch_diag"):
		return {}
	var diag_v: Variant = session.ratings.call("last_batch_diag")
	return (diag_v as Dictionary).duplicate(true) if diag_v is Dictionary else {}


static func _capture_ratings_completed_diag(session: GameSession) -> Dictionary:
	if session == null or session.ratings == null or not session.ratings.has_method("last_completed_batch_diag"):
		return {}
	var diag_v: Variant = session.ratings.call("last_completed_batch_diag")
	return (diag_v as Dictionary).duplicate(true) if diag_v is Dictionary else {}


static func _check_ghost_text(
	ev: Dictionary,
	loc_en: RefCounted,
	loc_vi: RefCounted,
	token_re: RegEx,
	clean_shape_cache: Dictionary = {},
	cache_stats: Dictionary = {},
	pre_etype: String = "",
	pre_data: Variant = null
) -> Array:
	var issues: Array = []
	var eid_v: Variant = ev.get("id", "")
	var eid: String = eid_v as String if eid_v is String else str(eid_v)
	var etype: String = pre_etype
	if etype == "":
		var et_v: Variant = ev.get("type", "")
		etype = et_v as String if et_v is String else str(et_v)
	var raw_text_v: Variant = ev.get("text", "")
	var raw_text: String = raw_text_v as String if raw_text_v is String else str(raw_text_v)
	var raw_clean: bool = true
	if not raw_text.is_empty() and _has_ghost_token(raw_text, token_re):
		raw_clean = false
		issues.append({"eid": eid, "type": etype, "locale": "raw", "sample": raw_text.left(140)})

	var has_d: bool = false
	var d: Dictionary = {}
	if pre_data is Dictionary:
		has_d = true
		d = pre_data as Dictionary
	else:
		var d_v: Variant = ev.get("data", null)
		has_d = d_v is Dictionary
		if has_d:
			d = d_v as Dictionary
	var tk_raw_v: Variant = ev.get("text_key", d.get("text_key", "") if has_d else "")
	var tk_raw: String = tk_raw_v as String if tk_raw_v is String else str(tk_raw_v)
	var tk: String = tk_raw
	if not tk_raw.is_empty():
		var t0: int = tk_raw.unicode_at(0)
		var t1: int = tk_raw.unicode_at(tk_raw.length() - 1)
		if t0 <= 32 or t0 >= 127 or t1 <= 32 or t1 >= 127:
			tk = tk_raw.strip_edges()
	var can_cache_shape: bool = false
	var param_sig: String = ""
	if raw_clean and tk != "":
		var has_suffixes: bool = (
			_has_non_empty_array(ev, "text_suffixes")
			or _has_non_empty_array(ev, "text_suffix_keys")
			or (has_d and (_has_non_empty_array(d, "text_suffixes") or _has_non_empty_array(d, "text_suffix_keys")))
		)
		var l10n_domain: String = str(ev.get("l10n_domain", d.get("l10n_domain", "") if has_d else "")).strip_edges()
		var is_swe: bool = has_d and str(d.get("scripted_event_id", "")).strip_edges() != ""
		var is_cl: bool = has_d and bool(d.get("cast_life", false))
		var authored_id: String = str(d.get("id", "")).strip_edges() if has_d else ""
		if not has_suffixes and l10n_domain == "" and not is_swe and not is_cl and authored_id == "":
			var raw_params_v: Variant = ev.get("text_params", d.get("text_params", {}) if has_d else {})
			if raw_params_v is Dictionary:
				param_sig = _clean_param_keys_sig(raw_params_v as Dictionary)
				can_cache_shape = param_sig != ""

	var base_shape_key: String = (etype + "\t" + tk + "\t" + param_sig) if can_cache_shape else ""
	var cached_mask: int = int(clean_shape_cache.get(base_shape_key, 0)) if can_cache_shape else 0
	var track_stats: bool = not cache_stats.is_empty()
	if can_cache_shape and cached_mask == 3:
		if track_stats:
			cache_stats["hits"] = int(cache_stats.get("hits", 0)) + 2
		return issues

	var is_arc_tk: bool = has_d and tk.begins_with("npc_emergent_arcs.")
	var arc_parts: PackedStringArray = tk.split(".") if is_arc_tk else PackedStringArray()
	for loc_i in 2:
		var loc_bit: int = 1 if loc_i == 0 else 2
		if can_cache_shape and (cached_mask & loc_bit) != 0:
			if track_stats:
				cache_stats["hits"] = int(cache_stats.get("hits", 0)) + 1
			continue

		var code: String = "en" if loc_i == 0 else "vi"
		var loc_inst: RefCounted = loc_en if loc_i == 0 else loc_vi
		var locale_clean: bool = true
		var rendered: String = str(loc_inst.call("render_chronicle", ev))
		if _has_ghost_token(rendered, token_re):
			locale_clean = false
			issues.append({"eid": eid, "type": etype, "locale": code + ":chronicle", "sample": rendered.left(140)})

		if is_arc_tk and arc_parts.size() >= 3:
			var tpl: String = str(loc_inst.call("resolve_optional_data", arc_parts[0], arc_parts[1], arc_parts[2]))
			if tpl.is_empty() or tpl.find("[MISSING:") >= 0:
				locale_clean = false
				issues.append({"eid": eid, "type": etype, "locale": code + ":arc_key", "sample": "missing:" + tk})
			else:
				var params_v: Variant = d.get("text_params", {})
				var params: Dictionary = params_v as Dictionary if params_v is Dictionary else {}
				var sub: String = str(loc_inst.call("substitute_tokens", tpl, params))
				if _has_ghost_token(sub, token_re):
					locale_clean = false
					issues.append({"eid": eid, "type": etype, "locale": code + ":arc_sub", "sample": sub.left(140)})

		if can_cache_shape and locale_clean:
			cached_mask |= loc_bit
			clean_shape_cache[base_shape_key] = cached_mask
			if track_stats:
				cache_stats["stores"] = int(cache_stats.get("stores", 0)) + 1
	return issues


static func _prefix_stem(text: String, max_words: int = 3) -> String:
	var n: int = text.length()
	if n == 0:
		return ""
	# Match exact separator set of original `.replace()` chain + `.split(" ", false)`:
	# ' '(32), ','(44), ';'(59), ':'(58), '—'(8212), '.'(46), '('(40), ')'(41).
	if max_words == 3:
		var w0: String = ""
		var w1: String = ""
		var w2: String = ""
		var wc: int = 0
		var ws3: int = -1
		for i in n:
			var c3: int = text.unicode_at(i)
			var is_sep3: bool = (
				c3 == 32 or c3 == 44 or c3 == 59 or c3 == 58
				or c3 == 8212 or c3 == 46 or c3 == 40 or c3 == 41
			)
			if is_sep3:
				if ws3 >= 0:
					var tok: String = text.substr(ws3, i - ws3).to_lower()
					if wc == 0:
						w0 = tok
						wc = 1
					elif wc == 1:
						w1 = tok
						wc = 2
					else:
						w2 = tok
						return w0 + " " + w1 + " " + w2
					ws3 = -1
			elif ws3 < 0:
				ws3 = i
		if ws3 >= 0:
			var tail_tok: String = text.substr(ws3, n - ws3).to_lower()
			if wc == 0:
				return tail_tok
			if wc == 1:
				return w0 + " " + tail_tok
			return w0 + " " + w1 + " " + tail_tok
		if wc == 0:
			return ""
		if wc == 1:
			return w0
		return w0 + " " + w1
	var take := PackedStringArray()
	var word_start: int = -1
	for i in n:
		var c: int = text.unicode_at(i)
		var is_sep: bool = (
			c == 32 or c == 44 or c == 59 or c == 58
			or c == 8212 or c == 46 or c == 40 or c == 41
		)
		if is_sep:
			if word_start >= 0:
				take.append(text.substr(word_start, i - word_start).to_lower())
				if take.size() >= max_words:
					return " ".join(take)
				word_start = -1
		elif word_start < 0:
			word_start = i
	if word_start >= 0:
		take.append(text.substr(word_start, n - word_start).to_lower())
	return " ".join(take)


static func _shannon_entropy_bits(counts: Dictionary, total: int) -> float:
	if total <= 1:
		return 0.0
	var h: float = 0.0
	var tot_f: float = float(total)
	var log2_v: float = log(2.0)
	for ck in counts:
		var p: float = float(counts[ck]) / tot_f
		if p > 0.0:
			h -= p * (log(p) / log2_v)
	return h


static func _normalized_shannon_entropy(counts: Dictionary, total: int) -> float:
	if total <= 1:
		return 1.0
	var log2_total: float = log(float(total)) / log(2.0)
	if log2_total <= 0.0:
		return 1.0
	return _shannon_entropy_bits(counts, total) / log2_total


static func _measure_prose_corpus(headlines: Array, masked_headlines: Array = []) -> Dictionary:
	var n: int = headlines.size()
	var use_masked: bool = masked_headlines.size() == n and n > 0
	if n <= 1:
		return {
			"n": n,
			"name_masked": use_masked,
			"unique_headlines": n,
			"unique_stems": n,
			"h_headline": 1.0,
			"h_stem": 1.0,
			"h_stem_bits": 0.0,
			"h_stem_evenness": 1.0,
			"h_stem_2500": 1.0,
			"top10_stem_share": 0.0,
			"top10_stem_pct": 0.0,
			"top10_stems": [],
			"exact_dup_share": 0.0,
			"exact_dup_pct": 0.0,
			"pass_entropy_ge_0_85": true,
			"pass_top10_stem_le_0_08": true,
			"pass_exact_dup_le_0_015": true,
		}
	var exact_counts: Dictionary = {}
	var stem_counts: Dictionary = {}
	var slice_counts: Dictionary = {}
	var use_slice: bool = n > 2500
	var next_si: int = 0
	var next_idx_s: int = 0 if use_slice else -1
	for i in n:
		var hv: Variant = headlines[i]
		var h: String = hv as String if hv is String else str(hv)
		exact_counts[h] = int(exact_counts.get(h, 0)) + 1
		var stem_src: String = h
		if use_masked:
			var mv: Variant = masked_headlines[i]
			stem_src = mv as String if mv is String else str(mv)
		var stem: String = _prefix_stem(stem_src, 3)
		stem_counts[stem] = int(stem_counts.get(stem, 0)) + 1
		if use_slice:
			while i == next_idx_s:
				slice_counts[stem] = int(slice_counts.get(stem, 0)) + 1
				next_si += 1
				next_idx_s = int(floorf(float(next_si) * float(n) / 2500.0)) if next_si < 2500 else -1

	var h_headline: float = _normalized_shannon_entropy(exact_counts, n)
	var h_stem_bits: float = _shannon_entropy_bits(stem_counts, n)
	var h_stem_evenness: float = (
		h_stem_bits / (log(float(stem_counts.size())) / log(2.0))
		if stem_counts.size() > 1
		else 0.0
	)
	var h_stem_2500: float = _normalized_shannon_entropy(slice_counts, 2500) if use_slice else _normalized_shannon_entropy(stem_counts, n)
	var h_stem: float = h_stem_2500

	var top_stems: Array[String] = []
	var top_counts: Array[int] = []
	for sk_raw in stem_counts:
		var sk: String = sk_raw as String if sk_raw is String else str(sk_raw)
		var sc: int = int(stem_counts[sk_raw])
		if top_counts.size() == 10:
			var min_c: int = top_counts[9]
			if sc < min_c or (sc == min_c and sk >= top_stems[9]):
				continue
		var ins_pos: int = top_counts.size()
		while ins_pos > 0:
			var prev_c: int = top_counts[ins_pos - 1]
			if sc > prev_c or (sc == prev_c and sk < top_stems[ins_pos - 1]):
				ins_pos -= 1
			else:
				break
		top_counts.insert(ins_pos, sc)
		top_stems.insert(ins_pos, sk)
		if top_counts.size() > 10:
			top_counts.pop_back()
			top_stems.pop_back()
	var top10_sum: int = 0
	var top10_list: Array = []
	var n_f: float = float(n)
	for idx in top_counts.size():
		var c_top: int = top_counts[idx]
		top10_sum += c_top
		top10_list.append({
			"stem": top_stems[idx],
			"count": c_top,
			"share_pct": snappedf(100.0 * float(c_top) / n_f, 0.01),
		})

	var top10_share: float = float(top10_sum) / float(n)
	var dup_share: float = float(n - exact_counts.size()) / float(n)
	return {
		"n": n,
		"name_masked": use_masked,
		"unique_headlines": exact_counts.size(),
		"unique_stems": stem_counts.size(),
		"h_headline": snappedf(h_headline, 0.0001),
		"h_stem": snappedf(h_stem, 0.0001),
		"h_stem_bits": snappedf(h_stem_bits, 0.001),
		"h_stem_evenness": snappedf(h_stem_evenness, 0.0001),
		"h_stem_2500": snappedf(h_stem_2500, 0.0001),
		"top10_stem_share": snappedf(top10_share, 0.0001),
		"top10_stem_pct": snappedf(top10_share * 100.0, 0.01),
		"top10_stems": top10_list,
		"exact_dup_share": snappedf(dup_share, 0.0001),
		"exact_dup_pct": snappedf(dup_share * 100.0, 0.01),
		"pass_entropy_ge_0_85": h_headline >= 0.85 and h_stem >= 0.85 and h_stem_evenness >= 0.85 and stem_counts.size() >= 250,
		"pass_top10_stem_le_0_08": top10_share <= 0.08,
		"pass_exact_dup_le_0_015": dup_share <= 0.015,
	}


static func _resolve_prose_place_sect_names(
	ev: Dictionary,
	db: WorldDB,
	place_name_cache: Dictionary,
	sect_name_cache: Dictionary,
	pre_data: Variant = null,
	pre_slots: Variant = null
) -> Array:
	var data_d: Dictionary = {}
	if pre_data is Dictionary:
		data_d = pre_data as Dictionary
	else:
		var data_v: Variant = ev.get("data", null)
		if data_v is Dictionary:
			data_d = data_v as Dictionary
	var slots: Dictionary = {}
	if pre_slots is Dictionary:
		slots = pre_slots as Dictionary
	else:
		var prose_v: Variant = data_d.get("prose", null)
		if prose_v is Dictionary:
			var sl_v: Variant = (prose_v as Dictionary).get("slots", null)
			if sl_v is Dictionary:
				slots = sl_v as Dictionary
	var place_id_v: Variant = slots.get("place_id", "")
	var place_id: String = (place_id_v as String if place_id_v is String else str(place_id_v)).strip_edges()
	if place_id.is_empty():
		var pl_v: Variant = ev.get("places", null)
		if pl_v is Array and not (pl_v as Array).is_empty():
			var pl0_v: Variant = (pl_v as Array)[0]
			place_id = (pl0_v as String if pl0_v is String else str(pl0_v)).strip_edges()
	var sect_id_v: Variant = slots.get("sect_id", data_d.get("sect_id", ""))
	var sect_id: String = (sect_id_v as String if sect_id_v is String else str(sect_id_v)).strip_edges()
	var place_name_v: Variant = slots.get("place", "")
	var place_name: String = (place_name_v as String if place_name_v is String else str(place_name_v)).strip_edges()
	if place_name.is_empty() and place_id != "" and db != null:
		if place_name_cache.has(place_id):
			place_name = place_name_cache[place_id] as String
		else:
			var prec: Dictionary = db.peek_record("places", place_id)
			place_name = str(prec.get("name", "")).strip_edges()
			place_name_cache[place_id] = place_name
	var sect_name_v: Variant = slots.get("sect", "")
	var sect_name: String = (sect_name_v as String if sect_name_v is String else str(sect_name_v)).strip_edges()
	if sect_name.is_empty() and sect_id != "" and db != null:
		if sect_name_cache.has(sect_id):
			sect_name = sect_name_cache[sect_id] as String
		else:
			var srec: Dictionary = db.peek_record("sects", sect_id)
			sect_name = str(srec.get("name", "")).strip_edges()
			sect_name_cache[sect_id] = sect_name
	return [place_name, sect_name]


static func _check_prose_grammar_lint(
	text: String,
	locale: String,
	comp_id: String,
	ev: Dictionary,
	db: WorldDB,
	masked_text: String = "",
	place_name_cache: Dictionary = {},
	sect_name_cache: Dictionary = {},
	pre_resolved_names: Variant = null
) -> String:
	var tlen: int = text.length()
	if tlen == 0:
		return ""
	var c0: int = text.unicode_at(0)
	var cl: int = text.unicode_at(tlen - 1)
	var trimmed: String = text if (c0 > 32 and c0 < 127 and cl > 32 and cl < 127) else text.strip_edges()
	if trimmed.is_empty():
		return ""
	# 1. Explicit VI bare-particle check (zero broken "Càng <Name>", "Đích <Name>", "Vừa <Name>", etc.).
	# Check the name-masked headline when supplied so legitimate Vietnamese NPC surnames (`Đoạn`, `Lại`, etc.)
	# at sentence start (`<NAME> ...`) are not falsely flagged while genuine bare-particle frames (`Đoạn <NAME>`)
	# are still strictly caught.
	if locale == "vi":
		var lead_src: String = trimmed
		var mlen: int = masked_text.length()
		if mlen > 0:
			var mc0: int = masked_text.unicode_at(0)
			var mcl: int = masked_text.unicode_at(mlen - 1)
			lead_src = masked_text if (mc0 > 32 and mc0 < 127 and mcl > 32 and mcl < 127) else masked_text.strip_edges()
			if lead_src.is_empty():
				lead_src = trimmed
		var ln: int = lead_src.length()
		var w0_start: int = -1
		var w0_end: int = ln
		for li in ln:
			var lc: int = lead_src.unicode_at(li)
			# Exact separator set: ' '(32), ','(44), ':'(58), ';'(59).
			if lc == 32 or lc == 44 or lc == 58 or lc == 59:
				if w0_start >= 0:
					w0_end = li
					break
			elif w0_start < 0:
				w0_start = li
		if w0_start >= 0:
			var w0: String = lead_src.substr(w0_start, w0_end - w0_start)
			if _VI_FORBIDDEN_BARE_PARTICLES.has(w0.to_lower()):
				return "vi_bare_particle:" + w0
	# 2. Explicit double-location / double-sect check (strictly <= 1 location/sect phrase per headline).
	if comp_id != "ruin_formed" and comp_id != "great_power_shift":
		var names_pair: Array = (
			pre_resolved_names as Array
			if pre_resolved_names is Array and (pre_resolved_names as Array).size() >= 2
			else _resolve_prose_place_sect_names(ev, db, place_name_cache, sect_name_cache)
		)
		var place_name: String = names_pair[0] as String if names_pair[0] is String else str(names_pair[0])
		var sect_name: String = names_pair[1] as String if names_pair[1] is String else str(names_pair[1])
		var has_place: bool = false
		var p_len: int = place_name.length()
		if p_len >= 3:
			var p_pos: int = trimmed.find(place_name)
			if p_pos >= 0:
				if trimmed.find(place_name, p_pos + p_len) >= 0:
					return "double_place:" + place_name
				has_place = true
		var has_sect: bool = false
		var s_len: int = sect_name.length()
		if s_len >= 3:
			var s_pos: int = trimmed.find(sect_name)
			if s_pos >= 0:
				if trimmed.find(sect_name, s_pos + s_len) >= 0:
					return "double_sect:" + sect_name
				has_sect = true
		if (
			has_place
			and has_sect
			and place_name != sect_name
			and not place_name.contains(sect_name)
			and not sect_name.contains(place_name)
		):
			return "double_location_and_sect:%s+%s" % [place_name, sect_name]
	return ""


static func _check_prose_line_hygiene(text: String, _token_re: RegEx, raw_id_re: RegEx) -> String:
	if text.is_empty():
		return "empty"
	var c0: int = text.unicode_at(0)
	if (c0 <= 32 or c0 >= 127) and text.strip_edges().is_empty():
		return "empty"
	if text.contains("[MISSING:"):
		return "missing_key"
	if text.contains("{") or text.contains("}"):
		return "unfilled_token"
	if text.contains("_") and raw_id_re.search(text) != null:
		return "raw_id_leak"
	return ""


static func _person_forged_item_name(p: Dictionary) -> String:
	var nm: String = str(p.get("signature_forged_item_name", "")).strip_edges()
	if nm == "":
		nm = str(p.get("milestone_forged_name", "")).strip_edges()
	return nm


## Extracts `realm_index` from either top-level `ev["data"]["realm_index"]` or
## `ev["data"]["text_params"]["realm_index"]` (matching `WorldTickerDemographics.log_event`).
static func _extract_ev_realm_index(ev: Dictionary) -> int:
	var data_v: Variant = ev.get("data", null)
	if not (data_v is Dictionary):
		return -1
	var data_d: Dictionary = data_v as Dictionary
	if data_d.has("realm_index"):
		return int(data_d.get("realm_index", -1))
	var tp_v: Variant = data_d.get("text_params", null)
	if tp_v is Dictionary and (tp_v as Dictionary).has("realm_index"):
		return int((tp_v as Dictionary).get("realm_index", -1))
	return -1


static func _extract_ev_from_realm_index(ev: Dictionary) -> int:
	var data_v: Variant = ev.get("data", null)
	if not (data_v is Dictionary):
		return 3
	var data_d: Dictionary = data_v as Dictionary
	if data_d.has("from_realm_index"):
		return int(data_d.get("from_realm_index", 3))
	var tp_v: Variant = data_d.get("text_params", null)
	if tp_v is Dictionary and (tp_v as Dictionary).has("from_realm_index"):
		return int((tp_v as Dictionary).get("from_realm_index", 3))
	return 3


static func _is_ht_ascension_event(ev: Dictionary) -> bool:
	var etype: String = str(ev.get("type", ""))
	if etype == "ht_ascended":
		return true
	if etype == "tick_breakthrough" or etype == "realm_breakthrough" or etype == "breakthrough":
		return _extract_ev_realm_index(ev) == 4 and _extract_ev_from_realm_index(ev) < 4
	return false


static func _extract_ht_ascension_pid(ev: Dictionary, fallback_id: String = "") -> String:
	var data_v: Variant = ev.get("data", null)
	var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	var tp_v: Variant = data_d.get("text_params", null)
	var tp_d: Dictionary = tp_v as Dictionary if tp_v is Dictionary else {}
	var pid: String = str(data_d.get("person_id", tp_d.get("person_id", tp_d.get("a", "")))).strip_edges()
	if pid != "":
		return pid
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array and not (ppl_v as Array).is_empty():
		return str((ppl_v as Array)[0]).strip_edges()
	return fallback_id


## Filters out any beat seasons strictly after the character's death season so post-death
## memorial/scripted references can never inflate alive life-beat gaps.
static func _filter_alive_turn_seasons(turns: Array, death_end_s: int) -> Array:
	var out: Array = []
	for raw_s in turns:
		var sv: int = int(raw_s)
		if death_end_s >= 0 and sv > death_end_s:
			continue
		out.append(sv)
	return out


static func _has_vi_diacritic_leak_in_en(en_txt: String, proper_nouns: Array = []) -> bool:
	var work: String = en_txt
	for raw_pn in proper_nouns:
		var pn: String = str(raw_pn).strip_edges()
		if pn.length() >= 2:
			work = work.replace(pn, " ")
	for allowed_phrase in _VI_EN_ALLOWED_PHRASES:
		work = work.replace(allowed_phrase, " ")
	var low_work: String = work.to_lower()
	for leak_tok in _VI_REALM_AND_PROSE_LEAK_TOKENS:
		if low_work.contains(leak_tok):
			return true
	# Catch untranslated Vietnamese Dao names while EXCLUDING personal given names ending in Dao/Đạo
	# (e.g. "Kỷ Dao's stolen forms", "Trần Đạo", "the Elder Kỷ Dao").
	if _re_vi_dao == null:
		_re_vi_dao = RegEx.new()
		_re_vi_dao.compile(
			"\\b[Tt]he\\s+(?:(?!(?:Elder|Master|Lord|Lady|Brother|Sister|Senior|Junior|Patriarch|Sect)\\s+)[A-ZĐÂĂÊÔƠƯÁÀẢÃẠẤẦẨẪẬẮẰẲẴẶÉÈẺẼẸẾỀỂỄỆÍÌỈĨỊÓÒỎÕỌỐỒỔỖỘỚỜỞỠỢÚÙỦŨỤỨỪỬỮỰÝỲỶỸỴ]\\S*\\s+){0,3}\\S*["
			+ _VI_DAO_CHARS
			+ "]\\S*\\s+(?:[Dd]ao|[Đđ]ạo)\\b"
		)
	if _re_vi_dao_of == null:
		_re_vi_dao_of = RegEx.new()
		_re_vi_dao_of.compile("\\b(?:dao|đạo)\\s+of\\s+\\S*[" + _VI_DAO_CHARS + "]\\S*")
	if _re_vi_dao_multi == null:
		_re_vi_dao_multi = RegEx.new()
		_re_vi_dao_multi.compile(
			"\\b(?:cân\\s+bằng|quy\\s+ẩn|âm\\s+dương|hồng\\s+trần|nhân\\s+quả|luân\\s+hồi|sinh\\s+tử|vô\\s+tình|vô\\s+vi|hỗn\\s+độn|càn\\s+khôn|ngũ\\s+hành|ẩn\\s+dật|ân\\s+oán|trấn\\s+hồn)\\s+(?:dao|đạo)\\b"
		)
	if _re_vi_dao.search(work) != null or _re_vi_dao_of.search(low_work) != null or _re_vi_dao_multi.search(low_work) != null:
		return true
	var cur_word: String = ""
	var n: int = work.length()
	for i in range(n + 1):
		var ch: String = work.substr(i, 1) if i < n else " "
		var is_sep: bool = (
			ch == " " or ch == "\t" or ch == "\n" or ch == "," or ch == "." or ch == ";"
			or ch == ":" or ch == "!" or ch == "?" or ch == "(" or ch == ")" or ch == "["
			or ch == "]" or ch == "\"" or ch == "'" or ch == "—" or ch == "–" or ch == "-"
			or ch == "/" or ch == "·"
		)
		if not is_sep:
			cur_word += ch
		elif cur_word != "":
			var first_ch: String = cur_word.substr(0, 1)
			var is_lower_start: bool = first_ch == first_ch.to_lower() and first_ch != first_ch.to_upper()
			if is_lower_start and not _VI_EN_ALLOWED_LOANWORDS.has(cur_word.to_lower()):
				for ci in cur_word.length():
					if _VI_LOWER_DIACRITICS.contains(cur_word.substr(ci, 1)):
						return true
			cur_word = ""
	return false


## Widened EN semicolon-fragment detector (Cycle 10): flags ANY `; ` followed by a non-clause
## fragment (`; tending...`, `; guided by...`, `; quietly turning...`, `; with no clear victor.`)
## while allowing legitimate independent clauses (`; the elders agreed.`, `; peace held.`).
static func _has_en_semicolon_fragment(en_txt: String) -> String:
	if en_txt.is_empty() or not en_txt.contains("; "):
		return ""
	if _re_en_semi_ing == null:
		_re_en_semi_ing = RegEx.new()
		_re_en_semi_ing.compile(_EN_SEMICOLON_FRAG_ING_RE_PATTERN)
		_re_en_semi_gerund_cl = RegEx.new()
		_re_en_semi_gerund_cl.compile(_EN_SEMICOLON_GERUND_CLAUSE_RE_PATTERN)
		_re_en_semi_past = RegEx.new()
		_re_en_semi_past.compile(_EN_SEMICOLON_FRAG_PAST_RE_PATTERN)
		_re_en_semi_adv = RegEx.new()
		_re_en_semi_adv.compile(_EN_SEMICOLON_FRAG_ADVERB_RE_PATTERN)
		_re_en_semi_prep = RegEx.new()
		_re_en_semi_prep.compile(_EN_SEMICOLON_FRAG_PREP_RE_PATTERN)
		_re_en_finite_verb = RegEx.new()
		_re_en_finite_verb.compile(_EN_FINITE_VERB_RE_PATTERN)

	var parts: PackedStringArray = en_txt.split("; ")
	for pi in range(1, parts.size()):
		var raw_seg: String = str(parts[pi]).strip_edges()
		# Bound segment at next sentence break or em-dash.
		for cut_tok in [". ", "! ", "? ", " — "]:
			var ci: int = raw_seg.find(cut_tok)
			if ci >= 0:
				raw_seg = raw_seg.left(ci).strip_edges()
		while raw_seg.ends_with(".") or raw_seg.ends_with("!") or raw_seg.ends_with("?"):
			raw_seg = raw_seg.substr(0, raw_seg.length() - 1).strip_edges()
		if raw_seg.is_empty():
			continue
		var low: String = raw_seg.to_lower()
		if _re_en_semi_ing.search(low) != null and _re_en_semi_gerund_cl.search(low) == null:
			return "semi_ing:" + raw_seg.left(48)
		if _re_en_semi_adv.search(low) != null:
			return "semi_adv_part:" + raw_seg.left(48)
		if _re_en_semi_past.search(low) != null:
			return "semi_past_part:" + raw_seg.left(48)
		if _re_en_semi_prep.search(low) != null and not low.contains(", ") and _re_en_finite_verb.search(low) == null:
			return "semi_prep_frag:" + raw_seg.left(48)
	return ""


static func _has_en_semicolon_participle(en_txt: String) -> bool:
	return not _has_en_semicolon_fragment(en_txt).is_empty()


static func _has_vi_slang_leak(vi_txt: String) -> bool:
	if vi_txt.is_empty():
		return false
	var low: String = vi_txt.to_lower()
	for tok in _VI_SLANG_LEAK_TOKENS:
		if low.contains(tok):
			# Exempt classical alchemy furnace ignition ("khai hỏa" paired with "luyện đan" / "đan lô").
			if tok == "khai hỏa" and (low.contains("luyện đan") or low.contains("đan lô")):
				continue
			return true
	return false


static func _has_en_double_through(en_txt: String) -> bool:
	if en_txt.is_empty() or en_txt.to_lower().count("through") < 2:
		return false
	if _re_en_double_through == null:
		_re_en_double_through = RegEx.new()
		_re_en_double_through.compile(_EN_DOUBLE_THROUGH_RE_PATTERN)
	return _re_en_double_through.search(en_txt.to_lower()) != null


static func _has_en_chained_dash_participles(en_txt: String) -> bool:
	if en_txt.is_empty() or not en_txt.contains("—") or not en_txt.contains(","):
		return false
	if _re_en_chained_dash_part == null:
		_re_en_chained_dash_part = RegEx.new()
		_re_en_chained_dash_part.compile(_EN_CHAINED_DASH_PARTICIPLE_RE_PATTERN)
	return _re_en_chained_dash_part.search(en_txt.to_lower()) != null


static func _has_vi_cac_nguoi(vi_txt: String) -> bool:
	return not vi_txt.is_empty() and vi_txt.to_lower().contains("các người")


static func _has_vi_double_locative(vi_txt: String) -> bool:
	return not vi_txt.is_empty() and vi_txt.to_lower().contains("quanh vùng nơi")


static func _audit_en_micro_grammar(en_txt: String) -> Array[String]:
	var hits: Array[String] = []
	if en_txt.is_empty():
		return hits
	var low: String = en_txt.to_lower()
	if low.count("along") >= 2:
		if _re_en_double_along == null:
			_re_en_double_along = RegEx.new()
			_re_en_double_along.compile(_EN_DOUBLE_ALONG_RE_PATTERN)
		if _re_en_double_along.search(low) != null:
			hits.append("double_along")
	if low.count("responding") >= 2:
		if _re_en_double_responding == null:
			_re_en_double_responding = RegEx.new()
			_re_en_double_responding.compile(_EN_DOUBLE_RESPONDING_RE_PATTERN)
		if _re_en_double_responding.search(low) != null:
			hits.append("double_responding")
	if low.contains("hardly had"):
		if _re_en_hardly_had == null:
			_re_en_hardly_had = RegEx.new()
			_re_en_hardly_had.compile("\\bhardly had\\b")
			_re_en_when = RegEx.new()
			_re_en_when.compile("\\bwhen\\b")
		if _re_en_hardly_had.search(low) != null and _re_en_when.search(low) == null:
			hits.append("hardly_had_without_when")
	if low.contains("for their own"):
		if _re_en_for_their_own == null:
			_re_en_for_their_own = RegEx.new()
			_re_en_for_their_own.compile(_EN_FOR_THEIR_OWN_RE_PATTERN)
		if _re_en_for_their_own.search(low) != null:
			hits.append("for_their_own")
	if low.contains("of ruined abode"):
		if _re_en_of_ruined_abode == null:
			_re_en_of_ruined_abode = RegEx.new()
			_re_en_of_ruined_abode.compile(_EN_OF_RUINED_ABODE_RE_PATTERN)
		if _re_en_of_ruined_abode.search(low) != null:
			hits.append("of_ruined_abode")
	if low.contains("ruined ruined "):
		hits.append("double_ruined_prefix")
	return hits


static func _audit_coda_direction(ev: Dictionary, comp_id: String, en_txt: String, vi_txt: String, tmpl_meta: Dictionary = {}) -> String:
	var en_low: String = en_txt.to_lower()
	var vi_low: String = vi_txt.to_lower()
	var etype: String = str(ev.get("type", "")).strip_edges().to_lower()
	var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
	var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
	var sk: String = str(sl.get("kind", d.get("shift_kind", d.get("kind", "")))).strip_edges().to_lower()
	var is_ruin_or_macro: bool = (
		etype in ["ruin_formed", "ruin_deepened", "great_power_shift", "sect_shattered", "sect_schism"]
		or comp_id in ["ruin_formed", "ruin_deepened", "great_power_shift", "sect_shattered", "sect_schism"]
	)
	var is_decline_event: bool = (
		is_ruin_or_macro and sk in ["top6_exit", "exited_top6", "sect_demoted", "sect_shattered", "sect_fall", "sect_dissolution", "sect_schism", "fallen_great_sect"]
		or etype in ["ruin_formed", "ruin_deepened", "sect_shattered", "sect_schism", "tick_death", "tick_duel_kill", "npc_agency_death"]
	)
	var cdir: String = str(ev.get("coda_direction", tmpl_meta.get("coda_direction", ""))).strip_edges().to_lower()
	if is_decline_event and cdir == "positive":
		return "decline_with_positive_coda_tag"
	if is_decline_event:
		for pm in _POSITIVE_CODA_MARKERS:
			if en_low.contains(pm) or vi_low.contains(pm):
				return "decline_with_positive_coda:" + pm
	if is_ruin_or_macro:
		for mm in _PERSONAL_MORTALITY_CODA_MARKERS:
			if en_low.contains(mm) or vi_low.contains(mm):
				return "ruin_with_personal_mortality_coda:" + mm
	return ""


static func _audit_opener_scene(en_txt: String, vi_txt: String) -> String:
	var en_low: String = en_txt.to_lower()
	var vi_low: String = vi_txt.to_lower()
	var en_lead: String = en_low.left(90)
	var vi_lead: String = vi_low.left(90)
	var has_harbor: bool = false
	for hm in _HARBOR_OPENER_MARKERS:
		if en_lead.contains(hm) or vi_lead.contains(hm):
			has_harbor = true
			break
	if not has_harbor:
		return ""
	for im in _INTERIOR_GATE_MARKERS:
		if en_low.contains(im) or vi_low.contains(im):
			return "harbor_opener_vs_interior:" + im
	return ""


static func _extract_opener_clause(text: String) -> String:
	var s: String = text.strip_edges()
	if s.is_empty():
		return ""
	var sep_idx: int = -1
	for sep in [", ", ": ", " — "]:
		var idx: int = s.find(sep)
		if idx > 0 and idx < 68 and (sep_idx < 0 or idx < sep_idx):
			sep_idx = idx
	if sep_idx <= 0:
		return ""
	var lead: String = s.left(sep_idx).strip_edges().to_lower()
	var wc: int = lead.split(" ", false).size()
	if wc < 2 or wc > 10:
		return ""
	return lead


static func _extract_body_clause(text: String) -> String:
	var s: String = text.strip_edges()
	if s.is_empty():
		return ""
	# Strip opener lead-in (<= 10 words before comma/colon).
	var op: String = _extract_opener_clause(s)
	if not op.is_empty():
		var idx_c: int = s.find(", ")
		var idx_col: int = s.find(": ")
		var cut_at: int = -1
		if idx_c > 0 and idx_c < 68:
			cut_at = idx_c + 2
		if idx_col > 0 and idx_col < 68 and (cut_at < 0 or idx_col + 2 < cut_at):
			cut_at = idx_col + 2
		if cut_at > 0 and cut_at < s.length():
			s = s.substr(cut_at).strip_edges()
	# Strip trailing coda after em-dash or semicolon.
	var dash_i: int = s.rfind(" — ")
	var semi_i: int = s.rfind("; ")
	var tail_i: int = maxi(dash_i, semi_i)
	if tail_i > 16:
		s = s.left(tail_i).strip_edges()
	while s.ends_with(".") or s.ends_with("!") or s.ends_with("?"):
		s = s.substr(0, s.length() - 1).strip_edges()
	return s.to_lower()


static func _extract_template_ids_from_item(item: Dictionary, ev_fallback: Dictionary, loc_obj: RefCounted, locale_code: String, db: WorldDB) -> Dictionary:
	for k in ["template_ids", "prose_meta"]:
		var mv: Variant = item.get(k, null)
		if mv is Dictionary and not (mv as Dictionary).is_empty():
			return mv as Dictionary
	var d_v: Variant = ev_fallback.get("data", null)
	if d_v is Dictionary and _ProseComposer.has_composer_payload(ev_fallback):
		var pr_d: Dictionary = (d_v as Dictionary).get("prose", {}) as Dictionary if (d_v as Dictionary).get("prose") is Dictionary else {}
		var cid: String = str(pr_d.get("comp_id", "")).strip_edges()
		var sl: Dictionary = pr_d.get("slots", {}) as Dictionary if pr_d.get("slots") is Dictionary else {}
		var eid: String = str(ev_fallback.get("id", ev_fallback.get("event_id", "")))
		if cid != "":
			var prepared: Dictionary = _ProseComposer._prepare_event_slots(ev_fallback, db)
			var use_slots: Dictionary = prepared.get("slots", sl) as Dictionary if prepared.get("slots") is Dictionary else sl
			return _ProseComposer.compose_debug_indices(loc_obj, cid, use_slots, eid, locale_code)
	return {}


static func _template_ids_match(en_meta: Dictionary, vi_meta: Dictionary) -> bool:
	if en_meta.is_empty() and vi_meta.is_empty():
		return true
	if en_meta.is_empty() != vi_meta.is_empty():
		return false
	for sk in ["comp_id", "coda_direction"]:
		if en_meta.has(sk) or vi_meta.has(sk):
			if str(en_meta.get(sk, "")) != str(vi_meta.get(sk, "")):
				return false
	for k in [
		"echo_try",
		"grammar_idx",
		"opener_idx",
		"frame_bank_idx",
		"core_idx",
		"coda_idx",
		"coda_lead_idx",
		"inflect_idx",
		"cause_idx",
		"loc_rel_idx",
		"sect_rel_idx",
	]:
		if en_meta.has(k) or vi_meta.has(k):
			if int(en_meta.get(k, -999)) != int(vi_meta.get(k, -999)):
				return false
	return true


static func _hash_save_sections(session: GameSession) -> Dictionary:
	var out: Dictionary = {}
	if session == null or session.db == null:
		return out
	var doc: Dictionary = _SessionPersistence.to_dict(session, false)
	var db_d: Dictionary = doc.get("db", {}) as Dictionary if doc.get("db") is Dictionary else {}
	var tables: Dictionary = db_d.get("tables", {}) as Dictionary if db_d.get("tables") is Dictionary else {}
	var world_tbl: Dictionary = tables.get("world", {}) as Dictionary if tables.get("world") is Dictionary else {}
	var w_led: Dictionary = world_tbl.get(WorldLedgers.WORLD_ID, {}) as Dictionary if world_tbl.get(WorldLedgers.WORLD_ID) is Dictionary else {}
	for sec in _SAVE_HASH_SECTIONS:
		var sec_data: Variant = {}
		match sec:
			"lineages":
				sec_data = {
					"dao_lineages": w_led.get("dao_lineages", {}),
					"table": tables.get("lineages", {}),
				}
			"dynamic_ages":
				sec_data = {
					"active_era_id": w_led.get("active_era_id", ""),
					"dynamic_eras": w_led.get("dynamic_eras", []),
				}
			_:
				sec_data = tables.get(sec, {})
		var canon: Variant = GameSession._canonicalize_for_hash(sec_data)
		out[sec] = JSON.stringify(canon, "", true, true).sha256_text()
	var w_rest: Dictionary = world_tbl.duplicate(false)
	var w_led_rest: Dictionary = w_led.duplicate(false)
	w_led_rest.erase("dao_lineages")
	w_led_rest.erase("active_era_id")
	w_led_rest.erase("dynamic_eras")
	w_rest[WorldLedgers.WORLD_ID] = w_led_rest
	out["world_other"] = JSON.stringify(GameSession._canonicalize_for_hash(w_rest), "", true, true).sha256_text()
	# Include mortal player state, top-level session metadata, and ratings so mortal save/reload splits
	# NEVER report an empty `divergent_sections` list.
	var player_data: Variant = session.player.to_dict() if session.player != null else {}
	out["player"] = JSON.stringify(GameSession._canonicalize_for_hash(player_data), "", true, true).sha256_text()
	var sess_meta: Dictionary = {}
	var ratings_data: Dictionary = {}
	for dk in doc:
		var dks: String = str(dk)
		if dks == "db" or dks == "frontend":
			continue
		if dks.begins_with("rating_"):
			ratings_data[dks] = doc[dk]
		else:
			sess_meta[dks] = doc[dk]
	out["session_meta"] = JSON.stringify(GameSession._canonicalize_for_hash(sess_meta), "", true, true).sha256_text()
	out["ratings"] = JSON.stringify(GameSession._canonicalize_for_hash(ratings_data), "", true, true).sha256_text()
	return out


static func _compare_section_hashes(h_orig: Dictionary, h_reload: Dictionary) -> Dictionary:
	var per_eq: Dictionary = {}
	var divs: Array[String] = []
	var keys: Dictionary = {}
	for k in h_orig:
		keys[str(k)] = true
	for k in h_reload:
		keys[str(k)] = true
	var skeys: Array = keys.keys()
	skeys.sort()
	for sk in skeys:
		var ks: String = str(sk)
		var eq: bool = str(h_orig.get(ks, "")) == str(h_reload.get(ks, ""))
		per_eq[ks] = eq
		if not eq:
			divs.append(ks)
	return {
		"per_section_equal": per_eq,
		"divergent_sections": divs,
		"all_equal": divs.is_empty(),
	}


static func _pick_deterministic_4th_split(seed_v: int, preset_name: String, seasons: int, existing: Array[int]) -> int:
	if seasons < 640:
		return -1
	var lo: int = 220
	var hi: int = seasons - 24
	var span: int = maxi(1, hi - lo + 1)
	var raw_h: int = int(RngUtils.stable_hash("gate2_4th_split:%d:%s" % [seed_v, preset_name]))
	if raw_h < 0:
		raw_h = -raw_h
	var cand: int = lo + (raw_h % span)
	for _try in 40:
		var too_close: bool = false
		for ex in existing:
			if absi(cand - ex) < 20:
				too_close = true
				break
		if not too_close:
			return cand
		cand = lo + ((cand - lo + 29) % span)
	return -1


static func _audit_semantic_ledger(
	session: GameSession,
	db: WorldDB,
	chosen: Array[String],
	loc_en: RefCounted,
	loc_vi: RefCounted,
	end_year: int,
	cached_bios_en: Dictionary = {},
	cached_bios_vi: Dictionary = {}
) -> Dictionary:
	var subject_present_v: int = 0
	var tie_intro_v: int = 0
	var tech_forged_v: int = 0
	var motive_match_v: int = 0
	var barrier_realm_v: int = 0
	var sect_change_missing_ledger_v: int = 0
	var first_meeting_known_v: int = 0
	var bio_coda_dir_v: int = 0
	var samples: Array = []
	var people_tbl: Dictionary = db.table_view("people")
	var events_tbl: Dictionary = db.table_view("events")

	var add_sample := func(kind: String, pid: String, eid: String, detail: String) -> void:
		if samples.size() < 16:
			samples.append({"kind": kind, "pid": pid, "eid": eid, "detail": detail.left(160)})

	for pid in chosen:
		var p: Dictionary = people_tbl.get(pid, {}) as Dictionary if people_tbl.get(pid) is Dictionary else {}
		if p.is_empty():
			continue
		var pname: String = str(p.get("name", "")).strip_edges()
		var ledger_arr: Array = Array(p.get("life_ledger", [])) if p.get("life_ledger") is Array else []
		var bio_en: Dictionary = (
			cached_bios_en[pid] as Dictionary
			if cached_bios_en.has(pid)
			else _QueryChronicle.biography(session, pid, {
				"locale": "en", "loc": loc_en, "page": 1, "page_size": 200, "sort": "oldest",
			})
		)
		var bio_vi: Dictionary = (
			cached_bios_vi[pid] as Dictionary
			if cached_bios_vi.has(pid)
			else _QueryChronicle.biography(session, pid, {
				"locale": "vi", "loc": loc_vi, "page": 1, "page_size": 200, "sort": "oldest",
			})
		)
		var evs_en: Array = Array(bio_en.get("events", []))
		var evs_vi: Array = Array(bio_vi.get("events", []))
		var vi_by_id: Dictionary = {}
		for rvi in evs_vi:
			if rvi is Dictionary:
				var vd: Dictionary = rvi as Dictionary
				var vid: String = str(vd.get("id", vd.get("event_id", "")))
				if vid != "":
					vi_by_id[vid] = vd

		var introduced_partners: Dictionary = {}
		var known_others: Dictionary = {}
		var breakthrough_years: Array[int] = []
		var arc_motives_by_pair_season: Dictionary = {} # "partner:yr:sn" -> {eid, cause_key, text}
		var kill_motives_by_pair_season: Dictionary = {} # "partner:yr:sn" -> {eid, cause_key, text}

		# Pre-index life_ledger partner references (sorted by year, season) and kind->years
		# once per character to avoid O(events * ledger) rescans.
		var sorted_ledger_refs: Array = []
		var ledger_years_by_kind: Dictionary = {}
		for raw_le in ledger_arr:
			if raw_le is Dictionary:
				var le: Dictionary = raw_le as Dictionary
				var ly_k: int = int(le.get("y", le.get("year", 99999)))
				var ly_m: int = int(le.get("y", le.get("year", -9999)))
				var lsn_k: int = int(le.get("sn", le.get("season", 0)))
				var lk_s: String = str(le.get("kind", "")).strip_edges().to_lower()
				if lk_s != "":
					if not ledger_years_by_kind.has(lk_s):
						ledger_years_by_kind[lk_s] = [ly_m]
					else:
						(ledger_years_by_kind[lk_s] as Array).append(ly_m)
				for pk_l in _LEDGER_PARTNER_KEYS:
					var op_l: String = str(le.get(pk_l, "")).strip_edges()
					if op_l != "" and op_l != pid and _is_person_id_ref(op_l):
						sorted_ledger_refs.append([ly_k, lsn_k, op_l])
		sorted_ledger_refs.sort_custom(func(a: Array, b: Array) -> bool:
			var ya: int = int(a[0])
			var yb: int = int(b[0])
			if ya != yb:
				return ya < yb
			return int(a[1]) < int(b[1])
		)
		var ledger_cursor: int = 0
		var ledger_refs_n: int = sorted_ledger_refs.size()
		var prev_ey_l: int = -999999
		var prev_esn_l: int = -999999

		for ei in evs_en.size():
			var ev: Dictionary = evs_en[ei] as Dictionary
			var eid: String = str(ev.get("id", ev.get("event_id", "")))
			var etype: String = str(ev.get("type", "")).strip_edges().to_lower()
			var ey: int = int(ev.get("year", 0))
			var esn: int = int(ev.get("season", 0))
			var en_t: String = str(ev.get("text", "")).strip_edges()
			var vi_d: Dictionary = vi_by_id.get(eid, evs_vi[ei] if ei < evs_vi.size() else {}) as Dictionary
			var vi_t: String = str(vi_d.get("text", "")).strip_edges()
			var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
			var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
			var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
			var cid_ev: String = str(pr.get("comp_id", ""))
			var others: Array[String] = _extract_other_partner_ids_from_event(ev, pid)

			# Include earlier life_ledger partner references before checking first-meeting leaks.
			if ey < prev_ey_l or (ey == prev_ey_l and esn < prev_esn_l):
				ledger_cursor = 0
			prev_ey_l = ey
			prev_esn_l = esn
			while ledger_cursor < ledger_refs_n:
				var lref: Array = sorted_ledger_refs[ledger_cursor] as Array
				var ly_r: int = int(lref[0])
				var lsn_r: int = int(lref[1])
				if ly_r < ey or (ly_r == ey and lsn_r < esn):
					known_others[str(lref[2])] = true
					ledger_cursor += 1
				else:
					break

			# 1. subject_present (personal-subject beats only; exclude static multi-actor scripted chronicles & sect_succession where pid may be departed leader)
			var is_scripted_multi: bool = str(d.get("scripted_event_id", "")).strip_edges() != ""
			var is_personal_subject_type: bool = etype in [
				"milestone_climax", "arc_climax", "coloc_duel", "tick_duel", "tick_duel_kill",
				"tick_breakthrough", "realm_breakthrough", "marriage", "widowed", "divorced",
				"sworn_bond", "relic_forged", "forged_art", "lineage_founded", "trial",
			]
			if is_personal_subject_type and not is_scripted_multi and pname.length() >= 2 and not en_t.is_empty():
				var sub_ok: bool = en_t.contains(pname) and (vi_t.is_empty() or vi_t.contains(pname))
				if not sub_ok:
					subject_present_v += 1
					add_sample.call("subject_present", pid, eid, "%s missing in: %s" % [pname, en_t])

			# Collect breakthroughs for barrier_vs_realm_consistency
			if etype in ["tick_breakthrough", "realm_breakthrough", "breakthrough"]:
				breakthrough_years.append(ey)

			# 2. tie_introduced_before_end
			if etype == "tie_end":
				var tp_d: Dictionary = d.get("text_params", {}) as Dictionary if d.get("text_params") is Dictionary else {}
				var tk_any: String = str(sl.get("tie_kind", d.get("tie_kind", d.get("part", tp_d.get("tie_kind", tp_d.get("part", "")))))).strip_edges()
				if tk_any == "" and db != null and eid != "":
					var raw_te_v: Variant = events_tbl.get(eid, null)
					if raw_te_v is Dictionary:
						var raw_td_v: Variant = (raw_te_v as Dictionary).get("data", null)
						if raw_td_v is Dictionary:
							tk_any = str((raw_td_v as Dictionary).get("tie_kind", (raw_td_v as Dictionary).get("part", ""))).strip_edges()
				var en_te_low: String = en_t.to_lower()
				var has_named_bond_phrase: bool = (
					not en_te_low.contains("all ties between")
					and (
						en_te_low.contains("master and pupil")
						or en_te_low.contains("mentorship")
						or en_te_low.contains("teaching tie")
						or en_te_low.contains("scroll of instruction")
						or en_te_low.contains("correspondence")
						or en_te_low.contains("earthly tie")
						or en_te_low.contains("dao companion")
						or en_te_low.contains("sworn")
					)
				)
				var has_ctx: bool = tk_any != "" or has_named_bond_phrase
				var had_intro: bool = false
				for oid in others:
					if introduced_partners.has(oid):
						had_intro = true
						break
				if not others.is_empty() and not had_intro and not has_ctx:
					tie_intro_v += 1
					add_sample.call("tie_introduced_before_end", pid, eid, en_t)
			else:
				for oid2 in others:
					introduced_partners[oid2] = true

			# 3. technique_not_forged
			var en_low: String = en_t.to_lower()
			var vi_low: String = vi_t.to_lower()
			var has_tech_nm: bool = false
			for tsuf in _TECH_NAME_SUFFIX_TOKENS:
				if en_low.contains(tsuf) or vi_low.contains(tsuf):
					has_tech_nm = true
					break
			if has_tech_nm:
				for fverb in _FORGE_VERB_TOKENS:
					if en_low.contains(fverb) or vi_low.contains(fverb):
						tech_forged_v += 1
						add_sample.call("technique_not_forged", pid, eid, "%s :: %s" % [fverb, en_t])
						break

			# 4. Collect motives for same-season arc_climax + lethal duel
			var cause_k: String = str(d.get("cause_key", sl.get("cause_kind", sl.get("cause_key", d.get("motive", ""))))).strip_edges().to_lower()
			if etype == "arc_climax":
				for oid3 in others:
					arc_motives_by_pair_season["%s:%d:%d" % [oid3, ey, esn]] = {"eid": eid, "cause_key": cause_k, "text": en_low}
			elif etype == "tick_duel_kill" or (etype == "coloc_duel" and bool(d.get("lethal", false))):
				for oid4 in others:
					kill_motives_by_pair_season["%s:%d:%d" % [oid4, ey, esn]] = {"eid": eid, "cause_key": cause_k, "text": en_low}

			# 6. sect_change_missing_ledger (every join/defect/transfer/demote/promote event must match a life_ledger entry)
			if etype in ["sect_join", "sect_joined", "sect_defect", "sect_released", "sect_transfer", "sect_demoted", "demoted", "sect_promoted", "sect_promotion", "sect_elder"]:
				var match_kinds: Array[String] = []
				if etype in ["sect_join", "sect_joined", "sect_transfer"]:
					match_kinds = ["sect_join", "sect_joined", "sect_transfer"]
				elif etype in ["sect_defect", "sect_released"]:
					match_kinds = ["sect_defect", "sect_released", "sect_transfer"]
				elif etype in ["sect_demoted", "demoted"]:
					match_kinds = ["sect_demoted", "demoted", "sect_defect"]
				else:
					match_kinds = ["sect_promoted", "sect_promotion", "sect_elder", "sect_leader_changed", "sect_succession", "sect_defect"]
				var has_led_match: bool = false
				for mk_l in match_kinds:
					var yrs_v: Variant = ledger_years_by_kind.get(mk_l, null)
					if yrs_v is Array:
						for ly2_v in yrs_v as Array:
							if absi(int(ly2_v) - ey) <= 1:
								has_led_match = true
								break
					if has_led_match:
						break
				if not has_led_match:
					sect_change_missing_ledger_v += 1
					add_sample.call("sect_change_missing_ledger", pid, eid, "%s Y%d missing in life_ledger" % [etype, ey])

			# 7. first_meeting_with_known_other
			if not others.is_empty():
				var knows_any: bool = false
				for oid_fm in others:
					if known_others.has(oid_fm):
						knows_any = true
						break
				if knows_any:
					var fm_hit: String = ""
					for fme in _FIRST_MEETING_EN_MARKERS:
						if en_low.contains(fme):
							fm_hit = fme
							break
					if fm_hit == "":
						for fmv in _FIRST_MEETING_VI_MARKERS:
							if vi_low.contains(fmv):
								fm_hit = fmv
								break
					if fm_hit != "":
						first_meeting_known_v += 1
						add_sample.call("first_meeting_with_known_other", pid, eid, "%s :: %s" % [fm_hit, en_t])
				for oid_add in others:
					known_others[oid_add] = true

			# 8a. Coda direction mismatch across biography events
			var ev_cd_err: String = _audit_coda_direction(ev, cid_ev, en_t, vi_t, {})
			if ev_cd_err != "":
				bio_coda_dir_v += 1
				add_sample.call("character_bio_coda_direction_mismatch", pid, eid, "bio:%s :: %s" % [ev_cd_err, en_t])

		# 8b. Check CharacterWindow biography_v2 memories & active milestone directly in EN and VI!
		var b2_en: Dictionary = GameQuery.character_biography_v2(session, pid, {"loc": loc_en})
		var b2_vi: Dictionary = GameQuery.character_biography_v2(session, pid, {"loc": loc_vi})
		var mems_en: Array = Array(b2_en.get("memories", []))
		var mems_vi: Array = Array(b2_vi.get("memories", []))
		for mi in mems_en.size():
			var me: Dictionary = mems_en[mi] as Dictionary if mems_en[mi] is Dictionary else {}
			var mv: Dictionary = mems_vi[mi] as Dictionary if (mi < mems_vi.size() and mems_vi[mi] is Dictionary) else {}
			var mkind: String = str(me.get("kind", mv.get("kind", ""))).strip_edges().to_lower()
			var me_txt: String = ("%s %s %s %s" % [str(me.get("title", "")), str(me.get("summary", "")), str(me.get("text", "")), str(me.get("headline", ""))]).to_lower()
			var mv_txt: String = ("%s %s %s %s" % [str(mv.get("title", "")), str(mv.get("summary", "")), str(mv.get("text", "")), str(mv.get("headline", ""))]).to_lower()
			if _NON_DEATH_MEMORY_KINDS.has(mkind):
				for mm in _PERSONAL_MORTALITY_CODA_MARKERS:
					if me_txt.contains(mm) or mv_txt.contains(mm):
						bio_coda_dir_v += 1
						add_sample.call("character_bio_coda_direction_mismatch", pid, "mem:%d:%s" % [mi, mkind], "non_death_mortality:%s" % mm)
						break
			if _DECLINE_MEMORY_KINDS.has(mkind):
				for pm in _POSITIVE_CODA_MARKERS:
					if me_txt.contains(pm) or mv_txt.contains(pm):
						bio_coda_dir_v += 1
						add_sample.call("character_bio_coda_direction_mismatch", pid, "mem:%d:%s" % [mi, mkind], "decline_positive:%s" % pm)
						break

		# Check 4. motive_match_same_season
		for psk in arc_motives_by_pair_season:
			if not kill_motives_by_pair_season.has(psk):
				continue
			var am: Dictionary = arc_motives_by_pair_season[psk] as Dictionary
			var km: Dictionary = kill_motives_by_pair_season[psk] as Dictionary
			var ack: String = str(am["cause_key"])
			var kck: String = str(km["cause_key"])
			var mismatch: bool = (ack != "" and kck != "" and ack != kck)
			if not mismatch:
				var atxt: String = str(am["text"])
				var ktxt: String = str(km["text"])
				if (atxt.contains("long-brewing tensions") and ktxt.contains("tax tolls")) or (atxt.contains("blood grudge") and ktxt.contains("tax tolls")):
					mismatch = true
			if mismatch:
				motive_match_v += 1
				add_sample.call("motive_match_same_season", pid, "%s+%s" % [str(am["eid"]), str(km["eid"])], "arc=%s kill=%s" % [ack, kck])

		# Check 5. barrier_vs_realm_consistency
		for raw_ev2 in evs_en:
			var ev2: Dictionary = raw_ev2 as Dictionary
			var eid2: String = str(ev2.get("id", ev2.get("event_id", "")))
			var ey2: int = int(ev2.get("year", 0))
			var d2: Dictionary = ev2.get("data", {}) as Dictionary if ev2.get("data") is Dictionary else {}
			if bool(d2.get("partial_insight", false)) or str(d2.get("barrier_progress", "")).strip_edges().to_lower() == "partial_insight":
				continue
			var en2_low: String = str(ev2.get("text", "")).to_lower()
			if en2_low.contains("shattering a long-standing inner barrier") or en2_low.contains("shattered a long-standing inner barrier"):
				var advanced_soon: bool = false
				for by in breakthrough_years:
					if by >= ey2 and by <= ey2 + 2:
						advanced_soon = true
						break
				if not advanced_soon and (end_year - ey2) >= 2:
					barrier_realm_v += 1
					add_sample.call("barrier_vs_realm_consistency", pid, eid2, en2_low)

	var total_v: int = (
		subject_present_v
		+ tie_intro_v
		+ tech_forged_v
		+ motive_match_v
		+ barrier_realm_v
		+ sect_change_missing_ledger_v
		+ first_meeting_known_v
		+ bio_coda_dir_v
	)
	return {
		"audited_bios": chosen.size(),
		"subject_present_violations": subject_present_v,
		"tie_introduced_before_end_violations": tie_intro_v,
		"technique_not_forged_violations": tech_forged_v,
		"motive_match_same_season_violations": motive_match_v,
		"barrier_vs_realm_consistency_violations": barrier_realm_v,
		"sect_change_missing_ledger": sect_change_missing_ledger_v,
		"first_meeting_with_known_other": first_meeting_known_v,
		"character_bio_coda_direction_mismatch": bio_coda_dir_v,
		"total_violations": total_v,
		"pass_zero_violations": total_v == 0,
		"samples": samples,
	}


static func _check_orphaned_ripples(session: GameSession) -> int:
	if session == null or session.db == null:
		return 0
	var obs: Dictionary = session.observer_state()
	var log_arr: Array = Array(obs.get("intervention_log", []))
	var valid_ids: Dictionary = {}
	for raw_entry in log_arr:
		if raw_entry is Dictionary:
			var iv_id: String = str((raw_entry as Dictionary).get("intervention_id", "")).strip_edges()
			if iv_id != "":
				valid_ids[iv_id] = true
	var orphans: int = 0
	var ev_tbl: Dictionary = session.db.table_view("events")
	for raw_ev in ev_tbl.values():
		if raw_ev is Dictionary:
			var d: Dictionary = (raw_ev as Dictionary).get("data", {}) as Dictionary if (raw_ev as Dictionary).get("data") is Dictionary else {}
			var cref: String = str(d.get("cause_ref", "")).strip_edges()
			if cref.begins_with("div:") and not valid_ids.has(cref):
				orphans += 1
	return orphans


static func _hash_without_checkpoint_meta(session: GameSession) -> String:
	if session == null or session.db == null:
		return ""
	var doc: Dictionary = _SessionPersistence.to_dict(session, false)
	if doc.has("frontend"):
		doc.erase("frontend")
	var db_d: Dictionary = doc.get("db", {}) as Dictionary if doc.get("db") is Dictionary else {}
	var tables: Dictionary = db_d.get("tables", {}) as Dictionary if db_d.get("tables") is Dictionary else {}
	var world_tbl: Dictionary = tables.get("world", {}) as Dictionary if tables.get("world") is Dictionary else {}
	if world_tbl.has(GameSession.OBSERVER_STATE_RECORD_ID) and world_tbl[GameSession.OBSERVER_STATE_RECORD_ID] is Dictionary:
		var obs_c: Dictionary = (world_tbl[GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary).duplicate(false)
		obs_c.erase("divine_checkpoints")
		var w_c: Dictionary = world_tbl.duplicate(false)
		w_c[GameSession.OBSERVER_STATE_RECORD_ID] = obs_c
		var t_c: Dictionary = tables.duplicate(false)
		t_c["world"] = w_c
		var db_c: Dictionary = db_d.duplicate(false)
		db_c["tables"] = t_c
		var doc_c: Dictionary = doc.duplicate(false)
		doc_c["db"] = db_c
		doc = doc_c
	return GameSession.compute_dict_state_hash(doc)


static func _build_all_25_decree_specs(session: GameSession) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var gd: GameData = session.gd
	var db: WorldDB = session.db
	var places: Array = GameQuery.known_places(session)
	var place_id: String = str((places[0] as Dictionary).get("id", "")) if not places.is_empty() else ""
	var place_id_2: String = str((places[1] as Dictionary).get("id", place_id)) if places.size() >= 2 else place_id
	var _is_ruined_place := func(pr: Dictionary) -> bool:
		var st: String = str(pr.get("status", "")).strip_edges().to_lower()
		var rst: String = str(pr.get("ruin_status", "")).strip_edges().to_lower()
		return bool(pr.get("ruined", false)) or st == "ruined" or (rst != "" and rst != "none" and rst != "intact")
	var unoccupied_place_ids: Array[String] = []
	for raw_pl in places:
		if not (raw_pl is Dictionary):
			continue
		var plid: String = str((raw_pl as Dictionary).get("id", "")).strip_edges()
		if plid == "":
			continue
		var p_rec: Dictionary = db.peek_record("places", plid)
		var ptype: String = str(p_rec.get("type", "")).strip_edges().to_lower()
		if ptype == "sea" or bool(p_rec.get("impassable", false)) or bool(_is_ruined_place.call(p_rec)):
			continue
		if GodModeOps._place_has_active_sect_pure(db, plid) == "":
			unoccupied_place_ids.append(plid)
			if unoccupied_place_ids.size() >= 32:
				break
	if unoccupied_place_ids.is_empty():
		for raw_plk in db.table_view("places").keys():
			var plk: String = str(raw_plk)
			var p_rec2: Dictionary = db.peek_record("places", plk)
			var ptype2: String = str(p_rec2.get("type", "")).strip_edges().to_lower()
			if ptype2 == "sea" or bool(p_rec2.get("impassable", false)) or bool(_is_ruined_place.call(p_rec2)):
				continue
			if GodModeOps._place_has_active_sect_pure(db, plk) == "":
				unoccupied_place_ids.append(plk)
				if unoccupied_place_ids.size() >= 32:
					break
	var unoccupied_place_id: String = unoccupied_place_ids[0] if not unoccupied_place_ids.is_empty() else ""

	var npc_cands: Array = GameQuery.god_mode_picker_candidates(session, "npc", "", 160)
	var npc_ids: Array[String] = []
	var rich_npc_id: String = ""
	var rich_bal: float = -1.0
	var low_realm_npc_id: String = ""
	var injured_npc_id: String = ""
	for raw_n in npc_cands:
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		if bool(nd.get("is_player", false)):
			continue
		var nid: String = str(nd.get("id", "")).strip_edges()
		if nid == "":
			continue
		npc_ids.append(nid)
		var nrec: Dictionary = db.peek_record("people", nid)
		var bal: float = db.peek_purse(nid)
		if bal > rich_bal:
			rich_bal = bal
			rich_npc_id = nid
		if low_realm_npc_id == "" and int(nd.get("realm_index", 0)) < 4:
			low_realm_npc_id = nid
		if injured_npc_id == "" and (
			float(nrec.get("vitality", 1.0)) < 0.99
			or float(nrec.get("dan_doc", 0.0)) > 0.01
			or float(nrec.get("tam_ma", 0.0)) > 0.01
			or not GodModeOps._removable_health_traits_pure(nrec).is_empty()
		):
			injured_npc_id = nid
	var titans: Array = Array(GameQuery.find_characters(session, {"preset": "top_titans", "page": 0, "page_size": 5}).get("rows", []))
	var target_pid: String = str((titans[0] as Dictionary).get("id", "")) if not titans.is_empty() else (npc_ids[0] if not npc_ids.is_empty() else "")
	var alt_pid: String = npc_ids[1] if npc_ids.size() >= 2 else target_pid
	# Select a valid non-leader founder for `found_sect` so late-game Y1380 never picks an active sect leader.
	var active_leader_ids: Dictionary = {}
	for raw_sec_l in db.table_view("sects").values():
		if raw_sec_l is Dictionary:
			var srd: Dictionary = raw_sec_l as Dictionary
			if str(srd.get("status", "active")) != "fallen" and str(srd.get("status", "active")) != "shattered":
				var lid_s: String = str(srd.get("leader_id", "")).strip_edges()
				if lid_s != "":
					active_leader_ids[lid_s] = true
	var founder_pid: String = ""
	for cand_fid in npc_ids:
		if active_leader_ids.has(cand_fid):
			continue
		var frec: Dictionary = db.peek_record("people", cand_fid)
		if bool(frec.get("is_player", false)):
			continue
		var frank: String = str(frec.get("sect_rank", "")).strip_edges().to_lower()
		if frank in ["tong_chu", "mon_chu"]:
			continue
		var found_pl: String = ""
		for cand_pl in unoccupied_place_ids:
			if bool(GodModeOps.preview(session, "found_sect", {"founder_id": cand_fid, "place_id": cand_pl, "name": "Huyền Hư Tông", "kind": "minor", "alignment": "trung", "treasury": 10000}).get("ok", false)):
				found_pl = cand_pl
				break
		if found_pl != "":
			founder_pid = cand_fid
			unoccupied_place_id = found_pl
			break
	if founder_pid == "":
		founder_pid = alt_pid
	if rich_npc_id == "":
		rich_npc_id = target_pid
	if low_realm_npc_id == "":
		low_realm_npc_id = target_pid
	if injured_npc_id == "":
		injured_npc_id = target_pid

	var sect_cands: Array = GameQuery.god_mode_picker_candidates(session, "sect", "", 64)
	var sect_a: String = str((sect_cands[0] as Dictionary).get("id", "")) if sect_cands.size() >= 1 else ""
	var sect_b: String = str((sect_cands[1] as Dictionary).get("id", "")) if sect_cands.size() >= 2 else ""
	var shatter_sid: String = ""
	for i in range(sect_cands.size() - 1, -1, -1):
		var cand_id: String = str((sect_cands[i] as Dictionary).get("id", (sect_cands[i] as Dictionary).get("sect_id", ""))).strip_edges()
		if cand_id != "" and bool(GodModeOps.preview(session, "shatter_sect", {"sect_id": cand_id, "confirmed": true}).get("ok", false)):
			shatter_sid = cand_id
			break

	# Spawn item template (first valid non-unique artifact base / herb / material / pill).
	var spawn_tpl: String = ""
	var spawn_kind: String = ""
	if gd.registry.has_file("items_artifacts"):
		var bases_arr: Array = Array(gd.artifacts_file().get("bases", []))
		if not bases_arr.is_empty() and bases_arr[0] is Dictionary:
			spawn_tpl = str((bases_arr[0] as Dictionary).get("id", ""))
			spawn_kind = "artifact"
	if spawn_tpl == "" and gd.registry.has_file("items_herbs"):
		var h_list: Array = Array(gd.file("items_herbs").get("herbs", [])) if gd.file("items_herbs") is Dictionary else []
		if not h_list.is_empty() and h_list[0] is Dictionary:
			spawn_tpl = str((h_list[0] as Dictionary).get("id", ""))
			spawn_kind = "herb"
	if spawn_tpl == "" and not Array(gd.cong_phap_file().get("templates", [])).is_empty():
		spawn_tpl = str((Array(gd.cong_phap_file().get("templates", []))[0] as Dictionary).get("id", ""))
		spawn_kind = "cong_phap"

	# Transfer artifact: pick first transferable item owned by a different NPC than `target_pid`.
	var xfer_item_id: String = ""
	var xfer_target_id: String = target_pid
	var it_tbl: Dictionary = db.table_view("items")
	var it_keys: Array = it_tbl.keys()
	it_keys.sort()
	for ik in it_keys:
		var irec: Dictionary = it_tbl[ik] as Dictionary if it_tbl[ik] is Dictionary else {}
		if irec.is_empty():
			continue
		var oid: String = str(irec.get("owner_id", "")).strip_edges()
		var iid: String = str(irec.get("id", ik)).strip_edges()
		if oid == "" or oid == xfer_target_id:
			continue
		if bool(GodModeOps.preview(session, "transfer_artifact", {"item_id": iid, "target_id": xfer_target_id}).get("ok", false)):
			xfer_item_id = iid
			break
	if xfer_item_id == "" and alt_pid != target_pid:
		xfer_target_id = alt_pid
		for ik2 in it_keys:
			var irec2: Dictionary = it_tbl[ik2] as Dictionary if it_tbl[ik2] is Dictionary else {}
			var iid2: String = str(irec2.get("id", ik2)).strip_edges()
			if iid2 != "" and bool(GodModeOps.preview(session, "transfer_artifact", {"item_id": iid2, "target_id": xfer_target_id}).get("ok", false)):
				xfer_item_id = iid2
				break

	# Technique template not yet known by `target_pid`.
	var tech_id: String = ""
	for raw_t in Array(gd.cong_phap_file().get("templates", [])):
		if not (raw_t is Dictionary):
			continue
		var tid_c: String = str((raw_t as Dictionary).get("id", "")).strip_edges()
		if tid_c == "":
			continue
		var pv_t: Dictionary = GodModeOps.preview(session, "grant_technique", {"target_id": target_pid, "technique_id": tid_c})
		if bool(pv_t.get("ok", false)) and not bool(pv_t.get("noop", false)):
			tech_id = tid_c
			break
	if tech_id == "" and not Array(gd.cong_phap_file().get("templates", [])).is_empty():
		tech_id = str((Array(gd.cong_phap_file().get("templates", []))[0] as Dictionary).get("id", ""))

	# Trait not yet held by `target_pid`.
	var trait_id: String = ""
	var t_cat: Dictionary = NpcTraits.catalogue(gd)
	var t_ids: Array = (t_cat.by_id as Dictionary).keys()
	t_ids.sort()
	for raw_tr in t_ids:
		var tr_s: String = str(raw_tr)
		var pv_tr: Dictionary = GodModeOps.preview(session, "edit_trait", {"target_id": target_pid, "add_trait": tr_s})
		if bool(pv_tr.get("ok", false)) and not bool(pv_tr.get("noop", false)):
			trait_id = tr_s
			break

	# Tribulation candidate.
	var trib_pid: String = ""
	for cand_p in npc_ids.slice(0, mini(80, npc_ids.size())):
		if bool(GodModeOps.preview(session, "trigger_tribulation", {"target_id": cand_p}).get("ok", false)):
			trib_pid = cand_p
			break

	# NPC-eligible event template: scan candidate NPCs & events, verifying `GodModeOps.preview` (preferring solo templates without npc-bind risk).
	var ev_pid: String = target_pid
	var ev_id: String = ""
	var ev_fallback_pid: String = ""
	var ev_fallback_id: String = ""
	var cand_ev_pids: Array[String] = []
	if target_pid != "":
		cand_ev_pids.append(target_pid)
	for nid_ev in npc_ids:
		if nid_ev != target_pid and cand_ev_pids.size() < 40:
			cand_ev_pids.append(nid_ev)
	for cand_ep in cand_ev_pids:
		var elig_evs: Array = GodModeOps.list_npc_eligible_events(session, cand_ep)
		for raw_ev in elig_evs:
			if not (raw_ev is Dictionary):
				continue
			var eid_c: String = str((raw_ev as Dictionary).get("id", "")).strip_edges()
			if eid_c == "":
				continue
			if not bool(GodModeOps.preview(session, "trigger_event", {"target_id": cand_ep, "event_id": eid_c}).get("ok", false)):
				continue
			if ev_fallback_id == "":
				ev_fallback_pid = cand_ep
				ev_fallback_id = eid_c
			var tpl_ev: Dictionary = GodModeOps._lookup_event_template_pure(session, eid_c)
			var npc_spec_ev: Variant = tpl_ev.get("npc", null)
			var is_solo_ev: bool = (npc_spec_ev == null) or (npc_spec_ev is Dictionary and (npc_spec_ev as Dictionary).is_empty())
			if is_solo_ev:
				ev_pid = cand_ep
				ev_id = eid_c
				break
		if ev_id != "":
			break
	if ev_id == "" and ev_fallback_id != "":
		ev_pid = ev_fallback_pid
		ev_id = ev_fallback_id

	# Valid emergent arc pair + family.
	var arc_params: Dictionary = {}
	var max_scan: int = mini(24, npc_ids.size())
	for ai in max_scan:
		if not arc_params.is_empty():
			break
		for fam in _FAMILIES:
			var cand_ap: Dictionary = {"target_id": npc_ids[ai], "family": fam, "place_id": place_id}
			if bool(GodModeOps.preview(session, "trigger_arc", cand_ap).get("ok", false)):
				arc_params = cand_ap
				break
			if ai + 1 < max_scan:
				var cand_ap2: Dictionary = {"target_id": npc_ids[ai], "secondary_id": npc_ids[ai + 1], "family": fam, "place_id": place_id}
				if bool(GodModeOps.preview(session, "trigger_arc", cand_ap2).get("ok", false)):
					arc_params = cand_ap2
					break

	# Valid tie pair.
	var tie_a: String = target_pid
	var tie_b: String = alt_pid
	for ti in mini(12, npc_ids.size()):
		if ti + 1 < npc_ids.size() and bool(GodModeOps.preview(session, "edit_tie", {"a_id": npc_ids[ti], "b_id": npc_ids[ti + 1], "tie_kind": "rival"}).get("ok", false)):
			tie_a = npc_ids[ti]
			tie_b = npc_ids[ti + 1]
			break

	# Relocate destination != current location.
	var cur_loc_t: String = str(db.peek_record("people", target_pid).get("location_id", ""))
	var reloc_pl: String = place_id_2 if (place_id_2 != "" and place_id_2 != cur_loc_t) else place_id
	if reloc_pl == cur_loc_t:
		for raw_rp in places:
			var rpl: String = str((raw_rp as Dictionary).get("id", ""))
			if rpl != "" and rpl != cur_loc_t:
				reloc_pl = rpl
				break

	# Advance realm target.
	var cur_r_lr: int = int(db.peek_record("people", low_realm_npc_id).get("realm_index", 0))
	var next_r_lr: int = mini(4, cur_r_lr + 1)

	# Region ID for trigger_world_cycle.
	var reg_keys: Array = db.table_view("regions").keys()
	reg_keys.sort()
	var reg_id: String = str(reg_keys[0]) if not reg_keys.is_empty() else ""

	# Build ALL 25 decrees matching GodModeOps.supported_ops().
	specs.append({"label": "grant_stones", "op": "grant_stones", "params": {"target_id": target_pid, "amount": 50000}})
	specs.append({"label": "drain_stones", "op": "drain_stones", "params": {"target_id": rich_npc_id, "amount": maxi(1, mini(10000, int(floorf(maxf(0.0, rich_bal)))))}})
	specs.append({"label": "spawn_item", "op": "spawn_item", "params": {"target_id": target_pid, "template_id": spawn_tpl, "kind": spawn_kind}})
	specs.append({"label": "transfer_artifact", "op": "transfer_artifact", "params": {"target_id": xfer_target_id, "item_id": xfer_item_id}})
	specs.append({"label": "advance_realm", "op": "advance_realm", "params": {"target_id": low_realm_npc_id, "realm_index": next_r_lr, "stage": 0}})
	specs.append({"label": "grant_technique", "op": "grant_technique", "params": {"target_id": target_pid, "technique_id": tech_id}})
	specs.append({"label": "restore_vitality", "op": "restore_vitality", "params": {"target_id": injured_npc_id}})
	specs.append({"label": "adjust_lifespan", "op": "adjust_lifespan", "params": {"target_id": target_pid, "delta_years": 25.0}})
	specs.append({"label": "edit_trait", "op": "edit_trait", "params": {"target_id": target_pid, "add_trait": trait_id}})
	specs.append({"label": "trigger_tribulation", "op": "trigger_tribulation", "params": {"target_id": trib_pid if trib_pid != "" else target_pid}})
	specs.append({"label": "trigger_event", "op": "trigger_event", "params": {"target_id": ev_pid, "event_id": ev_id}})
	specs.append({"label": "trigger_arc", "op": "trigger_arc", "params": arc_params if not arc_params.is_empty() else {"target_id": target_pid, "family": "relic_scramble", "place_id": place_id}})
	specs.append({"label": "edit_tie", "op": "edit_tie", "params": {"a_id": tie_a, "b_id": tie_b, "tie_kind": "rival"}})
	specs.append({"label": "relocate_npc", "op": "relocate_npc", "params": {"target_id": target_pid, "place_id": reloc_pl}})
	specs.append({"label": "force_duel", "op": "force_duel", "params": {"a_id": tie_a, "b_id": tie_b, "lethal": false}})
	specs.append({"label": "trigger_world_cycle", "op": "trigger_world_cycle", "params": {"cycle_id": "grand_gathering", "region_id": reg_id}})
	specs.append({"label": "shift_land_qi", "op": "shift_land_qi", "params": {"place_id": place_id, "qi_mult_divine": 1.5}})
	specs.append({"label": "edit_sect_politics", "op": "edit_sect_politics", "params": {"sect_id": sect_a, "other_sect_id": sect_b, "action": "set_relation", "relation": "war"}})
	specs.append({"label": "edit_sect_treasury", "op": "edit_sect_treasury", "params": {"sect_id": sect_a, "delta_stones": 25000}})
	specs.append({"label": "set_storyteller_rules", "op": "set_storyteller_rules", "params": {"preset": "turbulent_jianghu"}})
	specs.append({"label": "create_cultivator", "op": "create_cultivator", "params": {"place_id": place_id, "realm_index": 2, "element": "hoa"}})
	specs.append({"label": "drop_relic_lure", "op": "drop_relic_lure", "params": {"place_id": place_id, "tier": 2, "element": "kim"}})
	specs.append({"label": "found_sect", "op": "found_sect", "params": {"founder_id": founder_pid, "place_id": unoccupied_place_id, "name": "Huyền Hư Tông", "kind": "minor", "alignment": "trung", "treasury": 10000}})
	specs.append({"label": "shatter_sect", "op": "shatter_sect", "params": {"sect_id": shatter_sid, "confirmed": true}})
	specs.append({"label": "bless_bloodline", "op": "bless_bloodline", "params": {"person_id": target_pid, "kind": "blood"}})
	return specs


static func _live_money_gap_abs(session: GameSession) -> float:
	if session == null or session.db == null:
		return 0.0
	var fresh_ledger := MoneyLedger.new(session.db, null)
	return absf(float(fresh_ledger.season_check().get("gap", 0.0)))


static func _write_ttdb_file(raw_path: String, data: Dictionary) -> Dictionary:
	var abs_path: String = _resolve_out_path(raw_path)
	if abs_path == "":
		return {"ok": false, "bytes": 0, "error": "empty_path"}
	var enc: Dictionary = _SaveBinaryCodec.encode(data)
	if not bool(enc.get("ok", false)):
		return {"ok": false, "bytes": 0, "error": str(enc.get("error", "encode_failed"))}
	var parent: String = abs_path.get_base_dir()
	if parent != "":
		DirAccess.make_dir_recursive_absolute(parent)
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "bytes": 0, "error": "open_write_failed:" + abs_path}
	var bytes: PackedByteArray = enc["bytes"] as PackedByteArray
	f.store_buffer(bytes)
	f.close()
	return {"ok": true, "bytes": bytes.size(), "path": abs_path, "error": ""}


static func _read_ttdb_file(raw_path: String) -> Dictionary:
	var abs_path: String = _resolve_out_path(raw_path)
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return {}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	if bytes.is_empty():
		return {}
	var dec: Variant = _SaveBinaryCodec.decode(bytes)
	return dec as Dictionary if dec is Dictionary else {}


static func _run_single_god_rollback_sweep(
	gd: GameData,
	tree: DaoDoTree,
	seed_v: int,
	warmup_seasons: int,
	replay_seasons: int,
	cp_dir: String,
	opts: Dictionary = {}
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var rb_mode: String = str(opts.get("mode", "all")).strip_edges().to_lower()
	if rb_mode != "warmup" and rb_mode != "shard":
		rb_mode = "all"
	var is_shard: bool = (rb_mode == "shard")
	var shard_index: int = int(opts.get("shard_index", 0))
	var shard_count: int = int(opts.get("shard_count", 1))
	var run_batch: bool = true if rb_mode == "all" else bool(opts.get("include_batch", false))
	var run_eviction: bool = true if rb_mode == "all" else bool(opts.get("include_eviction", false))
	var sweep_tag: String = str(opts.get("tag", ""))
	var save_baseline_path: String = str(opts.get("save_baseline_path", ""))
	var load_baseline_path: String = str(opts.get("load_baseline_path", ""))

	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm, tree)
	session.ratings_background = false
	var baseline_snap: Dictionary = {}

	if is_shard:
		baseline_snap = _read_ttdb_file(load_baseline_path)
		if baseline_snap.is_empty():
			session.shutdown()
			printerr("GOD_RB_ERR seed=%d warmup=%d failed to read baseline: %s" % [seed_v, warmup_seasons, load_baseline_path])
			return {"ok": false, "all_ok": false, "error": "load_baseline_failed", "tag": sweep_tag, "seed": seed_v, "warmup_seasons": warmup_seasons}
		var load_r: Dictionary = session.load_dict(baseline_snap, false, true)
		if not bool(load_r.get("ok", false)):
			session.shutdown()
			printerr("GOD_RB_ERR seed=%d warmup=%d load_dict failed: %s" % [seed_v, warmup_seasons, str(load_r)])
			return {"ok": false, "all_ok": false, "error": "load_dict_failed", "tag": sweep_tag, "seed": seed_v, "warmup_seasons": warmup_seasons}
	else:
		var init_r: Dictionary = session.new_game(seed_v, {}, null, "observer")
		if not bool(init_r.get("ok", false)):
			session.shutdown()
			printerr("GOD_RB_ERR seed=%d warmup=%d new_game failed: %s" % [seed_v, warmup_seasons, str(init_r)])
			return {"ok": false, "all_ok": false, "error": "new_game_failed", "tag": sweep_tag, "seed": seed_v, "warmup_seasons": warmup_seasons}
		session.enable_sandbox_mode()
		for _s in warmup_seasons:
			var sr: Dictionary = session.observer_step("1x", {"preset": "quiet"}, {})
			if not bool(sr.get("ok", false)):
				printerr("GOD_RB_ERR seed=%d warmup=%d step=%d failed: %s" % [seed_v, warmup_seasons, _s, str(sr)])
				session.shutdown()
				return {"ok": false, "all_ok": false, "error": "warmup_step_failed", "tag": sweep_tag, "seed": seed_v, "warmup_seasons": warmup_seasons}
		baseline_snap = session.to_dict(true)

	var start_year: int = session.year
	var start_season: int = session.season_index()

	if rb_mode == "warmup":
		var wr: Dictionary = _write_ttdb_file(save_baseline_path, baseline_snap)
		session.shutdown()
		var wr_ok: bool = bool(wr.get("ok", false))
		var warm_wall_s: float = snappedf(float(Time.get_ticks_usec() - t0) / 1_000_000.0, 0.01)
		print("[GodRollback warmup tag=%s seed=%d Y%d w=%d] ok=%s bytes=%d wall=%.2fs path=%s" % [
			sweep_tag, seed_v, start_year, warmup_seasons, str(wr_ok), int(wr.get("bytes", 0)), warm_wall_s, str(wr.get("path", save_baseline_path))
		])
		return {
			"probe": "god_rollback_warmup",
			"ok": wr_ok,
			"all_ok": wr_ok,
			"tag": sweep_tag,
			"seed": seed_v,
			"warmup_seasons": warmup_seasons,
			"start_year": start_year,
			"start_season": start_season,
			"baseline_path": str(wr.get("path", save_baseline_path)),
			"baseline_bytes": int(wr.get("bytes", 0)),
			"error": str(wr.get("error", "")),
			"wall_s": warm_wall_s,
		}

	var decrees: Array[Dictionary] = _build_all_25_decree_specs(session)
	var expected_ops: PackedStringArray = GodModeOps.supported_ops()
	var seen_ops: Dictionary = {}
	for dspec in decrees:
		seen_ops[str(dspec["op"])] = true
	var missing_ops: Array[String] = []
	for eop in expected_ops:
		if not seen_ops.has(eop):
			missing_ops.append(eop)
	var story_seeds: PackedStringArray = GodModeOps.supported_story_seeds()

	# Up-front preflight across all 25 decrees + 10 story seeds so param issues fail fast!
	var preflight_bad: Array[String] = []
	for dpf in decrees:
		var dpv: Dictionary = GodModeOps.preview(session, str(dpf["op"]), dpf["params"] as Dictionary)
		if not bool(dpv.get("ok", false)):
			preflight_bad.append("decree:%s=%s" % [str(dpf["op"]), str(dpv.get("reason", ""))])
	for spf in story_seeds:
		var spv: Dictionary = session.story_seed_preview(spf, {})
		if not bool(spv.get("ok", false)):
			preflight_bad.append("seed:%s=%s" % [spf, str(spv.get("reason", ""))])
	print("[GodRollback seed=%d Y%d w=%d mode=%s sh=%d/%d] Preflight: %d decrees + %d seeds | bad=%d %s" % [
		seed_v, start_year, warmup_seasons, rb_mode, shard_index, shard_count, decrees.size(), story_seeds.size(), preflight_bad.size(), str(preflight_bad)
	])

	var store := SaveStore.new(cp_dir)
	var per_decree_results: Array = []
	var per_seed_results: Array = []
	var all_ok: bool = missing_ops.is_empty() and preflight_bad.is_empty()
	var max_gap: float = 0.0
	var max_orphans: int = 0

	# Helper closure to test one decree or story seed:
	# normal cooldown path (`force=false`) -> apply -> step 8 seasons -> rollback -> replay -> step 8 seasons -> verify hash identity.
	# Reuses `cp_r.checkpoint.state_hash` and `rb_r.state_hash` to avoid redundant hashes, and resets
	# the harness between entries via in-memory `session.load_dict(baseline_snap, false, true)`.
	var run_one_entry := func(kind: String, lbl: String, op_or_seed: String, params: Dictionary) -> Dictionary:
		var cp_r: Dictionary = session.create_divine_checkpoint(cp_dir, lbl, op_or_seed, false)
		var cp_ok: bool = bool(cp_r.get("ok", false)) and bool(cp_r.get("created", false))
		var cp_entry_saved: Dictionary = cp_r.get("checkpoint", {}) as Dictionary
		var h_before: String = str(cp_entry_saved.get("state_hash", ""))
		if h_before == "":
			h_before = session.compute_state_hash()
		var app_r: Dictionary = (
			session.run_story_seed(op_or_seed, params)
			if kind == "story_seed"
			else session.god_mode_op(op_or_seed, params)
		)
		var app_ok: bool = bool(app_r.get("ok", false))
		var app_noop: bool = bool(app_r.get("noop", false))
		var step1_ok: bool = true
		if app_ok:
			for _r1 in replay_seasons:
				var s1r: Dictionary = session.observer_step("1x", {"preset": "quiet"}, {})
				if not bool(s1r.get("ok", false)):
					step1_ok = false
					break
		var h_after_sim: String = _hash_without_checkpoint_meta(session)
		var gap_after: float = _live_money_gap_abs(session)
		var orphans_after: int = _check_orphaned_ripples(session)

		var rb_r: Dictionary = session.rollback_last_divine_checkpoint(cp_dir)
		var rb_ok: bool = bool(rb_r.get("ok", false))
		var h_rollback: String = str(rb_r.get("state_hash", ""))
		if h_rollback == "":
			h_rollback = session.compute_state_hash()
		var gap_rollback: float = _live_money_gap_abs(session)
		var orphans_rb: int = _check_orphaned_ripples(session)

		var rep_r: Dictionary = (
			session.run_story_seed(op_or_seed, params)
			if kind == "story_seed"
			else session.god_mode_op(op_or_seed, params)
		)
		var rep_ok: bool = bool(rep_r.get("ok", false))
		var step2_ok: bool = true
		if rep_ok:
			for _r2 in replay_seasons:
				var s2r: Dictionary = session.observer_step("1x", {"preset": "quiet"}, {})
				if not bool(s2r.get("ok", false)):
					step2_ok = false
					break
		var h_replay_sim: String = _hash_without_checkpoint_meta(session)
		var gap_replay: float = _live_money_gap_abs(session)
		var orphans_replay: int = _check_orphaned_ripples(session)

		var reset_r: Dictionary = session.load_dict(baseline_snap, false, true)
		if not bool(reset_r.get("ok", false)):
			printerr("[GodRollback seed=%d Y%d] WARNING reset after %s failed: %s" % [seed_v, start_year, lbl, str(reset_r)])
		var rb_match: bool = h_rollback == h_before
		var rep_match: bool = h_replay_sim == h_after_sim
		var worst_gap: float = maxf(gap_after, maxf(gap_rollback, gap_replay))
		var worst_orphans: int = maxi(orphans_rb, maxi(orphans_after, orphans_replay))
		max_gap = maxf(max_gap, worst_gap)
		max_orphans = maxi(max_orphans, worst_orphans)
		var row_ok: bool = (
			cp_ok and app_ok and step1_ok and rb_ok and rep_ok and step2_ok
			and rb_match and rep_match and worst_gap <= 1e-5 and worst_orphans == 0
		)
		print("[GodRollback seed=%d Y%d] %s %s (%s): ok=%s app=%s(%s) rb=%s rep=%s s%d=%s/%s gap=%s orphans=%d" % [
			seed_v, start_year, kind, lbl, op_or_seed, str(row_ok), str(app_ok), "noop" if app_noop else str(app_r.get("reason", "ok")),
			str(rb_match), str(rep_match), replay_seasons, str(step1_ok), str(step2_ok),
			String.num_scientific(worst_gap), worst_orphans
		])
		return {
			"kind": kind,
			"label": lbl,
			"op": op_or_seed,
			"ok": row_ok,
			"checkpoint_created_normal_path": cp_ok,
			"apply_ok": app_ok,
			"apply_noop": app_noop,
			"apply_reason": "" if app_ok else str(app_r.get("reason", app_r.get("message", ""))),
			"step_8s_run1_ok": step1_ok,
			"rollback_ok": rb_ok,
			"replay_ok": rep_ok,
			"replay_reason": "" if rep_ok else str(rep_r.get("reason", rep_r.get("message", ""))),
			"step_8s_run2_ok": step2_ok,
			"hash_before_decree": h_before,
			"hash_after_decree_8s": h_after_sim,
			"hash_after_rollback": h_rollback,
			"hash_after_replay_8s": h_replay_sim,
			"rollback_hash_match": rb_match,
			"replay_hash_match": rep_match,
			"money_gap_after_run1": gap_after,
			"money_gap_after_rollback": gap_rollback,
			"money_gap_after_replay": gap_replay,
			"money_gap_abs": worst_gap,
			"orphaned_ripples": worst_orphans,
		}

	# 1. All 25 Decrees (normal cooldown path + 8-season run1 + rollback + replay + 8-season run2)
	var entry_idx: int = 0
	for dec in decrees:
		var run_dec: bool = (not is_shard) or (shard_index >= 0 and shard_count > 0 and (entry_idx % shard_count) == shard_index)
		if run_dec:
			var res_d: Dictionary = run_one_entry.call("decree", str(dec["label"]), str(dec["op"]), dec["params"] as Dictionary)
			if is_shard:
				res_d["entry_index"] = entry_idx
			if not bool(res_d["ok"]):
				all_ok = false
			per_decree_results.append(res_d)
		entry_idx += 1

	# 2. All 10 Story Seeds (normal cooldown path + 8-season run1 + rollback + replay + 8-season run2)
	for sid_seed in story_seeds:
		var run_ss: bool = (not is_shard) or (shard_index >= 0 and shard_count > 0 and (entry_idx % shard_count) == shard_index)
		if run_ss:
			var res_s: Dictionary = run_one_entry.call("story_seed", sid_seed, sid_seed, {})
			if is_shard:
				res_s["entry_index"] = entry_idx
			if not bool(res_s["ok"]):
				all_ok = false
			per_seed_results.append(res_s)
		entry_idx += 1

	# 3. 7-Decree Batch Sequence Check (from pristine baseline)
	var batch_out: Dictionary = {}
	if run_batch:
		var batch_ops: Array[Dictionary] = []
		for want_op in ["set_storyteller_rules", "grant_stones", "drain_stones", "drop_relic_lure", "create_cultivator", "bless_bloodline", "shatter_sect"]:
			for d_find in decrees:
				if str(d_find["op"]) == want_op:
					batch_ops.append(d_find)
					break
		var batch_cp_r: Dictionary = session.create_divine_checkpoint(cp_dir, "full_batch", "batch", false)
		var batch_cp_saved: Dictionary = batch_cp_r.get("checkpoint", {}) as Dictionary
		var batch_h_before: String = str(batch_cp_saved.get("state_hash", ""))
		if batch_h_before == "":
			batch_h_before = session.compute_state_hash()
		var batch_apply_ok: bool = true
		var batch_failed_ops: Array[String] = []
		for dec_b in batch_ops:
			var br: Dictionary = session.god_mode_op(str(dec_b["op"]), dec_b["params"] as Dictionary)
			if not bool(br.get("ok", false)):
				batch_apply_ok = false
				batch_failed_ops.append("apply:" + str(dec_b["op"]) + ":" + str(br.get("reason", "")))
		for _bs1 in 4:
			session.observer_step("1x", {"preset": "quiet"}, {})
		var batch_h_after_sim: String = _hash_without_checkpoint_meta(session)
		var batch_gap: float = _live_money_gap_abs(session)
		var batch_orphans: int = _check_orphaned_ripples(session)
		var batch_rb_r: Dictionary = session.rollback_last_divine_checkpoint(cp_dir)
		var batch_h_rollback: String = str(batch_rb_r.get("state_hash", ""))
		if batch_h_rollback == "":
			batch_h_rollback = session.compute_state_hash()
		var batch_gap_rb: float = _live_money_gap_abs(session)
		var batch_rep_ok: bool = true
		for dec_r in batch_ops:
			var rr: Dictionary = session.god_mode_op(str(dec_r["op"]), dec_r["params"] as Dictionary)
			if not bool(rr.get("ok", false)):
				batch_rep_ok = false
				batch_failed_ops.append("replay:" + str(dec_r["op"]) + ":" + str(rr.get("reason", "")))
		for _bs2 in 4:
			session.observer_step("1x", {"preset": "quiet"}, {})
		var batch_h_replay_sim: String = _hash_without_checkpoint_meta(session)
		var batch_gap_rep: float = _live_money_gap_abs(session)
		var batch_orphans_rep: int = _check_orphaned_ripples(session)
		var batch_gap_max: float = maxf(batch_gap, maxf(batch_gap_rb, batch_gap_rep))
		var batch_ok: bool = (
			bool(batch_cp_r.get("created", false))
			and batch_apply_ok
			and bool(batch_rb_r.get("ok", false))
			and batch_rep_ok
			and batch_h_rollback == batch_h_before
			and batch_h_replay_sim == batch_h_after_sim
			and batch_gap_max <= 1e-5
			and batch_orphans == 0
			and batch_orphans_rep == 0
		)
		if not batch_ok:
			all_ok = false
		max_gap = maxf(max_gap, batch_gap_max)
		max_orphans = maxi(max_orphans, maxi(batch_orphans, batch_orphans_rep))
		session.load_dict(baseline_snap, false, true)
		batch_out = {
			"ok": batch_ok,
			"failed_ops": batch_failed_ops,
			"hash_before_decree": batch_h_before,
			"hash_after_decree": batch_h_after_sim,
			"hash_after_rollback": batch_h_rollback,
			"hash_after_replay": batch_h_replay_sim,
			"rollback_hash_match": batch_h_rollback == batch_h_before,
			"replay_hash_match": batch_h_replay_sim == batch_h_after_sim,
			"money_gap_after_run1": batch_gap,
			"money_gap_after_rollback": batch_gap_rb,
			"money_gap_after_replay": batch_gap_rep,
			"money_gap_abs": batch_gap_max,
			"orphaned_ripples": maxi(batch_orphans, batch_orphans_rep),
		}

	# 4. 3-Slot Eviction & Explicit-Slot Rollback Test (4 consecutive decrees via normal cooldown path)
	var evict_out: Dictionary = {}
	if run_eviction:
		var ev_places: Array = GameQuery.known_places(session)
		var ev_place_id: String = str((ev_places[0] as Dictionary).get("id", "")) if not ev_places.is_empty() else ""
		var ev_titans: Array = Array(GameQuery.find_characters(session, {"preset": "top_titans", "page": 0, "page_size": 3}).get("rows", []))
		var ev_pid: String = str((ev_titans[0] as Dictionary).get("id", "")) if not ev_titans.is_empty() else ""
		var ev_sects: Array = GameQuery.god_mode_picker_candidates(session, "sect", "", 8)
		var ev_sid: String = str((ev_sects[0] as Dictionary).get("id", "")) if not ev_sects.is_empty() else ""
		var ev_seq: Array[Dictionary] = [
			{"label": "evict_d1", "op": "grant_stones", "params": {"target_id": ev_pid, "amount": 1111}},
			{"label": "evict_d2", "op": "shift_land_qi", "params": {"place_id": ev_place_id, "qi_mult_divine": 1.4}},
			{"label": "evict_d3", "op": "drop_relic_lure", "params": {"place_id": ev_place_id, "tier": 1, "element": "hoa"}},
			{"label": "evict_d4", "op": "edit_sect_treasury", "params": {"sect_id": ev_sid, "delta_stones": 2222}},
		]
		var ev_records: Array = []
		var ev_all_created: bool = true
		var ev_all_applied: bool = true
		for ei in ev_seq.size():
			var es: Dictionary = ev_seq[ei]
			var e_cp: Dictionary = session.create_divine_checkpoint(cp_dir, str(es["label"]), str(es["op"]), false)
			var e_created: bool = bool(e_cp.get("ok", false)) and bool(e_cp.get("created", false))
			if not e_created:
				ev_all_created = false
			var e_cp_meta: Dictionary = e_cp.get("checkpoint", {}) as Dictionary
			var pre_h: String = str(e_cp_meta.get("state_hash", ""))
			if pre_h == "":
				pre_h = session.compute_state_hash()
			var e_slot_name: String = str(e_cp_meta.get("slot", ""))
			var e_slot_idx: int = session.parse_divine_checkpoint_slot_index(e_slot_name)
			var e_app: Dictionary = session.god_mode_op(str(es["op"]), es["params"] as Dictionary)
			if not bool(e_app.get("ok", false)):
				ev_all_applied = false
			ev_records.append({
				"label": str(es["label"]),
				"slot_name": e_slot_name,
				"slot_index": e_slot_idx,
				"created": e_created,
				"apply_ok": bool(e_app.get("ok", false)),
				"pre_hash": pre_h,
			})
			if ei < ev_seq.size() - 1:
				for _adv in 4:
					session.observer_step("1x", {"preset": "quiet"}, {})
		var cps_after_4: Array = session.list_divine_checkpoints()
		var remaining_labels: Array[String] = []
		for raw_cp_rem in cps_after_4:
			if raw_cp_rem is Dictionary:
				remaining_labels.append(str((raw_cp_rem as Dictionary).get("decree_label", "")))
		var oldest_evicted: bool = not remaining_labels.has("evict_d1")
		var kept_2_3_4: bool = (
			remaining_labels.has("evict_d2")
			and remaining_labels.has("evict_d3")
			and remaining_labels.has("evict_d4")
		)
		var d2_rec: Dictionary = ev_records[1] as Dictionary
		var d2_slot_idx: int = int(d2_rec["slot_index"])
		var explicit_rb_r: Dictionary = session.rollback_divine_checkpoint_by_slot(d2_slot_idx, cp_dir)
		var explicit_rb_hash: String = str(explicit_rb_r.get("state_hash", ""))
		if explicit_rb_hash == "":
			explicit_rb_hash = session.compute_state_hash()
		var explicit_gap: float = _live_money_gap_abs(session)
		max_gap = maxf(max_gap, explicit_gap)
		var explicit_rb_ok: bool = (
			bool(explicit_rb_r.get("ok", false))
			and bool(explicit_rb_r.get("hash_matched", false))
			and explicit_rb_hash == str(d2_rec["pre_hash"])
			and explicit_gap <= 1e-5
		)
		var slot_eviction_ok: bool = (
			ev_all_created
			and ev_all_applied
			and cps_after_4.size() == 3
			and oldest_evicted
			and kept_2_3_4
			and explicit_rb_ok
		)
		if not slot_eviction_ok:
			all_ok = false
		print("[GodRollback seed=%d Y%d] slot_eviction: ok=%s remaining=%d %s oldest_evicted=%s explicit_rb_slot%d=%s gap=%s" % [
			seed_v, start_year, str(slot_eviction_ok), cps_after_4.size(), str(remaining_labels), str(oldest_evicted), d2_slot_idx, str(explicit_rb_ok), String.num_scientific(explicit_gap)
		])
		evict_out = {
			"ok": slot_eviction_ok,
			"all_created_normal_path": ev_all_created,
			"all_applied": ev_all_applied,
			"slots_after_4_decrees": cps_after_4.size(),
			"remaining_labels": remaining_labels,
			"oldest_evicted": oldest_evicted,
			"kept_2_3_4": kept_2_3_4,
			"explicit_rollback_slot": d2_slot_idx,
			"explicit_rollback_ok": explicit_rb_ok,
			"explicit_rollback_money_gap_abs": explicit_gap,
			"explicit_rollback_reason": "" if explicit_rb_ok else str(explicit_rb_r.get("reason", "hash_mismatch")),
			"issued": ev_records,
		}

	# Clean up all temporary checkpoint saves.
	for raw_cp in session.list_divine_checkpoints():
		if raw_cp is Dictionary:
			var sn: String = str((raw_cp as Dictionary).get("slot_name", (raw_cp as Dictionary).get("slot", ""))).strip_edges()
			if sn != "":
				store.delete(sn)
	var scope_tag: String = session.divine_checkpoint_world_scope()
	for s_idx in range(1, 5):
		store.delete("divine_checkpoint_%s_%d" % [scope_tag, s_idx])
	session.shutdown()

	var result := {
		"seed": seed_v,
		"warmup_seasons": warmup_seasons,
		"start_year": start_year,
		"start_season": start_season,
		"replay_seasons": replay_seasons,
		"all_ok": all_ok,
		"decrees_count": per_decree_results.size(),
		"expected_decrees_count": expected_ops.size(),
		"missing_ops": missing_ops,
		"story_seeds_count": per_seed_results.size(),
		"expected_story_seeds_count": story_seeds.size(),
		"total_entries_count": per_decree_results.size() + per_seed_results.size(),
		"max_money_gap_abs": max_gap,
		"money_gap_max_abs": max_gap,
		"max_orphaned_ripples": max_orphans,
		"wall_s": snappedf(float(Time.get_ticks_usec() - t0) / 1_000_000.0, 0.01),
		"per_decree": per_decree_results,
		"per_story_seed": per_seed_results,
		"batch_sequence": batch_out,
		"slot_eviction": evict_out,
	}
	if is_shard:
		result["probe"] = "god_rollback_soak_shard"
		result["tag"] = sweep_tag
		result["shard_index"] = shard_index
		result["shard_count"] = shard_count
		result["include_batch"] = run_batch
		result["include_eviction"] = run_eviction
		result["preflight_bad"] = preflight_bad
	return result


static func _write_god_rollback_json(out_json: String, report: Dictionary) -> void:
	if out_json != "":
		var abs_out: String = _resolve_out_path(out_json)
		var parent: String = abs_out.get_base_dir()
		if parent != "":
			DirAccess.make_dir_recursive_absolute(parent)
		var f := FileAccess.open(abs_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "  ", true, true))
			f.close()
			print("[GodRollback] Report written to %s" % abs_out)
	else:
		print(JSON.stringify(report))


static func _run_god_rollback_soak(cfg: Dictionary) -> int:
	var t0: int = Time.get_ticks_usec()
	var base_cp_dir: String = str(cfg.get("cp_dir", "user://phase4_gate2_god_rb_tmp"))
	var gd: GameData = GameData.load_from(str(cfg["data_dir"]))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = false
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var rb_seeds: Array = cfg.get("god_rollback_seeds", [11, 23, 37]) as Array
	var warmup_s: int = int(cfg.get("god_rollback_warmup_seasons", 8))
	var late_s: int = int(cfg.get("god_rollback_late_seasons", 720))
	var late_seed: int = int(cfg.get("god_rollback_late_seed", 11))
	var replay_seasons: int = int(cfg.get("god_rollback_replay_seasons", 8))
	var rb_mode: String = str(cfg.get("god_rollback_mode", "all")).strip_edges().to_lower()
	var out_json: String = str(cfg.get("out_json", ""))

	if rb_mode == "warmup" or rb_mode == "shard":
		var sw_seed: int = int(rb_seeds[0]) if not rb_seeds.is_empty() else int(cfg["seed"])
		var sw_tag: String = str(cfg.get("god_rollback_tag", "")).strip_edges()
		if sw_tag == "":
			sw_tag = "early_s%d" % sw_seed
		var single_res: Dictionary = _run_single_god_rollback_sweep(
			gd,
			tree,
			sw_seed,
			warmup_s,
			replay_seasons,
			base_cp_dir,
			{
				"mode": rb_mode,
				"tag": sw_tag,
				"save_baseline_path": str(cfg.get("god_rollback_save_baseline", "")),
				"load_baseline_path": str(cfg.get("god_rollback_load_baseline", "")),
				"shard_index": int(cfg.get("god_rollback_shard_index", 0)),
				"shard_count": int(cfg.get("god_rollback_shard_count", 1)),
				"include_batch": bool(cfg.get("god_rollback_include_batch", false)),
				"include_eviction": bool(cfg.get("god_rollback_include_eviction", false)),
			}
		)
		_write_god_rollback_json(out_json, single_res)
		return 0 if bool(single_res.get("all_ok", single_res.get("ok", false))) else 1

	var sweep_specs: Array[Dictionary] = []
	var custom_tag: String = str(cfg.get("god_rollback_tag", "")).strip_edges()
	for sv in rb_seeds:
		var e_tag: String = custom_tag if (custom_tag != "" and rb_seeds.size() == 1 and late_s <= 0) else ("early_s%d" % int(sv))
		sweep_specs.append({"seed": int(sv), "warmup_seasons": warmup_s, "tag": e_tag})
	if late_s > 0:
		sweep_specs.append({"seed": late_seed, "warmup_seasons": late_s, "tag": "late_y1380_s%d" % late_seed})

	var sweeps: Array = []
	var all_ok: bool = true
	var max_gap: float = 0.0
	var max_orphans: int = 0
	for spec in sweep_specs:
		var sw_seed: int = int(spec["seed"])
		var sw_warm: int = int(spec["warmup_seasons"])
		var sw_cp_dir: String = "%s_%s" % [base_cp_dir, str(spec["tag"])]
		var sw_res: Dictionary = _run_single_god_rollback_sweep(gd, tree, sw_seed, sw_warm, replay_seasons, sw_cp_dir)
		sw_res["tag"] = str(spec["tag"])
		sweeps.append(sw_res)
		if not bool(sw_res.get("all_ok", false)):
			all_ok = false
		max_gap = maxf(max_gap, float(sw_res.get("max_money_gap_abs", 0.0)))
		max_orphans = maxi(max_orphans, int(sw_res.get("max_orphaned_ripples", 0)))

	var primary: Dictionary = sweeps[0] as Dictionary if not sweeps.is_empty() else {}
	var report := {
		"probe": "god_rollback_soak",
		"git_branch": _current_git_branch(),
		"git_head": _current_git_head_commit(),
		"git_write_tree": _current_git_write_tree(),
		"git_short_commit": _current_git_short_commit(),
		"seed": int(primary.get("seed", int(cfg["seed"]))),
		"seeds_tested": rb_seeds,
		"late_game_warmup_seasons": late_s,
		"late_game_seed": late_seed,
		"sweeps_count": sweeps.size(),
		"replay_seasons": replay_seasons,
		"all_ok": all_ok,
		"decrees_count": int(primary.get("decrees_count", 0)),
		"expected_decrees_count": int(primary.get("expected_decrees_count", 0)),
		"missing_ops": primary.get("missing_ops", []),
		"story_seeds_count": int(primary.get("story_seeds_count", 0)),
		"expected_story_seeds_count": int(primary.get("expected_story_seeds_count", 0)),
		"total_entries_count": int(primary.get("total_entries_count", 0)),
		"max_money_gap_abs": max_gap,
		"money_gap_max_abs": max_gap,
		"max_orphaned_ripples": max_orphans,
		"wall_s": snappedf(float(Time.get_ticks_usec() - t0) / 1_000_000.0, 0.01),
		"per_decree": primary.get("per_decree", []),
		"per_story_seed": primary.get("per_story_seed", []),
		"batch_sequence": primary.get("batch_sequence", {}),
		"slot_eviction": primary.get("slot_eviction", {}),
		"sweeps": sweeps,
	}
	_write_god_rollback_json(out_json, report)
	return 0 if all_ok else 1


static func _audit_duplicate_paired_top50(items_raw: Array) -> Dictionary:
	var seen_keys: Dictionary = {}
	var dup_count: int = 0
	var dup_samples: Array = []
	for raw_it in items_raw:
		if not (raw_it is Dictionary):
			continue
		var ev: Dictionary = raw_it as Dictionary
		var yr: int = int(ev.get("year", 0))
		var sn: int = int(ev.get("season", 0))
		var et: String = str(ev.get("type", "")).strip_edges().to_lower()
		var eid: String = str(ev.get("id", ev.get("event_id", "")))
		var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
		var cid: String = str(pr.get("comp_id", "")).strip_edges().to_lower()
		var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
		var sk: String = str(sl.get("kind", d.get("shift_kind", d.get("kind", "")))).strip_edges().to_lower()
		var oc: String = str(sl.get("outcome", d.get("outcome", ""))).strip_edges().to_lower()
		var sects: Array = ev.get("sects", []) as Array if ev.get("sects") is Array else []
		var places: Array = ev.get("places", []) as Array if ev.get("places") is Array else []
		var ppl: Array = ev.get("people", []) as Array if ev.get("people") is Array else []
		var sect_tok: String = str(sl.get("sect_id", d.get("sect_id", sects[0] if not sects.is_empty() else ""))).strip_edges()
		var place_tok: String = str(sl.get("place_id", d.get("place_id", places[0] if not places.is_empty() else ""))).strip_edges()
		var actor_tok: String = str(sl.get("actor_id", sl.get("founder_id", d.get("actor_id", ppl[0] if not ppl.is_empty() else "")))).strip_edges()
		var gkeys: Array[String] = []
		if (et == "ruin_formed" or cid == "ruin_formed" or et == "sect_shattered" or cid == "sect_shattered" or ((et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_shattered", "sect_fall", "sect_dissolution"])):
			if sect_tok != "":
				gkeys.append("shatter:%d:%d:s:%s" % [yr, sn, sect_tok])
			elif place_tok != "":
				gkeys.append("shatter:%d:%d:p:%s" % [yr, sn, place_tok])
		elif (et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_promoted", "top6_enter", "entered_top6"] and sect_tok != "":
			gkeys.append("rise:%d:%d:%s" % [yr, sn, sect_tok])
		elif (et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_demoted", "top6_exit", "exited_top6"] and sect_tok != "":
			gkeys.append("fall:%d:%d:%s" % [yr, sn, sect_tok])
		elif (et == "lineage_founded" or cid == "lineage_founded" or ((et == "milestone_outcome" or cid in ["milestone_outcome", "milestone_complete"]) and (oc == "founded_clan" or sk in ["found_branch_clan", "founded_clan"]))) and actor_tok != "":
			gkeys.append("lineage:%d:%d:%s" % [yr, sn, actor_tok])
		elif (et == "sect_schism" or cid == "sect_schism" or ((et == "great_power_shift" or cid == "great_power_shift") and sk == "sect_schism")) and sect_tok != "":
			gkeys.append("schism:%d:%d:%s" % [yr, sn, sect_tok])
		# Catch same-season same-sect-pair war-end + treaty double headlines (Cycle 11).
		if (
			et in ["sect_war_ended", "sect_war_won", "sect_war_failed", "war_ended", "war_end", "sect_treaty_signed", "peace_treaty", "sect_truce"]
			or cid in ["sect_war_ended", "sect_war_won", "sect_war_failed", "war_ended", "war_end", "sect_treaty_signed", "peace_treaty", "sect_truce"]
		):
			var p_sa: String = str(sl.get("sect_id", d.get("sect_id", d.get("a_id", sects[0] if sects.size() >= 1 else "")))).strip_edges()
			var p_sb: String = str(sl.get("other_sect_id", d.get("other_sect_id", d.get("b_id", sects[1] if sects.size() >= 2 else "")))).strip_edges()
			if p_sa != "" and p_sb != "" and p_sa != p_sb:
				gkeys.append("peace:%d:%d:%s" % [yr, sn, _pair_key(p_sa, p_sb)])
		for gk in gkeys:
			if seen_keys.has(gk):
				dup_count += 1
				if dup_samples.size() < 10:
					dup_samples.append({"key": gk, "eid_a": str(seen_keys[gk]), "eid_b": eid})
			else:
				seen_keys[gk] = eid
	return {"count": dup_count, "samples": dup_samples}


static func _audit_cross_corpus_5gram_repeats(texts: Array) -> Dictionary:
	var counts: Dictionary = {}
	for raw_t in texts:
		var s: String = str(raw_t).strip_edges().to_lower()
		if s.is_empty():
			continue
		for punc in [",", ".", ";", ":", "—", "!", "?", "(", ")", "\""]:
			s = s.replace(punc, " ")
		var words: PackedStringArray = s.split(" ", false)
		var seen_in_line: Dictionary = {}
		for i in range(0, maxi(0, words.size() - 4)):
			var ng: String = "%s %s %s %s %s" % [words[i], words[i + 1], words[i + 2], words[i + 3], words[i + 4]]
			if seen_in_line.has(ng):
				continue
			seen_in_line[ng] = true
			counts[ng] = int(counts.get(ng, 0)) + 1
	var repeat_5grams: int = 0
	var max_rep: int = 1
	var top_ng: String = ""
	for ng in counts:
		var c: int = int(counts[ng])
		if c >= 2:
			repeat_5grams += 1
			if c > max_rep or (c == max_rep and str(ng) < top_ng):
				max_rep = c
				top_ng = str(ng)
	return {
		"repeated_5gram_count": repeat_5grams,
		"max_5gram_repeat": max_rep if repeat_5grams > 0 else 1,
		"top_repeated_5gram": top_ng,
		"total_sentences": texts.size(),
	}


static func _collect_cast_memories_and_bios(
	db: WorldDB,
	loc_en: RefCounted = null,
	loc_vi: RefCounted = null,
	session: GameSession = null,
	end_year: int = 1400
) -> Dictionary:
	var people_tbl: Dictionary = db.table_view("people")
	var sects_tbl: Dictionary = db.table_view("sects")
	var w_led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var lins_tbl: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}

	var mem_counts: Array = []
	var kind_counts: Array = []
	var milestone_lived_kind_counts: Array = []
	var bio_cands: Array = []

	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var ck: String = str(p.get("cast_key", "")).strip_edges()
		if ck == "":
			continue
		var pid: String = str(raw_pid)
		var lived_age: float = float(p.get("age", 0.0))
		if lived_age < 100.0 and p.has("death_age"):
			lived_age = maxf(lived_age, float(p.get("death_age", 0.0)))
		if lived_age < 100.0 and p.has("born_year") and p.has("dead_year"):
			lived_age = maxf(lived_age, float(int(p.get("dead_year", 0)) - int(p.get("born_year", 0))))
		if lived_age < 100.0:
			continue

		var mems_v: Variant = p.get("memories", [])
		var mems: Array = mems_v as Array if mems_v is Array else []
		var distinct_kinds: Dictionary = {}
		for rm in mems:
			if rm is Dictionary:
				var mk: String = str((rm as Dictionary).get("kind", ""))
				if mk != "":
					distinct_kinds[mk] = true
		mem_counts.append(float(mems.size()))
		kind_counts.append(float(distinct_kinds.size()))
		var ll_v_m: Variant = p.get("life_ledger", [])
		var ll_arr_m: Array = ll_v_m as Array if ll_v_m is Array else []
		var ms_lived_kinds: Dictionary = {}
		for raw_le in ll_arr_m:
			if raw_le is Dictionary:
				var lk_m: String = str((raw_le as Dictionary).get("kind", "")).strip_edges().to_lower()
				if lk_m != "" and lk_m != "death":
					ms_lived_kinds[lk_m] = true
		milestone_lived_kind_counts.append(float(ms_lived_kinds.size()))

		var has_shift: bool = int(p.get("last_trait_shift_season", -99999)) > -9999
		var has_forged: bool = (
			bool(p.get("milestone_forged", false))
			or _person_forged_item_name(p) != ""
			or (p.get("milestone_forged_parts") is Dictionary and not (p["milestone_forged_parts"] as Dictionary).is_empty())
		)
		var d_lin_id: String = str(p.get("dao_lineage_id", "")).strip_edges()
		var sm_lin_id: String = str(p.get("su_mon_lineage_id", "")).strip_edges()
		var has_lin: bool = d_lin_id != "" or sm_lin_id != ""
		var has_pers: bool = p.get("npc_traits") is Dictionary and not Array((p["npc_traits"] as Dictionary).get("personality", [])).is_empty()
		var score: int = (
			mems.size() * 8
			+ distinct_kinds.size() * 14
			+ (50 if has_shift else 0)
			+ (35 if has_forged else 0)
			+ (45 if has_lin else 0)
			+ (60 if has_pers else 0)
			+ (40 if bool(p.get("alive", false)) else 0)
		)
		bio_cands.append({
			"pid": pid,
			"score": score,
			"lived_age": lived_age,
			"distinct_kinds": distinct_kinds.size(),
		})

	bio_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return str(a["pid"]) < str(b["pid"])
	)

	var sample_bios: Array = []
	var top_rel_sworn_spouse: int = 0
	var top_rel_dup_marriages: int = 0
	var top_rel_spouse_disciple: int = 0
	var top_rel_sworn_disciple: int = 0
	var top_rel_overlapping_marriages: int = 0
	var top_rel_unexplained_remarriages: int = 0
	var top_rel_sworn_kill_no_fallout: int = 0
	var top_rel_md_kill_no_fallout: int = 0
	var top_max_coda_repeat_in_bio: int = 0
	var top_rel_samples: Array = []
	for bi in mini(3, bio_cands.size()):
		var bpid: String = str((bio_cands[bi] as Dictionary)["pid"])
		var bp: Dictionary = people_tbl[bpid] as Dictionary
		var sid: String = str(bp.get("sect_id", ""))
		var sname: String = str((sects_tbl.get(sid, {}) as Dictionary).get("name", sid)) if sects_tbl.get(sid) is Dictionary else ""
		var d_lin_id2: String = str(bp.get("dao_lineage_id", "")).strip_edges()
		var sm_lin_id2: String = str(bp.get("su_mon_lineage_id", "")).strip_edges()
		var lin_info: Array = []
		for lid in [d_lin_id2, sm_lin_id2]:
			if lid != "" and lins_tbl.get(lid) is Dictionary:
				var ld: Dictionary = lins_tbl[lid] as Dictionary
				lin_info.append({
					"id": lid,
					"name": str(ld.get("name", "")),
					"kind": str(ld.get("kind", "")),
					"renown": int(ld.get("renown", 0)),
					"cult_bonus": float(ld.get("cult_bonus", 0.0)),
					"bt_bonus": float(ld.get("bt_bonus", 0.0)),
				})
		var nt_v: Variant = bp.get("npc_traits", {})
		var pers_traits: Array = Array((nt_v as Dictionary).get("personality", [])) if nt_v is Dictionary else []
		var bio_chronicle: Array = []
		var bio_max_gap: int = 0
		var bp_born_y: int = int(bp.get("born_year", end_year - int(floorf(float(bp.get("age", 16.0))))))
		var bp_death_y: int = (
			int(bp.get("death_year", bp.get("died_year", end_year)))
			if not bool(bp.get("alive", true))
			else end_year
		)
		var bp_sim_start: int = maxi(1200, bp_born_y)
		var bp_sim_end: int = mini(end_year, bp_death_y)
		if session != null and loc_en != null and loc_vi != null:
			var bio_en: Dictionary = _QueryChronicle.biography(session, bpid, {
				"locale": "en", "loc": loc_en, "page": 1, "page_size": 200, "sort": "oldest",
			})
			var bio_vi: Dictionary = _QueryChronicle.biography(session, bpid, {
				"locale": "vi", "loc": loc_vi, "page": 1, "page_size": 200, "sort": "oldest",
			})
			var rel_chk_top: Dictionary = _audit_biography_relationship_integrity(db, bio_en, bpid)
			top_rel_sworn_spouse += int(rel_chk_top["sworn_and_spouse_violations"])
			top_rel_dup_marriages += int(rel_chk_top["duplicate_same_spouse_marriages"])
			top_rel_spouse_disciple += int(rel_chk_top["spouse_as_disciple_violations"])
			top_rel_sworn_disciple += int(rel_chk_top["sworn_and_disciple_violations"])
			top_rel_overlapping_marriages += int(rel_chk_top["overlapping_marriage_violations"])
			top_rel_unexplained_remarriages += int(rel_chk_top["unexplained_remarriage_violations"])
			top_rel_sworn_kill_no_fallout += int(rel_chk_top.get("sworn_sibling_kill_without_fallout", 0))
			top_rel_md_kill_no_fallout += int(rel_chk_top.get("master_disciple_kill_without_fallout", 0))
			for rs_t in Array(rel_chk_top.get("samples", [])):
				if top_rel_samples.size() < 12:
					top_rel_samples.append(rs_t)
			var evs_en: Array = Array(bio_en.get("events", []))
			var evs_vi: Array = Array(bio_vi.get("events", []))
			var vi_map: Dictionary = {}
			for rvi in evs_vi:
				if rvi is Dictionary:
					var vd: Dictionary = rvi as Dictionary
					var vid: String = str(vd.get("id", vd.get("event_id", "")))
					if vid != "":
						vi_map[vid] = vd
			var sim_years: Array[int] = []
			var bio_en_texts_top: Array = []
			for ei in evs_en.size():
				var ev_e: Dictionary = evs_en[ei] as Dictionary
				var eid_c: String = str(ev_e.get("id", ev_e.get("event_id", "")))
				var ey_c: int = int(ev_e.get("year", 0))
				var esn_c: int = int(ev_e.get("season", 0))
				var et_c: String = str(ev_e.get("type", ""))
				var en_c: String = str(ev_e.get("text", "")).strip_edges()
				var ev_v: Dictionary = vi_map.get(eid_c, evs_vi[ei] if ei < evs_vi.size() else {}) as Dictionary
				var vi_c: String = str(ev_v.get("text", "")).strip_edges()
				if ey_c >= bp_sim_start and ey_c <= bp_sim_end:
					sim_years.append(ey_c)
				if not en_c.is_empty():
					bio_en_texts_top.append(en_c)
				if en_c.is_empty() and vi_c.is_empty():
					continue
				if bio_chronicle.size() < 28:
					bio_chronicle.append({
						"eid": eid_c,
						"year": ey_c,
						"season": esn_c,
						"type": et_c,
						"from_life_ledger": bool(ev_e.get("from_life_ledger", false)),
						"en": en_c,
						"vi": vi_c,
					})
			var bio_cl_top: Dictionary = _audit_clause_repetition(bio_en_texts_top)
			top_max_coda_repeat_in_bio = maxi(top_max_coda_repeat_in_bio, int(bio_cl_top["max_coda_repeat"]))
			sim_years.sort()
			for yi in range(1, sim_years.size()):
				bio_max_gap = maxi(bio_max_gap, sim_years[yi] - sim_years[yi - 1])
			if not sim_years.is_empty():
				bio_max_gap = maxi(bio_max_gap, maxi(0, bp_sim_end - sim_years[sim_years.size() - 1]))
			elif bp_sim_end > bp_sim_start:
				bio_max_gap = bp_sim_end - bp_sim_start
		elif loc_en != null and loc_vi != null:
			var pev_list: Array = db.events_of(bpid)
			pev_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ya: int = int(a.get("year", 0))
				var yb: int = int(b.get("year", 0))
				if ya != yb:
					return ya < yb
				var sa2: int = int(a.get("season", 0))
				var sb2: int = int(b.get("season", 0))
				if sa2 != sb2:
					return sa2 < sb2
				return str(a.get("id", "")) < str(b.get("id", ""))
			)
			var sim_years_fb: Array[int] = []
			for raw_ev in pev_list:
				if not (raw_ev is Dictionary):
					continue
				var ev_c: Dictionary = raw_ev as Dictionary
				var et_c: String = str(ev_c.get("type", ""))
				if et_c == "milestone_intent" or et_c == "npc_agency":
					continue
				var ey_fb: int = int(ev_c.get("year", 0))
				if ey_fb >= bp_sim_start and ey_fb <= bp_sim_end:
					sim_years_fb.append(ey_fb)
				var en_c: String = (
					_ProseComposer.compose_event(loc_en, ev_c, db)
					if _ProseComposer.has_composer_payload(ev_c)
					else str(loc_en.call("render_chronicle", ev_c))
				)
				var vi_c: String = (
					_ProseComposer.compose_event(loc_vi, ev_c, db)
					if _ProseComposer.has_composer_payload(ev_c)
					else str(loc_vi.call("render_chronicle", ev_c))
				)
				if en_c.strip_edges().is_empty() and vi_c.strip_edges().is_empty():
					continue
				if bio_chronicle.size() < 24:
					bio_chronicle.append({
						"eid": str(ev_c.get("id", "")),
						"year": ey_fb,
						"season": int(ev_c.get("season", 0)),
						"type": et_c,
						"en": en_c,
						"vi": vi_c,
					})
			sim_years_fb.sort()
			for yi in range(1, sim_years_fb.size()):
				bio_max_gap = maxi(bio_max_gap, sim_years_fb[yi] - sim_years_fb[yi - 1])
			if not sim_years_fb.is_empty():
				bio_max_gap = maxi(bio_max_gap, maxi(0, bp_sim_end - sim_years_fb[sim_years_fb.size() - 1]))
			elif bp_sim_end > bp_sim_start:
				bio_max_gap = bp_sim_end - bp_sim_start
		var bp_forged_nm: String = _person_forged_item_name(bp)
		sample_bios.append({
			"pid": bpid,
			"name": str(bp.get("name", bpid)),
			"cast_key": str(bp.get("cast_key", "")),
			"alive": bool(bp.get("alive", false)),
			"age": snappedf(float((bio_cands[bi] as Dictionary)["lived_age"]), 0.1),
			"realm_index": int(bp.get("realm_index", 0)),
			"sect_name": sname,
			"sect_rank": str(bp.get("sect_rank", "")),
			"personality_traits": pers_traits,
			"last_trait_shift_season": int(bp.get("last_trait_shift_season", -1)),
			"signature_forged_item_name": bp_forged_nm,
			"milestone_forged_name": bp_forged_nm,
			"milestone_forged_parts": (bp["milestone_forged_parts"] as Dictionary).duplicate(true) if bp.get("milestone_forged_parts") is Dictionary else {},
			"milestone_founded_clan": bool(bp.get("milestone_founded_clan", false)),
			"milestone_cult_bonus": snappedf(float(bp.get("milestone_cult_bonus", 0.0)), 0.001),
			"lineages": lin_info,
			"memories_count": Array(bp.get("memories", [])).size(),
			"distinct_memory_kinds": int((bio_cands[bi] as Dictionary)["distinct_kinds"]),
			"life_ledger_count": Array(bp.get("life_ledger", [])).size() if bp.get("life_ledger") is Array else 0,
			"max_gap_years": bio_max_gap,
			"memories": Array(bp.get("memories", [])).duplicate(true),
			"chronicle": bio_chronicle,
		})

	var mem_stats: Dictionary = _compute_float_stats(mem_counts)
	var kind_stats: Dictionary = _compute_float_stats(kind_counts)
	var ms_lived_stats: Dictionary = _compute_float_stats(milestone_lived_kind_counts)
	var has_100y: bool = mem_counts.size() > 0
	return {
		"cast_100y_count": mem_counts.size(),
		"memories_per_npc": mem_stats,
		"distinct_kinds_per_npc": kind_stats,
		"milestones_lived_distinct_per_npc": ms_lived_stats,
		"pass_memories_p50_ge_6": has_100y and float(mem_stats["p50"]) >= 6.0,
		"pass_memories_mean_ge_6": has_100y and float(mem_stats["mean"]) >= 6.0,
		"pass_distinct_kinds_p50_ge_6": has_100y and float(kind_stats["p50"]) >= 6.0,
		"pass_distinct_kinds_mean_ge_6": has_100y and float(kind_stats["mean"]) >= 6.0,
		"sworn_and_spouse_violations": top_rel_sworn_spouse,
		"duplicate_same_spouse_marriages": top_rel_dup_marriages,
		"spouse_as_disciple_violations": top_rel_spouse_disciple,
		"sworn_and_disciple_violations": top_rel_sworn_disciple,
		"overlapping_marriage_violations": top_rel_overlapping_marriages,
		"unexplained_remarriage_violations": top_rel_unexplained_remarriages,
		"sworn_sibling_kill_without_fallout": top_rel_sworn_kill_no_fallout,
		"master_disciple_kill_without_fallout": top_rel_md_kill_no_fallout,
		"max_coda_repeat_in_bio": top_max_coda_repeat_in_bio,
		"relationship_violation_samples": top_rel_samples,
		"sample_biographies": sample_bios,
	}


static func _collect_phase2_telemetry(
	db: WorldDB, end_year: int, max_active_great_sects: int,
	ruins_formed_total: int = -1,
	ruins_deepened_total: int = 0,
	ruins_formed_events_total: int = 0
) -> Dictionary:
	var w_led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var sects_tbl: Dictionary = db.table_view("sects")
	var places_tbl: Dictionary = db.table_view("places")
	var people_tbl: Dictionary = db.table_view("people")

	var sect_name_of := func(sid: String) -> String:
		if sid == "":
			return ""
		var sv: Variant = sects_tbl.get(sid, null)
		return str((sv as Dictionary).get("name", sid)) if sv is Dictionary else sid

	var place_name_of := func(plid: String) -> String:
		if plid == "":
			return ""
		var pv: Variant = places_tbl.get(plid, null)
		return str((pv as Dictionary).get("name", plid)) if pv is Dictionary else plid

	var person_name_of := func(pid: String) -> String:
		if pid == "":
			return ""
		var pv: Variant = people_tbl.get(pid, null)
		return str((pv as Dictionary).get("name", pid)) if pv is Dictionary else pid

	# 1. Dynamic Ages (`dynamic_eras`)
	var raw_eras: Array = Array(w_led.get("dynamic_eras", []))
	var dyn_eras_out: Array = []
	var distinct_archetypes: Dictionary = {}
	var eras_post_1350: int = 0
	var short_lt_30y: int = 0
	var over_75y: int = 0
	var era_transitions_total: int = 0
	var era_transitions_forced: int = 0
	for raw_e in raw_eras:
		if not (raw_e is Dictionary):
			continue
		var de: Dictionary = raw_e as Dictionary
		var aid: String = str(de.get("archetype_id", ""))
		var sy: int = int(de.get("start_year", 0))
		var ey: int = int(de.get("end_year", -1))
		var trig: String = str(de.get("trigger_reason", ""))
		if aid != "":
			distinct_archetypes[aid] = true
		if sy >= 1350:
			eras_post_1350 += 1
		if trig != "" and trig != "initial_y1200" and trig != "legacy_backfill":
			era_transitions_total += 1
			if trig == "forced_max_years":
				era_transitions_forced += 1
		var dur: int = (ey - sy) if ey >= 0 else (end_year - sy)
		if ey >= 0 and dur < 30:
			short_lt_30y += 1
		if dur > 75:
			over_75y += 1
		dyn_eras_out.append({
			"id": str(de.get("id", "")),
			"archetype_id": aid,
			"ordinal": int(de.get("ordinal", 1)),
			"start_year": sy,
			"end_year": ey,
			"duration_years": dur,
			"trigger_reason": trig,
		})
	var era_transitions_forced_pct: float = (
		snappedf(100.0 * float(era_transitions_forced) / float(era_transitions_total), 0.1)
		if era_transitions_total > 0
		else 0.0
	)
	var era_archetype_list: Array = distinct_archetypes.keys()
	era_archetype_list.sort()

	# 2. Great Powers & Hegemony (`great_powers`)
	var gp_v: Variant = w_led.get("great_powers", {})
	var gp: Dictionary = gp_v as Dictionary if gp_v is Dictionary else {}
	var raw_ranked: Array = Array(gp.get("ranked", []))
	var top6_out: Array = []
	for raw_r in raw_ranked:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var rsid: String = str(r.get("sect_id", ""))
		top6_out.append({
			"rank": int(r.get("rank", 0)),
			"sect_id": rsid,
			"sect_name": sect_name_of.call(rsid),
			"power_score": snappedf(float(r.get("power_score", 0.0)), 0.01),
			"regions": int(r.get("regions", 0)),
			"members": int(r.get("members", 0)),
			"treasury": snappedf(float(r.get("treasury", 0.0)), 0.01),
		})

	var raw_hist: Array = Array(gp.get("history", []))
	var shifts_out: Array = []
	var shifts_by_kind: Dictionary = {
		"hegemon_change": 0,
		"top6_enter": 0,
		"top6_exit": 0,
		"sect_promoted": 0,
		"sect_demoted": 0,
		"sect_shattered": 0,
		"sect_schism": 0,
	}
	var last_top6_exit_year: Dictionary = {}
	var rank6_reentries_lt_10y: int = 0
	for raw_h in raw_hist:
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var hk: String = str(h.get("kind", ""))
		var hy: int = int(h.get("year", 0))
		var hsid: String = str(h.get("sect_id", ""))
		var hpsid: String = str(h.get("prev_sect_id", ""))
		shifts_by_kind[hk] = int(shifts_by_kind.get(hk, 0)) + 1
		if hk == "top6_exit" or hk == "exited_top6":
			if hsid != "":
				last_top6_exit_year[hsid] = hy
		elif hk == "top6_enter" or hk == "entered_top6":
			if hsid != "" and last_top6_exit_year.has(hsid) and (hy - int(last_top6_exit_year[hsid])) < 10:
				rank6_reentries_lt_10y += 1
		shifts_out.append({
			"year": hy,
			"kind": hk,
			"sect_id": hsid,
			"sect_name": sect_name_of.call(hsid),
			"prev_sect_id": hpsid,
			"prev_sect_name": sect_name_of.call(hpsid),
			"rank": int(h.get("rank", 0)),
		})
	var heg_id: String = str(gp.get("hegemon_id", ""))
	var heg_ratio: float = snappedf(float(gp.get("hegemony_ratio", 1.0)), 0.0001)

	# 3. Permanent Ruins & Landmarks (`ruins`)
	var raw_ruins: Array = Array(w_led.get("ruins", []))
	var ruins_by_kind: Dictionary = {
		"sect_fall": 0,
		"mega_battle": 0,
		"ht_fall": 0,
		"god_shatter": 0,
	}
	var ruins_by_status: Dictionary = {
		"ruined": 0,
		"scarred_landmark": 0,
	}
	var ruins_map_active: int = 0
	var ruins_by_place: Dictionary = {}
	var max_ruins_per_place: int = 0
	var ruins_out: Array = []
	for raw_u in raw_ruins:
		if not (raw_u is Dictionary):
			continue
		var u: Dictionary = raw_u as Dictionary
		var rk: String = str(u.get("kind", ""))
		var rs: String = str(u.get("status", "ruined"))
		var rpl: String = str(u.get("place_id", ""))
		var rsid2: String = str(u.get("source_sect_id", ""))
		var rpid2: String = str(u.get("source_person_id", ""))
		var ma: bool = bool(u.get("map_active", true))
		ruins_by_kind[rk] = int(ruins_by_kind.get(rk, 0)) + 1
		ruins_by_status[rs] = int(ruins_by_status.get(rs, 0)) + 1
		if ma:
			ruins_map_active += 1
		if rpl != "":
			var pc: int = int(ruins_by_place.get(rpl, 0)) + 1
			ruins_by_place[rpl] = pc
			max_ruins_per_place = maxi(max_ruins_per_place, pc)
		ruins_out.append({
			"id": str(u.get("id", "")),
			"year": int(u.get("year", 0)),
			"kind": rk,
			"status": rs,
			"place_id": rpl,
			"place_name": place_name_of.call(rpl),
			"source_sect_id": rsid2,
			"source_sect_name": sect_name_of.call(rsid2),
			"source_person_id": rpid2,
			"source_person_name": person_name_of.call(rpid2),
			"delve_count": int(u.get("delve_count", 0)),
			"map_active": ma,
			"market_detached": bool(u.get("market_detached", false)),
		})

	# 4. Historical Annual Series (`annual_series`)
	var ser_v: Variant = w_led.get("annual_series", {})
	var ser: Dictionary = ser_v as Dictionary if ser_v is Dictionary else {}
	var ser_points: int = Array(ser.get("years", [])).size()
	var ser_raw_buf: PackedByteArray = JSON.stringify(ser, "", false, true).to_utf8_buffer()
	var ser_gz_buf: PackedByteArray = ser_raw_buf.compress(FileAccess.COMPRESSION_GZIP)
	var ser_raw_bytes: int = ser_raw_buf.size()
	var ser_gz_bytes: int = ser_gz_buf.size()
	var ser_min_cov: float = INF
	for cv in Array(ser.get("commons_min_cover", [])):
		var fcv: float = float(cv)
		if is_finite(fcv) and fcv >= 0.0:
			ser_min_cov = minf(ser_min_cov, fcv)
	var ser_min_cov_out: float = snappedf(ser_min_cov, 0.001) if ser_min_cov < INF else 0.0

	var active_great_end: int = 0
	for sv in sects_tbl.values():
		if sv is Dictionary and str((sv as Dictionary).get("status", "")) == "active" and str((sv as Dictionary).get("kind", "")) == "great":
			active_great_end += 1
	var max_greats: int = maxi(max_active_great_sects, active_great_end)

	var pass_eras: bool = dyn_eras_out.size() >= 3 and eras_post_1350 >= 1 and short_lt_30y == 0 and over_75y == 0
	var pass_gp: bool = shifts_out.size() >= 2 and max_greats <= 9
	var pass_ruins: bool = ruins_out.size() >= 2
	var pass_series: bool = ser_points >= 200 and ser_gz_bytes < 25600
	return {
		"active_era_id": str(w_led.get("active_era_id", "")),
		"dynamic_eras_total": dyn_eras_out.size(),
		"dynamic_eras_distinct": distinct_archetypes.size(),
		"dynamic_eras_archetypes": era_archetype_list,
		"era_transitions_total": era_transitions_total,
		"era_transitions_forced": era_transitions_forced,
		"era_transitions_forced_pct": era_transitions_forced_pct,
		"dynamic_eras_post_1350": eras_post_1350,
		"dynamic_eras_short_lt_30y": short_lt_30y,
		"dynamic_eras_over_75y": over_75y,
		"dynamic_eras": dyn_eras_out,
		"great_power_shifts_total": shifts_out.size(),
		"great_power_shifts_by_kind": shifts_by_kind,
		"hegemon_changes": int(shifts_by_kind.get("hegemon_change", 0)),
		"organic_sect_shatters": maxi(0, int(shifts_by_kind.get("sect_shattered", 0)) - int(ruins_by_kind.get("god_shatter", 0))),
		"organic_sect_schisms": int(shifts_by_kind.get("sect_schism", 0)),
		"rank6_reentries_lt_10y": rank6_reentries_lt_10y,
		"great_power_shifts": shifts_out,
		"great_powers_top6": top6_out,
		"hegemon_id": heg_id,
		"hegemon_name": sect_name_of.call(heg_id),
		"hegemony_ratio": heg_ratio,
		"active_great_sects_end": active_great_end,
		"max_active_great_sects": max_greats,
		"permanent_ruins_total": ruins_out.size(),
		"permanent_ruins_formed_total": ruins_formed_total if ruins_formed_total >= 0 else ruins_out.size(),
		"permanent_ruins_deepened_total": ruins_deepened_total,
		"permanent_ruins_formed_events_total": ruins_formed_events_total if ruins_formed_events_total > 0 else (ruins_formed_total if ruins_formed_total >= 0 else ruins_out.size()),
		"permanent_ruins_map_active": ruins_map_active,
		"max_ruins_per_place": max_ruins_per_place,
		"permanent_ruins_by_kind": ruins_by_kind,
		"permanent_ruins_by_status": ruins_by_status,
		"permanent_ruins": ruins_out,
		"annual_series_points": ser_points,
		"annual_series_raw_bytes": ser_raw_bytes,
		"annual_series_gz_bytes": ser_gz_bytes,
		"annual_series_commons_min_cover": ser_min_cov_out,
		"pass_dynamic_eras_ge_3": dyn_eras_out.size() >= 3,
		"pass_dynamic_eras_distinct_ge_3": distinct_archetypes.size() >= 3,
		"pass_dynamic_eras_post_1350_ge_1": eras_post_1350 >= 1,
		"pass_dynamic_eras_cadence": short_lt_30y == 0 and over_75y == 0,
		"pass_great_power_shifts_ge_2": shifts_out.size() >= 2,
		"pass_great_sect_cap_le_9": max_greats <= 9,
		"pass_permanent_ruins_ge_2": ruins_out.size() >= 2,
		"pass_annual_series_gz_lt_25600": ser_gz_bytes < 25600,
		"pass_all_phase2_gates": pass_eras and pass_gp and pass_ruins and pass_series,
	}


static func _try_mortal_succession(session: GameSession, diag: Dictionary = {}) -> bool:
	var sopts: Dictionary = session.succession_options()
	var heirs: Array = Array(sopts.get("heirs", []))
	if not diag.is_empty():
		diag["heirs_count"] = int(diag.get("heirs_count", 0)) + heirs.size()
		diag["karma_at_death"] = session.karma
		diag["status_at_death"] = str(sopts.get("status", session.playthrough_status))
	if heirs.is_empty():
		if not diag.is_empty():
			var fails: Array = diag.get("fail_reasons", []) as Array
			fails.append("no_heirs")
			diag["fail_reasons"] = fails
		return false
	# Pick the first AFFORDABLE heir (prefer lowest karma cost / Realm 0 if karma is low).
	var pick_id: String = ""
	var best_cost: int = 999999
	for raw_h in heirs:
		var hid_c: String = str((raw_h as Dictionary).get("id", (raw_h as Dictionary).get("person_id", ""))) if raw_h is Dictionary else str(raw_h)
		if hid_c == "":
			continue
		var h_cost: int = int((raw_h as Dictionary).get("cost", 0)) if raw_h is Dictionary else 0
		var h_aff: bool = bool((raw_h as Dictionary).get("affordable", h_cost <= session.karma)) if raw_h is Dictionary else true
		if h_aff and (pick_id == "" or h_cost < best_cost):
			pick_id = hid_c
			best_cost = h_cost
	if pick_id == "":
		var h0: Variant = heirs[0]
		pick_id = str((h0 as Dictionary).get("id", (h0 as Dictionary).get("person_id", ""))) if h0 is Dictionary else str(h0)
	if pick_id == "":
		return false
	var sr: Dictionary = session.succeed_heir(pick_id, {})
	if not bool(sr.get("ok", false)) and not diag.is_empty():
		var fails2: Array = diag.get("fail_reasons", []) as Array
		fails2.append(str(sr.get("reason", "succeed_heir_failed")))
		diag["fail_reasons"] = fails2
	return bool(sr.get("ok", false))


static func _maybe_progress_mortal_cultivation(gd: GameData, session: GameSession, diag: Dictionary = {}) -> void:
	if session == null or session.is_observer_mode() or session.player == null or session.life_over or gd == null:
		return
	var blk: Dictionary = session.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return
	if session.player.realm_index >= gd.realms().size() - 1:
		return
	if not CultivationRules.at_bottleneck(session.player, gd):
		return
	var bt_pv: Dictionary = session.breakthrough_preview()
	var is_pill: bool = bool(bt_pv.get("is_pill", false))
	var bt_res: Dictionary = {}
	if is_pill:
		bt_res = session.attempt_breakthrough(false)
	else:
		# Do not waste rare bare attempts (0.4% base, clamped to 1%) early in life while a pill can still be grown/crafted.
		var sh_bt: StatSheet = session.sheet()
		var left_y: float = CultivationRules.lifespan(session.player, gd, sh_bt).total - session.player.age
		if left_y <= 4.0 and CultivationRules.bare_attempt_left(session.player, gd):
			bt_res = session.attempt_breakthrough(true)
		else:
			return
	if not diag.is_empty():
		diag["mortal_breakthrough_attempts"] = int(diag.get("mortal_breakthrough_attempts", 0)) + 1
		if bool(bt_res.get("success", false)):
			diag["mortal_breakthrough_successes"] = int(diag.get("mortal_breakthrough_successes", 0)) + 1


static func _mortal_next_bt_plan(gd: GameData, session: GameSession) -> Dictionary:
	if gd == null or session == null or session.player == null:
		return {}
	if session.player.realm_index >= gd.realms().size() - 1:
		return {}
	var next_r: Dictionary = gd.realm(session.player.realm_index + 1)
	var req_v: Variant = next_r.get("entry_requirement", null)
	if not (req_v is Dictionary):
		return {}
	var tag: String = str((req_v as Dictionary).get("item_tag", ""))
	if tag == "":
		return {}
	var recipe: Dictionary = Advisor.recipe_for_tag(gd, tag)
	var pill: Dictionary = Advisor.best_pill(session, tag)
	return {"tag": tag, "recipe": recipe, "pill": pill}


static func _tend_mortal_field_for_breakthrough(gd: GameData, session: GameSession) -> Dictionary:
	var info := {"needs_home_action": false, "has_ready": false, "has_free_plot": false, "need_seeds": false}
	if session == null or session.is_observer_mode() or session.player == null or session.life_over or session.db == null or session.field == null:
		return info
	if str(session.pending_blocker().get("kind", "none")) != "none":
		return info
	var p: Character = session.player
	var bt_plan: Dictionary = _mortal_next_bt_plan(gd, session)
	var recipe: Dictionary = bt_plan.get("recipe", {}) as Dictionary
	if recipe.is_empty():
		return info
	var need_ages: Dictionary = {}
	var main_herb: String = ""
	var main_min_age: float = 40.0
	var main_qty: int = 2
	var sub_herb: String = ""
	var sub_min_age: float = 5.0
	var sub_qty: int = 1
	for raw_ing in Array(recipe.get("ingredients", [])):
		if not (raw_ing is Dictionary):
			continue
		var ing: Dictionary = raw_ing as Dictionary
		if Alchemy.is_herb_entry(ing):
			var hid_m: String = str(ing.get("herb", ""))
			var m_age: float = float(ing.get("min_age", gd.herb(hid_m).get("mature_years", 1.0)))
			if hid_m != "":
				need_ages[hid_m] = m_age
				if main_herb == "":
					main_herb = hid_m
					main_min_age = m_age
					main_qty = maxi(1, int(ing.get("qty", 1)))
		else:
			var b_el: String = str(ing.get("element", ""))
			var b_val: float = float(ing.get("value", 0.0))
			var b_hid: String = Alchemy.basic_herb(gd, b_el)
			if b_hid != "":
				var b_age: float = float(gd.herb(b_hid).get("mature_years", 1.0))
				var comp_ages: Array = Alchemy.companion_ages(gd, b_el, b_val) if b_val > 0.0 else []
				if not comp_ages.is_empty():
					b_age = maxf(b_age, float(comp_ages[0]))
				need_ages[b_hid] = b_age
				if sub_herb == "":
					sub_herb = b_hid
					sub_min_age = b_age
					sub_qty = maxi(1, comp_ages.size())
	var train_herb: String = "ngung_khi_thao"
	var need_train: bool = p.skill_level(Alchemy.SKILL) + 1 < int(recipe.get("min_level", 1))
	if need_train:
		need_ages[train_herb] = float(gd.herb(train_herb).get("mature_years", 1.0))

	var planted: Dictionary = session.field.planted(p)
	var ready_to_harvest: Array[int] = []
	var planted_main: int = 0
	var planted_sub: int = 0
	var planted_train: int = 0
	for raw_pk in planted.keys():
		var pk: int = int(raw_pk)
		var hd: Dictionary = planted[raw_pk] as Dictionary
		var htpl: String = str(hd.get("template", ""))
		var hage: float = float(hd.get("age", 0.0))
		var target_age: float = float(need_ages.get(htpl, gd.herb(htpl).get("mature_years", 1.0)))
		if hage >= target_age:
			ready_to_harvest.append(pk)
		elif htpl == main_herb:
			planted_main += 1
		elif htpl == sub_herb:
			planted_sub += 1
		elif htpl == train_herb:
			planted_train += 1
	var sh: StatSheet = session.sheet()
	var has_free_plot: bool = session.field.free_plot(p, sh) != -1
	info["has_ready"] = not ready_to_harvest.is_empty()
	info["has_free_plot"] = has_free_plot
	info["need_seeds"] = has_free_plot
	if not ready_to_harvest.is_empty() or has_free_plot:
		info["needs_home_action"] = true
	if p.location_id != p.home_id and not p.has_capability(14):
		return info
	ready_to_harvest.sort()
	for pk_h in ready_to_harvest:
		session.harvest(pk_h)
	info["has_ready"] = false
	# Recompute inventory counts after harvesting.
	var inv_main_ready: int = 0
	var inv_sub_ready: int = 0
	var inv_train_ready: int = 0
	for raw_it in session.db.items_of(p.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "herb" or int(it.get("plot", -1)) >= 0:
			continue
		var tpl_i: String = str(it.get("template", ""))
		var age_i: float = float(it.get("age", 0.0))
		if tpl_i == main_herb and age_i >= main_min_age:
			inv_main_ready += 1
		elif tpl_i == sub_herb and age_i >= sub_min_age:
			inv_sub_ready += 1
		elif tpl_i == train_herb and age_i >= float(need_ages.get(train_herb, 1.0)):
			inv_train_ready += 1
	var home_rec: Dictionary = session.db.peek_record("places", p.home_id)
	var max_fills: int = maxi(1, session.field.plot_count(p, sh))
	for _fi in max_fills:
		if session.field.free_plot(p, sh) == -1:
			break
		var want_list: Array[String] = []
		if main_herb != "" and (inv_main_ready + planted_main) < main_qty:
			want_list.append(main_herb)
		if sub_herb != "" and (inv_sub_ready + planted_sub) < sub_qty:
			want_list.append(sub_herb)
		if need_train and not want_list.has(train_herb):
			want_list.append(train_herb)
		if main_herb != "" and not need_train and not want_list.has(main_herb):
			want_list.append(main_herb)
		if not want_list.has(train_herb):
			want_list.append(train_herb)
		var did_plant: bool = false
		for w_hid in want_list:
			var h_def: Dictionary = gd.herb(w_hid)
			if h_def.is_empty():
				continue
			if p.linh_thach < int(h_def.get("seed_price", 0)):
				continue
			if not session.field.seed_catalog(p.realm_index).has(h_def):
				continue
			var hf: Dictionary = HerbFit.fit(gd, h_def, home_rec, session.db)
			if not bool(hf.get("plantable", false)):
				continue
			var pr: Dictionary = session.plant(w_hid)
			if bool(pr.get("ok", false)):
				did_plant = true
				if w_hid == main_herb:
					planted_main += 1
				elif w_hid == sub_herb:
					planted_sub += 1
				elif w_hid == train_herb:
					planted_train += 1
				break
		if not did_plant:
			break
	var still_free: bool = session.field.free_plot(p, sh) != -1
	info["has_free_plot"] = still_free
	info["need_seeds"] = still_free and ((inv_main_ready + planted_main) < main_qty or (inv_sub_ready + planted_sub) < sub_qty or (need_train and (inv_train_ready + planted_train) < 1))
	info["needs_home_action"] = still_free
	return info


static func _choose_mortal_season_action(gd: GameData, session: GameSession) -> Dictionary:
	if session == null or session.is_observer_mode() or session.player == null or session.life_over or gd == null:
		return {"ok": false, "lines": ["no_mortal_session"]}
	var p: Character = session.player
	var bt_plan: Dictionary = _mortal_next_bt_plan(gd, session)
	var recipe: Dictionary = bt_plan.get("recipe", {}) as Dictionary
	var has_pill: bool = not (bt_plan.get("pill", {}) as Dictionary).is_empty()
	if not has_pill and not recipe.is_empty() and session.alchemy != null:
		var rec_id: String = str(recipe.get("id", ""))
		var min_lv: int = int(recipe.get("min_level", 1))
		if p.skill_level(Alchemy.SKILL) + 1 >= min_lv and rec_id != "":
			var ing_chk: Dictionary = session.alchemy.find_ingredients(p, recipe)
			if bool(ing_chk.get("ok", false)) and p.linh_thach >= session.alchemy.fuel(recipe, p):
				var cr_bt: Dictionary = session.craft(rec_id)
				if bool(cr_bt.get("ok", false)):
					return cr_bt
		else:
			var tr_rec: Dictionary = gd.recipe("tu_khi_dan")
			if not tr_rec.is_empty():
				var tr_chk: Dictionary = session.alchemy.find_ingredients(p, tr_rec)
				if bool(tr_chk.get("ok", false)) and p.linh_thach >= session.alchemy.fuel(tr_rec, p):
					var cr_tr: Dictionary = session.craft("tu_khi_dan")
					if bool(cr_tr.get("ok", false)):
						return cr_tr
	# Once a breakthrough pill is held, sprint to bottleneck instead of farming missions (just keep a 40 LT buffer).
	var at_bn: bool = CultivationRules.at_bottleneck(p, gd)
	var mission_cap: int = 40 if (has_pill and not at_bn) else (120 if (not has_pill and not recipe.is_empty() and p.skill_level(Alchemy.SKILL) + 1 >= int(recipe.get("min_level", 1))) else 200)
	if p.linh_thach < mission_cap and not (has_pill and at_bn):
		var pl_now: Dictionary = session.db.peek_record("places", p.location_id)
		var sect_now: Dictionary = session.db.peek_record("sects", p.sect_id) if p.sect_id != "" else {}
		var can_work_here: bool = (
			bool(pl_now.get("bounties", false))
			or (not sect_now.is_empty() and str(sect_now.get("hq_place_id", "")) == p.location_id)
		)
		if can_work_here:
			var ms_r: Dictionary = session.mission()
			if bool(ms_r.get("ok", false)):
				return ms_r
	return session.cultivate(1)


static func _has_affordable_mortal_heir(gd: GameData, session: GameSession) -> Dictionary:
	var p_id: String = session.player.id
	var child_count: int = 0
	var disc_count: int = 0
	var seen_ids: Dictionary = {}
	var first_disc: String = ""
	var first_child: String = ""
	for raw_t in session.db.ties_of_any(p_id):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pin_d: Dictionary = td.get("pin", {}) as Dictionary if td.get("pin") is Dictionary else {}
		var o_id: String = str(td.get("b", "")) if str(td.get("a", "")) == p_id else str(td.get("a", ""))
		if o_id == "" or seen_ids.has(o_id):
			continue
		var is_disc: bool = (str(pin_d.get("su_do", "")) != "" and Ties.master_of(session.db, o_id) == p_id)
		var is_child: bool = false
		if bool(pin_d.get("kin", false)):
			var o_chk: Dictionary = session.db.peek_record("people", o_id)
			is_child = (
				str(o_chk.get("father_id", "")) == p_id
				or str(o_chk.get("mother_id", "")) == p_id
				or str(o_chk.get("parent_id", "")) == p_id
				or str(o_chk.get("co_parent_id", "")) == p_id
			)
		if is_disc or is_child:
			var o_rec: Dictionary = session.db.peek_record("people", o_id)
			if bool(o_rec.get("alive", false)):
				var o_cost: int = KarmicRules.heir_cost(gd, int(o_rec.get("realm_index", 0)))
				if o_cost <= session.karma:
					seen_ids[o_id] = true
					if is_disc:
						disc_count += 1
						if first_disc == "":
							first_disc = o_id
					if is_child:
						child_count += 1
						if first_child == "":
							first_child = o_id
	for c_raw in session.db.children_of(p_id):
		var cid_chk: String = str(c_raw)
		if cid_chk == "" or seen_ids.has(cid_chk):
			continue
		var c_rec: Dictionary = session.db.peek_record("people", cid_chk)
		if bool(c_rec.get("alive", false)) and KarmicRules.heir_cost(gd, int(c_rec.get("realm_index", 0))) <= session.karma:
			seen_ids[cid_chk] = true
			child_count += 1
			if first_child == "":
				first_child = cid_chk
	return {
		"has_heir": (child_count + disc_count) > 0,
		"affordable_heir_count": seen_ids.size(),
		"child_count": child_count,
		"disciple_count": disc_count,
		"disciple_id": first_disc,
		"child_id": first_child,
	}


static func _maybe_adopt_mortal_heir(gd: GameData, session: GameSession, diag: Dictionary = {}) -> void:
	if session == null or session.is_observer_mode() or session.player == null or session.life_over or session.db == null:
		return
	# Actively attempt bottlenecks via real player breakthrough actions (pill-first; bare only near end-of-life).
	_maybe_progress_mortal_cultivation(gd, session, diag)
	if session.life_over or session.is_observer_mode() or session.player == null:
		return
	# Free Spirit Field tending at home so 40y hoang_tinh_sam + sub-herbs grow toward truc_co_dan.
	var field_info: Dictionary = _tend_mortal_field_for_breakthrough(gd, session)
	var bt_plan_cur: Dictionary = _mortal_next_bt_plan(gd, session)
	var has_bt_pill: bool = not (bt_plan_cur.get("pill", {}) as Dictionary).is_empty()
	var can_craft_now: bool = false
	var bt_recipe_cur: Dictionary = bt_plan_cur.get("recipe", {}) as Dictionary
	if not has_bt_pill and not bt_recipe_cur.is_empty() and session.alchemy != null:
		if session.player.skill_level(Alchemy.SKILL) + 1 >= int(bt_recipe_cur.get("min_level", 1)):
			can_craft_now = bool(session.alchemy.find_ingredients(session.player, bt_recipe_cur).get("ok", false))
	# Opportunistically join a local sect seat for mission income + sect mates (free, no travel).
	if session.player.sect_id == "" and str(session.pending_blocker().get("kind", "none")) == "none":
		var loc_rec_s: Dictionary = session.db.peek_record("places", session.player.location_id)
		if str(loc_rec_s.get("sect_id", "")) != "":
			session.join_sect()
	# Simple hysteresis for earning spirit stones via real sect missions / bounties (prevents lt=0 stalls).
	if session.player.linh_thach < 60 and not can_craft_now and str(session.pending_blocker().get("kind", "none")) == "none":
		var pl_chk: Dictionary = session.db.peek_record("places", session.player.location_id)
		var sect_chk: Dictionary = session.db.peek_record("sects", session.player.sect_id) if session.player.sect_id != "" else {}
		var work_here: bool = (
			bool(pl_chk.get("bounties", false))
			or (not sect_chk.is_empty() and str(sect_chk.get("hq_place_id", "")) == session.player.location_id)
		)
		if not work_here:
			var work_dest: String = ""
			if not sect_chk.is_empty():
				var sh_id: String = str(sect_chk.get("hq_place_id", ""))
				if sh_id != "" and (session.knowledge == null or session.knowledge.knows_place(sh_id)):
					work_dest = sh_id
			if work_dest == "":
				var best_sect_pl: String = ""
				var best_bounty_pl: String = ""
				for raw_pl in session.db.all("places"):
					if not (raw_pl is Dictionary):
						continue
					var pld: Dictionary = raw_pl as Dictionary
					var pl_id_c: String = str(pld.get("id", ""))
					if pl_id_c == "" or (session.knowledge != null and not session.knowledge.knows_place(pl_id_c)):
						continue
					var sid_c: String = str(pld.get("sect_id", ""))
					if session.player.sect_id == "" and sid_c != "":
						var sd_c: Dictionary = session.db.peek_record("sects", sid_c)
						if not sd_c.is_empty() and session.sect_members != null and bool(session.sect_members.can_join(session.player, sd_c).get("ok", false)):
							if best_sect_pl == "" or pl_id_c < best_sect_pl:
								best_sect_pl = pl_id_c
					if bool(pld.get("bounties", false)):
						if best_bounty_pl == "" or pl_id_c < best_bounty_pl:
							best_bounty_pl = pl_id_c
				work_dest = best_sect_pl if best_sect_pl != "" else best_bounty_pl
			if work_dest != "" and work_dest != session.player.location_id:
				session.travel(work_dest)
				_drain_mortal_pending(session)
				if session.life_over or session.is_observer_mode():
					return
				if session.player.sect_id == "":
					var w_rec: Dictionary = session.db.peek_record("places", session.player.location_id)
					if str(w_rec.get("sect_id", "")) != "":
						session.join_sect()
	var abs_s: int = session.season_index()
	if abs_s % 2 != 0:
		return
	var p_id: String = session.player.id
	var p_realm: int = session.player.realm_index
	var p_sect: String = session.player.sect_id
	var p_loc: String = session.player.location_id
	var heir_chk: Dictionary = _has_affordable_mortal_heir(gd, session)
	var aff_heirs: int = int(heir_chk.get("affordable_heir_count", 0))
	var has_disciple: bool = int(heir_chk.get("disciple_count", 0)) > 0
	var player_has_dao_lu: bool = InteractionRules.has_living_dao_lu(session.db, p_id)
	if aff_heirs > 0 and not diag.is_empty() and str(diag.get("last_heir_source", "")) == "":
		diag["last_heir_source"] = "organic"
		diag["organic_disciples_seen"] = int(diag.get("organic_disciples_seen", 0)) + 1
	# Return home promptly when herbs are ready to harvest (free) or when funded to plant/tend plots.
	var want_home_now: bool = bool(field_info.get("has_ready", false)) or (bool(field_info.get("need_seeds", false)) and session.player.linh_thach >= 60) or (bool(field_info.get("needs_home_action", false)) and session.player.linh_thach >= 180)
	if aff_heirs >= 1 and want_home_now and session.player.home_id != "" and p_loc != session.player.home_id and abs_s % 4 == 0:
		if str(session.pending_blocker().get("kind", "none")) == "none":
			session.travel(session.player.home_id)
			_drain_mortal_pending(session)
			if session.life_over or session.is_observer_mode():
				return
			field_info = _tend_mortal_field_for_breakthrough(gd, session)
			p_loc = session.player.location_id
	# Maintain up to 2 living affordable heirs (child/disciple) so unexpected death never causes `no_heirs`.
	if aff_heirs < 2 and str(session.pending_blocker().get("kind", "none")) == "none":
		var adopt_cands: Array = session.adoptable_child_candidates()
		for raw_ac in adopt_cands:
			if not (raw_ac is Dictionary):
				continue
			var ac: Dictionary = raw_ac as Dictionary
			var ac_id: String = str(ac.get("id", ""))
			var ac_realm: int = int(ac.get("realm_index", 0))
			if ac_id == "" or KarmicRules.heir_cost(gd, ac_realm) > session.karma:
				continue
			if not diag.is_empty():
				diag["player_action_attempts"] = int(diag.get("player_action_attempts", 0)) + 1
			var ad_r: Dictionary = session.adopt_disciple_as_child(ac_id)
			if bool(ad_r.get("ok", false)):
				if not diag.is_empty():
					diag["player_action_children_adopted"] = int(diag.get("player_action_children_adopted", 0)) + 1
					diag["last_heir_source"] = "player_action_adopt"
				aff_heirs += 1
				break
		if aff_heirs == 0 and session.player.age >= 22.0 and str(session.pending_blocker().get("kind", "none")) == "none":
			var best_orphan_id: String = ""
			var best_orphan_loc: String = ""
			var best_orphan_age: float = 999999.0
			for raw_op in session.db.living_raw():
				if not (raw_op is Dictionary):
					continue
				var opd: Dictionary = raw_op as Dictionary
				var op_id: String = str(opd.get("id", ""))
				if op_id == "" or op_id == p_id or bool(opd.get("is_beast", false)) or bool(opd.get("is_player", false)):
					continue
				if int(opd.get("realm_index", 0)) > p_realm or KarmicRules.heir_cost(gd, int(opd.get("realm_index", 0))) > session.karma:
					continue
				var op_chk: Dictionary = Families.can_register_player_child(session.db, session.player, op_id, "adopted", gd)
				if not bool(op_chk.get("ok", false)):
					continue
				var op_loc: String = str(opd.get("location_id", ""))
				if op_loc == "":
					continue
				if op_loc != session.player.location_id and session.knowledge != null and not session.knowledge.knows_place(op_loc):
					continue
				var op_age: float = float(opd.get("age", 9999.0))
				if best_orphan_id == "" or op_age < best_orphan_age - 0.01 or (absf(op_age - best_orphan_age) <= 0.01 and op_id < best_orphan_id):
					best_orphan_id = op_id
					best_orphan_loc = op_loc
					best_orphan_age = op_age
			if best_orphan_id != "":
				var tr_ok: bool = (best_orphan_loc == session.player.location_id)
				if not tr_ok:
					var tr_op: Dictionary = session.travel(best_orphan_loc)
					_drain_mortal_pending(session)
					tr_ok = bool(tr_op.get("ok", false)) and not session.life_over and not session.is_observer_mode()
				if tr_ok:
					if not diag.is_empty():
						diag["player_action_attempts"] = int(diag.get("player_action_attempts", 0)) + 1
					var ad_r2: Dictionary = session.adopt_disciple_as_child(best_orphan_id)
					if bool(ad_r2.get("ok", false)):
						if not diag.is_empty():
							diag["player_action_children_adopted"] = int(diag.get("player_action_children_adopted", 0)) + 1
							diag["last_heir_source"] = "player_action_adopt"
						aff_heirs += 1
						p_loc = session.player.location_id
	# Do NOT stop pursuing a disciple or Dao Lu just because one child was adopted.
	if has_disciple and player_has_dao_lu and aff_heirs >= 2:
		return
	var need_disciple: bool = (not has_disciple) or aff_heirs < 2
	var need_dao_lu: bool = not player_has_dao_lu
	var player_rec: Dictionary = session.player.to_dict()
	var take_disc_verb: Dictionary = InteractionRules.verb_def(gd, "take_disciple")
	var disc_verb: Dictionary = InteractionRules.verb_def(gd, "disciple")
	var dao_lu_verb: Dictionary = InteractionRules.verb_def(gd, "dao_lu")
	var max_per_season: int = maxi(1, int(InteractionRules.knobs(gd).get("interactions_per_person_per_season", 2)))
	# Authentic player-action recruitment ONLY (zero direct `Ties.set_master` shortcut!).
	var disc_local: Array[Dictionary] = []
	var disc_sect: Array[Dictionary] = []
	var disc_remote: Array[Dictionary] = []
	var dl_local: Array[Dictionary] = []
	var dl_sect: Array[Dictionary] = []
	var dl_remote: Array[Dictionary] = []
	var ppl_list: Array = session.db.living_raw()
	for raw_p in ppl_list:
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var cid: String = str(pd.get("id", ""))
		if cid == "" or cid == p_id or not bool(pd.get("alive", false)) or bool(pd.get("is_beast", false)) or bool(pd.get("is_player", false)):
			continue
		var c_realm: int = int(pd.get("realm_index", 0))
		if float(pd.get("age", 16.0)) < 12.0:
			continue
		if Ties.has_pin(session.db, p_id, cid, "kin"):
			continue
		var c_loc: String = str(pd.get("location_id", ""))
		var c_sect: String = str(pd.get("sect_id", ""))
		var can_disc: bool = (
			need_disciple
			and c_realm < p_realm
			and str(pd.get("master_id", "")) == ""
			and Ties.master_of(session.db, cid) == ""
			and not Ties.has_pin(session.db, p_id, cid, "dao_lu")
			and not disc_verb.is_empty()
			and InteractionRules.check_trait_side(gd, player_rec, pd, disc_verb)
		)
		var can_take_disc: bool = (
			need_disciple
			and c_realm <= p_realm
			and str(pd.get("master_id", "")) == ""
			and Ties.master_of(session.db, cid) == ""
			and not Ties.has_pin(session.db, p_id, cid, "dao_lu")
			and not take_disc_verb.is_empty()
			and InteractionRules.check_trait_side(gd, player_rec, pd, take_disc_verb)
		)
		if can_disc or can_take_disc:
			var item_d := {"id": cid, "att": int(pd.get("attitude", 0)), "realm": c_realm, "verb": "disciple" if can_disc else "take_disciple"}
			if c_loc == p_loc:
				disc_local.append(item_d)
			elif p_sect != "" and c_sect == p_sect:
				disc_sect.append(item_d)
			else:
				disc_remote.append(item_d)
		elif need_dao_lu and not Ties.has_pin(session.db, p_id, cid, "dao_lu") and not Ties.has_pin(session.db, p_id, cid, "ket_nghia") and not dao_lu_verb.is_empty():
			if Ties.notable(gd, session.db, p_id) or Ties.notable(gd, session.db, cid):
				var rom_chk: Dictionary = InteractionRules.is_romance_eligible(gd, session.db, session.player, pd, "dao_lu")
				if not bool(rom_chk.get("structural_block", true)):
					var item_dl := {"id": cid, "att": int(pd.get("attitude", 0)), "realm": c_realm, "verb": "dao_lu"}
					if c_loc == p_loc:
						dl_local.append(item_dl)
					elif p_sect != "" and c_sect == p_sect:
						dl_sect.append(item_dl)
					else:
						dl_remote.append(item_dl)
	var sort_cand := func(a: Dictionary, b: Dictionary) -> bool:
		var aa: int = int(a["att"])
		var ab: int = int(b["att"])
		if aa != ab:
			return aa > ab
		return str(a["id"]) < str(b["id"])
	var ordered: Array[Dictionary] = []
	for bucket in [disc_local, dl_local, disc_sect, dl_sect, disc_remote, dl_remote]:
		bucket.sort_custom(sort_cand)
		for entry_c in bucket:
			ordered.append(entry_c)
			if ordered.size() >= 6:
				break
		if ordered.size() >= 6:
			break
	if ordered.is_empty():
		return
	var focus_cand: Dictionary = ordered[0]
	var cand_id: String = str(focus_cand["id"])
	var verb_id: String = str(focus_cand["verb"])
	var verb_def: Dictionary = dao_lu_verb if verb_id == "dao_lu" else (take_disc_verb if verb_id == "take_disciple" else disc_verb)
	var cand_rec: Dictionary = session.db.peek_record("people", cand_id)
	var cand_loc: String = str(cand_rec.get("location_id", ""))
	if cand_loc != "" and cand_loc != session.player.location_id:
		# Do not leave home to chase a remote candidate while the Spirit Field needs tending/seeds and we lack a pill.
		if not has_bt_pill and (bool(field_info.get("need_seeds", false)) or bool(field_info.get("has_ready", false))) and aff_heirs >= 1 and session.player.age < 55.0:
			return
		var blk: Dictionary = session.pending_blocker()
		if str(blk.get("kind", "none")) != "none":
			return
		var tr_r: Dictionary = session.travel(cand_loc)
		_drain_mortal_pending(session)
		if not bool(tr_r.get("ok", false)) or session.life_over or session.is_observer_mode():
			return
	# Reserve enough spirit stones for breakthrough seeds/alchemy fuel and avoid draining below the work-trip threshold (60 LT).
	var gift_reserve: int = 220 if (not has_bt_pill and bool(field_info.get("need_seeds", false))) else (100 if not has_bt_pill else 60)
	var spare_lt: int = maxi(0, session.player.linh_thach - gift_reserve)
	var used_this_season: int = 0
	var was_met: bool = bool(session.db.peek_record("people", cand_id).get("met_player", false))
	if not was_met:
		var gr0: Dictionary = session.interact(cand_id, "greet", {})
		if bool(gr0.get("ok", false)):
			used_this_season += 1
	cand_rec = session.db.peek_record("people", cand_id)
	var cur_att: int = int(cand_rec.get("attitude", 0))
	var req_chk: Dictionary = InteractionRules.check_requirements(gd, session.db, verb_def, session.player, cand_rec, {})
	if not bool(req_chk.get("ok", false)):
		if was_met and used_this_season < max_per_season:
			var gr1: Dictionary = session.interact(cand_id, "greet", {})
			if bool(gr1.get("ok", false)):
				used_this_season += 1
		if used_this_season < max_per_season:
			if spare_lt >= 20:
				var gift_amt: int = mini(120, spare_lt)
				var gf_r: Dictionary = session.interact(cand_id, "gift", {"stones": gift_amt})
				if bool(gf_r.get("ok", false)):
					used_this_season += 1
			elif session.player.linh_thach < 60:
				var wk_r: Dictionary = session.interact(cand_id, "work", {})
				if bool(wk_r.get("ok", false)):
					used_this_season += 1
		return
	var target_att: int = 90 if verb_id == "dao_lu" else 65
	if cur_att < target_att and used_this_season < max_per_season and spare_lt >= 20:
		var gift_amt2: int = mini(120, spare_lt)
		var gf_r2: Dictionary = session.interact(cand_id, "gift", {"stones": gift_amt2})
		if bool(gf_r2.get("ok", false)):
			used_this_season += 1
	if cur_att < target_att and spare_lt >= 20:
		return
	if used_this_season >= max_per_season:
		return
	if not diag.is_empty():
		diag["player_action_attempts"] = int(diag.get("player_action_attempts", 0)) + 1
	var act_r: Dictionary = session.interact(cand_id, verb_id, {})
	if bool(act_r.get("ok", false)) and bool(act_r.get("accepted", false)):
		if verb_id == "dao_lu":
			if not diag.is_empty():
				diag["player_action_dao_lu_formed"] = int(diag.get("player_action_dao_lu_formed", 0)) + 1
				diag["last_heir_source"] = "player_action_dao_lu"
		else:
			if not diag.is_empty():
				diag["player_action_disciples_recruited"] = int(diag.get("player_action_disciples_recruited", 0)) + 1
				diag["last_heir_source"] = "player_action"
	elif not diag.is_empty():
		diag["player_action_refused"] = int(diag.get("player_action_refused", 0)) + 1
		var r_msg: String = str(act_r.get("reason", "refused" if bool(act_r.get("ok", false)) else "failed"))
		var p_fails: Array = diag.get("player_action_fail_reasons", []) as Array
		if p_fails.size() < 20:
			p_fails.append(r_msg)
		diag["player_action_fail_reasons"] = p_fails


static func _step_reloaded_session_one_season(session: GameSession, run_mode: String) -> bool:
	if session == null:
		return false
	if run_mode == "mortal" and not session.is_observer_mode():
		_drain_mortal_pending(session)
		if session.life_over:
			if not _try_mortal_succession(session):
				var obs_tr: Dictionary = session.enter_observer_mode("post_death")
				if not bool(obs_tr.get("ok", false)):
					return false
	var step_res: Dictionary
	if run_mode == "mortal" and not session.is_observer_mode():
		_maybe_adopt_mortal_heir(session.gd, session)
		var pre_si: int = session.season_index()
		step_res = _choose_mortal_season_action(session.gd, session)
		if session.season_index() == pre_si:
			_drain_mortal_pending(session)
			if session.life_over:
				if _try_mortal_succession(session):
					step_res = {"ok": true}
				else:
					var obs_tr2: Dictionary = session.enter_observer_mode("post_death")
					if bool(obs_tr2.get("ok", false)):
						step_res = session.observer_step("10x", {"preset": "quiet"}, {})
			else:
				step_res = _choose_mortal_season_action(session.gd, session)
	else:
		step_res = session.observer_step("10x", {"preset": "quiet"}, {})
	return bool(step_res.get("ok", false))


static func _drain_mortal_pending(session: GameSession) -> void:
	for _ev_i in 12:
		if not session.pending_perk_offer.is_empty():
			var perk_id: String = str(session.pending_perk_offer[0])
			var pk_r: Dictionary = session.commit_perk(perk_id)
			if not bool(pk_r.get("ok", false)) and not session.pending_perk_offer.is_empty():
				break
		elif session.has_pending_way_glimpse():
			var wg: Dictionary = session.pending_way_glimpse if session.pending_way_glimpse is Dictionary else {}
			var offer: Array = Array(wg.get("offer", []))
			var can_pick: bool = (
				session.player != null
				and session.gd != null
				and session.player.ways_unlocked.size() < DaoWay.max_ways(session.player, session.gd)
			)
			var picked: bool = false
			if can_pick:
				for raw_wid in offer:
					var wid: String = str(raw_wid)
					if wid != "" and not session.player.ways_unlocked.has(wid):
						var wg_r: Dictionary = session.way_pick_glimpse(wid)
						if bool(wg_r.get("ok", false)) or not session.has_pending_way_glimpse():
							picked = true
							break
			if not picked and session.has_pending_way_glimpse():
				var dec_r: Dictionary = session.way_pick_glimpse("")
				if not bool(dec_r.get("ok", false)) and session.has_pending_way_glimpse():
					break
		elif session.has_pending_mercy():
			session.choose_mercy(false)
		elif session.has_pending_event():
			var ev_d: Dictionary = session.pending_event if session.pending_event is Dictionary else {}
			var ch_arr: Array = Array(ev_d.get("choices", []))
			var resolved: bool = false
			for ci in range(ch_arr.size() - 1, -1, -1):
				var cr: Dictionary = session.choose(ci)
				if bool(cr.get("ok", false)) or not session.has_pending_event():
					resolved = true
					break
			if not resolved:
				for ci in range(maxi(1, ch_arr.size())):
					var cr2: Dictionary = session.choose(ci)
					if bool(cr2.get("ok", false)) or not session.has_pending_event():
						resolved = true
						break
			if not resolved and session.has_pending_event():
				session.pending_event = {}
				session.pending_meta = {}
				break
		else:
			break


static func _season_name_en(sn: int) -> String:
	match clampi(sn, 0, 3):
		0:
			return "Spring"
		1:
			return "Summer"
		2:
			return "Autumn"
		_:
			return "Winter"


static func _normalize_headline_core(text: String) -> String:
	var s: String = text.strip_edges()
	if s.is_empty():
		return ""
	# Strip optional short atmospheric lead-in before first comma/colon (`<= 6` words)
	var ci: int = s.find(",")
	var coli: int = s.find(":")
	var split_at: int = -1
	if ci > 0 and ci < 48:
		split_at = ci
	elif coli > 0 and coli < 48:
		split_at = coli
	if split_at > 0:
		var lead_words: PackedStringArray = s.left(split_at).strip_edges().split(" ", false)
		if lead_words.size() <= 6:
			s = s.substr(split_at + 1).strip_edges()
	return s.to_lower()


## Pure read-only clause-level repetition audit (Cycle 6 C6-C): extracts trailing coda/clause
## segments (`>= 4` words after `; `, ` — `, or final `, `) across a batch of rendered sentences
## and reports the maximum repeat count + top repeated clauses.
static func _extract_trailing_clause(text: String) -> String:
	var s: String = text.strip_edges()
	if s.is_empty():
		return ""
	while s.ends_with(".") or s.ends_with("!") or s.ends_with("?"):
		s = s.substr(0, s.length() - 1).strip_edges()
	var best_tail: String = ""
	var semi_i: int = s.rfind("; ")
	var dash_i: int = s.rfind(" — ")
	var split_i: int = maxi(semi_i, dash_i)
	if split_i >= 0:
		var step: int = 2 if split_i == semi_i else 3
		best_tail = s.substr(split_i + step).strip_edges()
	else:
		var comma_i: int = s.rfind(", ")
		if comma_i > 0:
			best_tail = s.substr(comma_i + 2).strip_edges()
	if best_tail.is_empty():
		return ""
	var low: String = best_tail.to_lower()
	var words: PackedStringArray = low.split(" ", false)
	if words.size() < 4:
		return ""
	return low


static func _extract_all_clauses(text: String) -> Array[String]:
	var out: Array[String] = []
	var s: String = text.strip_edges()
	if s.is_empty():
		return out
	while s.ends_with(".") or s.ends_with("!") or s.ends_with("?"):
		s = s.substr(0, s.length() - 1).strip_edges()
	var norm: String = s.replace(" — ", " | ").replace("; ", " | ").replace(", ", " | ")
	for seg in norm.split(" | ", false):
		var low: String = str(seg).strip_edges().to_lower()
		var words: PackedStringArray = low.split(" ", false)
		if words.size() >= 4:
			out.append(low)
	return out


static func _audit_clause_repetition(texts: Array) -> Dictionary:
	var counts: Dictionary = {}
	var any_counts: Dictionary = {}
	for raw_t in texts:
		var t_s: String = str(raw_t)
		var cl: String = _extract_trailing_clause(t_s)
		if not cl.is_empty():
			counts[cl] = int(counts.get(cl, 0)) + 1
		for acl in _extract_all_clauses(t_s):
			any_counts[acl] = int(any_counts.get(acl, 0)) + 1
	var pairs: Array = []
	for ck in counts:
		pairs.append({"clause": str(ck), "count": int(counts[ck])})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a["count"])
		var cb: int = int(b["count"])
		if ca != cb:
			return ca > cb
		return str(a["clause"]) < str(b["clause"])
	)
	var max_rep: int = int((pairs[0] as Dictionary)["count"]) if not pairs.is_empty() else 0
	var top_cl: String = str((pairs[0] as Dictionary)["clause"]) if not pairs.is_empty() else ""
	var top5: Array = []
	for i in mini(5, pairs.size()):
		top5.append(pairs[i])
	var any_max: int = 0
	var any_top: String = ""
	for ack in any_counts:
		var acnt: int = int(any_counts[ack])
		if acnt > any_max or (acnt == any_max and str(ack) < any_top):
			any_max = acnt
			any_top = str(ack)
	return {
		"max_coda_repeat": max_rep,
		"top_repeated_clause": top_cl,
		"top_repeated_clause_count": max_rep,
		"top_clauses": top5,
		"unique_clauses": counts.size(),
		"max_clause_repeat": any_max,
		"top_repeated_any_clause": any_top,
	}


static func _audit_world_headlines_y1350_1400(
	session: GameSession, loc_en: RefCounted, loc_vi: RefCounted, limit: int = 50
) -> Dictionary:
	var hl_en: Dictionary = _QueryChronicle.world_headlines(session, {
		"limit": limit,
		"year_min": 1350,
		"year_max": 1400,
		"sort": "importance",
		"loc": loc_en,
		"locale": "en",
	})
	var hl_vi: Dictionary = _QueryChronicle.world_headlines(session, {
		"limit": limit,
		"year_min": 1350,
		"year_max": 1400,
		"sort": "importance",
		"loc": loc_vi,
		"locale": "vi",
	})
	var items_en: Array = Array(hl_en.get("items", []))
	var items_vi: Array = Array(hl_vi.get("items", []))
	var vi_by_id: Dictionary = {}
	for raw_v in items_vi:
		if raw_v is Dictionary:
			var vd: Dictionary = raw_v as Dictionary
			var vid: String = str(vd.get("id", vd.get("event_id", "")))
			if vid != "":
				vi_by_id[vid] = vd

	var paired: Array = []
	var seen_cores: Dictionary = {}
	var dup_core_count: int = 0
	var en_vi_mismatch: int = 0
	var vi_in_en_leaks: int = 0
	var en_semi_ing_leaks: int = 0
	var en_double_through_leaks: int = 0
	var en_chained_dash_ing_leaks: int = 0
	var vi_slang_leaks: int = 0
	var vi_cac_nguoi_leaks: int = 0
	var vi_double_locative_leaks: int = 0
	var template_id_mismatches: int = 0
	var template_id_mismatch_samples: Array = []
	var coda_direction_mismatches: int = 0
	var coda_direction_samples: Array = []
	var opener_scene_mismatches: int = 0
	var opener_scene_samples: Array = []
	var en_micro_grammar_leaks: int = 0
	var en_micro_grammar_samples: Array = []
	var opener_counts: Dictionary = {}
	var top50_war_ended_count: int = 0
	var top50_war_decl_by_pair: Dictionary = {}
	var vi_en_item_re := RegEx.new()
	vi_en_item_re.compile(_VI_EN_ITEM_RE_PATTERN)
	var vi_en_item_leaks: int = 0
	var db: WorldDB = session.db
	var places_tbl: Dictionary = db.table_view("places") if db != null else {}
	var sects_tbl: Dictionary = db.table_view("sects") if db != null else {}
	var people_tbl: Dictionary = db.table_view("people") if db != null else {}

	for i in items_en.size():
		var ed: Dictionary = items_en[i] as Dictionary
		var eid: String = str(ed.get("id", ed.get("event_id", "")))
		var en_txt: String = str(ed.get("text", "")).strip_edges()
		var vd_pair: Dictionary = {}
		if eid != "" and vi_by_id.has(eid):
			vd_pair = vi_by_id[eid] as Dictionary
		elif i < items_vi.size() and items_vi[i] is Dictionary:
			vd_pair = items_vi[i] as Dictionary
		var vi_eid: String = str(vd_pair.get("id", vd_pair.get("event_id", "")))
		var vi_txt: String = str(vd_pair.get("text", "")).strip_edges()

		var d_v: Variant = ed.get("data", {})
		var d_dict: Dictionary = d_v as Dictionary if d_v is Dictionary else {}
		var p_v: Variant = d_dict.get("prose", {})
		var p_dict: Dictionary = p_v as Dictionary if p_v is Dictionary else {}
		var slots_v: Variant = p_dict.get("slots", {})
		var slots_dict: Dictionary = slots_v as Dictionary if slots_v is Dictionary else {}
		var comp_id: String = str(p_dict.get("comp_id", ""))

		# Gather structural proper nouns (places, sects, people) referenced by this event
		var ref_place_sect_names: Array[String] = []
		var all_proper_nouns: Array[String] = []
		var pl_ids: Array = Array(ed.get("places", []))
		var sl_pl: String = str(slots_dict.get("place_id", d_dict.get("place_id", d_dict.get("place", "")))).strip_edges()
		if sl_pl != "" and not pl_ids.has(sl_pl):
			pl_ids.append(sl_pl)
		for raw_pl in pl_ids:
			var plv: Variant = places_tbl.get(str(raw_pl), null)
			if plv is Dictionary:
				var pnm: String = str((plv as Dictionary).get("name", "")).strip_edges()
				if pnm.length() >= 3 and not ref_place_sect_names.has(pnm):
					ref_place_sect_names.append(pnm)
					var en_pnm: String = _ProseComposer.localize_dynamic_place_name(pnm, true)
					if not all_proper_nouns.has(en_pnm):
						all_proper_nouns.append(en_pnm)
		var sc_ids: Array = Array(ed.get("sects", []))
		var sl_sc: String = str(slots_dict.get("sect_id", d_dict.get("sect_id", ""))).strip_edges()
		if sl_sc != "" and not sc_ids.has(sl_sc):
			sc_ids.append(sl_sc)
		for raw_sc in sc_ids:
			var scv: Variant = sects_tbl.get(str(raw_sc), null)
			if scv is Dictionary:
				var snm: String = str((scv as Dictionary).get("name", "")).strip_edges()
				if snm.length() >= 3 and not ref_place_sect_names.has(snm):
					ref_place_sect_names.append(snm)
					all_proper_nouns.append(snm)
		for raw_pp in Array(ed.get("people", [])):
			var ppv: Variant = people_tbl.get(str(raw_pp), null)
			if ppv is Dictionary:
				var ppnm: String = str((ppv as Dictionary).get("name", "")).strip_edges()
				if ppnm.length() >= 2 and not all_proper_nouns.has(ppnm):
					all_proper_nouns.append(ppnm)
		# Do NOT strip `lineage` as an unchecked proper noun so raw VI lineage leaks ("Nhất Mạch" etc.) are caught (Cycle 7 C7-C).
		for sk in ["actor", "target", "sect", "place", "item", "relic"]:
			var sv_txt: String = str(slots_dict.get(sk, "")).strip_edges()
			if sk == "place" and sv_txt != "":
				sv_txt = _ProseComposer.localize_dynamic_place_name(sv_txt, true)
			if sv_txt.length() >= 2 and not all_proper_nouns.has(sv_txt):
				all_proper_nouns.append(sv_txt)

		var core_key: String = _normalize_headline_core(en_txt)
		if core_key != "":
			if seen_cores.has(core_key):
				dup_core_count += 1
			else:
				seen_cores[core_key] = eid

		var row_mismatch: bool = (
			eid != vi_eid
			or int(ed.get("year", -1)) != int(vd_pair.get("year", -2))
			or str(ed.get("type", "")) != str(vd_pair.get("type", ""))
			or en_txt.is_empty()
			or vi_txt.is_empty()
			or en_txt == vi_txt
		)
		if not row_mismatch:
			for ent_nm in ref_place_sect_names:
				var en_ent_nm: String = _ProseComposer.localize_dynamic_place_name(ent_nm, true)
				var in_en: bool = en_txt.contains(en_ent_nm) or (en_ent_nm == ent_nm and en_txt.contains(ent_nm))
				var in_vi: bool = vi_txt.contains(ent_nm)
				if in_en != in_vi:
					row_mismatch = true
					break
		var has_vi_in_en: bool = _has_vi_diacritic_leak_in_en(en_txt, all_proper_nouns)
		if has_vi_in_en:
			vi_in_en_leaks += 1
			row_mismatch = true
		if row_mismatch:
			en_vi_mismatch += 1
		if vi_en_item_re.search(vi_txt) != null:
			vi_en_item_leaks += 1
		if _has_en_semicolon_participle(en_txt):
			en_semi_ing_leaks += 1
		if _has_en_double_through(en_txt):
			en_double_through_leaks += 1
		if _has_en_chained_dash_participles(en_txt):
			en_chained_dash_ing_leaks += 1
		if _has_vi_slang_leak(vi_txt):
			vi_slang_leaks += 1
		if _has_vi_cac_nguoi(vi_txt):
			vi_cac_nguoi_leaks += 1
		if _has_vi_double_locative(vi_txt):
			vi_double_locative_leaks += 1
		var en_tids: Dictionary = _extract_template_ids_from_item(ed, ed, loc_en, "en", db)
		var vi_tids: Dictionary = _extract_template_ids_from_item(vd_pair, ed, loc_vi, "vi", db)
		if not _template_ids_match(en_tids, vi_tids):
			template_id_mismatches += 1
			if template_id_mismatch_samples.size() < 10:
				template_id_mismatch_samples.append({"eid": eid, "en_ids": en_tids, "vi_ids": vi_tids})
		var cd_err: String = _audit_coda_direction(ed, comp_id, en_txt, vi_txt, en_tids)
		if cd_err != "":
			coda_direction_mismatches += 1
			if coda_direction_samples.size() < 10:
				coda_direction_samples.append({"eid": eid, "reason": cd_err, "en": en_txt.left(140)})
		var os_err: String = _audit_opener_scene(en_txt, vi_txt)
		if os_err != "":
			opener_scene_mismatches += 1
			if opener_scene_samples.size() < 10:
				opener_scene_samples.append({"eid": eid, "reason": os_err, "en": en_txt.left(140)})
		var mg_hits: Array[String] = _audit_en_micro_grammar(en_txt)
		if not mg_hits.is_empty():
			en_micro_grammar_leaks += mg_hits.size()
			if en_micro_grammar_samples.size() < 10:
				en_micro_grammar_samples.append({"eid": eid, "hits": mg_hits, "en": en_txt.left(140)})
		var op_cl: String = _extract_opener_clause(en_txt)
		if not op_cl.is_empty():
			opener_counts[op_cl] = int(opener_counts.get(op_cl, 0)) + 1

		var et_low: String = str(ed.get("type", "")).strip_edges().to_lower()
		if et_low in ["war_ended", "war_end", "peace_treaty", "sect_war_ended", "sect_war_won", "sect_war_failed", "sect_truce", "sect_treaty_signed"] or comp_id in ["war_ended", "peace_treaty", "sect_war_ended", "sect_war_won", "sect_war_failed", "sect_truce", "sect_treaty_signed"]:
			top50_war_ended_count += 1
		if et_low in ["sect_war", "war_declared"] or comp_id in ["sect_war", "war_declared"]:
			var w_sects: Array = Array(ed.get("sects", []))
			var w_a: String = str(slots_dict.get("sect_id", d_dict.get("sect_id", d_dict.get("a_id", w_sects[0] if w_sects.size() >= 1 else "")))).strip_edges()
			var w_b: String = str(slots_dict.get("other_sect_id", d_dict.get("other_sect_id", d_dict.get("b_id", w_sects[1] if w_sects.size() >= 2 else "")))).strip_edges()
			if w_a != "" and w_b != "" and w_a != w_b:
				var wpk: String = _pair_key(w_a, w_b)
				top50_war_decl_by_pair[wpk] = int(top50_war_decl_by_pair.get(wpk, 0)) + 1

		paired.append({
			"eid": eid,
			"year": int(ed.get("year", 0)),
			"season": int(ed.get("season", 0)),
			"type": str(ed.get("type", "")),
			"comp_id": comp_id,
			"shift_kind": str(slots_dict.get("kind", d_dict.get("shift_kind", d_dict.get("kind", "")))).strip_edges().to_lower(),
			"sect_id": str(slots_dict.get("sect_id", d_dict.get("sect_id", Array(ed.get("sects", []))[0] if not Array(ed.get("sects", [])).is_empty() else ""))).strip_edges(),
			"importance_tier": int(ed.get("importance_tier", 1)),
			"en": en_txt,
			"vi": vi_txt,
		})

	var n_total: int = paired.size()
	var macro_n: int = int(hl_en.get("macro_count", 0))
	var routine_n: int = int(hl_en.get("routine_count", 0))
	var routine_pct: float = snappedf(100.0 * float(routine_n) / float(maxi(1, n_total)), 0.1)
	var max_opener_rep: int = 0
	var top_rep_opener: String = ""
	for op_k in opener_counts:
		var ocnt: int = int(opener_counts[op_k])
		if ocnt > max_opener_rep or (ocnt == max_opener_rep and str(op_k) < top_rep_opener):
			max_opener_rep = ocnt
			top_rep_opener = str(op_k)
	var top50_max_war_decl_per_pair: int = 0
	var top50_repeated_war_decl_pairs: Array[String] = []
	for wpk2 in top50_war_decl_by_pair:
		var wc2: int = int(top50_war_decl_by_pair[wpk2])
		top50_max_war_decl_per_pair = maxi(top50_max_war_decl_per_pair, wc2)
		if wc2 > 1:
			top50_repeated_war_decl_pairs.append("%s:%d" % [str(wpk2), wc2])
	top50_repeated_war_decl_pairs.sort()
	var hl_en_texts: Array = []
	for p_item in paired:
		hl_en_texts.append(str((p_item as Dictionary).get("en", "")))
	var clause_audit: Dictionary = _audit_clause_repetition(hl_en_texts)
	var dup_paired_audit: Dictionary = _audit_duplicate_paired_top50(items_en)
	return {
		"total": n_total,
		"tier_counts": (hl_en.get("tier_counts", {}) as Dictionary).duplicate(true),
		"headlines_macro_count": macro_n,
		"pass_macro_floor": macro_n >= 8,
		"top50_war_ended_count": top50_war_ended_count,
		"top50_max_war_decl_per_pair": top50_max_war_decl_per_pair,
		"top50_repeated_war_decl_pairs": top50_repeated_war_decl_pairs,
		"pass_war_decl_repeat_le_1": top50_max_war_decl_per_pair <= 1,
		"headlines_routine_count": routine_n,
		"headlines_routine_pct": routine_pct,
		"headlines_duplicate_core_count": dup_core_count,
		"headlines_duplicate_paired_count": int(dup_paired_audit["count"]),
		"headlines_duplicate_paired_samples": dup_paired_audit["samples"],
		"headlines_en_vi_scene_mismatch": en_vi_mismatch,
		"headlines_en_vi_template_id_mismatch": template_id_mismatches,
		"template_id_mismatch_samples": template_id_mismatch_samples,
		"coda_direction_mismatch": coda_direction_mismatches,
		"coda_direction_samples": coda_direction_samples,
		"opener_scene_mismatch": opener_scene_mismatches,
		"opener_scene_samples": opener_scene_samples,
		"en_micro_grammar_leaks": en_micro_grammar_leaks,
		"en_micro_grammar_samples": en_micro_grammar_samples,
		"max_opener_repeat_in_top50": max_opener_rep,
		"top_repeated_opener": top_rep_opener,
		"headlines_vi_in_en_leaks": vi_in_en_leaks,
		"headlines_vi_en_item_leaks": vi_en_item_leaks,
		"headlines_en_semicolon_participle_leaks": en_semi_ing_leaks,
		"headlines_en_double_through_leaks": en_double_through_leaks,
		"headlines_en_chained_dash_ing_leaks": en_chained_dash_ing_leaks,
		"headlines_vi_slang_leaks": vi_slang_leaks,
		"headlines_vi_cac_nguoi_leaks": vi_cac_nguoi_leaks,
		"headlines_vi_double_locative_leaks": vi_double_locative_leaks,
		"max_coda_repeat_in_top50": int(clause_audit["max_coda_repeat"]),
		"max_clause_repeat_in_top50": int(clause_audit["max_clause_repeat"]),
		"top_repeated_clause": str(clause_audit["top_repeated_clause"]),
		"top_repeated_clause_count": int(clause_audit["top_repeated_clause_count"]),
		"top_repeated_any_clause": str(clause_audit["top_repeated_any_clause"]),
		"top_repeated_clauses": clause_audit["top_clauses"],
		"en_texts_for_cross_audit": hl_en_texts,
		"items": paired,
	}


static func _is_person_id_ref(s: String) -> bool:
	return s.length() >= 2 and s[0] == "p" and (s[1] == "_" or s.substr(1).is_valid_int())


static func _extract_other_partner_ids_from_event(ev: Dictionary, pid: String) -> Array[String]:
	var out: Array[String] = []
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array:
		for raw_p in ppl_v as Array:
			var ps: String = str(raw_p).strip_edges()
			if ps != "" and ps != pid and _is_person_id_ref(ps) and not out.has(ps):
				out.append(ps)
	var d_v: Variant = ev.get("data", null)
	if d_v is Dictionary:
		var d: Dictionary = d_v as Dictionary
		for k in _REL_PARTNER_KEYS:
			if d.has(k):
				var v: String = str(d[k]).strip_edges()
				if v != "" and v != pid and _is_person_id_ref(v) and not out.has(v):
					out.append(v)
		var prose_v: Variant = d.get("prose", null)
		if prose_v is Dictionary:
			var sl_v: Variant = (prose_v as Dictionary).get("slots", null)
			if sl_v is Dictionary:
				var sl: Dictionary = sl_v as Dictionary
				for k in _REL_PARTNER_KEYS:
					if sl.has(k):
						var v: String = str(sl[k]).strip_edges()
						if v != "" and v != pid and _is_person_id_ref(v) and not out.has(v):
							out.append(v)
		var tp_v: Variant = d.get("text_params", null)
		if tp_v is Dictionary:
			var tp: Dictionary = tp_v as Dictionary
			for k in _REL_PARTNER_KEYS:
				if tp.has(k):
					var v: String = str(tp[k]).strip_edges()
					if v != "" and v != pid and _is_person_id_ref(v) and not out.has(v):
						out.append(v)
	return out


## Pure read-only biography relationship integrity audit (Cycle 5 C5-C, Cycle 6 C6-C):
## Detects (1) sworn-bond + spouse overlap, (2) duplicate marriages to the exact same spouse,
## (3) spouse + master/disciple overlap, (4) sworn-bond + master/disciple overlap,
## (5) overlapping concurrent marriages while a prior spouse is still alive, and
## (6) unexplained 2nd+ remarriages lacking a preceding widowed / spouse-death beat.
static func _audit_biography_relationship_integrity(
	db: WorldDB, bio_en: Dictionary, pid: String
) -> Dictionary:
	var sworn_partners: Dictionary = {}
	var spouse_partners: Dictionary = {}
	var marriage_counts: Dictionary = {}
	var disciple_partners: Dictionary = {}
	var seen_eids: Dictionary = {}

	var people_tbl: Dictionary = db.table_view("people") if db != null else {}
	var sorted_evs: Array = []
	var needs_sort: bool = false
	var prev_y: int = -2147483648
	var prev_s: int = -2147483648
	var prev_id: String = ""
	var has_prev_ev: bool = false
	for raw_ev in Array(bio_en.get("events", [])):
		if raw_ev is Dictionary:
			var ev_ord: Dictionary = raw_ev as Dictionary
			var cy: int = int(ev_ord.get("year", 0))
			var cs: int = int(ev_ord.get("season", 0))
			var id_ord_v: Variant = ev_ord.get("id", "")
			var cid_ord: String = id_ord_v as String if id_ord_v is String else str(id_ord_v)
			if has_prev_ev and not needs_sort:
				if cy < prev_y or (cy == prev_y and (cs < prev_s or (cs == prev_s and cid_ord < prev_id))):
					needs_sort = true
			prev_y = cy
			prev_s = cs
			prev_id = cid_ord
			has_prev_ev = true
			sorted_evs.append(ev_ord)
	if needs_sort:
		sorted_evs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("year", 0))
			var yb: int = int(b.get("year", 0))
			if ya != yb:
				return ya < yb
			var sa: int = int(a.get("season", 0))
			var sb: int = int(b.get("season", 0))
			if sa != sb:
				return sa < sb
			return str(a.get("id", "")) < str(b.get("id", ""))
		)

	var active_spouses: Dictionary = {} # partner_id -> marriage_year
	var active_sworn: Dictionary = {} # partner_id -> true
	var sworn_fallout_partners: Dictionary = {} # partner_id -> true
	var sworn_kill_no_fallout: int = 0
	var active_su_do: Dictionary = {} # partner_id -> true
	var su_do_fallout_partners: Dictionary = {} # partner_id -> true
	var md_kill_no_fallout: int = 0
	var last_spouse_id: String = ""
	var total_marriages_seen: int = 0
	var widowed_since_last_marriage: bool = false
	var overlapping_marriages: int = 0
	var unexplained_remarriages: int = 0
	var samples: Array = []

	for raw_ev in sorted_evs:
		var ev: Dictionary = raw_ev as Dictionary
		var eid_v: Variant = ev.get("id", ev.get("event_id", ""))
		var eid: String = (eid_v as String if eid_v is String else str(eid_v)).strip_edges()
		if eid != "":
			if seen_eids.has(eid):
				continue
			seen_eids[eid] = true
		var ev_year: int = int(ev.get("year", 0))
		var etype_v: Variant = ev.get("type", "")
		var etype: String = etype_v as String if etype_v is String else str(etype_v)
		if not etype.is_empty():
			etype = etype.strip_edges().to_lower()
		var d_v: Variant = ev.get("data", null)
		var has_d: bool = d_v is Dictionary and not (d_v as Dictionary).is_empty()
		var d: Dictionary = d_v as Dictionary if has_d else {}
		var cid: String = ""
		var tk: String = ""
		var oc: String = ""
		var mk: String = ""
		var rsn: String = ""
		if has_d:
			var prose_v: Variant = d.get("prose", null)
			var has_prose: bool = prose_v is Dictionary and not (prose_v as Dictionary).is_empty()
			var prose: Dictionary = prose_v as Dictionary if has_prose else {}
			var sl_v: Variant = prose.get("slots", null) if has_prose else null
			var has_sl: bool = sl_v is Dictionary and not (sl_v as Dictionary).is_empty()
			var sl: Dictionary = sl_v as Dictionary if has_sl else {}
			if has_prose:
				var cid_v: Variant = prose.get("comp_id", "")
				var cid_s: String = cid_v as String if cid_v is String else str(cid_v)
				if not cid_s.is_empty():
					cid = cid_s.strip_edges().to_lower()
			var tk_v: Variant = sl.get("tie_kind", d.get("tie_kind", "")) if has_sl else d.get("tie_kind", "")
			var tk_s: String = tk_v as String if tk_v is String else str(tk_v)
			if not tk_s.is_empty():
				tk = tk_s.strip_edges().to_lower()
			var oc_v: Variant = sl.get("outcome", d.get("outcome", sl.get("kind", d.get("kind", "")))) if has_sl else d.get("outcome", d.get("kind", ""))
			var oc_s: String = oc_v as String if oc_v is String else str(oc_v)
			if not oc_s.is_empty():
				oc = oc_s.strip_edges().to_lower()
			var mk_v: Variant = sl.get("mem_kind", d.get("mem_kind", d.get("ledger_kind", ""))) if has_sl else d.get("mem_kind", d.get("ledger_kind", ""))
			var mk_s: String = mk_v as String if mk_v is String else str(mk_v)
			if not mk_s.is_empty():
				mk = mk_s.strip_edges().to_lower()
			var rsn_v: Variant = d.get("reason", sl.get("reason", "")) if has_sl else d.get("reason", "")
			var rsn_s: String = rsn_v as String if rsn_v is String else str(rsn_v)
			if not rsn_s.is_empty():
				rsn = rsn_s.strip_edges().to_lower()

		var is_bond_cid: bool = _REL_BOND_COMP_IDS.has(cid)
		var is_tie_formed: bool = etype == "tie_formed"
		var is_sworn: bool = (
			etype == "sworn_bond"
			or (is_tie_formed and _REL_SWORN_KINDS.has(tk))
			or (is_bond_cid and (_REL_SWORN_KINDS.has(oc) or _REL_SWORN_KINDS.has(tk)))
		)
		var is_marriage: bool = (
			_REL_MARRIAGE_TYPES.has(etype)
			or (is_tie_formed and _REL_MARRIAGE_KINDS.has(tk))
			or (is_bond_cid and (_REL_MARRIAGE_KINDS.has(oc) or _REL_MARRIAGE_KINDS.has(tk)))
		)
		var is_disciple: bool = (
			_REL_DISCIPLE_TYPES.has(etype)
			or (_REL_MS_OUTCOME_TYPES.has(etype) and oc == "took_protege")
			or (is_tie_formed and _REL_DISCIPLE_KINDS.has(tk))
			or (is_bond_cid and (_REL_DISCIPLE_KINDS.has(oc) or _REL_DISCIPLE_KINDS.has(tk)))
			or (_REL_MS_OUTCOME_COMPS.has(cid) and oc == "took_protege")
		)
		var is_fallout_cand: bool = (
			etype in ["betrayal", "coloc_betrayal", "sworn_fallout", "oath_broken", "feud_started", "enmity"]
			or (etype == "tie_end" and rsn in ["betrayed", "dissolved", "fallout", "enmity", "feud", "severed", "oath_broken", "renounced", "diverged"])
			or mk in ["betrayal", "coloc_betrayal", "sworn_fallout"]
			or cid in ["coloc_betrayal", "betrayal"]
			or tk in ["enmity", "feud"]
			or oc in ["betrayal", "fell_out", "oath_broken"]
		)
		var is_lethal_kill: bool = (
			etype in ["tick_duel_kill", "duel_kill", "arc_kill"]
			or (etype in ["coloc_duel", "tick_duel", "arc_duel", "forced_duel", "arc_climax"] and (bool(d.get("lethal", false)) or oc == "lethal"))
			or (cid in ["coloc_duel", "tick_duel"] and (bool(d.get("lethal", false)) or oc == "lethal"))
		)
		var has_active_spouses: bool = not active_spouses.is_empty()
		var has_active_sworn: bool = not active_sworn.is_empty()
		var has_active_su_do: bool = not active_su_do.is_empty()
		if not (is_sworn or is_marriage or is_disciple or is_fallout_cand or is_lethal_kill) and not has_active_spouses and not has_active_sworn and not has_active_su_do:
			continue

		var ev_txt_low: String = ""
		var is_widow_base: bool = false
		var is_death_cand: bool = false
		if has_active_spouses:
			is_widow_base = (
				_REL_WIDOW_TYPES.has(etype)
				or _REL_WIDOW_TYPES.has(mk)
				or (etype == "tie_end" and _REL_TIE_END_REASONS.has(rsn))
			)
			if not is_widow_base:
				ev_txt_low = str(ev.get("text", "")).to_lower()
				if not ev_txt_low.is_empty():
					is_widow_base = (
						ev_txt_low.contains("widow")
						or ev_txt_low.contains("divorc")
						or ev_txt_low.contains("late spouse")
						or ev_txt_low.contains("dao companion passed")
						or ev_txt_low.contains("spouse passed")
						or ev_txt_low.contains("mourned")
					)
			is_death_cand = _REL_DEATH_TYPES.has(etype)

		var is_text_fallout: bool = false
		if (has_active_sworn or has_active_su_do) and not is_fallout_cand:
			if ev_txt_low.is_empty():
				ev_txt_low = str(ev.get("text", "")).to_lower()
			if not ev_txt_low.is_empty():
				is_text_fallout = (
					ev_txt_low.contains("betray")
					or ev_txt_low.contains("falling out")
					or ev_txt_low.contains("fell out")
					or ev_txt_low.contains("severed their oath")
					or ev_txt_low.contains("broke their oath")
					or ev_txt_low.contains("renounced")
				)

		if not (is_sworn or is_marriage or is_disciple or is_fallout_cand or is_text_fallout or is_lethal_kill) and not is_widow_base and not is_death_cand:
			continue

		var others: Array[String] = _extract_other_partner_ids_from_event(ev, pid)
		if (is_fallout_cand or is_text_fallout) and not others.is_empty():
			for oid_f in others:
				active_sworn.erase(oid_f)
				sworn_fallout_partners[oid_f] = true
				active_su_do.erase(oid_f)
				su_do_fallout_partners[oid_f] = true
		if is_lethal_kill and not (is_fallout_cand or is_text_fallout):
			for oid_k in others:
				var sworn_active_now: bool = active_sworn.has(oid_k)
				var md_active_now: bool = active_su_do.has(oid_k)
				if (not sworn_active_now and not sworn_fallout_partners.has(oid_k)) or (not md_active_now and not su_do_fallout_partners.has(oid_k)):
					if db != null:
						var dt_k: Dictionary = db.tie_between(pid, oid_k)
						if not dt_k.is_empty():
							var pin_k: Dictionary = dt_k.get("pin", {}) as Dictionary if dt_k.get("pin") is Dictionary else {}
							var feud_k: Variant = dt_k.get("feud", null)
							var has_feud_k: bool = (feud_k is Dictionary and not (feud_k as Dictionary).is_empty())
							if not has_feud_k:
								if not sworn_active_now and not sworn_fallout_partners.has(oid_k) and bool(pin_k.get("ket_nghia", false)):
									sworn_active_now = true
								if not md_active_now and not su_do_fallout_partners.has(oid_k) and str(pin_k.get("su_do", "")).strip_edges() != "":
									md_active_now = true
				if sworn_active_now and not sworn_fallout_partners.has(oid_k):
					sworn_kill_no_fallout += 1
					samples.append({
						"pid": pid,
						"partner_id": oid_k,
						"year": ev_year,
						"eid": eid,
						"kind": "sworn_sibling_kill_without_fallout",
					})
				if md_active_now and not su_do_fallout_partners.has(oid_k):
					md_kill_no_fallout += 1
					samples.append({
						"pid": pid,
						"partner_id": oid_k,
						"year": ev_year,
						"eid": eid,
						"kind": "master_disciple_kill_without_fallout",
					})
		var is_widow_or_loss: bool = has_active_spouses and (is_widow_base or (is_death_cand and not others.is_empty()))

		# Detect widowed / divorced / spouse-death / bereavement beats before checking new marriages.
		if is_widow_or_loss:
			var cleared_any: bool = false
			for oid_l in others:
				if active_spouses.has(oid_l):
					active_spouses.erase(oid_l)
					widowed_since_last_marriage = true
					cleared_any = true
			if not cleared_any:
				if ev_txt_low.is_empty():
					ev_txt_low = str(ev.get("text", "")).to_lower()
				if (
					_REL_WIDOW_TYPES.has(etype)
					or _REL_WIDOW_TYPES.has(mk)
					or ev_txt_low.contains("widow")
					or ev_txt_low.contains("divorc")
					or ev_txt_low.contains("mourned")
				):
					widowed_since_last_marriage = true
					# Clear any active spouse whose DB record is deceased (or all active spouses when db is null).
					var to_erase: Array = []
					for sp_k in active_spouses:
						if db == null:
							to_erase.append(sp_k)
						else:
							var srec_v: Variant = people_tbl.get(str(sp_k), null)
							if not (srec_v is Dictionary) or not bool((srec_v as Dictionary).get("alive", true)):
								to_erase.append(sp_k)
					for ek in to_erase:
						active_spouses.erase(ek)

		if not (is_sworn or is_marriage or is_disciple):
			continue
		for other_id in others:
			if is_sworn:
				sworn_partners[other_id] = true
				active_sworn[other_id] = true
				sworn_fallout_partners.erase(other_id)
			if is_marriage:
				spouse_partners[other_id] = true
				marriage_counts[other_id] = int(marriage_counts.get(other_id, 0)) + 1
				if other_id != last_spouse_id:
					# Check if any previously married spouse is still alive at `ev_year` -> overlapping marriage!
					var still_alive_prior: Array = []
					var expired_prior: Array = []
					for prev_sp in active_spouses:
						var psp_s: String = str(prev_sp)
						if psp_s == other_id:
							continue
						var prior_alive: bool = true
						if db != null:
							var sp_rec_v: Variant = people_tbl.get(psp_s, null)
							if sp_rec_v is Dictionary:
								var sp_rec: Dictionary = sp_rec_v as Dictionary
								var sp_alive_now: bool = bool(sp_rec.get("alive", true))
								var sp_dy: int = int(sp_rec.get("death_year", sp_rec.get("died_year", -1)))
								if not sp_alive_now and (sp_dy < 0 or sp_dy <= ev_year):
									prior_alive = false
						if prior_alive:
							still_alive_prior.append(psp_s)
						else:
							expired_prior.append(psp_s)
					for exp_sp in expired_prior:
						active_spouses.erase(exp_sp)
					if not still_alive_prior.is_empty():
						overlapping_marriages += 1
						samples.append({
							"pid": pid,
							"partner_id": other_id,
							"prior_spouse_id": str(still_alive_prior[0]),
							"year": ev_year,
							"kind": "overlapping_marriage",
						})
					if total_marriages_seen >= 1 and not widowed_since_last_marriage:
						unexplained_remarriages += 1
						samples.append({
							"pid": pid,
							"partner_id": other_id,
							"year": ev_year,
							"kind": "unexplained_remarriage",
						})
					active_spouses[other_id] = ev_year
					last_spouse_id = other_id
					total_marriages_seen += 1
					widowed_since_last_marriage = false
			if is_disciple:
				disciple_partners[other_id] = true
				active_su_do[other_id] = true
				su_do_fallout_partners.erase(other_id)

	# Also inspect live biography ties and live WorldDB ties for active pin overlaps.
	var live_living_spouses: Dictionary = {}
	for raw_t in Array(bio_en.get("ties", [])):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var other_t: String = str(t.get("partner_id", "")).strip_edges()
		if other_t == "" or other_t == pid:
			continue
		for rk in Array(t.get("kinds", [])):
			var ks: String = str(rk).strip_edges().to_lower()
			if ks in ["ket_nghia", "sworn"]:
				sworn_partners[other_t] = true
			elif ks in ["dao_lu", "spouse"]:
				spouse_partners[other_t] = true
				if bool(t.get("partner_alive", false)):
					live_living_spouses[other_t] = true
			elif ks in ["su_do", "master", "disciple", "master_disciple"]:
				disciple_partners[other_t] = true
	if db != null:
		for raw_db_t in db.ties_of_any(pid):
			if not (raw_db_t is Dictionary):
				continue
			var dt: Dictionary = raw_db_t as Dictionary
			var ta: String = str(dt.get("a", ""))
			var tb: String = str(dt.get("b", ""))
			var other_d: String = tb if ta == pid else (ta if tb == pid else "")
			if other_d == "":
				continue
			var pin_d: Dictionary = dt.get("pin", {}) as Dictionary if dt.get("pin") is Dictionary else {}
			if bool(pin_d.get("ket_nghia", false)):
				sworn_partners[other_d] = true
			if bool(pin_d.get("dao_lu", false)):
				spouse_partners[other_d] = true
				var orec_s_v: Variant = people_tbl.get(other_d, null)
				if orec_s_v is Dictionary and bool((orec_s_v as Dictionary).get("alive", false)):
					live_living_spouses[other_d] = true
			if str(pin_d.get("su_do", "")).strip_edges() != "":
				disciple_partners[other_d] = true

	if live_living_spouses.size() > 1 and overlapping_marriages == 0:
		overlapping_marriages += live_living_spouses.size() - 1
		samples.append({"pid": pid, "live_spouses": live_living_spouses.keys(), "kind": "overlapping_live_spouses"})

	var sworn_and_spouse: int = 0
	var dup_marriages: int = 0
	var spouse_as_disciple: int = 0
	var sworn_and_disciple: int = 0
	for other_id in spouse_partners:
		if sworn_partners.has(other_id):
			sworn_and_spouse += 1
			samples.append({"pid": pid, "partner_id": str(other_id), "kind": "sworn_and_spouse"})
		if disciple_partners.has(other_id):
			spouse_as_disciple += 1
			samples.append({"pid": pid, "partner_id": str(other_id), "kind": "spouse_as_disciple"})
	for other_sw in sworn_partners:
		if disciple_partners.has(other_sw):
			sworn_and_disciple += 1
			samples.append({"pid": pid, "partner_id": str(other_sw), "kind": "sworn_and_disciple"})
	for other_m in marriage_counts:
		var mc: int = int(marriage_counts[other_m])
		if mc > 1:
			dup_marriages += 1
			samples.append({"pid": pid, "partner_id": str(other_m), "kind": "duplicate_same_spouse_marriage", "count": mc})
	return {
		"sworn_and_spouse_violations": sworn_and_spouse,
		"duplicate_same_spouse_marriages": dup_marriages,
		"spouse_as_disciple_violations": spouse_as_disciple,
		"sworn_and_disciple_violations": sworn_and_disciple,
		"overlapping_marriage_violations": overlapping_marriages,
		"unexplained_remarriage_violations": unexplained_remarriages,
		"sworn_sibling_kill_without_fallout": sworn_kill_no_fallout,
		"master_disciple_kill_without_fallout": md_kill_no_fallout,
		"samples": samples,
	}


static func _audit_top50_semantic_issues(db: WorldDB, headline_items: Array) -> Dictionary:
	var t6_shattered: int = 0
	var double_ruin: int = 0
	var samples: Array = []
	var sects_tbl: Dictionary = db.table_view("sects") if db != null else {}
	var shattered_in_feed: Dictionary = {}
	if _re_double_ruin_en == null:
		_re_double_ruin_en = RegEx.new()
		_re_double_ruin_en.compile("(?i)\\bruined\\b[^.;!?]*\\bmonument of ruin\\b|\\bmonument of ruin\\b[^.;!?]*\\bruined\\b|\\bruined\\s+ruined\\b|\\bruin(?:s|ed)?\\s+(?:of|at)\\s+ruined\\b")
	if _re_double_ruin_vi == null:
		_re_double_ruin_vi = RegEx.new()
		_re_double_ruin_vi.compile("(?i)phế\\s+tích[^.;!?]*phế\\s+tích|di\\s+tích\\s+hoang\\s+tàn[^.;!?]*phế\\s+tích")

	# Sort chronologically by (year, season) so earlier sect_shattered events register before later top6_exit checks.
	var ordered: Array = headline_items.duplicate()
	ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a as Dictionary if a is Dictionary else {}
		var db_d: Dictionary = b as Dictionary if b is Dictionary else {}
		var ya: int = int(da.get("year", 0))
		var yb: int = int(db_d.get("year", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(da.get("season", 0))
		var sb: int = int(db_d.get("season", 0))
		return sa < sb
	)

	for raw_it in ordered:
		if not (raw_it is Dictionary):
			continue
		var ev: Dictionary = raw_it as Dictionary
		var eid: String = str(ev.get("eid", ev.get("id", ev.get("event_id", ""))))
		var yr: int = int(ev.get("year", 0))
		var sn: int = int(ev.get("season", 0))
		var abs_s: int = yr * 4 + sn
		var et: String = str(ev.get("type", "")).strip_edges().to_lower()
		var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
		var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
		var cid: String = str(ev.get("comp_id", pr.get("comp_id", ""))).strip_edges().to_lower()
		var sk: String = str(ev.get("shift_kind", sl.get("kind", d.get("shift_kind", d.get("kind", ""))))).strip_edges().to_lower()
		var sects_arr: Array = Array(ev.get("sects", [])) if ev.get("sects") is Array else []
		var sid: String = str(ev.get("sect_id", sl.get("sect_id", d.get("sect_id", d.get("source_sect_id", sects_arr[0] if not sects_arr.is_empty() else ""))))).strip_edges()

		if et == "sect_shattered" or cid == "sect_shattered" or ((et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_shattered", "sect_fall", "sect_dissolution"]):
			if sid != "":
				shattered_in_feed[sid] = abs_s

		if (et == "great_power_shift" or cid == "great_power_shift") and sk in ["top6_exit", "exited_top6"] and sid != "":
			var already_shat: bool = shattered_in_feed.has(sid) and int(shattered_in_feed[sid]) <= abs_s
			if not already_shat and sects_tbl.has(sid) and sects_tbl[sid] is Dictionary:
				var srec: Dictionary = sects_tbl[sid] as Dictionary
				var sst: String = str(srec.get("status", srec.get("state", "active"))).strip_edges().to_lower()
				if sst in ["fallen", "shattered"]:
					var fell_abs: int = int(srec.get("fell_abs_season", -1))
					var fell_yr: int = int(srec.get("fell_year", -1))
					if (fell_abs >= 0 and fell_abs <= abs_s) or (fell_abs < 0 and fell_yr >= 0 and fell_yr <= yr) or (fell_abs < 0 and fell_yr < 0):
						already_shat = true
			if already_shat:
				t6_shattered += 1
				if samples.size() < 12:
					samples.append({"kind": "top6_exit_on_shattered_sect", "eid": eid, "sect_id": sid, "year": yr})

		var en_t: String = str(ev.get("en", ev.get("text", ""))).strip_edges()
		var vi_t: String = str(ev.get("vi", "")).strip_edges()
		if (not en_t.is_empty() and _re_double_ruin_en.search(en_t) != null) or (not vi_t.is_empty() and _re_double_ruin_vi.search(vi_t) != null):
			double_ruin += 1
			if samples.size() < 12:
				samples.append({"kind": "double_ruin_wording", "eid": eid, "detail": en_t.left(140) if not en_t.is_empty() else vi_t.left(140)})

	return {
		"top6_exit_on_shattered_sect": t6_shattered,
		"double_ruin_wording": double_ruin,
		"samples": samples,
	}


static func _current_git_branch() -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "--abbrev-ref", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	return "unknown"


static func _ac_og_30_target_band(watch_count: int, preset: String) -> Array[int]:
	var p: String = preset.strip_edges().to_lower()
	if watch_count == 0:
		if p == "turbulent_jianghu" or p == "cataclysmic_chaos":
			return [2, 10]
		return [2, 8]
	if watch_count == 4:
		return [7, 14]
	return [12, 28]


static func _current_git_short_commit(head_fallback: String = "") -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "--short", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	var fb: String = head_fallback.strip_edges()
	if fb.is_empty():
		fb = OS.get_environment("TTD_VERIFIED_GIT_HEAD").strip_edges()
	if fb != "" and fb != "unknown":
		return fb.left(9)
	return "working-tree"


static func _current_git_head_commit(fallback: String = "") -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	var fb: String = fallback.strip_edges()
	if fb.is_empty():
		fb = OS.get_environment("TTD_VERIFIED_GIT_HEAD").strip_edges()
	return fb if not fb.is_empty() else "unknown"


static func _current_git_write_tree(fallback: String = "") -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["write-tree"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	var fb: String = fallback.strip_edges()
	if fb.is_empty():
		fb = OS.get_environment("TTD_VERIFIED_GIT_TREE").strip_edges()
	return fb if not fb.is_empty() else "unknown"


static func _index_archived_events_by_pid(obs_d: Dictionary) -> Dictionary:
	var by_pid: Dictionary = {}
	var arch_v: Variant = obs_d.get("archived_events", null)
	if arch_v == null:
		return by_pid
	var flat_evs: Array = []
	if arch_v is Array:
		flat_evs = arch_v as Array
	elif arch_v is Dictionary:
		var arch_d: Dictionary = arch_v as Dictionary
		for raw_k in arch_d:
			var entry_v: Variant = arch_d[raw_k]
			if entry_v is Dictionary:
				var ed: Dictionary = entry_v as Dictionary
				if ed.has("type") or ed.has("people") or ed.has("year"):
					flat_evs.append(ed)
				else:
					for sub_v in ed.values():
						if sub_v is Dictionary:
							flat_evs.append(sub_v)
			elif entry_v is Array:
				for sub_a in entry_v as Array:
					if sub_a is Dictionary:
						flat_evs.append(sub_a)
	for raw_ev in flat_evs:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var seen_pids: Dictionary = {}
		var ppl_v: Variant = ev.get("people", null)
		if ppl_v is Array:
			for raw_p in ppl_v as Array:
				var ps: String = raw_p as String if raw_p is String else str(raw_p)
				if ps != "" and not seen_pids.has(ps):
					seen_pids[ps] = true
					if not by_pid.has(ps):
						by_pid[ps] = [ev]
					else:
						(by_pid[ps] as Array).append(ev)
		var data_v: Variant = ev.get("data", null)
		if data_v is Dictionary:
			var d: Dictionary = data_v as Dictionary
			for k in _ARCH_EVENT_PERSON_KEYS:
				var kv: Variant = d.get(k, null)
				if kv != null:
					var ks: String = kv as String if kv is String else str(kv)
					if ks != "" and not seen_pids.has(ks):
						seen_pids[ks] = true
						if not by_pid.has(ks):
							by_pid[ks] = [ev]
						else:
							(by_pid[ks] as Array).append(ev)
	return by_pid


static func _ap_ev_realm_index(ev: Dictionary, data_d: Dictionary, people_tbl: Dictionary) -> int:
	var r1: Variant = data_d.get("realm_index", null)
	if typeof(r1) in [TYPE_INT, TYPE_FLOAT]:
		return int(r1)
	var refs_v: Variant = data_d.get("refs", null)
	if refs_v is Dictionary:
		var r2: Variant = (refs_v as Dictionary).get("realm_index", null)
		if typeof(r2) in [TYPE_INT, TYPE_FLOAT]:
			return int(r2)
	var tp_v: Variant = data_d.get("text_params", null)
	if tp_v is Dictionary:
		var r3: Variant = (tp_v as Dictionary).get("realm_index", null)
		if typeof(r3) in [TYPE_INT, TYPE_FLOAT]:
			return int(r3)
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array and not (ppl_v as Array).is_empty():
		var p0_v: Variant = (ppl_v as Array)[0]
		var p0: String = p0_v as String if p0_v is String else str(p0_v)
		if p0 != "":
			var pv: Variant = people_tbl.get(p0, null)
			if pv is Dictionary and (pv as Dictionary).has("realm_index"):
				return int((pv as Dictionary).get("realm_index", -1))
	return -1


static func _ap_ev_watch_mask(
	ev: Dictionary, data_d: Dictionary, wset_4: Dictionary, wset_16: Dictionary
) -> int:
	var mask: int = 0
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array:
		for raw_p in ppl_v as Array:
			var ps: String = raw_p as String if raw_p is String else str(raw_p)
			if ps != "":
				if (mask & 1) == 0 and wset_4.has(ps):
					mask |= 1
				if (mask & 2) == 0 and wset_16.has(ps):
					mask |= 2
				if mask == 3:
					return 3
	if data_d.is_empty():
		return mask
	var refs_v: Variant = data_d.get("refs", null)
	if refs_v is Dictionary:
		var refs_d: Dictionary = refs_v as Dictionary
		var ra_v: Variant = refs_d.get("a", null)
		if ra_v != null:
			var ra: String = ra_v as String if ra_v is String else str(ra_v)
			if ra != "":
				if (mask & 1) == 0 and wset_4.has(ra):
					mask |= 1
				if (mask & 2) == 0 and wset_16.has(ra):
					mask |= 2
				if mask == 3:
					return 3
		var rb_v: Variant = refs_d.get("b", null)
		if rb_v != null:
			var rb: String = rb_v as String if rb_v is String else str(rb_v)
			if rb != "":
				if (mask & 1) == 0 and wset_4.has(rb):
					mask |= 1
				if (mask & 2) == 0 and wset_16.has(rb):
					mask |= 2
				if mask == 3:
					return 3
	for dk in _AP_DATA_PERSON_KEYS:
		var dv_v: Variant = data_d.get(dk, null)
		if dv_v != null:
			var dv: String = dv_v as String if dv_v is String else str(dv_v)
			if dv != "":
				if (mask & 1) == 0 and wset_4.has(dv):
					mask |= 1
				if (mask & 2) == 0 and wset_16.has(dv):
					mask |= 2
				if mask == 3:
					return 3
	return mask


static func _audit_random_cast_biographies(
	session: GameSession,
	loc_en: RefCounted,
	loc_vi: RefCounted,
	seed_v: int,
	end_year: int,
	sample_count: int = 20
) -> Dictionary:
	var db: WorldDB = session.db
	var people_tbl: Dictionary = db.table_view("people")
	var sects_tbl: Dictionary = db.table_view("sects")
	var w_led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var lins_tbl: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}

	var candidates: Array[String] = []
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var is_cast: bool = (
			not str(p.get("cast_key", "")).strip_edges().is_empty()
			or bool(p.get("fixed", false))
		)
		if not is_cast:
			continue
		# Require at least 30 simulated years inside Y1200..end_year so biography gap auditing is meaningful.
		var born_y: int = int(p.get("born_year", end_year - int(floorf(float(p.get("age", 16.0))))))
		var death_y: int = int(p.get("death_year", p.get("died_year", end_year))) if not bool(p.get("alive", true)) else end_year
		var sim_start: int = maxi(1200, born_y)
		var sim_end: int = mini(end_year, death_y)
		if (sim_end - sim_start) < 30:
			continue
		candidates.append(str(raw_pid))
	candidates.sort()

	var rng := RandomNumberGenerator.new()
	rng.seed = int(RngUtils.stable_hash("cycle2_random_cast_bios:%d" % seed_v))
	var chosen: Array[String] = []
	for i in candidates.size():
		if chosen.size() < sample_count:
			chosen.append(candidates[i])
		else:
			var slot: int = rng.randi_range(0, i)
			if slot < sample_count:
				chosen[slot] = candidates[i]

	var raw_reason_re := RegEx.new()
	raw_reason_re.compile(_RAW_REASON_RE_PATTERN)
	var token_re := RegEx.new()
	token_re.compile("\\{[A-Za-z0-9_]+\\}")
	var vi_en_item_re := RegEx.new()
	vi_en_item_re.compile(_VI_EN_ITEM_RE_PATTERN)

	var max_gap_overall: int = 0
	var raw_reason_hits: int = 0
	var vi_en_item_hits: int = 0
	var vi_in_en_hits: int = 0
	var en_semi_ing_hits: int = 0
	var en_double_through_hits: int = 0
	var en_chained_dash_ing_hits: int = 0
	var vi_slang_hits: int = 0
	var vi_cac_nguoi_hits: int = 0
	var vi_double_locative_hits: int = 0
	var faded_tie_hits: int = 0
	var all_bio_en_texts: Array = []
	var bio_body_counts: Dictionary = {}
	var verbatim_bio_body_samples: Array = []
	var en_micro_grammar_hits_bio: int = 0
	var rel_sworn_spouse_hits: int = 0
	var rel_dup_marriage_hits: int = 0
	var rel_spouse_disciple_hits: int = 0
	var rel_sworn_disciple_hits: int = 0
	var rel_overlapping_marriage_hits: int = 0
	var rel_unexplained_remarriage_hits: int = 0
	var rel_sworn_kill_no_fallout_hits: int = 0
	var rel_md_kill_no_fallout_hits: int = 0
	var max_coda_repeat_in_bio: int = 0
	var max_clause_repeat_in_bio: int = 0
	var rel_violation_samples: Array = []
	var issue_samples: Array = []
	var per_bio_summary: Array = []
	var dump_bios: Array = []

	# Full-Cast Relationship Integrity Audit across ALL Special Cast (`eligible_pool`, not just 20 sampled!).
	# Fast raw-event path for non-sampled cast avoids ProseComposer rendering, lineage_tree, cache churn,
	# repeated archived_events checks (when empty), and redundant pre-sort before relationship auditing.
	var chosen_set: Dictionary = {}
	for cp in chosen:
		chosen_set[cp] = true
	var obs_v_chk: Variant = db.table_view("world").get(GameSession.OBSERVER_STATE_RECORD_ID, null)
	var has_arch_evs: bool = false
	var arch_by_pid: Dictionary = {}
	if obs_v_chk is Dictionary:
		var arch_v_chk: Variant = (obs_v_chk as Dictionary).get("archived_events", null)
		if arch_v_chk is Array:
			has_arch_evs = not (arch_v_chk as Array).is_empty()
		elif arch_v_chk is Dictionary:
			has_arch_evs = not (arch_v_chk as Dictionary).is_empty()
		if has_arch_evs:
			arch_by_pid = _index_archived_events_by_pid(obs_v_chk as Dictionary)
	var ev_idx_all: Dictionary = db.event_index_view()
	var events_tbl_all: Dictionary = db.table_view("events")
	for all_pid in candidates:
		if chosen_set.has(all_pid):
			continue
		var p_all_v: Variant = people_tbl.get(all_pid, null)
		var p_all: Dictionary = p_all_v as Dictionary if p_all_v is Dictionary else {}
		var ll_v_all: Variant = p_all.get("life_ledger", null)
		var has_ll_all: bool = ll_v_all is Array and not (ll_v_all as Array).is_empty()
		var raw_evs_all: Array = []
		var seen_raw_eids: Dictionary = {}
		var ids_v: Variant = ev_idx_all.get(all_pid, null)
		if ids_v is Array:
			for raw_eid in ids_v as Array:
				var eid_s: String = raw_eid as String if raw_eid is String else str(raw_eid)
				if eid_s == "" or seen_raw_eids.has(eid_s):
					continue
				seen_raw_eids[eid_s] = true
				var ev_raw_v: Variant = events_tbl_all.get(eid_s, null)
				if ev_raw_v is Dictionary and not (ev_raw_v as Dictionary).is_empty():
					if not has_ll_all:
						var eva0: Dictionary = ev_raw_v as Dictionary
						var et0_v: Variant = eva0.get("type", "")
						var et0: String = et0_v as String if et0_v is String else str(et0_v)
						if (et0 == "tie_end" or (et0.length() > 7 and et0.findn("tie_end") >= 0)) and _QueryChronicle._is_noisy_faded_tie_end(eva0):
							continue
					raw_evs_all.append(ev_raw_v)
		if has_arch_evs:
			var arch_list_v: Variant = arch_by_pid.get(all_pid, null)
			if arch_list_v is Array:
				for raw_aev in arch_list_v as Array:
					var aev: Dictionary = raw_aev as Dictionary
					var aeid_v: Variant = aev.get("id", aev.get("event_id", ""))
					var aeid: String = (aeid_v as String if aeid_v is String else str(aeid_v)).strip_edges()
					if aeid != "":
						if seen_raw_eids.has(aeid):
							continue
						seen_raw_eids[aeid] = true
					var copy_aev: Dictionary = aev
					if aeid != "" and not aev.has("id"):
						copy_aev = aev.duplicate(false)
						copy_aev["id"] = aeid
					if not has_ll_all:
						var aet_v: Variant = copy_aev.get("type", "")
						var aet: String = aet_v as String if aet_v is String else str(aet_v)
						if (aet == "tie_end" or (aet.length() > 7 and aet.findn("tie_end") >= 0)) and _QueryChronicle._is_noisy_faded_tie_end(copy_aev):
							continue
					raw_evs_all.append(copy_aev)
		var filtered_evs_all: Array = raw_evs_all
		if has_ll_all:
			raw_evs_all = _QueryChronicle._merge_life_ledger_into_events(db, p_all, all_pid, raw_evs_all)
			filtered_evs_all = []
			for raw_ev_a in raw_evs_all:
				if not (raw_ev_a is Dictionary):
					continue
				var eva: Dictionary = raw_ev_a as Dictionary
				var eta_v: Variant = eva.get("type", "")
				var eta: String = eta_v as String if eta_v is String else str(eta_v)
				if (eta == "tie_end" or (eta.length() > 7 and eta.findn("tie_end") >= 0)) and _QueryChronicle._is_noisy_faded_tie_end(eva):
					continue
				filtered_evs_all.append(eva)
		var bio_raw_stub := {"events": filtered_evs_all, "ties": []}
		var rel_chk_all: Dictionary = _audit_biography_relationship_integrity(db, bio_raw_stub, all_pid)
		rel_sworn_spouse_hits += int(rel_chk_all["sworn_and_spouse_violations"])
		rel_dup_marriage_hits += int(rel_chk_all["duplicate_same_spouse_marriages"])
		rel_spouse_disciple_hits += int(rel_chk_all["spouse_as_disciple_violations"])
		rel_sworn_disciple_hits += int(rel_chk_all["sworn_and_disciple_violations"])
		rel_overlapping_marriage_hits += int(rel_chk_all["overlapping_marriage_violations"])
		rel_unexplained_remarriage_hits += int(rel_chk_all["unexplained_remarriage_violations"])
		rel_sworn_kill_no_fallout_hits += int(rel_chk_all.get("sworn_sibling_kill_without_fallout", 0))
		rel_md_kill_no_fallout_hits += int(rel_chk_all.get("master_disciple_kill_without_fallout", 0))
		for rvs_a in Array(rel_chk_all.get("samples", [])):
			if rel_violation_samples.size() < 12:
				rel_violation_samples.append(rvs_a)

	var cached_bios_en: Dictionary = {}
	var cached_bios_vi: Dictionary = {}
	for idx in chosen.size():
		var pid: String = chosen[idx]
		var p: Dictionary = people_tbl[pid] as Dictionary
		var bio_en: Dictionary = _QueryChronicle.biography(session, pid, {
			"locale": "en", "loc": loc_en, "page": 1, "page_size": 200, "sort": "oldest",
		})
		var bio_vi: Dictionary = _QueryChronicle.biography(session, pid, {
			"locale": "vi", "loc": loc_vi, "page": 1, "page_size": 200, "sort": "oldest",
		})
		cached_bios_en[pid] = bio_en
		cached_bios_vi[pid] = bio_vi
		var rel_chk: Dictionary = _audit_biography_relationship_integrity(db, bio_en, pid)
		rel_sworn_spouse_hits += int(rel_chk["sworn_and_spouse_violations"])
		rel_dup_marriage_hits += int(rel_chk["duplicate_same_spouse_marriages"])
		rel_spouse_disciple_hits += int(rel_chk["spouse_as_disciple_violations"])
		rel_sworn_disciple_hits += int(rel_chk["sworn_and_disciple_violations"])
		rel_overlapping_marriage_hits += int(rel_chk["overlapping_marriage_violations"])
		rel_unexplained_remarriage_hits += int(rel_chk["unexplained_remarriage_violations"])
		rel_sworn_kill_no_fallout_hits += int(rel_chk.get("sworn_sibling_kill_without_fallout", 0))
		rel_md_kill_no_fallout_hits += int(rel_chk.get("master_disciple_kill_without_fallout", 0))
		for rvs in Array(rel_chk.get("samples", [])):
			if rel_violation_samples.size() < 12:
				rel_violation_samples.append(rvs)
		var evs_en: Array = Array(bio_en.get("events", []))
		var evs_vi: Array = Array(bio_vi.get("events", []))
		var vi_map: Dictionary = {}
		for rvi in evs_vi:
			if rvi is Dictionary:
				var vd: Dictionary = rvi as Dictionary
				var vid: String = str(vd.get("id", vd.get("event_id", "")))
				if vid != "":
					vi_map[vid] = vd

		var sim_years: Array[int] = []
		var bio_en_texts: Array = []
		var bio_born_y: int = int(p.get("born_year", end_year - int(floorf(float(p.get("age", 16.0))))))
		var bio_death_y: int = int(p.get("death_year", p.get("died_year", end_year))) if not bool(p.get("alive", true)) else end_year
		var bio_sim_start: int = maxi(1200, bio_born_y)
		var bio_sim_end: int = mini(end_year, bio_death_y)
		var bio_entries_dump: Array = []
		for ei in evs_en.size():
			var ev_e: Dictionary = evs_en[ei] as Dictionary
			var eid: String = str(ev_e.get("id", ev_e.get("event_id", "")))
			var ey: int = int(ev_e.get("year", 0))
			var esn: int = int(ev_e.get("season", 0))
			var etype: String = str(ev_e.get("type", ""))
			var en_t: String = str(ev_e.get("text", "")).strip_edges()
			var ev_v: Dictionary = vi_map.get(eid, evs_vi[ei] if ei < evs_vi.size() else {}) as Dictionary
			var vi_t: String = str(ev_v.get("text", "")).strip_edges()
			if ey >= bio_sim_start and ey <= bio_sim_end:
				sim_years.append(ey)
			if not en_t.is_empty():
				bio_en_texts.append(en_t)
				all_bio_en_texts.append(en_t)
				var b_body: String = _extract_body_clause(en_t)
				if b_body.length() >= 32:
					# Mask proper name so verbatim template/body reuse is detected accurately across NPCs.
					var b_masked: String = b_body.replace(str(p.get("name", "")).to_lower(), "<subj>")
					var prev_bc: int = int(bio_body_counts.get(b_masked, 0))
					bio_body_counts[b_masked] = prev_bc + 1
					if prev_bc == 1 and verbatim_bio_body_samples.size() < 10:
						verbatim_bio_body_samples.append({"pid": pid, "eid": eid, "body": b_masked.left(140)})
				var mg_b: Array[String] = _audit_en_micro_grammar(en_t)
				if not mg_b.is_empty():
					en_micro_grammar_hits_bio += mg_b.size()
					if issue_samples.size() < 12:
						issue_samples.append({"pid": pid, "eid": eid, "kind": "en_micro_grammar:" + ",".join(mg_b), "en": en_t.left(120)})

			# Check raw reason / token leaks
			if (
				raw_reason_re.search(en_t) != null
				or raw_reason_re.search(vi_t) != null
				or (en_t.contains("{") and token_re.search(en_t) != null)
				or (vi_t.contains("{") and token_re.search(vi_t) != null)
				or en_t.contains("[MISSING:")
				or vi_t.contains("[MISSING:")
			):
				raw_reason_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "raw_reason", "en": en_t.left(120), "vi": vi_t.left(120)})
			# Check English item names leaking into VI
			if vi_en_item_re.search(vi_t) != null:
				vi_en_item_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "vi_en_item", "vi": vi_t.left(120)})
			# Check lowercase Vietnamese diacritic prose words leaking into EN
			if _has_vi_diacritic_leak_in_en(en_t, [str(p.get("name", ""))]):
				vi_in_en_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "vi_in_en", "en": en_t.left(120)})
			# Check EN semicolon-before-participle grammar errors (Cycle 7 C7-C)
			if _has_en_semicolon_participle(en_t):
				en_semi_ing_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "en_semi_ing", "en": en_t.left(120)})
			if _has_en_double_through(en_t):
				en_double_through_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "en_double_through", "en": en_t.left(120)})
			if _has_en_chained_dash_participles(en_t):
				en_chained_dash_ing_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "en_chained_dash_ing", "en": en_t.left(120)})
			# Check modern VI slang & rude phrase leaks (Cycle 7 C7-C + Cycle 8)
			if _has_vi_slang_leak(vi_t):
				vi_slang_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "vi_slang", "vi": vi_t.left(120)})
			if _has_vi_cac_nguoi(vi_t):
				vi_cac_nguoi_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "vi_cac_nguoi", "vi": vi_t.left(120)})
			if _has_vi_double_locative(vi_t):
				vi_double_locative_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "vi_double_locative", "vi": vi_t.left(120)})
			# Check passive faded-tie stubs
			var d_e: Dictionary = ev_e.get("data", {}) as Dictionary if ev_e.get("data") is Dictionary else {}
			var rsn_e: String = str(d_e.get("reason", "")).strip_edges().to_lower()
			var en_low: String = en_t.to_lower()
			var vi_low: String = vi_t.to_lower()
			if (
				(etype == "tie_end" and _PASSIVE_FADED_REASONS.has(rsn_e))
				or en_low.contains("faded with time")
				or en_low.contains("drifted apart and fell away")
				or vi_low.contains("phai nhạt theo thời gian")
				or vi_low.contains("dần xa cách và đứt đoạn")
			):
				faded_tie_hits += 1
				if issue_samples.size() < 12:
					issue_samples.append({"pid": pid, "eid": eid, "kind": "faded_tie_stub", "en": en_t.left(120)})

			if idx < 3 and bio_entries_dump.size() < 28:
				bio_entries_dump.append({
					"eid": eid,
					"year": ey,
					"season": esn,
					"type": etype,
					"from_life_ledger": bool(ev_e.get("from_life_ledger", false)),
					"en": en_t,
					"vi": vi_t,
				})

		var bio_cl_audit: Dictionary = _audit_clause_repetition(bio_en_texts)
		max_coda_repeat_in_bio = maxi(max_coda_repeat_in_bio, int(bio_cl_audit["max_coda_repeat"]))
		max_clause_repeat_in_bio = maxi(max_clause_repeat_in_bio, int(bio_cl_audit["max_clause_repeat"]))
		sim_years.sort()
		var bio_max_gap: int = 0
		for yi in range(1, sim_years.size()):
			bio_max_gap = maxi(bio_max_gap, sim_years[yi] - sim_years[yi - 1])
		if not sim_years.is_empty():
			bio_max_gap = maxi(bio_max_gap, maxi(0, bio_sim_end - sim_years[sim_years.size() - 1]))
		elif bio_sim_end > bio_sim_start:
			bio_max_gap = bio_sim_end - bio_sim_start
		max_gap_overall = maxi(max_gap_overall, bio_max_gap)
		per_bio_summary.append({
			"pid": pid,
			"name": str(p.get("name", pid)),
			"cast_key": str(p.get("cast_key", "")),
			"alive": bool(p.get("alive", false)),
			"realm_index": int(p.get("realm_index", 0)),
			"events_count": evs_en.size(),
			"life_ledger_count": Array(p.get("life_ledger", [])).size() if p.get("life_ledger") is Array else 0,
			"max_gap_years": bio_max_gap,
		})

		if idx < 3:
			var sid: String = str(p.get("sect_id", ""))
			var sname: String = str((sects_tbl.get(sid, {}) as Dictionary).get("name", sid)) if sects_tbl.get(sid) is Dictionary else ""
			var lin_info: Array = []
			for lid in [str(p.get("dao_lineage_id", "")).strip_edges(), str(p.get("su_mon_lineage_id", "")).strip_edges()]:
				if lid != "" and lins_tbl.get(lid) is Dictionary:
					var ld: Dictionary = lins_tbl[lid] as Dictionary
					lin_info.append({"id": lid, "name": str(ld.get("name", "")), "kind": str(ld.get("kind", ""))})
			var nt_v: Variant = p.get("npc_traits", {})
			var pers_traits: Array = Array((nt_v as Dictionary).get("personality", [])) if nt_v is Dictionary else []
			var p_forged_nm: String = _person_forged_item_name(p)
			dump_bios.append({
				"pid": pid,
				"name": str(p.get("name", pid)),
				"cast_key": str(p.get("cast_key", "")),
				"alive": bool(p.get("alive", false)),
				"age": snappedf(float(p.get("age", 0.0)), 0.1),
				"realm_index": int(p.get("realm_index", 0)),
				"sect_name": sname,
				"sect_rank": str(p.get("sect_rank", "")),
				"personality_traits": pers_traits,
				"last_trait_shift_season": int(p.get("last_trait_shift_season", -1)),
				"signature_forged_item_name": p_forged_nm,
				"milestone_forged_name": p_forged_nm,
				"milestone_founded_clan": bool(p.get("milestone_founded_clan", false)),
				"milestone_cult_bonus": snappedf(float(p.get("milestone_cult_bonus", 0.0)), 0.001),
				"lineages": lin_info,
				"memories_count": Array(p.get("memories", [])).size() if p.get("memories") is Array else 0,
				"life_ledger_count": Array(p.get("life_ledger", [])).size() if p.get("life_ledger") is Array else 0,
				"max_gap_years": bio_max_gap,
				"chronicle": bio_entries_dump,
			})

	var verbatim_bio_body_reuse: int = 0
	for bbk in bio_body_counts:
		if int(bio_body_counts[bbk]) >= 2:
			verbatim_bio_body_reuse += 1
	var semantic_audit: Dictionary = _audit_semantic_ledger(session, db, chosen, loc_en, loc_vi, end_year, cached_bios_en, cached_bios_vi)

	return {
		"eligible_pool": candidates.size(),
		"audited_count": chosen.size(),
		"rel_audited_all_cast_count": candidates.size(),
		"max_gap_years": max_gap_overall,
		"raw_reason_tokens": raw_reason_hits,
		"vi_en_item_leaks": vi_en_item_hits,
		"vi_in_en_leaks": vi_in_en_hits,
		"en_semicolon_participle_leaks": en_semi_ing_hits,
		"en_double_through_leaks": en_double_through_hits,
		"en_chained_dash_ing_leaks": en_chained_dash_ing_hits,
		"en_micro_grammar_leaks": en_micro_grammar_hits_bio,
		"verbatim_bio_body_reuse": verbatim_bio_body_reuse,
		"verbatim_bio_body_samples": verbatim_bio_body_samples,
		"semantic_ledger_audit": semantic_audit,
		"vi_slang_leaks": vi_slang_hits,
		"vi_cac_nguoi_leaks": vi_cac_nguoi_hits,
		"vi_double_locative_leaks": vi_double_locative_hits,
		"faded_tie_stubs": faded_tie_hits,
		"sworn_and_spouse_violations": rel_sworn_spouse_hits,
		"duplicate_same_spouse_marriages": rel_dup_marriage_hits,
		"spouse_as_disciple_violations": rel_spouse_disciple_hits,
		"sworn_and_disciple_violations": rel_sworn_disciple_hits,
		"overlapping_marriage_violations": rel_overlapping_marriage_hits,
		"unexplained_remarriage_violations": rel_unexplained_remarriage_hits,
		"sworn_sibling_kill_without_fallout": rel_sworn_kill_no_fallout_hits,
		"master_disciple_kill_without_fallout": rel_md_kill_no_fallout_hits,
		"max_coda_repeat_in_bio": max_coda_repeat_in_bio,
		"max_clause_repeat_in_bio": max_clause_repeat_in_bio,
		"relationship_violation_samples": rel_violation_samples,
		"issue_samples": issue_samples,
		"per_bio_summary": per_bio_summary,
		"en_texts_for_cross_audit": all_bio_en_texts,
		"random_sample_bios": dump_bios,
	}


static func _write_samples_markdown(
	out_path: String,
	seed_v: int,
	seasons: int,
	ratings_on: bool,
	sim_hash: String,
	hl_audit: Dictionary,
	rand_bio_audit: Dictionary,
	top_bios: Array
) -> bool:
	var lines: PackedStringArray = PackedStringArray()
	var git_sha: String = _current_git_short_commit()
	var git_br: String = _current_git_branch()
	lines.append("# Living World Grand-Sim v2 — 200-Year Narrative Samples (Y1350–Y1400)")
	lines.append("")
	lines.append("- **Branch:** `%s`" % git_br)
	lines.append("- **Commit:** `%s`" % git_sha)
	lines.append("- **Generated From:** `tools/qa/phase4_gate2_soak.gd` (Observer Mode, Seed `%d`, `%d` seasons `Y1200–Y1400`, `ratings=%s`, `native` backend)" % [seed_v, seasons, "on" if ratings_on else "off"])
	lines.append("- **Sim Projection Hash (Seed %d):** `%s`" % [seed_v, sim_hash])
	lines.append("- **Headline Sampling Method:** Importance-ranked continental feed (`QueryChronicle.world_headlines(limit=50, year_min=1350, year_max=1400, sort=\"importance\")`), rendered live in both EN and VI.")
	lines.append("- **Headline Audit:** `macro=%d` (target `>= 8`), `routine=%.1f%%` (target `<= 30%%`), `duplicate_core=%d` (target `0`), `en_vi_mismatch=%d` (target `0`), `vi_in_en_leaks=%d` (target `0`), `vi_en_item_leaks=%d` (target `0`), `en_semi_ing=%d` (target `0`), `vi_slang=%d` (target `0`), `max_coda_repeat_in_top50=%d`, `max_clause_repeat_in_top50=%d`." % [
		int(hl_audit.get("headlines_macro_count", 0)),
		float(hl_audit.get("headlines_routine_pct", 0.0)),
		int(hl_audit.get("headlines_duplicate_core_count", 0)),
		int(hl_audit.get("headlines_en_vi_scene_mismatch", 0)),
		int(hl_audit.get("headlines_vi_in_en_leaks", 0)),
		int(hl_audit.get("headlines_vi_en_item_leaks", 0)),
		int(hl_audit.get("headlines_en_semicolon_participle_leaks", 0)),
		int(hl_audit.get("headlines_vi_slang_leaks", 0)),
		int(hl_audit.get("max_coda_repeat_in_top50", 0)),
		int(hl_audit.get("max_clause_repeat_in_top50", 0)),
	])
	lines.append("- **20 Random Cast Biographies Audit:** `audited=%d/%d`, `max_gap=%dy` (target `<= 25y`), `max_coda_repeat_in_bio=%d`, `max_clause_repeat_in_bio=%d`, `raw_reason_tokens=%d`, `vi_in_en_leaks=%d`, `vi_en_item_leaks=%d`, `en_semi_ing=%d`, `vi_slang=%d`, `passive_faded_tie_stubs=%d`, `sworn_and_spouse=%d`, `dup_marriages=%d`, `spouse_as_disciple=%d`, `sworn_and_disciple=%d`, `overlapping_marriages=%d`, `unexplained_remarriages=%d`, `sworn_kill_no_fallout=%d`." % [
		int(rand_bio_audit.get("audited_count", 0)),
		int(rand_bio_audit.get("eligible_pool", 0)),
		int(rand_bio_audit.get("max_gap_years", 0)),
		int(rand_bio_audit.get("max_coda_repeat_in_bio", 0)),
		int(rand_bio_audit.get("max_clause_repeat_in_bio", 0)),
		int(rand_bio_audit.get("raw_reason_tokens", 0)),
		int(rand_bio_audit.get("vi_in_en_leaks", 0)),
		int(rand_bio_audit.get("vi_en_item_leaks", 0)),
		int(rand_bio_audit.get("en_semicolon_participle_leaks", 0)),
		int(rand_bio_audit.get("vi_slang_leaks", 0)),
		int(rand_bio_audit.get("faded_tie_stubs", 0)),
		int(rand_bio_audit.get("sworn_and_spouse_violations", 0)),
		int(rand_bio_audit.get("duplicate_same_spouse_marriages", 0)),
		int(rand_bio_audit.get("spouse_as_disciple_violations", 0)),
		int(rand_bio_audit.get("sworn_and_disciple_violations", 0)),
		int(rand_bio_audit.get("overlapping_marriage_violations", 0)),
		int(rand_bio_audit.get("unexplained_remarriage_violations", 0)),
		int(rand_bio_audit.get("sworn_sibling_kill_without_fallout", 0)),
	])
	lines.append("")
	lines.append("---")
	lines.append("")
	lines.append("## Part 1 — 50 Importance-Ranked Y1350–Y1400 Continental Headlines (EN & VI)")
	lines.append("")
	var hl_items: Array = Array(hl_audit.get("items", []))
	for i in hl_items.size():
		var h: Dictionary = hl_items[i] as Dictionary
		lines.append("### %d. [Y%d %s · T%d · `%s` / `%s` · `%s`]" % [
			i + 1,
			int(h.get("year", 0)),
			_season_name_en(int(h.get("season", 0))),
			int(h.get("importance_tier", 1)),
			str(h.get("type", "")),
			str(h.get("comp_id", "")),
			str(h.get("eid", "")),
		])
		lines.append("- **EN:** %s" % str(h.get("en", "")))
		lines.append("- **VI:** %s" % str(h.get("vi", "")))
		lines.append("")

	lines.append("---")
	lines.append("")
	lines.append("## Part 2 — 3 Random Cast Biographies (from 20-Cast Reservoir Sample) + 1 Top Legend")
	lines.append("")
	var realm_names: Array[String] = ["Qi Refining / Luyện Khí", "Foundation Establishment / Trúc Cơ", "Core Formation / Kết Đan", "Nascent Soul / Nguyên Anh", "Deity Transformation / Hóa Thần"]
	var emit_bio := func(label: String, b: Dictionary) -> void:
		var r_i: int = clampi(int(b.get("realm_index", 0)), 0, realm_names.size() - 1)
		lines.append("### %s: %s (`%s`, `cast_key=%s`)" % [label, str(b.get("name", "")), str(b.get("pid", "")), str(b.get("cast_key", ""))])
		lines.append("")
		lines.append("- **Status:** %s at Y1400 · **Age:** `%.1f` · **Realm:** %s (`realm_index=%d`)" % [
			"Alive" if bool(b.get("alive", false)) else "Deceased",
			float(b.get("age", 0.0)),
			realm_names[r_i],
			r_i,
		])
		var sn_disp: String = str(b.get("sect_name", "")).strip_edges()
		var sr_disp: String = str(b.get("sect_rank", "")).strip_edges()
		if sn_disp.is_empty():
			lines.append("- **Sect & Office:** Rogue Cultivator / Tán Tu")
		elif sr_disp.is_empty():
			lines.append("- **Sect & Office:** %s" % sn_disp)
		else:
			lines.append("- **Sect & Office:** %s (`%s`)" % [sn_disp, sr_disp])
		var pt_arr: Array = Array(b.get("personality_traits", []))
		var pt_strs: PackedStringArray = PackedStringArray()
		for pt in pt_arr:
			pt_strs.append(str(pt))
		lines.append("- **Personality Traits:** `%s` (last shift season: `%d`)" % [", ".join(pt_strs), int(b.get("last_trait_shift_season", -1))])
		var forged_nm: String = _person_forged_item_name(b)
		lines.append("- **Personal Milestones:** Signature Forged = `%s` · Founded Clan = `%s` · Cult Bonus = `+%.1f%%` · Life Ledger Entries = `%d` · Max Gap = `%dy`" % [
			forged_nm if forged_nm != "" else "(none)",
			str(bool(b.get("milestone_founded_clan", false))),
			float(b.get("milestone_cult_bonus", 0.0)) * 100.0,
			int(b.get("life_ledger_count", 0)),
			int(b.get("max_gap_years", 0)),
		])
		var chron: Array = Array(b.get("chronicle", []))
		lines.append("- **Life Chronicle (`%d` entries):**" % chron.size())
		for ce_v in chron:
			var ce: Dictionary = ce_v as Dictionary
			var src_tag: String = " [ledger]" if bool(ce.get("from_life_ledger", false)) else ""
			lines.append("  - **[Y%d %s · `%s` · `%s`%s]**" % [
				int(ce.get("year", 0)),
				_season_name_en(int(ce.get("season", 0))),
				str(ce.get("type", "")),
				str(ce.get("eid", "")),
				src_tag,
			])
			lines.append("    - EN: %s" % str(ce.get("en", "")))
			lines.append("    - VI: %s" % str(ce.get("vi", "")))
		lines.append("")

	var rand_bios: Array = Array(rand_bio_audit.get("random_sample_bios", []))
	for ri in rand_bios.size():
		emit_bio.call("Random Cast Biography %d" % (ri + 1), rand_bios[ri] as Dictionary)
	if not top_bios.is_empty():
		emit_bio.call("Top Legend Biography", top_bios[0] as Dictionary)

	var parent_d: String = out_path.get_base_dir()
	if parent_d != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(parent_d))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return true


static func _step_mortal_season(session: GameSession, gd: GameData) -> Dictionary:
	var spy_m: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	session.season += 1
	if session.season >= spy_m:
		session.season = 0
		session.year += 1
	if session.event_engine != null:
		session.event_engine.end_of_season_cleanup(session.year, session.season)
	session._roll_ratings()
	if session.ticker != null:
		session.ticker.player = session.player
		session.ticker.past_ties = session.past_ties
		session.ticker.tick(session.rng, session.year, session.season)
	if session.market != null:
		session.market.check_par_manuals_season(session.year, session.season, "", "")
	session._start_ratings()
	session._bump_state_revision()
	return {"ok": true}


static func _run(cfg: Dictionary) -> int:
	var t_wall0: int = Time.get_ticks_usec()
	var seed_v: int = int(cfg["seed"])
	var seasons: int = int(cfg["seasons"])
	var ratings_on: bool = bool(cfg["ratings_on"])
	var ratings_bg: bool = bool(cfg.get("ratings_bg", false))
	var start_mode: String = str(cfg.get("start_mode", "observer"))
	var section_breakdown: bool = bool(cfg.get("section_breakdown", false))
	var save_ckpts: Dictionary = cfg["save_checkpoints"] as Dictionary
	var keep_at_map: Dictionary = cfg.get("keep_save_at_map", {}) as Dictionary
	var preset_name: String = str(cfg.get("preset", "standard")).strip_edges().to_lower()
	var verify_save_reload: bool = bool(cfg.get("verify_save_reload", true))
	var last_ckpt_season: int = -1
	for ck_k in save_ckpts:
		last_ckpt_season = maxi(last_ckpt_season, int(ck_k))

	var gd: GameData = GameData.load_from(str(cfg["data_dir"]))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = ratings_on
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var llm := LlmService.new(gd)
	llm.enabled = false

	var run_mode: String = str(cfg.get("mode", "observer"))
	var hl_sample_cap: int = int(cfg.get("headline_samples", 50))
	var hl_rng := RandomNumberGenerator.new()
	hl_rng.seed = int(RngUtils.stable_hash("gate2_hl_reservoir:%d:%s" % [seed_v, run_mode]))
	var y1350_hl_seen: int = 0
	var mortal_seasons_played: int = 0
	var mortal_successions: int = 0
	var mortal_post_death_observer_seasons: int = 0
	var mortal_diag: Dictionary = {
		"heirs_count": 0,
		"karma_at_death": 0,
		"status_at_death": "",
		"fail_reasons": [],
		"organic_disciples_seen": 0,
		"player_action_attempts": 0,
		"player_action_disciples_recruited": 0,
		"player_action_children_adopted": 0,
		"player_action_dao_lu_formed": 0,
		"mortal_breakthrough_attempts": 0,
		"mortal_breakthrough_successes": 0,
		"player_action_refused": 0,
		"player_action_fail_reasons": [],
		"last_heir_source": "",
	}

	var t_gen0: int = Time.get_ticks_usec()
	var session := GameSession.new(gd, llm, tree)
	session.ratings_background = ratings_bg
	session.observer_full_stride_overlap = false
	var init_res: Dictionary = (
		session.new_game(seed_v, {"name": "SoakMortal_%d" % seed_v, "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"}, null, "mortal")
		if run_mode == "mortal"
		else session.new_game(seed_v, {}, null, "observer")
	)
	var worldgen_s: float = float(Time.get_ticks_usec() - t_gen0) / 1_000_000.0
	if not bool(init_res.get("ok", false)):
		printerr("ERROR: new_game %s failed: %s" % [run_mode, str(init_res)])
		return 1
	if preset_name != "" and preset_name != "standard":
		if _StorytellerRules.has_preset(preset_name, gd):
			_StorytellerRules.apply_rules(session.db, {"preset": preset_name}, gd)
		else:
			printerr("ERROR: unknown Storyteller preset: %s" % preset_name)
			return 1

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var l10n_cfg: Dictionary = gd.file("localization") if gd.registry.has_file("localization") else {}
	var loc_en := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_en.bind_game_data(gd)
	loc_en.set_locale("en")
	var loc_vi := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.bind_game_data(gd)
	loc_vi.set_locale("vi")

	var token_re := RegEx.new()
	token_re.compile("\\{[A-Za-z0-9_]+\\}")
	var raw_id_re := RegEx.new()
	raw_id_re.compile(_RAW_ID_RE_PATTERN)

	# Record Y1200 cast members for early cast survival & watched-cast turn interval (read-only!).
	var initial_cast_ids: Array[String] = []
	var initial_fixed_ids: Array[String] = []
	for raw_p in session.db.living_raw():
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if bool(pd.get("is_beast", false)):
				continue
			var ck: String = str(pd.get("cast_key", "")).strip_edges()
			if ck != "":
				var pid_c: String = str(pd.get("id", ""))
				initial_cast_ids.append(pid_c)
				if bool(pd.get("fixed", false)):
					initial_fixed_ids.append(pid_c)
	initial_cast_ids.sort()
	initial_fixed_ids.sort()
	var tracked_src: Array[String] = initial_fixed_ids if not initial_fixed_ids.is_empty() else initial_cast_ids
	var tracked_cast_16: Dictionary = {}
	var tracked_cast_turns: Dictionary = {}
	for i in mini(16, tracked_src.size()):
		tracked_cast_16[tracked_src[i]] = true
		tracked_cast_turns[tracked_src[i]] = []
	var all_cast_turns: Dictionary = {}
	for cid_all in initial_cast_ids:
		all_cast_turns[cid_all] = []
	var cast16_beat_types: Dictionary = {}

	# Bootstrap snapshot (Y1200, before tick 0) — copy scalar fields before ticking!
	var boot_arcs_rec: Dictionary = session.db.npc_arcs()
	var boot_active: Array = (boot_arcs_rec.get("active", []) as Array).duplicate(true)
	var boot_active_count: int = boot_active.size()
	var boot_season_admitted: int = int(boot_arcs_rec.get("season_admitted", -1))
	var boot_fam_counts: Dictionary = {}
	for f in _FAMILIES:
		boot_fam_counts[f] = 0

	var arcs_seen: Dictionary = {} # arc_id -> meta
	var distinct_lead_a: Dictionary = {}
	var distinct_leads_any: Dictionary = {}
	var seeded_by_family: Dictionary = {}
	var active_arc_seasons_by_family: Dictionary = {}
	var resolved_by_family: Dictionary = {}
	var arc_climax_by_family: Dictionary = {}
	for f in _FAMILIES:
		seeded_by_family[f] = 0
		active_arc_seasons_by_family[f] = 0
		resolved_by_family[f] = 0
		arc_climax_by_family[f] = 0

	var pair_last_closed_season: Dictionary = {}
	var pair_last_seeded_season: Dictionary = {}
	var pair_repeat_lt40_from_close: int = 0
	var pair_repeat_lt40_from_seed: int = 0
	var pair_repeat_samples: Array = []

	var people_tbl_0: Dictionary = session.db.table_view("people")
	for raw_a in boot_active:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("arc_id", ""))
		var fam: String = str(a.get("family", ""))
		var roles: Dictionary = a.get("roles", {}) as Dictionary
		var la: String = str(roles.get("lead_a", ""))
		var lb: String = str(roles.get("lead_b", ""))
		var ss: int = int(a.get("seeded_season", session.season_index()))
		boot_fam_counts[fam] = int(boot_fam_counts.get(fam, 0)) + 1
		seeded_by_family[fam] = int(seeded_by_family.get(fam, 0)) + 1
		distinct_lead_a[la] = true
		distinct_leads_any[la] = true
		distinct_leads_any[lb] = true
		var pk: String = _pair_key(la, lb)
		pair_last_seeded_season[pk] = ss
		var pa0: Dictionary = people_tbl_0.get(la, {}) as Dictionary if people_tbl_0.get(la, null) is Dictionary else {}
		var pb0: Dictionary = people_tbl_0.get(lb, {}) as Dictionary if people_tbl_0.get(lb, null) is Dictionary else {}
		arcs_seen[aid] = {
			"family": fam,
			"lead_a": la,
			"lead_b": lb,
			"seeded_season": ss,
			"seeded_year": session.year,
			"bootstrap": true,
			"born_a_explicit": int(pa0.get("born_year", -1)),
			"born_b_explicit": int(pb0.get("born_year", -1)),
			"born_a_inferred": int(pa0.get("born_year", session.year - int(floorf(float(pa0.get("age", 16.0)))))),
			"born_b_inferred": int(pb0.get("born_year", session.year - int(floorf(float(pb0.get("age", 16.0)))))),
		}

	var census_samples: Dictionary = {}
	census_samples["Y1200"] = _collect_census(gd, session.db, session.year, true)
	var save_samples: Dictionary = {}
	var save_ckpt_us: int = 0
	if save_ckpts.has(0):
		var keep0: String = str(cfg["keep_save_dir"]) if keep_at_map.has(0) else ""
		var t_sc0: int = Time.get_ticks_usec()
		save_samples["Y0_s0"] = _measure_save_checkpoint(
			gd, tree, session, 0, seed_v, keep0, true
		)
		save_ckpt_us += Time.get_ticks_usec() - t_sc0

	# Full-World Save -> Reload -> Continue (16 seasons) bit-identical hash verification state
	# across 4 split points (`s=200`, `s=500`, `s=seasons-16`, plus deterministic seed-derived 4th split)
	# with per-section SHA-256 diagnostics 1 season after split (`s+1`) and at `end_season`.
	var sr_split_seasons: Array[int] = []
	var sr_split_season_set: Dictionary = {}
	if verify_save_reload and seasons >= 32:
		if seasons >= 600:
			sr_split_seasons = [200, 500, seasons - 16]
			var fourth_sp: int = _pick_deterministic_4th_split(seed_v, preset_name, seasons, sr_split_seasons)
			if fourth_sp > 0:
				sr_split_seasons.append(fourth_sp)
			sr_split_seasons.sort()
		else:
			sr_split_seasons = [seasons - 16]
		for sp_s in sr_split_seasons:
			sr_split_season_set[sp_s] = true
	var sr_active_splits: Dictionary = {} # split_season -> {session_a, session_b, save_ok, load_a_ok, load_b_ok, steps_a_ok, steps_b_ok, end_season, s1_checked, s1_diag}
	var sr_split_results: Array = []
	var wars_declared_total: int = 0
	var wars_ended_total: int = 0
	var y1350_war_ended_count: int = 0
	var deaths_total: int = 0
	var breakthroughs_total: int = 0
	var ht_ascensions_total: int = 0
	var ht_deaths_total: int = 0
	var seen_ht_asc_pids: Dictionary = {}
	var seen_ht_dead_pids: Dictionary = {}
	var seen_ruin_ids_formed: Dictionary = {}
	var permanent_ruins_deepened_total: int = 0
	var permanent_ruins_formed_events_total: int = 0

	# Read-only default-toggle ("story") Observer auto-pause audit across 200y for 0, 4, and 16 watched cast.
	var ap_watch_configs: Dictionary = {}
	for wc in [0, 4, 16]:
		var wlist: Array = []
		var wset: Dictionary = {}
		var wi: int = 0
		for wpid_ap in tracked_cast_16:
			if wi >= wc:
				break
			wlist.append({"pid": str(wpid_ap), "star_level": 2})
			wset[str(wpid_ap)] = true
			wi += 1
		ap_watch_configs[wc] = {
			"override": {
				"watchlist_npcs": wlist,
				"watchlist_sects": [],
				"watchlist_arcs": [],
				"memorials": [],
			},
			"watch_set": wset,
			"watched_count": wlist.size(),
			"pauses_total": 0,
			"triggers_total": 0,
			"by_trigger_id": {},
			"by_50y_window": {},
			"last_pause_season": -99999,
			"last_trigger_season": {},
			"auto_refills_count": 0,
		}
		# Pre-initialize every 50-year window so quiet windows appear explicitly.
		var total_yrs_ap: int = maxi(50, int(ceilf(float(seasons) / float(spy) / 50.0)) * 50)
		var wmap_init: Dictionary = (ap_watch_configs[wc] as Dictionary)["by_50y_window"] as Dictionary
		for wy_off in range(0, total_yrs_ap, 50):
			var wk_init: String = "Y%d_%d" % [1200 + wy_off, 1200 + wy_off + 50]
			wmap_init[wk_init] = {"pauses": 0, "triggers": 0, "by_trigger_id": {}}
	var ap_audit_16: Dictionary = ap_watch_configs[16] as Dictionary

	# Timing accumulators
	var step_samples: Dictionary = {}
	for k in _TICK_STEPS:
		step_samples[k] = []
	var s8_3_eval_ms: Array = []
	var s8_3_travel_ms: Array = []
	var s8_3_coloc_ms: Array = []
	var s8_3_arcs_ms: Array = []
	var s8_3_milestones_ms: Array = []
	var s8_3_total_ms: Array = []
	var obs_step_wall_ms: Array = []
	var milestones_started_total: int = 0
	var milestones_resolved_total: int = 0
	var trait_shifts_total: int = 0
	var prose_corpus_en: Array = []
	var prose_corpus_vi: Array = []
	var prose_masked_en: Array = []
	var prose_masked_vi: Array = []
	var prose_by_comp_id: Dictionary = {}
	var prose_switch_failures: int = 0
	var prose_hygiene_violations: int = 0
	var prose_hygiene_samples: Array = []
	var prose_grammar_lint_violations: int = 0
	var prose_bare_particle_violations: int = 0
	var prose_double_location_violations: int = 0
	var prose_grammar_lint_samples: Array = []
	var prose_place_name_cache: Dictionary = {}
	var prose_sect_name_cache: Dictionary = {}
	var y1350_headline_samples: Array = []
	var y1350_comp_sample_counts: Dictionary = {}
	var ticker_us_total: int = 0
	var obs_other_us_total: int = 0
	var ghost_shape_cache: Dictionary = {}
	var ghost_cache_stats: Dictionary = {"hits": 0, "stores": 0}
	var ratings_diag_last: Dictionary = {}
	var ratings_completed_diag_last: Dictionary = {}

	# Arc concurrency & lifecycle accumulators
	var active_counts: Array = []
	var cur_below_60_streak: int = 0
	var max_below_60_streak: int = 0
	var below_60_seasons: int = 0
	var invariant_violations: int = 0
	var resolved_total: int = 0
	var arc_climax_total: int = 0
	var resolved_arc_ids: Dictionary = {}
	var fallback_total: int = 0
	var fallback_by_reason: Dictionary = {
		"actor_died": 0,
		"actor_possessed": 0,
		"player_courting": 0,
		"timeout": 0,
	}
	var arc_duels_total: int = 0
	var agency_duels_total: int = 0
	var agency_deaths_total: int = 0
	var agency_arrivals_total: int = 0
	var agency_encounters_total: int = 0

	# Economy & Ledger accumulators
	var gap_max_abs: float = 0.0
	var gap_gt_1e5_seasons: int = 0
	var pool_min_cover: float = INF
	var pool_below_2s_count: int = 0

	# Ghost text & event counts
	var arc_events_checked: int = 0
	var scripted_events_checked: int = 0
	var cast_life_events_checked: int = 0
	var ghost_text_violations: int = 0
	var ghost_text_samples: Array = []

	# Population bounds across all seasons
	var living_min: int = int(census_samples["Y1200"]["living_cultivators"])
	var living_max: int = living_min
	var na_min: int = int(census_samples["Y1200"]["nguyen_anh"])
	var na_max: int = na_min
	var kd_seasonal_min: int = int(census_samples["Y1200"]["ket_dan"])
	var kd_seasonal_max: int = kd_seasonal_min
	var ht_min: int = int(census_samples["Y1200"]["hoa_than"])
	var ht_max: int = ht_min
	var ht_samples: Array = [ht_min]
	var ht_final: int = ht_min
	var ignored_post_death_beats: int = 0
	var max_active_great_sects: int = 0
	for sv0 in session.db.table_view("sects").values():
		if sv0 is Dictionary and str((sv0 as Dictionary).get("status", "")) == "active" and str((sv0 as Dictionary).get("kind", "")) == "great":
			max_active_great_sects += 1

	# Cast survival snapshots (both all cast_key cultivators and fixed featured cast)
	var cast_survival: Dictionary = {
		"Y1200": {
			"alive": initial_cast_ids.size(),
			"total": initial_cast_ids.size(),
			"pct": 100.0,
			"fixed_alive": initial_fixed_ids.size(),
			"fixed_total": initial_fixed_ids.size(),
			"fixed_pct": 100.0,
		}
	}

	# Post-1349 (Y1350..Y1400) seeded arc stats
	var late_arcs_seeded_total: int = 0
	var late_arcs_lead_a_explicit: int = 0
	var late_arcs_any_explicit: int = 0
	var late_arcs_lead_a_inferred: int = 0
	var late_arcs_any_inferred: int = 0

	# Also track Y1370..Y1400 (once 1350-born cohorts reach age >= 20!)
	var late1370_arcs_seeded_total: int = 0
	var late1370_arcs_lead_a_explicit: int = 0
	var late1370_arcs_any_explicit: int = 0
	var late1370_arcs_lead_a_inferred: int = 0
	var late1370_arcs_any_inferred: int = 0

	var cached_pr_ver: int = -1
	var cached_pr_map: Dictionary = {}
	var cached_place_to_ridx: Dictionary = {}
	var cached_ridx_to_rid := PackedStringArray()
	var want_by_ridx := PackedFloat64Array()
	var cached_econ_cfg: Dictionary = _build_mission_est_cfg(gd)
	var econ_pay_rl: PackedFloat64Array = cached_econ_cfg.get("pay_rl", PackedFloat64Array()) as PackedFloat64Array
	var cached_want_by_region: Variant = null
	var cached_want_pr_ver: int = -1
	var cached_mkt_cnt: int = -1
	var cached_markets: Array = []
	var cached_pool_keys: PackedStringArray = PackedStringArray()
	var cached_mkt_sids: PackedStringArray = PackedStringArray()
	var ap_story_prefs: Dictionary = {"preset": "story"}
	var ap_empty_run_until: Dictionary = {}
	# Pre-index enabled auto-pause triggers once so the 800-season loop skips irrelevant events in O(1).
	var ap_eff_prefs: Dictionary = session._effective_auto_pause_prefs(ap_story_prefs)
	var ap_story_filters: Dictionary = session._story_auto_pause_filters()
	var ap_cat_idx: Dictionary = session._auto_pause_catalog_index()
	var ap_by_type: Dictionary = ap_cat_idx["by_type"] as Dictionary
	var ap_era_enabled: bool = ap_cat_idx["era_cat"] is Dictionary and bool(ap_eff_prefs.get("world_era_change", false))
	var ap_real_era_shift_only: bool = bool(ap_story_filters.get("real_era_shift_only", true))
	var ap_catastrophe_enabled: bool = bool(ap_eff_prefs.get("world_catastrophe_or_cycle", false))
	var ap_major_cat_only: bool = bool(ap_story_filters.get("major_catastrophes_only", true))
	var ap_start_abs_s: int = int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200)) * maxi(1, spy) if (gd != null and gd.registry != null and gd.registry.has_file(WorldBuilder.HISTORY_FILE)) else -1
	var ap_pacing_helper := preload("res://src/gameplay/session/observer_pacing_helper.gd")
	var ap_catastrophe_types: Dictionary = {}
	var ap_ht_enabled: bool = bool(ap_eff_prefs.get("world_realm_ascension_hoa_than_plus", false))
	var ap_ht_min_realm: int = 4
	var ap_ht_cat_v: Variant = (ap_cat_idx["by_key"] as Dictionary).get("world_realm_ascension_hoa_than_plus", null)
	if ap_ht_cat_v is Dictionary:
		ap_ht_min_realm = int((ap_ht_cat_v as Dictionary).get("min_realm_index", 4))
	var ap_global_uncond_types: Dictionary = {}
	var ap_ht_types: Dictionary = {}
	var ap_era_types: Dictionary = {}
	var ap_npc_types: Dictionary = {}
	var ap_only_betrayal_types: Dictionary = {}
	var ap_only_cast_life_duel: bool = false
	for ap_et_raw in ap_by_type:
		var ap_et: String = ap_et_raw as String if ap_et_raw is String else str(ap_et_raw)
		var ap_cands: Array = ap_by_type[ap_et_raw] as Array
		var has_uncond_g: bool = false
		var has_ht_g: bool = false
		var has_era_g: bool = false
		var has_npc_t: bool = false
		var enabled_npc_keys: Dictionary = {}
		for raw_c in ap_cands:
			var ck_ap: String = str((raw_c as Dictionary).get("key", ""))
			if ck_ap == "world_catastrophe_or_cycle" and not ap_story_prefs.has("world_catastrophe_or_cycle"):
				ap_catastrophe_types[ap_et] = true
			if not bool(ap_eff_prefs.get(ck_ap, false)) or _AP_IGNORE_EMPTY_WL_KEYS.has(ck_ap):
				continue
			if _AP_NPC_TRIGGER_KEYS.has(ck_ap):
				has_npc_t = true
				enabled_npc_keys[ck_ap] = true
			elif ck_ap == "world_realm_ascension_hoa_than_plus":
				has_ht_g = true
			elif ck_ap == "world_era_change":
				has_era_g = true
			elif ck_ap == "great_power_shift" or ck_ap == "era_shift" or ck_ap == "world_catastrophe_or_cycle" or ck_ap == "world_artifact_forged_or_claimed":
				has_uncond_g = true
		if has_uncond_g:
			ap_global_uncond_types[ap_et] = true
		if has_ht_g:
			ap_ht_types[ap_et] = true
		if has_era_g:
			ap_era_types[ap_et] = true
		if has_npc_t:
			ap_npc_types[ap_et] = true
			if not has_uncond_g and not has_ht_g and not has_era_g and enabled_npc_keys.size() == 1:
				if enabled_npc_keys.has("watched_betrayal"):
					ap_only_betrayal_types[ap_et] = true
				elif ap_et == "cast_life" and enabled_npc_keys.has("watched_npc_duel"):
					ap_only_cast_life_duel = true
	var ap_wset_4: Dictionary = (ap_watch_configs[4] as Dictionary)["watch_set"] as Dictionary
	var ap_wset_16: Dictionary = (ap_watch_configs[16] as Dictionary)["watch_set"] as Dictionary
	var realms_n: int = maxi(1, gd.realms().size())
	var final_db_flushed: bool = false
	var money: MoneyLedger = null
	if session.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		money = MoneyLedger.new(session.db, session.player if run_mode == "mortal" else null)
	print("[Gate2] Starting mode=%s seed=%d seasons=%d ratings=%s ratings_bg=%s backend=%s build=%s (worldgen=%.2fs, bootstrap_arcs=%d)" % [
		run_mode, seed_v, seasons, str(ratings_on), str(ratings_bg), _backend_kind(), _build_kind(), worldgen_s, boot_active.size()
	])

	for s_i in range(1, seasons + 1):
		if run_mode == "mortal" and not session.is_observer_mode():
			_drain_mortal_pending(session)
			if session.life_over:
				if _try_mortal_succession(session, mortal_diag):
					mortal_successions += 1
				else:
					var obs_tr: Dictionary = session.enter_observer_mode("post_death")
					if not bool(obs_tr.get("ok", false)):
						printerr("ERROR: mortal post_death transition failed at s=%d: %s" % [s_i, str(obs_tr)])
						return 1
			if not session.is_observer_mode():
				_maybe_adopt_mortal_heir(gd, session, mortal_diag)
		var cur_pr_ver: int = session.db.places_version()
		if cur_pr_ver != cached_pr_ver:
			var pr_idx_d: Dictionary = _build_place_region_index(session.db)
			cached_pr_map = pr_idx_d["pr_map"] as Dictionary
			cached_place_to_ridx = pr_idx_d["place_to_ridx"] as Dictionary
			cached_ridx_to_rid = pr_idx_d["ridx_to_rid"] as PackedStringArray
			want_by_ridx.resize(cached_ridx_to_rid.size())
			cached_pr_ver = cur_pr_ver
		var cur_mkt_cnt: int = session.db.count(WorldEconomy.TABLE)
		if cur_mkt_cnt != cached_mkt_cnt:
			cached_markets = WorldEconomy._sorted_markets(session.db)
			cached_pool_keys.resize(cached_markets.size())
			cached_mkt_sids.resize(cached_markets.size())
			for mi in cached_markets.size():
				var msid_c: String = str(cached_markets[mi].sect_id)
				cached_mkt_sids[mi] = msid_c
				cached_pool_keys[mi] = "pool:" + msid_c
			cached_mkt_cnt = cur_mkt_cnt
		var want_cache_for_s: Variant = (
			cached_want_by_region
			if (run_mode != "mortal" and cached_want_by_region is Dictionary and cached_want_pr_ver == cur_pr_ver)
			else null
		)
		var mission_est: Dictionary = _pre_tick_mission_est(gd, session.db, money, cached_pr_map, cached_econ_cfg, want_cache_for_s, cached_markets)
		var ev_next_before: int = session.db.next_id_of("events")
		var pre_tick_alive_16: Dictionary = {}
		var pre_people_tbl: Dictionary = session.db.table_view("people")
		for wpid_pre in tracked_cast_16:
			var wpv: Variant = pre_people_tbl.get(wpid_pre, null)
			if wpv is Dictionary and bool((wpv as Dictionary).get("alive", false)):
				pre_tick_alive_16[wpid_pre] = true
		for wc_pre in _AP_WATCH_NONZERO:
			var wset_pre: Dictionary = (ap_watch_configs[wc_pre] as Dictionary)["watch_set"] as Dictionary
			for wp_pre in wset_pre:
				if not pre_tick_alive_16.has(wp_pre):
					var wpv2: Variant = pre_people_tbl.get(wp_pre, null)
					if wpv2 is Dictionary and bool((wpv2 as Dictionary).get("alive", false)):
						pre_tick_alive_16[wp_pre] = true

		var step_prof: Dictionary = {}
		session.ticker.profile_us = step_prof
		var t_obs0: int = Time.get_ticks_usec()
		var step_res: Dictionary
		if run_mode == "mortal" and not session.is_observer_mode():
			var pre_si: int = session.season_index()
			step_res = _choose_mortal_season_action(gd, session)
			if session.season_index() == pre_si:
				_drain_mortal_pending(session)
				if session.life_over:
					if _try_mortal_succession(session, mortal_diag):
						mortal_successions += 1
						step_res = {"ok": true}
					else:
						var obs_tr2: Dictionary = session.enter_observer_mode("post_death")
						if bool(obs_tr2.get("ok", false)):
							step_res = session.observer_step("10x", {"preset": "quiet"}, {})
							mortal_post_death_observer_seasons += 1
				else:
					step_res = _choose_mortal_season_action(gd, session)
					if bool(step_res.get("ok", false)):
						mortal_seasons_played += 1
			else:
				mortal_seasons_played += 1
		else:
			step_res = session.observer_step("10x", {"preset": "quiet"}, {})
			if run_mode == "mortal":
				mortal_post_death_observer_seasons += 1
		var obs_us: int = Time.get_ticks_usec() - t_obs0
		session.ticker.profile_us = null

		if not bool(step_res.get("ok", false)):
			printerr("ERROR: step (%s) failed at s=%d: %s" % [run_mode, s_i, str(step_res)])
			return 1

		var tick_us_s: int = int(step_prof.get("TOTAL", 0))
		ticker_us_total += tick_us_s
		obs_other_us_total += maxi(0, obs_us - tick_us_s)
		obs_step_wall_ms.append(float(obs_us) / 1000.0)
		for k in _TICK_STEPS:
			(step_samples[k] as Array).append(float(int(step_prof.get(k, 0))) / 1000.0)

		var td: Dictionary = session.ticker.last_s8_3_timing
		var ev_ms: float = float(td.get("eval_ms", float(int(step_prof.get("S8_3_eval_us", 0))) / 1000.0))
		var tr_ms: float = float(td.get("travel_ms", float(int(step_prof.get("S8_3_travel_us", 0))) / 1000.0))
		var co_ms: float = float(td.get("coloc_ms", float(int(step_prof.get("S8_3_coloc_us", 0))) / 1000.0))
		var ar_ms: float = float(td.get("arcs_ms", float(int(step_prof.get("S8_3_arcs_us", 0))) / 1000.0))
		var ms_ms: float = float(td.get("milestones_ms", 0.0))
		var tot_s83: float = float(int(step_prof.get("S8_3_agency", 0))) / 1000.0
		if tot_s83 <= 0.0:
			tot_s83 = float(td.get("total_s8_3_ms", ev_ms + tr_ms + co_ms + ar_ms + ms_ms))
		s8_3_eval_ms.append(ev_ms)
		s8_3_travel_ms.append(tr_ms)
		s8_3_coloc_ms.append(co_ms)
		s8_3_arcs_ms.append(ar_ms)
		s8_3_milestones_ms.append(ms_ms)
		s8_3_total_ms.append(tot_s83)

		agency_arrivals_total += int(td.get("arrived_count", 0))
		agency_encounters_total += int(td.get("encounters", 0))
		agency_duels_total += int(td.get("duels", 0))
		agency_deaths_total += int(td.get("deaths", 0))
		milestones_started_total += int(td.get("milestones_started", 0))
		milestones_resolved_total += int(td.get("milestones_resolved", 0))

		# MoneyLedger conservation check every season (strictly read-only when books already exist).
		# Re-bind in mortal mode after stepping so mid-step succession or post_death transition
		# reads the live `session.player` purse rather than the dead predecessor (`#195`).
		var g_abs: float = 0.0
		if session.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
			if run_mode == "mortal" or money == null:
				money = MoneyLedger.new(session.db, session.player if not session.is_observer_mode() else null)
			var sc: Dictionary = money.season_check()
			g_abs = absf(float(sc.get("gap", 0.0)))
		gap_max_abs = maxf(gap_max_abs, g_abs)
		if g_abs >= 1e-5:
			gap_gt_1e5_seasons += 1

		# Pool cover check every season
		if not mission_est.is_empty():
			var post_mkt_cnt: int = session.db.count(WorldEconomy.TABLE)
			if post_mkt_cnt != cached_mkt_cnt:
				cached_markets = WorldEconomy._sorted_markets(session.db)
				cached_pool_keys.resize(cached_markets.size())
				cached_mkt_sids.resize(cached_markets.size())
				for mi_p in cached_markets.size():
					var msid_cp: String = str(cached_markets[mi_p].sect_id)
					cached_mkt_sids[mi_p] = msid_cp
					cached_pool_keys[mi_p] = "pool:" + msid_cp
				cached_mkt_cnt = post_mkt_cnt
			for mi_cov in cached_mkt_sids.size():
				var m_cash: float = float(mission_est.get(cached_mkt_sids[mi_cov], 0.0))
				if m_cash > 1e-6:
					var cov: float = float(session.db.peek_record(MoneyLedger.TABLE, cached_pool_keys[mi_cov]).get("balance", 0.0)) / m_cash
					pool_min_cover = minf(pool_min_cover, cov)
					if cov < 2.0 - 1e-6:
						pool_below_2s_count += 1

		# Inspect newly emitted events for arc closures, ghost text, and watched-cast turns.
		var abs_s: int = session.season_index()
		var ev_next_after: int = session.db.next_id_of("events")
		var ev_tbl: Dictionary = session.db.table_view("events")
		var post_people_tbl: Dictionary = session.db.table_view("people")
		var ap_ev_0: Array = []
		var ap_ev_4: Array = []
		var ap_ev_16: Array = []
		var ap_link_evs: Array = []
		var ap_has_duel_0: bool = false
		var ap_has_duel_4: bool = false
		var ap_has_duel_16: bool = false
		for eid_n in range(ev_next_before, ev_next_after):
			var eid: String = "e%d" % eid_n
			var ev_v: Variant = ev_tbl.get(eid, null)
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var etype_v: Variant = ev.get("type", "")
			var etype: String = etype_v as String if etype_v is String else str(etype_v)
			var data_v: Variant = ev.get("data", null)
			var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
			if _AP_DUEL_LINK_TYPES.has(etype):
				ap_link_evs.append(ev)
			var ap_is_global: bool = false
			if ap_global_uncond_types.has(etype):
				if etype == "great_power_shift":
					var gp_k_raw: String = str(data_d.get("kind", data_d.get("shift_kind", ""))).strip_edges().to_lower()
					if gp_k_raw == "":
						var gp_pv: Variant = data_d.get("prose", null)
						if gp_pv is Dictionary and (gp_pv as Dictionary).get("slots") is Dictionary:
							gp_k_raw = str(((gp_pv as Dictionary)["slots"] as Dictionary).get("kind", "")).strip_edges().to_lower()
					ap_is_global = (
						bool(data_d.get("is_major", false))
						or bool(data_d.get("is_hegemon_change", false))
						or gp_k_raw in ["hegemon_changed", "hegemon_change", "sect_shattered", "sect_schism"]
					)
				elif etype == "divine_intervention":
					ap_is_global = ap_catastrophe_enabled and str(data_d.get("op", "")) == "trigger_world_cycle"
				else:
					ap_is_global = true
			if not ap_is_global and ap_ht_enabled and ap_ht_types.has(etype):
				if etype == "player_ascended":
					ap_is_global = true
				elif etype != "divine_intervention" or str(data_d.get("op", "")) == "advance_realm":
					if _ap_ev_realm_index(ev, data_d, post_people_tbl) >= ap_ht_min_realm:
						ap_is_global = true
			if not ap_is_global and ap_era_enabled:
				if ap_era_types.has(etype):
					ap_is_global = (not ap_real_era_shift_only) or GameSession._is_real_dynamic_age_shift(etype, data_d)
				elif data_d.has("world_eras") and GameSession._has_world_eras_payload(data_d):
					ap_is_global = (not ap_real_era_shift_only) or GameSession._is_real_dynamic_age_shift(etype, data_d)
			if ap_is_global:
				var is_dt_g: bool = _AP_DUEL_CHECK_TYPES.has(etype)
				ap_ev_0.append(ev)
				ap_ev_4.append(ev)
				ap_ev_16.append(ev)
				if is_dt_g:
					ap_has_duel_0 = true
					ap_has_duel_4 = true
					ap_has_duel_16 = true
			else:
				var added_drought_cat_4: bool = false
				if not ap_catastrophe_enabled and ap_catastrophe_types.has(etype) and ((not ap_major_cat_only) or GameSession._is_major_story_catastrophe(etype, data_d, ap_story_filters)):
					var is_dt_dc: bool = _AP_DUEL_CHECK_TYPES.has(etype)
					if ap_pacing_helper.allows_zero_drought_catastrophe(true, ap_story_prefs, 0, "world_catastrophe_or_cycle", abs_s, int((ap_watch_configs[0] as Dictionary)["last_pause_season"]), ap_story_filters, ap_start_abs_s):
						ap_ev_0.append(ev)
						if is_dt_dc:
							ap_has_duel_0 = true
					if ap_pacing_helper.allows_zero_drought_catastrophe(true, ap_story_prefs, 4, "world_catastrophe_or_cycle", abs_s, int((ap_watch_configs[4] as Dictionary)["last_pause_season"]), ap_story_filters, ap_start_abs_s):
						ap_ev_4.append(ev)
						added_drought_cat_4 = true
						if is_dt_dc:
							ap_has_duel_4 = true
				if ap_npc_types.has(etype):
					var ap_npc_ok: bool = true
					if etype == "divine_intervention" and str(data_d.get("op", "")) != "advance_realm":
						ap_npc_ok = false
					elif ap_only_betrayal_types.has(etype):
						if etype == "tie_end":
							var br_v: Variant = data_d.get("reason", data_d.get("end_reason", ""))
							var br_s: String = (br_v as String if br_v is String else str(br_v)).strip_edges().to_lower()
							var bt_v: Variant = data_d.get("text_key", "")
							var bt_s: String = (bt_v as String if bt_v is String else str(bt_v)).strip_edges().to_lower()
							ap_npc_ok = (
								br_s == "betrayed" or br_s == "betrayal"
								or bool(data_d.get("betrayed", false))
								or bt_s.ends_with(".betrayed") or bt_s.ends_with(".betrayal")
							)
						elif etype == "npc_agency":
							var na_pv: Variant = data_d.get("prose", null)
							var na_pd: Dictionary = na_pv as Dictionary if na_pv is Dictionary else {}
							var na_cid: String = str(na_pd.get("comp_id", "")).strip_edges().to_lower()
							var na_sv: Variant = na_pd.get("slots", null)
							var na_sd: Dictionary = na_sv as Dictionary if na_sv is Dictionary else {}
							var na_out: String = str(na_sd.get("outcome", data_d.get("outcome", ""))).strip_edges().to_lower()
							var na_kind: String = str(data_d.get("kind", "")).strip_edges().to_lower()
							ap_npc_ok = (
								(na_cid == "coloc_betrayal" and na_out == "betrayal")
								or (na_kind == "coloc_betrayal" and (na_out == "" or na_out == "betrayal"))
							)
					elif ap_only_cast_life_duel and etype == "cast_life":
						var cl_cat: String = str(data_d.get("category", ""))
						var cl_out: String = str(data_d.get("outcome", "")).to_lower()
						ap_npc_ok = (
							cl_cat == "war"
							or cl_out.contains("duel")
							or bool(data_d.get("duel", false))
							or str(data_d.get("replay_id", "")) != ""
						)
					if ap_npc_ok:
						var wmask: int = _ap_ev_watch_mask(ev, data_d, ap_wset_4, ap_wset_16)
						if wmask != 0:
							var is_dt_n: bool = _AP_DUEL_CHECK_TYPES.has(etype)
							if (wmask & 1) != 0 and not added_drought_cat_4:
								ap_ev_4.append(ev)
								if is_dt_n:
									ap_has_duel_4 = true
							if (wmask & 2) != 0:
								ap_ev_16.append(ev)
								if is_dt_n:
									ap_has_duel_16 = true
			if etype == "sect_war" or etype == "war_declared":
				wars_declared_total += 1
			elif _WAR_END_EVENT_TYPES.has(etype):
				wars_ended_total += 1
				if session.year >= 1350:
					y1350_war_ended_count += 1
			elif etype == "tick_death" or etype == "tick_duel_kill" or etype == "npc_agency_death":
				deaths_total += 1
				var ht_vpid: String = ""
				if _extract_ev_realm_index(ev) == 4:
					var ppl_d: Array = Array(ev.get("people", [])) if ev.get("people") is Array else []
					ht_vpid = str(data_d.get("victim_id", data_d.get("target_id", ppl_d[0] if not ppl_d.is_empty() else eid)))
				else:
					var vid_cand: String = str(data_d.get("victim_id", data_d.get("target_id", ""))).strip_edges()
					if vid_cand == "" and ev.get("people") is Array and not (ev["people"] as Array).is_empty():
						vid_cand = str((ev["people"] as Array)[0] if etype != "tick_duel_kill" else (ev["people"] as Array)[mini(1, (ev["people"] as Array).size() - 1)])
					if vid_cand != "":
						var vrec_ht: Dictionary = session.db.peek_record("people", vid_cand)
						if not vrec_ht.is_empty() and int(vrec_ht.get("realm_index", 0)) == 4 and not bool(vrec_ht.get("alive", true)):
							ht_vpid = vid_cand
				if ht_vpid != "" and not seen_ht_dead_pids.has(ht_vpid):
					seen_ht_dead_pids[ht_vpid] = true
					ht_deaths_total += 1
			elif etype == "ht_fallen" or etype == "hoa_than_fall":
				var htf_pid: String = str(data_d.get("person_id", eid))
				if not seen_ht_dead_pids.has(htf_pid):
					seen_ht_dead_pids[htf_pid] = true
					ht_deaths_total += 1
			elif etype == "ht_ascended":
				var hta_pid: String = _extract_ht_ascension_pid(ev, eid)
				if not seen_ht_asc_pids.has(hta_pid):
					seen_ht_asc_pids[hta_pid] = true
					ht_ascensions_total += 1
			elif etype == "ruin_formed":
				permanent_ruins_formed_events_total += 1
				if bool(data_d.get("deepened", false)):
					permanent_ruins_deepened_total += 1
				else:
					var rf_id: String = str(data_d.get("ruin_id", eid))
					if rf_id != "" and not seen_ruin_ids_formed.has(rf_id):
						seen_ruin_ids_formed[rf_id] = true
			elif etype == "tick_breakthrough" or etype == "realm_breakthrough" or etype == "breakthrough":
				breakthroughs_total += 1
				if _is_ht_ascension_event(ev):
					var bt_pid: String = _extract_ht_ascension_pid(ev, eid)
					if not seen_ht_asc_pids.has(bt_pid):
						seen_ht_asc_pids[bt_pid] = true
						ht_ascensions_total += 1
			var is_arc_ev: bool = etype.begins_with("arc_")
			var swe_v: Variant = data_d.get("scripted_event_id", null)
			var is_swe_ev: bool = swe_v != null and ((swe_v as String) != "" if swe_v is String else str(swe_v) != "")
			var is_cl_ev: bool = bool(data_d.get("cast_life", false))

			if is_arc_ev:
				arc_events_checked += 1
				var rfam: String = str(data_d.get("family", ""))
				if etype == "arc_climax":
					arc_climax_total += 1
					arc_climax_by_family[rfam] = int(arc_climax_by_family.get(rfam, 0)) + 1
				if etype == "arc_resolved" or etype == "arc_climax":
					var r_arc_id: String = str(data_d.get("arc_id", ""))
					if r_arc_id == "" or not resolved_arc_ids.has(r_arc_id):
						if r_arc_id != "":
							resolved_arc_ids[r_arc_id] = true
						resolved_total += 1
						resolved_by_family[rfam] = int(resolved_by_family.get(rfam, 0)) + 1
						var ra: String = str(data_d.get("a", ""))
						var rb: String = str(data_d.get("b", ""))
						if ra != "" and rb != "":
							pair_last_closed_season[_pair_key(ra, rb)] = abs_s
						elif r_arc_id != "" and arcs_seen.has(r_arc_id):
							var meta_r: Dictionary = arcs_seen[r_arc_id] as Dictionary
							pair_last_closed_season[_pair_key(str(meta_r["lead_a"]), str(meta_r["lead_b"]))] = abs_s
				elif etype == "arc_fallback_resolved":
					fallback_total += 1
					var fbr: String = str(data_d.get("fallback_reason", "unknown"))
					fallback_by_reason[fbr] = int(fallback_by_reason.get(fbr, 0)) + 1
					var f_arc_id: String = str(data_d.get("arc_id", ""))
					if arcs_seen.has(f_arc_id):
						var meta_f: Dictionary = arcs_seen[f_arc_id] as Dictionary
						pair_last_closed_season[_pair_key(str(meta_f["lead_a"]), str(meta_f["lead_b"]))] = abs_s
				if etype == "arc_duel" or bool(data_d.get("has_duel", false)):
					arc_duels_total += 1
			if is_swe_ev:
				scripted_events_checked += 1
			if is_cl_ev:
				cast_life_events_checked += 1

			if is_arc_ev or is_swe_ev or is_cl_ev:
				var issues: Array = _check_ghost_text(ev, loc_en, loc_vi, token_re, ghost_shape_cache, ghost_cache_stats, etype, data_v)
				if not issues.is_empty():
					ghost_text_violations += issues.size()
					for iss in issues:
						if ghost_text_samples.size() < 12:
							ghost_text_samples.append(iss)

			if etype == "trait_shift":
				trait_shifts_total += 1
			var p_meta_v: Variant = data_d.get("prose", null)
			var p_meta: Dictionary = p_meta_v as Dictionary if p_meta_v is Dictionary else {}
			if p_meta.is_empty():
				var top_p_v: Variant = ev.get("prose", null)
				if top_p_v is Dictionary:
					p_meta = top_p_v as Dictionary
			var p_cid_v: Variant = p_meta.get("comp_id", "") if not p_meta.is_empty() else ""
			var p_cid: String = p_cid_v as String if p_cid_v is String else str(p_cid_v)
			var has_prose_payload: bool = not p_cid.is_empty() and ((p_cid.unicode_at(0) > 32 and p_cid.unicode_at(0) < 127) or not p_cid.strip_edges().is_empty())
			if has_prose_payload:
				prose_by_comp_id[p_cid] = int(prose_by_comp_id.get(p_cid, 0)) + 1
				var bi_res: Dictionary = _ProseComposerBatch.compose_bilingual_with_masks(loc_en, loc_vi, ev, session.db)
				var en_h_v: Variant = bi_res.get("en", "")
				var en_h: String = en_h_v as String if en_h_v is String else str(en_h_v)
				var vi_h_v: Variant = bi_res.get("vi", "")
				var vi_h: String = vi_h_v as String if vi_h_v is String else str(vi_h_v)
				var men_h_v: Variant = bi_res.get("masked_en", "")
				var masked_en_h: String = men_h_v as String if men_h_v is String else str(men_h_v)
				var mvi_h_v: Variant = bi_res.get("masked_vi", "")
				var masked_vi_h: String = mvi_h_v as String if mvi_h_v is String else str(mvi_h_v)
				prose_corpus_en.append(en_h)
				prose_corpus_vi.append(vi_h)
				prose_masked_en.append(masked_en_h)
				prose_masked_vi.append(masked_vi_h)
				if en_h == vi_h or en_h.is_empty() or vi_h.is_empty():
					prose_switch_failures += 1
				var en_hyg: String = _check_prose_line_hygiene(en_h, token_re, raw_id_re)
				var vi_hyg: String = _check_prose_line_hygiene(vi_h, token_re, raw_id_re)
				if en_hyg != "":
					prose_hygiene_violations += 1
					if prose_hygiene_samples.size() < 12:
						prose_hygiene_samples.append({"eid": eid, "comp_id": p_cid, "locale": "en", "reason": en_hyg, "text": en_h.left(140)})
				if vi_hyg != "":
					prose_hygiene_violations += 1
					if prose_hygiene_samples.size() < 12:
						prose_hygiene_samples.append({"eid": eid, "comp_id": p_cid, "locale": "vi", "reason": vi_hyg, "text": vi_h.left(140)})
				var pre_names_pair: Array = (
					_resolve_prose_place_sect_names(ev, session.db, prose_place_name_cache, prose_sect_name_cache, data_d, p_meta.get("slots", null))
					if (p_cid != "ruin_formed" and p_cid != "great_power_shift")
					else ["", ""]
				)
				var en_gl: String = _check_prose_grammar_lint(en_h, "en", p_cid, ev, session.db, masked_en_h, prose_place_name_cache, prose_sect_name_cache, pre_names_pair)
				var vi_gl: String = _check_prose_grammar_lint(vi_h, "vi", p_cid, ev, session.db, masked_vi_h, prose_place_name_cache, prose_sect_name_cache, pre_names_pair)
				if en_gl != "":
					prose_grammar_lint_violations += 1
					if en_gl.begins_with("double_"):
						prose_double_location_violations += 1
					if prose_grammar_lint_samples.size() < 12:
						prose_grammar_lint_samples.append({"eid": eid, "comp_id": p_cid, "locale": "en", "reason": en_gl, "text": en_h.left(140)})
				if vi_gl != "":
					prose_grammar_lint_violations += 1
					if vi_gl.begins_with("vi_bare_particle"):
						prose_bare_particle_violations += 1
					elif vi_gl.begins_with("double_"):
						prose_double_location_violations += 1
					if prose_grammar_lint_samples.size() < 12:
						prose_grammar_lint_samples.append({"eid": eid, "comp_id": p_cid, "locale": "vi", "reason": vi_gl, "text": vi_h.left(140)})
				if session.year >= 1350 and p_cid != "milestone_intent":
					y1350_hl_seen += 1
					var hl_entry := {
						"eid": eid,
						"year": session.year,
						"season": session.season,
						"type": etype,
						"comp_id": p_cid,
						"en": en_h,
						"vi": vi_h,
					}
					if y1350_headline_samples.size() < hl_sample_cap:
						y1350_headline_samples.append(hl_entry)
					else:
						var pick_slot: int = hl_rng.randi_range(0, y1350_hl_seen - 1)
						if pick_slot < hl_sample_cap:
							y1350_headline_samples[pick_slot] = hl_entry

			# Read-only watched-cast life-beat tracking (AC-NA-17: arc outcomes, milestone outcomes
			# [excluding silent milestone_intent], major duels [lethal/upset], breakthroughs, marriages, sect office, ruins).
			var is_major_coloc_duel: bool = etype == "coloc_duel" and (bool(data_d.get("lethal", false)) or bool(data_d.get("upset", false)))
			var is_meaningful: bool = (
				(is_swe_ev or is_cl_ev or is_major_coloc_duel or _LIFE_BEAT_EVENT_TYPES.has(etype))
				and etype != "milestone_intent"
				and etype != "arc_seeded"
			)
			if is_meaningful:
				var ppl_v: Variant = ev.get("people", null)
				if ppl_v is Array:
					for raw_pid in ppl_v as Array:
						var pid_s: String = raw_pid as String if raw_pid is String else str(raw_pid)
						if tracked_cast_16.has(pid_s):
							# Guard against post-death memorial/scripted references (e.g. p1 s=5300).
							if pre_tick_alive_16.has(pid_s):
								cast16_beat_types[etype] = int(cast16_beat_types.get(etype, 0)) + 1
								var arr: Array = tracked_cast_turns[pid_s] as Array
								if arr.is_empty() or int(arr[arr.size() - 1]) != abs_s:
									arr.append(abs_s)
							else:
								ignored_post_death_beats += 1
						if all_cast_turns.has(pid_s):
							var pre_cp: Variant = pre_people_tbl.get(pid_s, null)
							var alive_pre_all: bool = pre_cp is Dictionary and bool((pre_cp as Dictionary).get("alive", false))
							if alive_pre_all:
								var arr_all: Array = all_cast_turns[pid_s] as Array
								if arr_all.is_empty() or int(arr_all[arr_all.size() - 1]) != abs_s:
									arr_all.append(abs_s)

		# Pre-check dead auto-watched slots (`4` & `16`) before running the auto-pause audit so
		# watch counts with zero matching events AND zero dead watched slots skip `_collect_observer_auto_pause`.
		var dead_slots_by_wc: Dictionary = {}
		var any_dead_rf: bool = false
		for wc_rf_chk in _AP_WATCH_NONZERO:
			var apc_rf_chk: Dictionary = ap_watch_configs[wc_rf_chk] as Dictionary
			var wlist_rf_chk: Array = (apc_rf_chk["override"] as Dictionary)["watchlist_npcs"] as Array
			var dead_slots_chk: Array[int] = []
			for li_chk in wlist_rf_chk.size():
				var wpid_rf_chk: String = str((wlist_rf_chk[li_chk] as Dictionary).get("pid", ""))
				var wrec_rf_chk: Variant = post_people_tbl.get(wpid_rf_chk, null)
				if not (wrec_rf_chk is Dictionary) or not bool((wrec_rf_chk as Dictionary).get("alive", false)):
					dead_slots_chk.append(li_chk)
			if not dead_slots_chk.is_empty():
				dead_slots_by_wc[wc_rf_chk] = dead_slots_chk
				any_dead_rf = true

		# Read-only default-toggle ("story") Observer auto-pause audit for 0, 4, and 16 watched cast members.
		# Save/restore live cooldown fields on `session` so every watch-count audit uses real per-trigger
		# cooldowns without mutating live simulation or save/reload state.
		var need_any_ap_call: bool = (
			not ap_ev_0.is_empty()
			or not ap_ev_4.is_empty()
			or not ap_ev_16.is_empty()
			or any_dead_rf
		)
		if need_any_ap_call:
			var saved_ap_last_s: int = session._last_story_auto_pause_season
			var saved_ap_last_trig: Dictionary = session._last_story_trigger_pause_season.duplicate(false)
			for wc_k in _AP_WATCH_COUNTS:
				var ap_ev_wc: Array = ap_ev_0 if wc_k == 0 else (ap_ev_4 if wc_k == 4 else ap_ev_16)
				var has_dead_wc: bool = dead_slots_by_wc.has(wc_k)
				if ap_ev_wc.is_empty() and not has_dead_wc:
					continue
				var apc: Dictionary = ap_watch_configs[wc_k] as Dictionary
				var pre_alive_wc: Dictionary = {}
				if has_dead_wc:
					var wset_wc: Dictionary = apc["watch_set"] as Dictionary
					for wp_k in wset_wc:
						if pre_tick_alive_16.has(wp_k):
							pre_alive_wc[wp_k] = true
				var ap_call_evs: Array = ap_ev_wc
				var ap_has_duel_wc: bool = ap_has_duel_0 if wc_k == 0 else (ap_has_duel_4 if wc_k == 4 else ap_has_duel_16)
				if ap_has_duel_wc and not ap_link_evs.is_empty():
					var seen_ap_ids: Dictionary = {}
					for raw_ae in ap_ev_wc:
						var ae_id_v: Variant = (raw_ae as Dictionary).get("id", "")
						var ae_id: String = ae_id_v as String if ae_id_v is String else str(ae_id_v)
						if ae_id != "":
							seen_ap_ids[ae_id] = true
					var extra_added: bool = false
					for raw_le in ap_link_evs:
						var le_id_v: Variant = (raw_le as Dictionary).get("id", "")
						var le_id: String = le_id_v as String if le_id_v is String else str(le_id_v)
						if le_id != "" and not seen_ap_ids.has(le_id):
							if not extra_added:
								ap_call_evs = ap_ev_wc.duplicate()
								extra_added = true
							seen_ap_ids[le_id] = true
							ap_call_evs.append(raw_le)
				session._last_story_auto_pause_season = int(apc["last_pause_season"])
				session._last_story_trigger_pause_season = (apc["last_trigger_season"] as Dictionary).duplicate(false)
				var ap_eval: Dictionary = session._collect_observer_auto_pause(
					ap_call_evs, ap_story_prefs, ap_empty_run_until, abs_s, pre_alive_wc, apc["override"] as Dictionary
				)
				if bool(ap_eval.get("pause_triggered", false)):
					var ap_has_non_ru: bool = false
					for raw_ap_mr in Array(ap_eval.get("all_matches", [])):
						if raw_ap_mr is Dictionary and str((raw_ap_mr as Dictionary).get("trigger_key", "")) != "run_until_target_reached":
							ap_has_non_ru = true
							break
					if ap_has_non_ru:
						apc["last_pause_season"] = abs_s
						var lts_d: Dictionary = apc["last_trigger_season"] as Dictionary
						for raw_ap_mr2 in Array(ap_eval.get("all_matches", [])):
							if raw_ap_mr2 is Dictionary:
								var ap_tk2: String = str((raw_ap_mr2 as Dictionary).get("trigger_key", ""))
								if ap_tk2 != "" and ap_tk2 != "run_until_target_reached":
									lts_d[ap_tk2] = abs_s
					apc["pauses_total"] = int(apc["pauses_total"]) + 1
					var win_start_y: int = 1200 + maxi(0, (session.year - 1200) / 50) * 50
					var win_key: String = "Y%d_%d" % [win_start_y, win_start_y + 50]
					var wmap: Dictionary = apc["by_50y_window"] as Dictionary
					if not wmap.has(win_key):
						wmap[win_key] = {"pauses": 0, "triggers": 0, "by_trigger_id": {}}
					var wd: Dictionary = wmap[win_key] as Dictionary
					wd["pauses"] = int(wd["pauses"]) + 1
					var wd_by_t: Dictionary = wd["by_trigger_id"] as Dictionary
					var g_by_t: Dictionary = apc["by_trigger_id"] as Dictionary
					var ap_rows: Array = Array(Dictionary(ap_eval.get("pause_banner", {})).get("rows", []))
					for raw_ar in ap_rows:
						if raw_ar is Dictionary:
							var tkey: String = str((raw_ar as Dictionary).get("trigger_key", "unknown"))
							apc["triggers_total"] = int(apc["triggers_total"]) + 1
							g_by_t[tkey] = int(g_by_t.get(tkey, 0)) + 1
							wd["triggers"] = int(wd["triggers"]) + 1
							wd_by_t[tkey] = int(wd_by_t.get(tkey, 0)) + 1
			session._last_story_auto_pause_season = saved_ap_last_s
			session._last_story_trigger_pause_season = saved_ap_last_trig

		# Read-only auto-refill for dead auto-assigned watched slots inside `ap_watch_configs` (4 & 16),
		# mirroring GameSession's auto-refill UI behavior without touching simulation or RNG (`ADR-0002`).
		# Unified single post-tick living-slots pass handles: (1) seasonal KD/NA/HT min-max tracking,
		# (2) auto-refill candidates when any watched slot died, (3) non-milestone annual census bounds
		# (eliminating a second living pass and ~580k `s2_age_of` calls across 193 years), and
		# (4) next season's observer-mode `want_by_region` estimate for `_pre_tick_mission_est`.
		var is_annual: bool = (s_i % spy == 0)
		var is_milestone: bool = is_annual and (s_i == 120 or s_i == 240 or s_i == 400 or s_i == 600 or s_i == 700 or s_i == 800 or s_i == seasons)
		var need_annual_census_scan: bool = is_annual and not is_milestone
		var need_want_by_region: bool = (run_mode != "mortal" and s_i < seasons and econ_pay_rl.size() >= 5)
		var post_pr_ver: int = session.db.places_version()
		if need_want_by_region and post_pr_ver != cached_pr_ver:
			var pr_idx_post: Dictionary = _build_place_region_index(session.db)
			cached_pr_map = pr_idx_post["pr_map"] as Dictionary
			cached_place_to_ridx = pr_idx_post["place_to_ridx"] as Dictionary
			cached_ridx_to_rid = pr_idx_post["ridx_to_rid"] as PackedStringArray
			want_by_ridx.resize(cached_ridx_to_rid.size())
			cached_pr_ver = post_pr_ver
		if need_want_by_region:
			want_by_ridx.fill(0.0)
		var pay0: float = econ_pay_rl[0] if need_want_by_region else 0.0
		var pay1: float = econ_pay_rl[1] if need_want_by_region else 0.0
		var pay2: float = econ_pay_rl[2] if need_want_by_region else 0.0
		var pay3: float = econ_pay_rl[3] if need_want_by_region else 0.0
		var pay4: float = econ_pay_rl[4] if need_want_by_region else 0.0
		var s_kd_cnt: int = 0
		var s_na_cnt: int = 0
		var s_ht_cnt: int = 0
		var s_living_np_cnt: int = 0
		var s_na_np_cnt: int = 0
		var s_ht_np_cnt: int = 0
		var post_living_slots: PackedInt32Array = session.db.ensure_living_slots()
		var post_slot_recs: Array = session.db.slot_records_view()
		var live_cast_cands_rf: Array[String] = []
		for sl_post in post_living_slots:
			var raw_lp_s: Variant = post_slot_recs[sl_post]
			if not (raw_lp_s is Dictionary):
				continue
			var pd_s: Dictionary = raw_lp_s as Dictionary
			if not bool(pd_s.get("alive", false)) or bool(pd_s.get("is_beast", false)):
				continue
			var rl_s: int = int(pd_s.get("realm_index", 0))
			if rl_s == 2:
				s_kd_cnt += 1
			elif rl_s == 3:
				s_na_cnt += 1
			elif rl_s == 4:
				s_ht_cnt += 1
			var is_pl_s: bool = bool(pd_s.get("is_player", false))
			if not is_pl_s:
				if need_annual_census_scan:
					s_living_np_cnt += 1
					var rl_cl: int = clampi(rl_s, 0, realms_n - 1)
					if rl_cl == 3:
						s_na_np_cnt += 1
					elif rl_cl == 4:
						s_ht_np_cnt += 1
				if need_want_by_region:
					var loc_v_s: Variant = pd_s.get("location_id", "")
					var loc_k_s: String = loc_v_s as String if loc_v_s is String else str(loc_v_s)
					var ridx_s: int = int(cached_place_to_ridx.get(loc_k_s, 0))
					var add_pay: float = pay0 if rl_s <= 0 else (pay1 if rl_s == 1 else (pay2 if rl_s == 2 else (pay3 if rl_s == 3 else pay4)))
					want_by_ridx[ridx_s] += add_pay
				if any_dead_rf:
					var lpid_s: String = str(pd_s.get("id", ""))
					if lpid_s != "" and str(pd_s.get("cast_key", "")).strip_edges() != "":
						live_cast_cands_rf.append(lpid_s)
		if need_want_by_region:
			var next_want_by_region: Dictionary = {}
			for ri_w in cached_ridx_to_rid.size():
				var wv: float = want_by_ridx[ri_w]
				if wv != 0.0:
					next_want_by_region[cached_ridx_to_rid[ri_w]] = wv
			cached_want_by_region = next_want_by_region
			cached_want_pr_ver = post_pr_ver
		if any_dead_rf:
			live_cast_cands_rf.sort()
			for wc_rf in _AP_WATCH_NONZERO:
				if not dead_slots_by_wc.has(wc_rf):
					continue
				var dead_slots: Array = dead_slots_by_wc[wc_rf] as Array
				var apc_rf: Dictionary = ap_watch_configs[wc_rf] as Dictionary
				var wset_rf: Dictionary = apc_rf["watch_set"] as Dictionary
				var ov_rf: Dictionary = apc_rf["override"] as Dictionary
				var wlist_rf: Array = ov_rf["watchlist_npcs"] as Array
				var used_rf: Dictionary = wset_rf.duplicate()
				var cand_cursor: int = 0
				for slot_i_v in dead_slots:
					var slot_i: int = int(slot_i_v)
					var old_pid: String = str((wlist_rf[slot_i] as Dictionary).get("pid", ""))
					var repl_pid: String = ""
					# 1. Prefer living heir/disciple/tie partner of the deceased auto-watched character.
					if old_pid != "":
						for raw_t_rf in session.db.ties_of_any(old_pid):
							if raw_t_rf is Dictionary:
								var td_rf: Dictionary = raw_t_rf as Dictionary
								var o_rf: String = str(td_rf.get("b", "")) if str(td_rf.get("a", "")) == old_pid else str(td_rf.get("a", ""))
								if o_rf != "" and not used_rf.has(o_rf):
									var o_rec_rf: Variant = post_people_tbl.get(o_rf, null)
									if o_rec_rf is Dictionary and bool((o_rec_rf as Dictionary).get("alive", false)) and not bool((o_rec_rf as Dictionary).get("is_beast", false)):
										repl_pid = o_rf
										break
					# 2. Fallback to next deterministic living un-watched special cast member.
					while repl_pid == "" and cand_cursor < live_cast_cands_rf.size():
						var cand_pid: String = live_cast_cands_rf[cand_cursor]
						cand_cursor += 1
						if not used_rf.has(cand_pid):
							repl_pid = cand_pid
					if repl_pid != "":
						wset_rf.erase(old_pid)
						wset_rf[repl_pid] = true
						used_rf[repl_pid] = true
						wlist_rf[slot_i] = {"pid": repl_pid, "star_level": 2}
						apc_rf["auto_refills_count"] = int(apc_rf["auto_refills_count"]) + 1

		# Inspect w_npc_arcs active array & invariants
		var arcs_rec: Dictionary = session.db.npc_arcs()
		var active_arr: Array = arcs_rec.get("active", []) as Array
		var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
		var cnt: int = active_arr.size()
		active_counts.append(cnt)
		if cnt < 60:
			below_60_seasons += 1
			cur_below_60_streak += 1
			max_below_60_streak = maxi(max_below_60_streak, cur_below_60_streak)
		else:
			cur_below_60_streak = 0
		if cnt > 80:
			invariant_violations += 1

		var seen_actors_s: Dictionary = {}
		var people_tbl: Dictionary = post_people_tbl
		for raw_arc in active_arr:
			if not (raw_arc is Dictionary):
				invariant_violations += 1
				continue
			var arc: Dictionary = raw_arc as Dictionary
			var aid: String = str(arc.get("arc_id", ""))
			var fam: String = str(arc.get("family", ""))
			active_arc_seasons_by_family[fam] = int(active_arc_seasons_by_family.get(fam, 0)) + 1
			var roles: Dictionary = arc.get("roles", {}) as Dictionary
			var la: String = str(roles.get("lead_a", ""))
			var lb: String = str(roles.get("lead_b", ""))
			if seen_actors_s.has(la) or seen_actors_s.has(lb) or not claims.has(la) or not claims.has(lb):
				invariant_violations += 1
			seen_actors_s[la] = aid
			seen_actors_s[lb] = aid

			if not arcs_seen.has(aid):
				var ss_arc: int = int(arc.get("seeded_season", abs_s))
				seeded_by_family[fam] = int(seeded_by_family.get(fam, 0)) + 1
				distinct_lead_a[la] = true
				distinct_leads_any[la] = true
				distinct_leads_any[lb] = true
				var pk: String = _pair_key(la, lb)
				if pair_last_closed_season.has(pk):
					var delta_c: int = ss_arc - int(pair_last_closed_season[pk])
					if delta_c < 40:
						pair_repeat_lt40_from_close += 1
						if pair_repeat_samples.size() < 10:
							pair_repeat_samples.append({"arc_id": aid, "pair": pk, "delta_from_close": delta_c, "season": ss_arc})
				if pair_last_seeded_season.has(pk):
					var delta_s: int = ss_arc - int(pair_last_seeded_season[pk])
					if delta_s < 40:
						pair_repeat_lt40_from_seed += 1
				pair_last_seeded_season[pk] = ss_arc

				# Flush age for just these two leads to get exact inferred birth year
				session.db.sync_age(la)
				session.db.sync_age(lb)
				var pa: Dictionary = people_tbl.get(la, {}) as Dictionary if people_tbl.get(la, null) is Dictionary else {}
				var pb: Dictionary = people_tbl.get(lb, {}) as Dictionary if people_tbl.get(lb, null) is Dictionary else {}
				var born_a_exp: int = int(pa.get("born_year", -1))
				var born_b_exp: int = int(pb.get("born_year", -1))
				var born_a_inf: int = born_a_exp if born_a_exp >= 0 else (session.year - int(floorf(float(pa.get("age", 16.0)))))
				var born_b_inf: int = born_b_exp if born_b_exp >= 0 else (session.year - int(floorf(float(pb.get("age", 16.0)))))
				arcs_seen[aid] = {
					"family": fam,
					"lead_a": la,
					"lead_b": lb,
					"seeded_season": ss_arc,
					"seeded_year": session.year,
					"bootstrap": false,
					"born_a_explicit": born_a_exp,
					"born_b_explicit": born_b_exp,
					"born_a_inferred": born_a_inf,
					"born_b_inferred": born_b_inf,
				}
				if session.year >= 1350:
					late_arcs_seeded_total += 1
					if born_a_exp >= 1350:
						late_arcs_lead_a_explicit += 1
					if born_a_exp >= 1350 or born_b_exp >= 1350:
						late_arcs_any_explicit += 1
					if born_a_inf >= 1350:
						late_arcs_lead_a_inferred += 1
					if born_a_inf >= 1350 or born_b_inf >= 1350:
						late_arcs_any_inferred += 1
				if session.year >= 1370:
					late1370_arcs_seeded_total += 1
					if born_a_exp >= 1350:
						late1370_arcs_lead_a_explicit += 1
					if born_a_exp >= 1350 or born_b_exp >= 1350:
						late1370_arcs_any_explicit += 1
					if born_a_inf >= 1350:
						late1370_arcs_lead_a_inferred += 1
					if born_a_inf >= 1350 or born_b_inf >= 1350:
						late1370_arcs_any_inferred += 1

		# Track active Great Sect cap invariant every season (`<= 9`, AC-DA-05) without `.values()` alloc.
		var active_greats_s: int = 0
		var sects_tbl_s: Dictionary = session.db.table_view("sects")
		for raw_sid_s in sects_tbl_s:
			var sv_s: Variant = sects_tbl_s[raw_sid_s]
			if sv_s is Dictionary:
				var sd_s: Dictionary = sv_s as Dictionary
				if sd_s.get("status", "") == "active" and sd_s.get("kind", "") == "great":
					active_greats_s += 1
		max_active_great_sects = maxi(max_active_great_sects, active_greats_s)

		# Track true seasonal NA/KD/HT min-max across EVERY season (Cycle 11, folded into post_living pass above).
		na_min = mini(na_min, s_na_cnt)
		na_max = maxi(na_max, s_na_cnt)
		kd_seasonal_min = mini(kd_seasonal_min, s_kd_cnt)
		kd_seasonal_max = maxi(kd_seasonal_max, s_kd_cnt)
		ht_min = mini(ht_min, s_ht_cnt)
		ht_max = maxi(ht_max, s_ht_cnt)

		# Sample census bounds annually; reuse counts folded into `post_living` on non-milestone seasons.
		if is_annual:
			if is_milestone:
				var c_yr: Dictionary = _collect_census(gd, session.db, session.year, true, null)
				living_min = mini(living_min, int(c_yr["living_cultivators"]))
				living_max = maxi(living_max, int(c_yr["living_cultivators"]))
				na_min = mini(na_min, int(c_yr["nguyen_anh"]))
				na_max = maxi(na_max, int(c_yr["nguyen_anh"]))
				var cur_ht: int = int(c_yr["hoa_than"])
				ht_min = mini(ht_min, cur_ht)
				ht_max = maxi(ht_max, cur_ht)
				ht_final = cur_ht
				ht_samples.append(cur_ht)

				var y_key: String = "Y%d" % session.year
				census_samples[y_key] = c_yr
				var cast_alive: int = 0
				for cid in initial_cast_ids:
					var pv_c: Variant = people_tbl.get(cid, null)
					if pv_c is Dictionary and bool((pv_c as Dictionary).get("alive", false)):
						cast_alive += 1
				var fixed_alive: int = 0
				for fid in initial_fixed_ids:
					var pv_f: Variant = people_tbl.get(fid, null)
					if pv_f is Dictionary and bool((pv_f as Dictionary).get("alive", false)):
						fixed_alive += 1
				cast_survival[y_key] = {
					"alive": cast_alive,
					"total": initial_cast_ids.size(),
					"pct": snappedf(100.0 * float(cast_alive) / float(maxi(1, initial_cast_ids.size())), 0.1),
					"fixed_alive": fixed_alive,
					"fixed_total": initial_fixed_ids.size(),
					"fixed_pct": snappedf(100.0 * float(fixed_alive) / float(maxi(1, initial_fixed_ids.size())), 0.1),
				}
			else:
				living_min = mini(living_min, s_living_np_cnt)
				living_max = maxi(living_max, s_living_np_cnt)
				na_min = mini(na_min, s_na_np_cnt)
				na_max = maxi(na_max, s_na_np_cnt)
				ht_min = mini(ht_min, s_ht_np_cnt)
				ht_max = maxi(ht_max, s_ht_np_cnt)
				ht_final = s_ht_np_cnt
				ht_samples.append(s_ht_np_cnt)

		# Save-size & load-time checkpoints (always measure final `seasons` save when `--save-check` is on).
		# Run before `sr_active_splits` / `sr_split_seasons` so overlapping seasons (notably Y200 s=800)
		# reuse the single serialized `doc` for `compute_dict_state_hash` instead of calling `to_dict()` twice.
		var want_final_save: bool = (s_i == seasons and bool(cfg.get("save_check", true)))
		var want_ckpt_now: bool = save_ckpts.has(s_i) or keep_at_map.has(s_i) or want_final_save
		var has_split_end_now: bool = false
		if not sr_active_splits.is_empty():
			for sp_chk in sr_active_splits:
				if s_i == int((sr_active_splits[sp_chk] as Dictionary)["end_season"]):
					has_split_end_now = true
					break
		var want_split_start_now: bool = sr_split_season_set.has(s_i)
		var ckpt_doc_box: Array = []
		if want_ckpt_now:
			var yr_offset: int = int(s_i / spy)
			var ck_key: String = "Y%d_s%d" % [yr_offset, s_i]
			var keep_dir: String = str(cfg["keep_save_dir"]) if keep_at_map.has(s_i) else ""
			var inc_sec_now: bool = true
			var t_sc: int = Time.get_ticks_usec()
			save_samples[ck_key] = _measure_save_checkpoint(
				gd, tree, session, s_i, seed_v, keep_dir,
				inc_sec_now, ckpt_doc_box, has_split_end_now or want_split_start_now
			)
			save_ckpt_us += Time.get_ticks_usec() - t_sc
			if s_i == seasons and (not ckpt_doc_box.is_empty() or bool((save_samples[ck_key] as Dictionary).get("write_ok", false))):
				final_db_flushed = true

		# Sequential on-disk Save -> Reload -> Continue (16 seasons) verification so at most 2
		# sessions sit in memory simultaneously (saves ~2.0 GB peak RSS vs holding A+B live!).
		# Lazy section hashing: only run `_hash_save_sections` if `o_h != ha` or `ha != hb`.
		var cached_o_h: String = ""
		var finished_splits: Array[int] = []
		for sp_k in sr_active_splits:
			var st: Dictionary = sr_active_splits[sp_k] as Dictionary
			if s_i == int(sp_k) + 1:
				st["orig_s1_hashes"] = _hash_save_sections(session)
			if s_i == int(st["end_season"]):
				if cached_o_h == "":
					if not ckpt_doc_box.is_empty():
						cached_o_h = GameSession.compute_dict_state_hash(ckpt_doc_box[0] as Dictionary)
					else:
						cached_o_h = session.compute_state_hash()
					if s_i == seasons:
						final_db_flushed = true
				var o_h: String = cached_o_h
				var sr_store_r: SaveStore = st.get("store", null) as SaveStore
				var sr_slot_r: String = str(st.get("slot", ""))
				var w_ok_r: bool = bool(st.get("save_ok", false))
				var n_steps: int = maxi(1, int(st["end_season"]) - int(sp_k))
				var la_ok_r: bool = false
				var lb_ok_r: bool = false
				var steps_a_ok_r: bool = true
				var steps_b_ok_r: bool = true
				var ha: String = ""
				var hb: String = ""

				if w_ok_r and sr_store_r != null and sr_slot_r != "":
					var llm_a := LlmService.new(gd)
					llm_a.enabled = false
					var sa_seq := GameSession.new(gd, llm_a, tree)
					sa_seq.ratings_background = ratings_bg
					sa_seq.observer_full_stride_overlap = false
					la_ok_r = bool(sa_seq.load_from_store(sr_store_r, sr_slot_r).get("ok", false))
					if la_ok_r:
						for _step_idx in range(1, n_steps + 1):
							if not _step_reloaded_session_one_season(sa_seq, run_mode):
								steps_a_ok_r = false
						if steps_a_ok_r:
							# Do NOT call `_finish_ratings(false)` here: `compute_state_hash()` drains `_rating_batch`
							# into `rating_current` to match `session.compute_state_hash()` bit-for-bit.
							ha = sa_seq.compute_state_hash()
					sa_seq.shutdown()
					sa_seq = null

					var llm_b := LlmService.new(gd)
					llm_b.enabled = false
					var sb_seq := GameSession.new(gd, llm_b, tree)
					sb_seq.ratings_background = ratings_bg
					sb_seq.observer_full_stride_overlap = false
					lb_ok_r = bool(sb_seq.load_from_store(sr_store_r, sr_slot_r).get("ok", false))
					if lb_ok_r:
						for _step_b in range(1, n_steps + 1):
							if not _step_reloaded_session_one_season(sb_seq, run_mode):
								steps_b_ok_r = false
						if steps_b_ok_r:
							# Do NOT call `_finish_ratings(false)` here: `compute_state_hash()` drains `_rating_batch`
							# into `rating_current` to match `session.compute_state_hash()` bit-for-bit.
							hb = sb_seq.compute_state_hash()
					sb_seq.shutdown()
					sb_seq = null

				var per_sec_eq: Dictionary = {}
				var div_s1: Array = []
				var div_end: Array = []
				var all_match: bool = (o_h != "" and o_h == ha and ha == hb)
				if all_match:
					for sec_ok in _SAVE_HASH_SECTIONS:
						per_sec_eq[str(sec_ok)] = true
					per_sec_eq["world_other"] = true
					per_sec_eq["player"] = true
					per_sec_eq["session_meta"] = true
					per_sec_eq["ratings"] = true
				elif o_h != ha or ha != hb:
					# Zero happy-path overhead: only run s+1 / end diagnostics when hashes diverge.
					var orig_end_hashes: Dictionary = _hash_save_sections(session)
					var orig_s1_hashes: Dictionary = st.get("orig_s1_hashes", {}) as Dictionary
					var rel_end_hashes: Dictionary = {}
					var rel_s1_a_hashes: Dictionary = {}
					if w_ok_r and sr_store_r != null and sr_slot_r != "":
						var llm_d := LlmService.new(gd)
						llm_d.enabled = false
						var sd_seq := GameSession.new(gd, llm_d, tree)
						sd_seq.ratings_background = ratings_bg
						sd_seq.observer_full_stride_overlap = false
						if bool(sd_seq.load_from_store(sr_store_r, sr_slot_r).get("ok", false)):
							var steps_d_ok: bool = true
							for step_d in range(1, n_steps + 1):
								if not _step_reloaded_session_one_season(sd_seq, run_mode):
									steps_d_ok = false
								elif step_d == 1:
									rel_s1_a_hashes = _hash_save_sections(sd_seq)
							if steps_d_ok:
								rel_end_hashes = _hash_save_sections(sd_seq)
						sd_seq.shutdown()
						sd_seq = null
						if o_h != ha and not orig_s1_hashes.is_empty() and not rel_s1_a_hashes.is_empty():
							var s1_lvr_diag: Dictionary = _compare_section_hashes(orig_s1_hashes, rel_s1_a_hashes)
							div_s1 = s1_lvr_diag.get("divergent_sections", []) as Array
						elif ha != hb and not rel_s1_a_hashes.is_empty():
							var llm_e := LlmService.new(gd)
							llm_e.enabled = false
							var se_seq := GameSession.new(gd, llm_e, tree)
							se_seq.ratings_background = ratings_bg
							se_seq.observer_full_stride_overlap = false
							if bool(se_seq.load_from_store(sr_store_r, sr_slot_r).get("ok", false)):
								if _step_reloaded_session_one_season(se_seq, run_mode):
									var rel_s1_b_hashes: Dictionary = _hash_save_sections(se_seq)
									var s1_diag: Dictionary = _compare_section_hashes(rel_s1_a_hashes, rel_s1_b_hashes)
									div_s1 = s1_diag.get("divergent_sections", []) as Array
							se_seq.shutdown()
							se_seq = null
					if not rel_end_hashes.is_empty():
						var end_diag: Dictionary = _compare_section_hashes(orig_end_hashes, rel_end_hashes)
						per_sec_eq = end_diag.get("per_section_equal", {}) as Dictionary
						div_end = end_diag.get("divergent_sections", []) as Array

				if w_ok_r and sr_store_r != null and sr_slot_r != "":
					sr_store_r.delete(sr_slot_r)

				sr_split_results.append({
					"split_season": int(sp_k),
					"end_season": int(st["end_season"]),
					"orig_hash": o_h,
					"reloaded_hash_a": ha,
					"reloaded_hash_b": hb,
					"save_reload_continue_bit_identical": (w_ok_r and la_ok_r and steps_a_ok_r and o_h != "" and o_h == ha),
					"reloaded_vs_reloaded_bit_identical": (la_ok_r and lb_ok_r and steps_a_ok_r and steps_b_ok_r and ha != "" and ha == hb),
					"per_section_equal": per_sec_eq,
					"divergent_sections_s1": div_s1,
					"divergent_sections_end": div_end,
				})
				finished_splits.append(int(sp_k))
		for fk in finished_splits:
			sr_active_splits.erase(fk)
		if want_split_start_now:
			var sr_store := SaveStore.new("user://phase4_gate2_sr_tmp")
			var sr_slot: String = "sr_s%d_%s_n%d_pid%d" % [seed_v, preset_name, s_i, OS.get_process_id()]
			var sr_w_err: int
			if not ckpt_doc_box.is_empty():
				if sr_store.write_format == SaveStore.FORMAT_AUTO and sr_store.compress_saves:
					sr_w_err = sr_store.write_binary(sr_slot, ckpt_doc_box[0] as Dictionary)
				else:
					sr_w_err = sr_store.write(sr_slot, ckpt_doc_box[0] as Dictionary)
			else:
				sr_w_err = session.save_to_store(sr_store, sr_slot)
			var w_ok: bool = (sr_w_err == OK)
			sr_active_splits[s_i] = {
				"store": sr_store,
				"slot": sr_slot,
				"save_ok": w_ok,
				"end_season": mini(seasons, s_i + 16),
				"orig_s1_hashes": {},
			}
		ckpt_doc_box.clear()

		if s_i % 40 == 0 or s_i == seasons:
			var diag_now: Dictionary = _capture_ratings_diag(session)
			if not diag_now.is_empty():
				ratings_diag_last = diag_now
			var completed_diag_now: Dictionary = _capture_ratings_completed_diag(session)
			if not completed_diag_now.is_empty():
				ratings_completed_diag_last = completed_diag_now
			var avg_tick: float = float(_compute_float_stats(step_samples["TOTAL"])["mean"])
			var avg_s83: float = float(_compute_float_stats(s8_3_total_ms)["mean"])
			var avg_arc: float = float(_compute_float_stats(s8_3_arcs_ms)["mean"])
			print("[Gate2 seed=%d] s=%d/%d (Y%d) | tick_mean=%.1fms | S8.3=%.2fms (arcs=%.2fms) | active_arcs=%d | gap_max=%s | wall=%.1fs" % [
				seed_v, s_i, seasons, session.year, avg_tick, avg_s83, avg_arc, cnt,
				String.num_scientific(gap_max_abs), float(Time.get_ticks_usec() - t_wall0) / 1_000_000.0
			])

	# Compute final active arcs post-1349 share at end of run
	session.db.flush_all_ages()
	var end_active: Array = session.db.npc_arcs().get("active", []) as Array
	var end_people_tbl: Dictionary = session.db.table_view("people")
	var end_active_post1349_lead_a_exp: int = 0
	var end_active_post1349_any_exp: int = 0
	var end_active_post1349_lead_a_inf: int = 0
	var end_active_post1349_any_inf: int = 0
	for raw_a in end_active:
		if not (raw_a is Dictionary):
			continue
		var roles_e: Dictionary = (raw_a as Dictionary).get("roles", {}) as Dictionary
		var la_e: String = str(roles_e.get("lead_a", ""))
		var lb_e: String = str(roles_e.get("lead_b", ""))
		var pa_e: Dictionary = end_people_tbl.get(la_e, {}) as Dictionary if end_people_tbl.get(la_e, null) is Dictionary else {}
		var pb_e: Dictionary = end_people_tbl.get(lb_e, {}) as Dictionary if end_people_tbl.get(lb_e, null) is Dictionary else {}
		var ba_exp: int = int(pa_e.get("born_year", -1))
		var bb_exp: int = int(pb_e.get("born_year", -1))
		var ba_inf: int = ba_exp if ba_exp >= 0 else (session.year - int(floorf(float(pa_e.get("age", 16.0)))))
		var bb_inf: int = bb_exp if bb_exp >= 0 else (session.year - int(floorf(float(pb_e.get("age", 16.0)))))
		if ba_exp >= 1350:
			end_active_post1349_lead_a_exp += 1
		if ba_exp >= 1350 or bb_exp >= 1350:
			end_active_post1349_any_exp += 1
		if ba_inf >= 1350:
			end_active_post1349_lead_a_inf += 1
		if ba_inf >= 1350 or bb_inf >= 1350:
			end_active_post1349_any_inf += 1

	# Compute family shares (both steady-state active arc-seasons and seeded totals)
	var total_arc_seasons: int = 0
	var total_seeded_all: int = 0
	for f in _FAMILIES:
		total_arc_seasons += int(active_arc_seasons_by_family.get(f, 0))
		total_seeded_all += int(seeded_by_family.get(f, 0))
	var fam_active_share: Dictionary = {}
	var fam_seeded_share: Dictionary = {}
	var max_active_fam: String = ""
	var max_active_share: float = 0.0
	var max_seeded_fam: String = ""
	var max_seeded_share: float = 0.0
	for f in _FAMILIES:
		var as_pct: float = 100.0 * float(int(active_arc_seasons_by_family.get(f, 0))) / float(maxi(1, total_arc_seasons))
		var ss_pct: float = 100.0 * float(int(seeded_by_family.get(f, 0))) / float(maxi(1, total_seeded_all))
		fam_active_share[f] = snappedf(as_pct, 0.01)
		fam_seeded_share[f] = snappedf(ss_pct, 0.01)
		if as_pct > max_active_share:
			max_active_share = as_pct
			max_active_fam = f
		if ss_pct > max_seeded_share:
			max_seeded_share = ss_pct
			max_seeded_fam = f

	# Compute watched-cast turn intervals (years) — including trailing gap up to run end (Y1400/Y1600) or death!
	var run_start_s: int = 1200 * spy
	var run_end_s: int = session.season_index()
	var turn_intervals_yr: Array = []
	var max_watched_gap_detail: Dictionary = {}
	var max_watched_gap_s: int = 0
	for cid in tracked_cast_turns:
		var raw_arr: Array = tracked_cast_turns[cid] as Array
		var gap_p: Dictionary = end_people_tbl.get(str(cid), {}) as Dictionary if end_people_tbl.get(str(cid)) is Dictionary else {}
		var is_alive_end: bool = bool(gap_p.get("alive", true))
		var end_s_cid: int = run_end_s
		var death_filter_s: int = -1
		if not is_alive_end:
			var dy_raw: int = int(gap_p.get("death_year", gap_p.get("dead_year", gap_p.get("died_year", -1))))
			if dy_raw >= 1200:
				var has_ds: bool = gap_p.has("death_season") or gap_p.has("died_season")
				var dsn_raw: int = int(gap_p.get("death_season", gap_p.get("died_season", spy - 1)))
				end_s_cid = clampi(dy_raw * spy + (dsn_raw if has_ds else spy - 1), run_start_s, run_end_s)
				death_filter_s = end_s_cid
		var arr: Array = _filter_alive_turn_seasons(raw_arr, death_filter_s)
		ignored_post_death_beats += maxi(0, raw_arr.size() - arr.size())
		for idx in range(1, arr.size()):
			var prev_s: int = int(arr[idx - 1])
			var cur_s: int = int(arr[idx])
			var diff_s: int = cur_s - prev_s
			if diff_s > 0:
				turn_intervals_yr.append(float(diff_s) / float(spy))
				if diff_s > max_watched_gap_s:
					max_watched_gap_s = diff_s
					max_watched_gap_detail = {
						"pid": str(cid),
						"name": str(gap_p.get("name", str(cid))),
						"cast_key": str(gap_p.get("cast_key", "")),
						"from_season": prev_s,
						"to_season": cur_s,
						"is_trailing": false,
						"alive_at_end": is_alive_end,
						"gap_yr": snappedf(float(diff_s) / float(spy), 0.01),
					}
		var last_s_cid: int = int(arr[arr.size() - 1]) if not arr.is_empty() else run_start_s
		var tail_diff_s: int = end_s_cid - last_s_cid
		if tail_diff_s > 0:
			turn_intervals_yr.append(float(tail_diff_s) / float(spy))
			if tail_diff_s > max_watched_gap_s:
				max_watched_gap_s = tail_diff_s
				max_watched_gap_detail = {
					"pid": str(cid),
					"name": str(gap_p.get("name", str(cid))),
					"cast_key": str(gap_p.get("cast_key", "")),
					"from_season": last_s_cid,
					"to_season": end_s_cid,
					"is_trailing": true,
					"alive_at_end": is_alive_end,
					"gap_yr": snappedf(float(tail_diff_s) / float(spy), 0.01),
				}
	var turn_interval_stats: Dictionary = _compute_float_stats(turn_intervals_yr)
	if float(turn_interval_stats["max"]) <= 25.0:
		max_watched_gap_detail = {}

	var all_cast_intervals_yr: Array = []
	for cid_a in all_cast_turns:
		var arr_a: Array = all_cast_turns[cid_a] as Array
		for idx_a in range(1, arr_a.size()):
			var diff_sa: int = int(arr_a[idx_a]) - int(arr_a[idx_a - 1])
			if diff_sa > 0:
				all_cast_intervals_yr.append(float(diff_sa) / float(spy))
	var all_cast_interval_stats: Dictionary = _compute_float_stats(all_cast_intervals_yr)

	# Phase 1 Hard Gate metrics: arc timeout rate, >=100y cast memories, real 200y ProseComposer corpus (EN & VI), DaoLineages.
	var total_closed_arcs: int = resolved_total + fallback_total
	var timeout_count: int = int(fallback_by_reason.get("timeout", 0))
	var soft_pivot_count: int = int(fallback_by_reason.get("soft_pivot", 0))
	var arc_timeout_rate_pct: float = snappedf(100.0 * float(timeout_count) / float(maxi(1, total_closed_arcs)), 0.02)
	var cast_mem_report: Dictionary = _collect_cast_memories_and_bios(session.db, loc_en, loc_vi, session, session.year)
	var prose_en_stats: Dictionary = _measure_prose_corpus(prose_corpus_en, prose_masked_en)
	var prose_vi_stats: Dictionary = _measure_prose_corpus(prose_corpus_vi, prose_masked_vi)
	var w_led_end: Dictionary = session.db.peek_record("world", WorldLedgers.WORLD_ID)
	var dao_lineages_end: int = (w_led_end.get("dao_lineages", {}) as Dictionary).size() if w_led_end.get("dao_lineages") is Dictionary else 0
	var dyn_tech_end: int = int(w_led_end.get("dynamic_techniques_count", 0))
	var phase2_gates: Dictionary = _collect_phase2_telemetry(
		session.db,
		session.year,
		max_active_great_sects,
		seen_ruin_ids_formed.size(),
		permanent_ruins_deepened_total,
		permanent_ruins_formed_events_total
	)

	# Aggregate all Save -> Reload -> Continue (16 seasons) split-point receipts (`s=200`, `s=500`, `s=784`).
	for rem_k in sr_active_splits:
		var rem_st: Dictionary = sr_active_splits[rem_k] as Dictionary
		if rem_st.get("store", null) is SaveStore and str(rem_st.get("slot", "")) != "":
			(rem_st["store"] as SaveStore).delete(str(rem_st["slot"]))
	sr_active_splits.clear()
	sr_split_results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["split_season"]) < int(b["split_season"])
	)
	var save_reload_continue_bit_identical: bool = not sr_split_results.is_empty()
	var reloaded_vs_reloaded_bit_identical: bool = not sr_split_results.is_empty()
	for sr_r in sr_split_results:
		if not bool((sr_r as Dictionary)["save_reload_continue_bit_identical"]):
			save_reload_continue_bit_identical = false
		if not bool((sr_r as Dictionary)["reloaded_vs_reloaded_bit_identical"]):
			reloaded_vs_reloaded_bit_identical = false
	var sr_last: Dictionary = (sr_split_results[sr_split_results.size() - 1] as Dictionary) if not sr_split_results.is_empty() else {}
	var sr_split_season: int = int(sr_last.get("split_season", -1))
	var sr_orig_hash: String = str(sr_last.get("orig_hash", ""))
	var sr_reloaded_hash: String = str(sr_last.get("reloaded_hash_a", ""))
	var sr_reloaded_hash_b: String = str(sr_last.get("reloaded_hash_b", ""))

	# Cycle 2 Importance-Ranked Headlines & Full-Cast Relationship + 20-Random-Cast Prose Audit
	var headlines_audit: Dictionary = _audit_world_headlines_y1350_1400(session, loc_en, loc_vi, hl_sample_cap)
	var random_bios_audit: Dictionary = _audit_random_cast_biographies(session, loc_en, loc_vi, seed_v, session.year, 20)
	var cross_en_corpus: Array = []
	cross_en_corpus.append_array(Array(headlines_audit.get("en_texts_for_cross_audit", [])))
	cross_en_corpus.append_array(Array(random_bios_audit.get("en_texts_for_cross_audit", [])))
	var cross_5gram_audit: Dictionary = _audit_cross_corpus_5gram_repeats(cross_en_corpus)

	# Compute final state hash (flush SoA cleanly first unless already flushed at final season)
	if not final_db_flushed:
		session.db.to_dict(false)
	var sim_hash: String = WorldTicker.sim_projection_hash(session.db)
	var arcs_hash: String = str(RngUtils.stable_hash(JSON.stringify(session.db.npc_arcs(), "", true, true)))
	var diag_end: Dictionary = _capture_ratings_diag(session)
	if not diag_end.is_empty():
		ratings_diag_last = diag_end
	var completed_diag_end: Dictionary = _capture_ratings_completed_diag(session)
	if not completed_diag_end.is_empty():
		ratings_completed_diag_last = completed_diag_end
	var t_fr0: int = Time.get_ticks_usec()
	session._finish_ratings(false)
	var finish_ratings_us: int = Time.get_ticks_usec() - t_fr0
	var completed_diag_post: Dictionary = _capture_ratings_completed_diag(session)
	if not completed_diag_post.is_empty():
		ratings_completed_diag_last = completed_diag_post

	var cast16_total_beats: int = 0
	for raw_bc in cast16_beat_types.values():
		cast16_total_beats += int(raw_bc)
	var cast16_ms_beats: int = int(cast16_beat_types.get("milestone_outcome", 0))
	var milestones_pct_of_watched_beats: float = snappedf(
		100.0 * float(cast16_ms_beats) / float(maxi(1, cast16_total_beats)), 0.1
	)
	var arc_non_climax_pct: float = snappedf(
		100.0 * float(maxi(0, total_closed_arcs - arc_climax_total)) / float(maxi(1, total_closed_arcs)), 0.1
	)
	var end_y_key: String = "Y%d" % session.year
	var census_end_d: Dictionary = (
		census_samples[end_y_key] as Dictionary
		if census_samples.has(end_y_key)
		else _collect_census(gd, session.db, session.year)
	)
	var kd_start: int = int((census_samples["Y1200"] as Dictionary).get("ket_dan", 0))
	var kd_end: int = int(census_end_d.get("ket_dan", 0))
	var kd_drift_pct: float = snappedf(100.0 * float(kd_end - kd_start) / float(maxi(1, kd_start)), 0.1)
	var kd_ckpt_keys: Array = census_samples.keys()
	kd_ckpt_keys.sort()
	var kd_checkpoints_in_band: int = 0
	var kd_checkpoints_detail: Dictionary = {}
	for kck in kd_ckpt_keys:
		var kcv: int = int((census_samples[kck] as Dictionary).get("ket_dan", 0))
		var k_ok: bool = kcv >= 198 and kcv <= 242
		if k_ok:
			kd_checkpoints_in_band += 1
		kd_checkpoints_detail[str(kck)] = {"ket_dan": kcv, "in_band_198_242": k_ok}
	var items_end_cnt: int = int(census_end_d.get("items_count", session.db.count("items")))
	session.shutdown()

	var step_stats: Dictionary = {}
	for k in _TICK_STEPS:
		step_stats[k] = _compute_float_stats(step_samples[k])

	var ht_stats: Dictionary = _compute_int_stats(ht_samples)
	var y1400_ckpt: Dictionary = {}
	if save_samples.has("Y200_s800") and save_samples["Y200_s800"] is Dictionary:
		y1400_ckpt = save_samples["Y200_s800"] as Dictionary
	else:
		var last_ckpt_key: String = "Y%d_s%d" % [int(seasons / spy), seasons]
		if save_samples.has(last_ckpt_key) and save_samples[last_ckpt_key] is Dictionary:
			y1400_ckpt = save_samples[last_ckpt_key] as Dictionary
	var save_sizes_by_checkpoint: Dictionary = {}
	var max_ckpt_utf8_mib: float = 0.0
	var max_ckpt_gz_mib: float = 0.0
	var max_ckpt_ttdb_mib: float = 0.0
	var all_ckpts_utf8_ok: bool = true
	var ck_keys_sorted: Array = save_samples.keys()
	ck_keys_sorted.sort()
	for ck_k in ck_keys_sorted:
		var cv_d: Dictionary = save_samples[ck_k] as Dictionary if save_samples[ck_k] is Dictionary else {}
		var sec_comp: bool = bool(cv_d.get("sections_computed", float(cv_d.get("utf8_mib", -1.0)) >= 0.0))
		var cu_mib: float = float(cv_d.get("utf8_mib", -1.0))
		var c_ttdb_mib: float = float(cv_d.get("ttdb_stored_mib", cv_d.get("gzip_mib", 0.0)))
		var cg_mib: float = float(cv_d.get("gzip_mib", c_ttdb_mib))
		var cu_ok_v: Variant = cv_d.get("pass_utf8_le_45mib", null)
		var cu_ok: Variant = (bool(cu_ok_v) if cu_ok_v != null else (cu_mib <= 45.0)) if sec_comp else null
		if sec_comp:
			max_ckpt_utf8_mib = maxf(max_ckpt_utf8_mib, cu_mib)
			if not bool(cu_ok):
				all_ckpts_utf8_ok = false
		max_ckpt_gz_mib = maxf(max_ckpt_gz_mib, cg_mib)
		max_ckpt_ttdb_mib = maxf(max_ckpt_ttdb_mib, c_ttdb_mib)
		save_sizes_by_checkpoint[str(ck_k)] = {
			"calendar_year": int(cv_d.get("year", 0)),
			"season": int(cv_d.get("season", 0)),
			"sections_computed": sec_comp,
			"utf8_mib": cu_mib,
			"gzip_mib": cg_mib,
			"ttdb_stored_mib": c_ttdb_mib,
			"ttdb_uncompressed_mib": float(cv_d.get("ttdb_uncompressed_mib", 0.0)),
			"load_ms": float(cv_d.get("load_ms", 0.0)),
			"pass_utf8_le_45mib": cu_ok,
			"pass_gzip_le_12mib": bool(cv_d.get("pass_gzip_le_12mib", cg_mib <= 12.0)),
			"pass_ttdb_stored_le_25mib": bool(cv_d.get("pass_ttdb_stored_le_25mib", c_ttdb_mib <= 25.0)),
			"pass_load_le_2s": bool(cv_d.get("pass_load_le_2s", true)),
		}
	var ht_turnover_events: int = ht_ascensions_total + ht_deaths_total
	var pool_min_snapped: float = snappedf(pool_min_cover, 0.001) if pool_min_cover < INF else 0.0
	var tick_tot_stats: Dictionary = step_stats["TOTAL"] as Dictionary
	var grand_sim_v2_gates := {
		"pool_min_seasons_cover": pool_min_snapped,
		"pool_below_2s_dips": pool_below_2s_count,
		"pass_pool_cover_ge_2s": pool_below_2s_count == 0 and (pool_min_cover >= 2.0 - 1e-6 or pool_min_cover == INF),
		"money_gap_max_abs": gap_max_abs,
		"money_gap_gt_1e5_seasons": gap_gt_1e5_seasons,
		"kd_checkpoints_in_band": kd_checkpoints_in_band,
		"kd_checkpoints_total": kd_ckpt_keys.size(),
		"kd_checkpoints_detail": kd_checkpoints_detail,
		"kd_seasonal_min": kd_seasonal_min,
		"kd_seasonal_max": kd_seasonal_max,
		"na_seasonal_min": na_min,
		"na_seasonal_max": na_max,
		"living_ht": {
			"min": int(ht_stats["min"]),
			"median": int(ht_stats["p50"]),
			"max": int(ht_stats["max"]),
			"final": ht_final,
			"samples": int(ht_stats["n"]),
			"ht_ascensions_total": ht_ascensions_total,
			"ht_deaths_total": ht_deaths_total,
			"ht_turnover_events": ht_turnover_events,
			"pass_ht_turnover_ge_2": ht_turnover_events >= 2,
		},
		"ac_na_19": {
			"cast_100y_count": int(cast_mem_report["cast_100y_count"]),
			"cast_100y_distinct_kinds_p50": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["p50"]),
			"cast_100y_distinct_kinds_mean": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["mean"]),
			"cast_100y_milestones_lived_distinct_p50": float((cast_mem_report["milestones_lived_distinct_per_npc"] as Dictionary)["p50"]),
			"cast_100y_milestones_lived_distinct_mean": float((cast_mem_report["milestones_lived_distinct_per_npc"] as Dictionary)["mean"]),
			"pass_distinct_kinds_ge_6": bool(cast_mem_report["pass_distinct_kinds_p50_ge_6"]) and bool(cast_mem_report["pass_distinct_kinds_mean_ge_6"]),
		},
		"save_sizes_by_checkpoint": save_sizes_by_checkpoint,
		"save_sizes_summary": {
			"checkpoints_count": save_sizes_by_checkpoint.size(),
			"max_utf8_mib": snappedf(max_ckpt_utf8_mib, 0.001),
			"max_gzip_mib": snappedf(max_ckpt_gz_mib, 0.001),
			"max_ttdb_stored_mib": snappedf(max_ckpt_ttdb_mib, 0.001),
			"pass_all_checkpoints_utf8_le_45mib": all_ckpts_utf8_ok and not save_sizes_by_checkpoint.is_empty(),
		},
		"watched_cast_life_beat_interval_yr": {
			"n": int(turn_interval_stats["n"]),
			"p50": float(turn_interval_stats["p50"]),
			"p95": float(turn_interval_stats["p95"]),
			"p99": float(turn_interval_stats["p99"]),
			"max": float(turn_interval_stats["max"]),
			"trailing_gap_included": true,
			"ignored_post_death_beats": ignored_post_death_beats,
		},
		"y1400_save": {
			"present": not y1400_ckpt.is_empty(),
			"gzip_mib": float(y1400_ckpt.get("gzip_mib", 0.0)),
			"utf8_mib": float(y1400_ckpt.get("utf8_mib", 0.0)),
			"load_ms": float(y1400_ckpt.get("load_ms", snappedf(float(y1400_ckpt.get("load_s", 0.0)) * 1000.0, 0.1))),
			"pass_gzip_le_12mib": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("gzip_mib", 999.0)) <= 12.0,
			"pass_utf8_le_45mib": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("utf8_mib", 999.0)) <= 45.0,
			"pass_load_le_2s": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("load_s", 999.0)) <= 2.0,
		},
		"world_ticker_tick_ms": {
			"mean": float(tick_tot_stats["mean"]),
			"p99": float(tick_tot_stats["p99"]),
		},
		"arc_climax_total": arc_climax_total,
		"phase1_gates": {
			"watched_cast_16_p50_yr": float(turn_interval_stats["p50"]),
			"watched_cast_16_p95_yr": float(turn_interval_stats["p95"]),
			"watched_cast_16_beat_types": cast16_beat_types,
			"all_cast_p50_yr": float(all_cast_interval_stats["p50"]),
			"all_cast_p95_yr": float(all_cast_interval_stats["p95"]),
			"pass_watched_cast_pacing": (
				float(turn_interval_stats["p50"]) >= 3.0
				and float(turn_interval_stats["p50"]) <= 6.0
				and float(turn_interval_stats["p95"]) <= 14.0
			),
			"pass_all_cast_pacing": (
				float(all_cast_interval_stats["p50"]) >= 3.0
				and float(all_cast_interval_stats["p50"]) <= 6.0
				and float(all_cast_interval_stats["p95"]) <= 14.0
			),
			"arc_timeout_count": timeout_count,
			"arc_soft_pivot_count": soft_pivot_count,
			"arc_closed_total": total_closed_arcs,
			"arc_timeout_rate_pct": arc_timeout_rate_pct,
			"pass_arc_timeout_lt_10pct": arc_timeout_rate_pct < 10.0,
			"cast_100y_count": int(cast_mem_report["cast_100y_count"]),
			"cast_100y_memories_p50": float((cast_mem_report["memories_per_npc"] as Dictionary)["p50"]),
			"cast_100y_memories_mean": float((cast_mem_report["memories_per_npc"] as Dictionary)["mean"]),
			"cast_100y_distinct_kinds_p50": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["p50"]),
			"cast_100y_distinct_kinds_mean": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["mean"]),
			"cast_100y_milestones_lived_distinct_p50": float((cast_mem_report["milestones_lived_distinct_per_npc"] as Dictionary)["p50"]),
			"pass_memories_ge_6": bool(cast_mem_report["pass_memories_p50_ge_6"]) and bool(cast_mem_report["pass_memories_mean_ge_6"]),
			"pass_distinct_kinds_ge_6": bool(cast_mem_report["pass_distinct_kinds_p50_ge_6"]) and bool(cast_mem_report["pass_distinct_kinds_mean_ge_6"]),
			"prose_total_events": prose_corpus_en.size(),
			"prose_by_comp_id": prose_by_comp_id,
			"prose_en_vi_switch_failures": prose_switch_failures,
			"prose_hygiene_violations": prose_hygiene_violations,
			"prose_hygiene_samples": prose_hygiene_samples,
			"prose_grammar_lint_violations": prose_grammar_lint_violations,
			"prose_bare_particle_violations": prose_bare_particle_violations,
			"prose_double_location_violations": prose_double_location_violations,
			"prose_grammar_lint_samples": prose_grammar_lint_samples,
			"prose_en": prose_en_stats,
			"prose_vi": prose_vi_stats,
			"pass_prose_en": (
				bool(prose_en_stats["pass_entropy_ge_0_85"])
				and bool(prose_en_stats["pass_top10_stem_le_0_08"])
				and bool(prose_en_stats["pass_exact_dup_le_0_015"])
				and prose_switch_failures == 0
				and prose_hygiene_violations == 0
				and prose_grammar_lint_violations == 0
			),
			"pass_prose_vi": (
				bool(prose_vi_stats["pass_entropy_ge_0_85"])
				and bool(prose_vi_stats["pass_top10_stem_le_0_08"])
				and bool(prose_vi_stats["pass_exact_dup_le_0_015"])
				and prose_switch_failures == 0
				and prose_hygiene_violations == 0
				and prose_grammar_lint_violations == 0
			),
			"milestones_started_total": milestones_started_total,
			"milestones_resolved_total": milestones_resolved_total,
			"trait_shifts_total": trait_shifts_total,
			"dao_lineages_end": dao_lineages_end,
			"dynamic_techniques_end": dyn_tech_end,
		},
		"phase2_gates": phase2_gates,
	}

	var ap_windows_50y: float = maxf(0.25, float(seasons) / 200.0)
	var obs_wall_mean_ms: float = maxf(1.0, float(_compute_float_stats(obs_step_wall_ms)["mean"]))
	var meas_sps_10x: float = 1000.0 / obs_wall_mean_ms
	var end_full_yr_ap: int = 1200 + int(seasons / spy)
	var ac_og_30_bands: Dictionary = {}
	var auto_pause_by_watch: Dictionary = {}
	for wc_out in [0, 4, 16]:
		var apd: Dictionary = ap_watch_configs[wc_out] as Dictionary
		var ptot: int = int(apd["pauses_total"])
		var ttot: int = int(apd["triggers_total"])
		var p_per_50y: float = snappedf(float(ptot) / ap_windows_50y, 0.01)
		var t_per_50y: float = snappedf(float(ttot) / ap_windows_50y, 0.01)
		var by_t_per_50y: Dictionary = {}
		var gbt: Dictionary = apd["by_trigger_id"] as Dictionary
		for tk_ap in gbt:
			by_t_per_50y[tk_ap] = snappedf(float(gbt[tk_ap]) / ap_windows_50y, 0.01)
		var s_between: float = float(seasons) / float(maxi(1, ptot))
		var wmap_out: Dictionary = apd["by_50y_window"] as Dictionary
		var w_keys_out: Array = wmap_out.keys()
		w_keys_out.sort()
		var target_band_pair: Array[int] = _ac_og_30_target_band(wc_out, preset_name)
		var band_lo: int = target_band_pair[0]
		var band_hi: int = target_band_pair[1]
		var w_min_p: int = 999999
		var w_max_p: int = 0
		var w_in_band_12_28: int = 0
		var w_in_target_band: int = 0
		var w_full_total: int = 0
		for wko in w_keys_out:
			var wk_s: String = str(wko)
			var wk_parts: PackedStringArray = wk_s.substr(1).split("_")
			var is_full_win: bool = wk_parts.size() == 2 and int(wk_parts[1]) <= end_full_yr_ap
			var wp_n: int = int((wmap_out[wko] as Dictionary).get("pauses", 0))
			if is_full_win:
				w_full_total += 1
				w_min_p = mini(w_min_p, wp_n)
				w_max_p = maxi(w_max_p, wp_n)
				if wp_n >= 12 and wp_n <= 28:
					w_in_band_12_28 += 1
				if wp_n >= band_lo and wp_n <= band_hi:
					w_in_target_band += 1
		if w_full_total == 0:
			w_min_p = 0
		auto_pause_by_watch[str(wc_out)] = {
			"preset": "story",
			"watched_cast_count": int(apd["watched_count"]),
			"auto_refills_count": int(apd.get("auto_refills_count", 0)),
			"total_seasons_audited": seasons,
			"total_years_audited": snappedf(float(seasons) / 4.0, 0.1),
			"pauses_total": ptot,
			"pauses_per_50y": p_per_50y,
			"triggers_total": ttot,
			"triggers_per_50y": t_per_50y,
			"target_band": [band_lo, band_hi],
			"min_pauses_per_50y_window": w_min_p,
			"max_pauses_per_50y_window": w_max_p,
			"in_band_12_28_windows": w_in_band_12_28,
			"in_target_band_windows": w_in_target_band,
			"total_50y_windows": w_full_total,
			"pass_target_band": w_in_target_band == w_full_total and w_full_total > 0,
			"pass_per_50y_band_12_28": w_in_band_12_28 == w_full_total and w_full_total > 0,
			"est_wall_sec_between_pauses_at_10x": snappedf(s_between / maxf(0.1, meas_sps_10x), 0.1) if ptot > 0 else -1.0,
			"est_wall_sec_between_pauses_ref_4_5sps": snappedf(s_between / 4.5, 0.1) if ptot > 0 else -1.0,
			"by_trigger_id": gbt,
			"by_trigger_id_per_50y": by_t_per_50y,
			"by_50y_window": wmap_out,
		}
		ac_og_30_bands[str(wc_out)] = {
			"target_band": [band_lo, band_hi],
			"in_band_windows": w_in_target_band,
			"total_50y_windows": w_full_total,
			"min_pauses": w_min_p,
			"max_pauses": w_max_p,
			"pauses_per_50y": p_per_50y,
			"pass_band": w_in_target_band == w_full_total and w_full_total > 0,
		}
	var auto_pause_audit: Dictionary = (auto_pause_by_watch["16"] as Dictionary).duplicate(true)
	var ap_pauses_total: int = int(auto_pause_audit["pauses_total"])
	var ap_pauses_per_50y: float = float(auto_pause_audit["pauses_per_50y"])
	var semantic_ledger_audit: Dictionary = random_bios_audit.get("semantic_ledger_audit", {}) as Dictionary
	var top50_sem_audit: Dictionary = _audit_top50_semantic_issues(session.db, Array(headlines_audit.get("items", [])))
	var top50_t6_shat: int = int(top50_sem_audit.get("top6_exit_on_shattered_sect", 0))
	var top50_dbl_ruin: int = int(top50_sem_audit.get("double_ruin_wording", 0))
	semantic_ledger_audit["top6_exit_on_shattered_sect"] = top50_t6_shat
	semantic_ledger_audit["double_ruin_wording"] = top50_dbl_ruin
	var sem_tot_merged: int = int(semantic_ledger_audit.get("total_violations", 0)) + top50_t6_shat + top50_dbl_ruin
	semantic_ledger_audit["total_violations"] = sem_tot_merged
	semantic_ledger_audit["pass_zero_violations"] = sem_tot_merged == 0
	var sem_samples_merged: Array = Array(semantic_ledger_audit.get("samples", []))
	for tsamp in Array(top50_sem_audit.get("samples", [])):
		if sem_samples_merged.size() < 24:
			sem_samples_merged.append(tsamp)
	semantic_ledger_audit["samples"] = sem_samples_merged

	var cycle2_kpis := {
		"preset": preset_name,
		"pass_distinct_kinds_ge_6": bool(cast_mem_report["pass_distinct_kinds_p50_ge_6"]) and bool(cast_mem_report["pass_distinct_kinds_mean_ge_6"]),
		"ht_turnover_events": ht_turnover_events,
		"ht_ascensions_total": ht_ascensions_total,
		"ht_deaths_total": ht_deaths_total,
		"pass_ht_turnover_ge_2": ht_turnover_events >= 2,
		"auto_pause_pauses_total": ap_pauses_total,
		"auto_pause_pauses_per_50y": ap_pauses_per_50y,
		"hegemon_changes": int(phase2_gates["hegemon_changes"]),
		"organic_sect_shatters": int(phase2_gates["organic_sect_shatters"]),
		"organic_sect_schisms": int(phase2_gates["organic_sect_schisms"]),
		"rank6_reentries_lt_10y": int(phase2_gates["rank6_reentries_lt_10y"]),
		"era_transitions_forced_pct": float(phase2_gates["era_transitions_forced_pct"]),
		"distinct_eras": int(phase2_gates["dynamic_eras_distinct"]),
		"era_archetypes": phase2_gates["dynamic_eras_archetypes"],
		"max_ruins_per_place": int(phase2_gates["max_ruins_per_place"]),
		"permanent_ruins_formed_total": int(phase2_gates["permanent_ruins_formed_total"]),
		"lineages_end": dao_lineages_end,
		"kd_start": kd_start,
		"kd_end": kd_end,
		"kd_drift_pct": kd_drift_pct,
		"kd_checkpoints_in_band": kd_checkpoints_in_band,
		"kd_checkpoints_total": kd_ckpt_keys.size(),
		"na_seasonal_min": na_min,
		"na_seasonal_max": na_max,
		"money_gap_max_abs": gap_max_abs,
		"money_gap_gt_1e5_seasons": gap_gt_1e5_seasons,
		"milestones_pct_of_watched_beats": milestones_pct_of_watched_beats,
		"arc_non_climax_pct": arc_non_climax_pct,
		"max_watched_gap_years": float(turn_interval_stats["max"]),
		"max_watched_gap_detail": max_watched_gap_detail,
		"items_end": items_end_cnt,
		"sav_utf8_mib": float(y1400_ckpt.get("utf8_mib", 0.0)),
		"sav_gz_mib": float(y1400_ckpt.get("gzip_mib", 0.0)),
		"wars_declared_total": wars_declared_total,
		"wars_ended_total": wars_ended_total,
		"y1350_war_ended_count": y1350_war_ended_count,
		"top50_war_ended_count": int(headlines_audit.get("top50_war_ended_count", 0)),
		"pass_war_ended_in_top50": y1350_war_ended_count == 0 or int(headlines_audit.get("top50_war_ended_count", 0)) >= 1,
		"top50_max_war_decl_per_pair": int(headlines_audit.get("top50_max_war_decl_per_pair", 0)),
		"pass_war_decl_repeat_le_1": int(headlines_audit.get("top50_max_war_decl_per_pair", 0)) <= 1,
		"deaths_total": deaths_total,
		"breakthroughs_total": breakthroughs_total,
		"save_reload_continue_bit_identical": save_reload_continue_bit_identical,
		"reloaded_vs_reloaded_bit_identical": reloaded_vs_reloaded_bit_identical,
		"save_reload_split_season": sr_split_season,
		"save_reload_orig_hash": sr_orig_hash,
		"save_reload_reloaded_hash": sr_reloaded_hash,
		"save_reload_reloaded_hash_b": sr_reloaded_hash_b,
		"headlines_macro_count": int(headlines_audit["headlines_macro_count"]),
		"pass_macro_floor": bool(headlines_audit.get("pass_macro_floor", false)),
		"headlines_routine_pct": float(headlines_audit["headlines_routine_pct"]),
		"headlines_duplicate_core_count": int(headlines_audit["headlines_duplicate_core_count"]),
		"headlines_en_vi_scene_mismatch": int(headlines_audit["headlines_en_vi_scene_mismatch"]),
		"headlines_en_vi_template_id_mismatch": int(headlines_audit.get("headlines_en_vi_template_id_mismatch", 0)),
		"coda_direction_mismatch": int(headlines_audit.get("coda_direction_mismatch", 0)),
		"opener_scene_mismatch": int(headlines_audit.get("opener_scene_mismatch", 0)),
		"en_micro_grammar_leaks": int(headlines_audit.get("en_micro_grammar_leaks", 0)) + int(random_bios_audit.get("en_micro_grammar_leaks", 0)),
		"max_opener_repeat_in_top50": int(headlines_audit.get("max_opener_repeat_in_top50", 0)),
		"verbatim_bio_body_reuse": int(random_bios_audit.get("verbatim_bio_body_reuse", 0)),
		"semantic_ledger_violations": int(semantic_ledger_audit.get("total_violations", 0)),
		"sect_change_missing_ledger": int(semantic_ledger_audit.get("sect_change_missing_ledger", 0)),
		"first_meeting_with_known_other": int(semantic_ledger_audit.get("first_meeting_with_known_other", 0)),
		"character_bio_coda_direction_mismatch": int(semantic_ledger_audit.get("character_bio_coda_direction_mismatch", 0)),
		"top6_exit_on_shattered_sect": top50_t6_shat,
		"double_ruin_wording": top50_dbl_ruin,
		"headlines_vi_in_en_leaks": int(headlines_audit["headlines_vi_in_en_leaks"]),
		"headlines_vi_en_item_leaks": int(headlines_audit["headlines_vi_en_item_leaks"]),
		"headlines_en_semicolon_participle_leaks": int(headlines_audit.get("headlines_en_semicolon_participle_leaks", 0)),
		"headlines_en_double_through_leaks": int(headlines_audit.get("headlines_en_double_through_leaks", 0)),
		"headlines_en_chained_dash_ing_leaks": int(headlines_audit.get("headlines_en_chained_dash_ing_leaks", 0)),
		"headlines_duplicate_paired_count": int(headlines_audit.get("headlines_duplicate_paired_count", 0)),
		"headlines_vi_slang_leaks": int(headlines_audit.get("headlines_vi_slang_leaks", 0)),
		"headlines_vi_cac_nguoi_leaks": int(headlines_audit.get("headlines_vi_cac_nguoi_leaks", 0)),
		"headlines_vi_double_locative_leaks": int(headlines_audit.get("headlines_vi_double_locative_leaks", 0)),
		"cross_corpus_repeated_5grams": int(cross_5gram_audit.get("repeated_5gram_count", 0)),
		"cross_corpus_max_5gram_repeat": int(cross_5gram_audit.get("max_5gram_repeat", 1)),
		"max_coda_repeat_in_top50": int(headlines_audit.get("max_coda_repeat_in_top50", 0)),
		"max_clause_repeat_in_top50": int(headlines_audit.get("max_clause_repeat_in_top50", 0)),
		"top_repeated_clause_count": int(headlines_audit.get("top_repeated_clause_count", 0)),
		"top_repeated_clause": str(headlines_audit.get("top_repeated_clause", "")),
		"max_coda_repeat_in_bio": maxi(int(random_bios_audit.get("max_coda_repeat_in_bio", 0)), int(cast_mem_report.get("max_coda_repeat_in_bio", 0))),
		"max_clause_repeat_in_bio": int(random_bios_audit.get("max_clause_repeat_in_bio", 0)),
		"random_cast_bios_audited": int(random_bios_audit["audited_count"]),
		"random_cast_bios_max_gap_years": int(random_bios_audit["max_gap_years"]),
		"random_cast_bios_raw_reason_tokens": int(random_bios_audit["raw_reason_tokens"]),
		"random_cast_bios_vi_in_en_leaks": int(random_bios_audit["vi_in_en_leaks"]),
		"random_cast_bios_vi_en_item_leaks": int(random_bios_audit["vi_en_item_leaks"]),
		"random_cast_bios_en_semicolon_participle_leaks": int(random_bios_audit.get("en_semicolon_participle_leaks", 0)),
		"random_cast_bios_en_double_through_leaks": int(random_bios_audit.get("en_double_through_leaks", 0)),
		"random_cast_bios_en_chained_dash_ing_leaks": int(random_bios_audit.get("en_chained_dash_ing_leaks", 0)),
		"random_cast_bios_vi_slang_leaks": int(random_bios_audit.get("vi_slang_leaks", 0)),
		"random_cast_bios_vi_cac_nguoi_leaks": int(random_bios_audit.get("vi_cac_nguoi_leaks", 0)),
		"random_cast_bios_vi_double_locative_leaks": int(random_bios_audit.get("vi_double_locative_leaks", 0)),
		"random_cast_bios_faded_tie_stubs": int(random_bios_audit["faded_tie_stubs"]),
		"sworn_and_spouse_violations": int(random_bios_audit["sworn_and_spouse_violations"]) + int(cast_mem_report.get("sworn_and_spouse_violations", 0)),
		"duplicate_same_spouse_marriages": int(random_bios_audit["duplicate_same_spouse_marriages"]) + int(cast_mem_report.get("duplicate_same_spouse_marriages", 0)),
		"spouse_as_disciple_violations": int(random_bios_audit["spouse_as_disciple_violations"]) + int(cast_mem_report.get("spouse_as_disciple_violations", 0)),
		"sworn_and_disciple_violations": int(random_bios_audit["sworn_and_disciple_violations"]) + int(cast_mem_report.get("sworn_and_disciple_violations", 0)),
		"overlapping_marriage_violations": int(random_bios_audit["overlapping_marriage_violations"]) + int(cast_mem_report.get("overlapping_marriage_violations", 0)),
		"unexplained_remarriage_violations": int(random_bios_audit["unexplained_remarriage_violations"]) + int(cast_mem_report.get("unexplained_remarriage_violations", 0)),
		"sworn_sibling_kill_without_fallout": int(random_bios_audit.get("sworn_sibling_kill_without_fallout", 0)) + int(cast_mem_report.get("sworn_sibling_kill_without_fallout", 0)),
		"master_disciple_kill_without_fallout": int(random_bios_audit.get("master_disciple_kill_without_fallout", 0)) + int(cast_mem_report.get("master_disciple_kill_without_fallout", 0)),
	}

	var bio_rel_sworn_spouse: int = int(cycle2_kpis["sworn_and_spouse_violations"])
	var bio_rel_dup_marriages: int = int(cycle2_kpis["duplicate_same_spouse_marriages"])
	var bio_rel_spouse_disciple: int = int(cycle2_kpis["spouse_as_disciple_violations"])
	var bio_rel_sworn_disciple: int = int(cycle2_kpis["sworn_and_disciple_violations"])
	var bio_rel_overlapping_mar: int = int(cycle2_kpis["overlapping_marriage_violations"])
	var bio_rel_unexplained_remar: int = int(cycle2_kpis["unexplained_remarriage_violations"])
	var bio_rel_sworn_kill_no_fallout: int = int(cycle2_kpis["sworn_sibling_kill_without_fallout"])
	var bio_rel_md_kill_no_fallout: int = int(cycle2_kpis["master_disciple_kill_without_fallout"])
	var biography_relationship_integrity := {
		"sampled_bios_count": int(random_bios_audit.get("rel_audited_all_cast_count", random_bios_audit["audited_count"])),
		"audited_all_special_cast": true,
		"sworn_and_spouse_violations": bio_rel_sworn_spouse,
		"duplicate_same_spouse_marriages": bio_rel_dup_marriages,
		"spouse_as_disciple_violations": bio_rel_spouse_disciple,
		"sworn_and_disciple_violations": bio_rel_sworn_disciple,
		"overlapping_marriage_violations": bio_rel_overlapping_mar,
		"unexplained_remarriage_violations": bio_rel_unexplained_remar,
		"sworn_sibling_kill_without_fallout": bio_rel_sworn_kill_no_fallout,
		"master_disciple_kill_without_fallout": bio_rel_md_kill_no_fallout,
		"pass_zero_relationship_violations": (
			bio_rel_sworn_spouse == 0
			and bio_rel_dup_marriages == 0
			and bio_rel_spouse_disciple == 0
			and bio_rel_sworn_disciple == 0
			and bio_rel_overlapping_mar == 0
			and bio_rel_unexplained_remar == 0
			and bio_rel_sworn_kill_no_fallout == 0
			and bio_rel_md_kill_no_fallout == 0
		),
	}

	var wall_s: float = float(Time.get_ticks_usec() - t_wall0) / 1_000_000.0
	var ticker_s: float = float(ticker_us_total) / 1_000_000.0
	var ratings_other_s: float = float(obs_other_us_total + finish_ratings_us) / 1_000_000.0
	var save_ckpt_s: float = float(save_ckpt_us) / 1_000_000.0
	var harness_s: float = maxf(0.0, wall_s - worldgen_s - ticker_s - ratings_other_s - save_ckpt_s)
	var git_head_out: String = _current_git_head_commit(str(cfg.get("git_head", "")))
	var git_tree_out: String = _current_git_write_tree(str(cfg.get("git_tree", "")))
	var result := {
		"probe": "phase4_gate2_soak",
		"git_branch": _current_git_branch(),
		"git_head": git_head_out,
		"git_write_tree": git_tree_out,
		"git_short_commit": _current_git_short_commit(git_head_out),
		"mode": run_mode,
		"preset": preset_name,
		"ac_na_19": grand_sim_v2_gates["ac_na_19"],
		"mortal_telemetry": {
			"mortal_seasons_played": mortal_seasons_played,
			"mortal_successions": mortal_successions,
			"mortal_post_death_observer_seasons": mortal_post_death_observer_seasons,
			"mortal_heirs_seen_at_death": int(mortal_diag.get("heirs_count", 0)),
			"mortal_karma_at_death": int(mortal_diag.get("karma_at_death", 0)),
			"mortal_status_at_death": str(mortal_diag.get("status_at_death", "")),
			"mortal_succession_fail_reasons": mortal_diag.get("fail_reasons", []),
			"organic_disciples_seen": int(mortal_diag.get("organic_disciples_seen", 0)),
			"player_action_attempts": int(mortal_diag.get("player_action_attempts", 0)),
			"player_action_disciples_recruited": int(mortal_diag.get("player_action_disciples_recruited", 0)),
			"player_action_children_adopted": int(mortal_diag.get("player_action_children_adopted", 0)),
			"player_action_dao_lu_formed": int(mortal_diag.get("player_action_dao_lu_formed", 0)),
			"mortal_breakthrough_attempts": int(mortal_diag.get("mortal_breakthrough_attempts", 0)),
			"mortal_breakthrough_successes": int(mortal_diag.get("mortal_breakthrough_successes", 0)),
			"player_action_refused": int(mortal_diag.get("player_action_refused", 0)),
			"player_action_fail_reasons": mortal_diag.get("player_action_fail_reasons", []),
			"last_heir_source": str(mortal_diag.get("last_heir_source", "")),
		},
		"money_gap_max_abs": gap_max_abs,
		"ac_og_30_bands": ac_og_30_bands,
		"seed": seed_v,
		"start_mode": start_mode,
		"mortal_step_mode": "authentic" if run_mode == "mortal" else "n/a",
		"seasons": seasons,
		"start_year": 1200,
		"end_year": session.year,
		"ratings_on": ratings_on,
		"ratings_bg": ratings_bg,
		"backend": _backend_kind(),
		"build_kind": _build_kind(),
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"worldgen_s": snappedf(worldgen_s, 0.01),
		"ticker_s": snappedf(ticker_s, 0.01),
		"ratings_other_s": snappedf(ratings_other_s, 0.01),
		"save_ckpt_s": snappedf(save_ckpt_s, 0.01),
		"harness_s": snappedf(harness_s, 0.01),
		"wall_s": snappedf(wall_s, 0.01),
		"wall_breakdown_s": {
			"worldgen_s": snappedf(worldgen_s, 0.01),
			"ticker_s": snappedf(ticker_s, 0.01),
			"ratings_other_s": snappedf(ratings_other_s, 0.01),
			"save_ckpt_s": snappedf(save_ckpt_s, 0.01),
			"harness_s": snappedf(harness_s, 0.01),
			"wall_s": snappedf(wall_s, 0.01),
		},
		"ratings_last_batch_diag": ratings_diag_last,
		"ratings_last_completed_diag": ratings_completed_diag_last,
		"sim_projection_hash": sim_hash,
		"w_npc_arcs_hash": arcs_hash,
		"save_reload_continue_bit_identical": save_reload_continue_bit_identical,
		"reloaded_vs_reloaded_bit_identical": reloaded_vs_reloaded_bit_identical,
		"save_reload_splits": sr_split_results,
		"save_reload_receipt": {
			"split_season": sr_split_season,
			"end_season": seasons,
			"orig_hash": sr_orig_hash,
			"reloaded_hash_a": sr_reloaded_hash,
			"reloaded_hash_b": sr_reloaded_hash_b,
			"save_reload_continue_bit_identical": save_reload_continue_bit_identical,
			"reloaded_vs_reloaded_bit_identical": reloaded_vs_reloaded_bit_identical,
		},
		"cross_corpus_5gram_audit": cross_5gram_audit,
		"biography_relationship_integrity": biography_relationship_integrity,
		"cycle2_kpis": cycle2_kpis,
		"semantic_ledger_audit": semantic_ledger_audit,
		"auto_pause_audit": auto_pause_audit,
		"auto_pause_audit_by_watch_count": auto_pause_by_watch,
		"headlines_audit": headlines_audit,
		"random_cast_bios_audit": random_bios_audit,
		"grand_sim_v2_gates": grand_sim_v2_gates,
		"performance": {
			"world_ticker_total_ms": step_stats["TOTAL"],
			"observer_step_wall_ms": _compute_float_stats(obs_step_wall_ms),
			"s8_3_agency_ms": _compute_float_stats(s8_3_total_ms),
			"s8_3_eval_ms": _compute_float_stats(s8_3_eval_ms),
			"s8_3_travel_ms": _compute_float_stats(s8_3_travel_ms),
			"s8_3_coloc_ms": _compute_float_stats(s8_3_coloc_ms),
			"s8_3_arcs_ms": _compute_float_stats(s8_3_arcs_ms),
			"s8_3_milestones_ms": _compute_float_stats(s8_3_milestones_ms),
			"step_breakdown_ms": step_stats,
		},
		"arcs_concurrency": {
			"bootstrap_active": boot_active_count,
			"bootstrap_season_admitted": boot_season_admitted,
			"bootstrap_family_counts": boot_fam_counts,
			"active_stats": _compute_int_stats(active_counts),
			"below_60_seasons": below_60_seasons,
			"max_below_60_streak": max_below_60_streak,
			"invariant_violations": invariant_violations,
			"total_arcs_seen": arcs_seen.size(),
			"post_bootstrap_seeded": arcs_seen.size() - boot_active_count,
			"next_arc_seq_end": int(session.db.npc_arcs().get("next_arc_seq", 0)),
			"active_at_end": end_active.size(),
			"resolved_total": resolved_total,
			"resolved_by_family": resolved_by_family,
			"arc_climax_total": arc_climax_total,
			"arc_climax_by_family": arc_climax_by_family,
			"fallback_total": fallback_total,
			"fallback_by_reason": fallback_by_reason,
			"arc_duels_total": arc_duels_total,
			"agency_arrivals_total": agency_arrivals_total,
			"agency_encounters_total": agency_encounters_total,
			"agency_duels_total": agency_duels_total,
			"agency_deaths_total": agency_deaths_total,
		},
		"census": {
			"checkpoints": census_samples,
			"living_min": living_min,
			"living_max": living_max,
			"nguyen_anh_min": na_min,
			"nguyen_anh_max": na_max,
			"hoa_than_min": ht_min,
			"hoa_than_max": ht_max,
			"money_gap_max_abs": gap_max_abs,
			"money_gap_gt_1e5_seasons": gap_gt_1e5_seasons,
			"pool_min_seasons_cover": snappedf(pool_min_cover, 0.001) if pool_min_cover < INF else 0.0,
			"pool_below_2s_count": pool_below_2s_count,
			"ghost_text": {
				"arc_events_checked": arc_events_checked,
				"scripted_events_checked": scripted_events_checked,
				"cast_life_events_checked": cast_life_events_checked,
				"violations": ghost_text_violations,
				"samples": ghost_text_samples,
				"shape_cache_hits": int(ghost_cache_stats.get("hits", 0)),
				"shape_cache_stores": int(ghost_cache_stats.get("stores", 0)),
			},
		},
		"narrative_variety": {
			"distinct_lead_a": distinct_lead_a.size(),
			"distinct_leads_any": distinct_leads_any.size(),
			"seeded_by_family": seeded_by_family,
			"seeded_share_pct_by_family": fam_seeded_share,
			"max_seeded_family": max_seeded_fam,
			"max_seeded_share_pct": snappedf(max_seeded_share, 0.01),
			"active_arc_seasons_by_family": active_arc_seasons_by_family,
			"active_share_pct_by_family": fam_active_share,
			"max_active_family": max_active_fam,
			"max_active_share_pct": snappedf(max_active_share, 0.01),
			"pair_repeat_lt40_from_close": pair_repeat_lt40_from_close,
			"pair_repeat_lt40_from_seed": pair_repeat_lt40_from_seed,
			"pair_repeat_samples": pair_repeat_samples,
			"early_cast_survival": cast_survival,
			"watched_cast_turn_interval_yr": turn_interval_stats,
			"post_1349_Y1350_1400": {
				"arcs_seeded_total": late_arcs_seeded_total,
				"lead_a_explicit_count": late_arcs_lead_a_explicit,
				"lead_a_explicit_pct": snappedf(100.0 * float(late_arcs_lead_a_explicit) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"any_lead_explicit_count": late_arcs_any_explicit,
				"any_lead_explicit_pct": snappedf(100.0 * float(late_arcs_any_explicit) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"lead_a_inferred_count": late_arcs_lead_a_inferred,
				"lead_a_inferred_pct": snappedf(100.0 * float(late_arcs_lead_a_inferred) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"any_lead_inferred_count": late_arcs_any_inferred,
				"any_lead_inferred_pct": snappedf(100.0 * float(late_arcs_any_inferred) / float(maxi(1, late_arcs_seeded_total)), 0.1),
			},
			"post_1349_Y1370_1400": {
				"arcs_seeded_total": late1370_arcs_seeded_total,
				"lead_a_explicit_count": late1370_arcs_lead_a_explicit,
				"lead_a_explicit_pct": snappedf(100.0 * float(late1370_arcs_lead_a_explicit) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"any_lead_explicit_count": late1370_arcs_any_explicit,
				"any_lead_explicit_pct": snappedf(100.0 * float(late1370_arcs_any_explicit) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"lead_a_inferred_count": late1370_arcs_lead_a_inferred,
				"lead_a_inferred_pct": snappedf(100.0 * float(late1370_arcs_lead_a_inferred) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"any_lead_inferred_count": late1370_arcs_any_inferred,
				"any_lead_inferred_pct": snappedf(100.0 * float(late1370_arcs_any_inferred) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
			},
			"post_1349_active_at_end": {
				"active_total": end_active.size(),
				"lead_a_explicit": end_active_post1349_lead_a_exp,
				"any_lead_explicit": end_active_post1349_any_exp,
				"lead_a_inferred": end_active_post1349_lead_a_inf,
				"any_lead_inferred": end_active_post1349_any_inf,
			},
		},
		"save_checkpoints": save_samples,
		"phase1_samples": {
			"y1350_1400_headlines": y1350_headline_samples,
			"cast_biographies": cast_mem_report["sample_biographies"],
		},
	}

	print("[Gate2 Phase1] seed=%d | cast16 p50=%.2fy p95=%.2fy | all_cast p50=%.2fy p95=%.2fy | timeout=%.2f%% (%d/%d, soft_pivot=%d) | mem100y(n=%d) tot=%.1f/%.2f kinds=%.1f/%.2f | prose(n=%d, hyg=%d, lint=%d, sw=%d) EN(H=%.3f/%.3f top10=%.2f%% dup=%.2f%%) VI(H=%.3f/%.3f top10=%.2f%% dup=%.2f%%) | ms=%d/%d lin=%d" % [
		seed_v,
		float(turn_interval_stats["p50"]),
		float(turn_interval_stats["p95"]),
		float(all_cast_interval_stats["p50"]),
		float(all_cast_interval_stats["p95"]),
		arc_timeout_rate_pct,
		timeout_count,
		total_closed_arcs,
		soft_pivot_count,
		int(cast_mem_report["cast_100y_count"]),
		float((cast_mem_report["memories_per_npc"] as Dictionary)["p50"]),
		float((cast_mem_report["memories_per_npc"] as Dictionary)["mean"]),
		float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["p50"]),
		float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["mean"]),
		prose_corpus_en.size(),
		prose_hygiene_violations,
		prose_grammar_lint_violations,
		prose_switch_failures,
		float(prose_en_stats["h_headline"]),
		float(prose_en_stats["h_stem"]),
		float(prose_en_stats["top10_stem_pct"]),
		float(prose_en_stats["exact_dup_pct"]),
		float(prose_vi_stats["h_headline"]),
		float(prose_vi_stats["h_stem"]),
		float(prose_vi_stats["top10_stem_pct"]),
		float(prose_vi_stats["exact_dup_pct"]),
		milestones_started_total,
		milestones_resolved_total,
		dao_lineages_end,
	])

	var p2_eras_str_parts: PackedStringArray = PackedStringArray()
	for raw_pe in Array(phase2_gates["dynamic_eras"]):
		var pe: Dictionary = raw_pe as Dictionary
		var pey: String = str(pe["end_year"]) if int(pe["end_year"]) >= 0 else "open"
		p2_eras_str_parts.append("%s(%d-%s)" % [str(pe["archetype_id"]), int(pe["start_year"]), pey])
	var p2_ruins_k: Dictionary = phase2_gates["permanent_ruins_by_kind"] as Dictionary
	var p2_ruins_s: Dictionary = phase2_gates["permanent_ruins_by_status"] as Dictionary
	var p2_top6_parts: PackedStringArray = PackedStringArray()
	for raw_t6 in Array(phase2_gates["great_powers_top6"]):
		var t6: Dictionary = raw_t6 as Dictionary
		p2_top6_parts.append("#%d:%s(%.0f)" % [int(t6["rank"]), str(t6["sect_id"]), float(t6["power_score"])])
	print("[Gate2 Phase2] seed=%d | eras=%d (distinct=%d, post1350=%d, lt30=%d, gt75=%d) [%s] | gp_shifts=%d (max_greats=%d, heg=%s ratio=%.3f) [%s] | ruins=%d (formed=%d map=%d | sect_fall=%d mega=%d ht=%d | ruined=%d scarred=%d) | series=%d pts (%d B gz / %d B raw) | pass_all=%s" % [
		seed_v,
		int(phase2_gates["dynamic_eras_total"]),
		int(phase2_gates["dynamic_eras_distinct"]),
		int(phase2_gates["dynamic_eras_post_1350"]),
		int(phase2_gates["dynamic_eras_short_lt_30y"]),
		int(phase2_gates["dynamic_eras_over_75y"]),
		", ".join(p2_eras_str_parts),
		int(phase2_gates["great_power_shifts_total"]),
		int(phase2_gates["max_active_great_sects"]),
		str(phase2_gates["hegemon_id"]) if str(phase2_gates["hegemon_id"]) != "" else "none",
		float(phase2_gates["hegemony_ratio"]),
		", ".join(p2_top6_parts),
		int(phase2_gates["permanent_ruins_total"]),
		int(phase2_gates["permanent_ruins_formed_total"]),
		int(phase2_gates["permanent_ruins_map_active"]),
		int(p2_ruins_k.get("sect_fall", 0)),
		int(p2_ruins_k.get("mega_battle", 0)),
		int(p2_ruins_k.get("ht_fall", 0)),
		int(p2_ruins_s.get("ruined", 0)),
		int(p2_ruins_s.get("scarred_landmark", 0)),
		int(phase2_gates["annual_series_points"]),
		int(phase2_gates["annual_series_gz_bytes"]),
		int(phase2_gates["annual_series_raw_bytes"]),
		str(phase2_gates["pass_all_phase2_gates"]),
	])

	print("[Gate2 Grand-Sim v2] seed=%d | pool_min=%.3fs (dips=%d) | HT=%d/%d/%d/final=%d | cast_beat_yr p50=%.2f p95=%.2f p99=%.2f | arc_climax=%d | sav=%.2fMiB gz / %.2fMiB utf8 / %.0fms | tick=%.1fms (p99=%.1fms)" % [
		seed_v,
		pool_min_snapped,
		pool_below_2s_count,
		int(ht_stats["min"]),
		int(ht_stats["p50"]),
		int(ht_stats["max"]),
		ht_final,
		float(turn_interval_stats["p50"]),
		float(turn_interval_stats["p95"]),
		float(turn_interval_stats["p99"]),
		arc_climax_total,
		float(y1400_ckpt.get("gzip_mib", 0.0)),
		float(y1400_ckpt.get("utf8_mib", 0.0)),
		float(y1400_ckpt.get("load_ms", 0.0)),
		float(tick_tot_stats["mean"]),
		float(tick_tot_stats["p99"]),
	])

	print("[Gate2 Cycle2] seed=%d preset=%s | heg=%d shatters=%d schisms=%d r6_lt10y=%d | eras_forced=%.1f%% distinct=%d | max_ruins_pl=%d lin=%d | KD=%d->%d (%.1f%%) | ms_pct=%.1f%% non_climax=%.1f%% max_gap=%.1fy | items=%d sav=%.2fMiB | sr_identical=%s r2r_identical=%s | hl(macro=%d rout=%.1f%% dup=%d mis=%d vi_in_en=%d top50_coda_rep=%d) | bios20(gap=%dy bio_coda_rep=%d raw=%d vi_in_en=%d vi_en=%d faded=%d rel=%d/%d/%d/%d/%d/%d)" % [
		seed_v,
		preset_name,
		int(cycle2_kpis["hegemon_changes"]),
		int(cycle2_kpis["organic_sect_shatters"]),
		int(cycle2_kpis["organic_sect_schisms"]),
		int(cycle2_kpis["rank6_reentries_lt_10y"]),
		float(cycle2_kpis["era_transitions_forced_pct"]),
		int(cycle2_kpis["distinct_eras"]),
		int(cycle2_kpis["max_ruins_per_place"]),
		int(cycle2_kpis["lineages_end"]),
		kd_start,
		kd_end,
		kd_drift_pct,
		milestones_pct_of_watched_beats,
		arc_non_climax_pct,
		float(turn_interval_stats["max"]),
		items_end_cnt,
		float(cycle2_kpis["sav_utf8_mib"]),
		str(save_reload_continue_bit_identical),
		str(reloaded_vs_reloaded_bit_identical),
		int(headlines_audit["headlines_macro_count"]),
		float(headlines_audit["headlines_routine_pct"]),
		int(headlines_audit["headlines_duplicate_core_count"]),
		int(headlines_audit["headlines_en_vi_scene_mismatch"]),
		int(headlines_audit["headlines_vi_in_en_leaks"]),
		int(cycle2_kpis["max_coda_repeat_in_top50"]),
		int(random_bios_audit["max_gap_years"]),
		int(cycle2_kpis["max_coda_repeat_in_bio"]),
		int(random_bios_audit["raw_reason_tokens"]),
		int(random_bios_audit["vi_in_en_leaks"]),
		int(random_bios_audit["vi_en_item_leaks"]),
		int(random_bios_audit["faded_tie_stubs"]),
		bio_rel_sworn_spouse,
		bio_rel_dup_marriages,
		bio_rel_spouse_disciple,
		bio_rel_sworn_disciple,
		bio_rel_overlapping_mar,
		bio_rel_unexplained_remar,
	])
	print("[Gate2 Cycle12] seed=%d | branch=%s | sworn_kill_no_fallout=%d md_kill_no_fallout=%d | top6_exit_shat=%d double_ruin=%d | ap0_band=%s" % [
		seed_v,
		str(result["git_branch"]),
		bio_rel_sworn_kill_no_fallout,
		bio_rel_md_kill_no_fallout,
		top50_t6_shat,
		top50_dbl_ruin,
		str((ac_og_30_bands["0"] as Dictionary)["target_band"]),
	])

	print("[Gate2 Cycle9] seed=%d | sr_splits=%d (all_ok=%s) | sem_viol=%d | tid_mis=%d coda_dir=%d op_scene=%d micro_g=%d max_op_rep=%d bio_body_reuse=%d | ap_50y(0/4/16)=%.2f/%.2f/%.2f | y1400_save=%s" % [
		seed_v,
		sr_split_results.size(),
		str(save_reload_continue_bit_identical),
		int(semantic_ledger_audit.get("total_violations", 0)),
		int(headlines_audit.get("headlines_en_vi_template_id_mismatch", 0)),
		int(headlines_audit.get("coda_direction_mismatch", 0)),
		int(headlines_audit.get("opener_scene_mismatch", 0)),
		int(cycle2_kpis.get("en_micro_grammar_leaks", 0)),
		int(headlines_audit.get("max_opener_repeat_in_top50", 0)),
		int(random_bios_audit.get("verbatim_bio_body_reuse", 0)),
		float((auto_pause_by_watch["0"] as Dictionary)["pauses_per_50y"]),
		float((auto_pause_by_watch["4"] as Dictionary)["pauses_per_50y"]),
		float((auto_pause_by_watch["16"] as Dictionary)["pauses_per_50y"]),
		str(not y1400_ckpt.is_empty()),
	])
	print("[Gate2 Cycle10] seed=%d | ac_na_19=%s (%.3f) | ht_turn=%d (asc=%d d=%d) | wars_end=%d(y1350=%d top50=%d) wdecl_max=%d | sem(sect=%d fm=%d bcd=%d) | ap16_win=%d/%d(refills=%d) | ckpts_ok=%s max_utf8=%.2fMiB | head=%s tree=%s" % [
		seed_v,
		str(bool((grand_sim_v2_gates["ac_na_19"] as Dictionary)["pass_distinct_kinds_ge_6"])),
		float((grand_sim_v2_gates["ac_na_19"] as Dictionary)["cast_100y_distinct_kinds_mean"]),
		ht_turnover_events,
		ht_ascensions_total,
		ht_deaths_total,
		wars_ended_total,
		y1350_war_ended_count,
		int(headlines_audit.get("top50_war_ended_count", 0)),
		int(headlines_audit.get("top50_max_war_decl_per_pair", 0)),
		int(semantic_ledger_audit.get("sect_change_missing_ledger", 0)),
		int(semantic_ledger_audit.get("first_meeting_with_known_other", 0)),
		int(semantic_ledger_audit.get("character_bio_coda_direction_mismatch", 0)),
		int((auto_pause_by_watch["16"] as Dictionary)["in_band_12_28_windows"]),
		int((auto_pause_by_watch["16"] as Dictionary)["total_50y_windows"]),
		int((auto_pause_by_watch["16"] as Dictionary)["auto_refills_count"]),
		str(bool((grand_sim_v2_gates["save_sizes_summary"] as Dictionary)["pass_all_checkpoints_utf8_le_45mib"])),
		float((grand_sim_v2_gates["save_sizes_summary"] as Dictionary)["max_utf8_mib"]),
		str(result["git_head"]).left(10),
		str(result["git_write_tree"]).left(10),
	])

	var samples_md: String = str(cfg.get("samples_md", ""))
	if samples_md != "":
		if _write_samples_markdown(
			samples_md, seed_v, seasons, ratings_on, sim_hash, headlines_audit, random_bios_audit, Array(cast_mem_report["sample_biographies"])
		):
			print("[Gate2] Samples markdown written to %s" % samples_md)
		else:
			printerr("ERROR: failed to write samples markdown to %s" % samples_md)
			return 1

	var out_json: String = str(cfg["out_json"])
	if out_json != "":
		var abs_out: String = _resolve_out_path(out_json)
		var parent: String = abs_out.get_base_dir()
		if parent != "":
			DirAccess.make_dir_recursive_absolute(parent)
		var f := FileAccess.open(abs_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(result, "  ", true, true))
			f.close()
			print("[Gate2] JSON telemetry written to %s" % abs_out)
		else:
			printerr("ERROR: failed to write JSON to %s" % abs_out)
			return 1
	else:
		print(JSON.stringify(result))
	return 0


# ==============================================================================
# Gate 5b — Release-Export Smoke (`AC-OG-25`, Release `ADR-0014`, Y1400 Load)
# ==============================================================================


static func _sample_memory_mb() -> Dictionary:
	var static_b: int = OS.get_static_memory_usage()
	var peak_b: int = OS.get_static_memory_peak_usage()
	var rss_mb: float = 0.0
	var os_name: String = OS.get_name().to_lower()
	if os_name == "windows":
		var ps_out: Array = []
		var ec: int = OS.execute(
			"powershell",
			["-NoProfile", "-Command", "(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()],
			ps_out,
			false
		)
		if ec == 0 and not ps_out.is_empty():
			var raw_ws: String = str(ps_out[0]).strip_edges()
			if raw_ws.is_valid_int() or raw_ws.is_valid_float():
				rss_mb = float(raw_ws) / (1024.0 * 1024.0)
	elif FileAccess.file_exists("/proc/self/status"):
		var sf := FileAccess.open("/proc/self/status", FileAccess.READ)
		if sf != null:
			while not sf.eof_reached():
				var ln: String = sf.get_line()
				if ln.begins_with("VmRSS:"):
					var parts: PackedStringArray = ln.substr(6).strip_edges().split(" ", false)
					if not parts.is_empty() and parts[0].is_valid_float():
						rss_mb = float(parts[0]) / 1024.0
					break
	var mem_info: Dictionary = OS.get_memory_info()
	if rss_mb <= 0.0:
		rss_mb = float(static_b) / (1024.0 * 1024.0)
	return {
		"memory_static_mb": snappedf(float(static_b) / (1024.0 * 1024.0), 0.01),
		"memory_static_peak_mb": snappedf(float(peak_b) / (1024.0 * 1024.0), 0.01),
		"memory_rss_mb": snappedf(rss_mb, 0.01),
		"system_physical_mb": snappedf(float(mem_info.get("physical", 0)) / (1024.0 * 1024.0), 0.01),
	}


static func _load_gd(data_dir: String, ratings_on: bool, obs_stride: int = -1, obs_budget: int = -1) -> GameData:
	var gd: GameData = GameData.load_from(data_dir)
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return null
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = ratings_on
	if obs_stride > 0 and gd.registry.has_file("observer_mode"):
		var obs_f: Dictionary = gd.file("observer_mode")
		var rat_d: Dictionary = obs_f.get("ratings", {}) as Dictionary
		rat_d["observer_rating_stride"] = obs_stride
		if obs_budget > 0:
			rat_d["observer_season_fight_budget"] = obs_budget
			if obs_budget > int(rat_d.get("budget_max", 20000)):
				rat_d["budget_max"] = obs_budget
			if obs_budget > int(rat_d.get("budget_safe_10x_max", 8000)):
				rat_d["budget_safe_10x_max"] = obs_budget
		obs_f["ratings"] = rat_d
	gd.setup(gd.registry)
	gd.freeze()
	return gd


static func _top_n_living_rated_ids(s: GameSession, n: int) -> Array[String]:
	var scored: Array = []
	var ratings_tbl: Dictionary = s.db.table_view(RatingService.TABLE)
	for p_v in s.db.living():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var rrec_v: Variant = ratings_tbl.get(pid, null)
		var is_prov: bool = true
		var r_val: float = 0.0
		if rrec_v is Dictionary:
			var rrec: Dictionary = rrec_v as Dictionary
			if str(rrec.get("state", "")) == RatingService.GONE:
				continue
			is_prov = str(rrec.get("state", "")) == RatingService.PROVISIONAL
			r_val = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
		else:
			r_val = s.ratings.ladder.provisional(int(p.get("realm_index", 0)), int(p.get("stage", 0)), s.gd)
		scored.append({"pid": pid, "prov": is_prov, "rating": r_val})
	scored.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: bool = bool(a["prov"])
			var pb: bool = bool(b["prov"])
			if pa != pb:
				return not pa
			var ra: float = float(a["rating"])
			var rb: float = float(b["rating"])
			if not is_equal_approx(ra, rb):
				return ra > rb
			return str(a["pid"]) < str(b["pid"])
	)
	var out: Array[String] = []
	for i in range(mini(n, scored.size())):
		out.append(str((scored[i] as Dictionary)["pid"]))
	return out


static func _teardown_smoke_session(s: GameSession, extra_db: WorldDB = null) -> void:
	var db_id: int = 0
	if s != null:
		if s.db != null:
			db_id = s.db.get_instance_id()
		s.shutdown()
		if db_id != 0:
			s.release_transient_caches(db_id)
		s.db = null
	if extra_db != null and db_id == 0:
		db_id = extra_db.get_instance_id()
	if db_id != 0:
		GameSession.evict_all_caches(db_id)
		WorldDB.evict_all_caches(db_id)


static func _evict_gd_static_caches(gd_id: int, tree: DaoDoTree = null) -> void:
	if gd_id == 0:
		return
	if tree != null and tree._units_arr_gd_id == gd_id:
		tree._units_arr_gd_id = 0
		tree._units_arr_frozen = false
		tree._units_arr_reg = null
		tree._units_arr_labels = null
		tree._units_arr_dict = {}
		tree._units_arr_dict_size = -1
	var map_specs: Array = [
		["res://src/gameplay/build/build_generator.gd", ["_gd_neg_slots_cache", "_combat_halls_by_gd", "_tech_tpl_cache", "_alloc_lib_cache", "_tree_alloc_cache", "_starter_cfg_cache"], []],
		["res://src/gameplay/build/build_generator_canon_cache.gd", ["_cache"], []],
		["res://src/gameplay/build/build_generator_fast.gd", ["_learn_cfg_cache", "_skill_cfg_cache", "_variant_tpl_cache", "_equip_role_cache", "_names_cfg_cache", "_edges_cfg_cache", "_create_cfg_cache", "_focus_cache", "_sect_taught_cache", "_diag_fast_cache", "_tree_re_cache"], []],
		["res://src/gameplay/character/beast_keeper.gd", ["_npc_upkeep_cache"], []],
		["res://src/gameplay/character/companion_rules.gd", ["_spirit_garden_nodes_cache"], []],
		["res://src/gameplay/character/linh_can.gd", ["_land_cache"], []],
		["res://src/gameplay/character/npc_traits.gd", ["_cache"], ["_last_cat"]],
		["res://src/gameplay/character/stat_sheet.gd", ["_gd_units_cache"], ["_last_meta"]],
		["res://src/gameplay/combat/combat_power.gd", ["_cp_cache"], ["_last_cfg"]],
		["res://src/gameplay/combat/fight/build_file_compiler.gd", ["_lookup_cache"], []],
		["res://src/gameplay/combat/fight/combat_constants.gd", ["_cache"], []],
		["res://src/gameplay/combat/fight/fighter_compiler_fast.gd", ["_ck_cache"], ["_last_ck"]],
		["res://src/gameplay/cultivation/cong_phap.gd", ["_cfg_cache"], ["_last_cfg"]],
		["res://src/gameplay/dao/dao_way.gd", ["_cache"], ["_last_cat"]],
		["res://src/gameplay/dao_do/dao_do_tree.gd", ["_cache", "_effect_nodes_by_name_cache"], []],
		["res://src/gameplay/dao_do/dao_do_mastery.gd", ["_tree_cache", "_gd_cache"], []],
		["res://src/gameplay/dao_do/native_dao_do_allocator.gd", ["_config_cache"], []],
		["res://src/gameplay/economy/craft_economy.gd", ["_specs_cache", "_recipe_meta_cache", "_native_meta_cache"], []],
		["res://src/gameplay/economy/market_auctions.gd", ["_gd_cache"], []],
		["res://src/gameplay/economy/market_pavilion.gd", ["_pool_cache"], []],
		["res://src/gameplay/economy/trade_goods.gd", ["_unit_val_cache"], []],
		["res://src/gameplay/economy/world_economy.gd", ["_region_neighbours_cache", "_native_econ_meta_cache", "_kind_cache", "_class_cache"], []],
		["res://src/gameplay/events/npc_event_fast_path.gd", ["_norm_cache_by_gd"], []],
		["res://src/gameplay/items/equip_slots.gd", ["_cfg_cache"], ["_last_cfg"]],
		["res://src/gameplay/items/item_factory.gd", ["_gd_cache"], []],
		["res://src/gameplay/items/item_sets.gd", ["_frozen_cache", "_mutable_cache"], []],
		["res://src/gameplay/relationships/ties_fast.gd", ["_cfg_cache"], []],
		["res://src/gameplay/sects/sect_economy.gd", ["_cfg_cache"], []],
		["res://src/gameplay/sects/sect_politics_fast.gd", ["_cfg_cache", "_om_tuning_cache", "_schism_bias_cache", "_schism_turb_cache"], []],
		["res://src/gameplay/sects/sect_works.gd", ["_live_kinds_cache"], []],
		["res://src/gameplay/world/cast_builds.gd", ["_beast_count_cache", "_tpl_cache"], []],
		["res://src/gameplay/world/cave_abode.gd", ["_grid_cache", "_npc_cfg_cache"], []],
		["res://src/gameplay/world/great_projects_catalog.gd", ["_geo_cache"], []],
		["res://src/gameplay/world/npc_travel_cost_matrix.gd", ["_gd_key_cache"], []],
		["res://src/gameplay/world/npc_world_pull_fast.gd", ["_swe_index_by_gd"], []],
		["res://src/gameplay/world/province_buildings.gd", ["_kind_meta_cache"], []],
		["res://src/gameplay/world/provinces_geo.gd", ["good_meta"], []],
		["res://src/gameplay/world/s8_fast_cache.gd", ["_swe_sched_by_gd"], []],
		["res://src/gameplay/world/talent_place.gd", ["_curve_lut_cache"], []],
		["res://src/gameplay/world/world_pruning_index.gd", ["_courtship_keys_by_gd", "_lineage_lookup_by_gd"], []],
	]
	for spec_v in map_specs:
		var spec: Array = spec_v as Array
		var sc: Script = load(str(spec[0])) as Script
		if sc == null:
			continue
		for dict_name in (spec[1] as Array):
			var dv: Variant = sc.get(str(dict_name))
			if dv is Dictionary:
				(dv as Dictionary).erase(gd_id)
		var last_fields: Array = spec[2] as Array
		if not last_fields.is_empty():
			var lid_v: Variant = sc.get("_last_gd_id")
			if lid_v != null and int(lid_v) == gd_id:
				sc.set("_last_gd_id", 0)
				for lf in last_fields:
					sc.set(str(lf), {})
	var wsbe_sc: Script = load("res://src/gameplay/world/world_sim_backend_ext.gd") as Script
	if wsbe_sc != null and int(wsbe_sc.get("_auc_gd_meta_id")) == gd_id:
		wsbe_sc.set("_auc_gd_meta_id", 0)
		wsbe_sc.set("_auc_gd_meta_frozen", false)
		wsbe_sc.set("_auc_gd_meta_srcs", [])
		wsbe_sc.set("_auc_gd_meta", {})
		wsbe_sc.set("_auc_cfg", {})
	var ddm_sc: Script = load("res://src/gameplay/dao_do/dao_do_mastery.gd") as Script
	if ddm_sc != null and int(ddm_sc.get("_last_gd_id")) == gd_id:
		ddm_sc.set("_last_gd_id", 0)
		ddm_sc.set("_last_gd_cat", {})
	var nefp_sc: Script = load("res://src/gameplay/events/npc_event_fast_path.gd") as Script
	if nefp_sc != null and int(nefp_sc.get("_last_norm_gd_id")) == gd_id:
		nefp_sc.set("_last_norm_gd_id", 0)
		nefp_sc.set("_last_norm_gd_wr", null)
		nefp_sc.set("_last_norm_gd_frozen", false)
		nefp_sc.set("_last_norm_st", {})
	var tf_sc: Script = load("res://src/gameplay/relationships/ties_fast.gd") as Script
	if tf_sc != null and int(tf_sc.get("_last_gd_id")) == gd_id:
		tf_sc.set("_last_gd_id", 0)
		tf_sc.set("_last_entry", [])
		tf_sc.set("_last_wr", null)
	var gpc_sc: Script = load("res://src/gameplay/world/great_projects_catalog.gd") as Script
	if gpc_sc != null and int(gpc_sc.get("_last_geo_gd_id")) == gd_id:
		gpc_sc.set("_last_geo_gd_id", 0)
		gpc_sc.set("_last_geo_idx", {})
		gpc_sc.set("_last_geo_frozen", false)
	var mp_sc: Script = load("res://src/gameplay/economy/market_pavilion.gd") as Script
	if mp_sc != null:
		var ci_v: Variant = mp_sc.get("_cached_items")
		if ci_v != null and ci_v is ItemFactory and (ci_v as ItemFactory)._gd != null and (ci_v as ItemFactory)._gd.get_instance_id() == gd_id:
			mp_sc.set("_cached_items", null)
		var cm_v: Variant = mp_sc.get("_cached_mkt")
		if cm_v != null and cm_v is Market and (cm_v as Market)._gd != null and (cm_v as Market)._gd.get_instance_id() == gd_id:
			mp_sc.set("_cached_mkt", null)
	var nm_sc: Script = load("res://src/gameplay/world/npc_milestones.gd") as Script
	if nm_sc != null:
		var nm_gd_v: Variant = nm_sc.get("_ms_cfg_gd_ref")
		if nm_gd_v is Object and (nm_gd_v as Object).get_instance_id() == gd_id:
			nm_sc.set("_ms_cfg_gd_ref", null)
			nm_sc.set("_ms_cfg_cached", {})
	var nae_sc: Script = load("res://src/gameplay/world/npc_agency_engine.gd") as Script
	if nae_sc != null:
		nae_sc.set("_last_compiled_cfg_ref", {})
		nae_sc.set("_last_compiled_ambs", {})
	var narc_sc: Script = load("res://src/gameplay/world/npc_arc_engine.gd") as Script
	if narc_sc != null:
		narc_sc.set("_tick_nat", {})
		narc_sc.set("_cached_agency_doc_ref", {})
		narc_sc.set("_cached_fam_doc_ref", {})
		narc_sc.set("_cached_fam_idx", {})
	var ncr_sc: Script = load("res://src/gameplay/world/npc_colocation_resolver.gd") as Script
	if ncr_sc != null:
		ncr_sc.set("_coloc_outcome_w_cfg_ref", {})
	var afh_sc: Script = load("res://src/gameplay/economy/auction_fast_helpers.gd") as Script
	if afh_sc != null:
		if int(afh_sc.get("_if_gd_id")) == gd_id:
			afh_sc.set("_if_gd_id", 0)
			afh_sc.set("_if_inst", null)
		if int(afh_sc.get("_rank_w_gd_id")) == gd_id:
			afh_sc.set("_rank_w_gd_id", 0)
			var rwm: Variant = afh_sc.get("_rank_w_map")
			if rwm is Dictionary:
				(rwm as Dictionary).clear()
	if Market._stock_pools_gd_id == gd_id:
		Market._stock_pools_gd_id = 0
		Market._stock_pools_cache.clear()


static func _build_smoke_base_ttdb(gd_on: GameData, tree: DaoDoTree, seed_v: int) -> Dictionary:
	var t_wg0: int = Time.get_ticks_usec()
	var rng_wg := RandomNumberGenerator.new()
	rng_wg.seed = seed_v
	var builder := WorldBuilder.new(gd_on, tree)
	var base_db: WorldDB = builder.generate(rng_wg, str(seed_v))
	var wg_s: float = float(Time.get_ticks_usec() - t_wg0) / 1_000_000.0
	var living_cnt: int = base_db.living().size()
	var base_db_id: int = base_db.get_instance_id()
	var raw_snap: Dictionary = base_db.to_dict(false)
	var enc_base: Dictionary = _SaveBinaryCodec.encode(raw_snap)
	var ttdb := PackedByteArray()
	var fallback_snap: Dictionary = {}
	if bool(enc_base.get("ok", false)):
		ttdb = enc_base["bytes"] as PackedByteArray
	else:
		fallback_snap = raw_snap
	raw_snap = {}
	enc_base = {}
	builder = null
	base_db = null
	GameSession.evict_all_caches(base_db_id)
	WorldDB.evict_all_caches(base_db_id)
	return {
		"wg_s": wg_s,
		"living_count": living_cnt,
		"ttdb": ttdb,
		"fallback_snap": fallback_snap,
	}


static func _profile_observer_run(
	gd: GameData,
	tree: DaoDoTree,
	pre_db: WorldDB,
	seed_v: int,
	warmup: int,
	seasons: int,
	bg_ratings: bool
) -> Dictionary:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm, tree)
	session.ratings_background = bg_ratings
	var t_init0: int = Time.get_ticks_usec()
	var init_res: Dictionary = session.new_game_with_world(seed_v, {}, pre_db, "observer")
	var init_s: float = float(Time.get_ticks_usec() - t_init0) / 1_000_000.0
	if not bool(init_res.get("ok", false)):
		_teardown_smoke_session(session, pre_db)
		session = null
		return {"ok": false, "error": str(init_res)}

	for _w in warmup:
		var wres: Dictionary = session.observer_step("10x", {"preset": "quiet"}, {})
		if not bool(wres.get("ok", false)):
			_teardown_smoke_session(session, pre_db)
			session = null
			return {"ok": false, "error": "warmup_fail: " + str(wres)}

	var step_samples: Dictionary = {}
	for k in _TICK_STEPS:
		step_samples[k] = []
	var s8_3_eval_ms: Array = []
	var s8_3_travel_ms: Array = []
	var s8_3_coloc_ms: Array = []
	var s8_3_arcs_ms: Array = []
	var s8_3_total_ms: Array = []
	var obs_wall_ms: Array = []

	var t_bench0: int = Time.get_ticks_usec()
	for s_i in seasons:
		var prof: Dictionary = {}
		session.ticker.profile_us = prof
		var ts0: int = Time.get_ticks_usec()
		var res: Dictionary = session.observer_step("10x", {"preset": "quiet"}, {})
		var step_us: int = Time.get_ticks_usec() - ts0
		session.ticker.profile_us = null
		if not bool(res.get("ok", false)):
			_teardown_smoke_session(session, pre_db)
			session = null
			return {"ok": false, "error": "step_fail_%d: %s" % [s_i, str(res)]}
		obs_wall_ms.append(float(step_us) / 1000.0)
		for k in _TICK_STEPS:
			(step_samples[k] as Array).append(float(int(prof.get(k, 0))) / 1000.0)
		var td: Dictionary = session.ticker.last_s8_3_timing
		var ev_ms: float = float(td.get("eval_ms", float(int(prof.get("S8_3_eval_us", 0))) / 1000.0))
		var tr_ms: float = float(td.get("travel_ms", float(int(prof.get("S8_3_travel_us", 0))) / 1000.0))
		var co_ms: float = float(td.get("coloc_ms", float(int(prof.get("S8_3_coloc_us", 0))) / 1000.0))
		var ar_ms: float = float(td.get("arcs_ms", float(int(prof.get("S8_3_arcs_us", 0))) / 1000.0))
		var tot_s83: float = float(int(prof.get("S8_3_agency", 0))) / 1000.0
		if tot_s83 <= 0.0:
			tot_s83 = float(td.get("total_s8_3_ms", ev_ms + tr_ms + co_ms + ar_ms))
		s8_3_eval_ms.append(ev_ms)
		s8_3_travel_ms.append(tr_ms)
		s8_3_coloc_ms.append(co_ms)
		s8_3_arcs_ms.append(ar_ms)
		s8_3_total_ms.append(tot_s83)
	var bench_s: float = maxf(0.0001, float(Time.get_ticks_usec() - t_bench0) / 1_000_000.0)
	var seasons_per_s: float = float(seasons) / bench_s

	var is_ratings_on: bool = session.ratings_on()
	var top50: Array[String] = _top_n_living_rated_ids(session, 50) if is_ratings_on else ([] as Array[String])
	var active_end: int = (session.db.npc_arcs().get("active", []) as Array).size()
	var end_year: int = session.year
	var ratings_diag: Dictionary = _capture_ratings_diag(session)
	var ratings_completed_diag: Dictionary = _capture_ratings_completed_diag(session)
	session._finish_ratings(false)
	var ratings_completed_post: Dictionary = _capture_ratings_completed_diag(session)
	if not ratings_completed_post.is_empty():
		ratings_completed_diag = ratings_completed_post
	_teardown_smoke_session(session, pre_db)
	session = null

	var step_stats: Dictionary = {}
	for k in _TICK_STEPS:
		step_stats[k] = _compute_float_stats(step_samples[k])

	return {
		"ok": true,
		"ratings_on": is_ratings_on,
		"ratings_background": bg_ratings,
		"ratings_last_batch_diag": ratings_diag,
		"ratings_last_completed_diag": ratings_completed_diag,
		"warmup": warmup,
		"seasons": seasons,
		"end_year": end_year,
		"active_arcs_end": active_end,
		"init_s": snappedf(init_s, 0.001),
		"bench_wall_s": snappedf(bench_s, 0.001),
		"seasons_per_s": snappedf(seasons_per_s, 0.02),
		"observer_step_wall_ms": _compute_float_stats(obs_wall_ms),
		"world_ticker_total_ms": step_stats["TOTAL"],
		"s8_3_agency_ms": _compute_float_stats(s8_3_total_ms),
		"s8_3_eval_ms": _compute_float_stats(s8_3_eval_ms),
		"s8_3_travel_ms": _compute_float_stats(s8_3_travel_ms),
		"s8_3_coloc_ms": _compute_float_stats(s8_3_coloc_ms),
		"s8_3_arcs_ms": _compute_float_stats(s8_3_arcs_ms),
		"step_breakdown_ms": step_stats,
		"top50": top50,
	}


static func _run_release_smoke(args: PackedStringArray) -> int:
	var mode: String = _arg(args, "--smoke-mode", "all").to_lower()
	var raw_seed: String = _arg(args, "--seed", "11")
	var seed_v: int = int(raw_seed) if raw_seed.is_valid_int() else 11
	var raw_seasons: String = _arg(args, "--seasons", "40")
	var seasons: int = maxi(1, int(raw_seasons) if raw_seasons.is_valid_int() else 40)
	var raw_warmup: String = _arg(args, "--warmup", "4")
	var warmup: int = maxi(0, int(raw_warmup) if raw_warmup.is_valid_int() else 4)
	var data_dir: String = _arg(args, "--data-dir", GameData.DEFAULT_DIR)
	var save_dir: String = _arg(args, "--save-dir", "user://phase4_gate2_saves")
	var save_slot: String = _arg(args, "--save-slot", "gate2_s11_n800")
	var late_save_dir: String = _arg(args, "--late-save-dir", save_dir)
	var late_save_slot: String = _arg(args, "--late-save-slot", "")
	var out_json: String = _arg(args, "--out-json", "")
	var git_head_fb: String = _arg(args, "--git-head", "")
	var git_tree_fb: String = _arg(args, "--git-tree", "")
	var git_head_s: String = _current_git_head_commit(git_head_fb)
	var git_tree_s: String = _current_git_write_tree(git_tree_fb)

	var out := {
		"probe": "phase4_gate5b_release_smoke",
		"git_head": git_head_s,
		"git_write_tree": git_tree_s,
		"git_short_commit": _current_git_short_commit(git_head_s),
		"mode": mode,
		"seed": seed_v,
		"seasons": seasons,
		"warmup": warmup,
		"build_kind": _build_kind(),
		"backend": _backend_kind(),
		"fight_core_native": ClassDB.class_exists(&"FightCore") or ClassDB.class_exists(&"FightCoreNative"),
		"godot_version": str(Engine.get_version_info().get("string", "")),
	}

	var gd_on: GameData = _load_gd(data_dir, true, 4, -1)
	if gd_on == null:
		return 1
	var tree: DaoDoTree = DaoDoTree.load_map(gd_on)

	print("[Gate5b] Start mode=%s seed=%d build=%s world_backend=%s fight_native=%s" % [
		mode, seed_v, str(out["build_kind"]), str(out["backend"]), str(out["fight_core_native"])
	])

	var base_snap: Dictionary = {}
	var base_ttdb := PackedByteArray()
	var memory_stages: Dictionary = {}
	if mode == "all" or mode == "perf" or mode == "ac_og_25":
		var built_base: Dictionary = _build_smoke_base_ttdb(gd_on, tree, seed_v)
		var wg_s: float = float(built_base["wg_s"])
		base_ttdb = built_base["ttdb"] as PackedByteArray
		base_snap = built_base["fallback_snap"] as Dictionary
		var living_n: int = int(built_base["living_count"])
		built_base = {}
		out["worldgen_s"] = snappedf(wg_s, 0.01)
		out["memory_y1201"] = _sample_memory_mb()
		memory_stages["after_worldgen_ttdb"] = out["memory_y1201"]
		print("[Gate5b] Generated base world seed=%d in %.2fs (living=%d, ttdb_bytes=%d) | mem_y1201=%s" % [
			seed_v, wg_s, living_n, base_ttdb.size(), str(out["memory_y1201"])
		])

	var clone_base_db := func() -> WorldDB:
		if not base_ttdb.is_empty():
			var dec_v: Variant = _SaveBinaryCodec.decode(base_ttdb)
			if dec_v is Dictionary:
				return WorldDB.from_dict(dec_v as Dictionary, false, false)
		return WorldDB.from_dict(base_snap, true, false)

	if mode == "all" or mode == "perf":
		# 1. Observer 10x Ratings-ON (warmup=4, 40s, stride=4, budget=6000, multi-worker ratings_background=true)
		var db_on: WorldDB = clone_base_db.call()
		var res_on: Dictionary = _profile_observer_run(gd_on, tree, db_on, seed_v, warmup, seasons, true)
		db_on = null
		if not bool(res_on.get("ok", false)):
			printerr("[Gate5b] ERROR perf ratings=on: " + str(res_on))
			return 1
		var res_on_clean: Dictionary = res_on.duplicate(true)
		res_on_clean.erase("top50")
		out["perf_observer_ratings_on"] = res_on_clean
		memory_stages["after_ratings_on"] = _sample_memory_mb()
		print("[Gate5b] Observer ratings=on (%ds, warmup=%d, bg=true): %.2f seasons/s | S8.3=%.2fms (p99=%.2fms) | tick=%.1fms (p99=%.1fms)" % [
			seasons, warmup, float(res_on["seasons_per_s"]),
			float((res_on["s8_3_agency_ms"] as Dictionary)["mean"]),
			float((res_on["s8_3_agency_ms"] as Dictionary)["p99"]),
			float((res_on["world_ticker_total_ms"] as Dictionary)["mean"]),
			float((res_on["world_ticker_total_ms"] as Dictionary)["p99"]),
		])

		# 2. Observer 10x Ratings-OFF (warmup=4, 40s)
		var gd_off: GameData = _load_gd(data_dir, false)
		if gd_off == null:
			return 1
		var gd_off_id: int = gd_off.get_instance_id()
		var db_off: WorldDB = clone_base_db.call()
		var res_off: Dictionary = _profile_observer_run(gd_off, tree, db_off, seed_v, warmup, seasons, false)
		db_off = null
		gd_off = null
		_evict_gd_static_caches(gd_off_id, tree)
		if not bool(res_off.get("ok", false)):
			printerr("[Gate5b] ERROR perf ratings=off: " + str(res_off))
			return 1
		var res_off_clean: Dictionary = res_off.duplicate(true)
		res_off_clean.erase("top50")
		out["perf_observer_ratings_off"] = res_off_clean
		memory_stages["after_ratings_off"] = _sample_memory_mb()
		print("[Gate5b] Observer ratings=off (%ds, warmup=%d): %.2f seasons/s | S8.3=%.2fms (p99=%.2fms) | tick=%.1fms (p99=%.1fms)" % [
			seasons, warmup, float(res_off["seasons_per_s"]),
			float((res_off["s8_3_agency_ms"] as Dictionary)["mean"]),
			float((res_off["s8_3_agency_ms"] as Dictionary)["p99"]),
			float((res_off["world_ticker_total_ms"] as Dictionary)["mean"]),
			float((res_off["world_ticker_total_ms"] as Dictionary)["p99"]),
		])

	if mode == "all" or mode == "ac_og_25":
		# 3. AC-OG-25 Ranking-Quality Benchmark (40s from Y1200, warmup=0, Seed 11 full world):
		#    Observer default (stride=4, budget=6000) vs Reference (stride=1, budget=60000) + Rising Contender (<=2 strides)
		var db_obs: WorldDB = clone_base_db.call()
		var res_obs: Dictionary = _profile_observer_run(gd_on, tree, db_obs, seed_v, 0, seasons, true)
		db_obs = null
		if not bool(res_obs.get("ok", false)):
			printerr("[Gate5b] ERROR ac_og_25 obs: " + str(res_obs))
			return 1
		var top50_obs: Array = res_obs.get("top50", []) as Array

		var gd_ref: GameData = _load_gd(data_dir, true, 1, 60000)
		if gd_ref == null:
			return 1
		var gd_ref_id: int = gd_ref.get_instance_id()
		var db_ref: WorldDB = clone_base_db.call()
		var res_ref: Dictionary = _profile_observer_run(gd_ref, tree, db_ref, seed_v, 0, seasons, true)
		db_ref = null
		gd_ref = null
		_evict_gd_static_caches(gd_ref_id, tree)
		if not bool(res_ref.get("ok", false)):
			printerr("[Gate5b] ERROR ac_og_25 ref: " + str(res_ref))
			return 1
		var top50_ref: Array = res_ref.get("top50", []) as Array

		var ref_set: Dictionary = {}
		for pid in top50_ref:
			ref_set[str(pid)] = true
		var overlap: int = 0
		for pid in top50_obs:
			if ref_set.has(str(pid)):
				overlap += 1

		# Rising contender test on 3rd independent clone (stride=4, budget=6000, bg=true)
		var db_c: WorldDB = clone_base_db.call()
		var llm_c := LlmService.new(gd_on)
		llm_c.enabled = false
		var s_c := GameSession.new(gd_on, llm_c, tree)
		s_c.ratings_background = true
		var init_c: Dictionary = s_c.new_game_with_world(seed_v, {}, db_c, "observer")
		if not bool(init_c.get("ok", false)):
			_teardown_smoke_session(s_c, db_c)
			s_c = null
			db_c = null
			printerr("[Gate5b] ERROR ac_og_25 contender init: " + str(init_c))
			return 1
		var top50_pre: Array[String] = _top_n_living_rated_ids(s_c, 50)
		var pre_set: Dictionary = {}
		for pid in top50_pre:
			pre_set[pid] = true
		var contender_pid: String = ""
		for p_v in s_c.db.living():
			if p_v is Dictionary:
				var pd: Dictionary = p_v as Dictionary
				var pid_c: String = str(pd.get("id", ""))
				if pid_c != "" and not pre_set.has(pid_c) and not bool(pd.get("is_beast", false)) and int(pd.get("realm_index", 0)) <= 1:
					contender_pid = pid_c
					break
		var cur_r: int = int(s_c.db.peek_record("people", contender_pid).get("realm_index", 0))
		var max_r: int = gd_on.realms().size() - 1
		for next_r in range(cur_r + 1, max_r + 1):
			var crec: Dictionary = s_c.db.get_record("people", contender_pid)
			crec["realm_index"] = next_r
			crec["stage"] = 0
			var band: Array = Ladder.band(gd_on, next_r)
			crec["level"] = int(band[0]) if not band.is_empty() else next_r * 10 + 1
			crec["age"] = 45.0
			s_c.db.put("people", crec)
			s_c.builds.on_breakthrough(contender_pid, str(s_c.seed_value), s_c.season_index())
		var final_crec: Dictionary = s_c.db.get_record("people", contender_pid)
		var top_band: Array = Ladder.band(gd_on, max_r)
		final_crec["level"] = int(top_band[1]) if top_band.size() >= 2 else int(final_crec.get("level", 50))
		final_crec["stage"] = Ladder.stage_of_level(gd_on, int(final_crec["level"]))
		final_crec["age"] = 45.0
		s_c.db.put("people", final_crec)

		var entered_season: int = -1
		var entered_strides: int = -1
		for step_s in range(1, 9):
			var st_r: Dictionary = s_c.observer_step("10x", {"preset": "quiet"}, {})
			if not bool(st_r.get("ok", false)):
				_teardown_smoke_session(s_c, db_c)
				s_c = null
				db_c = null
				return 1
			var top_now: Array[String] = _top_n_living_rated_ids(s_c, 50)
			var rrec_c: Dictionary = s_c.db.peek_record(RatingService.TABLE, contender_pid)
			if top_now.has(contender_pid) and str(rrec_c.get("state", "")) == RatingService.RATED:
				entered_season = step_s
				entered_strides = int(ceilf(float(step_s) / 4.0))
				break
		_teardown_smoke_session(s_c, db_c)
		s_c = null
		db_c = null
		llm_c = null

		out["ac_og_25"] = {
			"observer_40s_wall_s": res_obs["bench_wall_s"],
			"observer_seasons_per_s": res_obs["seasons_per_s"],
			"pass_throughput_ge_4_5": float(res_obs["seasons_per_s"]) >= 4.5,
			"reference_40s_wall_s": res_ref["bench_wall_s"],
			"reference_seasons_per_s": res_ref["seasons_per_s"],
			"top50_overlap": overlap,
			"top50_size": 50,
			"pass_overlap_ge_42": overlap >= 42,
			"contender_pid": contender_pid,
			"contender_entered_season": entered_season,
			"contender_entered_strides": entered_strides,
			"pass_contender_le_2_strides": entered_season > 0 and entered_strides <= 2,
		}
		print("[Gate5b] AC-OG-25: throughput=%.2f s/s (wall=%.2fs) | overlap=%d/50 | contender=%s entered s=%d (%d/2 strides)" % [
			float(res_obs["seasons_per_s"]), float(res_obs["bench_wall_s"]),
			overlap, contender_pid, entered_season, entered_strides
		])
		memory_stages["after_ac_og_25"] = _sample_memory_mb()

	# Release baseline snapshot buffers before measuring Y1400 save-load RSS.
	base_snap = {}
	base_ttdb = PackedByteArray()

	if mode == "all" or mode == "load":
		# 4. Release-Build Y1400 (200y) Save Load Time (3 trials: cold + 2 warm)
		var store := SaveStore.new(save_dir)
		var trials: Array = []
		var load_meta: Dictionary = {}
		for t_i in range(3):
			var llm_l := LlmService.new(gd_on)
			llm_l.enabled = false
			var loader := GameSession.new(gd_on, llm_l, tree)
			loader.ratings_background = false
			var tl0: int = Time.get_ticks_usec()
			var lres: Dictionary = loader.load_from_store(store, save_slot)
			var ls: float = float(Time.get_ticks_usec() - tl0) / 1_000_000.0
			var lok: bool = bool(lres.get("ok", false))
			if t_i == 0 and lok and loader.db != null:
				load_meta = {
					"year": loader.year,
					"season": loader.season,
					"mode": loader.session_mode(),
					"living_cultivators": _collect_census(gd_on, loader.db, loader.year)["living_cultivators"],
					"events_count": loader.db.count("events"),
					"people_total": loader.db.count("people"),
					"items_count": loader.db.count("items"),
					"active_arcs": (loader.db.npc_arcs().get("active", []) as Array).size(),
				}
				var mem_y1400: Dictionary = _sample_memory_mb()
				out["memory_y1400"] = mem_y1400
				memory_stages["y1400_load"] = mem_y1400
				load_meta["memory"] = mem_y1400
				print("[Gate5b] Memory Y1400: %s" % str(mem_y1400))
			_teardown_smoke_session(loader)
			loader = null
			llm_l = null
			trials.append({"trial": t_i + 1, "ok": lok, "load_s": snappedf(ls, 0.001), "error": "" if lok else str(lres)})
			print("[Gate5b] Load Y1400 trial %d: ok=%s load_s=%.3fs" % [t_i + 1, str(lok), ls])
		memory_stages["after_y1400_teardown"] = _sample_memory_mb()
		var load_vals: Array = []
		for tr in trials:
			if bool((tr as Dictionary)["ok"]):
				load_vals.append(float((tr as Dictionary)["load_s"]))
		out["release_y1400_load"] = {
			"save_dir": save_dir,
			"save_slot": save_slot,
			"trials": trials,
			"stats_s": _compute_float_stats(load_vals),
			"meta": load_meta,
		}

	if (mode == "all" or mode == "late_perf") and late_save_slot != "":
		# 5. Late-Game Y1380 Observer 10x Ratings-ON Benchmark (loaded directly from S11 Y1380 .sav)
		var lstore := SaveStore.new(late_save_dir)
		var llm_late := LlmService.new(gd_on)
		llm_late.enabled = false
		var s_late := GameSession.new(gd_on, llm_late, tree)
		s_late.ratings_background = true
		var t_ll0: int = Time.get_ticks_usec()
		var l_res: Dictionary = s_late.load_from_store(lstore, late_save_slot)
		var ll_s: float = float(Time.get_ticks_usec() - t_ll0) / 1_000_000.0
		if not bool(l_res.get("ok", false)):
			_teardown_smoke_session(s_late)
			printerr("[Gate5b] ERROR late_perf load (%s/%s): %s" % [late_save_dir, late_save_slot, str(l_res)])
			return 1
		var start_yr_late: int = s_late.year
		for _wl in warmup:
			var w_r: Dictionary = s_late.observer_step("10x", {"preset": "quiet"}, {})
			if not bool(w_r.get("ok", false)):
				_teardown_smoke_session(s_late)
				printerr("[Gate5b] ERROR late_perf warmup: %s" % str(w_r))
				return 1
		var l_step_samples: Dictionary = {}
		for lk in _TICK_STEPS:
			l_step_samples[lk] = []
		var l_s83_ms: Array = []
		var l_wall_ms: Array = []
		var t_lb0: int = Time.get_ticks_usec()
		for ls_i in seasons:
			var lprof: Dictionary = {}
			s_late.ticker.profile_us = lprof
			var lts0: int = Time.get_ticks_usec()
			var lsr: Dictionary = s_late.observer_step("10x", {"preset": "quiet"}, {})
			var l_us: int = Time.get_ticks_usec() - lts0
			s_late.ticker.profile_us = null
			if not bool(lsr.get("ok", false)):
				_teardown_smoke_session(s_late)
				printerr("[Gate5b] ERROR late_perf step %d: %s" % [ls_i, str(lsr)])
				return 1
			l_wall_ms.append(float(l_us) / 1000.0)
			for lk2 in _TICK_STEPS:
				(l_step_samples[lk2] as Array).append(float(int(lprof.get(lk2, 0))) / 1000.0)
			var ltd: Dictionary = s_late.ticker.last_s8_3_timing
			var lt_s83: float = float(int(lprof.get("S8_3_agency", 0))) / 1000.0
			if lt_s83 <= 0.0:
				lt_s83 = float(ltd.get("total_s8_3_ms", 0.0))
			l_s83_ms.append(lt_s83)
		var l_bench_s: float = maxf(0.0001, float(Time.get_ticks_usec() - t_lb0) / 1_000_000.0)
		var l_sps: float = float(seasons) / l_bench_s
		var l_step_stats: Dictionary = {}
		for lk3 in _TICK_STEPS:
			l_step_stats[lk3] = _compute_float_stats(l_step_samples[lk3])
		var l_census: Dictionary = _collect_census(gd_on, s_late.db, s_late.year)
		var l_end_yr: int = s_late.year
		_teardown_smoke_session(s_late)
		s_late = null
		llm_late = null
		memory_stages["after_late_perf"] = _sample_memory_mb()
		out["perf_late_game_ratings_on"] = {
			"ok": true,
			"save_dir": late_save_dir,
			"save_slot": late_save_slot,
			"load_s": snappedf(ll_s, 0.001),
			"start_year": start_yr_late,
			"end_year": l_end_yr,
			"warmup": warmup,
			"seasons": seasons,
			"bench_wall_s": snappedf(l_bench_s, 0.001),
			"seasons_per_s": snappedf(l_sps, 0.02),
			"observer_step_wall_ms": _compute_float_stats(l_wall_ms),
			"world_ticker_total_ms": l_step_stats["TOTAL"],
			"s8_3_agency_ms": _compute_float_stats(l_s83_ms),
			"step_breakdown_ms": l_step_stats,
			"living_cultivators_end": int(l_census["living_cultivators"]),
			"events_count_end": int(l_census["events_count"]),
			"items_count_end": int(l_census["items_count"]),
		}
		print("[Gate5b] Late-game Y%d->Y%d ratings=on (%ds, bg=true): %.2f seasons/s | S8.3=%.2fms (p99=%.2fms) | tick=%.1fms (p99=%.1fms)" % [
			start_yr_late, l_end_yr, seasons, l_sps,
			float((out["perf_late_game_ratings_on"]["s8_3_agency_ms"] as Dictionary)["mean"]),
			float((out["perf_late_game_ratings_on"]["s8_3_agency_ms"] as Dictionary)["p99"]),
			float((l_step_stats["TOTAL"] as Dictionary)["mean"]),
			float((l_step_stats["TOTAL"] as Dictionary)["p99"]),
		])

	var smoke_summary: Dictionary = {}
	if out.has("perf_observer_ratings_on"):
		var pon: Dictionary = out["perf_observer_ratings_on"] as Dictionary
		var pon_s83: Dictionary = pon["s8_3_agency_ms"] as Dictionary
		var pon_tk: Dictionary = pon["world_ticker_total_ms"] as Dictionary
		smoke_summary["early_ratings_on_s8_3_mean_ms"] = float(pon_s83["mean"])
		smoke_summary["early_ratings_on_s8_3_p99_ms"] = float(pon_s83["p99"])
		smoke_summary["early_ratings_on_tick_mean_ms"] = float(pon_tk["mean"])
		smoke_summary["early_ratings_on_tick_p99_ms"] = float(pon_tk["p99"])
	if out.has("perf_observer_ratings_off"):
		var poff: Dictionary = out["perf_observer_ratings_off"] as Dictionary
		var poff_s83: Dictionary = poff["s8_3_agency_ms"] as Dictionary
		var poff_tk: Dictionary = poff["world_ticker_total_ms"] as Dictionary
		smoke_summary["early_ratings_off_s8_3_mean_ms"] = float(poff_s83["mean"])
		smoke_summary["early_ratings_off_s8_3_p99_ms"] = float(poff_s83["p99"])
		smoke_summary["early_ratings_off_tick_mean_ms"] = float(poff_tk["mean"])
		smoke_summary["early_ratings_off_tick_p99_ms"] = float(poff_tk["p99"])
	if out.has("perf_late_game_ratings_on"):
		var plate: Dictionary = out["perf_late_game_ratings_on"] as Dictionary
		var plate_s83: Dictionary = plate["s8_3_agency_ms"] as Dictionary
		var plate_tk: Dictionary = plate["world_ticker_total_ms"] as Dictionary
		smoke_summary["late_ratings_on_s8_3_mean_ms"] = float(plate_s83["mean"])
		smoke_summary["late_ratings_on_s8_3_p99_ms"] = float(plate_s83["p99"])
		smoke_summary["late_ratings_on_tick_mean_ms"] = float(plate_tk["mean"])
		smoke_summary["late_ratings_on_tick_p99_ms"] = float(plate_tk["p99"])
	out["memory_stages"] = memory_stages
	if not memory_stages.is_empty():
		print("[Gate5b] Memory stages: %s" % JSON.stringify(memory_stages))
	out["summary"] = smoke_summary
	if not smoke_summary.is_empty():
		print("[Gate5b Summary] head=%s tree=%s | early_on(S8.3=%.2f/%.2fms tick=%.1f/%.1fms) | early_off(S8.3=%.2f/%.2fms tick=%.1f/%.1fms) | late_on(S8.3=%.2f/%.2fms tick=%.1f/%.1fms)" % [
			git_head_s.left(10), git_tree_s.left(10),
			float(smoke_summary.get("early_ratings_on_s8_3_mean_ms", 0.0)),
			float(smoke_summary.get("early_ratings_on_s8_3_p99_ms", 0.0)),
			float(smoke_summary.get("early_ratings_on_tick_mean_ms", 0.0)),
			float(smoke_summary.get("early_ratings_on_tick_p99_ms", 0.0)),
			float(smoke_summary.get("early_ratings_off_s8_3_mean_ms", 0.0)),
			float(smoke_summary.get("early_ratings_off_s8_3_p99_ms", 0.0)),
			float(smoke_summary.get("early_ratings_off_tick_mean_ms", 0.0)),
			float(smoke_summary.get("early_ratings_off_tick_p99_ms", 0.0)),
			float(smoke_summary.get("late_ratings_on_s8_3_mean_ms", 0.0)),
			float(smoke_summary.get("late_ratings_on_s8_3_p99_ms", 0.0)),
			float(smoke_summary.get("late_ratings_on_tick_mean_ms", 0.0)),
			float(smoke_summary.get("late_ratings_on_tick_p99_ms", 0.0)),
		])

	if out_json != "":
		var abs_out: String = _resolve_out_path(out_json)
		var parent: String = abs_out.get_base_dir()
		if parent != "":
			DirAccess.make_dir_recursive_absolute(parent)
		var f := FileAccess.open(abs_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(out, "  ", true, true))
			f.close()
			print("[Gate5b] JSON written to %s" % abs_out)
		else:
			printerr("ERROR: failed to write Gate5b JSON to %s" % abs_out)
			return 1
	else:
		print(JSON.stringify(out))
	return 0
