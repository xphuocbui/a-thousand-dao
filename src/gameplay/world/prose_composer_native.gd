class_name ProseComposerNative
extends RefCounted
## Native C++17 (`WorldSimCore` Kernel 6 / OPT-16C) bridge for [ProseComposerBatch].
##
## Registers pre-indexed EN/VI prose banks once per cached `(en_bank, vi_bank, pair_bank)`
## identity via `WorldSimCore.prose_register_bilingual_banks` (LRU cap 4) and dispatches the
## 12-pass echo/grammar/mask inner loop via `WorldSimCore.prose_compose_bilingual_batch`.
##
## Architectural invariants:
## - Zero WorldDB mutation, zero `db._*` accesses, zero `src/ui/` imports.
## - Zero `session.rng` draws (ADR-0002).
## - Zero strong refs to `Localization`, `WorldDB`, or bank Dictionaries (registration stamps
##   live directly on `pair_bank`, which is evicted with `_pair_bank_cache`).
## - Returns `{}` on force-GDScript, missing extension/methods, cache failure, or native
##   `fallback == true` / `!ok` so callers fall back cleanly to bit-exact GDScript.

const _PC := preload("res://src/gameplay/world/prose_composer.gd")

const _MO_SETBACK_MAP := {
	"usurp_elder_seat": "repelled",
	"claim_sect_elder_seat": "elder_claim_repelled",
	"avenge_fallen_kin": "avenge_failed",
	"alchemy_grand_concoction": "cauldron_ruined",
	"pilgrimage_holy_peak": "pilgrimage_repelled",
	"seclusion_trial": "scarred",
	"take_protege": "sought_protege",
}
const _MO_KIND_MAP := {
	"take_protege": "took_protege",
	"usurp_elder_seat": "usurped_elder",
	"claim_sect_elder_seat": "claimed_elder_seat",
	"avenge_fallen_kin": "avenged_kin",
	"alchemy_grand_concoction": "grand_concoction",
	"pilgrimage_holy_peak": "holy_pilgrimage",
	"found_branch_clan": "founded_clan",
	"seclusion_trial": "seclusion_insight",
}
const _MO_OC_ALIAS := {
	"usurped": "usurped_elder",
	"enlightened": "seclusion_insight",
	"pilgrimage_insight": "ruin_pilgrimage",
	"alchemy_setback": "cauldron_ruined",
}
const _BOND_ALIAS := {
	"ket_nghia": "sworn",
	"su_do": "master_disciple",
	"friendship": "friend",
	"reconciliation": "reconcile",
}
const _GP_ALIAS := {
	"hegemon_changed": "hegemon_change",
	"entered_top6": "top6_enter",
	"exited_top6": "top6_exit",
}
const _TIE_ALIAS := {
	"sworn": "ket_nghia", "sworn_bond": "ket_nghia", "brother": "ket_nghia", "sibling": "ket_nghia",
	"master_disciple": "su_do", "mentor": "su_do", "disciple": "su_do", "teacher": "su_do",
	"spouse": "dao_lu", "dao_companion": "dao_lu", "marriage": "dao_lu", "dao_lu_bond": "dao_lu",
	"friendship": "friend", "ally": "friend",
}

static var _cache_epoch: int = 0
static var _last_core_id: int = 0
static var _last_core_has_prose: bool = false


static func _get_native_core() -> RefCounted:
	if WorldSimBackend.force_gdscript:
		return null
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null:
		return null
	var core_id: int = core.get_instance_id()
	if core_id != _last_core_id:
		_last_core_id = core_id
		_last_core_has_prose = (
			core.has_method(&"prose_compose_bilingual_batch")
			and core.has_method(&"prose_register_bilingual_banks")
		)
	return core if _last_core_has_prose else null


## Evicts one cached bilingual prose bank (or all entries when [param cache_key] is empty).
static func evict_cache(cache_key: String = "") -> void:
	if cache_key.is_empty():
		_cache_epoch += 1
	var core: RefCounted = _get_native_core()
	if core != null and core.has_method(&"evict_prose_cache"):
		core.call(&"evict_prose_cache", cache_key)


## Evicts [param cache_key] only when the native `WorldSimCore` handle was already touched.
static func evict_if_loaded(cache_key: String) -> void:
	if _last_core_id == 0 or WorldSimBackend.force_gdscript:
		return
	var core: RefCounted = WorldSimBackend.get_core()
	if core != null and core.get_instance_id() == _last_core_id and core.has_method(&"evict_prose_cache"):
		core.call(&"evict_prose_cache", cache_key)


static func _ensure_registered(
	core: RefCounted,
	cache_key: String,
	en_bank: Dictionary,
	vi_bank: Dictionary,
	pair_bank: Dictionary,
	core_id: int
) -> bool:
	if (
		int(pair_bank.get("_nat_core_id", 0)) == core_id
		and int(pair_bank.get("_nat_epoch", -1)) == _cache_epoch
		and str(pair_bank.get("_nat_key", "")) == cache_key
		and is_same(pair_bank.get("en_bank_ref"), en_bank)
		and is_same(pair_bank.get("vi_bank_ref"), vi_bank)
	):
		return true
	return _register_pair(core, cache_key, en_bank, vi_bank, pair_bank, core_id)


static func _register_pair(
	core: RefCounted,
	cache_key: String,
	en_bank: Dictionary,
	vi_bank: Dictionary,
	pair_bank: Dictionary,
	core_id: int
) -> bool:
	var ok: bool = bool(core.call(&"prose_register_bilingual_banks", cache_key, en_bank, vi_bank, pair_bank))
	if ok:
		pair_bank["_nat_core_id"] = core_id
		pair_bank["_nat_epoch"] = _cache_epoch
		pair_bank["_nat_key"] = cache_key
	else:
		pair_bank.erase("_nat_core_id")
		pair_bank.erase("_nat_epoch")
		pair_bank.erase("_nat_key")
	return ok


## Attempts single-item native composition via `WorldSimCore.prose_compose_bilingual_batch`.
## Returns `{"en", "vi", "masked_en", "masked_vi"}` on success, or `{}` to fall back to GDScript.
static func try_compose_bilingual(
	en_bank: Dictionary,
	vi_bank: Dictionary,
	pair_bank: Dictionary,
	cid: String,
	eff_eid: String,
	ctx: Dictionary,
	slots: Dictionary
) -> Dictionary:
	var core: RefCounted = _get_native_core()
	if core == null:
		return {}
	var core_id: int = core.get_instance_id()
	var cache_key: String = "%d:%d" % [int(en_bank["loc_id"]), int(vi_bank["loc_id"])]
	if not _ensure_registered(core, cache_key, en_bank, vi_bank, pair_bank, core_id):
		return {}
	var params: Dictionary = build_item_params(en_bank, vi_bank, cid, eff_eid, ctx, slots)
	if params.is_empty():
		return {}
	params["cache_key"] = cache_key
	var res_v: Variant = core.call(&"prose_compose_bilingual_batch", params)
	if res_v is Dictionary and (res_v as Dictionary).is_empty():
		# Cache miss (external `evict_prose_cache` or LRU eviction); re-register once and retry.
		if not _register_pair(core, cache_key, en_bank, vi_bank, pair_bank, core_id):
			return {}
		res_v = core.call(&"prose_compose_bilingual_batch", params)
	if not (res_v is Dictionary):
		return {}
	var res: Dictionary = res_v as Dictionary
	if res.is_empty() or bool(res.get("fallback", false)) or not bool(res.get("ok", false)):
		return {}
	return {
		"en": res["en"],
		"vi": res["vi"],
		"masked_en": res["masked_en"],
		"masked_vi": res["masked_vi"],
	}


## Packs one event's pre-resolved bilingual context into the exact `WorldSimCore` item schema.
## Returns `{}` if either locale's core pool is empty or missing.
static func build_item_params(
	en_bank: Dictionary,
	vi_bank: Dictionary,
	cid: String,
	eff_eid: String,
	ctx: Dictionary,
	slots: Dictionary
) -> Dictionary:
	var en_tok: Dictionary = ctx["en_tokens"] as Dictionary
	var vi_tok: Dictionary = ctx["vi_tokens"] as Dictionary
	var flags: int = _build_flags(cid, ctx, en_tok, vi_tok)
	var ruin_already: bool = (flags & 8388608) != 0
	var en_ref: Array = resolve_core_ref(en_bank, cid, en_tok, ruin_already)
	var vi_ref: Array = resolve_core_ref(vi_bank, cid, vi_tok, ruin_already)
	if en_ref.is_empty() or vi_ref.is_empty():
		return {}
	var en_ce: Dictionary = en_ref[2] as Dictionary
	var vi_ce: Dictionary = vi_ref[2] as Dictionary
	var en_w := PackedStringArray([
		en_tok["target"] as String, en_tok["item"] as String, en_tok["lineage"] as String,
		en_tok["sect"] as String, en_tok["other_sect"] as String, en_tok["place"] as String,
		en_tok["title"] as String, en_tok["era"] as String, en_tok["new_trait"] as String,
	])
	var vi_w := PackedStringArray([
		vi_tok["target"] as String, vi_tok["item"] as String, vi_tok["lineage"] as String,
		vi_tok["sect"] as String, vi_tok["other_sect"] as String, vi_tok["place"] as String,
		vi_tok["title"] as String, vi_tok["era"] as String, vi_tok["new_trait"] as String,
	])
	var need_unk_t: bool = (
		(en_w[0].is_empty() or vi_w[0].is_empty())
		and (
			ruin_already
			or (en_ce["solo"] as PackedInt32Array).size() < (en_ce["pool"] as PackedStringArray).size()
			or (vi_ce["solo"] as PackedInt32Array).size() < (vi_ce["pool"] as PackedStringArray).size()
		)
	)
	var en_unk_t: String = _PC._unknown_target_fallback(en_bank["defaults"] as Dictionary, cid, en_tok, slots) if need_unk_t else ""
	var vi_unk_t: String = _PC._unknown_target_fallback(vi_bank["defaults"] as Dictionary, cid, vi_tok, slots) if need_unk_t else ""
	var en_cb: String = en_ref[0] as String
	var en_ck: String = en_ref[1] as String
	var vi_cb: String = vi_ref[0] as String
	var vi_ck: String = vi_ref[1] as String
	var params := {
		"cid": cid,
		"eff_eid": eff_eid,
		"en_core_bank": en_cb,
		"en_core_key": en_ck,
		"flags": flags,
		"cat": ctx["cat"] as String,
		"mood_cat": ctx["mood_cat"] as String,
		"coda_cat": ctx["coda_cat"] as String,
		"req_coda_mode": ctx["req_coda_mode"] as String,
		"succ_kind": ctx["succ_kind"] as String,
		"motive_id": en_tok["motive_id"] as String,
		"trait_id": en_tok["trait_id"] as String,
		"realm_id": en_tok["realm_id"] as String,
		"mem_kind": en_tok["mem_kind"] as String,
		"ck_mode": int(ctx["base_cause_key_static"]),
		"fixed_cause_key": ctx["fixed_cause_key"] as String,
		"en_w": en_w,
		"vi_w": vi_w,
		"en_e_static": PackedStringArray([
			en_tok["actor"] as String, en_tok["realm_label"] as String,
			en_tok["old_trait"] as String, en_tok["element_label"] as String,
			en_tok["family_label"] as String,
		]),
		"vi_e_static": PackedStringArray([
			vi_tok["actor"] as String, vi_tok["realm_label"] as String,
			vi_tok["old_trait"] as String, vi_tok["element_label"] as String,
			vi_tok["family_label"] as String,
		]),
		"en_mask": ctx["en_mask"] as PackedStringArray,
		"vi_mask": ctx["vi_mask"] as PackedStringArray,
		"en_unk_t": en_unk_t,
		"vi_unk_t": vi_unk_t,
	}
	if vi_cb != en_cb:
		params["vi_core_bank"] = vi_cb
	if vi_ck != en_ck:
		params["vi_core_key"] = vi_ck
	return params


static func _build_flags(cid: String, ctx: Dictionary, en_tok: Dictionary, vi_tok: Dictionary) -> int:
	var fl: int = 0
	if ctx["is_sky_or_peak"] as bool: fl |= 1
	if ctx["is_violent"] as bool: fl |= 2
	if ctx["is_alchemy"] as bool: fl |= 4
	if ctx["is_impersonal"] as bool: fl |= 8
	if _PC._MACRO_COMP_IDS.has(cid): fl |= 16
	if _PC._PERSONAL_BOND_OR_DUEL_COMP_IDS.has(cid): fl |= 32
	if ctx["is_private"] as bool: fl |= 64
	if ctx["is_ruin_solo_delve"] as bool: fl |= 128
	if _PC._CAUSE_ELIGIBLE_COMP_IDS.has(cid): fl |= 256
	var succ_kind: String = ctx["succ_kind"] as String
	if cid == "sect_succession" and (succ_kind == "violent" or succ_kind == "coup"): fl |= 512
	if ctx["is_combat_duel"] as bool: fl |= 1024
	if ctx["is_drawn_war"] as bool: fl |= 2048
	if ctx["is_mourning"] as bool: fl |= 4096
	if ctx["is_ruin_sect_fall"] as bool: fl |= 8192
	if ctx["is_non_fatal_betrayal"] as bool: fl |= 16384
	if ctx["is_non_lethal_non_death"] as bool: fl |= 32768
	if ctx["strict_decline"] as bool: fl |= 65536
	if _PC._is_wedding_event(cid, en_tok): fl |= 131072
	var mem_kind: String = en_tok["mem_kind"] as String
	if (
		mem_kind == "bereavement"
		and cid != "memory_entry"
		and (
			_PC._NON_BEREAVEMENT_KINDS.has(en_tok["outcome"] as String)
			or _PC._NON_BEREAVEMENT_KINDS.has(en_tok["kind"] as String)
		)
	):
		fl |= 262144
	var trait_id: String = en_tok["trait_id"] as String
	if trait_id == "reclusive" and _PC._COMBAT_DUEL_COMP_IDS.has(cid): fl |= 524288
	if _PC._INTROVERTED_TRAITS.has(trait_id): fl |= 1048576
	var mm: int = int(ctx["martial_mask"])
	if (mm & 1) != 0: fl |= 2097152
	if (mm & 2) != 0: fl |= 4194304
	if (
		(cid == "ruin_formed" or cid == "ruin_deepened")
		and (
			bool(ctx.get("already_ruined", false))
			or _PC._is_already_ruined_place(en_tok["place"] as String)
			or _PC._is_already_ruined_place(vi_tok["place"] as String)
		)
	):
		fl |= 8388608
	return fl


static func _bank_or_def_key(b: Dictionary, k: String) -> String:
	return k if (not k.is_empty() and b.has(k)) else "default"


## Mirrors `ProseComposerBatch._resolve_core_entry`, returning `[bank_name, core_key, entry]`,
## or `[]` when the resolved pool is empty.
static func resolve_core_ref(bank: Dictionary, cid: String, tok: Dictionary, ruin_already: bool = false) -> Array:
	var cb: Dictionary = bank["core_banks"] as Dictionary
	var bname: String = "cores_arc_fallback"
	var key: String = "default"
	var k: String = tok["kind"] as String
	var oc: String = tok["outcome"] as String
	match cid:
		"arc_stage", "arc_climax":
			bname = "cores_arc_stage"
			var b: Dictionary = cb[bname] as Dictionary
			var stg: int = 4 if cid == "arc_climax" else clampi(int(tok["stage"]), 1, 4)
			var fam: String = tok["family_id"] as String
			var ak: String = "%s.%d" % [fam, stg]
			key = ak if (not fam.is_empty() and b.has(ak)) else ("default.%d" % stg)
		"arc_fallback":
			bname = "cores_arc_fallback"
			var b: Dictionary = cb[bname] as Dictionary
			var rk: String = oc if not oc.is_empty() else (tok["reason"] as String if not (tok["reason"] as String).is_empty() else k)
			rk = "possessed" if rk == "actor_possessed" else ("courting" if rk == "player_courting" else rk)
			key = rk if (not rk.is_empty() and b.has(rk)) else ("closure" if b.has("closure") else "default")
		"milestone_intent":
			bname = "cores_milestone_intent"
			key = _bank_or_def_key(cb[bname] as Dictionary, k)
		"milestone_outcome", "milestone_complete":
			bname = "cores_milestone_outcome"
			var b: Dictionary = cb[bname] as Dictionary
			var oca: String = str(_MO_OC_ALIAS.get(oc, oc))
			if not oca.is_empty() and b.has(oca):
				key = oca
			elif oca == "setback" or oca == "fail" or oca == "failed" or oca == "loss":
				var sbk: String = str(_MO_SETBACK_MAP.get(k, ""))
				if not sbk.is_empty() and b.has(sbk): key = sbk
				elif b.has(k + ".setback"): key = k + ".setback"
				elif b.has("repelled"): key = "repelled"
				else: key = "default"
			elif k == "forge_signature_art_or_relic":
				var npk: String = tok["name_part_kind"] as String
				var rk2: String = "forged_art" if (npk == "art" or _PC._is_technique_name(tok["item"] as String)) else ("forged_relic" if npk == "relic" else "forged_art")
				key = _bank_or_def_key(b, rk2)
			else:
				key = _bank_or_def_key(b, str(_MO_KIND_MAP.get(k, k)))
		"memory_entry":
			bname = "cores_memory_entry"
			var b: Dictionary = cb[bname] as Dictionary
			var mk: String = tok["mem_kind"] as String
			if mk.is_empty(): mk = oc if not oc.is_empty() else k
			if mk == "duel_defeat" and not b.has("duel_defeat"): mk = "duel_loss"
			elif mk == "dao_lu_bond" and not b.has("dao_lu_bond"): mk = "bond_formed"
			elif mk == "spouse_died" and b.has("widowed"): mk = "widowed"
			key = _bank_or_def_key(b, mk)
		"trait_shift", "trait_drift":
			bname = "cores_trait_shift"
			var b: Dictionary = cb[bname] as Dictionary
			key = "with_old" if (not (tok["old_trait"] as String).is_empty() and b.has("with_old")) else "default"
		"lineage_founded":
			bname = "cores_lineage_founded"
			key = _bank_or_def_key(cb[bname] as Dictionary, k)
		"coloc_duel", "duel_win", "duel_spar", "duel_lethal":
			bname = "cores_coloc_duel"
			var b: Dictionary = cb[bname] as Dictionary
			var od: String = oc if not oc.is_empty() else ("lethal" if cid == "duel_lethal" else ("spar" if cid == "duel_spar" else ("victory" if cid == "duel_win" else "")))
			if (od == "lethal" or bool(tok["lethal"])) and b.has("lethal"): key = "lethal"
			elif (od == "upset" or bool(tok["upset"])) and b.has("upset"): key = "upset"
			elif od == "spar" and b.has("spar"): key = "spar"
			elif od == "victory" and b.has("victory"): key = "victory"
			elif (od == "nonlethal" or od == "spar") and b.has("nonlethal"): key = "nonlethal"
			elif not od.is_empty() and b.has(od): key = od
			elif not k.is_empty() and b.has(k): key = k
			else: key = "victory" if b.has("victory") else "default"
		"coloc_bond", "bond_formed":
			bname = "cores_coloc_bond"
			var b: Dictionary = cb[bname] as Dictionary
			var bsrc: String = oc if not oc.is_empty() else (tok["tie_kind"] as String if not (tok["tie_kind"] as String).is_empty() else k)
			var bk: String = str(_BOND_ALIAS.get(bsrc, bsrc))
			if bool(tok["renewed_bond"]) and (bk.is_empty() or bk == "friend") and b.has("renewed_bond"): key = "renewed_bond"
			elif not bk.is_empty() and b.has(bk): key = bk
			else: key = "friend" if b.has("friend") else "default"
		"coloc_betrayal", "betrayal":
			bname = "cores_coloc_betrayal"
			var b: Dictionary = cb[bname] as Dictionary
			var xk: String = oc if not oc.is_empty() else k
			key = xk if (not xk.is_empty() and b.has(xk)) else ("betrayal" if b.has("betrayal") else "default")
		"dynamic_era_shift":
			bname = "cores_dynamic_era_shift"
			key = _bank_or_def_key(cb[bname] as Dictionary, (tok["era_id"] as String) if not (tok["era_id"] as String).is_empty() else k)
		"great_power_shift":
			bname = "cores_great_power_shift"
			key = _bank_or_def_key(cb[bname] as Dictionary, str(_GP_ALIAS.get(k, k)))
		"ruin_formed", "ruin_deepened":
			bname = "cores_ruin_formed"
			var brf: Dictionary = cb[bname] as Dictionary
			key = "already_ruined" if (ruin_already and brf.has("already_ruined")) else _bank_or_def_key(brf, "ruin_deepened" if cid == "ruin_deepened" else k)
		"sect_shattered":
			bname = "cores_sect_shattered"
			key = _bank_or_def_key(cb[bname] as Dictionary, k)
		"sect_schism":
			bname = "cores_sect_schism"
			var b: Dictionary = cb[bname] as Dictionary
			var sck: String = _PC._normalize_schism_kind(k, tok["cause_kind"] as String)
			var picked_empty: bool = true
			if not (tok["other_sect"] as String).is_empty():
				var sk_sp: String = (sck + "_splinter") if (not sck.is_empty() and b.has(sck + "_splinter")) else "default_splinter"
				var e_sp: Dictionary = b.get(sk_sp, {}) as Dictionary
				if not e_sp.is_empty() and not (e_sp["pool"] as PackedStringArray).is_empty():
					key = sk_sp
					picked_empty = false
			if picked_empty:
				key = _bank_or_def_key(b, sck)
		"sect_succession":
			bname = "cores_sect_succession"
			key = _bank_or_def_key(cb[bname] as Dictionary, _PC._normalize_succession_kind(k, oc, tok["actor"] as String))
		"war_declared":
			bname = "cores_war_declared"
			key = _bank_or_def_key(cb[bname] as Dictionary, k)
		"war_ended":
			bname = "cores_war_ended"
			key = _bank_or_def_key(cb[bname] as Dictionary, oc if not oc.is_empty() else k)
		"ht_ascended":
			bname = "cores_ht_ascended"
			key = "default"
		"ht_fallen":
			bname = "cores_ht_fallen"
			key = _bank_or_def_key(cb[bname] as Dictionary, k)
		"artifact_chronicle":
			bname = "cores_artifact_chronicle"
			key = _bank_or_def_key(cb[bname] as Dictionary, oc if not oc.is_empty() else k)
		"npc_event":
			bname = "cores_npc_event"
			key = _bank_or_def_key(cb[bname] as Dictionary, oc)
		"tie_end":
			bname = "cores_tie_end"
			var b: Dictionary = cb[bname] as Dictionary
			var tek: String = tok["tie_kind"] as String
			var rsn_l: String = (tok["reason"] as String).strip_edges().to_lower()
			var oc_l: String = oc.strip_edges().to_lower()
			if (rsn_l == "divorced" or oc_l == "divorced") and b.has("divorced"):
				key = "divorced"
			else:
				key = _bank_or_def_key(b, str(_TIE_ALIAS.get(tek, tek)))
		_:
			bname = "cores_arc_fallback"
			key = "default"
	var bank_d: Dictionary = cb[bname] as Dictionary
	var entry: Dictionary = bank_d.get(key, {}) as Dictionary
	if entry.is_empty() or (entry["pool"] as PackedStringArray).is_empty():
		return []
	if (cid == "milestone_outcome" or cid == "milestone_complete") and oc == "forged_relic" and _PC._is_technique_name(tok["item"] as String):
		if bank_d.has("forged_art"):
			var fa_e: Dictionary = bank_d["forged_art"] as Dictionary
			if not fa_e.is_empty() and not (fa_e["pool"] as PackedStringArray).is_empty():
				return [bname, "forged_art", fa_e]
	return [bname, key, entry]
