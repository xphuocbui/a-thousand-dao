//! Static trilingual (`vi` / `en` / `zh_CN`) prose table for the 5 quest `"event"` stage
//! choice archetypes (`RC-W2D-02`, `F-06`), split out of `stage_event_archetypes.rs` to keep
//! every production file strictly `<= 780` LOC.

pub(super) const SAFE_FALLBACK_VI: &str = "Ngươi xử lý ổn thỏa và tiếp tục ủy thác.";
pub(super) const SAFE_FALLBACK_EN: &str =
    "You handle the matter steadily and advance the commission.";
pub(super) const SAFE_FALLBACK_ZH: &str = "你稳妥处置此事，顺利推进委托。";

#[derive(Clone, Copy)]
pub(super) struct TriText {
    pub(super) vi: &'static str,
    pub(super) en: &'static str,
    pub(super) zh: &'static str,
}

impl TriText {
    pub(super) const fn pick(self, locale: &str) -> &'static str {
        if is_vi_locale_const(locale) {
            self.vi
        } else if is_zh_locale_const(locale) {
            self.zh
        } else {
            self.en
        }
    }
}

const fn is_vi_locale_const(locale: &str) -> bool {
    let b = locale.as_bytes();
    if b.len() < 2 {
        return false;
    }
    let v = b[0] == b'v' || b[0] == b'V';
    let i = b[1] == b'i' || b[1] == b'I';
    v && i && (b.len() == 2 || b[2] == b'-' || b[2] == b'_')
}

const fn is_zh_locale_const(locale: &str) -> bool {
    let b = locale.as_bytes();
    if b.len() < 2 {
        return false;
    }
    let z = b[0] == b'z' || b[0] == b'Z';
    let h = b[1] == b'h' || b[1] == b'H';
    z && h && (b.len() == 2 || b[2] == b'-' || b[2] == b'_')
}

#[derive(Clone, Copy)]
pub(super) struct ArchetypeChoiceText {
    pub(super) label: TriText,
    pub(super) succ: TriText,
    pub(super) fail: TriText,
    pub(super) succ_empty: TriText,
}

const EMPTY_TRI: TriText = TriText {
    vi: "",
    en: "",
    zh: "",
};

const SKILL_CHECK_TEXTS: [ArchetypeChoiceText; 3] = [
    ArchetypeChoiceText {
        label: TriText {
            vi: "Vận linh khí tinh tế hoàn thiện thành quả (Ngộ tính)",
            en: "Channel Qi with precision to refine the result (Comprehension)",
            zh: "精细运转灵气以臻完善（悟性）",
        },
        succ: TriText {
            vi: "Linh khí lưu chuyển tự nhiên không chút vướng mắc, giúp ngươi thêm phần lĩnh ngộ khi hoàn thành công việc.",
            en: "Your spiritual flow aligns effortlessly, deepening your insight as the task succeeds.",
            zh: "灵气运转圆融无碍，任务告成之际，你亦有所领悟。",
        },
        fail: TriText {
            vi: "Mạch khí chệch nhịp ở nút cuối; ngươi vẫn hoàn tất bước này nhưng kinh mạch có chút căng tức.",
            en: "The Qi current wavers at the final knot; you finish the step with strained meridians.",
            zh: "灵气在收尾处微有紊乱，虽勉强完成，经脉却略受震荡。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Vững giữ đạo tâm vượt qua áp lực (Đạo tâm)",
            en: "Steady your Dao Heart and push through the strain (Dao Heart)",
            zh: "稳守道心强行顶住压力（道心）",
        },
        succ: TriText {
            vi: "Đạo tâm kiên định giúp ngươi vượt qua gọn ghẽ, tâm cảnh càng thêm sáng tỏ.",
            en: "Unshaken resolve carries you through cleanly, leaving your mind clearer than before.",
            zh: "道心如磐助你安然渡过，心境反倒愈发澄明。",
        },
        fail: TriText {
            vi: "Cưỡng ép tiến lên khiến khí huyết chấn động nhẹ, song mục tiêu vẫn giữ vững.",
            en: "Pressing forward brute-force bruises your vital energy, though the objective holds.",
            zh: "强行硬撑令气血微损，好在委托目标并未失守。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Làm đúng quy trình để hoàn tất an toàn",
            en: "Follow standard procedure and complete the step safely",
            zh: "按部就班稳妥完成此步",
        },
        succ: EMPTY_TRI,
        fail: EMPTY_TRI,
        succ_empty: EMPTY_TRI,
    },
];

const BARGAIN_TEXTS: [ArchetypeChoiceText; 3] = [
    ArchetypeChoiceText {
        label: TriText {
            vi: "Thương lượng điều khoản có lợi hơn (Mị lực)",
            en: "Negotiate sharper terms and claim a fair margin (Charisma)",
            zh: "据理斡旋争取更优条件（魅力）",
        },
        succ: TriText {
            vi: "Lời lẽ chừng mực khiến đối phương nể trọng và trích thêm một phần linh thạch thù lao.",
            en: "Your measured words win respect and an extra purse of spirit stones.",
            zh: "你言辞得体折服对方，额外赢得一笔灵石酬劳。",
        },
        fail: TriText {
            vi: "Đối phương tỏ ý khó chịu vì cuộc mặc cả, rồi miễn cưỡng ký theo điều khoản cũ.",
            en: "The counterparty bristles at your haggling before grudgingly signing the standard terms.",
            zh: "对方对你的讨价还价颇有微词，最终只勉强按旧例落笔。",
        },
        succ_empty: TriText {
            vi: "Lời lẽ chừng mực khiến đối phương nể trọng và đồng ý điều khoản có lợi, dù quỹ chung lúc này không còn linh thạch để thưởng thêm.",
            en: "Your measured words win respect and favorable terms, though the local coffers hold no extra spirit stones to spare.",
            zh: "你言辞得体赢得对方敬重与有利条件，只是本地公库眼下已无余石可赏。",
        },
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Rà soát từng điều khoản và đối chiếu ấn ký (Ngộ tính)",
            en: "Audit every clause and weight seal by seal (Comprehension)",
            zh: "逐条核验契约与印鉴（悟性）",
        },
        succ: TriText {
            vi: "Phát hiện chỗ chênh lệch ẩn khuất giúp ngươi ghi điểm thầm lặng và thêm tinh mắt.",
            en: "Catching a hidden discrepancy earns quiet approval and sharpens your eye.",
            zh: "查出暗藏疏漏为你赢得暗中赞许，眼力亦更进一步。",
        },
        fail: TriText {
            vi: "Không có sai sót nào lọt qua, nhưng việc kiểm tra kéo dài khiến mọi người dần mất kiên nhẫn.",
            en: "Nothing escapes scrutiny, though the prolonged check tests everyone's patience.",
            zh: "虽未漏过丝毫纰漏，冗长的核对却让众人渐生不耐。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Tôn trọng thỏa thuận hiện có không tranh cãi",
            en: "Honor the agreed terms without dispute",
            zh: "依约履责不生争执",
        },
        succ: EMPTY_TRI,
        fail: EMPTY_TRI,
        succ_empty: EMPTY_TRI,
    },
];

const AMBUSH_TEXTS: [ArchetypeChoiceText; 3] = [
    ArchetypeChoiceText {
        label: TriText {
            vi: "Ra tay trước phá vỡ thế phục kích (Giao chiến)",
            en: "Seize the initiative and break the threat head-on (Combat)",
            zh: "抢占先机正面击破伏击（交战）",
        },
        succ: TriText {
            vi: "Ngươi áp đảo thế địch dứt khoát và thu gọn chiến lợi phẩm tại hiện trường.",
            en: "You overwhelm the opposition decisively and secure the field spoils.",
            zh: "你果断压制伏敌，顺利收拢战利灵石。",
        },
        fail: TriText {
            vi: "Cuộc chạm trán diễn ra ác liệt; ngươi phá vòng vây tiến tiếp dù dính thương nhẹ.",
            en: "The clash turns fierce; you force an opening and press on despite minor wounds.",
            zh: "交锋颇为凶险，你强行杀出缺口继续前行，身上略带轻伤。",
        },
        succ_empty: TriText {
            vi: "Ngươi áp đảo thế địch dứt khoát và phá tan vòng vây, dù hiện trường chẳng sót lại linh thạch nào.",
            en: "You overwhelm the opposition decisively and scatter the ambush, though no spare spirit stones remain on the field.",
            zh: "你果断压制伏敌击溃埋伏，只是现场并未留下额外灵石。",
        },
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Quét thần thức phá bẫy và vòng qua vòng vây (Thần hồn)",
            en: "Sweep with Spirit Sense to disarm traps and outflank (Spirit Sense)",
            zh: "以神识探查拆阵绕行（神魂）",
        },
        succ: TriText {
            vi: "Nhận ra sát khí ẩn giấu từ sớm giúp ngươi hóa giải hiểm nguy mà không đổ máu.",
            en: "Reading the ambush aura early lets you neutralize the danger without bloodshed.",
            zh: "提前识破隐匿杀机，你不费一兵一卒便化解危局。",
        },
        fail: TriText {
            vi: "Một cấm chế ẩn sượt qua hộ thể trước khi ngươi lách khỏi khu vực nguy hiểm.",
            en: "A concealed ward clips your guard before you slip past the hazard.",
            zh: "一道暗藏禁制擦伤护体灵光，所幸你仍顺利脱身。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Giữ thế phòng thủ chặt chẽ để vượt qua biến cố",
            en: "Hold a disciplined guard and see the encounter through",
            zh: "谨守防势安稳度过此劫",
        },
        succ: EMPTY_TRI,
        fail: EMPTY_TRI,
        succ_empty: EMPTY_TRI,
    },
];

const INVESTIGATE_TEXTS: [ArchetypeChoiceText; 3] = [
    ArchetypeChoiceText {
        label: TriText {
            vi: "Lần theo dấu linh khí tàn dư và ấn tích ẩn (Thần hồn)",
            en: "Trace residual Qi trails and concealed marks (Spirit Sense)",
            zh: "循残留灵气与隐秘印迹追查（神魂）",
        },
        succ: TriText {
            vi: "Thần thức nhạy bén bắt được manh mối người khác bỏ sót, làm sáng tỏ toàn cục.",
            en: "Your spirit sense catches a faint clue others missed, clarifying the full picture.",
            zh: "敏锐神识捕捉到旁人忽略的微末线索，令真相豁然明朗。",
        },
        fail: TriText {
            vi: "Linh khí tản mất trước khi truy tới nguồn, chỉ còn lại dấu vết bề mặt.",
            en: "The aura disperses before you pin down its origin, leaving only the surface trail.",
            zh: "残息尚未溯源便已消散，只余明面上的痕迹。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Đối chiếu sổ sách và lời khai nhân chứng có hệ thống (Ngộ tính)",
            en: "Cross-check ledgers and witness accounts systematically (Comprehension)",
            zh: "系统比对账册与人证供词（悟性）",
        },
        succ: TriText {
            vi: "Suy luận rành mạch giúp ngươi được chấp sự ghi công và khép gọn mọi nghi điểm.",
            en: "Your clean deduction wins credit from the stewards and resolves every loose end.",
            zh: "条理分明的推演赢得执事嘉许，所有疑点迎刃而解。",
        },
        fail: TriText {
            vi: "Nhiều lời kể mâu thuẫn nhau buộc ngươi phải lập bản tường trình thận trọng.",
            en: "Several accounts contradict one another, forcing you to file a cautious summary.",
            zh: "多方说法彼此龃龉，你只得审慎汇总上呈。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Ghi nhận sự việc đã xác thực rồi tiếp tục ủy thác",
            en: "Record the confirmed facts and proceed with the commission",
            zh: "记录已查实情形并继续委托",
        },
        succ: EMPTY_TRI,
        fail: EMPTY_TRI,
        succ_empty: EMPTY_TRI,
    },
];

const ALLY_AID_TEXTS: [ArchetypeChoiceText; 3] = [
    ArchetypeChoiceText {
        label: TriText {
            vi: "Phối hợp chặt chẽ và hết lòng tương trợ (Mị lực)",
            en: "Coordinate closely and lend your full backing (Charisma)",
            zh: "紧密配合倾力相助（魅力）",
        },
        succ: TriText {
            vi: "Phong thái điềm tĩnh và sự hỗ trợ kịp thời mang lại thiện cảm bền lâu cùng công trạng.",
            en: "Your poise and timely support earn lasting goodwill and credit for the commission.",
            zh: "你从容得体、援手及时，赢得长久好感与委托功劳。",
        },
        fail: TriText {
            vi: "Thành ý của ngươi vẫn được ghi nhận, dù cuộc gặp diễn ra ngắn gọn theo lễ nghi.",
            en: "Your gesture is appreciated, even if the ceremony remains brief and formal.",
            zh: "你的善意仍获领受，只是会面终究止于礼节性的简短寒暄。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Giữ vững đạo nghĩa và cam kết trọn vẹn (Đạo tâm)",
            en: "Stand firm on principle and pledge your word (Dao Heart)",
            zh: "秉持正道郑重立诺（道心）",
        },
        succ: TriText {
            vi: "Lời nói chân thành kiên định tạo tiếng vang sâu sắc, củng cố niềm tin lẫn đạo tâm.",
            en: "Speaking with quiet conviction resonates deeply, strengthening both trust and resolve.",
            zh: "沉稳笃定的言语深得人心，既增信赖亦固道心。",
        },
        fail: TriText {
            vi: "Sự thẳng thắn khiến bầu không khí thoáng chùng xuống, song ủy thác vẫn tiếp diễn.",
            en: "Your bluntness draws a moment of silence, yet the commission moves forward.",
            zh: "直言不讳令气氛微凝片刻，不过委托仍照常推进。",
        },
        succ_empty: EMPTY_TRI,
    },
    ArchetypeChoiceText {
        label: TriText {
            vi: "Trình báo gọn gàng và hoàn tất bổn phận",
            en: "Deliver your report cleanly and fulfill the duty",
            zh: "简明回报并履行职责",
        },
        succ: EMPTY_TRI,
        fail: EMPTY_TRI,
        succ_empty: EMPTY_TRI,
    },
];

pub(super) fn archetype_table(archetype: &str) -> Option<&'static [ArchetypeChoiceText; 3]> {
    match archetype {
        "qev_arch_skill_check" => Some(&SKILL_CHECK_TEXTS),
        "qev_arch_bargain" => Some(&BARGAIN_TEXTS),
        "qev_arch_ambush" => Some(&AMBUSH_TEXTS),
        "qev_arch_investigate" => Some(&INVESTIGATE_TEXTS),
        "qev_arch_ally_aid" => Some(&ALLY_AID_TEXTS),
        _ => None,
    }
}
