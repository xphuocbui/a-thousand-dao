class_name QueryChronicleL10n
extends RefCounted
## Read-only localization and narrative phrasing helper for [QueryChronicle].
##
## Loads full data-driven Dao Way (all 301 ways from `dao.json` + `l10n/{en,vi}/dao.json`)
## and Great Project (`great_projects.json`) name tables lazily once without touching
## `WorldDB`, `session.rng`, or `src/ui/`. Also provides expanded EN<->VI variant banks
## for `great_project_completed`, `tick_npc_marriage`, and `tick_death` to cap repeated
## cross-corpus 5-grams at `<= 5`.

const _DAO_DATA_PATH := "res://assets/data/dao.json"
const _DAO_EN_PATH := "res://assets/data/l10n/en/dao.json"
const _DAO_VI_PATH := "res://assets/data/l10n/vi/dao.json"
const _GREAT_PROJECTS_PATH := "res://assets/data/great_projects.json"

## Preserves established chronicle prose phrasing expected by existing regression tests.
const _DAO_PROSE_OVERRIDES := {
	"hiep": "the Way of Chivalry",
}

const _VI_DIACRITICS := "ăâđêôơưĂÂĐÊÔƠƯàáạảãầấậẩẫằắặẳẵèéẹẻẽềếệểễìíịỉĩòóọỏõồốộổỗờớợởỡùúụủũừứựửữỳýỵỷỹÀÁẠẢÃẦẤẬẨẪẰẮẶẲẴÈÉẸẺẼỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕỒỐỘỔỖỜỚỢỞỠÙÚỤỦŨỪỨỰỬỮỲÝỴỶỸ"

const _GP_EN_WITH_PLACE: PackedStringArray = [
	"At %s, the final stone of %s settled into place, crowning the region with a lasting monument.",
	"Work concluded on %s at %s, drawing pilgrims and tribute from distant provinces.",
	"After long seasons of labor, %s stood complete above %s, its renown echoing across the jianghu.",
	"Amid solemn rites across %s, %s was consecrated as an enduring landmark of the age.",
	"Elders and builders of %s raised the closing seal over %s, unveiling a work built to outlast dynasties.",
	"Bells sounded over %s as %s opened its courts, turning decades of patient stonecraft into living legend.",
	"From outer terrace to inner vault, %s came together at %s, giving the province a proud beacon of craft.",
	"Once the final ward bound into %s, the project stood finished at %s to quiet awe from rival halls.",
]
const _GP_VI_WITH_PLACE: PackedStringArray = [
	"Nơi %s, viên đá cuối cùng của %s chính thức an vị, dựng nên một địa tiêu trường tồn giữa non sông.",
	"Công trình %s tại %s đã lạc thành trọn vẹn, thu hút khách hành hương và triều cống từ các châu xa.",
	"Sau bao mùa dốc sức kiến thiết, %s đã hoàn thành uy nghi trên đất %s, uy danh lan khắp giang hồ.",
	"Giữa lễ lạc thành trang nghiêm tại %s, %s chính thức hiện diện như một kỳ quan của thời đại.",
	"Các bậc trưởng lão cùng thợ cả ở %s đã đặt ấn niêm cuối lên %s, khai mở cơ nghiệp vượt qua bao triều đại.",
	"Tiếng chuông ngân vang khắp %s khi %s rộng mở sân điện, biến nhiều thập kỷ đẽo đá thành huyền thoại sống.",
	"Từ bậc thềm ngoài tới nội khố sâu, %s đã hợp nhất nơi %s, thắp sáng ngọn đèn công nghệ cho cả vùng.",
	"Khi đạo trận cuối khóa chặt vào %s, đại công trình hoàn tất tại %s trong ánh nhìn kính nể từ các tông môn lân cận.",
]
## True when the format string expects `[place, project]` instead of `[project, place]`.
const _GP_PLACE_FIRST: PackedInt32Array = [1, 0, 0, 1, 1, 1, 0, 0]

const _MARRIAGE_EN_WITH_PLACE: PackedStringArray = [
	"%s and %s exchanged Dao Companion vows at %s.",
	"Before witnesses at %s, %s and %s pledged to share the cultivation road.",
	"%s joined hands with %s in quiet ceremony at %s, uniting their destinies.",
	"Red silk lanterns lined %s as %s and %s entered a lifelong bond.",
	"%s and %s sealed their partnership under ancestral tablets at %s.",
	"Amid incense and blessing cups at %s, %s took %s as a chosen partner.",
	"At %s, %s and %s signed the marriage ledger and walked out side by side.",
	"Blessings echoed across %s as %s and %s bound their futures in harmony.",
]
const _MARRIAGE_VI_WITH_PLACE: PackedStringArray = [
	"%s và %s trao lời thề đạo lữ tại %s.",
	"Trước mặt nhân chứng ở %s, %s cùng %s hẹn ước đồng hành trên đường tu đạo.",
	"%s nắm tay %s giữa nghi lễ tĩnh lặng tại %s, gắn kết duyên phận hai người.",
	"Đèn lồng đỏ thắp sáng %s khi %s và %s kết nên mối nhân duyên trọn đời.",
	"%s cùng %s lập khế ước phu thê dưới bài vị tổ tiên tại %s.",
	"Giữa khói hương và chén rượu chúc mừng ở %s, %s kết nghĩa đạo lữ cùng %s.",
	"Tại %s, %s và %s ghi tên vào sổ hôn phối rồi sóng bước rời điện.",
	"Lời chúc phúc vang vọng khắp %s khi %s cùng %s đồng tâm kết duyên.",
]
## True when the format string expects `[place, a, b]` instead of `[a, b, place]`.
const _MARRIAGE_PLACE_FIRST: PackedInt32Array = [0, 1, 0, 1, 0, 1, 1, 1]

const _MARRIAGE_EN_SOLO: PackedStringArray = [
	"%s and %s exchanged Dao Companion vows.",
	"%s and %s pledged to share the cultivation road.",
	"%s joined hands with %s, uniting their destinies.",
	"%s and %s entered a lifelong union in quiet ceremony.",
	"%s and %s sealed their partnership under ancestral tablets.",
	"%s took %s as a chosen companion beside warm incense.",
	"%s and %s inscribed their names in the marriage ledger.",
	"%s and %s bound their futures in mutual devotion.",
]
const _MARRIAGE_VI_SOLO: PackedStringArray = [
	"%s và %s trao lời thề đạo lữ.",
	"%s cùng %s hẹn ước đồng hành trên đường tu đạo.",
	"%s nắm tay %s, gắn kết duyên phận hai người.",
	"%s và %s kết nên mối nhân duyên trọn đời giữa nghi lễ trang nghiêm.",
	"%s cùng %s lập khế ước phu thê dưới bài vị tổ tiên.",
	"%s kết nghĩa đạo lữ cùng %s bên lư hương ấm áp.",
	"%s và %s ghi tên vào sổ hôn phối.",
	"%s cùng %s đồng tâm kết duyên gắn bó.",
]

const _REALM_EN: PackedStringArray = [
	"Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation",
]
const _REALM_VI: PackedStringArray = [
	"Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần",
]

const _GP_FOUNDED_EN_WITH_PLACE: PackedStringArray = [
	"Construction opened on %s at %s, marking a new continental undertaking.",
	"At %s, elders laid the foundation seal for %s amid solemn rites.",
	"Work began on %s above %s, drawing masons and formation masters from afar.",
	"Ground broke for %s at %s as banners hailed an ambitious landmark.",
	"Builders and disciples gathered at %s to raise the first stones of %s.",
	"A fresh chapter opened at %s as patronage launched %s across the province.",
]
const _GP_FOUNDED_VI_WITH_PLACE: PackedStringArray = [
	"Công trình %s chính thức khởi công tại %s, mở đầu một đại sự kiến thiết mới.",
	"Tại %s, chư vị trưởng lão hạ ấn nền móng cho %s giữa nghi lễ trang nghiêm.",
	"Công việc kiến thiết %s bắt đầu trên đất %s, quy tụ thợ đá và trận sư từ khắp nơi.",
	"Động thổ khởi dựng %s tại %s dưới cờ hiệu chào đón một địa tiêu đầy tham vọng.",
	"Thợ cả cùng môn đồ hội tụ tại %s để đặt những viên đá đầu tiên cho %s.",
	"Một chương mới mở ra tại %s khi nguồn bảo trợ khởi động %s khắp cả châu.",
]
## True when the format string expects `[place, project]` instead of `[project, place]`.
const _GP_FOUNDED_PLACE_FIRST: PackedInt32Array = [0, 1, 0, 0, 1, 1]

const _DEATH_EN: PackedStringArray = [
	"%s (%s) passed away peacefully.",
	"%s (%s) breathed a quiet final breath at the close of a mortal span.",
	"%s (%s) departed the world in tranquil meditation.",
	"%s (%s) reached the end of lifespan and faded gently from the realm.",
	"%s (%s) closed a lifelong cultivation journey in serene stillness.",
	"%s (%s) laid down earthly pursuits and slipped quietly beyond.",
	"%s (%s) sat in calm repose until years ran their appointed course.",
	"%s (%s) entered eternal rest, leaving behind quiet remembrance.",
	"%s (%s) took leave of the living world as the final incense burned down.",
	"%s (%s) yielded naturally to old age without regret or turmoil.",
	"%s (%s) faded into stillness beneath the eaves of a quiet courtyard.",
	"%s (%s) concluded a patient life of cultivation as dawn broke pale.",
	"%s (%s) met the appointed hour calmly, spirit dispersing into the wind.",
	"%s (%s) folded both hands in stillness and crossed beyond the veil.",
	"%s (%s) bowed gently to the turning seasons and ceased breathing.",
	"%s (%s) departed softly in sleep, remembered kindly by old acquaintances.",
	"%s (%s) extinguished a long cultivation lamp in serene silence.",
	"%s (%s) parted from mountain and dust as winter mist settled overhead.",
	"%s (%s) surrendered exhausted years peacefully within a closed cell.",
	"%s (%s) returned worn spirit-qi to heaven and earth without struggle.",
	"%s (%s) closed weary eyes beside a cold brazier as evening deepened.",
	"%s (%s) drifted quietly past the threshold of mortality at dusk.",
	"%s (%s) finished an allotted span beneath pine shadows in quiet peace.",
	"%s (%s) passed onward softly, honored in silence by surviving kin.",
	"%s (%s) set down old ledgers and jade slips, slipping peacefully beyond worldly ties.",
	"%s (%s) finished the evening watch by a low brazier and drifted past waking forever.",
	"%s (%s) eased back against cedar cushions as a long life settled into stillness.",
	"%s (%s) bade farewell to disciples at daybreak and exhaled one unhurried final breath.",
	"%s (%s) closed the courtyard gate against autumn chill and never rose again.",
	"%s (%s) ended decades of patient craft in calm repose beneath quiet rafters.",
	"%s (%s) listened to temple bells fading across the ridge until breathing ceased.",
	"%s (%s) yielded an exhausted dantian back to heaven as evening settled.",
	"%s (%s) met old age without fear, passing quietly beside warm tea and ash.",
	"%s (%s) rested upright on a worn straw mat until the appointed hour arrived.",
	"%s (%s) left unfinished marginal notes beside the lamp and parted cleanly from life.",
	"%s (%s) exhaled the last thread of refined qi at moonrise, undisturbed by grief.",
	"%s (%s) took quiet leave of junior kin after granting final words of counsel.",
	"%s (%s) surrendered remaining years softly while frost gathered on the lintel.",
	"%s (%s) passed beyond the mortal ledger at noon with an untroubled brow.",
	"%s (%s) ended a disciplined vigil in deep stillness, spirit fading without recoil.",
	"%s (%s) placed a worn spirit sword across both knees and quietly departed.",
	"%s (%s) lingered briefly past the solstice before fading like smoke in calm air.",
	"%s (%s) completed a hundred seasons of discipline and slipped gently into silence.",
	"%s (%s) closed a quiet chapter of solitary service as dusk cooled the corridor.",
	"%s (%s) turned peacefully toward the ancestral alcove and drew no further breath.",
	"%s (%s) set aside unfinished pill jars and bowed out of the living realm.",
	"%s (%s) finished a final round of slow breathing and faded beyond earthly sight.",
	"%s (%s) met the boundary of mortal years with steady pulse and parted in peace.",
	"%s (%s) departed silently beneath a paper lantern as dawn grayed the eaves.",
	"%s (%s) laid down worldly office and crossed quietly past the final threshold.",
	"%s (%s) spent one last calm hour listening to courtyard rain before passing away.",
	"%s (%s) breathed out the last spark of vitality amid incense and muted reverence.",
	"%s (%s) entered quiet sleep after a full span and did not wake with morning.",
	"%s (%s) dissolved old worldly debts through a serene and unhurried passing.",
	"%s (%s) ended a modest life of cultivation beside stone steps bathed in twilight.",
	"%s (%s) passed calmly from the sect rolls, leaving only tidy robes and calm memory.",
]
const _DEATH_VI: PackedStringArray = [
	"%s (%s) đã tọa hóa.",
	"%s (%s) thanh thản trút hơi thở cuối cùng khi thọ nguyên mãn hạn.",
	"%s (%s) lặng lẽ rời cõi đời trong lúc tĩnh tọa an nhiên.",
	"%s (%s) đi trọn quãng đường thọ mệnh và nhẹ nhàng tan vào đất trời.",
	"%s (%s) khép lại hành trình tu hành cả đời giữa khoảng lặng yên bình.",
	"%s (%s) gác lại trần duyên, thanh tịnh bước qua bến cuối kiếp người.",
	"%s (%s) an tọa trầm mặc cho tới khi khí số điểm tròn cuối đời.",
	"%s (%s) yên nghỉ giữa sự tưởng nhớ trầm lắng của người quen cũ.",
	"%s (%s) từ giã nhân gian ngay khi nén hương cuối cùng tàn xuống.",
	"%s (%s) thuận theo tự nhiên mà quy tiên, lòng không chút vướng bận.",
	"%s (%s) lặng lẽ viên tịch dưới mái hiên thanh tĩnh nơi sân vắng.",
	"%s (%s) kết thúc một đời tu tập kiên nhẫn lúc bình minh vừa ló rạng.",
	"%s (%s) bình thản đón giờ phút định sẵn, linh thức tan nhẹ vào làn gió.",
	"%s (%s) chắp tay tĩnh tại rồi an nhiên bước sang bờ bên kia.",
	"%s (%s) cúi đầu tiễn biệt dòng chảy bốn mùa rồi ngừng hơi thở.",
	"%s (%s) nhẹ nhàng ra đi trong giấc ngủ, để lại thiện cảm trong lòng người cũ.",
	"%s (%s) khép lại ngọn đèn tu hành dài lâu trong sự tĩnh lặng thanh thản.",
	"%s (%s) giã biệt núi non bụi trần khi màn sương đông khẽ buông xuống.",
	"%s (%s) an nhiên gửi lại những năm tháng hao mòn trong gian tĩnh thất khép kín.",
	"%s (%s) trả lại linh khí đã mỏi về cho trời đất mà không chút vướng bận.",
	"%s (%s) khép đôi mắt mệt mỏi bên lò than nguội khi bóng chiều buông sâu.",
	"%s (%s) lặng lẽ trôi qua ngưỡng cửa phàm trần giữa khoảnh khắc hoàng hôn.",
	"%s (%s) đi hết quãng đời được định sẵn dưới bóng thông trong niềm an yên.",
	"%s (%s) nhẹ nhàng quy tiên, được thân hữu còn lại lặng lẽ tưởng niệm.",
	"%s (%s) gác lại sổ cũ và thẻ ngọc, thanh thản rời khỏi mọi ràng buộc hồng trần.",
	"%s (%s) khép lại buổi canh khuya bên lò than ấm rồi chìm vào giấc ngủ vĩnh hằng.",
	"%s (%s) tựa lưng trên gối gỗ tuyết tùng khi quãng đời dài lắng xuống tĩnh lặng.",
	"%s (%s) từ biệt môn đồ lúc hừng đông rồi trút một hơi thở cuối cùng thong dong.",
	"%s (%s) khép chặt cửa sân trước hơi lạnh mùa thu rồi chẳng bao giờ thức giấc nữa.",
	"%s (%s) khép lại nhiều thập kỷ nhẫn nại tu tập trong an nhiên dưới mái xà trầm mặc.",
	"%s (%s) lắng nghe tiếng chuông chùa xa dần qua triền núi cho tới khi dứt hơi thở.",
	"%s (%s) trả lại đan điền mỏi mệt về trời đất đúng lúc bóng chiều buông nhẹ.",
	"%s (%s) đối diện tuổi già không chút sợ hãi, ra đi thanh thản bên chén trà nguội và tro tàn.",
	"%s (%s) an tọa ngay ngắn trên chiếu cói sờn cho đến khi giờ phút định sẵn điểm tới.",
	"%s (%s) để lại vài dòng chú giải dang dở cạnh đèn dầu rồi nhẹ nhàng lìa đời.",
	"%s (%s) thở ra sợi linh khí tinh luyện cuối cùng lúc trăng lên, lòng chẳng gợn buồn thương.",
	"%s (%s) lặng lẽ từ giã hậu bối sau khi gửi lại đôi lời căn dặn cuối cùng.",
	"%s (%s) khép lại những năm tháng còn lại đúng lúc sương giá đọng trên bậu cửa.",
	"%s (%s) bước khỏi sổ đời trần thế giữa buổi chính ngọ với vầng trán thanh thản.",
	"%s (%s) kết thúc buổi tĩnh tọa nghiêm mật trong yên ắng, thần thức tan nhẹ không phản phệ.",
	"%s (%s) đặt thanh linh kiếm cũ ngang gối rồi lặng lẽ viên tịch.",
	"%s (%s) nán lại ít lâu sau tiết đông chí rồi tan biến như làn khói giữa không gian tĩnh.",
	"%s (%s) đi trọn trăm mùa khổ luyện và dịu dàng hòa vào cõi lặng.",
	"%s (%s) khép lại quãng đời âm thầm cống hiến khi hoàng hôn làm dịu hành lang đá.",
	"%s (%s) hướng về khám thờ tổ tiên trong an lành rồi ngừng hẳn hơi thở.",
	"%s (%s) đặt sang bên những lọ linh đan dang dở và bước khỏi cõi nhân gian.",
	"%s (%s) hoàn tất lượt điều tức chậm rãi cuối cùng rồi khuất dạng khỏi tầm mắt trần ai.",
	"%s (%s) chạm tới ranh giới thọ nguyên với nhịp mạch ổn định và bình an rời cõi thế.",
	"%s (%s) ra đi âm thầm dưới ánh đèn giấy khi rạng đông làm xám nhẹ mái hiên.",
	"%s (%s) gác lại chức vị trần tục và tĩnh lặng bước qua ngưỡng cửa sau cùng.",
	"%s (%s) ngồi nghe mưa sân thêm một khắc bình yên trước khi trút hơi thở cuối.",
	"%s (%s) thở tắt tia sinh cơ cuối cùng giữa làn khói hương và sự kính cẩn trầm lặng.",
	"%s (%s) chìm vào giấc ngủ sâu sau trọn kiếp người và chẳng tỉnh lại khi trời sáng.",
	"%s (%s) hóa giải mọi nợ trần trong khoảnh khắc quy tiên an nhiên thong dong.",
	"%s (%s) khép lại đời tu hành bình dị bên bậc thềm đá ngập ánh chạng vạng.",
	"%s (%s) bình thản rời khỏi danh sách tông môn, để lại bộ đạo bào ngay ngắn và ký ức hiền hòa.",
]

static var _dao_loaded: bool = false
static var _dao_by_id: Dictionary = {}
static var _dao_by_vi: Dictionary = {}
static var _dao_by_vi_base: Dictionary = {}
static var _dao_by_en: Dictionary = {}

static var _gp_loaded: bool = false
static var _gp_kind_en: Dictionary = {}
static var _gp_vi_to_en: Dictionary = {}


static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	return parsed as Dictionary if parsed is Dictionary else {}


const _SECT_NAMED_ARTIFACT_ALIGN_EN := [
	{"en_gloss": "Frost Seal of the Pavilion", "en_aligned": "Frost Seal of Băng Tâm Các", "sect_name": "Băng Tâm Các"},
	{"en_gloss": "Fan of the Gracious Door", "en_aligned": "Fan of Nhã Môn", "sect_name": "Nhã Môn"},
]


## Strips Vietnamese-diacritic parentheticals (e.g. `" (Hoàng Đạo Kỳ)"`) when rendering English.
static func strip_vi_item_paren_if_en(text: String, is_en: bool) -> String:
	if not is_en or text.is_empty():
		return text
	return ProseComposer.strip_vi_item_paren_en(text)


## Localizes an item/relic name via [ItemFactory.localize_item_name] and strips any trailing
## Vietnamese-diacritic parenthetical when [param locale] is English so EN bios stay leak-free.
static func localize_item_name_clean(
	item_val: Variant,
	provider: Object,
	locale: String,
	named_key: String = "",
	db: WorldDB = null
) -> String:
	var nm: String = ItemFactory.localize_item_name(item_val, provider, locale, named_key, db)
	if nm.is_empty():
		return nm
	return strip_vi_item_paren_if_en(nm, locale.strip_edges().to_lower().begins_with("en"))


## Aligns EN glosses of named artifacts that embed a proper sect name in VI when [param ev]
## references that sect, preserving Hán-Việt sect proper nouns and EN/VI entity parity.
static func align_sect_named_artifacts_en(
	text: String, ev: Dictionary, db: WorldDB, is_en: bool
) -> String:
	if not is_en or text.is_empty() or db == null:
		return text
	var matched_any: bool = false
	for rule_v in _SECT_NAMED_ARTIFACT_ALIGN_EN:
		if text.contains(str((rule_v as Dictionary)["en_gloss"])):
			matched_any = true
			break
	if not matched_any:
		return text
	var sect_names: Dictionary = {}
	for raw_sid in Array(ev.get("sects", [])):
		var srec: Dictionary = db.peek_record("sects", str(raw_sid).strip_edges())
		var snm: String = str(srec.get("name", "")).strip_edges()
		if not snm.is_empty():
			sect_names[snm] = true
	var ev_data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	var prose: Dictionary = ev_data.get("prose", {}) as Dictionary if ev_data.get("prose") is Dictionary else {}
	var slots: Dictionary = prose.get("slots", {}) as Dictionary if prose.get("slots") is Dictionary else {}
	for sid_cand in [str(ev_data.get("sect_id", "")), str(slots.get("sect_id", ""))]:
		var sid_t: String = sid_cand.strip_edges()
		if not sid_t.is_empty():
			var srec2: Dictionary = db.peek_record("sects", sid_t)
			var snm2: String = str(srec2.get("name", "")).strip_edges()
			if not snm2.is_empty():
				sect_names[snm2] = true
	for sn_cand in [str(slots.get("sect", "")), str(ev_data.get("sect_name", ""))]:
		var sn_t: String = sn_cand.strip_edges()
		if not sn_t.is_empty():
			sect_names[sn_t] = true
	var out: String = text
	for rule_v2 in _SECT_NAMED_ARTIFACT_ALIGN_EN:
		var rule: Dictionary = rule_v2 as Dictionary
		var s_req: String = str(rule["sect_name"])
		var gloss: String = str(rule["en_gloss"])
		if sect_names.has(s_req) and out.contains(gloss):
			out = out.replace(gloss, str(rule["en_aligned"]))
	return out


static func _contains_vi_diacritic(s: String) -> bool:
	for i in s.length():
		if _VI_DIACRITICS.contains(s.substr(i, 1)):
			return true
	return false


static func _strip_dao_suffix(low_s: String) -> String:
	var out: String = low_s.strip_edges()
	if out.ends_with(" đạo"):
		return out.substr(0, out.length() - 4).strip_edges()
	if out.ends_with(" dao"):
		return out.substr(0, out.length() - 4).strip_edges()
	return out


static func _format_dao_en_with_article(dao_id: String, en_name: String) -> String:
	if _DAO_PROSE_OVERRIDES.has(dao_id):
		return str(_DAO_PROSE_OVERRIDES[dao_id])
	var nm: String = en_name.strip_edges()
	if nm.is_empty():
		return "the Dao"
	if nm.to_lower().begins_with("the "):
		return "the " + nm.substr(4)
	return "the " + nm


static func _ensure_dao_loaded() -> void:
	if _dao_loaded:
		return
	_dao_loaded = true
	var en_recs: Dictionary = _load_json_dict(_DAO_EN_PATH).get("records", {}) as Dictionary
	var vi_recs: Dictionary = _load_json_dict(_DAO_VI_PATH).get("records", {}) as Dictionary
	var base_ways: Array = _load_json_dict(_DAO_DATA_PATH).get("ways", []) as Array
	for raw_id in en_recs:
		var wid: String = str(raw_id).strip_edges().to_lower()
		var en_v: Variant = en_recs[raw_id]
		if wid.is_empty() or not (en_v is Dictionary):
			continue
		var en_nm: String = str((en_v as Dictionary).get("name", "")).strip_edges()
		if en_nm.is_empty():
			continue
		var formatted: String = _format_dao_en_with_article(wid, en_nm)
		_dao_by_id[wid] = formatted
		_dao_by_en[en_nm.to_lower()] = formatted
		var vi_v: Variant = vi_recs.get(raw_id, null)
		if vi_v is Dictionary:
			var vi_nm: String = str((vi_v as Dictionary).get("name", "")).strip_edges().to_lower()
			if not vi_nm.is_empty():
				_dao_by_vi[vi_nm] = formatted
				var vi_base: String = _strip_dao_suffix(vi_nm)
				if not vi_base.is_empty() and not _dao_by_vi_base.has(vi_base):
					_dao_by_vi_base[vi_base] = formatted
	for raw_w in base_ways:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid2: String = str(wd.get("id", "")).strip_edges().to_lower()
		if not _dao_by_id.has(wid2):
			continue
		var fmt2: String = str(_dao_by_id[wid2])
		var w_vi: String = str(wd.get("name", "")).strip_edges().to_lower()
		if not w_vi.is_empty():
			_dao_by_vi[w_vi] = fmt2
			var w_base: String = _strip_dao_suffix(w_vi)
			if not w_base.is_empty() and not _dao_by_vi_base.has(w_base):
				_dao_by_vi_base[w_base] = fmt2


static func _ensure_gp_loaded() -> void:
	if _gp_loaded:
		return
	_gp_loaded = true
	var doc: Dictionary = _load_json_dict(_GREAT_PROJECTS_PATH)
	var kinds_v: Variant = doc.get("kinds", null)
	if kinds_v is Dictionary:
		for raw_k in (kinds_v as Dictionary):
			var kv: Variant = (kinds_v as Dictionary)[raw_k]
			if not (kv is Dictionary):
				continue
			var kd: Dictionary = kv as Dictionary
			var kk: String = str(raw_k).strip_edges().to_lower()
			var k_en: String = str(kd.get("name_en", "")).strip_edges()
			var k_vi: String = str(kd.get("name_vi", "")).strip_edges().to_lower()
			if not kk.is_empty() and not k_en.is_empty():
				_gp_kind_en[kk] = k_en
			if not k_vi.is_empty() and not k_en.is_empty():
				_gp_vi_to_en[k_vi] = k_en
	var sps_v: Variant = doc.get("starting_projects", null)
	if sps_v is Array:
		for raw_sp in (sps_v as Array):
			if not (raw_sp is Dictionary):
				continue
			var spd: Dictionary = raw_sp as Dictionary
			var sp_en: String = str(spd.get("custom_name_en", "")).strip_edges()
			var sp_vi: String = str(spd.get("custom_name_vi", "")).strip_edges().to_lower()
			if not sp_vi.is_empty() and not sp_en.is_empty():
				_gp_vi_to_en[sp_vi] = sp_en


## Translates any Dao Way name or ID across the full `dao.json` + `l10n/{en,vi}/dao.json` catalogue
## into natural English with a leading article (e.g. `"Cân Bằng Đạo"` -> `"the Dao of Balance"`).
static func localize_dao_way_name_en(raw_way: String, way_id: String = "") -> String:
	_ensure_dao_loaded()
	var id_low: String = way_id.strip_edges().to_lower()
	if not id_low.is_empty() and _dao_by_id.has(id_low):
		return str(_dao_by_id[id_low])
	var w: String = raw_way.strip_edges()
	var w_low: String = w.to_lower()
	if _dao_by_id.has(w_low):
		return str(_dao_by_id[w_low])
	if _dao_by_vi.has(w_low):
		return str(_dao_by_vi[w_low])
	if _dao_by_en.has(w_low):
		return str(_dao_by_en[w_low])
	var base: String = _strip_dao_suffix(w_low)
	if not base.is_empty() and _dao_by_vi_base.has(base):
		return str(_dao_by_vi_base[base])
	if w.is_empty() or _contains_vi_diacritic(w):
		return "the Dao"
	if w_low.ends_with(" đạo") or w_low.ends_with(" dao"):
		var orig_base: String = w.substr(0, w.length() - 4).strip_edges()
		if not orig_base.is_empty():
			return "the %s Dao" % orig_base
	return _format_dao_en_with_article("", w)


## Translates a Great Project kind or custom Vietnamese landmark name into English using
## `assets/data/great_projects.json` so EN chronicle entries never leak raw VI names like `Đan Lô`.
static func localize_great_project_name_en(kind: String, raw_name: String, custom_en: String = "") -> String:
	_ensure_gp_loaded()
	var c_en: String = custom_en.strip_edges()
	if not c_en.is_empty() and not _contains_vi_diacritic(c_en):
		return c_en
	var r_low: String = raw_name.strip_edges().to_lower()
	if not r_low.is_empty() and _gp_vi_to_en.has(r_low):
		return str(_gp_vi_to_en[r_low])
	var k_low: String = kind.strip_edges().to_lower()
	if not k_low.is_empty() and _gp_kind_en.has(k_low):
		return str(_gp_kind_en[k_low])
	var r_trim: String = raw_name.strip_edges()
	if not r_trim.is_empty() and not _contains_vi_diacritic(r_trim):
		return r_trim
	return "the grand landmark"


## Renders any `great_project_*` chronicle event (`founded`, `completed`, `stage`, `refined`,
## `repaired`, `decayed`, `setback`, `destroyed`, `damaged`) with localized EN project & place names
## so raw Vietnamese landmark names like `Tụ Linh Đại Trận` never leak into English output.
static func format_great_project_event_text(
	ev_type: String, ev: Dictionary, ev_data: Dictionary, tp: Dictionary, is_en: bool
) -> String:
	var et: String = ev_type.strip_edges().to_lower()
	if et == "great_project_completed" or et == "great_project_finished":
		return format_great_project_completed_text(ev, ev_data, tp, is_en)
	var raw_nm: String = str(tp.get("project_name", ev_data.get("project_name", ""))).strip_edges()
	var kind_s: String = str(tp.get("kind", ev_data.get("kind", ""))).strip_edges()
	var custom_en: String = str(tp.get("custom_name_en", ev_data.get("custom_name_en", ""))).strip_edges()
	var custom_vi: String = str(tp.get("custom_name_vi", ev_data.get("custom_name_vi", ""))).strip_edges()
	var proj_nm: String = (
		localize_great_project_name_en(kind_s, raw_nm, custom_en)
		if is_en
		else (custom_vi if not custom_vi.is_empty() else (raw_nm if not raw_nm.is_empty() else "đại công trình"))
	)
	var pl_nm: String = str(tp.get("place_name", tp.get("place", ev_data.get("place_name", "")))).strip_edges()
	if is_en and not pl_nm.is_empty():
		pl_nm = ProseComposer.localize_dynamic_place_name(pl_nm, true)
	var eid_gp: String = str(ev.get("id", "gp:%s:%s:%d" % [et, raw_nm, int(ev.get("year", 0))])).strip_edges()
	match et:
		"great_project_founded":
			if not pl_nm.is_empty():
				var fi: int = clampi(RngUtils.keyed_index("gp_open:%s" % eid_gp, _GP_FOUNDED_EN_WITH_PLACE.size()), 0, _GP_FOUNDED_EN_WITH_PLACE.size() - 1)
				if _GP_FOUNDED_PLACE_FIRST[fi] == 1:
					return (_GP_FOUNDED_EN_WITH_PLACE[fi] % [pl_nm, proj_nm]) if is_en else (_GP_FOUNDED_VI_WITH_PLACE[fi] % [pl_nm, proj_nm])
				return (_GP_FOUNDED_EN_WITH_PLACE[fi] % [proj_nm, pl_nm]) if is_en else (_GP_FOUNDED_VI_WITH_PLACE[fi] % [proj_nm, pl_nm])
			return ("Construction opened on %s." % proj_nm) if is_en else ("Khởi công %s." % proj_nm)
		"great_project_stage":
			if not pl_nm.is_empty():
				return ("Builders raised another tier of %s at %s, drawing the landmark nearer to completion." % [proj_nm, pl_nm]) if is_en else ("Thợ cả hoàn tất thêm một tầng kiến thiết của %s tại %s, đưa địa tiêu tiến gần ngày lạc thành." % [proj_nm, pl_nm])
			return ("Work advanced a full tier on %s." % proj_nm) if is_en else ("Công trình %s hoàn tất thêm một giai đoạn xây dựng." % proj_nm)
		"great_project_refined":
			if not pl_nm.is_empty():
				return ("Artisans refined %s at %s, sharpening its wards and renown." % [proj_nm, pl_nm]) if is_en else ("Các bậc công nghệ tinh tu %s tại %s, nâng tầm uy lực và danh tiếng." % [proj_nm, pl_nm])
			return ("Artisans further refined %s." % proj_nm) if is_en else ("Đại công trình %s được tinh tu thêm một bậc." % proj_nm)
		"great_project_repaired":
			if not pl_nm.is_empty():
				return ("Masons restored damaged sections of %s at %s, returning the monument to intact standing." % [proj_nm, pl_nm]) if is_en else ("Thợ xây tu bổ xong các phần hư hại của %s tại %s, khôi phục nguyên vẹn diện mạo địa tiêu." % [proj_nm, pl_nm])
			return ("Masons restored %s to intact standing." % proj_nm) if is_en else ("Đại công trình %s đã được tu bổ nguyên vẹn." % proj_nm)
		"great_project_decayed":
			if not pl_nm.is_empty():
				return ("Neglect and passing seasons wore down %s at %s." % [proj_nm, pl_nm]) if is_en else ("Năm tháng phai mờ và thiếu người tu sửa khiến %s tại %s dần xuống cấp." % [proj_nm, pl_nm])
			return ("Passing seasons wore down %s." % proj_nm) if is_en else ("Đại công trình %s dần xuống cấp theo năm tháng." % proj_nm)
		"great_project_setback":
			if not pl_nm.is_empty():
				return ("Work on %s at %s suffered a costly setback that delayed completion." % [proj_nm, pl_nm]) if is_en else ("Công việc kiến thiết %s tại %s gặp trở ngại lớn khiến tiến độ bị chậm lại." % [proj_nm, pl_nm])
			return ("Work on %s suffered a costly setback." % proj_nm) if is_en else ("Tiến độ xây dựng %s gặp trở ngại đáng kể." % proj_nm)
		"great_project_destroyed", "great_project_damaged":
			if not pl_nm.is_empty():
				return ("%s at %s was %s amid turmoil across the province." % [proj_nm, pl_nm, "destroyed" if et == "great_project_destroyed" else "heavily damaged"]) if is_en else ("%s tại %s bị %s giữa cơn biến động của châu quận." % [proj_nm, pl_nm, "phá hủy" if et == "great_project_destroyed" else "hư hại nặng"])
			return ("%s was %s." % [proj_nm, "destroyed" if et == "great_project_destroyed" else "heavily damaged"]) if is_en else ("%s bị %s." % [proj_nm, "phá hủy" if et == "great_project_destroyed" else "hư hại nặng"])
		_:
			if not pl_nm.is_empty():
				return ("Chronicles recorded a turn in the history of %s at %s." % [proj_nm, pl_nm]) if is_en else ("Sử lục ghi nhận một chuyển biến mới của %s tại %s." % [proj_nm, pl_nm])
			return ("Chronicles recorded a turn in the history of %s." % proj_nm) if is_en else ("Sử lục ghi nhận một chuyển biến mới của %s." % proj_nm)


## Renders `great_project_completed` chronicle prose in EN or VI with 8 matched variants,
## localized EN project names, and zero UI jargon.
static func format_great_project_completed_text(
	ev: Dictionary, ev_data: Dictionary, tp: Dictionary, is_en: bool
) -> String:
	var raw_nm: String = str(tp.get("project_name", ev_data.get("project_name", ""))).strip_edges()
	var kind_s: String = str(tp.get("kind", ev_data.get("kind", ""))).strip_edges()
	var custom_en: String = str(tp.get("custom_name_en", ev_data.get("custom_name_en", ""))).strip_edges()
	var custom_vi: String = str(tp.get("custom_name_vi", ev_data.get("custom_name_vi", ""))).strip_edges()
	var proj_nm: String = (
		localize_great_project_name_en(kind_s, raw_nm, custom_en)
		if is_en
		else (custom_vi if not custom_vi.is_empty() else (raw_nm if not raw_nm.is_empty() else "đại công trình"))
	)
	var pl_nm: String = str(tp.get("place_name", tp.get("place", ev_data.get("place_name", "")))).strip_edges()
	if is_en and not pl_nm.is_empty():
		pl_nm = ProseComposer.localize_dynamic_place_name(pl_nm, true)
	var eid_gp: String = str(ev.get("id", "gp:%s:%d" % [raw_nm, int(ev.get("year", 0))])).strip_edges()
	var gi: int = clampi(RngUtils.keyed_index("gp_done:%s" % eid_gp, _GP_EN_WITH_PLACE.size()), 0, _GP_EN_WITH_PLACE.size() - 1)
	if not pl_nm.is_empty():
		if _GP_PLACE_FIRST[gi] == 1:
			return (_GP_EN_WITH_PLACE[gi] % [pl_nm, proj_nm]) if is_en else (_GP_VI_WITH_PLACE[gi] % [pl_nm, proj_nm])
		return (_GP_EN_WITH_PLACE[gi] % [proj_nm, pl_nm]) if is_en else (_GP_VI_WITH_PLACE[gi] % [proj_nm, pl_nm])
	return (
		"After long seasons of labor, %s stood complete, its renown echoing across the realm." % proj_nm
		if is_en
		else "Đại công trình %s đã lạc thành trọn vẹn, tiếng tăm vang vọng khắp đại lục." % proj_nm
	)


## Renders `tick_npc_marriage` chronicle prose in EN or VI with 8 matched variants and zero
## parenthetical `(đạo lữ)` bilingual clutter in EN.
static func format_tick_npc_marriage_text(
	ev: Dictionary, ma_nm: String, mb_nm: String, mpl_nm: String, is_en: bool
) -> String:
	var eid_m: String = str(ev.get("id", "mar:%s:%s:%d" % [ma_nm, mb_nm, int(ev.get("year", 0))])).strip_edges()
	var mi: int = clampi(RngUtils.keyed_index("mar_tpl:%s" % eid_m, _MARRIAGE_EN_WITH_PLACE.size()), 0, _MARRIAGE_EN_WITH_PLACE.size() - 1)
	if not mpl_nm.is_empty():
		if _MARRIAGE_PLACE_FIRST[mi] == 1:
			return (_MARRIAGE_EN_WITH_PLACE[mi] % [mpl_nm, ma_nm, mb_nm]) if is_en else (_MARRIAGE_VI_WITH_PLACE[mi] % [mpl_nm, ma_nm, mb_nm])
		return (_MARRIAGE_EN_WITH_PLACE[mi] % [ma_nm, mb_nm, mpl_nm]) if is_en else (_MARRIAGE_VI_WITH_PLACE[mi] % [ma_nm, mb_nm, mpl_nm])
	return (_MARRIAGE_EN_SOLO[mi] % [ma_nm, mb_nm]) if is_en else (_MARRIAGE_VI_SOLO[mi] % [ma_nm, mb_nm])


## Renders `tick_death` chronicle prose in EN or VI with 16 matched variants keyed by event ID.
static func format_tick_death_text(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, is_en: bool
) -> String:
	var pid: String = str(ev_data.get("a", ev_data.get("person_id", ""))).strip_edges()
	if pid.is_empty():
		var ppl: Array = Array(ev.get("people", []))
		if not ppl.is_empty():
			pid = str(ppl[0]).strip_edges()
	var pname: String = ""
	var r_idx: int = int(ev_data.get("realm_index", -1))
	if db != null and not pid.is_empty():
		var prec: Dictionary = db.peek_record("people", pid)
		if not prec.is_empty():
			pname = str(prec.get("name", pid)).strip_edges()
			if r_idx < 0:
				r_idx = int(prec.get("realm_index", 0))
	if pname.is_empty():
		return ""
	var ri: int = clampi(r_idx if r_idx >= 0 else 0, 0, _REALM_EN.size() - 1)
	var eid_d: String = str(ev.get("id", "death:%s:%d" % [pid, int(ev.get("year", 0))])).strip_edges()
	var di: int = clampi(RngUtils.keyed_index("death_tpl:%s" % eid_d, _DEATH_EN.size()), 0, _DEATH_EN.size() - 1)
	return (_DEATH_EN[di] % [pname, _REALM_EN[ri]]) if is_en else (_DEATH_VI[di] % [pname, _REALM_VI[ri]])
