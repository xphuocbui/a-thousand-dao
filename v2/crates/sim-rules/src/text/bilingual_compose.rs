//! Per-language token defaults, line tidying, and the composed replies used when no authored line fits.

use super::bilingual::DialogueRenderReq;
use super::prose::keyed_index;
use super::prose_overlay::uppercase_first;

/// Language of one dialogue table.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Lang {
    Vi,
    En,
    Zh,
}

impl Lang {
    pub(super) fn realm_label(self, realm_index: i64) -> &'static str {
        let labels = match self {
            Self::Vi => ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"],
            Self::En => [
                "Qi Refining",
                "Foundation Establishment",
                "Core Formation",
                "Nascent Soul",
                "Deity Transformation",
            ],
            Self::Zh => ["炼气", "筑基", "结丹", "元婴", "化神"],
        };
        labels[realm_index.clamp(0, 4) as usize]
    }

    /// Text for a token the caller has no value for (the overlays' `default_tokens`).
    pub(super) fn default_token(self, key: &str) -> &'static str {
        let [vi, en, zh] = match key {
            "npc" => ["Đối phương", "The other party", "对方"],
            "player" => ["Tu sĩ", "Cultivator", "修士"],
            "place" => ["nơi này", "this place", "此处"],
            "sect" => ["tán tu", "a rogue cultivator", "散修"],
            "rumour" => [
                "một vài tin tức gần đây",
                "a few recent rumours",
                "近日的一些风声",
            ],
            "target" => ["người ấy", "that person", "那人"],
            "item" => ["món đồ này", "this item", "此物"],
            "history" => [
                "lặng lẽ tu hành",
                "cultivating in quiet seclusion",
                "潜心修行",
            ],
            "lesson" => [
                "một đoạn tâm đắc",
                "a passage of cultivation insight",
                "一段心得",
            ],
            "spouse" => ["bạn đời", "my Dao Companion", "道侣"],
            "late_spouse" => ["cố nhân", "my late companion", "故人"],
            "amount" => ["0", "0", "0"],
            _ => ["", "", ""],
        };
        match self {
            Self::Vi => vi,
            Self::En => en,
            Self::Zh => zh,
        }
    }

    pub(super) fn name_or_default<'a>(self, req: &DialogueRenderReq<'a>) -> &'a str {
        if req.npc_name.trim().is_empty() {
            self.default_token("npc")
        } else {
            req.npc_name
        }
    }
}

/// Cleans what empty tokens leave behind and capitalises sentence starts.
///
/// Under `is_pseudo = true` (`en_PSEUDO`), peels `««...»»` wrappers before trimming orphan
/// leading `", "` and capitalizing the first letter (for empty `{vocative_lead}` lines), while
/// skipping post-stop uppercasing so Formula F3 stressed/pad glyphs are never mutated.
pub(super) fn tidy_line_with_mode(line: &str, is_pseudo: bool) -> String {
    let (prefix, inner, suffix) = if is_pseudo {
        let (p, r) = line
            .strip_prefix("««")
            .map_or(("", line), |rest| ("««", rest));
        let (c, s) = r.strip_suffix("»»").map_or((r, ""), |core| (core, "»»"));
        (p, c, s)
    } else {
        ("", line, "")
    };
    let mut s = inner.trim_start_matches(", ").to_owned();
    for (from, to) in [
        ("  ", " "),
        (", ,", ","),
        ("\", \"", "\""),
        (", .", "."),
        (", ?", "?"),
        (", !", "!"),
    ] {
        while s.contains(from) {
            s = s.replace(from, to);
        }
    }
    let mut out = String::with_capacity(prefix.len() + s.len() + suffix.len());
    out.push_str(prefix);
    let mut at_start = true;
    let mut after_stop = false;
    let mut after_colon_space = false;
    for c in s.chars() {
        if at_start && c.is_alphabetic() {
            out.extend(c.to_uppercase());
            at_start = false;
            after_stop = false;
            after_colon_space = false;
            continue;
        }
        if !is_pseudo && ((after_stop && c == ' ') || (after_colon_space && c == '"')) {
            at_start = true;
        } else if !c.is_whitespace() && c != '"' {
            at_start = false;
        }
        after_colon_space = c == ' ' && out.ends_with(':');
        after_stop = matches!(c, '.' | '?' | '!');
        out.push(c);
    }
    out.push_str(suffix);
    out
}

/// Vietnamese reply when no authored line fits.
pub(super) fn compose_reply_vi(req: &DialogueRenderReq<'_>, rumour: &str) -> String {
    let npc = Lang::Vi.name_or_default(req);
    let player = req.player_name;
    let place = if req.place_name.is_empty() {
        Lang::Vi.default_token("place")
    } else {
        req.place_name
    };
    match (req.verb, req.result) {
        ("dao_lu", "accept") => {
            format!("{npc} khẽ gật đầu, cùng {player} kết ước đạo lữ dưới trăng tại {place}.")
        }
        ("dao_lu", "refuse") => format!("{npc} trầm ngâm rồi nhẹ nhàng từ chối lời cầu đạo lữ."),
        ("brotherhood", "accept") => {
            format!("{npc} nâng chén kết nghĩa cùng {player} trước chứng nhân ở {place}.")
        }
        ("brotherhood", "refuse") => format!("{npc} cho rằng duyên kết nghĩa vẫn chưa đủ."),
        (_, "refuse") => format!("{npc} tỏ vẻ dè dặt, khéo léo từ chối."),
        ("news" | "drink_with", _) if !rumour.is_empty() => {
            format!("{npc} hạ giọng nói tại {place}: {rumour}.")
        }
        _ => format!("{npc} khẽ gật đầu."),
    }
}

/// English reply when no English table is loaded.
pub(super) fn compose_reply_en(
    req: &DialogueRenderReq<'_>,
    tone: &str,
    has_rumour: bool,
) -> String {
    let place = if req.place_name.is_empty() {
        Lang::En.default_token("place")
    } else {
        req.place_name
    };
    let realm = Lang::En.realm_label(req.realm_index);
    let npc = Lang::En.name_or_default(req);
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
    if req.result == "refuse" {
        return match req.verb {
            "dao_lu" => format!(
                "{prefix} {npc} declines {player}'s proposal of Dao companionship at {place} for now."
            ),
            "brotherhood" => {
                format!("{prefix} {npc} says the bond is not yet ripe for a sworn oath.")
            }
            _ => format!("{prefix} {npc} turns down {player}'s request at {place}."),
        };
    }
    let body = match req.verb {
        "greet" => {
            let seed_nfc = sim_core::text_norm::to_nfc(req.seed_key);
            let idx = keyed_index(&format!("dlg_en:{seed_nfc}:greet:{tone}"), 3);
            match (req.band, idx) {
                ("hostile" | "cold", _) => {
                    format!("{npc} gives {player} no more than a curt nod at {place}.")
                }
                (_, Some(0)) => format!(
                    "{npc} ({realm}) greets {player} at {place} and notes how rarely fellow seekers cross paths."
                ),
                (_, Some(1)) => format!(
                    "{npc} welcomes {player} at {place}, asking what news travels down the road."
                ),
                _ => format!("{npc} acknowledges {player} at {place} and makes room to talk."),
            }
        }
        "news" | "drink_with" if has_rumour => {
            format!("{npc} leans in at {place} and shares a fresh regional rumour with {player}.")
        }
        "news" | "drink_with" => {
            format!("{npc} exchanges quiet tidings about local sects with {player} at {place}.")
        }
        "dao_lu" => format!(
            "{npc} accepts {player}'s vow of Dao companionship beneath the eaves of {place}."
        ),
        "brotherhood" => {
            format!("{npc} raises a cup beside {player} at {place}, swearing a sibling oath.")
        }
        "gift" => format!("{npc} accepts {player}'s gift with appreciation at {place}."),
        "spar" | "challenge" => format!(
            "{npc} steps onto the training yard with {player} at {place} to test their Dao."
        ),
        "teach" | "counsel" | "counsel_deviation" => {
            format!("{npc} imparts a measured lesson to {player} at {place}.")
        }
        "work" => format!("{npc} reviews open errands and offers a commission to {player}."),
        "share_tea" => format!("{npc} spends a quiet hour over tea with {player} at {place}."),
        "exchange_poems" => format!("{npc} trades verses with {player} at {place}."),
        "play_go" => format!("{npc} plays a slow game of go with {player} at {place}."),
        "play_for" => format!("{npc} listens closely as {player} plays at {place}."),
        "threaten" | "provoke" | "declare_enmity" => {
            format!("{npc}'s gaze hardens against {player} across the courtyard of {place}.")
        }
        "propose_dual_cultivation" => {
            format!("{npc} discusses harmonizing Yin and Yang qi with {player} in quiet seclusion.")
        }
        "ask_history" => {
            format!("{npc} recounts old annals tied to {place} while {player} listens closely.")
        }
        _ => return format!("{} gives a quiet nod.", uppercase_first(npc)),
    };
    format!("{prefix} {body}")
}
