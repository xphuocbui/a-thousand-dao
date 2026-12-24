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
            .get("you")
            .filter(|s| !s.is_empty())
            .cloned()
            .unwrap_or_else(|| "đạo hữu".to_owned());
        let me = row
            .get("self")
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

/// Optional dynamic token values and partner filter passed to [`render_dialogue_with_overlay`].
#[derive(Debug, Default, Clone)]
pub struct DialogueExtras<'a> {
    /// Target NPC's `cast_key` when matching `bond_lines`.
    pub target_cast_key: &'a str,
    /// Speaker's living spouse display name.
    pub spouse_name: &'a str,
    /// Speaker's late spouse display name.
    pub late_spouse_name: &'a str,
    /// Item name referenced by `{item}`.
    pub item_name: &'a str,
    /// Lesson summary referenced by `{lesson}`.
    pub lesson_text: &'a str,
    /// Historical line referenced by `{history}`.
    pub history_text: &'a str,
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
    render_dialogue_with_overlay(dl, None, None, &DialogueExtras::default(), req, locale)
}

/// Renders a localized interaction reply preferring authored `en`/`zh_CN` overlays when supplied,
/// keeping Vietnamese and English strictly isolated (zero cross-locale leaks).
#[must_use]
pub fn render_dialogue_with_overlay(
    dl_vi: &NpcDialogueLinesDef,
    dl_en: Option<&NpcDialogueLinesDef>,
    dl_zh: Option<&NpcDialogueLinesDef>,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    let tone = resolve_dialogue_tone(dl_vi, req.traits);
    let (you_vi, self_vi) = resolve_address(dl_vi, req.band, req.seniority, req.bond_ties);
    let vocative_lead = if req.band == "hostile" {
        String::new()
    } else {
        let cap = capitalize_first(&you_vi);
        format!("{cap}, ")
    };

    let needs_rumour = matches!(req.verb, "news" | "drink_with" | "drink_rumour");
    let mut rumour_vi = if needs_rumour {
        pick_regional_rumour(dl_vi, req).unwrap_or_default()
    } else {
        String::new()
    };

    let (raw_vi, source_tier) = pick_template_for_locale(dl_vi, req, &tone, extras);
    if rumour_vi.is_empty()
        && raw_vi
            .as_deref()
            .is_some_and(|tpl| tpl.contains("{rumour}"))
    {
        rumour_vi = pick_regional_rumour(dl_vi, req).unwrap_or_default();
    }

    let tokens_vi = build_tokens(
        req,
        extras,
        &you_vi,
        &self_vi,
        &vocative_lead,
        &rumour_vi,
        true,
    );
    let text_vi = if let Some(tpl) = raw_vi {
        capitalize_first(&substitute_tokens(&tpl, &tokens_vi))
    } else {
        compose_fallback_vi(req, &tone, &rumour_vi)
    };

    let text_en = if let Some(en_tbl) = dl_en
        && let (Some(tpl_en), _) = pick_template_for_locale(en_tbl, req, &tone, extras)
    {
        let rumour_en = if needs_rumour || tpl_en.contains("{rumour}") {
            pick_regional_rumour(en_tbl, req).unwrap_or_default()
        } else {
            String::new()
        };
        let (you_en, self_en) = ("fellow cultivator".to_owned(), "I".to_owned());
        let voc_en = if req.band == "hostile" {
            String::new()
        } else {
            "Fellow cultivator, ".to_owned()
        };
        let tokens_en = build_tokens(req, extras, &you_en, &self_en, &voc_en, &rumour_en, false);
        capitalize_first(&substitute_tokens(&tpl_en, &tokens_en))
    } else {
        compose_dialogue_en(req, &tone, &source_tier, !rumour_vi.is_empty())
    };

    let text = if locale.starts_with("vi") {
        text_vi.clone()
    } else if locale.starts_with("zh") {
        if let Some(zh_tbl) = dl_zh
            && let (Some(tpl_zh), _) = pick_template_for_locale(zh_tbl, req, &tone, extras)
        {
            let rumour_zh = if needs_rumour || tpl_zh.contains("{rumour}") {
                pick_regional_rumour(zh_tbl, req).unwrap_or_default()
            } else {
                String::new()
            };
            let tokens_zh = build_tokens(req, extras, "道友", "在下", "道友，", &rumour_zh, false);
            substitute_tokens(&tpl_zh, &tokens_zh)
        } else {
            text_en.clone()
        }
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

fn build_tokens(
    req: &DialogueRenderReq<'_>,
    extras: &DialogueExtras<'_>,
    you: &str,
    me: &str,
    vocative_lead: &str,
    rumour: &str,
    is_vi: bool,
) -> OrdMap<String, String> {
    let mut t = OrdMap::new();
    t.insert("npc".to_owned(), req.npc_name.to_owned());
    t.insert("player".to_owned(), req.player_name.to_owned());
    t.insert(
        "place".to_owned(),
        if !req.place_name.is_empty() {
            req.place_name.to_owned()
        } else if is_vi {
            "nơi này".to_owned()
        } else {
            "this place".to_owned()
        },
    );
    t.insert(
        "sect".to_owned(),
        if !req.speaker_sect.is_empty() {
            req.speaker_sect.to_owned()
        } else if is_vi {
            "tán tu".to_owned()
        } else {
            "independent cultivators".to_owned()
        },
    );
    t.insert(
        "realm".to_owned(),
        realm_label(req.realm_index, is_vi).to_owned(),
    );
    t.insert("you".to_owned(), you.to_owned());
    t.insert("self".to_owned(), me.to_owned());
    t.insert(
        "vocative".to_owned(),
        vocative_lead.trim_end_matches([',', ' ', '，']).to_owned(),
    );
    t.insert("vocative_lead".to_owned(), vocative_lead.to_owned());
    t.insert(
        "rumour".to_owned(),
        if !rumour.is_empty() {
            rumour.to_owned()
        } else if is_vi {
            "vài chuyện phong thanh quanh vùng".to_owned()
        } else {
            "recent tidings drifting through the region".to_owned()
        },
    );
    t.insert(
        "target".to_owned(),
        if !req.param_text.is_empty() {
            req.param_text.to_owned()
        } else if is_vi {
            "người ấy".to_owned()
        } else {
            "that cultivator".to_owned()
        },
    );
    t.insert(
        "amount".to_owned(),
        if req.param_text.is_empty() {
            "0".to_owned()
        } else {
            req.param_text.to_owned()
        },
    );
    t.insert(
        "item".to_owned(),
        if !extras.item_name.is_empty() {
            extras.item_name.to_owned()
        } else if is_vi {
            "món đồ này".to_owned()
        } else {
            "this item".to_owned()
        },
    );
    t.insert(
        "history".to_owned(),
        if !extras.history_text.is_empty() {
            extras.history_text.to_owned()
        } else if is_vi {
            "bế quan tu luyện".to_owned()
        } else {
            "quiet seclusion".to_owned()
        },
    );
    t.insert(
        "lesson".to_owned(),
        if !extras.lesson_text.is_empty() {
            extras.lesson_text.to_owned()
        } else if is_vi {
            "một đoạn tâm đắc".to_owned()
        } else {
            "a quiet lesson".to_owned()
        },
    );
    t.insert(
        "spouse".to_owned(),
        if !extras.spouse_name.is_empty() {
            extras.spouse_name.to_owned()
        } else if is_vi {
            "bạn đời".to_owned()
        } else {
            "spouse".to_owned()
        },
    );
    t.insert(
        "late_spouse".to_owned(),
        if !extras.late_spouse_name.is_empty() {
            extras.late_spouse_name.to_owned()
        } else if is_vi {
            "cố nhân".to_owned()
        } else {
            "late spouse".to_owned()
        },
    );
    t
}

fn pick_template_for_locale(
    dl: &NpcDialogueLinesDef,
    req: &DialogueRenderReq<'_>,
    tone: &str,
    extras: &DialogueExtras<'_>,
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

    // 2. Bond-specific reactive lines (200 entries), enforcing `target_cast_key` when set.
    if !req.bond_ties.is_empty() {
        let matches: Vec<&str> = dl
            .bond_lines
            .iter()
            .filter(|b| {
                (b.target_cast_key.is_empty()
                    || (!extras.target_cast_key.is_empty()
                        && b.target_cast_key == extras.target_cast_key)
                    || (!req.cast_key.is_empty() && b.target_cast_key == req.cast_key))
                    && (b.verbs.is_empty() || b.verbs.iter().any(|v| v == req.verb))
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
