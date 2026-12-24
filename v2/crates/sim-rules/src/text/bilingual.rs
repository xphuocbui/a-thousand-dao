//! Bilingual (Vietnamese & English) deterministic prose composer and
//! `npc_dialogue_lines.json` dialogue renderer.
//!
//! Zero external RNG draws: every clause pick derives strictly from FNV-1a
//! [`keyed_index`]. Vietnamese strings are authored natively with diacritics and
//! English strings are authored natively in English (never copied across locales).

use sim_core::OrdMap;
use sim_data::NpcDialogueLinesDef;

use super::prose::{ProseComposer, keyed_index};
use super::tier2::substitute_tokens;

/// Context for rendering one authored NPC dialogue line from `npc_dialogue_lines.json`.
#[derive(Debug, Clone)]
pub struct DialogueRenderReq<'a> {
    /// Stable verb ID (`"greet"`, `"news"`, `"dao_lu"`, `"brotherhood"`, etc.).
    pub verb: &'a str,
    /// Result key (`"first_meeting"`, `"accept"`, `"refuse"`, `"nothing_new"`, etc.).
    pub result: &'a str,
    /// Attitude band (`"hostile"`, `"cold"`, `"neutral"`, `"warm"`, `"friendly"`, `"close"`).
    pub band: &'a str,
    /// Relative seniority (`"senior"`, `"peer"`, `"junior"`).
    pub seniority: &'a str,
    /// Optional speaker `cast_key` for `person_lines` (`569` entries).
    pub cast_key: &'a str,
    /// Speaker personality traits for `tone_by_trait` (`37` entries).
    pub traits: &'a [String],
    /// Speaker display name.
    pub npc_name: &'a str,
    /// Speaker sect key or display name.
    pub speaker_sect: &'a str,
    /// Speaker region ID (if known) for `regional_rumours`.
    pub region_id: Option<u32>,
    /// Active world flags for `world_flag_lines`.
    pub world_flags: &'a [String],
    /// Shared bond/tie kinds with player or target (`"dao_lu"`, `"ket_nghia"`, etc.).
    pub bond_ties: &'a [String],
    /// Listener display name.
    pub player_name: &'a str,
    /// Current place display name.
    pub place_name: &'a str,
    /// Speaker realm index (`0..=4`).
    pub realm_index: i64,
    /// Speaker gender (`"male"` / `"female"` / `""`).
    pub gender: &'a str,
    /// Optional target name or amount string (`{target}`, `{amount}`).
    pub param_text: &'a str,
    /// Deterministic key salt (e.g. `"{year}:{season}:{npc_id}"`).
    pub seed_key: &'a str,
}

/// Bilingual output of [`render_dialogue_bilingual`].
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct RenderedDialogue {
    /// Active locale text selected for display.
    pub text: String,
    /// Native Vietnamese text sourced from `npc_dialogue_lines.json` or VI bank.
    pub text_vi: String,
    /// Native English prose (never copied from Vietnamese).
    pub text_en: String,
    /// Resolved voice tone slug (`"courteous"`, `"blunt"`, etc.).
    pub tone: String,
    /// Source table tag (`"person_lines"`, `"bond_lines"`, `"world_flag_lines"`, `"lines"`, `"composer"`).
    pub source_tier: String,
    /// Optional rumour line text attached for `news`/`drink_with`.
    pub rumour_vi: String,
}

const VI_REALMS: [&str; 5] = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"];
const EN_REALMS: [&str; 5] = [
    "Qi Refining",
    "Foundation Establishment",
    "Core Formation",
    "Nascent Soul",
    "Deity Transformation",
];

fn realm_label(idx: i64, is_vi: bool) -> &'static str {
    let i = idx.clamp(0, 4) as usize;
    if is_vi { VI_REALMS[i] } else { EN_REALMS[i] }
}

/// Resolves speaker tone from `npc_dialogue_lines.json["tone_by_trait"]`.
#[must_use]
pub fn resolve_dialogue_tone(dl: &NpcDialogueLinesDef, traits: &[String]) -> String {
    for raw in traits {
        let low = raw.trim().to_ascii_lowercase();
        if let Some(tone) = dl.tone_by_trait.get(&low)
            && !tone.is_empty()
        {
            return tone.clone();
        }
    }
    "courteous".to_owned()
}

/// Resolves `{you, self}` address pronouns from `npc_dialogue_lines.json["address_table"]`.
#[must_use]
pub fn resolve_address(
    dl: &NpcDialogueLinesDef,
    band: &str,
    seniority: &str,
    bond_ties: &[String],
) -> (String, String) {
    let key = if band == "hostile" {
        "hostile_or_haughty"
    } else if bond_ties.iter().any(|t| t == "dao_lu") {
        "dao_lu"
    } else if bond_ties.iter().any(|t| t == "ket_nghia") {
        if seniority == "senior" {
            "ket_nghia_senior"
        } else {
            "ket_nghia_junior"
        }
    } else if bond_ties.iter().any(|t| t == "su_do") {
        if seniority == "senior" {
            "master_to_disciple"
        } else {
            "disciple_to_master"
        }
    } else {
        seniority
    };
    if let Some(row) = dl.address_table.get(&key.to_owned()) {
        let you = row
            .get(&"you".to_owned())
            .filter(|s| !s.is_empty())
            .cloned()
            .unwrap_or_else(|| "đạo hữu".to_owned());
        let me = row
            .get(&"self".to_owned())
            .filter(|s| !s.is_empty())
            .cloned()
            .unwrap_or_else(|| "tại hạ".to_owned());
        return (you, me);
    }
    match key {
        "hostile_or_haughty" => ("ngươi".to_owned(), "ta".to_owned()),
        "senior" => ("tiểu hữu".to_owned(), "lão phu".to_owned()),
        "junior" => ("tiền bối".to_owned(), "vãn bối".to_owned()),
        "dao_lu" => ("đạo lữ".to_owned(), "ta".to_owned()),
        _ => ("đạo hữu".to_owned(), "tại hạ".to_owned()),
    }
}

/// Renders a bilingual interaction reply drawing from ALL `npc_dialogue_lines.json` tables
/// (`person_lines`, `bond_lines`, `world_flag_lines`, `lines`, `regional_rumours`, `tone_by_trait`,
/// `address_table`).
#[must_use]
pub fn render_dialogue_bilingual(
    dl: &NpcDialogueLinesDef,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    let tone = resolve_dialogue_tone(dl, req.traits);
    let (you_vi, self_vi) = resolve_address(dl, req.band, req.seniority, req.bond_ties);
    let vocative_lead = if req.band == "hostile" {
        String::new()
    } else {
        let cap = capitalize_first(&you_vi);
        format!("{cap}, ")
    };

    let rumour_vi = pick_regional_rumour(dl, req).unwrap_or_default();
    let mut tokens_vi = OrdMap::new();
    tokens_vi.insert("npc".to_owned(), req.npc_name.to_owned());
    tokens_vi.insert("player".to_owned(), req.player_name.to_owned());
    tokens_vi.insert(
        "place".to_owned(),
        if req.place_name.is_empty() {
            "nơi này".to_owned()
        } else {
            req.place_name.to_owned()
        },
    );
    tokens_vi.insert(
        "sect".to_owned(),
        if req.speaker_sect.is_empty() {
            "tán tu".to_owned()
        } else {
            req.speaker_sect.to_owned()
        },
    );
    tokens_vi.insert(
        "realm".to_owned(),
        realm_label(req.realm_index, true).to_owned(),
    );
    tokens_vi.insert("you".to_owned(), you_vi);
    tokens_vi.insert("self".to_owned(), self_vi);
    tokens_vi.insert(
        "vocative".to_owned(),
        vocative_lead.trim_end_matches(", ").to_owned(),
    );
    tokens_vi.insert("vocative_lead".to_owned(), vocative_lead);
    tokens_vi.insert(
        "rumour".to_owned(),
        if rumour_vi.is_empty() {
            "vài chuyện phong thanh quanh vùng".to_owned()
        } else {
            rumour_vi.clone()
        },
    );
    tokens_vi.insert(
        "target".to_owned(),
        if req.param_text.is_empty() {
            "người ấy".to_owned()
        } else {
            req.param_text.to_owned()
        },
    );
    tokens_vi.insert(
        "amount".to_owned(),
        if req.param_text.is_empty() {
            "0".to_owned()
        } else {
            req.param_text.to_owned()
        },
    );
    tokens_vi.insert("item".to_owned(), "món đồ này".to_owned());
    tokens_vi.insert("history".to_owned(), "bế quan tu luyện".to_owned());
    tokens_vi.insert("lesson".to_owned(), "một đoạn tâm đắc".to_owned());
    tokens_vi.insert("spouse".to_owned(), "bạn đời".to_owned());
    tokens_vi.insert("late_spouse".to_owned(), "cố nhân".to_owned());

    let (raw_vi, source_tier) = pick_vi_template(dl, req, &tone);
    let text_vi = if let Some(tpl) = raw_vi {
        let filled = substitute_tokens(&tpl, &tokens_vi);
        capitalize_first(&filled)
    } else {
        compose_fallback_vi(req, &tone, &rumour_vi)
    };
    let text_en = compose_dialogue_en(req, &tone, &source_tier, !rumour_vi.is_empty());
    let text = if locale.starts_with("vi") {
        text_vi.clone()
    } else {
        text_en.clone()
    };

    RenderedDialogue {
        text,
        text_vi,
        text_en,
        tone,
        source_tier,
        rumour_vi,
    }
}

fn pick_vi_template(
    dl: &NpcDialogueLinesDef,
    req: &DialogueRenderReq<'_>,
    tone: &str,
) -> (Option<String>, String) {
    let salt = format!("dlg:{}:{}:{}:{}", req.seed_key, req.verb, req.result, tone);

    // 1. Authored per-person lines (569 cast keys).
    if !req.cast_key.is_empty()
        && let Some(by_verb) = dl.person_lines.get(&req.cast_key.to_owned())
        && let Some(by_res) = by_verb.get(&req.verb.to_owned())
    {
        for res_key in [req.result, "accept", "generic"] {
            if let Some(pool) = by_res.get(&res_key.to_owned())
                && let Some(i) = keyed_index(&format!("{salt}:person:{res_key}"), pool.len())
            {
                return (Some(pool[i].clone()), "person_lines".to_owned());
            }
        }
    }

    // 2. Bond-specific reactive lines (200 entries).
    if !req.bond_ties.is_empty() {
        let matches: Vec<&str> = dl
            .bond_lines
            .iter()
            .filter(|b| {
                (b.verbs.is_empty() || b.verbs.iter().any(|v| v == req.verb))
                    && (b.results.is_empty() || b.results.iter().any(|r| r == req.result))
                    && (b.tie_kinds.is_empty()
                        || b.tie_kinds
                            .iter()
                            .any(|t| req.bond_ties.iter().any(|bt| bt == t)))
                    && (b.speaker_sect_keys.is_empty()
                        || b.speaker_sect_keys.iter().any(|sk| sk == req.speaker_sect))
            })
            .map(|b| b.text.as_str())
            .collect();
        if let Some(i) = keyed_index(&format!("{salt}:bond"), matches.len()) {
            return (Some(matches[i].to_owned()), "bond_lines".to_owned());
        }
    }

    // 3. World-flag reactive lines (346 entries).
    if !req.world_flags.is_empty() {
        let matches: Vec<&str> = dl
            .world_flag_lines
            .iter()
            .filter(|w| {
                (w.verbs.is_empty() || w.verbs.iter().any(|v| v == req.verb))
                    && (w.results.is_empty() || w.results.iter().any(|r| r == req.result))
                    && (w.tones.is_empty() || w.tones.iter().any(|t| t == tone))
                    && (w.sect_keys.is_empty()
                        || w.sect_keys.iter().any(|sk| sk == req.speaker_sect))
                    && (w.region_ids.is_empty()
                        || req.region_id.is_some_and(|rid| w.region_ids.contains(&rid)))
                    && w.requires_flags
                        .iter()
                        .all(|f| req.world_flags.iter().any(|wf| wf == f))
                    && !w
                        .forbidden_flags
                        .iter()
                        .any(|f| req.world_flags.iter().any(|wf| wf == f))
            })
            .map(|w| w.text.as_str())
            .collect();
        if let Some(i) = keyed_index(&format!("{salt}:wfl"), matches.len()) {
            return (Some(matches[i].to_owned()), "world_flag_lines".to_owned());
        }
    }

    // 4. Generic verb x result x (tone:band:seniority -> tone:band -> band -> tone -> generic).
    if let Some(by_res) = dl.lines.get(&req.verb.to_owned()) {
        let res_keys = [req.result, "accept", "refuse", "generic"];
        let c1 = format!("{tone}:{}:{}", req.band, req.seniority);
        let c2 = format!("{tone}:{}", req.band);
        let style_keys = [c1.as_str(), c2.as_str(), req.band, tone, "generic"];
        for rk in res_keys {
            let Some(by_style) = by_res.get(&rk.to_owned()) else {
                continue;
            };
            for sk in style_keys {
                if let Some(pool) = by_style.get(&sk.to_owned())
                    && let Some(i) = keyed_index(&format!("{salt}:{rk}:{sk}"), pool.len())
                {
                    return (Some(pool[i].clone()), "lines".to_owned());
                }
            }
        }
    }

    (None, "composer".to_owned())
}

fn pick_regional_rumour(dl: &NpcDialogueLinesDef, req: &DialogueRenderReq<'_>) -> Option<String> {
    let candidates: Vec<&str> = dl
        .regional_rumours
        .iter()
        .filter(|r| {
            (req.region_id.is_none() || req.region_id == Some(r.region_id))
                && r.requires_flags
                    .iter()
                    .all(|f| req.world_flags.iter().any(|wf| wf == f))
                && !r
                    .forbidden_flags
                    .iter()
                    .any(|f| req.world_flags.iter().any(|wf| wf == f))
        })
        .map(|r| r.text.as_str())
        .collect();
    if candidates.is_empty() {
        let any_idx = keyed_index(
            &format!("rumour:{}", req.seed_key),
            dl.regional_rumours.len(),
        )?;
        return Some(dl.regional_rumours[any_idx].text.clone());
    }
    let idx = keyed_index(&format!("rumour:{}", req.seed_key), candidates.len())?;
    Some(candidates[idx].to_owned())
}

fn compose_fallback_vi(req: &DialogueRenderReq<'_>, tone: &str, rumour_vi: &str) -> String {
    let place = if req.place_name.is_empty() {
        "nơi này"
    } else {
        req.place_name
    };
    match req.verb {
        "news" | "drink_with" if !rumour_vi.is_empty() => {
            format!("{} hạ giọng nói tại {place}: {rumour_vi}.", req.npc_name)
        }
        "dao_lu" => {
            if req.result == "accept" {
                format!(
                    "{} khẽ gật đầu, cùng {} kết ước đạo lữ dưới trăng tại {place}.",
                    req.npc_name, req.player_name
                )
            } else {
                format!(
                    "{} trầm ngâm rồi nhẹ nhàng từ chối lời cầu đạo lữ ({tone}).",
                    req.npc_name
                )
            }
        }
        "brotherhood" => {
            if req.result == "accept" {
                format!(
                    "{} nâng chén kết nghĩa cùng {} trước chứng nhân ở {place}.",
                    req.npc_name, req.player_name
                )
            } else {
                format!("{} cho rằng duyên kết nghĩa vẫn chưa đủ.", req.npc_name)
            }
        }
        _ if req.result == "refuse" => format!(
            "{} tỏ vẻ dè dặt, từ chối lời đề nghị '{}' ({tone}).",
            req.npc_name, req.verb
        ),
        _ => format!(
            "{} ({tone}) tiếp chuyện cùng {} tại {place}.",
            req.npc_name, req.player_name
        ),
    }
}

fn compose_dialogue_en(
    req: &DialogueRenderReq<'_>,
    tone: &str,
    source_tier: &str,
    has_rumour: bool,
) -> String {
    let place = if req.place_name.is_empty() {
        "this place"
    } else {
        req.place_name
    };
    let realm = realm_label(req.realm_index, false);
    let npc = req.npc_name;
    let player = req.player_name;
    let prefix = match tone {
        "blunt" => "Speaking plainly,",
        "haughty" => "With a cool glance,",
        "gentle" => "In a calm voice,",
        "sly" => "With a knowing smile,",
        "pious" => "Folding both hands,",
        "wild" => "Laughing freely,",
        "cold" => "In measured tones,",
        _ => "Cupping a fist in courtesy,",
    };
    let idx = keyed_index(
        &format!("dlg_en:{}:{}:{}:{tone}", req.seed_key, req.verb, req.result),
        3,
    )
    .unwrap_or(0);
    if req.result == "refuse" {
        return match req.verb {
            "dao_lu" => format!(
                "{prefix} {npc} declines {player}'s proposal of Dao companionship at {place} for now."
            ),
            "brotherhood" => {
                format!("{prefix} {npc} says the bond is not yet ripe for a sworn oath.")
            }
            _ => format!(
                "{prefix} {npc} turns down {player}'s request ({}) at {place}.",
                req.verb
            ),
        };
    }
    let body = match req.verb {
        "greet" => match idx {
            0 => format!(
                "{npc} ({realm}) greets {player} at {place} and notes how rarely fellow seekers cross paths."
            ),
            1 => format!(
                "{npc} welcomes {player} at {place}, asking what news travels down the road."
            ),
            _ => format!(
                "{npc} acknowledges {player} with {req_band} warmth at {place}.",
                req_band = req.band
            ),
        },
        "news" | "drink_with" => {
            if has_rumour {
                format!(
                    "{npc} leans in at {place} and shares a fresh regional rumor with {player}."
                )
            } else {
                format!("{npc} exchanges quiet tidings about local sects with {player} at {place}.")
            }
        }
        "dao_lu" => format!(
            "{npc} accepts {player}'s vow of Dao companionship beneath the eaves of {place}."
        ),
        "brotherhood" => {
            format!("{npc} raises a cup beside {player} at {place}, swearing a sibling oath.")
        }
        "gift" => format!(
            "{npc} accepts {player}'s gift ({}) with appreciation at {place}.",
            if req.param_text.is_empty() {
                "spirit stones"
            } else {
                req.param_text
            }
        ),
        "spar" | "challenge" => {
            format!(
                "{npc} steps onto the training yard with {player} at {place} to test their Dao."
            )
        }
        "teach" | "counsel" | "counsel_deviation" => {
            format!("{npc} imparts a measured lesson to {player} at {place}.")
        }
        "work" => format!("{npc} reviews open errands and offers a commission to {player}."),
        "share_tea" | "exchange_poems" | "play_go" | "play_for" => {
            format!(
                "{npc} spends a quiet hour with {player} at {place} ({}).",
                req.verb
            )
        }
        "threaten" | "provoke" | "declare_enmity" => {
            format!("{npc}'s gaze hardens against {player} across the courtyard of {place}.")
        }
        "propose_dual_cultivation" => {
            format!("{npc} discusses harmonizing Yin and Yang qi with {player} in quiet seclusion.")
        }
        "ask_history" => {
            format!("{npc} recounts old annals tied to {place} while {player} listens closely.")
        }
        other => {
            format!("{npc} ({realm}, {source_tier}) responds to {player}'s '{other}' at {place}.")
        }
    };
    format!("{prefix} {body}")
}

/// Composes genuine VI & EN Living Era chronicle text (`era_dao_congress`, etc.).
#[must_use]
pub fn compose_living_era(
    event_id: &str,
    era_kind: &str,
    subject: &str,
    year: i32,
) -> (String, String) {
    let idx = keyed_index(&format!("era:{event_id}:{era_kind}:{year}"), 3).unwrap_or(0);
    match era_kind {
        "era_dao_congress" => {
            let vi = match idx {
                0 => format!("{subject} triệu tập quần hùng khai mở Đại Hội Đạo Luận năm {year}."),
                1 => format!("Năm {year}, chư tông tụ hội về {subject} bàn luận kinh điển cổ."),
                _ => format!("Dưới cờ {subject}, hội luận đạo lớn nhất thập kỷ mở màn năm {year}."),
            };
            let en = match idx {
                0 => format!(
                    "{subject} convened envoys across the realm for the {year} Dao Congress."
                ),
                1 => format!("{year} saw elders gather at {subject} to debate ancient scripture."),
                _ => format!("Under {subject}'s banner, a grand convocation opened in {year}."),
            };
            (vi, en)
        }
        "era_apex_cultivator" => {
            let vi = match idx {
                0 => format!("{subject} được thiên hạ tôn xưng là đệ nhất tu sĩ năm {year}."),
                1 => format!("Sử quan năm {year} ghi danh {subject} đứng đầu quần hùng."),
                _ => format!("Danh tiếng vô song của {subject} vang vọng khắp đại lục năm {year}."),
            };
            let en = match idx {
                0 => format!("{subject} was hailed foremost among cultivators in {year}."),
                1 => format!("{year} chroniclers named {subject} peerless beneath heaven."),
                _ => format!("Songs honoring {subject}'s unmatched Dao echoed through {year}."),
            };
            (vi, en)
        }
        "era_spirit_vein_surge" => {
            let vi = match idx {
                0 => format!("Linh mạch dưới chân {subject} bùng phát mãnh liệt trong năm {year}."),
                1 => format!(
                    "Sương linh khí phủ kín {subject}, thu hút tán tu bốn phương năm {year}."
                ),
                _ => format!("Năm {year}, địa mạch cổ tại {subject} thức tỉnh tuôn tràn tinh khí."),
            };
            let en = match idx {
                0 => format!("{subject} felt spiritual veins surge beneath its peaks in {year}."),
                1 => format!("{subject} glowed with mist as fresh qi welled up ({year})."),
                _ => format!("{subject} awakened deep meridians, calling seekers in {year}."),
            };
            (vi, en)
        }
        _ => {
            let vi = match idx {
                0 => format!("Bầu trời biên giới {subject} đỏ rực mây lạ trong năm {year}."),
                1 => format!("Chiêm tinh gia tại {subject} báo điềm dị tượng năm {year}."),
                _ => format!("Chuông cổ dọc biên cương {subject} tự ngân vang trong năm {year}."),
            };
            let en = match idx {
                0 => format!("{subject} frontier skies burned with crimson clouds in {year}."),
                1 => format!("{subject} star-readers traced strange omens overhead ({year})."),
                _ => format!("{subject} ancient bells rang unbidden along the marches ({year})."),
            };
            (vi, en)
        }
    }
}

/// Composes genuine VI & EN marriage chronicle text.
#[must_use]
pub fn compose_marriage(event_id: &str, a_name: &str, b_name: &str, year: i32) -> (String, String) {
    let idx = keyed_index(&format!("mar:{event_id}:{year}"), 3).unwrap_or(0);
    let vi = match idx {
        0 => format!("{a_name} cùng {b_name} kết ước đạo lữ trong năm {year}."),
        1 => format!("{a_name} nâng chén ngọc hợp cẩn cùng {b_name} ({year})."),
        _ => format!("{b_name} thề nguyền đồng hành đại đạo suốt kiếp bên {a_name} năm {year}."),
    };
    let en = match idx {
        0 => format!("{a_name} and {b_name} bound their Dao vows in {year}."),
        1 => format!("{a_name} shared jade cups to wed {b_name} ({year})."),
        _ => format!("{b_name} pledged lifelong Dao companionship to {a_name} in {year}."),
    };
    (vi, en)
}

/// Composes genuine VI & EN evergreen cycle chronicle text.
#[must_use]
pub fn compose_evergreen(
    event_id: &str,
    cycle_kind: &str,
    subject: &str,
    year: i32,
) -> (String, String) {
    let idx = keyed_index(&format!("evg:{event_id}:{cycle_kind}:{year}"), 3).unwrap_or(0);
    match cycle_kind {
        "secret_realm" => (
            format!("{subject} khai mở bí cảnh năm {year}, vạn tu tranh nhau tiến nhập."),
            format!("{subject} unsealed a secret realm in {year}, drawing seekers from afar."),
        ),
        "beast_tide" => (
            format!("{subject} hứng chịu thú triều năm {year}, các tông phái khẩn cấp phòng thủ."),
            format!(
                "{subject} faced a sweeping beast tide in {year} as frontier defenses rallied."
            ),
        ),
        "sect_tournament" => (
            format!("{subject} đăng quang đại hội tông môn năm {year}."),
            format!("{subject} claimed the Grand Sect Tournament crown in {year}."),
        ),
        "grand_auction" => (
            format!("{subject} mở hội đấu giá toàn lục trong năm {year}."),
            format!("{subject} hosted a Continental Grand Auction in {year}."),
        ),
        _ => match idx {
            0 => (
                format!("Năm {year}, làn sóng kỳ tài nâng bước {subject} tân tinh ra ánh sáng."),
                format!("{year} elevated {subject} rising talents across the continent."),
            ),
            1 => (
                format!("{subject} tân tinh tỏa sáng khắp châu lục trong năm {year}."),
                format!("{subject} prodigies reshaped sect rankings in {year}."),
            ),
            _ => (
                format!("Thiên kiêu {subject} tụ hội khắp cõi năm {year}."),
                format!("{subject} newcomers gathered attention across every province in {year}."),
            ),
        },
    }
}

/// Composes genuine VI & EN emergent arc climax text for all 8 arc families.
#[must_use]
pub fn compose_arc_beat(
    arc_id: &str,
    family: &str,
    winner_name: &str,
    loser_name: &str,
    lethal: bool,
) -> (String, String) {
    let idx = keyed_index(&format!("arc:{arc_id}:{family}"), 4).unwrap_or(0);
    let (vi_fam, en_fam) = match family {
        "blood_vendetta" => ("huyết thù", "blood vendetta"),
        "forbidden_bond" => ("duyên cấm kỵ", "forbidden bond"),
        "relic_scramble" => ("tranh đoạt cổ bảo", "relic scramble"),
        "mentor_betrayal" => ("phản sư", "mentor betrayal"),
        "prodigy_rivalry" => ("tranh phong thiên kiêu", "prodigy rivalry"),
        "sect_schism" => ("nội loạn tông môn", "sect schism"),
        "fallen_sect_revival" => ("phục hưng cựu tông", "fallen-sect revival"),
        _ => ("di sản ẩn sĩ", "hermit inheritance"),
    };
    if lethal {
        let vi = match idx {
            0 => format!("{winner_name} chém hạ {loser_name}, khép lại biến cố {vi_fam} đẫm máu."),
            1 => format!("{winner_name} định đoạt {vi_fam}, khiến {loser_name} bỏ mạng dưới kiếm."),
            2 => format!("{loser_name} ngã xuống trước {winner_name} giữa vòng xoáy {vi_fam}."),
            _ => format!("{winner_name} dứt điểm {loser_name}, chấm dứt ân oán {vi_fam}."),
        };
        let en = match idx {
            0 => format!("{winner_name} struck down {loser_name} to end a bloody {en_fam}."),
            1 => {
                format!("{winner_name} settled a fierce {en_fam} over {loser_name}'s fallen body.")
            }
            2 => format!("{loser_name} fell to {winner_name} at the climax of a {en_fam}."),
            _ => format!("{winner_name} closed a bitter {en_fam} by slaying {loser_name}."),
        };
        (vi, en)
    } else {
        let vi = match idx {
            0 => format!(
                "{winner_name} áp đảo {loser_name} trong biến cố {vi_fam} nhưng giữ mạng đối thủ."
            ),
            1 => format!("{winner_name} thu tay trước {loser_name}, tạm khép lại {vi_fam}."),
            2 => format!(
                "{loser_name} lui bước trước {winner_name} khi {vi_fam} phân định thắng bại."
            ),
            _ => format!(
                "{winner_name} thắng thế trước {loser_name} trong cuộc tranh chấp {vi_fam}."
            ),
        };
        let en = match idx {
            0 => format!(
                "{winner_name} prevailed over {loser_name} in a {en_fam} without a killing blow."
            ),
            1 => format!(
                "{winner_name} bested {loser_name} as their {en_fam} reached an uneasy truce."
            ),
            2 => {
                format!("{loser_name} yielded to {winner_name}, ending the {en_fam} without death.")
            }
            _ => format!("{winner_name} broke {loser_name}'s stand in a tense {en_fam}."),
        };
        (vi, en)
    }
}

impl ProseComposer {
    /// Renders a bilingual dialogue line backed by `npc_dialogue_lines.json`.
    #[must_use]
    pub fn render_dialogue(
        dl: &NpcDialogueLinesDef,
        req: &DialogueRenderReq<'_>,
        locale: &str,
    ) -> RenderedDialogue {
        render_dialogue_bilingual(dl, req, locale)
    }

    /// Composes genuine VI & EN Living Era chronicle text.
    #[must_use]
    pub fn compose_living_era(
        event_id: &str,
        era_kind: &str,
        subject: &str,
        year: i32,
    ) -> (String, String) {
        compose_living_era(event_id, era_kind, subject, year)
    }

    /// Composes genuine VI & EN marriage chronicle text.
    #[must_use]
    pub fn compose_marriage(
        event_id: &str,
        a_name: &str,
        b_name: &str,
        year: i32,
    ) -> (String, String) {
        compose_marriage(event_id, a_name, b_name, year)
    }

    /// Composes genuine VI & EN evergreen cycle chronicle text.
    #[must_use]
    pub fn compose_evergreen(
        event_id: &str,
        cycle_kind: &str,
        subject: &str,
        year: i32,
    ) -> (String, String) {
        compose_evergreen(event_id, cycle_kind, subject, year)
    }

    /// Composes genuine VI & EN emergent arc climax text.
    #[must_use]
    pub fn compose_arc_beat(
        arc_id: &str,
        family: &str,
        winner_name: &str,
        loser_name: &str,
        lethal: bool,
    ) -> (String, String) {
        compose_arc_beat(arc_id, family, winner_name, loser_name, lethal)
    }
}

fn capitalize_first(s: &str) -> String {
    let mut chars = s.chars();
    let Some(first) = chars.next() else {
        return String::new();
    };
    let mut out = String::with_capacity(s.len());
    for c in first.to_uppercase() {
        out.push(c);
    }
    out.push_str(chars.as_str());
    out
}
