class_name GodModeDrawer
extends PanelContainer
## Collapsible Rosewood & Brass God-Mode (*Thiên Đạo*) Drawer (`design/ux/observer-and-chronicle.md`
## Surface 5, Story 2.3).
##
## Fixed `340` layout px wide with pinned header, 5 compact wrapping tabs (`Sculpt`, `Weave`,
## `World`, `Incarnate`, `Ripples`), vertical `ScrollContainer` body built with Godot 4.7
## [FoldableContainer] accordions, searchable `PopupPanel + LineEdit (TextNorm.fold()) + ItemList`
## entity pickers, live Before/After previews via [GameQuery], Cancel-first inline confirmations
## (cinnabar `#84191B` strictly on final irreversible commits), and a pinned Reply Strip footer.
##
## Architecture & Safety Contracts:
## - Zero direct state mutations: emits signals so `MapScreen` routes actions through `TurnController`.
## - Zero direct table reads: reads strictly via [GameQuery] DTOs and allowlisted [GameSession] reads.
## - Zero built-in tooltips: all tooltips route through [TooltipLayer.set_tip].
## - Zero raw Unicode dingbats in runtime UI chrome: uses painted [UiSymbols] textures + localized text.
## - Busy-state safety lock (`set_busy(true)`): sets per-button `BaseButton.disabled = true`, handler
##   `if _busy: return` guards, static `String` tooltips (never `Callable` while busy), and shows an
##   inline header banner (`"Finishing current season..."`) while keeping read-only tabs, Ripples,
##   scrolling, Journal, and Close interactive. NEVER disables root mouse hit-testing.

## Emitted when the user commits any God-Mode operation (`op`, `params`, `is_cinnabar`).
signal op_requested(op: String, params: Dictionary, is_cinnabar: bool)
## Emitted when the user confirms possessing a living non-beast cultivator.
signal possess_requested(pid: String)
## Emitted when the user confirms detaching from an embodied vessel back to Observer View.
signal detach_requested()
## Emitted when the user clicks `[Branch Save]` in the drawer header.
signal quick_branch_save_requested()
## Emitted when the user clicks `[Rollback Last Decree]` in the drawer chrome.
signal rollback_checkpoint_requested()
## Emitted alongside [signal rollback_checkpoint_requested] with the selected 1..3 checkpoint slot.
signal rollback_checkpoint_slot_requested(slot: int)
## Emitted when the user requests picking an entity directly on the continent map
## (`"npc" | "place" | "province" | "tile_drop" | "sect"`).
signal pick_on_map_requested(kind: String)
## Emitted when the user clicks the compact Cancel button in the footer while map-click targeting is active.
signal map_click_cancel_requested()
## Emitted when the user clicks `[Open Sheet]` to sync target from the currently open character sheet.
signal pick_open_sheet_requested()
## Emitted when the user clicks `[Journal]` in the drawer header.
signal open_journal_requested()
## Emitted when the user clicks an entity link (`"npc" | "sect" | "place" | "event"`).
signal open_entity_requested(kind: String, entity_id: String)
## Emitted when the user clicks `[Close]` in the drawer header.
signal close_requested()
## Emitted when the user confirms a composed Story Seed preset (`seed_id`, `steps`, `is_cinnabar`).
signal story_seed_requested(seed_id: String, steps: Array, is_cinnabar: bool)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const DRAWER_WIDTH: float = 340.0

const TAB_SCULPT: int = 0
const TAB_WEAVE: int = 1
const TAB_WORLD: int = 2
const TAB_INCARNATE: int = 3
const TAB_RIPPLES: int = 4
const TAB_RULES_FORGE: int = 5

const TAB_SPECS := [
	{"idx": TAB_SCULPT, "id": "sculpt", "key": "ui.god.tab_sculpt", "fb": "Sculpt", "icon": "medallion_divine_decree", "fb_icon": "badge_star_dao"},
	{"idx": TAB_WEAVE, "id": "weave", "key": "ui.god.tab_weave", "fb": "Weave", "icon": "medallion_battle_clash", "fb_icon": "badge_cat_bond"},
	{"idx": TAB_WORLD, "id": "world", "key": "ui.god.tab_world", "fb": "World", "icon": "medallion_world_happenings", "fb_icon": "badge_cat_era"},
	{"idx": TAB_INCARNATE, "id": "incarnate", "key": "ui.god.tab_incarnate", "fb": "Incarnate", "icon": "medallion_realm_power", "fb_icon": "badge_observer_eye"},
	{"idx": TAB_RIPPLES, "id": "ripples", "key": "ui.god.tab_ripples", "fb": "Ripples", "icon": "medallion_drama_climax", "fb_icon": "badge_world_legends"},
	{"idx": TAB_RULES_FORGE, "id": "rules_forge", "key": "ui.god.tab_rules_forge", "om_id": "god_tab_rules_forge", "fb": "Rules & Forge", "icon": "badge_auto_pause_gear"},
]

const STORYTELLER_PRESET_IDS: Array[String] = [
	"standard",
	"peaceful_dao",
	"turbulent_jianghu",
	"cataclysmic_chaos",
]

const STORYTELLER_DIAL_SPECS := [
	{"key": "mortality_mult", "om_id": "dial_mortality_mult", "fb": "Mortality", "min": 0.5, "max": 2.0, "step": 0.05},
	{"key": "breakthrough_mult", "om_id": "dial_breakthrough_mult", "fb": "Breakthrough", "min": 0.5, "max": 2.0, "step": 0.05},
	{"key": "qi_mult", "om_id": "dial_qi_mult", "fb": "World Qi", "min": 0.5, "max": 2.0, "step": 0.05},
	{"key": "war_mult", "om_id": "dial_war_mult", "fb": "Sect War", "min": 0.5, "max": 2.0, "step": 0.05},
	{"key": "arc_tempo_mult", "om_id": "dial_arc_tempo_mult", "fb": "Arc Tempo", "min": 0.5, "max": 2.5, "step": 0.05},
	{"key": "crisis_freq_mult", "om_id": "dial_crisis_freq_mult", "fb": "Crisis Freq", "min": 0.5, "max": 2.5, "step": 0.05},
]

const DEFAULT_STORYTELLER_PRESETS := {
	"standard": {
		"mortality_mult": 1.0,
		"breakthrough_mult": 1.0,
		"qi_mult": 1.0,
		"war_mult": 1.0,
		"arc_tempo_mult": 1.0,
		"crisis_freq_mult": 1.0,
		"bypass_caps": false,
	},
	"peaceful_dao": {
		"mortality_mult": 0.7,
		"breakthrough_mult": 1.15,
		"qi_mult": 1.15,
		"war_mult": 0.6,
		"arc_tempo_mult": 0.85,
		"crisis_freq_mult": 0.6,
		"bypass_caps": false,
	},
	"turbulent_jianghu": {
		"mortality_mult": 1.25,
		"breakthrough_mult": 1.1,
		"qi_mult": 1.0,
		"war_mult": 1.4,
		"arc_tempo_mult": 1.5,
		"crisis_freq_mult": 1.4,
		"bypass_caps": false,
	},
	"cataclysmic_chaos": {
		"mortality_mult": 1.75,
		"breakthrough_mult": 1.35,
		"qi_mult": 1.3,
		"war_mult": 1.9,
		"arc_tempo_mult": 2.2,
		"crisis_freq_mult": 2.2,
		"bypass_caps": false,
	},
}

const FORGE_ELEMENTS: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
const FORGE_ALIGNMENTS: Array[String] = ["chinh", "trung", "ma"]
const FORGE_CULTIVATOR_CAP: int = 32
const FORGE_RELIC_LURE_CAP: int = 64

const TIE_KINDS: Array[String] = [
	"friend",
	"rival",
	"feud",
	"enmity",
	"dao_lu",
	"ket_nghia",
	"su_do",
	"clear",
]

const TIE_FALLBACKS := {
	"friend": "Friend",
	"rival": "Rival",
	"feud": "Blood Feud",
	"enmity": "Enmity",
	"dao_lu": "Dao Companion",
	"ket_nghia": "Sworn Bond",
	"su_do": "Master & Disciple",
	"clear": "Clear Ties",
}

const WORLD_CYCLES: Array[String] = [
	"secret_realm",
	"beast_tide",
	"demonic_incursion",
	"grand_gathering",
	"grand_auction",
	"sect_tournament",
	"prodigy_wave",
]

const CYCLE_FALLBACKS := {
	"secret_realm": "Secret Realm",
	"beast_tide": "Beast Tide",
	"demonic_incursion": "Demonic Incursion",
	"grand_gathering": "Grand Gathering",
	"grand_auction": "Grand Auction",
	"sect_tournament": "Sect Tournament",
	"prodigy_wave": "Prodigy Wave",
}

const CINNABAR_CYCLES: Array[String] = [
	"beast_tide",
	"demonic_incursion",
]

const SECT_RELATIONS: Array[String] = [
	"war",
	"peace",
	"pact",
	"feud",
	"truce",
]

const SECT_REL_FALLBACKS := {
	"war": "War",
	"peace": "Peace",
	"pact": "Alliance Pact",
	"feud": "Feud",
	"truce": "Truce",
}

const ARC_FAMILIES: Array[String] = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const ARC_FAMILY_FALLBACKS := {
	"blood_vendetta": "Blood Vendetta",
	"forbidden_bond": "Forbidden Bond",
	"relic_scramble": "Relic Scramble",
	"mentor_betrayal": "Mentor Betrayal",
	"prodigy_rivalry": "Prodigy Rivalry",
	"sect_schism": "Sect Schism",
	"fallen_sect_revival": "Fallen Sect Revival",
	"hermit_inheritance": "Hermit Inheritance",
}

const OP_FALLBACKS := {
	"grant_stones": "Grant Spirit Stones",
	"drain_stones": "Drain Spirit Stones",
	"spawn_item": "Bestow Item",
	"transfer_artifact": "Transfer Artifact",
	"advance_realm": "Advance Realm",
	"grant_technique": "Grant Technique",
	"restore_vitality": "Restore Vitality",
	"adjust_lifespan": "Adjust Lifespan",
	"edit_trait": "Edit Trait",
	"trigger_tribulation": "Heavenly Tribulation",
	"trigger_event": "Trigger Event",
	"trigger_arc": "Seed Emergent Arc",
	"edit_tie": "Weave Tie",
	"relocate_npc": "Relocate Cultivator",
	"force_duel": "Force Duel",
	"trigger_world_cycle": "World Cycle",
	"shift_land_qi": "Shift Land Qi",
	"edit_sect_politics": "Sect Politics",
	"edit_sect_treasury": "Sect Treasury",
	"set_storyteller_rules": "Storyteller World Rules",
	"create_cultivator": "Forge Cultivator",
	"drop_relic_lure": "Drop Relic Lure",
	"found_sect": "Found Sect",
	"shatter_sect": "Shatter Sect",
	"bless_bloodline": "Bless Bloodline",
}

const STONE_PRESETS: Array[Array] = [
	["1k", 1000],
	["10k", 10000],
	["100k", 100000],
	["1M", 1000000],
]

const DEFAULT_STORY_SEEDS: Array = [
	{
		"id": "anoint_underdog",
		"title_key": "ui.god.seed.anoint_underdog.title",
		"title_fb": "Anoint an Underdog",
		"desc_key": "ui.god.seed.anoint_underdog.desc",
		"desc_fb": "Bestow Spirit Stones, a realm breakthrough, and a forgotten technique upon a humble cultivator to set an unexpected rise in motion.",
		"is_cinnabar": false,
		"ops_template": [
			{"op": "grant_stones", "target_role": "primary_npc", "amount": 50000},
			{"op": "advance_realm", "target_role": "primary_npc", "mode": "breakthrough"},
			{"op": "grant_technique", "target_role": "primary_npc", "tier": "auto"},
		],
	},
	{
		"id": "spark_great_war",
		"title_key": "ui.god.seed.spark_great_war.title",
		"title_fb": "Spark a Great Sect War",
		"desc_key": "ui.god.seed.spark_great_war.desc",
		"desc_fb": "Ignite open war between two rival sects and fill both war treasuries so a continent-shaking campaign erupts at once.",
		"is_cinnabar": true,
		"ops_template": [
			{"op": "edit_sect_politics", "target_role": "primary_sect", "other_role": "secondary_sect", "relation": "war"},
			{"op": "edit_sect_treasury", "target_role": "primary_sect", "delta": 100000},
			{"op": "edit_sect_treasury", "target_role": "secondary_sect", "delta": 100000},
		],
	},
	{
		"id": "awaken_rival_prodigies",
		"title_key": "ui.god.seed.awaken_rival_prodigies.title",
		"title_fb": "Awaken Rival Prodigies",
		"desc_key": "ui.god.seed.awaken_rival_prodigies.desc",
		"desc_fb": "Elevate two rising cultivators, bind them in fierce rivalry, and bring them face to face at the same threshold.",
		"is_cinnabar": false,
		"ops_template": [
			{"op": "advance_realm", "target_role": "primary_npc", "mode": "advance_stage"},
			{"op": "advance_realm", "target_role": "secondary_npc", "mode": "advance_stage"},
			{"op": "edit_tie", "target_role": "primary_npc", "other_role": "secondary_npc", "tie_kind": "rival", "action": "strengthen"},
			{"op": "relocate_npc", "target_role": "secondary_npc", "place_role": "primary_npc_location"},
		],
	},
	{
		"id": "ancient_relic_awakening",
		"title_key": "ui.god.seed.ancient_relic_awakening.title",
		"title_fb": "Ancient Relic Awakening",
		"desc_key": "ui.god.seed.ancient_relic_awakening.desc",
		"desc_fb": "Surge ambient Spirit Qi at a storied site, unseal a Secret Domain, and draw a chosen seeker to its gates.",
		"is_cinnabar": false,
		"ops_template": [
			{"op": "shift_land_qi", "target_role": "primary_place", "qi_mult_divine": 3.0},
			{"op": "trigger_world_cycle", "cycle_id": "secret_realm", "place_role": "primary_place"},
			{"op": "relocate_npc", "target_role": "primary_npc", "place_role": "primary_place"},
		],
	},
	{
		"id": "heavenly_tribulation_storm",
		"title_key": "ui.god.seed.heavenly_tribulation_storm.title",
		"title_fb": "Heavenly Tribulation Storm",
		"desc_key": "ui.god.seed.heavenly_tribulation_storm.desc",
		"desc_fb": "Gather dense Spirit Qi over a chosen peak, restore a pinnacle cultivator's vitality, and call down Heavenly Tribulation.",
		"is_cinnabar": true,
		"ops_template": [
			{"op": "shift_land_qi", "target_role": "primary_place", "qi_mult_divine": 2.5},
			{"op": "restore_vitality", "target_role": "primary_npc"},
			{"op": "trigger_tribulation", "target_role": "primary_npc"},
		],
	},
	{
		"id": "spark_coalition",
		"title_key": "ui.god.seed.spark_coalition.title",
		"title_fb": "Spark Coalition",
		"desc_key": "ui.god.seed.spark_coalition.desc",
		"desc_fb": "Unite rival sects against the continent's foremost hegemon and ignite a grand coalition war.",
		"is_cinnabar": true,
		"ops_template": [
			{"op": "edit_sect_politics", "action": "set_relation", "sect_id": "$primary_sect", "other_sect_id": "$secondary_sect", "relation": "war"},
			{"op": "edit_sect_treasury", "sect_id": "$primary_sect", "delta_stones": 150000},
		],
	},
	{
		"id": "rise_of_new_dynasty",
		"title_key": "ui.god.seed.rise_of_new_dynasty.title",
		"title_fb": "Rise of a New Dynasty",
		"desc_key": "ui.god.seed.rise_of_new_dynasty.desc",
		"desc_fb": "Found a fresh sect at a chosen province, bless its bloodline, and endow its founder with Spirit Stones.",
		"is_cinnabar": false,
		"ops_template": [
			{"op": "grant_stones", "target_id": "$primary_npc", "amount": 50000},
			{"op": "found_sect", "name": "New Dawn Sect", "place_id": "$primary_place", "founder_id": "$primary_npc", "alignment": "chinh", "treasury_lt": 80000},
			{"op": "bless_bloodline", "lineage_id": "", "person_id": "$primary_npc"},
		],
	},
	{
		"id": "shatter_the_hegemon",
		"title_key": "ui.god.seed.shatter_the_hegemon.title",
		"title_fb": "Shatter the Hegemon",
		"desc_key": "ui.god.seed.shatter_the_hegemon.desc",
		"desc_fb": "Shatter a dominant sect into permanent ruins and scatter its legacy across the realm.",
		"is_cinnabar": true,
		"ops_template": [
			{"op": "shatter_sect", "sect_id": "$primary_sect", "conqueror_sect_id": "$secondary_sect"},
		],
	},
	{
		"id": "relic_bloodbath",
		"title_key": "ui.god.seed.relic_bloodbath.title",
		"title_fb": "Relic Bloodbath",
		"desc_key": "ui.god.seed.relic_bloodbath.desc",
		"desc_fb": "Drop a Heaven-tier Relic Lure at a storied site and draw two fierce rivals to its gates.",
		"is_cinnabar": false,
		"ops_template": [
			{"op": "drop_relic_lure", "place_id": "$primary_place", "tier": 3, "element": "hoa"},
			{"op": "relocate_npc", "target_id": "$primary_npc", "place_id": "$primary_place"},
			{"op": "relocate_npc", "target_id": "$secondary_npc", "place_id": "$primary_place"},
			{"op": "edit_tie", "a_id": "$primary_npc", "b_id": "$secondary_npc", "tie_kind": "feud"},
		],
	},
	{
		"id": "age_of_cataclysm",
		"title_key": "ui.god.seed.age_of_cataclysm.title",
		"title_fb": "Age of Cataclysm",
		"desc_key": "ui.god.seed.age_of_cataclysm.desc",
		"desc_fb": "Shift world rules to Cataclysmic Chaos and unleash a continental crisis across the chosen region.",
		"is_cinnabar": true,
		"ops_template": [
			{"op": "set_storyteller_rules", "preset": "cataclysmic_chaos", "mortality_mult": 1.75, "breakthrough_mult": 1.35, "qi_mult": 1.3, "war_mult": 1.9, "arc_tempo_mult": 2.2, "crisis_freq_mult": 2.2, "bypass_caps": false},
			{"op": "trigger_world_cycle", "cycle_id": "beast_tide", "region_id": "$primary_place_region"},
		],
	},
]

const RIPPLES_PAGE_SIZE: int = 8

# Process-wide static caches (eliminates repeated JSON & PNG loads across instances)
static var _art_cache: Dictionary = {}
static var _scrim_tex_cache: Texture2D = null
static var _static_catalog_loaded: bool = false
static var _static_catalog_locale: String = ""
static var _static_catalog_items: Array[Dictionary] = []
static var _static_catalog_techs: Array[Dictionary] = []
static var _static_catalog_traits: Array[Dictionary] = []
static var _static_catalog_events: Array[Dictionary] = []
static var _static_catalog_realms: Array[String] = []
static var _static_catalog_realm_stage_counts: Array[int] = []
static var _static_catalog_story_seeds: Array[Dictionary] = []
static var _static_interventions_cfg: Dictionary = {}

# Session & localization references
var _session: GameSession = null
var _loc_ref: Loc = null
var _busy: bool = false
var _deferred_refresh: bool = false
var _active_tab: int = TAB_SCULPT
var _cached_session_ref: WeakRef = null
var _cached_revision: int = -1
var _cached_is_sandbox: bool = false
var _cached_intervention_count: int = 0
var _npc_candidates_rev: int = -1
var _event_candidates_rev: int = -1
var _target_person_cache: Dictionary = {}
var _rebuilding_tab: bool = false
var _in_open_call: bool = false

# Persistent per-tab working selections
var _target_npc_id: String = ""
var _fighter_a_id: String = ""
var _fighter_b_id: String = ""
var _tie_a_id: String = ""
var _tie_b_id: String = ""
var _tie_kind: String = "friend"
var _tie_override_vows: bool = false
var _duel_lethal: bool = false
var _duel_watch_both: bool = true
var _stones_amount: int = 10000
var _selected_item_id: String = ""
var _selected_item_unique: bool = false
var _item_qty: int = 1
var _item_override_cap: bool = false
var _target_realm_idx: int = 1
var _selected_tech_id: String = ""
var _lifespan_delta: int = 100
var _selected_trait_id: String = ""
var _selected_event_id: String = ""
var _event_trigger_mode: String = "event"
var _selected_arc_family: String = "blood_vendetta"
var _arc_secondary_actor_id: String = ""
var _target_place_id: String = ""
var _relocate_place_id: String = ""
var _qi_mult: float = 1.0
var _selected_cycle_id: String = "secret_realm"
var _selected_region_id: String = ""
var _sect_a_id: String = ""
var _sect_b_id: String = ""
var _sect_successor_id: String = ""
var _sect_relation: String = "war"
var _vassal_loyalty: int = 50
var _sect_treasury_amount: int = 10000
var _selected_seed_id: String = ""
var _reply_is_custom: bool = false
var _reply_is_error: bool = false
var _pre_busy_reply_saved: bool = false
var _pre_busy_reply_text: String = ""
var _pre_busy_reply_is_error: bool = false
var _pre_busy_reply_custom: bool = false
var _reply_updated_while_busy: bool = false
var _clamping_width: bool = false

# Ripples tab read-only state
var _ripples_search: String = ""
var _ripples_page: int = 0
var _ripples_expanded: Dictionary = {}  # intervention_id -> bool
var _last_ripples_payload: Dictionary = {}

# Tab 6 (Rules & Forge) persistent working state
var _storyteller_cfg: Dictionary = {}
var _rules_preset: String = "standard"
var _rules_dials: Dictionary = {
	"mortality_mult": 1.0,
	"breakthrough_mult": 1.0,
	"qi_mult": 1.0,
	"war_mult": 1.0,
	"arc_tempo_mult": 1.0,
	"crisis_freq_mult": 1.0,
}
var _rules_bypass_caps: bool = false
var _rules_dirty: bool = false
var _rules_synced_rev: int = -1
var _story_seed_overrides: Dictionary = {}  # seed_id -> Dictionary overrides
var _forge_cult_name: String = ""
var _forge_cult_realm: int = 0
var _forge_cult_element: String = "kim"
var _forge_cult_sect_id: String = ""
var _forge_cult_place_id: String = ""
var _forge_cult_purse: int = 1000
var _forge_cult_trait_id: String = ""
var _forge_relic_place_id: String = ""
var _forge_relic_tier: int = 2
var _forge_relic_element: String = "kim"
var _forge_sect_name: String = ""
var _forge_sect_place_id: String = ""
var _forge_sect_founder_id: String = ""
var _forge_sect_alignment: String = "chinh"
var _forge_sect_treasury: int = 50000
var _forge_bless_lineage_id: String = ""
var _forge_bless_person_id: String = ""
var _forge_shatter_sect_id: String = ""
var _forge_shatter_conqueror_id: String = ""
var _pending_map_pick_slot: String = ""
var _map_pick_rev_by_slot: Dictionary = {}
var _map_pick_label_by_slot: Dictionary = {}
var _cached_lineages: Array[Dictionary] = []

# Accordion folded state memory (section_key -> bool folded)
var _fold_states: Dictionary = {
	"sculpt_stones": false,
	"sculpt_items": true,
	"sculpt_cult": true,
	"sculpt_body": true,
	"weave_duel": false,
	"weave_ties": true,
	"weave_relocate": true,
	"weave_event": true,
	"weave_seeds": true,
	"world_qi": false,
	"world_cycles": true,
	"world_sects": true,
	"rf_storyteller": false,
	"rf_create_cultivator": true,
	"rf_drop_relic": true,
	"rf_found_sect": true,
	"rf_bless_bloodline": true,
	"rf_shatter_sect": true,
}

# Active inline Cancel-first confirmation state: {key, title, lines, confirm_label, is_cinnabar, payload}
var _armed_confirm: Dictionary = {}

# Cached entity lists & static JSON catalogs
var _cached_npcs: Array[Dictionary] = []
var _cached_places: Array[Dictionary] = []
var _cached_regions: Array[Dictionary] = []
var _cached_sects: Array[Dictionary] = []
var _catalog_loaded: bool = false
var _catalog_locale: String = ""
var _catalog_items: Array[Dictionary] = []
var _catalog_techs: Array[Dictionary] = []
var _catalog_traits: Array[Dictionary] = []
var _catalog_events: Array[Dictionary] = []
var _catalog_realms: Array[String] = []
var _catalog_realm_stage_counts: Array[int] = []
var _catalog_story_seeds: Array[Dictionary] = []
var _interventions_cfg: Dictionary = {}

# Mutating controls tracked for per-button busy lock
var _mutating_buttons: Array[Dictionary] = []  # [{btn: BaseButton, tip: Variant, base_disabled: bool, disabled_tip: String}]

# Persistent chrome widgets
var _title_lbl: Label = null
var _banner_sub_lbl: Label = null
var _sandbox_ic: TextureRect = null
var _btn_branch_save: Button = null
var _rollback_row: HBoxContainer = null
var _opt_checkpoint_slot: OptionButton = null
var _btn_rollback_decree: Button = null
var _rollback_confirm_host: VBoxContainer = null
var _checkpoint_warn_banner: PanelContainer = null
var _checkpoint_warn_lbl: Label = null
var _latest_checkpoint_meta: Dictionary = {}
var _checkpoints_list: Array[Dictionary] = []
var _selected_checkpoint_slot: int = -1
var _syncing_cp_selector: bool = false
var _cp_cooldown_warn_msg: String = ""
var _cp_cooldown_warn_sec: int = 0
var _cp_cooldown_started_unix: int = 0
var _cp_cooldown_tick_acc: float = 0.0
var _cp_cooldown_last_rem_sec: int = -1
var _cp_multi_meta: Dictionary = {}
var _btn_journal: Button = null
var _btn_close: Button = null
var _busy_banner: PanelContainer = null
var _busy_lbl: Label = null
var _readonly_banner: PanelContainer = null
var _readonly_lbl: Label = null
var _tabs_flow: HFlowContainer = null
var _tab_buttons: Array[Button] = []
var _body_scroll: ScrollContainer = null
var _body_col: VBoxContainer = null
var _reply_panel: PanelContainer = null
var _reply_ic: TextureRect = null
var _reply_lbl: Label = null
var _reply_view_btn: Button = null
var _reply_cancel_target_btn: Button = null
var _map_click_targeting_active: bool = false
var _reply_link_kind: String = ""
var _reply_link_id: String = ""
var _live_polite: Label = null
var _live_assertive: Label = null

# Reusable searchable entity picker PopupPanel + LineEdit (TextNorm.fold()) + ItemList
var _picker_popup: PopupPanel = null
var _picker_title_lbl: Label = null
var _picker_search_edit: LineEdit = null
var _picker_list: ItemList = null
var _picker_btn_select: Button = null
var _picker_btn_cancel: Button = null
var _picker_all_items: Array[Dictionary] = []
var _picker_filtered: Array[Dictionary] = []
var _picker_callback: Callable = Callable()


func _init() -> void:
	name = "GodModeDrawer"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(DRAWER_WIDTH, 0.0)
	size = Vector2(DRAWER_WIDTH, size.y)
	size_flags_horizontal = Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override(
		&"panel",
		_W.sb(
			Color("#2A1A12"),
			Illustrated.BRASS,
			2,
			4,
			8.0,
			8.0,
			10,
			Color(0.03, 0.01, 0.01, 0.65)
		)
	)
	_ensure_static_catalogs()
	_build_shell()
	_build_picker_popup()
	_rebuild_active_tab()
	resized.connect(_enforce_drawer_width)
	minimum_size_changed.connect(_enforce_drawer_width)
	visibility_changed.connect(_on_visibility_changed)


func _is_same_cached_session() -> bool:
	return _cached_session_ref != null and is_same(_cached_session_ref.get_ref(), _session)


func _on_visibility_changed() -> void:
	if not visible or _in_open_call or _session == null or _busy:
		return
	var cur_rev: int = _session.get_state_revision()
	if not _is_same_cached_session() or _cached_revision != cur_rev:
		refresh_from_session(_session)


func _process(delta: float) -> void:
	if not visible:
		return
	var has_warn: bool = _cp_cooldown_warn_msg != ""
	var shatter_armed: bool = str(_armed_confirm.get("key", "")) == "rf_shatter_sect"
	if not has_warn and not shatter_armed:
		return
	_cp_cooldown_tick_acc += delta
	if _cp_cooldown_tick_acc < 0.25:
		return
	_cp_cooldown_tick_acc = 0.0
	var rem_now: int = get_checkpoint_cooldown_remaining_sec()
	if rem_now != _cp_cooldown_last_rem_sec:
		_cp_cooldown_last_rem_sec = rem_now
		if has_warn:
			_refresh_cooldown_warning_banner()
		if shatter_armed and _active_tab == TAB_RULES_FORGE:
			var note_line: String = _shatter_checkpoint_note_line(true)
			var base_lines: Array = Array(_armed_confirm.get("lines", []))
			if not base_lines.is_empty():
				var kept: Array = []
				for li in base_lines.size():
					var ls: String = str(base_lines[li]).to_lower()
					if li == base_lines.size() - 1 and (ls.contains("rollback") or ls.contains("hoàn tác") or ls.contains("cooldown") or ls.contains("hồi điểm lưu")):
						continue
					kept.append(base_lines[li])
				if note_line != "":
					kept.append(note_line)
				_armed_confirm["lines"] = kept
				_rebuild_active_tab()


func _enforce_drawer_width() -> void:
	if _clamping_width:
		return
	var target_w: float = DRAWER_WIDTH if size.x > DRAWER_WIDTH + 0.5 else size.x
	var target_h: float = size.y
	if is_inside_tree():
		var vp_h: float = get_viewport_rect().size.y
		if vp_h > 0.0:
			var max_h: float = maxf(320.0, vp_h - position.y - 16.0)
			if target_h > max_h + 0.5:
				target_h = max_h
	if target_w != size.x or target_h != size.y:
		_clamping_width = true
		size = Vector2(target_w, target_h)
		_clamping_width = false


## Injects [param session_ref] ([GameSession]) and optional [param loc_ref] ([Loc]).
## Strictly lazy when hidden so boot/session swaps pay zero query cost until opened.
func setup(session_ref: Object, loc_ref: Object = null) -> void:
	_session = session_ref as GameSession if session_ref is GameSession else null
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc_ref as Loc if loc_ref is Loc else null
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_cached_session_ref = null
	_cached_revision = -1
	_cached_is_sandbox = false
	_cached_intervention_count = 0
	_npc_candidates_rev = -1
	_event_candidates_rev = -1
	_target_person_cache.clear()
	_ensure_static_catalogs()
	_update_chrome_labels()
	if visible and _session != null:
		if _busy:
			_deferred_refresh = true
		else:
			refresh_from_session(_session)


## Toggles busy state while a season simulation job is running.
## Shows the inline header status banner, sets `BaseButton.disabled = true` + static hover tip on
## all mutating buttons, and keeps read-only tabs, Ripples, scroll, Journal, and Close interactive.
## NEVER disables root mouse hit-testing.
func set_busy(busy: bool) -> void:
	var was_busy: bool = _busy
	_busy = busy
	if _busy:
		_armed_confirm.clear()
		if not was_busy:
			_pre_busy_reply_saved = true
			_pre_busy_reply_text = _reply_lbl.text if _reply_lbl != null else ""
			_pre_busy_reply_is_error = _reply_is_error
			_pre_busy_reply_custom = _reply_is_custom
			_reply_updated_while_busy = false
		if _reply_lbl != null and not _reply_updated_while_busy:
			_reply_lbl.text = _busy_text()
			_reply_lbl.add_theme_color_override(&"font_color", Color("#FFF0C8"))
	elif was_busy and _pre_busy_reply_saved:
		_pre_busy_reply_saved = false
		if not _reply_updated_while_busy:
			_reply_is_custom = _pre_busy_reply_custom
			_reply_is_error = _pre_busy_reply_is_error
			if _reply_lbl != null:
				_reply_lbl.text = (
					_pre_busy_reply_text
					if _pre_busy_reply_text != ""
					else _t("ui.god.reply_ready", {}, "Ready to enact a Thiên Đạo decree.")
				)
				_reply_lbl.add_theme_color_override(
					&"font_color",
					RosewoodTheme.semantic_bad_wood() if _reply_is_error else Illustrated.BONE
				)
		_reply_updated_while_busy = false
	_apply_busy_state()
	if not _busy and _deferred_refresh and _session != null:
		_deferred_refresh = false
		refresh_from_session(_session)


## Opens/switches the drawer to [param tab_index] (`0..5`) pre-targeted to an NPC, Sect, or Place.
func open_for_target(tab_index: int, target_kind: String, target_id: String) -> void:
	var norm_tab: int = clampi(tab_index, TAB_SCULPT, TAB_RULES_FORGE)
	var clean_kind: String = target_kind.strip_edges().to_lower()
	var clean_id: String = target_id.strip_edges()
	_armed_confirm.clear()
	match clean_kind:
		"npc", "person", "character":
			if clean_id != "":
				_target_npc_id = clean_id
				_fighter_a_id = clean_id
				_tie_a_id = clean_id
				_forge_sect_founder_id = clean_id
				_forge_bless_person_id = clean_id
		"sect":
			if clean_id != "":
				_sect_a_id = clean_id
				_forge_shatter_sect_id = clean_id
				_fold_states["world_sects"] = false
		"place", "province":
			if clean_id != "":
				_target_place_id = clean_id
				_relocate_place_id = clean_id
				_forge_cult_place_id = clean_id
				_forge_sect_place_id = clean_id
				_fold_states["world_qi"] = false
		"tile_drop":
			if clean_id != "":
				_forge_relic_place_id = clean_id
				_target_place_id = clean_id
	_active_tab = norm_tab
	_in_open_call = true
	visible = true
	_update_rollback_controls()
	_update_tab_styles()
	if not _busy:
		refresh_from_session(_session)
	else:
		_rebuild_active_tab()
	_in_open_call = false


## Switches directly to a drawer tab by string ID (`"sculpt" | "weave" | "world" | "incarnate" | "ripples" | "rules_forge"`)
## or integer index (`0..5`). Returns `true` when matched.
func select_tab(tab_id: Variant) -> bool:
	var target_idx: int = -1
	if tab_id is int:
		var iv: int = int(tab_id)
		if iv >= TAB_SCULPT and iv <= TAB_RULES_FORGE:
			target_idx = iv
	else:
		var sid: String = str(tab_id).strip_edges().to_lower()
		for spec_v in TAB_SPECS:
			var spec: Dictionary = spec_v as Dictionary
			if str(spec.get("id", "")).to_lower() == sid:
				target_idx = int(spec.get("idx", -1))
				break
	if target_idx < 0:
		return false
	_active_tab = target_idx
	_armed_confirm.clear()
	_update_rollback_controls()
	_update_tab_styles()
	_rebuild_active_tab()
	return true


## Applies a target resolved from Map-Click Cursor Mode (`"province" | "tile_drop" | "sect" | "npc" | "place"`),
## stamping the revision captured at pick time for server-side `expected_state_revision` staleness checks.
func set_picked_map_target(
	kind: String, target_id: String, label: String = "", captured_revision: int = -1
) -> void:
	var clean_kind: String = kind.strip_edges().to_lower()
	var clean_id: String = target_id.strip_edges()
	if clean_id == "":
		return
	var rev: int = captured_revision if captured_revision >= 0 else _expected_rev()
	var disp_lbl: String = label.strip_edges()
	var slot: String = _pending_map_pick_slot
	_pending_map_pick_slot = ""
	match clean_kind:
		"province":
			if disp_lbl == "":
				disp_lbl = _place_name(clean_id)
			_target_place_id = clean_id
			if slot == "cult_place":
				_forge_cult_place_id = clean_id
				_map_pick_rev_by_slot["cult_place"] = rev
				_map_pick_label_by_slot["cult_place"] = disp_lbl
			elif slot == "sect_place":
				_forge_sect_place_id = clean_id
				_map_pick_rev_by_slot["sect_place"] = rev
				_map_pick_label_by_slot["sect_place"] = disp_lbl
			else:
				_forge_cult_place_id = clean_id
				_forge_sect_place_id = clean_id
				_map_pick_rev_by_slot["cult_place"] = rev
				_map_pick_rev_by_slot["sect_place"] = rev
				_map_pick_label_by_slot["cult_place"] = disp_lbl
				_map_pick_label_by_slot["sect_place"] = disp_lbl
			_map_pick_rev_by_slot["province"] = rev
			_map_pick_label_by_slot["province"] = disp_lbl
		"tile_drop":
			if disp_lbl == "":
				disp_lbl = _place_name(clean_id)
			_forge_relic_place_id = clean_id
			_target_place_id = clean_id
			_map_pick_rev_by_slot["relic_place"] = rev
			_map_pick_rev_by_slot["tile_drop"] = rev
			_map_pick_label_by_slot["relic_place"] = disp_lbl
			_map_pick_label_by_slot["tile_drop"] = disp_lbl
		"sect":
			if disp_lbl == "":
				disp_lbl = _sect_name(clean_id)
			_forge_shatter_sect_id = clean_id
			_sect_a_id = clean_id
			_map_pick_rev_by_slot["shatter_sect"] = rev
			_map_pick_rev_by_slot["sect"] = rev
			_map_pick_label_by_slot["shatter_sect"] = disp_lbl
			_map_pick_label_by_slot["sect"] = disp_lbl
		"npc", "person", "character":
			if disp_lbl == "":
				disp_lbl = _npc_name(clean_id)
			_target_npc_id = clean_id
			_fighter_a_id = clean_id
			_tie_a_id = clean_id
			_forge_sect_founder_id = clean_id
			_forge_bless_person_id = clean_id
			_map_pick_rev_by_slot["npc"] = rev
			_map_pick_label_by_slot["npc"] = disp_lbl
		_:
			if disp_lbl == "":
				disp_lbl = _place_name(clean_id)
			_target_place_id = clean_id
			_relocate_place_id = clean_id
			_map_pick_rev_by_slot["place"] = rev
			_map_pick_label_by_slot["place"] = disp_lbl
	_armed_confirm.clear()
	show_reply(
		_om("map_pick_selected", "text", {"label": disp_lbl}, "Map target set: {label}"),
		"",
		"",
		false
	)
	_rebuild_active_tab()


## Returns the currently picked map target and captured revision for [param kind].
func get_picked_map_target(kind: String) -> Dictionary:
	var k: String = kind.strip_edges().to_lower()
	match k:
		"province", "cult_place":
			return {
				"id": _forge_cult_place_id,
				"label": str(_map_pick_label_by_slot.get(k, _place_name(_forge_cult_place_id))),
				"expected_state_revision": int(_map_pick_rev_by_slot.get(k, _map_pick_rev_by_slot.get("cult_place", _expected_rev()))),
			}
		"sect_place":
			return {
				"id": _forge_sect_place_id,
				"label": str(_map_pick_label_by_slot.get("sect_place", _place_name(_forge_sect_place_id))),
				"expected_state_revision": int(_map_pick_rev_by_slot.get("sect_place", _expected_rev())),
			}
		"tile_drop", "relic_place":
			return {
				"id": _forge_relic_place_id,
				"label": str(_map_pick_label_by_slot.get("relic_place", _place_name(_forge_relic_place_id))),
				"expected_state_revision": int(_map_pick_rev_by_slot.get("relic_place", _expected_rev())),
			}
		"sect", "shatter_sect":
			return {
				"id": _forge_shatter_sect_id,
				"label": str(_map_pick_label_by_slot.get("shatter_sect", _sect_name(_forge_shatter_sect_id))),
				"expected_state_revision": int(_map_pick_rev_by_slot.get("shatter_sect", _expected_rev())),
			}
		_:
			return {
				"id": _target_place_id,
				"label": _place_name(_target_place_id),
				"expected_state_revision": int(_map_pick_rev_by_slot.get(k, _expected_rev())),
			}


## Returns a read-only copy of the active Tab 6 Storyteller World Rules state.
func get_storyteller_rules_state() -> Dictionary:
	var out: Dictionary = _rules_dials.duplicate(true)
	out["preset"] = _rules_preset
	out["bypass_caps"] = _rules_bypass_caps
	return out


## Applies one of the 4 named Storyteller presets (`standard`, `peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`).
func apply_storyteller_preset(preset_id: String) -> bool:
	var pid: String = preset_id.strip_edges().to_lower()
	var presets_map: Dictionary = _storyteller_presets_map()
	if not presets_map.has(pid) or not (presets_map[pid] is Dictionary):
		return false
	var pdict: Dictionary = presets_map[pid] as Dictionary
	_rules_preset = pid
	for spec_v in STORYTELLER_DIAL_SPECS:
		var dk: String = str((spec_v as Dictionary)["key"])
		_rules_dials[dk] = _clamp_dial(dk, float(pdict.get(dk, 1.0)))
	_rules_bypass_caps = bool(pdict.get("bypass_caps", false))
	_rules_dirty = true
	_armed_confirm.clear()
	if _active_tab == TAB_RULES_FORGE:
		_rebuild_active_tab()
	return true


## Clamps and updates a single Storyteller dial value, switching the preset tag to `"custom"`.
func set_storyteller_dial_value(dial_key: String, value: float) -> float:
	var dk: String = dial_key.strip_edges()
	if not _rules_dials.has(dk):
		return 1.0
	var clamped: float = _clamp_dial(dk, value)
	_rules_dials[dk] = clamped
	_rules_preset = "custom"
	_rules_dirty = true
	return clamped


## Clears stale map-pick revisions and re-arms Storyteller rule re-sync after a committed op or seed.
func on_op_committed(op: String) -> void:
	_map_pick_rev_by_slot.clear()
	if op == "set_storyteller_rules" or op.begins_with("seed:"):
		_rules_dirty = false
		_rules_synced_rev = -1


## Sets optional per-seed target overrides passed into `session.story_seed_preview()` and `session.run_story_seed()`.
func set_story_seed_overrides(seed_id: String, overrides: Dictionary) -> void:
	var sid: String = seed_id.strip_edges()
	if sid == "":
		return
	if overrides.is_empty():
		_story_seed_overrides.erase(sid)
	else:
		_story_seed_overrides[sid] = overrides.duplicate(true)
	if _active_tab == TAB_WEAVE:
		_rebuild_active_tab()


## Clears stored overrides for [param seed_id] (or all seeds when empty).
func clear_story_seed_overrides(seed_id: String = "") -> void:
	var sid: String = seed_id.strip_edges()
	if sid == "":
		_story_seed_overrides.clear()
	else:
		_story_seed_overrides.erase(sid)
	if _active_tab == TAB_WEAVE:
		_rebuild_active_tab()


## Returns active overrides for [param seed_id] (empty dictionary when none are set).
func get_story_seed_overrides(seed_id: String) -> Dictionary:
	var sid: String = seed_id.strip_edges()
	var ov_v: Variant = _story_seed_overrides.get(sid, null)
	return (ov_v as Dictionary).duplicate(true) if ov_v is Dictionary else {}


## Switches to the Ripples tab, filters to [param intervention_id], refreshes from session,
## and auto-expands that decree's downstream ripples (`Council P1-8`).
func open_for_ripple(intervention_id: String) -> void:
	var clean_iv: String = intervention_id.strip_edges()
	_armed_confirm.clear()
	_active_tab = TAB_RIPPLES
	_ripples_search = clean_iv
	_ripples_page = 0
	if clean_iv != "":
		_ripples_expanded[clean_iv] = true
	_in_open_call = true
	visible = true
	_update_rollback_controls()
	_update_tab_styles()
	if not _busy:
		refresh_from_session(_session)
	else:
		_rebuild_active_tab()
	_in_open_call = false


## Rebuilds previews and the active tab strictly from [GameQuery] DTOs when `not _busy`.
func refresh_from_session(session_ref: Object = null) -> void:
	if session_ref != null:
		_session = session_ref as GameSession if session_ref is GameSession else null
	if _busy:
		_deferred_refresh = true
		_apply_busy_state()
		return
	_deferred_refresh = false
	if _session != null:
		var sess_cps: Array = _session.list_divine_checkpoints()
		if not sess_cps.is_empty():
			_set_checkpoints_internal(sess_cps)
		else:
			var sess_cp: Dictionary = _session.get_latest_divine_checkpoint_meta()
			if not sess_cp.is_empty():
				_latest_checkpoint_meta = sess_cp.duplicate(true)
				_set_checkpoints_internal([sess_cp])
			else:
				_checkpoints_list.clear()
				_selected_checkpoint_slot = -1
				_latest_checkpoint_meta.clear()
	_refresh_session_caches()
	_sync_default_targets()
	_update_chrome_labels()
	_rebuild_active_tab()


## Updates the active divine checkpoint metadata shown on the one-click `[Rollback Last Decree]` button.
func set_latest_checkpoint(meta: Dictionary) -> void:
	_latest_checkpoint_meta = meta.duplicate(true) if meta is Dictionary else {}
	var merged: Array = []
	if _session != null:
		merged = _session.list_divine_checkpoints()
	var latest_slot_name: String = ""
	if not _latest_checkpoint_meta.is_empty():
		latest_slot_name = str(_latest_checkpoint_meta.get("slot_name", _latest_checkpoint_meta.get("slot", ""))).strip_edges()
		var found_in_merged: bool = false
		for raw_m in merged:
			if raw_m is Dictionary and str((raw_m as Dictionary).get("slot_name", (raw_m as Dictionary).get("slot", ""))).strip_edges() == latest_slot_name:
				found_in_merged = true
				break
		if not found_in_merged:
			merged.push_front(_latest_checkpoint_meta.duplicate(true))
	_set_checkpoints_internal(merged, true)
	if latest_slot_name != "":
		_select_checkpoint_matching_meta(_latest_checkpoint_meta)
	_update_rollback_controls()


## Updates the full list of stored rotating world-scoped divine checkpoints (up to 3, newest first).
## Shows the compact Checkpoint Selector dropdown beside `[Rollback]` whenever `> 1` checkpoint exists.
func set_checkpoints(checkpoints: Array) -> void:
	_set_checkpoints_internal(checkpoints, false)
	_update_rollback_controls()


static func _checkpoint_identity_key(cp: Dictionary) -> String:
	if cp.is_empty():
		return ""
	return "%s|%s|%d|%d|%s|%s" % [
		str(cp.get("slot", "")),
		str(cp.get("slot_name", "")),
		int(cp.get("year", 0)),
		int(cp.get("season", 0)),
		str(cp.get("decree_label", cp.get("reason", ""))).strip_edges(),
		str(cp.get("state_hash", "")).strip_edges(),
	]


func _select_checkpoint_matching_meta(meta: Dictionary) -> void:
	if meta.is_empty() or _checkpoints_list.is_empty():
		return
	var target_name: String = str(meta.get("slot_name", meta.get("slot", ""))).strip_edges()
	var target_slot: int = (
		int(meta.get("slot", 0))
		if meta.get("slot") is int
		else GameSession.parse_divine_checkpoint_slot_index(target_name)
	)
	for cp in _checkpoints_list:
		var cp_name: String = str(cp.get("slot_name", cp.get("slot", ""))).strip_edges()
		var cp_slot: int = int(cp.get("slot", -1))
		if (target_name != "" and cp_name == target_name) or (target_slot > 0 and cp_slot == target_slot):
			_selected_checkpoint_slot = cp_slot
			return
	_selected_checkpoint_slot = int((_checkpoints_list[0] as Dictionary).get("slot", -1))


func _set_checkpoints_internal(checkpoints: Array, force_select_latest: bool = false) -> void:
	var prev_sel: int = _selected_checkpoint_slot
	var prev_latest_key: String = _checkpoint_identity_key(_latest_checkpoint_meta)
	_checkpoints_list.clear()
	var seen_slots: Dictionary = {}
	for raw_cp in checkpoints:
		if not (raw_cp is Dictionary):
			continue
		var cp: Dictionary = (raw_cp as Dictionary).duplicate(true)
		var slot_name: String = str(cp.get("slot_name", cp.get("slot", ""))).strip_edges()
		var slot_idx: int = (
			int(cp.get("slot", 0))
			if cp.get("slot") is int
			else GameSession.parse_divine_checkpoint_slot_index(slot_name)
		)
		if slot_name == "" and str(cp.get("path", "")).strip_edges() == "" and slot_idx <= 0:
			continue
		if slot_idx <= 0:
			slot_idx = _checkpoints_list.size() + 1
		if seen_slots.has(slot_idx):
			continue
		seen_slots[slot_idx] = true
		cp["slot"] = slot_idx
		if slot_name != "":
			cp["slot_name"] = slot_name
		_checkpoints_list.append(cp)
		if _checkpoints_list.size() >= 3:
			break
	if _checkpoints_list.is_empty():
		_selected_checkpoint_slot = -1
		_latest_checkpoint_meta.clear()
		_cp_cooldown_warn_msg = ""
		_cp_cooldown_warn_sec = 0
		_cp_cooldown_started_unix = 0
		_cp_cooldown_tick_acc = 0.0
		_cp_cooldown_last_rem_sec = -1
		_cp_multi_meta.clear()
		return
	_latest_checkpoint_meta = (_checkpoints_list[0] as Dictionary).duplicate(true)
	var new_latest_key: String = _checkpoint_identity_key(_latest_checkpoint_meta)
	var latest_changed: bool = prev_latest_key != new_latest_key
	if force_select_latest or latest_changed or not (prev_sel > 0 and seen_slots.has(prev_sel)):
		_selected_checkpoint_slot = int((_checkpoints_list[0] as Dictionary).get("slot", -1))
	else:
		_selected_checkpoint_slot = prev_sel


## Selects a specific rotating checkpoint slot (`1..3`) in the rollback picker; returns `true` when matched.
func select_checkpoint_slot(slot: int) -> bool:
	for cp in _checkpoints_list:
		if int(cp.get("slot", -1)) == slot:
			_selected_checkpoint_slot = slot
			if str(_armed_confirm.get("key", "")) == "rollback_checkpoint":
				_armed_confirm.clear()
			_update_rollback_controls()
			return true
	return false


## Returns the currently selected checkpoint slot index (`1..3`), or `-1` when none exist.
func get_selected_checkpoint_slot() -> int:
	if _selected_checkpoint_slot > 0:
		return _selected_checkpoint_slot
	if not _checkpoints_list.is_empty():
		return int((_checkpoints_list[0] as Dictionary).get("slot", -1))
	if not _latest_checkpoint_meta.is_empty():
		var sl_v: Variant = _latest_checkpoint_meta.get("slot", "")
		return int(sl_v) if sl_v is int else GameSession.parse_divine_checkpoint_slot_index(str(sl_v))
	return -1


## Returns the metadata dictionary for the currently selected rollback checkpoint, or `{}` if none.
func get_selected_checkpoint_meta() -> Dictionary:
	for cp in _checkpoints_list:
		if int(cp.get("slot", -1)) == _selected_checkpoint_slot:
			return cp.duplicate(true)
	if not _checkpoints_list.is_empty():
		return (_checkpoints_list[0] as Dictionary).duplicate(true)
	return _latest_checkpoint_meta.duplicate(true)


## Returns the compact Checkpoint Selector dropdown (`OptionButton`) beside `[Rollback]` (for tests & focus wiring).
func get_checkpoint_selector() -> OptionButton:
	return _opt_checkpoint_slot


## Displays a visible cooldown / multi-decree warning strip when a decree skipped creating a new divine checkpoint.
## Optional [param multi_meta] accepts `GameSession` game-season metadata (`will_also_undo_decree`,
## `earliest_undone_year`, `earliest_undone_season`, `remaining_seasons`, `cooldown_seasons`).
func set_checkpoint_cooldown_warning(
	warn_msg: String, active_cp: Dictionary = {}, cooldown_sec: int = 120, multi_meta: Dictionary = {}
) -> void:
	if not active_cp.is_empty():
		_latest_checkpoint_meta = active_cp.duplicate(true)
		if _session != null:
			var sess_cps: Array = _session.list_divine_checkpoints()
			if not sess_cps.is_empty():
				_set_checkpoints_internal(sess_cps, true)
		_select_checkpoint_matching_meta(_latest_checkpoint_meta)
	elif not _latest_checkpoint_meta.is_empty():
		_select_checkpoint_matching_meta(_latest_checkpoint_meta)
	_cp_multi_meta = multi_meta.duplicate(true) if not multi_meta.is_empty() else {}
	if _cp_multi_meta.is_empty() and not active_cp.is_empty():
		for mk in ["will_also_undo_decree", "earliest_undone_year", "earliest_undone_season", "remaining_seasons", "cooldown_seasons"]:
			if active_cp.has(mk):
				_cp_multi_meta[mk] = active_cp[mk]
	_cp_cooldown_warn_msg = warn_msg.strip_edges()
	if _cp_cooldown_warn_msg == "":
		_cp_multi_meta.clear()
	_cp_cooldown_warn_sec = maxi(0, cooldown_sec)
	var cp_unix: int = int(_latest_checkpoint_meta.get("unix", 0))
	_cp_cooldown_started_unix = cp_unix if cp_unix > 0 else int(Time.get_unix_time_from_system())
	_cp_cooldown_tick_acc = 0.0
	_cp_cooldown_last_rem_sec = -1
	_update_rollback_controls()


## Returns the live remaining seconds on the active divine checkpoint cooldown, or `0` when
## expired/inactive. Optional [param now_unix] overrides system time for deterministic tests.
func get_checkpoint_cooldown_remaining_sec(now_unix: int = -1) -> int:
	var total: int = (
		_cp_cooldown_warn_sec
		if _cp_cooldown_warn_sec > 0
		else int(_latest_checkpoint_meta.get("cooldown_sec", 120 if not _latest_checkpoint_meta.is_empty() else 0))
	)
	if total <= 0:
		return 0
	var started: int = _cp_cooldown_started_unix
	if started <= 0:
		started = int(_latest_checkpoint_meta.get("unix", 0))
	if started <= 0:
		return total if _cp_cooldown_warn_msg != "" else 0
	var now_u: int = now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var elapsed: int = maxi(0, now_u - started)
	return maxi(0, total - elapsed)


func _shatter_checkpoint_note_line(include_reversible_note: bool = false) -> String:
	var has_cp: bool = not _latest_checkpoint_meta.is_empty() or not _checkpoints_list.is_empty()
	var parts: PackedStringArray = PackedStringArray()
	if has_cp or include_reversible_note:
		parts.append(
			_t(
				"ui.god.shatter_reversible_via_rollback",
				{},
				"Only reversible via Rollback (Hoàn Tác Thiên Mệnh)."
			)
		)
	if not _latest_checkpoint_meta.is_empty():
		var rem_sec: int = get_checkpoint_cooldown_remaining_sec()
		if rem_sec > 0:
			var lat_yr: int = int(_latest_checkpoint_meta.get("year", 0))
			var lat_slot: String = str(_latest_checkpoint_meta.get("slot_name", _latest_checkpoint_meta.get("slot", ""))).strip_edges()
			var lat_dec: String = str(_latest_checkpoint_meta.get("decree_label", _latest_checkpoint_meta.get("reason", lat_slot))).strip_edges()
			if lat_dec == "":
				lat_dec = lat_slot
			parts.append(
				_t(
					"ui.god.confirm_shatter_cooldown_note",
					{"year": lat_yr, "decree": lat_dec, "sec": rem_sec},
					"Checkpoint cooldown ({sec}s) active: no fresh pre-shatter snapshot will be created. The last saved checkpoint (Year {year} — {decree}) remains available for rollback."
				)
			)
	return " ".join(parts)


## Clears any active divine checkpoint cooldown warning banner.
func clear_checkpoint_cooldown_warning() -> void:
	_cp_cooldown_warn_msg = ""
	_cp_cooldown_warn_sec = 0
	_cp_cooldown_started_unix = 0
	_cp_cooldown_tick_acc = 0.0
	_cp_cooldown_last_rem_sec = -1
	_cp_multi_meta.clear()
	_update_rollback_controls()


## Returns the `[Rollback Last Decree]` button (for tests & focus wiring).
func get_rollback_button() -> Button:
	return _btn_rollback_decree


## True when the Cancel-first armed rollback confirmation box is currently open.
func is_rollback_confirm_armed() -> bool:
	return str(_armed_confirm.get("key", "")) == "rollback_checkpoint"


## Toggles compact active state in the pinned footer when the top Z1a map-click targeting banner is visible,
## preventing duplicate targeting instructions across the top banner and drawer footer.
func set_map_click_target_active(active: bool) -> void:
	_map_click_targeting_active = active
	if _reply_panel != null:
		_reply_panel.visible = not active
	if active:
		_reply_is_custom = true
		_reply_is_error = false
		_reply_link_kind = ""
		_reply_link_id = ""
		var is_vi_tgt: bool = _loc() != null and _loc().active_locale().strip_edges().to_lower().begins_with("vi")
		if _reply_lbl != null:
			_reply_lbl.text = _om(
				"map_pick_active_short",
				"text",
				{},
				"Đang chọn trên bản đồ" if is_vi_tgt else "Map targeting active"
			)
			_reply_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
		if _reply_ic != null:
			_reply_ic.texture = _icon("badge_observer_eye")
		if _reply_view_btn != null:
			_reply_view_btn.visible = false
		if _reply_cancel_target_btn != null:
			_reply_cancel_target_btn.visible = false
	else:
		if _reply_cancel_target_btn != null:
			_reply_cancel_target_btn.visible = false
		if _reply_ic != null:
			_reply_ic.texture = _icon("badge_warn_brass") if _reply_is_error else _icon("seal_thien_dao")


## Updates the pinned Reply Strip footer, optional `[View]` link button, and AccessKit live announcement.
func show_reply(
	text: String, link_kind: String = "", link_id: String = "", is_error: bool = false
) -> void:
	_map_click_targeting_active = false
	if _reply_panel != null:
		_reply_panel.visible = true
	if _reply_cancel_target_btn != null:
		_reply_cancel_target_btn.visible = false
	_reply_is_custom = true
	_reply_is_error = is_error
	if _busy:
		_reply_updated_while_busy = true
	_reply_link_kind = link_kind.strip_edges().to_lower()
	_reply_link_id = link_id.strip_edges()
	if _reply_lbl != null:
		_reply_lbl.text = text
		_reply_lbl.add_theme_color_override(
			&"font_color",
			RosewoodTheme.semantic_bad_wood() if is_error else Illustrated.BONE
		)
	if _reply_ic != null:
		_reply_ic.texture = _icon("badge_warn_brass") if is_error else _icon("seal_thien_dao")
	if _reply_view_btn != null:
		var has_link: bool = _reply_link_kind != "" and _reply_link_id != ""
		_reply_view_btn.visible = has_link
		if has_link:
			TooltipLayer.set_tip(
				_reply_view_btn,
				_t("ui.god.reply_view_tip", {}, "Inspect target")
			)
	if is_error:
		if _live_assertive != null:
			_live_assertive.text = text
	else:
		if _live_polite != null:
			_live_polite.text = text


## Clears bound session references, selections, cached DTOs, and inline confirmations.
func reset_session() -> void:
	_session = null
	_busy = false
	_deferred_refresh = false
	_target_npc_id = ""
	_fighter_a_id = ""
	_fighter_b_id = ""
	_tie_a_id = ""
	_tie_b_id = ""
	_arc_secondary_actor_id = ""
	_selected_arc_family = "blood_vendetta"
	_target_place_id = ""
	_relocate_place_id = ""
	_sect_a_id = ""
	_sect_b_id = ""
	_sect_successor_id = ""
	_selected_seed_id = ""
	_reply_is_custom = false
	_reply_is_error = false
	_map_click_targeting_active = false
	if _reply_panel != null:
		_reply_panel.visible = true
	if _reply_cancel_target_btn != null:
		_reply_cancel_target_btn.visible = false
	_pre_busy_reply_saved = false
	_pre_busy_reply_text = ""
	_pre_busy_reply_is_error = false
	_pre_busy_reply_custom = false
	_reply_updated_while_busy = false
	_latest_checkpoint_meta.clear()
	_checkpoints_list.clear()
	_selected_checkpoint_slot = -1
	_cp_cooldown_warn_msg = ""
	_cp_cooldown_warn_sec = 0
	_cp_cooldown_started_unix = 0
	_cp_cooldown_tick_acc = 0.0
	_cp_cooldown_last_rem_sec = -1
	_update_rollback_controls()
	_ripples_search = ""
	_ripples_page = 0
	_ripples_expanded.clear()
	_last_ripples_payload = {}
	_rules_preset = "standard"
	_rules_dials = {
		"mortality_mult": 1.0,
		"breakthrough_mult": 1.0,
		"qi_mult": 1.0,
		"war_mult": 1.0,
		"arc_tempo_mult": 1.0,
		"crisis_freq_mult": 1.0,
	}
	_rules_bypass_caps = false
	_rules_dirty = false
	_rules_synced_rev = -1
	_story_seed_overrides.clear()
	_forge_cult_name = ""
	_forge_cult_realm = 0
	_forge_cult_element = "kim"
	_forge_cult_sect_id = ""
	_forge_cult_place_id = ""
	_forge_cult_purse = 1000
	_forge_cult_trait_id = ""
	_forge_relic_place_id = ""
	_forge_relic_tier = 2
	_forge_relic_element = "kim"
	_forge_sect_name = ""
	_forge_sect_place_id = ""
	_forge_sect_founder_id = ""
	_forge_sect_alignment = "chinh"
	_forge_sect_treasury = 50000
	_forge_bless_lineage_id = ""
	_forge_bless_person_id = ""
	_forge_shatter_sect_id = ""
	_forge_shatter_conqueror_id = ""
	_pending_map_pick_slot = ""
	_map_pick_rev_by_slot.clear()
	_map_pick_label_by_slot.clear()
	_cached_lineages.clear()
	_armed_confirm.clear()
	_cached_npcs.clear()
	_cached_places.clear()
	_cached_regions.clear()
	_cached_sects.clear()
	_cached_session_ref = null
	_cached_revision = -1
	_cached_is_sandbox = false
	_cached_intervention_count = 0
	_npc_candidates_rev = -1
	_event_candidates_rev = -1
	_target_person_cache.clear()
	_reply_link_kind = ""
	_reply_link_id = ""
	if _picker_popup != null and _picker_popup.visible:
		_picker_popup.hide()
	if _reply_lbl != null:
		_reply_lbl.text = _t("ui.god.reply_ready", {}, "Ready to enact a Thiên Đạo decree.")
		_reply_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	if _reply_view_btn != null:
		_reply_view_btn.visible = false
	_update_chrome_labels()
	_rebuild_active_tab()


## Returns the currently active tab index (`0..5`).
func active_tab_index() -> int:
	return _active_tab


# ==============================================================================
# Localization, Icons, Styling & Busy-Lock Helpers
# ==============================================================================

func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var tpl: String = fallback if fallback != "" else key
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


## Resolves a localized record field from `assets/data/l10n/{en,vi}/observer_mode.json`
## (supporting `en`, `vi`, and `+40%` `en_PSEUDO` automatically) with safe token substitution.
func _om(record_id: String, field: String = "name", params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("observer_mode", record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback if fallback != "" else record_id
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


func _storyteller_presets_map() -> Dictionary:
	var raw_p: Variant = _storyteller_cfg.get("presets", null)
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		return raw_p as Dictionary
	return DEFAULT_STORYTELLER_PRESETS


func _dial_bounds(dial_key: String) -> Vector2:
	var raw_b: Variant = _storyteller_cfg.get("bounds", null)
	if raw_b is Dictionary and (raw_b as Dictionary).has(dial_key):
		var pair_v: Variant = (raw_b as Dictionary)[dial_key]
		if pair_v is Array and (pair_v as Array).size() >= 2:
			return Vector2(float((pair_v as Array)[0]), float((pair_v as Array)[1]))
	for spec_v in STORYTELLER_DIAL_SPECS:
		var sp: Dictionary = spec_v as Dictionary
		if str(sp.get("key", "")) == dial_key:
			return Vector2(float(sp.get("min", 0.5)), float(sp.get("max", 2.0)))
	return Vector2(0.5, 2.0)


func _clamp_dial(dial_key: String, raw_val: float) -> float:
	var b: Vector2 = _dial_bounds(dial_key)
	var v: float = clampf(raw_val, b.x, b.y)
	return snappedf(v, 0.05)


func _forge_target_rev(slot: String) -> int:
	if _map_pick_rev_by_slot.has(slot):
		var r: int = int(_map_pick_rev_by_slot[slot])
		if r >= 0:
			return r
	return _expected_rev()


func _style_paper_line_edit(le: LineEdit) -> void:
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0.0, 30.0)
	le.focus_mode = Control.FOCUS_ALL
	var le_sb: StyleBoxFlat = _W.sb(Color("#FBF5E4"), Color("#6E5436"), 1, 3, 6.0, 3.0)
	var le_ro: StyleBoxFlat = _W.sb(Color("#EAE0C2"), Color("#8A7456"), 1, 3, 6.0, 3.0)
	le.add_theme_stylebox_override(&"normal", le_sb)
	le.add_theme_stylebox_override(&"read_only", le_ro)
	le.add_theme_stylebox_override(&"focus", _focus_ring())
	le.add_theme_color_override(&"font_color", Illustrated.INK)
	le.add_theme_color_override(&"font_placeholder_color", Color("#6B5A45"))
	le.add_theme_color_override(&"font_uneditable_color", Color("#5B4A38"))
	le.add_theme_color_override(&"caret_color", Illustrated.INK)
	le.add_theme_color_override(&"selection_color", Color("#C9A25A", 0.45))
	le.add_theme_font_size_override(&"font_size", 12)


func _busy_text() -> String:
	return _t("ui.observer.finishing_season", {}, "Finishing current season...")


static func _load_png_cached(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _art_cache.has(res_path):
		return _art_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path, "Texture2D"):
		tex = load(res_path) as Texture2D
	if tex == null and FileAccess.file_exists(res_path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(res_path)) == OK and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_art_cache[res_path] = tex
	return tex


static func _banner_tex(banner_name: String) -> Texture2D:
	var direct: Texture2D = _load_png_cached("res://assets/art/ui_banners/%s.png" % banner_name)
	if direct != null:
		return direct
	return PlaceholderArt.texture()


static func _scrim_texture() -> Texture2D:
	if _scrim_tex_cache != null:
		return _scrim_tex_cache
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(0.08, 0.04, 0.02, 0.14),
		Color(0.09, 0.05, 0.03, 0.48),
		Color(0.11, 0.06, 0.03, 0.88),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 4
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_LINEAR
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	_scrim_tex_cache = gt
	return _scrim_tex_cache


static func _icon(primary_id: String, fallback_id: String = "") -> Texture2D:
	var t: Texture2D = UiSymbols.tex(primary_id)
	if t != null:
		return t
	var direct: Texture2D = _load_png_cached("res://assets/icons/ui/%s.png" % primary_id)
	if direct != null:
		return direct
	if fallback_id != "":
		var fb: Texture2D = UiSymbols.tex(fallback_id)
		if fb != null:
			return fb
		var fb_direct: Texture2D = _load_png_cached("res://assets/icons/ui/%s.png" % fallback_id)
		if fb_direct != null:
			return fb_direct
	return PlaceholderArt.texture()


static func _op_medallion_id(op_id: String) -> String:
	match op_id:
		"force_duel", "trigger_tribulation":
			return "medallion_battle_clash"
		"edit_sect_politics", "edit_sect_treasury":
			return "medallion_sect_politics"
		"advance_realm", "grant_technique", "restore_vitality", "edit_trait":
			return "medallion_breakthrough"
		"spawn_item", "transfer_artifact":
			return "medallion_relic_spark"
		"grant_stones", "drain_stones":
			return "medallion_trade_flow"
		"trigger_arc", "trigger_event", "edit_tie":
			return "medallion_drama_climax"
		"trigger_world_cycle", "shift_land_qi":
			return "medallion_world_happenings"
		"adjust_lifespan":
			return "medallion_legend_death"
		_:
			return "medallion_divine_decree"


static func _resolve_portrait_texture(person_dto: Dictionary) -> Texture2D:
	if person_dto.is_empty():
		return _icon("medallion_realm_power", "badge_observer_eye")
	var raw_p: Variant = person_dto.get("portrait", null)
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		var pt: Texture2D = PortraitPicker.texture_for(raw_p as Dictionary)
		if pt != null:
			return pt
	var p_path: String = str(person_dto.get("portrait_path", "")).strip_edges()
	if p_path != "":
		var loaded: Texture2D = _load_png_cached(p_path)
		if loaded != null:
			return loaded
	return _icon("medallion_realm_power", "badge_observer_eye")


func _person_summary(pid: String) -> Dictionary:
	var cid: String = pid.strip_edges()
	if cid == "":
		return {}
	if _target_person_cache.has(cid):
		return _target_person_cache[cid] as Dictionary
	if _session == null or _busy:
		return {}
	var pd: Dictionary = GameQuery.person(_session, cid)
	_target_person_cache[cid] = pd
	return pd


func _make_medallion_socket(
	parent: Control, icon_id: String, fallback_id: String = "seal_thien_dao", sz: int = 26
) -> PanelContainer:
	var sock := PanelContainer.new()
	sock.custom_minimum_size = Vector2(float(sz), float(sz))
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sock.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#24150E"), Illustrated.BRASS, 1, sz / 2, 2.0, 2.0)
	)
	parent.add_child(sock)
	var tr := TextureRect.new()
	tr.texture = _icon(icon_id, fallback_id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sock.add_child(tr)
	return sock


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


func _expected_rev() -> int:
	return _session.get_state_revision() if _session != null else -1


func _on_locale_changed(_new_locale: String) -> void:
	_ensure_static_catalogs()
	_load_realms_catalog()
	if not _busy:
		_event_candidates_rev = -1
		if _session != null:
			_refresh_session_caches()
	_update_chrome_labels()
	_rebuild_active_tab()


func _register_mutating_button(
	btn: BaseButton, normal_tip: Variant, base_disabled: bool = false, disabled_tip: String = ""
) -> void:
	_mutating_buttons.append({
		"btn": btn,
		"tip": normal_tip,
		"base_disabled": base_disabled,
		"disabled_tip": disabled_tip,
	})
	_apply_busy_to_entry(_mutating_buttons[_mutating_buttons.size() - 1])


func _apply_busy_to_entry(entry: Dictionary) -> void:
	var btn: BaseButton = entry.get("btn", null) as BaseButton
	if btn == null or not is_instance_valid(btn):
		return
	var base_dis: bool = bool(entry.get("base_disabled", false))
	if _busy:
		btn.disabled = true
		TooltipLayer.set_tip(btn, _busy_text())
	else:
		btn.disabled = base_dis
		if base_dis and str(entry.get("disabled_tip", "")) != "":
			TooltipLayer.set_tip(btn, str(entry.get("disabled_tip", "")))
		else:
			TooltipLayer.set_tip(btn, entry.get("tip", ""))


func _apply_busy_state() -> void:
	if _busy_banner != null:
		_busy_banner.visible = _busy
	if _busy_lbl != null:
		_busy_lbl.text = _busy_text()
	if _btn_branch_save != null and is_instance_valid(_btn_branch_save):
		_btn_branch_save.disabled = _busy
		if _busy:
			TooltipLayer.set_tip(_btn_branch_save, _busy_text())
		else:
			TooltipLayer.set_tip(
				_btn_branch_save,
				_t("ui.god.branch_save_tip", {}, "Save an instant named sandbox branch copy")
			)
	_update_rollback_controls()
	for entry in _mutating_buttons:
		_apply_busy_to_entry(entry)


func _gl(record_id: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("grand_sim_ledger", record_id, "name")
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{%s}" % str(pk), str(params[pk]))
	return tpl


func _update_rollback_controls() -> void:
	var sel_cp: Dictionary = get_selected_checkpoint_meta()
	var has_cp: bool = (
		not sel_cp.is_empty()
		and (
			str(sel_cp.get("slot_name", sel_cp.get("slot", ""))).strip_edges() != ""
			or str(sel_cp.get("path", "")).strip_edges() != ""
		)
	)
	var multi_cp: bool = _checkpoints_list.size() > 1
	var cp_yr: int = int(sel_cp.get("year", 0))
	var cp_slot_name: String = str(sel_cp.get("slot_name", sel_cp.get("slot", "")))
	var cp_decree: String = str(
		sel_cp.get("decree_label", sel_cp.get("reason", cp_slot_name))
	).strip_edges()
	if cp_decree == "":
		cp_decree = cp_slot_name

	if _opt_checkpoint_slot != null and is_instance_valid(_opt_checkpoint_slot):
		_syncing_cp_selector = true
		_opt_checkpoint_slot.clear()
		_opt_checkpoint_slot.visible = multi_cp
		_opt_checkpoint_slot.disabled = _busy or not multi_cp
		_opt_checkpoint_slot.accessibility_name = _gl(
			"god_rollback_slot_picker_a11y",
			"Select divine rollback checkpoint"
		)
		var picker_tip: String = _gl(
			"god_rollback_slot_picker_tip",
			"Choose which stored divine checkpoint (up to 3) to restore."
		)
		TooltipLayer.set_tip(_opt_checkpoint_slot, _busy_text() if _busy else picker_tip)
		if multi_cp:
			var sel_item_idx: int = 0
			for i in _checkpoints_list.size():
				var entry: Dictionary = _checkpoints_list[i]
				var e_slot: int = int(entry.get("slot", i + 1))
				var e_yr: int = int(entry.get("year", 0))
				var e_sn: String = str(entry.get("slot_name", str(e_slot)))
				var e_dec: String = str(entry.get("decree_label", entry.get("reason", e_sn))).strip_edges()
				if e_dec == "":
					e_dec = e_sn
				var item_lbl: String = _gl(
					"god_rollback_slot_item_fmt",
					"#{slot} · Y{year} · {decree}",
					{"slot": e_slot, "year": e_yr, "decree": e_dec}
				)
				_opt_checkpoint_slot.add_item(item_lbl, e_slot)
				_opt_checkpoint_slot.set_item_metadata(i, e_slot)
				if e_slot == _selected_checkpoint_slot:
					sel_item_idx = i
			_opt_checkpoint_slot.select(sel_item_idx)
		_syncing_cp_selector = false

	if _btn_rollback_decree != null and is_instance_valid(_btn_rollback_decree):
		_btn_rollback_decree.disabled = _busy or not has_cp
		if has_cp:
			if multi_cp:
				_btn_rollback_decree.size_flags_horizontal = Control.SIZE_SHRINK_END
				_btn_rollback_decree.custom_minimum_size = Vector2(90.0, 28.0)
				_btn_rollback_decree.text = _gl("god_rollback_btn_short", "Rollback")
			else:
				_btn_rollback_decree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_btn_rollback_decree.custom_minimum_size = Vector2(0.0, 28.0)
				_btn_rollback_decree.text = _gl(
					"god_rollback_btn_with_meta",
					"Rollback (Y{year} · {decree})",
					{"year": cp_yr, "decree": cp_decree}
				)
			_btn_rollback_decree.accessibility_name = _gl(
				"god_rollback_btn_with_meta",
				"Rollback (Y{year} · {decree})",
				{"year": cp_yr, "decree": cp_decree}
			)
			var ready_tip: String = _gl(
				"god_rollback_tip_ready",
				"Restore world state prior to {decree} (Year {year}, {slot}).",
				{"decree": cp_decree, "year": cp_yr, "slot": cp_slot_name}
			)
			TooltipLayer.set_tip(_btn_rollback_decree, _busy_text() if _busy else ready_tip)
		else:
			_btn_rollback_decree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_btn_rollback_decree.custom_minimum_size = Vector2(0.0, 28.0)
			_btn_rollback_decree.text = _gl("god_rollback_btn", "Rollback Last Decree")
			_btn_rollback_decree.accessibility_name = _btn_rollback_decree.text
			var none_tip: String = _gl(
				"god_rollback_tip_none",
				"No divine checkpoint saved yet. Enact a major decree to create a rollback point."
			)
			TooltipLayer.set_tip(_btn_rollback_decree, _busy_text() if _busy else none_tip)
	_refresh_cooldown_warning_banner()
	_sync_rollback_confirm_host(has_cp)


func _refresh_cooldown_warning_banner() -> void:
	if _checkpoint_warn_banner == null or not is_instance_valid(_checkpoint_warn_banner):
		return
	var sel_cp: Dictionary = get_selected_checkpoint_meta()
	var has_cp: bool = (
		not sel_cp.is_empty()
		and (
			str(sel_cp.get("slot_name", sel_cp.get("slot", ""))).strip_edges() != ""
			or str(sel_cp.get("path", "")).strip_edges() != ""
		)
	)
	var rem_sec: int = get_checkpoint_cooldown_remaining_sec()
	var show_warn: bool = _cp_cooldown_warn_msg != "" and (has_cp or rem_sec > 0)
	_checkpoint_warn_banner.visible = show_warn
	if not show_warn or _checkpoint_warn_lbl == null:
		return
	var lat_yr: int = int(_latest_checkpoint_meta.get("year", sel_cp.get("year", 0)))
	var lat_slot: String = str(
		_latest_checkpoint_meta.get("slot_name", _latest_checkpoint_meta.get("slot", sel_cp.get("slot_name", sel_cp.get("slot", ""))))
	)
	var lat_dec: String = str(
		_latest_checkpoint_meta.get("decree_label", _latest_checkpoint_meta.get("reason", lat_slot))
	).strip_edges()
	_cp_cooldown_last_rem_sec = rem_sec
	var will_undo_dec: String = str(_cp_multi_meta.get("will_also_undo_decree", "")).strip_edges()
	var undo_yr: int = int(_cp_multi_meta.get("earliest_undone_year", -1))
	var rem_seasons: int = int(_cp_multi_meta.get("remaining_seasons", 0))
	var display_txt: String = ""
	if will_undo_dec != "" or undo_yr > 0:
		var eff_yr: int = undo_yr if undo_yr > 0 else lat_yr
		var eff_dec: String = will_undo_dec if will_undo_dec != "" else lat_dec
		if rem_seasons > 0:
			display_txt = _t(
				"ui.god.multi_decree_undo_warn_seasons",
				{"year": eff_yr, "decree": eff_dec, "seasons": rem_seasons},
				"Rollback will also undo the previous decree from Y{year} ({decree}) · {seasons} seasons left."
			)
		else:
			display_txt = _t(
				"ui.god.multi_decree_undo_warn",
				{"year": eff_yr, "decree": eff_dec},
				"Rollback will also undo the previous decree from Y{year} ({decree})."
			)
	elif rem_sec > 0:
		if has_cp:
			display_txt = _t(
				"ui.god.checkpoint_cooldown_remaining_with_cp",
				{"sec": rem_sec, "year": lat_yr, "decree": lat_dec},
				"Next auto-checkpoint in {sec}s · Rollback: Y{year} ({decree})"
			)
		else:
			display_txt = _t(
				"ui.god.checkpoint_cooldown_remaining",
				{"sec": rem_sec},
				"Next auto-checkpoint in {sec}s"
			)
	else:
		if has_cp:
			display_txt = _t(
				"ui.god.checkpoint_cooldown_ready_with_cp",
				{"year": lat_yr, "decree": lat_dec},
				"Auto-checkpoint ready · Rollback: Y{year} ({decree})"
			)
		else:
			display_txt = _t(
				"ui.god.checkpoint_cooldown_ready",
				{},
				"Auto-checkpoint ready"
			)
	_checkpoint_warn_lbl.text = display_txt
	TooltipLayer.set_tip(_checkpoint_warn_banner, display_txt)


func _arm_rollback_confirm() -> void:
	var sel_cp: Dictionary = get_selected_checkpoint_meta()
	if _busy or sel_cp.is_empty():
		return
	var cp_yr: int = int(sel_cp.get("year", 0))
	var cp_sn: int = int(sel_cp.get("season", 0))
	var cp_slot_name: String = str(sel_cp.get("slot_name", sel_cp.get("slot", "")))
	var cp_decree: String = str(
		sel_cp.get("decree_label", sel_cp.get("reason", cp_slot_name))
	).strip_edges()
	if cp_decree == "":
		cp_decree = cp_slot_name
	var cur_yr: int = cp_yr
	var cur_sn: int = cp_sn
	if _session != null:
		var clk: Dictionary = GameQuery.clock(_session)
		cur_yr = int(clk.get("year", cp_yr))
		cur_sn = int(clk.get("season", cp_sn))
	var total_seasons_lost: int = maxi(0, (cur_yr * 4 + cur_sn) - (cp_yr * 4 + cp_sn))
	var years_lost: int = total_seasons_lost / 4
	var rem_seasons_lost: int = total_seasons_lost % 4
	var impact_line: String
	if years_lost > 0 and rem_seasons_lost > 0:
		impact_line = _gl(
			"god_rollback_confirm_line_yr_sn",
			"Discards {years} yr {seasons} seasons since Y{year} · {decree}",
			{"years": years_lost, "seasons": rem_seasons_lost, "year": cp_yr, "decree": cp_decree}
		)
	elif years_lost > 0:
		impact_line = _gl(
			"god_rollback_confirm_line_years",
			"Discards {years} yr since Y{year} · {decree}",
			{"years": years_lost, "year": cp_yr, "decree": cp_decree}
		)
	elif rem_seasons_lost > 0:
		impact_line = _gl(
			"god_rollback_confirm_line_seasons",
			"Discards {seasons} seasons since Y{year} · {decree}",
			{"seasons": rem_seasons_lost, "year": cp_yr, "decree": cp_decree}
		)
	else:
		impact_line = _gl(
			"god_rollback_confirm_line_same_season",
			"Discards 0 yr (changes since Y{year} · {decree})",
			{"year": cp_yr, "decree": cp_decree}
		)
	_armed_confirm = {
		"key": "rollback_checkpoint",
		"title": _gl("god_rollback_confirm_title", "Confirm Rollback?"),
		"lines": [impact_line],
		"confirm_label": _gl("god_rollback_confirm_btn", "Confirm Rollback"),
		"is_cinnabar": true,
		"payload": sel_cp.duplicate(true),
	}
	_update_rollback_controls()


func _sync_rollback_confirm_host(has_cp: bool) -> void:
	if _rollback_confirm_host == null or not is_instance_valid(_rollback_confirm_host):
		return
	for ch in _rollback_confirm_host.get_children():
		_rollback_confirm_host.remove_child(ch)
		ch.queue_free()
	var is_armed: bool = (
		not _busy
		and has_cp
		and str(_armed_confirm.get("key", "")) == "rollback_checkpoint"
	)
	_rollback_confirm_host.visible = is_armed
	if is_armed:
		_render_inline_confirm(
			_rollback_confirm_host,
			"rollback_checkpoint",
			func() -> void:
				var sel_slot: int = get_selected_checkpoint_slot()
				rollback_checkpoint_requested.emit()
				if sel_slot > 0:
					rollback_checkpoint_slot_requested.emit(sel_slot)
		)


func _style_wood_action(
	b: Button,
	icon_id: String = "",
	min_w: float = 0.0,
	min_h: float = 32.0,
	clip_label: bool = true
) -> void:
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_text = clip_label
	b.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if clip_label else TextServer.OVERRUN_NO_TRIMMING
	)
	if icon_id != "":
		b.icon = _icon(icon_id)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 14)
		b.add_theme_constant_override(&"h_separation", 4)
	var norm: StyleBoxFlat = _W.sb(Color("#2D1C14"), Illustrated.BRASS_DIM, 1, 3, 7.0, 4.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#40281C"), Illustrated.BRASS)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS)
	var dis: StyleBoxFlat = _W.sb(Color("#3B3126"), Color(Illustrated.SEPIA, 0.45), 1, 3, 7.0, 4.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF5D6"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		12
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())


func _style_cinnabar_commit(b: Button, min_w: float = 0.0, min_h: float = 32.0) -> void:
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var norm: StyleBoxFlat = _W.sb(Color("#84191B"), Color("#C9A25A"), 1, 3, 8.0, 4.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#9D2224"), Color("#E8C166"))
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#661113"), Color("#C9A25A"))
	var dis: StyleBoxFlat = _W.sb(Color("#4A2B28"), Color(Illustrated.SEPIA, 0.45), 1, 3, 8.0, 4.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF6DE"),
			"f": Illustrated.BONE,
			"p": Color("#F5D684"),
			"hp": Color("#F5D684"),
			"d": Color("#A89682"),
		},
		12
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())


func _style_chip_toggle(
	b: Button, active: bool, min_w: float = 0.0, clip_label: bool = true
) -> void:
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 28.0)
	b.clip_text = clip_label
	b.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if clip_label else TextServer.OVERRUN_NO_TRIMMING
	)
	_W.style_tab_active(b, active, 7.0, 3.0, false)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	b.add_theme_font_size_override(&"font_size", 11)


func _style_header_util_btn(b: Button, icon_px: int = 18, min_sz: Vector2 = Vector2(32, 32)) -> void:
	b.custom_minimum_size = min_sz
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_ALL
	var norm: StyleBoxFlat = _W.sb(
		Color("#3A2417"), Color("#E0BA6A"), 1, 3, 4.0, 2.0, 1, Color(0.05, 0.02, 0.01, 0.42)
	)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#4E3220"), Color("#F5D684"))
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#24160E"), Illustrated.BRASS)
	var dis: StyleBoxFlat = _W.sb_dup(norm, Color("#281A12"), Color("#7A5E36"))
	dis.shadow_size = 0
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Color("#FFF6DE"),
			"h": Color("#FFFFFF"),
			"f": Color("#FFF6DE"),
			"p": Color("#F5D684"),
			"hp": Color("#F5D684"),
			"d": Color("#9E8E72"),
		}
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	if b.icon != null:
		b.add_theme_constant_override(&"icon_max_width", icon_px)
		b.add_theme_color_override(&"icon_normal_color", Color("#FFF6DE"))
		b.add_theme_color_override(&"icon_hover_color", Color("#FFFFFF"))
		b.add_theme_color_override(&"icon_focus_color", Color("#FFF6DE"))
		b.add_theme_color_override(&"icon_pressed_color", Color("#F5D684"))
		b.add_theme_color_override(&"icon_disabled_color", Color("#9E8E72"))


func _style_duel_mode_toggle(b: Button, active: bool, is_lethal: bool) -> void:
	b.focus_mode = Control.FOCUS_ALL
	b.toggle_mode = true
	b.button_pressed = active
	b.custom_minimum_size = Vector2(0.0, 30.0)
	b.clip_text = false
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var norm: StyleBoxFlat
	var hov: StyleBoxFlat
	var prs: StyleBoxFlat
	var cols: Dictionary
	if active:
		if is_lethal:
			norm = _W.sb(Color("#84191B"), Color("#E8C166"), 2, 3, 7.0, 4.0)
			hov = _W.sb_dup(norm, Color("#9D2224"), Color("#F5D684"))
			prs = _W.sb_dup(norm, Color("#661113"), Color("#E8C166"))
			cols = {
				"c": Color("#FFF6DE"),
				"h": Color("#FFFFFF"),
				"f": Color("#FFF6DE"),
				"p": Color("#FFF6DE"),
				"hp": Color("#FFFFFF"),
			}
		else:
			norm = _W.sb(Color("#C99E44"), Color("#F5D684"), 2, 3, 7.0, 4.0)
			hov = _W.sb_dup(norm, Color("#DCB25A"), Color("#FFF0B8"))
			prs = _W.sb_dup(norm, Color("#B58932"), Color("#F5D684"))
			cols = {
				"c": Color("#1A0F0A"),
				"h": Color("#1A0F0A"),
				"f": Color("#1A0F0A"),
				"p": Color("#1A0F0A"),
				"hp": Color("#1A0F0A"),
			}
	else:
		norm = _W.sb(Color("#20140E"), Color("#5C4830"), 1, 3, 7.0, 4.0)
		hov = _W.sb_dup(norm, Color("#301E15"), Illustrated.BRASS_DIM)
		prs = _W.sb_dup(norm, Color("#1A100B"), Illustrated.BRASS_DIM)
		cols = {
			"c": Color("#9E8D72"),
			"h": Color("#D8C7A6"),
			"f": Color("#B8A686"),
			"p": Color("#D8C7A6"),
			"hp": Color("#D8C7A6"),
		}
	_W.apply_btn_styles(b, norm, hov, prs, null, false, cols, 11, hov)
	b.add_theme_stylebox_override(&"focus", _focus_ring())


func _style_foldable(fc: FoldableContainer, section_key: String, title_txt: String) -> VBoxContainer:
	fc.name = "Fold_" + section_key
	fc.title = title_txt
	fc.folded = bool(_fold_states.get(section_key, true))
	fc.clip_contents = true
	fc.custom_minimum_size = Vector2.ZERO
	fc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fc.focus_mode = Control.FOCUS_ALL
	if &"title_text_overrun_behavior" in fc:
		fc.set(&"title_text_overrun_behavior", TextServer.OVERRUN_TRIM_ELLIPSIS)
	var hdr_open := _W.sb(Color("#3C2618"), Illustrated.BRASS, 1, 3, 8.0, 2.0)
	var hdr_open_hov := _W.sb_dup(hdr_open, Color("#4D311E"), Color("#E8C166"))
	var hdr_closed := _W.sb(Color("#2B1B12"), Illustrated.BRASS_DIM, 1, 3, 8.0, 2.0)
	var hdr_closed_hov := _W.sb_dup(hdr_closed, Color("#3B251A"), Illustrated.BRASS)
	var body_sb := _W.sb(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 3, 8.0, 3.0)
	fc.add_theme_stylebox_override(&"title_panel", hdr_open)
	fc.add_theme_stylebox_override(&"title_hover_panel", hdr_open_hov)
	fc.add_theme_stylebox_override(&"title_collapsed_panel", hdr_closed)
	fc.add_theme_stylebox_override(&"title_collapsed_hover_panel", hdr_closed_hov)
	fc.add_theme_stylebox_override(&"panel", body_sb)
	fc.add_theme_stylebox_override(&"focus", _focus_ring())
	fc.add_theme_color_override(&"font_color", Color("#FFF3D0"))
	fc.add_theme_color_override(&"hover_font_color", Color("#FFF9E8"))
	fc.add_theme_color_override(&"collapsed_font_color", Illustrated.BONE)
	fc.add_theme_font_size_override(&"font_size", 13)
	var cap_key: String = section_key
	fc.folding_changed.connect(
		func(is_folded: bool) -> void:
			_fold_states[cap_key] = is_folded
			if not is_folded and not _rebuilding_tab:
				if cap_key == "weave_seeds" and not _busy:
					_ensure_npc_candidates_loaded()
				_rebuild_active_tab.call_deferred()
	)
	var content := VBoxContainer.new()
	content.name = "Body_" + section_key
	content.clip_contents = true
	content.custom_minimum_size = Vector2.ZERO
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override(&"separation", 4)
	fc.add_child(content)
	return content


func _make_paper_box(parent: Control, box_name: String, border_col: Color = Color(0.478, 0.361, 0.220, 0.78)) -> VBoxContainer:
	var p := PanelContainer.new()
	p.name = box_name
	p.clip_contents = true
	p.custom_minimum_size = Vector2.ZERO
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override(
		&"panel", _W.sb(Illustrated.PAPER_TILE, border_col, 1, 3, 7.0, 4.0)
	)
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.clip_contents = true
	col.custom_minimum_size = Vector2.ZERO
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 2)
	p.add_child(col)
	return col


func _paper_lbl(
	parent: Control, text: String, font_sz: int = 12, col: Color = Illustrated.INK
) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2.ZERO
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", font_sz)
	l.add_theme_color_override(&"font_color", col)
	parent.add_child(l)
	return l


func _style_option_btn(opt: OptionButton) -> void:
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size = Vector2(0.0, 30.0)
	opt.focus_mode = Control.FOCUS_ALL
	opt.fit_to_longest_item = false
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_W.style_sort_option(opt, true, 12)
	opt.add_theme_stylebox_override(&"focus", _focus_ring())


func _style_spinbox(sp: SpinBox) -> void:
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size = Vector2(0.0, 30.0)
	var btn_norm: StyleBoxFlat = _W.sb(Color("#362216"), Illustrated.BRASS_DIM, 1, 2, 2.0, 1.0)
	var btn_hov: StyleBoxFlat = _W.sb_dup(btn_norm, Color("#4D311E"), Illustrated.BRASS)
	var btn_prs: StyleBoxFlat = _W.sb_dup(btn_norm, Color("#24160E"), Illustrated.BRASS)
	var btn_dis: StyleBoxFlat = _W.sb(Color("#6E5D49"), Color(Illustrated.SEPIA, 0.55), 1, 2, 2.0, 1.0)
	for sb_k in [&"up_background", &"down_background"]:
		sp.add_theme_stylebox_override(sb_k, btn_norm)
	for sb_k in [&"up_background_hovered", &"down_background_hovered"]:
		sp.add_theme_stylebox_override(sb_k, btn_hov)
	for sb_k in [&"up_background_pressed", &"down_background_pressed"]:
		sp.add_theme_stylebox_override(sb_k, btn_prs)
	for sb_k in [&"up_background_disabled", &"down_background_disabled"]:
		sp.add_theme_stylebox_override(sb_k, btn_dis)
	for col_k in [&"up_icon_modulate", &"down_icon_modulate", &"up_hover_icon_modulate", &"down_hover_icon_modulate", &"up_pressed_icon_modulate", &"down_pressed_icon_modulate"]:
		sp.add_theme_color_override(col_k, Color("#FFF4D8"))
	for col_k in [&"up_disabled_icon_modulate", &"down_disabled_icon_modulate"]:
		sp.add_theme_color_override(col_k, Color("#D7C7A8"))
	var le: LineEdit = sp.get_line_edit()
	if le != null:
		var le_sb: StyleBoxFlat = _W.sb(Color("#FBF5E4"), Color("#6E5436"), 1, 3, 6.0, 3.0)
		var le_ro: StyleBoxFlat = _W.sb(Color("#EAE0C2"), Color("#8A7456"), 1, 3, 6.0, 3.0)
		le.add_theme_stylebox_override(&"normal", le_sb)
		le.add_theme_stylebox_override(&"read_only", le_ro)
		le.add_theme_stylebox_override(&"focus", _focus_ring())
		le.add_theme_color_override(&"font_color", Illustrated.INK)
		le.add_theme_color_override(&"font_uneditable_color", Color("#5B4A38"))
		le.add_theme_color_override(&"caret_color", Illustrated.INK)
		le.add_theme_color_override(&"selection_color", Color("#C9A25A", 0.45))
		le.add_theme_font_size_override(&"font_size", 12)


func _make_checkbox(parent: Control, label_txt: String, checked: bool, on_toggle: Callable) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = label_txt
	cb.button_pressed = checked
	cb.focus_mode = Control.FOCUS_ALL
	cb.custom_minimum_size = Vector2(0.0, 26.0)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var empty_sb := StyleBoxEmpty.new()
	for st in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		cb.add_theme_stylebox_override(st, empty_sb)
	cb.add_theme_font_size_override(&"font_size", 12)
	cb.add_theme_color_override(&"font_color", Illustrated.INK)
	cb.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	cb.add_theme_color_override(&"font_focus_color", Illustrated.INK)
	cb.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
	cb.add_theme_color_override(&"font_hover_pressed_color", Illustrated.INK)
	cb.add_theme_color_override(&"font_disabled_color", Color("#63523D"))
	cb.add_theme_stylebox_override(&"focus", _focus_ring())
	cb.toggled.connect(on_toggle)
	parent.add_child(cb)
	return cb


func _render_inline_confirm(parent: Control, confirm_key: String, on_commit: Callable) -> void:
	if str(_armed_confirm.get("key", "")) != confirm_key:
		return
	var is_cin: bool = bool(_armed_confirm.get("is_cinnabar", false))
	var border_col: Color = Illustrated.CINNABAR if is_cin else Illustrated.GILT
	var box := PanelContainer.new()
	box.name = "InlineConfirm_" + confirm_key
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#EFE2BE"), border_col, 2, 3, 8.0, 7.0)
	)
	parent.add_child(box)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 5)
	box.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override(&"separation", 6)
	col.add_child(hdr)
	var w_ic := _W.tex_rect(
		hdr,
		_icon("badge_warn_brass"),
		Vector2(16, 16),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"ConfirmWarnIcon"
	)
	w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_txt: String = str(
		_armed_confirm.get("title", _t("ui.god.confirm_title", {}, "Confirm Divine Decree"))
	)
	_paper_lbl(col if hdr == null else hdr, title_txt, 12, border_col)

	for raw_ln in Array(_armed_confirm.get("lines", [])):
		_paper_lbl(col, str(raw_ln), 11, Illustrated.INK)

	var btn_row := HFlowContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_theme_constant_override(&"h_separation", 6)
	btn_row.add_theme_constant_override(&"v_separation", 4)
	col.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.name = "BtnConfirmCancel"
	cancel_btn.text = _t("ui.common.cancel", {}, "Cancel")
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(cancel_btn, "", 88.0, 30.0)
	cancel_btn.pressed.connect(
		func() -> void:
			_armed_confirm.clear()
			_update_rollback_controls()
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(cancel_btn, _t("ui.god.confirm_cancel_tip", {}, "Cancel without making changes"))
	btn_row.add_child(cancel_btn)

	var commit_btn := Button.new()
	commit_btn.name = "BtnConfirmCommit"
	commit_btn.text = str(
		_armed_confirm.get("confirm_label", _t("ui.common.confirm", {}, "Confirm"))
	)
	commit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_cin:
		_style_cinnabar_commit(commit_btn, 88.0, 30.0)
	else:
		_style_wood_action(commit_btn, "", 88.0, 30.0)
	commit_btn.pressed.connect(
		func() -> void:
			if _busy:
				return
			_armed_confirm.clear()
			_update_rollback_controls()
			on_commit.call()
			_rebuild_active_tab()
	)
	_register_mutating_button(
		commit_btn,
		_t("ui.god.confirm_commit_tip", {}, "Enact this decree immediately")
	)
	btn_row.add_child(commit_btn)
	_W.focus_now(cancel_btn)


# ==============================================================================
# Shell & Reusable Searchable Entity Picker (`PopupPanel + LineEdit + ItemList`)
# ==============================================================================

func _build_shell() -> void:
	var root_col := VBoxContainer.new()
	root_col.name = "DrawerLayout"
	root_col.clip_contents = true
	root_col.custom_minimum_size = Vector2.ZERO
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_theme_constant_override(&"separation", 6)
	add_child(root_col)

	# Pinned Header
	var header := HBoxContainer.new()
	header.name = "DrawerHeader"
	header.clip_contents = true
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override(&"separation", 5)
	root_col.add_child(header)

	var seal_ic := _W.tex_rect(
		header,
		_icon("seal_thien_dao"),
		Vector2(20, 20),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"SealIcon"
	)
	seal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_title_lbl = Label.new()
	_title_lbl.name = "DrawerTitle"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override(&"font_size", 15)
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	header.add_child(_title_lbl)

	_sandbox_ic = _W.tex_rect(
		header,
		_icon("badge_sandbox_shield", "seal_sandbox"),
		Vector2(20, 20),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"SandboxIndicator"
	)
	_sandbox_ic.modulate = Color(1.18, 1.12, 1.02, 1.0)
	_sandbox_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_btn_branch_save = Button.new()
	_btn_branch_save.name = "BtnBranchSave"
	_btn_branch_save.text = ""
	_btn_branch_save.icon = _icon("badge_war_banner")
	_btn_branch_save.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_header_util_btn(_btn_branch_save, 18, Vector2(32, 32))
	_btn_branch_save.pressed.connect(
		func() -> void:
			if _busy:
				return
			quick_branch_save_requested.emit()
	)
	header.add_child(_btn_branch_save)

	_btn_journal = Button.new()
	_btn_journal.name = "BtnJournal"
	_btn_journal.text = ""
	_btn_journal.icon = _icon("badge_biography_scroll")
	_btn_journal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_header_util_btn(_btn_journal, 18, Vector2(32, 32))
	_btn_journal.pressed.connect(func() -> void: open_journal_requested.emit())
	header.add_child(_btn_journal)

	_btn_close = Button.new()
	_btn_close.name = "BtnClose"
	_btn_close.text = "×"
	_btn_close.icon = null
	_style_header_util_btn(_btn_close, 18, Vector2(32, 32))
	_btn_close.add_theme_font_size_override(&"font_size", 18)
	_btn_close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(_btn_close)

	# Illustrated Thiên Đạo Header Banner (h = 68 px, strictly clipped inside 340 px drawer)
	var hero_frame := PanelContainer.new()
	hero_frame.name = "DrawerHeroBanner"
	hero_frame.clip_contents = true
	hero_frame.custom_minimum_size = Vector2(0.0, 68.0)
	hero_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_frame.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#1A0F0A"), Illustrated.BRASS, 2, 4, 0.0, 0.0)
	)
	root_col.add_child(hero_frame)

	var hero_overlay := Control.new()
	hero_overlay.name = "DrawerHeroOverlay"
	hero_overlay.clip_contents = true
	hero_overlay.custom_minimum_size = Vector2(0.0, 64.0)
	hero_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_frame.add_child(hero_overlay)

	var hero_art := TextureRect.new()
	hero_art.name = "DrawerHeroArt"
	hero_art.texture = _banner_tex("thien_dao_header")
	hero_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hero_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hero_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_overlay.add_child(hero_art)

	var hero_scrim := TextureRect.new()
	hero_scrim.name = "DrawerHeroScrim"
	hero_scrim.texture = _scrim_texture()
	hero_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	hero_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_overlay.add_child(hero_scrim)

	var hero_caption_pad := MarginContainer.new()
	hero_caption_pad.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hero_caption_pad.offset_top = -34.0
	hero_caption_pad.offset_bottom = 0.0
	hero_caption_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_caption_pad.add_theme_constant_override(&"margin_left", 8)
	hero_caption_pad.add_theme_constant_override(&"margin_right", 8)
	hero_caption_pad.add_theme_constant_override(&"margin_bottom", 5)
	hero_overlay.add_child(hero_caption_pad)

	var hero_cap_row := HBoxContainer.new()
	hero_cap_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_cap_row.add_theme_constant_override(&"separation", 6)
	hero_cap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_caption_pad.add_child(hero_cap_row)

	_make_medallion_socket(hero_cap_row, "medallion_divine_decree", "seal_thien_dao", 24)

	_banner_sub_lbl = Label.new()
	_banner_sub_lbl.name = "DrawerHeroSubtitle"
	_banner_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_sub_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_sub_lbl.clip_text = true
	_banner_sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_banner_sub_lbl.add_theme_font_size_override(&"font_size", 11)
	_banner_sub_lbl.add_theme_color_override(&"font_color", Color("#FFF3D0"))
	_banner_sub_lbl.add_theme_color_override(&"font_shadow_color", Color(0.04, 0.02, 0.01, 0.9))
	_banner_sub_lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	_banner_sub_lbl.add_theme_constant_override(&"shadow_offset_y", 1)
	hero_cap_row.add_child(_banner_sub_lbl)

	# Inline busy status banner (visible strictly when _busy == true)
	_busy_banner = _W.panel(
		root_col,
		_W.sb(Color("#462A16"), Illustrated.BRASS, 1, 3, 8.0, 4.0),
		"BusyHeaderBanner"
	)
	_busy_banner.visible = false
	_busy_banner.clip_contents = true
	_busy_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var busy_row := _W.hbox(_busy_banner, 6, "BusyHeaderRow", true)
	var busy_ic := _W.tex_rect(
		busy_row,
		_icon("badge_lock_brass"),
		Vector2(14, 14),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"BusyIcon"
	)
	busy_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_busy_lbl = Label.new()
	_busy_lbl.name = "BusyHeaderLabel"
	_busy_lbl.custom_minimum_size = Vector2.ZERO
	_busy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_busy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_busy_lbl.add_theme_font_size_override(&"font_size", 12)
	_busy_lbl.add_theme_color_override(&"font_color", Color("#FFF0C8"))
	busy_row.add_child(_busy_lbl)

	# Subtle brass read-only preview banner in OBSERVER_READONLY (Council P1-7)
	_readonly_banner = _W.panel(
		root_col,
		_W.sb(Color("#352214"), Illustrated.BRASS_DIM, 1, 3, 8.0, 4.0),
		"ReadOnlySandboxBanner"
	)
	_readonly_banner.visible = false
	_readonly_banner.clip_contents = true
	_readonly_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ro_row := _W.hbox(_readonly_banner, 6, "ReadOnlyBannerRow", true)
	var ro_ic := _W.tex_rect(
		ro_row,
		_icon("badge_sandbox_shield", "seal_sandbox"),
		Vector2(14, 14),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"ReadOnlyBannerIcon"
	)
	ro_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ro_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_readonly_lbl = Label.new()
	_readonly_lbl.name = "ReadOnlyBannerLabel"
	_readonly_lbl.custom_minimum_size = Vector2.ZERO
	_readonly_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_readonly_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readonly_lbl.add_theme_font_size_override(&"font_size", 11)
	_readonly_lbl.add_theme_color_override(&"font_color", Color("#F3DFB4"))
	ro_row.add_child(_readonly_lbl)

	# 5 Compact HFlow wood/brass tabs (wrap cleanly inside 340 px)
	_tabs_flow = HFlowContainer.new()
	_tabs_flow.name = "GodTabStrip"
	_tabs_flow.clip_contents = true
	_tabs_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_flow.add_theme_constant_override(&"h_separation", 4)
	_tabs_flow.add_theme_constant_override(&"v_separation", 4)
	root_col.add_child(_tabs_flow)

	_tab_buttons.clear()
	for spec_v in TAB_SPECS:
		var spec: Dictionary = spec_v as Dictionary
		var tidx: int = int(spec["idx"])
		var b := Button.new()
		b.name = "Tab_" + str(spec["id"])
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0.0, 32.0)
		b.clip_text = false
		b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		b.icon = _icon(str(spec["icon"]), str(spec.get("fb_icon", "")))
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 22)
		b.add_theme_constant_override(&"h_separation", 5)
		var cap_idx: int = tidx
		b.pressed.connect(
			func() -> void:
				_active_tab = cap_idx
				_armed_confirm.clear()
				_update_rollback_controls()
				_update_tab_styles()
				_rebuild_active_tab()
		)
		_tabs_flow.add_child(b)
		_tab_buttons.append(b)

	# Vertical ScrollContainer body (SHOW_NEVER prevents child min width from expanding drawer past 340 px)
	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "DrawerBodyScroll"
	_body_scroll.clip_contents = true
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body_scroll.follow_focus = true
	_W.style_scrollbar(_body_scroll.get_v_scroll_bar())
	root_col.add_child(_body_scroll)

	_body_col = VBoxContainer.new()
	_body_col.name = "DrawerBodyCol"
	_body_col.clip_contents = true
	_body_col.custom_minimum_size = Vector2.ZERO
	_body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_col.add_theme_constant_override(&"separation", 4)
	_body_scroll.add_child(_body_col)

	# Compact Divine Checkpoint Cooldown Warning strip + One-Click Rollback button (Backlog #10)
	# Compact single-row dials in Rules & Forge keep all collapsed forge headers (incl. `> Shatter Sect`) visible at 1080p.
	_checkpoint_warn_banner = _W.panel(
		root_col,
		_W.sb(Color("#472C14"), Color("#D99B38"), 1, 3, 7.0, 2.0),
		"CheckpointCooldownWarnBanner"
	)
	_checkpoint_warn_banner.visible = false
	_checkpoint_warn_banner.clip_contents = true
	_checkpoint_warn_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cpw_row := _W.hbox(_checkpoint_warn_banner, 5, "CheckpointWarnRow", true)
	var cpw_ic := _W.tex_rect(
		cpw_row,
		_icon("badge_warn_brass"),
		Vector2(13, 13),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"CheckpointWarnIcon"
	)
	cpw_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cpw_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_checkpoint_warn_lbl = Label.new()
	_checkpoint_warn_lbl.name = "CheckpointCooldownWarnLabel"
	_checkpoint_warn_lbl.custom_minimum_size = Vector2.ZERO
	_checkpoint_warn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_checkpoint_warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checkpoint_warn_lbl.add_theme_font_size_override(&"font_size", 11)
	_checkpoint_warn_lbl.add_theme_color_override(&"font_color", Color("#FFE5A8"))
	cpw_row.add_child(_checkpoint_warn_lbl)

	_rollback_row = _W.hbox(root_col, 4, "RollbackRow", true)

	_opt_checkpoint_slot = OptionButton.new()
	_opt_checkpoint_slot.name = "OptCheckpointSlot"
	_opt_checkpoint_slot.visible = false
	_opt_checkpoint_slot.focus_mode = Control.FOCUS_ALL
	_opt_checkpoint_slot.fit_to_longest_item = false
	_opt_checkpoint_slot.clip_text = true
	_opt_checkpoint_slot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_opt_checkpoint_slot.custom_minimum_size = Vector2(128.0, 28.0)
	_opt_checkpoint_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_checkpoint_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_opt_checkpoint_slot.add_theme_font_size_override(&"font_size", 11)
	_opt_checkpoint_slot.get_popup().max_size = Vector2i(316, 220)
	_W.style_wood_btn(_opt_checkpoint_slot, false)
	_opt_checkpoint_slot.item_selected.connect(
		func(idx: int) -> void:
			if _syncing_cp_selector or _busy:
				return
			var slot_meta: int = int(_opt_checkpoint_slot.get_item_metadata(idx))
			if slot_meta > 0:
				select_checkpoint_slot(slot_meta)
	)
	_rollback_row.add_child(_opt_checkpoint_slot)

	_btn_rollback_decree = Button.new()
	_btn_rollback_decree.name = "BtnRollbackDecree"
	_btn_rollback_decree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_rollback_decree.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_rollback_decree.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_wood_action(_btn_rollback_decree, "badge_clock_step", 0.0, 28.0, true)
	_btn_rollback_decree.add_theme_font_size_override(&"font_size", 11)
	_btn_rollback_decree.pressed.connect(
		func() -> void:
			if _busy or get_selected_checkpoint_meta().is_empty():
				return
			_arm_rollback_confirm()
	)
	_rollback_row.add_child(_btn_rollback_decree)

	_rollback_confirm_host = VBoxContainer.new()
	_rollback_confirm_host.name = "RollbackConfirmHost"
	_rollback_confirm_host.visible = false
	_rollback_confirm_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rollback_confirm_host.add_theme_constant_override(&"separation", 4)
	root_col.add_child(_rollback_confirm_host)

	# Pinned Reply Strip footer
	_reply_panel = PanelContainer.new()
	_reply_panel.name = "ReplyStrip"
	_reply_panel.clip_contents = true
	_reply_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reply_panel.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#1F130D"), Illustrated.BRASS_DIM, 1, 3, 8.0, 6.0)
	)
	root_col.add_child(_reply_panel)

	var reply_row := HBoxContainer.new()
	reply_row.name = "ReplyRow"
	reply_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reply_row.add_theme_constant_override(&"separation", 6)
	_reply_panel.add_child(reply_row)

	_reply_ic = _W.tex_rect(
		reply_row,
		_icon("seal_thien_dao"),
		Vector2(16, 16),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"ReplyIcon"
	)
	_reply_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reply_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_reply_lbl = Label.new()
	_reply_lbl.name = "ReplyText"
	_reply_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	_reply_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reply_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reply_lbl.add_theme_font_size_override(&"font_size", 11)
	_reply_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	_reply_lbl.text = _t("ui.god.reply_ready", {}, "Ready to enact a Thiên Đạo decree.")
	reply_row.add_child(_reply_lbl)

	_reply_view_btn = Button.new()
	_reply_view_btn.name = "BtnReplyView"
	_reply_view_btn.text = _t("ui.god.reply_view", {}, "View")
	_reply_view_btn.visible = false
	_style_wood_action(_reply_view_btn, "", 68.0, 28.0, false)
	_reply_view_btn.pressed.connect(
		func() -> void:
			if _reply_link_kind != "" and _reply_link_id != "":
				open_entity_requested.emit(_reply_link_kind, _reply_link_id)
	)
	reply_row.add_child(_reply_view_btn)

	_reply_cancel_target_btn = Button.new()
	_reply_cancel_target_btn.name = "BtnReplyCancelTarget"
	_reply_cancel_target_btn.text = _t("ui.common.cancel", {}, "Cancel")
	_reply_cancel_target_btn.visible = false
	_style_wood_action(_reply_cancel_target_btn, "", 68.0, 28.0, false)
	_reply_cancel_target_btn.pressed.connect(
		func() -> void:
			map_click_cancel_requested.emit()
	)
	reply_row.add_child(_reply_cancel_target_btn)

	# Off-layout AccessKit live regions
	var live_host := Control.new()
	live_host.name = "GodDrawerLiveHost"
	live_host.clip_contents = true
	live_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(live_host)
	_live_polite = _W.make_live_label(live_host, "GodDrawerLivePolite", AccessibilityServer.LIVE_POLITE)
	_live_assertive = _W.make_live_label(
		live_host, "GodDrawerLiveAssertive", AccessibilityServer.LIVE_ASSERTIVE
	)

	_update_chrome_labels()


func _build_picker_popup() -> void:
	_picker_popup = PopupPanel.new()
	_picker_popup.name = "EntityPickerPopup"
	_picker_popup.borderless = true
	_picker_popup.size = Vector2i(320, 380)
	_picker_popup.min_size = Vector2i(280, 240)
	_picker_popup.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#2A1A12"), Illustrated.BRASS, 2, 4, 8.0, 8.0, 8, Color(0.03, 0.01, 0.01, 0.65))
	)
	add_child(_picker_popup)

	var col := VBoxContainer.new()
	col.name = "PickerCol"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 6)
	_picker_popup.add_child(col)

	_picker_title_lbl = Label.new()
	_picker_title_lbl.name = "PickerTitle"
	_picker_title_lbl.add_theme_font_size_override(&"font_size", 14)
	_picker_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	col.add_child(_picker_title_lbl)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override(&"separation", 6)
	col.add_child(srow)
	var sic := _W.tex_rect(
		srow,
		_icon("badge_search_lens"),
		Vector2(16, 16),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"PickerSearchIcon"
	)
	sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_picker_search_edit = LineEdit.new()
	_picker_search_edit.name = "PickerSearchInput"
	_picker_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_search_edit.custom_minimum_size = Vector2(0.0, 30.0)
	_picker_search_edit.add_theme_stylebox_override(&"focus", _focus_ring())
	_picker_search_edit.text_changed.connect(func(_nt: String) -> void: _filter_picker_list())
	_picker_search_edit.text_submitted.connect(func(_nt: String) -> void: _commit_picker_selection())
	srow.add_child(_picker_search_edit)

	_picker_list = ItemList.new()
	_picker_list.name = "PickerItemList"
	_picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker_list.custom_minimum_size = Vector2(0.0, 220.0)
	_picker_list.focus_mode = Control.FOCUS_ALL
	_picker_list.allow_reselect = true
	_picker_list.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 4.0, 3)
	)
	_picker_list.add_theme_stylebox_override(&"focus", _focus_ring())
	_picker_list.add_theme_color_override(&"font_color", Illustrated.INK)
	_picker_list.add_theme_color_override(&"font_selected_color", Color("#FFF6DE"))
	_picker_list.add_theme_font_size_override(&"font_size", 12)
	_picker_list.item_activated.connect(func(_idx: int) -> void: _commit_picker_selection())
	col.add_child(_picker_list)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override(&"separation", 6)
	col.add_child(brow)

	_picker_btn_cancel = Button.new()
	_picker_btn_cancel.name = "PickerCancelBtn"
	_picker_btn_cancel.text = _t("ui.common.cancel", {}, "Cancel")
	_picker_btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(_picker_btn_cancel, "", 0.0, 30.0)
	_picker_btn_cancel.pressed.connect(func() -> void: _picker_popup.hide())
	brow.add_child(_picker_btn_cancel)

	_picker_btn_select = Button.new()
	_picker_btn_select.name = "PickerSelectBtn"
	_picker_btn_select.text = _t("ui.common.select", {}, "Select")
	_picker_btn_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(_picker_btn_select, "", 0.0, 30.0)
	_picker_btn_select.pressed.connect(_commit_picker_selection)
	brow.add_child(_picker_btn_select)


func _open_picker(title_txt: String, items: Array[Dictionary], on_picked: Callable) -> void:
	_picker_all_items = items
	_picker_callback = on_picked
	_picker_title_lbl.text = title_txt
	_picker_search_edit.placeholder_text = _t("ui.god.picker_search", {}, "Search...")
	_picker_search_edit.text = ""
	_picker_btn_cancel.text = _t("ui.common.cancel", {}, "Cancel")
	_picker_btn_select.text = _t("ui.common.select", {}, "Select")
	_filter_picker_list()
	if is_inside_tree():
		var anchor_rect: Rect2 = get_global_rect()
		var pop_pos := Vector2i(
			maxi(16, int(anchor_rect.position.x) - 10),
			maxi(78, int(anchor_rect.position.y) + 48)
		)
		_picker_popup.popup(Rect2i(pop_pos, Vector2i(320, 380)))
	else:
		_picker_popup.popup()
	_W.focus_now(_picker_search_edit)


func _filter_picker_list() -> void:
	_picker_list.clear()
	_picker_filtered.clear()
	var q: String = TextNorm.fold(_picker_search_edit.text).strip_edges()
	var cap: int = 400
	for item in _picker_all_items:
		var lbl_s: String = str(item.get("label", item.get("id", "")))
		var sub_s: String = str(item.get("sub", ""))
		var hay: String = TextNorm.fold("%s %s %s" % [lbl_s, sub_s, str(item.get("id", ""))])
		if q != "" and not hay.contains(q):
			continue
		var row_txt: String = ("%s (%s)" % [lbl_s, sub_s]) if sub_s != "" else lbl_s
		_picker_list.add_item(row_txt)
		_picker_filtered.append(item)
		if _picker_filtered.size() >= cap:
			break
	if _picker_filtered.size() > 0:
		_picker_list.select(0)


func _commit_picker_selection() -> void:
	var sel: PackedInt32Array = _picker_list.get_selected_items()
	if sel.is_empty():
		if _picker_filtered.is_empty():
			return
		var first_item: Dictionary = _picker_filtered[0]
		_picker_popup.hide()
		if _picker_callback.is_valid():
			_picker_callback.call(first_item)
		return
	var idx: int = int(sel[0])
	if idx < 0 or idx >= _picker_filtered.size():
		return
	var chosen: Dictionary = _picker_filtered[idx]
	_picker_popup.hide()
	if _picker_callback.is_valid():
		_picker_callback.call(chosen)


func _update_chrome_labels() -> void:
	if _title_lbl != null:
		_title_lbl.text = _t("ui.god.title", {}, "Thiên Đạo")
	if _banner_sub_lbl != null:
		_banner_sub_lbl.text = _t(
			"ui.god.banner_subtitle", {}, "Heavenly Mandate & World Weaving"
		)
	if _session != null and not _busy:
		_cached_is_sandbox = _session.is_sandbox_mode()
		var obs_sum: Dictionary = _session.observer_state_summary()
		_cached_intervention_count = int(obs_sum.get("intervention_count", 0))
	if _sandbox_ic != null:
		var is_sb: bool = _session != null and _cached_is_sandbox
		var cnt: int = _cached_intervention_count if _session != null else 0
		TooltipLayer.set_tip(
			_sandbox_ic,
			_t(
				"ui.god.sandbox_shield_tip",
				{"count": cnt},
				"Sandbox Mode Active ({count} divine decrees enacted)"
			)
			if is_sb
			else _t(
				"ui.god.sandbox_inactive_tip",
				{},
				"Sandbox consent required before enacting interventions"
			)
		)
	if _btn_branch_save != null:
		_btn_branch_save.accessibility_name = _t("ui.god.branch_save", {}, "Branch Save")
		TooltipLayer.set_tip(
			_btn_branch_save,
			_busy_text()
			if _busy
			else _t("ui.god.branch_save_tip", {}, "Save an instant named sandbox branch copy")
		)
	if _btn_journal != null:
		_btn_journal.accessibility_name = _t("ui.god.journal_btn", {}, "Thiên Đạo Journal")
		TooltipLayer.set_tip(
			_btn_journal,
			_t("ui.god.journal_btn_tip", {}, "Open isolated Thiên Đạo Sandbox Journal")
		)
	if _btn_close != null:
		var close_s: String = _t("ui.common.close", {}, "Close")
		_btn_close.accessibility_name = close_s
		TooltipLayer.set_tip(_btn_close, close_s)
	if _busy_lbl != null:
		_busy_lbl.text = _busy_text()
	if _readonly_banner != null and _readonly_lbl != null:
		var show_ro: bool = _session != null and not _cached_is_sandbox
		_readonly_banner.visible = show_ro
		_readonly_lbl.text = _t(
			"ui.god.readonly_sandbox_banner",
			{},
			"Sandbox consent required before enacting decrees"
		)
	if _reply_lbl != null and not _reply_is_custom and not _busy:
		_reply_lbl.text = _t("ui.god.reply_ready", {}, "Ready to enact a Thiên Đạo decree.")
	if _reply_view_btn != null:
		_reply_view_btn.text = _t("ui.god.reply_view", {}, "View")

	for i in mini(_tab_buttons.size(), TAB_SPECS.size()):
		var spec: Dictionary = TAB_SPECS[i] as Dictionary
		var b: Button = _tab_buttons[i]
		var tab_key: String = str(spec.get("key", ""))
		var om_id: String = str(spec.get("om_id", ""))
		var loc_ref_cur: Loc = _loc()
		if om_id != "" and (loc_ref_cur == null or not loc_ref_cur.has_key(tab_key)):
			b.text = _om(om_id, "name", {}, str(spec.get("fb", "")))
			b.accessibility_name = b.text
			TooltipLayer.set_tip(b, _om(om_id, "tip", {}, b.text))
		else:
			b.text = _t(tab_key, {}, str(spec.get("fb", "")))
			b.accessibility_name = b.text
			TooltipLayer.set_tip(b, b.text)
	_update_rollback_controls()
	_update_tab_styles()


func _update_tab_styles() -> void:
	for i in _tab_buttons.size():
		var b: Button = _tab_buttons[i]
		var active: bool = (i == _active_tab)
		_W.style_tab_active(b, active, 7.0, 4.0, false)
		b.add_theme_stylebox_override(&"focus", _focus_ring())
		b.add_theme_font_size_override(&"font_size", 11)


# ==============================================================================
# Static Data Catalogs & Read-Only GameQuery Caches (Zero Private Session Access)
# ==============================================================================

func _current_locale_code() -> String:
	var l: Loc = _loc()
	return l.active_locale() if l != null else "en"


func _ensure_static_catalogs() -> void:
	var cur_loc: String = _current_locale_code()
	if _catalog_loaded and _catalog_locale == cur_loc:
		return
	_catalog_loaded = true
	_catalog_locale = cur_loc
	if _static_catalog_loaded and _static_catalog_locale == cur_loc:
		_interventions_cfg = _static_interventions_cfg
		_catalog_story_seeds = _static_catalog_story_seeds
		_catalog_realms = _static_catalog_realms
		_catalog_realm_stage_counts = _static_catalog_realm_stage_counts
		_catalog_items = _static_catalog_items
		_catalog_techs = _static_catalog_techs
		_catalog_traits = _static_catalog_traits
		_catalog_events = _static_catalog_events.duplicate()
		if _selected_seed_id == "" and not _catalog_story_seeds.is_empty():
			_selected_seed_id = str(_catalog_story_seeds[0].get("id", ""))
		if _selected_item_id == "" and not _catalog_items.is_empty():
			_selected_item_id = str(_catalog_items[0]["id"])
			_selected_item_unique = bool(_catalog_items[0]["unique"])
		if _selected_tech_id == "" and not _catalog_techs.is_empty():
			_selected_tech_id = str(_catalog_techs[0]["id"])
		if _selected_trait_id == "" and not _catalog_traits.is_empty():
			_selected_trait_id = str(_catalog_traits[0]["id"])
		if _selected_event_id == "" and not _catalog_events.is_empty():
			_selected_event_id = str(_catalog_events[0]["id"])
		return
	_load_observer_cfg()
	_load_realms_catalog()
	_load_items_catalog()
	_load_techs_catalog()
	_load_traits_catalog()
	_load_events_catalog()
	_static_interventions_cfg = _interventions_cfg
	_static_catalog_story_seeds = _catalog_story_seeds
	_static_catalog_realms = _catalog_realms
	_static_catalog_realm_stage_counts = _catalog_realm_stage_counts
	_static_catalog_items = _catalog_items
	_static_catalog_techs = _catalog_techs
	_static_catalog_traits = _catalog_traits
	_static_catalog_events = _catalog_events.duplicate()
	_static_catalog_locale = cur_loc
	_static_catalog_loaded = true


static func _read_json_dict(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(res_path))
	return parsed as Dictionary if parsed is Dictionary else {}


func _load_observer_cfg() -> void:
	var cfg: Dictionary = _read_json_dict("res://assets/data/observer_mode.json")
	if cfg.get("interventions", null) is Dictionary:
		_interventions_cfg = (cfg["interventions"] as Dictionary).duplicate(true)
	if cfg.get("storyteller_rules", null) is Dictionary:
		_storyteller_cfg = (cfg["storyteller_rules"] as Dictionary).duplicate(true)
	_catalog_story_seeds.clear()
	var seen_seed_ids: Dictionary = {}
	var raw_seeds: Variant = cfg.get("story_seeds", null)
	if raw_seeds is Array and not (raw_seeds as Array).is_empty():
		for raw_s in raw_seeds as Array:
			if raw_s is Dictionary:
				var sd_copy: Dictionary = (raw_s as Dictionary).duplicate(true)
				var s_id: String = str(sd_copy.get("id", "")).strip_edges()
				if s_id != "" and not seen_seed_ids.has(s_id):
					seen_seed_ids[s_id] = true
					_catalog_story_seeds.append(sd_copy)
	# Ensure all 10 canonical Story Seeds (5 original + 5 Grand-Sim v2) are present without duplicates.
	for raw_def in DEFAULT_STORY_SEEDS:
		var def_d: Dictionary = (raw_def as Dictionary).duplicate(true)
		var def_id: String = str(def_d.get("id", "")).strip_edges()
		if def_id != "" and not seen_seed_ids.has(def_id):
			seen_seed_ids[def_id] = true
			_catalog_story_seeds.append(def_d)
	if _selected_seed_id == "" and not _catalog_story_seeds.is_empty():
		_selected_seed_id = str(_catalog_story_seeds[0].get("id", ""))


func _load_realms_catalog() -> void:
	_catalog_realms.clear()
	_catalog_realm_stage_counts.clear()
	var d: Dictionary = _read_json_dict("res://assets/data/cultivation_realms.json")
	for raw_r in Array(d.get("realms", [])):
		if raw_r is Dictionary:
			var rd: Dictionary = raw_r as Dictionary
			var r_idx: int = _catalog_realms.size()
			_catalog_realms.append(_localized_realm_name(r_idx))
			var st_names: Array = Array(rd.get("stage_names", []))
			_catalog_realm_stage_counts.append(maxi(1, st_names.size()) if not st_names.is_empty() else 4)
	if _catalog_realms.is_empty():
		for ri in 5:
			_catalog_realms.append(_localized_realm_name(ri))
		_catalog_realm_stage_counts = [4, 4, 4, 4, 4]


func _cf_realm_text(record_id: String, fallback: String) -> String:
	var l: Loc = _loc()
	var tpl: String = ""
	if l != null:
		var doc: Dictionary = l.load_overlay_document("character_finder")
		var recs_v: Variant = doc.get("records", null)
		if recs_v is Dictionary:
			var rec_v: Variant = (recs_v as Dictionary).get(record_id, null)
			if rec_v is Dictionary:
				tpl = str((rec_v as Dictionary).get("text", "")).strip_edges()
			elif rec_v is String:
				tpl = str(rec_v).strip_edges()
	if tpl == "":
		tpl = fallback
	if l != null and l.active_locale() == Loc.PSEUDO_LOCALE and tpl != "":
		return l.pseudo_transform(tpl)
	return tpl


func _localized_realm_name(realm_idx: int) -> String:
	const _EN_REALMS: Array[String] = [
		"Qi Refining",
		"Foundation Establishment",
		"Core Formation",
		"Nascent Soul",
		"Deity Transformation",
	]
	const _VI_REALMS: Array[String] = [
		"Luyện Khí",
		"Trúc Cơ",
		"Kết Đan",
		"Nguyên Anh",
		"Hóa Thần",
	]
	var clamped_r: int = clampi(realm_idx, 0, _EN_REALMS.size() - 1)
	var l: Loc = _loc()
	var is_vi: bool = l != null and l.active_locale().strip_edges().to_lower().begins_with("vi")
	return _cf_realm_text("realm_%d" % clamped_r, _VI_REALMS[clamped_r] if is_vi else _EN_REALMS[clamped_r])


func _localized_realm_label(raw_label: String, realm_idx: int = -1, stage_idx: int = -1) -> String:
	const _EN_STAGES: Array[String] = ["Early", "Mid", "Late", "Peak"]
	const _VI_STAGES: Array[String] = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"]
	var clean: String = raw_label.strip_edges()
	var folded: String = TextNorm.fold(clean)
	var r_i: int = realm_idx
	if r_i < 0 and folded != "":
		if folded.contains("hoa than") or folded.contains("deity"):
			r_i = 4
		elif folded.contains("nguyen anh") or folded.contains("nascent"):
			r_i = 3
		elif folded.contains("ket dan") or folded.contains("kim dan") or folded.contains("core formation") or folded.contains("golden core"):
			r_i = 2
		elif folded.contains("truc co") or folded.contains("foundation"):
			r_i = 1
		elif folded.contains("luyen khi") or folded.contains("qi refining"):
			r_i = 0
	if r_i < 0:
		return clean
	var l: Loc = _loc()
	var is_vi: bool = l != null and l.active_locale().strip_edges().to_lower().begins_with("vi")
	var r_name: String = _localized_realm_name(r_i)
	var s_i: int = stage_idx
	if s_i < 0 and folded != "":
		if folded.contains("dai vien man") or folded.contains("vien man") or folded.contains("peak"):
			s_i = 3
		elif folded.contains("hau ky") or folded.contains("late"):
			s_i = 2
		elif folded.contains("trung ky") or folded.contains("mid"):
			s_i = 1
		elif folded.contains("so ky") or folded.contains("early"):
			s_i = 0
	if s_i >= 0:
		var clamped_s: int = clampi(s_i, 0, _EN_STAGES.size() - 1)
		var s_name: String = _cf_realm_text("stage_%d" % clamped_s, _VI_STAGES[clamped_s] if is_vi else _EN_STAGES[clamped_s])
		return ("%s %s" % [r_name, s_name]) if is_vi else ("%s · %s" % [r_name, s_name])
	if r_i == 0 and folded != "":
		for pfx in ["tang ", "layer "]:
			var pos: int = folded.find(pfx)
			if pos >= 0:
				var tail: String = folded.substr(pos + pfx.length()).strip_edges()
				var digits: String = ""
				for ci in tail.length():
					var ch: String = tail.substr(ci, 1)
					if ch >= "0" and ch <= "9":
						digits += ch
					else:
						break
				if digits != "" and digits.is_valid_int():
					var layer_n: int = maxi(1, int(digits))
					return ("%s tầng %d" % [r_name, layer_n]) if is_vi else ("%s · Layer %d" % [r_name, layer_n])
	return r_name


func _localized_picker_sub(raw_sub: String, realm_idx: int = -1, stage_idx: int = -1) -> String:
	var clean: String = raw_sub.strip_edges()
	if clean == "":
		return ""
	var parts: PackedStringArray = clean.split(" · ")
	if parts.is_empty():
		return _localized_realm_label(clean, realm_idx, stage_idx)
	parts[0] = _localized_realm_label(parts[0], realm_idx, stage_idx)
	return " · ".join(parts)


func _localized_lineage_label(raw_label: String) -> String:
	var clean: String = raw_label.strip_edges()
	if clean == "":
		return ""
	var l: Loc = _loc()
	var loc_code: String = l.active_locale() if l != null else "en"
	if loc_code.strip_edges().to_lower().begins_with("vi"):
		return clean
	var low: String = clean.to_lower()
	for vi_suf in [" nhất mạch", " tông mạch", " đạo thống", " sư môn", " truyền thừa"]:
		if low.ends_with(vi_suf):
			var formatted: String = DaoLineages.format_su_mon_name(clean, loc_code)
			if formatted.to_lower().ends_with(" dao lineage"):
				formatted = formatted.substr(0, formatted.length() - " Dao Lineage".length()).strip_edges() + " Inheritance"
			return formatted
	if low.ends_with(" dao lineage"):
		return clean.substr(0, clean.length() - " Dao Lineage".length()).strip_edges() + " Inheritance"
	return clean


func _localized_lineage_sub(raw_sub: String) -> String:
	var clean: String = raw_sub.strip_edges()
	if clean == "":
		return ""
	var l: Loc = _loc()
	if l != null and l.active_locale().strip_edges().to_lower().begins_with("vi"):
		return clean
	var low: String = clean.to_lower()
	if low == "sư môn":
		return "Inheritance"
	if low == "huyết mạch":
		return "Bloodline"
	return clean


func _stage_count_for_realm(realm_idx: int) -> int:
	if realm_idx >= 0 and realm_idx < _catalog_realm_stage_counts.size():
		return maxi(1, int(_catalog_realm_stage_counts[realm_idx]))
	return 4


func _compute_next_stage(cur_r: int, cur_st: int) -> Dictionary:
	var max_r: int = maxi(0, _catalog_realms.size() - 1)
	var clamped_r: int = clampi(cur_r, 0, max_r)
	var st_cnt: int = _stage_count_for_realm(clamped_r)
	var clamped_st: int = clampi(cur_st, 0, st_cnt - 1)
	if clamped_st + 1 < st_cnt:
		return {"realm_index": clamped_r, "stage": clamped_st + 1, "at_cap": false}
	if clamped_r + 1 <= max_r:
		return {"realm_index": clamped_r + 1, "stage": 0, "at_cap": false}
	return {"realm_index": clamped_r, "stage": clamped_st, "at_cap": true}


func _tie_kind_label(tk: String) -> String:
	return _t("ui.god.tie." + tk, {}, str(TIE_FALLBACKS.get(tk, tk.replace("_", " ").capitalize())))


func _cycle_label(cid: String) -> String:
	return _t("ui.god.cycle." + cid, {}, str(CYCLE_FALLBACKS.get(cid, cid.replace("_", " ").capitalize())))


func _sect_relation_label(rel_s: String) -> String:
	return _t("ui.god.rel." + rel_s, {}, str(SECT_REL_FALLBACKS.get(rel_s, rel_s.capitalize())))


func _arc_family_label(fam: String) -> String:
	var norm: String = fam.strip_edges().to_lower()
	const _ARC_FAMILY_KEYS := {
		"blood_vendetta": "ui.arcs.family_blood_vendetta",
		"forbidden_bond": "ui.arcs.family_forbidden_bond",
		"relic_scramble": "ui.arcs.family_relic_scramble",
		"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
		"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
		"sect_schism": "ui.arcs.family_sect_schism",
		"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
		"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
	}
	var fallback: String = str(ARC_FAMILY_FALLBACKS.get(norm, norm.replace("_", " ").capitalize()))
	var key: String = str(_ARC_FAMILY_KEYS.get(norm, ""))
	if key == "":
		return fallback
	return _t(key, {}, fallback)


func _op_display_label(op_id: String) -> String:
	var clean_op: String = op_id.strip_edges()
	if clean_op == "":
		return _t("ui.god.title", {}, "Thiên Đạo")
	var l: Loc = _loc()
	var po_key: String = "ui.god.op." + clean_op
	if l != null and l.has_key(po_key):
		return l.t(po_key)
	var om_hit: String = _om("divine_" + clean_op, "name", {}, "")
	if om_hit != "" and om_hit != ("divine_" + clean_op):
		return om_hit
	return _t(po_key, {}, str(OP_FALLBACKS.get(clean_op, clean_op.replace("_", " ").capitalize())))


func _call_picker_candidates(kind: String, query: String = "", limit: int = 300) -> Array:
	if _session == null or _busy:
		return []
	return GameQuery.god_mode_picker_candidates(_session, kind, query, limit)


func _load_items_catalog() -> void:
	_catalog_items.clear()
	var seen: Dictionary = {}
	var tr_d: Dictionary = _read_json_dict("res://assets/data/items_treasures.json")
	for raw_t in Array(tr_d.get("treasures", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var iid: String = str(td.get("id", "")).strip_edges()
		if iid == "" or seen.has(iid):
			continue
		seen[iid] = true
		_catalog_items.append({
			"id": iid,
			"label": str(td.get("name", iid)),
			"sub": _t("ui.god.item_kind_treasure", {}, "Treasure"),
			"unique": false,
			"kind": "treasure",
		})
	var art_d: Dictionary = _read_json_dict("res://assets/data/items_artifacts.json")
	for raw_b in Array(art_d.get("bases", [])):
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		var bid: String = str(bd.get("id", "")).strip_edges()
		if bid == "" or seen.has(bid):
			continue
		seen[bid] = true
		_catalog_items.append({
			"id": bid,
			"label": str(bd.get("name", bid)),
			"sub": _t("ui.god.item_kind_artifact", {}, "Artifact"),
			"unique": false,
			"kind": "artifact",
		})
	var named_cfg: Dictionary = (
		art_d.get("named", {}) as Dictionary if art_d.get("named", null) is Dictionary else {}
	)
	var rarity_offset: int = int(named_cfg.get("rarity_offset", 1))
	var unique_rarity_min: int = int(named_cfg.get("unique_rarity_min", 5))
	var nm_d: Dictionary = _read_json_dict("res://assets/data/items_named.json")
	for raw_n in Array(nm_d.get("named", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", "")).strip_edges()
		if nid == "" or seen.has(nid):
			continue
		seen[nid] = true
		var is_uniq: bool = (
			bool(nd.get("unique", false))
			or (int(nd.get("grade", 0)) + rarity_offset >= unique_rarity_min)
		)
		_catalog_items.append({
			"id": nid,
			"label": str(nd.get("name", nid)),
			"sub": (
				_t("ui.god.item_kind_unique", {}, "Unique Relic")
				if is_uniq
				else _t("ui.god.item_kind_named", {}, "Named Treasure")
			),
			"unique": is_uniq,
			"kind": "named",
		})
	if _selected_item_id == "" and not _catalog_items.is_empty():
		_selected_item_id = str(_catalog_items[0]["id"])
		_selected_item_unique = bool(_catalog_items[0]["unique"])


func _load_techs_catalog() -> void:
	_catalog_techs.clear()
	var d: Dictionary = _read_json_dict("res://assets/data/items_cong_phap.json")
	var seen: Dictionary = {}
	for raw_t in Array(d.get("templates", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("id", "")).strip_edges()
		if tid == "" or seen.has(tid):
			continue
		seen[tid] = true
		var tier_n: int = int(td.get("tier", 0))
		_catalog_techs.append({
			"id": tid,
			"label": str(td.get("name", tid)),
			"sub": "Tier %d" % (tier_n + 1),
			"tier": tier_n,
		})
	if _selected_tech_id == "" and not _catalog_techs.is_empty():
		_selected_tech_id = str(_catalog_techs[0]["id"])


func _load_traits_catalog(traits_src: Dictionary = {}) -> void:
	_catalog_traits.clear()
	var d: Dictionary = (
		traits_src if not traits_src.is_empty() else _read_json_dict("res://assets/data/traits.json")
	)
	var seen: Dictionary = {}
	for bucket in ["personality", "gained", "talent", "path", "lifestyle", "health", "coping"]:
		for raw_tr in Array(d.get(bucket, [])):
			if not (raw_tr is Dictionary):
				continue
			var trd: Dictionary = raw_tr as Dictionary
			var trid: String = str(trd.get("id", "")).strip_edges()
			if trid == "" or seen.has(trid):
				continue
			seen[trid] = true
			var nm: String = str(trd.get("name", trid))
			_catalog_traits.append({
				"id": trid,
				"label": nm,
				"sub": str(bucket).capitalize(),
			})
	if _selected_trait_id == "" and not _catalog_traits.is_empty():
		_selected_trait_id = str(_catalog_traits[0]["id"])


func _load_events_catalog() -> void:
	_catalog_events.clear()
	var seen: Dictionary = {}
	var ev_d: Dictionary = _read_json_dict("res://assets/data/events_templates.json")
	for raw_e in Array(ev_d.get("templates", [])):
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var is_npc_cap: bool = bool(ed.get("npc_capable", false)) or (typeof(ed.get("npc")) == TYPE_BOOL and bool(ed.get("npc")))
		if not is_npc_cap:
			continue
		var eid: String = str(ed.get("id", "")).strip_edges()
		if eid == "" or seen.has(eid):
			continue
		seen[eid] = true
		_catalog_events.append({
			"id": eid,
			"label": str(ed.get("title", ed.get("name", eid))),
			"sub": _t("ui.god.event_kind_template", {}, "Event"),
		})
	var keep_selected: bool = false
	for ev_it in _catalog_events:
		if str(ev_it.get("id", "")) == _selected_event_id:
			keep_selected = true
			break
	if not keep_selected:
		_selected_event_id = str(_catalog_events[0]["id"]) if not _catalog_events.is_empty() else ""


func _append_cached_npc(
	seen_npc: Dictionary,
	pid: String,
	nm: String,
	realm_lbl: String,
	sect_nm: String,
	sect_id_v: String = "",
	loc_id_v: String = "",
	r_idx_v: int = -1,
	stg_v: int = -1,
	explicit_sub: String = ""
) -> void:
	var cid: String = pid.strip_edges()
	if cid == "" or seen_npc.has(cid):
		return
	seen_npc[cid] = true
	var sub_txt: String = explicit_sub.strip_edges()
	if sub_txt == "":
		var sub_parts: PackedStringArray = PackedStringArray()
		if realm_lbl != "":
			sub_parts.append(_localized_realm_label(realm_lbl, r_idx_v, stg_v))
		if sect_nm != "":
			sub_parts.append(sect_nm)
		sub_txt = " · ".join(sub_parts)
	_cached_npcs.append({
		"id": cid,
		"label": nm if nm != "" else cid,
		"sub": sub_txt,
		"sect_id": sect_id_v.strip_edges(),
		"location_id": loc_id_v.strip_edges(),
		"realm_index": r_idx_v,
		"stage": stg_v,
	})


func _ensure_npc_candidates_loaded() -> void:
	if _session == null or _busy:
		return
	var cur_rev: int = _session.get_state_revision()
	if _npc_candidates_rev == cur_rev and _cached_npcs.size() >= 10:
		return
	_npc_candidates_rev = cur_rev
	var seen_npc: Dictionary = {}
	for existing in _cached_npcs:
		var eid: String = str(existing.get("id", "")).strip_edges()
		if eid != "":
			seen_npc[eid] = true
	var npc_cands: Array = _call_picker_candidates("npc", "", 300)
	for raw_nc in npc_cands:
		if not (raw_nc is Dictionary):
			continue
		var ncd: Dictionary = raw_nc as Dictionary
		var ncid: String = str(ncd.get("id", ncd.get("pid", ""))).strip_edges()
		if ncid == "" or seen_npc.has(ncid):
			continue
		var r_i_nc: int = int(ncd.get("realm_index", -1))
		var st_i_nc: int = int(ncd.get("stage", -1))
		var sub_raw: String = str(ncd.get("sub", "")).strip_edges()
		var sub_loc: String = _localized_picker_sub(sub_raw, r_i_nc, st_i_nc) if sub_raw != "" else ""
		_append_cached_npc(
			seen_npc,
			ncid,
			str(ncd.get("label", ncd.get("name", ncid))),
			str(ncd.get("realm_label", "")),
			str(ncd.get("sect_name", ncd.get("sect", ""))),
			str(ncd.get("sect_id", "")),
			str(ncd.get("location_id", ncd.get("place_id", ""))),
			r_i_nc,
			st_i_nc,
			sub_loc
		)


func _ensure_event_candidates_loaded() -> void:
	if _session == null or _busy:
		return
	var cur_rev: int = _session.get_state_revision()
	if _event_candidates_rev == cur_rev:
		return
	_event_candidates_rev = cur_rev
	var ev_cands: Array = _call_picker_candidates("event", "", 200)
	if ev_cands.is_empty():
		return
	_catalog_events.clear()
	var seen_ev: Dictionary = {}
	for raw_ec in ev_cands:
		if not (raw_ec is Dictionary):
			continue
		var ecd: Dictionary = raw_ec as Dictionary
		var ecid: String = str(ecd.get("id", "")).strip_edges()
		if ecid == "" or seen_ev.has(ecid):
			continue
		seen_ev[ecid] = true
		_catalog_events.append({
			"id": ecid,
			"label": str(ecd.get("label", ecd.get("title", ecd.get("name", ecid)))),
			"sub": str(ecd.get("sub", _t("ui.god.event_kind_template", {}, "Event"))),
		})
	var ev_ok: bool = false
	for ev_it in _catalog_events:
		if str(ev_it.get("id", "")) == _selected_event_id:
			ev_ok = true
			break
	if not ev_ok:
		_selected_event_id = str(_catalog_events[0]["id"]) if not _catalog_events.is_empty() else ""


func _refresh_session_caches() -> void:
	if _session == null:
		_cached_npcs.clear()
		_cached_places.clear()
		_cached_regions.clear()
		_cached_sects.clear()
		_target_person_cache.clear()
		_cached_session_ref = null
		_cached_revision = -1
		_npc_candidates_rev = -1
		_event_candidates_rev = -1
		return
	if _busy:
		return

	var cur_rev: int = _session.get_state_revision()
	if _is_same_cached_session() and _cached_revision == cur_rev:
		# Ensure any newly targeted explicit NPC is hydrated without rebuilding full caches.
		var seen_existing: Dictionary = {}
		for ex in _cached_npcs:
			seen_existing[str(ex.get("id", ""))] = true
		for explicit_pid in [_target_npc_id, _fighter_a_id, _fighter_b_id, _tie_a_id, _tie_b_id, _sect_successor_id]:
			if explicit_pid != "" and not seen_existing.has(explicit_pid):
				var p_ex: Dictionary = _person_summary(explicit_pid)
				if not p_ex.is_empty():
					_append_cached_npc(
						seen_existing,
						explicit_pid,
						str(p_ex.get("name", explicit_pid)),
						str(p_ex.get("realm_label", "")),
						str(p_ex.get("sect", "")),
						str(p_ex.get("sect_id", "")),
						str(p_ex.get("place_id", "")),
						int(p_ex.get("realm_index", -1))
					)
		return

	_cached_session_ref = weakref(_session)
	_cached_revision = cur_rev
	_npc_candidates_rev = -1
	_event_candidates_rev = -1
	_target_person_cache.clear()
	_cached_npcs.clear()
	_cached_places.clear()
	_cached_regions.clear()
	_cached_sects.clear()

	# Hydrate ONLY currently targeted NPCs + current player + 2 fast defaults on open;
	# full 300-NPC and 200-Event candidate rosters load on-demand when a Picker button is clicked.
	var seen_npc: Dictionary = {}
	for explicit_pid in [_target_npc_id, _fighter_a_id, _fighter_b_id, _tie_a_id, _tie_b_id, _sect_successor_id]:
		if explicit_pid != "" and not seen_npc.has(explicit_pid):
			var p_ex: Dictionary = _person_summary(explicit_pid)
			if not p_ex.is_empty():
				_append_cached_npc(
					seen_npc,
					explicit_pid,
					str(p_ex.get("name", explicit_pid)),
					str(p_ex.get("realm_label", "")),
					str(p_ex.get("sect", "")),
					str(p_ex.get("sect_id", "")),
					str(p_ex.get("place_id", "")),
					int(p_ex.get("realm_index", -1))
				)

	var pl_dto: Dictionary = GameQuery.player(_session)
	if not pl_dto.is_empty():
		_append_cached_npc(
			seen_npc,
			str(pl_dto.get("id", "")),
			str(pl_dto.get("name", "")),
			str(pl_dto.get("realm_label", "")),
			_t("ui.god.tag_current_host", {}, "Current Host"),
			str(pl_dto.get("sect_id", "")),
			str(pl_dto.get("location_id", "")),
			int(pl_dto.get("realm_index", -1)),
			int(pl_dto.get("stage", -1))
		)

	if _cached_npcs.size() < 2:
		var quick_cands: Array = _call_picker_candidates("npc", "", 4)
		for raw_nc in quick_cands:
			if not (raw_nc is Dictionary):
				continue
			var ncd: Dictionary = raw_nc as Dictionary
			var ncid: String = str(ncd.get("id", ncd.get("pid", ""))).strip_edges()
			if ncid == "" or seen_npc.has(ncid):
				continue
			_append_cached_npc(
				seen_npc,
				ncid,
				str(ncd.get("label", ncd.get("name", ncid))),
				str(ncd.get("realm_label", "")),
				str(ncd.get("sect_name", ncd.get("sect", ""))),
				str(ncd.get("sect_id", "")),
				str(ncd.get("location_id", ncd.get("place_id", ""))),
				int(ncd.get("realm_index", -1)),
				int(ncd.get("stage", -1)),
				str(ncd.get("sub", ""))
			)

	# Places via GameQuery.known_places
	for raw_pl in GameQuery.known_places(_session):
		if not (raw_pl is Dictionary):
			continue
		var pd: Dictionary = raw_pl as Dictionary
		var plid: String = str(pd.get("id", "")).strip_edges()
		if plid == "":
			continue
		var rname: String = str(pd.get("region_name", ""))
		var dens: float = float(pd.get("density", 1.0))
		_cached_places.append({
			"id": plid,
			"label": str(pd.get("name", plid)),
			"sub": ("%s · Qi %.2f" % [rname, dens]) if rname != "" else ("Qi %.2f" % dens),
			"region_id": str(pd.get("region_id", "")).strip_edges(),
			"density": dens,
			"density_base": float(pd.get("density_base", dens)),
			"qi_mult_divine": float(pd.get("qi_mult_divine", 1.0)),
		})
	_cached_places.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a["label"]) < str(b["label"])
	)

	# Regions via GameQuery.regions
	for raw_rg in GameQuery.regions(_session):
		if raw_rg is Dictionary:
			var rgd: Dictionary = raw_rg as Dictionary
			var rgid: String = str(rgd.get("id", "")).strip_edges()
			if rgid != "":
				_cached_regions.append({
					"id": rgid,
					"label": str(rgd.get("name", rgid)),
					"sub": str(rgd.get("holder_name", "")),
				})

	# Sects via GameQuery.sect_hegemony_rankings
	var heg: Dictionary = GameQuery.sect_hegemony_rankings(_session)
	for raw_s in Array(heg.get("rows", [])):
		if not (raw_s is Dictionary):
			continue
		var sd: Dictionary = raw_s as Dictionary
		var sid: String = str(sd.get("id", sd.get("sect_id", ""))).strip_edges()
		if sid == "":
			continue
		_cached_sects.append({
			"id": sid,
			"label": str(sd.get("name", sid)),
			"sub": str(sd.get("kind", "")).capitalize(),
			"treasury": int(sd.get("treasury", 0)),
			"hq_place_id": str(sd.get("hq_place_id", sd.get("seat_place_id", sd.get("place_id", "")))).strip_edges(),
		})

	# Dao Lineages via GameQuery picker candidates + GameQuery.map_lens_data("legacy_ruins") (read-only facade)
	_cached_lineages.clear()
	var seen_lin: Dictionary = {}
	for raw_lc in _call_picker_candidates("lineage", "", 200):
		if not (raw_lc is Dictionary):
			continue
		var lcd: Dictionary = raw_lc as Dictionary
		var lid: String = str(lcd.get("id", lcd.get("lineage_id", ""))).strip_edges()
		if lid == "" or seen_lin.has(lid):
			continue
		seen_lin[lid] = true
		_cached_lineages.append({
			"id": lid,
			"label": _localized_lineage_label(str(lcd.get("label", lcd.get("name", lid)))),
			"sub": _localized_lineage_sub(str(lcd.get("sub", ""))),
		})
	var ruins_lens: Dictionary = GameQuery.map_lens_data(_session, "legacy_ruins")
	var lens_places: Variant = ruins_lens.get("places", null)
	if lens_places is Dictionary:
		for raw_plk in (lens_places as Dictionary).keys():
			var lentry_v: Variant = (lens_places as Dictionary)[raw_plk]
			if not (lentry_v is Dictionary):
				continue
			var lentry: Dictionary = lentry_v as Dictionary
			if str(lentry.get("pin_kind", "")) != "lineage_seat":
				continue
			var lid2: String = str(lentry.get("ref_id", "")).strip_edges()
			if lid2 == "" or seen_lin.has(lid2):
				continue
			seen_lin[lid2] = true
			_cached_lineages.append({
				"id": lid2,
				"label": _localized_lineage_label(str(lentry.get("label", lid2))),
				"sub": _place_name(str(raw_plk)),
			})

	# Sync Storyteller World Rules from live session whenever state_revision changes and
	# the user has no unsaved local dial edits (`_rules_dirty == false`).
	var rules_src: Dictionary = {}
	if _session != null and not _busy:
		var live_r: Dictionary = _session.storyteller_rules()
		if not live_r.is_empty():
			rules_src = live_r
	if rules_src.is_empty() and _session != null and not _busy:
		var obs_sum: Dictionary = _session.observer_state_summary()
		if obs_sum.get("storyteller_rules", null) is Dictionary:
			rules_src = obs_sum["storyteller_rules"] as Dictionary
	if rules_src.is_empty():
		var pv_rules: Dictionary = _safe_preview("set_storyteller_rules", {})
		if pv_rules.get("before", null) is Dictionary:
			rules_src = pv_rules["before"] as Dictionary
		elif pv_rules.get("current", null) is Dictionary:
			rules_src = pv_rules["current"] as Dictionary
		elif pv_rules.get("rules", null) is Dictionary:
			rules_src = pv_rules["rules"] as Dictionary
	var rules_rev: int = _expected_rev()
	if not rules_src.is_empty() and not _rules_dirty and (_rules_synced_rev != rules_rev or _rules_synced_rev < 0):
		_rules_synced_rev = rules_rev
		var p_in: String = str(rules_src.get("preset", _rules_preset)).strip_edges().to_lower()
		if p_in != "":
			_rules_preset = p_in
		for spec_v in STORYTELLER_DIAL_SPECS:
			var dk: String = str((spec_v as Dictionary)["key"])
			if rules_src.has(dk):
				_rules_dials[dk] = _clamp_dial(dk, float(rules_src.get(dk, 1.0)))
		if rules_src.has("bypass_caps"):
			_rules_bypass_caps = bool(rules_src.get("bypass_caps", false))


func _sync_default_targets() -> void:
	if _target_npc_id == "" and not _cached_npcs.is_empty():
		_target_npc_id = str(_cached_npcs[0]["id"])
	if _fighter_a_id == "":
		_fighter_a_id = _target_npc_id
	if _fighter_b_id == "" or _fighter_b_id == _fighter_a_id:
		for npc in _cached_npcs:
			if str(npc["id"]) != _fighter_a_id:
				_fighter_b_id = str(npc["id"])
				break
	if _tie_a_id == "":
		_tie_a_id = _target_npc_id
	if _tie_b_id == "" or _tie_b_id == _tie_a_id:
		for npc in _cached_npcs:
			if str(npc["id"]) != _tie_a_id:
				_tie_b_id = str(npc["id"])
				break
	if _target_place_id == "" and not _cached_places.is_empty():
		_target_place_id = str(_cached_places[0]["id"])
	if _relocate_place_id == "" and not _cached_places.is_empty():
		_relocate_place_id = _target_place_id
	if _sect_a_id == "" and not _cached_sects.is_empty():
		_sect_a_id = str(_cached_sects[0]["id"])
	if (_sect_b_id == "" or _sect_b_id == _sect_a_id) and _cached_sects.size() >= 2:
		for srec in _cached_sects:
			if str(srec["id"]) != _sect_a_id:
				_sect_b_id = str(srec["id"])
				break
	if _forge_cult_place_id == "":
		_forge_cult_place_id = _target_place_id
	if _forge_relic_place_id == "":
		_forge_relic_place_id = _target_place_id
	if _forge_sect_place_id == "":
		_forge_sect_place_id = _target_place_id
	if _forge_sect_founder_id == "":
		_forge_sect_founder_id = _target_npc_id
	if _forge_bless_person_id == "":
		_forge_bless_person_id = _target_npc_id
	if _forge_bless_lineage_id == "" and not _cached_lineages.is_empty():
		_forge_bless_lineage_id = str(_cached_lineages[0]["id"])
	if _forge_shatter_sect_id == "":
		_forge_shatter_sect_id = _sect_a_id


func _label_for_id(items: Array[Dictionary], target_id: String, empty_fb: String) -> String:
	if target_id == "":
		return empty_fb
	for it in items:
		if str(it.get("id", "")) == target_id:
			var l: String = str(it.get("label", target_id))
			var s: String = str(it.get("sub", ""))
			return ("%s · %s" % [l, s]) if s != "" else l
	return target_id


func _npc_name(pid: String) -> String:
	if pid == "":
		return _t("ui.god.none_selected", {}, "None")
	for it in _cached_npcs:
		if str(it.get("id", "")) == pid:
			return str(it.get("label", pid))
	if _target_person_cache.has(pid):
		var cached_pd: Dictionary = _target_person_cache[pid] as Dictionary
		if not cached_pd.is_empty():
			return str(cached_pd.get("name", pid))
	if _session != null and not _busy:
		var pd: Dictionary = GameQuery.person(_session, pid)
		if not pd.is_empty():
			return str(pd.get("name", pid))
	return pid


func _place_name(plid: String) -> String:
	if plid == "":
		return _t("ui.god.none_selected", {}, "None")
	for it in _cached_places:
		if str(it.get("id", "")) == plid:
			return str(it.get("label", plid))
	if _session != null and not _busy:
		var pd: Dictionary = GameQuery.place(_session, plid)
		if not pd.is_empty():
			return str(pd.get("name", plid))
	return plid


func _sect_name(sid: String) -> String:
	if sid == "":
		return _t("ui.god.none_selected", {}, "None")
	for it in _cached_sects:
		if str(it.get("id", "")) == sid:
			return str(it.get("label", sid))
	if _session != null and not _busy:
		var sd: Dictionary = GameQuery.sect(_session, sid, 0)
		var s_inner: Dictionary = sd.get("sect", {}) as Dictionary if sd.get("sect", null) is Dictionary else sd
		var sname: String = str(s_inner.get("name", "")).strip_edges()
		if sname != "":
			return sname
	return sid


func _safe_preview(op: String, params: Dictionary) -> Dictionary:
	if _session == null or _busy:
		return {"ok": false, "reason": "unavailable"}
	return GameQuery.god_mode_preview(_session, op, params)


func _format_reason_copy(reason: String, ctx: Dictionary = {}) -> String:
	match reason:
		"target_dead", "dead_target":
			return _t("ui.god.reason.target_dead", {}, "Unavailable: cultivator has already fallen.")
		"target_is_beast", "beast_target":
			return _t("ui.god.reason.target_beast", {}, "Unavailable: Spirit Beasts cannot be targeted here.")
		"target_compacted_stub":
			return _t("ui.god.reason.compacted", {}, "Unavailable: this life record has already been archived.")
		"already_embodied":
			return _t(
				"ui.god.reason.already_embodied",
				{},
				"Currently embodied: detach to Observer View first before possessing another vessel."
			)
		"cannot_target_embodied_player":
			return _t(
				"ui.god.reason.cannot_target_player",
				{},
				"Unavailable: detach to Observer View before targeting your own vessel."
			)
		"identical_fighters", "invalid_pair":
			return _t("ui.god.reason.identical", {}, "Choose two different living cultivators.")
		"no_tribulation_step":
			return _t(
				"ui.god.reason.no_tribulation",
				{},
				"This cultivator is not at a major tribulation threshold."
			)
		"missing_person_id", "unknown_person", "missing_target_id":
			return _t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
		"realm_downgrade_not_allowed":
			return _t("ui.god.reason.realm_downgrade", {}, "Target is already at or above this realm.")
		"inventory_cap_exceeded":
			return _t("ui.god.reason.inventory_cap", {}, "Target inventory cap reached. Enable cap override to proceed.")
		"unknown_template", "missing_template":
			return _t("ui.god.reason.unknown_item", {}, "Select a valid item template.")
		"player_only_template":
			return _t("ui.god.reason.player_only_event", {}, "This event template is player-only and cannot fire on an NPC.")
		"unknown_arc_family", "missing_arc_family":
			return _t("ui.god.reason.unknown_arc_family", {}, "Unknown emergent arc family.")
		"arc_cap_reached":
			return _t("ui.god.reason.arc_cap_reached", {"count": 80}, "Maximum active continent dramas ({count}) reached.")
		"actor_already_claimed":
			return _t("ui.god.reason.actor_already_claimed", {}, "Cultivator is already headlining another active drama.")
		"no_partner_available":
			return _t("ui.god.reason.no_partner_available", {}, "No eligible secondary cultivator is currently available.")
		"pair_on_cooldown":
			return _t("ui.god.reason.pair_on_cooldown", {}, "This pair recently concluded a drama together.")
		"actor_dead_or_invalid":
			return _t("ui.god.reason.actor_dead_or_invalid", {}, "Selected cultivator is deceased or unavailable.")
		"player_courting_blocked":
			return _t("ui.god.reason.player_courting_blocked", {}, "Romance drama blocked while the player is actively courting this cultivator.")
		"vow_blocked", "sect_celibate":
			return _t("ui.god.reason.vow_blocked", {}, "Blocked by celibacy/vow rules (enable Override Vow/Rank Guard).")
		"underage":
			return _t("ui.god.reason.underage", {}, "Both cultivators must be at least 18 for a Dao Companion bond.")
		"married":
			return _t("ui.god.reason.married", {}, "One of the cultivators already has a living Dao Companion.")
		"kin":
			return _t("ui.god.reason.kin", {}, "Kin cannot become Dao Companions.")
		"su_do":
			return _t("ui.god.reason.su_do", {}, "Master and disciple cannot become Dao Companions.")
		"has_living_master":
			return _t("ui.god.reason.has_master", {}, "Disciple already has a living master.")
		"impassable_place":
			return _t("ui.god.reason.impassable_place", {}, "Cannot relocate to an impassable sea tile.")
		"not_a_vassal":
			return _t("ui.god.reason.not_vassal", {}, "Selected sect is not a vassal.")
		"already_rebelling":
			return _t("ui.god.reason.already_rebelling", {}, "Vassal is already rebelling against its suzerain.")
		"already_leader":
			return _t("ui.god.reason.already_leader", {}, "Selected cultivator is already the Sect Master.")
		"not_sect_member":
			return _t("ui.god.reason.not_sect_member", {}, "Successor must be a living member of this sect.")
		"sect_fallen":
			return _t("ui.god.reason.sect_fallen", {}, "Selected sect has already fallen.")
		"stale_target":
			return _om("err_stale_target", "text", {}, "The world shifted after this target was selected. Pick again to confirm.")
		"last_active_market":
			return _om("err_last_active_market", "text", {}, "Blocked: shattering this sect would leave zero active markets across the continent.")
		"god_created_cap_exceeded", "god_spawn_cap", "god_spawn_cap_reached":
			var cap_c: int = int(ctx.get("max_god_created_cultivators", ctx.get("cap", FORGE_CULTIVATOR_CAP)))
			return _om("err_god_created_cap_exceeded", "text", {"cap": cap_c}, "Maximum forged cultivators ({cap}) reached.")
		"relic_lure_cap_exceeded", "relic_lure_cap", "relic_lure_cap_reached":
			var cap_r: int = int(ctx.get("max_unowned_map_relics", ctx.get("cap", FORGE_RELIC_LURE_CAP)))
			return _om("err_relic_lure_cap_exceeded", "text", {"cap": cap_r}, "Maximum unowned map relics ({cap}) reached.")
		"place_occupied_by_sect":
			var pl_id_occ: String = str(ctx.get("place_id", "")).strip_edges()
			var sec_id_occ: String = str(ctx.get("existing_sect_id", ctx.get("sect_id", ""))).strip_edges()
			var pl_lbl_occ: String = _place_name(pl_id_occ) if pl_id_occ != "" else _om("err_generic_place", "name", {}, "This site")
			var sec_lbl_occ: String = _sect_name(sec_id_occ) if sec_id_occ != "" else _om("err_generic_sect", "name", {}, "a living sect")
			if pl_lbl_occ == pl_id_occ and pl_id_occ != "":
				pl_lbl_occ = _om("err_generic_place", "name", {}, "This site")
			if sec_lbl_occ == sec_id_occ and sec_id_occ != "":
				sec_lbl_occ = _om("err_generic_sect", "name", {}, "a living sect")
			return _om(
				"err_place_occupied_by_sect",
				"text",
				{"place": pl_lbl_occ, "sect": sec_lbl_occ},
				"{place} already hosts the living sect {sect}."
			)
		"founder_already_sect_leader":
			var f_id_occ: String = str(ctx.get("founder_id", ctx.get("target_id", ""))).strip_edges()
			var f_sec_occ: String = str(ctx.get("sect_id", "")).strip_edges()
			var f_lbl_occ: String = _npc_name(f_id_occ) if f_id_occ != "" else _om("err_generic_person", "name", {}, "This cultivator")
			var fs_lbl_occ: String = _sect_name(f_sec_occ) if f_sec_occ != "" else _om("err_generic_sect", "name", {}, "a living sect")
			if f_lbl_occ == f_id_occ and f_id_occ != "":
				f_lbl_occ = _om("err_generic_person", "name", {}, "This cultivator")
			if fs_lbl_occ == f_sec_occ and f_sec_occ != "":
				fs_lbl_occ = _om("err_generic_sect", "name", {}, "a living sect")
			return _om(
				"err_founder_already_sect_leader",
				"text",
				{"person": f_lbl_occ, "sect": fs_lbl_occ},
				"{person} already leads the living sect {sect}."
			)
		"player_cannot_found_sect":
			return _om("err_player_cannot_found_sect", "text", {}, "Detach from your embodied host before founding a sect via God Mode.")
		"place_ruined":
			var r_pl_id: String = str(ctx.get("place_id", "")).strip_edges()
			var r_pl_lbl: String = _place_name(r_pl_id) if r_pl_id != "" else _om("err_generic_place", "name", {}, "This site")
			if r_pl_lbl == r_pl_id and r_pl_id != "":
				r_pl_lbl = _om("err_generic_place", "name", {}, "This site")
			return _om("err_place_ruined", "text", {"place": r_pl_lbl}, "{place} is a permanent ruin and cannot host a new sect.")
		"dao_lineage_cap_exceeded":
			var cap_l: int = int(ctx.get("max_lineages", ctx.get("cap", 128)))
			return _om("err_dao_lineage_cap_exceeded", "text", {"cap": cap_l}, "Maximum Dao lineages ({cap}) reached.")
		"dao_lineage_create_failed":
			return _om("err_dao_lineage_create_failed", "text", {}, "Could not register a Dao lineage for this cultivator.")
		"invalid_alignment":
			return _om("err_invalid_alignment", "text", {}, "Sect alignment must be Orthodox, Neutral, or Unorthodox.")
		"no_matching_relic_element":
			return _om("err_no_matching_relic_element", "text", {}, "No available relic template matches the chosen element.")
		"invalid_preset":
			return _om("err_invalid_preset", "text", {}, "Unknown Storyteller rule preset.")
		"invalid_dial_value":
			return _om("err_invalid_dial_value", "text", {}, "Storyteller rule dial value must be a valid number.")
		"great_sect_cap_exceeded":
			return _om("err_great_sect_cap_exceeded", "text", {}, "Active Great Sect limit (9) reached across the continent.")
		"invalid_sect_kind":
			return _om("err_invalid_sect_kind", "text", {}, "Sect tier must be Minor or Great.")
		"invalid_funding_mode":
			return _om("err_invalid_funding_mode", "text", {}, "Treasury funding mode must be divine mint or founder transfer.")
		"invalid_conqueror":
			return _om("err_invalid_conqueror", "text", {}, "Conqueror sect must be a different living sect.")
		"unknown_lord":
			return _om("err_unknown_lord", "text", {}, "Selected suzerain sect is missing or has fallen.")
		"unknown_lineage", "lineage_not_found":
			return _om("err_lineage_not_found", "text", {}, "Select an existing Dao lineage or a living cultivator first.")
		"invalid_lineage_kind":
			return _om("err_invalid_lineage_kind", "text", {}, "Lineage kind must be Bloodline or Sect Transmission.")
		"invalid_renown_bonus":
			return _om("err_invalid_renown_bonus", "text", {}, "Lineage renown bonus must be a non-negative number.")
		"missing_place_id":
			return _om("err_missing_place_id", "text", {}, "Select a target place first.")
		"unknown_place":
			return _om("err_unknown_place", "text", {}, "Selected place could not be found.")
		"missing_sect_id":
			return _om("err_missing_sect_id", "text", {}, "Select a living sect first.")
		"unknown_sect":
			return _om("err_unknown_sect", "text", {}, "Selected sect could not be found.")
		"shatter_rejected":
			return _om("err_shatter_rejected", "text", {}, "This sect cannot be shattered in the current world state.")
		"unknown_story_seed":
			return _om("err_unknown_story_seed", "text", {}, "Unknown Story Seed preset.")
		"missing_name":
			return _om("err_missing_name", "text", {}, "Enter a name before enacting this decree.")
		"unavailable", "missing_context", "no_session":
			return _t("ui.god.reason.preview_unavailable", {}, "Preview unavailable right now.")
		_:
			var om_any: String = _om("err_" + reason, "text", {}, "")
			if om_any != "" and om_any != ("err_" + reason):
				return om_any
			return reason.replace("_", " ").capitalize()


func _format_preview_error(prev: Dictionary) -> String:
	var eff: Dictionary = prev
	if prev.get("failed_preview", null) is Dictionary and not (prev["failed_preview"] as Dictionary).is_empty():
		eff = (prev["failed_preview"] as Dictionary).duplicate(true)
		if not eff.has("reason") and prev.has("reason"):
			eff["reason"] = prev["reason"]
	var reason: String = str(eff.get("reason", eff.get("error", prev.get("reason", "")))).strip_edges()
	if reason == "arc_cap_reached":
		var cap_n: int = int(eff.get("count", eff.get("cap", 80)))
		return _t(
			"ui.god.reason.arc_cap_reached",
			{"count": cap_n},
			"Maximum active continent dramas ({count}) reached."
		)
	if reason != "":
		var mapped: String = _format_reason_copy(reason, eff)
		var raw_msg: String = str(eff.get("message", "")).strip_edges()
		if mapped == reason.replace("_", " ").capitalize() and raw_msg != "":
			return raw_msg
		return mapped
	var fallback_msg: String = str(eff.get("message", prev.get("message", ""))).strip_edges()
	return fallback_msg if fallback_msg != "" else _t("ui.god.reason.preview_unavailable", {}, "Preview unavailable.")


func _npc_location_id(pid: String) -> String:
	if pid == "":
		return ""
	for it in _cached_npcs:
		if str(it.get("id", "")) == pid:
			var loc_s: String = str(it.get("location_id", "")).strip_edges()
			if loc_s != "":
				return loc_s
	if _session != null and not _busy:
		var cmp: Dictionary = GameQuery.possession_compare(_session, pid)
		var td: Variant = cmp.get("target", null)
		if td is Dictionary:
			var loc_p: String = str((td as Dictionary).get("location_id", "")).strip_edges()
			if loc_p != "":
				return loc_p
	return ""


func _npc_realm_stage(pid: String) -> Vector2i:
	if pid == "":
		return Vector2i(0, 0)
	if _session != null and not _busy:
		var cmp: Dictionary = GameQuery.possession_compare(_session, pid)
		var td: Variant = cmp.get("target", null)
		if td is Dictionary and not (td as Dictionary).is_empty():
			return Vector2i(int((td as Dictionary).get("realm_index", 0)), int((td as Dictionary).get("stage", 0)))
	for it in _cached_npcs:
		if str(it.get("id", "")) == pid and int(it.get("realm_index", -1)) >= 0:
			return Vector2i(int(it.get("realm_index", 0)), maxi(0, int(it.get("stage", 0))))
	return Vector2i(0, 0)


func _place_region_id(place_id: String) -> String:
	if place_id == "":
		return ""
	for pl in _cached_places:
		if str(pl.get("id", "")) == place_id:
			return str(pl.get("region_id", "")).strip_edges()
	return ""


func _sect_member_candidates(sect_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{
			"id": "",
			"label": _t("ui.god.successor_auto", {}, "Auto (Heir / Senior Elder)"),
			"sub": "",
		}
	]
	if sect_id == "":
		return out
	var seen: Dictionary = {}
	var leader_id: String = ""
	if _session != null and not _busy:
		var s_view: Dictionary = GameQuery.sect(_session, sect_id, 64)
		var sv_sect: Variant = s_view.get("sect", null)
		if sv_sect is Dictionary:
			var head_v: Variant = (sv_sect as Dictionary).get("head", null)
			if head_v is Dictionary:
				leader_id = str((head_v as Dictionary).get("id", "")).strip_edges()
			for raw_n in Array((sv_sect as Dictionary).get("notables", [])):
				if not (raw_n is Dictionary):
					continue
				var nd: Dictionary = raw_n as Dictionary
				var nid: String = str(nd.get("id", "")).strip_edges()
				if nid == "" or nid == leader_id or seen.has(nid):
					continue
				seen[nid] = true
				var rnk: String = str(nd.get("rank_name", nd.get("rank", "")))
				var rlm: String = _localized_realm_label(
					str(nd.get("realm_label", nd.get("realm", ""))),
					int(nd.get("realm_index", -1)),
					int(nd.get("stage", -1))
				)
				var sub_p: PackedStringArray = PackedStringArray()
				if rlm != "":
					sub_p.append(rlm)
				if rnk != "":
					sub_p.append(rnk)
				out.append({
					"id": nid,
					"label": str(nd.get("name", nid)),
					"sub": " · ".join(sub_p),
				})
	for npc in _cached_npcs:
		var cid: String = str(npc.get("id", "")).strip_edges()
		if cid == "" or cid == leader_id or seen.has(cid):
			continue
		if str(npc.get("sect_id", "")).strip_edges() == sect_id:
			seen[cid] = true
			out.append({
				"id": cid,
				"label": str(npc.get("label", cid)),
				"sub": str(npc.get("sub", "")),
			})
	return out


# ==============================================================================
# Tab Dispatch & Active Tab Builders
# ==============================================================================

func _rebuild_active_tab() -> void:
	_rebuilding_tab = true
	_mutating_buttons.clear()
	_W.clear(_body_col)
	match _active_tab:
		TAB_SCULPT:
			_build_tab_sculpt()
		TAB_WEAVE:
			_build_tab_weave()
		TAB_WORLD:
			_build_tab_world()
		TAB_INCARNATE:
			_build_tab_incarnate()
		TAB_RIPPLES:
			_build_tab_ripples()
		TAB_RULES_FORGE:
			_build_tab_rules_forge()
	_rebuilding_tab = false
	_apply_busy_state()


func _add_picker_selector(
	parent: Control,
	title_txt: String,
	current_txt: String,
	items: Array[Dictionary],
	on_picked: Callable,
	ctl_name: String = "PickerBtn",
	lazy_loader: Callable = Callable()
) -> Button:
	var btn := Button.new()
	btn.name = ctl_name
	btn.text = current_txt
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_wood_action(btn, "badge_search_lens", 0.0, 32.0, false)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cap_items: Array[Dictionary] = items
	var cap_loader: Callable = lazy_loader
	btn.pressed.connect(
		func() -> void:
			var resolved_items: Array[Dictionary] = cap_items
			if cap_loader.is_valid():
				var ret: Variant = cap_loader.call()
				if ret is Array:
					resolved_items = []
					for raw_it in ret as Array:
						if raw_it is Dictionary:
							resolved_items.append(raw_it as Dictionary)
			_open_picker(title_txt, resolved_items, on_picked)
	)
	TooltipLayer.set_tip(btn, "%s: %s" % [title_txt, current_txt])
	parent.add_child(btn)
	return btn


func _add_target_portrait_card(
	parent: Control, pid: String, card_name: String, poss_target: Dictionary = {}
) -> void:
	var p_dto: Dictionary = _person_summary(pid) if pid != "" else {}
	var r_idx: int = int(
		p_dto.get("realm_index", poss_target.get("realm_index", 0))
	)
	var nm_txt: String = str(
		p_dto.get("name", poss_target.get("name", _npc_name(pid)))
	).strip_edges()
	if nm_txt == "":
		nm_txt = _t("ui.god.none_selected", {}, "None")
	var rlm_raw: String = str(
		p_dto.get("realm_label", poss_target.get("realm_label", poss_target.get("realm_name", "")))
	).strip_edges()
	var rlm_r_v: Variant = p_dto.get("realm_index", poss_target.get("realm_index", -1))
	var rlm_s_v: Variant = p_dto.get("stage", poss_target.get("stage", -1))
	var rlm_txt: String = (
		_localized_realm_label(
			rlm_raw,
			int(rlm_r_v) if rlm_r_v != null else -1,
			int(rlm_s_v) if rlm_s_v != null else -1
		)
		if rlm_raw != ""
		else ""
	)
	var sect_txt: String = str(
		p_dto.get("sect", poss_target.get("sect_name", ""))
	).strip_edges()
	var age_n: int = int(round(float(p_dto.get("age", poss_target.get("age", 0.0)))))
	var life_n: int = int(round(float(p_dto.get("lifespan", poss_target.get("lifespan", 0.0)))))
	var power_n: int = int(round(float(p_dto.get("power", poss_target.get("power", 0.0)))))

	var card := PanelContainer.new()
	card.name = card_name
	card.clip_contents = true
	card.custom_minimum_size = Vector2.ZERO
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#24150E"), Illustrated.BRASS_DIM, 1, 4, 6.0, 5.0)
	)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.clip_contents = true
	row.custom_minimum_size = Vector2.ZERO
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 8)
	card.add_child(row)

	var med: Control = Illustrated.medallion(_resolve_portrait_texture(p_dto), 56, false, _loc(), r_idx)
	med.name = card_name + "_Portrait"
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(med)

	var info := VBoxContainer.new()
	info.clip_contents = true
	info.custom_minimum_size = Vector2.ZERO
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override(&"separation", 2)
	row.add_child(info)

	var name_l := Label.new()
	name_l.text = nm_txt
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.custom_minimum_size = Vector2.ZERO
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.add_theme_font_size_override(&"font_size", 13)
	name_l.add_theme_color_override(&"font_color", Color("#FFF4D8"))
	info.add_child(name_l)

	var sub_parts: PackedStringArray = PackedStringArray()
	if rlm_txt != "":
		sub_parts.append(rlm_txt)
	if sect_txt != "":
		sub_parts.append(sect_txt)
	if not sub_parts.is_empty():
		var sub_l := Label.new()
		sub_l.text = " · ".join(sub_parts)
		sub_l.clip_text = true
		sub_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub_l.custom_minimum_size = Vector2.ZERO
		sub_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_l.add_theme_font_size_override(&"font_size", 11)
		sub_l.add_theme_color_override(&"font_color", Illustrated.BRASS)
		info.add_child(sub_l)

	var chip_parts: PackedStringArray = PackedStringArray()
	if life_n > 0:
		chip_parts.append("%d/%d" % [age_n, life_n])
	elif age_n > 0:
		chip_parts.append("%d" % age_n)
	if power_n > 0:
		chip_parts.append(_W.fmt_int(power_n, _loc()))
	if not chip_parts.is_empty():
		var chip_l := Label.new()
		chip_l.text = " · ".join(chip_parts)
		chip_l.clip_text = true
		chip_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		chip_l.custom_minimum_size = Vector2.ZERO
		chip_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip_l.add_theme_font_size_override(&"font_size", 10)
		chip_l.add_theme_color_override(&"font_color", Color("#D8C5A0"))
		info.add_child(chip_l)


# ------------------------------------------------------------------------------
# TAB 0: SCULPT
# ------------------------------------------------------------------------------

func _build_tab_sculpt() -> void:
	# Target NPC selector bar
	var tgt_panel := PanelContainer.new()
	tgt_panel.name = "SculptTargetBar"
	tgt_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tgt_panel.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#362216"), Illustrated.BRASS_DIM, 1, 3, 7.0, 6.0)
	)
	_body_col.add_child(tgt_panel)

	var tgt_col := VBoxContainer.new()
	tgt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tgt_col.add_theme_constant_override(&"separation", 5)
	tgt_panel.add_child(tgt_col)

	var tgt_hdr := Label.new()
	tgt_hdr.text = _t("ui.god.target_cultivator", {}, "Target Cultivator")
	tgt_hdr.add_theme_font_size_override(&"font_size", 11)
	tgt_hdr.add_theme_color_override(&"font_color", Illustrated.BRASS)
	tgt_col.add_child(tgt_hdr)

	var has_npc: bool = _target_npc_id != ""
	var need_char_dto: bool = (
		not bool(_fold_states.get("sculpt_cult", true))
		or not bool(_fold_states.get("sculpt_body", true))
	)
	var char_dto: Dictionary = (
		GameQuery.character(_session, _target_npc_id)
		if (_session != null and not _busy and has_npc and need_char_dto)
		else {}
	)
	var poss_dto: Dictionary = (
		GameQuery.possession_compare(_session, _target_npc_id)
		if (_session != null and not _busy and has_npc)
		else {}
	)
	var tgt_summary: Dictionary = (
		poss_dto.get("target", {}) as Dictionary
		if poss_dto.get("target", null) is Dictionary
		else {}
	)

	_add_target_portrait_card(tgt_col, _target_npc_id, "SculptTargetPortraitCard", tgt_summary)

	var cur_npc_txt: String = _label_for_id(
		_cached_npcs, _target_npc_id, _t("ui.god.pick_npc", {}, "Select Cultivator...")
	)
	_add_picker_selector(
		tgt_col,
		_t("ui.god.pick_npc_title", {}, "Choose Cultivator"),
		cur_npc_txt,
		_cached_npcs,
		func(item: Dictionary) -> void:
			_target_npc_id = str(item.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickTargetNpc",
		_ensure_npc_candidates_loaded
	)

	var act_row := HBoxContainer.new()
	act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_theme_constant_override(&"separation", 5)
	tgt_col.add_child(act_row)

	var btn_sheet := Button.new()
	btn_sheet.name = "BtnPickOpenSheet"
	btn_sheet.text = _t("ui.god.open_sheet", {}, "Open Sheet")
	btn_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_sheet, "badge_biography_scroll", 0.0, 28.0)
	btn_sheet.pressed.connect(func() -> void: pick_open_sheet_requested.emit())
	TooltipLayer.set_tip(btn_sheet, _t("ui.god.open_sheet_tip", {}, "Target the cultivator shown on the open character sheet"))
	act_row.add_child(btn_sheet)

	var btn_map := Button.new()
	btn_map.name = "BtnPickNpcMap"
	btn_map.text = _t("ui.god.pick_map", {}, "Map")
	btn_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_map, "badge_observer_eye", 0.0, 28.0)
	btn_map.pressed.connect(func() -> void: pick_on_map_requested.emit("npc"))
	TooltipLayer.set_tip(btn_map, _t("ui.god.pick_npc_map_tip", {}, "Select a cultivator from the map"))
	act_row.add_child(btn_map)

	# --- Foldable 1 (folded = false): Spirit Stones ---
	var fc_stones := FoldableContainer.new()
	_body_col.add_child(fc_stones)
	var col_stones := _style_foldable(
		fc_stones, "sculpt_stones", _t("ui.god.sec_stones", {}, "Spirit Stones")
	)

	if not fc_stones.folded:
		var cur_lt: int = int(tgt_summary.get("linh_thach_floor", 0))
		var max_stones: int = int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))
		_paper_lbl(
			col_stones,
			_t(
				"ui.god.current_purse",
				{"lt": _W.fmt_int(cur_lt, _loc()), "max": _W.fmt_int(max_stones, _loc())},
				"Current Purse: {lt} Spirit Stones (Limit: 1–{max})"
			),
			12,
			Illustrated.INK
		)

		var sp_stones := SpinBox.new()
		sp_stones.name = "SpinStonesAmount"
		sp_stones.min_value = 1
		sp_stones.max_value = max_stones
		sp_stones.step = 1
		sp_stones.rounded = true
		sp_stones.value = clampi(_stones_amount, 1, max_stones)
		_style_spinbox(sp_stones)
		col_stones.add_child(sp_stones)

		var preset_flow := HFlowContainer.new()
		preset_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preset_flow.add_theme_constant_override(&"h_separation", 4)
		preset_flow.add_theme_constant_override(&"v_separation", 4)
		col_stones.add_child(preset_flow)

		var stones_prev_lbl := _paper_lbl(col_stones, "", 11, Illustrated.GILT)
		var update_stones_preview := func() -> void:
			var amt: int = clampi(_stones_amount, 1, max_stones)
			var gp: Dictionary = _safe_preview("grant_stones", {"target_id": _target_npc_id, "amount": amt})
			var dp: Dictionary = _safe_preview("drain_stones", {"target_id": _target_npc_id, "amount": amt})
			if not bool(gp.get("ok", false)) or not bool(dp.get("ok", false)):
				var err_p: Dictionary = gp if not bool(gp.get("ok", false)) else dp
				stones_prev_lbl.text = _format_preview_error(err_p)
				stones_prev_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
				return
			stones_prev_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			var before_lt: int = int(round(float(gp.get("before", cur_lt))))
			var after_grant: int = int(round(float(gp.get("after", before_lt))))
			var after_drain: int = int(round(float(dp.get("after", before_lt))))
			stones_prev_lbl.text = _t(
				"ui.god.stones_preview",
				{
					"cur": _W.fmt_int(before_lt, _loc()),
					"grant_after": _W.fmt_int(after_grant, _loc()),
					"drain_after": _W.fmt_int(after_drain, _loc()),
				},
				"Preview: Grant {cur} -> {grant_after} LT | Drain {cur} -> {drain_after} LT"
			)
		update_stones_preview.call()

		sp_stones.value_changed.connect(
			func(val: float) -> void:
				_stones_amount = clampi(int(round(val)), 1, max_stones)
				update_stones_preview.call()
		)

		for pr in STONE_PRESETS:
			var plbl: String = str(pr[0])
			var pval: int = int(pr[1])
			var pb := Button.new()
			pb.name = "Preset_" + plbl
			pb.text = plbl
			_style_chip_toggle(pb, _stones_amount == pval, 48.0, false)
			var cap_v: int = pval
			pb.pressed.connect(
				func() -> void:
					_stones_amount = clampi(cap_v, 1, max_stones)
					sp_stones.value = _stones_amount
					update_stones_preview.call()
			)
			TooltipLayer.set_tip(pb, _t("ui.god.preset_lt_tip", {"n": _W.fmt_int(pval, _loc())}, "Set amount to {n} LT"))
			preset_flow.add_child(pb)

		var stones_btns := HBoxContainer.new()
		stones_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stones_btns.add_theme_constant_override(&"separation", 6)
		col_stones.add_child(stones_btns)

		var btn_grant := Button.new()
		btn_grant.name = "BtnGrantStones"
		btn_grant.text = _t("ui.god.btn_grant", {}, "+ Grant")
		btn_grant.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_wood_action(btn_grant, "", 0.0, 32.0)
		btn_grant.pressed.connect(
			func() -> void:
				if _busy or _target_npc_id == "":
					return
				op_requested.emit(
					"grant_stones",
					{
						"target_id": _target_npc_id,
						"amount": clampi(_stones_amount, 1, max_stones),
						"expected_state_revision": _expected_rev(),
					},
					false
				)
		)
		_register_mutating_button(
			btn_grant,
			_t("ui.god.grant_stones_tip", {}, "Grant Spirit Stones (conserved in world ledger)"),
			not has_npc,
			_t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
		)
		stones_btns.add_child(btn_grant)

		var btn_drain := Button.new()
		btn_drain.name = "BtnDrainStones"
		btn_drain.text = _t("ui.god.btn_drain", {}, "- Drain")
		btn_drain.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_wood_action(btn_drain, "", 0.0, 32.0)
		btn_drain.pressed.connect(
			func() -> void:
				if _busy or _target_npc_id == "":
					return
				op_requested.emit(
					"drain_stones",
					{
						"target_id": _target_npc_id,
						"amount": clampi(_stones_amount, 1, max_stones),
						"expected_state_revision": _expected_rev(),
					},
					false
				)
		)
		_register_mutating_button(
			btn_drain,
			_t("ui.god.drain_stones_tip", {}, "Drain Spirit Stones clamped to available purse"),
			not has_npc,
			_t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
		)
		stones_btns.add_child(btn_drain)

	# --- Foldable 2 (folded = true): Items & Artifacts ---
	var fc_items := FoldableContainer.new()
	_body_col.add_child(fc_items)
	var col_items := _style_foldable(
		fc_items, "sculpt_items", _t("ui.god.sec_items", {}, "Items & Artifacts")
	)
	if not fc_items.folded:
		_build_sculpt_items_body(col_items, has_npc, tgt_summary)

	# --- Foldable 3 (folded = true): Cultivation & Realm ---
	var fc_cult := FoldableContainer.new()
	_body_col.add_child(fc_cult)
	var col_cult := _style_foldable(
		fc_cult, "sculpt_cult", _t("ui.god.sec_cultivation", {}, "Cultivation & Realm")
	)
	if not fc_cult.folded:
		_build_sculpt_cult_body(col_cult, has_npc, char_dto, tgt_summary)

	# --- Foldable 4 (folded = true): Body, Lifespan & Traits ---
	var fc_body := FoldableContainer.new()
	_body_col.add_child(fc_body)
	var body_title: String = _t("ui.god.sec_body", {}, "Body, Lifespan & Traits")
	if body_title.length() > 36 and body_title.contains("Tính Cách"):
		body_title = "Thể Phách, Thọ & Thiên Kiếp"
	var col_body := _style_foldable(fc_body, "sculpt_body", body_title)
	if not fc_body.folded:
		_build_sculpt_body_section(col_body, has_npc, char_dto, tgt_summary)


func _build_sculpt_items_body(
	col_items: VBoxContainer, has_npc: bool, tgt_summary: Dictionary
) -> void:

	var cur_item_txt: String = _label_for_id(
		_catalog_items, _selected_item_id, _t("ui.god.pick_item", {}, "Select Item...")
	)
	_add_picker_selector(
		col_items,
		_t("ui.god.pick_item_title", {}, "Choose Item or Artifact"),
		cur_item_txt,
		_catalog_items,
		func(item: Dictionary) -> void:
			_selected_item_id = str(item.get("id", ""))
			_selected_item_unique = bool(item.get("unique", false))
			if _selected_item_unique:
				_item_qty = 1
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickItem"
	)

	var qty_row := HBoxContainer.new()
	qty_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qty_row.add_theme_constant_override(&"separation", 6)
	col_items.add_child(qty_row)

	var qty_lbl := Label.new()
	qty_lbl.text = _t("ui.god.item_qty", {}, "Qty:")
	qty_lbl.add_theme_font_size_override(&"font_size", 12)
	qty_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	qty_row.add_child(qty_lbl)

	var sp_qty := SpinBox.new()
	sp_qty.name = "SpinItemQty"
	sp_qty.min_value = 1
	sp_qty.max_value = 1 if _selected_item_unique else 20
	sp_qty.step = 1
	sp_qty.rounded = true
	sp_qty.value = 1 if _selected_item_unique else clampi(_item_qty, 1, 20)
	sp_qty.editable = not _selected_item_unique
	_style_spinbox(sp_qty)
	sp_qty.value_changed.connect(
		func(v: float) -> void:
			_item_qty = 1 if _selected_item_unique else clampi(int(round(v)), 1, 20)
			_rebuild_active_tab()
	)
	qty_row.add_child(sp_qty)

	var cap_n: int = int(_interventions_cfg.get("max_npc_items", 64))
	_make_checkbox(
		col_items,
		_t("ui.god.override_item_cap", {"cap": cap_n}, "Override {cap}-item cap"),
		_item_override_cap,
		func(pressed: bool) -> void:
			_item_override_cap = pressed
			_rebuild_active_tab()
	)

	var cur_item_cnt: int = int(tgt_summary.get("item_count", 0))
	var eff_qty: int = 1 if _selected_item_unique else _item_qty
	var item_prev: Dictionary = _safe_preview(
		"spawn_item",
		{
			"target_id": _target_npc_id,
			"template_id": _selected_item_id,
			"qty": eff_qty,
			"override_cap": _item_override_cap,
			"confirm_transfer": false,
		}
	)
	var item_prev_ok: bool = bool(item_prev.get("ok", false))
	var req_transfer: bool = item_prev_ok and bool(item_prev.get("needs_transfer_confirm", false))
	var existing_item_id: String = str(item_prev.get("existing_item_id", "")).strip_edges() if item_prev_ok else ""
	var holder_d: Dictionary = (
		item_prev.get("current_holder", {}) as Dictionary
		if (item_prev_ok and item_prev.get("current_holder", null) is Dictionary)
		else {}
	)
	var cur_holder_name: String = str(holder_d.get("holder_name", ""))
	var item_prev_txt: String = ""
	var item_prev_col: Color = Illustrated.GILT
	if not item_prev_ok:
		item_prev_txt = _format_preview_error(item_prev)
		item_prev_col = Illustrated.CINNABAR
	else:
		var raw_before_it: Variant = item_prev.get("before", cur_item_cnt)
		var raw_after_it: Variant = item_prev.get("after", cur_item_cnt)
		var before_cnt: int = int(raw_before_it) if (raw_before_it is int or raw_before_it is float) else cur_item_cnt
		var after_cnt: int = (
			int(raw_after_it)
			if (raw_after_it is int or raw_after_it is float)
			else (cur_item_cnt if bool(item_prev.get("noop", false)) else cur_item_cnt + 1)
		)
		item_prev_txt = _t(
			"ui.god.item_preview",
			{"before": before_cnt, "after": after_cnt, "cap": cap_n},
			"Inventory: {before} -> {after} / {cap} slots"
		)
		if _selected_item_unique:
			item_prev_txt += " · " + _t("ui.god.unique_locked_1", {}, "Unique (Qty locked to 1)")
		if req_transfer and cur_holder_name != "":
			item_prev_txt += "\n" + _t(
				"ui.god.unique_held_warn",
				{"holder": cur_holder_name},
				"Currently held by {holder}. Granting requires Ownership Transfer."
			)
			item_prev_col = Illustrated.CINNABAR
	_paper_lbl(col_items, item_prev_txt, 11, item_prev_col)

	var btn_spawn_item := Button.new()
	btn_spawn_item.name = "BtnGrantItem"
	btn_spawn_item.text = (
		_t("ui.god.btn_transfer_artifact", {}, "Transfer Artifact...")
		if req_transfer
		else _t("ui.god.btn_grant_item", {}, "Grant Item")
	)
	btn_spawn_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_spawn_item, "badge_cat_relic", 0.0, 32.0)
	var cap_existing_iid: String = existing_item_id
	btn_spawn_item.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or _selected_item_id == "" or not item_prev_ok:
				return
			if req_transfer:
				_armed_confirm = {
					"key": "transfer_artifact",
					"title": _t("ui.god.confirm_transfer_title", {}, "Transfer Unique Artifact"),
					"lines": [
						_t(
							"ui.god.confirm_transfer_body",
							{
								"item": _label_for_id(_catalog_items, _selected_item_id, _selected_item_id),
								"from": cur_holder_name if cur_holder_name != "" else "current holder",
								"to": _npc_name(_target_npc_id),
							},
							"{item} is currently held by {from}. Transfer ownership to {to}?"
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_transfer", {}, "Transfer Ownership"),
					"is_cinnabar": true,
					"payload": {"existing_item_id": cap_existing_iid},
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"spawn_item",
					{
						"target_id": _target_npc_id,
						"template_id": _selected_item_id,
						"qty": eff_qty,
						"override_cap": _item_override_cap,
						"confirm_transfer": false,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_spawn_item,
		_t("ui.god.grant_item_tip", {}, "Grant the selected item or named artifact"),
		not has_npc or _selected_item_id == "" or not item_prev_ok,
		_format_preview_error(item_prev) if not item_prev_ok else _t("ui.god.reason.select_npc_item", {}, "Select both a cultivator and an item first.")
	)
	col_items.add_child(btn_spawn_item)

	var armed_xfer_iid: String = ""
	if _armed_confirm.get("payload", null) is Dictionary:
		armed_xfer_iid = str((_armed_confirm["payload"] as Dictionary).get("existing_item_id", "")).strip_edges()
	var final_xfer_iid: String = armed_xfer_iid if armed_xfer_iid != "" else existing_item_id
	_render_inline_confirm(
		col_items,
		"transfer_artifact",
		func() -> void:
			var xfer_params := {
				"target_id": _target_npc_id,
				"confirm_transfer": true,
				"override_cap": _item_override_cap,
				"expected_state_revision": _expected_rev(),
			}
			if final_xfer_iid != "":
				xfer_params["item_id"] = final_xfer_iid
			else:
				xfer_params["template_id"] = _selected_item_id
			op_requested.emit("transfer_artifact", xfer_params, true)
	)

func _build_sculpt_cult_body(
	col_cult: VBoxContainer, has_npc: bool, char_dto: Dictionary, tgt_summary: Dictionary
) -> void:

	var cur_realm_idx: int = int(char_dto.get("realm_index", tgt_summary.get("realm_index", 0)))
	var cur_stage: int = int(tgt_summary.get("stage", -1))
	var cur_realm_lbl: String = _localized_realm_label(
		str(char_dto.get("realm_label", tgt_summary.get("realm_label", ""))),
		cur_realm_idx,
		cur_stage
	)
	var next_stg_info: Dictionary = _compute_next_stage(cur_realm_idx, maxi(0, cur_stage))
	var next_stg_realm: int = int(next_stg_info["realm_index"])
	var next_stg_val: int = int(next_stg_info["stage"])
	var at_realm_cap: bool = bool(next_stg_info["at_cap"])
	_paper_lbl(
		col_cult,
		_t("ui.god.current_realm", {"realm": cur_realm_lbl}, "Current: {realm}"),
		12,
		Illustrated.INK
	)

	var adv_stg_prev: Dictionary = _safe_preview(
		"advance_realm",
		{"target_id": _target_npc_id, "realm_index": next_stg_realm, "stage": next_stg_val}
	)
	var adv_stg_ok: bool = bool(adv_stg_prev.get("ok", false)) and not bool(adv_stg_prev.get("noop", false))
	var btn_adv_stage := Button.new()
	btn_adv_stage.name = "BtnAdvanceStage"
	btn_adv_stage.text = _t("ui.god.btn_advance_stage", {}, "Advance 1 Stage")
	btn_adv_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_adv_stage, "badge_cat_realm", 0.0, 32.0)
	btn_adv_stage.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or not adv_stg_ok:
				return
			op_requested.emit(
				"advance_realm",
				{
					"target_id": _target_npc_id,
					"realm_index": next_stg_realm,
					"stage": next_stg_val,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_adv_stage,
		_t("ui.god.advance_stage_tip", {}, "Advance target cultivator by one minor stage"),
		not has_npc or at_realm_cap or not adv_stg_ok,
		_t("ui.god.reason.realm_cap", {}, "Target is already at the highest realm stage.")
		if at_realm_cap
		else (
			_format_preview_error(adv_stg_prev)
			if not bool(adv_stg_prev.get("ok", false))
			else _t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
		)
	)
	col_cult.add_child(btn_adv_stage)

	var realm_opt := OptionButton.new()
	realm_opt.name = "OptTargetRealm"
	for ri in _catalog_realms.size():
		realm_opt.add_item("%d · %s" % [ri, _localized_realm_name(ri)], ri)
	_target_realm_idx = clampi(_target_realm_idx, 0, maxi(0, _catalog_realms.size() - 1))
	realm_opt.select(_target_realm_idx)
	_style_option_btn(realm_opt)
	realm_opt.item_selected.connect(
		func(idx: int) -> void:
			_target_realm_idx = clampi(idx, 0, maxi(0, _catalog_realms.size() - 1))
			_rebuild_active_tab()
	)
	col_cult.add_child(realm_opt)

	var brk_prev: Dictionary = _safe_preview(
		"advance_realm",
		{"target_id": _target_npc_id, "realm_index": _target_realm_idx, "stage": 0}
	)
	var brk_ok: bool = bool(brk_prev.get("ok", false))
	var target_r_name: String = (
		_localized_realm_name(_target_realm_idx)
		if _target_realm_idx < _catalog_realms.size()
		else str(_target_realm_idx)
	)
	var brk_txt: String = ""
	var brk_col: Color = Illustrated.GILT
	if not brk_ok:
		brk_txt = _format_preview_error(brk_prev)
		brk_col = Illustrated.CINNABAR
	elif bool(brk_prev.get("noop", false)):
		brk_txt = _t("ui.god.realm_noop", {"realm": target_r_name}, "Already at {realm}.")
	else:
		brk_txt = _t(
			"ui.god.realm_preview",
			{"from": cur_realm_lbl if cur_realm_lbl != "" else str(cur_realm_idx), "to": target_r_name},
			"Preview: {from} -> {to}"
		)
	_paper_lbl(col_cult, brk_txt, 11, brk_col)

	var btn_break := Button.new()
	btn_break.name = "BtnForceBreakthrough"
	btn_break.text = _t("ui.god.btn_force_breakthrough", {}, "Force Breakthrough")
	btn_break.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_break, "badge_cat_realm", 0.0, 32.0)
	btn_break.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or not brk_ok:
				return
			op_requested.emit(
				"advance_realm",
				{
					"target_id": _target_npc_id,
					"realm_index": _target_realm_idx,
					"stage": 0,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_break,
		_t("ui.god.force_breakthrough_tip", {}, "Advance target directly into the selected realm"),
		not has_npc or not brk_ok or bool(brk_prev.get("noop", false)),
		_format_preview_error(brk_prev) if not brk_ok else _t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
	)
	col_cult.add_child(btn_break)

	_W.rule(col_cult, Color(Illustrated.SEPIA, 0.45))

	var cur_tech_txt: String = _label_for_id(
		_catalog_techs, _selected_tech_id, _t("ui.god.pick_tech", {}, "Select Technique...")
	)
	_add_picker_selector(
		col_cult,
		_t("ui.god.pick_tech_title", {}, "Choose Công Pháp Technique"),
		cur_tech_txt,
		_catalog_techs,
		func(item: Dictionary) -> void:
			_selected_tech_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickTech"
	)

	var tech_prev: Dictionary = _safe_preview(
		"grant_technique",
		{"target_id": _target_npc_id, "technique_id": _selected_tech_id}
	)
	if not bool(tech_prev.get("ok", false)) and has_npc and _selected_tech_id != "":
		_paper_lbl(col_cult, _format_preview_error(tech_prev), 11, Illustrated.CINNABAR)

	var btn_grant_tech := Button.new()
	btn_grant_tech.name = "BtnGrantTechnique"
	btn_grant_tech.text = _t("ui.god.btn_grant_technique", {}, "Grant Technique")
	btn_grant_tech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_grant_tech, "", 0.0, 30.0)
	btn_grant_tech.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or _selected_tech_id == "":
				return
			op_requested.emit(
				"grant_technique",
				{
					"target_id": _target_npc_id,
					"technique_id": _selected_tech_id,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_grant_tech,
		_t("ui.god.grant_tech_tip", {}, "Bestow the selected cultivation manual"),
		not has_npc or _selected_tech_id == "" or (not bool(tech_prev.get("ok", false)) and _session != null),
		_format_preview_error(tech_prev) if not bool(tech_prev.get("ok", false)) else _t("ui.god.reason.select_npc_tech", {}, "Select both a cultivator and a technique.")
	)
	col_cult.add_child(btn_grant_tech)

func _build_sculpt_body_section(
	col_body: VBoxContainer, has_npc: bool, char_dto: Dictionary, tgt_summary: Dictionary
) -> void:

	var btn_vit := Button.new()
	btn_vit.name = "BtnRestoreVitality"
	btn_vit.text = _t("ui.god.btn_restore_vitality", {}, "Restore Vitality")
	btn_vit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_vit, "badge_verdict_yes", 0.0, 32.0)
	btn_vit.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "":
				return
			op_requested.emit(
				"restore_vitality",
				{
					"target_id": _target_npc_id,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_vit,
		_t("ui.god.restore_vit_tip", {}, "Restore target to 100% vitality and clear injuries"),
		not has_npc,
		_t("ui.god.reason.select_npc", {}, "Select a living cultivator first.")
	)
	col_body.add_child(btn_vit)

	var min_life: int = int(_interventions_cfg.get("lifespan_bonus_min", -500))
	var max_life: int = int(_interventions_cfg.get("lifespan_bonus_max", 2000))
	var cur_age: float = float(char_dto.get("age", tgt_summary.get("age", 20.0)))
	var cur_life: float = float(char_dto.get("lifespan", tgt_summary.get("lifespan", 120.0)))
	var life_row := HBoxContainer.new()
	life_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	life_row.add_theme_constant_override(&"separation", 6)
	col_body.add_child(life_row)

	var life_lbl := Label.new()
	life_lbl.text = _t("ui.god.lifespan_delta", {}, "Lifespan (yrs):")
	life_lbl.add_theme_font_size_override(&"font_size", 12)
	life_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	life_row.add_child(life_lbl)

	var sp_life := SpinBox.new()
	sp_life.name = "SpinLifespanDelta"
	sp_life.min_value = min_life
	sp_life.max_value = max_life
	sp_life.step = 10
	sp_life.rounded = true
	sp_life.value = clampi(_lifespan_delta, min_life, max_life)
	_style_spinbox(sp_life)
	sp_life.value_changed.connect(
		func(v: float) -> void:
			_lifespan_delta = clampi(int(round(v)), min_life, max_life)
			_armed_confirm.clear()
			_rebuild_active_tab()
	)
	life_row.add_child(sp_life)

	var life_prev: Dictionary = _safe_preview(
		"adjust_lifespan", {"target_id": _target_npc_id, "delta_years": _lifespan_delta}
	)
	var life_prev_ok: bool = bool(life_prev.get("ok", false))
	var life_is_lethal: bool = life_prev_ok and bool(life_prev.get("fatal", false))
	var life_prev_txt: String = ""
	var life_prev_col: Color = Illustrated.GILT
	if not life_prev_ok:
		life_prev_txt = _format_preview_error(life_prev)
		life_prev_col = Illustrated.CINNABAR
	else:
		var pv_age: float = float(life_prev.get("age", cur_age))
		var pv_before_life: float = float(life_prev.get("before", cur_life))
		var pv_after_life: float = float(life_prev.get("after", pv_before_life))
		life_prev_txt = _t(
			"ui.god.lifespan_preview",
			{
				"age": int(round(pv_age)),
				"before": int(round(pv_before_life)),
				"after": int(round(pv_after_life)),
			},
			"Age {age} / {before} -> Age {age} / {after} yrs"
		)
		if life_is_lethal:
			life_prev_txt += " — " + _t("ui.god.lifespan_lethal_warn", {}, "LETHAL: ends life immediately!")
			life_prev_col = Illustrated.CINNABAR
	_paper_lbl(col_body, life_prev_txt, 11, life_prev_col)

	var btn_life := Button.new()
	btn_life.name = "BtnApplyLifespan"
	btn_life.text = (
		_t("ui.god.btn_apply_lifespan_lethal", {}, "End Lifespan...")
		if life_is_lethal
		else _t("ui.god.btn_apply_lifespan", {}, "Apply Lifespan")
	)
	btn_life.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_life, "badge_cat_death" if life_is_lethal else "", 0.0, 30.0)
	btn_life.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or not life_prev_ok:
				return
			if life_is_lethal:
				_armed_confirm = {
					"key": "lethal_lifespan",
					"title": _t("ui.god.confirm_lethal_life_title", {}, "Irreversible Lifespan Severance"),
					"lines": [
						_t(
							"ui.god.confirm_lethal_life_body",
							{"name": _npc_name(_target_npc_id)},
							"Reducing {name}'s lifespan below their current age will end their life immediately."
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_sever_life", {}, "Confirm Death"),
					"is_cinnabar": true,
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"adjust_lifespan",
					{
						"target_id": _target_npc_id,
						"delta_years": _lifespan_delta,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_life,
		_t("ui.god.lifespan_tip", {}, "Extend or shorten target's natural lifespan"),
		not has_npc or _lifespan_delta == 0 or not life_prev_ok,
		_format_preview_error(life_prev) if not life_prev_ok else _t("ui.god.reason.select_npc_nonzero", {}, "Select a cultivator and a non-zero lifespan delta.")
	)
	col_body.add_child(btn_life)

	_render_inline_confirm(
		col_body,
		"lethal_lifespan",
		func() -> void:
			op_requested.emit(
				"adjust_lifespan",
				{
					"target_id": _target_npc_id,
					"delta_years": _lifespan_delta,
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)

	_W.rule(col_body, Color(Illustrated.SEPIA, 0.45))

	# Trait Picker + Add / Remove
	var cur_trait_txt: String = _label_for_id(
		_catalog_traits, _selected_trait_id, _t("ui.god.pick_trait", {}, "Select Trait...")
	)
	_add_picker_selector(
		col_body,
		_t("ui.god.pick_trait_title", {}, "Choose Trait"),
		cur_trait_txt,
		_catalog_traits,
		func(item: Dictionary) -> void:
			_selected_trait_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickTrait"
	)

	var trait_btns := HBoxContainer.new()
	trait_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trait_btns.add_theme_constant_override(&"separation", 6)
	col_body.add_child(trait_btns)

	var btn_add_tr := Button.new()
	btn_add_tr.name = "BtnAddTrait"
	btn_add_tr.text = _t("ui.god.btn_add", {}, "Add")
	btn_add_tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_add_tr, "", 0.0, 30.0)
	btn_add_tr.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or _selected_trait_id == "":
				return
			op_requested.emit(
				"edit_trait",
				{
					"target_id": _target_npc_id,
					"add_trait": _selected_trait_id,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_add_tr,
		_t("ui.god.add_trait_tip", {}, "Grant the selected trait to this cultivator"),
		not has_npc or _selected_trait_id == ""
	)
	trait_btns.add_child(btn_add_tr)

	var btn_rem_tr := Button.new()
	btn_rem_tr.name = "BtnRemoveTrait"
	btn_rem_tr.text = _t("ui.god.btn_remove", {}, "Remove")
	btn_rem_tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_rem_tr, "", 0.0, 30.0)
	btn_rem_tr.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or _selected_trait_id == "":
				return
			op_requested.emit(
				"edit_trait",
				{
					"target_id": _target_npc_id,
					"remove_trait": _selected_trait_id,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_rem_tr,
		_t("ui.god.remove_trait_tip", {}, "Remove the selected trait from this cultivator"),
		not has_npc or _selected_trait_id == ""
	)
	trait_btns.add_child(btn_rem_tr)

	_W.rule(col_body, Color(Illustrated.SEPIA, 0.45))

	# Pre-Tribulation Survival Odds Card + Heavenly Tribulation
	var trib_odds: Dictionary = (
		GameQuery.preview_tribulation_odds(_session, _target_npc_id)
		if (_session != null and not _busy and has_npc)
		else {"ok": false, "reason": "missing_person_id"}
	)
	var trib_ok: bool = bool(trib_odds.get("ok", false))
	var trib_card := _make_paper_box(
		col_body,
		"TribulationOddsCard",
		Illustrated.GILT if trib_ok else Color(Illustrated.SEPIA, 0.72)
	)
	var trib_hdr_row := HBoxContainer.new()
	trib_hdr_row.add_theme_constant_override(&"separation", 6)
	trib_card.add_child(trib_hdr_row)
	var trib_ic := _make_medallion_socket(
		trib_hdr_row, "medallion_breakthrough", "badge_cat_tribulation", 26
	)
	trib_ic.name = "TribIcon"
	_paper_lbl(
		trib_hdr_row,
		_t("ui.god.trib_card_title", {}, "Pre-Tribulation Survival Odds"),
		12,
		Illustrated.INK
	)
	if trib_ok:
		var surv_pct: int = int(round(float(trib_odds.get("survival_chance", 0.5)) * 100.0))
		var fatal_pct: int = clampi(100 - surv_pct, 0, 100)
		var step_nm: String = str(trib_odds.get("step_name", trib_odds.get("step_id", "")))
		var tr_target_r: int = int(trib_odds.get("target_realm", 0))
		var tr_r_name: String = (
			_localized_realm_name(tr_target_r)
			if (tr_target_r >= 0 and tr_target_r < _catalog_realms.size())
			else str(tr_target_r)
		)
		_paper_lbl(
			trib_card,
			_t(
				"ui.god.trib_odds_line",
				{"surv": surv_pct, "fatal": fatal_pct, "target": tr_r_name, "step": step_nm},
				"Pass Chance: {surv}% | Fatality Risk: {fatal}%\nTarget: {target} ({step})"
			),
			11,
			RosewoodTheme.semantic_good_paper() if surv_pct >= 60 else Illustrated.CINNABAR
		)
	else:
		_paper_lbl(
			trib_card,
			_format_reason_copy(str(trib_odds.get("reason", "no_tribulation_step"))),
			11,
			Illustrated.GILT
		)

	var btn_trib := Button.new()
	btn_trib.name = "BtnHeavenlyTribulation"
	btn_trib.text = _t("ui.god.btn_tribulation", {}, "Heavenly Tribulation...")
	btn_trib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_trib, "badge_cat_tribulation", 0.0, 32.0)
	btn_trib.pressed.connect(
		func() -> void:
			if _busy or not trib_ok:
				return
			var spct: int = int(round(float(trib_odds.get("survival_chance", 0.5)) * 100.0))
			_armed_confirm = {
				"key": "trigger_tribulation",
				"title": _t("ui.god.confirm_trib_title", {}, "Strike with Heavenly Tribulation"),
				"lines": [
					_t(
						"ui.god.confirm_trib_body",
						{"name": _npc_name(_target_npc_id), "surv": spct, "fatal": 100 - spct},
						"Call down Heavenly Tribulation on {name} ({surv}% pass / {fatal}% fatality risk)?"
					)
				],
				"confirm_label": _t("ui.god.btn_confirm_trib", {}, "Call Tribulation"),
				"is_cinnabar": true,
			}
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_trib,
		_t("ui.god.trib_tip", {}, "Arm Heavenly Tribulation confirmation"),
		not trib_ok,
		_format_reason_copy(str(trib_odds.get("reason", "no_tribulation_step")))
	)
	col_body.add_child(btn_trib)

	_render_inline_confirm(
		col_body,
		"trigger_tribulation",
		func() -> void:
			op_requested.emit(
				"trigger_tribulation",
				{
					"target_id": _target_npc_id,
					"step_id": str(trib_odds.get("step_id", "")),
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)


# ------------------------------------------------------------------------------
# TAB 1: WEAVE
# ------------------------------------------------------------------------------

func _build_tab_weave() -> void:
	# --- Foldable 1 (folded = false): Force Duel ---
	var fc_duel := FoldableContainer.new()
	_body_col.add_child(fc_duel)
	var col_duel := _style_foldable(
		fc_duel, "weave_duel", _t("ui.god.sec_duel", {}, "Force Duel")
	)
	if not fc_duel.folded:
		_build_weave_duel_body(col_duel)

	# --- Foldable 2 (folded = true): Manipulate Ties ---
	var fc_ties := FoldableContainer.new()
	_body_col.add_child(fc_ties)
	var col_ties := _style_foldable(
		fc_ties, "weave_ties", _t("ui.god.sec_ties", {}, "Manipulate Ties")
	)
	if not fc_ties.folded:
		_build_weave_ties_body(col_ties)

	# --- Foldable 3 (folded = true): Relocate NPC ---
	var fc_reloc := FoldableContainer.new()
	_body_col.add_child(fc_reloc)
	var col_reloc := _style_foldable(
		fc_reloc, "weave_relocate", _t("ui.god.sec_relocate", {}, "Relocate NPC")
	)
	if not fc_reloc.folded:
		_build_weave_relocate_body(col_reloc)

	# --- Foldable 4 (folded = true): Trigger Event / Emergent Arc ---
	var fc_ev := FoldableContainer.new()
	_body_col.add_child(fc_ev)
	var col_ev := _style_foldable(
		fc_ev, "weave_event", _t("ui.god.sec_event", {}, "Trigger Event / Arc")
	)
	if not fc_ev.folded:
		_build_weave_event_body(col_ev)

	# --- Foldable 5 (folded = true): Story Seeds (1-Click Presets) ---
	var fc_seeds := FoldableContainer.new()
	_body_col.add_child(fc_seeds)
	var col_seeds := _style_foldable(
		fc_seeds, "weave_seeds", _t("ui.god.sec_seeds", {}, "Story Seeds (1-Click Presets)")
	)
	if not fc_seeds.folded:
		if not _busy:
			_ensure_npc_candidates_loaded()
		_build_weave_seeds_body(col_seeds)


func _build_weave_duel_body(col_duel: VBoxContainer) -> void:
	_add_picker_selector(
		col_duel,
		_t("ui.god.pick_fighter_a", {}, "Choose Fighter A"),
		"A: " + _label_for_id(_cached_npcs, _fighter_a_id, _t("ui.god.select_fighter", {}, "Select Fighter A")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_fighter_a_id = str(item.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickFighterA",
		_ensure_npc_candidates_loaded
	)

	_add_picker_selector(
		col_duel,
		_t("ui.god.pick_fighter_b", {}, "Choose Fighter B"),
		"B: " + _label_for_id(_cached_npcs, _fighter_b_id, _t("ui.god.select_fighter_b", {}, "Select Fighter B")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_fighter_b_id = str(item.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickFighterB",
		_ensure_npc_candidates_loaded
	)

	var odds: Dictionary = (
		GameQuery.preview_duel_odds(_session, _fighter_a_id, _fighter_b_id)
		if (_session != null and not _busy and _fighter_a_id != "" and _fighter_b_id != "")
		else {"ok": false, "reason": "missing_fighter_id"}
	)
	var odds_ok: bool = bool(odds.get("ok", false))
	var matchup_box := _make_paper_box(
		col_duel,
		"DuelOddsCard",
		Illustrated.GILT if odds_ok else Color(Illustrated.SEPIA, 0.72)
	)
	if odds_ok:
		var fa: Dictionary = odds.get("a", {}) as Dictionary
		var fb: Dictionary = odds.get("b", {}) as Dictionary
		var pa_dto: Dictionary = _person_summary(_fighter_a_id)
		var pb_dto: Dictionary = _person_summary(_fighter_b_id)
		var a_pct: int = clampi(int(round(float(odds.get("a_win_chance", 0.5)) * 100.0)), 0, 100)
		var b_pct: int = clampi(int(round(float(odds.get("b_win_chance", 0.5)) * 100.0)), 0, 100)
		var a_realm_idx: int = int(pa_dto.get("realm_index", fa.get("realm_index", 0)))
		var b_realm_idx: int = int(pb_dto.get("realm_index", fb.get("realm_index", 0)))

		# Head-to-Head VS Portrait Row (strictly clipped inside 340 px drawer)
		var vs_row := HBoxContainer.new()
		vs_row.name = "DuelVsRow"
		vs_row.clip_contents = true
		vs_row.custom_minimum_size = Vector2.ZERO
		vs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vs_row.add_theme_constant_override(&"separation", 4)
		matchup_box.add_child(vs_row)

		var col_a := VBoxContainer.new()
		col_a.clip_contents = true
		col_a.custom_minimum_size = Vector2.ZERO
		col_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_a.add_theme_constant_override(&"separation", 2)
		vs_row.add_child(col_a)
		var med_a: Control = Illustrated.medallion(_resolve_portrait_texture(pa_dto), 52, false, _loc(), a_realm_idx)
		med_a.name = "FighterAPortrait"
		med_a.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		med_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_a.add_child(med_a)
		var nm_a := Label.new()
		nm_a.text = str(fa.get("name", _npc_name(_fighter_a_id)))
		nm_a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm_a.clip_text = true
		nm_a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_a.custom_minimum_size = Vector2.ZERO
		nm_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_a.add_theme_font_size_override(&"font_size", 11)
		nm_a.add_theme_color_override(&"font_color", Illustrated.INK)
		col_a.add_child(nm_a)
		var rlm_a := Label.new()
		rlm_a.text = _localized_realm_label(str(fa.get("realm_name", pa_dto.get("realm_label", ""))), int(fa.get("realm_index", -1)), int(fa.get("stage", -1)))
		rlm_a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlm_a.clip_text = true
		rlm_a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		rlm_a.custom_minimum_size = Vector2.ZERO
		rlm_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlm_a.add_theme_font_size_override(&"font_size", 10)
		rlm_a.add_theme_color_override(&"font_color", Illustrated.GILT)
		col_a.add_child(rlm_a)

		var mid_vs := VBoxContainer.new()
		mid_vs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mid_vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid_vs.alignment = BoxContainer.ALIGNMENT_CENTER
		mid_vs.add_theme_constant_override(&"separation", 2)
		vs_row.add_child(mid_vs)
		_make_medallion_socket(mid_vs, "medallion_battle_clash", "badge_cat_duel", 26)
		var vs_lbl := Label.new()
		vs_lbl.text = "VS"
		vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vs_lbl.add_theme_font_size_override(&"font_size", 11)
		vs_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		mid_vs.add_child(vs_lbl)

		var col_b := VBoxContainer.new()
		col_b.clip_contents = true
		col_b.custom_minimum_size = Vector2.ZERO
		col_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_b.add_theme_constant_override(&"separation", 2)
		vs_row.add_child(col_b)
		var med_b: Control = Illustrated.medallion(_resolve_portrait_texture(pb_dto), 52, false, _loc(), b_realm_idx)
		med_b.name = "FighterBPortrait"
		med_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		med_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_b.add_child(med_b)
		var nm_b := Label.new()
		nm_b.text = str(fb.get("name", _npc_name(_fighter_b_id)))
		nm_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm_b.clip_text = true
		nm_b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_b.custom_minimum_size = Vector2.ZERO
		nm_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_b.add_theme_font_size_override(&"font_size", 11)
		nm_b.add_theme_color_override(&"font_color", Illustrated.INK)
		col_b.add_child(nm_b)
		var rlm_b := Label.new()
		rlm_b.text = _localized_realm_label(str(fb.get("realm_name", pb_dto.get("realm_label", ""))), int(fb.get("realm_index", -1)), int(fb.get("stage", -1)))
		rlm_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlm_b.clip_text = true
		rlm_b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		rlm_b.custom_minimum_size = Vector2.ZERO
		rlm_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlm_b.add_theme_font_size_override(&"font_size", 10)
		rlm_b.add_theme_color_override(&"font_color", Illustrated.GILT)
		col_b.add_child(rlm_b)

		# Brass-vs-Cinnabar Win Odds Gauge Bar
		var gauge_frame := PanelContainer.new()
		gauge_frame.name = "DuelOddsGauge"
		gauge_frame.clip_contents = true
		gauge_frame.custom_minimum_size = Vector2(0.0, 14.0)
		gauge_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gauge_frame.add_theme_stylebox_override(
			&"panel",
			_W.sb(Color("#2B1C12"), Illustrated.BRASS_DIM, 1, 3, 1.0, 1.0)
		)
		matchup_box.add_child(gauge_frame)

		var gauge_bar := HBoxContainer.new()
		gauge_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gauge_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gauge_bar.add_theme_constant_override(&"separation", 0)
		gauge_frame.add_child(gauge_bar)

		var bar_a := ColorRect.new()
		bar_a.color = Color("#C9A25A")
		bar_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_a.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bar_a.size_flags_stretch_ratio = maxf(2.0, float(a_pct))
		bar_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gauge_bar.add_child(bar_a)

		var bar_b := ColorRect.new()
		bar_b.color = Color("#9B2426")
		bar_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bar_b.size_flags_stretch_ratio = maxf(2.0, float(b_pct))
		bar_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gauge_bar.add_child(bar_b)

		var pct_lbl := _paper_lbl(
			matchup_box,
			"%s (%s) — %d%%" % [str(fa.get("name", "")), _localized_realm_label(str(fa.get("realm_name", "")), int(fa.get("realm_index", -1)), int(fa.get("stage", -1))), a_pct],
			12,
			Illustrated.INK
		)
		var pct_lbl_b := _paper_lbl(
			matchup_box,
			"%s (%s) — %d%%" % [str(fb.get("name", "")), _localized_realm_label(str(fb.get("realm_name", "")), int(fb.get("realm_index", -1)), int(fb.get("stage", -1))), b_pct],
			12,
			Illustrated.INK
		)
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pct_lbl_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var r_note: String = str(odds.get("lethal_risk_note", ""))
		if r_note != "":
			_paper_lbl(
				matchup_box,
				r_note,
				11,
				Illustrated.CINNABAR if _duel_lethal else Illustrated.GILT
			)
	else:
		_paper_lbl(
			matchup_box,
			_format_reason_copy(str(odds.get("reason", "missing_fighter_id"))),
			11,
			Illustrated.GILT
		)

	_make_checkbox(
		col_duel,
		_t("ui.god.watch_both", {}, "Watch Both Cultivators"),
		_duel_watch_both,
		func(p: bool) -> void: _duel_watch_both = p
	)

	var mode_row := VBoxContainer.new()
	mode_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_theme_constant_override(&"separation", 4)
	col_duel.add_child(mode_row)

	var btn_spar := Button.new()
	btn_spar.name = "BtnDuelSparMode"
	btn_spar.text = _t("ui.god.duel_spar", {}, "Non-Lethal Spar")
	btn_spar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_duel_mode_toggle(btn_spar, not _duel_lethal, false)
	btn_spar.pressed.connect(
		func() -> void:
			_duel_lethal = false
			_armed_confirm.clear()
			_rebuild_active_tab()
	)
	mode_row.add_child(btn_spar)

	var btn_lethal := Button.new()
	btn_lethal.name = "BtnDuelLethalMode"
	btn_lethal.text = _t("ui.god.duel_lethal", {}, "Fight to the Death")
	btn_lethal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_duel_mode_toggle(btn_lethal, _duel_lethal, true)
	btn_lethal.pressed.connect(
		func() -> void:
			_duel_lethal = true
			_armed_confirm.clear()
			_rebuild_active_tab()
	)
	mode_row.add_child(btn_lethal)

	var btn_launch_duel := Button.new()
	btn_launch_duel.name = "BtnLaunchDuel"
	btn_launch_duel.text = (
		_t("ui.god.btn_launch_lethal_duel", {}, "Launch Lethal Duel...")
		if _duel_lethal
		else _t("ui.god.btn_launch_duel", {}, "Launch Duel")
	)
	btn_launch_duel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_launch_duel, "badge_cat_duel", 0.0, 32.0)
	btn_launch_duel.pressed.connect(
		func() -> void:
			if _busy or not odds_ok:
				return
			if _duel_lethal:
				_armed_confirm = {
					"key": "force_lethal_duel",
					"title": _t("ui.god.confirm_lethal_duel_title", {}, "Confirm Fight to the Death"),
					"lines": [
						_t(
							"ui.god.confirm_lethal_duel_body",
							{"a": _npc_name(_fighter_a_id), "b": _npc_name(_fighter_b_id)},
							"Force {a} and {b} into an irreversible Fight to the Death? The defeated cultivator will perish."
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_lethal_duel", {}, "Force Lethal Duel"),
					"is_cinnabar": true,
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"force_duel",
					{
						"a_id": _fighter_a_id,
						"b_id": _fighter_b_id,
						"lethal": false,
						"watch_both": _duel_watch_both,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_launch_duel,
		_t("ui.god.launch_duel_tip", {}, "Resolve an authoritative duel between Fighter A and Fighter B"),
		not odds_ok,
		_format_reason_copy(str(odds.get("reason", "missing_fighter_id")))
	)
	col_duel.add_child(btn_launch_duel)

	_render_inline_confirm(
		col_duel,
		"force_lethal_duel",
		func() -> void:
			op_requested.emit(
				"force_duel",
				{
					"a_id": _fighter_a_id,
					"b_id": _fighter_b_id,
					"lethal": true,
					"watch_both": _duel_watch_both,
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)

func _build_weave_ties_body(col_ties: VBoxContainer) -> void:
	_add_picker_selector(
		col_ties,
		_t("ui.god.pick_actor_a", {}, "Choose Actor A"),
		"A: " + _label_for_id(_cached_npcs, _tie_a_id, _t("ui.god.select_actor_a", {}, "Select Actor A")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_tie_a_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickTieA",
		_ensure_npc_candidates_loaded
	)

	_add_picker_selector(
		col_ties,
		_t("ui.god.pick_actor_b", {}, "Choose Actor B"),
		"B: " + _label_for_id(_cached_npcs, _tie_b_id, _t("ui.god.select_actor_b", {}, "Select Actor B")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_tie_b_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickTieB",
		_ensure_npc_candidates_loaded
	)

	var tie_opt := OptionButton.new()
	tie_opt.name = "OptTieKind"
	var sel_tie_idx: int = 0
	for i in TIE_KINDS.size():
		var tk: String = TIE_KINDS[i]
		tie_opt.add_item(_tie_kind_label(tk), i)
		if tk == _tie_kind:
			sel_tie_idx = i
	tie_opt.select(sel_tie_idx)
	_style_option_btn(tie_opt)
	tie_opt.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < TIE_KINDS.size():
				_tie_kind = TIE_KINDS[idx]
				_armed_confirm.clear()
				_rebuild_active_tab()
	)
	col_ties.add_child(tie_opt)

	_make_checkbox(
		col_ties,
		_t("ui.god.override_vow_guard", {}, "Override Vow/Rank Guard"),
		_tie_override_vows,
		func(p: bool) -> void:
			_tie_override_vows = p
			_rebuild_active_tab()
	)

	var tie_valid: bool = _tie_a_id != "" and _tie_b_id != "" and _tie_a_id != _tie_b_id
	var tie_prev: Dictionary = _safe_preview(
		"edit_tie",
		{
			"a_id": _tie_a_id,
			"b_id": _tie_b_id,
			"tie_kind": _tie_kind,
			"override_vows": _tie_override_vows,
		}
	)
	var tie_prev_ok: bool = bool(tie_prev.get("ok", false))
	var tie_prev_txt: String = ""
	var tie_prev_col: Color = Illustrated.GILT
	if not tie_prev_ok:
		tie_prev_txt = _format_preview_error(tie_prev)
		tie_prev_col = Illustrated.CINNABAR
	elif str(tie_prev.get("summary", "")) != "":
		tie_prev_txt = str(tie_prev.get("summary", ""))
	else:
		tie_prev_txt = _t(
			"ui.god.tie_preview",
			{"a": _npc_name(_tie_a_id), "b": _npc_name(_tie_b_id), "kind": _tie_kind_label(_tie_kind)},
			"Preview: {a} -> {b} ({kind})"
		)
	_paper_lbl(col_ties, tie_prev_txt, 11, tie_prev_col)

	var btn_apply_tie := Button.new()
	btn_apply_tie.name = "BtnApplyTie"
	btn_apply_tie.text = _t("ui.god.btn_apply_tie", {}, "Apply Tie")
	btn_apply_tie.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_apply_tie, "badge_cat_bond", 0.0, 32.0)
	btn_apply_tie.pressed.connect(
		func() -> void:
			if _busy or not tie_valid or not tie_prev_ok:
				return
			if _tie_kind == "clear":
				_armed_confirm = {
					"key": "sever_tie",
					"title": _t("ui.god.confirm_sever_title", {}, "Sever Tie"),
					"lines": [
						_t(
							"ui.god.confirm_sever_body",
							{"a": _npc_name(_tie_a_id), "b": _npc_name(_tie_b_id)},
							"Clear bonds between {a} and {b}?"
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_sever", {}, "Sever Tie"),
					"is_cinnabar": false,
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"edit_tie",
					{
						"a_id": _tie_a_id,
						"b_id": _tie_b_id,
						"tie_kind": _tie_kind,
						"override_vows": _tie_override_vows,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_apply_tie,
		_t("ui.god.apply_tie_tip", {}, "Apply the selected bond or rivalry between Actor A and Actor B"),
		not tie_valid or not tie_prev_ok,
		_format_preview_error(tie_prev) if not tie_prev_ok else _t("ui.god.reason.identical", {}, "Choose two different cultivators.")
	)
	col_ties.add_child(btn_apply_tie)

	_render_inline_confirm(
		col_ties,
		"sever_tie",
		func() -> void:
			op_requested.emit(
				"edit_tie",
				{
					"a_id": _tie_a_id,
					"b_id": _tie_b_id,
					"tie_kind": "clear",
					"override_vows": _tie_override_vows,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)

func _build_weave_relocate_body(col_reloc: VBoxContainer) -> void:
	_add_picker_selector(
		col_reloc,
		_t("ui.god.pick_npc_title", {}, "Choose Cultivator"),
		_label_for_id(_cached_npcs, _target_npc_id, _t("ui.god.pick_npc", {}, "Select Cultivator...")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_target_npc_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickRelocateNpc",
		_ensure_npc_candidates_loaded
	)

	var reloc_place_row := HBoxContainer.new()
	reloc_place_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reloc_place_row.add_theme_constant_override(&"separation", 4)
	col_reloc.add_child(reloc_place_row)

	_add_picker_selector(
		reloc_place_row,
		_t("ui.god.pick_place_title", {}, "Choose Destination Place"),
		_label_for_id(_cached_places, _relocate_place_id, _t("ui.god.pick_place", {}, "Select Place...")),
		_cached_places,
		func(item: Dictionary) -> void:
			_relocate_place_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickRelocatePlace"
	)

	var btn_reloc_map := Button.new()
	btn_reloc_map.name = "BtnRelocateMap"
	btn_reloc_map.text = ""
	btn_reloc_map.icon = _icon("badge_observer_eye")
	_style_wood_action(btn_reloc_map, "badge_observer_eye", 32.0, 32.0)
	btn_reloc_map.pressed.connect(func() -> void: pick_on_map_requested.emit("place"))
	TooltipLayer.set_tip(btn_reloc_map, _t("ui.god.pick_place_map_tip", {}, "Pick destination place on map"))
	reloc_place_row.add_child(btn_reloc_map)

	var reloc_prev: Dictionary = _safe_preview(
		"relocate_npc", {"target_id": _target_npc_id, "place_id": _relocate_place_id}
	)
	var reloc_prev_ok: bool = bool(reloc_prev.get("ok", false))
	var reloc_txt: String = ""
	var reloc_col: Color = Illustrated.GILT
	if not reloc_prev_ok:
		reloc_txt = _format_preview_error(reloc_prev)
		reloc_col = Illustrated.CINNABAR
	elif str(reloc_prev.get("summary", "")) != "":
		reloc_txt = str(reloc_prev.get("summary", ""))
	else:
		reloc_txt = _t(
			"ui.god.relocate_preview",
			{"name": _npc_name(_target_npc_id), "dest": _place_name(_relocate_place_id)},
			"Preview: Move {name} -> {dest} (cancels active transit)"
		)
	_paper_lbl(col_reloc, reloc_txt, 11, reloc_col)

	var btn_reloc := Button.new()
	btn_reloc.name = "BtnRelocate"
	btn_reloc.text = _t("ui.god.btn_relocate", {}, "Relocate")
	btn_reloc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_reloc, "badge_cat_travel", 0.0, 32.0)
	btn_reloc.pressed.connect(
		func() -> void:
			if _busy or _target_npc_id == "" or _relocate_place_id == "" or not reloc_prev_ok:
				return
			op_requested.emit(
				"relocate_npc",
				{
					"target_id": _target_npc_id,
					"place_id": _relocate_place_id,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_reloc,
		_t("ui.god.relocate_tip", {}, "Instantly relocate target cultivator to the chosen place"),
		_target_npc_id == "" or _relocate_place_id == "" or not reloc_prev_ok,
		_format_preview_error(reloc_prev) if not reloc_prev_ok else ""
	)
	col_reloc.add_child(btn_reloc)

func _build_weave_event_body(col_ev: VBoxContainer) -> void:

	var ev_mode_row := HBoxContainer.new()
	ev_mode_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_mode_row.add_theme_constant_override(&"separation", 4)
	col_ev.add_child(ev_mode_row)

	var btn_mode_ev := Button.new()
	btn_mode_ev.name = "BtnEventModeTemplate"
	btn_mode_ev.text = _t("ui.god.event_mode_template", {}, "Event")
	btn_mode_ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_chip_toggle(btn_mode_ev, _event_trigger_mode == "event")
	btn_mode_ev.pressed.connect(
		func() -> void:
			_event_trigger_mode = "event"
			_rebuild_active_tab()
	)
	ev_mode_row.add_child(btn_mode_ev)

	var btn_mode_arc := Button.new()
	btn_mode_arc.name = "BtnEventModeArc"
	btn_mode_arc.text = _t("ui.god.event_mode_arc", {}, "Emergent Arc")
	btn_mode_arc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_chip_toggle(btn_mode_arc, _event_trigger_mode == "arc")
	btn_mode_arc.pressed.connect(
		func() -> void:
			_event_trigger_mode = "arc"
			_rebuild_active_tab()
	)
	ev_mode_row.add_child(btn_mode_arc)

	_add_picker_selector(
		col_ev,
		_t("ui.god.pick_npc_title", {}, "Choose Cultivator"),
		_label_for_id(_cached_npcs, _target_npc_id, _t("ui.god.pick_npc", {}, "Select Cultivator...")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_target_npc_id = str(item.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickEventNpc",
		_ensure_npc_candidates_loaded
	)

	if _event_trigger_mode == "arc":
		_paper_lbl(col_ev, _t("ui.god.arc_family_label", {}, "Arc Family"), 11, Illustrated.GILT)
		var arc_opt := OptionButton.new()
		arc_opt.name = "OptArcFamily"
		var sel_arc_idx: int = 0
		for ai in ARC_FAMILIES.size():
			var fam: String = ARC_FAMILIES[ai]
			arc_opt.add_item(_arc_family_label(fam), ai)
			if fam == _selected_arc_family:
				sel_arc_idx = ai
		arc_opt.select(sel_arc_idx)
		_style_option_btn(arc_opt)
		arc_opt.custom_minimum_size = Vector2(0.0, 32.0)
		arc_opt.item_selected.connect(
			func(idx: int) -> void:
				if idx >= 0 and idx < ARC_FAMILIES.size():
					_selected_arc_family = ARC_FAMILIES[idx]
					_rebuild_active_tab()
		)
		TooltipLayer.set_tip(arc_opt, _t("ui.god.arc_family_label", {}, "Arc Family"))
		col_ev.add_child(arc_opt)

		# Optional Secondary Actor picker (defaults to Auto-select fitting partner).
		if _arc_secondary_actor_id != "" and _arc_secondary_actor_id == _target_npc_id:
			_arc_secondary_actor_id = ""
		var auto_label: String = _t("ui.god.arc_secondary_auto", {}, "Auto-select fitting partner")
		var sec_items: Array[Dictionary] = [{"id": "", "label": auto_label, "search": auto_label}]
		for raw_npc in _cached_npcs:
			if str(raw_npc.get("id", "")) != _target_npc_id:
				sec_items.append(raw_npc)
		var sec_current_lbl: String = (
			auto_label
			if _arc_secondary_actor_id == ""
			else _label_for_id(_cached_npcs, _arc_secondary_actor_id, auto_label)
		)
		_paper_lbl(
			col_ev,
			_t("ui.god.arc_secondary_actor", {}, "Secondary Cultivator (Optional)"),
			11,
			Illustrated.GILT
		)
		_add_picker_selector(
			col_ev,
			_t("ui.god.arc_secondary_actor", {}, "Secondary Cultivator (Optional)"),
			sec_current_lbl,
			sec_items,
			func(item: Dictionary) -> void:
				_arc_secondary_actor_id = str(item.get("id", "")).strip_edges()
				_rebuild_active_tab(),
			"BtnPickArcSecondaryNpc",
			func() -> Array[Dictionary]:
				_ensure_npc_candidates_loaded()
				var out_sec: Array[Dictionary] = [{"id": "", "label": auto_label, "search": auto_label}]
				for raw_npc2 in _cached_npcs:
					if str(raw_npc2.get("id", "")) != _target_npc_id:
						out_sec.append(raw_npc2)
				return out_sec
		)

		var arc_pv_params: Dictionary = {
			"target_id": _target_npc_id,
			"family": _selected_arc_family,
		}
		if _arc_secondary_actor_id != "":
			arc_pv_params["secondary_id"] = _arc_secondary_actor_id
			arc_pv_params["lead_b"] = _arc_secondary_actor_id
		var arc_prev: Dictionary = _safe_preview("trigger_arc", arc_pv_params)
		var arc_ok: bool = bool(arc_prev.get("ok", false))

		# Live Eligibility Badge (painted UiSymbols icon + localized text; zero raw Unicode glyphs).
		var elig_row := HBoxContainer.new()
		elig_row.name = "ArcEligibilityRow"
		elig_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elig_row.add_theme_constant_override(&"separation", 6)
		col_ev.add_child(elig_row)
		var elig_ic := _W.tex_rect(
			elig_row,
			_icon("badge_verdict_yes" if arc_ok else "badge_verdict_no"),
			Vector2(14, 14),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"ArcEligibilityIcon"
		)
		elig_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elig_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var elig_lbl := Label.new()
		elig_lbl.name = "ArcEligibilityLabel"
		elig_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elig_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elig_lbl.add_theme_font_size_override(&"font_size", 11)
		if arc_ok:
			elig_lbl.text = _t("ui.god.arc_eligible", {}, "Eligible")
			elig_lbl.add_theme_color_override(&"font_color", Color("#1F5B2C"))
		else:
			var err_rsn: String = _format_preview_error(arc_prev)
			elig_lbl.text = _t("ui.god.arc_ineligible", {"reason": err_rsn}, "Ineligible: {reason}")
			elig_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		elig_row.add_child(elig_lbl)

		if arc_ok:
			var preview_txt: String = str(arc_prev.get("summary", "")).strip_edges()
			if preview_txt == "":
				preview_txt = _t(
					"ui.god.arc_preview",
					{"name": _npc_name(_target_npc_id), "family": _arc_family_label(_selected_arc_family)},
					"Preview: Seed {family} arc around {name}"
				)
			_paper_lbl(col_ev, preview_txt, 11, Illustrated.GILT)

		var btn_trig_arc := Button.new()
		btn_trig_arc.name = "BtnTriggerEvent"
		btn_trig_arc.text = _t("ui.god.btn_trigger_arc", {}, "Seed Emergent Arc")
		btn_trig_arc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_trig_arc.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn_trig_arc.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_wood_action(btn_trig_arc, "seal_thien_dao", 0.0, 32.0)
		btn_trig_arc.add_theme_constant_override(&"h_separation", 6)
		var cap_sec_id: String = _arc_secondary_actor_id
		btn_trig_arc.pressed.connect(
			func() -> void:
				if _busy or _target_npc_id == "" or not arc_ok:
					return
				var payload: Dictionary = {
					"target_id": _target_npc_id,
					"family": _selected_arc_family,
					"expected_state_revision": _expected_rev(),
				}
				if cap_sec_id != "":
					payload["secondary_id"] = cap_sec_id
					payload["lead_b"] = cap_sec_id
				op_requested.emit("trigger_arc", payload, false)
		)
		_register_mutating_button(
			btn_trig_arc,
			_t("ui.god.trigger_arc_tip", {}, "Seed an emergent narrative arc for this cultivator"),
			_target_npc_id == "" or not arc_ok,
			_format_preview_error(arc_prev) if not arc_ok else ""
		)
		col_ev.add_child(btn_trig_arc)
	else:
		_add_picker_selector(
			col_ev,
			_t("ui.god.pick_event_title", {}, "Choose NPC-Capable Event"),
			_label_for_id(_catalog_events, _selected_event_id, _t("ui.god.pick_event", {}, "Select Event...")),
			_catalog_events,
			func(item: Dictionary) -> void:
				_selected_event_id = str(item.get("id", ""))
				_rebuild_active_tab(),
			"BtnPickEvent",
			_ensure_event_candidates_loaded
		)

		var ev_prev: Dictionary = _safe_preview(
			"trigger_event", {"target_id": _target_npc_id, "event_id": _selected_event_id}
		)
		var ev_ok: bool = bool(ev_prev.get("ok", false))
		if not ev_ok:
			_paper_lbl(col_ev, _format_preview_error(ev_prev), 11, Illustrated.CINNABAR)
		elif str(ev_prev.get("title", ev_prev.get("summary", ""))) != "":
			_paper_lbl(
				col_ev,
				_t(
					"ui.god.event_preview",
					{"name": _npc_name(_target_npc_id), "event": str(ev_prev.get("title", ev_prev.get("summary", _selected_event_id)))},
					"Preview: Fire {event} on {name}"
				),
				11,
				Illustrated.GILT
			)

		var btn_trig_ev := Button.new()
		btn_trig_ev.name = "BtnTriggerEvent"
		btn_trig_ev.text = _t("ui.god.btn_trigger_event", {}, "Trigger Event")
		btn_trig_ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_trig_ev.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn_trig_ev.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_wood_action(btn_trig_ev, "seal_thien_dao", 0.0, 32.0)
		btn_trig_ev.add_theme_constant_override(&"h_separation", 6)
		btn_trig_ev.pressed.connect(
			func() -> void:
				if _busy or _target_npc_id == "" or _selected_event_id == "" or not ev_ok:
					return
				op_requested.emit(
					"trigger_event",
					{
						"target_id": _target_npc_id,
						"event_id": _selected_event_id,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
		)
		_register_mutating_button(
			btn_trig_ev,
			_t("ui.god.trigger_event_tip", {}, "Trigger the selected NPC-capable event template"),
			_target_npc_id == "" or _selected_event_id == "" or not ev_ok,
			_format_preview_error(ev_prev) if not ev_ok else ""
		)
		col_ev.add_child(btn_trig_ev)

func _build_weave_seeds_body(col_seeds: VBoxContainer) -> void:

	for seed_def in _catalog_story_seeds:
		var sid: String = str(seed_def.get("id", ""))
		var title_k: String = str(seed_def.get("title_key", ""))
		var desc_k: String = str(seed_def.get("desc_key", ""))
		var l_cur: Loc = _loc()
		var stitle: String = (
			_t(title_k, {}, str(seed_def.get("title_fb", seed_def.get("name", sid))))
			if (l_cur != null and title_k != "" and l_cur.has_key(title_k))
			else _om(sid, "name", {}, str(seed_def.get("title_fb", seed_def.get("name", sid))))
		)
		var sdesc: String = (
			_t(desc_k, {}, str(seed_def.get("desc_fb", seed_def.get("desc", ""))))
			if (l_cur != null and desc_k != "" and l_cur.has_key(desc_k))
			else _om(sid, "desc", {}, str(seed_def.get("desc_fb", seed_def.get("desc", ""))))
		)
		var is_cin: bool = bool(seed_def.get("is_cinnabar", false))
		var resolved: Dictionary = _compose_story_seed(seed_def)
		var steps: Array = Array(resolved.get("steps", []))
		var preview_line: String = str(resolved.get("preview", ""))
		var seed_ready: bool = bool(resolved.get("ok", false)) and not steps.is_empty()
		var disabled_reason: String = str(resolved.get("disabled_reason", ""))

		var scard := _make_paper_box(col_seeds, "Seed_" + sid)
		_paper_lbl(scard, stitle, 12, Illustrated.INK)
		if sdesc != "":
			_paper_lbl(scard, sdesc, 11, Color("#4D3D2B"))
		if preview_line != "":
			_paper_lbl(scard, preview_line, 11, Illustrated.GILT)
		if not seed_ready and disabled_reason != "":
			var dis_lbl := _paper_lbl(scard, disabled_reason, 11, RosewoodTheme.semantic_bad_paper())
			dis_lbl.name = "LblSeedDisabled_" + sid

		var sbtn := Button.new()
		sbtn.name = "BtnSeed_" + sid
		sbtn.text = _t("ui.god.btn_arm_seed", {}, "Prepare Story Seed...")
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_wood_action(sbtn, "seal_thien_dao", 0.0, 30.0)
		var cap_sid: String = sid
		var cap_steps: Array = steps
		var cap_cin: bool = is_cin
		var cap_title: String = stitle
		var cap_prev: String = preview_line
		var cap_ready: bool = seed_ready
		sbtn.pressed.connect(
			func() -> void:
				if _busy or not cap_ready or cap_steps.is_empty():
					return
				_selected_seed_id = cap_sid
				var seed_lines: Array[String] = [
					cap_prev,
					_t(
						"ui.god.confirm_seed_steps",
						{"n": cap_steps.size()},
						"Executes {n} composed divine decrees in order."
					),
				]
				var has_shatter_step: bool = cap_sid == "shatter_the_hegemon"
				if not has_shatter_step:
					for raw_st in cap_steps:
						if raw_st is Dictionary and str((raw_st as Dictionary).get("op", "")) == "shatter_sect":
							has_shatter_step = true
							break
				if has_shatter_step:
					var sh_cd_line: String = _shatter_checkpoint_note_line(true)
					if sh_cd_line != "":
						seed_lines.append(sh_cd_line)
				_armed_confirm = {
					"key": "story_seed_" + cap_sid,
					"title": cap_title,
					"lines": seed_lines,
					"confirm_label": _t("ui.god.btn_enact_seed", {}, "Enact Story Seed"),
					"is_cinnabar": cap_cin,
				}
				_rebuild_active_tab()
		)
		_register_mutating_button(
			sbtn,
			_t("ui.god.seed_tip", {"title": stitle}, "Preview and confirm {title}"),
			not seed_ready,
			disabled_reason if disabled_reason != "" else _t("ui.god.reason.seed_targets_missing", {}, "Required cultivators or sects are unavailable.")
		)
		scard.add_child(sbtn)

		_render_inline_confirm(
			scard,
			"story_seed_" + sid,
			func() -> void:
				story_seed_requested.emit(cap_sid, cap_steps.duplicate(true), cap_cin)
		)


func _pick_story_seed_primary_npc(sid: String) -> String:
	if sid == "awaken_rival_prodigies":
		if _fighter_a_id != "":
			return _fighter_a_id
		if _target_npc_id != "":
			return _target_npc_id
		return str(_cached_npcs[0].get("id", "")).strip_edges() if not _cached_npcs.is_empty() else ""
	if sid == "anoint_underdog":
		var best_id: String = ""
		var best_r: int = 999
		var best_st: int = 999
		for npc in _cached_npcs:
			var cid: String = str(npc.get("id", "")).strip_edges()
			if cid == "":
				continue
			var r_v: int = int(npc.get("realm_index", -1))
			if r_v < 0:
				continue
			var st_v: int = maxi(0, int(npc.get("stage", 0)))
			if best_id == "" or r_v < best_r or (r_v == best_r and st_v < best_st):
				best_id = cid
				best_r = r_v
				best_st = st_v
		if best_id != "":
			return best_id
		if _target_npc_id != "":
			return _target_npc_id
		return str(_cached_npcs[0].get("id", "")).strip_edges() if not _cached_npcs.is_empty() else ""
	if sid == "heavenly_tribulation_storm":
		if _session != null and not _busy:
			if _target_npc_id != "":
				var pv_t: Dictionary = _safe_preview("trigger_tribulation", {"target_id": _target_npc_id})
				if bool(pv_t.get("ok", false)):
					return _target_npc_id
			var checked: int = 0
			for npc in _cached_npcs:
				if checked >= 16:
					break
				var cid: String = str(npc.get("id", "")).strip_edges()
				if cid == "" or cid == _target_npc_id:
					continue
				checked += 1
				var pv_c: Dictionary = _safe_preview("trigger_tribulation", {"target_id": cid})
				if bool(pv_c.get("ok", false)):
					return cid
		var peak_id: String = ""
		var peak_r: int = -1
		var peak_st: int = -1
		for npc in _cached_npcs:
			var cid: String = str(npc.get("id", "")).strip_edges()
			if cid == "":
				continue
			var r_v: int = int(npc.get("realm_index", -1))
			var st_v: int = maxi(0, int(npc.get("stage", 0)))
			if peak_id == "" or r_v > peak_r or (r_v == peak_r and st_v > peak_st):
				peak_id = cid
				peak_r = r_v
				peak_st = st_v
		if peak_id != "":
			return peak_id
		if _target_npc_id != "":
			return _target_npc_id
		return str(_cached_npcs[0].get("id", "")).strip_edges() if not _cached_npcs.is_empty() else ""
	if _target_npc_id != "":
		return _target_npc_id
	return str(_cached_npcs[0].get("id", "")).strip_edges() if not _cached_npcs.is_empty() else ""


func _pick_auto_tier_technique(target_realm: int) -> String:
	var want_tier: int = clampi(target_realm, 0, 3)
	for t in _catalog_techs:
		var tid: String = str(t.get("id", "")).strip_edges()
		if tid != "" and int(t.get("tier", -1)) == want_tier:
			return tid
	var best_id: String = ""
	var best_diff: int = 999
	for t in _catalog_techs:
		var tid: String = str(t.get("id", "")).strip_edges()
		if tid == "":
			continue
		var diff: int = absi(int(t.get("tier", 0)) - want_tier)
		if best_id == "" or diff < best_diff:
			best_id = tid
			best_diff = diff
	if best_id != "":
		return best_id
	return _selected_tech_id


func _format_story_seed_preview_copy(sid: String, bindings: Dictionary) -> String:
	var primary_npc: String = str(bindings.get("$primary_npc", "")).strip_edges()
	var secondary_npc: String = str(bindings.get("$secondary_npc", "")).strip_edges()
	var primary_sect: String = str(bindings.get("$primary_sect", "")).strip_edges()
	var secondary_sect: String = str(bindings.get("$secondary_sect", "")).strip_edges()
	var hegemon_sect: String = str(bindings.get("$hegemon_sect", primary_sect)).strip_edges()
	var coal_a: String = str(bindings.get("$coalition_sect_a", secondary_sect)).strip_edges()
	var coal_b: String = str(bindings.get("$coalition_sect_b", "")).strip_edges()
	var primary_place: String = str(bindings.get("$primary_place", "")).strip_edges()
	var frontier_place: String = str(bindings.get("$frontier_place", primary_place)).strip_edges()
	var contested_place: String = str(bindings.get("$contested_place", primary_place)).strip_edges()
	var primary_place_region: String = str(bindings.get("$primary_place_region", "")).strip_edges()

	match sid:
		"anoint_underdog":
			if primary_npc != "":
				return _t(
					"ui.god.seed_prev.underdog",
					{"name": _npc_name(primary_npc)},
					"Target: {name} (+50,000 Spirit Stones, Breakthrough, Technique)"
				)
		"spark_great_war", "spark_great_sect_war":
			if primary_sect != "" and secondary_sect != "":
				return _t(
					"ui.god.seed_prev.sect_war",
					{"a": _sect_name(primary_sect), "b": _sect_name(secondary_sect)},
					"Sects: {a} vs {b} (War + 100,000 Spirit Stones War Chests)"
				)
		"awaken_rival_prodigies":
			if primary_npc != "" and secondary_npc != "":
				return _t(
					"ui.god.seed_prev.rivals",
					{"a": _npc_name(primary_npc), "b": _npc_name(secondary_npc)},
					"Rivals: {a} & {b} (+1 Stage, Rival Tie, Converge)"
				)
		"ancient_relic_awakening":
			if primary_place != "" and primary_npc != "":
				return _t(
					"ui.god.seed_prev.relic",
					{"place": _place_name(primary_place), "name": _npc_name(primary_npc)},
					"Site: {place} (3.0x Qi, Secret Realm) · Seeker: {name}"
				)
		"heavenly_tribulation_storm":
			if primary_npc != "" and primary_place != "":
				return _t(
					"ui.god.seed_prev.trib",
					{"name": _npc_name(primary_npc), "place": _place_name(primary_place)},
					"Target: {name} at {place} (2.5x Qi, Restore Vitality + Heavenly Tribulation)"
				)
		"spark_coalition":
			if coal_a != "" and hegemon_sect != "":
				var coal_lbl: String = (
					"%s & %s" % [_sect_name(coal_a), _sect_name(coal_b)]
					if (coal_b != "" and coal_b != coal_a)
					else _sect_name(coal_a)
				)
				return _om(
					"seed_prev_spark_coalition",
					"text",
					{"a": coal_lbl, "b": _sect_name(hegemon_sect)},
					"Coalition: {a} rally against {b} (Grand Coalition War)"
				)
		"rise_of_new_dynasty":
			if frontier_place != "":
				return _om(
					"seed_prev_rise_of_new_dynasty",
					"text",
					{"place": _place_name(frontier_place)},
					"Forge a new founder at {place}, establish a new sect & bless their dynasty"
				)
		"shatter_the_hegemon":
			if hegemon_sect != "":
				return _om(
					"seed_prev_shatter_the_hegemon",
					"text",
					{"sect": _sect_name(hegemon_sect)},
					"Shatter {sect} into permanent ruins"
				)
		"relic_bloodbath":
			if contested_place != "" and primary_npc != "" and secondary_npc != "":
				return _om(
					"seed_prev_relic_bloodbath",
					"text",
					{
						"place": _place_name(contested_place),
						"a": _npc_name(primary_npc),
						"b": _npc_name(secondary_npc),
					},
					"Relic Lure at {place} · Contenders: {a} & {b}"
				)
		"age_of_cataclysm":
			var reg_lbl: String = _label_for_id(
				_cached_regions,
				primary_place_region,
				_place_name(primary_place)
			)
			return _om(
				"seed_prev_age_of_cataclysm",
				"text",
				{"region": reg_lbl},
				"Rules: Cataclysmic Chaos + Beast Tide in {region}"
			)
	return ""


func _compose_story_seed(seed_def: Dictionary) -> Dictionary:
	var sid: String = str(seed_def.get("id", "")).strip_edges()
	if _session != null and not _busy:
		var overrides: Dictionary = get_story_seed_overrides(sid)
		var pv: Dictionary = _session.story_seed_preview(sid, overrides)
		if not pv.is_empty():
			var steps_pv: Array = Array(pv.get("steps", []))
			var bindings_pv: Dictionary = (
				pv.get("bindings", {}) as Dictionary if pv.get("bindings", null) is Dictionary else {}
			)
			var ok_pv: bool = bool(pv.get("ok", false)) and not steps_pv.is_empty()
			var prev_txt: String = _format_story_seed_preview_copy(sid, bindings_pv)
			var dis_txt: String = "" if ok_pv else _format_preview_error(pv)
			return {
				"ok": ok_pv,
				"steps": steps_pv,
				"bindings": bindings_pv,
				"preview": prev_txt,
				"disabled_reason": dis_txt,
				"raw_preview": pv,
			}
	return {
		"ok": false,
		"steps": [],
		"bindings": {},
		"preview": "",
		"disabled_reason": _t("ui.god.reason.preview_unavailable", {}, "Preview unavailable right now."),
	}


# ------------------------------------------------------------------------------
# TAB 2: WORLD
# ------------------------------------------------------------------------------

func _build_tab_world() -> void:
	# --- Foldable 1 (folded = false): Land Spirit Qi ---
	var fc_qi := FoldableContainer.new()
	_body_col.add_child(fc_qi)
	var col_qi := _style_foldable(
		fc_qi, "world_qi", _t("ui.god.sec_land_qi", {}, "Land Spirit Qi")
	)
	if not fc_qi.folded:
		_build_world_qi_body(col_qi)

	# --- Foldable 2 (folded = true): World Cycles & Crises ---
	var fc_cyc := FoldableContainer.new()
	_body_col.add_child(fc_cyc)
	var col_cyc := _style_foldable(
		fc_cyc, "world_cycles", _t("ui.god.sec_cycles", {}, "World Cycles & Crises")
	)
	if not fc_cyc.folded:
		_build_world_cycles_body(col_cyc)

	# --- Foldable 3 (folded = true): Sect Geopolitics & Treasury ---
	var fc_sects := FoldableContainer.new()
	_body_col.add_child(fc_sects)
	var col_sects := _style_foldable(
		fc_sects, "world_sects", _t("ui.god.sec_sects", {}, "Sect Geopolitics & Treasury")
	)
	if not fc_sects.folded:
		_build_world_sects_body(col_sects)


func _build_world_qi_body(col_qi: VBoxContainer) -> void:

	var qi_place_row := HBoxContainer.new()
	qi_place_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qi_place_row.add_theme_constant_override(&"separation", 4)
	col_qi.add_child(qi_place_row)

	_add_picker_selector(
		qi_place_row,
		_t("ui.god.pick_place_title", {}, "Choose Named Place"),
		_label_for_id(_cached_places, _target_place_id, _t("ui.god.pick_place", {}, "Select Place...")),
		_cached_places,
		func(item: Dictionary) -> void:
			_target_place_id = str(item.get("id", ""))
			_qi_mult = clampf(float(item.get("qi_mult_divine", 1.0)), 0.25, 5.0)
			_rebuild_active_tab(),
		"BtnPickQiPlace"
	)

	var btn_qi_map := Button.new()
	btn_qi_map.name = "BtnPickQiMap"
	btn_qi_map.text = ""
	_style_wood_action(btn_qi_map, "badge_observer_eye", 32.0, 32.0)
	btn_qi_map.pressed.connect(func() -> void: pick_on_map_requested.emit("place"))
	TooltipLayer.set_tip(btn_qi_map, _t("ui.god.pick_place_map_tip", {}, "Pick place on map"))
	qi_place_row.add_child(btn_qi_map)

	var qi_min: float = float(_interventions_cfg.get("qi_mult_min", 0.25))
	var qi_max: float = float(_interventions_cfg.get("qi_mult_max", 5.0))
	_qi_mult = clampf(_qi_mult, qi_min, qi_max)

	var slider_row := HBoxContainer.new()
	slider_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider_row.add_theme_constant_override(&"separation", 6)
	col_qi.add_child(slider_row)

	var qi_slider := HSlider.new()
	qi_slider.name = "SliderQiMult"
	qi_slider.min_value = qi_min
	qi_slider.max_value = qi_max
	qi_slider.step = 0.05
	qi_slider.value = _qi_mult
	qi_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qi_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qi_slider.focus_mode = Control.FOCUS_ALL
	slider_row.add_child(qi_slider)

	var qi_spin := SpinBox.new()
	qi_spin.name = "SpinQiMult"
	qi_spin.min_value = qi_min
	qi_spin.max_value = qi_max
	qi_spin.step = 0.05
	qi_spin.value = _qi_mult
	qi_spin.suffix = "×"
	_style_spinbox(qi_spin)
	qi_spin.size_flags_horizontal = Control.SIZE_SHRINK_END
	qi_spin.custom_minimum_size = Vector2(82.0, 30.0)
	slider_row.add_child(qi_spin)

	var qi_prev_lbl := _paper_lbl(col_qi, "", 11, Illustrated.GILT)
	var land_d: Dictionary = (
		GameQuery.place_land_details(_session, _target_place_id)
		if (_session != null and not _busy and _target_place_id != "")
		else {}
	)
	var update_qi_preview := func() -> void:
		var base_d: float = float(land_d.get("density_base", 1.0))
		var cur_d: float = float(land_d.get("density", base_d))
		var gm_p: Dictionary = _safe_preview(
			"shift_land_qi", {"place_id": _target_place_id, "qi_mult_divine": _qi_mult}
		)
		if not bool(gm_p.get("ok", false)):
			qi_prev_lbl.text = _format_preview_error(gm_p)
			qi_prev_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			return
		qi_prev_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		var new_base: float = float(gm_p.get("after_density", base_d))
		var stacked_after: float = float(gm_p.get("after_stacked_density", new_base))
		var cap_lifted: bool = bool(gm_p.get("cap_lifted", gm_p.get("settled_cap_lifted", _qi_mult > 1.0)))
		var is_reset_pv: bool = bool(gm_p.get("reset", is_equal_approx(_qi_mult, 1.0)))
		var cap_note: String = ""
		if cap_lifted:
			cap_note = " · " + _t("ui.god.qi_cap_lifted", {}, "Settlement cap lifted")
		elif is_reset_pv:
			cap_note = " · " + _t("ui.god.qi_cap_default", {}, "Restores natural baseline & cap")
		var main_line: String = _t(
			"ui.god.qi_preview",
			{
				"base": "%.2f" % base_d,
				"cur": "%.2f" % cur_d,
				"mult": "%.2f" % _qi_mult,
				"after": "%.2f" % new_base,
				"eff": "%.2f" % new_base,
				"stacked": "%.2f" % stacked_after,
				"cap_note": cap_note,
			},
			"Base {base} × {mult} → {eff} (effective with works: {stacked})"
		)
		var scope_note: String = _t(
			"ui.god.qi_scope_note",
			{},
			"Affects cultivation density & settled production."
		)
		qi_prev_lbl.text = main_line + cap_note + "\n" + scope_note
	update_qi_preview.call()

	var syncing_qi: Array[bool] = [false]
	qi_slider.value_changed.connect(
		func(v: float) -> void:
			if syncing_qi[0]:
				return
			syncing_qi[0] = true
			_qi_mult = snappedf(clampf(v, qi_min, qi_max), 0.05)
			qi_spin.value = _qi_mult
			syncing_qi[0] = false
			update_qi_preview.call()
	)
	qi_spin.value_changed.connect(
		func(v: float) -> void:
			if syncing_qi[0]:
				return
			syncing_qi[0] = true
			_qi_mult = snappedf(clampf(v, qi_min, qi_max), 0.05)
			qi_slider.value = _qi_mult
			syncing_qi[0] = false
			update_qi_preview.call()
	)

	var qi_btns := HBoxContainer.new()
	qi_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qi_btns.add_theme_constant_override(&"separation", 6)
	col_qi.add_child(qi_btns)

	var btn_qi_reset := Button.new()
	btn_qi_reset.name = "BtnResetQi"
	btn_qi_reset.text = _t("ui.god.btn_reset_qi", {}, "Reset to 1.0x")
	btn_qi_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_qi_reset, "", 0.0, 32.0)
	btn_qi_reset.pressed.connect(
		func() -> void:
			if _busy or _target_place_id == "":
				return
			_qi_mult = 1.0
			op_requested.emit(
				"shift_land_qi",
				{
					"place_id": _target_place_id,
					"qi_mult_divine": 1.0,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_qi_reset,
		_t("ui.god.reset_qi_tip", {}, "Erase divine multiplier and restore natural Spirit Qi & settlement cap"),
		_target_place_id == ""
	)
	qi_btns.add_child(btn_qi_reset)

	var btn_qi_apply := Button.new()
	btn_qi_apply.name = "BtnApplyQi"
	btn_qi_apply.text = _t("ui.common.apply", {}, "Apply")
	btn_qi_apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_qi_apply, "", 0.0, 32.0)
	btn_qi_apply.pressed.connect(
		func() -> void:
			if _busy or _target_place_id == "":
				return
			op_requested.emit(
				"shift_land_qi",
				{
					"place_id": _target_place_id,
					"qi_mult_divine": _qi_mult,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_qi_apply,
		_t("ui.god.apply_qi_tip", {}, "Apply divine Spirit Qi multiplier to the selected place"),
		_target_place_id == ""
	)
	qi_btns.add_child(btn_qi_apply)

func _build_world_cycles_body(col_cyc: VBoxContainer) -> void:

	var cyc_opt := OptionButton.new()
	cyc_opt.name = "OptWorldCycle"
	var sel_cyc_idx: int = 0
	for i in WORLD_CYCLES.size():
		var cid: String = WORLD_CYCLES[i]
		cyc_opt.add_item(_cycle_label(cid), i)
		if cid == _selected_cycle_id:
			sel_cyc_idx = i
	cyc_opt.select(sel_cyc_idx)
	_style_option_btn(cyc_opt)
	cyc_opt.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < WORLD_CYCLES.size():
				_selected_cycle_id = WORLD_CYCLES[idx]
				_armed_confirm.clear()
				_rebuild_active_tab()
	)
	col_cyc.add_child(cyc_opt)

	var reg_opt := OptionButton.new()
	reg_opt.name = "OptCycleRegion"
	reg_opt.add_item(_t("ui.god.region_auto", {}, "Region: Auto / Continent"), 0)
	var sel_reg_idx: int = 0
	for i in _cached_regions.size():
		var rg: Dictionary = _cached_regions[i]
		reg_opt.add_item(str(rg.get("label", rg.get("id", ""))), i + 1)
		if str(rg.get("id", "")) == _selected_region_id:
			sel_reg_idx = i + 1
	reg_opt.select(sel_reg_idx)
	_style_option_btn(reg_opt)
	reg_opt.item_selected.connect(
		func(idx: int) -> void:
			if idx <= 0:
				_selected_region_id = ""
			elif idx - 1 < _cached_regions.size():
				_selected_region_id = str(_cached_regions[idx - 1].get("id", ""))
	)
	col_cyc.add_child(reg_opt)

	var cyc_is_cin: bool = _selected_cycle_id in CINNABAR_CYCLES
	var btn_crisis := Button.new()
	btn_crisis.name = "BtnTriggerCrisis"
	var l_cyc: Loc = _loc()
	if cyc_is_cin:
		btn_crisis.text = (
			l_cyc.t("ui.god.btn_trigger_cycle_crisis")
			if (l_cyc != null and l_cyc.has_key("ui.god.btn_trigger_cycle_crisis"))
			else _t("ui.god.btn_unleash_crisis", {}, "Trigger Crisis...")
		)
	else:
		btn_crisis.text = _t("ui.god.btn_trigger_cycle", {}, "Trigger Cycle")
	btn_crisis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_crisis, "badge_cat_era", 0.0, 32.0)
	btn_crisis.pressed.connect(
		func() -> void:
			if _busy:
				return
			if cyc_is_cin:
				_armed_confirm = {
					"key": "trigger_world_cycle",
					"title": _t("ui.god.confirm_crisis_title", {}, "Unleash Catastrophe"),
					"lines": [
						_t(
							"ui.god.confirm_crisis_body",
							{"cycle": _cycle_label(_selected_cycle_id)},
							"Unleash {cycle} upon the continent? Casualties and regional upheaval may follow."
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_crisis", {}, "Unleash Crisis"),
					"is_cinnabar": true,
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"trigger_world_cycle",
					{
						"cycle_id": _selected_cycle_id,
						"region_id": _selected_region_id,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_crisis,
		_t("ui.god.trigger_cycle_tip", {}, "Trigger the selected continental world cycle or crisis")
	)
	col_cyc.add_child(btn_crisis)

	_render_inline_confirm(
		col_cyc,
		"trigger_world_cycle",
		func() -> void:
			op_requested.emit(
				"trigger_world_cycle",
				{
					"cycle_id": _selected_cycle_id,
					"region_id": _selected_region_id,
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)

func _build_world_sects_body(col_sects: VBoxContainer) -> void:

	_add_picker_selector(
		col_sects,
		_t("ui.god.pick_sect_a", {}, "Choose Sect A"),
		"A: " + _label_for_id(_cached_sects, _sect_a_id, _t("ui.god.select_sect_a", {}, "Select Sect A")),
		_cached_sects,
		func(item: Dictionary) -> void:
			var next_sa: String = str(item.get("id", ""))
			if next_sa != _sect_a_id:
				_sect_a_id = next_sa
				_sect_successor_id = ""
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickSectA"
	)

	_add_picker_selector(
		col_sects,
		_t("ui.god.pick_sect_b", {}, "Choose Sect B"),
		"B: " + _label_for_id(_cached_sects, _sect_b_id, _t("ui.god.select_sect_b", {}, "Select Sect B")),
		_cached_sects,
		func(item: Dictionary) -> void:
			_sect_b_id = str(item.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickSectB"
	)

	var rel_opt := OptionButton.new()
	rel_opt.name = "OptSectRelation"
	var sel_rel_idx: int = 0
	for i in SECT_RELATIONS.size():
		var rel_s: String = SECT_RELATIONS[i]
		rel_opt.add_item(_sect_relation_label(rel_s), i)
		if rel_s == _sect_relation:
			sel_rel_idx = i
	rel_opt.select(sel_rel_idx)
	_style_option_btn(rel_opt)
	rel_opt.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < SECT_RELATIONS.size():
				_sect_relation = SECT_RELATIONS[idx]
				_armed_confirm.clear()
				_rebuild_active_tab()
	)
	col_sects.add_child(rel_opt)

	var pair_sects_ok: bool = _sect_a_id != "" and _sect_b_id != "" and _sect_a_id != _sect_b_id
	var rel_is_war: bool = _sect_relation == "war"
	var btn_set_rel := Button.new()
	btn_set_rel.name = "BtnSetRelation"
	btn_set_rel.text = (
		_t("ui.god.btn_declare_war", {}, "Declare Sect War...")
		if rel_is_war
		else _t("ui.god.btn_set_relation", {}, "Set Relation")
	)
	btn_set_rel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_set_rel, "badge_war_banner", 0.0, 32.0)
	btn_set_rel.pressed.connect(
		func() -> void:
			if _busy or not pair_sects_ok:
				return
			if rel_is_war:
				_armed_confirm = {
					"key": "sect_war",
					"title": _t("ui.god.confirm_war_title", {}, "Declare Sect War"),
					"lines": [
						_t(
							"ui.god.confirm_war_body",
							{"a": _sect_name(_sect_a_id), "b": _sect_name(_sect_b_id)},
							"Ignite open war between {a} and {b}?"
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_war", {}, "Declare War"),
					"is_cinnabar": true,
				}
				_rebuild_active_tab()
			else:
				op_requested.emit(
					"edit_sect_politics",
					{
						"action": "set_relation",
						"sect_id": _sect_a_id,
						"other_sect_id": _sect_b_id,
						"relation": _sect_relation,
						"expected_state_revision": _expected_rev(),
					},
					false
				)
	)
	_register_mutating_button(
		btn_set_rel,
		_t("ui.god.set_rel_tip", {}, "Change diplomatic relation between Sect A and Sect B"),
		not pair_sects_ok
	)
	col_sects.add_child(btn_set_rel)

	_render_inline_confirm(
		col_sects,
		"sect_war",
		func() -> void:
			op_requested.emit(
				"edit_sect_politics",
				{
					"action": "set_relation",
					"sect_id": _sect_a_id,
					"other_sect_id": _sect_b_id,
					"relation": "war",
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)

	_W.rule(col_sects, Color(Illustrated.SEPIA, 0.45))

	# Vassal Loyalty 0..100 slider + Set Loyalty
	var loy_lbl := _paper_lbl(
		col_sects,
		_t("ui.god.vassal_loyalty", {"val": _vassal_loyalty}, "Vassal Loyalty: {val} / 100"),
		12,
		Illustrated.INK
	)
	var loy_slider := HSlider.new()
	loy_slider.name = "SliderVassalLoyalty"
	loy_slider.min_value = 0
	loy_slider.max_value = 100
	loy_slider.step = 1
	loy_slider.value = _vassal_loyalty
	loy_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loy_slider.focus_mode = Control.FOCUS_ALL
	loy_slider.value_changed.connect(
		func(v: float) -> void:
			_vassal_loyalty = clampi(int(round(v)), 0, 100)
			loy_lbl.text = _t(
				"ui.god.vassal_loyalty", {"val": _vassal_loyalty}, "Vassal Loyalty: {val} / 100"
			)
	)
	col_sects.add_child(loy_slider)

	var btn_loy := Button.new()
	btn_loy.name = "BtnSetLoyalty"
	btn_loy.text = _t("ui.god.btn_set_loyalty", {}, "Set Loyalty")
	btn_loy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_loy, "", 0.0, 30.0)
	btn_loy.pressed.connect(
		func() -> void:
			if _busy or _sect_a_id == "":
				return
			op_requested.emit(
				"edit_sect_politics",
				{
					"action": "set_vassal_loyalty",
					"sect_id": _sect_a_id,
					"loyalty": _vassal_loyalty,
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_loy,
		_t("ui.god.set_loy_tip", {}, "Set Sect A's vassal loyalty (0..100)"),
		_sect_a_id == ""
	)
	col_sects.add_child(btn_loy)

	# Optional kingmaker heir picker for Force Succession (Auto or living member of Sect A)
	var succ_cands: Array[Dictionary] = _sect_member_candidates(_sect_a_id)
	var cur_succ_txt: String = _label_for_id(
		succ_cands,
		_sect_successor_id,
		_t("ui.god.successor_auto", {}, "Auto (Heir / Senior Elder)")
	)
	_add_picker_selector(
		col_sects,
		_t("ui.god.pick_successor_title", {}, "Optional Successor (Sect A)"),
		_t("ui.god.successor_prefix", {"name": cur_succ_txt}, "Heir: {name}"),
		succ_cands,
		func(item: Dictionary) -> void:
			_sect_successor_id = str(item.get("id", "")).strip_edges()
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickSuccessor"
	)

	var pol_row := VBoxContainer.new()
	pol_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pol_row.add_theme_constant_override(&"separation", 6)
	col_sects.add_child(pol_row)

	var btn_rebel := Button.new()
	btn_rebel.name = "BtnForceRebellion"
	btn_rebel.text = _t("ui.god.btn_force_rebellion", {}, "Force Rebellion")
	btn_rebel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_rebel, "", 0.0, 30.0, false)
	btn_rebel.pressed.connect(
		func() -> void:
			if _busy or _sect_a_id == "":
				return
			_armed_confirm = {
				"key": "force_rebellion",
				"title": _t("ui.god.confirm_rebel_title", {}, "Force Vassal Rebellion"),
				"lines": [
					_t(
						"ui.god.confirm_rebel_body",
						{"sect": _sect_name(_sect_a_id)},
						"Spark an immediate vassal rebellion by {sect} against its liege?"
					)
				],
				"confirm_label": _t("ui.god.btn_confirm_rebel", {}, "Force Rebellion"),
				"is_cinnabar": true,
			}
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_rebel,
		_t("ui.god.rebel_tip", {}, "Trigger vassal rebellion for Sect A"),
		_sect_a_id == ""
	)
	pol_row.add_child(btn_rebel)

	var btn_succ := Button.new()
	btn_succ.name = "BtnForceSuccession"
	btn_succ.text = _t("ui.god.btn_force_succession", {}, "Force Succession")
	btn_succ.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_succ, "", 0.0, 30.0, false)
	btn_succ.pressed.connect(
		func() -> void:
			if _busy or _sect_a_id == "":
				return
			var succ_note: String = (
				_t(
					"ui.god.confirm_succ_heir_body",
					{"sect": _sect_name(_sect_a_id), "heir": _npc_name(_sect_successor_id)},
					"Install {heir} as the new Sect Master of {sect}?"
				)
				if _sect_successor_id != ""
				else _t(
					"ui.god.confirm_succ_body",
					{"sect": _sect_name(_sect_a_id)},
					"Force immediate Sect Master succession inside {sect}?"
				)
			)
			_armed_confirm = {
				"key": "force_succession",
				"title": _t("ui.god.confirm_succ_title", {}, "Force Sect Master Succession"),
				"lines": [succ_note],
				"confirm_label": _t("ui.god.btn_confirm_succ", {}, "Force Succession"),
				"is_cinnabar": true,
			}
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_succ,
		_t("ui.god.succ_tip", {}, "Trigger Sect Master succession for Sect A"),
		_sect_a_id == ""
	)
	pol_row.add_child(btn_succ)

	_render_inline_confirm(
		col_sects,
		"force_rebellion",
		func() -> void:
			op_requested.emit(
				"edit_sect_politics",
				{
					"action": "force_rebellion",
					"sect_id": _sect_a_id,
					"expected_state_revision": _expected_rev(),
				},
				true
			)
	)
	_render_inline_confirm(
		col_sects,
		"force_succession",
		func() -> void:
			var succ_params := {
				"action": "force_succession",
				"sect_id": _sect_a_id,
				"expected_state_revision": _expected_rev(),
			}
			if _sect_successor_id != "":
				succ_params["successor_id"] = _sect_successor_id
			op_requested.emit("edit_sect_politics", succ_params, true)
	)

	_W.rule(col_sects, Color(Illustrated.SEPIA, 0.45))

	# Sect Treasury Grant / Drain (1..1,000,000)
	var cur_treas: int = 0
	for s_it in _cached_sects:
		if str(s_it.get("id", "")) == _sect_a_id:
			cur_treas = int(s_it.get("treasury", 0))
			break
	var max_lt: int = int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))
	_paper_lbl(
		col_sects,
		_t(
			"ui.god.sect_treasury_lbl",
			{"sect": _sect_name(_sect_a_id), "lt": _W.fmt_int(cur_treas, _loc())},
			"{sect} Treasury: {lt} Spirit Stones"
		),
		12,
		Illustrated.INK
	)

	var sp_treas := SpinBox.new()
	sp_treas.name = "SpinSectTreasury"
	sp_treas.min_value = 1
	sp_treas.max_value = max_lt
	sp_treas.step = 1000
	sp_treas.rounded = true
	sp_treas.value = clampi(_sect_treasury_amount, 1, max_lt)
	_style_spinbox(sp_treas)
	sp_treas.value_changed.connect(
		func(v: float) -> void:
			_sect_treasury_amount = clampi(int(round(v)), 1, max_lt)
	)
	col_sects.add_child(sp_treas)

	var treas_btns := HBoxContainer.new()
	treas_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treas_btns.add_theme_constant_override(&"separation", 6)
	col_sects.add_child(treas_btns)

	var btn_t_grant := Button.new()
	btn_t_grant.name = "BtnGrantTreasury"
	btn_t_grant.text = _t("ui.god.btn_grant", {}, "+ Grant")
	btn_t_grant.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_t_grant, "", 0.0, 30.0)
	btn_t_grant.pressed.connect(
		func() -> void:
			if _busy or _sect_a_id == "":
				return
			op_requested.emit(
				"edit_sect_treasury",
				{
					"sect_id": _sect_a_id,
					"mode": "grant",
					"amount": clampi(_sect_treasury_amount, 1, max_lt),
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_t_grant,
		_t("ui.god.grant_treasury_tip", {}, "Grant Spirit Stones to Sect A's treasury"),
		_sect_a_id == ""
	)
	treas_btns.add_child(btn_t_grant)

	var btn_t_drain := Button.new()
	btn_t_drain.name = "BtnDrainTreasury"
	btn_t_drain.text = _t("ui.god.btn_drain", {}, "- Drain")
	btn_t_drain.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_t_drain, "", 0.0, 30.0)
	btn_t_drain.pressed.connect(
		func() -> void:
			if _busy or _sect_a_id == "":
				return
			op_requested.emit(
				"edit_sect_treasury",
				{
					"sect_id": _sect_a_id,
					"mode": "drain",
					"amount": clampi(_sect_treasury_amount, 1, max_lt),
					"expected_state_revision": _expected_rev(),
				},
				false
			)
	)
	_register_mutating_button(
		btn_t_drain,
		_t("ui.god.drain_treasury_tip", {}, "Drain Spirit Stones from Sect A's treasury"),
		_sect_a_id == ""
	)
	treas_btns.add_child(btn_t_drain)


# ------------------------------------------------------------------------------
# TAB 3: INCARNATE
# ------------------------------------------------------------------------------

func _build_tab_incarnate() -> void:
	var pick_panel := PanelContainer.new()
	pick_panel.name = "IncarnateTargetBar"
	pick_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_panel.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#362216"), Illustrated.BRASS_DIM, 1, 3, 7.0, 6.0)
	)
	_body_col.add_child(pick_panel)

	var pcol := VBoxContainer.new()
	pcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pcol.add_theme_constant_override(&"separation", 5)
	pick_panel.add_child(pcol)

	var plbl := Label.new()
	plbl.text = _t("ui.god.incarnate_target", {}, "Vessel to Possess (Nhập Thể)")
	plbl.add_theme_font_size_override(&"font_size", 11)
	plbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	pcol.add_child(plbl)

	var cmp: Dictionary = (
		GameQuery.possession_compare(_session, _target_npc_id)
		if (_session != null and not _busy)
		else {}
	)
	var can_possess: bool = bool(cmp.get("can_possess", false))
	var blocked_reason: String = str(cmp.get("blocked_reason", cmp.get("reason", "")))
	var target_d: Dictionary = (
		cmp.get("target", {}) as Dictionary if cmp.get("target", null) is Dictionary else {}
	)
	var current_d: Dictionary = (
		cmp.get("current_host", {}) as Dictionary
		if cmp.get("current_host", null) is Dictionary
		else {}
	)
	var diff_d: Dictionary = (
		cmp.get("diff", {}) as Dictionary if cmp.get("diff", null) is Dictionary else {}
	)
	var prior_hosts: Array = Array(cmp.get("prior_hosts", []))
	var prev_host_id: String = str(cmp.get("previous_host_id", ""))
	var can_return_prev: bool = bool(cmp.get("can_return_to_previous_host", false))
	var is_embodied: bool = not current_d.is_empty()

	_add_target_portrait_card(pcol, _target_npc_id, "IncarnateTargetPortraitCard", target_d)

	_add_picker_selector(
		pcol,
		_t("ui.god.pick_npc_title", {}, "Choose Cultivator"),
		_label_for_id(_cached_npcs, _target_npc_id, _t("ui.god.pick_npc", {}, "Select Cultivator...")),
		_cached_npcs,
		func(item: Dictionary) -> void:
			_target_npc_id = str(item.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickIncarnateNpc",
		_ensure_npc_candidates_loaded
	)

	# Host Comparison Card (Parchment inset)
	var card_wrap := PanelContainer.new()
	card_wrap.name = "HostComparisonCard"
	card_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_wrap.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3)
	)
	_body_col.add_child(card_wrap)

	var ccol := VBoxContainer.new()
	ccol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ccol.add_theme_constant_override(&"separation", 5)
	card_wrap.add_child(ccol)

	_paper_lbl(
		ccol,
		_t("ui.god.host_compare_title", {}, "HOST COMPARISON — WHAT YOU INHERIT"),
		12,
		Illustrated.GILT
	)

	if not target_d.is_empty():
		var t_name: String = str(target_d.get("name", _target_npc_id))
		var t_realm: String = _localized_realm_label(
			str(target_d.get("realm_label", target_d.get("realm_name", ""))),
			int(target_d.get("realm_index", -1)),
			int(target_d.get("stage", -1))
		)
		var t_lt: int = int(target_d.get("linh_thach_floor", 0))
		var t_age: int = int(round(float(target_d.get("age", 0.0))))
		var t_life: int = int(round(float(target_d.get("lifespan", 0.0))))
		var t_sect: String = str(target_d.get("sect_name", ""))
		var t_ties: int = int(target_d.get("tie_count", 0))
		var t_items: int = int(target_d.get("item_count", 0))
		var t_natal: String = str(target_d.get("natal_item_name", ""))

		var tbox := _make_paper_box(ccol, "TargetHostBox")
		_paper_lbl(tbox, "%s (%s)" % [t_name, t_realm], 13, Illustrated.INK)
		_paper_lbl(
			tbox,
			_t(
				"ui.god.host_stats_line",
				{
					"lt": _W.fmt_int(t_lt, _loc()),
					"age": t_age,
					"life": t_life,
					"ties": t_ties,
					"items": t_items,
				},
				"Purse: {lt} Spirit Stones · Age: {age} / {life} yrs\nTies: {ties} · Items & Relics: {items}"
			),
			11,
			Illustrated.INK
		)
		if t_sect != "":
			_paper_lbl(tbox, _t("ui.god.host_sect", {"sect": t_sect}, "Sect: {sect}"), 11, Illustrated.GILT)
		_paper_lbl(
			tbox,
			_t(
				"ui.god.host_natal",
				{"natal": t_natal if t_natal != "" else _t("ui.common.none", {}, "None")},
				"Natal Treasure: {natal}"
			),
			11,
			Illustrated.GILT
		)

		if is_embodied:
			var cur_box := _make_paper_box(ccol, "CurrentHostBox")
			var c_name: String = str(current_d.get("name", ""))
			var c_realm: String = _localized_realm_label(
				str(current_d.get("realm_label", current_d.get("realm_name", ""))),
				int(current_d.get("realm_index", -1)),
				int(current_d.get("stage", -1))
			)
			var c_lt: int = int(current_d.get("linh_thach_floor", 0))
			var c_age: int = int(round(float(current_d.get("age", 0.0))))
			var d_lt: int = int(diff_d.get("linh_thach_floor_delta", t_lt - c_lt))
			var d_realm: int = int(diff_d.get("realm_delta", 0))
			_paper_lbl(
				cur_box,
				_t("ui.god.current_host_hdr", {"name": c_name, "realm": c_realm}, "Current Host: {name} ({realm})"),
				11,
				Illustrated.GILT
			)
			_paper_lbl(
				cur_box,
				_t(
					"ui.god.host_diff_line",
					{
						"lt_cur": _W.fmt_int(c_lt, _loc()),
						"age_cur": c_age,
						"d_lt": ("%+d" % d_lt),
						"d_realm": ("%+d" % d_realm),
					},
					"Current: {lt_cur} Spirit Stones, Age {age_cur} | Delta: {d_realm} Realm, {d_lt} Spirit Stones"
				),
				11,
				Illustrated.INK
			)
	else:
		_paper_lbl(
			ccol,
			_t("ui.god.select_vessel_note", {}, "Choose a living cultivator above to inspect their vessel."),
			12,
			Illustrated.GILT
		)

	if not can_possess and blocked_reason != "":
		var block_row := HBoxContainer.new()
		block_row.add_theme_constant_override(&"separation", 6)
		ccol.add_child(block_row)
		var lic := _W.tex_rect(
			block_row,
			_icon("badge_lock_brass"),
			Vector2(16, 16),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"BlockedIcon"
		)
		lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_paper_lbl(block_row, _format_reason_copy(blocked_reason), 11, Illustrated.CINNABAR)

	# Possess Cultivator launcher (wood/brass -> Cancel-first Cinnabar confirm)
	var btn_poss := Button.new()
	btn_poss.name = "BtnPossessCultivator"
	btn_poss.text = _t("ui.god.btn_possess", {}, "Possess Cultivator")
	btn_poss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_poss, "badge_cat_tribulation", 0.0, 34.0)
	btn_poss.pressed.connect(
		func() -> void:
			if _busy or not can_possess or _target_npc_id == "":
				return
			_armed_confirm = {
				"key": "possess_npc",
				"title": _t("ui.god.confirm_possess_title", {}, "Incarnate into Mortal Vessel"),
				"lines": [
					_t(
						"ui.god.confirm_possess_body",
						{"name": _npc_name(_target_npc_id)},
						"Enter {name}'s body in Possessed Sandbox Mode? Achievements and Codex remain disabled for this save."
					)
				],
				"confirm_label": _t("ui.god.btn_confirm_possess", {}, "Confirm Possess"),
				"is_cinnabar": true,
			}
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_poss,
		_t("ui.god.possess_tip", {}, "Incarnate directly into the chosen cultivator"),
		not can_possess,
		_format_reason_copy(blocked_reason)
	)
	ccol.add_child(btn_poss)

	_render_inline_confirm(
		ccol,
		"possess_npc",
		func() -> void:
			if _target_npc_id != "":
				possess_requested.emit(_target_npc_id)
	)

	# Detach to Observer View (visible when embodied)
	if is_embodied:
		var btn_det := Button.new()
		btn_det.name = "BtnDetachObserver"
		btn_det.text = _t("ui.god.btn_detach", {}, "Detach to Observer View")
		btn_det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_wood_action(btn_det, "badge_observer_eye", 0.0, 32.0)
		btn_det.pressed.connect(
			func() -> void:
				if _busy:
					return
				_armed_confirm = {
					"key": "detach_observer",
					"title": _t("ui.god.confirm_detach_title", {}, "Detach to Observer View"),
					"lines": [
						_t(
							"ui.god.confirm_detach_body",
							{"name": str(current_d.get("name", ""))},
							"Release {name} as an autonomous watched cultivator and return to Observer View?"
						)
					],
					"confirm_label": _t("ui.god.btn_confirm_detach", {}, "Detach"),
					"is_cinnabar": false,
				}
				_rebuild_active_tab()
		)
		_register_mutating_button(
			btn_det,
			_t("ui.god.detach_tip", {}, "Release current host back to autonomous life and return to Observer View")
		)
		ccol.add_child(btn_det)

		_render_inline_confirm(
			ccol,
			"detach_observer",
			func() -> void:
				detach_requested.emit()
		)

	# Return to Previous Host shortcut + Prior Hosts list
	if not prior_hosts.is_empty():
		_W.rule(ccol, Color(Illustrated.SEPIA, 0.45))
		_paper_lbl(ccol, _t("ui.god.prior_hosts_title", {}, "PRIOR HOSTS"), 11, Illustrated.GILT)

		if prev_host_id != "":
			var btn_ret := Button.new()
			btn_ret.name = "BtnReturnPrevHost"
			btn_ret.text = _t(
				"ui.god.btn_return_prev",
				{"name": _npc_name(prev_host_id)},
				"Return to Previous Host ({name})"
			)
			btn_ret.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_wood_action(btn_ret, "badge_watch_star", 0.0, 32.0)
			btn_ret.pressed.connect(
				func() -> void:
					if _busy or not can_return_prev:
						return
					_target_npc_id = prev_host_id
					_armed_confirm = {
						"key": "possess_npc",
						"title": _t("ui.god.confirm_possess_title", {}, "Incarnate into Mortal Vessel"),
						"lines": [
							_t(
								"ui.god.confirm_possess_body",
								{"name": _npc_name(prev_host_id)},
								"Return to {name}'s body in Possessed Sandbox Mode?"
							)
						],
						"confirm_label": _t("ui.god.btn_confirm_possess", {}, "Confirm Possess"),
						"is_cinnabar": true,
					}
					_rebuild_active_tab()
			)
			_register_mutating_button(
				btn_ret,
				_t("ui.god.return_prev_tip", {}, "Re-enter your most recent living prior host"),
				not can_return_prev,
				_format_reason_copy("already_embodied") if is_embodied else ""
			)
			ccol.add_child(btn_ret)

		for raw_ph in prior_hosts:
			if not (raw_ph is Dictionary):
				continue
			var ph: Dictionary = raw_ph as Dictionary
			var ph_id: String = str(ph.get("id", ""))
			var ph_nm: String = str(ph.get("name", ph_id))
			var ph_rlm: String = _localized_realm_label(
				str(ph.get("realm_name", ph.get("realm_label", ""))),
				int(ph.get("realm_index", -1)),
				int(ph.get("stage", -1))
			)
			var ph_row := HBoxContainer.new()
			ph_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ph_row.add_theme_constant_override(&"separation", 4)
			ccol.add_child(ph_row)

			var ph_lbl := Label.new()
			ph_lbl.text = "%s (%s)" % [ph_nm, ph_rlm]
			ph_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ph_lbl.clip_text = true
			ph_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			ph_lbl.add_theme_font_size_override(&"font_size", 11)
			ph_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			ph_row.add_child(ph_lbl)

			var btn_sel := Button.new()
			btn_sel.text = _t("ui.common.select", {}, "Select")
			_style_wood_action(btn_sel, "", 54.0, 26.0)
			var cap_pid: String = ph_id
			btn_sel.pressed.connect(
				func() -> void:
					_target_npc_id = cap_pid
					_armed_confirm.clear()
					_rebuild_active_tab()
			)
			TooltipLayer.set_tip(btn_sel, _t("ui.god.select_prior_tip", {"name": ph_nm}, "Compare {name}"))
			ph_row.add_child(btn_sel)

			var btn_view := Button.new()
			btn_view.text = _t("ui.god.reply_view", {}, "View")
			_style_wood_action(btn_view, "", 52.0, 26.0, false)
			btn_view.pressed.connect(
				func() -> void: open_entity_requested.emit("npc", cap_pid)
			)
			TooltipLayer.set_tip(btn_view, _t("ui.god.inspect_npc_tip", {"name": ph_nm}, "Inspect {name}"))
			ph_row.add_child(btn_view)


# ------------------------------------------------------------------------------
# TAB 4: RIPPLES (Read-Only Paginated Intervention Log & Downstream Ripples)
# ------------------------------------------------------------------------------

func _build_tab_ripples() -> void:
	# Search bar (stays interactive even while _busy)
	var srow := HBoxContainer.new()
	srow.name = "RipplesSearchRow"
	srow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_theme_constant_override(&"separation", 5)
	_body_col.add_child(srow)

	var sic := _W.tex_rect(
		srow,
		_icon("badge_search_lens"),
		Vector2(16, 16),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"RipplesSearchIcon"
	)
	sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sedit := LineEdit.new()
	sedit.name = "RipplesSearchInput"
	sedit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sedit.custom_minimum_size = Vector2(0.0, 30.0)
	sedit.text = _ripples_search
	sedit.placeholder_text = _t("ui.god.ripples_search", {}, "Filter decrees & ripples...")
	sedit.add_theme_stylebox_override(&"focus", _focus_ring())
	sedit.text_submitted.connect(
		func(nt: String) -> void:
			_ripples_search = nt
			_ripples_page = 0
			_rebuild_active_tab()
	)
	srow.add_child(sedit)

	var btn_find := Button.new()
	btn_find.name = "BtnRipplesFilter"
	btn_find.text = _t("ui.common.filter", {}, "Filter")
	_style_wood_action(btn_find, "", 0.0, 30.0, false)
	btn_find.pressed.connect(
		func() -> void:
			_ripples_search = sedit.text
			_ripples_page = 0
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_find, _t("ui.god.ripples_filter_tip", {}, "Apply search filter"))
	srow.add_child(btn_find)

	if _session != null and not _busy:
		_last_ripples_payload = GameQuery.intervention_log(
			_session,
			{
				"page": _ripples_page,
				"page_size": RIPPLES_PAGE_SIZE,
				"search": _ripples_search,
			}
		)

	var payload: Dictionary = _last_ripples_payload
	var items: Array = Array(payload.get("items", []))
	var total_n: int = int(payload.get("total", 0))
	var total_pages: int = int(payload.get("total_pages", 0))
	var cur_page: int = int(payload.get("page", 0))
	var iv_count: int = int(payload.get("intervention_count", total_n))

	var body_panel := PanelContainer.new()
	body_panel.name = "RipplesParchment"
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_panel.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3)
	)
	_body_col.add_child(body_panel)

	var rcol := VBoxContainer.new()
	rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rcol.add_theme_constant_override(&"separation", 6)
	body_panel.add_child(rcol)

	_paper_lbl(
		rcol,
		_t(
			"ui.god.ripples_count",
			{"count": iv_count, "shown": total_n},
			"Divine Decrees Enacted: {count} ({shown} matching)"
		),
		12,
		Illustrated.GILT
	)

	if items.is_empty():
		_paper_lbl(
			rcol,
			_t(
				"ui.god.ripples_empty",
				{},
				"No divine interventions recorded yet. Decrees and their downstream ripples will appear here."
			),
			12,
			Illustrated.INK
		)
	else:
		var q_fold: String = TextNorm.fold(_ripples_search).strip_edges()
		for raw_it in items:
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			var iv_id: String = str(it.get("intervention_id", ""))
			var op_s: String = str(it.get("op", ""))
			var op_label: String = str(it.get("op_label", "")).strip_edges()
			if op_label == "":
				op_label = _op_display_label(op_s)
			var sum_s: String = str(it.get("summary", it.get("title", ""))).strip_edges()
			if sum_s == "" or sum_s == op_s or sum_s == iv_id:
				var tn_fb: String = str(it.get("target_name", "")).strip_edges()
				sum_s = ("%s — %s" % [op_label, tn_fb]) if tn_fb != "" else op_label
			var yr: int = int(it.get("year", 0))
			var sn: int = int(it.get("season", 0))
			if q_fold != "" and _busy:
				var hay: String = TextNorm.fold("%s %s %s %s" % [iv_id, op_s, op_label, sum_s])
				if not hay.contains(q_fold):
					continue

			var card := _make_paper_box(rcol, "Decree_" + iv_id)
			var hdr := HBoxContainer.new()
			hdr.add_theme_constant_override(&"separation", 6)
			card.add_child(hdr)

			var ic := _make_medallion_socket(
				hdr, _op_medallion_id(op_s), "seal_thien_dao", 26
			)
			ic.name = "DecreeIcon"

			_paper_lbl(hdr, _t("ui.god.ripple_stamp_op", {"year": yr, "season": sn + 1, "op": op_label}, "Y{year} S{season} · {op}"), 11, Illustrated.GILT)

			_paper_lbl(card, sum_s, 12, Illustrated.INK)

			# Jump links for target entity
			var link_row := HFlowContainer.new()
			link_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			link_row.add_theme_constant_override(&"h_separation", 4)
			link_row.add_theme_constant_override(&"v_separation", 4)
			card.add_child(link_row)

			var t_id: String = str(it.get("target_id", "")).strip_edges()
			var t_kind: String = str(it.get("target_kind", "")).strip_edges().to_lower()
			if t_id == "":
				var targets_arr: Array = Array(it.get("targets", []))
				if not targets_arr.is_empty():
					t_id = str(targets_arr[0]).strip_edges()
			if t_id != "":
				var norm_k: String = t_kind if t_kind in ["npc", "sect", "place", "event"] else (
					"place"
					if op_s == "shift_land_qi"
					else ("sect" if op_s in ["edit_sect_politics", "edit_sect_treasury"] else "npc")
				)
				var t_label: String = str(it.get("target_name", "")).strip_edges()
				if t_label == "":
					t_label = _place_name(t_id) if norm_k == "place" else (_sect_name(t_id) if norm_k == "sect" else _npc_name(t_id))
				var t_btn := Button.new()
				t_btn.name = "BtnViewTarget_" + iv_id
				t_btn.text = t_label
				_style_wood_action(t_btn, "badge_observer_eye", 48.0, 26.0, false)
				var cap_k: String = norm_k
				var cap_id: String = t_id
				t_btn.pressed.connect(func() -> void: open_entity_requested.emit(cap_k, cap_id))
				TooltipLayer.set_tip(t_btn, _t("ui.god.jump_entity_tip", {}, "Inspect target"))
				link_row.add_child(t_btn)

			var pl_id: String = str(it.get("place_id", "")).strip_edges()
			if pl_id != "" and pl_id != t_id:
				var pl_btn := Button.new()
				pl_btn.text = str(it.get("place_name", _place_name(pl_id)))
				_style_wood_action(pl_btn, "", 48.0, 26.0, false)
				var cap_pl: String = pl_id
				pl_btn.pressed.connect(func() -> void: open_entity_requested.emit("place", cap_pl))
				TooltipLayer.set_tip(pl_btn, _t("ui.god.jump_place_tip", {}, "Inspect place"))
				link_row.add_child(pl_btn)

			var s_id: String = str(it.get("sect_id", "")).strip_edges()
			if s_id != "" and s_id != t_id:
				var s_btn := Button.new()
				s_btn.text = str(it.get("sect_name", _sect_name(s_id)))
				_style_wood_action(s_btn, "", 48.0, 26.0, false)
				var cap_s: String = s_id
				s_btn.pressed.connect(func() -> void: open_entity_requested.emit("sect", cap_s))
				TooltipLayer.set_tip(s_btn, _t("ui.god.jump_sect_tip", {}, "Inspect sect"))
				link_row.add_child(s_btn)

			# Expandable "What Happened Since" downstream cause_ref ripple rows
			var ripples: Array = Array(it.get("ripples", []))
			if not ripples.is_empty():
				var expanded: bool = bool(_ripples_expanded.get(iv_id, false))
				var exp_btn := Button.new()
				exp_btn.name = "BtnRipplesExpand_" + iv_id
				exp_btn.text = _t(
					"ui.god.ripples_since_btn",
					{"n": ripples.size()},
					"What Happened Since ({n})"
				)
				exp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_style_chip_toggle(exp_btn, expanded)
				var cap_iv: String = iv_id
				exp_btn.pressed.connect(
					func() -> void:
						_ripples_expanded[cap_iv] = not bool(_ripples_expanded.get(cap_iv, false))
						_rebuild_active_tab()
				)
				TooltipLayer.set_tip(
					exp_btn,
					_t("ui.god.ripples_expand_tip", {}, "Show downstream events caused by this decree")
				)
				card.add_child(exp_btn)

				if expanded:
					for raw_rp in ripples:
						if not (raw_rp is Dictionary):
							continue
						var rp: Dictionary = raw_rp as Dictionary
						var rp_eid: String = str(rp.get("event_id", ""))
						var rp_yr: int = int(rp.get("year", 0))
						var rp_sn: int = int(rp.get("season", 0))
						var rp_title: String = str(rp.get("title", rp.get("type", "")))
						var rp_row := HBoxContainer.new()
						rp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						rp_row.add_theme_constant_override(&"separation", 4)
						card.add_child(rp_row)

						_paper_lbl(rp_row, _t("ui.god.ripple_stamp_event", {"year": rp_yr, "season": rp_sn + 1, "title": rp_title}, "Y{year} S{season}: {title}"), 11, Color("#3D2E20"))
						if rp_eid != "":
							var ev_btn := Button.new()
							ev_btn.text = _t("ui.god.reply_view", {}, "View")
							_style_wood_action(ev_btn, "", 52.0, 24.0, false)
							var cap_ev: String = rp_eid
							ev_btn.pressed.connect(
								func() -> void: open_entity_requested.emit("event", cap_ev)
							)
							TooltipLayer.set_tip(ev_btn, _t("ui.god.view_event_tip", {}, "View chronicle event"))
							rp_row.add_child(ev_btn)

	# Pagination controls
	var pag_row := HBoxContainer.new()
	pag_row.name = "RipplesPagination"
	pag_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pag_row.add_theme_constant_override(&"separation", 6)
	rcol.add_child(pag_row)

	var btn_prev := Button.new()
	btn_prev.name = "BtnRipplesPrev"
	btn_prev.text = _t("ui.common.prev", {}, "Prev")
	btn_prev.disabled = cur_page <= 0
	_style_wood_action(btn_prev, "", 56.0, 28.0)
	btn_prev.pressed.connect(
		func() -> void:
			_ripples_page = maxi(0, cur_page - 1)
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_prev, _t("ui.common.prev_page", {}, "Previous page"))
	pag_row.add_child(btn_prev)

	var page_lbl := Label.new()
	page_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_lbl.clip_text = true
	page_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	page_lbl.text = (
		_t(
			"ui.god.ripples_page",
			{"page": cur_page + 1, "total": total_pages},
			"Page {page} of {total}"
		)
		if total_pages > 0
		else _t("ui.god.ripples_page_zero", {}, "Page 0 / 0")
	)
	page_lbl.add_theme_font_size_override(&"font_size", 11)
	page_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	pag_row.add_child(page_lbl)

	var btn_next := Button.new()
	btn_next.name = "BtnRipplesNext"
	btn_next.text = _t("ui.common.next", {}, "Next")
	btn_next.disabled = total_pages <= 0 or cur_page >= total_pages - 1
	_style_wood_action(btn_next, "", 56.0, 28.0)
	btn_next.pressed.connect(
		func() -> void:
			_ripples_page = cur_page + 1
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_next, _t("ui.common.next_page", {}, "Next page"))
	pag_row.add_child(btn_next)


# ------------------------------------------------------------------------------
# TAB 5: RULES & FORGE (`Living World Grand-Sim v2` — Story S3.2)
# ------------------------------------------------------------------------------

func _forge_element_label(elem_id: String) -> String:
	var ek: String = elem_id.strip_edges().to_lower()
	return _om("elem_" + ek, "name", {}, ek.capitalize())


func _forge_alignment_label(align_id: String) -> String:
	var ak: String = align_id.strip_edges().to_lower()
	match ak:
		"chinh", "orthodox":
			return _om("god_align_orthodox", "name", {}, "Orthodox")
		"trung", "neutral":
			return _om("god_align_neutral", "name", {}, "Neutral")
		"ma", "unorthodox":
			return _om("god_align_unorthodox", "name", {}, "Unorthodox")
		_:
			return _om("god_align_" + ak, "name", {}, ak.capitalize())


func _forge_tier_label(tier_v: int) -> String:
	var t_clamped: int = clampi(tier_v, 1, 4)
	return _om("god_tier_%d" % t_clamped, "name", {}, "Tier %d" % t_clamped)


func _build_storyteller_rules_payload() -> Dictionary:
	return {
		"preset": _rules_preset,
		"mortality_mult": _clamp_dial("mortality_mult", float(_rules_dials.get("mortality_mult", 1.0))),
		"breakthrough_mult": _clamp_dial("breakthrough_mult", float(_rules_dials.get("breakthrough_mult", 1.0))),
		"qi_mult": _clamp_dial("qi_mult", float(_rules_dials.get("qi_mult", 1.0))),
		"war_mult": _clamp_dial("war_mult", float(_rules_dials.get("war_mult", 1.0))),
		"arc_tempo_mult": _clamp_dial("arc_tempo_mult", float(_rules_dials.get("arc_tempo_mult", 1.0))),
		"crisis_freq_mult": _clamp_dial("crisis_freq_mult", float(_rules_dials.get("crisis_freq_mult", 1.0))),
		"bypass_caps": _rules_bypass_caps,
		"expected_state_revision": _expected_rev(),
	}


func _build_tab_rules_forge() -> void:
	# --- Foldable 1 (expanded by default): Storyteller World Rules ---
	var fc_rules := FoldableContainer.new()
	_body_col.add_child(fc_rules)
	var col_rules := _style_foldable(
		fc_rules, "rf_storyteller", _om("god_sec_storyteller", "name", {}, "Storyteller World Rules")
	)

	var preset_box := _make_paper_box(col_rules, "StorytellerPresetsBox")
	_paper_lbl(preset_box, _om("god_presets_lbl", "name", {}, "Rule Presets"), 11, Illustrated.GILT)
	var preset_flow := HFlowContainer.new()
	preset_flow.name = "StorytellerPresetsFlow"
	preset_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_flow.add_theme_constant_override(&"h_separation", 4)
	preset_flow.add_theme_constant_override(&"v_separation", 2)
	preset_box.add_child(preset_flow)

	for pid in STORYTELLER_PRESET_IDS:
		var pbtn := Button.new()
		pbtn.name = "BtnPreset_" + pid
		pbtn.text = _om("preset_" + pid, "name", {}, pid.replace("_", " ").capitalize())
		_style_chip_toggle(pbtn, _rules_preset == pid, 0.0, false)
		pbtn.custom_minimum_size = Vector2(0.0, 23.0)
		var cap_pid: String = pid
		pbtn.pressed.connect(
			func() -> void:
				if _busy:
					return
				apply_storyteller_preset(cap_pid)
		)
		TooltipLayer.set_tip(pbtn, _om("preset_" + pid, "desc", {}, pbtn.text))
		preset_flow.add_child(pbtn)

	var preset_desc: String = _om("preset_" + _rules_preset, "desc", {}, "")
	if preset_desc != "":
		_paper_lbl(preset_box, preset_desc, 10, Color("#4D3D2B"))

	# 6 Clamped Scalar Dials (compact single-row layout so all 5 collapsed forge headers fit cleanly at 1080p)
	var dials_box := _make_paper_box(col_rules, "StorytellerDialsBox")
	dials_box.add_theme_constant_override(&"separation", 3)
	for spec_v in STORYTELLER_DIAL_SPECS:
		var spec: Dictionary = spec_v as Dictionary
		var dkey: String = str(spec["key"])
		var om_id: String = str(spec["om_id"])
		var bnd: Vector2 = _dial_bounds(dkey)
		var cur_v: float = _clamp_dial(dkey, float(_rules_dials.get(dkey, 1.0)))
		_rules_dials[dkey] = cur_v

		var ctl_row := HBoxContainer.new()
		ctl_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ctl_row.add_theme_constant_override(&"separation", 4)
		dials_box.add_child(ctl_row)

		var d_lbl := Label.new()
		var d_name: String = _om(om_id, "name", {}, str(spec["fb"]))
		d_lbl.text = d_name
		d_lbl.custom_minimum_size = Vector2(104.0, 0.0)
		d_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		d_lbl.clip_text = true
		d_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		d_lbl.add_theme_font_size_override(&"font_size", 11)
		d_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		TooltipLayer.set_tip(d_lbl, "%s — %s" % [d_name, _om(om_id, "tip", {}, d_name)])
		ctl_row.add_child(d_lbl)

		var sl := HSlider.new()
		sl.name = "DialSlider_" + dkey
		sl.min_value = bnd.x
		sl.max_value = bnd.y
		sl.step = float(spec.get("step", 0.05))
		sl.value = cur_v
		sl.custom_minimum_size = Vector2(56.0, 0.0)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(sl, _om(om_id, "tip", {}, str(spec["fb"])))
		ctl_row.add_child(sl)

		var sp := SpinBox.new()
		sp.name = "DialSpin_" + dkey
		sp.min_value = bnd.x
		sp.max_value = bnd.y
		sp.step = 0.01
		sp.custom_arrow_step = float(spec.get("step", 0.05))
		sp.value = cur_v
		sp.suffix = "×"
		_style_spinbox(sp)
		sp.size_flags_horizontal = Control.SIZE_SHRINK_END
		sp.custom_minimum_size = Vector2(68.0, 22.0)
		TooltipLayer.set_tip(sp, _om(om_id, "tip", {}, str(spec["fb"])))
		ctl_row.add_child(sp)
		var le_sp: LineEdit = sp.get_line_edit()
		if le_sp != null:
			le_sp.text = "%.2f×" % cur_v

		var cap_dk: String = dkey
		var syncing: Array[bool] = [false]
		sl.value_changed.connect(
			func(nv: float) -> void:
				if syncing[0]:
					return
				syncing[0] = true
				var cl: float = set_storyteller_dial_value(cap_dk, nv)
				sp.value = cl
				if le_sp != null:
					le_sp.text = "%.2f×" % cl
				syncing[0] = false
		)
		sp.value_changed.connect(
			func(nv: float) -> void:
				if syncing[0]:
					return
				syncing[0] = true
				var cl: float = set_storyteller_dial_value(cap_dk, nv)
				sl.value = cl
				if le_sp != null and not le_sp.has_focus():
					le_sp.text = "%.2f×" % cl
				syncing[0] = false
		)

	# Bypass Caps (Sandbox) checkbox
	var chk_bypass := _make_checkbox(
		col_rules,
		_om("god_bypass_caps", "name", {}, "Bypass Caps (Sandbox)"),
		_rules_bypass_caps,
		func(on: bool) -> void:
			_rules_bypass_caps = on
			_rules_dirty = true
	)
	chk_bypass.name = "ChkBypassCaps"
	chk_bypass.custom_minimum_size = Vector2(0.0, 22.0)
	TooltipLayer.set_tip(chk_bypass, _om("god_bypass_caps", "tip", {}, chk_bypass.text))
	_paper_lbl(
		col_rules,
		_om("god_bypass_caps_note", "text", {}, "When unchecked, continent population balance and apex realm dampeners remain active."),
		10,
		Color("#4D3D2B")
	)

	var rules_btns := HBoxContainer.new()
	rules_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_btns.add_theme_constant_override(&"separation", 6)
	col_rules.add_child(rules_btns)

	var btn_reset_rules := Button.new()
	btn_reset_rules.name = "BtnResetRules"
	btn_reset_rules.text = _om("god_btn_reset_rules", "name", {}, "Reset 1.0×")
	btn_reset_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_reset_rules, "", 0.0, 24.0)
	btn_reset_rules.pressed.connect(
		func() -> void:
			if _busy:
				return
			apply_storyteller_preset("standard")
	)
	TooltipLayer.set_tip(btn_reset_rules, _om("god_btn_reset_rules", "tip", {}, btn_reset_rules.text))
	rules_btns.add_child(btn_reset_rules)

	var btn_apply_rules := Button.new()
	btn_apply_rules.name = "BtnApplyRules"
	btn_apply_rules.text = _om("god_btn_apply_rules", "name", {}, "Apply Rules")
	btn_apply_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_apply_rules, "seal_thien_dao", 0.0, 24.0)
	btn_apply_rules.pressed.connect(
		func() -> void:
			if _busy:
				return
			if _rules_bypass_caps:
				_armed_confirm = {
					"key": "rf_storyteller_bypass",
					"title": _om("god_confirm_bypass_title", "name", {}, "Confirm Bypass Safety Caps"),
					"lines": [
						_om("god_confirm_bypass_body", "text", {}, "Enabling Bypass Caps removes continent population and apex realm dampeners for this sandbox world.")
					],
					"confirm_label": _om("god_btn_apply_rules", "name", {}, "Apply Rules"),
					"is_cinnabar": false,
				}
				_rebuild_active_tab()
				return
			op_requested.emit("set_storyteller_rules", _build_storyteller_rules_payload(), false)
	)
	_register_mutating_button(
		btn_apply_rules,
		_om("god_btn_apply_rules", "tip", {}, btn_apply_rules.text)
	)
	rules_btns.add_child(btn_apply_rules)

	_render_inline_confirm(
		col_rules,
		"rf_storyteller_bypass",
		func() -> void:
			op_requested.emit("set_storyteller_rules", _build_storyteller_rules_payload(), false)
	)

	# --- Foldable 2: Create Cultivator ---
	var fc_cult := FoldableContainer.new()
	_body_col.add_child(fc_cult)
	var col_cult := _style_foldable(
		fc_cult, "rf_create_cultivator", _om("god_sec_create_cultivator", "name", {}, "Create Cultivator")
	)

	var cult_box := _make_paper_box(col_cult, "ForgeCultivatorBox")
	_paper_lbl(cult_box, _om("god_field_name", "name", {}, "Name"), 11, Illustrated.GILT)
	var le_cult_name := LineEdit.new()
	le_cult_name.name = "InputForgeCultName"
	le_cult_name.text = _forge_cult_name
	le_cult_name.placeholder_text = _om("god_placeholder_cultivator_name", "text", {}, "Enter cultivator name...")
	_style_paper_line_edit(le_cult_name)
	le_cult_name.text_changed.connect(func(nt: String) -> void: _forge_cult_name = nt)
	cult_box.add_child(le_cult_name)

	_paper_lbl(cult_box, _om("god_field_realm", "name", {}, "Realm"), 11, Illustrated.GILT)
	var opt_cult_realm := OptionButton.new()
	opt_cult_realm.name = "OptForgeCultRealm"
	_style_option_btn(opt_cult_realm)
	for ri in _catalog_realms.size():
		opt_cult_realm.add_item(_localized_realm_name(ri), ri)
	_forge_cult_realm = clampi(_forge_cult_realm, 0, maxi(0, _catalog_realms.size() - 1))
	if opt_cult_realm.item_count > 0:
		opt_cult_realm.select(_forge_cult_realm)
	opt_cult_realm.item_selected.connect(func(idx: int) -> void: _forge_cult_realm = idx)
	cult_box.add_child(opt_cult_realm)

	_paper_lbl(cult_box, _om("god_field_element", "name", {}, "Element"), 11, Illustrated.GILT)
	var opt_cult_elem := OptionButton.new()
	opt_cult_elem.name = "OptForgeCultElement"
	_style_option_btn(opt_cult_elem)
	var sel_ce_idx: int = 0
	for ei in FORGE_ELEMENTS.size():
		var ek: String = FORGE_ELEMENTS[ei]
		opt_cult_elem.add_item(_forge_element_label(ek), ei)
		if ek == _forge_cult_element:
			sel_ce_idx = ei
	opt_cult_elem.select(sel_ce_idx)
	opt_cult_elem.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < FORGE_ELEMENTS.size():
				_forge_cult_element = FORGE_ELEMENTS[idx]
	)
	cult_box.add_child(opt_cult_elem)

	_paper_lbl(cult_box, _om("god_field_purse", "name", {}, "Starting Stones"), 11, Illustrated.GILT)
	var sp_cult_purse := SpinBox.new()
	sp_cult_purse.name = "SpinForgeCultPurse"
	sp_cult_purse.min_value = 0
	sp_cult_purse.max_value = int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))
	sp_cult_purse.step = 500
	sp_cult_purse.value = clampi(_forge_cult_purse, 0, int(sp_cult_purse.max_value))
	_style_spinbox(sp_cult_purse)
	sp_cult_purse.value_changed.connect(func(nv: float) -> void: _forge_cult_purse = int(round(nv)))
	cult_box.add_child(sp_cult_purse)

	_paper_lbl(cult_box, _om("god_field_sect_optional", "name", {}, "Sect (Optional)"), 11, Illustrated.GILT)
	var cult_sect_items: Array[Dictionary] = [
		{"id": "", "label": _om("god_sect_none", "name", {}, "Rogue Cultivator (No Sect)"), "sub": ""}
	]
	cult_sect_items.append_array(_cached_sects)
	var cult_sect_lbl: String = (
		_sect_name(_forge_cult_sect_id)
		if _forge_cult_sect_id != ""
		else _om("god_sect_none", "name", {}, "Rogue Cultivator (No Sect)")
	)
	_add_picker_selector(
		cult_box,
		_om("god_field_sect_optional", "name", {}, "Sect (Optional)"),
		cult_sect_lbl,
		cult_sect_items,
		func(ch: Dictionary) -> void:
			_forge_cult_sect_id = str(ch.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickForgeCultSect"
	)

	_paper_lbl(cult_box, _om("god_field_trait_optional", "name", {}, "Trait (Optional)"), 11, Illustrated.GILT)
	var cult_trait_items: Array[Dictionary] = [
		{"id": "", "label": _om("god_trait_none", "name", {}, "None"), "sub": ""}
	]
	cult_trait_items.append_array(_catalog_traits)
	var cult_trait_lbl: String = _label_for_id(
		cult_trait_items,
		_forge_cult_trait_id,
		_om("god_trait_none", "name", {}, "None")
	)
	_add_picker_selector(
		cult_box,
		_om("god_field_trait_optional", "name", {}, "Trait (Optional)"),
		cult_trait_lbl,
		cult_trait_items,
		func(ch: Dictionary) -> void:
			_forge_cult_trait_id = str(ch.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickForgeCultTrait"
	)

	_paper_lbl(cult_box, _om("god_field_place", "name", {}, "Spawn Place"), 11, Illustrated.GILT)
	_add_picker_selector(
		cult_box,
		_om("god_field_place", "name", {}, "Spawn Place"),
		_place_name(_forge_cult_place_id),
		_cached_places,
		func(ch: Dictionary) -> void:
			_forge_cult_place_id = str(ch.get("id", ""))
			_map_pick_rev_by_slot.erase("cult_place")
			_rebuild_active_tab(),
		"BtnPickForgeCultPlace"
	)

	var btn_map_cult_place := Button.new()
	btn_map_cult_place.name = "BtnPickMapForgeCultPlace"
	btn_map_cult_place.text = _om("god_btn_pick_place_map", "name", {}, "Pick Place on Map")
	btn_map_cult_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_map_cult_place, "badge_observer_eye", 0.0, 30.0)
	btn_map_cult_place.pressed.connect(
		func() -> void:
			if _busy:
				return
			_pending_map_pick_slot = "cult_place"
			pick_on_map_requested.emit("province")
	)
	TooltipLayer.set_tip(btn_map_cult_place, _om("god_btn_pick_place_map", "tip", {}, btn_map_cult_place.text))
	cult_box.add_child(btn_map_cult_place)

	var pv_cult: Dictionary = _safe_preview("create_cultivator", {"place_id": _forge_cult_place_id})
	var cult_count: int = int(
		pv_cult.get("before", pv_cult.get("current_count", pv_cult.get("spawned_count", pv_cult.get("count", 0))))
	)
	var cult_cap: int = maxi(
		1, int(pv_cult.get("cap", pv_cult.get("max_god_created_cultivators", FORGE_CULTIVATOR_CAP)))
	)
	var lbl_cult_cap := _paper_lbl(
		cult_box,
		_om("god_cap_cultivators", "text", {"count": cult_count, "cap": cult_cap}, "{count} / {cap} forged cultivators"),
		11,
		Color("#4D3D2B")
	)
	lbl_cult_cap.name = "LblForgeCultCap"

	var btn_forge_cult := Button.new()
	btn_forge_cult.name = "BtnForgeCultivator"
	btn_forge_cult.text = _om("god_btn_create_cultivator", "name", {}, "Forge Cultivator")
	btn_forge_cult.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_forge_cult, "seal_thien_dao", 0.0, 32.0)
	btn_forge_cult.pressed.connect(
		func() -> void:
			if _busy:
				return
			var payload := {
				"name": _forge_cult_name.strip_edges(),
				"realm_index": clampi(_forge_cult_realm, 0, maxi(0, _catalog_realms.size() - 1)),
				"element": _forge_cult_element,
				"sect_id": _forge_cult_sect_id,
				"place_id": _forge_cult_place_id,
				"purse_lt": clampi(_forge_cult_purse, 0, int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))),
				"traits": [_forge_cult_trait_id] if _forge_cult_trait_id != "" else [],
				"expected_state_revision": _forge_target_rev("cult_place"),
			}
			op_requested.emit("create_cultivator", payload, false)
	)
	var cult_at_cap: bool = str(pv_cult.get("reason", "")) == "god_created_cap_exceeded"
	_register_mutating_button(
		btn_forge_cult,
		_om("god_btn_create_cultivator", "tip", {}, btn_forge_cult.text),
		_forge_cult_place_id == "" or cult_at_cap,
		_format_preview_error(pv_cult) if cult_at_cap else _om("err_missing_place_id", "text", {}, "Select a target place first.")
	)
	cult_box.add_child(btn_forge_cult)

	# --- Foldable 3: Drop Relic Lure ---
	var fc_relic := FoldableContainer.new()
	_body_col.add_child(fc_relic)
	var col_relic := _style_foldable(
		fc_relic, "rf_drop_relic", _om("god_sec_drop_relic", "name", {}, "Drop Relic Lure")
	)

	var relic_box := _make_paper_box(col_relic, "ForgeRelicBox")
	_paper_lbl(relic_box, _om("god_field_tier", "name", {}, "Relic Tier"), 11, Illustrated.GILT)
	var opt_relic_tier := OptionButton.new()
	opt_relic_tier.name = "OptForgeRelicTier"
	_style_option_btn(opt_relic_tier)
	for ti in range(1, 5):
		opt_relic_tier.add_item(_forge_tier_label(ti), ti)
	_forge_relic_tier = clampi(_forge_relic_tier, 1, 4)
	opt_relic_tier.select(_forge_relic_tier - 1)
	opt_relic_tier.item_selected.connect(func(idx: int) -> void: _forge_relic_tier = clampi(idx + 1, 1, 4))
	relic_box.add_child(opt_relic_tier)

	_paper_lbl(relic_box, _om("god_field_element", "name", {}, "Element"), 11, Illustrated.GILT)
	var opt_relic_elem := OptionButton.new()
	opt_relic_elem.name = "OptForgeRelicElement"
	_style_option_btn(opt_relic_elem)
	var sel_re_idx: int = 0
	for ei in FORGE_ELEMENTS.size():
		var ek: String = FORGE_ELEMENTS[ei]
		opt_relic_elem.add_item(_forge_element_label(ek), ei)
		if ek == _forge_relic_element:
			sel_re_idx = ei
	opt_relic_elem.select(sel_re_idx)
	opt_relic_elem.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < FORGE_ELEMENTS.size():
				_forge_relic_element = FORGE_ELEMENTS[idx]
	)
	relic_box.add_child(opt_relic_elem)

	_paper_lbl(relic_box, _om("god_field_drop_site", "name", {}, "Drop Site"), 11, Illustrated.GILT)
	_add_picker_selector(
		relic_box,
		_om("god_field_drop_site", "name", {}, "Drop Site"),
		_place_name(_forge_relic_place_id),
		_cached_places,
		func(ch: Dictionary) -> void:
			_forge_relic_place_id = str(ch.get("id", ""))
			_map_pick_rev_by_slot.erase("relic_place")
			_rebuild_active_tab(),
		"BtnPickForgeRelicPlace"
	)

	var btn_map_relic_tile := Button.new()
	btn_map_relic_tile.name = "BtnPickMapForgeRelicTile"
	var is_vi_pick: bool = _loc() != null and _loc().active_locale().strip_edges().to_lower().begins_with("vi")
	var raw_pick_lbl: String = _om(
		"god_btn_pick_tile_map",
		"name",
		{},
		"Chọn Châu Đích trên Bản Đồ" if is_vi_pick else "Pick Target Province on Map"
	)
	if raw_pick_lbl.to_lower().contains("drop tile"):
		raw_pick_lbl = "Pick Target Province on Map"
	elif raw_pick_lbl.to_lower().contains("ô rơi"):
		raw_pick_lbl = "Chọn Châu Đích trên Bản Đồ"
	btn_map_relic_tile.text = raw_pick_lbl
	btn_map_relic_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_map_relic_tile, "badge_observer_eye", 0.0, 30.0)
	btn_map_relic_tile.pressed.connect(
		func() -> void:
			if _busy:
				return
			_pending_map_pick_slot = "relic_place"
			pick_on_map_requested.emit("tile_drop")
	)
	TooltipLayer.set_tip(btn_map_relic_tile, _om("god_btn_pick_tile_map", "tip", {}, btn_map_relic_tile.text))
	relic_box.add_child(btn_map_relic_tile)

	var pv_relic: Dictionary = _safe_preview(
		"drop_relic_lure", {"place_id": _forge_relic_place_id, "element": _forge_relic_element}
	)
	var relic_count: int = int(
		pv_relic.get("before", pv_relic.get("current_count", pv_relic.get("relic_count", pv_relic.get("count", 0))))
	)
	var relic_cap: int = maxi(
		1, int(pv_relic.get("cap", pv_relic.get("max_unowned_map_relics", FORGE_RELIC_LURE_CAP)))
	)
	var lbl_relic_cap := _paper_lbl(
		relic_box,
		_om("god_cap_relics", "text", {"count": relic_count, "cap": relic_cap}, "{count} / {cap} unowned map relics"),
		11,
		Illustrated.GILT
	)
	lbl_relic_cap.name = "LblForgeRelicCap"
	_paper_lbl(
		relic_box,
		_om("god_relic_note", "text", {}, "Zero Spirit Stones minted; excluded from regional market supply."),
		11,
		Color("#4D3D2B")
	)

	var btn_drop_relic := Button.new()
	btn_drop_relic.name = "BtnDropRelicLure"
	btn_drop_relic.text = _om("god_btn_drop_relic", "name", {}, "Drop Relic Lure")
	btn_drop_relic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_drop_relic, "badge_cat_relic", 0.0, 32.0)
	btn_drop_relic.pressed.connect(
		func() -> void:
			if _busy:
				return
			var payload := {
				"place_id": _forge_relic_place_id,
				"tier": clampi(_forge_relic_tier, 1, 4),
				"element": _forge_relic_element,
				"expected_state_revision": _forge_target_rev("relic_place"),
			}
			op_requested.emit("drop_relic_lure", payload, false)
	)
	var relic_at_cap: bool = str(pv_relic.get("reason", "")) == "relic_lure_cap_exceeded"
	_register_mutating_button(
		btn_drop_relic,
		_om("god_btn_drop_relic", "tip", {}, btn_drop_relic.text),
		_forge_relic_place_id == "" or relic_at_cap,
		_format_preview_error(pv_relic) if relic_at_cap else _om("map_pick_tile_drop", "text", {}, "Pick a drop site first.")
	)
	relic_box.add_child(btn_drop_relic)

	# --- Foldable 4: Found Sect ---
	var fc_fsect := FoldableContainer.new()
	_body_col.add_child(fc_fsect)
	var col_fsect := _style_foldable(
		fc_fsect, "rf_found_sect", _om("god_sec_found_sect", "name", {}, "Found Sect")
	)

	var fsect_box := _make_paper_box(col_fsect, "ForgeFoundSectBox")
	_paper_lbl(fsect_box, _om("god_field_name", "name", {}, "Name"), 11, Illustrated.GILT)
	var le_sect_name := LineEdit.new()
	le_sect_name.name = "InputForgeSectName"
	le_sect_name.text = _forge_sect_name
	le_sect_name.placeholder_text = _om("god_placeholder_sect_name", "text", {}, "Enter new sect name...")
	_style_paper_line_edit(le_sect_name)
	le_sect_name.text_changed.connect(func(nt: String) -> void: _forge_sect_name = nt)
	fsect_box.add_child(le_sect_name)

	_paper_lbl(fsect_box, _om("god_field_founder", "name", {}, "Founder"), 11, Illustrated.GILT)
	_add_picker_selector(
		fsect_box,
		_om("god_field_founder", "name", {}, "Founder"),
		_npc_name(_forge_sect_founder_id),
		_cached_npcs,
		func(ch: Dictionary) -> void:
			_forge_sect_founder_id = str(ch.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickForgeSectFounder"
	)

	_paper_lbl(fsect_box, _om("god_field_alignment", "name", {}, "Alignment"), 11, Illustrated.GILT)
	var opt_sect_align := OptionButton.new()
	opt_sect_align.name = "OptForgeSectAlignment"
	_style_option_btn(opt_sect_align)
	var sel_al_idx: int = 0
	for ai in FORGE_ALIGNMENTS.size():
		var ak: String = FORGE_ALIGNMENTS[ai]
		opt_sect_align.add_item(_forge_alignment_label(ak), ai)
		if ak == _forge_sect_alignment:
			sel_al_idx = ai
	opt_sect_align.select(sel_al_idx)
	opt_sect_align.item_selected.connect(
		func(idx: int) -> void:
			if idx >= 0 and idx < FORGE_ALIGNMENTS.size():
				_forge_sect_alignment = FORGE_ALIGNMENTS[idx]
	)
	fsect_box.add_child(opt_sect_align)

	_paper_lbl(fsect_box, _om("god_field_treasury", "name", {}, "Starting Treasury"), 11, Illustrated.GILT)
	var sp_sect_treas := SpinBox.new()
	sp_sect_treas.name = "SpinForgeSectTreasury"
	sp_sect_treas.min_value = 0
	sp_sect_treas.max_value = int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))
	sp_sect_treas.step = 5000
	sp_sect_treas.value = clampi(_forge_sect_treasury, 0, int(sp_sect_treas.max_value))
	_style_spinbox(sp_sect_treas)
	sp_sect_treas.value_changed.connect(func(nv: float) -> void: _forge_sect_treasury = int(round(nv)))
	fsect_box.add_child(sp_sect_treas)

	_paper_lbl(fsect_box, _om("god_field_seat", "name", {}, "Sect Seat"), 11, Illustrated.GILT)
	_add_picker_selector(
		fsect_box,
		_om("god_field_seat", "name", {}, "Sect Seat"),
		_place_name(_forge_sect_place_id),
		_cached_places,
		func(ch: Dictionary) -> void:
			_forge_sect_place_id = str(ch.get("id", ""))
			_map_pick_rev_by_slot.erase("sect_place")
			_rebuild_active_tab(),
		"BtnPickForgeSectPlace"
	)

	var btn_map_sect_place := Button.new()
	btn_map_sect_place.name = "BtnPickMapForgeSectPlace"
	btn_map_sect_place.text = _om("god_btn_pick_province_map", "name", {}, "Pick Province on Map")
	btn_map_sect_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_map_sect_place, "badge_observer_eye", 0.0, 30.0)
	btn_map_sect_place.pressed.connect(
		func() -> void:
			if _busy:
				return
			_pending_map_pick_slot = "sect_place"
			pick_on_map_requested.emit("province")
	)
	TooltipLayer.set_tip(btn_map_sect_place, _om("god_btn_pick_province_map", "tip", {}, btn_map_sect_place.text))
	fsect_box.add_child(btn_map_sect_place)

	var btn_found_sect := Button.new()
	btn_found_sect.name = "BtnFoundSect"
	btn_found_sect.text = _om("god_btn_found_sect", "name", {}, "Found Sect")
	btn_found_sect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_found_sect, "sect_founded", 0.0, 32.0)
	btn_found_sect.pressed.connect(
		func() -> void:
			if _busy:
				return
			var payload := {
				"name": _forge_sect_name.strip_edges(),
				"place_id": _forge_sect_place_id,
				"founder_id": _forge_sect_founder_id,
				"alignment": _forge_sect_alignment,
				"treasury_lt": clampi(_forge_sect_treasury, 0, int(_interventions_cfg.get("max_divine_stones_per_op", 1000000))),
				"expected_state_revision": _forge_target_rev("sect_place"),
			}
			op_requested.emit("found_sect", payload, false)
	)
	_register_mutating_button(
		btn_found_sect,
		_om("god_btn_found_sect", "tip", {}, btn_found_sect.text),
		_forge_sect_place_id == "",
		_om("map_pick_province", "text", {}, "Select a province first.")
	)
	fsect_box.add_child(btn_found_sect)

	# --- Foldable 5: Bless Bloodline ---
	var fc_bless := FoldableContainer.new()
	_body_col.add_child(fc_bless)
	var col_bless := _style_foldable(
		fc_bless, "rf_bless_bloodline", _om("god_sec_bless_bloodline", "name", {}, "Bless Bloodline")
	)

	var bless_box := _make_paper_box(col_bless, "ForgeBlessBox")
	_paper_lbl(bless_box, _om("god_field_lineage", "name", {}, "Dao Lineage"), 11, Illustrated.GILT)
	var lin_items: Array[Dictionary] = [
		{"id": "", "label": _om("god_lineage_auto", "name", {}, "From Selected Cultivator"), "sub": ""}
	]
	lin_items.append_array(_cached_lineages)
	var lin_lbl: String = _label_for_id(
		lin_items,
		_forge_bless_lineage_id,
		_om("god_lineage_auto", "name", {}, "From Selected Cultivator")
	)
	_add_picker_selector(
		bless_box,
		_om("god_field_lineage", "name", {}, "Dao Lineage"),
		lin_lbl,
		lin_items,
		func(ch: Dictionary) -> void:
			_forge_bless_lineage_id = str(ch.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickForgeLineage"
	)

	_paper_lbl(bless_box, _om("god_field_recipient", "name", {}, "Lineage Bearer"), 11, Illustrated.GILT)
	_add_picker_selector(
		bless_box,
		_om("god_field_recipient", "name", {}, "Lineage Bearer"),
		_npc_name(_forge_bless_person_id),
		_cached_npcs,
		func(ch: Dictionary) -> void:
			_forge_bless_person_id = str(ch.get("id", ""))
			_rebuild_active_tab(),
		"BtnPickForgeBlessPerson"
	)

	_paper_lbl(
		bless_box,
		_om("god_bless_note", "text", {}, "Inheritable blessing capped at +8% cultivation and +3% breakthrough (zero Spirit Stones minted)."),
		11,
		Color("#4D3D2B")
	)

	var btn_bless := Button.new()
	btn_bless.name = "BtnBlessBloodline"
	btn_bless.text = _om("god_btn_bless_bloodline", "name", {}, "Bless Bloodline")
	btn_bless.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_bless, "badge_star_dao", 0.0, 32.0)
	btn_bless.pressed.connect(
		func() -> void:
			if _busy:
				return
			var payload := {
				"lineage_id": _forge_bless_lineage_id,
				"person_id": _forge_bless_person_id,
				"expected_state_revision": _expected_rev(),
			}
			op_requested.emit("bless_bloodline", payload, false)
	)
	_register_mutating_button(
		btn_bless,
		_om("god_btn_bless_bloodline", "tip", {}, btn_bless.text),
		_forge_bless_lineage_id == "" and _forge_bless_person_id == "",
		_om("err_lineage_not_found", "text", {}, "Select an existing Dao lineage or a living cultivator first.")
	)
	bless_box.add_child(btn_bless)

	# --- Foldable 6: Shatter Sect (IRREVERSIBLE CINNABAR CONFIRM) ---
	var fc_shatter := FoldableContainer.new()
	_body_col.add_child(fc_shatter)
	var col_shatter := _style_foldable(
		fc_shatter, "rf_shatter_sect", _om("god_sec_shatter_sect", "name", {}, "Shatter Sect")
	)

	var shatter_box := _make_paper_box(col_shatter, "ForgeShatterBox")
	_paper_lbl(shatter_box, _om("god_field_target_sect", "name", {}, "Target Sect"), 11, Illustrated.GILT)
	_add_picker_selector(
		shatter_box,
		_om("god_field_target_sect", "name", {}, "Target Sect"),
		_sect_name(_forge_shatter_sect_id),
		_cached_sects,
		func(ch: Dictionary) -> void:
			_forge_shatter_sect_id = str(ch.get("id", ""))
			if _forge_shatter_conqueror_id == _forge_shatter_sect_id:
				_forge_shatter_conqueror_id = ""
			_map_pick_rev_by_slot.erase("shatter_sect")
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickForgeShatterSect"
	)

	var btn_map_shatter_sect := Button.new()
	btn_map_shatter_sect.name = "BtnPickMapForgeShatterSect"
	btn_map_shatter_sect.text = _om("god_btn_pick_sect_map", "name", {}, "Pick Sect on Map")
	btn_map_shatter_sect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_map_shatter_sect, "badge_observer_eye", 0.0, 30.0)
	btn_map_shatter_sect.pressed.connect(
		func() -> void:
			if _busy:
				return
			_pending_map_pick_slot = "shatter_sect"
			pick_on_map_requested.emit("sect")
	)
	TooltipLayer.set_tip(btn_map_shatter_sect, _om("god_btn_pick_sect_map", "tip", {}, btn_map_shatter_sect.text))
	shatter_box.add_child(btn_map_shatter_sect)

	_paper_lbl(shatter_box, _om("god_field_conqueror_sect", "name", {}, "Conqueror (Optional)"), 11, Illustrated.GILT)
	var conq_items: Array[Dictionary] = [
		{"id": "", "label": _om("god_conqueror_none", "name", {}, "None (Auto-Assign Lands)"), "sub": ""}
	]
	for s_it in _cached_sects:
		if str(s_it.get("id", "")) != _forge_shatter_sect_id:
			conq_items.append(s_it)
	var conq_lbl: String = (
		_sect_name(_forge_shatter_conqueror_id)
		if _forge_shatter_conqueror_id != ""
		else _om("god_conqueror_none", "name", {}, "None (Auto-Assign Lands)")
	)
	_add_picker_selector(
		shatter_box,
		_om("god_field_conqueror_sect", "name", {}, "Conqueror (Optional)"),
		conq_lbl,
		conq_items,
		func(ch: Dictionary) -> void:
			_forge_shatter_conqueror_id = str(ch.get("id", ""))
			_armed_confirm.clear()
			_rebuild_active_tab(),
		"BtnPickForgeConquerorSect"
	)

	var shatter_blocked: bool = _forge_shatter_sect_id == ""
	var shatter_block_msg: String = ""
	if _forge_shatter_sect_id != "":
		var pv_shatter: Dictionary = _safe_preview(
			"shatter_sect",
			{"sect_id": _forge_shatter_sect_id, "conqueror_sect_id": _forge_shatter_conqueror_id}
		)
		var sh_reason: String = str(pv_shatter.get("reason", "")).strip_edges()
		if (
			not bool(pv_shatter.get("ok", false))
			and sh_reason != ""
			and not sh_reason.ends_with("_unavailable")
			and not sh_reason.ends_with("_invalid_preview")
			and sh_reason not in [
				"unavailable",
				"unknown_op",
				"unsupported_op",
				"missing_context",
			]
		):
			shatter_blocked = true
			shatter_block_msg = _format_preview_error(pv_shatter)
			_paper_lbl(shatter_box, shatter_block_msg, 11, RosewoodTheme.semantic_bad_paper())

	# Launcher stays wood/brass (R-3); cinnabar #84191B appears ONLY on final confirmation commit button!
	var btn_arm_shatter := Button.new()
	btn_arm_shatter.name = "BtnArmShatterSect"
	btn_arm_shatter.text = _om("god_btn_arm_shatter", "name", {}, "Prepare Sect Shatter...")
	btn_arm_shatter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_wood_action(btn_arm_shatter, "badge_warn_brass", 0.0, 32.0)
	var cap_sname: String = _sect_name(_forge_shatter_sect_id)
	btn_arm_shatter.pressed.connect(
		func() -> void:
			if _busy or _forge_shatter_sect_id == "":
				return
			var shatter_lines: Array[String] = [
				_om(
					"god_confirm_shatter_warn",
					"text",
					{"sect": cap_sname},
					"Shattering {sect} settles open auctions, transfers its regions and vassals to the conqueror or nearest surviving sect, splits half its treasury into the ruin stash, and permanently turns its seat into a Ruin either way."
				)
			]
			var shatter_cd_note: String = _shatter_checkpoint_note_line(true)
			if shatter_cd_note != "":
				shatter_lines.append(shatter_cd_note)
			_armed_confirm = {
				"key": "rf_shatter_sect",
				"title": _om("god_confirm_shatter_title", "name", {}, "Confirm: Shatter Sect"),
				"lines": shatter_lines,
				"confirm_label": _om("god_btn_confirm_shatter", "name", {}, "Shatter Sect"),
				"is_cinnabar": true,
				"expected_state_revision": _forge_target_rev("shatter_sect"),
			}
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_arm_shatter,
		_om("god_btn_arm_shatter", "tip", {}, btn_arm_shatter.text),
		shatter_blocked,
		shatter_block_msg if shatter_block_msg != "" else _om("map_pick_sect", "text", {}, "Select a living sect first.")
	)
	shatter_box.add_child(btn_arm_shatter)

	var armed_shatter_rev: int = int(_armed_confirm.get("expected_state_revision", _forge_target_rev("shatter_sect")))
	_render_inline_confirm(
		shatter_box,
		"rf_shatter_sect",
		func() -> void:
			var payload := {
				"sect_id": _forge_shatter_sect_id,
				"conqueror_sect_id": _forge_shatter_conqueror_id,
				"expected_state_revision": armed_shatter_rev,
			}
			op_requested.emit("shatter_sect", payload, true)
	)
