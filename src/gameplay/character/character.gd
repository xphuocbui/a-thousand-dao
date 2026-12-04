class_name Character
extends RefCounted
## One cultivator: the player or any NPC. The world database stores people as
## [method to_dict] records, so the player is "just a person" (Dwarf Fortress style)
## and every rule applies to everyone. Design: game-concept.md § Character Stats.
##
## Usage:
## [codeblock]
## var c := Character.new()
## c.name = "Lâm Vô Danh"
## c.thien_phu = {"ngo_tinh": 72, ...}
## c.linh_can = LinhCan.roll(gd, rng)
## var record: Dictionary = c.to_dict()
## var copy := Character.from_dict(record)
## [/codeblock]

# --- Identity -------------------------------------------------------------------
## World-database id ("p12"); empty until registered.
var id: String = ""
var name: String = ""
## "male" or "female".
var gender: String = "male"
## Age in years (fractional; one season = 0.25).
var age: float = 16.0
var alive: bool = true
## Free-text cause of death, empty while alive.
var death_cause: String = ""
## True for the player character.
var is_player: bool = false:
	set(v):
		is_player = v
		if v and not _diagram.is_empty() and diagram_preset_foreseen.is_empty():
			diagram_preset_foreseen = _diagram.duplicate(true)
## "thien_dinh" (rolled, achievements on) or "tu_dinh" (chosen, casual).
var birth_mode: String = "thien_dinh"
## Origin id from character_attributes.json ("tan_tu", "tong_mon", "gia_toc"), or "" for NPCs.
var origin: String = ""
## Archetype id from world_generation.json ("kiem_tu", ...).
var archetype: String = "tan_tu"
## Personality trait ids.
var traits: Array = []
## NPC Traits (#42): {personality: [ids], calling: id, fate: [ids], gained: [{id, expires, target}]}; see NpcTraits.
var npc_traits: Dictionary = {}
## NPC Relationships rule 15a: the stat rows the hook pass gives from ties ({stat, value, source, with}).
var tie_rows: Array = []
## NPC Relationships rule 6: the people the player met most recently, newest first (the player only).
var met_list: Array = []
## Formations rules 1-8: legacy/active Set combat diagram {id, level, placement: [art id per node], lay}; {} is the
## default line. For player characters, assigning [member diagram] also syncs [member diagram_preset_foreseen] so
## legacy fixtures and callers stay compatible with Q4b dual presets.
var _diagram: Dictionary = {}
var diagram: Dictionary:
	get:
		return _diagram
	set(v):
		_diagram = v.duplicate(true)
		if is_player:
			diagram_preset_foreseen = v.duplicate(true)
## Guidance Layer Q4b (formations.md Rule 9, OQ #8): player's default active combat formation diagram preset for
## FORESEEN fights ({id, level, placement, lay: bool}; {} is Plain Row). Additive under SAVE_VERSION = 3.
var diagram_preset_foreseen: Dictionary = {}
## Guidance Layer Q4b (formations.md Rule 9, OQ #8): player's default active combat formation diagram preset for
## AMBUSH and BLIND fights ({id, level, placement, lay: false}; {} is Plain Row). Additive under SAVE_VERSION = 3.
var diagram_preset_ambush: Dictionary = {}
## Formations rule 8: the diagrams this character knows, [{id, level}] (taught; crafting comes later). The default
## line is known to everyone and never listed.
var known_diagrams: Array = []
## Artifact Refining rule 6: repeatable named-item blueprint template ids learned this life (Array of Strings).
var known_blueprints: Array = []
## Talismans rule 6: discovered rare talisman pattern ids learned this life (Array of Strings).
var known_talisman_patterns: Array[String] = []
## Talismans rule 5d: active multi-season Phù Bảo sealing escrow (8-field Dictionary when active, else null).
var sealing_job: Variant = null
## Talismans rule 5d: remaining full seasons of Sealing Exhaustion (-30% cultivation_speed_pct, sealing locked).
var sealing_exhaustion_seasons: int = 0
## True for demon beasts (no sect, no items, no tree).
var is_beast: bool = false

# --- Innate ---------------------------------------------------------------------
## Thiên phú id -> 1..100.
var thien_phu: Dictionary = {}
var linh_can: LinhCan = LinhCan.new()

# --- Cultivation ------------------------------------------------------------------
var realm_index: int = 0
## Stage in the realm: 0 early, 1 middle, 2 late, 3 great perfection. Derived from level for
## the player; NPCs advance it directly and take the stage's first level (Realms rule 12).
var stage: int = 0
## Current cultivation level along the data-driven realm/stage ladder ([Ladder]).
var level: int = 1
## Highest level ever reached: points follow it, so no level pays twice.
var level_peak: int = 1
## The bar toward the next level, or the bottleneck bar at great perfection.
var tu_vi: float = 0.0
## Bare attempts used in this realm step.
var bare_attempts: int = 0
## Failed pill attempts in this realm step (failure insight).
var failed_pills: int = 0
## True once this realm step's talisman is used.
var talisman_used: bool = false
## Talismans (#18 Rule 5c): canonical alias for [member talisman_used] (per-realm-step Phá Cảnh Phù gate).
var talisman_used_this_breakthrough: bool:
	get:
		return talisman_used
	set(v):
		talisman_used = bool(v)
## q of each pill attempt made this realm step (Realms Formulas H).
var attempt_log: Array = []
## True once the Deity Transformation breakthrough insight is gained; kept.
var has_insight: bool = false
## Per-realm-step capability use: capability id (string) -> true.
var cap_used: Dictionary = {}
## Counted-chance combat meters carried between fights (Effects rule 12, Formulas A): meter id -> value in [0, 1).
var fight_meters: Dictionary = {}
## Extra lifespan from pills and treasures (years).
var lifespan_bonus: float = 0.0
## Current khí huyết as a fraction of max (1.0 = healthy).
var vitality: float = 1.0
## Pill toxicity 0..100.
var dan_doc: float = 0.0
## Heart demon 0..100.
var tam_ma: float = 0.0

# --- Possessions (item ids in the world database) ------------------------------
var linh_thach: int = 0
## Known techniques: key -> {def, layer, mastery, seal_seasons} (see CongPhap).
var techniques: Dictionary = {}
## Technique key in the main slot, or "".
var main_tech: String = ""
## Technique keys in the auxiliary slots ("" = empty).
var aux_tech: Array = ["", ""]
## Technique key in the second main slot (capability #6), or "".
var second_tech: String = ""
## Equipped artifact item ids, in equip order.
var equipped: Array = []
## Slots the player pinned pieces to: item id -> "weapon", "armour", "ring", "necklace" or "extra"
## (Item Database rule 11). An unpinned piece is placed by [method EquipSlots.assign].
var equip_slots: Dictionary = {}

# --- Đạo Đồ --------------------------------------------------------------
## Open Đạo Đồ node ids: the start first (free, Đạo Đồ rule 3), then the Dao marks and roads opened. [] until a
## start is chosen.
var tree_nodes: Array = []
## Unspent Đạo Đồ points.
var tree_points: int = 0
## The map baseline the tree state belongs to (Đạo Đồ rule 19; DaoDoTree.BASELINE). A save without it is from the
## generated map and is migrated once.
var tree_baseline: String = DaoDoTree.BASELINE
## Đạo Đồ Side-Trees (m2-gd-007, additive under SAVE_VERSION = 3):
## tree_id ("tech:<key>" or "item:<id>") -> {node_id: int rank (>= 1)}.
var side_tree_ranks: Dictionary = {}
## Đạo Đồ Cluster Masteries (additive under SAVE_VERSION = 3; omitted from to_dict() when empty):
## str(cluster_id) -> mastery_id (String). String keys for JSON round-trip fidelity (ADR-0011).
var dao_do_masteries: Dictionary = {}
## The Way (#39, m3-way-002, ADR-0016 Decision 4, additive under SAVE_VERSION = 3):
## Unlocked Way IDs in unlock order (player: 0..4; NPCs at Core Formation+: 0..1).
var ways_unlocked: Array = []
## Opened node IDs per Way: way_id (String) -> Array of int node IDs (includes free start_id = 0).
var way_nodes_open: Dictionary = {}
## Per-realm Way glimpse allowance tracker: str(realm_index) -> true, plus "avatar" -> true for R15b Fifth Dao.
var way_glimpses_used: Dictionary = {}
## The Way (#39, R15b, additive under SAVE_VERSION = 3): 5th Dao Way ID unlocked via Phân Thân capstone
## `The Avatar Walks` (stat lines scale at 0.5×). Omitted from to_dict() when empty.
var avatar_way_id: String = ""
## The Way (#39, R8, additive under SAVE_VERSION = 3): persisted pre-fight preparation choice presets
## (`source_id: String -> choice value`). Omitted from to_dict() when empty.
var prep_choice_presets: Dictionary = {}
## The Way (#39, R30, additive under SAVE_VERSION = 3): Ngọc Đạo *Slip for the Road* stored seen foe art ID
## (`""` when none). Omitted from to_dict() when empty.
var stored_jade_art: String = ""
## The Way (#39, R37, additive under SAVE_VERSION = 3): Si Đạo *Forget the Self* chosen tag (`""` when unset).
## Omitted from to_dict() when empty.
var si_chosen_tag: String = ""
## Authored canonical Way ID for fixed cast (may point to a future-shipped Way while `ways_unlocked` holds an alpha stand-in).
## Strictly additive under SAVE_VERSION = 3; omitted from to_dict() when empty.
var canonical_dao: String = ""
## Authored Dao facet focus ID for fixed cast (e.g. "pill_fire", "blade_intent").
## Strictly additive under SAVE_VERSION = 3; omitted from to_dict() when empty.
var dao_facet: String = ""
## Authored future awakening specification for fixed cast ({way_id, alpha_way_id, facet, trigger, awakened}).
## Strictly additive under SAVE_VERSION = 3; omitted from to_dict() when empty.
var scripted_dao: Dictionary = {}
## Great Projects (#49, d1-gp-001, ADR-0011, additive under SAVE_VERSION = 3):
## Absolute season index for which [member gp_st_raw_used] applies (`-1` when unused).
var gp_st_season: int = -1
## Per-sect raw standing points used via Great Project pledges this season (`sect_id: String -> int >= 0`).
var gp_st_raw_used: Dictionary = {}
## Active continuous Great Project active-perk access toggles (`place_id: String -> int last_paid_season`; additive SAVE_VERSION = 3).
var gp_access_toggles: Dictionary = {}
## Capability ids held (Character Stats rule 16). Only the Đạo Đồ adds to it.
var capabilities: Array = []
## Artifact Refining rule 9: equipped artifact item id attuned as Natal Treasure (Bản Mệnh Pháp Bảo), or "".
var natal_item_id: String = ""
## Artifact Refining rule 9: accumulated active seasons nourished on the attuned Natal Treasure (uncapped; Step 9b).
var natal_seasons: int = 0
## Artifact Refining rule 9: true while Natal Treasure sits past extra_limit == 0 at Step 9b (freezes natal_seasons).
var natal_paused: bool = false
## NPC Builds rule 7 & Formula F5 (additive SAVE_VERSION = 3): banked effective Natal nourishment seasons before active segment (NPCs).
var natal_base_seasons: int = 0
## NPC Builds rule 7 & Formula F5 (additive SAVE_VERSION = 3): absolute season when the active lazy Natal segment began (-1 unbound/paused/player).
var natal_anchor_season: int = -1
## Same-season attunement flag (transient): skips Step 9b during the attunement season itself (zero off-by-one).
var natal_attuned_this_season: bool = false
## Legacy compatibility alias for [member natal_item_id] (Story 006/007 migrates remaining readers).
var nurtured_id: String:
	get:
		return natal_item_id
	set(v):
		natal_item_id = v
## Legacy compatibility alias for [member natal_seasons] in whole years (4 seasons/year).
var nurture_years: int:
	get:
		return int(natal_seasons / 4)
	set(v):
		natal_seasons = maxi(0, v) * 4
## Place ids visited, for Blink Mark (capability #21).
var visited: Array = []
## The year Blink Mark was last used.
var blink_year: int = -1

# --- Skills -----------------------------------------------------------------------
## Đạo nghệ id -> {level, xp}.
var skills: Dictionary = {}
## Recipe id -> times consumed (for limited-use pills).
var pill_uses: Dictionary = {}
## Trận pháp at the động phủ: formation id -> level (see Formations).
var formations: Dictionary = {}
## Owned linh thú (people ids), see BeastKeeper.
var beasts: Array = []
## Owned Spirit Insect colonies (Linh Trùng, lightweight dicts; never WorldDB people rows), see InsectColonyKeeper.
var insect_colonies: Array = []
## Thiên mệnh perks (ids in character_edges.json): the player's birth perk, or an NPC's blessing.
var perks: Array = []
## True when this character carries the protagonist Progression Edge (Thiên Mệnh & Cơ Duyên #11); always false for NPCs.
var has_edge: bool = false
## NPC background edge ("" or "rich_family").
var background: String = ""
## NPC breakthrough fate for its current realm: {realm, ok} (see WorldTicker).
var bt_fate: Dictionary = {}
## For a tamed beast: its owner's id ("" = wild), and loyalty 0..100.
var owner_id: String = ""
var loyalty: int = 0

# --- World ------------------------------------------------------------------------
var sect_id: String = ""
## Sect rank: "tong_chu", "truong_lao", "noi_mon", "ngoai_mon", or "".
var sect_rank: String = ""
var location_id: String = ""
## Place id of the player's động phủ (herb field).
var home_id: String = ""
var master_id: String = ""
## The World DB parent (Families; NPC Relationships kin), "" for none.
var parent_id: String = ""
## Attitude toward the player, -100..100 (NPCs only).
var attitude: int = 0
## Season index of the last conversation with the player (NPCs only).
var last_talk_season: int = -1

# --- NPC Interaction & Dialogue (#30) ---------------------------------------------
## Focus share (0.0..1.0) consumed by timed interactions this season (GDD Rule 4).
var season_time_used: float = 0.0
## Temporary seasonal stat buffs from interactions [{source, stat, value, expires_season}].
var interaction_buffs: Array = []
## F7 heart-demon amount already incurred from acting against traits this season (capped per season).
var heart_demon_used: float = 0.0
## Active quest visit stages [{quest_id, npc_id, completed}] completed by greeting the target (AC-NI-12).
var active_visits: Array = []
## Remembered interaction deed flags on this person ({flag: value}; mirrored to NPC "flags" in WorldDB).
var interaction_flags: Dictionary = {}

# --- Heavenly Tribulation (#22) ---------------------------------------------------
## Lasting stat buffs earned by surviving Heavenly Tribulations
## ([{step_id, source, label, mods: [{stat, value}]}]).
var tribulation_buffs: Array = []

# --- Template Quests (#31) --------------------------------------------------------
## Permanent stat boons earned from Major/Legendary quests
## ([{quest_id, title, mods: [{stat, value}]}]).
var quest_boons: Array = []
## Cumulative lifetime W spent on quest lasting gains (boons + Đạo Đồ points; cap quest_gain_cap_w = 48 W).
var quest_gain_total_w: float = 0.0
## Cumulative lifetime Đạo Đồ points earned from quests (cap quest_tree_point_cap = 3).
var quest_tree_points_used: int = 0

# --- Combat Pouch Talismans & Phù Bảo (m1-tl-004, additive under SAVE_VERSION = 3) ---
## Persistent slotted normal combat talismans: [{template: String, tier: int, guard_spec: Array, free_slot: bool}].
var slotted_talismans: Array = []
## Persistent slotted Phù Bảo (max 1): {item_id: String, guard_spec: Array, blind_auto_arm: bool, free_slot: bool} or {}.
var slotted_phu_bao: Dictionary = {}
## NPC Builds Rule 9b (m2-nb-005, additive under SAVE_VERSION = 3): real-fight WorldDB talisman item IDs for
## phu_luc / talisman_maker NPCs (excluded from #44 RatingService and #30 trade, lootable via items_on_death).
var talisman_pouch: Array = []

# --- Achievements & Durable Milestones (#32, additive under SAVE_VERSION = 3) ---
## Exact character age recorded when entering each major realm while player-controlled (int realm_index -> float age).
var breakthrough_ages: Dictionary = {}
## Single-shot root tier (1..5 base elements) snapshotted once on player-controlled Hóa Thần (r == 4) entry; 0 until reached.
var hoa_than_root_tier: int = 0
## Permanently latched true whenever this character belongs to or joins a sect; never cleared on leave_sect().
var ever_joined_sect: bool = false
## Durable set of player-performed milestone ids ({milestone_id: true}), immune to WorldDB S11 event pruning.
var player_milestones: Dictionary = {}
## Đạo Đồ Sun That Never Sets (#8995): permanent dao_tam points gained this realm (cap +10, reset on great breakthrough).
## Additive under SAVE_VERSION = 3 (default 0).
var sun_dao_tam_realm_gained: int = 0


## Thiên phú value (base, before tree/item bonuses).
func base_stat(stat_id: String) -> int:
	return int(thien_phu.get(stat_id, 0))


## True if the capability id is held.
func has_capability(capability_id: int) -> bool:
	return capabilities.has(capability_id)


## Adds a capability; a duplicate is ignored. Called only by the Đạo Đồ's grant.
func grant_capability(capability_id: int) -> void:
	if not capabilities.has(capability_id):
		capabilities.append(capability_id)


## Skill level for an đạo nghệ id (0 if untrained).
func skill_level(skill_id: String) -> int:
	return int(skills.get(skill_id, {}).get("level", 0))


## True if repeatable named-item blueprint [param named_id] has been learned this life.
func has_blueprint(named_id: String) -> bool:
	return named_id != "" and known_blueprints.has(named_id)


## Records repeatable named-item blueprint [param named_id] on this character; returns true if newly added.
func learn_blueprint_id(named_id: String) -> bool:
	if named_id == "" or known_blueprints.has(named_id):
		return false
	known_blueprints.append(named_id)
	return true


## True if talisman pattern [param pattern_id] has been learned this life.
func has_talisman_pattern(pattern_id: String) -> bool:
	return pattern_id != "" and known_talisman_patterns.has(pattern_id)


## Records talisman pattern [param pattern_id] on this character; returns true if newly added.
func learn_talisman_pattern_id(pattern_id: String) -> bool:
	if pattern_id == "" or known_talisman_patterns.has(pattern_id):
		return false
	known_talisman_patterns.append(pattern_id)
	return true


## Adds skill XP and levels up using [param xp_per_level]; returns levels gained.
## Multi-level overflow carries across levels and surplus XP clamps to 0.0 at [param max_level] (F8).
func add_skill_xp(skill_id: String, xp: float, xp_per_level: float, max_level: int) -> int:
	var s: Dictionary = skills.get(skill_id, {"level": 0, "xp": 0.0})
	var gained: int = 0
	if int(s.level) >= max_level:
		s.xp = 0.0
		skills[skill_id] = s
		return 0
	s.xp = maxf(0.0, float(s.xp) + maxf(0.0, xp))
	while int(s.level) < max_level and float(s.xp) >= xp_per_level * float(int(s.level) + 1):
		s.xp = float(s.xp) - xp_per_level * float(int(s.level) + 1)
		s.level = int(s.level) + 1
		gained += 1
	if int(s.level) >= max_level:
		s.xp = 0.0
	skills[skill_id] = s
	return gained


## Persists post-fight counted-chance meter values (from [member FighterEnd.meters]) back onto the character.
func save_fight_meters(end_meters: Dictionary) -> void:
	for mid in end_meters:
		fight_meters[str(mid)] = clampf(float(end_meters[mid]), 0.0, 1.0)


## Serializable record (also the people-table row format).
## Player records (`is_player == true`) always emit the complete canonical schema.
## Non-player records omit verified-safe empty/zero/false defaults that [method from_dict]
## restores identically, cutting ~6 MiB from 5,000-cultivator save snapshots.
func to_dict() -> Dictionary:
	if is_player:
		var pd: Dictionary = {
			"id": id, "name": name, "gender": gender, "age": age, "alive": alive,
			"death_cause": death_cause, "is_player": true, "birth_mode": birth_mode,
			"origin": origin, "archetype": archetype, "traits": traits.duplicate(), "npc_traits": npc_traits.duplicate(true), "tie_rows": tie_rows.duplicate(true), "met_list": met_list.duplicate(), "diagram": _diagram.duplicate(true), "diagram_preset_foreseen": normalize_diagram_preset(diagram_preset_foreseen, false), "diagram_preset_ambush": normalize_diagram_preset(diagram_preset_ambush, true), "known_diagrams": known_diagrams.duplicate(true), "known_blueprints": known_blueprints.duplicate(), "known_talisman_patterns": Array(known_talisman_patterns).duplicate(), "sealing_job": normalize_sealing_job(sealing_job), "sealing_exhaustion_seasons": maxi(0, sealing_exhaustion_seasons), "is_beast": is_beast,
			"thien_phu": thien_phu.duplicate(), "linh_can": linh_can.to_dict(),
			"realm_index": realm_index, "stage": stage, "level": level, "level_peak": level_peak, "tu_vi": tu_vi,
			"bare_attempts": bare_attempts, "failed_pills": failed_pills, "talisman_used": talisman_used,
			"attempt_log": attempt_log.duplicate(), "has_insight": has_insight, "cap_used": cap_used.duplicate(), "fight_meters": fight_meters.duplicate(),
			"lifespan_bonus": lifespan_bonus, "vitality": vitality, "dan_doc": dan_doc, "tam_ma": tam_ma,
			"linh_thach": linh_thach, "techniques": techniques.duplicate(true), "main_tech": main_tech,
			"aux_tech": aux_tech.duplicate(), "second_tech": second_tech, "equipped": equipped.duplicate(), "equip_slots": equip_slots.duplicate(),
			"tree_nodes": tree_nodes.duplicate(), "tree_points": tree_points, "tree_baseline": tree_baseline,
			"side_tree_ranks": normalize_side_tree_ranks(side_tree_ranks),
			"ways_unlocked": normalize_ways_unlocked(ways_unlocked),
			"way_nodes_open": normalize_way_nodes_open(way_nodes_open),
			"way_glimpses_used": normalize_way_glimpses_used(way_glimpses_used),
			"capabilities": capabilities.duplicate(),
			"natal_item_id": natal_item_id, "natal_seasons": natal_seasons, "natal_paused": natal_paused,
			"natal_base_seasons": maxi(0, natal_base_seasons), "natal_anchor_season": natal_anchor_season,
			"visited": visited.duplicate(), "blink_year": blink_year,
			"skills": skills.duplicate(true), "pill_uses": pill_uses.duplicate(), "formations": formations.duplicate(),
			"beasts": beasts.duplicate(), "insect_colonies": _serialized_insect_colonies(), "owner_id": owner_id, "loyalty": loyalty,
			"perks": perks.duplicate(), "has_edge": has_edge, "background": background, "bt_fate": bt_fate.duplicate(),
			"sect_id": sect_id, "sect_rank": sect_rank, "location_id": location_id, "home_id": home_id,
			"master_id": master_id, "parent_id": parent_id, "attitude": attitude, "last_talk_season": last_talk_season,
			"season_time_used": season_time_used, "interaction_buffs": interaction_buffs.duplicate(true),
			"heart_demon_used": heart_demon_used, "active_visits": active_visits.duplicate(true),
			"interaction_flags": interaction_flags.duplicate(true),
			"tribulation_buffs": tribulation_buffs.duplicate(true),
			"quest_boons": quest_boons.duplicate(true),
			"quest_gain_total_w": quest_gain_total_w,
			"quest_tree_points_used": quest_tree_points_used,
			"slotted_talismans": _serialized_slotted_talismans(),
			"slotted_phu_bao": normalize_slotted_phu_bao(slotted_phu_bao),
			"talisman_pouch": normalize_talisman_pouch(talisman_pouch),
			"breakthrough_ages": normalize_breakthrough_ages(breakthrough_ages),
			"hoa_than_root_tier": clampi(hoa_than_root_tier, 0, 5),
			"ever_joined_sect": ever_joined_sect,
			"player_milestones": normalize_player_milestones(player_milestones),
			"sun_dao_tam_realm_gained": maxi(0, sun_dao_tam_realm_gained),
			"gp_st_season": gp_st_season,
			"gp_st_raw_used": normalize_gp_st_raw_used(gp_st_raw_used),
		}
		if not gp_access_toggles.is_empty():
			var norm_gp_acc: Dictionary = normalize_gp_access_toggles(gp_access_toggles)
			if not norm_gp_acc.is_empty():
				pd["gp_access_toggles"] = norm_gp_acc
		if not dao_do_masteries.is_empty():
			var norm_dm: Dictionary = normalize_dao_do_masteries(dao_do_masteries)
			if not norm_dm.is_empty():
				pd["dao_do_masteries"] = norm_dm
		if canonical_dao != "":
			pd["canonical_dao"] = canonical_dao
		if dao_facet != "":
			pd["dao_facet"] = dao_facet
		if not scripted_dao.is_empty():
			var norm_psd: Dictionary = normalize_scripted_dao(scripted_dao)
			if not norm_psd.is_empty():
				pd["scripted_dao"] = norm_psd
		if avatar_way_id != "":
			pd["avatar_way_id"] = avatar_way_id
		if not prep_choice_presets.is_empty():
			var norm_ppcp: Dictionary = normalize_prep_choice_presets(prep_choice_presets)
			if not norm_ppcp.is_empty():
				pd["prep_choice_presets"] = norm_ppcp
		if stored_jade_art != "":
			pd["stored_jade_art"] = stored_jade_art
		if si_chosen_tag != "":
			pd["si_chosen_tag"] = si_chosen_tag
		return pd

	var d: Dictionary = {
		"id": id, "name": name, "gender": gender, "age": age, "alive": alive,
		"is_player": false, "archetype": archetype, "npc_traits": npc_traits.duplicate(true),
		"diagram": _diagram.duplicate(true),
		"is_beast": is_beast, "thien_phu": thien_phu.duplicate(), "linh_can": linh_can.to_dict(),
		"realm_index": realm_index, "stage": stage, "level": level, "level_peak": level_peak,
		"vitality": vitality, "linh_thach": linh_thach,
		"techniques": techniques.duplicate(true), "main_tech": main_tech, "aux_tech": aux_tech.duplicate(),
		"second_tech": second_tech, "equipped": equipped.duplicate(), "equip_slots": equip_slots.duplicate(),
		"tree_nodes": tree_nodes.duplicate(), "tree_points": tree_points, "tree_baseline": tree_baseline,
		"capabilities": capabilities.duplicate(),
		"natal_item_id": natal_item_id, "natal_paused": natal_paused,
		"natal_base_seasons": maxi(0, natal_base_seasons), "natal_anchor_season": natal_anchor_season,
		"skills": skills.duplicate(true),
		"bt_fate": bt_fate.duplicate(), "sect_id": sect_id, "sect_rank": sect_rank,
		"location_id": location_id, "home_id": home_id, "master_id": master_id,
		"parent_id": parent_id, "attitude": attitude,
		"talisman_pouch": normalize_talisman_pouch(talisman_pouch),
	}
	if death_cause != "":
		d["death_cause"] = death_cause
	if birth_mode != "thien_dinh":
		d["birth_mode"] = birth_mode
	if origin != "":
		d["origin"] = origin
	if not traits.is_empty():
		d["traits"] = traits.duplicate()
	if not tie_rows.is_empty():
		d["tie_rows"] = tie_rows.duplicate(true)
	if not met_list.is_empty():
		d["met_list"] = met_list.duplicate()
	var has_diag: bool = not _diagram.is_empty()
	var norm_foreseen: Dictionary = {} if diagram_preset_foreseen.is_empty() else normalize_diagram_preset(diagram_preset_foreseen, false)
	if not norm_foreseen.is_empty() or has_diag:
		d["diagram_preset_foreseen"] = norm_foreseen
	var norm_ambush: Dictionary = {} if diagram_preset_ambush.is_empty() else normalize_diagram_preset(diagram_preset_ambush, true)
	if not norm_ambush.is_empty() or has_diag:
		d["diagram_preset_ambush"] = norm_ambush
	if not known_diagrams.is_empty():
		d["known_diagrams"] = known_diagrams.duplicate(true)
	if not known_blueprints.is_empty():
		d["known_blueprints"] = known_blueprints.duplicate()
	if not known_talisman_patterns.is_empty():
		d["known_talisman_patterns"] = Array(known_talisman_patterns).duplicate()
	if sealing_job != null:
		var norm_sj: Variant = normalize_sealing_job(sealing_job)
		if norm_sj != null:
			d["sealing_job"] = norm_sj
	if sealing_exhaustion_seasons > 0:
		d["sealing_exhaustion_seasons"] = sealing_exhaustion_seasons
	if tu_vi != 0.0 or is_beast:
		d["tu_vi"] = tu_vi
	if bare_attempts != 0:
		d["bare_attempts"] = bare_attempts
	if failed_pills != 0:
		d["failed_pills"] = failed_pills
	if talisman_used:
		d["talisman_used"] = true
	if not attempt_log.is_empty():
		d["attempt_log"] = attempt_log.duplicate()
	if has_insight:
		d["has_insight"] = true
	if not cap_used.is_empty():
		d["cap_used"] = cap_used.duplicate()
	if not fight_meters.is_empty():
		d["fight_meters"] = fight_meters.duplicate()
	if lifespan_bonus != 0.0:
		d["lifespan_bonus"] = lifespan_bonus
	if dan_doc != 0.0:
		d["dan_doc"] = dan_doc
	if tam_ma != 0.0:
		d["tam_ma"] = tam_ma
	if not side_tree_ranks.is_empty():
		var norm_str: Dictionary = normalize_side_tree_ranks(side_tree_ranks)
		if not norm_str.is_empty():
			d["side_tree_ranks"] = norm_str
	if not dao_do_masteries.is_empty():
		var norm_dm_np: Dictionary = normalize_dao_do_masteries(dao_do_masteries)
		if not norm_dm_np.is_empty():
			d["dao_do_masteries"] = norm_dm_np
	if not ways_unlocked.is_empty():
		var norm_wu: Array = normalize_ways_unlocked(ways_unlocked)
		if not norm_wu.is_empty():
			d["ways_unlocked"] = norm_wu
	if not way_nodes_open.is_empty():
		var norm_wno: Dictionary = normalize_way_nodes_open(way_nodes_open)
		if not norm_wno.is_empty():
			d["way_nodes_open"] = norm_wno
	if not way_glimpses_used.is_empty():
		var norm_wgu: Dictionary = normalize_way_glimpses_used(way_glimpses_used)
		if not norm_wgu.is_empty():
			d["way_glimpses_used"] = norm_wgu
	if canonical_dao != "":
		d["canonical_dao"] = canonical_dao
	if dao_facet != "":
		d["dao_facet"] = dao_facet
	if not scripted_dao.is_empty():
		var norm_sd: Dictionary = normalize_scripted_dao(scripted_dao)
		if not norm_sd.is_empty():
			d["scripted_dao"] = norm_sd
	if avatar_way_id != "":
		d["avatar_way_id"] = avatar_way_id
	if not prep_choice_presets.is_empty():
		var norm_npcp: Dictionary = normalize_prep_choice_presets(prep_choice_presets)
		if not norm_npcp.is_empty():
			d["prep_choice_presets"] = norm_npcp
	if stored_jade_art != "":
		d["stored_jade_art"] = stored_jade_art
	if si_chosen_tag != "":
		d["si_chosen_tag"] = si_chosen_tag
	if natal_seasons != 0 or natal_item_id != "":
		d["natal_seasons"] = natal_seasons
	if not visited.is_empty():
		d["visited"] = visited.duplicate()
	if blink_year != -1:
		d["blink_year"] = blink_year
	if not pill_uses.is_empty():
		d["pill_uses"] = pill_uses.duplicate()
	if not formations.is_empty():
		d["formations"] = formations.duplicate()
	if not beasts.is_empty():
		d["beasts"] = beasts.duplicate()
	if not insect_colonies.is_empty():
		var norm_ic: Array = _serialized_insect_colonies()
		if not norm_ic.is_empty():
			d["insect_colonies"] = norm_ic
	if owner_id != "" or is_beast:
		d["owner_id"] = owner_id
	if loyalty != 0 or is_beast:
		d["loyalty"] = loyalty
	if not perks.is_empty():
		d["perks"] = perks.duplicate()
	if has_edge:
		d["has_edge"] = true
	if background != "":
		d["background"] = background
	if last_talk_season != -1:
		d["last_talk_season"] = last_talk_season
	if season_time_used != 0.0:
		d["season_time_used"] = season_time_used
	if not interaction_buffs.is_empty():
		d["interaction_buffs"] = interaction_buffs.duplicate(true)
	if heart_demon_used != 0.0:
		d["heart_demon_used"] = heart_demon_used
	if not active_visits.is_empty():
		d["active_visits"] = active_visits.duplicate(true)
	if not interaction_flags.is_empty():
		d["interaction_flags"] = interaction_flags.duplicate(true)
	if not tribulation_buffs.is_empty():
		d["tribulation_buffs"] = tribulation_buffs.duplicate(true)
	if not quest_boons.is_empty():
		d["quest_boons"] = quest_boons.duplicate(true)
	if quest_gain_total_w != 0.0:
		d["quest_gain_total_w"] = quest_gain_total_w
	if quest_tree_points_used != 0:
		d["quest_tree_points_used"] = quest_tree_points_used
	if not slotted_talismans.is_empty():
		var norm_st: Array = _serialized_slotted_talismans()
		if not norm_st.is_empty():
			d["slotted_talismans"] = norm_st
	if not slotted_phu_bao.is_empty():
		var norm_spb: Dictionary = normalize_slotted_phu_bao(slotted_phu_bao)
		if not norm_spb.is_empty():
			d["slotted_phu_bao"] = norm_spb
	if not breakthrough_ages.is_empty():
		var norm_ba: Dictionary = normalize_breakthrough_ages(breakthrough_ages)
		if not norm_ba.is_empty():
			d["breakthrough_ages"] = norm_ba
	var norm_ht: int = clampi(hoa_than_root_tier, 0, 5)
	if norm_ht != 0:
		d["hoa_than_root_tier"] = norm_ht
	if ever_joined_sect != (sect_id != ""):
		d["ever_joined_sect"] = ever_joined_sect
	if not player_milestones.is_empty():
		var norm_pm: Dictionary = normalize_player_milestones(player_milestones)
		if not norm_pm.is_empty():
			d["player_milestones"] = norm_pm
	if sun_dao_tam_realm_gained > 0:
		d["sun_dao_tam_realm_gained"] = sun_dao_tam_realm_gained
	if gp_st_season != -1:
		d["gp_st_season"] = gp_st_season
	if not gp_st_raw_used.is_empty():
		var norm_gp_st: Dictionary = normalize_gp_st_raw_used(gp_st_raw_used)
		if not norm_gp_st.is_empty():
			d["gp_st_raw_used"] = norm_gp_st
	if not gp_access_toggles.is_empty():
		var norm_gp_acc_np: Dictionary = normalize_gp_access_toggles(gp_access_toggles)
		if not norm_gp_acc_np.is_empty():
			d["gp_access_toggles"] = norm_gp_acc_np
	return d


## Deep-copies and normalizes a combat formation diagram preset (`{id, level, placement, lay}` or inline test
## `record`), coercing JSON floats to `int` and forcing `lay: false` on ambush presets (`ADR-0011`, `AC-GL-16`).
static func normalize_diagram_preset(raw: Variant, force_no_lay: bool = false) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw as Dictionary
	if src.is_empty():
		return {}
	var has_rec: bool = src.has("record") and src["record"] is Dictionary and not (src["record"] as Dictionary).is_empty()
	var did: String = _as_str(src, "id", "")
	if did == "" and not has_rec:
		return {}
	var out: Dictionary = src.duplicate(true)
	if did != "":
		out["id"] = did
	out["level"] = maxi(1, _as_int(src, "level", 1))
	var raw_pl: Array = _as_arr(src, "placement", [])
	var clean_pl: Array = []
	for p_item in raw_pl:
		clean_pl.append(str(p_item) if p_item != null else "")
	out["placement"] = clean_pl
	out["lay"] = false if force_no_lay else _as_bool(src, "lay", true)
	return out


## Deep-copies and normalizes [member breakthrough_ages] (`int realm_index -> float age`), converting
## JSON string or whole-float keys back to `int` so save/load round-trips stay exact (`ADR-0011`, `TR-save-001`).
static func normalize_breakthrough_ages(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k in src.keys():
		var ki: int = -1
		if k is int:
			ki = int(k)
		elif k is float and is_finite(float(k)) and float(k) == floor(float(k)):
			ki = int(k)
		elif k is String and (k as String).strip_edges().is_valid_int():
			ki = (k as String).strip_edges().to_int()
		else:
			continue
		if ki < 0:
			continue
		var v: Variant = src[k]
		var fv: float = -1.0
		if v is int or v is float:
			fv = float(v)
		elif v is String and (v as String).is_valid_float():
			fv = (v as String).to_float()
		if fv >= 0.0 and is_finite(fv):
			out[ki] = fv
	return out


## Deep-copies and normalizes [member side_tree_ranks] (`tree_id: String -> {node_id: int rank >= 1}`),
## converting JSON floats back to ints and dropping non-positive/empty entries (`ADR-0011`, `m2-gd-007`).
static func normalize_side_tree_ranks(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for raw_tid in src.keys():
		var tid: String = str(raw_tid).strip_edges()
		if tid == "":
			continue
		var rm_v: Variant = src[raw_tid]
		if not (rm_v is Dictionary):
			continue
		var clean_rm: Dictionary = {}
		for raw_nid in (rm_v as Dictionary).keys():
			var nid: String = str(raw_nid).strip_edges()
			if nid == "":
				continue
			var rv: Variant = (rm_v as Dictionary)[raw_nid]
			var rk: int = 0
			if rv is int or rv is float:
				if is_finite(float(rv)):
					rk = int(rv)
			elif rv is String and (rv as String).strip_edges().is_valid_int():
				rk = (rv as String).strip_edges().to_int()
			if rk > 0:
				clean_rm[nid] = rk
		if not clean_rm.is_empty():
			out[tid] = clean_rm
	return out


## Deep-copies and normalizes [member dao_do_masteries] (`str(cluster_id) -> mastery_id: String`),
## converting integer/whole-float keys to canonical non-negative integer strings in deterministic
## sorted key order and dropping invalid/empty entries (`ADR-0011`, `SAVE_VERSION = 3`).
static func normalize_dao_do_masteries(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	var clean_pairs: Array = []
	for raw_k in src.keys():
		var cid: int = -1
		if raw_k is int:
			cid = int(raw_k)
		elif raw_k is float and DataRegistry.is_json_int(raw_k):
			cid = int(raw_k)
		elif raw_k is String:
			var ks: String = (raw_k as String).strip_edges()
			if ks.is_valid_int():
				cid = ks.to_int()
		if cid < 0:
			continue
		var mv: Variant = src[raw_k]
		if not (mv is String):
			continue
		var mid: String = (mv as String).strip_edges()
		if mid == "":
			continue
		clean_pairs.append([str(cid), mid])
	clean_pairs.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	for pair in clean_pairs:
		out[str(pair[0])] = str(pair[1])
	return out


## Deep-copies and normalizes [member ways_unlocked] (Array of unique non-empty String Way IDs
## preserving unlock order; ADR-0016 Decision 4, SAVE_VERSION = 3).
static func normalize_ways_unlocked(raw: Variant) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	var seen: Dictionary = {}
	for entry in raw as Array:
		if entry is String:
			var wid: String = (entry as String).strip_edges()
			if wid != "" and not seen.has(wid):
				seen[wid] = true
				out.append(wid)
	return out


## Deep-copies and normalizes [member way_nodes_open] (`way_id: String -> Array[int]`),
## explicitly casting JSON floats back to `int` so save/load round-trips stay exact (`TR-save-001`).
static func normalize_way_nodes_open(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for raw_wid in src.keys():
		var wid: String = str(raw_wid).strip_edges()
		if wid == "":
			continue
		var arr_v: Variant = src[raw_wid]
		if not (arr_v is Array):
			continue
		var clean_ids: Array = []
		var seen: Dictionary = {}
		for nv in arr_v as Array:
			var nid: int = -1
			if nv is int:
				nid = int(nv)
			elif nv is float and is_finite(float(nv)) and float(nv) == floor(float(nv)):
				nid = int(nv)
			elif nv is String and (nv as String).strip_edges().is_valid_int():
				nid = (nv as String).strip_edges().to_int()
			if nid >= 0 and not seen.has(nid):
				seen[nid] = true
				clean_ids.append(nid)
		out[wid] = clean_ids
	return out


## Deep-copies and normalizes [member way_glimpses_used] (`str(realm_index): String -> true`, plus `"avatar" -> true`
## for R15b Fifth Dao via Phân Thân), converting int/whole-float keys to canonical JSON strings (`ADR-0016` Decision 4).
static func normalize_way_glimpses_used(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k in src.keys():
		if not bool(src[k]):
			continue
		var rk: String = ""
		if k is int and int(k) >= 0:
			rk = str(int(k))
		elif k is float and is_finite(float(k)) and float(k) == floor(float(k)) and int(k) >= 0:
			rk = str(int(k))
		elif k is String:
			var ks: String = (k as String).strip_edges()
			if ks == "avatar":
				rk = "avatar"
			elif ks.is_valid_int() and ks.to_int() >= 0:
				rk = str(ks.to_int())
		if rk != "":
			out[rk] = true
	return out


## Deep-copies and normalizes [member prep_choice_presets] (`source_id: String -> int | String | bool | Array[String]`),
## coercing JSON whole floats back to `int` and trimming/deduplicating string arrays (`ADR-0011`, `SAVE_VERSION = 3`).
static func normalize_prep_choice_presets(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for raw_k in src.keys():
		var sid: String = str(raw_k).strip_edges()
		if sid == "":
			continue
		var v: Variant = src[raw_k]
		if v == null:
			continue
		if v is bool:
			out[sid] = bool(v)
		elif v is int:
			out[sid] = int(v)
		elif v is float and is_finite(float(v)):
			var fv: float = float(v)
			out[sid] = int(fv) if fv == floor(fv) else fv
		elif v is String:
			var sv: String = (v as String).strip_edges()
			if sv != "":
				out[sid] = sv
		elif v is Array:
			var clean_arr: Array = []
			var seen: Dictionary = {}
			for item in v as Array:
				var it_s: String = str(item).strip_edges()
				if it_s != "" and not seen.has(it_s):
					seen[it_s] = true
					clean_arr.append(it_s)
			out[sid] = clean_arr
	return out


## Deep-copies and normalizes [member scripted_dao] (`{way_id, alpha_way_id, facet, trigger, awakened, ...}`),
## preserving authored keys while coercing string/bool fields cleanly (`ADR-0011`, `SAVE_VERSION = 3`).
static func normalize_scripted_dao(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw as Dictionary
	if src.is_empty():
		return {}
	var out: Dictionary = src.duplicate(true)
	for sk in ["way_id", "alpha_way_id", "facet", "trigger", "hook_event"]:
		if out.has(sk):
			out[sk] = str(out[sk]).strip_edges() if out[sk] != null else ""
	if out.has("awakened"):
		out["awakened"] = bool(out["awakened"])
	return out


## Deep-copies and normalizes [member gp_st_raw_used] (`sect_id: String -> int >= 0`),
## coercing JSON floats back to exact `int` values (`ADR-0011`, `SAVE_VERSION = 3`).
static func normalize_gp_st_raw_used(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k in src.keys():
		var sid: String = str(k).strip_edges()
		if sid == "":
			continue
		var v: Variant = src[k]
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
			out[sid] = maxi(0, int(v))
	return out


## Deep-copies and normalizes [member gp_access_toggles] (`place_id: String -> int`),
## coercing JSON floats back to exact `int` values (`ADR-0011`, `SAVE_VERSION = 3`).
static func normalize_gp_access_toggles(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k in src.keys():
		var pid: String = str(k).strip_edges()
		if pid == "":
			continue
		var v: Variant = src[k]
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
			out[pid] = int(v)
	return out


## Deep-copies and normalizes [member player_milestones] (`milestone_id: String -> true`).
static func normalize_player_milestones(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k in src.keys():
		var ks: String = str(k)
		if ks != "" and bool(src[k]):
			out[ks] = true
	return out


func _serialized_slotted_talismans() -> Array:
	var out: Array = []
	for raw_st in slotted_talismans:
		if raw_st is Dictionary:
			var norm: Dictionary = normalize_slotted_talisman(raw_st as Dictionary)
			if str(norm.get("template", "")) != "":
				out.append(norm)
	return out


## Deep-copies and normalizes a slotted combat talisman entry (`ADR-0011`, `TR-save-001`).
## When [param max_realm] >= 0, clamps `tier` to `0..max_realm`; on schema-free paths (`max_realm < 0`),
## validates a non-negative integer.
static func normalize_slotted_talisman(src: Dictionary, max_realm: int = -1) -> Dictionary:
	var guards_clean: Array = []
	for raw_g in _as_arr(src, "guard_spec"):
		if raw_g is Dictionary:
			guards_clean.append((raw_g as Dictionary).duplicate(true))
	var raw_tier: int = _as_int(src, "tier", 0)
	var norm_tier: int = clampi(raw_tier, 0, max_realm) if max_realm >= 0 else maxi(0, raw_tier)
	return {
		"template": _as_str(src, "template", _as_str(src, "template_id", "")),
		"tier": norm_tier,
		"guard_spec": guards_clean,
		"free_slot": _as_bool(src, "free_slot", false),
	}


## Deep-copies and normalizes a slotted Phù Bảo loadout record (`ADR-0011`, `TR-save-001`), returning `{}` when empty.
static func normalize_slotted_phu_bao(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw as Dictionary
	var iid: String = _as_str(src, "item_id", "")
	if iid == "":
		return {}
	var guards_clean: Array = []
	for raw_g in _as_arr(src, "guard_spec"):
		if raw_g is Dictionary:
			guards_clean.append((raw_g as Dictionary).duplicate(true))
	return {
		"item_id": iid,
		"guard_spec": guards_clean,
		"blind_auto_arm": _as_bool(src, "blind_auto_arm", true),
		"free_slot": _as_bool(src, "free_slot", false),
	}


## Deep-copies and normalizes [member talisman_pouch] (NPC Builds Rule 9b, `ADR-0011`, `TR-save-001`),
## preserving canonical `String` item IDs (deduplicated) as well as any legacy/fixture Dictionary entries.
## When [param max_realm] >= 0, clamps Dictionary `tier` to `0..max_realm`; otherwise validates non-negative `int`.
static func normalize_talisman_pouch(raw: Variant, max_realm: int = -1) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	var seen_ids := {}
	for entry in raw as Array:
		if entry is String:
			var eid: String = (entry as String).strip_edges()
			if eid != "" and not seen_ids.has(eid):
				seen_ids[eid] = true
				out.append(eid)
		elif entry is Dictionary:
			var d: Dictionary = (entry as Dictionary).duplicate(true)
			if d.has("tier"):
				var raw_tier: int = _as_int(d, "tier", 0)
				d["tier"] = clampi(raw_tier, 0, max_realm) if max_realm >= 0 else maxi(0, raw_tier)
			if d.has("qty"):
				d["qty"] = maxi(1, _as_int(d, "qty", 1))
			if d.has("item_id"):
				var iid: String = _as_str(d, "item_id", "")
				if iid != "":
					d["item_id"] = iid
			out.append(d)
	return out


func _serialized_insect_colonies() -> Array:
	var out: Array = []
	for raw_col in insect_colonies:
		if raw_col is Dictionary:
			out.append(normalize_insect_colony(raw_col as Dictionary))
	return out


## Deep-copies and normalizes a Spirit Insect colony dictionary (`ADR-0011`, `TR-save-001`),
## explicitly coercing all integer, float, boolean, and string fields so JSON float widening
## never leaks across save/load round-trips.
static func normalize_insect_colony(col_src: Dictionary, max_realm: int = -1) -> Dictionary:
	var col: Dictionary = col_src.duplicate(true)
	var col_count: int = maxi(1, _as_int(col_src, "count", 1))
	var col_mode: String = _as_str(col_src, "mode", "maintain")
	if col_mode != "breed" and col_mode != "maintain" and col_mode != "dormant":
		col_mode = "maintain"
	var raw_tier: int = _as_int(col_src, "tier", 0)
	col["id"] = _as_str(col_src, "id", "")
	col["species_id"] = _as_str(col_src, "species_id", "")
	col["tier"] = clampi(raw_tier, 0, max_realm) if max_realm >= 0 else maxi(0, raw_tier)
	col["count"] = col_count
	col["mode"] = col_mode
	col["deploy_count"] = clampi(_as_int(col_src, "deploy_count", 0), 0, col_count)
	col["breed_target"] = maxi(0, _as_int(col_src, "breed_target", 0))
	col["diet_credit"] = maxf(0.0, _as_float(col_src, "diet_credit", 0.0))
	col["stone_substitute"] = _as_bool(col_src, "stone_substitute", false)
	col["sovereign"] = _as_bool(col_src, "sovereign", false)
	col["evolve_insight_pp"] = maxf(0.0, _as_float(col_src, "evolve_insight_pp", 0.0))
	col["dormant_seasons"] = maxi(0, _as_int(col_src, "dormant_seasons", 0))
	col["prepaid_feed_lt"] = maxi(0, _as_int(col_src, "prepaid_feed_lt", 0))
	col["hatched_this_season"] = _as_bool(col_src, "hatched_this_season", false)
	col["evolved_this_season"] = _as_bool(col_src, "evolved_this_season", false)
	col["heirloom_locked"] = _as_bool(col_src, "heirloom_locked", false)
	return col


## Deep-copies and normalizes an 8-field Phù Bảo [member sealing_job] dictionary (`ADR-0011`,
## `TR-save-001`), returning `null` when idle and explicitly coercing integer, boolean, and
## string fields so JSON float widening never leaks across save/load round-trips.
static func normalize_sealing_job(raw: Variant, max_realm: int = -1) -> Variant:
	if raw == null or not (raw is Dictionary):
		return null
	var src: Dictionary = raw as Dictionary
	if src.is_empty():
		return null
	var items_clean: Array = []
	for raw_id in _as_arr(src, "reserved_items"):
		var s_id: String = str(raw_id)
		if s_id != "":
			items_clean.append(s_id)
	var raw_tier: int = _as_int(src, "tier", 2)
	var norm_tier: int = clampi(raw_tier, 2, maxi(2, max_realm)) if max_realm >= 0 else maxi(2, raw_tier)
	return {
		"tier": norm_tier,
		"sealed_art_id": _as_str(src, "sealed_art_id", ""),
		"sealed_element": _as_str(src, "sealed_element", ""),
		"pattern_id": _as_str(src, "pattern_id", ""),
		"seasons_remaining": maxi(0, _as_int(src, "seasons_remaining", 0)),
		"reserved_ink": maxi(0, _as_int(src, "reserved_ink", 0)),
		"reserved_items": items_clean,
		"pending_resolution": _as_bool(src, "pending_resolution", false),
	}


## Validates container and scalar types of a serialized character record before deserialization
## (ADR-0011 Section 3). Returns "" when valid, or an error description when malformed.
static func validate_dict(d: Variant) -> String:
	if not (d is Dictionary):
		return "Character record must be a Dictionary."
	var data: Dictionary = d
	if data.has("alive") and not (data["alive"] is bool):
		return "Character 'alive' must be a bool."
	for k in ["npc_traits", "diagram", "diagram_preset_foreseen", "diagram_preset_ambush", "thien_phu", "linh_can", "cap_used", "fight_meters",
			"techniques", "equip_slots", "skills", "pill_uses", "bt_fate", "formations", "interaction_flags", "slotted_phu_bao",
			"breakthrough_ages", "player_milestones", "side_tree_ranks", "dao_do_masteries", "way_nodes_open", "way_glimpses_used", "scripted_dao", "prep_choice_presets", "gp_st_raw_used", "gp_access_toggles"]:
		if data.has(k) and not (data[k] is Dictionary):
			return "Character '%s' must be a Dictionary." % k
	if data.has("dao_do_masteries"):
		var dm_d: Dictionary = data["dao_do_masteries"] as Dictionary
		for dm_k in dm_d.keys():
			var valid_dm_k: bool = false
			if dm_k is int and int(dm_k) >= 0:
				valid_dm_k = true
			elif dm_k is float and DataRegistry.is_json_int(dm_k) and int(dm_k) >= 0:
				valid_dm_k = true
			elif dm_k is String:
				var dm_ks: String = (dm_k as String).strip_edges()
				if dm_ks.is_valid_int() and dm_ks.to_int() >= 0:
					valid_dm_k = true
			if not valid_dm_k:
				return "Character 'dao_do_masteries' key '%s' must be a non-negative integer cluster id." % str(dm_k)
			var dm_v: Variant = dm_d[dm_k]
			if not (dm_v is String) or (dm_v as String).strip_edges() == "":
				return "Character 'dao_do_masteries.%s' must be a non-empty String mastery id." % str(dm_k)
	if data.has("prep_choice_presets"):
		var pcp_d: Dictionary = data["prep_choice_presets"] as Dictionary
		for pcp_k in pcp_d.keys():
			var pcp_v: Variant = pcp_d[pcp_k]
			var pcp_t: int = typeof(pcp_v)
			if pcp_t == TYPE_ARRAY:
				for pcp_it in pcp_v as Array:
					if not (pcp_it is String or pcp_it is int or pcp_it is float):
						return "Character 'prep_choice_presets.%s' array entries must be String or number." % str(pcp_k)
			elif pcp_t == TYPE_FLOAT:
				if not is_finite(float(pcp_v)):
					return "Character 'prep_choice_presets.%s' must be finite." % str(pcp_k)
			elif not (pcp_t in [TYPE_INT, TYPE_STRING, TYPE_BOOL]):
				return "Character 'prep_choice_presets.%s' must be an int, String, bool, or Array." % str(pcp_k)
	if data.has("gp_st_season") and not DataRegistry.is_json_int(data["gp_st_season"]):
		return "Character 'gp_st_season' must be an integer."
	if data.has("gp_st_raw_used"):
		var gp_u: Dictionary = data["gp_st_raw_used"] as Dictionary
		for gp_k in gp_u.keys():
			var gp_v: Variant = gp_u[gp_k]
			if not DataRegistry.is_json_int(gp_v) or int(gp_v) < 0:
				return "Character 'gp_st_raw_used.%s' must be a non-negative integer." % str(gp_k)
	if data.has("gp_access_toggles"):
		var gp_t: Dictionary = data["gp_access_toggles"] as Dictionary
		for gp_tk in gp_t.keys():
			if not DataRegistry.is_json_int(gp_t[gp_tk]):
				return "Character 'gp_access_toggles.%s' must be an integer." % str(gp_tk)
	for str_k in ["canonical_dao", "dao_facet", "avatar_way_id", "stored_jade_art", "si_chosen_tag"]:
		if data.has(str_k) and not (data[str_k] is String):
			return "Character '%s' must be a String." % str_k
	if data.has("way_nodes_open"):
		var wno_d: Dictionary = data["way_nodes_open"] as Dictionary
		for w_wid in wno_d.keys():
			if not (wno_d[w_wid] is Array):
				return "Character 'way_nodes_open.%s' must be an Array." % str(w_wid)
			for w_nid in wno_d[w_wid] as Array:
				if not DataRegistry.is_json_int(w_nid) or int(w_nid) < 0:
					return "Character 'way_nodes_open.%s' contains non-integer or negative node id." % str(w_wid)
	if data.has("way_glimpses_used"):
		var wgu_d: Dictionary = data["way_glimpses_used"] as Dictionary
		for wg_k in wgu_d.keys():
			if not (wgu_d[wg_k] is bool):
				return "Character 'way_glimpses_used.%s' must be a bool." % str(wg_k)
	if data.has("side_tree_ranks"):
		var str_d: Dictionary = data["side_tree_ranks"] as Dictionary
		for st_tid in str_d.keys():
			if not (str_d[st_tid] is Dictionary):
				return "Character 'side_tree_ranks.%s' must be a Dictionary." % str(st_tid)
			var st_rm: Dictionary = str_d[st_tid] as Dictionary
			for st_nid in st_rm.keys():
				var st_v: Variant = st_rm[st_nid]
				var st_t: int = typeof(st_v)
				if (st_t != TYPE_INT and st_t != TYPE_FLOAT) or is_nan(float(st_v)) or is_inf(float(st_v)) or float(st_v) < 0.0:
					return "Character 'side_tree_ranks.%s.%s' must be a non-negative integer." % [str(st_tid), str(st_nid)]
	if data.has("hoa_than_root_tier"):
		var ht_t: int = typeof(data["hoa_than_root_tier"])
		if ht_t != TYPE_INT and ht_t != TYPE_FLOAT:
			return "Character 'hoa_than_root_tier' must be an integer."
	if data.has("ever_joined_sect") and not (data["ever_joined_sect"] is bool):
		return "Character 'ever_joined_sect' must be a bool."
	if data.has("has_edge") and not (data["has_edge"] is bool):
		return "Character 'has_edge' must be a bool."
	if data.has("breakthrough_ages"):
		var bta: Dictionary = data["breakthrough_ages"] as Dictionary
		for bk in bta.keys():
			var bv: Variant = bta[bk]
			var bvt: int = typeof(bv)
			if (bvt != TYPE_INT and bvt != TYPE_FLOAT) or is_nan(float(bv)) or is_inf(float(bv)):
				return "Character 'breakthrough_ages' entry '%s' must be a finite number." % str(bk)
	for k in ["traits", "tie_rows", "met_list", "known_diagrams", "known_blueprints", "known_talisman_patterns", "attempt_log", "aux_tech",
			"equipped", "tree_nodes", "capabilities", "visited", "beasts", "insect_colonies", "perks",
			"interaction_buffs", "active_visits", "tribulation_buffs", "quest_boons", "slotted_talismans", "talisman_pouch",
			"ways_unlocked"]:
		if data.has(k) and not (data[k] is Array):
			return "Character '%s' must be an Array." % k
	if data.has("ways_unlocked"):
		for wu_v in data["ways_unlocked"] as Array:
			if not (wu_v is String) or (wu_v as String).strip_edges() == "":
				return "Character 'ways_unlocked' entries must be non-empty Strings."
	if data.has("sealing_job") and data["sealing_job"] != null:
		if not (data["sealing_job"] is Dictionary):
			return "Character 'sealing_job' must be null or a Dictionary."
		var sj: Dictionary = data["sealing_job"] as Dictionary
		if sj.has("reserved_items") and not (sj["reserved_items"] is Array):
			return "Character 'sealing_job.reserved_items' must be an Array."
	if data.has("sealing_exhaustion_seasons"):
		var ses_t: int = typeof(data["sealing_exhaustion_seasons"])
		if ses_t != TYPE_INT and ses_t != TYPE_FLOAT:
			return "Character 'sealing_exhaustion_seasons' must be an integer."
	for nk in ["natal_base_seasons", "natal_anchor_season", "sun_dao_tam_realm_gained"]:
		if data.has(nk):
			var nt_t: int = typeof(data[nk])
			if nt_t != TYPE_INT and nt_t != TYPE_FLOAT:
				return "Character '%s' must be an integer." % nk
	if data.has("insect_colonies"):
		for col in data["insect_colonies"]:
			if not (col is Dictionary):
				return "Character 'insect_colonies' entries must be Dictionaries."
	if data.has("techniques"):
		var techs: Dictionary = data["techniques"]
		for tk in techs:
			if not (techs[tk] is Dictionary):
				return "Character technique '%s' must be a Dictionary." % str(tk)
	if data.has("skills"):
		var sks: Dictionary = data["skills"]
		for sk_k in sks:
			if not (sks[sk_k] is Dictionary):
				return "Character skill '%s' must be a Dictionary." % str(sk_k)
	return ""


static func _as_dict(d: Dictionary, key: String, fallback: Dictionary = {}) -> Dictionary:
	var v: Variant = d.get(key, null)
	return v if v is Dictionary else fallback


static func _as_arr(d: Dictionary, key: String, fallback: Array = []) -> Array:
	var v: Variant = d.get(key, null)
	return v if v is Array else fallback


static func _as_int(d: Dictionary, key: String, fallback: int = 0) -> int:
	var v: Variant = d.get(key, null)
	if v is int:
		return int(v)
	if v is float:
		var f: float = float(v)
		if is_nan(f) or is_inf(f):
			return fallback
		return int(f)
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


static func _as_float(d: Dictionary, key: String, fallback: float = 0.0) -> float:
	var v: Variant = d.get(key, null)
	if v is int or v is float:
		var f: float = float(v)
		return fallback if (is_nan(f) or is_inf(f)) else f
	if v is String and (v as String).is_valid_float():
		var f: float = (v as String).to_float()
		return fallback if (is_nan(f) or is_inf(f)) else f
	return fallback


static func _as_bool(d: Dictionary, key: String, fallback: bool = false) -> bool:
	var v: Variant = d.get(key, null)
	if v == null:
		return fallback
	if v is bool:
		return bool(v)
	if v is int or v is float:
		var f: float = float(v)
		if is_nan(f):
			return fallback
		return f != 0.0
	if v is String:
		var s: String = (v as String).strip_edges().to_lower()
		if s in ["false", "0", ""]:
			return false
		if s in ["true", "1"]:
			return true
		return fallback
	return bool(v)


static func _as_str(d: Dictionary, key: String, fallback: String = "") -> String:
	var v: Variant = d.get(key, null)
	return str(v) if v != null else fallback


## Restores a character from a record. JSON floats are converted back to ints.
static func from_dict(d: Dictionary) -> Character:
	var c := Character.new()
	c.id = _as_str(d, "id", "")
	c.name = _as_str(d, "name", "")
	c.gender = _as_str(d, "gender", "male")
	c.age = _as_float(d, "age", 16.0)
	c.alive = _as_bool(d, "alive", true)
	c.death_cause = _as_str(d, "death_cause", "")
	c.is_player = _as_bool(d, "is_player", false)
	c.birth_mode = _as_str(d, "birth_mode", "thien_dinh")
	c.origin = _as_str(d, "origin", "")
	c.archetype = _as_str(d, "archetype", "tan_tu")
	c.traits = _as_arr(d, "traits").duplicate(true)
	c.npc_traits = _as_dict(d, "npc_traits").duplicate(true)
	c.tie_rows = _as_arr(d, "tie_rows").duplicate(true)
	c.met_list = _as_arr(d, "met_list").duplicate(true)
	c._diagram = _as_dict(d, "diagram").duplicate(true)
	if c._diagram.has("level"):
		c._diagram["level"] = _as_int(c._diagram, "level", 1)
	if c._diagram.has("lay"):
		c._diagram["lay"] = _as_bool(c._diagram, "lay", false)
	if d.has("diagram_preset_foreseen"):
		c.diagram_preset_foreseen = normalize_diagram_preset(d.get("diagram_preset_foreseen", {}), false)
	else:
		# Legacy single-c.diagram save migration under SAVE_VERSION = 3 (AC-GL-16): seed foreseen preset from c.diagram.
		c.diagram_preset_foreseen = normalize_diagram_preset(c._diagram, false)
	if d.has("diagram_preset_ambush"):
		c.diagram_preset_ambush = normalize_diagram_preset(d.get("diagram_preset_ambush", {}), true)
	else:
		# Legacy single-c.diagram save migration under SAVE_VERSION = 3 (AC-GL-16): seed ambush preset with lay = false.
		c.diagram_preset_ambush = normalize_diagram_preset(c._diagram, true)
	c.known_diagrams = _as_arr(d, "known_diagrams").duplicate(true)
	for kd in c.known_diagrams:
		if kd is Dictionary and (kd as Dictionary).has("level"):
			(kd as Dictionary)["level"] = _as_int(kd as Dictionary, "level", 1)
	c.known_blueprints = []
	for bp in _as_arr(d, "known_blueprints"):
		var s_bp: String = str(bp)
		if s_bp != "" and not c.known_blueprints.has(s_bp):
			c.known_blueprints.append(s_bp)
	c.known_talisman_patterns = []
	for pat in _as_arr(d, "known_talisman_patterns"):
		var s_pat: String = str(pat)
		if s_pat != "" and not c.known_talisman_patterns.has(s_pat):
			c.known_talisman_patterns.append(s_pat)
	c.sealing_job = normalize_sealing_job(d.get("sealing_job", null))
	c.sealing_exhaustion_seasons = maxi(0, _as_int(d, "sealing_exhaustion_seasons", 0))
	c.is_beast = _as_bool(d, "is_beast", false)
	var tp: Dictionary = _as_dict(d, "thien_phu")
	for k in tp.keys():
		c.thien_phu[str(k)] = _as_int(tp, str(k), 0)
	c.linh_can = LinhCan.from_dict(_as_dict(d, "linh_can"))
	c.realm_index = _as_int(d, "realm_index", 0)
	c.stage = _as_int(d, "stage", 0)
	c.level = _as_int(d, "level", 1)
	c.level_peak = _as_int(d, "level_peak", c.level)
	c.tu_vi = _as_float(d, "tu_vi", 0.0)
	c.bare_attempts = _as_int(d, "bare_attempts", 0)
	c.failed_pills = _as_int(d, "failed_pills", 0)
	c.talisman_used = _as_bool(d, "talisman_used", _as_bool(d, "talisman_used_this_breakthrough", false))
	c.attempt_log = []
	for x in _as_arr(d, "attempt_log"):
		if x is int or x is float:
			c.attempt_log.append(float(x))
	c.has_insight = _as_bool(d, "has_insight", false)
	c.cap_used = _as_dict(d, "cap_used").duplicate(true)
	c.fight_meters = {}
	var fm_m: Dictionary = _as_dict(d, "fight_meters")
	for k in fm_m.keys():
		c.fight_meters[str(k)] = clampf(_as_float(fm_m, str(k), 0.0), 0.0, 1.0)
	c.lifespan_bonus = _as_float(d, "lifespan_bonus", 0.0)
	c.vitality = _as_float(d, "vitality", 1.0)
	c.dan_doc = clampf(_as_float(d, "dan_doc", 0.0), 0.0, 100.0)
	c.tam_ma = clampf(_as_float(d, "tam_ma", 0.0), 0.0, 100.0)
	c.linh_thach = _as_int(d, "linh_thach", 0)
	c.techniques = {}
	var raw_techs: Dictionary = _as_dict(d, "techniques")
	for k in raw_techs.keys():
		if raw_techs[k] is Dictionary:
			var td: Dictionary = (raw_techs[k] as Dictionary).duplicate(true)
			td["layer"] = _as_int(td, "layer", 1)
			if td.has("seal_seasons"):
				td["seal_seasons"] = _as_int(td, "seal_seasons", 0)
			if td.get("def", null) is Dictionary:
				var tdef: Dictionary = td["def"] as Dictionary
				if tdef.has("tier"):
					tdef["tier"] = _as_int(tdef, "tier", 0)
				if tdef.has("layers"):
					tdef["layers"] = _as_int(tdef, "layers", 1)
			c.techniques[str(k)] = td
	c.main_tech = _as_str(d, "main_tech", "")
	c.aux_tech = _as_arr(d, "aux_tech", ["", ""]).map(func(x): return str(x) if x != null else "")
	c.second_tech = _as_str(d, "second_tech", "")
	c.equipped = _as_arr(d, "equipped").duplicate(true)
	c.equip_slots = _as_dict(d, "equip_slots").duplicate(true)
	c.tree_nodes = []
	for n in _as_arr(d, "tree_nodes"):
		if n is int or n is float:
			c.tree_nodes.append(int(n))
	c.tree_points = _as_int(d, "tree_points", 0)
	c.tree_baseline = _as_str(d, "tree_baseline", "")
	c.side_tree_ranks = normalize_side_tree_ranks(d.get("side_tree_ranks", {}))
	c.dao_do_masteries = normalize_dao_do_masteries(d.get("dao_do_masteries", {}))
	c.ways_unlocked = normalize_ways_unlocked(d.get("ways_unlocked", []))
	c.way_nodes_open = normalize_way_nodes_open(d.get("way_nodes_open", {}))
	c.way_glimpses_used = normalize_way_glimpses_used(d.get("way_glimpses_used", {}))
	c.avatar_way_id = _as_str(d, "avatar_way_id", "").strip_edges()
	c.prep_choice_presets = normalize_prep_choice_presets(d.get("prep_choice_presets", {}))
	c.stored_jade_art = _as_str(d, "stored_jade_art", "").strip_edges()
	c.si_chosen_tag = _as_str(d, "si_chosen_tag", "").strip_edges()
	c.canonical_dao = _as_str(d, "canonical_dao", "").strip_edges()
	c.dao_facet = _as_str(d, "dao_facet", "").strip_edges()
	c.scripted_dao = normalize_scripted_dao(d.get("scripted_dao", {}))
	c.gp_st_season = _as_int(d, "gp_st_season", -1)
	c.gp_st_raw_used = normalize_gp_st_raw_used(d.get("gp_st_raw_used", {}))
	c.gp_access_toggles = normalize_gp_access_toggles(d.get("gp_access_toggles", {}))
	c.capabilities = []
	for cap_v in _as_arr(d, "capabilities"):
		if cap_v is int or cap_v is float:
			c.capabilities.append(int(cap_v))
	if d.has("natal_item_id") or d.has("natal_seasons") or d.has("natal_paused"):
		c.natal_item_id = _as_str(d, "natal_item_id", "")
		c.natal_seasons = maxi(0, _as_int(d, "natal_seasons", 0))
		c.natal_paused = _as_bool(d, "natal_paused", false)
	elif _as_str(d, "nurtured_id", "") != "":
		c.natal_item_id = _as_str(d, "nurtured_id", "")
		c.natal_seasons = maxi(0, _as_int(d, "nurture_years", 0) * 4)
		c.natal_paused = false
	else:
		c.natal_item_id = ""
		c.natal_seasons = 0
		c.natal_paused = false
	c.natal_base_seasons = maxi(0, _as_int(d, "natal_base_seasons", 0))
	c.natal_anchor_season = _as_int(d, "natal_anchor_season", -1)
	c.natal_attuned_this_season = false
	c.visited = _as_arr(d, "visited").map(func(x): return str(x) if x != null else "")
	c.blink_year = _as_int(d, "blink_year", -1)
	c.skills = {}
	var sk: Dictionary = _as_dict(d, "skills")
	for k in sk.keys():
		if sk[k] is Dictionary:
			var skd: Dictionary = sk[k]
			c.skills[str(k)] = {"level": _as_int(skd, "level", 0), "xp": _as_float(skd, "xp", 0.0)}
	c.pill_uses = {}
	var pu: Dictionary = _as_dict(d, "pill_uses")
	for k in pu.keys():
		c.pill_uses[str(k)] = _as_int(pu, str(k), 0)
	c.beasts = _as_arr(d, "beasts").map(func(x): return str(x) if x != null else "")
	c.insect_colonies = []
	for raw_col in _as_arr(d, "insect_colonies"):
		if raw_col is Dictionary:
			c.insect_colonies.append(normalize_insect_colony(raw_col as Dictionary))
	c.perks = _as_arr(d, "perks").map(func(x): return str(x) if x != null else "")
	c.has_edge = _as_bool(d, "has_edge", false)
	c.background = _as_str(d, "background", "")
	c.bt_fate = _as_dict(d, "bt_fate").duplicate(true)
	if c.bt_fate.has("realm"):
		c.bt_fate["realm"] = _as_int(c.bt_fate, "realm", 0)
	c.owner_id = _as_str(d, "owner_id", "")
	c.loyalty = _as_int(d, "loyalty", 0)
	c.formations = {}
	var fm: Dictionary = _as_dict(d, "formations")
	for k in fm.keys():
		c.formations[str(k)] = _as_int(fm, str(k), 0)
	c.sect_id = _as_str(d, "sect_id", "")
	c.sect_rank = _as_str(d, "sect_rank", "")
	c.location_id = _as_str(d, "location_id", "")
	c.home_id = _as_str(d, "home_id", "")
	c.master_id = _as_str(d, "master_id", "")
	c.parent_id = _as_str(d, "parent_id", "")
	c.attitude = _as_int(d, "attitude", 0)
	c.last_talk_season = _as_int(d, "last_talk_season", -1)
	c.season_time_used = clampf(_as_float(d, "season_time_used", 0.0), 0.0, 1.0)
	c.interaction_buffs = []
	var raw_buffs: Array = _as_arr(d, "interaction_buffs", _as_arr(d, "season_buffs"))
	for raw_b in raw_buffs:
		if raw_b is Dictionary and _as_str(raw_b as Dictionary, "stat", "") != "":
			var bd: Dictionary = raw_b as Dictionary
			c.interaction_buffs.append({
				"source": _as_str(bd, "source", "Giao tế"),
				"stat": _as_str(bd, "stat", ""),
				"value": _as_float(bd, "value", 0.0),
				"expires_season": _as_int(bd, "expires_season", 0),
			})
	c.heart_demon_used = maxf(0.0, _as_float(d, "heart_demon_used", 0.0))
	c.active_visits = _as_arr(d, "active_visits").duplicate(true)
	c.interaction_flags = _as_dict(d, "interaction_flags", _as_dict(d, "flags")).duplicate(true)
	c.tribulation_buffs = []
	for raw_tb in _as_arr(d, "tribulation_buffs"):
		if raw_tb is Dictionary:
			var tb: Dictionary = (raw_tb as Dictionary).duplicate(true)
			var clean_mods: Array = []
			for rm in _as_arr(tb, "mods"):
				if rm is Dictionary and _as_str(rm as Dictionary, "stat", "") != "":
					clean_mods.append({
						"stat": _as_str(rm as Dictionary, "stat", ""),
						"value": _as_float(rm as Dictionary, "value", 0.0),
					})
			tb["mods"] = clean_mods
			c.tribulation_buffs.append(tb)
	c.quest_boons = []
	for raw_qb in _as_arr(d, "quest_boons"):
		if raw_qb is Dictionary:
			var qb: Dictionary = (raw_qb as Dictionary).duplicate(true)
			var clean_qmods: Array = []
			for rm in _as_arr(qb, "mods"):
				if rm is Dictionary and _as_str(rm as Dictionary, "stat", "") != "":
					clean_qmods.append({
						"stat": _as_str(rm as Dictionary, "stat", ""),
						"value": _as_float(rm as Dictionary, "value", 0.0),
					})
			qb["mods"] = clean_qmods
			c.quest_boons.append(qb)
	c.quest_gain_total_w = maxf(0.0, _as_float(d, "quest_gain_total_w", 0.0))
	var raw_qtp: Variant = d.get("quest_tree_points_used", 0)
	if raw_qtp is Dictionary:
		var tp_sum: int = 0
		for v in (raw_qtp as Dictionary).values():
			if v is int or v is float:
				tp_sum += int(v)
		c.quest_tree_points_used = maxi(0, tp_sum)
	elif raw_qtp is int or raw_qtp is float:
		c.quest_tree_points_used = maxi(0, int(raw_qtp))
	else:
		c.quest_tree_points_used = 0
	c.slotted_talismans = []
	for raw_st in _as_arr(d, "slotted_talismans"):
		if raw_st is Dictionary:
			var norm_st: Dictionary = normalize_slotted_talisman(raw_st as Dictionary)
			if str(norm_st.get("template", "")) != "":
				c.slotted_talismans.append(norm_st)
	c.slotted_phu_bao = normalize_slotted_phu_bao(d.get("slotted_phu_bao", {}))
	c.talisman_pouch = normalize_talisman_pouch(d.get("talisman_pouch", []))
	c.breakthrough_ages = normalize_breakthrough_ages(d.get("breakthrough_ages", {}))
	c.hoa_than_root_tier = clampi(_as_int(d, "hoa_than_root_tier", 0), 0, 5)
	if d.has("ever_joined_sect"):
		c.ever_joined_sect = _as_bool(d, "ever_joined_sect", false)
	else:
		c.ever_joined_sect = (c.sect_id != "")
	c.player_milestones = normalize_player_milestones(d.get("player_milestones", {}))
	c.sun_dao_tam_realm_gained = maxi(0, _as_int(d, "sun_dao_tam_realm_gained", 0))
	return c
