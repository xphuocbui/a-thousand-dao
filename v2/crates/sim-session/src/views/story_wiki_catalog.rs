//! Canonical 11 tie kinds and 22 guides (including `guide/getting_started`, `T-110`) for the
//! in-game Wiki (`W21-00-W02`), matching v1 `wiki_data.gd` and `V1_GUIDE_ART_PATHS` with
//! `[[entity|shown]]` cross-references.

use sim_api::view_story::WikiLinkDto;
use sim_data::GameData;

use crate::views::Lang;

pub(super) struct WikiTieSpec {
    pub(super) id: &'static str,
    pub(super) en_title: &'static str,
    pub(super) vi_title: &'static str,
    pub(super) zh_title: &'static str,
    pub(super) en_body: &'static str,
    pub(super) vi_body: &'static str,
    pub(super) zh_body: &'static str,
}

pub(super) struct WikiGuideSpec {
    pub(super) id: &'static str,
    pub(super) en_title: &'static str,
    pub(super) vi_title: &'static str,
    pub(super) zh_title: &'static str,
    pub(super) en_body: &'static str,
    pub(super) vi_body: &'static str,
    pub(super) zh_body: &'static str,
    pub(super) see_also_en: &'static str,
    pub(super) see_also_vi: &'static str,
    pub(super) see_also_zh: &'static str,
}

/// All 11 canonical tie kinds from `assets/data/ui_windows.json` (`tie_kinds`).
pub(super) const WIKI_TIE_SPECS: [WikiTieSpec; 11] = [
    WikiTieSpec {
        id: "kin",
        en_title: "Blood Kin",
        vi_title: "Thân Tộc",
        zh_title: "血亲",
        en_body: "Shared clan or family bloodline. Blood kin open inheritance paths in [[guide/succession_karma_codex|Succession]] and respond strongly to family honour or vengeance (see [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Huyết thống gia tộc hoặc thân nhân. Thân tộc mở ra đường kế thừa trong [[guide/succession_karma_codex|Kế Thừa Đạo Thống]] và phản ứng mạnh khi gia tộc gặp biến (xem [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "同族血脉之亲。血亲可在[[guide/succession_karma_codex|道统传承]]中成为传人，并在家族荣辱与复仇事件中产生联动（见[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
    WikiTieSpec {
        id: "master",
        en_title: "Master",
        vi_title: "Sư Phụ",
        zh_title: "师父",
        en_body: "An elder cultivator who took you under their wing, sharing technique insight, [[glossary/tu_vi|tu vi]] guidance, and protection (see [[tie/disciple|Disciple]] and [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Bậc tiền bối thu nhận truyền đạo, chỉ điểm công pháp, [[glossary/tu_vi|tu vi]] và che chở khi gặp nạn (xem [[tie/disciple|Đồ Đệ]] và [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "收徒传道的前辈高人，可传授功法感悟、指点[[glossary/tu_vi|修为]]并在危难时出手相护（见[[tie/disciple|弟子]]与[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
    WikiTieSpec {
        id: "disciple",
        en_title: "Disciple",
        vi_title: "Đồ Đệ",
        zh_title: "弟子",
        en_body: "A junior you accepted to instruct in the Dao. Loyal disciples can inherit your legacy under [[guide/succession_karma_codex|Succession]] and carry your teachings forward (see [[tie/master|Master]]).",
        vi_body: "Hậu bối được bạn thu nhận truyền thụ đạo pháp. Đồ đệ trung thành có thể kế thừa y bát trong [[guide/succession_karma_codex|Kế Thừa Đạo Thống]] (xem [[tie/master|Sư Phụ]]).",
        zh_body: "你收入门下悉心教导的后辈。忠心弟子可在[[guide/succession_karma_codex|道统传承]]中继承衣钵（见[[tie/master|师父]]）。",
    },
    WikiTieSpec {
        id: "ket_nghia",
        en_title: "Sworn Sibling",
        vi_title: "Kết Nghĩa",
        zh_title: "结拜",
        en_body: "Oath-bound brother or sister forged through shared hardship. Sworn siblings rally to your side in duels and crises (see [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Huynh đệ tỷ muội kết nghĩa kim lan qua hoạn nạn. Người kết nghĩa sẵn sàng tương trợ trong tỷ thí và hiểm cảnh (xem [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "历经患难、义结金兰的兄弟姐妹。结拜挚友会在斗法与危局中鼎力相助（见[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
    WikiTieSpec {
        id: "dao_lu",
        en_title: "Dao Companion",
        vi_title: "Đạo Lữ",
        zh_title: "道侣",
        en_body: "A lifelong cultivation partner walking the Dao beside you. Dao companions can co-reside in your [[glossary/dong_phu|cave abode]], dual-cultivate, and anchor your lineage in [[guide/succession_karma_codex|Succession]].",
        vi_body: "Bạn đồng hành trọn đời trên con đường cầu đạo. Đạo lữ có thể cùng cư ngụ tại [[glossary/dong_phu|động phủ]], song tu và duy trì huyết mạch trong [[guide/succession_karma_codex|Kế Thừa Đạo Thống]].",
        zh_body: "携手共赴长生大道的终生伴侣。道侣可同居[[glossary/dong_phu|洞府]]、双修增益并在[[guide/succession_karma_codex|道统传承]]中延续香火。",
    },
    WikiTieSpec {
        id: "companion",
        en_title: "Companion",
        vi_title: "Đồng Hành",
        zh_title: "同行",
        en_body: "A trusted fellow traveler accompanying you across provinces, sharing road hazards, encounters, and sparring practice (see [[guide/seasons|Seasons & Focuses]]).",
        vi_body: "Người đồng hành tin cậy cùng bạn bôn ba khắp châu quận, san sẻ hiểm nguy đường xa và cơ duyên (xem [[guide/seasons|Mùa & Trọng Tâm]]).",
        zh_body: "与你结伴游历九州的同行之人，共担旅途险阻、奇遇与切磋（见[[guide/seasons|季节与专注]]）。",
    },
    WikiTieSpec {
        id: "friend",
        en_title: "Friend",
        vi_title: "Bằng Hữu",
        zh_title: "好友",
        en_body: "Warm mutual regard earned through gifts, conversation, or aid. Friends unlock Tier-2 [[guide/market_auctions|barter]] and favour exchanges.",
        vi_body: "Tình bằng hữu ấm áp vun đắp qua đàm đạo, tặng lễ hoặc tương trợ. Bằng hữu mở khóa [[guide/market_auctions|trao đổi vật phẩm]] và nhờ cậy.",
        zh_body: "通过赠礼、论道与相助建立的深厚交情。好友可开启高阶[[guide/market_auctions|以物易物]]与人情往来。",
    },
    WikiTieSpec {
        id: "rival",
        en_title: "Rival",
        vi_title: "Đối Thủ",
        zh_title: "劲敌",
        en_body: "A fierce peer who measures their realm and martial skill against yours. Sparring a rival sharpens combat insight without necessarily turning lethal (see [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Kỳ phùng địch thủ luôn lấy bạn làm thước đo cảnh giới và chiến lực. Giao thủ với đối thủ giúp mài giũa thực chiến (xem [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "与你互相较劲、以境界与战力一争高下的同辈强敌。与劲敌切磋可磨砺实战感悟（见[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
    WikiTieSpec {
        id: "debt",
        en_title: "Debt of Gratitude",
        vi_title: "Ân Tình",
        zh_title: "恩情",
        en_body: "A karmic favour owed after mercy, rescue, or timely aid. Calling in a debt unlocks steep concessions or emergency help (see [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Món nợ nhân quả hình thành sau khi tha mạng, cứu nguy hoặc trợ lực đúng lúc. Đòi ân tình giúp nhận nhượng bộ lớn hoặc cứu viện khẩn cấp (xem [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "因手下留情、救命之恩或雪中送炭结下的因果人情。动用恩情可换取重礼或危急援手（见[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
    WikiTieSpec {
        id: "enmity",
        en_title: "Enmity",
        vi_title: "Thù Hận",
        zh_title: "宿怨",
        en_body: "Open hostility sparked by slights, broken promises, or bitter defeat. Unchecked enmity escalates into a lethal [[tie/feud|Blood Feud]].",
        vi_body: "Oán hận công khai nảy sinh từ xúc phạm, thất tín hoặc bại trận cay đắng. Thù hận kéo dài có thể leo thang thành [[tie/feud|Huyết Thù]].",
        zh_body: "因羞辱、背信或惨败而结下的公开怨仇。若不化解，宿怨将升级为不死不休的[[tie/feud|血仇]]。",
    },
    WikiTieSpec {
        id: "feud",
        en_title: "Blood Feud",
        vi_title: "Huyết Thù",
        zh_title: "血仇",
        en_body: "Irreconcilable mortal vendetta—typically sworn after killing kin, a [[tie/master|master]], or a [[tie/dao_lu|Dao companion]]. Expect lethal ambushes and sect ripples (see [[guide/ties_mercy_duels|Ties & Mercy]]).",
        vi_body: "Thâm thù huyết hải khó hóa giải—thường kết sau khi sát hại thân nhân, [[tie/master|sư phụ]] hoặc [[tie/dao_lu|đạo lữ]]. Hãy cảnh giác phục kích sinh tử (xem [[guide/ties_mercy_duels|Nhân Duyên & Tỷ Thí]]).",
        zh_body: "不共戴天的血海深仇——多因斩杀血亲、[[tie/master|师父]]或[[tie/dao_lu|道侣]]而起，常引发生死伏击与宗门震荡（见[[guide/ties_mercy_duels|人情与斗法]]）。",
    },
];

/// All 22 canonical guides (`guide/getting_started` onboarding + 21 v1 guides).
pub(super) const WIKI_GUIDE_SPECS: [WikiGuideSpec; 22] = [
    WikiGuideSpec {
        id: "getting_started",
        en_title: "Getting Started",
        vi_title: "Nhập Môn Tu Tiên",
        zh_title: "初入仙途指南",
        en_body: "Welcome to Ten Thousand Daos. Play unfolds season by season across four [[glossary/mua|seasons]] per year: choose a seasonal focus on the turn dock—Cultivate, Closed-Door, Explore, or Mission—or stage Travel from Places (P) and press Enter to advance. Multi-season retreats pause automatically when narrative events, [[glossary/binh_canh|bottlenecks]], or wake triggers fire.\n\n• [[glossary/dao_do|Đạo Đồ]] (D): Spend Dao Points outward from the [[glossary/dao_nguyen|Dao Source]] to unlock stats, Cluster Masteries, and specialized [[glossary/the_way|Dao Ways]]; outer leaves can be refunded later.\n• [[glossary/dong_phu|Cave Abode]] (A): Claim or rent an abode on a rich spirit vein to boost ambient [[glossary/linh_khi|spirit qi]], grow herbs in [[guide/alchemy_spirit_fields|Spirit Fields]], and keep seasonal upkeep paid. Start Alchemy (A), Refining (F), and Talismans (T) from their workshop screens.\n• Cultivation & [[glossary/dot_pha|Breakthroughs]]: Gather [[glossary/tu_vi|tu vi]] to your realm ceiling, prepare pills and wards, and attempt breakthrough to cross the bottleneck and extend [[glossary/tho_nguyen|lifespan]].\n• Quests (J) & World: Accept sect duties and local board contracts in Quests (J), trade at regional Markets, track ties in Relationships (R), and press Q to pin any tooltip or F1 to revisit this Wiki.",
        vi_body: "Chào mừng đến với Vạn Đạo Trường Sinh. Cuộc tu hành diễn ra theo bốn [[glossary/mua|mùa]] mỗi năm: chọn trọng tâm mùa trên thanh lượt—Tu luyện, Bế quan, Thám hiểm hoặc Nhiệm vụ—hoặc đặt lịch Du hành từ Địa Điểm (P) rồi nhấn Enter để qua mùa. Bế quan nhiều mùa tự động dừng khi có sự kiện, [[glossary/binh_canh|bình cảnh]] hoặc điều kiện đánh thức.\n\n• [[glossary/dao_do|Đạo Đồ]] (D): Dùng điểm Đạo Đồ mở rộng từ [[glossary/dao_nguyen|Đạo Nguyên]] để tăng chỉ số, Tinh Thông chòm sao và khai mở [[glossary/the_way|Đạo Lộ]]; các nút ngoài có thể tẩy mạch hoàn điểm.\n• [[glossary/dong_phu|Động Phủ]] (A): Khai mở hoặc thuê động phủ trên linh mạch để tăng [[glossary/linh_khi|linh khí]], trồng linh thảo tại [[guide/alchemy_spirit_fields|Linh Điền]] và duy trì phí bảo dưỡng; mở Luyện Đan (A), Luyện Bảo (F) và Phù Lục (T) trực tiếp tại các xưởng riêng.\n• Tu Luyện & [[glossary/dot_pha|Đột Phá]]: Tích lũy [[glossary/tu_vi|tu vi]] tới đỉnh cảnh giới, chuẩn bị đan dược và hộ thuẫn rồi đột phá vượt bình cảnh để gia tăng [[glossary/tho_nguyen|thọ nguyên]].\n• Nhiệm Vụ (J) & Thế Giới: Nhận nhiệm vụ tông môn và bảng yết thị tại Nhiệm Vụ (J), giao dịch ở Phường Thị, theo dõi nhân duyên tại Quan Hệ (R), nhấn Q để ghim chú giải và F1 mở Đạo Điển.",
        zh_body: "欢迎踏入万道长生。修行按每年四[[glossary/mua|季]]推进：在回合栏选定本季重心——修炼、闭关、探索或历练——或在地点（P）安排游历，按 Enter 推进季节。多季闭关遇事件、[[glossary/binh_canh|瓶颈]]或唤醒条件时会自动停步。\n\n• [[glossary/dao_do|道图]]（D）：自[[glossary/dao_nguyen|道源]]向外投入道点，解锁属性、星群专精与[[glossary/the_way|大道]]；外围叶节点日后可洗脉退还。\n• [[glossary/dong_phu|洞府]]（A）：在灵脉上开辟或租赁洞府以提升[[glossary/linh_khi|灵气]]，打理[[guide/alchemy_spirit_fields|灵田]]培育灵草并按季缴纳维护费用；炼丹（A）、炼器（F）与制符（T）需在对应工坊界面开启。\n• 修炼与[[glossary/dot_pha|突破]]：积攒[[glossary/tu_vi|修为]]至境界圆满，备妥丹药与护盾后尝试突破瓶颈，晋升大境界并延展[[glossary/tho_nguyen|寿元]]。\n• 任务（J）与天下：在任务（J）接取宗门委派与地方悬赏，于坊市交易物资，在人情（R）维系羁绊；按 Q 钉选提示，按 F1 随时查阅道典。",
        see_also_en: "See also: [[guide/seasons|Seasons & Focuses]] · [[guide/dao_do|Đạo Đồ]] · [[guide/cave_abode|Cave Abode & Works]] · [[guide/breakthroughs|Breakthroughs & Bottlenecks]] · [[guide/controls_shortcuts|Controls & Shortcuts]].",
        see_also_vi: "Xem thêm: [[guide/seasons|Mùa & Trọng Tâm]] · [[guide/dao_do|Đạo Đồ]] · [[guide/cave_abode|Động Phủ & Công Trình]] · [[guide/breakthroughs|Đột Phá & Bình Cảnh]] · [[guide/controls_shortcuts|Điều Khiển & Phím Tắt]].",
        see_also_zh: "另见：[[guide/seasons|季节与专注]] · [[guide/dao_do|道图]] · [[guide/cave_abode|洞府与设施]] · [[guide/breakthroughs|突破与瓶颈]] · [[guide/controls_shortcuts|操作与快捷键]]。",
    },
    WikiGuideSpec {
        id: "controls_shortcuts",
        en_title: "Controls & Shortcuts",
        vi_title: "Điều Khiển & Phím Tắt",
        zh_title: "操作与快捷键",
        en_body: "Map & Windows: C Character · I Inventory · R Relationships · S Sect · V Province · J Quests · K Rankings · N News · P Places · D [[glossary/dao_do|Đạo Đồ]] · A [[glossary/dong_phu|Cave Abode]] · X Codex · F1 Wiki · F Refining · B Beasts · E Economy · O Outliner. Press Enter to end a [[glossary/mua|season]] and Q to pin tooltips.",
        vi_body: "Bản đồ & Cửa sổ: C Nhân Vật · I Túi Đồ · R Quan Hệ · S Tông Môn · V Châu Quận · J Nhiệm Vụ · K Bảng Xếp Hạng · N Tin Tức · P Địa Điểm · D [[glossary/dao_do|Đạo Đồ]] · A [[glossary/dong_phu|Động Phủ]] · X Thiên Thư · F1 Bách Khoa · F Luyện Chế · B Linh Thú · E Kinh Tế · O Ghi Nhớ.",
        zh_body: "地图与窗口：C 角色 · I 储物 · R 人情 · S 宗门 · V 州府 · J 任务 · K 榜单 · N 闻录 · P 地点 · D [[glossary/dao_do|道图]] · A [[glossary/dong_phu|洞府]] · X 天书 · F1 百科 · F 炼制 · B 灵兽 · E 经济 · O 备忘。按 Enter 结束本[[glossary/mua|季]]，按 Q 钉选提示。",
        see_also_en: "See also: [[guide/tooltips|Tooltips & Pinning]] · [[guide/seasons|Seasons & Focuses]].",
        see_also_vi: "Xem thêm: [[guide/tooltips|Chú Giải & Ghim Thẻ]] · [[guide/seasons|Mùa & Trọng Tâm]].",
        see_also_zh: "另见：[[guide/tooltips|提示与钉选]] · [[guide/seasons|季节与专注]]。",
    },
    WikiGuideSpec {
        id: "tooltips",
        en_title: "Tooltips & Pinning",
        vi_title: "Chú Giải & Ghim Thẻ",
        zh_title: "提示与钉选",
        en_body: "Hover highlighted terms, stats, or entities to inspect breakdowns; press Q or middle-click to lock a card and follow nested links into the [[guide/controls_shortcuts|Wiki]].",
        vi_body: "Di chuột lên thuật ngữ, chỉ số hoặc thực thể để xem chi tiết; nhấn Q hoặc chuột giữa để khóa thẻ và mở liên kết lồng nhau trong [[guide/controls_shortcuts|Đạo Điển]].",
        zh_body: "悬停于高亮术语、属性或实体即可查看详析；按 Q 或中键锁定卡片，并顺着嵌套词条深入查阅[[guide/controls_shortcuts|操作与快捷键]]。",
        see_also_en: "See also: [[guide/controls_shortcuts|Controls & Shortcuts]].",
        see_also_vi: "Xem thêm: [[guide/controls_shortcuts|Điều Khiển & Phím Tắt]].",
        see_also_zh: "另见：[[guide/controls_shortcuts|操作与快捷键]]。",
    },
    WikiGuideSpec {
        id: "seasons",
        en_title: "Seasons & Focuses",
        vi_title: "Mùa & Trọng Tâm",
        zh_title: "季节与专注",
        en_body: "Each year advances through four [[glossary/mua|seasons]]. Choose a seasonal focus—cultivating [[glossary/tu_vi|tu vi]], traveling, working, or retreating—while tracking [[glossary/tho_nguyen|lifespan]].",
        vi_body: "Mỗi năm gồm bốn [[glossary/mua|mùa]]. Chọn trọng tâm từng mùa như tu luyện [[glossary/tu_vi|tu vi]], du hành, làm nhiệm vụ hay bế quan trong giới hạn [[glossary/tho_nguyen|thọ nguyên]].",
        zh_body: "每年分为四[[glossary/mua|季]]。每季可选择修炼[[glossary/tu_vi|修为]]、游历、历练或闭关，同时留意[[glossary/tho_nguyen|寿元]]消耗。",
        see_also_en: "See also: [[glossary/mua|Season]] · [[guide/closed_door_stepper|Closed-Door Auto-Stepper]].",
        see_also_vi: "Xem thêm: [[glossary/mua|Mùa]] · [[guide/closed_door_stepper|Bế Quan Tự Động]].",
        see_also_zh: "另见：[[glossary/mua|季节]] · [[guide/closed_door_stepper|闭关自动推进]]。",
    },
    WikiGuideSpec {
        id: "breakthroughs",
        en_title: "Breakthroughs & Bottlenecks",
        vi_title: "Đột Phá & Bình Cảnh",
        zh_title: "突破与瓶颈",
        en_body: "At each realm ceiling you face a [[glossary/binh_canh|bottleneck]]. Prepare pills, wards, and ambient [[glossary/linh_khi|spirit qi]] before attempting [[glossary/dot_pha|breakthrough]] to ascend to the next [[glossary/canh_gioi|realm]].",
        vi_body: "Tại đỉnh mỗi đại cảnh giới bạn gặp [[glossary/binh_canh|bình cảnh]]. Hãy chuẩn bị đan dược, hộ thuẫn và [[glossary/linh_khi|linh khí]] trước khi [[glossary/dot_pha|đột phá]] lên [[glossary/canh_gioi|cảnh giới]] mới.",
        zh_body: "抵达大境界圆满时会遇[[glossary/binh_canh|瓶颈]]。提前备好丹药、护盾与充沛[[glossary/linh_khi|灵气]]，方可顺利[[glossary/dot_pha|突破]]晋升更高[[glossary/canh_gioi|境界]]。",
        see_also_en: "See also: [[glossary/dot_pha|Breakthrough]] · [[glossary/binh_canh|Bottleneck]].",
        see_also_vi: "Xem thêm: [[glossary/dot_pha|Đột Phá]] · [[glossary/binh_canh|Bình Cảnh]].",
        see_also_zh: "另见：[[glossary/dot_pha|突破]] · [[glossary/binh_canh|瓶颈]]。",
    },
    WikiGuideSpec {
        id: "herbs_alchemy",
        en_title: "Spirit Herbs & Alchemy",
        vi_title: "Linh Thảo & Luyện Đan",
        zh_title: "灵草与炼丹",
        en_body: "Gather or grow aged spirit herbs in [[guide/alchemy_spirit_fields|Spirit Fields]] and refine them into recovery or [[glossary/dot_pha|breakthrough]] pills while watching pill toxicity.",
        vi_body: "Thu thập hoặc trồng linh thảo lâu năm tại [[guide/alchemy_spirit_fields|Linh Điền]] để luyện chế đan hồi phục và đan [[glossary/dot_pha|đột phá]], đồng thời kiểm soát đan độc.",
        zh_body: "采集或在[[guide/alchemy_spirit_fields|灵田]]培育年份灵草，炼制疗伤与[[glossary/dot_pha|突破]]灵丹，并留意丹毒累积。",
        see_also_en: "See also: [[guide/alchemy_spirit_fields|Alchemy & Spirit Fields]].",
        see_also_vi: "Xem thêm: [[guide/alchemy_spirit_fields|Đan Lô & Linh Điền]].",
        see_also_zh: "另见：[[guide/alchemy_spirit_fields|炼丹炉与灵田]]。",
    },
    WikiGuideSpec {
        id: "dao_do",
        en_title: "Đạo Đồ (Dao Diagram)",
        vi_title: "Đạo Đồ (Tinh Đồ Tu Hành)",
        zh_title: "道图（修行星图）",
        en_body: "Radiate outward from the [[glossary/dao_nguyen|Dao Source]] on the [[glossary/dao_do|Đạo Đồ]], linking nodes into clusters and unlocking specialized [[glossary/the_way|Dao Ways]].",
        vi_body: "Từ [[glossary/dao_nguyen|Đạo Nguyên]] trung tâm của [[glossary/dao_do|Đạo Đồ]], nối tinh điểm thành chòm sao và khai mở các [[glossary/the_way|Đạo Lộ]] chuyên sâu.",
        zh_body: "自[[glossary/dao_do|道图]]中心的[[glossary/dao_nguyen|道源]]向外延展，连通星点激活星群专精并开启[[glossary/the_way|大道]]。",
        see_also_en: "See also: [[guide/dao_do_respec|Đạo Đồ Leaf Respec]].",
        see_also_vi: "Xem thêm: [[guide/dao_do_respec|Tẩy Mạch Đạo Đồ]].",
        see_also_zh: "另见：[[guide/dao_do_respec|洗脉重置]]。",
    },
    WikiGuideSpec {
        id: "combat_formations",
        en_title: "Combat & Formation Diagrams",
        vi_title: "Chiến Đấu & Trận Đồ",
        zh_title: "斗法与阵图",
        en_body: "Learn formation diagrams to reserve spiritual power and weave multi-node tactical arrays alongside your [[guide/combat_stances_wards|combat stances and wards]].",
        vi_body: "Lĩnh ngộ trận đồ để giữ linh lực và bày trận pháp nhiều nút kết hợp với [[guide/combat_stances_wards|thế trận và hộ thuẫn]].",
        zh_body: "研习阵图并预留灵力，在斗法中布下多节点战术大阵，与[[guide/combat_stances_wards|身法与护盾]]相辅相成。",
        see_also_en: "See also: [[guide/combat_stances_wards|Combat Stances & Wards]].",
        see_also_vi: "Xem thêm: [[guide/combat_stances_wards|Thế Trận & Hộ Thuẫn]].",
        see_also_zh: "另见：[[guide/combat_stances_wards|斗法姿态与护盾]]。",
    },
    WikiGuideSpec {
        id: "market_auctions",
        en_title: "Markets, Barter & Auctions",
        vi_title: "Phường Thị, Trao Đổi & Đấu Giá",
        zh_title: "坊市、易物与拍卖会",
        en_body: "Trade regional commodities for [[glossary/linh_thach|spirit stones]], browse Treasure Pavilion showcase lots, barter with peers, and bid on rare relics at seasonal auctions.",
        vi_body: "Giao dịch tài nguyên theo giá vùng bằng [[glossary/linh_thach|linh thạch]], xem kỳ vật Vạn Bảo Lâu, trao đổi cùng tu sĩ và đấu giá bảo vật định kỳ.",
        zh_body: "在各地坊市以[[glossary/linh_thach|灵石]]买卖大宗物资，选购万宝楼展台奇物，与同道易物并参与定期拍卖会。",
        see_also_en: "See also: [[glossary/linh_thach|Spirit Stones]].",
        see_also_vi: "Xem thêm: [[glossary/linh_thach|Linh Thạch]].",
        see_also_zh: "另见：[[glossary/linh_thach|灵石]]。",
    },
    WikiGuideSpec {
        id: "cave_abode",
        en_title: "Cave Abode & Works",
        vi_title: "Động Phủ & Công Trình",
        zh_title: "洞府与设施",
        en_body: "Establish a [[glossary/dong_phu|cave abode]] on a rich [[glossary/linh_khi|spirit vein]] to raise gathering arrays, [[guide/alchemy_spirit_fields|Spirit Fields]], alchemy halls, and beast pens.",
        vi_body: "Khai mở [[glossary/dong_phu|động phủ]] trên [[glossary/linh_khi|linh mạch]] dồi dào để xây tụ linh trận, [[guide/alchemy_spirit_fields|linh điền]], đan phòng và linh thú viên.",
        zh_body: "在充沛[[glossary/linh_khi|灵气]]灵脉上开辟[[glossary/dong_phu|洞府]]，建造聚灵阵、[[guide/alchemy_spirit_fields|灵田]]、丹房与灵兽园。",
        see_also_en: "See also: [[glossary/dong_phu|Cave Abode]] · [[guide/alchemy_spirit_fields|Alchemy & Spirit Fields]].",
        see_also_vi: "Xem thêm: [[glossary/dong_phu|Động Phủ]] · [[guide/alchemy_spirit_fields|Đan Lô & Linh Điền]].",
        see_also_zh: "另见：[[glossary/dong_phu|洞府]] · [[guide/alchemy_spirit_fields|炼丹炉与灵田]]。",
    },
    WikiGuideSpec {
        id: "talismans_phu_bao",
        en_title: "Talismans & Phù Bảo",
        vi_title: "Phù Lục & Phù Bảo",
        zh_title: "符箓与符宝",
        en_body: "Inscribe consumable talismans for sudden bursts of offence or warding, and arm high-tier Phù Bảo sealed with a senior cultivator's strike for lethal encounters (see [[guide/combat_stances_wards|Combat Stances]]).",
        vi_body: "Chế tác phù lục tiêu hao để bùng phát công kích hoặc phòng hộ, và trang bị Phù Bảo phong ấn uy năng tiền bối cho sinh tử chiến (xem [[guide/combat_stances_wards|Thế Trận & Hộ Thuẫn]]).",
        zh_body: "绘制一次性符箓以在关键时刻爆发攻防，并配备封存前辈威能的符宝应对绝境（见[[guide/combat_stances_wards|斗法姿态与护盾]]）。",
        see_also_en: "See also: [[guide/artifact_refining|Artifact Refining]].",
        see_also_vi: "Xem thêm: [[guide/artifact_refining|Luyện Bảo]].",
        see_also_zh: "另见：[[guide/artifact_refining|炼器]]。",
    },
    WikiGuideSpec {
        id: "spirit_beasts_insects",
        en_title: "Spirit Beasts & Insects",
        vi_title: "Linh Thú & Linh Trùng",
        zh_title: "灵兽与灵虫",
        en_body: "Tame loyal spirit beasts or raise evolving insect swarms inside your [[glossary/dong_phu|cave abode]]. Feed demon cores, bond a natal companion, and deploy them in battle.",
        vi_body: "Thuần dưỡng linh thú trung thành hoặc nuôi đàn linh trùng tiến hóa tại [[glossary/dong_phu|động phủ]]. Cho ăn yêu đan, kết khế ước bản mệnh và xuất chiến.",
        zh_body: "在[[glossary/dong_phu|洞府]]驯养灵兽或培育可进化的灵虫群。喂食妖丹、缔结本命契约并携之上阵斗法。",
        see_also_en: "See also: [[guide/cave_abode|Cave Abode & Works]].",
        see_also_vi: "Xem thêm: [[guide/cave_abode|Động Phủ & Công Trình]].",
        see_also_zh: "另见：[[guide/cave_abode|洞府与设施]]。",
    },
    WikiGuideSpec {
        id: "artifact_refining",
        en_title: "Artifact Refining (Luyện Bảo)",
        vi_title: "Luyện Bảo (Chế Tạo Pháp Bảo)",
        zh_title: "炼器（法宝锻造）",
        en_body: "Combine spirit ores, beast parts, and furnace fire to forge tiered weapons, robes, and wards tailored to your element (see [[guide/market_auctions|Markets]] and [[guide/talismans_phu_bao|Talismans]]).",
        vi_body: "Kết hợp linh khoáng, yêu tài và địa hỏa để rèn đúc pháp bảo, đạo bào và hộ thuẫn hợp ngũ hành (xem [[guide/market_auctions|Phường Thị]] và [[guide/talismans_phu_bao|Phù Lục]]).",
        zh_body: "以灵矿、妖材配地火锻造契合自身五行的各阶法宝、法袍与护具（见[[guide/market_auctions|坊市]]与[[guide/talismans_phu_bao|符箓]]）。",
        see_also_en: "See also: [[guide/cave_abode|Cave Abode & Works]].",
        see_also_vi: "Xem thêm: [[guide/cave_abode|Động Phủ & Công Trình]].",
        see_also_zh: "另见：[[guide/cave_abode|洞府与设施]]。",
    },
    WikiGuideSpec {
        id: "combat_stances_wards",
        en_title: "Combat Stances & Wards",
        vi_title: "Thế Trận & Hộ Thuẫn",
        zh_title: "斗法姿态与护盾",
        en_body: "Balance offensive pressure, defensive wards, and spiritual-power pacing before each duel. Pair stances with [[guide/combat_formations|Formation Diagrams]] and [[guide/combat_belt_pills|Combat Belt Pills]].",
        vi_body: "Cân bằng áp lực công kích, hộ thuẫn phòng ngự và nhịp tiêu hao linh lực trước mỗi trận đấu. Kết hợp cùng [[guide/combat_formations|Trận Đồ]] và [[guide/combat_belt_pills|Đan Đai]].",
        zh_body: "战前权衡攻势、护盾防御与灵力节奏，并与[[guide/combat_formations|阵图]]及[[guide/combat_belt_pills|战带丹药]]协同搭配。",
        see_also_en: "See also: [[guide/combat_formations|Combat & Formation Diagrams]] · [[guide/combat_belt_pills|Combat Belt Pills]].",
        see_also_vi: "Xem thêm: [[guide/combat_formations|Chiến Đấu & Trận Đồ]] · [[guide/combat_belt_pills|Đan Đai Chiến Đấu]].",
        see_also_zh: "另见：[[guide/combat_formations|斗法与阵图]] · [[guide/combat_belt_pills|战带丹药]]。",
    },
    WikiGuideSpec {
        id: "great_projects",
        en_title: "Great Projects (Kỳ Công)",
        vi_title: "Kỳ Công Châu Quận",
        zh_title: "州府奇工",
        en_body: "Provinces and Great Sects invest [[glossary/linh_thach|spirit stones]] over many [[glossary/mua|seasons]] to raise monumental arrays, teleport networks, and grand furnaces across the continent.",
        vi_body: "Châu quận và Đại Tông đầu tư [[glossary/linh_thach|linh thạch]] qua nhiều [[glossary/mua|mùa]] để dựng kỳ công đại trận, truyền tống trận và cự lò luyện khí.",
        zh_body: "州府与大宗倾注[[glossary/linh_thach|灵石]]历经多[[glossary/mua|季]]修筑奇工大阵、传送阵与巨型炼器炉，重塑大陆格局。",
        see_also_en: "See also: [[glossary/linh_thach|Spirit Stones]].",
        see_also_vi: "Xem thêm: [[glossary/linh_thach|Linh Thạch]].",
        see_also_zh: "另见：[[glossary/linh_thach|灵石]]。",
    },
    WikiGuideSpec {
        id: "ties_mercy_duels",
        en_title: "Relationships, Ties & Mercy Duels",
        vi_title: "Nhân Duyên, Quan Hệ & Tỷ Thí",
        zh_title: "人情、羁绊与斗法留手",
        en_body: "Build [[tie/friend|friendships]], swear [[tie/ket_nghia|oaths]], or bond a [[tie/dao_lu|Dao companion]]. Sparring spares lives and earns respect, while killing kin can ignite a lifelong [[tie/feud|Blood Feud]].",
        vi_body: "Kết giao [[tie/friend|bằng hữu]], [[tie/ket_nghia|kết nghĩa]] hay nên duyên [[tie/dao_lu|đạo lữ]]. Tỷ thí giữ mạng giúp tăng thanh danh, còn sát hại thân nhân sẽ gây [[tie/feud|huyết thù]].",
        zh_body: "结交[[tie/friend|好友]]、[[tie/ket_nghia|结拜]]或缔结[[tie/dao_lu|道侣]]。切磋留手可赢敬重，而斩杀亲眷则可能结下不死不休的[[tie/feud|血仇]]。",
        see_also_en: "See also: [[tie/dao_lu|Dao Companion]] · [[tie/feud|Blood Feud]].",
        see_also_vi: "Xem thêm: [[tie/dao_lu|Đạo Lữ]] · [[tie/feud|Huyết Thù]].",
        see_also_zh: "另见：[[tie/dao_lu|道侣]] · [[tie/feud|血仇]]。",
    },
    WikiGuideSpec {
        id: "succession_karma_codex",
        en_title: "Succession, Karma & Codex",
        vi_title: "Kế Thừa, Nhân Quả & Thiên Thư",
        zh_title: "传承、因果与天书",
        en_body: "When a mortal life ends in Continue mode, spend Karma earned in your [[glossary/thien_thu|Codex]] to continue as an eligible [[tie/kin|heir]] or [[tie/disciple|disciple]] with capped estate inheritance.",
        vi_body: "Khi tọa hóa ở chế độ Kế Tục, dùng Nhân Quả tích lũy trong [[glossary/thien_thu|Thiên Thư]] để nhập xác [[tie/kin|thân tộc]] hoặc [[tie/disciple|đồ đệ]] đủ điều kiện kế thừa di sản.",
        zh_body: "在续世模式坐化后，可消耗[[glossary/thien_thu|天书]]累积的因果，选择合资格的[[tie/kin|血亲]]或[[tie/disciple|弟子]]继承部分遗泽继续修行。",
        see_also_en: "See also: [[glossary/thien_thu|Codex]].",
        see_also_vi: "Xem thêm: [[glossary/thien_thu|Thiên Thư]].",
        see_also_zh: "另见：[[glossary/thien_thu|天书]]。",
    },
    WikiGuideSpec {
        id: "combat_belt_pills",
        en_title: "Combat Belt Pills (Đan Đai)",
        vi_title: "Đan Đai Chiến Đấu",
        zh_title: "战带丹药",
        en_body: "Bind recovery pills in Fight Prep to fire automatically mid-battle at critical vitality or spiritual-power thresholds (see [[guide/herbs_alchemy|Spirit Herbs & Alchemy]] and [[guide/combat_stances_wards|Combat Stances]]).",
        vi_body: "Gắn đan hồi phục ở bước Chuẩn Bị Chiến Đấu để tự động dùng giữa trận khi khí huyết hoặc linh lực tụt ngưỡng nguy hiểm (xem [[guide/herbs_alchemy|Linh Thảo & Luyện Đan]]).",
        zh_body: "在战前准备中将恢复灵丹绑定至战带，当气血或灵力跌破阈值时自动服下救急（见[[guide/herbs_alchemy|灵草与炼丹]]）。",
        see_also_en: "See also: [[guide/combat_stances_wards|Combat Stances & Wards]] · [[guide/herbs_alchemy|Spirit Herbs & Alchemy]].",
        see_also_vi: "Xem thêm: [[guide/combat_stances_wards|Thế Trận & Hộ Thuẫn]] · [[guide/herbs_alchemy|Linh Thảo & Luyện Đan]].",
        see_also_zh: "另见：[[guide/combat_stances_wards|斗法姿态与护盾]] · [[guide/herbs_alchemy|灵草与炼丹]]。",
    },
    WikiGuideSpec {
        id: "dao_do_respec",
        en_title: "Đạo Đồ Leaf Respec (Tẩy Mạch)",
        vi_title: "Tẩy Mạch Đạo Đồ",
        zh_title: "道图洗脉重置",
        en_body: "Refund outer leaf nodes, prunable subtrees, Side-Tree ranks, or Cluster Masteries on the [[glossary/dao_do|Đạo Đồ]] using Tẩy Mạch Đan or [[glossary/linh_thach|spirit stones]].",
        vi_body: "Hoàn trả tinh điểm ngoài cùng, nhánh phụ hoặc tinh thông chòm sao trên [[glossary/dao_do|Đạo Đồ]] bằng Tẩy Mạch Đan hoặc [[glossary/linh_thach|linh thạch]].",
        zh_body: "使用洗脉丹或[[glossary/linh_thach|灵石]]退还[[glossary/dao_do|道图]]外围叶节点、可裁剪子树或星群专精点数。",
        see_also_en: "See also: [[glossary/dao_do|Đạo Đồ]] · [[guide/dao_do|Đạo Đồ]].",
        see_also_vi: "Xem thêm: [[glossary/dao_do|Đạo Đồ]] · [[guide/dao_do|Đạo Đồ]].",
        see_also_zh: "另见：[[glossary/dao_do|道图]] · [[guide/dao_do|道图]]。",
    },
    WikiGuideSpec {
        id: "alchemy_spirit_fields",
        en_title: "Alchemy Cauldron & Spirit Fields",
        vi_title: "Đan Lô & Linh Điền",
        zh_title: "炼丹炉与灵田",
        en_body: "Tend Spirit Fields inside your [[glossary/dong_phu|cave abode]] to age herbs each [[glossary/mua|season]] and supply multi-season batches in the Alchemy Cauldron.",
        vi_body: "Chăm sóc Linh Điền trong [[glossary/dong_phu|động phủ]] để linh thảo tăng tuổi mỗi [[glossary/mua|mùa]] và cung cấp dược liệu cho Đan Lô.",
        zh_body: "打理[[glossary/dong_phu|洞府]]内的灵田，令灵草每[[glossary/mua|季]]增长年份，源源不断供给炼丹炉。",
        see_also_en: "See also: [[guide/herbs_alchemy|Spirit Herbs & Alchemy]] · [[guide/cave_abode|Cave Abode]].",
        see_also_vi: "Xem thêm: [[guide/herbs_alchemy|Linh Thảo & Luyện Đan]] · [[guide/cave_abode|Động Phủ]].",
        see_also_zh: "另见：[[guide/herbs_alchemy|灵草与炼丹]] · [[guide/cave_abode|洞府]]。",
    },
    WikiGuideSpec {
        id: "closed_door_stepper",
        en_title: "Closed-Door Auto-Stepper",
        vi_title: "Bế Quan Tự Động",
        zh_title: "闭关自动推进",
        en_body: "Advance quiet [[glossary/mua|seasons]] automatically during closed-door retreats or crafting jobs; press Space to pause, and it stops automatically for events or [[glossary/binh_canh|bottlenecks]].",
        vi_body: "Tự động qua các [[glossary/mua|mùa]] yên ả khi bế quan hoặc luyện chế nhiều mùa; nhấn Space để tạm dừng, hệ thống tự dừng khi có sự kiện hay [[glossary/binh_canh|bình cảnh]].",
        zh_body: "闭关或多季炼制时自动跳过平静[[glossary/mua|季节]]；随时按 Space 暂停，遇事件或[[glossary/binh_canh|瓶颈]]自动停步。",
        see_also_en: "See also: [[glossary/be_quan|Closed-Door Retreat]] · [[guide/seasons|Seasons]].",
        see_also_vi: "Xem thêm: [[glossary/be_quan|Bế Quan]] · [[guide/seasons|Mùa & Trọng Tâm]].",
        see_also_zh: "另见：[[glossary/be_quan|闭关]] · [[guide/seasons|季节与专注]]。",
    },
    WikiGuideSpec {
        id: "cultivator_aging",
        en_title: "Cultivator Aging (3-Stage Portrait Arc)",
        vi_title: "Lão Hóa Tu Sĩ (3 Giai Đoạn Chân Dung)",
        zh_title: "修士衰老（三阶段立绘）",
        en_body: "Cultivators pass through Youth (<24), Prime (24 to <92% [[glossary/tho_nguyen|lifespan]]), and sticky Old (>=92% lifespan), retained even after a later [[glossary/dot_pha|breakthrough]].",
        vi_body: "Tu sĩ trải qua ba giai đoạn chân dung theo [[glossary/tho_nguyen|thọ nguyên]]: Thiếu Niên (<24), Tráng Niên (24 đến <92% thọ nguyên) và Lão Niên (>=92%, giữ nguyên ngay cả khi [[glossary/dot_pha|đột phá]] sau đó).",
        zh_body: "修士随[[glossary/tho_nguyen|寿元]]历经少年（<24岁）、盛年（24岁至92%寿元）与苍老（≥92%寿元，此后即便[[glossary/dot_pha|突破]]亦保留沧桑容颜）。",
        see_also_en: "See also: [[glossary/tho_nguyen|Lifespan]] · [[guide/breakthroughs|Breakthroughs]].",
        see_also_vi: "Xem thêm: [[glossary/tho_nguyen|Thọ Nguyên]] · [[guide/breakthroughs|Đột Phá]].",
        see_also_zh: "另见：[[glossary/tho_nguyen|寿元]] · [[guide/breakthroughs|突破]]。",
    },
];

/// Resolves localized `(title, body_markup)` for one canonical guide, preferring authored Tier-2
/// `ui_terms` overlay records (`assets/data/l10n/{en,vi,zh_CN}/ui_terms.json`) and guaranteeing
/// `[[entity|shown]]` cross-reference links.
pub(super) fn resolve_guide_entry(
    spec: &WikiGuideSpec,
    locale: &str,
    lang: Lang,
    gd: &GameData,
) -> (String, String) {
    let rec_id = format!("wiki.{}", spec.id);
    // For Zh, check whether `zh_CN` actually authored a record (not an `en` fallback copy).
    let overlay_usable = if lang == Lang::Zh {
        let zh_t = gd.l10n_str("zh_CN", "ui_terms", &rec_id, "title");
        let en_t = gd.l10n_str("en", "ui_terms", &rec_id, "title");
        zh_t.is_some() && zh_t != en_t
    } else {
        true
    };
    let title = if overlay_usable {
        gd.l10n_str(locale, "ui_terms", &rec_id, "title")
            .unwrap_or_else(|| lang.pick(spec.en_title, spec.vi_title, spec.zh_title))
            .to_owned()
    } else {
        spec.zh_title.to_owned()
    };
    let mut body = if overlay_usable {
        let summary = gd
            .l10n_str(locale, "ui_terms", &rec_id, "summary")
            .unwrap_or("")
            .trim();
        let prose = gd
            .l10n_str(locale, "ui_terms", &rec_id, "body")
            .unwrap_or("")
            .trim();
        match (summary.is_empty(), prose.is_empty()) {
            (false, false) => {
                if prose.starts_with(summary) {
                    prose.to_owned()
                } else {
                    format!("{summary}\n\n{prose}")
                }
            }
            (false, true) => summary.to_owned(),
            (true, false) => prose.to_owned(),
            (true, true) => lang
                .pick(spec.en_body, spec.vi_body, spec.zh_body)
                .to_owned(),
        }
    } else {
        spec.zh_body.to_owned()
    };
    if !body.contains("[[") {
        let see_also = lang.pick(spec.see_also_en, spec.see_also_vi, spec.see_also_zh);
        body = format!("{body}\n\n{see_also}");
    }
    (title, body)
}

/// Returns related/opposed cross-links for one canonical tie kind (`wiki_data.gd`).
pub(super) fn tie_wiki_links(tie_id: &str, lang: Lang) -> Vec<WikiLinkDto> {
    let find_title = |id: &str| -> String {
        WIKI_TIE_SPECS.iter().find(|s| s.id == id).map_or_else(
            || id.to_owned(),
            |s| lang.pick(s.en_title, s.vi_title, s.zh_title).to_owned(),
        )
    };
    let pairs: &[(&str, &str)] = match tie_id {
        "master" => &[("disciple", "related")],
        "disciple" => &[("master", "related")],
        "friend" => &[("ket_nghia", "related"), ("enmity", "opposed")],
        "rival" => &[("friend", "related"), ("enmity", "related")],
        "enmity" => &[("feud", "related"), ("friend", "opposed")],
        "feud" => &[("enmity", "related"), ("friend", "opposed")],
        "dao_lu" => &[("kin", "related"), ("feud", "opposed")],
        "ket_nghia" => &[("friend", "related"), ("feud", "opposed")],
        "debt" => &[("friend", "related"), ("enmity", "opposed")],
        _ => &[],
    };
    pairs
        .iter()
        .map(|(target, kind)| WikiLinkDto {
            key: format!("tie/{target}"),
            title: find_title(target),
            kind: Some((*kind).to_owned()),
        })
        .collect()
}
