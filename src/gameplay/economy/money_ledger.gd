class_name MoneyLedger
extends RefCounted

## Money holders and the conservation of linh thạch (design/gdd/regional-economy-trade.md rule 5 and Formula H).
## Linh thạch is money: mines make it ([method mint]), sinks destroy it ([method burn]), and everything else moves it
## between named holders ([method transfer]). A holder id names where a balance is stored:
## - [code]sect:<sect id>[/code]: the sect record's [code]treasury[/code] (Sects F3);
## - [code]npc:<person id>[/code]: the person record's [code]linh_thach[/code] purse;
## - [code]pool:<market id>[/code], [code]stash:<market id>[/code]: a market's commons pool and its lost-stash pool
##   (Formulas H and K), records of the World DB's [code]money[/code] table;
## - [code]player[/code]: the player's purse (outside the world's money M).
## The [code]money[/code] table's record [code]m_books[/code] keeps the season's books: money minted by cause, burned by
## cause, and the player's net take ([code]player_net[/code]), so a season's change of M is checkable:
## ΔM = minted − burned − player_net (AC-RE-07). Balances are floats; the player's purse stays a whole number, so a
## transfer to or from the player moves whole stones only.
##
## Usage:
## [codeblock]
## var money := MoneyLedger.new(db, player)
## money.mint("sect:s1", 7938.0, "mine")
## money.transfer("pool:s1", "player", 120.0, "mission")
## money.burn("player", 15.0, "refine_fuel")
## [/codeblock]

const TABLE := "money"
const BOOKS := "m_books"
const PLAYER := "player"
## Hard per-op ceiling for `"divine"` sandbox spirit-stone mint/burn commands (`observer_mode.json`).
const MAX_DIVINE_STONES_PER_OP := 1000000.0
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
static var _purses_scratch := PackedFloat64Array()
static var _alive_scratch := PackedByteArray()

var db: WorldDB
var player: Character
var _slots: Dictionary = {}
var _b: Dictionary = {}
var _books_unopened: bool = false


func _init(world: WorldDB, who: Character = null) -> void:
	db = world
	player = who
	if db != null and not db.has_record(TABLE, BOOKS):
		db.put(TABLE, {"id": BOOKS, "minted": {}, "burned": {}, "player_net": 0.0, "season_start_m": 0.0})
		_books_unopened = true


## The balance of [param holder] (0 for an unknown holder).
func balance(holder: String) -> float:
	if holder == PLAYER:
		return float(player.linh_thach) if player != null else 0.0
	if holder.begins_with("npc:") and db != null:
		return db.peek_purse(holder.substr(4))
	var at: Array = _slot(holder)
	return 0.0 if at.is_empty() else float(at[0].get(at[1], 0.0))


## Moves up to [param amount] from [param from] to [param to] (never more than [param from] holds; whole stones when
## the player is a side). Pre-validates that [param to] is an existing holder before debiting [param from] so an
## invalid target never destroys stones or breaks Formula H conservation. Returns what moved.
func transfer(from: String, to: String, amount: float, cause: String = "") -> float:
	if from == to or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var to_is_player: bool = to == PLAYER
	var to_slot: Array = [] if to_is_player else _slot(to)
	if (to_is_player and player == null) or (not to_is_player and to_slot.is_empty()):
		return 0.0
	var from_is_player: bool = from == PLAYER
	var from_slot: Array = [] if from_is_player else _slot(from)
	var have: float = (
		(float(player.linh_thach) if player != null else 0.0)
		if from_is_player
		else (float((from_slot[0] as Dictionary).get(from_slot[1], 0.0)) if not from_slot.is_empty() else 0.0)
	)
	var n: float = minf(maxf(0.0, amount), maxf(0.0, have))
	if from_is_player or to_is_player:
		n = floorf(n)
	if n <= 0.0:
		return 0.0
	if from_is_player:
		if player != null:
			player.linh_thach -= int(n)
	else:
		(from_slot[0] as Dictionary)[from_slot[1]] = have - n
	if to_is_player:
		if player != null:
			player.linh_thach += int(n)
	else:
		(to_slot[0] as Dictionary)[to_slot[1]] = float((to_slot[0] as Dictionary).get(to_slot[1], 0.0)) + n
	if to_is_player or from_is_player or cause != "":
		var b: Dictionary = _books()
		if to_is_player:
			b["player_net"] = float(b.player_net) + n
		elif from_is_player:
			b["player_net"] = float(b.player_net) - n
		_note(cause, n)
	return n


## Moves up to [param amount] from [param from] to [param to] strictly above [param floor_bal]
## (living-world-tick.md Rule 22 / Formulas F2). Clamps transfer to [code]maxf(0.0, balance(from) - floor_bal)[/code]
## and delegates to [method transfer], preserving Formula H conservation ([code]|gap| == 0[/code]) by construction.
func transfer_above_floor(
	from: String, to: String, amount: float, floor_bal: float, cause: String = ""
) -> float:
	if from == to or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var eff_floor: float = maxf(0.0, floor_bal) if is_finite(floor_bal) else 0.0
	var avail: float = maxf(0.0, balance(from) - eff_floor)
	var req: float = minf(amount, avail)
	if from == PLAYER or to == PLAYER:
		req = floorf(req)
	if req <= 0.0:
		return 0.0
	return transfer(from, to, req, cause)


## Pays many holders from one in a batch ([param pays]: [[holder, amount], ...], in order, each limited by what
## [param from] has left; neither side may be the player). The same books as one transfer each; returns what moved.
func pay_out(from: String, pays: Array, cause: String) -> float:
	var at: Array = _slot(from)
	if at.is_empty():
		return 0.0
	var left: float = float(at[0].get(at[1], 0.0))
	var moved: float = 0.0
	for e in pays:
		var target: String = str(e[0])
		var raw_amt: float = float(e[1])
		if target == from or not is_finite(raw_amt) or raw_amt <= 0.0:
			continue
		var n: float = minf(raw_amt, left)
		if n <= 0.0:
			continue
		var to: Array = _slot(target)
		if to.is_empty() or (is_same(to[0], at[0]) and to[1] == at[1]):
			continue
		to[0][to[1]] = float(to[0].get(to[1], 0.0)) + n
		left -= n
		moved += n
	at[0][at[1]] = left
	_note(cause, moved)
	return moved


## Collects from many holders into one in a batch ([param takes]: [[holder, amount], ...], each limited by its own
## balance; neither side may be the player). Returns what moved.
func collect_in(takes: Array, to: String, cause: String) -> float:
	var at: Array = _slot(to)
	if at.is_empty():
		return 0.0
	var moved: float = 0.0
	for e in takes:
		var source: String = str(e[0])
		var raw_amt: float = float(e[1])
		if source == to or not is_finite(raw_amt) or raw_amt <= 0.0:
			continue
		var fr: Array = _slot(source)
		if fr.is_empty() or (is_same(fr[0], at[0]) and str(fr[1]) == str(at[1])):
			continue
		var have: float = float(fr[0].get(fr[1], 0.0))
		var n: float = minf(raw_amt, maxf(0.0, have))
		if n > 0.0:
			fr[0][fr[1]] = have - n
			moved += n
	at[0][at[1]] = float(at[0].get(at[1], 0.0)) + moved
	_note(cause, moved)
	return moved


func _npc_purse_cur(rec: Dictionary, sync_dirty: bool) -> float:
	if sync_dirty:
		var pid: String = str(rec.get("id", ""))
		if pid != "":
			return db.sync_and_get_purse(pid)
	return float(rec.get("linh_thach", 0.0))


func _debit_npc_batch(recs: Array, amounts: PackedFloat64Array, skip_slot: Array = []) -> float:
	var sync_dirty: bool = db != null and db.has_dirty_purses()
	var skip_rec: Variant = skip_slot[0] if (not skip_slot.is_empty() and str(skip_slot[1]) == "linh_thach") else null
	var count: int = mini(recs.size(), amounts.size())
	var total: float = 0.0
	for i in count:
		var amt: float = amounts[i]
		if not is_finite(amt) or amt <= 0.0:
			continue
		var rec: Dictionary = recs[i]
		if skip_rec != null and is_same(rec, skip_rec):
			continue
		var have: float = _npc_purse_cur(rec, sync_dirty)
		var n: float = minf(amt, maxf(0.0, have))
		if n > 0.0:
			var new_v: float = have - n
			rec["linh_thach"] = new_v
			if db != null and (have >= 200.0) != (new_v >= 200.0):
				var pid_v: Variant = rec.get("id", null)
				if pid_v is String and (pid_v as String) != "":
					db.mark_ag_purse_dirty(pid_v as String)
			total += n
	return total


## Record-direct batch payout from [param from] to NPC records [param recs] with matching [param amounts].
## Identical conservation and books to [method pay_out] without per-NPC string formatting or slot lookups.
func pay_out_npcs(from: String, recs: Array, amounts: PackedFloat64Array, cause: String) -> float:
	var at: Array = _slot(from)
	if at.is_empty():
		return 0.0
	var sync_dirty: bool = db != null and db.has_dirty_purses()
	var left: float = float(at[0].get(at[1], 0.0))
	var moved: float = 0.0
	var self_is_npc: bool = str(at[1]) == "linh_thach"
	var count: int = mini(recs.size(), amounts.size())
	for i in count:
		var raw_amt: float = amounts[i]
		if not is_finite(raw_amt) or raw_amt <= 0.0:
			continue
		var n: float = minf(raw_amt, left)
		if n <= 0.0:
			continue
		var rec: Dictionary = recs[i]
		if self_is_npc and is_same(rec, at[0]):
			continue
		var cur_v: float = _npc_purse_cur(rec, sync_dirty)
		var new_v: float = cur_v + n
		rec["linh_thach"] = new_v
		if db != null and (cur_v >= 200.0) != (new_v >= 200.0):
			var pid_v: Variant = rec.get("id", null)
			if pid_v is String and (pid_v as String) != "":
				db.mark_ag_purse_dirty(pid_v as String)
		left -= n
		moved += n
	at[0][at[1]] = left
	_note(cause, moved)
	return moved


## Record-direct batch collection from NPC records [param recs] into [param to].
## Identical conservation and books to [method collect_in].
func collect_in_npcs(recs: Array, amounts: PackedFloat64Array, to: String, cause: String) -> float:
	var at: Array = _slot(to)
	if at.is_empty():
		return 0.0
	var moved: float = _debit_npc_batch(recs, amounts, at)
	at[0][at[1]] = float(at[0].get(at[1], 0.0)) + moved
	_note(cause, moved)
	return moved


## Record-direct batch burn from NPC records [param recs]. Identical books to [method burn_many].
func burn_many_npcs(recs: Array, amounts: PackedFloat64Array, cause: String) -> float:
	var total: float = _debit_npc_batch(recs, amounts)
	book_burned(cause, total)
	return total


## Direct single-pass booking when caller already debited NPC purses for baskets and stones (identical conservation).
func book_npc_baskets_and_stones(pool: String, basket_moved: float, stones_burned: float) -> void:
	if is_finite(basket_moved) and basket_moved > 0.0:
		var at: Array = _slot(pool)
		if not at.is_empty():
			at[0][at[1]] = float(at[0].get(at[1], 0.0)) + basket_moved
			_note("basket", basket_moved)
	book_burned("stones", stones_burned)


## Direct single-pass booking when caller already moved money from [param from] to NPCs.
func slot_of(holder: String) -> Array:
	return _slot(holder)


## Records an internal transfer cause [param cause] of [param amount] linh thạch in the season's ledger books.
func book_moved(cause: String, amount: float) -> void:
	_note(cause, amount)


## Records [param amount] linh thạch burned under [param cause] in the season's ledger books.
func book_burned(cause: String, amount: float) -> void:
	if cause == "" or not is_finite(amount) or amount <= 0.0:
		return
	var b: Dictionary = _books()
	b.burned[cause] = float(b.burned.get(cause, 0.0)) + amount


func _note(cause: String, n: float) -> void:
	if cause == "" or not is_finite(n) or n <= 0.0:
		return
	var b: Dictionary = _books()
	var moved: Dictionary = b.get("moved", {})
	moved[cause] = float(moved.get(cause, 0.0)) + n
	b["moved"] = moved


## Creates [param amount] at [param to] (the mine faucet, Travel & Map Formula L; or `"divine"` sandbox mints
## bounded to `[0, MAX_DIVINE_STONES_PER_OP]`). Rejects non-finite, negative, or zero amounts cleanly.
func mint(to: String, amount: float, cause: String = "mine") -> float:
	if db == null or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var eff_amount: float = (
		minf(amount, MAX_DIVINE_STONES_PER_OP)
		if (cause == "divine" or cause == "god_spawn")
		else amount
	)
	var to_is_player: bool = to == PLAYER
	if to_is_player and player == null:
		return 0.0
	var n: float = floorf(maxf(0.0, eff_amount)) if to_is_player else maxf(0.0, eff_amount)
	if n <= 0.0:
		return 0.0
	if to_is_player:
		player.linh_thach += int(n)
	else:
		var at: Array = _slot(to)
		if at.is_empty():
			push_error("MoneyLedger: unknown holder %s" % to)
			return 0.0
		at[0][at[1]] = float(at[0].get(at[1], 0.0)) + n
	var b: Dictionary = _books()
	b.minted[cause] = float(b.minted.get(cause, 0.0)) + n
	if to_is_player:
		b.player_net = float(b.player_net) + n
	_books_unopened = false
	return n


## Destroys up to [param amount] of [param from]'s balance (a sink: works, stones, fees, fuel; or `"divine"` sandbox
## drains bounded to `[0, MAX_DIVINE_STONES_PER_OP]`). Supports fractional drains on non-player holders and rejects
## non-finite, negative, or zero amounts cleanly. Returns what burned.
func burn(from: String, amount: float, cause: String) -> float:
	if db == null or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var eff_amount: float = (
		minf(amount, MAX_DIVINE_STONES_PER_OP)
		if (cause == "divine" or cause == "god_spawn")
		else amount
	)
	var from_is_player: bool = from == PLAYER
	if from_is_player and player == null:
		return 0.0
	var from_slot: Array = [] if from_is_player else _slot(from)
	var have: float = (
		float(player.linh_thach)
		if from_is_player
		else (float((from_slot[0] as Dictionary).get(from_slot[1], 0.0)) if not from_slot.is_empty() else 0.0)
	)
	var n: float = minf(maxf(0.0, eff_amount), maxf(0.0, have))
	if from_is_player:
		n = floorf(n)
	if n <= 0.0:
		return 0.0
	if from_is_player:
		player.linh_thach -= int(n)
	else:
		(from_slot[0] as Dictionary)[from_slot[1]] = have - n
	var b: Dictionary = _books()
	b.burned[cause] = float(b.burned.get(cause, 0.0)) + n
	if from_is_player:
		b.player_net = float(b.player_net) - n
	_books_unopened = false
	return n


## Batch-burns [param amounts] from NPC accounts [param pids] under [param cause], producing
## bit-identical balances and `books.burned[cause]` accumulation as calling [method burn] per PID
## while avoiding repeated `"npc:" + pid` allocations and `_books()` lookups.
func burn_npc_batch(pids: PackedStringArray, amounts: PackedFloat64Array, cause: String) -> float:
	if db == null or pids.is_empty():
		return 0.0
	var count: int = mini(pids.size(), amounts.size())
	var people_tbl: Dictionary = db.table_view("people")
	var has_dp: bool = db.has_dirty_purses()
	var is_divine: bool = (cause == "divine" or cause == "god_spawn")
	var b: Dictionary = _books()
	var burned_map: Dictionary = b.burned
	var burned_acc: float = float(burned_map.get(cause, 0.0))
	var total_n: float = 0.0
	for i in count:
		var amount: float = amounts[i]
		if not is_finite(amount) or amount <= 0.0:
			continue
		var pid: String = pids[i]
		if pid == "":
			continue
		var pv: Variant = people_tbl.get(pid, null)
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = pv as Dictionary
		if has_dp:
			db.sync_and_get_purse(pid)
		var eff_amount: float = minf(amount, MAX_DIVINE_STONES_PER_OP) if is_divine else amount
		var have: float = float(p.get("linh_thach", 0.0))
		var n: float = minf(maxf(0.0, eff_amount), maxf(0.0, have))
		if n <= 0.0:
			continue
		var new_v: float = have - n
		p["linh_thach"] = new_v
		if (have >= 200.0) != (new_v >= 200.0):
			db.mark_ag_purse_dirty(pid)
		burned_acc += n
		total_n += n
	if total_n > 0.0:
		burned_map[cause] = burned_acc
		_books_unopened = false
	return total_n


## Burns many holders at once ([param takes]: [[holder, amount], ...], NPCs and sects, not the player), each capped at
## its balance, booked once under [param cause]: the batched form of [method burn]. Returns the total burned.
func burn_many(takes: Array, cause: String) -> float:
	var total: float = 0.0
	for e in takes:
		assert(str(e[0]) != PLAYER, "burn_many: the player burns one by one (whole stones, player_net)")
		var raw_amt: float = float(e[1])
		if not is_finite(raw_amt) or raw_amt <= 0.0:
			continue
		var fr: Array = _slot(str(e[0]))
		if fr.is_empty():
			continue
		var have: float = float(fr[0].get(fr[1], 0.0))
		var n: float = minf(raw_amt, maxf(0.0, have))
		if n > 0.0:
			fr[0][fr[1]] = have - n
			total += n
	book_burned(cause, total)
	return total


## The player is paid up to [param amount] by [param from] (whole stones; Formula H's payers: a treasury, a commons
## pool, a lost stash). Off the continent (a world with no markets) the money is made, as built. Returns what was paid.
static func player_take(db: WorldDB, c: Character, from: String, amount: float, cause: String) -> int:
	if amount <= 0.0 or not is_finite(amount):
		return 0
	if db.count(WorldEconomy.TABLE) == 0:
		var n: int = int(round(amount))
		c.linh_thach += n
		return n
	return 0 if from.ends_with(":") else int(MoneyLedger.new(db, c).transfer(from, PLAYER, amount, cause))


## The player pays [param amount] to [param to], or burns it when [param to] is "" (a sink: fees, works, fuel). The
## caller checks the purse first. Off the continent the money simply leaves. Returns what was paid.
static func player_pay(db: WorldDB, c: Character, to: String, amount: float, cause: String) -> int:
	if amount <= 0.0 or not is_finite(amount):
		return 0
	if to.ends_with(":"):
		to = ""
	if db.count(WorldEconomy.TABLE) == 0 or to == "":
		var purse: int = maxi(0, c.linh_thach)
		var n: int = mini(int(minf(amount, float(purse))), purse)
		if n <= 0:
			return 0
		if db.count(WorldEconomy.TABLE) == 0:
			c.linh_thach -= n
			return n
		return int(MoneyLedger.new(db, c).burn(PLAYER, n, cause))
	return int(MoneyLedger.new(db, c).transfer(PLAYER, to, amount, cause))


## The great sect whose market holds [param place_id]'s region ("" for none).
static func market_sect_of(db: WorldDB, place_id: String) -> String:
	var place: Dictionary = db.get_record("places", place_id)
	var mid: String = WorldEconomy.market_of_region(db, db.get_record("regions", str(place.get("region_id", ""))))
	return "" if mid == "" else str(db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))


## Returns the persisted commons-pool reserve floor (`m["pool_reserve_floor"]`) for [param sect_id]'s market
## (0.0 if absent or backward-compatible legacy save without persisted floor).
static func pool_reserve_floor_of(db: WorldDB, sect_id: String) -> float:
	if db == null or sect_id == "":
		return 0.0
	var m: Dictionary = db.peek_record(WorldEconomy.TABLE, WorldEconomy.market_id(sect_id))
	return 0.0 if m.is_empty() else maxf(0.0, float(m.get("pool_reserve_floor", 0.0)))


## Sums living non-sentinel purses from a packed buffer via native [code]WorldSimCore.sum_living_purses_packed[/code]
## when available (seeded with [param init_sum]), falling back to exact GDScript summation.
static func sum_living_purses_packed(
	purses: PackedFloat64Array, alive_mask: PackedByteArray = PackedByteArray(), init_sum: float = 0.0
) -> float:
	if purses.is_empty():
		return init_sum
	if _WorldSimBackend.is_native_available():
		var s: float = _WorldSimBackend.sum_living_purses_packed(purses, alive_mask, init_sum)
		if not is_nan(s):
			return s
	var total: float = init_sum
	var n: int = purses.size()
	var use_mask: bool = not alive_mask.is_empty() and alive_mask.size() >= n
	for i in n:
		if not use_mask or alive_mask[i] != 0:
			var pv: float = purses[i]
			if pv > -1e29:
				total += pv
	return total


## M: the money in the world, every holder but the player (Formula H).
## When [param packed_purses] is supplied as a verified, up-to-date living non-player purse buffer (matching
## [param alive_mask] if provided), delegates NPC purse summation to C++ [method WorldSimBackend.sum_living_purses_packed].
func money_in_world(
	packed_purses: PackedFloat64Array = PackedFloat64Array(), alive_mask: PackedByteArray = PackedByteArray()
) -> float:
	var m: float = 0.0
	for s: Dictionary in db.all("sects"):
		var tr_v: Variant = s.get("treasury")
		if tr_v != null:
			m += float(tr_v)
	if not packed_purses.is_empty():
		m = sum_living_purses_packed(packed_purses, alive_mask, m)
	elif db.has_dirty_purses():
		# Accumulate directly onto m in living_raw order so the IEEE-754 float64 addition tree
		# matches sum_living_purses_packed(p_buf, a_buf, m) and clean 78f199c11 bit-for-bit.
		var liv: Array = db.living_raw()
		var pslot: Dictionary = db.person_slots_view()
		var pbuf: PackedFloat64Array = db.purse_buf_view()
		var pdirty: PackedByteArray = db.purse_dirty_view()
		var pdirty_n: int = pdirty.size()
		for p: Dictionary in liv:
			var al: Variant = p.get("alive")
			if (al != null and not bool(al)) or p.get("is_player"):
				continue
			var sl_v: Variant = pslot.get(p["id"])
			if sl_v != null:
				var sl: int = int(sl_v)
				if sl < pdirty_n and pdirty[sl] == 1:
					m += pbuf[sl]
					continue
			var lt_c: Variant = p.get("linh_thach")
			if lt_c != null:
				m += float(lt_c)
	else:
		# Accumulate directly onto m (sect treasuries) in exact living_raw order in both native
		# and GDScript paths, and mask out the player before summation instead of subtracting pl_lt,
		# to keep exact 0-ULP float64 parity across native, GDScript, and has_dirty_purses() paths.
		var liv_raw: Array = db.living_raw()
		var pl_id: String = db.player_id()
		var check_player: bool = pl_id != ""
		var used_native_sum: bool = false
		if liv_raw.size() >= 64 and _WorldSimBackend.is_native_available():
			var p_buf: PackedFloat64Array = _purses_scratch
			var a_buf: PackedByteArray = _alive_scratch
			_purses_scratch = PackedFloat64Array()
			_alive_scratch = PackedByteArray()
			var nat_gp: Dictionary = _WorldSimBackend.gather_money_old_purses(liv_raw, p_buf, a_buf, true, false)
			if not nat_gp.is_empty():
				p_buf = nat_gp["old_purses"] as PackedFloat64Array
				a_buf = nat_gp["alive_mask"] as PackedByteArray
				if check_player:
					# gather_money_old_purses has no skip_player flag; clear the player mask bit so
					# pl_lt is never added to (and then subtracted from) the float64 accumulator.
					var pl_rec: Dictionary = db.peek_record("people", pl_id)
					if not pl_rec.is_empty() and bool(pl_rec.get("is_player", false)):
						for i in liv_raw.size():
							if is_same(liv_raw[i], pl_rec):
								if i < a_buf.size():
									a_buf[i] = 0
								break
				m = sum_living_purses_packed(p_buf, a_buf, m)
				used_native_sum = true
			_purses_scratch = p_buf
			_alive_scratch = a_buf
		if not used_native_sum:
			for p: Dictionary in liv_raw:
				var lt: Variant = p.get("linh_thach")
				if lt != null and (not check_player or not p.get("is_player")):
					var al: Variant = p.get("alive")
					if al == true or al == null or bool(al):
						m += float(lt)
	for r: Dictionary in db.all(TABLE):
		if r["id"] != BOOKS:
			var bal_v: Variant = r.get("balance")
			if bal_v != null:
				m += float(bal_v)
	return m


## Opens a season's books: notes M and clears the season's flows.
func open_season(
	packed_purses: PackedFloat64Array = PackedFloat64Array(), alive_mask: PackedByteArray = PackedByteArray()
) -> void:
	var b: Dictionary = _books()
	b.minted = {}
	b.burned = {}
	b.moved = {}
	b.player_net = 0.0
	b.season_start_m = money_in_world(packed_purses, alive_mask)
	_books_unopened = false


## Opens a between-tick delta intervention conservation window (`ADR-0017` §2.4, `AC-OG-10`).
## Guards marketless worlds (`db == null` or `db.count(WorldEconomy.TABLE) <= 0`), initializes
## `m_books` via [method open_season] if absent or unopened on pre-tick worlds without wiping
## pre-existing seasonal books, and snapshots `{market_enabled, m_start, minted_sum, burned_sum, player_net}`.
func begin_intervention_window() -> Dictionary:
	if db == null or db.count(WorldEconomy.TABLE) <= 0:
		return {"market_enabled": false}
	var had_books: bool = db.has_record(TABLE, BOOKS)
	if not had_books:
		db.put(TABLE, {"id": BOOKS, "minted": {}, "burned": {}, "player_net": 0.0, "season_start_m": 0.0})
		_b = {}
		_books_unopened = true
	else:
		_b = db.get_record(TABLE, BOOKS)
	var b: Dictionary = _books()
	var minted_d: Dictionary = b.get("minted", {}) if b.get("minted") is Dictionary else {}
	var burned_d: Dictionary = b.get("burned", {}) if b.get("burned") is Dictionary else {}
	var moved_d: Dictionary = b.get("moved", {}) if b.get("moved") is Dictionary else {}
	var is_unopened_pre_tick: bool = (
		_books_unopened
		or (
			is_zero_approx(float(b.get("season_start_m", 0.0)))
			and minted_d.is_empty()
			and burned_d.is_empty()
			and moved_d.is_empty()
			and is_zero_approx(float(b.get("player_net", 0.0)))
		)
	)
	if is_unopened_pre_tick:
		open_season()
		b = _books()
	return {
		"market_enabled": true,
		"m_start": money_in_world(),
		"minted_sum": _dict_sum(b.get("minted", {}) as Dictionary),
		"burned_sum": _dict_sum(b.get("burned", {}) as Dictionary),
		"player_net": float(b.get("player_net", 0.0)),
	}


## Evaluates delta conservation across a window opened by [method begin_intervention_window] (`AC-OG-10`):
## `gap_w = dm - (d_mint - d_burn - d_pnet)` with `ok := absf(gap_w) < 1e-5`.
func check_intervention_window(win: Dictionary) -> Dictionary:
	if not bool(win.get("market_enabled", false)) or db == null:
		return {"ok": true, "market_enabled": false, "gap_w": 0.0}
	if db.has_record(TABLE, BOOKS):
		_b = db.get_record(TABLE, BOOKS)
	var b: Dictionary = _books()
	var dm: float = money_in_world() - float(win.get("m_start", 0.0))
	var d_mint: float = _dict_sum(b.get("minted", {}) as Dictionary) - float(win.get("minted_sum", 0.0))
	var d_burn: float = _dict_sum(b.get("burned", {}) as Dictionary) - float(win.get("burned_sum", 0.0))
	var d_pnet: float = float(b.get("player_net", 0.0)) - float(win.get("player_net", 0.0))
	var gap_w: float = dm - (d_mint - d_burn - d_pnet)
	return {
		"ok": absf(gap_w) < 1e-5,
		"market_enabled": true,
		"gap_w": gap_w,
		"dm": dm,
		"d_mint": d_mint,
		"d_burn": d_burn,
		"d_pnet": d_pnet,
	}


static func _dict_sum(d: Dictionary) -> float:
	var t: float = 0.0
	for k in d:
		t += float(d[k])
	return t


## The season so far: {m_start, m_now, minted, burned, player_net, gap}; gap = ΔM − (minted − burned − player_net),
## 0 when every movement went through the ledger.
func season_check() -> Dictionary:
	var b: Dictionary = _books()
	var minted: float = _dict_sum(b.minted)
	var burned: float = _dict_sum(b.burned)
	var now: float = money_in_world()
	return {
		"m_start": float(b.season_start_m),
		"m_now": now,
		"minted": minted,
		"burned": burned,
		"player_net": float(b.player_net),
		"gap": (now - float(b.season_start_m)) - (minted - burned - float(b.player_net)),
	}


## O(1) expected money in world from current season books (`season_start_m + minted - burned - player_net`).
## Matches [method money_in_world] within float precision (`< 1e-5`) whenever books are open;
## falls back to [method money_in_world] before the first [method open_season].
func expected_money_in_world() -> float:
	var b: Dictionary = _books()
	var m0: float = float(b.get("season_start_m", 0.0))
	if m0 <= 0.0:
		return money_in_world()
	var minted: float = _dict_sum(b.get("minted", {}) as Dictionary) if b.get("minted") is Dictionary else 0.0
	var burned: float = _dict_sum(b.get("burned", {}) as Dictionary) if b.get("burned") is Dictionary else 0.0
	return m0 + minted - burned - float(b.get("player_net", 0.0))


## Formula H conservation reconciliation for the current season (`AC-RE-07`): alias for [method season_check],
## returning `{m_start, m_now, minted, burned, player_net, gap}` where `gap = ΔM − (minted − burned − player_net)`.
func reconcile() -> Dictionary:
	return season_check()


## The season's books (minted, burned and moved by cause, the player's net take).
func books() -> Dictionary:
	return _books().duplicate(true)


func _books() -> Dictionary:
	if _b.is_empty():
		_b = db.get_record(TABLE, BOOKS)
	return _b


func _slot(holder: String) -> Array:
	if holder.begins_with("npc:"):
		var npid: String = holder.substr(4)
		if db.has_dirty_purses():
			db.sync_purse(npid)
		db.mark_ag_purse_dirty(npid)
	var hit = _slots.get(holder)
	if hit != null:
		return hit
	var at: Array = _find_slot(holder)
	if not at.is_empty():
		_slots[holder] = at
	return at


func _find_slot(holder: String) -> Array:
	var i: int = holder.find(":")
	if i < 0:
		return []
	var rid: String = holder.substr(i + 1)
	if rid == "":
		return []
	match holder.substr(0, i):
		"sect":
			return [db.get_record("sects", rid), "treasury"] if db.has_record("sects", rid) else []
		"npc":
			return [db.get_record("people", rid), "linh_thach"] if db.has_record("people", rid) else []
		"pool", "stash":
			if not db.has_record(TABLE, holder):
				db.put(TABLE, {"id": holder, "balance": 0.0})
			return [db.get_record(TABLE, holder), "balance"]
	return []
