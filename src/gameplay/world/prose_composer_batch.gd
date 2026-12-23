class_name ProseComposerBatch
extends RefCounted
## Single-pass bilingual batch helper for [ProseComposer] (EN + VI + name masks).
##
## Produces byte-for-byte identical `en`, `vi`, `masked_en`, and `masked_vi` strings
## to calling `ProseComposer.compose_event` and `ProseComposer.mask_event_headline`
## separately for each locale, while pre-indexing EN/VI banks in bounded [WeakRef]-keyed
## read-only caches (zero strong refs to `Localization` or `WorldDB`), resolving shared
## event context once per event, and deduplicating paired EN/VI selection (4x -> 1x shared
## RNG draws & 2x bank reads) with a single local [RandomNumberGenerator] and FNV-1a suffixes.
##
## Architectural invariants:
## - Zero WorldDB mutation, zero `db._*` accesses, zero `src/ui/` imports.
## - Zero `session.rng` draws (ADR-0002).
## - Zero strong refs to `Localization` or `WorldDB`; bounded cache capacity (4 entries).

const _PC := preload("res://src/gameplay/world/prose_composer.gd")
const _NAT := preload("res://src/gameplay/world/prose_composer_native.gd")
const _MAX_BANK_CACHE: int = 4
const _MAX_OPT_CACHE: int = 512
const _MAX_INFLECT_CACHE: int = 1024

# Bounded WeakRef-keyed read-only caches (invalidated on active_locale, doc, or records ref change).
static var _loc_bank_cache: Dictionary = {}
static var _pair_bank_cache: Dictionary = {}

# Core / cause / grammar bitmask flags and coda direction codes.
const _CF_TARGET: int = 1; const _CF_ITEM: int = 2; const _CF_LINEAGE: int = 4; const _CF_SECT: int = 8
const _CF_OTHER_SECT: int = 16; const _CF_PLACE: int = 32; const _CF_TITLE: int = 64; const _CF_ERA: int = 128
const _CF_NEW_TRAIT: int = 256; const _CF_FB_MASK: int = 511; const _CF_FRONTED: int = 512
const _CF_INTERIOR: int = 1024; const _CF_LEAVING: int = 2048; const _CF_REDUNDANT_RUIN: int = 4096
const _CF_BEG_ACTOR: int = 8192; const _CF_HAS_COMMA: int = 16384
const _CAF_ITEM: int = 1; const _CAF_PLACE: int = 2; const _CAF_SECT: int = 4
const _GF_BEG_FRAME: int = 1; const _GF_BEG_OPEN: int = 2; const _GF_BEG_OPEN_LOW: int = 4
const _GF_SEMI_CODA: int = 8; const _GF_SEMI_INFLECT: int = 16
const _GF_HAS_OPEN_LOW: int = 32; const _GF_HAS_INFLECT_CAP: int = 64
const _DIR_NEUTRAL: int = 0; const _DIR_POS: int = 1; const _DIR_NEG: int = 2

# Pre-encoded UTF-8 slot suffixes for bit-identical FNV-1a continuation.
const _SUF_CORE: PackedByteArray = [99, 111, 114, 101]; const _SUF_OPEN: PackedByteArray = [111, 112, 101, 110]
const _SUF_FBANK: PackedByteArray = [102, 98, 97, 110, 107]; const _SUF_INFLECT: PackedByteArray = [105, 110, 102, 108, 101, 99, 116]
const _SUF_FP0: PackedByteArray = [102, 112, 48]; const _SUF_FP1: PackedByteArray = [102, 112, 49]
const _SUF_FP2: PackedByteArray = [102, 112, 50]; const _SUF_FP3: PackedByteArray = [102, 112, 51]
const _SUF_FP4: PackedByteArray = [102, 112, 52]; const _SUF_FP5: PackedByteArray = [102, 112, 53]
const _SUF_FP6: PackedByteArray = [102, 112, 54]; const _SUF_FP7: PackedByteArray = [102, 112, 55]
const _SUF_CODA: PackedByteArray = [99, 111, 100, 97]; const _SUF_CODA_LEAD: PackedByteArray = [99, 111, 100, 97, 95, 108, 101, 97, 100]
const _SUF_LOC_OR_SECT: PackedByteArray = [108, 111, 99, 95, 111, 114, 95, 115, 101, 99, 116]
const _SUF_CAUSE_ITEM: PackedByteArray = [99, 97, 117, 115, 101, 95, 105, 116, 101, 109]
const _SUF_CAUSE_SECT: PackedByteArray = [99, 97, 117, 115, 101, 95, 115, 101, 99, 116]
const _SUF_CAUSE_PLACE: PackedByteArray = [99, 97, 117, 115, 101, 95, 112, 108, 97, 99, 101]
const _SUF_CAUSE: PackedByteArray = [99, 97, 117, 115, 101]; const _SUF_C_ANCH: PackedByteArray = [99, 95, 97, 110, 99, 104]
const _SUF_CK: PackedByteArray = [99, 107]; const _SUF_GRAMMAR: PackedByteArray = [103, 114, 97, 109, 109, 97, 114]
const _SUF_LOC_IN: PackedByteArray = [108, 111, 99, 95, 105, 110]; const _SUF_LOC_LD: PackedByteArray = [108, 111, 99, 95, 108, 100]
const _SUF_SEC_IN: PackedByteArray = [115, 101, 99, 95, 105, 110]; const _SUF_SEC_LD: PackedByteArray = [115, 101, 99, 95, 108, 100]
const _FP_SUFS := [_SUF_FP0, _SUF_FP1, _SUF_FP2, _SUF_FP3, _SUF_FP4, _SUF_FP5, _SUF_FP6, _SUF_FP7]
const _EMPTY_PSA: PackedStringArray = []; const _EMPTY_I32: PackedInt32Array = []; const _EMPTY_U8: PackedByteArray = []

const _CORE_BANK_NAMES: PackedStringArray = [
	"cores_arc_stage", "cores_arc_fallback", "cores_milestone_intent", "cores_milestone_outcome",
	"cores_memory_entry", "cores_trait_shift", "cores_lineage_founded", "cores_coloc_duel",
	"cores_coloc_bond", "cores_coloc_betrayal", "cores_dynamic_era_shift", "cores_great_power_shift",
	"cores_ruin_formed", "cores_sect_shattered", "cores_sect_schism", "cores_sect_succession",
	"cores_war_declared", "cores_war_ended", "cores_ht_ascended", "cores_ht_fallen",
	"cores_artifact_chronicle", "cores_npc_event", "cores_tie_end",
]
const _SLOT_PLACE_KEYS: PackedStringArray = ["place_name", "place", "place_id"]
const _SLOT_ITEM_KEYS: PackedStringArray = ["item_name", "art_name", "relic_name", "item", "created_name", "relic_id", "item_id"]
const _TOK_ACTOR_KEYS: PackedStringArray = ["actor_name", "actor", "lead_a_name", "lead_a", "founder_name", "founder", "survivor_name", "survivor", "winner_name", "winner", "a_name", "a"]
const _TOK_TARGET_KEYS: PackedStringArray = ["target_name", "target", "other_name", "other", "partner_name", "partner", "lead_b_name", "lead_b", "foil_name", "foil", "fallen_name", "fallen", "loser_name", "loser", "protege_name", "protege", "b_name", "b"]
const _TOK_SECT_KEYS: PackedStringArray = ["parent_sect_name", "parent_sect", "sect_name", "sect", "parent_sect_id", "sect_id"]
const _TOK_OTHER_SECT_KEYS: PackedStringArray = ["splinter_sect_name", "splinter_sect", "other_sect_name", "other_sect", "splinter_sect_id", "other_sect_id"]
const _TOK_LIN_KEYS: PackedStringArray = ["lineage_name", "created_name", "title", "arc_title"]
const _TOK_TITLE_KEYS: PackedStringArray = ["lineage_name", "title", "arc_title", "name"]
const _INTERIOR_PROBES: PackedStringArray = ["mountain gate", "sơn môn", "inner hall", "nội điện", "council hall", "nghị sự", "sanctum", "ancestral hall", "từ đường", "holy peak", "thánh sơn"]
const _RUINED_FIX_FROM: PackedStringArray = ["of Ruined Abode", "at Ruined Abode", "near Ruined Abode", "within Ruined Abode", "outside Ruined Abode", "in Ruined Abode", "beside Ruined Abode"]
const _RUINED_FIX_TO: PackedStringArray = ["of the Ruined Abode", "at the Ruined Abode", "near the Ruined Abode", "within the Ruined Abode", "outside the Ruined Abode", "in the Ruined Abode", "beside the Ruined Abode"]
const _SAN_FROM: PackedStringArray = [" ,", " .", " ;", " :", " !", " ?", " )", "( ", "()", ", ,", ",,", "; ;", ";;", ",.", ";.", ":.", "— .", "—.", "—,", ", —", ".."]
const _SAN_TO: PackedStringArray = [",", ".", ";", ":", "!", "?", ")", "(", "", ",", ",", ";", ";", ".", ".", ".", ".", ".", ",", " —", "."]
const _LEAD_PUNCT: PackedStringArray = [", ", "; ", ": ", "— ", "- ", ",", ";", ":"]
const _GRAMMAR_CATS: PackedStringArray = ["with_place_caused", "with_place", "with_sect_caused", "with_sect", "macro", "base_caused", "base"]
const _MASK_TOKENS: PackedStringArray = ["<NAME>", "<NAME>", "<PLACE>", "<SECT>", "<SECT>", "<ITEM>", "<LINEAGE>"]
const _MOURNING_GD_IDX: PackedInt32Array = [1, 2, 4, 7]
const _WEDDING_TD_IDX: PackedInt32Array = [0, 1, 4, 8, 11, 14, 20]
const _MARTIAL_COMBAT_EXCL: PackedInt32Array = [14, 20, 21, 32, 34]
const _BETRAYAL_GRUDGE_CK: PackedStringArray = ["rivalry", "sect_standing", "border_claim", "trade_dispute"]
const _BETRAYAL_THEFT_CK: PackedStringArray = ["relic_claim", "trade_dispute", "betrayal_motive"]
const _BETRAYAL_DEF_CK: PackedStringArray = ["betrayal_motive", "betrayal_motive", "betrayal_motive", "sect_standing", "relic_claim", "trade_dispute"]
const _DUEL_LETHAL_CK: PackedStringArray = ["blood_feud", "broken_oath", "border_claim", "relic_claim", "war_enemy"]
const _DUEL_DEF_CK: PackedStringArray = ["duel_honor", "rivalry", "sect_standing", "border_claim", "relic_claim", "trade_dispute"]
const _CLAUSE_IDX := {"frame": 0, "open": 1, "open_low": 2, "core": 3, "cause": 4, "inflect": 5, "inflect_cap": 6, "coda": 7, "coda_lead": 8, "loc_inline": 9, "loc_lead": 10, "sect_inline": 11, "sect_lead": 12}
const _ENTITY_IDX := {"actor": 0, "target": 1, "place": 2, "sect": 3, "other_sect": 4, "item": 5, "lineage": 6, "title": 7, "era": 8, "realm": 9, "new_trait": 10, "old_trait": 11, "element": 12, "family": 13}

# O(1) alias tables matching ProseComposer core/cause selection verbatim.
const _MO_SETBACK_MAP := {"usurp_elder_seat": "repelled", "claim_sect_elder_seat": "elder_claim_repelled", "avenge_fallen_kin": "avenge_failed", "alchemy_grand_concoction": "cauldron_ruined", "pilgrimage_holy_peak": "pilgrimage_repelled", "seclusion_trial": "scarred", "take_protege": "sought_protege"}
const _MO_KIND_MAP := {"take_protege": "took_protege", "usurp_elder_seat": "usurped_elder", "claim_sect_elder_seat": "claimed_elder_seat", "avenge_fallen_kin": "avenged_kin", "alchemy_grand_concoction": "grand_concoction", "pilgrimage_holy_peak": "holy_pilgrimage", "found_branch_clan": "founded_clan", "seclusion_trial": "seclusion_insight"}
const _MO_OC_ALIAS := {"usurped": "usurped_elder", "enlightened": "seclusion_insight", "pilgrimage_insight": "ruin_pilgrimage", "alchemy_setback": "cauldron_ruined"}
const _BOND_ALIAS := {"ket_nghia": "sworn", "su_do": "master_disciple", "friendship": "friend", "reconciliation": "reconcile"}
const _GP_ALIAS := {"hegemon_changed": "hegemon_change", "entered_top6": "top6_enter", "exited_top6": "top6_exit"}
const _TIE_ALIAS := {"sworn": "ket_nghia", "sworn_bond": "ket_nghia", "brother": "ket_nghia", "sibling": "ket_nghia", "master_disciple": "su_do", "mentor": "su_do", "disciple": "su_do", "teacher": "su_do", "spouse": "dao_lu", "dao_companion": "dao_lu", "marriage": "dao_lu", "dao_lu_bond": "dao_lu", "friendship": "friend", "ally": "friend"}
const _FAM_CAUSE := {"blood_vendetta": "blood_feud", "forbidden_bond": "forbidden_bond", "relic_scramble": "relic_claim", "mentor_betrayal": "betrayal_motive", "prodigy_rivalry": "rivalry", "sect_schism": "sect_schism", "fallen_sect_revival": "sect_revival", "hermit_inheritance": "inheritance"}
const _HK_CAUSE := {"blood_feud": "blood_feud", "war_enemy": "war_enemy", "rival": "rivalry", "sect_duty": "sect_standing", "courtship": "forbidden_bond"}

# Immutable O(1) lookup tables mirroring ProseComposer echo/grammar checks byte-for-byte.
const _FRAME_STOP := {"that": true, "with": true, "from": true, "into": true, "over": true, "when": true, "this": true, "their": true, "they": true, "them": true, "were": true, "have": true, "been": true, "will": true, "would": true, "could": true, "after": true, "before": true, "under": true, "across": true, "along": true, "while": true, "where": true, "about": true, "above": true, "below": true, "through": true, "past": true, "near": true, "around": true, "amid": true, "beside": true, "behind": true, "beyond": true, "between": true, "outside": true, "inside": true, "just": true, "even": true, "soon": true, "right": true, "shortly": true, "moment": true, "hour": true, "turn": true, "trong": true, "những": true, "người": true, "không": true, "chẳng": true, "trước": true, "giữa": true, "ngay": true, "đúng": true, "khi": true, "lúc": true, "khắp": true, "quanh": true, "ngoài": true, "trên": true, "dưới": true, "theo": true, "từng": true}
const _ECHO_STOP := {"that": true, "with": true, "from": true, "into": true, "over": true, "when": true, "this": true, "their": true, "they": true, "them": true, "were": true, "have": true, "been": true, "will": true, "would": true, "could": true, "after": true, "before": true, "under": true, "across": true, "along": true, "while": true, "where": true, "about": true, "above": true, "below": true, "through": true, "past": true, "near": true, "around": true, "amid": true, "beside": true, "behind": true, "beyond": true, "between": true, "outside": true, "inside": true, "within": true, "without": true, "toward": true, "against": true, "during": true, "until": true, "once": true, "trong": true, "những": true, "người": true, "không": true, "chẳng": true, "trước": true, "giữa": true, "ngay": true, "đúng": true, "khắp": true, "quanh": true, "ngoài": true, "trên": true, "dưới": true, "theo": true, "từng": true}
const _SEMI_JOIN := {"guided": true, "backed": true, "driven": true, "held": true, "anchored": true, "spurred": true, "drawn": true, "forced": true, "pressed": true, "bound": true, "with": true, "without": true, "before": true, "while": true, "after": true, "through": true, "in": true, "for": true, "to": true, "until": true, "tending": true, "marking": true, "leaving": true, "drawing": true}
const _DANGLING_OPEN := {"after": true, "before": true, "with": true, "amid": true, "under": true, "beneath": true, "within": true, "without": true, "during": true, "through": true, "following": true, "despite": true, "while": true, "as": true, "when": true, "once": true, "until": true, "in": true, "on": true, "at": true, "by": true, "from": true, "behind": true, "beside": true, "beyond": true, "vowing": true, "refusing": true, "claiming": true, "stepping": true, "turning": true, "emerging": true, "citing": true, "proclaiming": true, "contesting": true, "seeking": true, "honoring": true, "bearing": true, "sweeping": true}
const _AS_PREV_EXCL := {"known": true, "marked": true, "crowned": true, "served": true, "regarded": true, "treated": true, "confirmed": true, "ratified": true, "proclaimed": true, "elevated": true, "ascended": true, "rose": true, "stepped": true, "recognized": true, "acknowledged": true, "named": true, "hailed": true, "chosen": true, "installed": true, "such": true, "well": true, "far": true, "long": true, "much": true, "soon": true, "same": true}
const _AS_NEXT_EXCL := {"a": true, "an": true, "one": true, "well": true, "if": true, "though": true, "sect": true, "new": true, "their": true, "his": true, "her": true, "its": true}
const _AS_NEXT2_THE_EXCL := {"new": true, "rightful": true, "sole": true, "undisputed": true, "supreme": true, "confirmed": true, "first": true, "last": true, "next": true, "acting": true, "paramount": true}

## Composes [param ev] in both English ([param loc_en]) and Vietnamese ([param loc_vi])
## and applies canonical proper-name masks in a single pass.
## Returns `{"en": String, "vi": String, "masked_en": String, "masked_vi": String}`.
## Falls back cleanly to separate [method ProseComposer.compose_event] and
## [method ProseComposer.mask_event_headline] calls when either provider is pseudo-locale
## or does not resolve to its expected EN/VI bank.
static func compose_bilingual_with_masks(loc_en, loc_vi, ev: Dictionary, db = null) -> Dictionary:
	if ev.is_empty(): return {"en": "", "vi": "", "masked_en": "", "masked_vi": ""}
	var prose: Dictionary = _PC._extract_prose_payload(ev)
	if prose.is_empty(): return {"en": "", "vi": "", "masked_en": "", "masked_vi": ""}
	var cid: String = str(prose.get("comp_id", "")).strip_edges().to_lower()
	if cid.is_empty(): return {"en": "", "vi": "", "masked_en": "", "masked_vi": ""}
	var loc_en_obj: Object = _PC._resolve_loc_provider(loc_en)
	var loc_vi_obj: Object = _PC._resolve_loc_provider(loc_vi)
	var en_act: String = str(loc_en_obj.call(&"active_locale")) if (loc_en_obj != null and loc_en_obj.has_method(&"active_locale")) else ""
	var vi_act: String = str(loc_vi_obj.call(&"active_locale")) if (loc_vi_obj != null and loc_vi_obj.has_method(&"active_locale")) else ""
	if en_act == _PC.PSEUDO_LOCALE or vi_act == _PC.PSEUDO_LOCALE: return _fallback_bilingual(loc_en, loc_vi, ev, db)
	var en_doc: Dictionary = _load_doc_fast(loc_en_obj); var vi_doc: Dictionary = _load_doc_fast(loc_vi_obj)
	var en_recs_v: Variant = en_doc.get("records", null); var vi_recs_v: Variant = vi_doc.get("records", null)
	if not (en_recs_v is Dictionary) or not (vi_recs_v is Dictionary): return _fallback_bilingual(loc_en, loc_vi, ev, db)
	var en_recs: Dictionary = en_recs_v as Dictionary; var vi_recs: Dictionary = vi_recs_v as Dictionary
	if en_recs.is_empty() or vi_recs.is_empty(): return _fallback_bilingual(loc_en, loc_vi, ev, db)
	var en_bank: Dictionary = _get_or_build_loc_bank(loc_en_obj, en_act, en_doc, en_recs)
	var vi_bank: Dictionary = _get_or_build_loc_bank(loc_vi_obj, vi_act, vi_doc, vi_recs)
	var en_dl: String = en_bank["doc_loc"] as String; var vi_dl: String = vi_bank["doc_loc"] as String
	if (en_bank["lang"] as String) != "en" or (vi_bank["lang"] as String) != "vi" or (not en_dl.is_empty() and not en_dl.begins_with("en")) or (not vi_dl.is_empty() and not vi_dl.begins_with("vi")):
		return _fallback_bilingual(loc_en, loc_vi, ev, db)

	var pair_bank: Dictionary = _get_or_build_pair_bank(en_bank, vi_bank)
	var slots: Dictionary = _PC._prepare_event_slots(ev, db)
	var eff_eid: String = str(ev.get("id", prose.get("event_id", ""))).strip_edges()
	if eff_eid.is_empty(): eff_eid = "anon:" + cid + ":" + _PC._slots_signature(slots)
	var ctx: Dictionary = _build_shared_context(loc_en_obj, loc_vi_obj, en_bank, vi_bank, slots, cid)
	var nat_res: Dictionary = _NAT.try_compose_bilingual(en_bank, vi_bank, pair_bank, cid, eff_eid, ctx, slots)
	if not nat_res.is_empty():
		return nat_res
	var en_tok: Dictionary = ctx["en_tokens"] as Dictionary; var vi_tok: Dictionary = ctx["vi_tokens"] as Dictionary
	var en_mask: PackedStringArray = ctx["en_mask"] as PackedStringArray; var vi_mask: PackedStringArray = ctx["vi_mask"] as PackedStringArray
	var cat: String = ctx["cat"] as String; var open_cat: String = "bond" if cat == "social" else ("general" if cat == "setback" else cat)
	var is_sky: bool = ctx["is_sky_or_peak"] as bool; var is_imp: bool = ctx["is_impersonal"] as bool
	var is_macro: bool = _PC._MACRO_COMP_IDS.has(cid); var is_pers: bool = _PC._PERSONAL_BOND_OR_DUEL_COMP_IDS.has(cid)
	var is_rsd: bool = ctx["is_ruin_solo_delve"] as bool; var mood_cat: String = ctx["mood_cat"] as String; var coda_cat: String = ctx["coda_cat"] as String
	var cause_elig: bool = _PC._CAUSE_ELIGIBLE_COMP_IDS.has(cid)
	var succ_vc: bool = (cid == "sect_succession" and ((ctx["succ_kind"] as String) == "violent" or (ctx["succ_kind"] as String) == "coup"))

	var ruin_alr: bool = (cid == "ruin_formed" or cid == "ruin_deepened") and (bool(ctx.get("already_ruined", false)) or _PC._is_already_ruined_place(en_tok["place"] as String) or _PC._is_already_ruined_place(vi_tok["place"] as String))
	var en_ce: Dictionary = _resolve_core_entry(en_bank, cid, en_tok, ruin_alr); var vi_ce: Dictionary = _resolve_core_entry(vi_bank, cid, vi_tok, ruin_alr)
	var en_cp: PackedStringArray = en_ce["pool"] as PackedStringArray; var vi_cp: PackedStringArray = vi_ce["pool"] as PackedStringArray
	if en_cp.is_empty() or vi_cp.is_empty(): return _fallback_bilingual(loc_en, loc_vi, ev, db)
	var en_cf_arr: PackedInt32Array = en_ce["flags"] as PackedInt32Array; var vi_cf_arr: PackedInt32Array = vi_ce["flags"] as PackedInt32Array
	var core_same: bool = (en_cp.size() == vi_cp.size() and (en_ce["solo"] as PackedInt32Array) == (vi_ce["solo"] as PackedInt32Array))
	var core_fidx: PackedInt32Array = _resolve_core_filtered_indices(cid, en_tok["target"] as String, en_ce, vi_ce, en_tok["place"] as String, vi_tok["place"] as String) if core_same else _EMPTY_I32

	# 9 mutable fallback slots: [target, item, lineage, sect, other_sect, place, title, era, new_trait].
	var en_w: PackedStringArray = [en_tok["target"] as String, en_tok["item"] as String, en_tok["lineage"] as String, en_tok["sect"] as String, en_tok["other_sect"] as String, en_tok["place"] as String, en_tok["title"] as String, en_tok["era"] as String, en_tok["new_trait"] as String]
	var vi_w: PackedStringArray = [vi_tok["target"] as String, vi_tok["item"] as String, vi_tok["lineage"] as String, vi_tok["sect"] as String, vi_tok["other_sect"] as String, vi_tok["place"] as String, vi_tok["title"] as String, vi_tok["era"] as String, vi_tok["new_trait"] as String]
	var en_m_it: String = en_w[1]; var en_m_sc: String = en_w[3]; var en_m_pl: String = en_w[5]
	var vi_m_it: String = vi_w[1]; var vi_m_sc: String = vi_w[3]; var vi_m_pl: String = vi_w[5]
	var en_c_vals: Array = []; en_c_vals.resize(13); var vi_c_vals: Array = []; vi_c_vals.resize(13)
	var en_e_vals: Array = []; en_e_vals.resize(14); var vi_e_vals: Array = []; vi_e_vals.resize(14)
	en_e_vals[0] = en_tok["actor"] as String; en_e_vals[9] = en_tok["realm_label"] as String; en_e_vals[11] = en_tok["old_trait"] as String; en_e_vals[12] = en_tok["element_label"] as String; en_e_vals[13] = en_tok["family_label"] as String
	vi_e_vals[0] = vi_tok["actor"] as String; vi_e_vals[9] = vi_tok["realm_label"] as String; vi_e_vals[11] = vi_tok["old_trait"] as String; vi_e_vals[12] = vi_tok["element_label"] as String; vi_e_vals[13] = vi_tok["family_label"] as String
	var en_unk_t: String = ""; var vi_unk_t: String = ""; var unk_t_ok: bool = false

	var en_inf_ns: Dictionary = {}; var vi_inf_ns: Dictionary = {}; var en_inf_b: Dictionary = {}; var vi_inf_b: Dictionary = {}
	if not is_imp:
		en_inf_ns = _get_inflection_pack(en_bank, en_tok, cid, false); vi_inf_ns = _get_inflection_pack(vi_bank, vi_tok, cid, false)
		en_inf_b = _get_inflection_pack(en_bank, en_tok, cid, true) if succ_vc else en_inf_ns
		vi_inf_b = _get_inflection_pack(vi_bank, vi_tok, cid, true) if succ_vc else vi_inf_ns
	var om: int = (1 if is_sky else 0) | (2 if (ctx["is_violent"] as bool) else 0) | (4 if (ctx["is_alchemy"] as bool) else 0) | (8 if is_imp else 0)
	var en_op_n: Dictionary = _get_opening_pack(en_bank, open_cat, cid, om); var vi_op_n: Dictionary = _get_opening_pack(vi_bank, open_cat, cid, om)
	var en_op_i: Dictionary = _get_opening_pack(en_bank, open_cat, cid, om | 16); var vi_op_i: Dictionary = _get_opening_pack(vi_bank, open_cat, cid, om | 16)
	var priv_f: bool = (cid == "memory_entry" or (ctx["is_private"] as bool))
	var en_wf: PackedInt32Array = en_bank["frame_w_priv" if priv_f else "frame_w_all"] as PackedInt32Array
	var vi_wf: PackedInt32Array = vi_bank["frame_w_priv" if priv_f else "frame_w_all"] as PackedInt32Array
	var f_pair_ok: bool = pair_bank["frame_priv_ok" if priv_f else "frame_all_ok"] as bool
	var li_m: int = (1 if is_sky else 0) | (2 if is_pers else 0); var si_m: int = (1 if is_rsd else 0) | (2 if is_pers else 0)
	var en_li: PackedStringArray = (en_bank["loc_in_packs"] as Array)[li_m] as PackedStringArray; var vi_li: PackedStringArray = (vi_bank["loc_in_packs"] as Array)[li_m] as PackedStringArray
	var en_ld: PackedStringArray = (en_bank["loc_ld_packs"] as Array)[1 if is_pers else 0] as PackedStringArray; var vi_ld: PackedStringArray = (vi_bank["loc_ld_packs"] as Array)[1 if is_pers else 0] as PackedStringArray
	var en_si: PackedStringArray = (en_bank["sec_in_packs"] as Array)[si_m] as PackedStringArray; var vi_si: PackedStringArray = (vi_bank["sec_in_packs"] as Array)[si_m] as PackedStringArray
	var en_sd: PackedStringArray = (en_bank["sec_ld_packs"] as Array)[1 if is_rsd else 0] as PackedStringArray; var vi_sd: PackedStringArray = (vi_bank["sec_ld_packs"] as Array)[1 if is_rsd else 0] as PackedStringArray
	var csig: String = "%s|%s|%d|%d|%d|%d|%d|%d|%s|%d|%d|" % [mood_cat, coda_cat, 1 if ctx["is_combat_duel"] else 0, 1 if ctx["is_drawn_war"] else 0, 1 if ctx["is_mourning"] else 0, 1 if ctx["is_ruin_sect_fall"] else 0, 1 if ctx["is_non_fatal_betrayal"] else 0, 1 if ctx["is_non_lethal_non_death"] else 0, ctx["req_coda_mode"] as String, 1 if ctx["strict_decline"] else 0, int(ctx["martial_mask"])]
	var c_no_lv: PackedInt32Array = _get_coda_pair_indices(pair_bank, en_bank, vi_bank, ctx, false, csig + "0", false)
	var c_lv: PackedInt32Array = _get_coda_pair_indices(pair_bank, en_bank, vi_bank, ctx, false, csig + "1", true)
	var cl_no_lv: PackedInt32Array = _get_coda_pair_indices(pair_bank, en_bank, vi_bank, ctx, true, csig + "0", false)
	var cl_lv: PackedInt32Array = _get_coda_pair_indices(pair_bank, en_bank, vi_bank, ctx, true, csig + "1", true)
	var en_cb: Dictionary = _select_coda_base(en_bank, mood_cat, coda_cat, false); var vi_cb: Dictionary = _select_coda_base(vi_bank, mood_cat, coda_cat, false)
	var en_clb: Dictionary = _select_coda_base(en_bank, mood_cat, coda_cat, true); var vi_clb: Dictionary = _select_coda_base(vi_bank, mood_cat, coda_cat, true)

	var rng := RandomNumberGenerator.new()
	var base_h: int = RngUtils.stable_hash("prose:" + eff_eid)
	var cid_bytes: PackedByteArray = (":" + cid + ":").to_utf8_buffer()
	var best_en: String = ""; var best_vi: String = ""; var best_score: int = 999

	for echo_try in 12:
		var ph: int = RngUtils.stable_hash_bytes(base_h, cid_bytes) if echo_try == 0 else RngUtils.stable_hash_bytes(RngUtils.stable_hash_continue(base_h, ":ec" + str(echo_try)), cid_bytes)
		var en_ci: int = 0; var vi_ci: int = 0
		if core_same:
			var rci: int = core_fidx[_rng_idx(rng, ph, _SUF_CORE, core_fidx.size())] if not core_fidx.is_empty() else _rng_idx(rng, ph, _SUF_CORE, en_cp.size())
			en_ci = rci; vi_ci = rci
		else:
			en_ci = _pick_core_side_idx(rng, ph, cid, en_ce, en_tok["target"] as String, en_tok["place"] as String, vi_tok["place"] as String)
			vi_ci = _pick_core_side_idx(rng, ph, cid, vi_ce, vi_tok["target"] as String, vi_tok["place"] as String, en_tok["place"] as String)
		var en_core: String = en_cp[en_ci]; var vi_core: String = vi_cp[vi_ci]
		if en_core.is_empty() or vi_core.is_empty(): return _fallback_bilingual(loc_en, loc_vi, ev, db)
		var en_cf: int = en_cf_arr[en_ci]; var vi_cf: int = vi_cf_arr[vi_ci]

		if not unk_t_ok and (((en_cf & _CF_TARGET) != 0 and en_w[0].is_empty()) or ((vi_cf & _CF_TARGET) != 0 and vi_w[0].is_empty())):
			en_unk_t = _PC._unknown_target_fallback(en_bank["defaults"] as Dictionary, cid, en_tok, slots)
			vi_unk_t = _PC._unknown_target_fallback(vi_bank["defaults"] as Dictionary, cid, vi_tok, slots)
			unk_t_ok = true
		var en_cur: PackedStringArray = en_w
		if _needs_fb(en_cf, en_w):
			en_cur = _fill_fb(en_cf, en_w, en_bank["def_fb"] as PackedStringArray, en_unk_t)
			if echo_try == 0: en_w = en_cur
		var vi_cur: PackedStringArray = vi_w
		if _needs_fb(vi_cf, vi_w):
			vi_cur = _fill_fb(vi_cf, vi_w, vi_bank["def_fb"] as PackedStringArray, vi_unk_t)
			if echo_try == 0: vi_w = vi_cur

		var int_any: bool = (((en_cf | vi_cf) & _CF_INTERIOR) != 0) or is_sky or cid == "sect_succession"
		var en_int: bool = int_any or (not en_cur[3].is_empty() and (en_cf & _CF_PLACE) == 0)
		var vi_int: bool = int_any or (not vi_cur[3].is_empty() and (vi_cf & _CF_PLACE) == 0)
		var op_r: Array = _pick_pair_lv(rng, ph, _SUF_OPEN, en_op_i if en_int else en_op_n, vi_op_i if vi_int else vi_op_n, en_int == vi_int)
		var en_open: String = op_r[0] as String; var vi_open: String = op_r[1] as String; var open_lv: bool = op_r[2] as bool
		var fr_r: Array = _build_frame_pair(rng, ph, en_bank, vi_bank, en_wf, en_int) if (f_pair_ok and en_int == vi_int) else _build_frame_mismatch(rng, ph, en_bank, vi_bank, en_wf, vi_wf, en_int, vi_int)
		var en_fr: String = fr_r[0] as String; var vi_fr: String = fr_r[1] as String; var fr_lv: bool = fr_r[2] as bool
		if en_fr.is_empty() and not en_open.is_empty(): en_fr = en_open + ", "; fr_lv = fr_lv or open_lv
		if vi_fr.is_empty() and not vi_open.is_empty(): vi_fr = vi_open + ", "; fr_lv = fr_lv or open_lv

		var base_lv: bool = (((en_cf | vi_cf) & _CF_LEAVING) != 0) or open_lv or fr_lv
		var en_body_lv: bool = base_lv; var vi_body_lv: bool = base_lv
		var en_inf: String = ""; var vi_inf: String = ""
		if not is_imp:
			var en_na: bool = succ_vc and ((en_cf & _CF_BEG_ACTOR) == 0); var vi_na: bool = succ_vc and ((vi_cf & _CF_BEG_ACTOR) == 0)
			var eip: Dictionary = en_inf_b if en_na else en_inf_ns; var vip: Dictionary = vi_inf_b if vi_na else vi_inf_ns
			var ep_p: PackedStringArray = eip["pool"] as PackedStringArray; var vp_p: PackedStringArray = vip["pool"] as PackedStringArray
			var ep_l: PackedByteArray = eip["lv"] as PackedByteArray; var vp_l: PackedByteArray = vip["lv"] as PackedByteArray
			var e_own_lv: bool = false; var v_own_lv: bool = false
			if ep_p.size() == vp_p.size():
				var ii: int = _rng_idx(rng, ph, _SUF_INFLECT, ep_p.size())
				if ii >= 0: en_inf = ep_p[ii]; vi_inf = vp_p[ii]; e_own_lv = ep_l[ii] != 0; v_own_lv = vp_l[ii] != 0
			else:
				var ei: int = _rng_idx(rng, ph, _SUF_INFLECT, ep_p.size()); var vi: int = _rng_idx(rng, ph, _SUF_INFLECT, vp_p.size())
				if ei >= 0: en_inf = ep_p[ei]; e_own_lv = ep_l[ei] != 0
				if vi >= 0: vi_inf = vp_p[vi]; v_own_lv = vp_l[vi] != 0
			if not base_lv:
				# Match ProseComposer: peer leaving check uses peer's default (suppress_realm=false) pool.
				en_body_lv = e_own_lv or (_check_lv_idx(rng, ph, _SUF_INFLECT, vi_inf_ns) if vi_na else v_own_lv)
				vi_body_lv = v_own_lv or (_check_lv_idx(rng, ph, _SUF_INFLECT, en_inf_ns) if en_na else e_own_lv)
		var cr_c: Array = _pick_coda_pair(rng, ph, _SUF_CODA, c_lv if en_body_lv else c_no_lv, en_cb, vi_cb, ctx, false, en_body_lv) if en_body_lv == vi_body_lv else [_pick_coda_side(rng, ph, _SUF_CODA, c_lv if en_body_lv else c_no_lv, en_cb, ctx, false, en_body_lv), _pick_coda_side(rng, ph, _SUF_CODA, c_lv if vi_body_lv else c_no_lv, vi_cb, ctx, false, vi_body_lv)]
		var cl_r: Array = _pick_coda_pair(rng, ph, _SUF_CODA_LEAD, cl_lv if en_body_lv else cl_no_lv, en_clb, vi_clb, ctx, true, en_body_lv) if en_body_lv == vi_body_lv else [_pick_coda_side(rng, ph, _SUF_CODA_LEAD, cl_lv if en_body_lv else cl_no_lv, en_clb, ctx, true, en_body_lv), _pick_coda_side(rng, ph, _SUF_CODA_LEAD, cl_lv if vi_body_lv else cl_no_lv, vi_clb, ctx, true, vi_body_lv)]
		var wf: PackedByteArray = _compute_wrap_flags(rng, ph, en_cf, vi_cf, en_cur[5], en_cur[3], vi_cur[5], vi_cur[3])
		var en_up: bool = wf[0] != 0; var en_us: bool = wf[1] != 0; var vi_up: bool = wf[2] != 0; var vi_us: bool = wf[3] != 0
		var ca_r: Array = _pick_cause_pair(rng, ph, cid, en_bank, vi_bank, en_cf, vi_cf, en_up, en_us, vi_up, vi_us, en_cur[1], en_cur[5], en_cur[3], vi_cur[1], vi_cur[5], vi_cur[3], int(ctx["base_cause_key_static"]), ctx["fixed_cause_key"] as String) if cause_elig else ["", "", 0, 0]
		var en_cause: String = ca_r[0] as String; var vi_cause: String = ca_r[1] as String; var en_cfl: int = int(ca_r[2]); var vi_cfl: int = int(ca_r[3])
		if ((en_cfl & _CAF_PLACE) != 0 and not en_up) or ((en_cfl & _CAF_SECT) != 0 and not en_us): en_up = false; en_us = false
		if ((vi_cfl & _CAF_PLACE) != 0 and not vi_up) or ((vi_cfl & _CAF_SECT) != 0 and not vi_us): vi_up = false; vi_us = false
		if (((en_cf & _CF_ITEM) != 0) or ((en_cfl & _CAF_ITEM) != 0)) and (_embeds_loc(en_cur[1], en_cur[5], en_cur[3]) or _embeds_loc(vi_m_it, vi_m_pl, vi_m_sc)): en_up = false; en_us = false
		if (((vi_cf & _CF_ITEM) != 0) or ((vi_cfl & _CAF_ITEM) != 0)) and (_embeds_loc(vi_cur[1], vi_cur[5], vi_cur[3]) or _embeds_loc(en_m_it, en_m_pl, en_m_sc)): vi_up = false; vi_us = false
		var li_r: Array = _pick_pair_psa(rng, ph, _SUF_LOC_IN, en_up, vi_up, en_li, vi_li)
		var ld_r: Array = _pick_pair_psa(rng, ph, _SUF_LOC_LD, en_up, vi_up, en_ld, vi_ld)
		var si_r: Array = _pick_pair_psa(rng, ph, _SUF_SEC_IN, en_us, vi_us, en_si, vi_si)
		var sd_r: Array = _pick_pair_psa(rng, ph, _SUF_SEC_LD, en_us, vi_us, en_sd, vi_sd)
		var en_gp: Dictionary = (en_bank["grammar_packs"] as Dictionary)[_grammar_cat_key(en_bank, en_up, en_us, is_macro, not en_cause.is_empty(), is_imp)] as Dictionary
		var vi_gp: Dictionary = (vi_bank["grammar_packs"] as Dictionary)[_grammar_cat_key(vi_bank, vi_up, vi_us, is_macro, not vi_cause.is_empty(), is_imp)] as Dictionary
		var gr: Array = _pick_grammar_pair(rng, ph, en_gp, vi_gp, is_imp)
		var en_gram: String = gr[0] as String; var en_gf: int = int(gr[1]); var vi_gram: String = gr[2] as String; var vi_gf: int = int(gr[3])
		if ((en_cf | vi_cf) & _CF_FRONTED) != 0:
			var ef_s: Array = _strip_fronted_clause(en_gram, en_gf, en_core); en_gram = ef_s[0] as String; en_core = ef_s[1] as String
			var vf_s: Array = _strip_fronted_clause(vi_gram, vi_gf, vi_core); vi_gram = vf_s[0] as String; vi_core = vf_s[1] as String
		if (en_gf & (_GF_SEMI_CODA | _GF_SEMI_INFLECT)) != 0: en_gram = _fix_semi_joins(en_gram, en_gf, (en_cf & _CF_HAS_COMMA) != 0)
		if (vi_gf & (_GF_SEMI_CODA | _GF_SEMI_INFLECT)) != 0: vi_gram = _fix_semi_joins(vi_gram, vi_gf, (vi_cf & _CF_HAS_COMMA) != 0)

		_fill_render_bufs(en_c_vals, en_e_vals, en_gf, en_fr, en_open, en_core, en_cause, en_inf, cr_c[0] as String, cl_r[0] as String, li_r[0] as String, ld_r[0] as String, si_r[0] as String, sd_r[0] as String, en_cur)
		var en_txt: String = _sanitize_prose_fast(_sub_indexed(_sub_indexed(en_gram, _CLAUSE_IDX, en_c_vals), _ENTITY_IDX, en_e_vals))
		var en_low: String = en_txt.to_lower()
		var en_pl: String = _PC._strip_bilingual_paren(en_txt).to_lower() if en_txt.contains(" (") else en_low
		var en_hard: bool = _is_hard_err_fast(en_txt, en_low, en_pl, en_fr, en_core, en_gram)
		if en_hard and best_score <= 4: continue
		var en_soft: bool = false; var en_sdone: bool = false
		if echo_try > 0 and best_score <= 2 and not en_hard:
			en_soft = _has_word_echo_fast(en_pl); en_sdone = true
			if en_soft: continue
		_fill_render_bufs(vi_c_vals, vi_e_vals, vi_gf, vi_fr, vi_open, vi_core, vi_cause, vi_inf, cr_c[1] as String, cl_r[1] as String, li_r[1] as String, ld_r[1] as String, si_r[1] as String, sd_r[1] as String, vi_cur)
		var vi_txt: String = _sanitize_prose_fast(_sub_indexed(_sub_indexed(vi_gram, _CLAUSE_IDX, vi_c_vals), _ENTITY_IDX, vi_e_vals))
		var vi_low: String = vi_txt.to_lower()
		var vi_pl: String = _PC._strip_bilingual_paren(vi_txt).to_lower() if vi_txt.contains(" (") else vi_low
		var hard_err: bool = en_hard or _is_hard_err_fast(vi_txt, vi_low, vi_pl, vi_fr, vi_core, vi_gram)
		if hard_err and best_score <= 4: continue
		if not en_sdone: en_soft = _has_word_echo_fast(en_pl)
		var cand: int = (4 if hard_err else 0) + (2 if (en_soft or _has_word_echo_fast(vi_pl)) else 0)
		if cand == 0:
			return {"en": en_txt, "vi": vi_txt, "masked_en": "" if en_txt.is_empty() else _apply_name_masks_fast(en_txt, en_mask, en_bank), "masked_vi": "" if vi_txt.is_empty() else _apply_name_masks_fast(vi_txt, vi_mask, vi_bank)}
		if cand < best_score: best_score = cand; best_en = en_txt; best_vi = vi_txt
	return {"en": best_en, "vi": best_vi, "masked_en": "" if best_en.is_empty() else _apply_name_masks_fast(best_en, en_mask, en_bank), "masked_vi": "" if best_vi.is_empty() else _apply_name_masks_fast(best_vi, vi_mask, vi_bank)}

# --- Bank Caching (Bounded WeakRef, Zero Strong Refs to Localization) ---------

static func _load_doc_fast(loc_obj: Object) -> Dictionary:
	if loc_obj != null and loc_obj.has_method(&"load_overlay_document"):
		var doc_v: Variant = loc_obj.call(&"load_overlay_document", _PC.OVERLAY_DOMAIN)
		if doc_v is Dictionary and not (doc_v as Dictionary).is_empty(): return doc_v as Dictionary
	return _PC._load_bank_doc(loc_obj, "")

static func _prune_dead_caches() -> void:
	for cache_d: Dictionary in [_loc_bank_cache, _pair_bank_cache]:
		var drops: Array = []
		for k in cache_d:
			var e: Dictionary = cache_d[k] as Dictionary
			for wk: String in ["_wr", "_en_wr", "_vi_wr"]:
				var wr: Variant = e.get(wk, null)
				if wr is WeakRef and (wr as WeakRef).get_ref() == null: drops.append(k); break
		for k in drops:
			if is_same(cache_d, _pair_bank_cache): _NAT.evict_if_loaded(str(k))
			cache_d.erase(k)

static func _get_or_build_loc_bank(loc_obj: Object, active_loc: String, doc: Dictionary, records: Dictionary) -> Dictionary:
	var key: int = loc_obj.get_instance_id() if loc_obj != null else 0
	if _loc_bank_cache.has(key):
		var hit: Dictionary = _loc_bank_cache[key] as Dictionary; var wr: Variant = hit.get("_wr", null)
		var ref_ok: bool = (loc_obj == null and wr == null) or (wr is WeakRef and is_same((wr as WeakRef).get_ref(), loc_obj))
		if ref_ok and (hit["active_loc"] as String) == active_loc and is_same(hit["doc_ref"], doc) and is_same(hit["records_ref"], records): return hit
	_prune_dead_caches()
	if _loc_bank_cache.size() >= _MAX_BANK_CACHE: _loc_bank_cache.erase(_loc_bank_cache.keys()[0])
	var built: Dictionary = _build_loc_bank(loc_obj, active_loc, doc, records); _loc_bank_cache[key] = built
	return built

static func _build_loc_bank(loc_obj: Object, active_loc: String, doc: Dictionary, records: Dictionary) -> Dictionary:
	var doc_loc: String = str(doc.get("locale", "")).strip_edges().to_lower()
	var low_l: String = (active_loc if not active_loc.is_empty() else doc_loc).strip_edges().to_lower()
	var lang: String = "en" if low_l.begins_with("en") else ("vi" if low_l.begins_with("vi") else "")
	var defaults: Dictionary = _dict(records.get("defaults"))
	var core_banks: Dictionary = {}
	for bname: String in _CORE_BANK_NAMES:
		var raw_b: Dictionary = _dict(records.get(bname)); var idx_b: Dictionary = {}
		for ck in raw_b: idx_b[ck] = _build_core_entry(_arr(raw_b[ck]))
		core_banks[bname] = idx_b
	var fb_info: Array = _build_frame_bank_idx(_arr(records.get("frame_banks")))
	var loc_p: Dictionary = _dict(records.get("loc_phrases")); var sec_p: Dictionary = _dict(records.get("sect_phrases"))
	var cause_plain: Dictionary = {}; var raw_cause: Dictionary = _dict(records.get("cause_phrases"))
	for ck in raw_cause: cause_plain[ck] = _build_cause_entry(_arr(raw_cause[ck]))
	var raw_gram: Dictionary = _dict(records.get("grammars")); var gram_packs: Dictionary = {}; var macro_g: Dictionary = _build_grammar_entry(_arr(raw_gram.get("macro")))
	for gcat: String in _GRAMMAR_CATS:
		var full_pk: Dictionary = _build_grammar_entry(_arr(raw_gram.get(gcat))); gram_packs[gcat] = full_pk
		var fp: PackedStringArray = full_pk["pool"] as PackedStringArray; var ni_p := PackedStringArray(); var ni_f := PackedInt32Array()
		for gi in fp.size():
			if not fp[gi].contains("{inflect}") and not fp[gi].contains("{inflect_cap}"): ni_p.append(fp[gi]); ni_f.append((full_pk["flags"] as PackedInt32Array)[gi])
		gram_packs[gcat + ":ni"] = {"pool": ni_p, "flags": ni_f} if not ni_p.is_empty() else (macro_g if not (macro_g["pool"] as PackedStringArray).is_empty() else full_pk)
	var def_s: String = str(defaults.get("unknown_sect", "a neighboring sect")); var def_sm: String = str(defaults.get("unknown_sect", ""))
	return {
		"_wr": weakref(loc_obj) if loc_obj != null else null, "loc_id": loc_obj.get_instance_id() if loc_obj != null else 0,
		"active_loc": active_loc, "doc_ref": doc, "records_ref": records, "doc_loc": doc_loc, "lang": lang,
		"has_resolve_opt": loc_obj != null and loc_obj.has_method(&"resolve_optional_data"), "opt_cache": {}, "defaults": defaults,
		"def_actor": str(defaults.get("unknown_actor", "a wandering cultivator")), "def_trait": str(defaults.get("unknown_trait", "hardened resolve")),
		"def_companion": str(defaults.get("unknown_companion", "")),
		"def_masks": PackedStringArray([str(defaults.get("unknown_actor", "")), str(defaults.get("unknown_target", "")), str(defaults.get("unknown_place", "")), def_sm, def_sm, str(defaults.get("unknown_relic", "")), str(defaults.get("unknown_lineage", ""))]),
		"def_fb": PackedStringArray(["", str(defaults.get("unknown_relic", "an ancient relic")), str(defaults.get("unknown_lineage", defaults.get("unknown_title", "a rising lineage"))), def_s, str(defaults.get("unknown_sect", "a rival sect")), str(defaults.get("unknown_place", "a distant valley")), str(defaults.get("unknown_title", "an unspoken vow")), str(defaults.get("unknown_era", "a turning age")), str(defaults.get("unknown_trait", "hardened resolve"))]),
		"realms": _dict(records.get("realms")), "elements": _dict(records.get("elements")), "families": _dict(records.get("families")), "eras": _dict(records.get("eras")),
		"np_art_p": _build_name_part_table(_arr(records.get("art_prefixes")), _PC._CANON_ART_PREFIXES), "np_art_c": _build_name_part_table(_arr(records.get("art_cores")), _PC._CANON_ART_CORES), "np_art_s": _build_name_part_table(_arr(records.get("art_suffixes")), _PC._CANON_ART_SUFFIXES),
		"np_rel_p": _build_name_part_table(_arr(records.get("relic_prefixes")), _PC._CANON_RELIC_PREFIXES), "np_rel_c": _build_name_part_table(_arr(records.get("relic_cores")), _PC._CANON_RELIC_CORES), "np_rel_s": _build_name_part_table(_arr(records.get("relic_suffixes")), _PC._CANON_RELIC_SUFFIXES),
		"lin_blood_fmts": _to_stripped_psa(_arr(records.get("lineage_blood_formats"))), "lin_sumon_fmts": _to_stripped_psa(_arr(records.get("lineage_sumon_formats"))),
		"openings_raw": _dict(records.get("openings")), "open_cache": {}, "core_banks": core_banks,
		"frames": fb_info[0], "frame_w_all": fb_info[1], "frame_w_priv": fb_info[2],
		"codas_idx": _build_psa_lv_map(_dict(records.get("codas"))), "cl_idx": _build_psa_lv_map(_dict(records.get("coda_leads"))),
		"coda_dirs_idx": _build_dir_map(_dict(records.get("coda_directions"))), "cl_dirs_idx": _build_dir_map(_dict(records.get("coda_lead_directions"))),
		"coda_base_cache": {}, "cl_base_cache": {},
		"inf_motive": _build_psa_lv_map(_dict(records.get("inflections_motive"))), "inf_trait": _build_psa_lv_map(_dict(records.get("inflections_trait"))),
		"inf_realm": _build_psa_lv_map(_dict(records.get("inflections_realm"))), "inf_mem": _build_psa_lv_map(_dict(records.get("inflections_memory"))), "inf_cache": {},
		"loc_in_packs": _build_phrase_packs(_arr(loc_p.get("inline")), _PC._SKY_LOC_INLINE_INDICES, _PC._PERSONAL_EXCLUDED_LOC_INLINE_INDICES, true),
		"loc_ld_packs": _build_phrase_packs(_arr(loc_p.get("lead")), _PC._PERSONAL_EXCLUDED_LOC_LEAD_INDICES, {}, true),
		"sec_in_packs": _build_phrase_packs(_arr(sec_p.get("inline")), _PC._SECT_ELDERS_INLINE_INDICES, _PC._PERSONAL_EXCLUDED_SECT_INLINE_INDICES, false),
		"sec_ld_packs": _build_phrase_packs(_arr(sec_p.get("lead")), _PC._SECT_ELDERS_LEAD_INDICES, {}, false),
		"cause_has_plain": not raw_cause.is_empty(), "cause_plain": cause_plain,
		"cause_item": _build_cause_entry(_arr(records.get("cause_phrases_with_item"))), "cause_place": _build_cause_entry(_arr(records.get("cause_phrases_with_place"))), "cause_sect": _build_cause_entry(_arr(records.get("cause_phrases_with_sect"))),
		"grammar_packs": gram_packs,
	}

static func _build_frame_bank_idx(raw_frames: Array) -> Array:
	var indexed: Array = []; var w_all := PackedInt32Array(); var w_priv := PackedInt32Array()
	for raw_bi in raw_frames.size():
		var bv: Variant = raw_frames[raw_bi]
		if not (bv is Dictionary): indexed.append({}); continue
		var bd: Dictionary = bv as Dictionary; var parts_raw: Array = _arr(bd.get("parts")); var w_parts: Dictionary = _PC._WATER_FRAME_PARTS_EXCLUDED.get(raw_bi, {}) as Dictionary
		var p_all: Array = []; var p_all_lv: Array = []; var p_nw: Array = []; var p_nw_lv: Array = []
		for pi in parts_raw.size():
			var opts: Array = _arr(parts_raw[pi]); var pa := PackedStringArray(); var plv := PackedByteArray(); pa.resize(opts.size()); plv.resize(opts.size())
			for oi in opts.size():
				var ts: String = str(opts[oi]).strip_edges(); pa[oi] = ts; plv[oi] = 1 if _has_leaving_conservative(ts) else 0
			p_all.append(pa); p_all_lv.append(plv)
			if w_parts.has(pi) and not opts.is_empty():
				var excl: Dictionary = w_parts[pi] as Dictionary; var npa := PackedStringArray(); var nplv := PackedByteArray()
				for oi in opts.size():
					if not excl.has(oi): npa.append(pa[oi]); nplv.append(plv[oi])
				p_nw.append(npa if not npa.is_empty() else pa); p_nw_lv.append(nplv if not npa.is_empty() else plv)
			else: p_nw.append(pa); p_nw_lv.append(plv)
		var join_s: String = str(bd.get("join", " "))
		indexed.append({"join": join_s, "join_lv": _has_leaving_str(join_s), "parts_all": p_all, "parts_all_lv": p_all_lv, "parts_nw": p_nw, "parts_nw_lv": p_nw_lv})
		if not parts_raw.is_empty():
			var is_ext: bool = (raw_bi == 0 or bool(bd.get("exterior_rumor", false)))
			for _wi in clampi(int(bd.get("weight", 1)), 1, 8):
				w_all.append(raw_bi)
				if not is_ext: w_priv.append(raw_bi)
	return [indexed, w_all, w_priv]

static func _build_phrase_packs(raw: Array, excl_a: Dictionary, excl_b: Dictionary, req_gt1: bool) -> Array:
	var n_masks: int = 2 if excl_b.is_empty() else 4; var full: PackedStringArray = _to_stripped_psa(raw); var out: Array = []
	for m in n_masks:
		var use_a: bool = (m & 1) != 0; var use_b: bool = (m & 2) != 0
		if (not use_a and not use_b) or (req_gt1 and raw.size() <= 1): out.append(full); continue
		var filt := PackedStringArray()
		for i in raw.size():
			if (use_a and excl_a.has(i)) or (use_b and excl_b.has(i)): continue
			filt.append(full[i])
		out.append(filt if not filt.is_empty() else full)
	return out

static func _get_or_build_pair_bank(en_bank: Dictionary, vi_bank: Dictionary) -> Dictionary:
	var pk: String = "%d:%d" % [int(en_bank["loc_id"]), int(vi_bank["loc_id"])]
	if _pair_bank_cache.has(pk):
		var hit: Dictionary = _pair_bank_cache[pk] as Dictionary
		if is_same(hit["en_bank_ref"], en_bank) and is_same(hit["vi_bank_ref"], vi_bank): return hit
	_prune_dead_caches()
	if _pair_bank_cache.size() >= _MAX_BANK_CACHE: _pair_bank_cache.erase(_pair_bank_cache.keys()[0])
	var built := {"_en_wr": en_bank["_wr"], "_vi_wr": vi_bank["_wr"], "en_bank_ref": en_bank, "vi_bank_ref": vi_bank, "frame_all_ok": _check_frame_pair_ok(en_bank, vi_bank, false), "frame_priv_ok": _check_frame_pair_ok(en_bank, vi_bank, true), "coda_idx_cache": {}, "cl_idx_cache": {}}
	_pair_bank_cache[pk] = built
	return built

static func _check_frame_pair_ok(en_bank: Dictionary, vi_bank: Dictionary, priv: bool) -> bool:
	if (en_bank["frame_w_priv" if priv else "frame_w_all"] as PackedInt32Array) != (vi_bank["frame_w_priv" if priv else "frame_w_all"] as PackedInt32Array): return false
	var ef: Array = en_bank["frames"] as Array; var vf: Array = vi_bank["frames"] as Array
	if ef.size() != vf.size(): return false
	for bi in ef.size():
		var ebd: Dictionary = ef[bi] as Dictionary; var vbd: Dictionary = vf[bi] as Dictionary
		if ebd.is_empty() != vbd.is_empty(): return false
		if ebd.is_empty(): continue
		var epa: Array = ebd["parts_all"] as Array; var vpa: Array = vbd["parts_all"] as Array; var epn: Array = ebd["parts_nw"] as Array; var vpn: Array = vbd["parts_nw"] as Array
		if epa.size() != vpa.size() or epn.size() != vpn.size(): return false
		for pi in epa.size():
			if (epa[pi] as PackedStringArray).size() != (vpa[pi] as PackedStringArray).size() or (epn[pi] as PackedStringArray).size() != (vpn[pi] as PackedStringArray).size(): return false
	return true

static func _build_core_entry(arr: Array) -> Dictionary:
	var n: int = arr.size()
	if n == 0: return {"pool": _EMPTY_PSA, "flags": _EMPTY_I32, "solo": _EMPTY_I32}
	var pool := PackedStringArray(); var flags := PackedInt32Array(); var solo := PackedInt32Array(); pool.resize(n); flags.resize(n)
	for i in n:
		var raw: String = str(arr[i]); var s: String = raw.strip_edges(); var sl: String = s.to_lower(); pool[i] = s; var fl: int = 0
		if s.contains("{"):
			if s.contains("{target}"): fl |= _CF_TARGET
			if s.contains("{item}"): fl |= _CF_ITEM
			if s.contains("{lineage}"): fl |= _CF_LINEAGE
			if s.contains("{sect}"): fl |= _CF_SECT
			if s.contains("{other_sect}"): fl |= _CF_OTHER_SECT
			if s.contains("{place}"): fl |= _CF_PLACE
			if s.contains("{title}"): fl |= _CF_TITLE
			if s.contains("{era}"): fl |= _CF_ERA
			if s.contains("{new_trait}"): fl |= _CF_NEW_TRAIT
		if _PC._core_has_fronted_clause(s): fl |= _CF_FRONTED
		if _has_any_probe(sl, _INTERIOR_PROBES): fl |= _CF_INTERIOR
		if sl.contains("leaving ") or sl.contains("để lại "): fl |= _CF_LEAVING
		if _PC._is_redundant_ruin_core_tpl(raw.to_lower()): fl |= _CF_REDUNDANT_RUIN
		if s.begins_with("{actor}"): fl |= _CF_BEG_ACTOR
		if s.contains(","): fl |= _CF_HAS_COMMA
		flags[i] = fl
		if (fl & _CF_TARGET) == 0: solo.append(i)
	return {"pool": pool, "flags": flags, "solo": solo}

static func _build_cause_entry(arr: Array) -> Dictionary:
	var n: int = arr.size()
	if n == 0: return {"pool": _EMPTY_PSA, "flags": _EMPTY_I32}
	var pool := PackedStringArray(); var flags := PackedInt32Array(); pool.resize(n); flags.resize(n)
	for i in n:
		var s: String = str(arr[i]).strip_edges(); pool[i] = s; var fl: int = 0
		if s.contains("{"):
			if s.contains("{item}"): fl |= _CAF_ITEM
			if s.contains("{place}"): fl |= _CAF_PLACE
			if s.contains("{sect}"): fl |= _CAF_SECT
		flags[i] = fl
	return {"pool": pool, "flags": flags}

static func _build_grammar_entry(arr: Array) -> Dictionary:
	var n: int = arr.size()
	if n == 0: return {"pool": _EMPTY_PSA, "flags": _EMPTY_I32}
	var pool := PackedStringArray(); var flags := PackedInt32Array(); pool.resize(n); flags.resize(n)
	for i in n:
		var s: String = str(arr[i]).strip_edges(); pool[i] = s; flags[i] = _grammar_flags(s)
	return {"pool": pool, "flags": flags}

static func _grammar_flags(s: String) -> int:
	var fl: int = 0
	if s.begins_with("{frame}"): fl |= _GF_BEG_FRAME
	elif s.begins_with("{open}, "): fl |= _GF_BEG_OPEN
	elif s.begins_with("{open_low}, "): fl |= _GF_BEG_OPEN_LOW
	if s.contains("; {coda}"): fl |= _GF_SEMI_CODA
	if s.contains("; {inflect}"): fl |= _GF_SEMI_INFLECT
	if s.contains("{open_low}"): fl |= _GF_HAS_OPEN_LOW
	if s.contains("{inflect_cap}"): fl |= _GF_HAS_INFLECT_CAP
	return fl

static func _build_psa_lv_map(raw_dict: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_dict:
		var arr: Array = _arr(raw_dict[k]); var n: int = arr.size(); var p := PackedStringArray(); var lv := PackedByteArray(); p.resize(n); lv.resize(n)
		for i in n:
			var s: String = str(arr[i]).strip_edges(); p[i] = s; lv[i] = 1 if _has_leaving_str(s) else 0
		out[k] = {"pool": p, "lv": lv}
	return out

static func _build_dir_map(raw_dict: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_dict:
		var arr: Array = _arr(raw_dict[k]); var d := PackedByteArray(); d.resize(arr.size())
		for i in arr.size():
			var s: String = str(arr[i]); d[i] = _DIR_POS if s == "positive" else (_DIR_NEG if s == "negative" else _DIR_NEUTRAL)
		out[k] = d
	return out

static func _build_name_part_table(table: Array, canon_slugs: Array) -> Dictionary:
	var n: int = table.size(); var items := PackedStringArray(); items.resize(n); var canon: Dictionary = {}; var vals: Dictionary = {}; var lim: int = mini(canon_slugs.size(), n)
	for i in n:
		var s: String = str(table[i]).strip_edges(); items[i] = s; var low: String = s.to_lower()
		if not vals.has(low): vals[low] = s
		if i < lim and not canon.has(str(canon_slugs[i])): canon[str(canon_slugs[i])] = s
	return {"items": items, "canon": canon, "vals": vals}

# --- Paired Token & Shared Context Resolution ---------------------------------

static func _build_shared_context(loc_en: Object, loc_vi: Object, en_bank: Dictionary, vi_bank: Dictionary, slots: Dictionary, cid: String) -> Dictionary:
	var r_act: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_ACTOR_KEYS))
	var en_act: String = _maybe_loc_vi_en(r_act) if not r_act.is_empty() else ""
	if en_act.is_empty(): en_act = en_bank["def_actor"] as String
	var vi_act: String = r_act if not r_act.is_empty() else (vi_bank["def_actor"] as String)
	var r_tgt: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_TARGET_KEYS))
	var r_plc: String = _PC._clean_display_name(_first_nonempty_psa(slots, _SLOT_PLACE_KEYS))
	var r_sec: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_SECT_KEYS))
	var r_os: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_OTHER_SECT_KEYS))
	var en_tgt: String = _maybe_loc_vi_en(r_tgt) if not r_tgt.is_empty() else ""
	var en_plc: String = _maybe_loc_place_en(r_plc) if not r_plc.is_empty() else r_plc
	var en_sec: String = _maybe_loc_vi_en(r_sec) if not r_sec.is_empty() else ""
	var en_os: String = _maybe_loc_vi_en(r_os) if not r_os.is_empty() else ""
	var np_v: Variant = slots.get("name_parts", null); var np_k: String = ""; var en_it: String = ""; var vi_it: String = ""
	if np_v is Dictionary and not (np_v as Dictionary).is_empty():
		np_k = str((np_v as Dictionary).get("k", (np_v as Dictionary).get("kind", ""))).strip_edges().to_lower()
		en_it = _resolve_name_parts_fast(en_bank, np_v as Dictionary, np_k); vi_it = _resolve_name_parts_fast(vi_bank, np_v as Dictionary, np_k)
	if en_it.is_empty() or vi_it.is_empty():
		var r_it: String = _PC._clean_display_name(_first_nonempty_psa(slots, _SLOT_ITEM_KEYS)); var nk: String = str(slots.get("named_key", slots.get("named", ""))).strip_edges()
		if not r_it.is_empty() or not nk.is_empty():
			if en_it.is_empty():
				var li_s: String = ItemFactory.localize_item_name(r_it, loc_en, "", nk); en_it = li_s if not li_s.is_empty() else r_it
			if vi_it.is_empty():
				var lv_s: String = ItemFactory.localize_item_name(r_it, loc_vi, "", nk); vi_it = lv_s if not lv_s.is_empty() else r_it
	var lp_v: Variant = slots.get("lineage_parts", null); var en_lin: String = ""; var vi_lin: String = ""
	if lp_v is Dictionary and not (lp_v as Dictionary).is_empty():
		en_lin = _resolve_lineage_parts_fast(en_bank, lp_v as Dictionary, en_act); vi_lin = _resolve_lineage_parts_fast(vi_bank, lp_v as Dictionary, vi_act)
	if en_lin.is_empty() or vi_lin.is_empty():
		var fl: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_LIN_KEYS))
		if _PC._is_snake_slug(fl): fl = ""
		if en_lin.is_empty(): en_lin = fl
		if vi_lin.is_empty(): vi_lin = fl
	var realm_id: String = _PC._normalize_realm_id(slots.get("realm", slots.get("realm_index", null)))
	var rp: Array = _opt_pair(en_bank, vi_bank, loc_en, loc_vi, "cultivation_realms", realm_id, "realms", realm_id == "luyen_khi")
	var elem_id: String = str(slots.get("element", slots.get("root_element", ""))).strip_edges().to_lower()
	var ep: Array = _opt_pair(en_bank, vi_bank, loc_en, loc_vi, "character_elements", elem_id, "elements", false)
	var fam_id: String = str(slots.get("family", "")).strip_edges().to_lower()
	var fp: Array = _opt_pair(en_bank, vi_bank, loc_en, loc_vi, "npc_emergent_arcs", fam_id, "families", false)
	var tid: String = str(slots.get("trait_tag", slots.get("new_trait", slots.get("trait_id", "")))).strip_edges().to_lower()
	var en_nt: String = ""; var vi_nt: String = ""
	if not tid.is_empty():
		en_nt = _resolve_opt_cached(en_bank, loc_en, "traits", tid); vi_nt = _resolve_opt_cached(vi_bank, loc_vi, "traits", tid)
		if en_nt.is_empty() or vi_nt.is_empty():
			var rnt: String = str(slots.get("new_trait_name", "")).strip_edges(); var ok_nt: bool = not rnt.is_empty() and not _PC._is_raw_id(rnt)
			if en_nt.is_empty(): en_nt = rnt if ok_nt else (en_bank["def_trait"] as String)
			if vi_nt.is_empty(): vi_nt = rnt if ok_nt else (vi_bank["def_trait"] as String)
	var otid: String = str(slots.get("old_trait", slots.get("old_trait_id", ""))).strip_edges().to_lower()
	var en_ot: String = ""; var vi_ot: String = ""
	if not otid.is_empty():
		en_ot = _resolve_opt_cached(en_bank, loc_en, "traits", otid); vi_ot = _resolve_opt_cached(vi_bank, loc_vi, "traits", otid)
		if en_ot.is_empty() or vi_ot.is_empty():
			var rot: String = str(slots.get("old_trait_name", "")).strip_edges()
			if not rot.is_empty() and not _PC._is_raw_id(rot):
				if en_ot.is_empty(): en_ot = rot
				if vi_ot.is_empty(): vi_ot = rot
	var era_id: String = str(slots.get("archetype", slots.get("era_id", slots.get("era", "")))).strip_edges().to_lower()
	var en_era: String = str((en_bank["eras"] as Dictionary).get(era_id, "")); var vi_era: String = str((vi_bank["eras"] as Dictionary).get(era_id, ""))
	if en_era.is_empty() or vi_era.is_empty():
		var re: String = _PC._clean_display_name(str(slots.get("era_name", slots.get("era", ""))))
		if not re.is_empty() and not _PC._is_snake_slug(re):
			if en_era.is_empty(): en_era = re
			if vi_era.is_empty(): vi_era = re
	var en_ttl: String = en_lin; var vi_ttl: String = vi_lin
	if en_ttl.is_empty() or vi_ttl.is_empty():
		var ft: String = _PC._clean_display_name(_first_nonempty_psa(slots, _TOK_TITLE_KEYS))
		if _PC._is_snake_slug(ft): ft = ""
		if not ft.is_empty(): ft = _PC._strip_outer_quotes(ft)
		if en_ttl.is_empty(): en_ttl = ft if not ft.is_empty() else (fp[0] as String)
		if vi_ttl.is_empty(): vi_ttl = ft if not ft.is_empty() else (fp[1] as String)
	var kind: String = str(slots.get("kind", slots.get("reason", slots.get("lineage_kind", slots.get("shift_kind", slots.get("ruin_kind", slots.get("cause", ""))))))).strip_edges().to_lower()
	var outcome: String = str(slots.get("outcome", slots.get("result", ""))).strip_edges().to_lower()
	var mem_k: String = str(slots.get("mem_kind", "")).strip_edges().to_lower(); var lethal_b: bool = bool(slots.get("lethal", false))
	var en_tok := {
		"actor": en_act, "target": en_tgt, "place": en_plc, "sect": en_sec, "other_sect": en_os, "item": en_it, "lineage": en_lin,
		"realm_id": realm_id, "realm_label": rp[0], "element_id": elem_id, "element_label": ep[0], "family_id": fam_id, "family_label": fp[0],
		"trait_id": tid, "new_trait": en_nt, "old_trait": en_ot, "era_id": era_id, "era": en_era, "title": en_ttl,
		"stage": _PC._normalize_stage(slots.get("beat", slots.get("stage", 1))), "motive_id": str(slots.get("motive", "")).strip_edges().to_lower(),
		"mem_kind": mem_k, "kind": kind, "reason": str(slots.get("reason", slots.get("fallback_reason", ""))).strip_edges().to_lower(),
		"outcome": outcome, "lethal": lethal_b, "upset": bool(slots.get("upset", false)), "renewed_bond": bool(slots.get("renewed_bond", false)),
		"tie_kind": str(slots.get("tie_kind", "")).strip_edges().to_lower(), "hook_kind": str(slots.get("hook_kind", slots.get("arc_kind", ""))).strip_edges().to_lower(),
		"cause_kind": str(slots.get("cause_kind", slots.get("cause", slots.get("rival_reason", slots.get("memory_trigger", slots.get("trigger_reason", "")))))).strip_edges().to_lower(), "name_part_kind": np_k,
	}
	var vi_tok: Dictionary = en_tok.duplicate(false)
	vi_tok["actor"] = vi_act; vi_tok["target"] = r_tgt; vi_tok["place"] = r_plc; vi_tok["sect"] = r_sec; vi_tok["other_sect"] = r_os
	vi_tok["item"] = vi_it; vi_tok["lineage"] = vi_lin; vi_tok["realm_label"] = rp[1]; vi_tok["element_label"] = ep[1]
	vi_tok["family_label"] = fp[1]; vi_tok["new_trait"] = vi_nt; vi_tok["old_trait"] = vi_ot; vi_tok["era"] = vi_era; vi_tok["title"] = vi_ttl
	var cat: String = _PC._theme_category(cid, en_tok)
	var succ_kind: String = _PC._normalize_succession_kind(kind, outcome, str(slots.get("actor", slots.get("actor_name", "")))) if cid == "sect_succession" else ""
	var is_mourn: bool = _PC._is_mourning_event(cid, en_tok); var req_cm: String = ""
	if cid == "great_power_shift":
		if _PC._DECLINE_GP_SHIFT_KINDS.has(kind): req_cm = "decline"
		elif _PC._RISE_GP_SHIFT_KINDS.has(kind): req_cm = "rise"
	elif cid == "war_ended" and outcome == "exhaustion": req_cm = "decline"
	var allow_sc: bool = (cid == "war_declared" or cid == "sect_shattered" or cid == "ruin_formed" or ((cid == "coloc_duel" or cid == "duel_lethal") and (lethal_b or outcome == "lethal")))
	var is_rsd: bool = (cid == "ruin_formed" or cid == "ruin_deepened" or ((cid == "milestone_intent" or cid == "milestone_outcome" or cid == "milestone_complete") and (kind in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_trial", "seclusion_insight"] or outcome in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_insight", "enlightened"])) or (cid == "memory_entry" and mem_k in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_trial", "seclusion_insight", "enlightened", "pilgrimage_insight"]))
	var ck_info: Array = _classify_cause_key(cid, en_tok) if _PC._CAUSE_ELIGIBLE_COMP_IDS.has(cid) else [0, ""]
	return {
		"en_tokens": en_tok, "vi_tokens": vi_tok, "en_mask": PackedStringArray([en_act, en_tgt, en_plc, en_sec, en_os, en_it, en_lin]), "vi_mask": PackedStringArray([vi_act, r_tgt, r_plc, r_sec, r_os, vi_it, vi_lin]),
		"cat": cat, "is_sky_or_peak": (outcome == "holy_pilgrimage" or kind == "pilgrimage_holy_peak" or mem_k == "holy_pilgrimage"), "is_violent": _PC._is_violent_event(cid, en_tok),
		"is_alchemy": (kind in ["alchemy_grand_concoction", "grand_concoction", "cauldron_ruined", "alchemy_setback"] or outcome in ["alchemy_grand_concoction", "grand_concoction", "cauldron_ruined", "alchemy_setback"] or mem_k in ["alchemy_grand_concoction", "grand_concoction"]),
		"is_impersonal": _PC._IMPERSONAL_MACRO_COMP_IDS.has(cid) or (cid == "sect_succession" and succ_kind == "vacant"), "is_private": _PC._PRIVATE_EVENT_COMP_IDS.has(cid), "is_ruin_solo_delve": is_rsd,
		"mood_cat": _PC._coda_mood_category(cid, cat, en_tok, slots), "coda_cat": "general" if (cat == "ruin" and not _PC._RUIN_CODA_ALLOWED_COMP_IDS.has(cid)) else cat,
		"is_drawn_war": _PC._is_drawn_war_outcome(cid, en_tok, slots), "is_combat_duel": _PC._COMBAT_DUEL_COMP_IDS.has(cid), "is_mourning": is_mourn,
		"is_ruin_sect_fall": (cid in ["ruin_formed", "ruin_deepened", "sect_shattered", "sect_schism"] or (cid == "great_power_shift" and kind in ["sect_shattered", "sect_fall", "sect_dissolution"])),
		"is_non_fatal_betrayal": (not lethal_b) and (cid == "coloc_betrayal" or cid == "betrayal" or (cid == "memory_entry" and (mem_k == "betrayal" or mem_k == "mentor_betrayal"))),
		"is_non_lethal_non_death": (not lethal_b) and (not is_mourn) and not (cid == "memory_entry" and mem_k in ["death", "death_duel", "kin_slain", "master_slain", "disciple_slain"]) and not ((cid == "coloc_duel" or cid == "duel_lethal") and outcome == "lethal"),
		"req_coda_mode": req_cm, "strict_decline": kind in ["top6_exit", "exited_top6", "sect_demoted"],
		"martial_mask": (1 if allow_sc else 0) | (2 if (cid != "artifact_chronicle" and cid != "coloc_betrayal" and cid != "betrayal") else 0),
		"base_cause_key_static": ck_info[0], "fixed_cause_key": ck_info[1], "succ_kind": succ_kind, "already_ruined": bool(slots.get("already_ruined", false)),
	}

static func _opt_pair(en_b: Dictionary, vi_b: Dictionary, loc_en: Object, loc_vi: Object, dom: String, rec_id: String, fb_key: String, en_bank_first: bool) -> Array:
	if rec_id.is_empty(): return ["", ""]
	var en_v: String = str((en_b[fb_key] as Dictionary).get(rec_id, "Qi Refining")) if en_bank_first else _resolve_opt_cached(en_b, loc_en, dom, rec_id)
	if en_v.is_empty(): en_v = str((en_b[fb_key] as Dictionary).get(rec_id, ""))
	var vi_v: String = _resolve_opt_cached(vi_b, loc_vi, dom, rec_id)
	if vi_v.is_empty(): vi_v = str((vi_b[fb_key] as Dictionary).get(rec_id, ""))
	return [en_v, vi_v]

static func _resolve_opt_cached(bank: Dictionary, loc_obj: Object, domain: String, rec_id: String) -> String:
	if not (bank["has_resolve_opt"] as bool) or rec_id.is_empty(): return ""
	var oc: Dictionary = bank["opt_cache"] as Dictionary; var ck: String = domain + "\t" + rec_id
	if oc.has(ck): return oc[ck] as String
	var hit: String = str(loc_obj.call(&"resolve_optional_data", domain, rec_id, "name")).strip_edges()
	if hit.begins_with("[MISSING:"): hit = ""
	if oc.size() < _MAX_OPT_CACHE: oc[ck] = hit
	return hit

static func _resolve_name_parts_fast(bank: Dictionary, np: Dictionary, k_raw: String) -> String:
	var r: bool = (k_raw == "relic" or k_raw == "forged_relic")
	var p: String = _pick_name_part_fast(bank["np_rel_p" if r else "np_art_p"] as Dictionary, np.get("p", null)) if np.has("p") else ""
	var c: String = _pick_name_part_fast(bank["np_rel_c" if r else "np_art_c"] as Dictionary, np.get("c", null)) if np.has("c") else ""
	var s: String = _pick_name_part_fast(bank["np_rel_s" if r else "np_art_s"] as Dictionary, np.get("s", null)) if np.has("s") else ""
	if not c.is_empty() and (c.to_lower() == p.to_lower() or (not s.is_empty() and s.to_lower().contains(c.to_lower()))): c = ""
	var parts := PackedStringArray(); var sn: String = _PC._clean_display_name(str(np.get("surname", "")))
	if not sn.is_empty(): parts.append(sn)
	if not p.is_empty(): parts.append(p)
	if not c.is_empty(): parts.append(c)
	if not s.is_empty(): parts.append(s)
	return " ".join(parts).strip_edges()

static func _pick_name_part_fast(tbl: Dictionary, val: Variant) -> String:
	var items: PackedStringArray = tbl["items"] as PackedStringArray; var n: int = items.size()
	if n == 0 or val == null: return ""
	if val is int or val is float: return items[posmod(int(val), n)]
	var s: String = str(val).strip_edges()
	if s.is_empty(): return ""
	if s.is_valid_int(): return items[posmod(int(s), n)]
	var low: String = s.to_lower().replace("_", " "); var cm: Dictionary = tbl["canon"] as Dictionary; var vm: Dictionary = tbl["vals"] as Dictionary
	if cm.has(low): return cm[low] as String
	if vm.has(low): return vm[low] as String
	return items[clampi(RngUtils.keyed_index("np:" + low, n), 0, n - 1)]

static func _resolve_lineage_parts_fast(bank: Dictionary, lp: Dictionary, fb_actor: String) -> String:
	var founder: String = _PC._clean_display_name(str(lp.get("founder", fb_actor))); var surname: String = _PC._clean_display_name(str(lp.get("surname", "")))
	if surname.is_empty() and not founder.is_empty(): surname = DaoLineages.extract_surname(founder)
	if founder.is_empty(): founder = surname
	if founder.is_empty(): return ""
	var lkind: String = str(lp.get("kind", lp.get("k", "blood"))).strip_edges().to_lower()
	var fmts: PackedStringArray = bank["lin_blood_fmts" if lkind == "blood" else "lin_sumon_fmts"] as PackedStringArray; var n: int = fmts.size()
	if n == 0: return founder
	var sv: Variant = lp.get("style", 0); var ss: String = str(sv).strip_edges()
	var fi: int = posmod(int(sv), n) if (sv is int or sv is float) else (posmod(int(ss), n) if ss.is_valid_int() else clampi(RngUtils.keyed_index("lin_style:%s:%s:%s" % [founder, lkind, str(sv)], n), 0, n - 1))
	return _PC._substitute_once(fmts[fi], {"founder": founder, "surname": surname}).strip_edges()

static func _maybe_loc_vi_en(s: String) -> String:
	if s.contains("Tán Tu"): return _PC.localize_inline_vi_terms_en(s)
	var low: String = s.to_lower()
	if low.contains("gia tộc ") or low.contains("chi tộc") or low.contains("mạch") or low.contains("sư môn") or low.contains("đạo thống") or low.contains("truyền thừa") or low.contains("thế gia") or low.contains("tông tộc"): return _PC.localize_inline_vi_terms_en(s)
	return s

static func _maybe_loc_place_en(raw_name: String) -> String:
	var s: String = raw_name.strip_edges()
	if s.length() <= 6: return raw_name
	var low: String = s.to_lower()
	if low.begins_with("phế") or low.begins_with("động") or low.begins_with("di ") or low.begins_with("tàn") or low.begins_with("cố ") or low.begins_with("bí ") or low.begins_with("phúc") or low.contains("phúc địa") or low.contains("động phủ") or low.contains("di tích") or low.contains("phế tích") or low.contains("tàn tích") or low.contains("di chỉ") or low.contains("cố địa") or low.contains("bí cảnh"): return _PC.localize_dynamic_place_name(raw_name, true)
	return raw_name

# --- Dimension Pool Selectors & Helpers ---------------------------------------

static func _resolve_core_entry(bank: Dictionary, cid: String, tok: Dictionary, ruin_alr: bool = false) -> Dictionary:
	var cb: Dictionary = bank["core_banks"] as Dictionary; var e: Dictionary = {}; var k: String = tok["kind"] as String; var oc: String = tok["outcome"] as String
	match cid:
		"arc_stage", "arc_climax":
			var b: Dictionary = cb["cores_arc_stage"] as Dictionary; var stg: int = 4 if cid == "arc_climax" else clampi(int(tok["stage"]), 1, 4); var fam: String = tok["family_id"] as String; var ak: String = "%s.%d" % [fam, stg]
			e = (b[ak] if (not fam.is_empty() and b.has(ak)) else b.get("default.%d" % stg, {})) as Dictionary
		"arc_fallback":
			var b: Dictionary = cb["cores_arc_fallback"] as Dictionary; var rk: String = oc if not oc.is_empty() else (tok["reason"] as String if not (tok["reason"] as String).is_empty() else k)
			rk = "possessed" if rk == "actor_possessed" else ("courting" if rk == "player_courting" else rk)
			e = (b[rk] if (not rk.is_empty() and b.has(rk)) else (b["closure"] if b.has("closure") else b.get("default", {}))) as Dictionary
		"milestone_intent": e = _bank_or_def(cb["cores_milestone_intent"] as Dictionary, k)
		"milestone_outcome", "milestone_complete":
			var b: Dictionary = cb["cores_milestone_outcome"] as Dictionary; var oca: String = str(_MO_OC_ALIAS.get(oc, oc))
			if not oca.is_empty() and b.has(oca): e = b[oca] as Dictionary
			elif oca == "setback" or oca == "fail" or oca == "failed" or oca == "loss":
				var sbk: String = str(_MO_SETBACK_MAP.get(k, ""))
				e = (b[sbk] if (not sbk.is_empty() and b.has(sbk)) else (b[k + ".setback"] if b.has(k + ".setback") else (b["repelled"] if b.has("repelled") else b.get("default", {})))) as Dictionary
			elif k == "forge_signature_art_or_relic": e = _bank_or_def(b, "forged_art" if ((tok["name_part_kind"] as String) == "art" or _PC._is_technique_name(tok["item"] as String)) else ("forged_relic" if (tok["name_part_kind"] as String) == "relic" else "forged_art"))
			else: e = _bank_or_def(b, str(_MO_KIND_MAP.get(k, k)))
		"memory_entry":
			var b: Dictionary = cb["cores_memory_entry"] as Dictionary; var mk: String = tok["mem_kind"] as String
			if mk.is_empty(): mk = oc if not oc.is_empty() else k
			if mk == "duel_defeat" and not b.has("duel_defeat"): mk = "duel_loss"
			elif mk == "dao_lu_bond" and not b.has("dao_lu_bond"): mk = "bond_formed"
			elif mk == "spouse_died" and b.has("widowed"): mk = "widowed"
			e = _bank_or_def(b, mk)
		"trait_shift", "trait_drift":
			var b: Dictionary = cb["cores_trait_shift"] as Dictionary
			e = (b["with_old"] if (not (tok["old_trait"] as String).is_empty() and b.has("with_old")) else b.get("default", {})) as Dictionary
		"lineage_founded": e = _bank_or_def(cb["cores_lineage_founded"] as Dictionary, k)
		"coloc_duel", "duel_win", "duel_spar", "duel_lethal":
			var b: Dictionary = cb["cores_coloc_duel"] as Dictionary
			var od: String = oc if not oc.is_empty() else ("lethal" if cid == "duel_lethal" else ("spar" if cid == "duel_spar" else ("victory" if cid == "duel_win" else "")))
			if (od == "lethal" or bool(tok["lethal"])) and b.has("lethal"): e = b["lethal"] as Dictionary
			elif (od == "upset" or bool(tok["upset"])) and b.has("upset"): e = b["upset"] as Dictionary
			elif od == "spar" and b.has("spar"): e = b["spar"] as Dictionary
			elif od == "victory" and b.has("victory"): e = b["victory"] as Dictionary
			elif (od == "nonlethal" or od == "spar") and b.has("nonlethal"): e = b["nonlethal"] as Dictionary
			elif not od.is_empty() and b.has(od): e = b[od] as Dictionary
			elif not k.is_empty() and b.has(k): e = b[k] as Dictionary
			else: e = (b["victory"] if b.has("victory") else b.get("default", {})) as Dictionary
		"coloc_bond", "bond_formed":
			var b: Dictionary = cb["cores_coloc_bond"] as Dictionary; var bk: String = str(_BOND_ALIAS.get(oc if not oc.is_empty() else (tok["tie_kind"] as String if not (tok["tie_kind"] as String).is_empty() else k), oc if not oc.is_empty() else (tok["tie_kind"] as String if not (tok["tie_kind"] as String).is_empty() else k)))
			if bool(tok["renewed_bond"]) and (bk.is_empty() or bk == "friend") and b.has("renewed_bond"): e = b["renewed_bond"] as Dictionary
			elif not bk.is_empty() and b.has(bk): e = b[bk] as Dictionary
			else: e = (b["friend"] if b.has("friend") else b.get("default", {})) as Dictionary
		"coloc_betrayal", "betrayal":
			var b: Dictionary = cb["cores_coloc_betrayal"] as Dictionary; var xk: String = oc if not oc.is_empty() else k
			e = (b[xk] if (not xk.is_empty() and b.has(xk)) else (b["betrayal"] if b.has("betrayal") else b.get("default", {}))) as Dictionary
		"dynamic_era_shift": e = _bank_or_def(cb["cores_dynamic_era_shift"] as Dictionary, (tok["era_id"] as String) if not (tok["era_id"] as String).is_empty() else k)
		"great_power_shift": e = _bank_or_def(cb["cores_great_power_shift"] as Dictionary, str(_GP_ALIAS.get(k, k)))
		"ruin_formed", "ruin_deepened":
			var brf: Dictionary = cb["cores_ruin_formed"] as Dictionary
			e = _bank_or_def(brf, "already_ruined" if (ruin_alr and brf.has("already_ruined")) else ("ruin_deepened" if cid == "ruin_deepened" else k))
		"sect_shattered": e = _bank_or_def(cb["cores_sect_shattered"] as Dictionary, k)
		"sect_schism":
			var b: Dictionary = cb["cores_sect_schism"] as Dictionary; var sck: String = _PC._normalize_schism_kind(k, tok["cause_kind"] as String)
			if not (tok["other_sect"] as String).is_empty(): e = (b[sck + "_splinter"] if (not sck.is_empty() and b.has(sck + "_splinter")) else b.get("default_splinter", {})) as Dictionary
			if e.is_empty() or (e["pool"] as PackedStringArray).is_empty(): e = _bank_or_def(b, sck)
		"sect_succession": e = _bank_or_def(cb["cores_sect_succession"] as Dictionary, _PC._normalize_succession_kind(k, oc, tok["actor"] as String))
		"war_declared": e = _bank_or_def(cb["cores_war_declared"] as Dictionary, k)
		"war_ended": e = _bank_or_def(cb["cores_war_ended"] as Dictionary, oc if not oc.is_empty() else k)
		"ht_ascended": e = (cb["cores_ht_ascended"] as Dictionary).get("default", {}) as Dictionary
		"ht_fallen": e = _bank_or_def(cb["cores_ht_fallen"] as Dictionary, k)
		"artifact_chronicle": e = _bank_or_def(cb["cores_artifact_chronicle"] as Dictionary, oc if not oc.is_empty() else k)
		"npc_event": e = _bank_or_def(cb["cores_npc_event"] as Dictionary, oc)
		"tie_end":
			var b: Dictionary = cb["cores_tie_end"] as Dictionary; var tek: String = tok["tie_kind"] as String
			tek = "divorced" if (((tok["reason"] as String).strip_edges().to_lower() == "divorced" or oc.strip_edges().to_lower() == "divorced") and b.has("divorced")) else str(_TIE_ALIAS.get(tek, tek))
			e = _bank_or_def(b, tek)
		_: e = (cb["cores_arc_fallback"] as Dictionary).get("default", {}) as Dictionary
	if e.is_empty() or (e["pool"] as PackedStringArray).is_empty(): return {"pool": _EMPTY_PSA, "flags": _EMPTY_I32, "solo": _EMPTY_I32}
	if (cid == "milestone_outcome" or cid == "milestone_complete") and oc == "forged_relic" and _PC._is_technique_name(tok["item"] as String):
		var b_mo: Dictionary = cb["cores_milestone_outcome"] as Dictionary
		if b_mo.has("forged_art"): return b_mo["forged_art"] as Dictionary
	return e

static func _bank_or_def(b: Dictionary, k: String) -> Dictionary: return (b[k] if (not k.is_empty() and b.has(k)) else b.get("default", {})) as Dictionary

static func _resolve_core_filtered_indices(cid: String, target: String, en_e: Dictionary, vi_e: Dictionary, en_p: String, vi_p: String) -> PackedInt32Array:
	var target_empty: bool = target.is_empty()
	if not ((cid == "ruin_formed" or cid == "ruin_deepened") and (_PC._is_already_ruined_place(en_p) or _PC._is_already_ruined_place(vi_p))):
		return (en_e["solo"] as PackedInt32Array) if target_empty else _EMPTY_I32
	var ef: PackedInt32Array = en_e["flags"] as PackedInt32Array; var vf: PackedInt32Array = vi_e["flags"] as PackedInt32Array; var out := PackedInt32Array()
	for i in ef.size():
		if ((ef[i] | vf[i]) & _CF_REDUNDANT_RUIN) == 0: out.append(i)
	if out.is_empty(): return (en_e["solo"] as PackedInt32Array) if target_empty else _EMPTY_I32
	if target_empty:
		var solo := PackedInt32Array()
		for ri in out:
			if (ef[ri] & _CF_TARGET) == 0: solo.append(ri)
		if not solo.is_empty(): return solo
	return out

static func _pick_core_side_idx(rng: RandomNumberGenerator, ph: int, cid: String, e: Dictionary, target: String, place: String, peer_place: String) -> int:
	var n: int = (e["pool"] as PackedStringArray).size()
	if n <= 1: return 0
	var flags: PackedInt32Array = e["flags"] as PackedInt32Array; var idx_arr: PackedInt32Array = _EMPTY_I32
	if (cid == "ruin_formed" or cid == "ruin_deepened") and (_PC._is_already_ruined_place(place) or _PC._is_already_ruined_place(peer_place)):
		var rf := PackedInt32Array()
		for i in n:
			if (flags[i] & _CF_REDUNDANT_RUIN) == 0: rf.append(i)
		if not rf.is_empty(): idx_arr = rf
	if target.is_empty():
		if idx_arr.is_empty(): idx_arr = e["solo"] as PackedInt32Array
		else:
			var sf := PackedInt32Array()
			for ri in idx_arr:
				if (flags[ri] & _CF_TARGET) == 0: sf.append(ri)
			if not sf.is_empty(): idx_arr = sf
	return _rng_idx(rng, ph, _SUF_CORE, n) if idx_arr.is_empty() else idx_arr[_rng_idx(rng, ph, _SUF_CORE, idx_arr.size())]

static func _needs_fb(cf: int, w: PackedStringArray) -> bool:
	var m: int = cf & _CF_FB_MASK
	if m == 0: return false
	for i in 9:
		if (m & (1 << i)) != 0 and w[i].is_empty(): return true
	return false

static func _fill_fb(cf: int, src: PackedStringArray, def_fb: PackedStringArray, unk_target: String) -> PackedStringArray:
	var cur: PackedStringArray = src
	if (cf & _CF_TARGET) != 0 and cur[0].is_empty(): cur[0] = unk_target
	for i in [1, 2, 3, 4, 5]:
		if (cf & (1 << i)) != 0 and cur[i].is_empty(): cur[i] = def_fb[i]
	if (cf & _CF_TITLE) != 0 and cur[6].is_empty(): cur[6] = cur[2] if not cur[2].is_empty() else def_fb[6]
	if (cf & _CF_ERA) != 0 and cur[7].is_empty(): cur[7] = def_fb[7]
	if (cf & _CF_NEW_TRAIT) != 0 and cur[8].is_empty(): cur[8] = def_fb[8]
	return cur

static func _get_opening_pack(bank: Dictionary, open_cat: String, cid: String, mask: int) -> Dictionary:
	var is_mem: bool = (cid == "memory_entry"); var ck: String = "%s|%d|%d" % [open_cat, 1 if is_mem else 0, mask]; var oc: Dictionary = bank["open_cache"] as Dictionary
	if oc.has(ck): return oc[ck] as Dictionary
	var raw_o: Dictionary = bank["openings_raw"] as Dictionary; var out_p := PackedStringArray(); var out_lv := PackedByteArray()
	if not open_cat.is_empty() and open_cat != "general" and raw_o.has(open_cat):
		var carr: Array = _arr(raw_o.get(open_cat))
		for ci in carr.size():
			if (mask & 4) != 0 and open_cat == "craft" and _PC._NON_ALCHEMY_CRAFT_OPENING_INDICES.has(ci): continue
			var s: String = str(carr[ci]).strip_edges(); out_p.append(s); out_lv.append(1 if _has_leaving_str(s) else 0)
	var garr: Array = _arr(raw_o.get("general"))
	for gi in garr.size():
		if (is_mem and _PC._MEMORY_EXCLUDED_GENERAL_OPENINGS.has(gi)) or ((mask & 1) != 0 and _PC._SKY_GENERAL_OPENING_INDICES.has(gi)) or ((mask & 2) != 0 and _PC._CALM_LULL_GENERAL_OPENING_INDICES.has(gi)) or ((mask & 8) != 0 and _PC._PERSONAL_ONLY_GENERAL_OPENING_INDICES.has(gi)) or ((mask & 16) != 0 and _PC._WATER_GENERAL_OPENING_INDICES.has(gi)): continue
		var gs: String = str(garr[gi]).strip_edges(); out_p.append(gs); out_lv.append(1 if _has_leaving_str(gs) else 0)
	var pk := {"pool": out_p, "lv": out_lv}; oc[ck] = pk
	return pk

static func _build_frame_pair(rng: RandomNumberGenerator, ph: int, en_b: Dictionary, vi_b: Dictionary, w: PackedInt32Array, is_int: bool) -> Array:
	if w.is_empty(): return ["", "", false]
	var bi: int = w[_rng_idx(rng, ph, _SUF_FBANK, w.size())]
	var ebd: Dictionary = (en_b["frames"] as Array)[bi] as Dictionary; var vbd: Dictionary = (vi_b["frames"] as Array)[bi] as Dictionary
	var pk: String = "parts_nw" if is_int else "parts_all"; var lk: String = "parts_nw_lv" if is_int else "parts_all_lv"
	var ep: Array = ebd[pk] as Array; var vp: Array = vbd[pk] as Array; var elv: Array = ebd[lk] as Array; var vlv: Array = vbd[lk] as Array
	var ew := PackedStringArray(); var vw := PackedStringArray(); var maybe_lv: bool = (ebd["join_lv"] as bool) or (vbd["join_lv"] as bool)
	for pi in ep.size():
		var eopts: PackedStringArray = ep[pi] as PackedStringArray
		if eopts.is_empty(): continue
		var idx: int = _rng_idx_fp(rng, ph, pi, eopts.size()); var et: String = eopts[idx]; var vt: String = (vp[pi] as PackedStringArray)[idx]
		if not et.is_empty(): ew.append(et)
		if not vt.is_empty(): vw.append(vt)
		if not maybe_lv and (((elv[pi] as PackedByteArray)[idx] | (vlv[pi] as PackedByteArray)[idx]) != 0): maybe_lv = true
	var es: String = "" if ew.is_empty() else (" ".join(ew) + (ebd["join"] as String)); var vs: String = "" if vw.is_empty() else (" ".join(vw) + (vbd["join"] as String))
	return [es, vs, maybe_lv and (_has_leaving_str(es) or _has_leaving_str(vs))]

static func _build_frame_mismatch(rng: RandomNumberGenerator, ph: int, en_b: Dictionary, vi_b: Dictionary, ew: PackedInt32Array, vw: PackedInt32Array, e_int: bool, v_int: bool) -> Array:
	var ef: Array = _build_frame_single(rng, ph, en_b, ew, e_int); var vf: Array = _build_frame_single(rng, ph, vi_b, vw, v_int)
	return [ef[0], vf[0], (ef[1] as bool) or (vf[1] as bool)]

static func _build_frame_single(rng: RandomNumberGenerator, ph: int, bank: Dictionary, w: PackedInt32Array, is_int: bool) -> Array:
	if w.is_empty(): return ["", false]
	var bd: Dictionary = (bank["frames"] as Array)[w[_rng_idx(rng, ph, _SUF_FBANK, w.size())]] as Dictionary
	var parts: Array = bd["parts_nw" if is_int else "parts_all"] as Array; var plv: Array = bd["parts_nw_lv" if is_int else "parts_all_lv"] as Array
	var words := PackedStringArray(); var maybe_lv: bool = bd["join_lv"] as bool
	for pi in parts.size():
		var opts: PackedStringArray = parts[pi] as PackedStringArray
		if opts.is_empty(): continue
		var idx: int = _rng_idx_fp(rng, ph, pi, opts.size())
		if not opts[idx].is_empty(): words.append(opts[idx])
		if not maybe_lv and (plv[pi] as PackedByteArray)[idx] != 0: maybe_lv = true
	var fs: String = "" if words.is_empty() else (" ".join(words) + (bd["join"] as String))
	return [fs, maybe_lv and _has_leaving_str(fs)]

static func _get_inflection_pack(bank: Dictionary, tok: Dictionary, cid: String, suppress_realm: bool) -> Dictionary:
	var ic: Dictionary = bank["inf_cache"] as Dictionary; var is_m: bool = _PC._is_mourning_event(cid, tok); var is_w: bool = _PC._is_wedding_event(cid, tok)
	var tid: String = tok["trait_id"] as String; var rid: String = tok["realm_id"] as String; var mk: String = tok["mem_kind"] as String
	var sk: String = _PC._normalize_succession_kind(tok["kind"] as String, tok["outcome"] as String, tok["actor"] as String) if cid == "sect_succession" else ""
	var sup_ber: bool = (mk == "bereavement" and cid != "memory_entry" and (_PC._NON_BEREAVEMENT_KINDS.has(tok["outcome"] as String) or _PC._NON_BEREAVEMENT_KINDS.has(tok["kind"] as String)))
	var excl_r: bool = (tid == "reclusive" and _PC._COMBAT_DUEL_COMP_IDS.has(cid))
	var ck: String = "M" if is_m else ("W" if is_w else ("S|%s|%d|%s" % [sk, 1 if suppress_realm else 0, rid] if cid == "sect_succession" else "N|%s|%s|%s|%s|%d|%d" % [tok["motive_id"] as String, tid, rid, mk, 1 if sup_ber else 0, 1 if excl_r else 0]))
	if ic.has(ck): return ic[ck] as Dictionary
	var mb: Dictionary = bank["inf_motive"] as Dictionary; var tb: Dictionary = bank["inf_trait"] as Dictionary; var rb: Dictionary = bank["inf_realm"] as Dictionary; var memb: Dictionary = bank["inf_mem"] as Dictionary
	var pool_a: Array = []; var lv_a: Array = []
	if is_m: _append_psa_lv(pool_a, lv_a, memb.get("bereavement", {})); _append_pick_idx(pool_a, lv_a, tb.get("guarded_default", {}), _MOURNING_GD_IDX)
	elif is_w: _append_psa_lv(pool_a, lv_a, memb.get("bond_formed", {})); _append_pick_idx(pool_a, lv_a, tb.get("default", {}), _WEDDING_TD_IDX)
	elif cid == "sect_succession":
		_append_psa_lv(pool_a, lv_a, mb.get("serve_sect", {})); _append_psa_lv(pool_a, lv_a, mb.get("legacy", {}))
		var tds: Dictionary = tb.get("default", {}) as Dictionary
		if not tds.is_empty():
			var tdsp: PackedStringArray = tds["pool"] as PackedStringArray; var tdsl: PackedByteArray = tds["lv"] as PackedByteArray
			for si in tdsp.size():
				if si != 13: pool_a.append(tdsp[si]); lv_a.append(tdsl[si])
		if not suppress_realm and (sk == "violent" or sk == "coup") and not rid.is_empty() and rb.has(rid): _append_psa_lv(pool_a, lv_a, rb[rid])
	else:
		var mid: String = tok["motive_id"] as String
		if not mid.is_empty() and mb.has(mid): _append_psa_lv(pool_a, lv_a, mb[mid])
		if not tid.is_empty() and tb.has(tid) and not excl_r: _append_psa_lv(pool_a, lv_a, tb[tid])
		if not rid.is_empty() and rb.has(rid): _append_psa_lv(pool_a, lv_a, rb[rid])
		var mk_eff: String = "duel_loss" if (mk == "duel_defeat" and not memb.has("duel_defeat")) else ("bond_formed" if (mk == "dao_lu_bond" and not memb.has("dao_lu_bond")) else mk)
		if not mk_eff.is_empty() and not sup_ber and memb.has(mk_eff): _append_psa_lv(pool_a, lv_a, memb[mk_eff])
		if pool_a.size() < 6:
			var gdd: Dictionary = tb.get("guarded_default", {}) as Dictionary
			if _PC._INTROVERTED_TRAITS.has(tid) and not gdd.is_empty() and not (gdd["pool"] as PackedStringArray).is_empty(): _append_psa_lv(pool_a, lv_a, gdd)
			else: _append_psa_lv(pool_a, lv_a, mb.get("default", {})); _append_psa_lv(pool_a, lv_a, tb.get("default", {}))
	var res := {"pool": PackedStringArray(pool_a), "lv": PackedByteArray(lv_a)}
	if ic.size() < _MAX_INFLECT_CACHE: ic[ck] = res
	return res

static func _select_coda_base(bank: Dictionary, mood_cat: String, coda_cat: String, is_lead: bool) -> Dictionary:
	var cache: Dictionary = bank["cl_base_cache" if is_lead else "coda_base_cache"] as Dictionary; var ck: String = mood_cat + "|" + coda_cat
	if cache.has(ck): return cache[ck] as Dictionary
	var src: Dictionary = bank["cl_idx" if is_lead else "codas_idx"] as Dictionary; var dsrc: Dictionary = bank["cl_dirs_idx" if is_lead else "coda_dirs_idx"] as Dictionary
	var me: Dictionary = src.get(mood_cat, {}) as Dictionary if not mood_cat.is_empty() else {}
	var pool := PackedStringArray(); var lv := PackedByteArray(); var dirs := PackedByteArray(); var tag: String = coda_cat
	if not me.is_empty() and not (me["pool"] as PackedStringArray).is_empty():
		pool = me["pool"] as PackedStringArray; lv = me["lv"] as PackedByteArray; dirs = dsrc.get(mood_cat, _EMPTY_U8) as PackedByteArray; tag = mood_cat
	elif coda_cat == "cultivation" and src.has("cultivation") and not ((src["cultivation"] as Dictionary)["pool"] as PackedStringArray).is_empty():
		var ce: Dictionary = src["cultivation"] as Dictionary; pool = ce["pool"] as PackedStringArray; lv = ce["lv"] as PackedByteArray; dirs = dsrc.get("cultivation", _EMPTY_U8) as PackedByteArray
	else:
		var pa: Array = []; var la: Array = []
		if not coda_cat.is_empty() and coda_cat != "general" and src.has(coda_cat): _append_psa_lv(pa, la, src[coda_cat]); dirs.append_array(dsrc.get(coda_cat, _EMPTY_U8) as PackedByteArray)
		if src.has("general"): _append_psa_lv(pa, la, src["general"]); dirs.append_array(dsrc.get("general", _EMPTY_U8) as PackedByteArray)
		pool = PackedStringArray(pa); lv = PackedByteArray(la)
	var out := {"pool": pool, "lv": lv, "dirs": dirs, "tag": tag}; cache[ck] = out
	return out

static func _get_coda_pair_indices(pb: Dictionary, en_b: Dictionary, vi_b: Dictionary, ctx: Dictionary, is_lead: bool, sig: String, body_lv: bool) -> PackedInt32Array:
	var cache: Dictionary = pb["cl_idx_cache" if is_lead else "coda_idx_cache"] as Dictionary
	if cache.has(sig): return cache[sig] as PackedInt32Array
	var eb: Dictionary = _select_coda_base(en_b, ctx["mood_cat"] as String, ctx["coda_cat"] as String, is_lead); var vb: Dictionary = _select_coda_base(vi_b, ctx["mood_cat"] as String, ctx["coda_cat"] as String, is_lead)
	if (eb["tag"] as String) != (vb["tag"] as String) or (eb["pool"] as PackedStringArray).size() != (vb["pool"] as PackedStringArray).size() or (eb["dirs"] as PackedByteArray) != (vb["dirs"] as PackedByteArray): return _EMPTY_I32
	var out: PackedInt32Array = _filter_coda_indices((eb["pool"] as PackedStringArray).size(), eb["tag"] as String, eb["dirs"] as PackedByteArray, eb["lv"] as PackedByteArray, vb["lv"] as PackedByteArray, ctx, is_lead, body_lv)
	cache[sig] = out
	return out

static func _pick_coda_pair(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, idx_arr: PackedInt32Array, en_b: Dictionary, vi_b: Dictionary, ctx: Dictionary, is_lead: bool, body_lv: bool) -> Array:
	if not idx_arr.is_empty():
		var ri: int = idx_arr[_rng_idx(rng, ph, suf, idx_arr.size())]
		return [(en_b["pool"] as PackedStringArray)[ri], (vi_b["pool"] as PackedStringArray)[ri]]
	return [_pick_coda_fb(rng, ph, suf, en_b, ctx, is_lead, body_lv), _pick_coda_fb(rng, ph, suf, vi_b, ctx, is_lead, body_lv)]

static func _pick_coda_side(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, idx_arr: PackedInt32Array, base: Dictionary, ctx: Dictionary, is_lead: bool, body_lv: bool) -> String:
	if not idx_arr.is_empty(): return (base["pool"] as PackedStringArray)[idx_arr[_rng_idx(rng, ph, suf, idx_arr.size())]]
	return _pick_coda_fb(rng, ph, suf, base, ctx, is_lead, body_lv)

static func _pick_coda_fb(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, base: Dictionary, ctx: Dictionary, is_lead: bool, body_lv: bool) -> String:
	var p: PackedStringArray = base["pool"] as PackedStringArray
	if p.is_empty(): return ""
	var lv: PackedByteArray = base["lv"] as PackedByteArray; var idxs: PackedInt32Array = _filter_coda_indices(p.size(), base["tag"] as String, base["dirs"] as PackedByteArray, lv, lv, ctx, is_lead, body_lv)
	return p[idxs[_rng_idx(rng, ph, suf, idxs.size())]]

static func _filter_coda_indices(n: int, tag: String, dirs: PackedByteArray, en_lv: PackedByteArray, vi_lv: PackedByteArray, ctx: Dictionary, is_lead: bool, body_lv: bool) -> PackedInt32Array:
	var idxs := PackedInt32Array(); idxs.resize(n)
	for i in n: idxs[i] = i
	if n <= 1: return idxs
	var mc: String = ctx["mood_cat"] as String
	if (ctx["is_combat_duel"] as bool) and mc == "guarded": idxs = _excl_idx(idxs, _PC._NON_DUEL_GUARDED_CODA_LEAD_INDICES if is_lead else _PC._NON_DUEL_GUARDED_CODA_INDICES)
	if (ctx["is_drawn_war"] as bool) and tag == "martial": idxs = _excl_idx(idxs, _PC._DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS if is_lead else _PC._DRAWN_WAR_EXCLUDED_MARTIAL_CODAS)
	if is_lead:
		if (ctx["is_mourning"] as bool) and mc == "somber": idxs = _excl_idx(idxs, _PC._NON_MOURNING_SOMBER_CODA_LEAD_INDICES)
	elif mc == "somber" and idxs.size() > 1:
		var m: bool = ctx["is_mourning"] as bool; var rs: bool = ctx["is_ruin_sect_fall"] as bool; var nfb: bool = ctx["is_non_fatal_betrayal"] as bool; var nl: bool = ctx["is_non_lethal_non_death"] as bool
		if m or rs or nfb or nl:
			var nf := PackedInt32Array()
			for oi in idxs:
				if (m and _PC._NON_MOURNING_SOMBER_CODA_INDICES.has(oi)) or ((rs or nl) and _PC._PERSONAL_MORTALITY_SOMBER_CODA_INDICES.has(oi)) or (nfb and _PC._NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS.has(oi)): continue
				nf.append(oi)
			if not nf.is_empty(): idxs = nf
	var rm: String = ctx["req_coda_mode"] as String
	if not rm.is_empty() and idxs.size() > 1 and not dirs.is_empty():
		var ds := PackedInt32Array(); var dn := PackedInt32Array(); var wp: bool = (rm == "rise")
		for oi in idxs:
			var dt: int = dirs[oi] if oi < dirs.size() else _DIR_NEUTRAL
			if (wp and dt == _DIR_POS) or (not wp and dt == _DIR_NEG): ds.append(oi)
			if (wp and dt != _DIR_NEG) or (not wp and dt != _DIR_POS): dn.append(oi)
		if not wp and (ctx["strict_decline"] as bool) and not ds.is_empty(): idxs = ds
		elif not dn.is_empty(): idxs = dn
	if not is_lead and tag == "martial" and idxs.size() > 2:
		var mm: int = int(ctx["martial_mask"]); var sc: bool = (mm & 1) != 0; var ca: bool = (mm & 2) != 0
		if not sc or not ca:
			var nf2 := PackedInt32Array()
			for oi in idxs:
				if ((oi == _PC._SCORCHED_EARTH_MARTIAL_CODA_IDX or oi == _PC._HEALING_PILL_MARTIAL_CODA_IDX) and not sc) or (_MARTIAL_COMBAT_EXCL.has(oi) and not ca): continue
				nf2.append(oi)
			if not nf2.is_empty(): idxs = nf2
	if body_lv and idxs.size() > 1:
		var nf3 := PackedInt32Array()
		for oi in idxs:
			if (en_lv[oi] | vi_lv[oi]) == 0: nf3.append(oi)
		if not nf3.is_empty(): idxs = nf3
	return idxs

static func _classify_cause_key(cid: String, tok: Dictionary) -> Array:
	var fam: String = tok["family_id"] as String; var oc: String = tok["outcome"] as String; var mk: String = tok["kind"] as String; var memk: String = tok["mem_kind"] as String
	if cid in ["coloc_bond", "bond_formed", "marriage", "dao_lu_bond"]:
		var bo: String = oc if not oc.is_empty() else (tok["tie_kind"] as String if not (tok["tie_kind"] as String).is_empty() else mk)
		return [0, ""] if (bo == "reconcile" or bo == "reconciliation") else [0, "forbidden_bond" if fam == "forbidden_bond" else ""]
	if cid in ["milestone_intent", "milestone_outcome", "milestone_complete"] and (_PC._PEACEFUL_MILESTONE_KINDS.has(oc) or (oc.is_empty() and _PC._PEACEFUL_MILESTONE_KINDS.has(mk))): return [0, ""]
	if cid == "breakthrough" or cid == "memory_entry": return [0, ""]
	if cid == "coloc_betrayal" or cid == "betrayal" or fam == "mentor_betrayal" or memk == "betrayal" or oc == "betrayal" or oc == "betrayed_by_ally": return [1 if oc == "grudge" else (2 if oc == "theft" else 3), ""]
	var ex: String = tok["cause_kind"] as String
	if not ex.is_empty():
		if ex.contains("blood") or ex.contains("vendetta") or ex.contains("feud") or ex.contains("revenge") or ex.contains("kin"): return [0, "blood_feud"]
		if ex.contains("relic") or ex.contains("item") or ex.contains("treasure"): return [0, "relic_claim"]
		if ex.contains("oath") or ex.contains("betray") or ex.contains("traitor"): return [0, "broken_oath"]
		if ex.contains("border") or ex.contains("land") or ex.contains("territory"): return [0, "border_claim"]
		if ex.contains("elder") or ex.contains("sect") or ex.contains("standing"): return [0, "sect_standing"]
		if ex.contains("trade") or ex.contains("auction") or ex.contains("debt") or ex.contains("tribute"): return [0, "trade_dispute"]
		if ex.contains("war"): return [0, "war_enemy"]
		if ex.contains("rival"): return [0, "rivalry"]
	if _FAM_CAUSE.has(fam): return [0, _FAM_CAUSE[fam]]
	if _HK_CAUSE.has(tok["hook_kind"] as String): return [0, _HK_CAUSE[tok["hook_kind"] as String]]
	if mk == "avenge_fallen_kin" or oc == "avenged_kin" or oc == "avenge_failed": return [0, "blood_feud"]
	if mk in ["usurp_elder_seat", "claim_sect_elder_seat"] or oc in ["usurped_elder", "usurped", "repelled", "claimed_elder_seat", "elder_claim_repelled"]: return [0, "sect_standing"]
	if cid == "war_declared" or cid == "war_ended": return [0, "" if mk == "compact_enforce" else ("blood_feud" if mk == "vendetta" else ("relic_claim" if mk == "relic" else "border_claim"))]
	if cid == "sect_schism":
		var sck: String = _PC._normalize_schism_kind(mk, ex)
		return [0, "" if (not (tok["other_sect"] as String).is_empty() and sck in ["doctrine", "succession", "elder_revolt"]) else "sect_schism"]
	if cid == "sect_shattered": return [0, "sect_schism"]
	if cid in ["coloc_duel", "duel_win", "duel_spar", "duel_lethal"]: return [4 if (bool(tok["lethal"]) or oc == "lethal" or cid == "duel_lethal") else 5, ""]
	return [0, "general"] if (cid == "arc_stage" or cid == "arc_climax") else [0, ""]

static func _compute_wrap_flags(rng: RandomNumberGenerator, ph: int, en_cf: int, vi_cf: int, en_p: String, en_s: String, vi_p: String, vi_s: String) -> PackedByteArray:
	var out := PackedByteArray([0, 0, 0, 0]); var r: int = -1
	if (en_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0:
		if not en_p.is_empty() and not en_s.is_empty():
			if en_p == en_s: out[0] = 1
			else: r = _rng_idx(rng, ph, _SUF_LOC_OR_SECT, 2); out[0 if r == 0 else 1] = 1
		elif not en_p.is_empty(): out[0] = 1
		elif not en_s.is_empty(): out[1] = 1
	if (vi_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0:
		if not vi_p.is_empty() and not vi_s.is_empty():
			if vi_p == vi_s: out[2] = 1
			else:
				if r < 0: r = _rng_idx(rng, ph, _SUF_LOC_OR_SECT, 2)
				out[2 if r == 0 else 3] = 1
		elif not vi_p.is_empty(): out[2] = 1
		elif not vi_s.is_empty(): out[3] = 1
	return out

static func _pick_cause_pair(rng: RandomNumberGenerator, ph: int, cid: String, en_b: Dictionary, vi_b: Dictionary, en_cf: int, vi_cf: int, en_up: bool, en_us: bool, vi_up: bool, vi_us: bool, en_it: String, en_p: String, en_s: String, vi_it: String, vi_p: String, vi_s: String, ck_mode: int, fixed_ck: String) -> Array:
	if not (en_b["cause_has_plain"] as bool) and not (vi_b["cause_has_plain"] as bool): return ["", "", 0, 0]
	var ic: bool = cid in ["coloc_duel", "duel_win", "duel_lethal", "coloc_betrayal", "betrayal", "arc_stage", "arc_climax"]
	var ehi: bool = ic and not en_it.is_empty() and (en_cf & _CF_ITEM) == 0; var vhi: bool = ic and not vi_it.is_empty() and (vi_cf & _CF_ITEM) == 0
	var eci: Dictionary = en_b["cause_item"] as Dictionary; var vci: Dictionary = vi_b["cause_item"] as Dictionary
	if ehi and vhi and not (eci["pool"] as PackedStringArray).is_empty() and (eci["pool"] as PackedStringArray).size() == (vci["pool"] as PackedStringArray).size():
		var i: int = _rng_idx(rng, ph, _SUF_CAUSE_ITEM, (eci["pool"] as PackedStringArray).size())
		return [(eci["pool"] as PackedStringArray)[i], (vci["pool"] as PackedStringArray)[i], (eci["flags"] as PackedInt32Array)[i], (vci["flags"] as PackedInt32Array)[i]]
	var ck: String = fixed_ck
	if ck_mode > 0:
		var opts: PackedStringArray = _BETRAYAL_GRUDGE_CK if ck_mode == 1 else (_BETRAYAL_THEFT_CK if ck_mode == 2 else (_BETRAYAL_DEF_CK if ck_mode == 3 else (_DUEL_LETHAL_CK if ck_mode == 4 else _DUEL_DEF_CK)))
		ck = opts[_rng_idx(rng, ph, _SUF_CK, opts.size())]
	if ck.is_empty(): return ["", "", 0, 0]
	var ecs: bool = not en_s.is_empty() and not en_up and not en_us and (en_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0
	var vcs: bool = not vi_s.is_empty() and not vi_up and not vi_us and (vi_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0
	var ecp: bool = not en_p.is_empty() and not en_up and not en_us and (en_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0
	var vcp: bool = not vi_p.is_empty() and not vi_up and not vi_us and (vi_cf & (_CF_PLACE | _CF_SECT | _CF_OTHER_SECT)) == 0
	if ehi == vhi and ecs == vcs and ecp == vcp:
		var ra: int = -1
		if not ehi and ecs and ck in ["sect_standing", "border_claim", "sect_schism"]:
			var ese: Dictionary = en_b["cause_sect"] as Dictionary; var vse: Dictionary = vi_b["cause_sect"] as Dictionary
			if not (ese["pool"] as PackedStringArray).is_empty() and (ese["pool"] as PackedStringArray).size() == (vse["pool"] as PackedStringArray).size():
				ra = _rng_idx(rng, ph, _SUF_C_ANCH, 2)
				if ra == 0:
					var si: int = _rng_idx(rng, ph, _SUF_CAUSE_SECT, (ese["pool"] as PackedStringArray).size())
					return [(ese["pool"] as PackedStringArray)[si], (vse["pool"] as PackedStringArray)[si], (ese["flags"] as PackedInt32Array)[si], (vse["flags"] as PackedInt32Array)[si]]
		if not ehi and ecp and ck in ["relic_claim", "border_claim", "ruin_delve"]:
			var epe: Dictionary = en_b["cause_place"] as Dictionary; var vpe: Dictionary = vi_b["cause_place"] as Dictionary
			if not (epe["pool"] as PackedStringArray).is_empty() and (epe["pool"] as PackedStringArray).size() == (vpe["pool"] as PackedStringArray).size():
				if ra < 0: ra = _rng_idx(rng, ph, _SUF_C_ANCH, 2)
				if ra == 0:
					var pi: int = _rng_idx(rng, ph, _SUF_CAUSE_PLACE, (epe["pool"] as PackedStringArray).size())
					return [(epe["pool"] as PackedStringArray)[pi], (vpe["pool"] as PackedStringArray)[pi], (epe["flags"] as PackedInt32Array)[pi], (vpe["flags"] as PackedInt32Array)[pi]]
		var ep: Dictionary = (en_b["cause_plain"] as Dictionary).get(ck, {}) as Dictionary; var vp: Dictionary = (vi_b["cause_plain"] as Dictionary).get(ck, {}) as Dictionary
		if not ep.is_empty() and not vp.is_empty() and not (ep["pool"] as PackedStringArray).is_empty() and (ep["pool"] as PackedStringArray).size() == (vp["pool"] as PackedStringArray).size():
			var ci2: int = _rng_idx(rng, ph, _SUF_CAUSE, (ep["pool"] as PackedStringArray).size())
			return [(ep["pool"] as PackedStringArray)[ci2], (vp["pool"] as PackedStringArray)[ci2], (ep["flags"] as PackedInt32Array)[ci2], (vp["flags"] as PackedInt32Array)[ci2]]
	var er: Array = _pick_cause_side(rng, ph, en_b, ehi, ecs, ecp, ck); var vr: Array = _pick_cause_side(rng, ph, vi_b, vhi, vcs, vcp, ck)
	return [er[0], vr[0], er[1], vr[1]]

static func _pick_cause_side(rng: RandomNumberGenerator, ph: int, bank: Dictionary, hi: bool, cs: bool, cp: bool, ck: String) -> Array:
	if not (bank["cause_has_plain"] as bool): return ["", 0]
	if hi and not ((bank["cause_item"] as Dictionary)["pool"] as PackedStringArray).is_empty():
		var ie: Dictionary = bank["cause_item"] as Dictionary; var i: int = _rng_idx(rng, ph, _SUF_CAUSE_ITEM, (ie["pool"] as PackedStringArray).size()); return [(ie["pool"] as PackedStringArray)[i], (ie["flags"] as PackedInt32Array)[i]]
	if cs and ck in ["sect_standing", "border_claim", "sect_schism"] and not ((bank["cause_sect"] as Dictionary)["pool"] as PackedStringArray).is_empty() and _rng_idx(rng, ph, _SUF_C_ANCH, 2) == 0:
		var se: Dictionary = bank["cause_sect"] as Dictionary; var i: int = _rng_idx(rng, ph, _SUF_CAUSE_SECT, (se["pool"] as PackedStringArray).size()); return [(se["pool"] as PackedStringArray)[i], (se["flags"] as PackedInt32Array)[i]]
	if cp and ck in ["relic_claim", "border_claim", "ruin_delve"] and not ((bank["cause_place"] as Dictionary)["pool"] as PackedStringArray).is_empty() and _rng_idx(rng, ph, _SUF_C_ANCH, 2) == 0:
		var pe: Dictionary = bank["cause_place"] as Dictionary; var i: int = _rng_idx(rng, ph, _SUF_CAUSE_PLACE, (pe["pool"] as PackedStringArray).size()); return [(pe["pool"] as PackedStringArray)[i], (pe["flags"] as PackedInt32Array)[i]]
	var ce: Dictionary = (bank["cause_plain"] as Dictionary).get(ck, {}) as Dictionary
	if ce.is_empty() or (ce["pool"] as PackedStringArray).is_empty(): return ["", 0]
	var i2: int = _rng_idx(rng, ph, _SUF_CAUSE, (ce["pool"] as PackedStringArray).size()); return [(ce["pool"] as PackedStringArray)[i2], (ce["flags"] as PackedInt32Array)[i2]]

static func _grammar_cat_key(bank: Dictionary, up: bool, us: bool, is_macro: bool, has_cause: bool, is_imp: bool) -> String:
	var gp: Dictionary = bank["grammar_packs"] as Dictionary; var k: String = "base"
	if up: k = "with_place_caused" if (has_cause and not ((gp["with_place_caused"] as Dictionary)["pool"] as PackedStringArray).is_empty()) else ("with_place" if not ((gp["with_place"] as Dictionary)["pool"] as PackedStringArray).is_empty() else "base")
	elif us: k = "with_sect_caused" if (has_cause and not ((gp["with_sect_caused"] as Dictionary)["pool"] as PackedStringArray).is_empty()) else ("with_sect" if not ((gp["with_sect"] as Dictionary)["pool"] as PackedStringArray).is_empty() else "base")
	elif is_macro and not ((gp["macro"] as Dictionary)["pool"] as PackedStringArray).is_empty(): k = "macro"
	elif has_cause and not ((gp["base_caused"] as Dictionary)["pool"] as PackedStringArray).is_empty(): k = "base_caused"
	if ((gp[k] as Dictionary)["pool"] as PackedStringArray).is_empty(): k = "base"
	return (k + ":ni") if is_imp else k

static func _pick_grammar_pair(rng: RandomNumberGenerator, ph: int, en_pk: Dictionary, vi_pk: Dictionary, is_imp: bool) -> Array:
	var ep: PackedStringArray = en_pk["pool"] as PackedStringArray; var vp: PackedStringArray = vi_pk["pool"] as PackedStringArray
	var ef: PackedInt32Array = en_pk["flags"] as PackedInt32Array; var vf: PackedInt32Array = vi_pk["flags"] as PackedInt32Array
	var eg: String = ""; var egf: int = 0; var vg: String = ""; var vgf: int = 0
	if ep.size() == vp.size() and not ep.is_empty():
		var gi: int = _rng_idx(rng, ph, _SUF_GRAMMAR, ep.size()); eg = ep[gi]; egf = ef[gi]; vg = vp[gi]; vgf = vf[gi]
	else:
		if not ep.is_empty():
			var egi: int = _rng_idx(rng, ph, _SUF_GRAMMAR, ep.size()); eg = ep[egi]; egf = ef[egi]
		if not vp.is_empty():
			var vgi: int = _rng_idx(rng, ph, _SUF_GRAMMAR, vp.size()); vg = vp[vgi]; vgf = vf[vgi]
	var fb: String = "{open}, {core}, {coda}." if is_imp else "{open}, {core}, {inflect} — {coda}."
	if eg.is_empty(): eg = fb; egf = _grammar_flags(fb)
	if vg.is_empty(): vg = fb; vgf = _grammar_flags(fb)
	return [eg, egf, vg, vgf]

static func _strip_fronted_clause(g: String, gf: int, core: String) -> Array:
	var st: bool = false
	if (gf & _GF_BEG_FRAME) != 0 and g.begins_with("{frame}"): g = g.substr(7); st = true
	elif (gf & _GF_BEG_OPEN) != 0 and g.begins_with("{open}, "): g = g.substr(8); st = true
	elif (gf & _GF_BEG_OPEN_LOW) != 0 and g.begins_with("{open_low}, "): g = g.substr(12); st = true
	return [g, _PC._capitalize_first(core)] if (st and g.begins_with("{core}")) else [g, core]

static func _fix_semi_joins(g: String, gf: int, core_comma: bool) -> String:
	for pair in [[_GF_SEMI_CODA, "; {coda}", " — {coda}", ", {coda}"], [_GF_SEMI_INFLECT, "; {inflect}", " — {inflect}", ", {inflect}"]]:
		var tok: String = pair[1] as String
		if (gf & int(pair[0])) != 0 and g.contains(tok):
			var before: String = g.get_slice(tok, 0)
			g = g.replace(tok, (pair[2] if ((core_comma or before.ends_with(", {inflect}") or before.ends_with(", {cause}")) and not before.contains(" — ")) else pair[3]) as String)
	return g

# --- Zero-Dict-Alloc Substitution, Sanitization, RNG & Shared Utilities -------

static func _fill_render_bufs(cv: Array, ev: Array, gf: int, fr: String, op: String, core: String, cause: String, inf: String, coda: String, cl: String, li: String, ld: String, si: String, sd: String, cur: PackedStringArray) -> void:
	cv[0] = fr; cv[1] = op; cv[2] = _PC._lowercase_first(op) if (gf & _GF_HAS_OPEN_LOW) != 0 else ""; cv[3] = core; cv[4] = cause
	cv[5] = inf; cv[6] = _PC._capitalize_first(inf) if (gf & _GF_HAS_INFLECT_CAP) != 0 else ""; cv[7] = coda; cv[8] = cl; cv[9] = li; cv[10] = ld; cv[11] = si; cv[12] = sd
	ev[1] = cur[0]; ev[2] = cur[5]; ev[3] = cur[3]; ev[4] = cur[4]; ev[5] = cur[1]; ev[6] = cur[2]; ev[7] = cur[6]; ev[8] = cur[7]; ev[10] = cur[8]

static func _sub_indexed(tpl: String, idx_map: Dictionary, vals: Array) -> String:
	if tpl.is_empty() or not tpl.contains("{"): return tpl
	var parts := PackedStringArray(); var n: int = tpl.length(); var i: int = 0; var seg: int = 0
	while i < n:
		var oi: int = tpl.find("{", i)
		if oi < 0: break
		var ci: int = tpl.find("}", oi + 1)
		if ci < 0: break
		var tok: String = tpl.substr(oi + 1, ci - oi - 1)
		if idx_map.has(tok):
			if oi > seg: parts.append(tpl.substr(seg, oi - seg))
			parts.append(str(vals[int(idx_map[tok])])); seg = ci + 1; i = ci + 1
		else: i = oi + 1
	if seg < n: parts.append(tpl.substr(seg))
	return "".join(parts)

static func _sanitize_prose_fast(text: String) -> String:
	var s: String = text
	while s.contains("{"):
		var oi: int = s.find("{"); var ci: int = s.find("}", oi + 1)
		if ci < 0: s = s.substr(0, oi) + s.substr(oi + 1); break
		s = s.substr(0, oi) + s.substr(ci + 1)
	if s.contains("\t"): s = s.replace("\t", " ")
	if s.contains("\r"): s = s.replace("\r", " ")
	if s.contains("\n"): s = s.replace("\n", " ")
	while s.contains("  "): s = s.replace("  ", " ")
	s = s.strip_edges()
	for si in _SAN_FROM.size():
		var f: String = _SAN_FROM[si]
		while s.contains(f): s = s.replace(f, _SAN_TO[si])
	while s.contains("  "): s = s.replace("  ", " ")
	s = s.strip_edges()
	if not s.is_empty():
		var c0: String = s.substr(0, 1)
		if c0 == "," or c0 == ";" or c0 == ":" or c0 == "—" or c0 == "-":
			var ch: bool = true
			while ch and not s.is_empty():
				ch = false
				for pref: String in _LEAD_PUNCT:
					if s.begins_with(pref): s = s.substr(pref.length()).strip_edges(); ch = true; break
	if s.is_empty(): return ""
	if s.contains("Ruined Abode"):
		for ri in _RUINED_FIX_FROM.size():
			if s.contains(_RUINED_FIX_FROM[ri]): s = s.replace(_RUINED_FIX_FROM[ri], _RUINED_FIX_TO[ri])
	if s.contains("for their own"): s = s.replace("for their own", "as their own")
	s = _PC._capitalize_first(s)
	var lc: String = s.substr(s.length() - 1, 1)
	return (s + ".") if (lc != "." and lc != "!" and lc != "?") else s

static func _rng_idx(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, count: int) -> int:
	if count <= 1: return 0 if count == 1 else -1
	rng.seed = RngUtils.stable_hash_bytes(ph, suf); return rng.randi_range(0, count - 1)

static func _rng_idx_fp(rng: RandomNumberGenerator, ph: int, pi: int, count: int) -> int:
	if count <= 1: return 0 if count == 1 else -1
	rng.seed = RngUtils.stable_hash_bytes(ph, _FP_SUFS[pi] as PackedByteArray) if pi < _FP_SUFS.size() else RngUtils.stable_hash_continue(ph, "fp" + str(pi))
	return rng.randi_range(0, count - 1)

static func _pick_pair_lv(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, ep: Dictionary, vp: Dictionary, same_mode: bool) -> Array:
	var ea: PackedStringArray = ep["pool"] as PackedStringArray; var va: PackedStringArray = vp["pool"] as PackedStringArray
	var elv: PackedByteArray = ep["lv"] as PackedByteArray; var vlv: PackedByteArray = vp["lv"] as PackedByteArray
	if same_mode and ea.size() == va.size():
		var i: int = _rng_idx(rng, ph, suf, ea.size()); return [ea[i], va[i], (elv[i] | vlv[i]) != 0] if i >= 0 else ["", "", false]
	var ei: int = _rng_idx(rng, ph, suf, ea.size()); var vi: int = _rng_idx(rng, ph, suf, va.size())
	return [ea[ei] if ei >= 0 else "", va[vi] if vi >= 0 else "", (ei >= 0 and elv[ei] != 0) or (vi >= 0 and vlv[vi] != 0)]

static func _check_lv_idx(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, pk: Dictionary) -> bool:
	var i: int = _rng_idx(rng, ph, suf, (pk["pool"] as PackedStringArray).size())
	return i >= 0 and (pk["lv"] as PackedByteArray)[i] != 0

static func _pick_pair_psa(rng: RandomNumberGenerator, ph: int, suf: PackedByteArray, e_on: bool, v_on: bool, ea: PackedStringArray, va: PackedStringArray) -> Array:
	if not e_on and not v_on: return ["", ""]
	if e_on and v_on and ea.size() == va.size():
		var i: int = _rng_idx(rng, ph, suf, ea.size()); return [ea[i], va[i]] if i >= 0 else ["", ""]
	var ei: int = _rng_idx(rng, ph, suf, ea.size()) if e_on else -1; var vi: int = _rng_idx(rng, ph, suf, va.size()) if v_on else -1
	return [ea[ei] if ei >= 0 else "", va[vi] if vi >= 0 else ""]

static func _excl_idx(idxs: PackedInt32Array, excl: Dictionary) -> PackedInt32Array:
	if idxs.size() <= 1: return idxs
	var nf := PackedInt32Array()
	for oi in idxs:
		if not excl.has(oi): nf.append(oi)
	return nf if not nf.is_empty() else idxs

static func _embeds_loc(item: String, place: String, sect: String) -> bool:
	return not item.is_empty() and ((not place.is_empty() and item.contains(place)) or (not sect.is_empty() and item.contains(sect)))

static func _has_leaving_str(s: String) -> bool:
	if s.is_empty(): return false
	var low: String = s.to_lower(); return low.contains("leaving ") or low.contains("để lại ")

static func _has_leaving_conservative(s: String) -> bool:
	if s.is_empty(): return false
	var low: String = s.to_lower(); return low.contains("leaving") or low.contains("để lại") or low.ends_with("để")

static func _has_any_probe(low: String, probes: PackedStringArray) -> bool:
	for p: String in probes:
		if low.contains(p): return true
	return false

static func _to_stripped_psa(arr: Array) -> PackedStringArray:
	var out := PackedStringArray(); out.resize(arr.size())
	for i in arr.size(): out[i] = str(arr[i]).strip_edges()
	return out

static func _append_psa_lv(dp: Array, dl: Array, ev: Variant) -> void:
	if ev is Dictionary and not (ev as Dictionary).is_empty():
		var e: Dictionary = ev as Dictionary
		dp.append_array(Array(e["pool"] as PackedStringArray))
		dl.append_array(Array(e["lv"] as PackedByteArray))

static func _append_pick_idx(dp: Array, dl: Array, ev: Variant, indices: PackedInt32Array) -> void:
	if not (ev is Dictionary) or (ev as Dictionary).is_empty(): return
	var e: Dictionary = ev as Dictionary; var p: PackedStringArray = e["pool"] as PackedStringArray; var lv: PackedByteArray = e["lv"] as PackedByteArray
	for i in indices:
		if i < p.size(): dp.append(p[i]); dl.append(lv[i])

static func _first_nonempty_psa(d: Dictionary, keys: PackedStringArray) -> String:
	for k: String in keys:
		if d.has(k):
			var v: String = str(d.get(k, "")).strip_edges()
			if not v.is_empty(): return v
	return ""

static func _dict(v: Variant) -> Dictionary: return v as Dictionary if v is Dictionary else {}
static func _arr(v: Variant) -> Array: return v as Array if v is Array else []

# --- Echo, Grammar & Mask Fast Paths ------------------------------------------

static func _is_hard_err_fast(txt: String, txt_low: String, probe_low: String, frame: String, core_tpl: String, gram_tpl: String) -> bool:
	if txt_low.contains("quanh vùng nơi") or _has_double_through_fast(txt_low) or _has_doubled_prep_or_verb_fast(probe_low): return true
	if _has_chained_dash_participles_fast(txt, txt_low) or _has_stacked_conj_or_dangling_fast(txt_low, frame, core_tpl, gram_tpl): return true
	return _has_frame_word_echo_fast(frame)

static func _has_frame_word_echo_fast(frame_str: String) -> bool:
	if frame_str.length() < 9: return false
	var s: String = frame_str.strip_edges()
	if s.length() < 9: return false
	var seen_stems: Dictionary = {}
	for ws: String in _strip_punct_spaces(s.to_lower(), false).split(" ", false):
		if ws.length() < 4 or _FRAME_STOP.has(ws): continue
		var st: String = _word_echo_stem_fast(ws)
		if st.length() >= 4:
			if seen_stems.has(st): return true
			seen_stems[st] = true
	return false

static func _strip_punct_spaces(s: String, incl_excl_q: bool) -> String:
	var out: String = s
	if out.contains(","): out = out.replace(",", " ")
	if out.contains("."): out = out.replace(".", " ")
	if out.contains(";"): out = out.replace(";", " ")
	if out.contains(":"): out = out.replace(":", " ")
	if out.contains("—"): out = out.replace("—", " ")
	if incl_excl_q:
		if out.contains("!"): out = out.replace("!", " ")
		if out.contains("?"): out = out.replace("?", " ")
	elif out.contains("-"): out = out.replace("-", " ")
	return out

static func _has_double_through_fast(low: String) -> bool:
	if low.is_empty() or low.count("through") < 2: return false
	for seg: String in low.replace(";", ".").replace("—", ".").replace("!", ".").replace("?", ".").split(".", false):
		if (" " + seg.replace(",", " ") + " ").count(" through ") >= 2: return true
	return false

static func _has_doubled_prep_or_verb_fast(probe_low: String) -> bool:
	if probe_low.is_empty(): return false
	if probe_low.contains("for their own") or probe_low.contains("of ruined abode"): return true
	if probe_low.contains("hardly had ") and not probe_low.contains(" when "): return true
	if probe_low.count("along") < 2 and probe_low.count("responding") < 2 and probe_low.count("ứng biến") < 2: return false
	for seg: String in probe_low.replace(";", ".").replace("!", ".").replace("?", ".").split(".", false):
		var padded: String = " " + seg.replace(",", " ").replace("—", " ") + " "
		if padded.count(" along ") >= 2 or padded.count(" responding ") >= 2 or padded.count(" ứng biến ") >= 2: return true
	return false

static func _has_chained_dash_participles_fast(txt: String, low: String) -> bool:
	if txt.is_empty(): return false
	if txt.count(" — ") >= 2: return true
	if low.contains("; "):
		var sp: PackedStringArray = low.split("; ", false)
		for spi in range(1, sp.size()):
			var sw: PackedStringArray = sp[spi].strip_edges().split(" ", false)
			if not sw.is_empty():
				var s0: String = sw[0]
				if (s0.length() >= 4 and s0.ends_with("ing")) or _SEMI_JOIN.has(s0): return true
				if sw.size() >= 2 and s0.ends_with("ly") and sw[1].length() >= 4 and sw[1].ends_with("ing"): return true
	var dp: int = txt.find(" — ")
	if dp < 0 or not txt.contains(","): return false
	while dp >= 0:
		var tail: String = txt.substr(dp + 3).strip_edges().to_lower(); var ei: int = tail.find(".")
		if ei >= 0: tail = tail.substr(0, ei)
		var ci: int = tail.find(", ")
		if ci > 0:
			var lw: PackedStringArray = tail.substr(0, ci).strip_edges().split(" ", false); var rw: PackedStringArray = tail.substr(ci + 2).strip_edges().split(" ", false)
			if not lw.is_empty() and not rw.is_empty():
				var l0: String = lw[1] if (lw[0].ends_with("ly") and lw.size() >= 2) else lw[0]; var r0: String = rw[1] if (rw[0].ends_with("ly") and rw.size() >= 2) else rw[0]
				if l0.length() >= 4 and l0.ends_with("ing") and r0.length() >= 4 and r0.ends_with("ing"): return true
		dp = txt.find(" — ", dp + 3)
	return false

static func _has_stacked_conj_or_dangling_fast(txt_low: String, frame_str: String, core_tpl: String, grammar_tpl: String) -> bool:
	if grammar_tpl.contains("{frame}") and not frame_str.is_empty() and not core_tpl.is_empty():
		var f_low: String = frame_str.strip_edges().to_lower()
		var ec: String = "as" if f_low.ends_with(" as") else ("while" if f_low.ends_with(" while") else ("when" if f_low.ends_with(" when") else ""))
		if ec != "":
			var c_low: String = core_tpl.strip_edges().to_lower(); var cw: PackedStringArray = c_low.replace(",", " ").split(" ", false)
			if not cw.is_empty() and (_DANGLING_OPEN.has(cw[0]) or (cw[0].ends_with("ing") and c_low.substr(0, mini(72, c_low.length())).contains(","))): return true
			if ec == "while" and c_low.contains(" while "): return true
			if ec == "as" and c_low.count("as") >= 1 and _count_subordinating_as_toks(_punct_tokens(c_low)) >= 1: return true
	if txt_low.is_empty(): return false
	var mw: bool = txt_low.count("while") >= 2; var ma: bool = txt_low.count("as") >= 2
	if not mw and not ma: return false
	var toks: PackedStringArray = _punct_tokens(txt_low)
	if mw:
		var wc: int = 0
		for tok: String in toks:
			if tok == "while":
				wc += 1
				if wc >= 2: return true
	return ma and _count_subordinating_as_toks(toks) >= 2

static func _punct_tokens(low_text: String) -> PackedStringArray:
	return low_text.replace(",", " , ").replace(";", " ; ").replace(":", " : ").replace("—", " — ").replace(".", " . ").split(" ", false)

static func _count_subordinating_as_toks(toks: PackedStringArray) -> int:
	var n: int = toks.size(); var cnt: int = 0
	for i in n:
		if toks[i] != "as" or _AS_PREV_EXCL.has(toks[i - 1] if i > 0 else ""): continue
		var nw: String = toks[i + 1] if i + 1 < n else ""
		if nw == "the":
			if _AS_NEXT2_THE_EXCL.has(toks[i + 2] if i + 2 < n else ""): continue
		elif _AS_NEXT_EXCL.has(nw): continue
		cnt += 1
	return cnt

static func _has_word_echo_fast(low: String) -> bool:
	if low.is_empty(): return false
	var cleaned: String = _strip_punct_spaces(low, true)
	var sky_en: int = cleaned.count("skies") + cleaned.count(" sky ") + (1 if (cleaned.begins_with("sky ") or cleaned.ends_with(" sky")) else 0)
	if sky_en >= 2 or cleaned.count("bầu trời") + cleaned.count("vòm trời") >= 2 or cleaned.count("holy peak") >= 2 or cleaned.count("thánh phong") >= 2 or cleaned.count("thánh sơn") >= 2: return true
	var words: PackedStringArray = cleaned.split(" ", false); var n: int = words.size()
	if n >= 6:
		var seen_tri: Dictionary = {}
		for ti in range(0, n - 2):
			var tri: String = words[ti] + " " + words[ti + 1] + " " + words[ti + 2]
			if seen_tri.has(tri): return true
			seen_tri[tri] = true
		var last_b: int = -99
		for bi in n:
			if words[bi] == "beneath":
				if bi - last_b <= 10: return true
				last_b = bi
	var stems := PackedStringArray(); stems.resize(n); var uc: int = 0; var sc: int = 0
	for i in n:
		var ws: String = words[i]
		if ws.length() < 4 or _ECHO_STOP.has(ws): continue
		var si: String = _word_echo_stem_fast(ws)
		if si.is_empty(): continue
		stems[i] = si
		if si == "unfrg":
			uc += 1
			if uc >= 2: return true
		elif si == "scar":
			sc += 1
			if sc >= 2: return true
		for j in range(maxi(0, i - 6), i):
			if stems[j] == si: return true
	return false

static func _word_echo_stem_fast(w: String) -> String:
	var s: String = w
	if s.begins_with("unforgiv"): return "unfrg"
	if s == "scar" or s == "scars" or s == "scarred" or s == "scarring": return "scar"
	if s.begins_with("solitar") or s.begins_with("solitud"): return "solit"
	if s.begins_with("silent") or s.begins_with("silenc"): return "silen"
	if s.begins_with("quiet"): return "quiet"
	if s.begins_with("shadow"): return "shado"
	if s == "mist" or s == "mists" or s == "misty": return "mist"
	if s == "ridge" or s == "ridged" or s == "ridges": return "ridg"
	if s == "crag" or s == "crags" or s == "craggy": return "crag"
	var ln: int = s.length()
	if ln >= 7 and s.ends_with("ing"): s = s.substr(0, ln - 3)
	elif ln >= 6 and (s.ends_with("ed") or s.ends_with("es") or s.ends_with("er") or s.ends_with("ly")): s = s.substr(0, ln - 2)
	if s.length() >= 5 and s.ends_with("s") and not s.ends_with("ss"): s = s.substr(0, s.length() - 1)
	return s.substr(0, mini(5, s.length()))

static func _apply_name_masks_fast(text: String, vals: PackedStringArray, bank: Dictionary) -> String:
	var names := PackedStringArray(); var masks := PackedStringArray()
	var def_masks: PackedStringArray = bank["def_masks"] as PackedStringArray; var def_comp: String = bank["def_companion"] as String
	for idx in 7:
		var nm: String = vals[idx].strip_edges()
		if nm.length() < 2 or not text.contains(nm) or nm == def_masks[idx]: continue
		var mt: String = _MASK_TOKENS[idx]
		if mt == "<NAME>" and nm == def_comp: continue
		names.append(nm); masks.append(mt)
	var cnt: int = names.size()
	if cnt == 0: return text
	if cnt == 1: return text.replace(names[0], masks[0])
	for i in range(1, cnt):
		var kn: String = names[i]; var km: String = masks[i]; var kl: int = kn.length(); var j: int = i - 1
		while j >= 0 and (names[j].length() < kl or (names[j].length() == kl and names[j] > kn)):
			names[j + 1] = names[j]; masks[j + 1] = masks[j]; j -= 1
		names[j + 1] = kn; masks[j + 1] = km
	var out: String = text
	for i in cnt:
		if out.contains(names[i]): out = out.replace(names[i], masks[i])
	return out

static func _fallback_bilingual(loc_en, loc_vi, ev: Dictionary, db = null) -> Dictionary:
	var en_h: String = _PC.compose_event(loc_en, ev, db); var vi_h: String = _PC.compose_event(loc_vi, ev, db)
	return {"en": en_h, "vi": vi_h, "masked_en": _PC.mask_event_headline(en_h, loc_en, ev, db), "masked_vi": _PC.mask_event_headline(vi_h, loc_vi, ev, db)}
