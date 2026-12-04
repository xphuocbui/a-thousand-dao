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
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

var db: WorldDB
var player: Character
# holder id -> [record, field]: the records are the World DB's own, so a cached slot stays live for this ledger's life
var _slots: Dictionary = {}
var _b: Dictionary = {}


func _init(world: WorldDB, who: Character = null) -> void:
	db = world
	player = who
	if not db.has_record(TABLE, BOOKS):
		db.put(TABLE, {"id": BOOKS, "minted": {}, "burned": {}, "player_net": 0.0, "season_start_m": 0.0})


## The balance of [param holder] (0 for an unknown holder).
func balance(holder: String) -> float:
	if holder == PLAYER:
		return float(player.linh_thach) if player != null else 0.0
	if holder.begins_with("npc:") and db != null:
		return db.peek_purse(holder.substr(4))
	var at: Array = _slot(holder)
	if at.is_empty():
		return 0.0
	return float(at[0].get(at[1], 0.0))


## Moves up to [param amount] from [param from] to [param to] (never more than [param from] holds; whole stones when
## the player is a side). Pre-validates that [param to] is an existing holder before debiting [param from] so an
## invalid target never destroys stones or breaks Formula H conservation. Returns what moved.
func transfer(from: String, to: String, amount: float, cause: String = "") -> float:
	if from == to:
		return 0.0
	var to_is_player: bool = (to == PLAYER)
	var to_slot: Array
	if to_is_player:
		if player == null:
			return 0.0
	else:
		to_slot = _slot(to)
		if to_slot.is_empty():
			return 0.0
	var from_is_player: bool = (from == PLAYER)
	var from_slot: Array
	var have: float = 0.0
	if from_is_player:
		have = float(player.linh_thach) if player != null else 0.0
	else:
		from_slot = _slot(from)
		if not from_slot.is_empty():
			have = float((from_slot[0] as Dictionary).get(from_slot[1], 0.0))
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
		var to_rec: Dictionary = to_slot[0]
		var to_key: Variant = to_slot[1]
		to_rec[to_key] = float(to_rec.get(to_key, 0.0)) + n
	if to_is_player or from_is_player or cause != "":
		var b: Dictionary = _books()
		if to_is_player:
			b["player_net"] = float(b.player_net) + n
		elif from_is_player:
			b["player_net"] = float(b.player_net) - n
		if cause != "":
			var moved: Dictionary = b.get("moved", {})
			moved[cause] = float(moved.get(cause, 0.0)) + n
			b["moved"] = moved
	return n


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
		if target == from:
			continue
		var n: float = minf(maxf(0.0, float(e[1])), left)
		if n <= 0.0:
			continue
		var to: Array = _slot(target)
		if to.is_empty():
			continue
		if is_same(to[0], at[0]) and to[1] == at[1]:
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
		var fr: Array = _slot(str(e[0]))
		if fr.is_empty():
			continue
		var have: float = float(fr[0].get(fr[1], 0.0))
		var n: float = minf(maxf(0.0, float(e[1])), have)
		if n <= 0.0:
			continue
		fr[0][fr[1]] = have - n
		moved += n
	at[0][at[1]] = float(at[0].get(at[1], 0.0)) + moved
	_note(cause, moved)
	return moved


## Record-direct batch payout from [param from] to NPC records [param recs] with matching [param amounts].
## Identical conservation and books to [method pay_out] without per-NPC string formatting or slot lookups.
func pay_out_npcs(from: String, recs: Array, amounts: PackedFloat64Array, cause: String) -> float:
	var at: Array = _slot(from)
	if at.is_empty():
		return 0.0
	var sync_dirty: bool = db != null and db.has_dirty_purses()
	var left: float = float(at[0].get(at[1], 0.0))
	var moved: float = 0.0
	for i in recs.size():
		var n: float = minf(maxf(0.0, amounts[i]), left)
		if n <= 0.0:
			continue
		var rec: Dictionary = recs[i]
		if is_same(rec, at[0]) and at[1] == "linh_thach":
			continue
		var cur_lt: float
		if sync_dirty:
			var pid: String = str(rec.get("id", ""))
			cur_lt = db.sync_and_get_purse(pid) if pid != "" else float(rec.get("linh_thach", 0.0))
		else:
			cur_lt = float(rec.get("linh_thach", 0.0))
		rec["linh_thach"] = cur_lt + n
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
	var sync_dirty: bool = db != null and db.has_dirty_purses()
	var moved: float = 0.0
	for i in recs.size():
		var amt: float = amounts[i]
		if amt <= 0.0:
			continue
		var rec: Dictionary = recs[i]
		var have: float
		if sync_dirty:
			var pid: String = str(rec.get("id", ""))
			have = db.sync_and_get_purse(pid) if pid != "" else float(rec.get("linh_thach", 0.0))
		else:
			have = float(rec.get("linh_thach", 0.0))
		var n: float = minf(amt, have)
		if n <= 0.0:
			continue
		rec["linh_thach"] = have - n
		moved += n
	at[0][at[1]] = float(at[0].get(at[1], 0.0)) + moved
	_note(cause, moved)
	return moved


## Record-direct batch burn from NPC records [param recs]. Identical books to [method burn_many].
func burn_many_npcs(recs: Array, amounts: PackedFloat64Array, cause: String) -> float:
	var sync_dirty: bool = db != null and db.has_dirty_purses()
	var total: float = 0.0
	for i in recs.size():
		var amt: float = amounts[i]
		if amt <= 0.0:
			continue
		var rec: Dictionary = recs[i]
		var have: float
		if sync_dirty:
			var pid: String = str(rec.get("id", ""))
			have = db.sync_and_get_purse(pid) if pid != "" else float(rec.get("linh_thach", 0.0))
		else:
			have = float(rec.get("linh_thach", 0.0))
		var n: float = minf(amt, have)
		if n <= 0.0:
			continue
		rec["linh_thach"] = have - n
		total += n
	if total > 0.0:
		var b: Dictionary = _books()
		b.burned[cause] = float(b.burned.get(cause, 0.0)) + total
	return total


## Direct single-pass booking when caller already debited NPC purses for baskets and stones (identical conservation).
func book_npc_baskets_and_stones(pool: String, basket_moved: float, stones_burned: float) -> void:
	if basket_moved > 0.0:
		var at: Array = _slot(pool)
		if not at.is_empty():
			at[0][at[1]] = float(at[0].get(at[1], 0.0)) + basket_moved
			_note("basket", basket_moved)
	if stones_burned > 0.0:
		var b: Dictionary = _books()
		b.burned["stones"] = float(b.burned.get("stones", 0.0)) + stones_burned


## Direct single-pass booking when caller already moved money from [param from] to NPCs.
func slot_of(holder: String) -> Array:
	return _slot(holder)


## Records an internal transfer cause [param cause] of [param amount] linh thạch in the season's ledger books.
func book_moved(cause: String, amount: float) -> void:
	_note(cause, amount)


## Records [param amount] linh thạch burned under [param cause] in the season's ledger books.
func book_burned(cause: String, amount: float) -> void:
	if cause == "" or amount <= 0.0:
		return
	var b: Dictionary = _books()
	b.burned[cause] = float(b.burned.get(cause, 0.0)) + amount


func _note(cause: String, n: float) -> void:
	if cause == "" or n <= 0.0:
		return
	var b: Dictionary = _books()
	var moved: Dictionary = b.get("moved", {})
	moved[cause] = float(moved.get(cause, 0.0)) + n
	b["moved"] = moved


## Creates [param amount] at [param to] (the mine faucet, Travel & Map Formula L; the only source of new money).
func mint(to: String, amount: float, cause: String = "mine") -> float:
	var n: float = maxf(0.0, amount)
	var to_is_player: bool = (to == PLAYER)
	if to_is_player:
		n = floorf(n)
	if n <= 0.0:
		return 0.0
	if to_is_player:
		if player != null:
			player.linh_thach += int(n)
	else:
		var at: Array = _slot(to)
		if at.is_empty():
			push_error("MoneyLedger: unknown holder %s" % to)
			return 0.0
		var rec: Dictionary = at[0]
		var key: Variant = at[1]
		rec[key] = float(rec.get(key, 0.0)) + n
	var b: Dictionary = _books()
	b.minted[cause] = float(b.minted.get(cause, 0.0)) + n
	if to_is_player:   # minted straight into the player's purse: it never enters M
		b.player_net = float(b.player_net) + n
	return n


## Destroys up to [param amount] of [param from]'s balance (a sink: works, stones, fees, fuel). Returns what burned.
func burn(from: String, amount: float, cause: String) -> float:
	var from_is_player: bool = (from == PLAYER)
	var from_slot: Array
	var have: float = 0.0
	if from_is_player:
		have = float(player.linh_thach) if player != null else 0.0
	else:
		from_slot = _slot(from)
		if not from_slot.is_empty():
			have = float((from_slot[0] as Dictionary).get(from_slot[1], 0.0))
	var n: float = minf(maxf(0.0, amount), maxf(0.0, have))
	if from_is_player:
		n = floorf(n)
	if n <= 0.0:
		return 0.0
	if from_is_player:
		if player != null:
			player.linh_thach -= int(n)
	else:
		(from_slot[0] as Dictionary)[from_slot[1]] = have - n
	var b: Dictionary = _books()
	b.burned[cause] = float(b.burned.get(cause, 0.0)) + n
	if from_is_player:
		b.player_net = float(b.player_net) - n
	return n


## Burns many holders at once ([param takes]: [[holder, amount], ...], NPCs and sects, not the player), each capped at
## its balance, booked once under [param cause]: the batched form of [method burn]. Returns the total burned.
func burn_many(takes: Array, cause: String) -> float:
	var total: float = 0.0
	for e in takes:
		assert(str(e[0]) != PLAYER, "burn_many: the player burns one by one (whole stones, player_net)")
		var fr: Array = _slot(str(e[0]))
		if fr.is_empty():
			continue
		var have: float = float(fr[0].get(fr[1], 0.0))
		var n: float = minf(maxf(0.0, float(e[1])), have)
		if n <= 0.0:
			continue
		fr[0][fr[1]] = have - n
		total += n
	if total > 0.0:
		var b: Dictionary = _books()
		b.burned[cause] = float(b.burned.get(cause, 0.0)) + total
	return total


## The player is paid up to [param amount] by [param from] (whole stones; Formula H's payers: a treasury, a commons
## pool, a lost stash). Off the continent (a world with no markets) the money is made, as built. Returns what was paid.
static func player_take(db: WorldDB, c: Character, from: String, amount: float, cause: String) -> int:
	if db.count(WorldEconomy.TABLE) == 0:
		var n: int = int(round(amount))
		c.linh_thach += n
		return n
	if from.ends_with(":"):   # no payer here (a place outside every market): nothing is paid
		return 0
	return int(MoneyLedger.new(db, c).transfer(from, PLAYER, amount, cause))


## The player pays [param amount] to [param to], or burns it when [param to] is "" (a sink: fees, works, fuel). The
## caller checks the purse first. Off the continent the money simply leaves. Returns what was paid.
static func player_pay(db: WorldDB, c: Character, to: String, amount: float, cause: String) -> int:
	if to.ends_with(":"):   # no payee here: the money is burned
		to = ""
	if db.count(WorldEconomy.TABLE) == 0 or to == "":
		var n: int = mini(int(amount), c.linh_thach)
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


## Sums living non-sentinel purses from a packed buffer via native [code]WorldSimCore.sum_living_purses[/code]
## when available, falling back to exact GDScript summation.
static func sum_living_purses_packed(purses: PackedFloat64Array, alive_mask: PackedByteArray = PackedByteArray()) -> float:
	if purses.is_empty():
		return 0.0
	if _WorldSimBackend.is_native_available():
		var s: float = _WorldSimBackend.sum_living_purses(purses, alive_mask)
		if not is_nan(s):
			return s
	var total: float = 0.0
	var n: int = purses.size()
	if not alive_mask.is_empty() and alive_mask.size() >= n:
		for i in n:
			if alive_mask[i] != 0:
				var pv: float = purses[i]
				if pv > -1e29:
					total += pv
	else:
		for i in n:
			var pv: float = purses[i]
			if pv > -1e29:
				total += pv
	return total


## M: the money in the world, every holder but the player (Formula H).
## When [param packed_purses] is supplied as a verified, up-to-date living non-player purse buffer (matching
## [param alive_mask] if provided), delegates NPC purse summation to C++ [method WorldSimBackend.sum_living_purses].
func money_in_world(packed_purses: PackedFloat64Array = PackedFloat64Array(), alive_mask: PackedByteArray = PackedByteArray()) -> float:
	var m: float = 0.0
	for s: Dictionary in db.all("sects"):
		var tr_v: Variant = s.get("treasury")
		if tr_v != null:
			m += float(tr_v)
	if not packed_purses.is_empty():
		m += sum_living_purses_packed(packed_purses, alive_mask)
	elif db.has_dirty_purses():
		var liv: Array = db.living_raw()
		var pslot: Dictionary = db.person_slots_view()
		var pbuf: PackedFloat64Array = db.purse_buf_view()
		var pdirty: PackedByteArray = db.purse_dirty_view()
		var pdirty_n: int = pdirty.size()
		var all_dirty_slots: bool = db.are_person_slots_ready() and pbuf.size() == pdirty_n and liv.size() > 0
		if all_dirty_slots and _WorldSimBackend.is_native_available():
			var sum_dirty_mask := PackedByteArray()
			sum_dirty_mask.resize(pdirty_n)
			sum_dirty_mask.fill(0)
			for p: Dictionary in liv:
				var al: Variant = p.get("alive")
				if al != null and not bool(al):
					continue
				if p.get("is_player"):
					continue
				var sl_v: Variant = pslot.get(p["id"])
				if sl_v != null:
					var sl: int = int(sl_v)
					if sl < pdirty_n and pdirty[sl] == 1:
						sum_dirty_mask[sl] = 1
						continue
				var lt_c: Variant = p.get("linh_thach")
				if lt_c != null:
					m += float(lt_c)
			m += sum_living_purses_packed(pbuf, sum_dirty_mask)
		else:
			for p: Dictionary in liv:
				var al: Variant = p.get("alive")
				if al != null and not bool(al):
					continue
				if p.get("is_player"):
					continue
				var sl_v: Variant = pslot.get(p["id"])
				if sl_v != null:
					var sl: int = int(sl_v)
					if sl < pdirty_n and pdirty[sl] == 1:
						m += pbuf[sl]
						continue
				var lt: Variant = p.get("linh_thach")
				if lt != null:
					m += float(lt)
	else:
		var liv: Array = db.living_raw()
		if db.player_id() == "":
			for p: Dictionary in liv:
				var lt: Variant = p.get("linh_thach")
				if lt != null:
					var al: Variant = p.get("alive")
					if al == true or al == null or bool(al):
						m += float(lt)
		else:
			for p: Dictionary in liv:
				var lt: Variant = p.get("linh_thach")
				if lt != null:
					if not p.get("is_player"):
						var al: Variant = p.get("alive")
						if al == true or al == null or bool(al):   # the player's own record is outside M
							m += float(lt)
	for r: Dictionary in db.all(TABLE):
		if r["id"] != BOOKS:
			var bal_v: Variant = r.get("balance")
			if bal_v != null:
				m += float(bal_v)
	return m


## Opens a season's books: notes M and clears the season's flows.
func open_season(packed_purses: PackedFloat64Array = PackedFloat64Array(), alive_mask: PackedByteArray = PackedByteArray()) -> void:
	var b: Dictionary = _books()
	b.minted = {}
	b.burned = {}
	b.moved = {}
	b.player_net = 0.0
	b.season_start_m = money_in_world(packed_purses, alive_mask)


## The season so far: {m_start, m_now, minted, burned, player_net, gap}; gap = ΔM − (minted − burned − player_net),
## 0 when every movement went through the ledger.
func season_check() -> Dictionary:
	var b: Dictionary = _books()
	var minted: float = 0.0
	for k in b.minted:
		minted += float(b.minted[k])
	var burned: float = 0.0
	for k in b.burned:
		burned += float(b.burned[k])
	var now: float = money_in_world()
	return {"m_start": float(b.season_start_m), "m_now": now, "minted": minted, "burned": burned,
		"player_net": float(b.player_net),
		"gap": (now - float(b.season_start_m)) - (minted - burned - float(b.player_net))}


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


# [record, field] for a holder's balance, created on first use for pools and stashes; [] for an unknown holder.
func _slot(holder: String) -> Array:
	if db.has_dirty_purses() and holder.begins_with("npc:"):
		db.sync_purse(holder.substr(4))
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
	var kind: String = holder.substr(0, i)
	var rid: String = holder.substr(i + 1)
	if rid == "":
		return []
	match kind:
		"sect":
			return [db.get_record("sects", rid), "treasury"] if db.has_record("sects", rid) else []
		"npc":
			return [db.get_record("people", rid), "linh_thach"] if db.has_record("people", rid) else []
		"pool", "stash":
			if not db.has_record(TABLE, holder):
				db.put(TABLE, {"id": holder, "balance": 0.0})
			return [db.get_record(TABLE, holder), "balance"]
	return []
