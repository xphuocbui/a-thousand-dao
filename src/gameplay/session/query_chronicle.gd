class_name QueryChronicle
extends RefCounted
## Pure read-only chronicle query service for unrestricted Character Biographies and unified
## World History Ledgers (`eras`, `wars`, `dynasties`, `artifacts`) (ADR-0006, ADR-0017 Decision 6).
##
## Always returns deep copies (never live `WorldDB` references). Holds ZERO `static var` mutable
## caches (ADR-0006, AC-GL-30): memoizes inside ephemeral non-serialized `GameSession._read_cache`
## bounded to [constant MAX_CACHE_ENTRIES] entries. Fully safe when `s.player == null`.

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")

## Maximum number of memoized chronicle query payloads retained per session.
const MAX_CACHE_ENTRIES := 64
## Default page size for paginated biography events and ledger tabs.
const DEFAULT_PAGE_SIZE := 20
## Hard upper bound on page size per query call.
const MAX_PAGE_SIZE := 200
## Supported ledger tab identifiers.
const LEDGER_TABS := ["eras", "wars", "dynasties", "artifacts"]
## Shipped `WorldTicker._tick_living_era_chronicle()` event types merged into `eras`.
const LIVING_ERA_EVENT_TYPES := [
	"era_dao_congress",
	"era_apex_cultivator",
	"era_spirit_vein_surge",
	"era_frontier_omen",
]

const _CHAPTER_LABELS := {
	"youth": {"vi": "Thiếu Niên", "en": "Youth"},
	"sect": {"vi": "Tông Môn", "en": "Sect"},
	"rise": {"vi": "Quật Khởi", "en": "Rise"},
	"bonds": {"vi": "Duyên Nợ", "en": "Bonds"},
	"fall": {"vi": "Ngã Xuống", "en": "Fall"},
}

const _HISTORY_KIND_LABELS := {
	"realm_opened": {"en": "Secret Realm Opened", "vi": "Khai Mở Bí Cảnh"},
	"realm_sealed": {"en": "Secret Realm Sealed", "vi": "Phong Ấn Bí Cảnh"},
	"treasure": {"en": "Ancient Treasure", "vi": "Cổ Bảo Xuất Thế"},
	"sect_founded": {"en": "Sect Founded", "vi": "Khai Tông Lập Phái"},
	"founding": {"en": "Founding Chronicle", "vi": "Khai Cơ Lập Nghiệp"},
	"sect_fall": {"en": "Sect Downfall", "vi": "Tông Môn Diệt Vong"},
	"war_start": {"en": "War Declared", "vi": "Chiến Hỏa Khai Mào"},
	"war_end": {"en": "War Concluded", "vi": "Chiến Sự Kết Thúc"},
	"sect_war": {"en": "Sect War", "vi": "Tông Môn Đại Chiến"},
	"siege": {"en": "Siege Chronicle", "vi": "Vây Thành Chiến Sự"},
	"battle": {"en": "Great Battle", "vi": "Đại Chiến Lịch Sử"},
	"raid": {"en": "Border Raid", "vi": "Biên Cương Tập Kích"},
	"truce": {"en": "Truce Sealed", "vi": "Đình Chiến Ký Ước"},
	"death": {"en": "Passing of a Cultivator", "vi": "Tu Sĩ Vẫn Lạc"},
	"tribulation_death": {"en": "Tribulation Fall", "vi": "Độ Kiếp Vẫn Lạc"},
	"execution": {"en": "Judgment & Execution", "vi": "Hành Quyết Định Tội"},
	"burial": {"en": "Ancient Burial", "vi": "Lập Mộ An Táng"},
	"birth": {"en": "Birth of a Prodigy", "vi": "Thiên Kiêu Giáng Thế"},
	"marriage": {"en": "Dao Union", "vi": "Đạo Lữ Kết Duyên"},
	"widowed": {"en": "Dao Mourning", "vi": "Đạo Lữ Vẫn Lạc"},
	"headship": {"en": "Sect Succession", "vi": "Chưởng Môn Kế Vị"},
	"appointment": {"en": "High Appointment", "vi": "Sắc Phong Trọng Nhiệm"},
	"seat_moved": {"en": "Sect Seat Relocated", "vi": "Thiên Di Sơn Môn"},
	"settlement": {"en": "Settlement Founded", "vi": "Lập Trấn Định Cư"},
	"city_founded": {"en": "City Founded", "vi": "Kiến Lập Thành Trì"},
	"hall_founded": {"en": "Hall Established", "vi": "Khai Lập Điện Đường"},
	"camp_founded": {"en": "Outpost Established", "vi": "Lập Trại Khai Hoang"},
	"fort_built": {"en": "Fortress Raised", "vi": "Trúc Lũy Dựng Thành"},
	"city_abandoned": {"en": "City Abandoned", "vi": "Thành Quách Bỏ Hoang"},
	"city_ruined": {"en": "City in Ruins", "vi": "Thành Quách Hoang Tàn"},
	"city_burned": {"en": "City Razed by Fire", "vi": "Thành Trì Bị Thiêu Rụi"},
	"disaster": {"en": "Continental Calamity", "vi": "Thiên Tai Địa Biến"},
	"flood": {"en": "Great Flood", "vi": "Đại Hồng Thủy"},
	"drought": {"en": "Great Drought", "vi": "Đại Hạn Kéo Dài"},
	"omen": {"en": "Celestial Omen", "vi": "Thiên Tượng Dị Biến"},
	"natural": {"en": "Wonder of Heaven & Earth", "vi": "Thiên Địa Kỳ Cảnh"},
	"discovery": {"en": "Rare Discovery", "vi": "Kỳ Ngộ Phát Hiện"},
	"trade": {"en": "Trade Chronicle", "vi": "Thương Đạo Hưng Thịnh"},
	"mine": {"en": "Spirit Vein Discovered", "vi": "Phát Hiện Linh Quáng"},
	"beast": {"en": "Spirit Beast Chronicle", "vi": "Yêu Thú Xuất Hiện"},
	"oath": {"en": "Sworn Oath", "vi": "Thệ Ước Kết Giao"},
	"pact": {"en": "Sect Pact", "vi": "Đồng Minh Ký Ước"},
	"compact": {"en": "Continental Compact", "vi": "Châu Lục Minh Ước"},
	"item_made": {"en": "Artifact Forged", "vi": "Luyện Chế Thần Binh"},
	"forge": {"en": "Masterwork Forged", "vi": "Chú Tạo Pháp Bảo"},
	"item_taken": {"en": "Relic Seized", "vi": "Đoạt Thủ Dị Bảo"},
	"item_passed": {"en": "Relic Passed Down", "vi": "Truyền Thừa Pháp Bảo"},
	"item_found": {"en": "Relic Unearthed", "vi": "Phát Hiện Cổ Bảo"},
	"item_lost": {"en": "Relic Lost", "vi": "Thần Binh Thất Lạc"},
	"festival": {"en": "Grand Festival", "vi": "Thịnh Hội Nhân Gian"},
	"rite": {"en": "Sacred Rite", "vi": "Lễ Điển Cổ Xưa"},
	"custom": {"en": "Regional Custom", "vi": "Phong Tục Bản Địa"},
	"array_laid": {"en": "Grand Array Laid", "vi": "Bố Trí Đại Trận"},
	"seal_laid": {"en": "Ancient Seal Laid", "vi": "Hạ Ấn Phong Tỏa"},
	"seal_renewed": {"en": "Seal Renewed", "vi": "Gia Cố Phong Ấn"},
	"abode_sealed": {"en": "Abode Sealed", "vi": "Phong Bế Động Phủ"},
	"departure": {"en": "Ascension & Departure", "vi": "Ly Thế Phi Thăng"},
	"ascension": {"en": "Heavenly Ascension", "vi": "Độ Kiếp Phi Thăng"},
	"breakthrough": {"en": "Realm Breakthrough", "vi": "Đột Phá Cảnh Giới"},
	"tribulation": {"en": "Heavenly Tribulation", "vi": "Lôi Kiếp Giáng Lâm"},
	"duel": {"en": "Cultivator Duel", "vi": "Tu Sĩ Tỷ Thí"},
	"doctrine": {"en": "Lineage Doctrine", "vi": "Định Lập Đạo Thống"},
	"edict": {"en": "Sect Edict", "vi": "Ban Bố Pháp Chỉ"},
	"judgement": {"en": "Compact Judgement", "vi": "Thiên Xu Phán Quyết"},
	"council": {"en": "Grand Council", "vi": "Hội Nghị Đại Tông"},
	"technique": {"en": "Dao Technique", "vi": "Tuyệt Học Xuất Thế"},
	"technique_made": {"en": "Art Composed", "vi": "Sáng Lập Công Pháp"},
	"hermit": {"en": "Hermit Chronicle", "vi": "Ẩn Sĩ Ký Sự"},
	"secret": {"en": "Secret Chronicle", "vi": "Bí Sử Ẩn Tàng"},
	"hidden": {"en": "Hidden Record", "vi": "Dật Sử Mật Lục"},
	"claim": {"en": "Territorial Claim", "vi": "Phân Định Cương Thổ"},
	"grant": {"en": "Land Grant", "vi": "Ban Cấp Linh Địa"},
	"tribute": {"en": "Tribute Record", "vi": "Triều Cống Ký Sự"},
	"envoy": {"en": "Envoy Mission", "vi": "Sứ Giả Vãng Lai"},
	"hostage": {"en": "Hostage Accord", "vi": "Chất Tử Hòa Ước"},
	"rescue": {"en": "Daring Rescue", "vi": "Ứng Cứu Hiểm Cảnh"},
	"exodus": {"en": "Great Migration", "vi": "Thiên Di Tị Nạn"},
	"expulsion": {"en": "Expulsion", "vi": "Trục Xuất Sơn Môn"},
	"craft": {"en": "Artisan Chronicle", "vi": "Bách Nghệ Ký Sự"},
	"intervention": {"en": "Arbitration", "vi": "Can Thiệp Điều Đình"},
	"ship_lost": {"en": "Maritime Loss", "vi": "Hải Thuyền Gặp Nạn"},
	"shipwreck": {"en": "Shipwreck", "vi": "Đắm Thuyền Ngoài Khơi"},
	"quarrel": {"en": "Sect Dispute", "vi": "Tranh Chấp Mâu Thuẫn"},
	"gift": {"en": "Diplomatic Gift", "vi": "Tặng Lễ Kết Giao"},
	"meeting": {"en": "Fateful Encounter", "vi": "Kỳ Ngộ Tương Phùng"},
	"licence": {"en": "Writ of Licence", "vi": "Cấp Phép Khai Chiến"},
	"petition": {"en": "Formal Petition", "vi": "Dâng Sớ Thỉnh Cầu"},
	"contract": {"en": "Binding Contract", "vi": "Khế Ước Ràng Buộc"},
	"loan": {"en": "Treasury Loan", "vi": "Vay Mượn Linh Thạch"},
	"fine": {"en": "Compact Penalty", "vi": "Xử Phạt Bồi Thường"},
	"sale": {"en": "Domain Sale", "vi": "Giao Dịch Chuyển Nhượng"},
	"road_moved": {"en": "Trade Route Shifted", "vi": "Đổi Ngả Quan Đạo"},
	"province": {"en": "Province Redrawn", "vi": "Hoạch Định Châu Quận"},
	"desertion": {"en": "Defection", "vi": "Đào Ngũ Ly Tông"},
	"captive": {"en": "Captive Taken", "vi": "Bắt Giữ Tù Binh"},
	"deviation": {"en": "Qi Deviation", "vi": "Tẩu Hỏa Nhập Ma"},
	"loss": {"en": "Historical Loss", "vi": "Tổn Thất Bi Thương"},
}

const _LIVING_ERA_TITLES := {
	"era_dao_congress": {"en": "Continental Dao Congress", "vi": "Đại Hội Luận Đạo"},
	"era_apex_cultivator": {"en": "Age of an Apex Cultivator", "vi": "Chí Tôn Xuất Thế"},
	"era_spirit_vein_surge": {"en": "Spirit Vein Surge", "vi": "Linh Mạch Dâng Trào"},
	"era_frontier_omen": {"en": "Frontier Omen", "vi": "Biên Cương Dị Tượng"},
}

const _DEATH_EVENT_TYPES := {
	"tick_death": true,
	"divine_death": true,
	"tribulation_death": true,
	"npc_agency_death": true,
	"death": true,
	"execution": true,
}

const _BREAKTHROUGH_EVENT_TYPES := {
	"tick_breakthrough": true,
	"realm_breakthrough": true,
	"breakthrough": true,
	"tribulation_breakthrough": true,
	"player_ascended": true,
}

## Tier-4 Continental Macro event types (Backlog #2).
const _MACRO_EVENT_TYPES := {
	"dynamic_era_shift": true,
	"great_power_shift": true,
	"ruin_formed": true,
	"ruin_deepened": true,
	"sect_shattered": true,
	"sect_schism": true,
	"war_declared": true,
	"war_ended": true,
	"sect_war": true,
	"sect_war_ended": true,
	"sect_war_won": true,
	"sect_war_failed": true,
	"sect_truce": true,
	"peace_treaty": true,
	"war_start": true,
	"war_end": true,
	"ht_ascended": true,
	"ht_fallen": true,
	"era_dao_congress": true,
	"era_apex_cultivator": true,
	"era_spirit_vein_surge": true,
	"era_frontier_omen": true,
	"grand_auction": true,
	"great_project": true,
	"great_project_completed": true,
	"great_project_finished": true,
	"sect_promoted": true,
	"sect_promotion": true,
	"scripted_world_event": true,
	"sect_fall": true,
	"sect_founded": true,
	"city_ruined": true,
	"city_burned": true,
	"disaster": true,
	"ascension": true,
	"player_ascended": true,
}

## Tier-3 Major Drama event types (Backlog #2).
const _DRAMA_EVENT_TYPES := {
	"arc_climax": true,
	"betrayal": true,
	"mentor_betrayal": true,
	"coloc_betrayal": true,
	"duel_lethal": true,
	"tick_duel_kill": true,
	"relic_forged": true,
	"relic_claimed": true,
	"artifact_forged": true,
	"artifact_claimed": true,
	"artifact_looted": true,
	"artifact_awakened": true,
	"artifact_shattered": true,
	"lineage_founded": true,
	"elder_coup": true,
	"sect_succession": true,
	"sect_leader_changed": true,
	"headship": true,
	"rebellion_crushed": true,
	"tribulation_death": true,
}

## Meaningful tie-end reasons retained in primary biography timelines (Backlog #3).
const _MEANINGFUL_TIE_END_REASONS := {
	"slain": true,
	"betrayed": true,
	"expelled": true,
	"oath_broken": true,
	"avenged": true,
	"partner_died": true,
	"target_died": true,
	"holder_died": true,
	"died": true,
	"natural_death": true,
}

## Passive/noisy tie-end reasons hidden from primary biography timelines (Backlog #3).
const _NOISY_TIE_END_REASONS := {
	"faded": true,
	"evicted": true,
	"cancelled": true,
	"replaced": true,
	"dissolved": true,
}

## Death-caused tie-end reasons demoted to Tier 1 and excluded from continental Top-50 headlines
## (still retained in individual character biographies) (Cycle 5 C5-C).
const _DEATH_TIE_END_REASONS := {
	"death": true,
	"partner_died": true,
	"target_died": true,
	"holder_died": true,
	"died": true,
	"natural_death": true,
}


static func _extract_any_realm_index(ev_data: Dictionary, p_slots: Dictionary) -> int:
	for raw_v in [
		ev_data.get("realm_index", null),
		ev_data.get("realm", null),
		ev_data.get("to_realm", null),
		p_slots.get("realm_index", null),
		p_slots.get("realm", null),
	]:
		if raw_v == null:
			continue
		if raw_v is int or raw_v is float:
			return int(raw_v)
		var s: String = str(raw_v).strip_edges()
		if s.is_empty():
			continue
		if s.is_valid_int():
			return s.to_int()
		var parsed: int = _parse_historical_realm_index(s, -1)
		if parsed >= 0:
			return parsed
	return -1


static func _is_peaceful_old_age_death(ev: Dictionary, ev_type: String, ev_data: Dictionary) -> bool:
	if ev_type in ["tribulation_death", "execution", "divine_death", "ht_fallen", "tick_duel_kill"]:
		return false
	if not (ev_type in ["tick_death", "death", "npc_agency_death"]):
		return false
	if (
		not str(ev_data.get("killer_id", "")).strip_edges().is_empty()
		or bool(ev_data.get("violent", false))
		or bool(ev_data.get("lethal", false))
	):
		return false
	var cause_s: String = str(ev_data.get("death_cause", ev_data.get("cause", ""))).strip_edges().to_lower()
	if cause_s != "":
		if (
			cause_s in ["duel", "combat", "slain", "murder", "assassination", "tribulation", "war", "execution", "qi_deviation", "backlash", "beast"]
			or cause_s.contains("tử trận")
			or cause_s.contains("kiếp")
			or cause_s.contains("sát")
		):
			return false
	return true


## Returns true if the event involves a Nascent Soul+ (`realm_index >= 3`) titan or a Great Sect Master
## (when [param titan_or_great_leader_only] is true), or additionally Special Cast / any Sect Leader
## (when [param titan_or_great_leader_only] is false). Pure read-only.
static func _event_involves_notable_figure(
	ev: Dictionary, ev_data: Dictionary, p_slots: Dictionary, db: WorldDB, titan_or_great_leader_only: bool
) -> bool:
	var r_hint: int = _extract_any_realm_index(ev_data, p_slots)
	if r_hint >= 3:
		return true
	if bool(ev_data.get("is_great_sect_leader", false)):
		return true
	if not titan_or_great_leader_only:
		if (
			bool(ev_data.get("is_cast", false))
			or not str(ev_data.get("cast_key", "")).strip_edges().is_empty()
			or bool(ev_data.get("is_sect_leader", false))
			or str(ev_data.get("sect_rank", "")).strip_edges().to_lower() in ["leader", "head", "sect_head"]
		):
			return true
	if db == null:
		return false
	var pids: Array[String] = []
	for raw_p in Array(ev.get("people", [])):
		var ps: String = str(raw_p).strip_edges()
		if ps != "" and not pids.has(ps):
			pids.append(ps)
	for pk in ["a", "b", "person_id", "actor_id", "target_id"]:
		var pv: String = str(ev_data.get(pk, p_slots.get(pk, ""))).strip_edges()
		if pv != "" and not pids.has(pv):
			pids.append(pv)
	for pid in pids:
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty():
			continue
		if int(prec.get("realm_index", 0)) >= 3:
			return true
		var sid: String = str(prec.get("sect_id", "")).strip_edges()
		var srank: String = str(prec.get("sect_rank", "")).strip_edges().to_lower()
		var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
		var is_leader: bool = (
			srank in ["leader", "head", "sect_head"]
			or (not srec.is_empty() and str(srec.get("leader_id", "")) == pid)
		)
		if is_leader:
			if not titan_or_great_leader_only:
				return true
			if not srec.is_empty() and str(srec.get("kind", "")).strip_edges().to_lower() == "great":
				return true
		if not titan_or_great_leader_only:
			if not str(prec.get("cast_key", "")).strip_edges().is_empty() or bool(prec.get("fixed", false)):
				return true
	return false


## Returns true when a peaceful old-age death is notable enough for Continental Top-50 headlines
## (Cycle 6 C6-C): excludes peaceful deaths below Core Formation (`realm_index < 2`) even when
## `cast_key` is set, UNLESS the deceased was a Sect Leader or Nascent Soul+ (`realm_index >= 3`).
## Personal biographies always retain the death regardless of this filter.
static func _peaceful_death_is_continental_notable(
	ev: Dictionary, ev_data: Dictionary, p_slots: Dictionary, db: WorldDB
) -> bool:
	var eff_realm: int = _extract_any_realm_index(ev_data, p_slots)
	var is_leader: bool = (
		bool(ev_data.get("is_great_sect_leader", false))
		or bool(ev_data.get("is_sect_leader", false))
		or str(ev_data.get("sect_rank", "")).strip_edges().to_lower() in ["leader", "head", "sect_head"]
	)
	var is_cast: bool = (
		bool(ev_data.get("is_cast", false))
		or not str(ev_data.get("cast_key", "")).strip_edges().is_empty()
	)
	if db != null:
		var pids: Array[String] = []
		for raw_p in Array(ev.get("people", [])):
			var ps: String = str(raw_p).strip_edges()
			if ps != "" and not pids.has(ps):
				pids.append(ps)
		for pk in ["a", "person_id", "actor_id"]:
			var pv: String = str(ev_data.get(pk, p_slots.get(pk, ""))).strip_edges()
			if pv != "" and not pids.has(pv):
				pids.append(pv)
		for pid in pids:
			var prec: Dictionary = db.peek_record("people", pid)
			if prec.is_empty():
				continue
			if eff_realm < 0:
				eff_realm = int(prec.get("realm_index", 0))
			else:
				eff_realm = maxi(eff_realm, int(prec.get("realm_index", 0)))
			var sid: String = str(prec.get("sect_id", "")).strip_edges()
			var srank: String = str(prec.get("sect_rank", "")).strip_edges().to_lower()
			var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
			if srank in ["leader", "head", "sect_head"] or (not srec.is_empty() and str(srec.get("leader_id", "")) == pid):
				is_leader = true
			if not str(prec.get("cast_key", "")).strip_edges().is_empty() or bool(prec.get("fixed", false)):
				is_cast = true
	if eff_realm >= 3 or is_leader:
		return true
	if eff_realm < 2:
		return false
	return is_cast or eff_realm >= 2


static func _is_raw_system_headline_text(text: String) -> bool:
	var s: String = text.strip_edges()
	if s.is_empty() or s.length() < 18:
		return true
	if s.contains("[MISSING:"):
		return true
	if (
		s.begins_with("The bond (")
		or s.begins_with("All ties between ")
		or s.begins_with("Mối nhân duyên (")
		or s.begins_with("Mọi nhân duyên giữa ")
	):
		return true
	# Reject raw unformatted event-choice stubs ("Title — Choice: thành công/thất bại/succeeded/failed").
	if s.contains(" — ") and (
		s.ends_with(": thành công")
		or s.ends_with(": thất bại")
		or s.ends_with(": thành công.")
		or s.ends_with(": thất bại.")
		or s.ends_with(": succeeded")
		or s.ends_with(": failed")
		or s.ends_with(": succeeded.")
		or s.ends_with(": failed.")
	):
		return true
	# Reject bare unformatted single-title strings with no sentence verb/punctuation structure ("Title Name").
	if not s.contains(" ") or (s.count(" ") <= 4 and not s.ends_with(".") and not s.ends_with("!") and not s.ends_with("?")):
		return true
	return false


static func _is_excluded_from_continental_headlines(ev: Dictionary, db: WorldDB = null) -> bool:
	if ev.is_empty():
		return true
	if _is_noisy_faded_tie_end(ev):
		return true
	var ev_type: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var prose: Dictionary = ev_data.get("prose", {}) as Dictionary if ev_data.get("prose") is Dictionary else {}
	var p_slots: Dictionary = prose.get("slots", {}) as Dictionary if prose.get("slots") is Dictionary else {}
	if ev_type == "story":
		return true
	if ev_type == "tie_end":
		var tp_te: Dictionary = ev_data.get("text_params", {}) as Dictionary if ev_data.get("text_params") is Dictionary else {}
		var rsn_te: String = str(ev_data.get("reason", tp_te.get("reason", ""))).strip_edges().to_lower()
		if _DEATH_TIE_END_REASONS.has(rsn_te):
			return true
		if not (rsn_te in ["betrayed", "oath_broken"]):
			return true
		return not _event_involves_notable_figure(ev, ev_data, p_slots, db, true)
	if _is_peaceful_old_age_death(ev, ev_type, ev_data):
		return not _peaceful_death_is_continental_notable(ev, ev_data, p_slots, db)
	return false


## Classifies any WorldDB event or chronicle row into its canonical importance tier (`Backlog #2`,
## Cycle 4 C4-C):
## - `4` = Continental Macro (`dynamic_era_shift`, `great_power_shift`, `ruin_formed`, `ruin_deepened`,
##         `sect_shattered`, `sect_schism`, `war_declared`, `war_ended`, `ht_ascended`, `ht_fallen`, etc.)
## - `3` = Major Drama (`arc_climax`, `betrayal`, `mentor_betrayal`, `duel_lethal`, `relic_forged`,
##         `relic_claimed`, `lineage_founded`, `elder_coup`, `divine_*`, lethal/upset duels, NA breakthrough/death)
## - `2` = Notable Cast (`breakthrough >= KD`, `milestone_climax`, `marriage`, `sworn_bond`, Special Cast /
##         Sect Leader / violent deaths, Great Sect Master / Nascent Soul+ `tie_end`, arc beats, etc.)
## - `1` = Routine (friendly chat, non-lethal spar, minor trade, routine `tie_end`, low-tier peaceful old-age deaths)
static func event_importance_tier(ev: Dictionary, db: WorldDB = null) -> int:
	if ev.is_empty():
		return 1
	var ev_type: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var prose: Dictionary = {}
	if ev_data.get("prose") is Dictionary:
		prose = ev_data["prose"] as Dictionary
	elif ev.get("prose") is Dictionary:
		prose = ev["prose"] as Dictionary
	var comp_id: String = str(prose.get("comp_id", "")).strip_edges().to_lower()
	var p_slots: Dictionary = prose.get("slots", {}) as Dictionary if prose.get("slots") is Dictionary else {}
	var outcome: String = str(p_slots.get("outcome", ev_data.get("outcome", ""))).strip_edges().to_lower()
	var kind_s: String = str(p_slots.get("kind", ev_data.get("kind", ev.get("kind", "")))).strip_edges().to_lower()

	# Tier 4: Continental Macro
	if _MACRO_EVENT_TYPES.has(ev_type) or _MACRO_EVENT_TYPES.has(comp_id):
		return 4
	if kind_s in ["boundary", "living_era", "scripted_era", "dynamic_era_shift", "great_power_shift", "ruin_formed", "ruin_deepened", "sect_shattered", "sect_schism", "war_declared", "war_ended", "sect_war_ended", "sect_war_won", "sect_war_failed", "sect_truce", "peace_treaty", "ht_ascended", "ht_fallen"]:
		return 4
	if ev_data.get("world_eras") is Dictionary and not (ev_data["world_eras"] as Dictionary).is_empty():
		return 4
	var realm_i: int = _extract_event_realm(ev_type, ev_data)
	if realm_i >= 4:
		return 4
	var death_realm: int = _extract_any_realm_index(ev_data, p_slots) if _DEATH_EVENT_TYPES.has(ev_type) else -1
	if _DEATH_EVENT_TYPES.has(ev_type) and death_realm < 0 and db != null:
		var dp_id: String = str(ev_data.get("a", ev_data.get("person_id", ""))).strip_edges()
		if dp_id == "":
			var dppl: Array = Array(ev.get("people", []))
			if not dppl.is_empty():
				dp_id = str(dppl[0]).strip_edges()
		if dp_id != "":
			var dprec: Dictionary = db.peek_record("people", dp_id)
			if not dprec.is_empty():
				death_realm = int(dprec.get("realm_index", 0))
	if _DEATH_EVENT_TYPES.has(ev_type) and death_realm >= 4:
		return 4

	# Tier 3: Major Drama
	if ev_type.begins_with("divine_") or bool(ev_data.get("divine", false)):
		return 3
	if _DRAMA_EVENT_TYPES.has(ev_type) or _DRAMA_EVENT_TYPES.has(comp_id):
		return 3
	if comp_id in ["coloc_duel", "duel_win", "duel_lethal"] or ev_type == "tick_duel":
		if outcome == "lethal" or bool(p_slots.get("lethal", ev_data.get("lethal", false))):
			return 3
		if outcome == "upset" or bool(p_slots.get("upset", ev_data.get("upset", false))):
			return 3
	if comp_id == "coloc_betrayal" or comp_id == "betrayal" or kind_s == "coloc_rivalry_spark":
		return 3
	if comp_id == "arc_stage" or ev_type in ["arc_stage", "arc_stage_advance", "arc_resolved"]:
		var stg: int = int(p_slots.get("beat", p_slots.get("stage", ev_data.get("stage", 1))))
		if stg >= 3:
			return 3
	if comp_id in ["milestone_outcome", "milestone_complete"] or ev_type == "milestone_outcome":
		if outcome in ["forged_art", "forged_relic", "usurped_elder", "usurped", "founded_clan", "avenged_kin", "claimed_elder_seat", "grand_concoction", "holy_pilgrimage"]:
			return 3
	if realm_i >= 3 or death_realm >= 3:
		return 3

	# Tier 2: Notable Cast
	if realm_i >= 2:
		return 2
	if ev_type in ["tick_death", "npc_agency_death", "death"]:
		if not _is_peaceful_old_age_death(ev, ev_type, ev_data):
			return 2
		if _peaceful_death_is_continental_notable(ev, ev_data, p_slots, db):
			return 2
		return 1
	if ev_type in [
		"milestone_climax", "milestone_outcome", "arc_stage", "arc_stage_advance", "arc_resolved",
		"arc_fallback_resolved", "marriage", "tick_npc_marriage", "dao_lu", "sworn_bond",
		"evergreen_sect_tournament", "tournament", "artifact_transferred", "artifact_found",
		"artifact_lost", "artifact_auctioned", "trait_shift", "trait_drift", "ruin_delve",
		"cast_life", "cast_courtship", "npc_event", "sect_treaty_signed",
	]:
		return 2
	if comp_id in ["arc_stage", "arc_fallback", "milestone_outcome", "milestone_complete", "trait_shift", "trait_drift", "npc_event"]:
		return 2
	if comp_id in ["coloc_bond", "bond_formed"] or ev_type == "tie_formed":
		var tk: String = str(p_slots.get("tie_kind", ev_data.get("tie_kind", outcome))).strip_edges().to_lower()
		if tk in ["dao_lu", "sworn", "ket_nghia", "master_disciple", "su_do", "marriage"]:
			return 2
	if ev_type == "tie_end":
		var tp: Dictionary = ev_data.get("text_params", {}) as Dictionary if ev_data.get("text_params") is Dictionary else {}
		var rsn: String = str(ev_data.get("reason", tp.get("reason", ""))).strip_edges().to_lower()
		if _DEATH_TIE_END_REASONS.has(rsn):
			return 1
		if rsn in ["betrayed", "oath_broken"] and _event_involves_notable_figure(ev, ev_data, p_slots, db, true):
			return 2
		return 1

	# Tier 1: Routine
	return 1


## Selects up to [param limit] chronicle events using importance-ranked diversity & year-spread budgets
## (`Backlog #2`, Cycle 3 C3-C):
## - Surfaces Continental Macro (Tier 4) first, ensuring `>= 8` macro events per 50 when available.
## - Spreads headlines chronologically across decades and caps calendar-year clumping at
##   `<= 2–3` headlines per year when multi-year events exist (no 29/50 clumping in Y1399–1400!).
## - Surfaces Major Drama (Tier 3) and Notable Cast (Tier 2) next with per-kind spreading so no single
##   event kind dominates the feed.
## - Strictly caps Routine (Tier 1) events at `<= max_routine_share` (default `0.30` = 30%).
static func rank_chronicle_events(
	events: Array, limit: int = 50, opts: Dictionary = {}
) -> Array:
	if events.is_empty() or limit <= 0:
		return []
	var max_routine_share: float = clampf(float(opts.get("max_routine_share", 0.30)), 0.0, 1.0)
	var min_macro_slots: int = maxi(0, int(opts.get("min_macro_slots", int(ceilf(float(limit) * 0.16)))))
	if limit >= 50 and min_macro_slots < 8:
		min_macro_slots = 8
	var max_routine_slots: int = int(floorf(float(limit) * max_routine_share))
	var order_mode: String = str(opts.get("order", opts.get("sort", "importance"))).strip_edges().to_lower()
	var db_opt: WorldDB = opts.get("db", null) as WorldDB if opts.get("db", null) is WorldDB else null
	var exclude_routine_noise: bool = bool(opts.get("exclude_routine_deaths_and_ties", true))
	if bool(opts.get("dedupe_paired_macro", true)):
		events = _dedupe_paired_macro_events(events, db_opt)

	# Bucket candidates by tier 4, 3, 2, 1 and sort newest-first deterministically within each tier.
	var buckets: Dictionary = {4: [], 3: [], 2: [], 1: []}
	var seen_ids: Dictionary = {}
	var distinct_years: Dictionary = {}
	for i in events.size():
		var raw_v: Variant = events[i]
		if not (raw_v is Dictionary):
			continue
		var ev: Dictionary = raw_v as Dictionary
		if exclude_routine_noise and _is_excluded_from_continental_headlines(ev, db_opt):
			continue
		var eid: String = str(ev.get("id", ev.get("event_id", ""))).strip_edges()
		if eid != "":
			if seen_ids.has(eid):
				continue
			seen_ids[eid] = true
		var tier: int = event_importance_tier(ev, db_opt)
		var yr_i: int = int(ev.get("year", ev.get("start_year", 0)))
		distinct_years[yr_i] = true
		(buckets[tier] as Array).append({
			"ev": ev,
			"tier": tier,
			"imp_score": _macro_importance_score(ev, db_opt),
			"year": yr_i,
			"season": int(ev.get("season", 0)),
			"id_num": _event_id_num(eid),
			"idx": i,
			"sig": _diversity_signature(ev),
		})

	# Peaceful-era Continental Milestone promotion: when war/macro T4 events are scarce, promote
	# top Apex Nascent Soul breakthroughs (`realm_index >= 3`) from T3 so `macro_count >= min_macro_slots`.
	var t4_pre: Array = buckets[4] as Array
	var t3_pre: Array = buckets[3] as Array
	if t4_pre.size() < min_macro_slots and not t3_pre.is_empty():
		var promo_cands: Array = []
		for p_i in t3_pre.size():
			var item_p: Dictionary = t3_pre[p_i] as Dictionary
			var ev_p: Dictionary = item_p["ev"] as Dictionary
			var et_p: String = str(ev_p.get("type", ev_p.get("kind", ""))).strip_edges().to_lower()
			var ed_p: Dictionary = ev_p.get("data", {}) as Dictionary if ev_p.get("data") is Dictionary else {}
			var r_p: int = _extract_event_realm(et_p, ed_p)
			if r_p >= 3 and _BREAKTHROUGH_EVENT_TYPES.has(et_p):
				promo_cands.append(p_i)
		promo_cands.sort_custom(func(ia: int, ib: int) -> bool:
			var a: Dictionary = t3_pre[ia] as Dictionary
			var b: Dictionary = t3_pre[ib] as Dictionary
			if int(a["imp_score"]) != int(b["imp_score"]):
				return int(a["imp_score"]) > int(b["imp_score"])
			return int(a["year"]) > int(b["year"])
		)
		var promoted_set: Dictionary = {}
		for pi in promo_cands:
			if t4_pre.size() >= min_macro_slots:
				break
			var mv: Dictionary = t3_pre[pi] as Dictionary
			mv["tier"] = 4
			t4_pre.append(mv)
			promoted_set[pi] = true
		if not promoted_set.is_empty():
			var rem_t3: Array = []
			for ri in t3_pre.size():
				if not promoted_set.has(ri):
					rem_t3.append(t3_pre[ri])
			buckets[3] = rem_t3

	for t in [4, 3, 2, 1]:
		(buckets[t] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if t >= 3:
				var sa_imp: int = int(a["imp_score"])
				var sb_imp: int = int(b["imp_score"])
				if sa_imp != sb_imp:
					return sa_imp > sb_imp
			var ya: int = int(a["year"])
			var yb: int = int(b["year"])
			if ya != yb:
				return ya > yb
			var sa: int = int(a["season"])
			var sb: int = int(b["season"])
			if sa != sb:
				return sa > sb
			var na: int = int(a["id_num"])
			var nb: int = int(b["id_num"])
			if na != nb:
				return na > nb
			return int(a["idx"]) > int(b["idx"])
		)

	var n_years: int = distinct_years.size()
	var eff_max_per_year: int = 0
	if opts.has("max_per_year"):
		eff_max_per_year = maxi(0, int(opts.get("max_per_year", 0)))
	elif n_years >= 25 and limit >= 30:
		eff_max_per_year = 2
	elif n_years >= 4:
		eff_max_per_year = 3

	var selected: Array = []
	var selected_keys: Dictionary = {}
	var year_counts: Dictionary = {}
	var sig_counts: Dictionary = {}

	# Helper to pick up to `quota` items from `bucket` with decade-spread + per-year cap + signature diversity.
	var pick_diverse := func(bucket: Array, quota: int, enforce_year_cap: bool) -> void:
		if quota <= 0 or bucket.is_empty():
			return
		var use_decade_rr: bool = n_years >= 4 and eff_max_per_year > 0
		if use_decade_rr:
			var dec_groups: Dictionary = {}
			var dec_order: Array[int] = []
			for item_v in bucket:
				var item: Dictionary = item_v as Dictionary
				var ikey: int = int(item["idx"])
				if selected_keys.has(ikey):
					continue
				var dec_k: int = int(floor(float(int(item["year"])) / 10.0)) * 10
				if not dec_groups.has(dec_k):
					dec_groups[dec_k] = []
					dec_order.append(dec_k)
				(dec_groups[dec_k] as Array).append(item)
			dec_order.sort()
			dec_order.reverse()
			var taken_d: int = 0
			var prog_d: bool = true
			while taken_d < quota and prog_d:
				prog_d = false
				for dec_k in dec_order:
					if taken_d >= quota:
						break
					var d_arr: Array = dec_groups[dec_k] as Array
					if d_arr.is_empty():
						continue
					var best_pos: int = -1
					var best_sig_cnt: int = 999999
					var best_yr_cnt: int = 999999
					for pos in d_arr.size():
						var cand: Dictionary = d_arr[pos] as Dictionary
						var ckey: int = int(cand["idx"])
						if selected_keys.has(ckey):
							continue
						var cyr: int = int(cand["year"])
						var ycnt: int = int(year_counts.get(cyr, 0))
						if enforce_year_cap and ycnt >= eff_max_per_year:
							continue
						var scnt: int = int(sig_counts.get(str(cand["sig"]), 0))
						if best_pos < 0 or scnt < best_sig_cnt or (scnt == best_sig_cnt and ycnt < best_yr_cnt):
							best_pos = pos
							best_sig_cnt = scnt
							best_yr_cnt = ycnt
							if scnt == 0 and ycnt == 0:
								break
					if best_pos < 0:
						continue
					var picked: Dictionary = d_arr[best_pos] as Dictionary
					d_arr.remove_at(best_pos)
					var pkey: int = int(picked["idx"])
					var pyr: int = int(picked["year"])
					var psig: String = str(picked["sig"])
					selected_keys[pkey] = true
					year_counts[pyr] = int(year_counts.get(pyr, 0)) + 1
					sig_counts[psig] = int(sig_counts.get(psig, 0)) + 1
					selected.append(picked)
					taken_d += 1
					prog_d = true
			return

		var groups: Dictionary = {}
		var group_order: Array[String] = []
		for item_v in bucket:
			var item: Dictionary = item_v as Dictionary
			var ikey: int = int(item["idx"])
			if selected_keys.has(ikey):
				continue
			var sg: String = str(item["sig"])
			if not groups.has(sg):
				groups[sg] = []
				group_order.append(sg)
			(groups[sg] as Array).append(item)
		var taken: int = 0
		var progressed: bool = true
		while taken < quota and progressed:
			progressed = false
			for sg in group_order:
				if taken >= quota:
					break
				var arr: Array = groups[sg] as Array
				while not arr.is_empty():
					var nxt: Dictionary = arr.pop_front() as Dictionary
					var ikey2: int = int(nxt["idx"])
					if selected_keys.has(ikey2):
						continue
					var nyr: int = int(nxt["year"])
					if enforce_year_cap and eff_max_per_year > 0 and int(year_counts.get(nyr, 0)) >= eff_max_per_year:
						continue
					selected_keys[ikey2] = true
					year_counts[nyr] = int(year_counts.get(nyr, 0)) + 1
					sig_counts[sg] = int(sig_counts.get(sg, 0)) + 1
					selected.append(nxt)
					taken += 1
					progressed = true
					break

	var t4: Array = buckets[4] as Array
	var t3: Array = buckets[3] as Array
	var t2: Array = buckets[2] as Array
	var t1: Array = buckets[1] as Array
	var cap_on: bool = eff_max_per_year > 0

	# Stage 1: Guarantee Continental Macro quota first (at least min_macro_slots, up to ~40% initially).
	var macro_q: int = mini(t4.size(), maxi(min_macro_slots, int(ceilf(float(limit) * 0.36))))
	pick_diverse.call(t4, macro_q, cap_on)

	# Stage 2: Major Drama (Tier 3) up to ~40% of remaining budget.
	var drama_q: int = mini(t3.size(), maxi(1, int(ceilf(float(limit) * 0.40))))
	pick_diverse.call(t3, mini(drama_q, limit - selected.size()), cap_on)

	# Stage 3: Notable Cast (Tier 2) up to ~25% of budget.
	var notable_q: int = mini(t2.size(), maxi(1, int(ceilf(float(limit) * 0.25))))
	pick_diverse.call(t2, mini(notable_q, limit - selected.size()), cap_on)

	# Stage 4: Backfill remaining capacity from Tier 4 -> Tier 3 -> Tier 2 before touching Routine!
	for bt in [t4, t3, t2]:
		if selected.size() >= limit:
			break
		pick_diverse.call(bt, limit - selected.size(), cap_on)

	# Stage 5: Only fill leftover slots with Routine (Tier 1), STRICTLY capped at <= max_routine_slots!
	var routine_taken: int = 0
	if selected.size() < limit and max_routine_slots > 0 and not t1.is_empty():
		var before_r: int = selected.size()
		var allow_t1: int = mini(max_routine_slots, limit - selected.size())
		pick_diverse.call(t1, allow_t1, cap_on)
		routine_taken = selected.size() - before_r

	# Stage 6: Soft relaxation ONLY when input spans too few distinct years to satisfy `limit` under `eff_max_per_year`.
	if selected.size() < limit and cap_on and (n_years * eff_max_per_year) < limit:
		for bt_relax in [t4, t3, t2]:
			if selected.size() >= limit:
				break
			pick_diverse.call(bt_relax, limit - selected.size(), false)
		if selected.size() < limit and routine_taken < max_routine_slots and not t1.is_empty():
			pick_diverse.call(t1, mini(max_routine_slots - routine_taken, limit - selected.size()), false)

	# Final ordering according to caller preference.
	if order_mode == "newest" or order_mode == "desc":
		selected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a["year"])
			var yb: int = int(b["year"])
			if ya != yb:
				return ya > yb
			var sa: int = int(a["season"])
			var sb: int = int(b["season"])
			if sa != sb:
				return sa > sb
			return int(a["id_num"]) > int(b["id_num"])
		)
	elif order_mode == "oldest" or order_mode == "asc":
		selected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a["year"])
			var yb: int = int(b["year"])
			if ya != yb:
				return ya < yb
			var sa: int = int(a["season"])
			var sb: int = int(b["season"])
			if sa != sb:
				return sa < sb
			return int(a["id_num"]) < int(b["id_num"])
		)
	else:
		# Default "importance": Tier 4 -> 3 -> 2 -> 1; within Tiers 4 & 3 ranked by real importance score, newest-first on ties.
		selected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a["tier"])
			var tb: int = int(b["tier"])
			if ta != tb:
				return ta > tb
			if ta >= 3:
				var sa_imp: int = int(a["imp_score"])
				var sb_imp: int = int(b["imp_score"])
				if sa_imp != sb_imp:
					return sa_imp > sb_imp
			var ya: int = int(a["year"])
			var yb: int = int(b["year"])
			if ya != yb:
				return ya > yb
			var sa: int = int(a["season"])
			var sb: int = int(b["season"])
			if sa != sb:
				return sa > sb
			return int(a["id_num"]) > int(b["id_num"])
		)

	var out: Array = []
	for item_v in selected:
		var ev_copy: Dictionary = ((item_v as Dictionary)["ev"] as Dictionary).duplicate(true)
		ev_copy["importance_tier"] = int((item_v as Dictionary)["tier"])
		ev_copy["importance_score"] = int((item_v as Dictionary)["imp_score"])
		out.append(ev_copy)
	return out


## Computes a deterministic within-tier historical gravity score so Tier 4 & Tier 3 rank by real
## significance (era shifts, sect shatters, hegemon changes, HT arcs, deaths, territory delta,
## actor realm, Great Sect standing) instead of pure chronology.
static func _macro_importance_score(ev: Dictionary, db: WorldDB = null) -> int:
	var et: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
	var cid: String = str(pr.get("comp_id", "")).strip_edges().to_lower()
	var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
	var sk: String = str(sl.get("kind", d.get("shift_kind", d.get("kind", "")))).strip_edges().to_lower()
	var score: int = 10

	if et == "dynamic_era_shift" or cid == "dynamic_era_shift":
		score = 100
	elif et in ["ht_ascended", "ht_fallen", "player_ascended", "ascension"] or cid in ["ht_ascended", "ht_fallen"]:
		score = 92
	elif et == "sect_shattered" or cid == "sect_shattered" or (cid == "great_power_shift" and sk in ["sect_shattered", "sect_fall", "sect_dissolution"]):
		score = 88
	elif sk in ["hegemon_change", "hegemon_changed"] or bool(d.get("is_hegemon_change", false)):
		score = 84
	elif et == "sect_schism" or cid == "sect_schism" or (cid == "great_power_shift" and sk == "sect_schism"):
		score = 76
	elif et in ["era_dao_congress", "great_project", "great_project_completed", "great_project_finished"]:
		score = 72
	elif et in ["war_ended", "war_end", "sect_war_ended", "sect_war_won", "sect_war_failed", "peace_treaty"] or cid == "war_ended":
		score = 74
	elif et in ["sect_truce", "sect_truce_brokered", "truce"]:
		score = 70
	elif et == "sect_treaty_signed":
		score = 34
	elif et in ["war_declared", "sect_war", "war_start"] or cid == "war_declared":
		score = 66
	elif et in ["grand_auction", "era_apex_cultivator", "era_spirit_vein_surge"]:
		score = 62
	elif et in ["ruin_formed", "ruin_deepened"] or cid in ["ruin_formed", "ruin_deepened"]:
		score = 56
	elif sk in ["sect_promoted", "top6_enter", "entered_top6"] or et in ["sect_promoted", "sect_promotion"]:
		score = 52
	elif sk in ["sect_demoted", "top6_exit", "exited_top6"]:
		score = 44
	elif et in ["tick_duel_kill", "duel_lethal", "coloc_betrayal", "betrayal", "mentor_betrayal", "arc_climax"] or cid in ["coloc_duel", "coloc_betrayal", "arc_climax"]:
		score = 48
	elif et in ["artifact_looted", "artifact_shattered", "artifact_awakened", "relic_forged", "relic_claimed"] or cid == "artifact_chronicle":
		score = 40
	elif et in ["sect_succession", "sect_leader_changed", "headship", "lineage_founded"] or cid in ["sect_succession", "lineage_founded"]:
		score = 36

	# Territory delta & casualty bonuses (when recorded on event data).
	var deaths_n: int = maxi(0, int(d.get("deaths", d.get("casualties", sl.get("deaths", 0)))))
	score += mini(20, deaths_n * 2)
	var terr_delta: int = absi(int(d.get("territory_delta", d.get("regions_delta", d.get("regions_taken", 0)))))
	score += mini(16, terr_delta * 4)

	# Actor realm & Great Sect rank bonuses.
	var r_idx: int = _extract_any_realm_index(d, sl)
	if r_idx < 0 and db != null:
		var ppl: Array = Array(ev.get("people", []))
		if not ppl.is_empty():
			var pr_rec: Dictionary = db.peek_record("people", str(ppl[0]))
			if not pr_rec.is_empty():
				r_idx = int(pr_rec.get("realm_index", 0))
	if r_idx >= 0:
		score += mini(20, r_idx * 5)

	if bool(d.get("is_great_sect", false)) or bool(d.get("is_great_sect_leader", false)):
		score += 10
	elif db != null:
		var sc_ids: Array = Array(ev.get("sects", []))
		var s_probe: String = str(sl.get("sect_id", d.get("sect_id", sc_ids[0] if not sc_ids.is_empty() else ""))).strip_edges()
		if s_probe != "":
			var srec: Dictionary = db.peek_record("sects", s_probe)
			if not srec.is_empty() and str(srec.get("kind", "")).strip_edges().to_lower() == "great":
				score += 10

	return score


static func _diversity_signature(ev: Dictionary) -> String:
	var ev_type: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var prose: Dictionary = ev_data.get("prose", {}) as Dictionary if ev_data.get("prose") is Dictionary else {}
	var cid: String = str(prose.get("comp_id", "")).strip_edges().to_lower()
	var slots: Dictionary = prose.get("slots", {}) as Dictionary if prose.get("slots") is Dictionary else {}
	var oc: String = str(slots.get("outcome", slots.get("kind", ev_data.get("outcome", "")))).strip_edges().to_lower()
	if cid != "":
		return "%s:%s" % [cid, oc]
	return "%s:%s" % [ev_type, oc]


## Read-only. Importance-ranked continental headline feed (`Backlog #2`): surfaces Continental
## Macro (`>= 8` per 50 when available) and Major Drama first while capping Routine chatter
## at `<= 30%`, expanding every entry cleanly through `ProseComposer` / localized resolvers.
static func world_headlines(s: Object, opts: Dictionary = {}) -> Dictionary:
	var limit: int = clampi(int(opts.get("limit", 50)), 1, MAX_PAGE_SIZE)
	var locale: String = _resolve_locale(opts)
	var is_en: bool = locale.begins_with("en")
	if s == null or s.get("db") == null:
		return {
			"ok": true,
			"items": [],
			"total": 0,
			"tier_counts": {4: 0, 3: 0, 2: 0, 1: 0},
			"macro_count": 0,
			"routine_count": 0,
			"routine_share": 0.0,
			"locale": locale,
		}
	var db: WorldDB = s.get("db") as WorldDB
	if db == null:
		return {
			"ok": true,
			"items": [],
			"total": 0,
			"tier_counts": {4: 0, 3: 0, 2: 0, 1: 0},
			"macro_count": 0,
			"routine_count": 0,
			"routine_share": 0.0,
			"locale": locale,
		}
	var has_ymin: bool = opts.has("year_min")
	var ymin: int = int(opts.get("year_min", -999999))
	var has_ymax: bool = opts.has("year_max")
	var ymax: int = int(opts.get("year_max", 999999))
	var all_evs: Array = db.all("events")
	var candidates: Array = []
	for raw_v in all_evs:
		if not (raw_v is Dictionary):
			continue
		var ev: Dictionary = raw_v as Dictionary
		if _is_excluded_from_continental_headlines(ev, db):
			continue
		if has_ymin or has_ymax:
			var ey: int = int(ev.get("year", ev.get("start_year", 0)))
			if has_ymin and ey < ymin:
				continue
			if has_ymax and ey > ymax:
				continue
		candidates.append(ev)
	candidates = _dedupe_paired_killing_events(candidates)
	candidates = _dedupe_paired_macro_events(candidates, db)
	var rank_opts: Dictionary = opts.duplicate()
	rank_opts["db"] = db
	var ranked: Array = rank_chronicle_events(candidates, mini(MAX_PAGE_SIZE, limit + 16), rank_opts)
	var tier_counts: Dictionary = {4: 0, 3: 0, 2: 0, 1: 0}
	var items_out: Array = []
	var hl_render_opts: Dictionary = opts.duplicate()
	hl_render_opts["_dedupe_ctx"] = ProseComposer.new_dedupe_ctx("chronicle")
	for raw_r in ranked:
		if items_out.size() >= limit:
			break
		var ev: Dictionary = raw_r as Dictionary
		var r_meta: Dictionary = _render_event_display_with_meta(db, ev, hl_render_opts, locale, is_en)
		var rendered: String = str(r_meta.get("text", ""))
		if _is_raw_system_headline_text(rendered):
			continue
		var t: int = int(ev.get("importance_tier", event_importance_tier(ev, db)))
		tier_counts[t] = int(tier_counts.get(t, 0)) + 1
		ev["text"] = rendered
		var tids: Dictionary = r_meta.get("template_ids", {}) as Dictionary if r_meta.get("template_ids") is Dictionary else {}
		ev["template_ids"] = tids
		ev["coda_direction"] = str(tids.get("coda_direction", ""))
		items_out.append(ev)
	var n: int = items_out.size()
	var macro_n: int = int(tier_counts[4])
	var routine_n: int = int(tier_counts[1])
	return {
		"ok": true,
		"items": items_out,
		"total": n,
		"tier_counts": tier_counts,
		"macro_count": macro_n,
		"routine_count": routine_n,
		"routine_share": (float(routine_n) / float(n)) if n > 0 else 0.0,
		"locale": locale,
	}


static func _killing_event_meta(ev: Dictionary) -> Dictionary:
	var ev_type: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var prose: Dictionary = ev_data.get("prose", {}) as Dictionary if ev_data.get("prose") is Dictionary else {}
	var cid: String = str(prose.get("comp_id", "")).strip_edges().to_lower()
	var slots: Dictionary = prose.get("slots", {}) as Dictionary if prose.get("slots") is Dictionary else {}
	var oc: String = str(slots.get("outcome", ev_data.get("outcome", ""))).strip_edges().to_lower()
	var is_lethal_flag: bool = bool(slots.get("lethal", ev_data.get("lethal", false))) or oc == "lethal"

	var prio: int = -1
	var is_lethal: bool = false
	if cid == "arc_climax" and is_lethal_flag:
		prio = 5
		is_lethal = true
	elif (cid in ["coloc_duel", "duel_lethal"] or ev_type in ["coloc_duel", "duel_lethal"]) and is_lethal_flag:
		prio = 4
		is_lethal = true
	elif ev_type == "tick_duel_kill":
		prio = 3
		is_lethal = true
	elif ev_type == "npc_agency_death":
		prio = 2
		is_lethal = true
	elif ev_type in ["tick_death", "divine_death"]:
		prio = 1
		is_lethal = true
	elif ev_type == "tick_duel":
		prio = 0
		is_lethal = false
	else:
		return {}

	var ppl: Array = ev.get("people", []) as Array if ev.get("people") is Array else []
	var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
	var tp: Dictionary = ev_data.get("text_params", {}) as Dictionary if ev_data.get("text_params") is Dictionary else {}

	var victim_id: String = str(
		ev_data.get("loser_id", ev_data.get("loser", ev_data.get("victim_id", ev_data.get("victim", ev_data.get("fallen", "")))))
	).strip_edges()
	if victim_id == "" and is_lethal:
		if ev_type == "tick_duel_kill":
			victim_id = str(refs.get("b", tp.get("b", ppl[1] if ppl.size() >= 2 else ""))).strip_edges()
		elif ev_type in ["npc_agency_death", "tick_death", "divine_death"]:
			victim_id = str(ev_data.get("a", ev_data.get("person_id", refs.get("a", ppl[0] if ppl.size() >= 1 else "")))).strip_edges()
		else:
			victim_id = str(slots.get("target_id", ppl[1] if ppl.size() >= 2 else (ppl[0] if ppl.size() >= 1 else ""))).strip_edges()

	var p_a: String = str(refs.get("a", ev_data.get("a", slots.get("actor_id", ppl[0] if ppl.size() >= 1 else "")))).strip_edges()
	var p_b: String = str(refs.get("b", ev_data.get("b", slots.get("target_id", ppl[1] if ppl.size() >= 2 else "")))).strip_edges()
	var pair_key: String = ""
	if p_a != "" and p_b != "" and p_a != p_b:
		pair_key = ("%s|%s" % [p_a, p_b]) if p_a < p_b else ("%s|%s" % [p_b, p_a])

	return {
		"prio": prio,
		"is_lethal": is_lethal,
		"year": int(ev.get("year", ev.get("start_year", 0))),
		"season": clampi(int(ev.get("season", 0)), 0, 3),
		"victim_id": victim_id,
		"pair_key": pair_key,
	}


static func _dedupe_paired_killing_events(candidates: Array) -> Array:
	if candidates.size() <= 1:
		return candidates
	var best_by_victim: Dictionary = {}
	var best_by_pair_lethal: Dictionary = {}
	var metas: Array = []
	metas.resize(candidates.size())
	for i in candidates.size():
		var ev_v: Variant = candidates[i]
		if not (ev_v is Dictionary):
			metas[i] = {}
			continue
		var ev: Dictionary = ev_v as Dictionary
		var m: Dictionary = _killing_event_meta(ev)
		metas[i] = m
		if m.is_empty() or not bool(m.get("is_lethal", false)):
			continue
		var y: int = int(m["year"])
		var sn: int = int(m["season"])
		var pr: int = int(m["prio"])
		var vid: String = str(m["victim_id"])
		var pk: String = str(m["pair_key"])
		var id_n: int = _event_id_num(str(ev.get("id", "")))
		if vid != "":
			var vk: String = "%d:%d:%s" % [y, sn, vid]
			var prev_v: Variant = best_by_victim.get(vk, null)
			if prev_v == null or pr > int((prev_v as Dictionary)["prio"]) or (pr == int((prev_v as Dictionary)["prio"]) and id_n > int((prev_v as Dictionary)["id_n"])):
				best_by_victim[vk] = {"idx": i, "prio": pr, "id_n": id_n}
		if pk != "":
			var ppk: String = "%d:%d:%s" % [y, sn, pk]
			var prev_p: Variant = best_by_pair_lethal.get(ppk, null)
			if prev_p == null or pr > int((prev_p as Dictionary)["prio"]) or (pr == int((prev_p as Dictionary)["prio"]) and id_n > int((prev_p as Dictionary)["id_n"])):
				best_by_pair_lethal[ppk] = {"idx": i, "prio": pr, "id_n": id_n}

	var out: Array = []
	for i in candidates.size():
		var m: Dictionary = metas[i] as Dictionary
		if m.is_empty():
			out.append(candidates[i])
			continue
		var y: int = int(m["year"])
		var sn: int = int(m["season"])
		var vid: String = str(m["victim_id"])
		var pk: String = str(m["pair_key"])
		if not bool(m["is_lethal"]):
			# Suppress non-lethal `tick_duel` when a paired lethal killing exists for the exact same combatants in the same season.
			if pk != "" and best_by_pair_lethal.has("%d:%d:%s" % [y, sn, pk]):
				continue
			out.append(candidates[i])
			continue
		if vid != "":
			var bv: Dictionary = best_by_victim["%d:%d:%s" % [y, sn, vid]] as Dictionary
			if int(bv["idx"]) != i:
				continue
		if pk != "":
			var bp: Dictionary = best_by_pair_lethal["%d:%d:%s" % [y, sn, pk]] as Dictionary
			if int(bp["idx"]) != i:
				continue
		out.append(candidates[i])
	return out


## Deduplicates paired same-year/same-season macro occurrences in Top-50 continental headlines so
## one real-world occurrence NEVER consumes 2 slots (e.g., `sect_shattered` + `ruin_formed`,
## `sect_promoted` + `top6_enter`, `lineage_founded` + `milestone_outcome(founded_clan)`,
## `great_power_shift(sect_schism)` + `sect_schism`). Keeps only the richer headline.
static func _dedupe_paired_macro_events(candidates: Array, db: WorldDB = null) -> Array:
	if candidates.size() <= 1:
		return candidates
	var best_by_key: Dictionary = {}
	var ev_keys: Array = []
	ev_keys.resize(candidates.size())
	for i in candidates.size():
		var ev_v: Variant = candidates[i]
		if not (ev_v is Dictionary):
			ev_keys[i] = []
			continue
		var ev: Dictionary = ev_v as Dictionary
		var yr: int = int(ev.get("year", ev.get("start_year", 0)))
		var sn: int = clampi(int(ev.get("season", 0)), 0, 3)
		var et: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
		var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		var pr: Dictionary = d.get("prose", {}) as Dictionary if d.get("prose") is Dictionary else {}
		var cid: String = str(pr.get("comp_id", "")).strip_edges().to_lower()
		var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
		var sk: String = str(sl.get("kind", d.get("shift_kind", d.get("kind", "")))).strip_edges().to_lower()
		var oc: String = str(sl.get("outcome", d.get("outcome", ""))).strip_edges().to_lower()
		var sects: Array = ev.get("sects", []) as Array if ev.get("sects") is Array else []
		if sects.is_empty() and d.get("sects") is Array:
			sects = d["sects"] as Array
		var places: Array = ev.get("places", []) as Array if ev.get("places") is Array else []
		var ppl: Array = ev.get("people", []) as Array if ev.get("people") is Array else []
		if sects.is_empty() and db != null and et in ["war_declared", "sect_war", "war_start", "sect_war_ended", "sect_war_won", "sect_war_failed", "war_ended", "war_end", "sect_truce", "sect_truce_brokered", "sect_treaty_signed", "peace_treaty"]:
			for pp_s in ppl:
				if db.has_record("sects", str(pp_s)):
					sects.append(str(pp_s))
		var tp_m: Dictionary = d.get("text_params", {}) as Dictionary if d.get("text_params") is Dictionary else {}
		var sect_id: String = str(sl.get("sect_id", d.get("sect_id", sects[0] if not sects.is_empty() else ""))).strip_edges()
		var sect_nm: String = str(sl.get("sect", sl.get("parent_sect_name", tp_m.get("s1", "")))).strip_edges()
		if sect_nm == "" and sect_id != "" and db != null:
			var sr_m1: Dictionary = db.peek_record("sects", sect_id)
			if not sr_m1.is_empty():
				sect_nm = str(sr_m1.get("name", "")).strip_edges()
		var sect_tok: String = sect_id if sect_id != "" else sect_nm
		var sect_toks: Array[String] = []
		if sect_id != "":
			sect_toks.append(sect_id)
		if sect_nm != "" and not sect_toks.has(sect_nm):
			sect_toks.append(sect_nm)
		var other_sect_id: String = str(sl.get("other_sect_id", sl.get("splinter_sect_id", d.get("splinter_sect_id", sects[1] if sects.size() >= 2 else "")))).strip_edges()
		var other_sect_nm: String = str(sl.get("other_sect", sl.get("splinter_sect_name", d.get("splinter_sect_name", tp_m.get("s2", ""))))).strip_edges()
		if other_sect_nm == "" and other_sect_id != "" and db != null:
			var sr_m2: Dictionary = db.peek_record("sects", other_sect_id)
			if not sr_m2.is_empty():
				other_sect_nm = str(sr_m2.get("name", "")).strip_edges()
		var other_sect_toks: Array[String] = []
		if other_sect_id != "":
			other_sect_toks.append(other_sect_id)
		if other_sect_nm != "" and not other_sect_toks.has(other_sect_nm):
			other_sect_toks.append(other_sect_nm)
		var place_tok: String = str(sl.get("place_id", d.get("place_id", places[0] if not places.is_empty() else ""))).strip_edges()
		if place_tok == "" and sect_id != "" and db != null:
			var srec_m: Dictionary = db.peek_record("sects", sect_id)
			if not srec_m.is_empty():
				place_tok = str(srec_m.get("seat_place_id", srec_m.get("hq_place_id", ""))).strip_edges()
		var actor_tok: String = str(sl.get("actor_id", sl.get("founder_id", d.get("actor_id", ppl[0] if not ppl.is_empty() else "")))).strip_edges()
		var id_n: int = _event_id_num(str(ev.get("id", "")))
		var rich_score: int = (
			(2 if sect_tok != "" else 0)
			+ (2 if not other_sect_toks.is_empty() or str(d.get("prev_sect_id", "")) != "" else 0)
			+ (2 if place_tok != "" else 0)
			+ (1 if actor_tok != "" else 0)
			+ (2 if str(sl.get("lineage_name", d.get("lineage_name", ""))) != "" or sl.get("lineage_parts") is Dictionary else 0)
		)
		var keys: Array[String] = []
		var prio: int = 0
		# Group A: sect shatter + ruin formed + top6_exit/sect_demoted at the same sect/place in the same season (`#12/#13`).
		# Favor `sect_shattered` (richer sovereign-extinction headline) over `ruin_formed` and `top6_exit`.
		if (et == "ruin_formed" or cid == "ruin_formed") and (not sect_toks.is_empty() or place_tok != ""):
			for st in sect_toks:
				keys.append("shatter:%d:%d:s:%s" % [yr, sn, st])
			if place_tok != "":
				keys.append("shatter:%d:%d:p:%s" % [yr, sn, place_tok])
			prio = 3
		elif et == "sect_shattered" or cid == "sect_shattered" or ((et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_shattered", "sect_fall", "sect_dissolution"]):
			for st in sect_toks:
				keys.append("shatter:%d:%d:s:%s" % [yr, sn, st])
				keys.append("fall:%d:%d:%s" % [yr, sn, st])
			if place_tok != "":
				keys.append("shatter:%d:%d:p:%s" % [yr, sn, place_tok])
			prio = 5
		# Group B: sect promotion / Great Power top6_enter / demotion / top6_exit in the same season.
		elif (et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_promoted", "top6_enter", "entered_top6"]:
			for st in sect_toks:
				keys.append("rise:%d:%d:%s" % [yr, sn, st])
			prio = 4 if sk == "sect_promoted" else 3
		elif (et == "great_power_shift" or cid == "great_power_shift") and sk in ["sect_demoted", "top6_exit", "exited_top6"]:
			for st in sect_toks:
				keys.append("fall:%d:%d:%s" % [yr, sn, st])
			prio = 4 if sk == "sect_demoted" else 3
		elif et == "sect_promotion":
			for st in sect_toks:
				keys.append("rise:%d:%d:%s" % [yr, sn, st])
			prio = 3
		# Group C: lineage_founded + milestone_outcome(founded_clan) for the same founder in the same season.
		elif et == "lineage_founded" or cid == "lineage_founded":
			if actor_tok != "":
				keys.append("lineage:%d:%d:%s" % [yr, sn, actor_tok])
			prio = 5
		elif (et == "milestone_outcome" or cid in ["milestone_outcome", "milestone_complete"]) and (oc == "founded_clan" or sk in ["found_branch_clan", "founded_clan"]):
			if actor_tok != "":
				keys.append("lineage:%d:%d:%s" % [yr, sn, actor_tok])
			prio = 2
		# Group D: sect_schism + great_power_shift(sect_schism) + splinter top6_enter in the same season (`#4/#5`, `#14/#15`).
		elif et == "sect_schism" or cid == "sect_schism":
			for st in sect_toks:
				keys.append("schism:%d:%d:%s" % [yr, sn, st])
			for ost in other_sect_toks:
				keys.append("rise:%d:%d:%s" % [yr, sn, ost])
			prio = 5
		elif (et == "great_power_shift" or cid == "great_power_shift") and sk == "sect_schism":
			for st in sect_toks:
				keys.append("schism:%d:%d:%s" % [yr, sn, st])
			for ost in other_sect_toks:
				keys.append("rise:%d:%d:%s" % [yr, sn, ost])
			prio = 4
		# Group E: Cap repeated war declarations per unordered sect pair to at most 1 per 50y window (Opus #3.3)
		# so repeated declarations between the same rivals never crowd out `sect_war_ended` outcomes in Top-50.
		elif et in ["war_declared", "sect_war", "war_start"] or cid == "war_declared":
			var ws_a: String = sect_id if sect_id != "" else sect_nm
			var ws_b: String = other_sect_id if other_sect_id != "" else other_sect_nm
			if ws_a != "" and ws_b != "" and ws_a != ws_b:
				var pair_k: String = ("%s|%s" % [ws_a, ws_b]) if ws_a < ws_b else ("%s|%s" % [ws_b, ws_a])
				var win50: int = int(floor(float(yr) / 50.0))
				keys.append("wdecl:%d:%s" % [win50, pair_k])
				prio = 3
				rich_score = yr * 4 + sn
		# Group F: Merge paired same-season peace settlements (`sect_war_ended` + `sect_treaty_signed` + `sect_truce`)
		# for the same unordered sect pair so each peace settlement occupies strictly 1 Top-50 headline slot.
		elif et in ["war_ended", "war_end", "sect_war_ended", "sect_war_won", "sect_war_failed", "sect_truce", "sect_truce_brokered", "sect_treaty_signed", "peace_treaty"] or cid == "war_ended":
			var pe_a: String = sect_id if sect_id != "" else sect_nm
			var pe_b: String = other_sect_id if other_sect_id != "" else other_sect_nm
			var tk_f: String = str(d.get("text_key", "")).strip_edges()
			if tk_f == "history.sect_truce_forced" and sects.size() >= 3:
				pe_a = str(sects[1]).strip_edges()
				pe_b = str(sects[2]).strip_edges()
			if pe_a != "" and pe_b != "" and pe_a != pe_b:
				var pe_pair_k: String = ("%s|%s" % [pe_a, pe_b]) if pe_a < pe_b else ("%s|%s" % [pe_b, pe_a])
				keys.append("wend:%d:%d:%s" % [yr, sn, pe_pair_k])
				if et in ["war_ended", "war_end", "sect_war_ended", "sect_war_won", "sect_war_failed"] or cid == "war_ended":
					prio = 5
				elif et in ["sect_truce", "sect_truce_brokered"]:
					prio = 3
				else:
					prio = 2
		ev_keys[i] = keys
		if keys.is_empty():
			continue
		var eff_score: int = prio * 100 + rich_score * 10
		for gk in keys:
			var prev_v: Variant = best_by_key.get(gk, null)
			if prev_v == null or eff_score > int((prev_v as Dictionary)["score"]) or (eff_score == int((prev_v as Dictionary)["score"]) and id_n > int((prev_v as Dictionary)["id_n"])):
				best_by_key[gk] = {"idx": i, "score": eff_score, "id_n": id_n}

	var out: Array = []
	for i in candidates.size():
		var keys_i: Array = ev_keys[i] as Array
		if keys_i.is_empty():
			out.append(candidates[i])
			continue
		var keep: bool = true
		for gk in keys_i:
			var win: Dictionary = best_by_key[gk] as Dictionary
			if int(win["idx"]) != i:
				keep = false
				break
		if keep:
			out.append(candidates[i])
	return out


## Read-only. Unrestricted paginated full Character Biography for [param pid] (lifts the legacy
## 5-event / 3-tie display cap). Groups events into Realm / Life Chapters (`realm_chapters`),
## exposes a dead-legend epitaph when `alive == false`, builds a 2-generation lineage & disciple
## tree, resolves causal `cause_ref` breadcrumbs, and returns ALL ties sorted deterministically.
## Always returns a deep copy and is safe when `s.player == null`.
static func biography(s: Object, pid: String, opts: Dictionary = {}) -> Dictionary:
	var page: int = maxi(1, int(opts.get("page", 1)))
	var page_size: int = clampi(int(opts.get("page_size", opts.get("size", DEFAULT_PAGE_SIZE))), 1, MAX_PAGE_SIZE)
	var raw_query: String = str(opts.get("query", opts.get("search", ""))).strip_edges()
	var norm_query: String = TextNorm.fold(raw_query)
	var filter_raw: Variant = opts.get("filter", "")
	var exact_event_id: String = _extract_exact_event_id(opts, filter_raw)
	var filter_sig: String = _canonical_filter_sig(filter_raw) + ("|eid=" + exact_event_id if exact_event_id != "" else "")
	var sort_norm: String = str(opts.get("sort", "oldest")).strip_edges().to_lower()
	if sort_norm == "":
		sort_norm = "oldest"
	var locale: String = _resolve_locale(opts)

	if s == null or s.get("db") == null or pid.strip_edges() == "":
		return _empty_biography(pid, page, page_size, raw_query, filter_raw, sort_norm, locale)

	var db: WorldDB = s.get("db") as WorldDB
	if db == null:
		return _empty_biography(pid, page, page_size, raw_query, filter_raw, sort_norm, locale)

	var p: Dictionary = db.peek_record("people", pid)
	if p.is_empty():
		return _empty_biography(pid, page, page_size, raw_query, filter_raw, sort_norm, locale)

	var mode: String = _session_mode(s)
	var rev: int = _state_revision(s)
	var cache_key: String = _build_cache_key(
		rev,
		mode,
		"bio:" + pid,
		"biography",
		norm_query,
		filter_sig,
		sort_norm,
		page,
		page_size,
		locale,
		_db_freshness_sig(db, pid)
	)
	var cached: Variant = _cache_get(s, cache_key)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)

	var gd: GameData = s.get("gd") as GameData
	var is_en: bool = locale.begins_with("en")
	var alive: bool = bool(p.get("alive", true))
	var realm_idx: int = int(p.get("realm_index", 0))
	var stage: int = int(p.get("stage", 0))
	var sect_id: String = str(p.get("sect_id", ""))
	var sect_rec: Dictionary = db.peek_record("sects", sect_id) if sect_id != "" else {}
	var place_id: String = str(p.get("location_id", ""))
	var place_rec: Dictionary = db.peek_record("places", place_id) if place_id != "" else {}
	var home_id: String = str(p.get("home_id", ""))
	var home_rec: Dictionary = db.peek_record("places", home_id) if home_id != "" else {}
	var player_id: String = _player_id(s)

	# 1. Collect ALL events mentioning `pid` (zero 5-event cap) + merge permanent `life_ledger`
	#    beats (Backlog #3), deduplicating adjacent same-year/season tick_succession + sect_succession
	#    rows and omitting noisy passive `faded` tie_end decay stubs.
	var include_faded_ties: bool = bool(opts.get("include_faded_ties", false))
	var raw_events: Array = _collect_person_events(db, pid)
	raw_events = _merge_life_ledger_into_events(db, p, pid, raw_events)
	raw_events = _dedupe_adjacent_succession_events(raw_events, exact_event_id)
	var omitted_faded_ties_count: int = 0
	var enriched_events: Array = []
	# Seed cur_realm from the first breakthrough's (realm_index - 1), or p.realm_index when no
	# breakthrough events exist, so Y1200 Golden Core / Nascent Soul elders are not misclassified under "youth".
	var first_bt_realm: int = -1
	for ev_probe in raw_events:
		if ev_probe is Dictionary:
			var pd: Dictionary = ev_probe as Dictionary
			var pdata: Dictionary = pd.get("data", {}) as Dictionary if pd.get("data") is Dictionary else {}
			var r_probe: int = _extract_event_realm(str(pd.get("type", "")), pdata)
			if r_probe >= 0:
				first_bt_realm = r_probe
				break
	var cur_realm: int = maxi(0, first_bt_realm - 1) if first_bt_realm >= 0 else maxi(0, realm_idx)
	var max_seen_realm: int = maxi(realm_idx, cur_realm)
	var inferred_killer_id: String = str(p.get("killer_id", "")).strip_edges()
	var inferred_death_year: int = int(p.get("death_year", -1))
	var inferred_death_cause: String = str(p.get("death_cause", "")).strip_edges()
	var bio_render_opts: Dictionary = opts.duplicate()
	var ext_corpus_v: Variant = opts.get("corpus_dedupe_ctx", null)
	bio_render_opts["_dedupe_ctx"] = (
		ext_corpus_v as Dictionary
		if (ext_corpus_v is Dictionary and not (ext_corpus_v as Dictionary).is_empty())
		else ProseComposer.new_dedupe_ctx("biography")
	)

	var bio_actor_name: String = str(p.get("name", pid)).strip_edges()
	var known_partners: Dictionary = _seed_known_bio_partners(db, p, pid)
	for ev_v in raw_events:
		var ev: Dictionary = ev_v as Dictionary
		var ev_type: String = str(ev.get("type", ""))
		var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		var ev_year: int = int(ev.get("year", 0))
		var ev_season: int = int(ev.get("season", 0))
		var ev_id: String = str(ev.get("id", ""))
		if exact_event_id == "" and _is_multi_sect_pact_without_actor(ev, pid, bio_actor_name, is_en):
			continue
		if not include_faded_ties and exact_event_id == "" and _is_noisy_faded_tie_end(ev):
			omitted_faded_ties_count += 1
			continue
		var ev_ppl_cur: Array = Array(ev.get("people", []))
		var row_other_id: String = ""
		for ep_v in ev_ppl_cur:
			var ep_s: String = str(ep_v).strip_edges()
			if ep_s != "" and ep_s != pid:
				row_other_id = ep_s
				break
		if exact_event_id == "" and ev_type == "tie_end":
			if ev_data.has("bio_visible") and not bool(ev_data.get("bio_visible", true)):
				omitted_faded_ties_count += 1
				continue
			if row_other_id != "" and not known_partners.has(row_other_id):
				omitted_faded_ties_count += 1
				continue
			var te_rsn_b: String = str(ev_data.get("reason", "")).strip_edges().to_lower()
			if te_rsn_b == "betrayed":
				var te_from_arc: bool = false
				var te_cause_v: Variant = ev_data.get("cause", null)
				if te_cause_v is Dictionary and str((te_cause_v as Dictionary).get("kind", "")).strip_edges().to_lower() == "arc":
					te_from_arc = true
				if not te_from_arc and ev_data.get("causes") is Array:
					for tc_v in ev_data["causes"] as Array:
						if tc_v is Dictionary and str((tc_v as Dictionary).get("kind", "")).strip_edges().to_lower() == "arc":
							te_from_arc = true
							break
				if te_from_arc:
					omitted_faded_ties_count += 1
					continue
		var bt_realm: int = _extract_event_realm(ev_type, ev_data)
		if bt_realm >= 0:
			cur_realm = maxi(cur_realm, bt_realm)
			max_seen_realm = maxi(max_seen_realm, bt_realm)

		# Infer killer / death year from death events if absent on record.
		if not alive:
			if ev_type == "tick_duel_kill":
				var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
				var loser_id: String = str(ev_data.get("loser_id", refs.get("b", "")))
				var winner_id: String = str(ev_data.get("winner_id", refs.get("a", "")))
				if loser_id == pid:
					if inferred_killer_id == "" and winner_id != "" and winner_id != pid:
						inferred_killer_id = winner_id
					if inferred_death_year < 0:
						inferred_death_year = ev_year
			elif _DEATH_EVENT_TYPES.has(ev_type):
				if inferred_death_year < 0:
					inferred_death_year = ev_year
				if inferred_killer_id == "":
					var k_cand: String = str(ev_data.get("killer_id", "")).strip_edges()
					if k_cand != "" and k_cand != pid:
						inferred_killer_id = k_cand
				if inferred_death_cause == "":
					inferred_death_cause = str(ev_data.get("cause", ev_data.get("death_cause", ""))).strip_edges()

		var chapter_id: String = _classify_life_chapter(ev_type, ev_data, pid, cur_realm)
		var chapter_label: String = _chapter_label(chapter_id, is_en)
		var text_vi: String = str(ev.get("text", ""))
		var text_en: String = str(ev_data.get("text_en", ""))
		var ev_for_render: Dictionary = _apply_renewed_bond_flag_ro(ev, row_other_id, known_partners)
		var display_text: String = _render_event_display_text(db, ev_for_render, bio_render_opts, locale, is_en)
		if display_text != "":
			if is_en:
				text_en = display_text
			else:
				text_vi = display_text
		else:
			display_text = text_en if (is_en and text_en != "") else text_vi
		for ep_add in ev_ppl_cur:
			var ep_add_s: String = str(ep_add).strip_edges()
			if ep_add_s != "" and ep_add_s != pid:
				known_partners[ep_add_s] = true
		var cause_ref: String = str(ev_data.get("cause_ref", ev_data.get("intervention_id", ""))).strip_edges()
		var breadcrumb: Dictionary = _resolve_cause_breadcrumb(db, cause_ref, is_en) if cause_ref != "" else {}
		var is_divine: bool = bool(ev_data.get("divine", false)) or ev_type == "divine_intervention"
		var row := {
			"id": ev_id,
			"year": ev_year,
			"season": ev_season,
			"type": ev_type,
			"text": display_text,
			"text_vi": text_vi,
			"text_en": text_en,
			"chapter": chapter_id,
			"chapter_label": chapter_label,
			"realm_index": cur_realm,
			"realm_label": _realm_label(gd, cur_realm, 0, is_en),
			"importance_tier": event_importance_tier(ev),
			"from_life_ledger": bool(ev_data.get("_from_life_ledger", false)),
			"people": Array(ev.get("people", [])).duplicate(true),
			"places": Array(ev.get("places", [])).duplicate(true),
			"items": Array(ev.get("items", [])).duplicate(true),
			"cause_ref": cause_ref,
			"cause_breadcrumb": breadcrumb,
			"divine": is_divine,
		}
		enriched_events.append(row)

	# 1b. Pre-Y1200 Spouse Bio Anchor Fallback (Cycle 7 C7-C):
	# If a character has a `widowed` / `spouse_died` entry referencing a spouse (or `initial_spouse_id`)
	# with NO earlier marriage entry in the rendered timeline, prepend a crisp localized opening line
	# so no spouse ever first appears at their death.
	_prepend_pre_chronicle_spouse_anchors(db, gd, p, pid, enriched_events, is_en)

	# 2. Filter & search (diacritic-insensitive via TextNorm.fold(), plus exact event_id/cause_ref match).
	var filtered_events: Array = []
	for row_v in enriched_events:
		var row: Dictionary = row_v as Dictionary
		if exact_event_id != "":
			if str(row.get("id", "")) != exact_event_id and str(row.get("cause_ref", "")) != exact_event_id:
				continue
		if not _matches_bio_filter(row, filter_raw):
			continue
		if norm_query != "" and not _matches_bio_query(db, row, norm_query):
			continue
		filtered_events.append(row)

	# 3. Group Realm / Life Chapters in chronological order over all matching events.
	var realm_chapters: Array = _build_realm_chapters(filtered_events, is_en)

	# 4. Sort deterministically (oldest default; newest reverses).
	if sort_norm == "newest" or sort_norm == "desc":
		filtered_events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("year", 0))
			var yb: int = int(b.get("year", 0))
			if ya != yb:
				return ya > yb
			var sa: int = int(a.get("season", 0))
			var sb: int = int(b.get("season", 0))
			if sa != sb:
				return sa > sb
			return _event_id_num(str(a.get("id", ""))) > _event_id_num(str(b.get("id", "")))
		)

	# 5. Paginate.
	var total_events: int = filtered_events.size()
	var total_pages: int = int(ceili(float(total_events) / float(page_size))) if total_events > 0 else 0
	var start_idx: int = (page - 1) * page_size
	var page_events: Array = (
		filtered_events.slice(start_idx, mini(total_events, start_idx + page_size))
		if start_idx < total_events
		else []
	)
	var has_more: bool = (start_idx + page_events.size()) < total_events

	# 6. Collect ALL ties (zero 3-tie cap!) sorted deterministically.
	var all_ties: Array = _collect_all_ties(db, gd, pid, player_id, is_en)

	# 7. Build 2-generation blood & master-disciple lineage tree.
	var lineage: Dictionary = _build_lineage_tree(db, gd, pid, p, is_en)

	# 8. Build Dead-Legend Epitaph when `alive == false`.
	var epitaph: Dictionary = {}
	if not alive:
		var relics_held: Array = _relics_held_by_person(db, pid, opts, locale)
		var killer_name: String = ""
		if inferred_killer_id != "":
			var krec: Dictionary = db.peek_record("people", inferred_killer_id)
			killer_name = str(krec.get("name", inferred_killer_id)) if not krec.is_empty() else inferred_killer_id
		var born_y: int = int(p.get("born_year", 0))
		var life_span: float = float(p.get("age", 0.0))
		if life_span <= 0.0 and born_y > 0 and inferred_death_year >= born_y:
			life_span = float(inferred_death_year - born_y)
		var peak_r: int = maxi(int(p.get("peak_realm_index", realm_idx)), max_seen_realm)
		epitaph = {
			"alive": false,
			"born_year": born_y,
			"death_year": inferred_death_year,
			"lifespan_years": life_span,
			"peak_realm_index": peak_r,
			"peak_realm_label": _realm_label(gd, peak_r, stage if peak_r == realm_idx else 0, is_en),
			"death_cause": inferred_death_cause,
			"killer_id": inferred_killer_id,
			"killer_name": killer_name,
			"relics_held": relics_held,
		}

	# 9. Current agency ambition / travel readout (respecting mortal visibility predicate).
	var agency_view: Dictionary = _project_agency_view(s, db, p, pid)
	var sig_forged_name: String = resolve_signature_forged_item_name(db, p, pid, opts, locale)
	var founded_branch: bool = has_founded_branch_clan(db, p, pid)

	var out := {
		"found": true,
		"person_id": pid,
		"name": str(p.get("name", pid)),
		"gender": str(p.get("gender", "")),
		"alive": alive,
		"age": float(p.get("age", 0.0)),
		"born_year": int(p.get("born_year", 0)),
		"realm_index": realm_idx,
		"stage": stage,
		"realm_label": _realm_label(gd, realm_idx, stage, is_en),
		"sect_id": sect_id,
		"sect_name": str(sect_rec.get("name", "")) if not sect_rec.is_empty() else ("Rogue Cultivator" if is_en else "Tán Tu"),
		"sect_rank": str(p.get("sect_rank", "")),
		"place_id": place_id,
		"place_name": ProseComposer.localize_dynamic_place_name(str(place_rec.get("name", "")), is_en) if not place_rec.is_empty() else "",
		"home_id": home_id,
		"home_name": ProseComposer.localize_dynamic_place_name(str(home_rec.get("name", "")), is_en) if not home_rec.is_empty() else "",
		"is_player": bool(p.get("is_player", false)),
		"is_beast": bool(p.get("is_beast", false)),
		"prior_player": bool(p.get("prior_player", false)),
		"observer_watched": bool(p.get("observer_watched", false)),
		"divine_touched": bool(p.get("divine_touched", false)),
		"has_ledger_or_biography_milestone": bool(p.get("has_ledger_or_biography_milestone", false)),
		"signature_forged_item_name": sig_forged_name,
		"founded_branch_clan": founded_branch,
		"omitted_faded_ties_count": omitted_faded_ties_count,
		"epitaph": epitaph,
		"lineage": lineage,
		"ties": all_ties,
		"total_ties": all_ties.size(),
		"realm_chapters": realm_chapters,
		"events": page_events,
		"total_events": total_events,
		"page": page,
		"page_size": page_size,
		"total_pages": total_pages,
		"has_more": has_more,
		"agency": agency_view,
		"query": raw_query,
		"filter": filter_raw.duplicate(true) if filter_raw is Dictionary else filter_raw,
		"sort": sort_norm,
		"locale": locale,
	}

	_cache_put(s, cache_key, out)
	return out.duplicate(true)


## Read-only. Paginated reads for unified World History Ledgers across
## `tab in ["eras", "wars", "dynasties", "artifacts"]`. For `"eras"`, merges `w_world_ledgers.eras`
## with live `world:w_living_eras` & `ScriptedWorldEvents` (`data.world_eras`) without duplication.
## Supports diacritic-insensitive search via `TextNorm.fold()`, `filter`, `sort`, `page`, `page_size`.
## Always returns a deep copy and is safe when `s.player == null`.
static func world_ledgers(s: Object, tab: String, opts: Dictionary = {}) -> Dictionary:
	var tab_norm: String = tab.strip_edges().to_lower()
	var page: int = maxi(1, int(opts.get("page", 1)))
	var page_size: int = clampi(int(opts.get("page_size", opts.get("size", DEFAULT_PAGE_SIZE))), 1, MAX_PAGE_SIZE)
	var raw_query: String = str(opts.get("query", opts.get("search", ""))).strip_edges()
	var norm_query: String = TextNorm.fold(raw_query)
	var filter_raw: Variant = opts.get("filter", "")
	var exact_event_id: String = _extract_exact_event_id(opts, filter_raw)
	var filter_sig: String = _canonical_filter_sig(filter_raw) + ("|eid=" + exact_event_id if exact_event_id != "" else "")
	var sort_norm: String = str(opts.get("sort", "")).strip_edges().to_lower()
	if tab_norm == "eras" and sort_norm == "":
		sort_norm = "newest"
	var locale: String = _resolve_locale(opts)

	if not (tab_norm in LEDGER_TABS):
		return {
			"ok": false,
			"error": "unknown_tab",
			"tab": tab_norm,
			"items": [],
			"total": 0,
			"page": page,
			"page_size": page_size,
			"total_pages": 0,
			"has_more": false,
			"query": raw_query,
			"filter": filter_raw,
			"sort": sort_norm,
			"locale": locale,
			"min_year": 1200,
			"max_year": 1200,
			"year_histogram": [],
			"era_chapters": [],
		}

	if s == null or s.get("db") == null:
		return {
			"ok": true,
			"tab": tab_norm,
			"items": [],
			"total": 0,
			"page": page,
			"page_size": page_size,
			"total_pages": 0,
			"has_more": false,
			"query": raw_query,
			"filter": filter_raw,
			"sort": sort_norm,
			"locale": locale,
			"min_year": 1200,
			"max_year": 1200,
			"year_histogram": [],
			"era_chapters": [],
		}

	var db: WorldDB = s.get("db") as WorldDB
	if db == null:
		return {
			"ok": true,
			"tab": tab_norm,
			"items": [],
			"total": 0,
			"page": page,
			"page_size": page_size,
			"total_pages": 0,
			"has_more": false,
			"query": raw_query,
			"filter": filter_raw,
			"sort": sort_norm,
			"locale": locale,
			"min_year": 1200,
			"max_year": 1200,
			"year_histogram": [],
			"era_chapters": [],
		}

	var mode: String = _session_mode(s)
	var omniscient: bool = _is_observer_or_detached(s)
	var rev: int = _state_revision(s)
	var fog_sig: String = _fog_freshness_sig(s, db, omniscient)
	var fresh_sig: String = _db_freshness_sig(db, "") + "|" + fog_sig
	var cache_key: String = _build_cache_key(
		rev,
		mode,
		"ledgers",
		tab_norm,
		norm_query,
		filter_sig,
		sort_norm,
		page,
		page_size,
		locale,
		fresh_sig
	)
	var cached: Variant = _cache_get(s, cache_key)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)

	var gd: GameData = s.get("gd") as GameData
	var is_en: bool = locale.begins_with("en")
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var base_bundle: Dictionary = _memoized_ledger_base(
		s, db, gd, led, tab_norm, is_en, locale, omniscient, rev, fresh_sig, opts
	)
	var base_rows: Array = base_bundle["rows"] as Array
	var rows: Array = []

	match tab_norm:
		"eras":
			rows = _filter_sort_eras_rows(
				s, db, base_rows, norm_query, filter_raw, exact_event_id, sort_norm, is_en, omniscient, opts, locale
			)
		"wars":
			rows = _filter_sort_wars_rows(base_rows, norm_query, filter_raw, exact_event_id, sort_norm)
		"dynasties":
			rows = _filter_sort_dynasties_rows(base_rows, norm_query, filter_raw, sort_norm)
		"artifacts":
			rows = _filter_sort_artifacts_rows(base_rows, norm_query, filter_raw, exact_event_id, sort_norm)

	var total: int = rows.size()
	var total_pages: int = int(ceili(float(total) / float(page_size))) if total > 0 else 0
	var start_idx: int = (page - 1) * page_size
	var end_idx: int = mini(total, start_idx + page_size)
	var page_items: Array = []
	if start_idx < total:
		for i in range(start_idx, end_idx):
			var item_v: Variant = rows[i]
			page_items.append((item_v as Dictionary).duplicate(true) if item_v is Dictionary else item_v)
	var has_more: bool = (start_idx + page_items.size()) < total

	var out := {
		"ok": true,
		"tab": tab_norm,
		"items": page_items,
		"total": total,
		"page": page,
		"page_size": page_size,
		"total_pages": total_pages,
		"has_more": has_more,
		"query": raw_query,
		"filter": filter_raw.duplicate(true) if filter_raw is Dictionary else filter_raw,
		"sort": sort_norm,
		"locale": locale,
		"min_year": int(base_bundle.get("min_year", 1200)),
		"max_year": int(base_bundle.get("max_year", 1200)),
		"year_histogram": (base_bundle.get("year_histogram", []) as Array).duplicate(true),
		"era_chapters": (base_bundle.get("era_chapters", []) as Array).duplicate(true),
	}

	_cache_put(s, cache_key, out)
	return out.duplicate(true)


# --- Bounded Ephemeral Cache (Session-Scoped, Zero `static var`) ------------------


static func _chronicle_cache_dict(s: Object) -> Dictionary:
	if s == null:
		return {}
	if s.has_method(&"cache_get") and s.has_method(&"cache_put"):
		var existing: Variant = s.call(&"cache_get", "_chronicle_cache", null)
		if existing is Dictionary:
			return existing as Dictionary
		var fresh: Dictionary = {}
		s.call(&"cache_put", "_chronicle_cache", fresh)
		return fresh
	var rc_v: Variant = s.get("_read_cache")
	if rc_v is Dictionary:
		var rc: Dictionary = rc_v as Dictionary
		var existing2: Variant = rc.get("_chronicle_cache", null)
		if existing2 is Dictionary:
			return existing2 as Dictionary
		var fresh2: Dictionary = {}
		rc["_chronicle_cache"] = fresh2
		return fresh2
	return {}


static func _cache_get(s: Object, key: String) -> Variant:
	var store: Dictionary = _chronicle_cache_dict(s)
	return store.get(key, null)


static func _cache_put(s: Object, key: String, value: Dictionary) -> void:
	var store: Dictionary = _chronicle_cache_dict(s)
	if store.is_empty() and s == null:
		return
	while not store.has(key) and store.size() >= MAX_CACHE_ENTRIES:
		var oldest: Variant = store.keys()[0]
		store.erase(oldest)
	store[key] = value.duplicate(true)


static func _build_cache_key(
	rev: int,
	mode: String,
	subject: String,
	tab: String,
	norm_query: String,
	filter_sig: String,
	sort_norm: String,
	page: int,
	page_size: int,
	locale: String,
	freshness_sig: String
) -> String:
	return "%d|%s|%s|%s|%s|%s|%s|%d|%d|%s|%s" % [
		rev, mode, subject, tab, norm_query, filter_sig, sort_norm, page, page_size, locale, freshness_sig
	]


static func _db_freshness_sig(db: WorldDB, pid: String) -> String:
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var lseq: int = int(led.get("next_seq", 0))
	var w_wars: Dictionary = db.peek_record("world", _WorldLedgers.WARS_WORLD_ID)
	var w_wars_n: int = Array(w_wars.get("wars", [])).size() if not w_wars.is_empty() else 0
	var w_eras: Dictionary = db.peek_record("world", _WorldLedgers.LIVING_ERAS_WORLD_ID)
	var w_eras_n: int = Dictionary(w_eras.get("fired", {})).size() if not w_eras.is_empty() else 0
	var ev_n: int = db.count("events")
	var tie_n: int = db.count("ties")
	var obs_arch_n: int = _observer_archived_count_ro(db, pid)
	if pid != "":
		var p: Dictionary = db.peek_record("people", pid)
		var alive_i: int = 1 if bool(p.get("alive", true)) else 0
		var r_i: int = int(p.get("realm_index", 0))
		var ll_n: int = Array(p.get("life_ledger", [])).size() if p.get("life_ledger") is Array else 0
		return "%d:%d:%d:%d:%d:%d:%d:%d:%d" % [lseq, ev_n, tie_n, w_wars_n, w_eras_n, alive_i, r_i, obs_arch_n, ll_n]
	return "%d:%d:%d:%d:%d:%d" % [lseq, ev_n, tie_n, w_wars_n, w_eras_n, obs_arch_n]


static func _observer_archived_count_ro(db: WorldDB, pid: String) -> int:
	var obs_v: Variant = db.table_view("world").get(GameSession.OBSERVER_STATE_RECORD_ID, null)
	if not (obs_v is Dictionary):
		return 0
	var arch_v: Variant = (obs_v as Dictionary).get("archived_events", null)
	if arch_v is Array:
		return (arch_v as Array).size()
	if arch_v is Dictionary:
		var arch_d: Dictionary = arch_v as Dictionary
		var cnt: int = arch_d.size()
		if pid != "" and arch_d.has(pid):
			var bucket_v: Variant = arch_d.get(pid, null)
			if bucket_v is Array:
				cnt += (bucket_v as Array).size() * 1000
			elif bucket_v is Dictionary:
				cnt += (bucket_v as Dictionary).size() * 1000
		return cnt
	return 0


# --- Biography Builders -----------------------------------------------------------


static func _empty_biography(
	pid: String, page: int, page_size: int, raw_query: String, filter_raw: Variant, sort_norm: String, locale: String
) -> Dictionary:
	return {
		"found": false,
		"person_id": pid,
		"name": "",
		"alive": false,
		"epitaph": {},
		"lineage": {
			"parents": [],
			"grandparents": [],
			"children": [],
			"grandchildren": [],
			"master": {},
			"grandmaster": {},
			"disciples": [],
			"granddisciples": [],
		},
		"ties": [],
		"total_ties": 0,
		"realm_chapters": [],
		"events": [],
		"total_events": 0,
		"page": page,
		"page_size": page_size,
		"total_pages": 0,
		"has_more": false,
		"agency": {},
		"query": raw_query,
		"filter": filter_raw.duplicate(true) if filter_raw is Dictionary else filter_raw,
		"sort": sort_norm,
		"locale": locale,
	}


static func _collect_person_events(db: WorldDB, pid: String) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var ev_idx: Dictionary = db.event_index_view()
	var ids_v: Variant = ev_idx.get(pid, null)
	if ids_v is Array:
		for raw_eid in ids_v as Array:
			var eid: String = str(raw_eid)
			if eid == "" or seen.has(eid):
				continue
			seen[eid] = true
			var ev: Dictionary = db.peek_record("events", eid)
			if not ev.is_empty():
				out.append(ev)

	# Merge observer-only archived events stored in `world:w_observer_state["archived_events"]`
	# (read-only deep copy, deduplicated by event_id) so watched-NPC biographies stay complete
	# without retaining watched events in the live simulation `events` table (ADR-0002).
	_append_observer_archived_events(db, pid, seen, out)

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a.get("year", 0))
		var yb: int = int(b.get("year", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(a.get("season", 0))
		var sb: int = int(b.get("season", 0))
		if sa != sb:
			return sa < sb
		return _event_id_num(str(a.get("id", ""))) < _event_id_num(str(b.get("id", "")))
	)
	return out


static func _append_observer_archived_events(
	db: WorldDB, pid: String, seen: Dictionary, out: Array
) -> void:
	if db == null or pid == "":
		return
	var obs_v: Variant = db.table_view("world").get(GameSession.OBSERVER_STATE_RECORD_ID, null)
	if not (obs_v is Dictionary):
		return
	var arch_v: Variant = (obs_v as Dictionary).get("archived_events", null)
	if arch_v == null:
		return

	var candidates: Array = []
	if arch_v is Array:
		candidates = arch_v as Array
	elif arch_v is Dictionary:
		var arch_d: Dictionary = arch_v as Dictionary
		if arch_d.has(pid) and (arch_d[pid] is Array or (arch_d[pid] is Dictionary and not (arch_d[pid] as Dictionary).has("type"))):
			var bucket_v: Variant = arch_d[pid]
			if bucket_v is Array:
				candidates = bucket_v as Array
			elif bucket_v is Dictionary:
				candidates = (bucket_v as Dictionary).values()
		else:
			for raw_k in arch_d:
				var entry_v: Variant = arch_d[raw_k]
				if entry_v is Dictionary:
					var ed: Dictionary = entry_v as Dictionary
					if ed.has("type") or ed.has("people") or ed.has("year"):
						candidates.append(ed)
					else:
						for sub_v in ed.values():
							if sub_v is Dictionary:
								candidates.append(sub_v)
				elif entry_v is Array:
					for sub_a in entry_v as Array:
						if sub_a is Dictionary:
							candidates.append(sub_a)

	for raw_ev in candidates:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if not _event_mentions_person(ev, pid):
			continue
		var eid: String = str(ev.get("id", ev.get("event_id", ""))).strip_edges()
		if eid != "":
			if seen.has(eid):
				continue
			seen[eid] = true
		var copy_ev: Dictionary = ev.duplicate(true)
		if eid != "" and not copy_ev.has("id"):
			copy_ev["id"] = eid
		out.append(copy_ev)


static func _event_mentions_person(ev: Dictionary, pid: String) -> bool:
	if pid == "":
		return false
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array:
		for raw_p in ppl_v as Array:
			if str(raw_p) == pid:
				return true
	var data_v: Variant = ev.get("data", null)
	if data_v is Dictionary:
		var d: Dictionary = data_v as Dictionary
		for k in ["person_id", "a", "b", "winner", "winner_id", "loser", "loser_id", "actor_id", "target_id", "founder_id", "lead_a", "lead_b", "protege_id", "survivor_id", "fallen_id"]:
			if str(d.get(k, "")) == pid:
				return true
	return false


static func _extract_event_realm(ev_type: String, ev_data: Dictionary) -> int:
	if not _BREAKTHROUGH_EVENT_TYPES.has(ev_type):
		if not (ev_type == "divine_intervention" and str(ev_data.get("op", "")) == "advance_realm"):
			return -1
	if ev_data.has("realm_index") and ev_data.get("realm_index") != null:
		return int(ev_data.get("realm_index", -1))
	if ev_data.has("realm") and ev_data.get("realm") != null:
		return int(ev_data.get("realm", -1))
	if ev_data.has("to_realm") and ev_data.get("to_realm") != null:
		return int(ev_data.get("to_realm", -1))
	var refs: Variant = ev_data.get("refs", null)
	if refs is Dictionary and (refs as Dictionary).has("realm_index"):
		return int((refs as Dictionary).get("realm_index", -1))
	var tparams: Variant = ev_data.get("text_params", null)
	if tparams is Dictionary and (tparams as Dictionary).has("realm_index"):
		return int((tparams as Dictionary).get("realm_index", -1))
	return -1


static func _classify_life_chapter(ev_type: String, ev_data: Dictionary, pid: String, cur_realm: int) -> String:
	if _DEATH_EVENT_TYPES.has(ev_type):
		return "fall"
	if ev_type == "tick_duel_kill":
		var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
		var loser_id: String = str(ev_data.get("loser_id", refs.get("b", "")))
		if loser_id == pid:
			return "fall"
		return "rise"
	if (
		ev_type.begins_with("sect_")
		or ev_type.begins_with("vassal_")
		or ev_type in ["tick_succession", "headship", "appointment", "expulsion", "rebellion_crushed"]
	):
		return "sect"
	if (
		ev_type.begins_with("tie_")
		or ev_type in ["dao_lu", "tick_npc_marriage", "cast_courtship", "marriage", "birth", "oath"]
	):
		return "bonds"
	if (
		_BREAKTHROUGH_EVENT_TYPES.has(ev_type)
		or ev_type.find("duel") >= 0
		or ev_type.begins_with("artifact_")
		or ev_type.begins_with("arc_")
		or ev_type.begins_with("evergreen_")
		or ev_type in ["tournament", "divine_intervention", "tribulation", "item_found", "item_made"]
	):
		return "rise"
	if cur_realm >= 1:
		return "rise"
	return "youth"


static func _chapter_label(chapter_id: String, is_en: bool) -> String:
	var rec: Variant = _CHAPTER_LABELS.get(chapter_id, null)
	if rec is Dictionary:
		return str((rec as Dictionary).get("en" if is_en else "vi", chapter_id))
	return chapter_id.capitalize()


static func _build_realm_chapters(events: Array, is_en: bool) -> Array:
	var by_id: Dictionary = {}
	var order: Array = []
	for ev_v in events:
		var ev: Dictionary = ev_v as Dictionary
		var cid: String = str(ev.get("chapter", "youth"))
		if not by_id.has(cid):
			by_id[cid] = {
				"chapter_id": cid,
				"label": _chapter_label(cid, is_en),
				"start_year": int(ev.get("year", 0)),
				"end_year": int(ev.get("year", 0)),
				"event_count": 0,
				"event_ids": [],
			}
			order.append(cid)
		var ch: Dictionary = by_id[cid] as Dictionary
		var y: int = int(ev.get("year", 0))
		ch["start_year"] = mini(int(ch["start_year"]), y)
		ch["end_year"] = maxi(int(ch["end_year"]), y)
		ch["event_count"] = int(ch["event_count"]) + 1
		(ch["event_ids"] as Array).append(str(ev.get("id", "")))
	var out: Array = []
	for cid in order:
		out.append((by_id[cid] as Dictionary).duplicate(true))
	return out


static func _l10n_provider_ro() -> Object:
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"t"):
			return inst as Object
	return null


static func _storyteller_preset_label(provider: Object, preset_id: String, is_en: bool) -> String:
	var pid: String = preset_id.strip_edges().to_lower()
	if pid == "":
		return ""
	if provider != null and provider.has_method(&"resolve_optional_data"):
		var hit: String = str(provider.call(&"resolve_optional_data", "observer_mode", "preset_" + pid, "name")).strip_edges()
		if hit != "" and not hit.begins_with("[MISSING:"):
			return hit
	const PRESET_FB := {
		"standard": {"en": "Standard", "vi": "Chuẩn Mực"},
		"peaceful_dao": {"en": "Peaceful Dao", "vi": "Thái Bình Đạo"},
		"turbulent_jianghu": {"en": "Turbulent Jianghu", "vi": "Giang Hồ Loạn Thế"},
		"cataclysmic_chaos": {"en": "Cataclysmic Chaos", "vi": "Đại Kiếp Hỗn Loạn"},
		"custom": {"en": "Custom", "vi": "Tùy Chỉnh"},
	}
	var entry: Variant = PRESET_FB.get(pid, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", pid))
	return preset_id


static func _loc_try(provider: Object, key: String, params: Dictionary = {}, is_en: bool = true) -> String:
	if provider == null or key == "":
		return ""
	var eff_key: String = key
	var eff_params: Dictionary = params
	if key == "history.divine_set_storyteller_rules" and params.has("preset"):
		var raw_p: String = str(params.get("preset", "")).strip_edges()
		if raw_p != "":
			var loc_p: String = _storyteller_preset_label(provider, raw_p, is_en)
			if loc_p != "" and loc_p != raw_p:
				eff_params = params.duplicate()
				eff_params["preset"] = loc_p
	elif key == "history.tie_end" or key == "history.tie_end_part":
		eff_params = params.duplicate()
		if eff_params.has("reason"):
			var raw_r: String = str(eff_params.get("reason", "")).strip_edges()
			if raw_r != "":
				if key == "history.tie_end":
					var spec_k: String = "history.tie_end." + raw_r.to_lower()
					if provider.has_method(&"has_key") and bool(provider.call(&"has_key", spec_k)):
						eff_key = spec_k
				eff_params["reason"] = GameQuery._localize_tie_end_reason_ro(provider, raw_r, is_en)
		if eff_params.has("part"):
			var raw_pt: String = str(eff_params.get("part", "")).strip_edges()
			if raw_pt != "":
				eff_params["part"] = GameQuery._localize_tie_part_ro(provider, raw_pt, is_en)
	if provider.has_method(&"has_key"):
		if bool(provider.call(&"has_key", eff_key)):
			var hit_k: String = str(provider.call(&"t", eff_key, eff_params))
			if not hit_k.is_empty() and hit_k != eff_key and not hit_k.begins_with("[MISSING:"):
				return hit_k
		if eff_key.begins_with("history."):
			var backing_loc: String = "en" if is_en else "vi"
			var wg_tpl: String = _lookup_overlay_field_ro(provider, "world_generation", eff_key, "text", backing_loc)
			if wg_tpl.is_empty():
				wg_tpl = _lookup_overlay_field_ro(provider, "world_generation", eff_key.trim_prefix("history."), "text", backing_loc)
			if not wg_tpl.is_empty():
				return ProseComposer._substitute_once(wg_tpl, eff_params)
		return ""
	var hit: String = str(provider.call(&"t", eff_key, eff_params))
	if hit.is_empty() or hit == eff_key or hit.begins_with("[MISSING:"):
		return ""
	return hit


static func _fallback_tie_or_artifact_text(
	ev_type: String,
	ev_data: Dictionary,
	tp: Dictionary,
	is_en: bool,
	locale: String = "",
	db: WorldDB = null
) -> String:
	if ev_type == "tie_end":
		var an: String = str(tp.get("a_name", tp.get("a", ""))).strip_edges()
		var bn: String = str(tp.get("b_name", tp.get("b", ""))).strip_edges()
		if an == "" or bn == "":
			return ""
		var prov: Object = _l10n_provider_ro()
		var rsn: String = GameQuery._localize_tie_end_reason_ro(prov, str(tp.get("reason", ev_data.get("reason", ""))), is_en)
		var pt: String = GameQuery._localize_tie_part_ro(prov, str(tp.get("part", ev_data.get("part", ""))), is_en)
		if pt != "":
			return (
				"The bond (%s) between %s and %s ended (%s)." % [pt, an, bn, rsn]
				if is_en
				else "Mối nhân duyên (%s) giữa %s và %s đã kết thúc (%s)." % [pt, an, bn, rsn]
			)
		return (
			"All ties between %s and %s ended (%s)." % [an, bn, rsn]
			if is_en
			else "Mọi nhân duyên giữa %s và %s đã chấm dứt (%s)." % [an, bn, rsn]
		)
	if ev_type.begins_with("artifact_"):
		return GameQuery._format_artifact_event_fallback_ro(ev_type, ev_data, tp, is_en, locale, db)
	return ""


static func _divine_op_display_label(op_s: String, is_en: bool, provider: Object) -> String:
	var hit: String = _loc_try(provider, "ui.god.op." + op_s, {}, is_en)
	if hit != "":
		return hit
	const LABELS := {
		"grant_stones": {"en": "Bestow Spirit Stones", "vi": "Ban Linh Thạch"},
		"drain_stones": {"en": "Reclaim Spirit Stones", "vi": "Thu Hồi Linh Thạch"},
		"spawn_item": {"en": "Bestow Artifact", "vi": "Ban Bảo Vật"},
		"transfer_artifact": {"en": "Transfer Artifact", "vi": "Chuyển Giao Pháp Bảo"},
		"advance_realm": {"en": "Elevate Realm", "vi": "Điểm Hóa Cảnh Giới"},
		"grant_technique": {"en": "Bestow Technique", "vi": "Truyền Thụ Công Pháp"},
		"restore_vitality": {"en": "Restore Vitality", "vi": "Phục Hồi Khí Huyết"},
		"adjust_lifespan": {"en": "Alter Lifespan", "vi": "Điều Chỉnh Thọ Nguyên"},
		"edit_trait": {"en": "Reshape Fate Trait", "vi": "Cải Biến Mệnh Cách"},
		"trigger_tribulation": {"en": "Summon Heavenly Tribulation", "vi": "Giáng Thiên Kiếp"},
		"trigger_event": {"en": "Weave Fated Event", "vi": "Giáng Cơ Duyên"},
		"trigger_arc": {"en": "Seed Karmic Arc", "vi": "Dệt Nhân Quả"},
		"edit_tie": {"en": "Weave Bond", "vi": "Dệt Nhân Duyên"},
		"relocate_npc": {"en": "Relocate Cultivator", "vi": "Na Di Tu Sĩ"},
		"force_duel": {"en": "Decree Duel", "vi": "Định Đoạt Quyết Đấu"},
		"trigger_world_cycle": {"en": "Trigger World Cycle", "vi": "Khởi Động Thiên Cơ"},
		"shift_land_qi": {"en": "Shift Land Spirit Qi", "vi": "Cải Biến Linh Mạch"},
		"edit_sect_politics": {"en": "Decree Sect Politics", "vi": "Can Thiệp Chính Sự Tông Môn"},
		"edit_sect_treasury": {"en": "Alter Sect Treasury", "vi": "Điều Chỉnh Tông Khố"},
		"set_storyteller_rules": {"en": "Storyteller World Rules", "vi": "Quy Tắc Thiên Đạo"},
		"create_cultivator": {"en": "Forge Cultivator", "vi": "Tạo Tu Sĩ"},
		"drop_relic_lure": {"en": "Drop Relic Lure", "vi": "Thả Mồi Cổ Bảo"},
		"found_sect": {"en": "Found Sect", "vi": "Khai Sơn Lập Phái"},
		"shatter_sect": {"en": "Shatter Sect", "vi": "Phá Diệt Tông Môn"},
		"bless_bloodline": {"en": "Bless Bloodline", "vi": "Chúc Phúc Huyết Mạch"},
	}
	var entry: Variant = LABELS.get(op_s, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", op_s))
	return "Divine Decree" if is_en else "Thiên Đạo Sắc Lệnh"


static func _normalize_divine_params(params: Dictionary, is_en: bool, provider: Object) -> Dictionary:
	if not params.has("action") and not params.has("action_id"):
		return params
	var out: Dictionary = params.duplicate(true)
	var raw_act: String = str(out.get("action_id", out.get("action", ""))).strip_edges().to_lower()
	const ACTION_LABELS := {
		"set_relation": {"en": "Diplomatic Shift", "vi": "Đổi Quan Hệ"},
		"force_succession": {"en": "Forced Succession", "vi": "Thay Đổi Chưởng Môn"},
		"force_rebellion": {"en": "Incited Rebellion", "vi": "Khơi Mào Phản Loạn"},
		"set_vassal_loyalty": {"en": "Vassal Loyalty Decree", "vi": "Điều Chỉnh Trung Thành"},
	}
	if ACTION_LABELS.has(raw_act):
		var akey: String = str(out.get("action_key", "ui.god_mode.action." + raw_act)).strip_edges()
		var hit: String = _loc_try(provider, akey, {})
		out["action"] = hit if hit != "" else str((ACTION_LABELS[raw_act] as Dictionary).get("en" if is_en else "vi", raw_act))
	return out


static func _divine_breadcrumb_text(db: WorldDB, iv: Dictionary, cause_ref: String, is_en: bool) -> String:
	var provider: Object = _l10n_provider_ro()
	var op_s: String = str(iv.get("op", "")).strip_edges()
	var skey: String = str(iv.get("summary_key", "")).strip_edges()
	var sparams_raw: Dictionary = (
		(iv.get("summary_params") as Dictionary)
		if iv.get("summary_params") is Dictionary
		else {}
	)
	var sparams: Dictionary = _normalize_divine_params(sparams_raw, is_en, provider)
	var localized: String = _loc_try(provider, skey, sparams, is_en)
	if localized != "":
		return localized
	var explicit_sum: String = str(iv.get("summary", "")).strip_edges()
	if explicit_sum != "" and explicit_sum != op_s and explicit_sum != cause_ref:
		return explicit_sum
	var label: String = _divine_op_display_label(op_s, is_en, provider)
	var tname: String = str(iv.get("target_name", "")).strip_edges()
	if tname == "":
		tname = str(sparams.get("name", sparams.get("person", sparams.get("sect", sparams.get("place", ""))))).strip_edges()
	if tname == "" and db != null:
		var tid: String = str(iv.get("target_id", "")).strip_edges()
		if tid == "":
			var tgts: Array = Array(iv.get("targets", []))
			if not tgts.is_empty():
				tid = str(tgts[0]).strip_edges()
		if tid != "":
			for tbl in ["people", "sects", "places"]:
				var rec_v: Variant = db.table_view(tbl).get(tid, null)
				if rec_v is Dictionary and str((rec_v as Dictionary).get("name", "")) != "":
					tname = str((rec_v as Dictionary).get("name", ""))
					break
	if tname != "":
		return "%s — %s" % [label, tname]
	return label


static func _resolve_cause_breadcrumb(db: WorldDB, cause_ref: String, is_en: bool) -> Dictionary:
	if db == null or cause_ref == "":
		return {}
	# Direct WorldDB event id match (e.g. "e12").
	var ev: Dictionary = db.peek_record("events", cause_ref)
	if not ev.is_empty():
		var evd: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		if ProseComposer.has_composer_payload(ev):
			var prov_bc: Object = _l10n_provider_ro()
			var loc_ov_bc: String = ""
			if prov_bc == null:
				loc_ov_bc = "en" if is_en else ""
			var composed_bc: String = ProseComposer.compose_event(prov_bc, ev, db, loc_ov_bc)
			if composed_bc != "":
				return {
					"kind": "event",
					"ref_id": cause_ref,
					"year": int(ev.get("year", 0)),
					"season": int(ev.get("season", 0)),
					"type": str(ev.get("type", "")),
					"text": composed_bc,
				}
		var t_vi: String = str(ev.get("text", ""))
		var t_en: String = str(evd.get("text_en", ""))
		if is_en and t_en == "":
			var tk: String = str(evd.get("text_key", evd.get("text_id", ev.get("text_key", "")))).strip_edges()
			var tp_raw: Dictionary = (
				(evd.get("text_params") as Dictionary)
				if evd.get("text_params") is Dictionary
				else ((ev.get("text_params") as Dictionary) if ev.get("text_params") is Dictionary else {})
			)
			var prov_cb: Object = _l10n_provider_ro()
			var tp: Dictionary = _normalize_divine_params(tp_raw, is_en, prov_cb).duplicate(true)
			if not tp.has("war_ordinal") or str(tp.get("war_ordinal", "")).strip_edges() == "":
				var wo_v: Variant = evd.get("war_ordinal", ev.get("war_ordinal", evd.get("war_num", 0)))
				var wo_i: int = int(wo_v) if str(wo_v).strip_edges().is_valid_int() else 0
				if wo_i <= 0 and (tk.to_lower().contains("war") or str(ev.get("type", "")).to_lower().contains("war")):
					wo_i = 1
				if wo_i > 0:
					tp["war_ordinal"] = wo_i
			if (not tp.has("goal") or str(tp.get("goal", "")).strip_edges() == "") and evd.has("goal"):
				var raw_g: Variant = evd.get("goal", null)
				if raw_g is Dictionary:
					var gn: String = str((raw_g as Dictionary).get("name", "")).strip_edges()
					if gn != "":
						tp["goal"] = gn
				elif raw_g != null and str(raw_g).strip_edges() != "":
					tp["goal"] = str(raw_g).strip_edges()
			var loc_ev: String = _loc_try(prov_cb, tk, tp, is_en)
			if loc_ev != "":
				t_en = loc_ev
		var bc_text: String = t_en if (is_en and t_en != "") else t_vi
		if is_en and bc_text != "":
			bc_text = ProseComposer.localize_inline_vi_terms_en(
				ProseComposer.localize_inline_vi_places_en(localize_inline_vi_realms_en(bc_text))
			)
		return {
			"kind": "event",
			"ref_id": cause_ref,
			"year": int(ev.get("year", 0)),
			"season": int(ev.get("season", 0)),
			"type": str(ev.get("type", "")),
			"text": bc_text,
		}
	# Check divine intervention log inside w_observer_state.
	var obs: Dictionary = db.peek_record("world", "w_observer_state")
	if not obs.is_empty():
		for raw_iv in Array(obs.get("intervention_log", [])):
			if raw_iv is Dictionary and str((raw_iv as Dictionary).get("intervention_id", "")) == cause_ref:
				var iv: Dictionary = raw_iv as Dictionary
				var op_s: String = str(iv.get("op", ""))
				return {
					"kind": "divine_intervention",
					"ref_id": cause_ref,
					"year": int(iv.get("year", 0)),
					"season": int(iv.get("season", 0)),
					"op": op_s,
					"op_label": _divine_op_display_label(op_s, is_en, _l10n_provider_ro()),
					"text": _divine_breadcrumb_text(db, iv, cause_ref, is_en),
				}
	# Fallback opaque reference (e.g. authored history id "C005" or arc id).
	return {
		"kind": "reference",
		"ref_id": cause_ref,
		"text": cause_ref,
	}


static func _matches_bio_filter(row: Dictionary, filter_raw: Variant) -> bool:
	if filter_raw == null:
		return true
	if filter_raw is String:
		var fs: String = (filter_raw as String).strip_edges().to_lower()
		if fs == "" or fs == "all":
			return true
		if fs == "divine":
			return bool(row.get("divine", false))
		return str(row.get("chapter", "")).to_lower() == fs or str(row.get("type", "")).to_lower() == fs
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var ch: String = str(fd.get("chapter", "")).strip_edges().to_lower()
		if ch != "" and ch != "all" and str(row.get("chapter", "")).to_lower() != ch:
			return false
		var tp: String = str(fd.get("type", "")).strip_edges().to_lower()
		if tp != "" and str(row.get("type", "")).to_lower() != tp:
			return false
		if bool(fd.get("divine_only", false)) and not bool(row.get("divine", false)):
			return false
		if fd.has("min_year") and int(row.get("year", 0)) < int(fd.get("min_year", 0)):
			return false
		if fd.has("max_year") and int(row.get("year", 0)) > int(fd.get("max_year", 999999)):
			return false
	return true


static func _matches_bio_query(db: WorldDB, row: Dictionary, norm_query: String) -> bool:
	var fields: Array = [
		str(row.get("text", "")),
		str(row.get("text_vi", "")),
		str(row.get("text_en", "")),
		str(row.get("type", "")),
		str(row.get("chapter", "")),
		str(row.get("chapter_label", "")),
		str(row.get("cause_ref", "")),
	]
	for f in fields:
		if TextNorm.fold(str(f)).contains(norm_query):
			return true
	for pid_v in Array(row.get("people", [])):
		var p: Dictionary = db.peek_record("people", str(pid_v))
		if not p.is_empty() and TextNorm.fold(str(p.get("name", ""))).contains(norm_query):
			return true
	for pl_v in Array(row.get("places", [])):
		var pl: Dictionary = db.peek_record("places", str(pl_v))
		if not pl.is_empty() and TextNorm.fold(str(pl.get("name", ""))).contains(norm_query):
			return true
	return false


static func _collect_all_ties(db: WorldDB, gd: GameData, pid: String, player_id: String, is_en: bool = false) -> Array:
	var out: Array = []
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var ta: String = str(t.get("a", ""))
		var tb: String = str(t.get("b", ""))
		if ta != pid and tb != pid:
			continue
		var partner: String = tb if ta == pid else ta
		var kinds: Array = []
		var is_pinned: bool = false
		var pin_d: Dictionary = t.get("pin", {}) as Dictionary if t.get("pin") is Dictionary else {}
		for k in pin_d:
			var ks: String = str(k)
			if ks == "su_do":
				var master_id: String = str(pin_d.get("su_do", ""))
				kinds.append("master" if master_id == partner else "disciple")
				is_pinned = true
			elif bool(pin_d[k]) or str(pin_d[k]) != "":
				kinds.append(ks)
				is_pinned = true
		var feud_d: Dictionary = t.get("feud", {}) as Dictionary if t.get("feud") is Dictionary else {}
		if not feud_d.is_empty():
			kinds.append("feud")
			is_pinned = true
		var soft_d: Dictionary = t.get("soft", {}) as Dictionary if t.get("soft") is Dictionary else {}
		var strength: float = 0.0
		if not soft_d.is_empty():
			var sk: String = str(soft_d.get("kind", "")).strip_edges()
			if sk != "":
				kinds.append(sk)
			strength = float(soft_d.get("s", soft_d.get("strength", 0.0)))
		var debt_d: Dictionary = t.get("debt", {}) as Dictionary if t.get("debt") is Dictionary else {}
		if not debt_d.is_empty():
			kinds.append("debt")
		if kinds.is_empty():
			continue
		var prec: Dictionary = db.peek_record("people", partner)
		var prealm: int = int(prec.get("realm_index", 0)) if not prec.is_empty() else 0
		var pstage: int = int(prec.get("stage", 0)) if not prec.is_empty() else 0
		out.append({
			"tie_id": str(t.get("id", "")),
			"partner_id": partner,
			"partner": str(prec.get("name", partner)) if not prec.is_empty() else partner,
			"partner_alive": bool(prec.get("alive", false)) if not prec.is_empty() else false,
			"partner_realm_index": prealm,
			"partner_realm_label": _realm_label(gd, prealm, pstage, is_en),
			"kinds": kinds,
			"is_pinned": is_pinned,
			"strength": strength,
			"is_player_tie": player_id != "" and partner == player_id,
			"cause_event_id": str(t.get("cause_event_id", feud_d.get("cause_event_id", ""))),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ap: bool = bool(a.get("is_player_tie", false))
		var bp: bool = bool(b.get("is_player_tie", false))
		if ap != bp:
			return ap
		var apin: bool = bool(a.get("is_pinned", false))
		var bpin: bool = bool(b.get("is_pinned", false))
		if apin != bpin:
			return apin
		var astr: float = float(a.get("strength", 0.0))
		var bstr: float = float(b.get("strength", 0.0))
		if not is_equal_approx(astr, bstr):
			return astr > bstr
		return str(a.get("partner_id", "")) < str(b.get("partner_id", ""))
	)
	return out


static func _build_lineage_tree(db: WorldDB, gd: GameData, pid: String, p: Dictionary, is_en: bool = false) -> Dictionary:
	# 1. Blood lineage: parents -> grandparents; children -> grandchildren.
	var parent_ids: Array = _direct_parent_ids(p)
	var parents: Array = []
	var grandparent_ids: Array = []
	var gp_seen: Dictionary = {pid: true}
	for par_id in parent_ids:
		gp_seen[par_id] = true
		parents.append(_person_stub(db, gd, par_id, is_en))
		var par_rec: Dictionary = db.peek_record("people", par_id)
		if not par_rec.is_empty():
			for gp_id in _direct_parent_ids(par_rec):
				if not gp_seen.has(gp_id):
					gp_seen[gp_id] = true
					grandparent_ids.append(gp_id)
	var grandparents: Array = []
	for gp_id in grandparent_ids:
		grandparents.append(_person_stub(db, gd, gp_id, is_en))

	var child_ids: Array = _direct_child_ids(db, pid, p)
	var children: Array = []
	var grandchild_ids: Array = []
	var gc_seen: Dictionary = {pid: true}
	for ch_id in child_ids:
		gc_seen[ch_id] = true
		children.append(_person_stub(db, gd, ch_id, is_en))
		var ch_rec: Dictionary = db.peek_record("people", ch_id)
		if not ch_rec.is_empty():
			for gc_id in _direct_child_ids(db, ch_id, ch_rec):
				if not gc_seen.has(gc_id):
					gc_seen[gc_id] = true
					grandchild_ids.append(gc_id)
	var grandchildren: Array = []
	for gc_id in grandchild_ids:
		grandchildren.append(_person_stub(db, gd, gc_id, is_en))

	# 2. Master / Disciple lineage (2 generations up & down).
	var master_id: String = _direct_master_id(db, pid, p)
	var master_stub: Dictionary = _person_stub(db, gd, master_id, is_en) if master_id != "" else {}
	var grandmaster_id: String = ""
	if master_id != "":
		var mrec: Dictionary = db.peek_record("people", master_id)
		if not mrec.is_empty():
			var cand_gm: String = _direct_master_id(db, master_id, mrec)
			if cand_gm != "" and cand_gm != pid and cand_gm != master_id:
				grandmaster_id = cand_gm
	var grandmaster_stub: Dictionary = _person_stub(db, gd, grandmaster_id, is_en) if grandmaster_id != "" else {}

	var disciple_ids: Array = _direct_disciple_ids(db, pid)
	var disciples: Array = []
	var gd_ids: Array = []
	var gd_seen: Dictionary = {pid: true}
	for d_id in disciple_ids:
		gd_seen[d_id] = true
		disciples.append(_person_stub(db, gd, d_id, is_en))
		for g_id in _direct_disciple_ids(db, d_id):
			if not gd_seen.has(g_id):
				gd_seen[g_id] = true
				gd_ids.append(g_id)
	var granddisciples: Array = []
	for g_id in gd_ids:
		granddisciples.append(_person_stub(db, gd, g_id, is_en))

	return {
		"parents": parents,
		"grandparents": grandparents,
		"children": children,
		"grandchildren": grandchildren,
		"master": master_stub,
		"grandmaster": grandmaster_stub,
		"disciples": disciples,
		"granddisciples": granddisciples,
	}


static func _direct_parent_ids(p: Dictionary) -> Array:
	var out: Array = []
	var pid: String = str(p.get("id", ""))
	for key in ["parent_id", "co_parent_id"]:
		var v: String = str(p.get(key, "")).strip_edges()
		if v != "" and v != pid and not out.has(v):
			out.append(v)
	out.sort()
	return out


static func _direct_child_ids(db: WorldDB, pid: String, p: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {pid: true}
	for cid_v in db.all_children_of(pid):
		var cid: String = str(cid_v).strip_edges()
		if cid != "" and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	for raw_c in Array(p.get("children", [])):
		var cid: String = str(raw_c).strip_edges()
		if cid != "" and not seen.has(cid) and db.has_record("people", cid):
			seen[cid] = true
			out.append(cid)
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var ta: String = str(t.get("a", ""))
		var tb: String = str(t.get("b", ""))
		var other: String = tb if ta == pid else ta
		if other == "" or seen.has(other):
			continue
		var orec: Dictionary = db.peek_record("people", other)
		if not orec.is_empty():
			if str(orec.get("parent_id", "")) == pid or str(orec.get("co_parent_id", "")) == pid:
				seen[other] = true
				out.append(other)
	out.sort()
	return out


static func _direct_master_id(db: WorldDB, pid: String, p: Dictionary) -> String:
	var mid: String = str(p.get("master_id", "")).strip_edges()
	if mid != "" and mid != pid:
		return mid
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var pin_d: Variant = t.get("pin", null)
		if pin_d is Dictionary and (pin_d as Dictionary).has("su_do"):
			var su_master: String = str((pin_d as Dictionary).get("su_do", "")).strip_edges()
			if su_master != "" and su_master != pid:
				return su_master
	return ""


static func _direct_disciple_ids(db: WorldDB, pid: String) -> Array:
	var out: Array = []
	var seen: Dictionary = {pid: true}
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var pin_d: Variant = t.get("pin", null)
		if pin_d is Dictionary and str((pin_d as Dictionary).get("su_do", "")) == pid:
			var ta: String = str(t.get("a", ""))
			var tb: String = str(t.get("b", ""))
			var disc: String = tb if ta == pid else ta
			if disc != "" and not seen.has(disc):
				seen[disc] = true
				out.append(disc)
	out.sort()
	return out


static func _person_stub(db: WorldDB, gd: GameData, pid: String, is_en: bool = false) -> Dictionary:
	var rec: Dictionary = db.peek_record("people", pid)
	if rec.is_empty():
		return {
			"id": pid,
			"name": pid,
			"alive": false,
			"sex": "",
			"gender": "",
			"realm": 0,
			"realm_index": 0,
			"realm_label": "",
			"role": "",
			"archetype": "",
			"cast_key": "",
			"is_special_cast": false,
			"sect_id": "",
			"sect_name": "",
		}
	var sid: String = str(rec.get("sect_id", ""))
	var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
	var ridx: int = int(rec.get("realm_index", 0))
	var stg: int = int(rec.get("stage", 0))
	var raw_gender: String = str(rec.get("gender", "")).strip_edges()
	var sex_s: String = str(rec.get("sex", "")).strip_edges().to_lower()
	if sex_s != "f" and sex_s != "m":
		var gen_lo: String = raw_gender.to_lower()
		if gen_lo == "female" or gen_lo == "f":
			sex_s = "f"
		elif gen_lo == "male" or gen_lo == "m":
			sex_s = "m"
		else:
			sex_s = ""
	var cast_k: String = str(rec.get("cast_key", "")).strip_edges()
	var is_special: bool = (not cast_k.is_empty()) or bool(rec.get("is_special_cast", false))
	var role_s: String = str(rec.get("role", rec.get("sect_rank", rec.get("authored_rank", "")))).strip_edges()
	var arch_s: String = str(rec.get("archetype", rec.get("archetype_id", ""))).strip_edges()
	var out: Dictionary = {
		"id": pid,
		"name": str(rec.get("name", pid)),
		"alive": bool(rec.get("alive", true)),
		"sex": sex_s,
		"gender": raw_gender,
		"realm": ridx,
		"realm_index": ridx,
		"realm_label": _realm_label(gd, ridx, stg, is_en),
		"role": role_s,
		"archetype": arch_s,
		"cast_key": cast_k,
		"is_special_cast": is_special,
		"sect_id": sid,
		"sect_key": str(srec.get("key", "")) if not srec.is_empty() else "",
		"sect_name": str(srec.get("name", "")) if not srec.is_empty() else "",
		"alignment": str(srec.get("alignment", rec.get("alignment", ""))) if not srec.is_empty() else str(rec.get("alignment", "")),
	}
	if rec.has("age"):
		out["age"] = float(rec.get("age", 0.0))
	var par_id: String = str(rec.get("parent_id", "")).strip_edges()
	if par_id != "":
		out["parent_id"] = par_id
	var copar_id: String = str(rec.get("co_parent_id", "")).strip_edges()
	if copar_id != "":
		out["co_parent_id"] = copar_id
	var mast_id: String = str(rec.get("master_id", "")).strip_edges()
	if mast_id != "":
		out["master_id"] = mast_id
	var pkey: String = str(rec.get("portrait_key", "")).strip_edges()
	if pkey != "":
		out["portrait_key"] = pkey
	if gd != null:
		var pf: Dictionary = _QCommon.portrait_fields(gd, rec, srec)
		if sex_s != "":
			pf["sex"] = sex_s
		out["portrait_fields"] = pf
	return out


## Deduplicates adjacent same-(year, season) `tick_succession` + `sect_succession` rows in a person's
## biography timeline (Cycle 3 C3-C): retains the richer `sect_succession` row and suppresses redundant
## same-season `tick_succession` or duplicate `sect_succession` stubs unless explicitly targeted by ID.
static func _prepend_pre_chronicle_spouse_anchors(
	db: WorldDB, gd: GameData, p: Dictionary, pid: String, enriched_events: Array, is_en: bool
) -> void:
	if enriched_events.is_empty():
		return
	var married_ids: Dictionary = {}
	var married_names: Dictionary = {}
	var anchored_keys: Dictionary = {}
	var anchors_to_prepend: Array = []
	var has_seen_any_marriage: bool = false
	var has_emitted_pre_era_anchor: bool = false
	var init_sp_id: String = str(p.get("initial_spouse_id", "")).strip_edges()

	for row_v in enriched_events:
		if not (row_v is Dictionary):
			continue
		var row: Dictionary = row_v as Dictionary
		var rtype: String = str(row.get("type", "")).strip_edges().to_lower()
		var rppl: Array = Array(row.get("people", []))
		var r_other_id: String = ""
		for rp in rppl:
			var rps: String = str(rp).strip_edges()
			if rps != "" and rps != pid:
				r_other_id = rps
				break

		var is_marriage_row: bool = rtype in ["marriage", "tick_npc_marriage", "dao_lu", "dao_lu_bond"]
		if not is_marriage_row and rtype in ["coloc_bond", "bond_formed", "tie_formed"]:
			var rtxt_l: String = str(row.get("text", "")).to_lower()
			if rtxt_l.contains("dao companion") or rtxt_l.contains("đạo lữ") or rtxt_l.contains("wed ") or rtxt_l.contains("married"):
				is_marriage_row = true
		if is_marriage_row:
			has_seen_any_marriage = true
			if r_other_id != "":
				married_ids[r_other_id] = true
				if db != null:
					var mrec: Dictionary = db.peek_record("people", r_other_id)
					var mnm: String = str(mrec.get("name", "")).strip_edges()
					if mnm != "":
						married_names[mnm.to_lower()] = true
			continue

		var is_widow_row: bool = rtype in ["widowed", "spouse_died"]
		if not is_widow_row:
			continue

		# Never stamp a synthetic Y1200 pre-era spouse anchor if an earlier marriage already
		# occurred in the chronicle or a pre-era spouse anchor was already emitted (Cycle 7c).
		if has_seen_any_marriage or has_emitted_pre_era_anchor:
			continue

		var sp_id: String = r_other_id
		if sp_id == "":
			sp_id = str(p.get("initial_spouse_id", p.get("late_spouse_id", ""))).strip_edges()
		if init_sp_id != "" and sp_id != "" and sp_id != init_sp_id:
			continue
		var sp_name: String = ""
		if sp_id != "" and db != null:
			var sprec: Dictionary = db.peek_record("people", sp_id)
			if not sprec.is_empty():
				sp_name = str(sprec.get("name", "")).strip_edges()
		if sp_name == "":
			sp_name = str(p.get("late_spouse_name", "")).strip_edges()
		if sp_id == "" and sp_name == "":
			continue
		if sp_id != "" and married_ids.has(sp_id):
			continue
		if sp_name != "" and married_names.has(sp_name.to_lower()):
			continue
		var akey: String = sp_id if sp_id != "" else sp_name.to_lower()
		if anchored_keys.has(akey):
			continue
		anchored_keys[akey] = true
		has_emitted_pre_era_anchor = true
		if sp_name == "":
			sp_name = sp_id

		var anchor_year: int = mini(1200, int(row.get("year", 1200)))
		var anchor_realm: int = maxi(0, int(row.get("realm_index", 0)))
		var anchor_actor: String = str(p.get("name", pid)).strip_edges()
		if anchor_actor == "":
			anchor_actor = pid
		var en_anchor: String = "%s began the chronicle wed to Dao companion %s." % [anchor_actor, sp_name]
		var vi_anchor: String = "%s mở đầu truyện ký khi đã kết đạo lữ cùng %s." % [anchor_actor, sp_name]
		anchors_to_prepend.append({
			"id": "anchor:spouse:%s:%s" % [pid, sp_id if sp_id != "" else "initial"],
			"year": anchor_year,
			"season": 0,
			"type": "marriage",
			"text": en_anchor if is_en else vi_anchor,
			"text_vi": vi_anchor,
			"text_en": en_anchor,
			"chapter": "bonds",
			"chapter_label": _chapter_label("bonds", is_en),
			"realm_index": anchor_realm,
			"realm_label": _realm_label(gd, anchor_realm, 0, is_en),
			"importance_tier": 2,
			"from_life_ledger": false,
			"people": [pid, sp_id] if (sp_id != "" and sp_id != pid) else [pid],
			"places": [],
			"items": [],
			"cause_ref": "",
			"cause_breadcrumb": {},
			"divine": false,
		})

	for idx in range(anchors_to_prepend.size() - 1, -1, -1):
		enriched_events.push_front(anchors_to_prepend[idx])


## Seeds the set of relationship partners already known to `pid` prior to the chronicle timeline
## (parents, master, disciples, children, initial/current spouse) so `coloc_bond` never reads as a
## "new friendship" with known kin/ties and pre-Y1200 spouse `tie_end` entries remain anchored.
static func _seed_known_bio_partners(db: WorldDB, p: Dictionary, pid: String) -> Dictionary:
	var known: Dictionary = {}
	for pk in ["initial_spouse_id", "spouse_id", "late_spouse_id", "parent_id", "co_parent_id", "master_id"]:
		var pv: String = str(p.get(pk, "")).strip_edges()
		if pv != "" and pv != pid:
			known[pv] = true
	for child_v in Array(p.get("children", [])):
		var cs: String = str(child_v).strip_edges()
		if cs != "" and cs != pid:
			known[cs] = true
	for ps_v in Array(p.get("past_spouses", [])):
		if ps_v is Dictionary:
			var psid: String = str((ps_v as Dictionary).get("id", (ps_v as Dictionary).get("person_id", ""))).strip_edges()
			if psid != "" and psid != pid:
				known[psid] = true
		else:
			var ps_s: String = str(ps_v).strip_edges()
			if ps_s != "" and ps_s != pid:
				known[ps_s] = true
	if db != null:
		for disc_id in _direct_disciple_ids(db, pid):
			var ds: String = str(disc_id).strip_edges()
			if ds != "" and ds != pid:
				known[ds] = true
	return known


## Returns `true` when [param ev] is a multi-sect pact/treaty chronicle event (e.g. `e139239`/`e181010`)
## where [param pid] is NOT an explicit singular actor and is NOT named in the event text.
static func _is_multi_sect_pact_without_actor(
	ev: Dictionary, pid: String, actor_name: String, is_en: bool
) -> bool:
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var sects_arr: Array = ev.get("sects", []) as Array if ev.get("sects") is Array else []
	if sects_arr.size() < 2 and ev_data.get("sects") is Array:
		sects_arr = ev_data["sects"] as Array
	var et_lo: String = str(ev.get("type", "")).strip_edges().to_lower()
	var is_multi_sect: bool = (sects_arr.size() >= 2) or (et_lo in ["scripted_world_event", "world_event"] and sects_arr.size() >= 2)
	if not is_multi_sect:
		return false
	for ak in ["actor_id", "target_id", "person_id", "a", "b", "winner_id", "loser_id", "founder_id", "lead_a", "lead_b", "protege_id", "survivor_id", "fallen_id"]:
		if str(ev_data.get(ak, "")).strip_edges() == pid:
			return false
	var pr_d: Dictionary = ev_data.get("prose", {}) as Dictionary if ev_data.get("prose") is Dictionary else {}
	if not pr_d.is_empty():
		var sl_d: Dictionary = pr_d.get("slots", {}) as Dictionary if pr_d.get("slots") is Dictionary else {}
		for sk in ["actor_id", "target_id", "founder_id", "lead_a", "lead_b"]:
			if str(sl_d.get(sk, "")).strip_edges() == pid:
				return false
		if not actor_name.is_empty():
			return false
	var txt_probe: String = str(ev_data.get("text_en", "")) if is_en else str(ev.get("text", ""))
	if txt_probe.is_empty():
		txt_probe = str(ev.get("text", "")) + " " + str(ev_data.get("text_en", ""))
	if actor_name != "" and txt_probe.contains(actor_name):
		return false
	return true


## Returns a read-only clone of [param ev] stamped with `renewed_bond = true` when rendering a
## friendship/relational bond beat involving a partner already present in [param known_partners].
static func _apply_renewed_bond_flag_ro(ev: Dictionary, other_id: String, known_partners: Dictionary) -> Dictionary:
	if other_id == "" or not known_partners.has(other_id):
		return ev
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var pr_v: Variant = ev_data.get("prose", null)
	if not (pr_v is Dictionary):
		return ev
	var pr: Dictionary = pr_v as Dictionary
	var cid: String = str(pr.get("comp_id", "")).strip_edges().to_lower()
	if cid != "coloc_bond" and cid != "bond_formed":
		return ev
	var sl: Dictionary = pr.get("slots", {}) as Dictionary if pr.get("slots") is Dictionary else {}
	var bk: String = str(sl.get("outcome", sl.get("tie_kind", sl.get("kind", "")))).strip_edges().to_lower()
	if not (bk in ["", "friend", "friendship"]):
		return ev
	var ev_copy: Dictionary = ev.duplicate(true)
	var d_copy: Dictionary = ev_copy["data"] as Dictionary
	var pr_copy: Dictionary = d_copy["prose"] as Dictionary
	var sl_copy: Dictionary = pr_copy.get("slots", {}) as Dictionary if pr_copy.get("slots") is Dictionary else {}
	sl_copy["renewed_bond"] = true
	pr_copy["slots"] = sl_copy
	return ev_copy


static func _dedupe_adjacent_succession_events(events: Array, exact_event_id: String = "") -> Array:
	if events.size() <= 1:
		return events
	var sect_succ_ys: Dictionary = {}
	for ev_v in events:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var et: String = str(ev.get("type", "")).strip_edges().to_lower()
		if et == "sect_succession":
			var y: int = int(ev.get("year", 0))
			var sn: int = clampi(int(ev.get("season", 0)), 0, 3)
			sect_succ_ys["%d:%d" % [y, sn]] = true

	var out: Array = []
	var seen_succ_ys: Dictionary = {}
	for ev_v in events:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", "")).strip_edges()
		if exact_event_id != "" and eid == exact_event_id:
			out.append(ev)
			continue
		var et: String = str(ev.get("type", "")).strip_edges().to_lower()
		if et == "tick_succession" or et == "sect_succession":
			var y: int = int(ev.get("year", 0))
			var sn: int = clampi(int(ev.get("season", 0)), 0, 3)
			var ysk: String = "%d:%d" % [y, sn]
			if et == "tick_succession" and sect_succ_ys.has(ysk):
				continue
			var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
			var sid: String = str(ev_data.get("sect_id", "")).strip_edges()
			var dkey: String = "%s:%s:%s" % [ysk, et, sid]
			if seen_succ_ys.has(dkey):
				continue
			seen_succ_ys[dkey] = true
		out.append(ev)
	return out


static func _is_noisy_faded_tie_end(ev: Dictionary) -> bool:
	var ev_type: String = str(ev.get("type", "")).strip_edges().to_lower()
	if ev_type != "tie_end":
		return false
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var tp: Dictionary = ev_data.get("text_params", {}) as Dictionary if ev_data.get("text_params") is Dictionary else {}
	var rsn: String = str(ev_data.get("reason", tp.get("reason", ""))).strip_edges().to_lower()
	if _MEANINGFUL_TIE_END_REASONS.has(rsn):
		return false
	if _NOISY_TIE_END_REASONS.has(rsn):
		return true
	var tkey: String = str(ev_data.get("text_key", ev.get("text_key", ""))).strip_edges().to_lower()
	if tkey == "history.tie_end.faded" or tkey == "history.tie_end.evicted":
		return true
	var raw_txt: String = (str(ev.get("text", "")) + " " + str(ev_data.get("text_en", ""))).to_lower()
	if raw_txt.contains("faded with time") or raw_txt.contains("phai nhạt theo năm tháng"):
		return true
	return rsn == ""


static func _normalize_ledger_kind_bucket(raw_kind: String) -> String:
	var k: String = raw_kind.strip_edges().to_lower()
	if k in ["breakthrough", "tick_breakthrough", "realm_breakthrough", "tribulation_breakthrough", "ht_ascended"]:
		return "breakthrough"
	if k in ["duel_lethal", "tick_duel_kill"]:
		return "duel_lethal"
	if k in ["duel_win", "duel_upset", "coloc_duel", "tick_duel"]:
		return "duel"
	if k in ["marriage", "tick_npc_marriage", "dao_lu", "dao_lu_bond"]:
		return "marriage"
	if k in ["betrayal", "mentor_betrayal", "coloc_betrayal"]:
		return "betrayal"
	if k in ["relic_forged", "forged_relic", "artifact_forged"]:
		return "relic_forged"
	if k in ["relic_claimed", "relic_claim", "artifact_claimed"]:
		return "relic_claimed"
	if k in ["lineage_founded", "founded_clan", "found_branch_clan"]:
		return "lineage_founded"
	if k in ["death", "tick_death", "tribulation_death", "npc_agency_death", "divine_death", "ht_fallen"]:
		return "death"
	return k


## Merges Lane C2-B permanent `person.get("life_ledger", [])` entries into chronological event list
## with strict deduplication by `ev_id` or `(year, season, normalized_kind)` (`Backlog #3`).
static func _merge_life_ledger_into_events(
	db: WorldDB, p: Dictionary, pid: String, raw_events: Array
) -> Array:
	var ledger_v: Variant = p.get("life_ledger", null)
	if not (ledger_v is Array) or (ledger_v as Array).is_empty():
		return raw_events
	var seen_eids: Dictionary = {}
	var seen_ys_kind: Dictionary = {}
	for ev_v in raw_events:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", "")).strip_edges()
		if eid != "":
			seen_eids[eid] = true
		var y: int = int(ev.get("year", 0))
		var sn: int = int(ev.get("season", 0))
		var k_norm: String = _normalize_ledger_kind_bucket(str(ev.get("type", "")))
		seen_ys_kind["%d:%d:%s" % [y, sn, k_norm]] = true

	var out: Array = raw_events.duplicate()
	var actor_name: String = str(p.get("name", pid)).strip_edges()
	var ledger_arr: Array = ledger_v as Array
	for idx in ledger_arr.size():
		var lv: Variant = ledger_arr[idx]
		if not (lv is Dictionary):
			continue
		var entry: Dictionary = lv as Dictionary
		var l_eid: String = str(entry.get("ev_id", entry.get("event_id", ""))).strip_edges()
		var ly: int = int(entry.get("y", entry.get("year", 0)))
		var lsn: int = clampi(int(entry.get("sn", entry.get("season", 0))), 0, 3)
		var lkind: String = str(entry.get("kind", "")).strip_edges().to_lower()
		if lkind == "":
			continue
		var k_norm: String = _normalize_ledger_kind_bucket(lkind)
		if l_eid != "" and seen_eids.has(l_eid):
			continue
		var ysk: String = "%d:%d:%s" % [ly, lsn, k_norm]
		if seen_ys_kind.has(ysk):
			continue
		seen_ys_kind[ysk] = true
		var syn_id: String = l_eid if l_eid != "" else ("ledger:%s:%d:%d:%s:%d" % [pid, ly, lsn, lkind, idx])
		if seen_eids.has(syn_id):
			continue
		seen_eids[syn_id] = true

		var other_id: String = str(entry.get("other_id", entry.get("partner_id", entry.get("target_id", "")))).strip_edges()
		var other_name: String = str(entry.get("other_name", entry.get("partner_name", entry.get("target_name", "")))).strip_edges()
		if other_id == "" and l_eid != "" and db != null:
			var orig_ev: Dictionary = db.peek_record("events", l_eid)
			if not orig_ev.is_empty():
				var oppl: Array = orig_ev.get("people", []) as Array if orig_ev.get("people") is Array else []
				for opp in oppl:
					var opps: String = str(opp).strip_edges()
					if opps != "" and opps != pid:
						other_id = opps
						break
		if other_name == "" and other_id != "" and db != null:
			var orec: Dictionary = db.peek_record("people", other_id)
			if not orec.is_empty():
				other_name = str(orec.get("name", other_id))
		var place_id: String = str(entry.get("place_id", "")).strip_edges()
		var sect_id: String = str(entry.get("sect_id", "")).strip_edges()
		var item_name: String = str(entry.get("item_name", "")).strip_edges()
		var detail: String = str(entry.get("detail", "")).strip_edges()

		var ppl: Array = [pid]
		if other_id != "" and other_id != pid:
			ppl.append(other_id)
		var pls: Array = [place_id] if place_id != "" else []
		var prose_desc: Dictionary = _life_ledger_to_prose_descriptor(
			entry, pid, actor_name, other_id, other_name, place_id, sect_id, item_name, detail, p
		)
		var ev_data: Dictionary = {
			"_from_life_ledger": true,
			"ledger_kind": lkind,
			"detail": detail,
			"item_name": item_name,
			"sect_id": sect_id,
			"place_id": place_id,
			"other_id": other_id,
			"other_name": other_name,
		}
		if entry.has("realm_index"):
			ev_data["realm_index"] = int(entry.get("realm_index", 0))
		if not prose_desc.is_empty():
			ev_data["prose"] = prose_desc
		out.append({
			"id": syn_id,
			"year": ly,
			"season": lsn,
			"type": lkind,
			"text": "",
			"people": ppl,
			"places": pls,
			"items": [],
			"data": ev_data,
		})

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a.get("year", 0))
		var yb: int = int(b.get("year", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(a.get("season", 0))
		var sb: int = int(b.get("season", 0))
		if sa != sb:
			return sa < sb
		return _event_id_num(str(a.get("id", ""))) < _event_id_num(str(b.get("id", "")))
	)
	return out


static func _parse_historical_realm_index(detail: String, fallback: int) -> int:
	var d: String = detail.strip_edges()
	if d.is_empty():
		return clampi(fallback, 0, 4)
	if d.is_valid_int():
		return clampi(d.to_int(), 0, 4)
	var dl: String = d.to_lower()
	match dl:
		"luyen_khi", "luyện khí", "qi condensation", "qi refining":
			return 0
		"truc_co", "trúc cơ", "foundation establishment":
			return 1
		"ket_dan", "kết đan", "kim đan", "core formation":
			return 2
		"nguyen_anh", "nguyên anh", "nascent soul":
			return 3
		"hoa_than", "hóa thần", "hoá thần", "deity transformation":
			return 4
	return clampi(fallback, 0, 4)


static func _parse_vi_lineage_prefix_to_parts(
	clean_lin_name: String, actor_name: String, resolved_lk: String, pid: String
) -> Dictionary:
	var trimmed: String = clean_lin_name.strip_edges()
	if trimmed.is_empty():
		return {}
	var low: String = trimmed.to_lower()
	const BLOOD_PREFIXES: PackedStringArray = ["gia tộc ", "chi tộc ", "thế gia ", "tông tộc "]
	for bp in BLOOD_PREFIXES:
		if low.begins_with(bp) and trimmed.length() > bp.length():
			var tail: String = trimmed.substr(bp.length()).strip_edges()
			if not tail.is_empty():
				var surname: String = DaoLineages.extract_surname(tail)
				var style_i: int = RngUtils.keyed_index("lin_fb:%s:%s" % [pid, tail], 4)
				return {
					"founder": tail,
					"surname": surname,
					"kind": "blood",
					"style": style_i,
				}
	const SUMON_PREFIXES: PackedStringArray = ["đạo thống ", "sư môn ", "nhất mạch ", "truyền thừa "]
	for sp in SUMON_PREFIXES:
		if low.begins_with(sp) and trimmed.length() > sp.length():
			var tail_s: String = trimmed.substr(sp.length()).strip_edges()
			if not tail_s.is_empty():
				var style_s: int = RngUtils.keyed_index("lin_fb:%s:%s" % [pid, tail_s], 4)
				return {
					"founder": tail_s,
					"surname": DaoLineages.extract_surname(tail_s),
					"kind": "su_mon",
					"style": style_s,
				}
	# Handle Vietnamese `su_mon` suffixes ("... Nhất Mạch", "... Đạo Thống", "... Sư Môn", "... Truyền Thừa") (Cycle 7 C7-C).
	const SUMON_SUFFIX_STYLE := [
		[" đạo thống", 0],
		[" sư môn", 1],
		[" truyền thừa", 2],
		[" nhất mạch", 3],
	]
	for ssp in SUMON_SUFFIX_STYLE:
		var suf_sm: String = str(ssp[0])
		if low.ends_with(suf_sm) and trimmed.length() > suf_sm.length():
			var head_sm: String = trimmed.substr(0, trimmed.length() - suf_sm.length()).strip_edges()
			if not head_sm.is_empty():
				return {
					"founder": head_sm,
					"surname": DaoLineages.extract_surname(head_sm),
					"kind": "su_mon",
					"style": int(ssp[1]),
				}
	# Handle Vietnamese `blood` suffixes ("... Huyết Mạch", "... Thị Thế Gia", "... Gia Chi Tộc", "... Thị Tông Tộc", etc.).
	const BLOOD_SUFFIX_STYLE := [
		[" thị thế gia", 1],
		[" gia chi tộc", 2],
		[" thị tông tộc", 3],
		[" huyết mạch", 0],
		[" gia tộc", 0],
		[" thế gia", 1],
		[" chi tộc", 2],
		[" tông tộc", 3],
	]
	for bsp in BLOOD_SUFFIX_STYLE:
		var suf_bl: String = str(bsp[0])
		if low.ends_with(suf_bl) and trimmed.length() > suf_bl.length():
			var head_bl: String = trimmed.substr(0, trimmed.length() - suf_bl.length()).strip_edges()
			if not head_bl.is_empty():
				var sname: String = DaoLineages.extract_surname(head_bl)
				return {
					"founder": actor_name if not actor_name.is_empty() else head_bl,
					"surname": sname,
					"kind": "blood",
					"style": int(bsp[1]),
				}
	return {}


static func _life_ledger_to_prose_descriptor(
	entry: Dictionary,
	pid: String,
	actor_name: String,
	other_id: String,
	other_name: String,
	place_id: String,
	sect_id: String,
	item_name: String,
	detail: String,
	p: Dictionary
) -> Dictionary:
	var lkind: String = str(entry.get("kind", "")).strip_edges().to_lower()
	var slots: Dictionary = {
		"actor_id": pid,
		"actor": actor_name,
	}
	# Only pass historical realm when explicitly recorded on the ledger entry (or intrinsic to
	# Deity Transformation ascension/fall / breakthroughs below); set empty `"realm"` otherwise so
	# `ProseComposer._enrich_slots_from_db` does NOT inject the character's current Y1400 realm
	# into older non-breakthrough memories (Cycle 7c).
	if entry.has("realm_index") and entry.get("realm_index") != null:
		slots["realm_index"] = int(entry.get("realm_index", 0))
	elif lkind == "ht_ascended" or lkind == "ht_fallen":
		slots["realm_index"] = 4
	else:
		slots["realm"] = ""
	if other_id != "":
		slots["target_id"] = other_id
	if other_name != "":
		slots["target"] = other_name
	if place_id != "":
		slots["place_id"] = place_id
	if sect_id != "":
		slots["sect_id"] = sect_id
	if item_name != "":
		slots["item"] = item_name
	if entry.get("named_key", "") != "":
		slots["named_key"] = str(entry.get("named_key", ""))
	if entry.get("name_parts") is Dictionary:
		slots["name_parts"] = (entry["name_parts"] as Dictionary).duplicate(true)
	if entry.get("lineage_parts") is Dictionary:
		slots["lineage_parts"] = (entry["lineage_parts"] as Dictionary).duplicate(true)
	if detail != "":
		slots["title"] = detail

	match lkind:
		"duel_lethal", "tick_duel_kill":
			slots["outcome"] = "lethal"
			slots["lethal"] = true
			return {"comp_id": "coloc_duel", "slots": slots}
		"duel_upset":
			slots["outcome"] = "upset"
			slots["upset"] = true
			return {"comp_id": "coloc_duel", "slots": slots}
		"duel_win", "coloc_duel":
			slots["outcome"] = "victory"
			return {"comp_id": "coloc_duel", "slots": slots}
		"duel_loss", "duel_defeat":
			slots["mem_kind"] = "duel_loss"
			return {"comp_id": "memory_entry", "slots": slots}
		"betrayal", "mentor_betrayal", "coloc_betrayal":
			slots["outcome"] = "betrayal"
			return {"comp_id": "coloc_betrayal", "slots": slots}
		"marriage", "dao_lu", "dao_lu_bond", "tick_npc_marriage":
			slots["outcome"] = "dao_lu"
			slots["tie_kind"] = "dao_lu"
			if other_name != "":
				slots["target"] = other_name
				slots["partner_name"] = other_name
			elif other_id != "":
				slots["target_id"] = other_id
			return {"comp_id": "coloc_bond", "slots": slots}
		"sworn_bond", "ket_nghia":
			slots["outcome"] = "sworn"
			slots["tie_kind"] = "sworn"
			return {"comp_id": "coloc_bond", "slots": slots}
		"master_disciple", "su_do", "took_protege":
			slots["outcome"] = "master_disciple"
			return {"comp_id": "coloc_bond", "slots": slots}
		"relic_forged", "forged_relic", "artifact_forged":
			slots["outcome"] = "forged_relic"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"forged_art":
			slots["outcome"] = "forged_art"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"relic_claimed", "relic_claim", "artifact_claimed":
			slots["mem_kind"] = "relic_claim"
			return {"comp_id": "memory_entry", "slots": slots}
		"lineage_founded", "founded_clan", "found_branch_clan":
			var lk_raw: String = str(entry.get("lineage_kind", "")).strip_edges().to_lower()
			var det_trim: String = detail.strip_edges()
			var det_low: String = det_trim.to_lower()
			var resolved_lk: String = "blood"
			if (
				lk_raw in ["su_mon", "sumon", "dao", "dao_lineage", "master_disciple"]
				or det_low in ["su_mon", "sumon", "dao", "dao_lineage", "master_disciple"]
				or det_low.begins_with("su_mon:")
				or det_low.begins_with("su_mon|")
				or det_low.contains("su_mon")
				or det_low.contains("đạo thống")
				or det_low.contains("nhất mạch")
				or det_low.contains("sư môn")
				or det_low.contains("truyền thừa")
				or det_low.contains("dao lineage")
			):
				resolved_lk = "su_mon"
			slots["kind"] = resolved_lk
			var clean_lin_name: String = det_trim
			if det_low.begins_with("su_mon:") or det_low.begins_with("su_mon|"):
				clean_lin_name = det_trim.substr(7).strip_edges()
			elif det_low.begins_with("blood:") or det_low.begins_with("blood|"):
				clean_lin_name = det_trim.substr(6).strip_edges()
			var clean_lin_low: String = clean_lin_name.to_lower()
			var vi_lin_synth: Dictionary = _parse_vi_lineage_prefix_to_parts(clean_lin_name, actor_name, resolved_lk, pid)
			if clean_lin_low in ["", "su_mon", "sumon", "blood", "dao", "dao_lineage", "master_disciple", "founded_clan", "found_branch_clan", "lineage_founded"]:
				slots.erase("title")
				if not slots.has("lineage_parts"):
					slots["lineage_parts"] = {
						"founder": actor_name,
						"surname": DaoLineages.extract_surname(actor_name),
						"kind": resolved_lk,
						"style": 0,
					}
			elif not slots.has("lineage_parts") and not vi_lin_synth.is_empty():
				slots.erase("title")
				slots.erase("lineage_name")
				slots["lineage_parts"] = vi_lin_synth
			elif not slots.has("lineage_parts"):
				# Synthesize clean `lineage_parts` for BOTH `blood:` and `su_mon:` pruned ledger entries
				# even when `clean_lin_name` is a bare founder/surname string (Cycle 7 C7-C).
				slots.erase("title")
				slots.erase("lineage_name")
				slots["lineage_parts"] = {
					"founder": clean_lin_name if not clean_lin_name.is_empty() else actor_name,
					"surname": DaoLineages.extract_surname(clean_lin_name if not clean_lin_name.is_empty() else actor_name),
					"kind": resolved_lk,
					"style": RngUtils.keyed_index("lin_fb:%s:%s:%s" % [pid, resolved_lk, clean_lin_name], 4),
				}
			return {"comp_id": "lineage_founded", "slots": slots}
		"sect_elder", "elder_coup", "usurped_elder", "claim_sect_elder_seat", "claimed_elder_seat":
			var det_el: String = detail.strip_edges().to_lower()
			slots["outcome"] = "usurped_elder" if det_el in ["usurped_elder", "usurp_elder_seat", "elder_coup"] else "claimed_elder_seat"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"sect_join":
			slots["mem_kind"] = "sect_join"
			return {"comp_id": "memory_entry", "slots": slots}
		"sect_defect":
			slots["mem_kind"] = "sect_defect"
			return {"comp_id": "memory_entry", "slots": slots}
		"demoted":
			slots["mem_kind"] = "demoted"
			return {"comp_id": "memory_entry", "slots": slots}
		"great_war":
			slots["mem_kind"] = "great_war"
			return {"comp_id": "memory_entry", "slots": slots}
		"death":
			var det_d: String = detail.strip_edges().to_lower()
			var died_in_combat: bool = (det_d in ["tick_duel_kill", "duel", "duel_kill", "npc_agency_death", "combat", "slain"]) and (other_name != "" or other_id != "")
			slots["mem_kind"] = "death_duel" if died_in_combat else "death"
			slots["lethal"] = true
			return {"comp_id": "memory_entry", "slots": slots}
		"milestone_climax":
			var det_m: String = detail.strip_edges().to_lower()
			match det_m:
				"ruin_pilgrimage", "ruin_delve":
					slots["outcome"] = "ruin_pilgrimage"
				"took_protege", "take_protege":
					slots["outcome"] = "took_protege"
				"sought_protege":
					slots["outcome"] = "sought_protege"
				"seclusion_breakthrough":
					slots["outcome"] = "seclusion_breakthrough"
				"seclusion_insight", "seclusion_trial":
					slots["outcome"] = "seclusion_insight"
				"tribulation_scar", "scarred":
					slots["outcome"] = "scarred"
				"avenge_fallen_kin", "avenged_kin":
					slots["outcome"] = "avenged_kin"
				"alchemy_grand_concoction", "grand_concoction":
					slots["outcome"] = "grand_concoction"
				"pilgrimage_holy_peak", "holy_pilgrimage":
					slots["outcome"] = "holy_pilgrimage"
				"claimed_elder_seat", "claim_sect_elder_seat":
					slots["outcome"] = "claimed_elder_seat"
				"usurped_elder", "usurp_elder_seat":
					slots["outcome"] = "usurped_elder"
				"forged_relic":
					slots["outcome"] = "forged_relic"
				"forged_art":
					slots["outcome"] = "forged_art"
				"founded_clan", "found_branch_clan":
					slots["outcome"] = "founded_clan"
				"prestige_gain":
					slots["outcome"] = "prestige_gain"
				_:
					slots["outcome"] = "seclusion_insight"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"avenge_fallen_kin", "avenged_kin":
			slots["outcome"] = "avenged_kin"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"alchemy_grand_concoction", "grand_concoction":
			slots["outcome"] = "grand_concoction"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"pilgrimage_holy_peak", "holy_pilgrimage":
			slots["outcome"] = "holy_pilgrimage"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"ruin_pilgrimage", "ruin_delve":
			slots["outcome"] = "ruin_pilgrimage"
			return {"comp_id": "milestone_outcome", "slots": slots}
		"arc_climax":
			slots["family"] = str(entry.get("family", entry.get("arc_family", "")))
			slots["beat"] = 4
			return {"comp_id": "arc_climax", "slots": slots}
		"ht_ascended":
			return {"comp_id": "ht_ascended", "slots": slots}
		"ht_fallen":
			return {"comp_id": "ht_fallen", "slots": slots}
		"breakthrough", "realm_breakthrough", "tick_breakthrough":
			var hist_rl: int = _parse_historical_realm_index(
				detail, int(entry.get("realm_index", p.get("realm_index", 0)))
			)
			slots["realm_index"] = hist_rl
			slots["realm"] = hist_rl
			slots["mem_kind"] = "realm_breakthrough"
			return {"comp_id": "memory_entry", "slots": slots}
		"trait_shift", "trait_drift":
			if detail != "":
				slots["new_trait"] = detail
			return {"comp_id": "trait_shift", "slots": slots}
		"widowed", "spouse_died":
			slots["mem_kind"] = "widowed"
			return {"comp_id": "memory_entry", "slots": slots}
		"divorced":
			slots["tie_kind"] = "dao_lu"
			slots["reason"] = "divorced"
			slots["outcome"] = "divorced"
			return {"comp_id": "tie_end", "slots": slots}
		"bereavement":
			slots["mem_kind"] = "bereavement"
			return {"comp_id": "memory_entry", "slots": slots}
		_:
			slots["mem_kind"] = lkind
			return {"comp_id": "memory_entry", "slots": slots}


## Composes a single life_ledger entry to localized EN/VI prose (shared by `QueryChronicle.biography`
## and `QueryGrandSim.character_biography_v2`). Pure read-only.
static func compose_life_ledger_entry(
	db: WorldDB, p: Dictionary, pid: String, entry: Dictionary, opts: Dictionary, locale: String
) -> String:
	var actor_name: String = str(p.get("name", pid)).strip_edges()
	var ly: int = int(entry.get("y", entry.get("year", 0)))
	var lsn: int = clampi(int(entry.get("sn", entry.get("season", 0))), 0, 3)
	var lkind: String = str(entry.get("kind", "")).strip_edges().to_lower()
	var other_id: String = str(entry.get("other_id", entry.get("partner_id", entry.get("target_id", "")))).strip_edges()
	var other_name: String = str(entry.get("other_name", entry.get("partner_name", entry.get("target_name", "")))).strip_edges()
	if other_id == "" and db != null:
		var ev_ref: String = str(entry.get("ev_id", entry.get("event_id", ""))).strip_edges()
		if ev_ref != "":
			var oev: Dictionary = db.peek_record("events", ev_ref)
			if not oev.is_empty():
				var oppl: Array = oev.get("people", []) as Array if oev.get("people") is Array else []
				for opp in oppl:
					var opps: String = str(opp).strip_edges()
					if opps != "" and opps != pid and db.has_record("people", opps):
						other_id = opps
						break
	if other_name == "" and other_id != "" and db != null:
		var orec: Dictionary = db.peek_record("people", other_id)
		if not orec.is_empty():
			other_name = str(orec.get("name", other_id))
	var place_id: String = str(entry.get("place_id", "")).strip_edges()
	var sect_id: String = str(entry.get("sect_id", "")).strip_edges()
	var item_name: String = str(entry.get("item_name", "")).strip_edges()
	var detail: String = str(entry.get("detail", "")).strip_edges()
	var prose_desc: Dictionary = _life_ledger_to_prose_descriptor(
		entry, pid, actor_name, other_id, other_name, place_id, sect_id, item_name, detail, p
	)
	var syn_ev := {
		"id": str(entry.get("ev_id", "ledger:%s:%d:%d:%s" % [pid, ly, lsn, lkind])),
		"year": ly,
		"season": lsn,
		"type": lkind,
		"people": [pid, other_id] if (other_id != "" and other_id != pid) else [pid],
		"places": [place_id] if place_id != "" else [],
		"items": [],
		"data": {"prose": prose_desc},
	}
	return _compose_prose_event_ro(syn_ev, db, opts, locale)


static func _render_event_display_text(
	db: WorldDB, ev: Dictionary, opts: Dictionary, locale: String, is_en: bool
) -> String:
	return str(_render_event_display_with_meta(db, ev, opts, locale, is_en).get("text", ""))


static func _render_event_display_with_meta(
	db: WorldDB, ev: Dictionary, opts: Dictionary, locale: String, is_en: bool
) -> Dictionary:
	var meta: Dictionary = _render_event_display_meta_core(db, ev, opts, locale, is_en)
	var rendered: String = str(meta.get("text", ""))
	if rendered != "":
		# Read-time polish for `cast_life_events.json` `scenario.cl_war_03.deep_rescue` (Cycle 7 C7-C):
		# replaces promise-of-unfulfilled-oath phrasing and aligns VI single-sentence parity with EN.
		if is_en:
			if rendered.contains("forging a life-debt ripe for a sworn oath"):
				rendered = rendered.replace(
					"forging a life-debt ripe for a sworn oath",
					"sealing a life-debt neither cultivator would forget"
				)
			rendered = ProseComposer.localize_inline_vi_terms_en(
				ProseComposer.localize_inline_vi_places_en(localize_inline_vi_realms_en(rendered))
			)
			for p_fix in [
				["Dao Companions (Đạo Lữ)", "Dao Companions"],
				["Dao Companions (đạo lữ)", "Dao Companions"],
				["Dao Companion (Đạo Lữ)", "Dao Companion"],
				["Dao Companion (đạo lữ)", "Dao Companion"],
				[" (đạo lữ)", ""],
				[" (Đạo Lữ)", ""],
			]:
				if rendered.contains(str(p_fix[0])):
					rendered = rendered.replace(str(p_fix[0]), str(p_fix[1]))
		else:
			if rendered.contains(". Không đợi lệnh rút, "):
				rendered = rendered.replace(". Không đợi lệnh rút, ", " cho tới khi ")
			if rendered.contains("tạo nên món nợ sinh tử xứng đáng kết nghĩa"):
				rendered = rendered.replace(
					"tạo nên món nợ sinh tử xứng đáng kết nghĩa",
					"khắc ghi ân cứu mạng mà cả hai suốt đời khó quên"
				)
			if rendered.contains("«") or rendered.contains("»"):
				rendered = rendered.replace("«", "“").replace("»", "”")
		meta["text"] = rendered
	return meta


static func _map_sect_war_prose_kind(goal_kind: String, tk: String) -> String:
	var gk: String = goal_kind.strip_edges().to_lower()
	if tk == "history.sect_war_compact_enforce" or gk == "compact_enforce":
		return "compact_enforce"
	if gk in ["vendetta", "feud", "revenge"]:
		return "vendetta"
	if gk in ["relic", "treasure", "artifact"]:
		return "relic"
	if gk in ["hegemony", "dominance", "humiliate", "vassal"]:
		return "hegemony"
	if gk in ["site", "region", "border", "territory"]:
		return "border"
	return "default"


static func _render_event_display_text_core(
	db: WorldDB, ev: Dictionary, opts: Dictionary, locale: String, is_en: bool
) -> String:
	return str(_render_event_display_meta_core(db, ev, opts, locale, is_en).get("text", ""))


static func _render_event_display_meta_core(
	db: WorldDB, ev: Dictionary, opts: Dictionary, locale: String, is_en: bool
) -> Dictionary:
	var ev_type: String = str(ev.get("type", "")).strip_edges()
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	if ProseComposer.has_composer_payload(ev):
		var composed_m: Dictionary = _compose_prose_event_with_meta_ro(ev, db, opts, locale)
		if str(composed_m.get("text", "")) != "":
			return composed_m

	var tk: String = str(ev_data.get("text_key", ev_data.get("text_id", ev.get("text_key", "")))).strip_edges()
	var tp: Dictionary = (
		(ev_data.get("text_params") as Dictionary)
		if ev_data.get("text_params") is Dictionary
		else ((ev.get("text_params") as Dictionary) if ev.get("text_params") is Dictionary else {})
	)

	# Route ALL `sect_war` events (both Great Compact marches and regular sect war declarations)
	# through varied literary `ProseComposer` templates in EN/VI (Cycle 4 C4-C).
	if ev_type == "sect_war":
		var goal_kind: String = str(Dictionary(ev_data.get("goal", {})).get("kind", "")).strip_edges().to_lower()
		var s1_nm: String = str(tp.get("s1", "")).strip_edges()
		var s2_nm: String = str(tp.get("s2", "")).strip_edges()
		if (s1_nm == "" or s2_nm == "") and db != null:
			var sc_ids: Array = Array(ev_data.get("sects", ev.get("sects", [])))
			if sc_ids.size() >= 2:
				if s1_nm == "":
					var sr1: Dictionary = db.peek_record("sects", str(sc_ids[0]))
					s1_nm = str(sr1.get("name", "")).strip_edges()
				if s2_nm == "":
					var sr2: Dictionary = db.peek_record("sects", str(sc_ids[1]))
					s2_nm = str(sr2.get("name", "")).strip_edges()
		if s1_nm != "" and s2_nm != "":
			var war_kind: String = _map_sect_war_prose_kind(goal_kind, tk)
			var war_slots: Dictionary = {
				"kind": war_kind,
				"sect": s1_nm,
				"other_sect": s2_nm,
			}
			var syn_war := {
				"id": str(ev.get("id", "sect_war:%s:%s:%d" % [s1_nm, s2_nm, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "war_declared",
				"people": [],
				"places": [],
				"items": [],
				"data": {"prose": {"comp_id": "war_declared", "slots": war_slots}},
			}
			var war_m: Dictionary = _compose_prose_event_with_meta_ro(syn_war, db, opts, locale)
			if str(war_m.get("text", "")) != "":
				return war_m

	# Route `sect_war_ended` / `sect_treaty_signed` / `sect_truce` through literary Tier-4 `ProseComposer` `war_ended` bank (Opus #3.3, Cycle 11).
	if ev_type in ["sect_war_ended", "sect_treaty_signed", "sect_truce", "sect_truce_brokered", "war_ended", "war_end"]:
		var is_forced_truce_3: bool = (tk == "history.sect_truce_forced" and str(tp.get("s3", "")).strip_edges() != "")
		var we_arbiter: String = str(tp.get("s1", "")).strip_edges() if is_forced_truce_3 else ""
		var we_s1: String = str(tp.get("s2" if is_forced_truce_3 else "s1", "")).strip_edges()
		var we_s2: String = str(tp.get("s3" if is_forced_truce_3 else "s2", "")).strip_edges()
		if (we_s1 == "" or we_s2 == "") and db != null:
			var we_sects: Array = Array(ev_data.get("sects", ev.get("sects", [])))
			if we_sects.is_empty():
				for pp_s in Array(ev.get("people", [])):
					if db.has_record("sects", str(pp_s)):
						we_sects.append(str(pp_s))
			if is_forced_truce_3 and we_sects.size() >= 3:
				if we_arbiter == "":
					we_arbiter = str(db.peek_record("sects", str(we_sects[0])).get("name", "")).strip_edges()
				if we_s1 == "":
					we_s1 = str(db.peek_record("sects", str(we_sects[1])).get("name", "")).strip_edges()
				if we_s2 == "":
					we_s2 = str(db.peek_record("sects", str(we_sects[2])).get("name", "")).strip_edges()
			elif we_sects.size() >= 2:
				if we_s1 == "":
					we_s1 = str(db.peek_record("sects", str(we_sects[0])).get("name", "")).strip_edges()
				if we_s2 == "":
					we_s2 = str(db.peek_record("sects", str(we_sects[1])).get("name", "")).strip_edges()
		if we_s1 != "" and we_s2 != "":
			var raw_we_oc: String = str(ev_data.get("outcome", ev_data.get("treaty_kind", tp.get("outcome", "")))).strip_edges().to_lower()
			var mapped_we_oc: String = "default"
			if ev_type in ["sect_truce", "sect_truce_brokered"]:
				mapped_we_oc = "truce"
			elif raw_we_oc in ["victory", "won", "attacker_won", "defender_won", "conquest"]:
				mapped_we_oc = "victory"
			elif raw_we_oc in ["annihilation", "shattered", "crushed"]:
				mapped_we_oc = "annihilation"
			elif raw_we_oc in ["truce", "forced_truce", "treaty", "armistice", "peace", "pact"] or ev_type == "sect_treaty_signed":
				mapped_we_oc = "truce"
			elif raw_we_oc in ["exhaustion", "stalemate", "draw", "inconclusive", "dissolved", "withdrawn"]:
				mapped_we_oc = "exhaustion"
			var we_slots: Dictionary = {"sect": we_s1, "other_sect": we_s2, "outcome": mapped_we_oc}
			if ev_data.has("winner_sect_id"):
				we_slots["winner_sect_id"] = str(ev_data.get("winner_sect_id", "")).strip_edges()
			var syn_we := {
				"id": str(ev.get("id", "sect_war_ended:%s:%s:%d" % [we_s1, we_s2, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "war_ended",
				"people": [],
				"places": Array(ev.get("places", [])),
				"items": [],
				"data": {"prose": {"comp_id": "war_ended", "slots": we_slots}},
			}
			var we_m: Dictionary = _compose_prose_event_with_meta_ro(syn_we, db, opts, locale)
			var we_txt: String = str(we_m.get("text", ""))
			if we_txt != "":
				if is_forced_truce_3 and we_arbiter != "":
					var we_base: String = we_txt.substr(0, we_txt.length() - 1) if we_txt.ends_with(".") else we_txt
					we_m["text"] = (
						"%s under the enforcement of %s." % [we_base, we_arbiter]
						if is_en
						else "%s dưới sự cưỡng chế của %s." % [we_base, we_arbiter]
					)
				return we_m

	# Render `great_project_completed` with literary chronicle prose (zero UI jargon `(Stage 4/4)` / `Signature Landmark Perk`).
	if ev_type == "great_project_completed" or tk == "history.great_project_completed":
		var gp_txt: String = _format_great_project_completed_text(ev, ev_data, tp, is_en)
		if gp_txt != "":
			return {"text": gp_txt, "template_ids": {"comp_id": "great_project_completed"}}

	# Render `npc_dao_way` ahead of `.po` so EN translates untranslated Vietnamese Dao names (e.g. `Hiệp Đạo`).
	if ev_type == "npc_dao_way" or tk == "history.npc_dao_way":
		var dw_actor: String = _resolve_person_name_ro(db, str(tp.get("actor", Array(ev.get("people", []))[0] if not Array(ev.get("people", [])).is_empty() else "")), str(tp.get("actor_name", "")))
		var dw_raw: String = str(tp.get("way_name", ev_data.get("way_name", ""))).strip_edges()
		if dw_actor != "" and dw_raw != "":
			if is_en:
				var dw_en: String = _localize_dao_way_name_en(dw_raw)
				return {"text": "%s comprehended %s." % [dw_actor, dw_en], "template_ids": {"comp_id": "npc_dao_way"}}
			return {"text": "%s lĩnh ngộ %s." % [dw_actor, dw_raw], "template_ids": {"comp_id": "npc_dao_way"}}

	# Render `tick_npc_marriage` ahead of `.po` so EN omits parenthetical `(đạo lữ)` bilingual clutter.
	if ev_type == "tick_npc_marriage" or tk == "history.tick_npc_marriage":
		var ppl_m: Array = Array(ev.get("people", []))
		var ma_nm: String = _resolve_person_name_ro(db, str(tp.get("a", ppl_m[0] if ppl_m.size() >= 1 else "")), str(tp.get("a_name", "")))
		var mb_nm: String = _resolve_person_name_ro(db, str(tp.get("b", ppl_m[1] if ppl_m.size() >= 2 else "")), str(tp.get("b_name", "")))
		var mpl_nm: String = _resolve_place_name_ro(db, str(tp.get("place", "")), str(tp.get("place_name", "")), is_en)
		if ma_nm != "" and mb_nm != "":
			if is_en:
				var m_en: String = (
					"%s and %s bound themselves as Dao Companions at %s." % [ma_nm, mb_nm, mpl_nm]
					if mpl_nm != ""
					else "%s and %s bound themselves as Dao Companions." % [ma_nm, mb_nm]
				)
				return {"text": m_en, "template_ids": {"comp_id": "tick_npc_marriage"}}
			var m_vi: String = (
				"%s và %s kết duyên đạo lữ tại %s." % [ma_nm, mb_nm, mpl_nm]
				if mpl_nm != ""
				else "%s và %s kết duyên đạo lữ." % [ma_nm, mb_nm]
			)
			return {"text": m_vi, "template_ids": {"comp_id": "tick_npc_marriage"}}

	# Route `tick_duel` through varied literary `ProseComposer` duel prose (locale-invariant raw place slot!).
	if ev_type == "tick_duel":
		var refs_td: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
		var ppl_td: Array = Array(ev.get("people", []))
		var pls_td: Array = Array(ev.get("places", []))
		var a_raw_td: String = str(tp.get("a", refs_td.get("a", ppl_td[0] if ppl_td.size() >= 1 else ""))).strip_edges()
		var b_raw_td: String = str(tp.get("b", refs_td.get("b", ppl_td[1] if ppl_td.size() >= 2 else ""))).strip_edges()
		var w_raw_td: String = str(tp.get("winner", refs_td.get("winner", ev_data.get("winner_id", "")))).strip_edges()
		var pl_raw_td: String = str(tp.get("place", refs_td.get("place", pls_td[0] if pls_td.size() >= 1 else ""))).strip_edges()
		var a_nm_td: String = _resolve_person_name_ro(db, a_raw_td, str(tp.get("a_name", "")))
		var b_nm_td: String = _resolve_person_name_ro(db, b_raw_td, str(tp.get("b_name", "")))
		var w_nm_td: String = _resolve_person_name_ro(db, w_raw_td, str(tp.get("winner_name", "")))
		var pl_nm_td_raw: String = _resolve_place_name_ro(db, pl_raw_td, str(tp.get("place_name", "")), false)
		if a_nm_td != "" and b_nm_td != "":
			var actor_td: String = a_nm_td
			var target_td: String = b_nm_td
			var actor_id_td: String = a_raw_td
			var target_id_td: String = b_raw_td
			var oc_td: String = "spar"
			if w_nm_td != "":
				oc_td = "victory"
				if w_nm_td == b_nm_td or (w_raw_td != "" and w_raw_td == b_raw_td):
					actor_td = b_nm_td
					target_td = a_nm_td
					actor_id_td = b_raw_td
					target_id_td = a_raw_td
			var td_slots: Dictionary = {
				"actor": actor_td,
				"target": target_td,
				"outcome": oc_td,
			}
			if actor_id_td != "":
				td_slots["actor_id"] = actor_id_td
			if target_id_td != "":
				td_slots["target_id"] = target_id_td
			if pl_nm_td_raw != "":
				td_slots["place"] = pl_nm_td_raw
			if pl_raw_td != "":
				td_slots["place_id"] = pl_raw_td
			var syn_td := {
				"id": str(ev.get("id", "tick_duel:%s:%s:%d" % [a_raw_td, b_raw_td, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "coloc_duel",
				"people": ppl_td,
				"places": pls_td,
				"items": [],
				"data": {"prose": {"comp_id": "coloc_duel", "slots": td_slots}},
			}
			var td_m: Dictionary = _compose_prose_event_with_meta_ro(syn_td, db, opts, locale)
			if str(td_m.get("text", "")) != "":
				return td_m

	# Route `artifact_looted` / `artifact_claimed` through `ProseComposer` using locale-invariant raw
	# item name + `named_key` so EN & VI compute the exact same `echo_try` and `template_ids` (`#38` `e245907`!).
	if ev_type in ["artifact_looted", "artifact_claimed"]:
		var raw_it_ac: String = str(tp.get("item", ev_data.get("item_name", ev_data.get("item_id", "")))).strip_edges()
		var nk_ac: String = str(tp.get("named_key", ev_data.get("named_key", ""))).strip_edges()
		var ppl_ac: Array = Array(ev.get("people", []))
		var act_raw_ac: String = str(tp.get("actor", tp.get("a_name", tp.get("a", ev_data.get("person_name", ppl_ac[0] if ppl_ac.size() >= 1 else ""))))).strip_edges()
		var frm_raw_ac: String = str(tp.get("from", ev_data.get("from_person_name", ppl_ac[1] if ppl_ac.size() >= 2 else ""))).strip_edges()
		var act_nm_ac: String = _resolve_person_name_ro(db, act_raw_ac)
		var frm_nm_ac: String = _resolve_person_name_ro(db, frm_raw_ac)
		if act_nm_ac != "" and (raw_it_ac != "" or nk_ac != "") and (ev_type != "artifact_looted" or frm_nm_ac != ""):
			var ac_slots: Dictionary = {
				"actor": act_nm_ac,
				"item": raw_it_ac,
				"outcome": "looted" if ev_type == "artifact_looted" else "claimed",
			}
			if frm_nm_ac != "":
				ac_slots["target"] = frm_nm_ac
			if nk_ac != "":
				ac_slots["named_key"] = nk_ac
			var pls_ac: Array = Array(ev.get("places", []))
			if not pls_ac.is_empty():
				ac_slots["place_id"] = str(pls_ac[0])
			var syn_ac := {
				"id": str(ev.get("id", "%s:%s:%d" % [ev_type, act_nm_ac, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": ev_type,
				"people": ppl_ac,
				"places": pls_ac,
				"items": Array(ev.get("items", [])),
				"data": {"prose": {"comp_id": "artifact_chronicle", "slots": ac_slots}},
			}
			var ac_m: Dictionary = _compose_prose_event_with_meta_ro(syn_ac, db, opts, locale)
			if str(ac_m.get("text", "")) != "":
				return ac_m

	# Route `tick_duel_kill` through varied literary `ProseComposer` lethal duel prose (locale-invariant raw place slot!).
	if ev_type == "tick_duel_kill":
		var refs_dk: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
		var ppl_dk: Array = Array(ev.get("people", []))
		var pls_dk: Array = Array(ev.get("places", []))
		var a_raw_dk: String = str(tp.get("a", refs_dk.get("a", ppl_dk[0] if ppl_dk.size() >= 1 else ""))).strip_edges()
		var b_raw_dk: String = str(tp.get("b", refs_dk.get("b", ppl_dk[1] if ppl_dk.size() >= 2 else ""))).strip_edges()
		var pl_raw_dk: String = str(tp.get("place", refs_dk.get("place", pls_dk[0] if pls_dk.size() >= 1 else ""))).strip_edges()
		var a_nm_dk: String = _resolve_person_name_ro(db, a_raw_dk, str(tp.get("a_name", "")))
		var b_nm_dk: String = _resolve_person_name_ro(db, b_raw_dk, str(tp.get("b_name", "")))
		var pl_nm_dk_raw: String = _resolve_place_name_ro(db, pl_raw_dk, str(tp.get("place_name", "")), false)
		if a_nm_dk != "" and b_nm_dk != "":
			var dk_slots: Dictionary = {
				"actor": a_nm_dk,
				"target": b_nm_dk,
				"outcome": "lethal",
				"lethal": true,
			}
			if a_raw_dk != "":
				dk_slots["actor_id"] = a_raw_dk
			if b_raw_dk != "":
				dk_slots["target_id"] = b_raw_dk
			if pl_nm_dk_raw != "":
				dk_slots["place"] = pl_nm_dk_raw
			if pl_raw_dk != "":
				dk_slots["place_id"] = pl_raw_dk
			var dk_cause_key: String = str(ev_data.get("cause_key", tp.get("cause_key", ev_data.get("cause_kind", "")))).strip_edges()
			if dk_cause_key != "":
				dk_slots["cause_kind"] = dk_cause_key
			var syn_dk := {
				"id": str(ev.get("id", "tick_duel_kill:%s:%s:%d" % [a_raw_dk, b_raw_dk, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "duel_lethal",
				"people": ppl_dk,
				"places": pls_dk,
				"items": [],
				"data": {"prose": {"comp_id": "coloc_duel", "slots": dk_slots}},
			}
			var dk_m: Dictionary = _compose_prose_event_with_meta_ro(syn_dk, db, opts, locale)
			if str(dk_m.get("text", "")) != "":
				return dk_m

	# Route `sect_succession` through varied literary `ProseComposer` templates (Cycle 4 C4-C).
	if ev_type == "sect_succession":
		var sid_su: String = str(ev_data.get("sect_id", "")).strip_edges()
		var sname_su: String = str(ev_data.get("sect_name", tp.get("sect", ""))).strip_edges()
		if sname_su == "" and db != null and sid_su != "":
			var sr_su: Dictionary = db.peek_record("sects", sid_su)
			if not sr_su.is_empty():
				sname_su = str(sr_su.get("name", "")).strip_edges()
		if sname_su != "":
			var new_id_su: String = str(ev_data.get("new_leader_id", "")).strip_edges()
			var new_nm_su: String = str(ev_data.get("new_leader_name", tp.get("actor", ""))).strip_edges()
			if new_nm_su == "" and db != null and new_id_su != "":
				var nr_su: Dictionary = db.peek_record("people", new_id_su)
				if not nr_su.is_empty():
					new_nm_su = str(nr_su.get("name", "")).strip_edges()
			var cause_su: String = str(ev_data.get("cause", "succession")).strip_edges().to_lower()
			var su_slots: Dictionary = {
				"sect": sname_su,
				"kind": cause_su if new_nm_su != "" else ("sect_dissolution" if cause_su == "sect_dissolution" else "vacant"),
			}
			if sid_su != "":
				su_slots["sect_id"] = sid_su
			if new_nm_su != "":
				su_slots["actor"] = new_nm_su
			if new_id_su != "":
				su_slots["actor_id"] = new_id_su
			var syn_su := {
				"id": str(ev.get("id", "sect_succession:%s:%s:%d" % [sid_su, new_id_su, int(ev.get("year", 0))])),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "sect_succession",
				"people": Array(ev.get("people", [])),
				"places": Array(ev.get("places", [])),
				"items": [],
				"data": {"prose": {"comp_id": "sect_succession", "slots": su_slots}},
			}
			var su_m: Dictionary = _compose_prose_event_with_meta_ro(syn_su, db, opts, locale)
			if str(su_m.get("text", "")) != "":
				return su_m

	# Render raw `sect_schism` events without a baked `prose` descriptor via ProseComposer.
	if ev_type == "sect_schism":
		var sch_slots: Dictionary = {}
		for k in ["parent_sect_name", "parent_sect_id", "sect_name", "sect", "sect_id", "splinter_sect_name", "splinter_sect_id", "other_sect_name", "other_sect", "other_sect_id", "cause", "kind", "place_id", "place"]:
			if ev_data.has(k) and str(ev_data.get(k, "")).strip_edges() != "":
				sch_slots[k] = ev_data[k]
			elif tp.has(k) and str(tp.get(k, "")).strip_edges() != "":
				sch_slots[k] = tp[k]
		if not sch_slots.is_empty():
			var syn_sch := {
				"id": str(ev.get("id", "sect_schism:%d" % int(ev.get("year", 0)))),
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"type": "sect_schism",
				"people": Array(ev.get("people", [])),
				"places": Array(ev.get("places", [])),
				"items": [],
				"data": {"prose": {"comp_id": "sect_schism", "slots": sch_slots}},
			}
			var sch_m: Dictionary = _compose_prose_event_with_meta_ro(syn_sch, db, opts, locale)
			if str(sch_m.get("text", "")) != "":
				return sch_m

	# Expand bare `npc_event` / hook stubs into paraphrased natural prose!
	if ev_type == "npc_event" or tk == "history.npc_event" or bool(ev_data.get("npc_event", false)):
		var expanded_npc_m: Dictionary = _expand_npc_event_stub_with_meta(db, ev, ev_data, tp, opts, locale)
		if str(expanded_npc_m.get("text", "")) != "":
			return expanded_npc_m

	# Localize any artifact/item name and resolve raw entity IDs (`a`, `b`, `place`, `realm`) in `tp`
	# before rendering `history.artifact_*`, `history.tick_duel_kill`, `history.tick_breakthrough`, etc.
	var eff_tp: Dictionary = tp
	var tp_mutated: bool = false
	var eff_tk: String = tk
	if tp.has("item") or ev_data.has("item_name") or ev_data.has("named_key"):
		var raw_it: String = str(tp.get("item", ev_data.get("item_name", ""))).strip_edges()
		var nk: String = str(tp.get("named_key", ev_data.get("named_key", ""))).strip_edges()
		var opt_loc: Variant = opts.get("loc", null)
		var prov: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
		var loc_it: String = ItemFactory.localize_item_name(raw_it, prov, locale, nk, db)
		if loc_it != "" and loc_it != raw_it:
			eff_tp = tp.duplicate()
			tp_mutated = true
			eff_tp["item"] = loc_it
	if db != null and not eff_tp.is_empty():
		for pk in ["a", "b", "winner", "loser", "person", "actor"]:
			if eff_tp.has(pk):
				var rv: String = str(eff_tp[pk]).strip_edges()
				if rv.length() >= 2 and rv[0] == "p" and rv.substr(1).is_valid_int():
					var prec_r: Dictionary = db.peek_record("people", rv)
					var rnm: String = str(prec_r.get("name", "")).strip_edges() if not prec_r.is_empty() else ""
					if rnm == "":
						rnm = str(eff_tp.get(pk + "_name", "")).strip_edges()
					if rnm != "":
						if not tp_mutated:
							eff_tp = eff_tp.duplicate()
							tp_mutated = true
						eff_tp[pk] = rnm
		if eff_tp.has("place"):
			var pl_rv: String = str(eff_tp["place"]).strip_edges()
			var pl_nm: String = ""
			if pl_rv.length() >= 2 and pl_rv[0] == "l" and pl_rv.substr(1).is_valid_int():
				var pl_r: Dictionary = db.peek_record("places", pl_rv)
				pl_nm = str(pl_r.get("name", "")).strip_edges() if not pl_r.is_empty() else ""
			else:
				pl_nm = pl_rv
			if is_en and pl_nm != "":
				pl_nm = ProseComposer.localize_dynamic_place_name(pl_nm, true)
			if pl_nm != "" and pl_nm != pl_rv:
				if not tp_mutated:
					eff_tp = eff_tp.duplicate()
					tp_mutated = true
				eff_tp["place"] = pl_nm

	# Prevent duplicate "{sect} ... at {sect}" on `era_dao_congress` events!
	if ev_type == "era_dao_congress" or eff_tk == "history.era_dao_congress":
		var cong_fix: Dictionary = resolve_dao_congress_venue_ro(db, ev, ev_data, eff_tp)
		if bool(cong_fix.get("use_mountain_gate", false)):
			if eff_tk == "history.era_dao_congress":
				eff_tk = "history.era_dao_congress_seat"
			if not tp_mutated:
				eff_tp = eff_tp.duplicate()
				tp_mutated = true
			eff_tp["place"] = "its mountain gate" if is_en else "sơn môn"
		elif str(cong_fix.get("place", "")) != "" and str(cong_fix.get("place", "")) != str(eff_tp.get("place", "")):
			if not tp_mutated:
				eff_tp = eff_tp.duplicate()
				tp_mutated = true
			eff_tp["place"] = str(cong_fix["place"])

	# Translate Vietnamese realm + stage labels (e.g. "Hóa Thần Đại viên mãn" -> "Deity Transformation · Peak") in EN!
	if is_en and eff_tp.has("realm"):
		var r_raw: String = str(eff_tp["realm"]).strip_edges()
		var r_loc: String = localize_realm_string(r_raw, true)
		if r_loc != "" and r_loc != r_raw:
			if not tp_mutated:
				eff_tp = eff_tp.duplicate()
				tp_mutated = true
			eff_tp["realm"] = r_loc

	# Upgrade legacy `tick_breakthrough` chronicle register ahead of legacy `.po` `"Rumour:"` strings (Cycle 5 C5-C, Cycle 6 C6-C).
	if ev_type == "tick_breakthrough" or eff_tk == "history.tick_breakthrough":
		var bt_up: String = _format_tick_breakthrough_text(db, ev, ev_data, eff_tp, is_en, opts)
		if bt_up != "":
			return {"text": bt_up, "template_ids": {"comp_id": "tick_breakthrough"}}

	# Elevate betrayal `tie_end` AND bereavement `tie_end` into differentiated `ProseComposer` banks!
	if ev_type == "tie_end":
		var rsn_lit: String = str(ev_data.get("reason", eff_tp.get("reason", ""))).strip_edges().to_lower()
		if rsn_lit in ["betrayed", "oath_broken"]:
			var ppl_te: Array = Array(ev.get("people", []))
			var raw_actor_te: String = str(ev_data.get("betrayer", ev_data.get("betrayer_id", eff_tp.get("betrayer", eff_tp.get("a", ppl_te[0] if ppl_te.size() >= 1 else "")))))
			var raw_target_te: String = str(ev_data.get("betrayed", ev_data.get("betrayed_id", eff_tp.get("betrayed", eff_tp.get("b", ppl_te[1] if ppl_te.size() >= 2 else "")))))
			var a_te: String = _resolve_person_name_ro(db, raw_actor_te, str(eff_tp.get("a_name", "")))
			var b_te: String = _resolve_person_name_ro(db, raw_target_te, str(eff_tp.get("b_name", "")))
			if a_te != "" and b_te != "":
				var syn_te := {
					"id": str(ev.get("id", "tie_end:%s:%s:%d" % [a_te, b_te, int(ev.get("year", 0))])),
					"year": int(ev.get("year", 0)),
					"season": int(ev.get("season", 0)),
					"type": "coloc_betrayal",
					"people": ppl_te,
					"places": Array(ev.get("places", [])),
					"items": [],
					"data": {
						"prose": {
							"comp_id": "coloc_betrayal",
							"slots": {
								"actor": a_te,
								"target": b_te,
								"outcome": "betrayal",
							},
						}
					},
				}
				var te_m: Dictionary = _compose_prose_event_with_meta_ro(syn_te, db, opts, locale)
				if str(te_m.get("text", "")) != "":
					return te_m
		elif _DEATH_TIE_END_REASONS.has(rsn_lit):
			var ppl_ber: Array = Array(ev.get("people", []))
			var a_ber: String = _resolve_person_name_ro(db, str(eff_tp.get("a", ppl_ber[0] if ppl_ber.size() >= 1 else "")), str(eff_tp.get("a_name", "")))
			var b_ber: String = _resolve_person_name_ro(db, str(eff_tp.get("b", ppl_ber[1] if ppl_ber.size() >= 2 else "")), str(eff_tp.get("b_name", "")))
			var raw_tk_ber: String = str(ev_data.get("tie_kind", ev_data.get("part", eff_tp.get("part", "")))).strip_edges().to_lower()
			if raw_tk_ber == "" and ev_data.get("pin") is Array and not (ev_data["pin"] as Array).is_empty():
				raw_tk_ber = str((ev_data["pin"] as Array)[0]).strip_edges().to_lower()
			if a_ber != "" and b_ber != "":
				var syn_ber := {
					"id": str(ev.get("id", "tie_end:%s:%s:%d" % [a_ber, b_ber, int(ev.get("year", 0))])),
					"year": int(ev.get("year", 0)),
					"season": int(ev.get("season", 0)),
					"type": "tie_end",
					"people": ppl_ber,
					"places": Array(ev.get("places", [])),
					"items": [],
					"data": {
						"prose": {
							"comp_id": "tie_end",
							"slots": {
								"actor": a_ber,
								"target": b_ber,
								"tie_kind": raw_tk_ber,
							},
						}
					},
				}
				var ber_m: Dictionary = _compose_prose_event_with_meta_ro(syn_ber, db, opts, locale)
				if str(ber_m.get("text", "")) != "":
					return ber_m

	if eff_tk != "":
		var opt_loc2: Variant = opts.get("loc", null)
		var prov2: Object = _QCommon._active_l10n_provider(opt_loc2 if opt_loc2 is Object else null)
		var loc_hit: String = _loc_try(prov2, eff_tk, eff_tp, is_en)
		if loc_hit != "":
			return {"text": _strip_redundant_tournament_host_place(loc_hit, ev_type, eff_tk, eff_tp, is_en), "template_ids": {"comp_id": eff_tk}}

	# Event Engine authored hook / template / story chronicle logs (`l10n_domain` + `l10n_id` + `l10n_field`)
	# (Cycle 6 C6-C: fixes Mortal Mode VI-in-EN hook log leaks like `ev_ov_r09` / `e53244`!).
	var l10n_dom_ev: String = str(ev.get("l10n_domain", ev_data.get("l10n_domain", ""))).strip_edges()
	var l10n_id_ev: String = str(ev.get("l10n_id", ev_data.get("l10n_id", ev_data.get("template_id", "")))).strip_edges()
	var l10n_fld_ev: String = str(ev.get("l10n_field", ev_data.get("l10n_field", ""))).strip_edges()
	if not l10n_id_ev.is_empty() and (not l10n_dom_ev.is_empty() or ev_type == "story"):
		var opt_loc_h: Variant = opts.get("loc", null)
		var prov_h: Object = _QCommon._active_l10n_provider(opt_loc_h if opt_loc_h is Object else null)
		var hook_rendered: String = _render_event_l10n_domain_ro(
			db, ev, ev_data, prov_h, l10n_dom_ev, l10n_id_ev, l10n_fld_ev if not l10n_fld_ev.is_empty() else "log", is_en
		)
		if not hook_rendered.is_empty():
			return {"text": hook_rendered, "template_ids": {"comp_id": l10n_id_ev}}

	if ev_type == "era_dao_congress":
		var cong_txt: String = _format_era_dao_congress_text(db, ev, ev_data, eff_tp, is_en)
		if cong_txt != "":
			return {"text": cong_txt, "template_ids": {"comp_id": "era_dao_congress"}}
	if ev_type == "era_apex_cultivator":
		var apex_txt: String = _format_era_apex_cultivator_text(db, ev, ev_data, eff_tp, is_en)
		if apex_txt != "":
			return {"text": apex_txt, "template_ids": {"comp_id": "era_apex_cultivator"}}
	if ev_type == "tie_end" or ev_type.begins_with("artifact_"):
		var fb_txt: String = _fallback_tie_or_artifact_text(ev_type, ev_data, eff_tp, is_en, locale, db)
		if fb_txt != "":
			return {"text": fb_txt, "template_ids": {"comp_id": ev_type}}
	if ev_type == "sect_succession":
		var succ_txt: String = _format_sect_succession_text(db, ev, ev_data, is_en)
		if succ_txt != "":
			return {"text": succ_txt, "template_ids": {"comp_id": "sect_succession"}}
	if ev_type == "tick_death":
		var death_txt: String = _format_tick_death_text(db, ev, ev_data, is_en)
		if death_txt != "":
			return {"text": death_txt, "template_ids": {"comp_id": "tick_death"}}
	if ev_type == "tick_duel":
		var duel_txt: String = _format_tick_duel_text(db, ev, ev_data, eff_tp, is_en)
		if duel_txt != "":
			return {"text": duel_txt, "template_ids": {"comp_id": "tick_duel"}}
	if ev_type == "tick_duel_kill":
		var dk_txt: String = _format_tick_duel_kill_text(db, ev, ev_data, eff_tp, is_en)
		if dk_txt != "":
			return {"text": dk_txt, "template_ids": {"comp_id": "tick_duel_kill"}}
	if ev_type == "tick_breakthrough":
		var bt_txt: String = _format_tick_breakthrough_text(db, ev, ev_data, eff_tp, is_en, opts)
		if bt_txt != "":
			return {"text": bt_txt, "template_ids": {"comp_id": "tick_breakthrough"}}

	var text_vi: String = str(ev.get("text", ""))
	var text_en: String = str(ev_data.get("text_en", ""))
	if is_en:
		if text_en != "":
			return {"text": _strip_redundant_tournament_host_place(text_en, ev_type, eff_tk, eff_tp, true), "template_ids": {"comp_id": ev_type}}
		var en_fb: String = _format_generic_event_en_fallback(db, ev, ev_type, ev_data, eff_tp)
		if en_fb != "":
			return {"text": en_fb, "template_ids": {"comp_id": ev_type}}
		var hook_pat_en: String = _translate_raw_vi_hook_log_en(text_vi)
		if hook_pat_en != "":
			return {"text": hook_pat_en, "template_ids": {"comp_id": ev_type}}
		return {"text": _strip_redundant_tournament_host_place(text_vi, ev_type, eff_tk, eff_tp, true), "template_ids": {"comp_id": ev_type}}
	var out_vi: String = text_vi if text_vi != "" else text_en
	return {"text": _strip_redundant_tournament_host_place(out_vi, ev_type, eff_tk, eff_tp, false), "template_ids": {"comp_id": ev_type}}


## Pure read-only helper omitting redundant `"at {host_name}"` / `"tại {host_name}"` in Great Sect
## Tournament headlines when the venue place name matches the hosting sect name (Cycle 5 C5-C).
static func _strip_redundant_tournament_host_place(
	text: String, ev_type: String, eff_tk: String, eff_tp: Dictionary, is_en: bool
) -> String:
	if text.is_empty():
		return text
	var is_tourn: bool = (
		ev_type in ["evergreen_sect_tournament", "evergreen_sect_tournament_settled"]
		or eff_tk in ["history.evergreen_sect_tournament", "history.evergreen_sect_tournament_settled"]
	)
	if not is_tourn:
		return text
	var host_nm: String = str(eff_tp.get("host_sect", "")).strip_edges()
	var place_nm: String = str(eff_tp.get("place", "")).strip_edges()
	if host_nm.is_empty() or place_nm.is_empty():
		return text
	if TextNorm.fold(host_nm) != TextNorm.fold(place_nm):
		return text
	var out: String = text
	if is_en:
		for pat in [" at " + place_nm, " at " + host_nm]:
			if out.contains(pat) and out.count(place_nm) >= 2:
				out = out.replace(pat, "")
				break
	else:
		for pat_vi in [" tại " + place_nm, " tại " + host_nm]:
			if out.contains(pat_vi) and out.count(place_nm) >= 2:
				out = out.replace(pat_vi, "")
				break
	return out.replace("  ", " ").replace(" ;", ";").replace(" .", ".")


## Pure read-only Dao Congress venue resolver preventing duplicate `"{sect} ... at {sect}"`.
## Returns `{"place": String, "use_mountain_gate": bool}`.
static func resolve_dao_congress_venue_ro(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, tp: Dictionary
) -> Dictionary:
	var sect_nm: String = str(tp.get("sect", ev_data.get("sect_name", ""))).strip_edges()
	var sect_id: String = str(tp.get("sect_id", ev_data.get("sect_id", ""))).strip_edges()
	if sect_nm == "" and db != null and sect_id != "":
		var sr0: Dictionary = db.peek_record("sects", sect_id)
		sect_nm = str(sr0.get("name", "")).strip_edges()
	var place_nm: String = str(tp.get("place", ev_data.get("place_name", ""))).strip_edges()
	if sect_nm == "":
		return {"place": place_nm, "use_mountain_gate": false}
	var sect_fold: String = TextNorm.fold(sect_nm)
	var place_fold: String = TextNorm.fold(place_nm)
	if place_nm != "" and place_fold != sect_fold:
		return {"place": place_nm, "use_mountain_gate": false}
	# Try distinct seat place or region from WorldDB before falling back to "its mountain gate" / "sơn môn".
	if db != null:
		var cand_pid: String = str(tp.get("place_id", ev_data.get("place_id", ""))).strip_edges()
		if cand_pid == "":
			var pls: Array = Array(ev.get("places", []))
			if not pls.is_empty():
				cand_pid = str(pls[0]).strip_edges()
		var srec: Dictionary = db.peek_record("sects", sect_id) if sect_id != "" else {}
		if cand_pid == "" and not srec.is_empty():
			cand_pid = str(srec.get("hq_place_id", srec.get("seat_id", ""))).strip_edges()
		if cand_pid != "":
			var prec: Dictionary = db.peek_record("places", cand_pid)
			if not prec.is_empty():
				var pnm: String = str(prec.get("name", "")).strip_edges()
				if pnm != "" and TextNorm.fold(pnm) != sect_fold:
					return {"place": pnm, "use_mountain_gate": false}
				var reg_id: String = str(prec.get("region_id", "")).strip_edges()
				if reg_id != "":
					var rrec: Dictionary = db.peek_record("regions", reg_id)
					var rnm: String = str(rrec.get("name", "")).strip_edges() if not rrec.is_empty() else ""
					if rnm != "" and TextNorm.fold(rnm) != sect_fold:
						return {"place": rnm, "use_mountain_gate": false}
		if not srec.is_empty():
			var regs: Array = Array(srec.get("regions", []))
			if not regs.is_empty():
				var rrec2: Dictionary = db.peek_record("regions", str(regs[0]))
				var rnm2: String = str(rrec2.get("name", "")).strip_edges() if not rrec2.is_empty() else ""
				if rnm2 != "" and TextNorm.fold(rnm2) != sect_fold:
					return {"place": rnm2, "use_mountain_gate": false}
	return {"place": "", "use_mountain_gate": true}


static func _format_era_dao_congress_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, eff_tp: Dictionary, is_en: bool
) -> String:
	var sect_nm: String = str(eff_tp.get("sect", ev_data.get("sect_name", ""))).strip_edges()
	var sect_id: String = str(eff_tp.get("sect_id", ev_data.get("sect_id", ""))).strip_edges()
	if sect_nm == "" and db != null and sect_id != "":
		var sr: Dictionary = db.peek_record("sects", sect_id)
		sect_nm = str(sr.get("name", "")).strip_edges()
	if sect_nm == "":
		return ""
	var yr: int = int(eff_tp.get("year", ev.get("year", 0)))
	var venue: Dictionary = resolve_dao_congress_venue_ro(db, ev, ev_data, eff_tp)
	if bool(venue.get("use_mountain_gate", false)):
		return (
			"In Year %d, %s convened a Continental Dao Congress at its mountain gate, drawing elders from across the nine provinces to debate the Way." % [yr, sect_nm]
			if is_en
			else "Năm %d, %s mở Đại Hội Luận Đạo Toàn Châu tại sơn môn, quy tụ trưởng lão khắp Cửu Châu cùng biện luận đại đạo." % [yr, sect_nm]
		)
	var pl_nm: String = str(venue.get("place", "")).strip_edges()
	return (
		"In Year %d, %s convened a Continental Dao Congress at %s, drawing elders from across the nine provinces to debate the Way." % [yr, sect_nm, pl_nm]
		if is_en
		else "Năm %d, %s mở Đại Hội Luận Đạo tại %s, quy tụ trưởng lão khắp Cửu Châu cùng biện luận đại đạo." % [yr, sect_nm, pl_nm]
	)


static func _format_era_apex_cultivator_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, eff_tp: Dictionary, is_en: bool
) -> String:
	var actor_raw: String = str(eff_tp.get("actor", eff_tp.get("actor_id", ""))).strip_edges()
	var actor_nm: String = _resolve_person_name_ro(db, actor_raw)
	if actor_nm == "":
		var ppl: Array = Array(ev.get("people", []))
		if not ppl.is_empty():
			actor_nm = _resolve_person_name_ro(db, str(ppl[0]))
	if actor_nm == "":
		return ""
	var yr: int = int(eff_tp.get("year", ev.get("year", 0)))
	var realm_raw: String = str(eff_tp.get("realm", ev_data.get("realm", ""))).strip_edges()
	var realm_lbl: String = localize_realm_string(realm_raw, is_en)
	var pl_raw: String = str(eff_tp.get("place", eff_tp.get("place_id", ""))).strip_edges()
	var pl_nm: String = _resolve_place_name_ro(db, pl_raw, "", is_en)
	if pl_nm == "":
		pl_nm = "the Nine Provinces" if is_en else "Cửu Châu"
	if realm_lbl != "":
		return (
			"In Year %d, the realm-shaking aura of %s (%s) surged across %s, heralding a new pillar of the age." % [yr, actor_nm, realm_lbl, pl_nm]
			if is_en
			else "Năm %d, uy áp chấn động thiên hạ của %s (%s) dâng trào tại %s, khai mở khí tượng một bậc trụ cột mới." % [yr, actor_nm, realm_lbl, pl_nm]
		)
	return (
		"In Year %d, the realm-shaking aura of %s surged across %s, heralding a new pillar of the age." % [yr, actor_nm, pl_nm]
		if is_en
		else "Năm %d, uy áp chấn động thiên hạ của %s dâng trào tại %s, khai mở khí tượng một bậc trụ cột mới." % [yr, actor_nm, pl_nm]
	)


static func _resolve_person_name_ro(db: WorldDB, raw_val: String, fallback_name: String = "") -> String:
	var s: String = raw_val.strip_edges()
	if s == "":
		return fallback_name.strip_edges()
	if db != null and s.length() >= 2 and s[0] == "p" and s.substr(1).is_valid_int():
		var rec: Dictionary = db.peek_record("people", s)
		if not rec.is_empty():
			var nm: String = str(rec.get("name", "")).strip_edges()
			if nm != "":
				return nm
	return fallback_name.strip_edges() if fallback_name.strip_edges() != "" else s


static func _resolve_place_name_ro(
	db: WorldDB, raw_val: String, fallback_name: String = "", is_en: bool = false
) -> String:
	var s: String = raw_val.strip_edges()
	var resolved: String = ""
	if s == "":
		resolved = fallback_name.strip_edges()
	elif db != null and s.length() >= 2 and s[0] == "l" and s.substr(1).is_valid_int():
		var rec: Dictionary = db.peek_record("places", s)
		if not rec.is_empty():
			resolved = str(rec.get("name", "")).strip_edges()
	if resolved == "":
		resolved = fallback_name.strip_edges() if fallback_name.strip_edges() != "" else s
	return ProseComposer.localize_dynamic_place_name(resolved, is_en) if is_en else resolved


static func _format_tick_duel_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, eff_tp: Dictionary, is_en: bool
) -> String:
	var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
	var ppl: Array = Array(ev.get("people", []))
	var pls: Array = Array(ev.get("places", []))
	var a_raw: String = str(eff_tp.get("a", refs.get("a", ppl[0] if ppl.size() >= 1 else ""))).strip_edges()
	var b_raw: String = str(eff_tp.get("b", refs.get("b", ppl[1] if ppl.size() >= 2 else ""))).strip_edges()
	var w_raw: String = str(eff_tp.get("winner", refs.get("winner", ""))).strip_edges()
	var pl_raw: String = str(eff_tp.get("place", refs.get("place", pls[0] if pls.size() >= 1 else ""))).strip_edges()
	var a_nm: String = _resolve_person_name_ro(db, a_raw, str(eff_tp.get("a_name", "")))
	var b_nm: String = _resolve_person_name_ro(db, b_raw, str(eff_tp.get("b_name", "")))
	var w_nm: String = _resolve_person_name_ro(db, w_raw, str(eff_tp.get("winner_name", "")))
	var pl_nm: String = _resolve_place_name_ro(db, pl_raw, str(eff_tp.get("place_name", "")), is_en)
	if a_nm == "" or b_nm == "":
		return ""
	if is_en:
		if pl_nm != "" and w_nm != "":
			return "%s and %s clashed in a duel at %s; %s prevailed." % [a_nm, b_nm, pl_nm, w_nm]
		if w_nm != "":
			return "%s and %s clashed in a duel; %s prevailed." % [a_nm, b_nm, w_nm]
		return "%s and %s clashed in a fierce duel." % [a_nm, b_nm]
	if pl_nm != "" and w_nm != "":
		return "%s và %s đại chiến tại %s; %s thắng." % [a_nm, b_nm, pl_nm, w_nm]
	if w_nm != "":
		return "%s và %s đại chiến; %s thắng." % [a_nm, b_nm, w_nm]
	return "%s và %s giao chiến quyết liệt." % [a_nm, b_nm]


static func _format_tick_duel_kill_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, eff_tp: Dictionary, is_en: bool
) -> String:
	var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
	var ppl: Array = Array(ev.get("people", []))
	var pls: Array = Array(ev.get("places", []))
	var a_raw: String = str(eff_tp.get("a", refs.get("a", ppl[0] if ppl.size() >= 1 else ""))).strip_edges()
	var b_raw: String = str(eff_tp.get("b", refs.get("b", ppl[1] if ppl.size() >= 2 else ""))).strip_edges()
	var pl_raw: String = str(eff_tp.get("place", refs.get("place", pls[0] if pls.size() >= 1 else ""))).strip_edges()
	var a_nm: String = _resolve_person_name_ro(db, a_raw, str(eff_tp.get("a_name", "")))
	var b_nm: String = _resolve_person_name_ro(db, b_raw, str(eff_tp.get("b_name", "")))
	var pl_nm: String = _resolve_place_name_ro(db, pl_raw, str(eff_tp.get("place_name", "")), is_en)
	if a_nm == "" or b_nm == "":
		return ""
	if is_en:
		if pl_nm != "":
			return "%s slew %s in a fierce duel at %s." % [a_nm, b_nm, pl_nm]
		return "%s slew %s in combat." % [a_nm, b_nm]
	if pl_nm != "":
		return "%s chém chết %s trong trận đại chiến tại %s." % [a_nm, b_nm, pl_nm]
	return "%s chém chết %s trong trận chiến." % [a_nm, b_nm]


const _BT_FALLBACK_TIERS_EN := {
	"0": [
		"{a} drew the first clear breath of {realm}, opening their meridians to the Dao.",
		"{a} crossed the threshold into {realm}, taking a steady first stride on the immortal road.",
		"After patient breathing exercises, {a} stabilized their fledgling {realm} foundation.",
		"{a} awakened true spiritual circulation and entered {realm}.",
		"Quietly refining ambient Spirit Qi, {a} broke through into {realm}.",
		"{a} cleared their initial meridian channels and stepped cleanly into {realm}.",
		"A faint ripple of Spirit Qi marked {a}'s entry into {realm}.",
		"{a} left mortal frailty behind and established a firm footing in {realm}.",
		"With unhurried discipline, {a} condensed their first strands of Spirit Qi in {realm}.",
		"{a} sensed the pulse of heaven and earth and attained {realm}.",
		"Emerging from quiet study, {a} demonstrated the nascent poise of {realm}.",
		"{a} opened the gate of cultivation at last, stepping into {realm}.",
	],
	"1": [
		"{a} cast a firm Dao pillar and advanced to {realm}.",
		"Turning gaseous qi into liquid essence, {a} broke through to {realm}.",
		"{a} shattered their early bottleneck and rose into {realm}, earning notice among local peers.",
		"After seasons of measured refinement, {a} solidified their {realm} cultivation base.",
		"{a} emerged from closed meditation with the unmistakable aura of {realm}.",
		"A clean surge of condensed Spirit Qi announced {a}'s ascent to {realm}.",
		"{a} forged a resilient spiritual foundation and entered {realm}.",
		"Leaving outer-disciple ranks behind, {a} stepped confidently into {realm}.",
		"{a} harmonized meridian and breath to cross cleanly into {realm}.",
		"Word spread through nearby halls that {a} had attained {realm}.",
		"{a} weathered a stubborn barrier and stabilized in {realm}.",
		"With quiet determination, {a} elevated their standing to {realm}.",
	],
	"2": [
		"{a} condensed a radiant Golden Core and ascended to {realm}, drawing awe across the region.",
		"Golden light briefly crowned the mountain as {a} broke through to {realm}.",
		"{a} completed core condensation and stepped into {realm}, joining the ranks of regional masters.",
		"Ambient Spirit Qi spiraled inward for miles as {a} attained {realm}.",
		"After years of austere seclusion, {a} emerged in full command of {realm}.",
		"{a} overcame a perilous bottleneck and forged a lustrous core in {realm}.",
		"Elders across neighboring valleys took grave notice as {a} reached {realm}.",
		"With a resonant chime of condensed qi, {a} established a formidable {realm} stature.",
		"{a} refined their Dao foundation to perfection and ascended cleanly to {realm}.",
		"Provincial chronicles marked the season {a} stepped into {realm}.",
		"{a} tempered spirit and essence into a single core, rising into {realm}.",
		"From secluded peak to frontier hall, word spread of {a}'s breakthrough to {realm}.",
	],
	"3": [
		"{a} birthed an immortal soul and ascended to {realm}, sending tremors across the cultivation world.",
		"Heavenly clouds parted for leagues as {a} broke through to {realm}, heralding a new patriarch.",
		"{a} shattered the Core Formation ceiling and stepped into {realm}, reshaping regional balances.",
		"Spirit veins hummed across surrounding provinces when {a} attained {realm}.",
		"After decades of profound contemplation, {a} emerged with the sovereign majesty of {realm}.",
		"Great Sects dispatched envoys to confirm word that {a} had ascended to {realm}.",
		"{a} weathered celestial pressure and claimed an apex seat in {realm}.",
		"A vast spiritual tide swept the highlands as {a} crossed into {realm}.",
		"{a} forged a transcendent {realm} presence that commanded respect across the Nine Provinces.",
		"Old powers recalibrated their treaties upon learning {a} had reached {realm}.",
		"In a luminous burst of Dao resonance, {a} broke through to {realm}.",
		"{a} stepped beyond ordinary mastery and took their place among the titans of {realm}.",
	],
	"4": [
		"{a} harmonized divine spirit with heaven and earth, ascending to {realm} and sending tremors across the cultivation world.",
		"Celestial omens blazed across the Nine Provinces as {a} stepped into the mythic realm of {realm}.",
		"{a} bent ambient law to their will and ascended to {realm}, entering the supreme pantheon of the age.",
		"From northern crags to southern seas, spirit veins answered as {a} attained {realm}.",
		"{a} shattered mortal limits and crossed into {realm}, altering the destiny of the entire continent.",
		"Ancient sect bells tolled in solemn awe as {a} broke through to {realm}.",
		"{a} emerged from tribulation clothed in the transcendent authority of {realm}.",
		"Sky and mountain stilled for half a watch when {a} claimed the apex stature of {realm}.",
		"{a} inscribed their name into continental legend by ascending to {realm}.",
		"Hegemons and patriarchs alike bowed toward the horizon as {a} attained {realm}.",
		"Through fathomless Dao comprehension, {a} stepped cleanly into {realm}.",
		"A sovereign aura shook distant spirit peaks as {a} reached the pinnacle of {realm}.",
	],
}

const _BT_FALLBACK_TIERS_VI := {
	"0": [
		"{a} dẫn nhập luồng linh khí đầu tiên, khai mở kinh mạch bước vào cảnh giới {realm}.",
		"{a} vượt qua ngưỡng cửa phàm trần, đặt bước chân vững vàng đầu tiên vào {realm}.",
		"Sau những ngày thổ nạp kiên nhẫn, {a} ổn định căn cơ sơ khai của cảnh giới {realm}.",
		"{a} thức tỉnh chu thiên linh khí và chính thức bước vào {realm}.",
		"Âm thầm luyện hóa linh khí thiên địa, {a} đột phá lên cảnh giới {realm}.",
		"{a} khai thông những đường kinh mạch đầu tiên, tiến thẳng vào {realm}.",
		"Một gợn linh khí thanh nhẹ đánh dấu ngày {a} bước chân vào {realm}.",
		"{a} rũ bỏ thân phàm yếu ớt, dựng nên chỗ đứng vững vàng tại {realm}.",
		"Bằng kỷ luật điềm tĩnh, {a} ngưng tụ những sợi linh khí đầu tiên nơi cảnh giới {realm}.",
		"{a} cảm ứng được nhịp đập thiên địa và thành công tiến nhập {realm}.",
		"Bước ra từ chuỗi ngày khổ học, {a} bộc lộ khí tượng sơ thành của bậc {realm}.",
		"{a} chính thức mở cánh cửa tiên đồ, đặt chân vào cảnh giới {realm}.",
	],
	"1": [
		"{a} đúc thành đạo cơ vững chắc, chính thức tấn cấp lên {realm}.",
		"Hóa khí thành dịch tinh thuần, {a} đột phá thành công cảnh giới {realm}.",
		"{a} phá vỡ bình cảnh ban đầu để bước vào {realm}, bắt đầu được đồng đạo quanh vùng chú ý.",
		"Sau nhiều mùa tinh luyện chừng mực, {a} củng cố vững chắc tu vi {realm}.",
		"{a} xuất quan với khí tức không thể nhầm lẫn của một vị tu sĩ {realm}.",
		"Luồng linh khí ngưng đọng dâng lên báo hiệu bước tiến của {a} vào {realm}.",
		"{a} dựng nên nền móng tu đạo kiên cố và bước sang cảnh giới {realm}.",
		"Rời khỏi hàng ngũ đệ tử sơ cấp, {a} tự tin bước vào hàng ngũ {realm}.",
		"{a} điều hòa kinh mạch và chân nguyên, vượt ngưỡng tiến vào {realm}.",
		"Tin tức {a} đạt tới cảnh giới {realm} nhanh chóng lan qua các điện đường quanh vùng.",
		"{a} vượt qua cửa ải ngoan cố và đứng vững nơi cảnh giới {realm}.",
		"Với quyết tâm trầm tĩnh, {a} nâng tầm địa vị tu hành lên {realm}.",
	],
	"2": [
		"{a} ngưng tụ Kim Đan rực sáng, tấn cấp lên {realm} khiến cả một vùng kính nể.",
		"Ánh đan quang bừng lên trên đỉnh núi trong ngày {a} đột phá cảnh giới {realm}.",
		"{a} hoàn thành bước kết đan để tiến vào {realm}, chính thức đứng vào hàng ngũ cao thủ địa phương.",
		"Linh khí hàng chục dặm xoay vần hội tụ khi {a} chứng đắc cảnh giới {realm}.",
		"Sau nhiều năm bế quan khổ tu, {a} xuất quan với thực lực trọn vẹn của bậc {realm}.",
		"{a} vượt qua bình cảnh hiểm trở, luyện thành viên kim đan sáng trong nơi cảnh giới {realm}.",
		"Chư vị trưởng lão khắp các thung lũng lân cận đều phải chú mục khi {a} đạt tới {realm}.",
		"Giữa tiếng linh khí ngân vang ngưng tụ, {a} xác lập tầm vóc đáng gờm của cảnh giới {realm}.",
		"{a} tôi luyện đạo cơ tới độ viên mãn rồi ung dung bước lên {realm}.",
		"Sử ký địa phương trang trọng ghi nhận mùa {a} tiến nhập cảnh giới {realm}.",
		"{a} quy tụ tinh khí thần về một mối kim đan, vươn mình lên hàng ngũ {realm}.",
		"Từ linh phong thanh vắng tới biên ải xa xôi, tiếng lành {a} đột phá {realm} lan truyền khắp nơi.",
	],
	"3": [
		"{a} phá đan thành anh, đột phá lên cảnh giới {realm}, chấn động giới tu tiên.",
		"Mây trời rẽ lối hàng trăm dặm trong ngày {a} bước vào {realm}, báo hiệu một vị lão tổ mới xuất thế.",
		"{a} phá tan trần cảnh Kết Đan để tấn cấp {realm}, làm xoay chuyển cán cân quyền lực địa phương.",
		"Linh mạch khắp các châu lân cận đồng loạt ngân vang khi {a} chứng đắc {realm}.",
		"Sau hàng thập niên trầm tư ngộ đạo, {a} xuất quan mang theo uy nghi bậc tôn sư {realm}.",
		"Các đại tông lập tức phái sứ giả dò xét khi hay tin {a} đã đột phá lên {realm}.",
		"{a} vượt qua uy áp thiên địa, chiếm lấy một vị trí đỉnh cao tại cảnh giới {realm}.",
		"Một cơn linh triều hùng vĩ quét qua vùng cao nguyên trong khoảnh khắc {a} bước sang {realm}.",
		"{a} đúc nên khí tượng siêu phàm của bậc {realm}, giành lấy sự kính úy khắp Cửu Châu.",
		"Các thế lực lâu đời vội cân nhắc lại minh ước cũ khi biết {a} đã chạm tới {realm}.",
		"Trong luồng đạo vận rực sáng, {a} chính thức đột phá cảnh giới {realm}.",
		"{a} vượt thoát khỏi tầm mức thông thường để sánh vai cùng chư vị cự phách {realm}.",
	],
	"4": [
		"{a} hợp thần cùng thiên địa, đột phá lên cảnh giới {realm}, chấn động giới tu tiên.",
		"Thiên tượng rực sáng khắp Cửu Châu trong ngày {a} bước vào cảnh giới huyền thoại {realm}.",
		"{a} nắm giữ pháp tắc thiên địa, tấn cấp {realm} để bước vào hàng ngũ chí tôn của thời đại.",
		"Từ núi bắc tới biển nam, linh mạch đồng thanh hưởng ứng khoảnh khắc {a} chứng đắc {realm}.",
		"{a} phá vỡ giới hạn phàm tục để tiến vào {realm}, làm đổi thay vận số của cả đại lục.",
		"Đại chung các cổ tông đồng loạt ngân vang trong niềm kính sợ khi {a} đột phá {realm}.",
		"{a} bước ra khỏi thiên kiếp mang theo uy quyền siêu việt của bậc đại năng {realm}.",
		"Trời đất và núi non lặng phắc suốt nửa canh giờ khi {a} chạm tới đỉnh cao {realm}.",
		"{a} khắc tên mình vào truyền thuyết đại lục bằng bước đột phá lên {realm}.",
		"Từ bá chủ đại tông tới lão tổ ẩn thế đều hướng về chân trời bái vọng ngày {a} chứng đắc {realm}.",
		"Nhờ ngộ tính thâm sâu khôn lường, {a} ung dung bước vào cảnh giới {realm}.",
		"Uy áp chí tôn rung chuyển những đỉnh linh sơn xa xôi khi {a} đạt tới đỉnh phong {realm}.",
	],
}


static func _lookup_breakthrough_tier_pool(opts: Dictionary, r_idx: int, is_en: bool) -> Array:
	var tier_key: String = str(clampi(r_idx, 0, 4))
	var backing_loc: String = "en" if is_en else "vi"
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	if provider != null and provider.has_method(&"load_overlay_document"):
		var doc_v: Variant = provider.call(&"load_overlay_document", "world_generation", backing_loc)
		if doc_v is Dictionary and (doc_v as Dictionary).get("records") is Dictionary:
			var recs: Dictionary = (doc_v as Dictionary)["records"] as Dictionary
			var tiers_v: Variant = recs.get("tick_breakthrough_tiers", null)
			if tiers_v is Dictionary and (tiers_v as Dictionary).get(tier_key) is Array:
				var arr: Array = (tiers_v as Dictionary)[tier_key] as Array
				if not arr.is_empty():
					return arr
	var fb_map: Dictionary = _BT_FALLBACK_TIERS_EN if is_en else _BT_FALLBACK_TIERS_VI
	return Array(fb_map.get(tier_key, []))


static func _format_tick_breakthrough_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, eff_tp: Dictionary, is_en: bool, opts: Dictionary = {}
) -> String:
	var refs: Dictionary = ev_data.get("refs", {}) as Dictionary if ev_data.get("refs") is Dictionary else {}
	var ppl: Array = Array(ev.get("people", []))
	var a_raw: String = str(eff_tp.get("a", refs.get("a", ppl[0] if ppl.size() >= 1 else ""))).strip_edges()
	var a_nm: String = _resolve_person_name_ro(db, a_raw, str(eff_tp.get("a_name", "")))
	if a_nm == "":
		return ""
	var r_raw: String = str(eff_tp.get("realm", refs.get("realm", ""))).strip_edges()
	var fallback_ri: int = int(ev_data.get("realm_index", eff_tp.get("realm_index", refs.get("realm_index", 0))))
	var r_idx: int = _parse_historical_realm_index(r_raw, fallback_ri)
	const REALM_EN: PackedStringArray = ["Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation"]
	const REALM_VI: PackedStringArray = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]
	var r_lbl: String = REALM_EN[r_idx] if is_en else REALM_VI[r_idx]
	var pool: Array = _lookup_breakthrough_tier_pool(opts, r_idx, is_en)
	if pool.is_empty():
		return ("%s broke through to %s." % [a_nm, r_lbl]) if is_en else ("%s đột phá lên cảnh giới %s." % [a_nm, r_lbl])
	var eid: String = str(ev.get("id", "bt:%s:%d:%d" % [a_raw, int(ev.get("year", 0)), r_idx])).strip_edges()
	var base_idx: int = RngUtils.keyed_index("bt_tpl:%s:%d" % [eid, r_idx], pool.size())
	var chosen_idx: int = clampi(base_idx, 0, pool.size() - 1)
	var dedupe_v: Variant = opts.get("_dedupe_ctx", null)
	if dedupe_v is Dictionary and not (dedupe_v as Dictionary).is_empty():
		var dctx: Dictionary = dedupe_v as Dictionary
		var max_bt: int = int(dctx.get("max_bt_repeat", 0))
		if max_bt > 0:
			if not (dctx.get("bt_counts") is Dictionary):
				dctx["bt_counts"] = {}
			var btc: Dictionary = dctx["bt_counts"] as Dictionary
			var best_min: int = 999999
			for offset in pool.size():
				var cand: int = (base_idx + offset) % pool.size()
				var bk: String = "%d:%d" % [r_idx, cand]
				var uc: int = int(btc.get(bk, 0))
				if uc < max_bt:
					chosen_idx = cand
					break
				if uc < best_min:
					best_min = uc
					chosen_idx = cand
			var win_k: String = "%d:%d" % [r_idx, chosen_idx]
			btc[win_k] = int(btc.get(win_k, 0)) + 1
	var tpl: String = str(pool[chosen_idx])
	return ProseComposer._substitute_once(tpl, {"a": a_nm, "realm": r_lbl})


## Pure read-only resolver for Event Engine authored hook/template/story chronicle logs
## (`events_hooks`, `events_templates`, `events_stories`) in the target locale (Cycle 6 C6-C).
static func _render_event_l10n_domain_ro(
	db: WorldDB,
	ev: Dictionary,
	ev_data: Dictionary,
	provider: Object,
	l10n_dom: String,
	l10n_id: String,
	l10n_field: String,
	is_en: bool
) -> String:
	var backing_loc: String = "en" if is_en else "vi"
	var try_doms: Array[String] = []
	if not l10n_dom.is_empty():
		try_doms.append(l10n_dom)
	for fb_d in ["events_hooks", "events_templates", "events_stories"]:
		if not try_doms.has(fb_d):
			try_doms.append(fb_d)
	var var_idx: int = int(ev.get("l10n_variant", ev_data.get("l10n_variant", 0)))
	var tpl: String = ""
	for dom in try_doms:
		var rec: Dictionary = _lookup_overlay_record_ro(provider, dom, l10n_id, backing_loc)
		if rec.is_empty() or not rec.has(l10n_field):
			continue
		var raw_f: Variant = rec.get(l10n_field)
		if raw_f is String:
			tpl = str(raw_f).strip_edges()
		elif raw_f is Array and not (raw_f as Array).is_empty():
			var arr_f: Array = raw_f as Array
			tpl = str(arr_f[clampi(var_idx, 0, arr_f.size() - 1)]).strip_edges()
		if not tpl.is_empty():
			break
	if tpl.is_empty():
		return ""
	var raw_subs: Variant = ev.get("l10n_subs", ev_data.get("l10n_subs", {}))
	var subs: Dictionary = (raw_subs as Dictionary).duplicate(true) if raw_subs is Dictionary else {}
	var ppl: Array = Array(ev.get("people", []))
	var pls: Array = Array(ev.get("places", []))
	if str(subs.get("root", "")).strip_edges().is_empty() and ppl.size() >= 1:
		var rn: String = _resolve_person_name_ro(db, str(ppl[0]))
		subs["root"] = rn
		subs["player"] = rn
	if str(subs.get("other", "")).strip_edges().is_empty() and ppl.size() >= 2:
		var on: String = _resolve_person_name_ro(db, str(ppl[1]))
		subs["other"] = on
		subs["npc"] = on
	if str(subs.get("place", "")).strip_edges().is_empty() and pls.size() >= 1:
		subs["place"] = _resolve_place_name_ro(db, str(pls[0]), "", is_en)
	elif is_en and not str(subs.get("place", "")).strip_edges().is_empty():
		subs["place"] = ProseComposer.localize_dynamic_place_name(str(subs["place"]), true)
	return ProseComposer._substitute_once(tpl, subs).strip_edges()


static func _lookup_overlay_record_ro(
	provider: Object, domain: String, rec_id: String, backing_loc: String
) -> Dictionary:
	if domain.is_empty() or rec_id.is_empty():
		return {}
	if provider != null and provider.has_method(&"load_overlay_document"):
		var doc_v: Variant = provider.call(&"load_overlay_document", domain, backing_loc)
		if doc_v is Dictionary and (doc_v as Dictionary).get("records") is Dictionary:
			var recs: Dictionary = (doc_v as Dictionary)["records"] as Dictionary
			if recs.has(rec_id) and recs[rec_id] is Dictionary:
				return recs[rec_id] as Dictionary
	var path: String = "res://assets/data/l10n/%s/%s.json" % [backing_loc, domain]
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
			var recs2: Dictionary = (parsed as Dictionary)["records"] as Dictionary
			if recs2.has(rec_id) and recs2[rec_id] is Dictionary:
				return recs2[rec_id] as Dictionary
	return {}


## Pure EN fallback translator for legacy/pruned raw Vietnamese hook logs lacking `l10n_domain`
## metadata (e.g. `e53244`: `"<A> chăm sóc <B> vượt qua cơn phản phệ tại <P>."`) (Cycle 6 C6-C).
static func _translate_raw_vi_hook_log_en(text_vi: String) -> String:
	var s: String = text_vi.strip_edges()
	if s.is_empty():
		return ""
	var low: String = s.to_lower()
	var idx_cs: int = low.find(" chăm sóc ")
	if idx_cs > 0:
		var idx_pp: int = low.find(" vượt qua cơn phản phệ", idx_cs)
		if idx_pp > idx_cs:
			var actor_p: String = s.substr(0, idx_cs).strip_edges()
			var other_p: String = s.substr(idx_cs + " chăm sóc ".length(), idx_pp - (idx_cs + " chăm sóc ".length())).strip_edges()
			var after_pp: String = s.substr(idx_pp + " vượt qua cơn phản phệ".length()).strip_edges().trim_suffix(".")
			var idx_tai: int = after_pp.to_lower().find("tại ")
			if idx_tai >= 0:
				var place_p: String = ProseComposer.localize_dynamic_place_name(
					after_pp.substr(idx_tai + "tại ".length()).strip_edges(), true
				)
				return "%s tended to %s through a cultivation backlash at %s." % [actor_p, other_p, place_p]
			return "%s tended to %s through a cultivation backlash." % [actor_p, other_p]
		var idx_lh: int = low.find(" linh hạc bị thương", idx_cs)
		if idx_lh > idx_cs:
			var actor_lh: String = s.substr(0, idx_cs).strip_edges().replace(" cùng ", " and ")
			var idx_gan: int = low.find("gần ", idx_lh)
			if idx_gan >= 0:
				var pl_lh: String = ProseComposer.localize_dynamic_place_name(
					s.substr(idx_gan + "gần ".length()).strip_edges().trim_suffix("."), true
				)
				return "%s tended an injured spirit-crane near %s." % [actor_lh, pl_lh]
			return "%s tended an injured spirit-crane." % actor_lh
	return ""


static func _format_great_project_completed_text(
	ev: Dictionary, ev_data: Dictionary, tp: Dictionary, is_en: bool
) -> String:
	var proj_nm: String = str(tp.get("project_name", ev_data.get("project_name", ""))).strip_edges()
	var pl_nm: String = str(tp.get("place_name", tp.get("place", ev_data.get("place_name", "")))).strip_edges()
	if proj_nm == "":
		proj_nm = "the grand landmark" if is_en else "đại công trình"
	if is_en and pl_nm != "":
		pl_nm = ProseComposer.localize_dynamic_place_name(pl_nm, true)
	var eid_gp: String = str(ev.get("id", "gp:%s:%d" % [proj_nm, int(ev.get("year", 0))])).strip_edges()
	var gi: int = clampi(RngUtils.keyed_index("gp_done:%s" % eid_gp, 4), 0, 3)
	if pl_nm != "":
		const EN_GP := [
			"The grand landmark %s stood complete at %s, drawing pilgrims and tribute from surrounding provinces.",
			"At %s, the final stone of %s settled into place, crowning the region with a lasting monument.",
			"After seasons of toil, %s rose finished at %s, its prestige echoing across the jianghu.",
			"With ceremonies across %s, %s was consecrated at last as a renowned landmark of the age.",
		]
		const VI_GP := [
			"Đại công trình %s tại %s đã lạc thành trọn vẹn, tiếng tăm vang dội khắp châu quận lân cận.",
			"Nơi %s, viên đá cuối cùng của %s chính thức an vị, dựng nên một địa tiêu trường tồn giữa non sông.",
			"Sau bao mùa dốc sức kiến thiết, %s đã hoàn thành rực rỡ tại %s, uy danh lan khắp giang hồ.",
			"Giữa lễ lạc thành trang nghiêm tại %s, %s chính thức hiện diện như một kỳ quan của thời đại.",
		]
		if gi == 1 or gi == 3:
			return (str(EN_GP[gi]) % [pl_nm, proj_nm]) if is_en else (str(VI_GP[gi]) % [pl_nm, proj_nm])
		return (str(EN_GP[gi]) % [proj_nm, pl_nm]) if is_en else (str(VI_GP[gi]) % [proj_nm, pl_nm])
	return (
		"The grand landmark %s stood complete at last, its renown echoing across the realm." % proj_nm
		if is_en
		else "Đại công trình %s đã lạc thành trọn vẹn, tiếng tăm vang vọng khắp đại lục." % proj_nm
	)


static func _localize_dao_way_name_en(raw_way: String) -> String:
	var w: String = raw_way.strip_edges()
	const _DAO_WAY_EN := {
		"Hiệp Đạo": "the Way of Chivalry",
		"Kiếm Đạo": "the Way of the Sword",
		"Đan Đạo": "the Way of Alchemy",
		"Hỏa Đạo": "the Way of Flame",
		"Băng Đạo": "the Way of Frost",
		"Lôi Đạo": "the Way of Thunder",
		"Thủy Đạo": "the Way of Water",
		"Mộc Đạo": "the Way of Wood",
		"Thổ Đạo": "the Way of Earth",
		"Kim Đạo": "the Way of Metal",
		"Trận Đạo": "the Way of Formations",
		"Hồn Đạo": "the Way of the Soul",
		"Âm Dương Đạo": "the Way of Yin and Yang",
		"Thiên Đạo": "the Heavenly Way",
		"Ma Đạo": "the Demonic Way",
		"Tâm Đạo": "the Way of the Heart",
		"Thể Đạo": "the Way of the Body",
		"Đao Đạo": "the Way of the Saber",
		"Quyền Đạo": "the Way of the Fist",
		"Thương Đạo": "the Way of the Spear",
		"Nhân Quả Đạo": "the Way of Karma",
		"Luân Hồi Đạo": "the Way of Samsara",
		"Sinh Tử Đạo": "the Way of Life and Death",
		"Hồng Trần Đạo": "the Mortal Way",
		"Vô Tình Đạo": "the Heartless Way",
		"Tiêu Dao Đạo": "the Carefree Way",
		"Vô Vi Đạo": "the Way of Non-Action",
		"Chú Kiếm Đạo": "the Way of Sword-Forging",
		"Y Đạo": "the Way of Medicine",
		"Độc Đạo": "the Way of Poison",
		"Cầm Đạo": "the Way of the Zither",
		"Phong Đạo": "the Way of Wind",
		"Ám Đạo": "the Way of Shadow",
		"Quang Đạo": "the Way of Light",
		"Thời Đạo": "the Way of Time",
		"Thú Đạo": "the Way of Beasts",
		"Hỗn Độn Đạo": "the Way of Primordial Chaos",
		"Càn Khôn Đạo": "the Way of Heaven and Earth",
		"Sát Đạo": "the Way of Slaughter",
		"Kiếp Đạo": "the Way of Tribulation",
		"Mệnh Đạo": "the Way of Fate",
		"Ngũ Hành Đạo": "the Way of the Five Elements",
		"Tình Đạo": "the Way of Affection",
		"Thiền Đạo": "the Way of Zen",
		"Nho Đạo": "the Way of the Scholar",
		"Văn Đạo": "the Way of Letters",
		"Tửu Đạo": "the Way of Wine",
		"Họa Đạo": "the Way of Painting",
		"Kỳ Đạo": "the Way of Go",
		"Long Đạo": "the Way of the Dragon",
		"Phượng Đạo": "the Way of the Phoenix",
	}
	if _DAO_WAY_EN.has(w):
		return str(_DAO_WAY_EN[w])
	if w.ends_with(" Đạo"):
		return "the %s Dao" % w.substr(0, w.length() - " Đạo".length()).strip_edges()
	return w


static func _format_generic_event_en_fallback(
	db: WorldDB, ev: Dictionary, ev_type: String, ev_data: Dictionary, eff_tp: Dictionary
) -> String:
	var ppl: Array = Array(ev.get("people", []))
	match ev_type:
		"tick_npc_marriage":
			var a_nm: String = _resolve_person_name_ro(db, str(eff_tp.get("a", ppl[0] if ppl.size() >= 1 else "")), str(eff_tp.get("a_name", "")))
			var b_nm: String = _resolve_person_name_ro(db, str(eff_tp.get("b", ppl[1] if ppl.size() >= 2 else "")), str(eff_tp.get("b_name", "")))
			if a_nm != "" and b_nm != "":
				return "%s and %s formed a Dao Companion union." % [a_nm, b_nm]
		"tick_succession":
			var a_nm2: String = _resolve_person_name_ro(db, str(eff_tp.get("a", ppl[0] if ppl.size() >= 1 else "")), str(eff_tp.get("a_name", "")))
			if a_nm2 != "":
				return "%s succeeded to sect leadership." % a_nm2
		"sect_founded_new":
			var fnm: String = str(eff_tp.get("founder", "")).strip_edges()
			var snm: String = str(eff_tp.get("sect", "")).strip_edges()
			var pnm: String = str(eff_tp.get("place", "")).strip_edges()
			if fnm != "" and snm != "" and pnm != "":
				return "%s founded %s at %s." % [fnm, snm, pnm]
	return ""


static func _format_sect_succession_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, is_en: bool
) -> String:
	var sid: String = str(ev_data.get("sect_id", "")).strip_edges()
	var sname: String = ""
	if db != null and sid != "":
		var srec: Dictionary = db.peek_record("sects", sid)
		if not srec.is_empty():
			sname = str(srec.get("name", sid)).strip_edges()
	if sname == "":
		sname = sid
	var new_id: String = str(ev_data.get("new_leader_id", "")).strip_edges()
	var new_name: String = ""
	if db != null and new_id != "":
		var nrec: Dictionary = db.peek_record("people", new_id)
		if not nrec.is_empty():
			new_name = str(nrec.get("name", new_id)).strip_edges()
	var cause_raw: String = str(ev_data.get("cause", "succession")).strip_edges().to_lower()
	const CAUSE_LABELS := {
		"old_age": {"en": "after the former head passed from old age", "vi": "sau khi tiền nhiệm tọa hóa vì tuổi cao"},
		"death": {"en": "following the former head's passing", "vi": "sau khi tiền nhiệm vẫn lạc"},
		"duel": {"en": "after the former head fell in a duel", "vi": "sau khi tiền nhiệm bại trận tử vong"},
		"tribulation": {"en": "after the former head fell to heavenly tribulation", "vi": "sau khi tiền nhiệm độ kiếp thất bại"},
		"sect_dissolution": {"en": "as the sect's leadership line dissolved", "vi": "khi truyền thừa tông môn tan rã"},
		"coup": {"en": "following an internal coup", "vi": "sau cuộc biến loạn nội bộ"},
		"rebellion": {"en": "after an internal uprising", "vi": "sau cuộc nổi loạn trong tông"},
		"abdication": {"en": "upon the former head's retirement", "vi": "sau khi tiền nhiệm thoái vị"},
		"succession": {"en": "by formal succession", "vi": "theo lễ kế vị chính thức"},
	}
	var c_entry: Variant = CAUSE_LABELS.get(cause_raw, null)
	var cause_lbl: String = (
		str((c_entry as Dictionary).get("en" if is_en else "vi", ""))
		if c_entry is Dictionary
		else ("by formal succession" if is_en else "theo lễ kế vị")
	)
	if sname == "":
		return ""
	if new_name != "":
		return (
			"%s ascended as Sect Head of %s %s." % [new_name, sname, cause_lbl]
			if is_en
			else "%s kế vị chưởng môn %s %s." % [new_name, sname, cause_lbl]
		)
	var raw_vi: String = str(ev.get("text", ""))
	if raw_vi.contains("chấm dứt"):
		return (
			"%s ended its Sect Head lineage %s." % [sname, cause_lbl]
			if is_en
			else "%s chấm dứt truyền thừa chưởng môn %s." % [sname, cause_lbl]
		)
	return (
		"The Sect Head seat of %s fell vacant %s." % [sname, cause_lbl]
		if is_en
		else "%s khuyết vị chưởng môn %s." % [sname, cause_lbl]
	)


static func _format_tick_death_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, is_en: bool
) -> String:
	var pid: String = str(ev_data.get("a", ev_data.get("person_id", ""))).strip_edges()
	if pid == "":
		var ppl: Array = Array(ev.get("people", []))
		if not ppl.is_empty():
			pid = str(ppl[0]).strip_edges()
	var pname: String = ""
	var r_idx: int = int(ev_data.get("realm_index", -1))
	if db != null and pid != "":
		var prec: Dictionary = db.peek_record("people", pid)
		if not prec.is_empty():
			pname = str(prec.get("name", pid)).strip_edges()
			if r_idx < 0:
				r_idx = int(prec.get("realm_index", 0))
	if pname == "":
		return ""
	const REALM_EN: PackedStringArray = ["Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation"]
	const REALM_VI: PackedStringArray = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]
	const DEATH_EN: PackedStringArray = [
		"%s (%s) passed away peacefully.",
		"%s (%s) breathed a quiet final breath at the close of a mortal span.",
		"%s (%s) departed the world in tranquil meditation.",
		"%s (%s) reached the end of lifespan and faded gently from the realm.",
		"%s (%s) closed a lifelong cultivation journey in serene stillness.",
		"%s (%s) laid down earthly pursuits and passed quietly beyond.",
		"%s (%s) sat in calm repose until lifespan ran its appointed course.",
		"%s (%s) slipped peacefully into rest, leaving behind quiet remembrance.",
	]
	const DEATH_VI: PackedStringArray = [
		"%s (%s) đã tọa hóa.",
		"%s (%s) thanh thản trút hơi thở cuối cùng khi thọ nguyên mãn hạn.",
		"%s (%s) lặng lẽ rời cõi đời trong lúc tĩnh tọa an nhiên.",
		"%s (%s) đi trọn quãng đường thọ mệnh và nhẹ nhàng tan vào đất trời.",
		"%s (%s) khép lại hành trình tu hành cả đời giữa khoảng lặng yên bình.",
		"%s (%s) gác lại trần duyên, thanh tịnh bước qua bến cuối kiếp người.",
		"%s (%s) an tọa trầm mặc cho tới khi khí số điểm tròn cuối đời.",
		"%s (%s) yên nghỉ giữa sự tưởng nhớ trầm lắng của người quen cũ.",
	]
	var ri: int = clampi(r_idx if r_idx >= 0 else 0, 0, REALM_EN.size() - 1)
	var eid_d: String = str(ev.get("id", "death:%s:%d" % [pid, int(ev.get("year", 0))])).strip_edges()
	var di: int = clampi(RngUtils.keyed_index("death_tpl:%s" % eid_d, DEATH_EN.size()), 0, DEATH_EN.size() - 1)
	if is_en:
		return DEATH_EN[di] % [pname, REALM_EN[ri]]
	return DEATH_VI[di] % [pname, REALM_VI[ri]]


static func _expand_npc_event_stub(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, tp: Dictionary, opts: Dictionary, locale: String
) -> String:
	return str(_expand_npc_event_stub_with_meta(db, ev, ev_data, tp, opts, locale).get("text", ""))


static func _expand_npc_event_stub_with_meta(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, tp: Dictionary, opts: Dictionary, locale: String
) -> Dictionary:
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	var tpl_id: String = str(
		ev_data.get("template_id", tp.get("template_id", ev_data.get("template", ev_data.get("event_id", ""))))
	).strip_edges()
	var title_s: String = str(tp.get("title", ev_data.get("title", ""))).strip_edges()
	var backing_loc: String = "en" if locale.begins_with("en") else "vi"
	if tpl_id != "":
		for dom in ["events_hooks", "events_stories", "events_templates"]:
			var hit: String = _lookup_overlay_field_ro(provider, dom, tpl_id, "title", backing_loc)
			if hit != "":
				title_s = hit
				break
	if title_s == "":
		var raw_t: String = str(ev.get("text", "")).strip_edges()
		var colon_i: int = raw_t.find(":")
		if colon_i > 0 and colon_i + 1 < raw_t.length():
			title_s = raw_t.substr(colon_i + 1).strip_edges().trim_suffix(".")
	if title_s == "":
		title_s = "a sudden jianghu incident" if backing_loc == "en" else "biến cố giang hồ"
	title_s = ProseComposer._strip_outer_quotes(title_s)

	var actor_id: String = str(tp.get("actor_id", "")).strip_edges()
	var target_id: String = str(tp.get("target_id", "")).strip_edges()
	var place_id: String = str(tp.get("place_id", "")).strip_edges()
	var ppl: Array = Array(ev.get("people", []))
	if actor_id == "" and ppl.size() >= 1:
		actor_id = str(ppl[0]).strip_edges()
	if target_id == "" and ppl.size() >= 2:
		target_id = str(ppl[1]).strip_edges()
	var pls: Array = Array(ev.get("places", []))
	if place_id == "" and pls.size() >= 1:
		place_id = str(pls[0]).strip_edges()

	var slots: Dictionary = {
		"actor_id": actor_id,
		"actor": str(tp.get("actor_name", "")).strip_edges(),
		"target_id": target_id,
		"place_id": place_id,
		"title": title_s,
		"outcome": "success" if bool(ev_data.get("success", tp.get("success", true))) else "setback",
	}
	var syn_ev := {
		"id": str(ev.get("id", "npc_ev:%s:%s" % [actor_id, tpl_id])),
		"year": int(ev.get("year", 0)),
		"season": int(ev.get("season", 0)),
		"type": "npc_event",
		"people": ppl,
		"places": pls,
		"items": [],
		"data": {"prose": {"comp_id": "npc_event", "slots": slots}},
	}
	return _compose_prose_event_with_meta_ro(syn_ev, db, opts, locale)


static func _lookup_overlay_field_ro(
	provider: Object, domain: String, rec_id: String, field: String, backing_loc: String
) -> String:
	if domain == "" or rec_id == "" or field == "":
		return ""
	if provider != null and provider.has_method(&"load_overlay_document"):
		var doc_v: Variant = provider.call(&"load_overlay_document", domain, backing_loc)
		if doc_v is Dictionary and (doc_v as Dictionary).get("records") is Dictionary:
			var recs: Dictionary = (doc_v as Dictionary)["records"] as Dictionary
			if recs.has(rec_id) and recs[rec_id] is Dictionary:
				var hit: String = str((recs[rec_id] as Dictionary).get(field, "")).strip_edges()
				if hit != "" and not hit.begins_with("[MISSING:"):
					return hit
	var path: String = "res://assets/data/l10n/%s/%s.json" % [backing_loc, domain]
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
			var recs2: Dictionary = (parsed as Dictionary)["records"] as Dictionary
			if recs2.has(rec_id) and recs2[rec_id] is Dictionary:
				var hit2: String = str((recs2[rec_id] as Dictionary).get(field, "")).strip_edges()
				if hit2 != "":
					return hit2
	return ""


## Pure read-only resolver for a cultivator's signature forged item name (`Backlog #3` & `#14`):
## checks `signature_forged_item_name`, `milestone_forged_parts`, `milestone_forged_name`,
## `signature_forged_item_id`, and forged items in `db.table_view("items")` owned/made by `pid`.
static func resolve_signature_forged_item_name(
	db: WorldDB, p: Dictionary, pid: String, opts: Dictionary = {}, locale: String = ""
) -> String:
	if p.is_empty():
		return ""
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	var eff_loc: String = locale if locale != "" else _resolve_locale(opts)
	var backing_loc: String = "vi" if eff_loc.begins_with("vi") else "en"

	var parts_v: Variant = p.get("milestone_forged_parts", p.get("signature_forged_parts", null))
	if parts_v is Dictionary and not (parts_v as Dictionary).is_empty():
		var np_res: String = ItemFactory.localize_item_name({"name_parts": parts_v}, provider, backing_loc, "", db)
		if np_res != "":
			return np_res

	var direct_nm: String = str(p.get("signature_forged_item_name", "")).strip_edges()
	if direct_nm != "":
		return ItemFactory.localize_item_name(direct_nm, provider, backing_loc, "", db)

	var ms_nm: String = str(p.get("milestone_forged_name", "")).strip_edges()
	if ms_nm != "":
		return ItemFactory.localize_item_name(ms_nm, provider, backing_loc, "", db)

	if db != null:
		var sig_id: String = str(p.get("signature_forged_item_id", "")).strip_edges()
		if sig_id != "":
			var irec: Dictionary = db.peek_record("items", sig_id)
			if not irec.is_empty():
				return ItemFactory.localize_item_name(irec, provider, backing_loc, "", db)
		var items_tbl: Dictionary = db.table_view("items")
		for raw_iv in items_tbl.values():
			if not (raw_iv is Dictionary):
				continue
			var it: Dictionary = raw_iv as Dictionary
			var mk_id: String = str(it.get("maker_id", "")).strip_edges()
			var ow_id: String = str(it.get("owner_id", "")).strip_edges()
			var is_sig: bool = bool(it.get("signature", it.get("forged_signature", false)))
			if mk_id == pid or (ow_id == pid and is_sig):
				var nm: String = ItemFactory.localize_item_name(it, provider, backing_loc, "", db)
				if nm != "":
					return nm
	return ""


## Pure read-only check whether [param pid] founded a branch clan or Dao Lineage (`Backlog #3`),
## checking real `w_world_ledgers.dao_lineages` ownership in addition to person flags.
static func has_founded_branch_clan(db: WorldDB, p: Dictionary, pid: String) -> bool:
	if bool(p.get("founded_branch_clan", false)) or bool(p.get("milestone_founded_clan", false)):
		return true
	if db == null or pid == "":
		return false
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var lins_v: Variant = led.get("dao_lineages", null)
	if lins_v is Dictionary:
		for raw_lv in (lins_v as Dictionary).values():
			if raw_lv is Dictionary and str((raw_lv as Dictionary).get("founder_id", "")).strip_edges() == pid:
				return true
	return false


static func _relics_held_by_person(
	db: WorldDB, pid: String, opts: Dictionary = {}, locale: String = ""
) -> Array:
	var out: Array = []
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var arts: Variant = led.get("artifacts", null)
	if not (arts is Dictionary):
		return out
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	var eff_loc: String = locale if locale != "" else _resolve_locale(opts)
	for iid in (arts as Dictionary):
		var art_v: Variant = (arts as Dictionary)[iid]
		if not (art_v is Dictionary):
			continue
		var art: Dictionary = art_v as Dictionary
		var held: bool = false
		for ev_v in Array(art.get("events", [])):
			if ev_v is Dictionary and str((ev_v as Dictionary).get("person_id", "")) == pid:
				held = true
				break
		if held:
			var nkey: String = str(art.get("named_key", ""))
			var disp_nm: String = ItemFactory.localize_item_name(
				str(art.get("name", iid)), provider, eff_loc, nkey, db
			)
			out.append({
				"item_id": str(art.get("item_id", iid)),
				"name": disp_nm if disp_nm != "" else str(art.get("name", iid)),
				"named_key": nkey,
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("item_id", "")) < str(b.get("item_id", ""))
	)
	return out


static func _project_agency_view(s: Object, db: WorldDB, p: Dictionary, pid: String) -> Dictionary:
	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary) or (ag_v as Dictionary).is_empty():
		return {}
	var rec_for_vis: Dictionary = p
	if str(p.get("id", "")).strip_edges() == "" and pid != "":
		rec_for_vis = p.duplicate(false)
		rec_for_vis["id"] = pid
	var visible: bool = false
	if s is GameSession:
		var vis: Dictionary = GameQuery.can_see_npc_agency(s as GameSession, rec_for_vis)
		visible = bool(vis.get("visible", false))
	else:
		visible = _is_observer_or_detached(s)
	if not visible:
		return {"visible": false}
	var ag: Dictionary = (ag_v as Dictionary).duplicate(true)
	ag["visible"] = true
	if ag.get("travel") is Dictionary:
		var tr: Dictionary = ag["travel"] as Dictionary
		var dest_id: String = str(tr.get("dest_id", ""))
		if dest_id != "":
			var drec: Dictionary = db.peek_record("places", dest_id)
			tr["dest_name"] = str(drec.get("name", dest_id)) if not drec.is_empty() else dest_id
	return ag


# --- World Ledgers Tab Builders ---------------------------------------------------


static func _eras_base_store(s: Object) -> Dictionary:
	if s == null:
		return {}
	if s.has_method(&"cache_get") and s.has_method(&"cache_put"):
		var existing: Variant = s.call(&"cache_get", "_chronicle_eras_base", null)
		if existing is Dictionary:
			return existing as Dictionary
		var fresh: Dictionary = {}
		s.call(&"cache_put", "_chronicle_eras_base", fresh)
		return fresh
	var rc_v: Variant = s.get("_read_cache")
	if rc_v is Dictionary:
		var rc: Dictionary = rc_v as Dictionary
		var existing2: Variant = rc.get("_chronicle_eras_base", null)
		if existing2 is Dictionary:
			return existing2 as Dictionary
		var fresh2: Dictionary = {}
		rc["_chronicle_eras_base"] = fresh2
		return fresh2
	return {}


static func _extract_exact_event_id(opts: Dictionary, filter_raw: Variant) -> String:
	var raw: String = str(opts.get("event_id", opts.get("cause_ref", ""))).strip_edges()
	if raw != "":
		return raw
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		raw = str(fd.get("event_id", fd.get("cause_ref", ""))).strip_edges()
	return raw


static func _fog_freshness_sig(s: Object, db: WorldDB, omniscient: bool) -> String:
	if omniscient:
		return "obs"
	var pl_id: String = _player_id(s)
	var pl_loc: String = ""
	if s != null and s.get("player") != null and s.get("player") is Object:
		pl_loc = str((s.get("player") as Object).get("location_id"))
	var know_n: int = 0
	var know_v: Variant = s.get("knowledge") if s != null else null
	if know_v != null and know_v is Object:
		var kp_v: Variant = (know_v as Object).get("places")
		if kp_v is Dictionary:
			know_n = (kp_v as Dictionary).size()
	var pties_n: int = db.ties_of_any(pl_id).size() if (db != null and pl_id != "") else 0
	return "m:%s:%s:%d:%d" % [pl_id, pl_loc, know_n, pties_n]


static func _encountered_people_set(s: Object, db: WorldDB, player_id: String) -> Dictionary:
	var known: Dictionary = {}
	if player_id != "":
		known[player_id] = true
		if db != null:
			for raw_t in db.ties_of_any(player_id):
				if raw_t is Dictionary:
					var ta: String = str((raw_t as Dictionary).get("a", ""))
					var tb: String = str((raw_t as Dictionary).get("b", ""))
					if ta != "":
						known[ta] = true
					if tb != "":
						known[tb] = true
	var pl_loc: String = ""
	if s != null and s.get("player") != null and s.get("player") is Object:
		pl_loc = str((s.get("player") as Object).get("location_id"))
	if pl_loc != "" and db != null:
		var ppl_view: Dictionary = db.table_view("people")
		for raw_pid in ppl_view.keys():
			var raw_p: Variant = ppl_view[raw_pid]
			if raw_p is Dictionary:
				var rec: Dictionary = raw_p as Dictionary
				if bool(rec.get("alive", true)) and str(rec.get("location_id", "")) == pl_loc:
					var pid: String = str(rec.get("id", raw_pid))
					if pid != "":
						known[pid] = true
	return known


static func _is_place_known_to_mortal(s: Object, db: WorldDB, place_id: String) -> bool:
	if place_id == "":
		return false
	var pl_loc: String = ""
	if s != null and s.get("player") != null and s.get("player") is Object:
		pl_loc = str((s.get("player") as Object).get("location_id"))
	if place_id == pl_loc:
		return true
	var know_v: Variant = s.get("knowledge") if s != null else null
	if know_v == null or not (know_v is Object):
		return false
	var kp_v: Variant = (know_v as Object).get("places")
	if not (kp_v is Dictionary) or not (kp_v as Dictionary).has(place_id):
		return false
	if db != null:
		var pl: Dictionary = db.peek_record("places", place_id)
		if bool(pl.get("hidden", false)):
			var found_v: Variant = (know_v as Object).get("found")
			var slot_s: String = str(pl.get("slot", ""))
			return found_v is Dictionary and slot_s != "" and (found_v as Dictionary).has(slot_s)
	return true


static func _matches_exact_era_event_id(r: Dictionary, exact_event_id: String) -> bool:
	if exact_event_id == "":
		return true
	if str(r.get("event_id", "")) == exact_event_id:
		return true
	if str(r.get("era_id", "")) == exact_event_id:
		return true
	var src_id: String = str(r.get("source_id", ""))
	if (
		src_id == exact_event_id
		or src_id == "hist_event:" + exact_event_id
		or src_id == "living_era:" + exact_event_id
		or src_id == "scripted_era:" + exact_event_id
		or src_id == "era_boundary:" + exact_event_id
	):
		return true
	if str(r.get("cause_ref", "")) == exact_event_id:
		return true
	return false


static func _hydrate_static_era_rows(
	db: WorldDB, gd: GameData, led: Dictionary, is_en: bool, opts: Dictionary = {}, locale: String = ""
) -> Dictionary:
	var hist_text_map: Dictionary = _history_event_lookup(gd)
	var hist_names: Dictionary = _history_entity_name_lookup(gd)
	var boundary_map: Dictionary = _era_boundary_lookup(gd)
	var l_prov: Object = _QCommon._active_l10n_provider(null)
	var use_overlay: bool = false
	if l_prov != null and l_prov.has_method(&"resolve_optional_data") and l_prov.has_method(&"active_locale"):
		var prov_loc: String = str(l_prov.call(&"active_locale")).strip_edges().to_lower()
		use_overlay = prov_loc.begins_with("en") if is_en else prov_loc.begins_with("vi")
	var static_rows: Array = []
	var seen_source_ids: Dictionary = {}
	var seen_event_ids: Dictionary = {}

	for raw_e in Array(led.get("eras", [])):
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = (raw_e as Dictionary).duplicate(true)
		var src_id: String = str(e.get("source_id", "")).strip_edges()
		var eid: String = str(e.get("event_id", "")).strip_edges()
		var era_id: String = str(e.get("era_id", "")).strip_edges()
		var kind_low: String = str(e.get("kind", "")).strip_edges().to_lower()
		if src_id != "":
			if seen_source_ids.has(src_id):
				continue
			seen_source_ids[src_id] = true
		if eid != "":
			seen_event_ids[eid] = true

		# Hydrate Era Boundary spans (observer_mode.json uses from_year/to_year; world_history uses from/to).
		if kind_low == "boundary":
			var b_meta: Dictionary = _match_era_boundary(e, boundary_map)
			if not b_meta.is_empty():
				var cur_sy: int = int(e.get("start_year", e.get("year", 0)))
				var cur_ey: int = int(e.get("end_year", cur_sy))
				var b_sy: int = int(b_meta.get("start_year", cur_sy))
				var b_ey: int = int(b_meta.get("end_year", b_sy))
				if cur_ey <= cur_sy and b_ey > b_sy:
					e["start_year"] = b_sy
					e["end_year"] = b_ey
					e["year"] = b_sy
				if str(e.get("name", "")).strip_edges() == "" and str(b_meta.get("name", "")) != "":
					e["name"] = str(b_meta["name"])
				if str(e.get("name_hv", "")).strip_edges() == "" and str(b_meta.get("name_hv", "")) != "":
					e["name_hv"] = str(b_meta["name_hv"])
				if str(e.get("text_en", "")).strip_edges() == "" and str(b_meta.get("gist", "")) != "":
					e["text_en"] = str(b_meta["gist"])
				if str(e.get("text_vi", "")).strip_edges() == "" and str(b_meta.get("gist", "")) != "":
					e["text_vi"] = str(b_meta["gist"])

		# Hydrate compact historical event entries from db.events, static world_history.json, and Tier-2 overlay.
		var hev: Dictionary = {}
		var hid: String = ""
		if src_id.begins_with("hist_event:"):
			hid = src_id.substr("hist_event:".length())
			var hev_v: Variant = hist_text_map.get(hid, null)
			if hev_v is Dictionary:
				hev = hev_v as Dictionary
		var is_secret: bool = bool(e.get("secret", false)) or bool(hev.get("secret", false))
		e["secret"] = is_secret
		var t_vi: String = str(e.get("text_vi", e.get("text", "")))
		var t_en: String = str(e.get("text_en", ""))
		if t_vi == "" or t_en == "":
			if eid != "":
				var db_ev: Dictionary = db.peek_record("events", eid)
				if not db_ev.is_empty():
					if ProseComposer.has_composer_payload(db_ev):
						var composed_st: String = _compose_prose_event_ro(db_ev, db, opts, locale)
						if composed_st != "":
							if is_en:
								t_en = composed_st
							else:
								t_vi = composed_st
					if t_vi == "":
						t_vi = str(db_ev.get("text", ""))
					var db_evd: Variant = db_ev.get("data", null)
					if db_evd is Dictionary and t_en == "":
						t_en = str((db_evd as Dictionary).get("text_en", ""))
			if not hev.is_empty():
				if t_vi == "":
					t_vi = str(hev.get("text_vi", ""))
				if t_en == "":
					t_en = str(hev.get("text_en", ""))
		var overlay_title: String = ""
		if use_overlay and hid != "":
			var ov_txt: String = str(l_prov.call(&"resolve_optional_data", "world_history", hid, "text")).strip_edges()
			if ov_txt != "":
				if is_en:
					t_en = ov_txt
				else:
					t_vi = ov_txt
			overlay_title = str(l_prov.call(&"resolve_optional_data", "world_history", hid, "title")).strip_edges()
			if overlay_title == "":
				overlay_title = str(l_prov.call(&"resolve_optional_data", "world_history", hid, "headline")).strip_edges()

		e["text_vi"] = t_vi
		e["text_en"] = t_en
		var display_text: String = t_en if (is_en and t_en != "") else (t_vi if t_vi != "" else t_en)
		e["text"] = display_text

		var archived: Dictionary = e.get("archived_names", {}) as Dictionary if e.get("archived_names") is Dictionary else {}
		var hist_people_names: Dictionary = hist_names.get("people", {}) as Dictionary
		var hist_sect_names: Dictionary = hist_names.get("sects", {}) as Dictionary
		var ppl_fallback: Dictionary = hist_people_names if archived.is_empty() else archived
		var sect_fallback: Dictionary = hist_sect_names if archived.is_empty() else archived
		if not archived.is_empty():
			ppl_fallback = hist_people_names.duplicate()
			ppl_fallback.merge(archived, true)
			sect_fallback = hist_sect_names.duplicate()
			sect_fallback.merge(archived, true)
		e["resolved_people"] = _resolve_names_list(db, "people", Array(e.get("people", [])), ppl_fallback)
		e["resolved_sects"] = _resolve_names_list(db, "sects", Array(e.get("sects", [])), sect_fallback)
		e["resolved_places"] = _resolve_names_list(db, "places", Array(e.get("places", [])), archived, is_en)

		var nm: String = str(e.get("name", "")).strip_edges()
		var nm_hv: String = str(e.get("name_hv", nm)).strip_edges()
		if kind_low == "boundary":
			var b_title: String = (nm if (is_en and nm != "") else (nm_hv if nm_hv != "" else nm))
			if b_title != "":
				e["title"] = b_title
			elif str(e.get("title", "")).strip_edges() == "":
				e["title"] = _build_history_event_title(e, hev, display_text, is_en)
		else:
			var cur_title: String = overlay_title if overlay_title != "" else str(e.get("title", e.get("headline", ""))).strip_edges()
			if cur_title == "" or _is_raw_chronicle_id(cur_title, era_id, src_id):
				if nm != "" and not _is_raw_chronicle_id(nm, era_id, src_id):
					cur_title = nm if (is_en or nm_hv == "") else nm_hv
				else:
					cur_title = _build_history_event_title(e, hev, display_text, is_en)
			e["title"] = cur_title
		static_rows.append(e)

	return {
		"rows": static_rows,
		"seen_source_ids": seen_source_ids,
		"seen_event_ids": seen_event_ids,
	}


static func _make_live_era_row(
	db: WorldDB, ev: Dictionary, is_living_era: bool, is_en: bool, opts: Dictionary = {}, locale: String = ""
) -> Dictionary:
	var eid: String = str(ev.get("id", "")).strip_edges()
	var ev_type: String = str(ev.get("type", "")).strip_edges()
	var evd: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var we_v: Variant = evd.get("world_eras", null)
	var yr: int = int(ev.get("year", 0))
	var t_vi: String = str(ev.get("text", ""))
	var t_en: String = str(evd.get("text_en", ""))
	var eff_loc: String = locale if locale != "" else ("en" if is_en else "vi")
	var rendered_era: String = _render_event_display_text(db, ev, opts, eff_loc, is_en)
	var display_text: String = rendered_era if rendered_era != "" else (t_en if (is_en and t_en != "") else t_vi)
	if rendered_era != "":
		if is_en:
			t_en = rendered_era
		else:
			t_vi = rendered_era
	var src_id: String = ("living_era:" if is_living_era else "scripted_era:") + eid
	return {
		"seq": 1000000 + _event_id_num(eid),
		"era_id": eid,
		"source_id": src_id,
		"kind": "living_era" if is_living_era else "scripted_era",
		"type": ev_type,
		"year": yr,
		"season": int(ev.get("season", 0)),
		"start_year": yr,
		"end_year": yr,
		"name": ev_type,
		"name_hv": ev_type,
		"title": display_text,
		"text": display_text,
		"text_vi": t_vi,
		"text_en": t_en,
		"people": Array(ev.get("people", [])).duplicate(true),
		"sects": [],
		"places": Array(ev.get("places", [])).duplicate(true),
		"event_id": eid,
		"cause_ref": str(evd.get("cause_ref", "")),
		"tier": "living_era" if is_living_era else "scripted_era",
		"era_index": int(evd.get("era_index", -1)),
		"world_eras": (we_v as Dictionary).duplicate(true) if we_v is Dictionary else {},
		"secret": bool(evd.get("secret", false)),
		"resolved_people": _resolve_names_list(db, "people", Array(ev.get("people", [])), {}),
		"resolved_sects": [],
		"resolved_places": _resolve_names_list(db, "places", Array(ev.get("places", [])), {}, is_en),
	}


static func _ledger_base_cache_dict(s: Object) -> Dictionary:
	if s == null:
		return {}
	if s.has_method(&"cache_get") and s.has_method(&"cache_put"):
		var existing: Variant = s.call(&"cache_get", "_ledger_raw_cache", null)
		if existing is Dictionary:
			return existing as Dictionary
		var fresh: Dictionary = {}
		s.call(&"cache_put", "_ledger_raw_cache", fresh)
		return fresh
	var rc_v: Variant = s.get("_read_cache")
	if rc_v is Dictionary:
		var rc: Dictionary = rc_v as Dictionary
		var existing2: Variant = rc.get("_ledger_raw_cache", null)
		if existing2 is Dictionary:
			return existing2 as Dictionary
		var fresh2: Dictionary = {}
		rc["_ledger_raw_cache"] = fresh2
		return fresh2
	return {}


static func _compute_ledger_metadata(s: Object, tab_norm: String, rows: Array) -> Dictionary:
	var cur_yr: int = 1200
	if s != null:
		if s.has_method(&"season_index"):
			cur_yr = maxi(1200, int(int(s.call(&"season_index")) / 4))
		elif s.get("year") != null:
			cur_yr = maxi(1200, int(s.get("year")))
	var min_yr: int = 1200
	var max_yr: int = cur_yr
	var has_any_yr: bool = false
	var counts_by_century: Dictionary = {}
	var chapters: Array = []
	var seen_chapter_ids: Dictionary = {}

	for raw_r in rows:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var y: int = -1
		var ey: int = -1
		match tab_norm:
			"eras":
				y = int(r.get("start_year", r.get("year", 0)))
				ey = int(r.get("end_year", y))
				var k: String = str(r.get("kind", "")).to_lower()
				if k == "boundary" or k == "living_era" or k == "scripted_era":
					var sp_id: String = str(r.get("era_id", r.get("source_id", "")))
					if sp_id == "" or not seen_chapter_ids.has(sp_id):
						if sp_id != "":
							seen_chapter_ids[sp_id] = true
						chapters.append({
							"era_id": sp_id,
							"title": str(r.get("title", r.get("name", ""))),
							"start_year": y,
							"end_year": maxi(y, ey),
						})
			"wars":
				y = int(r.get("start_year", 0))
				ey = int(r.get("end_year", -1))
				if ey < 0:
					ey = y
			"dynasties":
				y = int(r.get("founded_year", 0))
				ey = int(r.get("fell_year", -1))
				if ey < 0:
					ey = cur_yr
			"artifacts":
				var evs: Array = Array(r.get("events", []))
				if not evs.is_empty() and evs[0] is Dictionary:
					y = int((evs[0] as Dictionary).get("year", 0))
					ey = int((evs[evs.size() - 1] as Dictionary).get("year", y))
		if y >= 0:
			if not has_any_yr:
				min_yr = mini(min_yr, y)
				has_any_yr = true
			else:
				min_yr = mini(min_yr, y)
			max_yr = maxi(max_yr, maxi(y, ey))
			var c_start: int = int(floorf(float(y) / 100.0)) * 100
			counts_by_century[c_start] = int(counts_by_century.get(c_start, 0)) + 1

	if tab_norm == "eras":
		min_yr = mini(min_yr, 0)
	var start_c: int = int(floorf(float(min_yr) / 100.0)) * 100
	var end_c: int = int(floorf(float(max_yr) / 100.0)) * 100
	var histogram: Array = []
	var c_yr: int = start_c
	while c_yr <= end_c:
		histogram.append({
			"start_year": c_yr,
			"end_year": c_yr + 99,
			"count": int(counts_by_century.get(c_yr, 0)),
		})
		c_yr += 100
	return {
		"min_year": min_yr,
		"max_year": max_yr,
		"year_histogram": histogram,
		"era_chapters": chapters,
	}


static func _memoized_ledger_base(
	s: Object,
	db: WorldDB,
	gd: GameData,
	led: Dictionary,
	tab_norm: String,
	is_en: bool,
	locale: String,
	omniscient: bool,
	rev: int,
	fresh_sig: String,
	opts: Dictionary = {}
) -> Dictionary:
	var store: Dictionary = _ledger_base_cache_dict(s)
	var base_key: String = "%d|%s|%s|%s|%s" % [
		rev, tab_norm, locale, "obs" if omniscient else _player_id(s), fresh_sig
	]
	var hit: Variant = store.get(base_key, null)
	if hit is Dictionary:
		return hit as Dictionary

	var raw_rows: Array = []
	match tab_norm:
		"eras":
			raw_rows = _build_eras_raw_rows(s, db, gd, led, is_en, locale, omniscient, opts)
		"wars":
			raw_rows = _build_wars_raw_rows(db, led)
		"dynasties":
			raw_rows = _build_dynasties_raw_rows(db, led)
		"artifacts":
			raw_rows = _build_artifacts_raw_rows(s, db, led, omniscient, opts, locale)

	var meta: Dictionary = _compute_ledger_metadata(s, tab_norm, raw_rows)
	var bundle := {
		"rows": raw_rows,
		"min_year": int(meta["min_year"]),
		"max_year": int(meta["max_year"]),
		"year_histogram": meta["year_histogram"],
		"era_chapters": meta["era_chapters"],
	}
	if s != null:
		while not store.has(base_key) and store.size() >= 16:
			store.erase(store.keys()[0])
		store[base_key] = bundle
	return bundle


static func _build_eras_raw_rows(
	s: Object,
	db: WorldDB,
	gd: GameData,
	led: Dictionary,
	is_en: bool,
	locale: String,
	omniscient: bool,
	opts: Dictionary = {}
) -> Array:
	var store: Dictionary = _eras_base_store(s)
	var led_eras_n: int = Array(led.get("eras", [])).size()
	var led_seq: int = int(led.get("next_seq", 0))
	var static_sig: String = "%d:%d:%s" % [led_eras_n, led_seq, locale]
	var static_rows: Array = []
	var seen_source_ids: Dictionary = {}
	var seen_event_ids: Dictionary = {}

	if str(store.get("static_sig", "")) == static_sig and store.get("static_rows") is Array:
		static_rows = store["static_rows"] as Array
		seen_source_ids = (store.get("seen_source_ids", {}) as Dictionary).duplicate()
		seen_event_ids = (store.get("seen_event_ids", {}) as Dictionary).duplicate()
	else:
		var hyd: Dictionary = _hydrate_static_era_rows(db, gd, led, is_en, opts, locale)
		static_rows = hyd["rows"] as Array
		seen_source_ids = (hyd["seen_source_ids"] as Dictionary).duplicate()
		seen_event_ids = (hyd["seen_event_ids"] as Dictionary).duplicate()
		if s != null:
			store["static_sig"] = static_sig
			store["static_rows"] = static_rows
			store["seen_source_ids"] = seen_source_ids.duplicate()
			store["seen_event_ids"] = seen_event_ids.duplicate()

	# 2. Incrementally merge live WorldTicker living-era events & ScriptedWorldEvents (data.world_eras)
	#    without rescanning the entire events table when db.count("events") has not grown.
	var ev_count: int = db.count("events")
	var live_rows: Array = []
	var seen_living_yr_type: Dictionary = {}
	var live_same_locale: bool = str(store.get("live_locale", "")) == locale
	var cached_ev_count: int = int(store.get("live_ev_count", -1))
	if live_same_locale and cached_ev_count == ev_count and store.get("live_rows") is Array:
		live_rows = store["live_rows"] as Array
		seen_living_yr_type = (store.get("seen_living_yr_type", {}) as Dictionary).duplicate()
		for lr_v in live_rows:
			if lr_v is Dictionary:
				var lr: Dictionary = lr_v as Dictionary
				var lsid: String = str(lr.get("source_id", ""))
				var leid: String = str(lr.get("event_id", ""))
				if lsid != "":
					seen_source_ids[lsid] = true
				if leid != "":
					seen_event_ids[leid] = true
	else:
		var ev_tbl: Dictionary = db.table_view("events")
		var incremental_ok: bool = (
			live_same_locale
			and cached_ev_count >= 0
			and ev_count > cached_ev_count
			and store.get("live_rows") is Array
			and store.get("live_scanned_ids") is Dictionary
		)
		var scanned_ids: Dictionary = {}
		if incremental_ok:
			live_rows = (store["live_rows"] as Array).duplicate()
			seen_living_yr_type = (store.get("seen_living_yr_type", {}) as Dictionary).duplicate()
			scanned_ids = (store["live_scanned_ids"] as Dictionary).duplicate()
			for lr_v in live_rows:
				if lr_v is Dictionary:
					var lr: Dictionary = lr_v as Dictionary
					var lsid: String = str(lr.get("source_id", ""))
					var leid: String = str(lr.get("event_id", ""))
					if lsid != "":
						seen_source_ids[lsid] = true
					if leid != "":
						seen_event_ids[leid] = true
		for raw_eid in ev_tbl:
			var eid_k: String = str(raw_eid).strip_edges()
			if eid_k == "" or scanned_ids.has(eid_k):
				continue
			scanned_ids[eid_k] = true
			if seen_event_ids.has(eid_k):
				continue
			var raw_ev: Variant = ev_tbl[raw_eid]
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var ev_type: String = str(ev.get("type", "")).strip_edges()
			var evd: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
			var is_living_era: bool = ev_type in LIVING_ERA_EVENT_TYPES
			var is_macro_live: bool = _MACRO_EVENT_TYPES.has(ev_type) and not is_living_era
			var is_scripted_era: bool = false
			var we_v: Variant = evd.get("world_eras", null)
			if we_v is Dictionary and not (we_v as Dictionary).is_empty():
				for wk in (we_v as Dictionary):
					var wval: Variant = (we_v as Dictionary)[wk]
					if (wval is int and int(wval) > 0) or (wval is float and float(wval) > 0.0) or (wval is String and str(wval) != "") or (wval is bool and bool(wval)):
						is_scripted_era = true
						break
			if not is_living_era and not is_scripted_era and not is_macro_live:
				continue
			var src_id: String = (
				"living_era:" if is_living_era else ("macro_era:" if is_macro_live else "scripted_era:")
			) + eid_k
			if seen_source_ids.has(src_id):
				continue
			seen_source_ids[src_id] = true
			seen_event_ids[eid_k] = true
			if is_living_era:
				seen_living_yr_type["%d|%s" % [int(ev.get("year", 0)), ev_type]] = true
			var lrow: Dictionary = _make_live_era_row(db, ev, is_living_era, is_en, opts, locale)
			if is_macro_live:
				lrow["source_id"] = src_id
				lrow["kind"] = ev_type
				lrow["tier"] = "continental_macro"
			live_rows.append(lrow)
		if s != null:
			store["live_locale"] = locale
			store["live_ev_count"] = ev_count
			store["live_rows"] = live_rows
			store["seen_living_yr_type"] = seen_living_yr_type.duplicate()
			store["live_scanned_ids"] = scanned_ids

	var rows: Array = []
	rows.append_array(static_rows)
	rows.append_array(live_rows)

	# 3. Also surface any `world:w_living_eras.fired` entries without a backing event record.
	var w_living: Dictionary = db.peek_record("world", _WorldLedgers.LIVING_ERAS_WORLD_ID)
	var fired_v: Variant = w_living.get("fired", null)
	if fired_v is Dictionary:
		var yr_keys: Array = (fired_v as Dictionary).keys()
		yr_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(str(a)) < int(str(b)))
		for yr_k in yr_keys:
			var yr_i: int = int(str(yr_k))
			var ev_tp: String = str((fired_v as Dictionary)[yr_k]).strip_edges()
			if ev_tp == "" or seen_living_yr_type.has("%d|%s" % [yr_i, ev_tp]):
				continue
			var src_id: String = "w_living_eras:%d:%s" % [yr_i, ev_tp]
			if seen_source_ids.has(src_id):
				continue
			seen_source_ids[src_id] = true
			var liv_title_en: String = _living_era_title(ev_tp, true)
			var liv_title_vi: String = _living_era_title(ev_tp, false)
			var liv_title: String = liv_title_en if is_en else liv_title_vi
			rows.append({
				"seq": 2000000 + yr_i,
				"era_id": src_id,
				"source_id": src_id,
				"kind": "living_era",
				"type": ev_tp,
				"year": yr_i,
				"season": 0,
				"start_year": yr_i,
				"end_year": yr_i,
				"name": liv_title_en,
				"name_hv": liv_title_vi,
				"title": liv_title,
				"text": "%s (Y%d)" % [liv_title, yr_i],
				"text_vi": "%s (Năm %d)" % [liv_title_vi, yr_i],
				"text_en": "%s (Y%d)" % [liv_title_en, yr_i],
				"people": [],
				"sects": [],
				"places": [],
				"event_id": "",
				"tier": "living_era",
				"secret": false,
				"resolved_people": [],
				"resolved_sects": [],
				"resolved_places": [],
			})

	# Fog-of-war gating once for this mode/player so metadata & filters never leak secret rows.
	if omniscient:
		return rows
	var player_id: String = _player_id(s)
	var visible_rows: Array = []
	for row_v in rows:
		var r: Dictionary = row_v as Dictionary
		if bool(r.get("secret", false)):
			if player_id == "" or not Array(r.get("people", [])).has(player_id):
				continue
		visible_rows.append(r)
	return visible_rows


static func _filter_sort_eras_rows(
	s: Object,
	db: WorldDB,
	rows: Array,
	norm_query: String,
	filter_raw: Variant,
	exact_event_id: String,
	sort_norm: String,
	is_en: bool,
	omniscient: bool,
	opts: Dictionary = {},
	locale: String = ""
) -> Array:
	var player_id: String = _player_id(s)
	var filtered: Array = []
	for row_v in rows:
		var r: Dictionary = row_v as Dictionary
		if exact_event_id != "" and not _matches_exact_era_event_id(r, exact_event_id):
			continue
		if not _matches_era_filter(r, filter_raw):
			continue
		if norm_query != "" and not _matches_era_query(r, norm_query):
			continue
		var r_copy: Dictionary = r.duplicate(true)
		r_copy["importance_tier"] = event_importance_tier(r_copy)
		filtered.append(r_copy)

	# Direct O(1) lookup fallback when tracing an exact WorldDB event_id (e.g. "e12") via "Why did this happen?".
	if exact_event_id != "" and filtered.is_empty():
		var direct_ev: Dictionary = db.peek_record("events", exact_event_id)
		if not direct_ev.is_empty():
			var devd: Dictionary = direct_ev.get("data", {}) as Dictionary if direct_ev.get("data") is Dictionary else {}
			var dev_secret: bool = bool(devd.get("secret", false))
			if omniscient or not dev_secret or (player_id != "" and Array(direct_ev.get("people", [])).has(player_id)):
				var d_row: Dictionary = _make_live_era_row(db, direct_ev, false, is_en, opts, locale)
				d_row["kind"] = str(direct_ev.get("type", "event"))
				d_row["tier"] = "event"
				d_row["source_id"] = exact_event_id
				d_row["importance_tier"] = event_importance_tier(direct_ev)
				if _matches_era_filter(d_row, filter_raw) and (norm_query == "" or _matches_era_query(d_row, norm_query)):
					filtered.append(d_row)

	if sort_norm == "importance" or bool(opts.get("importance_ranked", false)):
		var rank_lim: int = maxi(filtered.size(), int(opts.get("page_size", DEFAULT_PAGE_SIZE)))
		if opts.has("rank_limit"):
			rank_lim = clampi(int(opts.get("rank_limit", 50)), 1, MAX_PAGE_SIZE)
		return rank_chronicle_events(filtered, rank_lim, opts)

	var desc: bool = (sort_norm == "newest" or sort_norm == "desc")
	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a.get("year", a.get("start_year", 0)))
		var yb: int = int(b.get("year", b.get("start_year", 0)))
		if ya != yb:
			return ya > yb if desc else ya < yb
		var sa: int = int(a.get("season", 0))
		var sb: int = int(b.get("season", 0))
		if sa != sb:
			return sa > sb if desc else sa < sb
		var qa: int = int(a.get("seq", 0))
		var qb: int = int(b.get("seq", 0))
		if qa != qb:
			return qa > qb if desc else qa < qb
		return str(a.get("era_id", "")) < str(b.get("era_id", ""))
	)
	return filtered


static func _build_wars_raw_rows(db: WorldDB, led: Dictionary) -> Array:
	var rows: Array = []
	var seen_war_ids: Dictionary = {}
	for raw_w in Array(led.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = (raw_w as Dictionary).duplicate(true)
		var wid: String = str(w.get("war_id", ""))
		if wid != "":
			seen_war_ids[wid] = true
		_enrich_war_display(db, w)
		rows.append(w)

	# Pure read-only merge of any operational w_wars not yet mirrored into w_world_ledgers.wars.
	var w_live: Dictionary = db.peek_record("world", _WorldLedgers.WARS_WORLD_ID)
	for raw_lw in Array(w_live.get("wars", [])):
		if not (raw_lw is Dictionary):
			continue
		var lw: Dictionary = raw_lw as Dictionary
		var wid: String = str(lw.get("id", "")).strip_edges()
		if wid == "" or seen_war_ids.has(wid):
			continue
		seen_war_ids[wid] = true
		var aid: String = str(lw.get("a", ""))
		var did: String = str(lw.get("d", ""))
		var began: Array = Array(lw.get("began", []))
		var w_copy := {
			"seq": 1000000 + rows.size(),
			"war_id": wid,
			"source_id": "w_wars:" + wid,
			"ordinal_name": str(lw.get("ordinal_name", "")),
			"name_hv": str(lw.get("name_hv", "")),
			"attacker_id": aid,
			"defender_id": did,
			"sides": [[aid], [did]],
			"start_year": int(began[0]) if began.size() >= 1 else 0,
			"start_season": int(began[1]) if began.size() >= 2 else 0,
			"end_year": -1,
			"end_season": -1,
			"status": "active",
			"outcome": "",
			"treaty_kind": "",
			"casualties": 0,
			"commanders": [],
			"transferred_places": [],
			"key_battles": [],
			"cause_ref": str(lw.get("cause_ref", "")),
			"archived_names": {},
		}
		_enrich_war_display(db, w_copy)
		rows.append(w_copy)
	return rows


static func _filter_sort_wars_rows(
	rows: Array, norm_query: String, filter_raw: Variant, exact_event_id: String, sort_norm: String
) -> Array:
	var filtered: Array = []
	for row_v in rows:
		var w: Dictionary = row_v as Dictionary
		if exact_event_id != "":
			if (
				str(w.get("war_id", "")) != exact_event_id
				and str(w.get("source_id", "")) != exact_event_id
				and str(w.get("cause_ref", "")) != exact_event_id
			):
				continue
		if not _matches_war_filter(w, filter_raw):
			continue
		if norm_query != "" and not _matches_war_query(w, norm_query):
			continue
		filtered.append(w)

	if sort_norm == "casualties":
		filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ca: int = int(a.get("casualties", 0))
			var cb: int = int(b.get("casualties", 0))
			if ca != cb:
				return ca > cb
			return int(a.get("seq", 0)) < int(b.get("seq", 0))
		)
	else:
		var desc: bool = (sort_norm == "newest" or sort_norm == "desc")
		filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("start_year", 0))
			var yb: int = int(b.get("start_year", 0))
			if ya != yb:
				return ya > yb if desc else ya < yb
			var sa: int = int(a.get("start_season", 0))
			var sb: int = int(b.get("start_season", 0))
			if sa != sb:
				return sa > sb if desc else sa < sb
			return int(a.get("seq", 0)) > int(b.get("seq", 0)) if desc else int(a.get("seq", 0)) < int(b.get("seq", 0))
		)
	return filtered


static func _build_dynasties_raw_rows(db: WorldDB, led: Dictionary) -> Array:
	var rows: Array = []
	var dyn_v: Variant = led.get("dynasties", null)
	if not (dyn_v is Dictionary):
		return rows
	var dyn: Dictionary = dyn_v as Dictionary
	var sids: Array = dyn.keys()
	sids.sort()
	for sid_v in sids:
		var sid: String = str(sid_v)
		var raw_list: Variant = dyn[sid_v]
		if not (raw_list is Array):
			continue
		var srec: Dictionary = db.peek_record("sects", sid)
		var sect_name: String = str(srec.get("name", "")) if not srec.is_empty() else ""
		var sect_status: String = str(srec.get("status", "active")) if not srec.is_empty() else "active"
		var founded_year: int = int(srec.get("founded_year", 0)) if not srec.is_empty() else 0
		var fell_year: int = int(srec.get("fell_year", -1)) if not srec.is_empty() else -1
		var tenures: Array = []
		var has_lost_lineage: bool = false
		var cur_leader_id: String = str(srec.get("leader_id", "")) if not srec.is_empty() else ""
		var cur_leader_name: String = ""
		for raw_t in raw_list as Array:
			if not (raw_t is Dictionary):
				continue
			var t: Dictionary = (raw_t as Dictionary).duplicate(true)
			if sect_name == "" and str(t.get("sect_name", "")) != "":
				sect_name = str(t.get("sect_name", ""))
			if bool(t.get("earlier_lineage_lost", false)):
				has_lost_lineage = true
			var lid: String = str(t.get("leader_id", ""))
			if lid != "" and str(t.get("leader_name", "")) == "":
				var lrec: Dictionary = db.peek_record("people", lid)
				t["leader_name"] = str(lrec.get("name", lid)) if not lrec.is_empty() else lid
			if int(t.get("end_year", -1)) < 0 and not bool(t.get("earlier_lineage_lost", false)) and lid != "":
				cur_leader_id = lid
				cur_leader_name = str(t.get("leader_name", lid))
			if str(t.get("end_reason", "")) == "sect_fallen" and sect_status != "fallen":
				sect_status = "fallen"
				if fell_year < 0 and int(t.get("end_year", -1)) >= 0:
					fell_year = int(t.get("end_year", -1))
			tenures.append(t)
		tenures.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("start_year", 0))
			var yb: int = int(b.get("start_year", 0))
			if ya != yb:
				return ya < yb
			var sa: int = int(a.get("start_season", 0))
			var sb: int = int(b.get("start_season", 0))
			if sa != sb:
				return sa < sb
			return int(a.get("seq", 0)) < int(b.get("seq", 0))
		)
		if sect_name == "":
			sect_name = sid
		if cur_leader_name == "" and cur_leader_id != "":
			var clrec: Dictionary = db.peek_record("people", cur_leader_id)
			cur_leader_name = str(clrec.get("name", cur_leader_id)) if not clrec.is_empty() else cur_leader_id
		rows.append({
			"sect_id": sid,
			"sect_name": sect_name,
			"sect_status": sect_status,
			"founded_year": founded_year,
			"fell_year": fell_year,
			"current_leader_id": cur_leader_id,
			"current_leader_name": cur_leader_name,
			"has_lost_lineage": has_lost_lineage,
			"tenure_count": tenures.size(),
			"tenures": tenures,
		})
	return rows


static func _filter_sort_dynasties_rows(
	base_rows: Array, norm_query: String, filter_raw: Variant, sort_norm: String
) -> Array:
	var rows: Array = []
	for item_v in base_rows:
		var item: Dictionary = item_v as Dictionary
		if not _matches_dynasty_filter(item, filter_raw):
			continue
		if norm_query != "" and not _matches_dynasty_query(item, norm_query):
			continue
		rows.append(item)

	if sort_norm == "founded":
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: int = int(a.get("founded_year", 0))
			var fb: int = int(b.get("founded_year", 0))
			if fa != fb:
				return fa < fb
			return str(a.get("sect_id", "")) < str(b.get("sect_id", ""))
		)
	elif sort_norm == "tenures":
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a.get("tenure_count", 0))
			var tb: int = int(b.get("tenure_count", 0))
			if ta != tb:
				return ta > tb
			return str(a.get("sect_id", "")) < str(b.get("sect_id", ""))
		)
	else:
		var fold_by_id: Dictionary = {}
		for r in rows:
			var sid: String = str((r as Dictionary).get("sect_id", ""))
			fold_by_id[sid] = TextNorm.fold(str((r as Dictionary).get("sect_name", "")))
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa_id: String = str(a.get("sect_id", ""))
			var sb_id: String = str(b.get("sect_id", ""))
			var na: String = str(fold_by_id.get(sa_id, ""))
			var nb: String = str(fold_by_id.get(sb_id, ""))
			if na != nb:
				return na < nb
			return sa_id < sb_id
		)
	return rows


static func _build_artifacts_raw_rows(
	s: Object,
	db: WorldDB,
	led: Dictionary,
	omniscient: bool,
	opts: Dictionary = {},
	locale: String = ""
) -> Array:
	var rows: Array = []
	var arts_v: Variant = led.get("artifacts", null)
	if not (arts_v is Dictionary):
		return rows
	var opt_loc: Variant = opts.get("loc", null)
	var art_provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	var eff_locale: String = locale if locale != "" else _resolve_locale(opts)
	var player_id: String = _player_id(s)
	var encountered: Dictionary = {} if omniscient else _encountered_people_set(s, db, player_id)
	var arts: Dictionary = arts_v as Dictionary
	var iids: Array = arts.keys()
	iids.sort()
	for iid_v in iids:
		var iid: String = str(iid_v)
		var raw_art: Variant = arts[iid_v]
		if not (raw_art is Dictionary):
			continue
		var art: Dictionary = (raw_art as Dictionary).duplicate(true)
		var events: Array = Array(art.get("events", [])).duplicate(true)
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("seq", 0)) < int(b.get("seq", 0))
		)
		var rt_item: Dictionary = db.peek_record("items", iid)
		var cur_holder_id: String = ""
		var cur_holder_name: String = ""
		var cur_place_id: String = ""
		var cur_place_name: String = ""
		var status: String = "unknown"
		if not rt_item.is_empty():
			var oid: String = str(rt_item.get("owner_id", "")).strip_edges()
			if oid != "" and db.has_record("people", oid):
				cur_holder_id = oid
				var hrec: Dictionary = db.peek_record("people", oid)
				cur_holder_name = str(hrec.get("name", oid))
				cur_place_id = str(hrec.get("location_id", ""))
				if cur_place_id != "":
					cur_place_name = str(db.peek_record("places", cur_place_id).get("name", cur_place_id))
				status = "held"
			elif bool(rt_item.get("lost", false)) or (oid != "" and db.has_record("places", oid)):
				cur_place_id = oid if db.has_record("places", oid) else ""
				if cur_place_id != "":
					cur_place_name = str(db.peek_record("places", cur_place_id).get("name", cur_place_id))
				status = "lost"
		if status == "unknown" and not events.is_empty():
			var last_ev: Dictionary = events[events.size() - 1] as Dictionary
			var lkind: String = str(last_ev.get("kind", ""))
			if lkind == "lost":
				status = "lost"
				cur_place_id = str(last_ev.get("place_id", ""))
				cur_place_name = str(last_ev.get("place_name", cur_place_id))
			elif str(last_ev.get("person_id", "")) != "":
				status = "held"
				cur_holder_id = str(last_ev.get("person_id", ""))
				cur_holder_name = str(last_ev.get("person_name", cur_holder_id))
				cur_place_id = str(last_ev.get("place_id", ""))
				cur_place_name = str(last_ev.get("place_name", cur_place_id))

		# Mortal Play fog-of-war: mask unencountered relic holders & unseen locations while Observer Mode
		# remains omniscient.
		var holder_masked: bool = false
		var location_masked: bool = false
		if not omniscient:
			var raw_holder_id: String = cur_holder_id
			if status == "held" and raw_holder_id != "":
				var hrec_fog: Dictionary = db.peek_record("people", raw_holder_id)
				var holder_known: bool = (
					encountered.has(raw_holder_id)
					or (
						not hrec_fog.is_empty()
						and (bool(hrec_fog.get("met_player", false)) or int(hrec_fog.get("attitude", 0)) != 0)
					)
				)
				if not holder_known:
					holder_masked = true
					location_masked = true
					cur_holder_id = ""
					cur_holder_name = "Unknown / Unencountered"
					cur_place_id = ""
					cur_place_name = "Unknown / Unencountered"
					for ev_i in events.size():
						if not (events[ev_i] is Dictionary):
							continue
						var evd_m: Dictionary = events[ev_i] as Dictionary
						var esrc: String = str(evd_m.get("source_id", ""))
						if str(evd_m.get("person_id", "")) == raw_holder_id or esrc.ends_with(":y1200_holder"):
							evd_m["person_id"] = ""
							evd_m["person_name"] = "Unknown / Unencountered"
							evd_m["place_id"] = ""
							evd_m["place_name"] = "Unknown / Unencountered"
			elif status == "lost" and (cur_place_id != "" or cur_place_name != ""):
				var place_known: bool = _is_place_known_to_mortal(s, db, cur_place_id)
				if not place_known:
					location_masked = true
					cur_place_id = ""
					cur_place_name = "Unknown / Unencountered"
					if not events.is_empty() and events[events.size() - 1] is Dictionary:
						var last_m: Dictionary = events[events.size() - 1] as Dictionary
						if str(last_m.get("kind", "")) == "lost":
							last_m["place_id"] = ""
							last_m["place_name"] = "Unknown / Unencountered"

		var last_seq: int = int((events[events.size() - 1] as Dictionary).get("seq", 0)) if not events.is_empty() else 0
		var named_k: String = str(art.get("named_key", rt_item.get("named", "")))
		var raw_art_name: String = str(art.get("name", rt_item.get("name", iid)))
		var loc_art_name: String = ItemFactory.localize_item_name(
			raw_art_name, art_provider, eff_locale, named_k, db
		)
		var is_en_art: bool = eff_locale.begins_with("en")
		if is_en_art and cur_place_name != "" and not location_masked:
			cur_place_name = ProseComposer.localize_dynamic_place_name(cur_place_name, true)
		rows.append({
			"item_id": iid,
			"named_key": named_k,
			"name": loc_art_name if loc_art_name != "" else raw_art_name,
			"name_han": str(art.get("name_han", rt_item.get("name_han", ""))),
			"kind": str(art.get("kind", rt_item.get("kind", "artifact"))),
			"current_holder_id": cur_holder_id,
			"current_holder_name": cur_holder_name,
			"current_place_id": cur_place_id,
			"current_place_name": cur_place_name,
			"holder_masked": holder_masked,
			"location_masked": location_masked,
			"status": status,
			"event_count": events.size(),
			"last_seq": last_seq,
			"events": events,
		})
	return rows


static func _filter_sort_artifacts_rows(
	base_rows: Array,
	norm_query: String,
	filter_raw: Variant,
	exact_event_id: String,
	sort_norm: String
) -> Array:
	var rows: Array = []
	for item_v in base_rows:
		var item: Dictionary = item_v as Dictionary
		if exact_event_id != "":
			var matched_eid: bool = false
			for ev_c in Array(item.get("events", [])):
				if ev_c is Dictionary:
					var ed_c: Dictionary = ev_c as Dictionary
					if (
						str(ed_c.get("cause_ref", "")) == exact_event_id
						or str(ed_c.get("event_id", "")) == exact_event_id
						or str(ed_c.get("source_id", "")) == exact_event_id
					):
						matched_eid = true
						break
			if not matched_eid:
				continue
		if not _matches_artifact_filter(item, filter_raw):
			continue
		if norm_query != "" and not _matches_artifact_query(item, norm_query):
			continue
		rows.append(item)

	if sort_norm == "events":
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ea: int = int(a.get("event_count", 0))
			var eb: int = int(b.get("event_count", 0))
			if ea != eb:
				return ea > eb
			return str(a.get("item_id", "")) < str(b.get("item_id", ""))
		)
	elif sort_norm == "recent":
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: int = int(a.get("last_seq", 0))
			var sb: int = int(b.get("last_seq", 0))
			if sa != sb:
				return sa > sb
			return str(a.get("item_id", "")) < str(b.get("item_id", ""))
		)
	else:
		var fold_by_id: Dictionary = {}
		for r in rows:
			var aid: String = str((r as Dictionary).get("item_id", ""))
			fold_by_id[aid] = TextNorm.fold(str((r as Dictionary).get("name", "")))
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var id_a: String = str(a.get("item_id", ""))
			var id_b: String = str(b.get("item_id", ""))
			var na: String = str(fold_by_id.get(id_a, ""))
			var nb: String = str(fold_by_id.get(id_b, ""))
			if na != nb:
				return na < nb
			return id_a < id_b
		)
	return rows


# --- Filter & Search Matchers -----------------------------------------------------


static func _matches_era_filter(row: Dictionary, filter_raw: Variant) -> bool:
	if filter_raw == null:
		return true
	if filter_raw is String:
		var fs: String = (filter_raw as String).strip_edges().to_lower()
		if fs == "" or fs == "all":
			return true
		if fs == "history":
			return (
				str(row.get("kind", "")).to_lower() == "history"
				or str(row.get("source_id", "")).begins_with("hist_event:")
			)
		return (
			str(row.get("kind", "")).to_lower() == fs
			or str(row.get("tier", "")).to_lower() == fs
			or str(row.get("type", "")).to_lower() == fs
			or str(row.get("era_id", "")).to_lower() == fs
		)
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var kd: String = str(fd.get("kind", "")).strip_edges().to_lower()
		if kd != "" and kd != "all":
			if kd == "history":
				if (
					str(row.get("kind", "")).to_lower() != "history"
					and not str(row.get("source_id", "")).begins_with("hist_event:")
				):
					return false
			elif str(row.get("kind", "")).to_lower() != kd:
				return false
		var tr: String = str(fd.get("tier", "")).strip_edges().to_lower()
		if tr != "" and str(row.get("tier", "")).to_lower() != tr:
			return false
		if fd.has("min_year") and int(row.get("year", 0)) < int(fd.get("min_year", 0)):
			return false
		if fd.has("max_year") and int(row.get("year", 0)) > int(fd.get("max_year", 999999)):
			return false
	return true


static func _matches_era_query(row: Dictionary, norm_query: String) -> bool:
	for k in ["name", "name_hv", "title", "text", "text_vi", "text_en", "kind", "type", "era_id", "source_id"]:
		if TextNorm.fold(str(row.get(k, ""))).contains(norm_query):
			return true
	for k in ["resolved_people", "resolved_sects", "resolved_places"]:
		for nm in Array(row.get(k, [])):
			if TextNorm.fold(str(nm)).contains(norm_query):
				return true
	return false


static func _enrich_war_display(db: WorldDB, w: Dictionary) -> void:
	var archived: Dictionary = w.get("archived_names", {}) as Dictionary if w.get("archived_names") is Dictionary else {}
	var aid: String = str(w.get("attacker_id", ""))
	var did: String = str(w.get("defender_id", ""))
	var aname: String = str(w.get("attacker_name", ""))
	if aid != "":
		var sa: Dictionary = db.peek_record("sects", aid)
		if not sa.is_empty():
			aname = str(sa.get("name", aid))
		elif aname == "":
			aname = str(archived.get(aid, aid))
	var dname: String = str(w.get("defender_name", ""))
	if did != "":
		var sd: Dictionary = db.peek_record("sects", did)
		if not sd.is_empty():
			dname = str(sd.get("name", did))
		elif dname == "":
			dname = str(archived.get(did, did))
	w["attacker_name"] = aname
	w["defender_name"] = dname
	if str(w.get("ordinal_name", "")).strip_edges() == "":
		w["ordinal_name"] = "%s – %s War" % [aname if aname != "" else aid, dname if dname != "" else did]
	w["commander_names"] = _resolve_names_list(db, "people", Array(w.get("commanders", [])), archived)


static func _matches_war_filter(w: Dictionary, filter_raw: Variant) -> bool:
	if filter_raw == null:
		return true
	if filter_raw is String:
		var fs: String = (filter_raw as String).strip_edges().to_lower()
		if fs == "" or fs == "all":
			return true
		if fs == "active" or fs == "ended":
			return str(w.get("status", "")).to_lower() == fs
		return str(w.get("attacker_id", "")).to_lower() == fs or str(w.get("defender_id", "")).to_lower() == fs
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var st: String = str(fd.get("status", "")).strip_edges().to_lower()
		if st != "" and st != "all" and str(w.get("status", "")).to_lower() != st:
			return false
		var sid: String = str(fd.get("sect_id", "")).strip_edges()
		if sid != "" and str(w.get("attacker_id", "")) != sid and str(w.get("defender_id", "")) != sid:
			return false
	return true


static func _matches_war_query(w: Dictionary, norm_query: String) -> bool:
	for k in ["war_id", "ordinal_name", "name_hv", "attacker_name", "defender_name", "outcome", "treaty_kind", "status"]:
		if TextNorm.fold(str(w.get(k, ""))).contains(norm_query):
			return true
	for nm in Array(w.get("commander_names", [])):
		if TextNorm.fold(str(nm)).contains(norm_query):
			return true
	return false


static func _matches_dynasty_filter(item: Dictionary, filter_raw: Variant) -> bool:
	if filter_raw == null:
		return true
	if filter_raw is String:
		var fs: String = (filter_raw as String).strip_edges().to_lower()
		if fs == "" or fs == "all":
			return true
		if fs == "active" or fs == "fallen":
			return str(item.get("sect_status", "")).to_lower() == fs
		return str(item.get("sect_id", "")).to_lower() == fs
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var st: String = str(fd.get("status", "")).strip_edges().to_lower()
		if st != "" and st != "all" and str(item.get("sect_status", "")).to_lower() != st:
			return false
		var sid: String = str(fd.get("sect_id", "")).strip_edges()
		if sid != "" and str(item.get("sect_id", "")) != sid:
			return false
	return true


static func _matches_dynasty_query(item: Dictionary, norm_query: String) -> bool:
	for k in ["sect_id", "sect_name", "current_leader_name", "sect_status"]:
		if TextNorm.fold(str(item.get(k, ""))).contains(norm_query):
			return true
	for t_v in Array(item.get("tenures", [])):
		if t_v is Dictionary:
			var t: Dictionary = t_v as Dictionary
			for tk in ["leader_name", "leader_id", "end_reason", "role"]:
				if TextNorm.fold(str(t.get(tk, ""))).contains(norm_query):
					return true
	return false


static func _matches_artifact_filter(item: Dictionary, filter_raw: Variant) -> bool:
	if filter_raw == null:
		return true
	if filter_raw is String:
		var fs: String = (filter_raw as String).strip_edges().to_lower()
		if fs == "" or fs == "all":
			return true
		if fs in ["held", "lost", "unknown"]:
			return str(item.get("status", "")).to_lower() == fs
		return (
			str(item.get("kind", "")).to_lower() == fs
			or str(item.get("current_holder_id", "")).to_lower() == fs
		)
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var st: String = str(fd.get("status", "")).strip_edges().to_lower()
		if st != "" and st != "all" and str(item.get("status", "")).to_lower() != st:
			return false
		var pid: String = str(fd.get("person_id", "")).strip_edges()
		if pid != "":
			var found_p: bool = str(item.get("current_holder_id", "")) == pid
			if not found_p:
				for ev_v in Array(item.get("events", [])):
					if ev_v is Dictionary and str((ev_v as Dictionary).get("person_id", "")) == pid:
						found_p = true
						break
			if not found_p:
				return false
	return true


static func _matches_artifact_query(item: Dictionary, norm_query: String) -> bool:
	for k in ["item_id", "named_key", "name", "current_holder_name", "current_place_name", "kind", "status"]:
		if TextNorm.fold(str(item.get(k, ""))).contains(norm_query):
			return true
	for ev_v in Array(item.get("events", [])):
		if ev_v is Dictionary:
			var ev: Dictionary = ev_v as Dictionary
			for ek in ["person_name", "from_person_name", "sect_name", "place_name", "kind", "note"]:
				if TextNorm.fold(str(ev.get(ek, ""))).contains(norm_query):
					return true
	return false


# --- Shared Pure Helpers ----------------------------------------------------------


static func _history_event_lookup(gd: GameData) -> Dictionary:
	var out: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file(_WorldLedgers.HISTORY_FILE):
		return out
	var hist: Dictionary = gd.file(_WorldLedgers.HISTORY_FILE)
	for raw_e in Array(hist.get("events", [])):
		if raw_e is Dictionary:
			var eid: String = str((raw_e as Dictionary).get("id", "")).strip_edges()
			if eid != "":
				out[eid] = raw_e
	return out


static func _index_era_boundary(out: Dictionary, raw_b: Dictionary) -> void:
	var sy: int = int(raw_b.get("start_year", raw_b.get("from_year", raw_b.get("from", 0))))
	var ey: int = int(raw_b.get("end_year", raw_b.get("to_year", raw_b.get("to", sy))))
	var nm: String = str(raw_b.get("name", raw_b.get("title", ""))).strip_edges()
	var nm_hv: String = str(raw_b.get("name_hv", nm)).strip_edges()
	var entry := {
		"start_year": sy,
		"end_year": ey,
		"name": nm,
		"name_hv": nm_hv,
		"name_han": str(raw_b.get("name_han", "")).strip_edges(),
		"gist": str(raw_b.get("gist", raw_b.get("text", ""))).strip_edges(),
	}
	var bid: String = str(raw_b.get("id", raw_b.get("key", ""))).strip_edges().to_lower()
	if bid != "":
		out[bid] = entry
		out["era_boundary:" + bid] = entry
		if bid.begins_with("era_"):
			var short_id: String = bid.substr(4)
			out[short_id] = entry
			out["era_boundary:" + short_id] = entry
		else:
			out["era_" + bid] = entry
			out["era_boundary:era_" + bid] = entry
	if nm != "":
		out["name:" + TextNorm.fold(nm)] = entry
	if nm_hv != "":
		out["hv:" + TextNorm.fold(nm_hv)] = entry


static func _era_boundary_lookup(gd: GameData) -> Dictionary:
	var out: Dictionary = {}
	for raw_def in _WorldLedgers.DEFAULT_ERA_BOUNDARIES:
		if raw_def is Dictionary:
			_index_era_boundary(out, raw_def as Dictionary)
	if gd != null and gd.registry != null and gd.registry.has_file(_WorldLedgers.HISTORY_FILE):
		var hist: Dictionary = gd.file(_WorldLedgers.HISTORY_FILE)
		var terr: Variant = hist.get("territory", null)
		if terr is Dictionary:
			for raw_he in Array((terr as Dictionary).get("eras", [])):
				if raw_he is Dictionary:
					_index_era_boundary(out, raw_he as Dictionary)
	if gd != null and gd.registry != null and gd.registry.has_file(_WorldLedgers.OBSERVER_CONFIG_FILE):
		var obs: Dictionary = gd.file(_WorldLedgers.OBSERVER_CONFIG_FILE)
		for raw_oe in Array(obs.get("era_boundaries", [])):
			if raw_oe is Dictionary:
				_index_era_boundary(out, raw_oe as Dictionary)
	return out


static func _match_era_boundary(e: Dictionary, boundary_map: Dictionary) -> Dictionary:
	if boundary_map.is_empty():
		return {}
	var keys_to_try: Array[String] = []
	var eid: String = str(e.get("era_id", "")).strip_edges().to_lower()
	var sid: String = str(e.get("source_id", "")).strip_edges().to_lower()
	var nm: String = str(e.get("name", "")).strip_edges()
	var nm_hv: String = str(e.get("name_hv", "")).strip_edges()
	var ttl: String = str(e.get("title", "")).strip_edges()
	if eid != "":
		keys_to_try.append(eid)
	if sid != "":
		keys_to_try.append(sid)
		if sid.begins_with("era_boundary:"):
			keys_to_try.append(sid.substr("era_boundary:".length()))
	if nm != "":
		keys_to_try.append("name:" + TextNorm.fold(nm))
	if nm_hv != "":
		keys_to_try.append("hv:" + TextNorm.fold(nm_hv))
	if ttl != "":
		keys_to_try.append("name:" + TextNorm.fold(ttl))
		keys_to_try.append("hv:" + TextNorm.fold(ttl))
	for k in keys_to_try:
		if boundary_map.has(k):
			return boundary_map[k] as Dictionary
	return {}


static func _is_raw_chronicle_id(candidate: String, era_id: String, src_id: String) -> bool:
	var s: String = candidate.strip_edges()
	if s == "":
		return true
	if s == era_id or s == src_id:
		return true
	if s.begins_with("hist_event:") or s.begins_with("w_living_eras:") or s.begins_with("era_boundary:"):
		return true
	if s.begins_with("N-") and not s.contains(" "):
		return true
	if s.length() >= 2 and s.length() <= 6 and not s.contains(" "):
		var head: String = s.substr(0, 1)
		if head in ["C", "A", "E", "e"] and s.substr(1).is_valid_int():
			return true
	return false


static func _living_era_title(ev_tp: String, is_en: bool) -> String:
	var rec: Variant = _LIVING_ERA_TITLES.get(ev_tp, null)
	if rec is Dictionary:
		return str((rec as Dictionary).get("en" if is_en else "vi", ev_tp))
	return ev_tp.replace("_", " ").capitalize()


static func _first_clause_headline(text: String, max_chars: int = 74) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	for delim in ["; ", ". ", " — "]:
		var idx: int = s.find(delim)
		if idx >= 18 and idx <= max_chars:
			return s.substr(0, idx).strip_edges()
	if s.length() <= max_chars:
		return s.trim_suffix(".")
	var cut: int = s.rfind(" ", max_chars)
	if cut < 24:
		cut = max_chars
	return s.substr(0, cut).strip_edges().trim_suffix(",").trim_suffix(";") + "..."


static func _history_entity_name_lookup(gd: GameData) -> Dictionary:
	var ppl: Dictionary = {}
	var sects: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file(_WorldLedgers.HISTORY_FILE):
		return {"people": ppl, "sects": sects}
	var hist: Dictionary = gd.file(_WorldLedgers.HISTORY_FILE)
	for raw_p in Array(hist.get("people", [])):
		if raw_p is Dictionary:
			var pk: String = str((raw_p as Dictionary).get("key", "")).strip_edges()
			var pnm: String = str((raw_p as Dictionary).get("name", "")).strip_edges()
			if pk != "" and pnm != "":
				ppl[pk] = pnm
	for tbl_key in ["sects", "fallen_sects"]:
		for raw_s in Array(hist.get(tbl_key, [])):
			if raw_s is Dictionary:
				var sk: String = str((raw_s as Dictionary).get("key", "")).strip_edges()
				var snm: String = str((raw_s as Dictionary).get("name", "")).strip_edges()
				if sk != "" and snm != "":
					sects[sk] = snm
	return {"people": ppl, "sects": sects}


static func _is_snake_id(s: String) -> bool:
	return s != "" and s.contains("_") and not s.contains(" ") and s == s.to_lower()


static func _build_history_event_title(e: Dictionary, hev: Dictionary, display_text: String, is_en: bool) -> String:
	var kind_s: String = str(e.get("kind", hev.get("kind", ""))).strip_edges().to_lower()
	var tier_s: String = str(e.get("tier", hev.get("tier", ""))).strip_edges().to_lower()
	var base_label: String = ""
	if kind_s == "tale":
		if tier_s == "landmark":
			base_label = "Landmark Legend" if is_en else "Truyền Thuyết Cổ Xưa"
		else:
			base_label = "Regional Tale" if is_en else "Dật Sử Nhân Gian"
	elif _HISTORY_KIND_LABELS.has(kind_s):
		base_label = str((_HISTORY_KIND_LABELS[kind_s] as Dictionary).get("en" if is_en else "vi", ""))
	elif kind_s != "" and kind_s != "history":
		base_label = kind_s.replace("_", " ").capitalize() if is_en else "Ký Sự Lịch Sử"

	var subject: String = str(hev.get("famous", hev.get("feature", ""))).strip_edges()
	if subject == "" or _is_snake_id(subject):
		subject = ""
		for arr_key in ["resolved_sects", "resolved_people", "resolved_places"]:
			for cand_v in Array(e.get(arr_key, [])):
				var cand: String = str(cand_v).strip_edges()
				if cand != "" and not _is_snake_id(cand):
					subject = cand
					break
			if subject != "":
				break

	if base_label != "" and subject != "":
		return "%s · %s" % [base_label, subject]
	var clause: String = _first_clause_headline(display_text)
	if clause != "":
		return clause
	if base_label != "":
		return base_label
	return "Historical Chronicle" if is_en else "Lịch Sử Ký Sự"


static func _resolve_names_list(
	db: WorldDB, table: String, ids: Array, archived: Dictionary, is_en: bool = false
) -> Array:
	var out: Array = []
	for id_v in ids:
		var rid: String = str(id_v).strip_edges()
		if rid == "":
			continue
		var nm: String = rid
		var rec: Dictionary = db.peek_record(table, rid)
		if not rec.is_empty():
			nm = str(rec.get("name", rid))
		elif archived.has(rid):
			nm = str(archived[rid])
		if is_en and table == "places":
			nm = ProseComposer.localize_dynamic_place_name(nm, true)
		out.append(nm)
	return out


const _EN_REALM_NAMES: PackedStringArray = [
	"Qi Refining",
	"Foundation Establishment",
	"Core Formation",
	"Nascent Soul",
	"Deity Transformation",
]
const _VI_REALM_NAMES: PackedStringArray = [
	"Luyện Khí",
	"Trúc Cơ",
	"Kết Đan",
	"Nguyên Anh",
	"Hóa Thần",
]
const _EN_STAGE_NAMES: PackedStringArray = ["Early", "Mid", "Late", "Peak"]
const _VI_STAGE_NAMES: PackedStringArray = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"]

const _VI_TO_EN_REALM_STAGES := [
	["Hóa Thần Đại viên mãn", "Deity Transformation · Peak"],
	["Hoá Thần Đại viên mãn", "Deity Transformation · Peak"],
	["Hóa Thần Đại Viên Mãn", "Deity Transformation · Peak"],
	["Hóa Thần Hậu kỳ", "Deity Transformation · Late"],
	["Hoá Thần Hậu kỳ", "Deity Transformation · Late"],
	["Hóa Thần Hậu Kỳ", "Deity Transformation · Late"],
	["Hóa Thần Trung kỳ", "Deity Transformation · Mid"],
	["Hoá Thần Trung kỳ", "Deity Transformation · Mid"],
	["Hóa Thần Trung Kỳ", "Deity Transformation · Mid"],
	["Hóa Thần Sơ kỳ", "Deity Transformation · Early"],
	["Hoá Thần Sơ kỳ", "Deity Transformation · Early"],
	["Hóa Thần Sơ Kỳ", "Deity Transformation · Early"],
	["Nguyên Anh Đại viên mãn", "Nascent Soul · Peak"],
	["Nguyên Anh Đại Viên Mãn", "Nascent Soul · Peak"],
	["Nguyên Anh Hậu kỳ", "Nascent Soul · Late"],
	["Nguyên Anh Hậu Kỳ", "Nascent Soul · Late"],
	["Nguyên Anh Trung kỳ", "Nascent Soul · Mid"],
	["Nguyên Anh Trung Kỳ", "Nascent Soul · Mid"],
	["Nguyên Anh Sơ kỳ", "Nascent Soul · Early"],
	["Nguyên Anh Sơ Kỳ", "Nascent Soul · Early"],
	["Kết Đan Đại viên mãn", "Core Formation · Peak"],
	["Kết Đan Đại Viên Mãn", "Core Formation · Peak"],
	["Kết Đan Hậu kỳ", "Core Formation · Late"],
	["Kết Đan Hậu Kỳ", "Core Formation · Late"],
	["Kết Đan Trung kỳ", "Core Formation · Mid"],
	["Kết Đan Trung Kỳ", "Core Formation · Mid"],
	["Kết Đan Sơ kỳ", "Core Formation · Early"],
	["Kết Đan Sơ Kỳ", "Core Formation · Early"],
	["Kim Đan Đại viên mãn", "Core Formation · Peak"],
	["Kim Đan Hậu kỳ", "Core Formation · Late"],
	["Kim Đan Trung kỳ", "Core Formation · Mid"],
	["Kim Đan Sơ kỳ", "Core Formation · Early"],
	["Trúc Cơ Đại viên mãn", "Foundation Establishment · Peak"],
	["Trúc Cơ Đại Viên Mãn", "Foundation Establishment · Peak"],
	["Trúc Cơ Hậu kỳ", "Foundation Establishment · Late"],
	["Trúc Cơ Hậu Kỳ", "Foundation Establishment · Late"],
	["Trúc Cơ Trung kỳ", "Foundation Establishment · Mid"],
	["Trúc Cơ Trung Kỳ", "Foundation Establishment · Mid"],
	["Trúc Cơ Sơ kỳ", "Foundation Establishment · Early"],
	["Trúc Cơ Sơ Kỳ", "Foundation Establishment · Early"],
	["Luyện Khí Đại viên mãn", "Qi Refining · Peak"],
	["Luyện Khí Đại Viên Mãn", "Qi Refining · Peak"],
	["Luyện Khí Hậu kỳ", "Qi Refining · Late"],
	["Luyện Khí Hậu Kỳ", "Qi Refining · Late"],
	["Luyện Khí Trung kỳ", "Qi Refining · Mid"],
	["Luyện Khí Trung Kỳ", "Qi Refining · Mid"],
	["Luyện Khí Sơ kỳ", "Qi Refining · Early"],
	["Luyện Khí Sơ Kỳ", "Qi Refining · Early"],
]

const _VI_TO_EN_BARE_REALMS := [
	["Hóa Thần", "Deity Transformation"],
	["Hoá Thần", "Deity Transformation"],
	["Nguyên Anh", "Nascent Soul"],
	["Kết Đan", "Core Formation"],
	["Kim Đan", "Core Formation"],
	["Trúc Cơ", "Foundation Establishment"],
	["Luyện Khí", "Qi Refining"],
]


## Translates a realm or realm+stage string (e.g. `"Hóa Thần Đại viên mãn"`, `"hoa_than"`)
## into clean EN (`"Deity Transformation · Peak"`) when [param is_en] is true (Cycle 3 C3-C).
static func localize_realm_string(raw: String, is_en: bool) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty() or not is_en:
		return s
	var low: String = s.to_lower()
	match low:
		"luyen_khi":
			return "Qi Refining"
		"truc_co":
			return "Foundation Establishment"
		"ket_dan":
			return "Core Formation"
		"nguyen_anh":
			return "Nascent Soul"
		"hoa_than":
			return "Deity Transformation"
	for pair in _VI_TO_EN_REALM_STAGES:
		if s == str(pair[0]) or low == str(pair[0]).to_lower():
			return str(pair[1])
	for pair_b in _VI_TO_EN_BARE_REALMS:
		if s == str(pair_b[0]) or low == str(pair_b[0]).to_lower():
			return str(pair_b[1])
	return localize_inline_vi_realms_en(s)


## Replaces any embedded Vietnamese realm+stage or bare Vietnamese realm names inside an English
## chronicle string (e.g. `"Từ Nhật Minh (Hóa Thần Đại viên mãn)"` -> `"Từ Nhật Minh (Deity Transformation · Peak)"`).
static func localize_inline_vi_realms_en(text: String) -> String:
	if text.is_empty():
		return text
	# Fast O(1) bailout when no Vietnamese realm keyword appears.
	if (
		not text.contains("Thần")
		and not text.contains("Anh")
		and not text.contains("Đan")
		and not text.contains("Cơ")
		and not text.contains("Khí")
	):
		return text
	var out: String = text
	for pair in _VI_TO_EN_REALM_STAGES:
		var vi_s: String = str(pair[0])
		if out.contains(vi_s):
			out = out.replace(vi_s, str(pair[1]))
	for pair_b in _VI_TO_EN_BARE_REALMS:
		var vi_b: String = str(pair_b[0])
		if out.contains(vi_b):
			out = out.replace(vi_b, str(pair_b[1]))
	return out


## Locale-aware realm + stage formatter (returns `"Deity Transformation · Peak"` under EN,
## `gd.realm_label(...)` under VI).
static func format_realm_label(gd: GameData, realm_idx: int, stage: int, is_en: bool) -> String:
	var ri: int = clampi(realm_idx, 0, _EN_REALM_NAMES.size() - 1)
	var si: int = clampi(stage, 0, _EN_STAGE_NAMES.size() - 1)
	if is_en:
		return "%s · %s" % [_EN_REALM_NAMES[ri], _EN_STAGE_NAMES[si]]
	if gd != null:
		var lbl: String = gd.realm_label(ri, si)
		if lbl != "":
			return lbl
	return "%s %s" % [_VI_REALM_NAMES[ri], _VI_STAGE_NAMES[si]]


static func _realm_label(gd: GameData, realm_idx: int, stage: int, is_en: bool = false) -> String:
	return format_realm_label(gd, realm_idx, stage, is_en)


static func _player_id(s: Object) -> String:
	if s == null:
		return ""
	var pl: Variant = s.get("player")
	if pl != null and pl is Object:
		return str((pl as Object).get("id"))
	return ""


static func _is_observer_or_detached(s: Object) -> bool:
	if s == null:
		return true
	if s.has_method(&"is_observer_mode"):
		return bool(s.call(&"is_observer_mode"))
	return s.get("player") == null


static func _session_mode(s: Object) -> String:
	if s == null:
		return "OBSERVER_READONLY"
	if s.has_method(&"get_session_mode"):
		return str(s.call(&"get_session_mode"))
	return "OBSERVER_READONLY" if s.get("player") == null else "MORTAL_PLAY"


static func _state_revision(s: Object) -> int:
	if s == null:
		return 0
	var rev_v: Variant = s.get("state_revision")
	return int(rev_v) if (rev_v is int or rev_v is float) else 0


static func _compose_prose_event_ro(
	ev: Dictionary, db: WorldDB, opts: Dictionary, resolved_locale: String
) -> String:
	return str(_compose_prose_event_with_meta_ro(ev, db, opts, resolved_locale).get("text", ""))


static func _compose_prose_event_with_meta_ro(
	ev: Dictionary, db: WorldDB, opts: Dictionary, resolved_locale: String
) -> Dictionary:
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	var explicit_loc: String = str(opts.get("locale", "")).strip_edges()
	var loc_override: String = explicit_loc
	if loc_override == "" and provider == null and resolved_locale != "":
		loc_override = resolved_locale
	var dedupe_v: Variant = opts.get("_dedupe_ctx", null)
	var dedupe_ctx: Dictionary = dedupe_v as Dictionary if dedupe_v is Dictionary else {}
	var prose: Dictionary = ProseComposer._extract_prose_payload(ev)
	if prose.is_empty():
		return {"text": "", "template_ids": {}}
	var comp_id: String = str(prose.get("comp_id", "")).strip_edges()
	if comp_id.is_empty():
		return {"text": "", "template_ids": {}}
	var slots: Dictionary = ProseComposer._prepare_event_slots(ev, db)
	var eid: String = str(ev.get("id", prose.get("event_id", ""))).strip_edges()
	return ProseComposer.compose_debug_indices(provider, comp_id, slots, eid, loc_override, dedupe_ctx)


static func _resolve_locale(opts: Dictionary) -> String:
	var explicit: String = str(opts.get("locale", "")).strip_edges().to_lower()
	if explicit != "":
		return explicit
	var opt_loc: Variant = opts.get("loc", null)
	var provider: Object = _QCommon._active_l10n_provider(opt_loc if opt_loc is Object else null)
	if provider != null and provider.has_method(&"active_locale"):
		var loc_s: String = str(provider.call(&"active_locale")).strip_edges().to_lower()
		if loc_s != "":
			return loc_s
	var ts_loc: String = TranslationServer.get_locale().strip_edges().to_lower()
	return ts_loc if ts_loc != "" else "vi"


static func _canonical_filter_sig(filter_raw: Variant) -> String:
	if filter_raw == null:
		return ""
	if filter_raw is String:
		return (filter_raw as String).strip_edges().to_lower()
	if filter_raw is Dictionary:
		var fd: Dictionary = filter_raw as Dictionary
		var ks: Array = fd.keys()
		ks.sort()
		var parts: PackedStringArray = []
		for k in ks:
			parts.append("%s=%s" % [str(k), str(fd[k])])
		return ",".join(parts)
	return str(filter_raw)


static func _event_id_num(eid: String) -> int:
	if eid.length() > 1 and eid.begins_with("e"):
		var tail: String = eid.substr(1)
		if tail.is_valid_int():
			return int(tail)
	return 0
