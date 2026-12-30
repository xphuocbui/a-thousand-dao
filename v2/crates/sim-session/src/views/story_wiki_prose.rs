//! Full localized EN/VI/ZH-safe factual prose builder for all 151 NPC traits (`traits.json`)
//! plus server-side `sub_category` normalization (`T-086`).

use std::collections::BTreeSet;

use sim_api::view_story::WikiLinkDto;
use sim_data::{DataVal, GameData, TraitDef};
use sim_rules::character::traits::TraitEffects;

use crate::views::Lang;
use crate::views::tooltips::tooltips_traits as tt;

/// All 10 canonical `traits.json` trait categories (`37+14+4+16+12+12+24+14+10+8 = 151` traits).
pub const CANONICAL_TRAIT_CATEGORIES: [&str; 10] = [
    "personality",
    "callings",
    "fate",
    "gained",
    "upbringing",
    "talent",
    "path",
    "lifestyle",
    "health",
    "coping",
];

/// Normalizes a requested `sub_category` filter into its canonical backend slug (`None` for `"all"`/empty).
pub(super) fn normalize_wiki_sub_category(raw: &str) -> Option<String> {
    let clean = raw.trim().to_ascii_lowercase();
    if clean.is_empty() || clean == "all" {
        return None;
    }
    let mapped = match clean.as_str() {
        "calling" => "callings",
        "fates" => "fate",
        "talents" => "talent",
        "paths" => "path",
        "lifestyles" => "lifestyle",
        "upbringings" => "upbringing",
        "herb" => "herbs",
        "material" => "materials",
        "recipe" => "recipes",
        "talisman" => "talismans",
        "treasure" => "treasures",
        "pill" => "pills",
        "artifact" | "artifact_base" | "equipment" => "gear",
        other => other,
    };
    Some(mapped.to_owned())
}

/// Classifies an item entry into its canonical server-side sub-category (`"gear"`, `"pills"`,
/// `"herbs"`, `"materials"`, `"talismans"`, `"recipes"`, `"treasures"`).
pub(super) fn classify_item_sub_category(prefix: &str, id: &str) -> &'static str {
    let leaf = id.trim().to_ascii_lowercase();
    match prefix {
        "herb" => "herbs",
        "recipe" => "recipes",
        "talisman" => "talismans",
        "material" => "materials",
        "treasure" => "treasures",
        "artifact_base" => "gear",
        _ => {
            if leaf.starts_with("pill_") || leaf.ends_with("_dan") || leaf.ends_with("_hoan") {
                "pills"
            } else if leaf.contains("treasure")
                || leaf.contains("di_bao")
                || leaf.contains("co_bao")
                || leaf.starts_with("named_")
            {
                "treasures"
            } else {
                "gear"
            }
        }
    }
}

fn fmt_mult(v: f64) -> String {
    if (v - v.round()).abs() < 0.01 {
        format!("×{:.0}", v.round())
    } else if (v * 10.0 - (v * 10.0).round()).abs() < 0.01 {
        format!("×{v:.1}")
    } else {
        format!("×{v:.2}")
    }
}

fn trait_category_overview(cat: &str, lang: Lang) -> &'static str {
    match (cat, lang) {
        ("personality", Lang::En) => {
            "Core personality trait shaping how a cultivator weighs risks, social ties, and seasonal decisions."
        }
        ("personality", Lang::Vi) => {
            "Đặc tính tính cách cốt lõi định hình cách tu sĩ ứng xử, cân nhắc rủi ro và quyết định mỗi mùa."
        }
        ("personality", Lang::Zh) => {
            "核心性格特质，决定修士面对险境、人情往来与每季抉择时的行事倾向。"
        }
        ("callings", Lang::En) => {
            "Vocational calling guiding a cultivator's long-term focus, career ambitions, and sect duties."
        }
        ("callings", Lang::Vi) => {
            "Thiên chức định hướng con đường dài hạn, chí hướng và vai trò của tu sĩ trong tông môn."
        }
        ("callings", Lang::Zh) => "命格职司特质，引导修士的长期修行重心、宗门志向与历练方向。",
        ("fate", Lang::En) => {
            "Rare innate destiny carrying exceptional spiritual gifts alongside a karmic price in the world."
        }
        ("fate", Lang::Vi) => {
            "Mệnh cách bẩm sinh hiếm gặp mang lại thiên tư xuất chúng đi kèm nhân quả ngoài thế gian."
        }
        ("fate", Lang::Zh) => "罕见先天命格，赐予卓绝灵资的同时亦伴随天道因果与世间试炼。",
        ("gained", Lang::En) => {
            "Acquired trait forged by turning-point trials, oaths, triumphs, or trauma during mortal life."
        }
        ("gained", Lang::Vi) => {
            "Đặc tính hậu thiên hình thành từ biến cố sinh tử, lời thề, chiến công hoặc chấn thương."
        }
        ("gained", Lang::Zh) => "后天特质，在生死磨砺、誓言、功业或创伤等人生转折中凝成。",
        ("upbringing", Lang::En) => {
            "Childhood upbringing that shapes early habits, sect loyalties, and lifelong outlooks."
        }
        ("upbringing", Lang::Vi) => {
            "Xuất thân thuở nhỏ định hình nếp sống ban đầu, lòng trung thành và nhân sinh quan."
        }
        ("upbringing", Lang::Zh) => "幼年出身特质，奠定修士早年习性、宗门归属与行事底色。",
        ("talent", Lang::En) => {
            "Innate three-tier aptitude scaling across minor, notable, and generational peaks."
        }
        ("talent", Lang::Vi) => {
            "Thiên phú bẩm sinh gồm ba bậc tăng tiến từ khá, xuất chúng đến hiếm có khó tìm."
        }
        ("talent", Lang::Zh) => "先天三阶天赋，按初显、卓绝、绝世三等逐级放大资质差距。",
        ("path", Lang::En) => {
            "Cultivation path mark earned through deep commitment to a martial, mystic, or craft discipline."
        }
        ("path", Lang::Vi) => {
            "Dấu ấn đạo lộ hình thành khi chuyên sâu một nhánh kiếm đạo, pháp thuật hoặc bách nghệ."
        }
        ("path", Lang::Zh) => "道途印记，因长年深耕特定斗法、秘术或百艺法门而凝炼成形。",
        ("lifestyle", Lang::En) => {
            "Personal habit or daily regimen that subtly steadies the mind or shifts cultivation efficiency."
        }
        ("lifestyle", Lang::Vi) => {
            "Tập quán sinh hoạt thường nhật giúp dưỡng tâm, giao hảo hoặc ảnh hưởng nhịp tu luyện."
        }
        ("lifestyle", Lang::Zh) => "日常习性与修身嗜好，潜移默化地影响心境稳固与修行效率。",
        ("health", Lang::En) => {
            "Physical or meridian condition affecting vitality, longevity, and recovery across seasons."
        }
        ("health", Lang::Vi) => {
            "Thể trạng kinh mạch và nhục thân ảnh hưởng trực tiếp tới khí huyết, thọ nguyên và hồi phục."
        }
        ("health", Lang::Zh) => "体况与经脉状态，直接影响气血上限、寿元与伤势恢复。",
        ("coping", Lang::En) => {
            "Emotional coping pattern adopted under grief, setback, or encroaching heart demons."
        }
        ("coping", Lang::Vi) => {
            "Chấp niệm ứng phó khi đối mặt mất mát, thất bại hoặc áp lực tâm ma."
        }
        ("coping", Lang::Zh) => "心绪应对模式，在丧亲、挫败或心魔侵扰时左右修行节奏。",
        (_, Lang::Vi) => "Đặc tính định hình năng lực và tính khí của tu sĩ.",
        (_, Lang::Zh) => "影响修士资质与行事风格的特质。",
        (_, Lang::En) => "Cultivator trait shaping capabilities and demeanor.",
    }
}

fn localize_trigger(raw: &str, lang: Lang) -> &'static str {
    match (raw.trim(), lang) {
        ("bereaved", Lang::Vi) => "Mất người thân hoặc đạo lữ",
        ("bereaved", Lang::Zh) => "痛失亲友或道侣",
        ("bereaved", Lang::En) => "Loss of kin or a close bond",
        ("betrayed", Lang::Vi) => "Bị đồng đạo hoặc thân tín phản bội",
        ("betrayed", Lang::Zh) => "遭同道或挚友背叛",
        ("betrayed", Lang::En) => "Betrayal by an ally or confidant",
        ("bounty_posted", Lang::Vi) => "Bị treo thưởng truy nã",
        ("bounty_posted", Lang::Zh) => "身负悬赏通缉",
        ("bounty_posted", Lang::En) => "Bounty posted on their head",
        ("courtship", Lang::Vi) => "Nên duyên cùng đạo lữ",
        ("courtship", Lang::Zh) => "结缘求偶",
        ("courtship", Lang::En) => "Courtship or bonded affection",
        ("defeated_by_lesser", Lang::Vi) => "Bại trận trước kẻ cảnh giới thấp hơn",
        ("defeated_by_lesser", Lang::Zh) => "败于境界更低者之手",
        ("defeated_by_lesser", Lang::En) => "Defeated by a lower-realm opponent",
        ("demonic_exposure", Lang::Vi) => "Nhiễm ma khí hoặc cấm thuật",
        ("demonic_exposure", Lang::Zh) => "接触魔气或禁术",
        ("demonic_exposure", Lang::En) => "Exposure to demonic Qi or forbidden arts",
        ("epiphany", Lang::Vi) => "Đốn ngộ đại đạo",
        ("epiphany", Lang::Zh) => "顿悟大道",
        ("epiphany", Lang::En) => "Sudden Dao epiphany",
        ("heart_oath", Lang::Vi) => "Lập tâm thệ khắc cốt",
        ("heart_oath", Lang::Zh) => "立下道心重誓",
        ("heart_oath", Lang::En) => "Swearing a binding heart oath",
        ("near_death", Lang::Vi) => "Thoát chết trong gang tấc",
        ("near_death", Lang::Zh) => "九死一生幸存",
        ("near_death", Lang::En) => "Surviving a brush with death",
        ("public_feat", Lang::Vi) => "Lập kỳ công vang danh thiên hạ",
        ("public_feat", Lang::Zh) => "扬名天下的壮举",
        ("public_feat", Lang::En) => "Renowned public feat",
        ("public_shame", Lang::Vi) => "Chịu nhục trước chúng tu sĩ",
        ("public_shame", Lang::Zh) => "当众蒙羞",
        ("public_shame", Lang::En) => "Public humiliation",
        ("rout", Lang::Vi) => "Thất bại thảm hại trên chiến trường",
        ("rout", Lang::Zh) => "战阵溃败",
        ("rout", Lang::En) => "Suffering a crushing rout",
        ("saved_by_target", Lang::Vi) => "Được người khác cứu mạng",
        ("saved_by_target", Lang::Zh) => "蒙人救命之恩",
        ("saved_by_target", Lang::En) => "Saved from death by another cultivator",
        ("sworn_oath", Lang::Vi) => "Kết nghĩa hoặc tuyên thệ",
        ("sworn_oath", Lang::Zh) => "结义立誓",
        ("sworn_oath", Lang::En) => "Swearing a solemn oath",
        ("war_victory", Lang::Vi) => "Đại thắng trong tông môn đại chiến",
        ("war_victory", Lang::Zh) => "宗门大战凯旋",
        ("war_victory", Lang::En) => "Victory in sect warfare",
        ("wronged_by_target", Lang::Vi) => "Chịu oan ức hoặc tổn hại nặng",
        ("wronged_by_target", Lang::Zh) => "蒙受深冤重创",
        ("wronged_by_target", Lang::En) => "Grievously wronged by another",
        (_, Lang::Vi) => "Biến cố cuộc đời",
        (_, Lang::Zh) => "人生际遇",
        (_, Lang::En) => "Life event",
    }
}

fn localize_world_price(trait_id: &str, raw: &str, lang: Lang) -> String {
    match (trait_id, lang) {
        ("pure_hearted", Lang::Vi) => "Nguy cơ bị lừa gạt ×1.5".to_owned(),
        ("pure_hearted", Lang::Zh) => "遭欺诈算计概率 ×1.5".to_owned(),
        ("spirit_eyed", Lang::Vi) => "Nguy cơ bị săn đoạt thần hồn ×1.5".to_owned(),
        ("spirit_eyed", Lang::Zh) => "遭噬魂猎杀概率 ×1.5".to_owned(),
        (_, Lang::En) => raw.to_owned(),
        (_, Lang::Vi) => "Gánh thêm nhân quả ngoài thế gian".to_owned(),
        (_, Lang::Zh) => "伴随额外天道因果代价".to_owned(),
    }
}

fn localize_behavior_tag(tag: &str, lang: Lang) -> &'static str {
    match (tag, lang) {
        ("aggressive", Lang::Vi) => "Hiếu chiến",
        ("aggressive", Lang::Zh) => "好斗",
        ("aggressive", Lang::En) => "Aggressive",
        ("ambitious", Lang::Vi) => "Tham vọng",
        ("ambitious", Lang::Zh) => "野心",
        ("ambitious", Lang::En) => "Ambitious",
        ("bold", Lang::Vi) => "Táo bạo",
        ("bold", Lang::Zh) => "果敢",
        ("bold", Lang::En) => "Bold",
        ("cautious", Lang::Vi) => "Thận trọng",
        ("cautious", Lang::Zh) => "谨慎",
        ("cautious", Lang::En) => "Cautious",
        ("deceitful", Lang::Vi) => "Giảo hoạt",
        ("deceitful", Lang::Zh) => "狡诈",
        ("deceitful", Lang::En) => "Deceitful",
        ("devout", Lang::Vi) => "Thành kính",
        ("devout", Lang::Zh) => "虔诚",
        ("devout", Lang::En) => "Devout",
        ("diligent", Lang::Vi) => "Cần mẫn",
        ("diligent", Lang::Zh) => "勤勉",
        ("diligent", Lang::En) => "Diligent",
        ("disloyal", Lang::Vi) => "Bất trung",
        ("disloyal", Lang::Zh) => "离心",
        ("disloyal", Lang::En) => "Disloyal",
        ("forgiving", Lang::Vi) => "Khoan dung",
        ("forgiving", Lang::Zh) => "宽容",
        ("forgiving", Lang::En) => "Forgiving",
        ("generous", Lang::Vi) => "Hào phóng",
        ("generous", Lang::Zh) => "慷慨",
        ("generous", Lang::En) => "Generous",
        ("greedy", Lang::Vi) => "Tham lam",
        ("greedy", Lang::Zh) => "贪婪",
        ("greedy", Lang::En) => "Greedy",
        ("honest", Lang::Vi) => "Chính trực",
        ("honest", Lang::Zh) => "诚实",
        ("honest", Lang::En) => "Honest",
        ("humble", Lang::Vi) => "Khiêm tốn",
        ("humble", Lang::Zh) => "谦逊",
        ("humble", Lang::En) => "Humble",
        ("indulgent", Lang::Vi) => "Buông thả",
        ("indulgent", Lang::Zh) => "纵情",
        ("indulgent", Lang::En) => "Indulgent",
        ("loyal", Lang::Vi) => "Trung nghĩa",
        ("loyal", Lang::Zh) => "忠诚",
        ("loyal", Lang::En) => "Loyal",
        ("merciful", Lang::Vi) => "Nhân từ",
        ("merciful", Lang::Zh) => "仁慈",
        ("merciful", Lang::En) => "Merciful",
        ("pragmatic", Lang::Vi) => "Thực dụng",
        ("pragmatic", Lang::Zh) => "务实",
        ("pragmatic", Lang::En) => "Pragmatic",
        ("social", Lang::Vi) => "Quảng giao",
        ("social", Lang::Zh) => "善交",
        ("social", Lang::En) => "Social",
        ("solitary", Lang::Vi) => "Cô độc",
        ("solitary", Lang::Zh) => "孤僻",
        ("solitary", Lang::En) => "Solitary",
        ("vengeful", Lang::Vi) => "Thù dai",
        ("vengeful", Lang::Zh) => "记仇",
        ("vengeful", Lang::En) => "Vengeful",
        (_, Lang::Vi) => "Tâm tính",
        (_, Lang::Zh) => "心性",
        (_, Lang::En) => "Disposition",
    }
}

/// Builds full localized prose, fact rows, Vietnamese subtitle, and SSOT opposed links for
/// one NPC trait (`T-086`, covering all 151 `traits.json` entries across EN/VI/ZH).
pub(super) fn build_trait_wiki_parts(
    tr: &TraitDef,
    lang: Lang,
    gd: &GameData,
    effects: &TraitEffects,
) -> (String, String, Option<String>, Vec<WikiLinkDto>) {
    let title = tt::trait_display_name(tr, lang, gd);
    let cat_label = tt::localize_trait_category(&tr.category, lang);
    let mut lines: Vec<String> = Vec::new();

    let authored = tt::localized_trait_desc(tr, &title, lang, gd)
        .filter(|s| !(s.ends_with("trait).") || s.ends_with("特质）。") || s.ends_with("特质。")));
    let overview = trait_category_overview(&tr.category, lang);
    match authored {
        Some(desc) if lang == Lang::Zh => lines.push(format!("{desc}{overview}")),
        Some(desc) => lines.push(format!("{desc} {overview}")),
        None => lines.push(overview.to_owned()),
    }

    lines.push(format!(
        "{}: {cat_label}",
        lang.pick("Category", "Nhóm", "分类")
    ));

    let boons = tt::format_modifier_entries(&tr.boon, lang, gd);
    if !boons.is_empty() {
        lines.push(format!(
            "{}: {}",
            lang.pick("Boon", "Lợi thế", "增益"),
            boons.join(" · ")
        ));
    }
    let costs = tt::format_modifier_entries(&tr.cost, lang, gd);
    if !costs.is_empty() {
        lines.push(format!(
            "{}: {}",
            lang.pick("Cost", "Hạn chế", "代价"),
            costs.join(" · ")
        ));
    }
    let rows = tt::format_modifier_entries(&tr.rows, lang, gd);
    if !rows.is_empty() {
        lines.push(format!(
            "{}: {}",
            lang.pick("Modifiers", "Điều chỉnh", "修正"),
            rows.join(" · ")
        ));
    }
    let regard = tt::format_regard_lines(tr, lang);
    if !regard.is_empty() {
        lines.push(format!(
            "{}: {}",
            lang.pick("Attitude", "Thiện cảm", "好感"),
            regard.join(" · ")
        ));
    }
    for tier_line in tt::format_talent_tiers(tr, lang, gd) {
        lines.push(tier_line);
    }

    if let Some(trig) = tr
        .fields
        .get("trigger")
        .and_then(DataVal::as_str)
        .filter(|s| !s.trim().is_empty())
    {
        lines.push(format!(
            "{}: {}",
            lang.pick("Trigger", "Kích hoạt", "触发条件"),
            localize_trigger(trig, lang)
        ));
    }
    if let Some(wp) = tr
        .fields
        .get("world_price")
        .and_then(DataVal::as_str)
        .filter(|s| !s.trim().is_empty())
    {
        lines.push(format!(
            "{}: {}",
            lang.pick("World Cost", "Nhân quả hại", "天道代价"),
            localize_world_price(&tr.id, wp, lang)
        ));
    }
    if let Some(DataVal::Map(tag_map)) = tr.fields.get("tags") {
        let mut tag_parts: Vec<String> = Vec::new();
        for (tk, tv) in tag_map.iter() {
            if let Some(w) = tv
                .as_f64()
                .filter(|f| f.is_finite() && (*f - 1.0).abs() > 1e-6)
            {
                tag_parts.push(format!(
                    "{} {}",
                    localize_behavior_tag(tk, lang),
                    fmt_mult(w)
                ));
            }
        }
        if !tag_parts.is_empty() {
            lines.push(format!(
                "{}: {}",
                lang.pick("Tendencies", "Khuynh hướng", "行事倾向"),
                tag_parts.join(", ")
            ));
        }
    }

    let mut opp_set = BTreeSet::new();
    for (a, b) in &effects.opposed_pairs {
        if a == &tr.id && b != &tr.id {
            opp_set.insert(b.clone());
        } else if b == &tr.id && a != &tr.id {
            opp_set.insert(a.clone());
        }
    }
    let links: Vec<WikiLinkDto> = opp_set
        .into_iter()
        .map(|oid| {
            let ot = gd
                .traits
                .get_by_key(&oid)
                .map_or_else(|| oid.clone(), |d| tt::trait_display_name(d, lang, gd));
            WikiLinkDto {
                key: format!("trait/{oid}"),
                title: ot,
                kind: Some("opposed".to_owned()),
            }
        })
        .collect();
    if !links.is_empty() {
        let opp_refs: Vec<String> = links
            .iter()
            .map(|l| format!("[[{}|{}]]", l.key, l.title))
            .collect();
        lines.push(format!(
            "{}: {}",
            lang.pick("Opposed", "Đối lập", "对立特质"),
            opp_refs.join(", ")
        ));
    }

    let name_vi = (!tr.name_vi.trim().is_empty()).then(|| tr.name_vi.clone());
    (title, lines.join("\n"), name_vi, links)
}
