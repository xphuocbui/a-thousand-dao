//! Human-readable name resolution and raw-token scrubbing for God Mode acks, divine chronicle
//! entries, and World Pulse headlines (`T-077`).
//!
//! Ensures zero raw entity IDs (`p12`, `s3`, `l4`, `i9`) or snake_case divine op/seed/cycle/tie
//! slugs leak into player-facing acks, ripples, or World Pulse text while leaving `[[id|Label]]`
//! rich markup intact.

use sim_core::{ItemId, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::SimHost;
use crate::views::{Lang, display_person_name, realm_display_name};

/// Humanizes a snake_case or kebab-case identifier into Title Case words.
#[must_use]
pub(crate) fn humanize_slug(raw: &str) -> String {
    raw.trim()
        .split(['_', '-'])
        .filter(|w| !w.is_empty())
        .map(|w| {
            let mut ch = w.chars();
            match ch.next() {
                Some(c) => format!("{}{}", c.to_uppercase(), ch.as_str()),
                None => String::new(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Resolves a cultivator's display name (never raw `p*`).
#[must_use]
pub(crate) fn person_label(db: &WorldDb, pid: PersonId) -> String {
    db.people
        .get(pid)
        .map(display_person_name)
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "a cultivator".to_owned())
}

/// Resolves a sect's display name (never raw `s*`).
#[must_use]
pub(crate) fn sect_label(db: &WorldDb, sid: SectId) -> String {
    db.sects
        .get(sid)
        .map(|s| s.name.trim())
        .filter(|s| !s.is_empty())
        .map_or_else(|| "a sect".to_owned(), str::to_owned)
}

/// Resolves a place's display name (never raw `l*`).
#[must_use]
pub(crate) fn place_label(db: &WorldDb, lid: PlaceId) -> String {
    db.places
        .get(lid)
        .map(|p| p.name.trim())
        .filter(|s| !s.is_empty())
        .map_or_else(|| "a location".to_owned(), str::to_owned)
}

/// Resolves an item's display name (never raw `i*`).
#[must_use]
pub(crate) fn item_label(db: &WorldDb, gd: Option<&GameData>, iid: ItemId) -> String {
    if let Some(it) = db.items.get(iid) {
        if let Some(nm) = it.name.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
            return nm.to_owned();
        }
        if let Some(tpl) = it.template_id.as_deref().filter(|s| !s.is_empty()) {
            return template_item_label(gd, tpl);
        }
    }
    "an artifact".to_owned()
}

fn lookup_template_item_label(data: &GameData, key: &str) -> Option<String> {
    if let Some(n) = data.named_items.get_by_key(key)
        && !n.name.trim().is_empty()
    {
        return Some(n.name.clone());
    }
    if let Some(d) = data.combat_items.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.items_recipes.recipes.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.items_herbs.herbs.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.items_materials.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.items_treasures.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.crafting_talismans.talismans.get_by_key(key) {
        let nm = if d.name.trim().is_empty() {
            d.name_en.trim()
        } else {
            d.name.trim()
        };
        if !nm.is_empty() {
            return Some(nm.to_owned());
        }
    }
    if let Some(d) = data.crafting_diagrams.diagrams.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    if let Some(d) = data.items_cong_phap.templates.get_by_key(key)
        && !d.name.trim().is_empty()
    {
        return Some(d.name.clone());
    }
    None
}

/// Resolves an item template's display name from `GameData`.
#[must_use]
pub(crate) fn template_item_label(gd: Option<&GameData>, template: &str) -> String {
    let key = template.trim();
    if let Some(data) = gd
        && let Some(lbl) = lookup_template_item_label(data, key)
    {
        return lbl;
    }
    humanize_slug(key)
}

/// Resolves a công pháp technique display name.
#[must_use]
pub(crate) fn technique_label(gd: Option<&GameData>, tech_id: &str) -> String {
    let key = tech_id.trim();
    if let Some(d) = gd.and_then(|data| data.items_cong_phap.templates.get_by_key(key))
        && !d.name.trim().is_empty()
    {
        return d.name.clone();
    }
    humanize_slug(key)
}

/// Resolves an NPC trait display name for `lang`.
#[must_use]
pub(crate) fn trait_label(gd: Option<&GameData>, trait_id: &str, lang: Lang) -> String {
    let key = trait_id.trim();
    if let Some(td) = gd.and_then(|data| {
        data.traits.get_by_key(key).or_else(|| {
            data.traits
                .iter()
                .find(|(_, _, t)| t.id == key)
                .map(|(_, _, t)| t)
        })
    }) {
        let pick = match lang {
            Lang::Vi if !td.name_vi.trim().is_empty() => td.name_vi.trim(),
            _ if !td.name.trim().is_empty() => td.name.trim(),
            _ => "",
        };
        if !pick.is_empty() {
            return pick.to_owned();
        }
    }
    humanize_slug(key)
}

/// Resolves an event template's display title.
#[must_use]
pub(crate) fn event_title(host: &SimHost, event_id: &str) -> String {
    let key = event_id.trim();
    if let Some(eng) = host.ticker_rt.event_engine.as_ref()
        && let Some(tpl) = eng.templates.get_event(key)
        && !tpl.title.trim().is_empty()
    {
        return tpl.title.trim().to_owned();
    }
    if let Some(gd) = host.game_data.as_deref()
        && let Some(ev) = gd.events_templates.templates.get_by_key(key)
        && !ev.title.trim().is_empty()
    {
        return ev.title.trim().to_owned();
    }
    humanize_slug(key)
}

/// Resolves a cultivation realm display name.
#[must_use]
pub(crate) fn realm_label(gd: Option<&GameData>, realm_index: i64) -> String {
    realm_display_name(gd, realm_index)
}

/// Localized display label for an emergent drama arc family.
#[must_use]
pub(crate) fn arc_family_label(family: &str, lang: Lang) -> String {
    let opt = match family.trim() {
        "blood_vendetta" => Some(lang.pick("Blood Vendetta", "Huyết Thù", "血仇")),
        "forbidden_bond" => Some(lang.pick("Forbidden Bond", "Nghịch Duyên", "禁忌之缘")),
        "relic_scramble" => Some(lang.pick("Relic Scramble", "Tranh Đoạt Dị Bảo", "异宝争夺")),
        "mentor_betrayal" => Some(lang.pick("Mentor Betrayal", "Sư Đồ Phản Bội", "师徒反目")),
        "prodigy_rivalry" => {
            Some(lang.pick("Prodigy Rivalry", "Thiên Kiêu Tranh Phong", "天骄争锋"))
        }
        "sect_schism" => Some(lang.pick("Sect Schism", "Tông Môn Phân Liệt", "宗门分裂")),
        "fallen_sect_revival" => {
            Some(lang.pick("Fallen Sect Revival", "Phục Hưng Cố Tông", "旧宗复兴"))
        }
        "hermit_inheritance" => {
            Some(lang.pick("Hermit Inheritance", "Ẩn Sĩ Truyền Thừa", "隐士传承"))
        }
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(family), str::to_owned)
}

/// Localized display label for a relationship tie kind.
#[must_use]
pub(crate) fn tie_kind_label(kind: &str, lang: Lang) -> String {
    let opt = match kind.trim() {
        "dao_lu" => Some(lang.pick("Dao Companion", "Đạo Lữ", "道侣")),
        "ket_nghia" => Some(lang.pick("Sworn Kin", "Kết Nghĩa", "结义")),
        "su_do" => Some(lang.pick("Master & Disciple", "Sư Đồ", "师徒")),
        "feud" => Some(lang.pick("Blood Feud", "Huyết Thù", "血仇")),
        "enmity" => Some(lang.pick("Enmity", "Cừu Hận", "仇怨")),
        "rival" => Some(lang.pick("Rivalry", "Đối Thủ", "宿敌")),
        "friend" => Some(lang.pick("Friendship", "Bằng Hữu", "好友")),
        "clear" => Some(lang.pick("Severed Bond", "Xóa Quan Hệ", "断绝关系")),
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(kind), str::to_owned)
}

/// Localized display label for a world cycle ID.
#[must_use]
pub(crate) fn cycle_label(cycle_id: &str, lang: Lang) -> String {
    let opt = match cycle_id.trim() {
        "secret_realm" => Some(lang.pick("Secret Realm", "Bí Cảnh", "秘境")),
        "beast_tide" => Some(lang.pick("Beast Tide", "Thú Triều", "兽潮")),
        "demonic_incursion" => Some(lang.pick("Demonic Incursion", "Ma Kiếp", "魔劫")),
        "grand_gathering" => Some(lang.pick("Grand Gathering", "Đại Hội", "群仙大会")),
        "grand_auction" => Some(lang.pick("Grand Auction", "Đại Đấu Giá", "盛大拍卖会")),
        "sect_tournament" => Some(lang.pick("Sect Tournament", "Tông Môn Đại Tỷ", "宗门大比")),
        "prodigy_wave" => Some(lang.pick("Prodigy Wave", "Làn Sóng Thiên Kiêu", "天骄浪潮")),
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(cycle_id), str::to_owned)
}

/// Localized display label for a sect politics action.
#[must_use]
pub(crate) fn sect_action_label(action: &str, lang: Lang) -> String {
    let opt = match action.trim() {
        "set_relation" => Some(lang.pick("Set Diplomacy", "Định Bang Giao", "设定邦交")),
        "force_succession" => Some(lang.pick("Force Succession", "Ép Kế Vị", "强制继位")),
        "force_rebellion" => Some(lang.pick("Incite Rebellion", "Khơi Mào Phản Loạn", "煽动叛乱")),
        "set_vassal_loyalty" => {
            Some(lang.pick("Set Vassal Loyalty", "Chỉnh Trung Thành", "调整忠诚度"))
        }
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(action), str::to_owned)
}

/// Localized display label for a sect diplomacy relation.
#[must_use]
pub(crate) fn sect_relation_label(rel: &str, lang: Lang) -> String {
    let opt = match rel.trim() {
        "war" => Some(lang.pick("War", "Chiến Tranh", "宣战")),
        "peace" => Some(lang.pick("Peace", "Hòa Bình", "和平")),
        "pact" => Some(lang.pick("Alliance Pact", "Minh Ước", "盟约")),
        "feud" => Some(lang.pick("Blood Feud", "Huyết Thù", "世仇")),
        "truce" => Some(lang.pick("Truce", "Hưu Chiến", "停战")),
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(rel), str::to_owned)
}

/// Localized display label for a storyteller preset.
#[must_use]
pub(crate) fn preset_label(preset: &str, lang: Lang) -> String {
    let opt = match preset.trim() {
        "standard" => Some(lang.pick("Standard", "Chuẩn Mực", "标准")),
        "peaceful_dao" => Some(lang.pick("Peaceful Dao", "Thái Bình Đạo", "太平之道")),
        "turbulent_jianghu" => {
            Some(lang.pick("Turbulent Jianghu", "Giang Hồ Loạn Thế", "风云乱世"))
        }
        "cataclysmic_chaos" => {
            Some(lang.pick("Cataclysmic Chaos", "Đại Kiếp Hỗn Loạn", "大劫浩荡"))
        }
        "sandbox" => Some(lang.pick("Sandbox", "Sa Bàn Tự Do", "自由沙盒")),
        "custom" => Some(lang.pick("Custom Rules", "Quy Tắc Tùy Chỉnh", "自定义法则")),
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(preset), str::to_owned)
}

/// Localized display label for a storyteller dial key.
#[must_use]
pub(crate) fn dial_label(key: &str, lang: Lang) -> String {
    let opt = match key.trim() {
        "mortality_mult" => Some(lang.pick("Mortality", "Tử Vong", "陨落率")),
        "breakthrough_mult" => Some(lang.pick("Breakthrough Rate", "Tỷ Lệ Đột Phá", "突破率")),
        "qi_mult" => Some(lang.pick("Ambient Qi", "Linh Khí", "灵气倍率")),
        "war_mult" => Some(lang.pick("Sect Warfare", "Tần Suất Chiến Tranh", "宗战频率")),
        "arc_tempo_mult" => Some(lang.pick("Drama Tempo", "Nhịp Biến Cố", "剧情节奏")),
        "crisis_freq_mult" => Some(lang.pick("Crisis Frequency", "Tần Suất Đại Kiếp", "天灾频率")),
        "auction_mult" => Some(lang.pick("Auction Cadence", "Tần Suất Đấu Giá", "拍卖频率")),
        "bypass_caps" => Some(lang.pick("Bypass Caps", "Gỡ Giới Hạn", "解除上限")),
        _ => None,
    };
    opt.map_or_else(|| humanize_slug(key), str::to_owned)
}

/// Localized display label for a God Mode op or `divine_*` event slug.
#[must_use]
pub(crate) fn god_op_label(op: &str, lang: Lang) -> Option<String> {
    let clean = op.trim().strip_prefix("divine_").unwrap_or(op.trim());
    let lbl = match clean {
        "grant_stones" => lang.pick("Grant Stones", "Ban Linh Thạch", "赐予灵石"),
        "drain_stones" => lang.pick("Drain Stones", "Rút Linh Thạch", "收取灵石"),
        "grant_dao_points" => lang.pick("Grant Dao Points", "Ban Điểm Đạo Đồ", "赐予道图点数"),
        "grant_mastery_points" => lang.pick(
            "Grant Mastery Points",
            "Ban Điểm Tinh Thông",
            "赐予精通点数",
        ),
        "spawn_item" => lang.pick("Manifest Item", "Tạo Pháp Bảo", "化生宝物"),
        "transfer_artifact" => lang.pick("Transfer Artifact", "Chuyển Bảo Vật", "移转法宝"),
        "advance_realm" => lang.pick("Advance Realm", "Thăng Cảnh Giới", "提升境界"),
        "grant_technique" => lang.pick("Grant Technique", "Truyền Công Pháp", "传授功法"),
        "restore_vitality" => lang.pick("Restore Vitality", "Hồi Phục Khí Huyết", "恢复元气"),
        "adjust_lifespan" => lang.pick("Adjust Lifespan", "Chỉnh Thọ Nguyên", "增减寿元"),
        "edit_trait" => lang.pick("Edit Trait", "Sửa Đặc Tính", "修改特质"),
        "trigger_tribulation" => lang.pick("Heavenly Tribulation", "Giáng Thiên Kiếp", "降下天劫"),
        "trigger_event" => lang.pick("Trigger Event", "Kích Sự Kiện", "触发事件"),
        "trigger_arc" => lang.pick("Weave Drama Arc", "Mở Tuyến Truyện", "开启剧情线"),
        "edit_tie" => lang.pick("Reshape Tie", "Sửa Quan Hệ", "修改羁绊"),
        "relocate_npc" => lang.pick("Relocate Cultivator", "Dịch Chuyển Tu Sĩ", "挪移修士"),
        "force_duel" => lang.pick("Forced Duel", "Ép Giao Đấu", "强制斗法"),
        "trigger_world_cycle" | "world_cycle" => {
            lang.pick("World Cycle", "Khởi Chu Kỳ Thế Giới", "引发天地异象")
        }
        "shift_land_qi" => lang.pick("Shift Land Qi", "Đổi Linh Mạch", "调整灵脉"),
        "edit_sect_politics" => lang.pick("Sect Politics", "Chỉnh Chính Trị Tông Môn", "宗门政变"),
        "edit_sect_treasury" => lang.pick("Sect Treasury", "Chỉnh Tông Khố", "调整宗库"),
        "set_storyteller_rules" | "storyteller_rules" => {
            lang.pick("Storyteller Rules", "Luật Thiên Đạo", "天道法则")
        }
        "create_cultivator" => lang.pick("Birth Cultivator", "Tạo Tu Sĩ Mới", "化生新修"),
        "drop_relic_lure" | "relic_lure" => lang.pick("Relic Lure", "Giáng Dị Bảo", "天降异宝"),
        "found_sect" => lang.pick("Found Sect", "Lập Tông Môn", "创立宗门"),
        "shatter_sect" => lang.pick("Shatter Sect", "Phá Hủy Tông Môn", "覆灭宗门"),
        "bless_bloodline" => lang.pick("Bless Bloodline", "Chúc Phúc Huyết Mạch", "赐福血脉"),
        _ => return None,
    };
    Some(lbl.to_owned())
}

/// Resolves a story seed's localized display title.
#[must_use]
pub(crate) fn seed_title(seed_id: &str, locale: &str) -> String {
    let clean = seed_id.trim();
    super::story_seed_catalog_localized(locale)
        .into_iter()
        .find(|s| s.seed_id == clean)
        .map_or_else(|| humanize_slug(clean), |s| s.title)
}

fn is_word_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_'
}

fn resolve_prefixed_token(tok: &str, db: &WorldDb, gd: Option<&GameData>) -> Option<String> {
    let bytes = tok.as_bytes();
    if bytes.len() < 2 || !bytes[1..].iter().all(u8::is_ascii_digit) {
        return None;
    }
    match bytes[0] {
        b'p' => tok
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .map(display_person_name),
        b's' => tok
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .map(|s| s.name.clone()),
        b'l' => parse_prefixed_id::<PlaceId>("l", tok)
            .and_then(|lid| db.places.get(lid))
            .map(|pl| pl.name.clone()),
        b'i' => parse_prefixed_id::<ItemId>("i", tok)
            .filter(|&iid| db.items.get(iid).is_some())
            .map(|iid| item_label(db, gd, iid)),
        _ => None,
    }
}

fn replace_known_slug(
    tok: &str,
    gd: Option<&GameData>,
    locale: &str,
    lang: Lang,
) -> Option<String> {
    if !tok.contains('_') {
        return None;
    }
    if let Some(lbl) = god_op_label(tok, lang) {
        return Some(lbl);
    }
    if super::story_seed_catalog().iter().any(|s| s.seed_id == tok) {
        return Some(seed_title(tok, locale));
    }
    if super::VALID_CYCLE_IDS.contains(&tok) {
        return Some(cycle_label(tok, lang));
    }
    if super::VALID_TIE_KINDS.contains(&tok) {
        return Some(tie_kind_label(tok, lang));
    }
    if super::VALID_SECT_POLITICS_ACTIONS.contains(&tok) {
        return Some(sect_action_label(tok, lang));
    }
    if matches!(
        tok,
        "blood_vendetta"
            | "forbidden_bond"
            | "relic_scramble"
            | "mentor_betrayal"
            | "prodigy_rivalry"
            | "sect_schism"
            | "fallen_sect_revival"
            | "hermit_inheritance"
    ) {
        return Some(arc_family_label(tok, lang));
    }
    if matches!(
        tok,
        "peaceful_dao" | "turbulent_jianghu" | "cataclysmic_chaos"
    ) {
        return Some(preset_label(tok, lang));
    }
    if matches!(
        tok,
        "mortality_mult"
            | "breakthrough_mult"
            | "qi_mult"
            | "war_mult"
            | "arc_tempo_mult"
            | "crisis_freq_mult"
            | "auction_mult"
            | "bypass_caps"
    ) {
        return Some(dial_label(tok, lang));
    }
    if let Some(extra) = match tok {
        "qi_tide" => Some(lang.pick("Spirit Qi Tide", "Linh Khí Triều", "灵气潮")),
        "spirit_drought" => Some(lang.pick("Spirit Drought", "Linh Mạch Khô Kiệt", "灵脉枯竭")),
        "blood_feud" => Some(lang.pick("Blood Feud", "Huyết Thù", "血仇")),
        "dao_partner" => Some(lang.pick("Dao Companion", "Đạo Lữ", "道侣")),
        "declare_war" => Some(lang.pick("War Declaration", "Tuyên Chiến", "宣战")),
        "force_peace" => Some(lang.pick("Forced Peace", "Cưỡng Ép Nghị Hòa", "强行议和")),
        _ => None,
    } {
        return Some(extra.to_owned());
    }
    if let Some(data) = gd {
        if let Some(t) = data.items_cong_phap.templates.get_by_key(tok)
            && !t.name.trim().is_empty()
        {
            return Some(t.name.clone());
        }
        if let Some(tr) = data.traits.get_by_key(tok) {
            return Some(trait_label(Some(data), &tr.id, lang));
        }
        if let Some(lbl) = lookup_template_item_label(data, tok) {
            return Some(lbl);
        }
        if let Some(ev) = data.events_templates.templates.get_by_key(tok)
            && !ev.title.trim().is_empty()
        {
            return Some(ev.title.trim().to_owned());
        }
    }
    None
}

fn is_prefixed_entity_id(tok: &str) -> bool {
    let b = tok.as_bytes();
    b.len() >= 2
        && matches!(b[0], b'p' | b's' | b'l' | b'i')
        && b[1..].iter().all(u8::is_ascii_digit)
}

/// Scrubs bare internal tokens (`p12`, `s3`, `l4`, `i9`, parenthesized ` (p12)` duplicates, and
/// known snake_case op/seed/cycle/arc/tie slugs) from user-facing acks and World Pulse headlines
/// while preserving `[[id|Label]]` rich markup (`T-077`).
#[must_use]
pub(crate) fn scrub_raw_tokens(
    raw: &str,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> String {
    let lang = Lang::of(locale);
    let bytes = raw.as_bytes();
    let mut out = String::with_capacity(raw.len());
    let mut i = 0;
    while i < bytes.len() {
        // Preserve `[[key|shown]]` rich markup verbatim.
        if bytes[i] == b'['
            && i + 1 < bytes.len()
            && bytes[i + 1] == b'['
            && let Some(rel_end) = raw[i + 2..].find("]]")
        {
            let end = i + 2 + rel_end + 2;
            out.push_str(&raw[i..end]);
            i = end;
            continue;
        }
        // Strip redundant parenthesized raw IDs such as ` (p12)`, ` (s3)`, ` (l4)`, ` (i9)`, ` (lin_...)`.
        if bytes[i] == b'('
            && let Some(rel_close) = raw[i + 1..].find(')')
        {
            let inner = raw[i + 1..i + 1 + rel_close].trim();
            let is_raw_id = is_prefixed_entity_id(inner)
                || resolve_prefixed_token(inner, db, gd).is_some()
                || inner.starts_with("lin_")
                || inner.starts_with("divine_duel_");
            if is_raw_id {
                if out.ends_with(' ') {
                    out.pop();
                }
                i += rel_close + 2;
                continue;
            }
        }
        if is_word_byte(bytes[i]) {
            let start = i;
            while i < bytes.len() && is_word_byte(bytes[i]) {
                i += 1;
            }
            let tok = &raw[start..i];
            if let Some(name) = resolve_prefixed_token(tok, db, gd) {
                out.push_str(&name);
            } else if let Some(lbl) = replace_known_slug(tok, gd, locale, lang) {
                out.push_str(&lbl);
            } else {
                out.push_str(tok);
            }
        } else {
            let ch = raw[i..].chars().next().unwrap_or(' ');
            out.push(ch);
            i += ch.len_utf8();
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}
