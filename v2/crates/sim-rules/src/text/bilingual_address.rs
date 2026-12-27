//! Address forms (`{you}`, `{self}`, `{vocative}`) from `npc_dialogue_lines.json["address_table"]`
//! (`dialogue_voice.gd:180-285`).

use sim_core::OrdMap;
use sim_data::{GameData, NpcDialogueLinesDef};

use super::bilingual_compose::Lang;
use super::prose_overlay::uppercase_first;

/// Age at which a senior speaker calls themself an elder (lão phu / lão thân).
const ELDER_AGE_MIN: f64 = 60.0;
/// Realm index at which a senior speaker uses the high-realm self-address (bản tọa).
const HIGH_REALM_INDEX: i64 = 3;

/// Who speaks to whom, as the address table needs it.
#[derive(Debug, Default, Clone, Copy)]
pub struct AddressInput<'a> {
    /// Attitude band.
    pub band: &'a str,
    /// Speaker seniority over the listener (`"senior"`, `"peer"`, `"junior"`).
    pub seniority: &'a str,
    /// Speaker tone; a haughty speaker talks down to anyone not above them.
    pub tone: &'a str,
    /// Tie kinds between speaker and listener.
    pub bond_ties: &'a [String],
    /// Whether both belong to the same sect.
    pub same_sect: bool,
    /// Speaker gender (`"female"` / `"f"`; anything else reads as male).
    pub speaker_gender: &'a str,
    /// Listener gender.
    pub listener_gender: &'a str,
    /// Speaker age in years (`0.0` when unknown).
    pub speaker_age: f64,
    /// Listener age in years (`0.0` when unknown).
    pub listener_age: f64,
    /// Speaker realm index.
    pub speaker_realm: i64,
    /// Whether the speaker looks young (visual age band `youth` or `prime`).
    pub speaker_looks_young: bool,
}

/// Resolved address forms.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct AddressForms {
    /// Address-table row used.
    pub row: String,
    /// `{you}`.
    pub you: String,
    /// `{self}`.
    pub me: String,
    /// `{vocative}`.
    pub vocative: String,
    /// `{vocative_lead}` (capitalised, with its trailing comma; empty when there is no vocative).
    pub vocative_lead: String,
}

fn is_female(gender: &str) -> bool {
    let g = gender.trim();
    g.eq_ignore_ascii_case("female") || g.eq_ignore_ascii_case("f")
}

/// Picks the address-table row by v1's precedence.
#[must_use]
pub fn address_row(input: &AddressInput<'_>) -> &'static str {
    if input.band == "hostile" {
        return "hostile_or_haughty";
    }
    let tied = |kind: &str| input.bond_ties.iter().any(|t| t == kind);
    let senior = input.seniority == "senior";
    if tied("su_do") {
        return if senior {
            "master_to_disciple"
        } else {
            "disciple_to_master"
        };
    }
    if tied("dao_lu") {
        return "dao_lu";
    }
    if tied("ket_nghia") {
        let elder =
            senior || (input.seniority != "junior" && input.speaker_age >= input.listener_age);
        return if elder {
            "ket_nghia_senior"
        } else {
            "ket_nghia_junior"
        };
    }
    if input.tone == "haughty" && input.seniority != "junior" && input.band != "close" {
        return "hostile_or_haughty";
    }
    match (input.same_sect, input.seniority) {
        (true, "senior") => "same_sect_senior",
        (true, "junior") => "same_sect_junior",
        (true, _) => "same_sect_peer",
        (false, "senior") => "senior",
        (false, "junior") => "junior",
        _ => "peer",
    }
}

fn row_defaults_for_lang(
    row: &str,
    speaker_female: bool,
    listener_female: bool,
    lang: Lang,
) -> (&'static str, &'static str) {
    match lang {
        Lang::Zh => match row {
            "hostile_or_haughty" => ("你", "我"),
            "master_to_disciple" => ("徒儿", "为师"),
            "disciple_to_master" => ("师父", "徒儿"),
            "dao_lu" => ("道侣", "我"),
            "ket_nghia_senior" => (
                if listener_female { "贤妹" } else { "贤弟" },
                if speaker_female { "为姐" } else { "为兄" },
            ),
            "ket_nghia_junior" => (
                if listener_female { "姐姐" } else { "兄长" },
                if speaker_female { "小妹" } else { "小弟" },
            ),
            "same_sect_senior" => (
                if listener_female { "师妹" } else { "师弟" },
                if speaker_female { "师姐" } else { "师兄" },
            ),
            "same_sect_junior" => (
                if listener_female { "师姐" } else { "师兄" },
                if speaker_female { "师妹" } else { "师弟" },
            ),
            "same_sect_peer" => ("同门", "在下"),
            "senior" => ("小友", "我"),
            "junior" => ("前辈", "晚辈"),
            _ => ("道友", "在下"),
        },
        Lang::En => ("you", "I"),
        Lang::Vi => match row {
            "hostile_or_haughty" => ("ngươi", "ta"),
            "master_to_disciple" => ("đồ nhi", "vi sư"),
            "disciple_to_master" => ("sư phụ", "đồ nhi"),
            "dao_lu" => (
                if listener_female {
                    "nương tử"
                } else {
                    "phu quân"
                },
                "ta",
            ),
            "ket_nghia_senior" => (
                if listener_female {
                    "hiền muội"
                } else {
                    "hiền đệ"
                },
                if speaker_female {
                    "vi tỷ"
                } else {
                    "vi huynh"
                },
            ),
            "ket_nghia_junior" => (
                if listener_female {
                    "tỷ tỷ"
                } else {
                    "huynh trưởng"
                },
                if speaker_female {
                    "tiểu muội"
                } else {
                    "tiểu đệ"
                },
            ),
            "same_sect_senior" => (
                if listener_female {
                    "sư muội"
                } else {
                    "sư đệ"
                },
                if speaker_female {
                    "sư tỷ"
                } else {
                    "sư huynh"
                },
            ),
            "same_sect_junior" => (
                if listener_female {
                    "sư tỷ"
                } else {
                    "sư huynh"
                },
                if speaker_female {
                    "sư muội"
                } else {
                    "sư đệ"
                },
            ),
            "same_sect_peer" => ("đồng môn", "tại hạ"),
            "senior" => ("tiểu hữu", "ta"),
            "junior" => ("tiền bối", "vãn bối"),
            _ => ("đạo hữu", "tại hạ"),
        },
    }
}

fn en_vocative_default(row: &str, listener_female: bool, same_gender: bool) -> &'static str {
    match row {
        "hostile_or_haughty" => "",
        "master_to_disciple" => "Đồ nhi",
        "disciple_to_master" => "Sư phụ",
        "dao_lu" => {
            if same_gender {
                "Beloved"
            } else if listener_female {
                "My wife"
            } else {
                "My husband"
            }
        }
        "ket_nghia_senior" => {
            if listener_female {
                "Hiền muội"
            } else {
                "Hiền đệ"
            }
        }
        "ket_nghia_junior" => {
            if listener_female {
                "Tỷ tỷ"
            } else {
                "Huynh trưởng"
            }
        }
        "same_sect_senior" => {
            if listener_female {
                "Sư muội"
            } else {
                "Sư đệ"
            }
        }
        "same_sect_junior" => {
            if listener_female {
                "Sư tỷ"
            } else {
                "Sư huynh"
            }
        }
        "same_sect_peer" => "Đồng môn",
        "senior" => "Tiểu hữu",
        "junior" => "Tiền bối",
        "peer" => "Đạo hữu",
        _ => "",
    }
}

/// Resolves the full address forms. A table whose `address_mode` is `"vocative_en"` (or, when
/// `address_mode` is empty, whose row carries `vocative*` keys) keeps `{you}`/`{self}` plain
/// and puts the title in the vocative; the others use `{you}` as the vocative.
#[must_use]
pub fn resolve_address_forms(dl: &NpcDialogueLinesDef, input: &AddressInput<'_>) -> AddressForms {
    resolve_address_forms_with_mode_gd(dl, input, "", None)
}

/// Resolves address forms honoring explicit overlay `address_mode` metadata and locale defaults.
#[must_use]
pub(super) fn resolve_address_forms_with_mode_lang(
    dl: &NpcDialogueLinesDef,
    input: &AddressInput<'_>,
    address_mode: &str,
    gd: Option<&GameData>,
    lang: Lang,
) -> AddressForms {
    resolve_address_forms_inner(dl, input, address_mode, gd, lang)
}

/// Resolves address forms honoring `address_mode` and dynamic `"nguyen_anh"` realm index from `gd`.
#[must_use]
pub fn resolve_address_forms_with_mode_gd(
    dl: &NpcDialogueLinesDef,
    input: &AddressInput<'_>,
    address_mode: &str,
    gd: Option<&GameData>,
) -> AddressForms {
    resolve_address_forms_inner(dl, input, address_mode, gd, Lang::Vi)
}

fn resolve_address_forms_inner(
    dl: &NpcDialogueLinesDef,
    input: &AddressInput<'_>,
    address_mode: &str,
    gd: Option<&GameData>,
    lang: Lang,
) -> AddressForms {
    let row = address_row(input);
    let empty = OrdMap::new();
    let entry = dl.address_table.get(row).unwrap_or(&empty);
    let get = |keys: &[&str]| {
        keys.iter()
            .find_map(|k| entry.get(*k).filter(|s| !s.is_empty()))
            .cloned()
    };
    let get_present = |keys: &[&str]| keys.iter().find_map(|k| entry.get(*k)).cloned();
    let speaker_f = is_female(input.speaker_gender);
    let listener_f = is_female(input.listener_gender);
    let same_gender = row == "dao_lu" && speaker_f == listener_f;

    let vocative_mode = address_mode == "vocative_en"
        || (address_mode.is_empty() && entry.keys().any(|k| k.starts_with("vocative")));
    let gendered = |stem: &str, female: bool| format!("{stem}_{}", if female { "f" } else { "m" });
    if vocative_mode {
        let by_gender = gendered("vocative", listener_f);
        let vocative = if same_gender {
            get_present(&["vocative_same", "vocative"])
        } else {
            get_present(&[by_gender.as_str(), "vocative"])
        }
        .unwrap_or_else(|| en_vocative_default(row, listener_f, same_gender).to_owned());
        return AddressForms {
            row: row.to_owned(),
            you: get(&["you"]).unwrap_or_else(|| "you".to_owned()),
            me: get(&["self"]).unwrap_or_else(|| "I".to_owned()),
            vocative_lead: if vocative.is_empty() {
                String::new()
            } else {
                format!("{vocative}, ")
            },
            vocative,
        };
    }

    let (default_you, default_me) = row_defaults_for_lang(row, speaker_f, listener_f, lang);
    let you_key = gendered("you", listener_f);
    let self_key = gendered("self", speaker_f);
    let courteous = format!("{you_key}_courteous");
    let you = if same_gender {
        get(&["you_same", you_key.as_str(), "you"])
    } else if row == "dao_lu" && matches!(input.tone, "courteous" | "pious" | "cold") {
        get(&[courteous.as_str(), you_key.as_str(), "you"])
    } else {
        get(&[you_key.as_str(), "you"])
    };
    let high_realm_idx = gd.map_or(HIGH_REALM_INDEX, |g| {
        if g.realms.is_empty() {
            HIGH_REALM_INDEX
        } else {
            g.realms
                .iter()
                .position(|(_, id, _)| id == "nguyen_anh")
                .map_or_else(|| (g.realms.len() as i64 - 2).max(1), |i| i as i64)
        }
    });
    let (me, fallback_me) = if row == "senior" {
        let old_key = format!("{self_key}_old");
        if input.speaker_realm >= high_realm_idx {
            let fb = match lang {
                Lang::Zh => "本座",
                Lang::Vi => "bản tọa",
                Lang::En => default_me,
            };
            (get(&["self_high", "self"]), fb)
        } else if input.speaker_age >= ELDER_AGE_MIN && !input.speaker_looks_young {
            let fb = match lang {
                Lang::Zh => {
                    if speaker_f {
                        "老身"
                    } else {
                        "老夫"
                    }
                }
                Lang::Vi => {
                    if speaker_f {
                        "lão thân"
                    } else {
                        "lão phu"
                    }
                }
                Lang::En => default_me,
            };
            (get(&[old_key.as_str(), "self"]), fb)
        } else {
            (get(&["self"]), default_me)
        }
    } else {
        (get(&[self_key.as_str(), "self"]), default_me)
    };
    let you = you.unwrap_or_else(|| default_you.to_owned());
    AddressForms {
        row: row.to_owned(),
        me: me.unwrap_or_else(|| fallback_me.to_owned()),
        vocative_lead: format!("{}, ", uppercase_first(&you)),
        vocative: you.clone(),
        you,
    }
}

/// Resolves the `(you, self)` pair knowing only the band, seniority and ties. Prefer
/// [`resolve_address_forms`], which also reads gender, sect, tone and age.
#[must_use]
pub fn resolve_address(
    dl: &NpcDialogueLinesDef,
    band: &str,
    seniority: &str,
    bond_ties: &[String],
) -> (String, String) {
    let forms = resolve_address_forms(
        dl,
        &AddressInput {
            band,
            seniority,
            bond_ties,
            ..AddressInput::default()
        },
    );
    (forms.you, forms.me)
}

pub(super) fn matches_or_any(allowed: &[String], value: &str) -> bool {
    allowed.is_empty() || allowed.iter().any(|a| a == value)
}

pub(super) fn flags_allow(requires: &[String], forbidden: &[String], active: &[String]) -> bool {
    requires.iter().all(|f| active.contains(f)) && !forbidden.iter().any(|f| active.contains(f))
}

/// A rumour of the speaker's region or sect whose flags hold and whose story is unfinished. `None`
/// when nothing fits: a rumour from elsewhere, or one still gated, would be a leak.
pub(super) fn pick_regional_rumour(
    dl: &NpcDialogueLinesDef,
    req: &super::bilingual::DialogueRenderReq<'_>,
    extras: &super::bilingual::DialogueExtras<'_>,
) -> Option<String> {
    let fitting: Vec<&str> = dl
        .regional_rumours
        .iter()
        .filter(|r| {
            let local = (!r.sect_key.is_empty() && r.sect_key == req.speaker_sect)
                || (r.region_id != 0 && req.region_id == Some(r.region_id))
                || (r.sect_key.is_empty() && r.region_id == 0);
            local
                && !r.id.is_empty()
                && !r.text.trim().is_empty()
                && flags_allow(&r.requires_flags, &r.forbidden_flags, req.world_flags)
                && (r.story_id.is_empty() || !extras.closed_story_ids.contains(&r.story_id))
        })
        .map(|r| r.text.as_str())
        .collect();
    let seed_nfc = sim_core::text_norm::to_nfc(req.seed_key);
    let idx = super::prose::keyed_index(&format!("rumour:{seed_nfc}"), fitting.len())?;
    Some(fitting[idx].to_owned())
}
