//! Static prose exclusion banks, slug lists, and localization tables mirrored verbatim
//! from `src/gameplay/world/prose_composer.gd:200-505`.

/// Macro compositions selecting `grammars.macro` and suppressing introverted-trait `"guarded"` mood
/// (`_MACRO_COMP_IDS`, `prose_composer.gd:416-427`: includes `ht_ascended`/`ht_fallen`, excludes
/// `sect_war`/`sect_war_battle`).
pub(super) const MACRO_COMP_IDS: &[&str] = &[
    "dynamic_era_shift",
    "ruin_formed",
    "ruin_deepened",
    "great_power_shift",
    "sect_shattered",
    "sect_schism",
    "war_declared",
    "war_ended",
    "ht_ascended",
    "ht_fallen",
];

/// Impersonal macro compositions (`_IMPERSONAL_MACRO_COMP_IDS`, `prose_composer.gd:429-440`:
/// excludes `ht_ascended`/`ht_fallen`, includes `sect_war`/`sect_war_battle`). Never take a
/// personal inflection or `{inflect}` grammar.
pub(super) const IMPERSONAL_MACRO_COMP_IDS: &[&str] = &[
    "dynamic_era_shift",
    "ruin_formed",
    "ruin_deepened",
    "great_power_shift",
    "sect_shattered",
    "sect_schism",
    "war_declared",
    "war_ended",
    "sect_war",
    "sect_war_battle",
];

/// Combat duel composition IDs where guarded solitude/politics codas are allowed differently.
pub(super) const COMBAT_DUEL_COMP_IDS: &[&str] = &[
    "coloc_duel",
    "duel_win",
    "duel_spar",
    "duel_lethal",
    "tick_duel_kill",
];

/// Personal bond/duel/betrayal events excluding sweeping geopolitical domain wrappers.
pub(super) const PERSONAL_BOND_OR_DUEL_COMP_IDS: &[&str] = &[
    "coloc_duel",
    "duel_win",
    "duel_spar",
    "duel_lethal",
    "coloc_bond",
    "bond_formed",
    "coloc_betrayal",
    "betrayal",
    "marriage",
    "dao_lu_bond",
    "tie_end",
    "memory_entry",
];

/// Setback/failure kinds selecting the `"setback"` mood bank.
pub(super) const SETBACK_KINDS: &[&str] = &[
    "duel_loss",
    "duel_defeat",
    "repelled",
    "scarred",
    "sought_protege",
    "setback",
    "fail",
    "failed",
    "failure",
    "loss",
    "avenge_failed",
    "elder_claim_repelled",
    "cauldron_ruined",
    "alchemy_setback",
    "pilgrimage_repelled",
];

/// Introverted traits triggering `"guarded"` mood on personal beats.
pub(super) const INTROVERTED_TRAITS: &[&str] =
    &["reclusive", "cautious", "paranoid", "stoic", "humble"];

/// Great Power shift kinds strictly requiring negative/neutral codas (`prose_composer.gd:209`).
pub(super) const DECLINE_GP_SHIFT_KINDS: &[&str] = &[
    "top6_exit",
    "exited_top6",
    "sect_demoted",
    "sect_shattered",
    "sect_fall",
    "sect_dissolution",
    "sect_schism",
];

/// Great Power shift kinds strictly requiring positive/neutral codas (`prose_composer.gd:219`).
pub(super) const RISE_GP_SHIFT_KINDS: &[&str] = &[
    "top6_enter",
    "entered_top6",
    "sect_promoted",
    "hegemon_change",
    "hegemon_changed",
];

/// Ruin/fall compositions where personal-mortality codas `[11, 17]` are barred.
pub(super) const RUIN_CODA_COMP_IDS: &[&str] = &[
    "ruin_formed",
    "ruin_deepened",
    "sect_shattered",
    "sect_schism",
];

/// Memory-entry excluded general opening indices (`_MEMORY_EXCLUDED_GENERAL_OPENINGS`).
pub(super) const MEMORY_EXCLUDED_GENERAL_OPENINGS: &[usize] = &[10, 17, 20, 21, 25];
/// Scorched-earth martial coda index excluded outside battles/ruins (`prose_composer.gd:265`).
pub(super) const SCORCHED_EARTH_MARTIAL_CODA_IDX: usize = 2;
/// Healing-pill-price martial coda index excluded outside battles/ruins (`prose_composer.gd:266`).
pub(super) const HEALING_PILL_MARTIAL_CODA_IDX: usize = 3;
/// Broken-stone / border-patrol / ward-stone martial codas excluded on loot/betrayal (`prose_composer.gd:1459`).
pub(super) const COMBAT_AFTERMATH_MARTIAL_CODA_INDICES: &[usize] = &[14, 20, 21, 32, 34];

/// Drawn/stalemate/truce war excluded martial coda lead indices.
pub(super) const DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS: &[usize] = &[27];
/// Non-duel guarded coda indices.
pub(super) const NON_DUEL_GUARDED_CODA_INDICES: &[usize] = &[0, 4, 8, 9, 11, 17];
/// Non-duel guarded coda lead indices.
pub(super) const NON_DUEL_GUARDED_CODA_LEAD_INDICES: &[usize] = &[6];
/// Personal event excluded `loc_inline` indices.
pub(super) const PERSONAL_EXCLUDED_LOC_INLINE_INDICES: &[usize] = &[8];
/// Personal event excluded `loc_lead` indices.
pub(super) const PERSONAL_EXCLUDED_LOC_LEAD_INDICES: &[usize] = &[10];
/// Personal event excluded `sect_inline` indices.
pub(super) const PERSONAL_EXCLUDED_SECT_INLINE_INDICES: &[usize] = &[7];
/// Sect wrapper inline indices referring to elders (excluded on delves/pilgrimages/seclusion).
pub(super) const SECT_ELDERS_INLINE_INDICES: &[usize] = &[3];
/// Sect wrapper lead indices referring to elders (excluded on delves/pilgrimages/seclusion).
pub(super) const SECT_ELDERS_LEAD_INDICES: &[usize] = &[4];

/// Water/harbor frame part option exclusions indexed by `(bank_orig_idx, part_idx, option_indices)`.
pub(super) const WATER_FRAME_PARTS_EXCLUDED: &[(usize, usize, &[usize])] = &[
    (1, 1, &[2, 3]),
    (2, 1, &[3]),
    (6, 1, &[15]),
    (8, 1, &[7]),
    (9, 1, &[10]),
    (10, 1, &[10]),
    (11, 1, &[9]),
];

/// Dynamic Vietnamese ruin/abode/remnant place-name suffixes translated cleanly in English.
pub(super) const VI_DYNAMIC_PLACE_SUFFIXES: &[(&str, &str)] = &[
    (" phúc địa", " Blessed Land"),
    (" bí cảnh", " Secret Realm"),
    (" động phủ", " Cave Abode"),
    (" di tích cổ", " Ancient Ruins"),
    (" di tích", " Ruins"),
    (" phế tích", " Ruins"),
    (" tàn tích", " Ruins"),
    (" di chỉ", " Ruins"),
    (" cố địa", " Former Grounds"),
];

/// Returns `true` when `(bank_idx, part_idx, option_idx)` is excluded on inland/mountain scenes.
pub(super) fn is_water_frame_part_excluded(
    bank_idx: usize,
    part_idx: usize,
    opt_idx: usize,
) -> bool {
    WATER_FRAME_PARTS_EXCLUDED
        .iter()
        .any(|&(bi, pi, opts)| bi == bank_idx && pi == part_idx && opts.contains(&opt_idx))
}

/// Victory war outcome tokens (non-drawn wars, `prose_composer.gd:380`).
pub(super) const VICTORY_WAR_OUTCOMES: &[&str] = &[
    "victory",
    "won",
    "attacker_won",
    "defender_won",
    "conquest",
    "annihilation",
    "shattered",
    "crushed",
];

/// Setback outcomes (`prose_composer.gd:90`) selecting the `"setback"` theme/mood.
pub(super) const SETBACK_OUTCOMES: &[&str] = &[
    "repelled",
    "scarred",
    "sought_protege",
    "setback",
    "fail",
    "failed",
    "loss",
    "avenge_failed",
    "elder_claim_repelled",
    "cauldron_ruined",
    "alchemy_setback",
    "pilgrimage_repelled",
];

/// Returns `true` when a `war_ended` event ended in a draw/truce/stalemate (`prose_composer.gd:2341`).
pub(super) fn is_drawn_war_outcome(
    comp_id: &str,
    outcome: &str,
    winner_sect_id: Option<&str>,
) -> bool {
    if comp_id != "war_ended" {
        return false;
    }
    if let Some(winner) = winner_sect_id {
        return winner.trim().is_empty();
    }
    let oc = outcome.trim().to_ascii_lowercase();
    if VICTORY_WAR_OUTCOMES.contains(&oc.as_str()) {
        return false;
    }
    super::prose::DRAWN_WAR_OUTCOMES.contains(&oc.as_str())
}

pub(super) fn theme_of(
    comp_id: &str,
    ctx: &crate::text::prose::ProseFilterContext,
    slots: &sim_core::OrdMap<String, String>,
) -> &'static str {
    let slot = |k: &str| slots.get(k).map(String::as_str).unwrap_or("");
    match comp_id {
        "arc_stage" | "arc_climax" => match slot("family_id") {
            "blood_vendetta" | "mentor_betrayal" | "prodigy_rivalry" => "martial",
            "forbidden_bond" => "bond",
            "relic_scramble" => "craft",
            "hermit_inheritance" => "cultivation",
            "sect_schism" | "fallen_sect_revival" => "sect",
            _ => "general",
        },
        "arc_fallback" | "trait_shift" | "trait_drift" => "general",
        "coloc_duel" | "duel_win" | "duel_spar" | "duel_lethal" | "tick_duel_kill"
        | "coloc_betrayal" | "betrayal" | "war_declared" | "war_ended" | "sect_war"
        | "sect_war_battle" => "martial",
        "coloc_bond" | "bond_formed" => {
            let bk = if ctx.outcome.is_empty() {
                slot("tie_kind")
            } else {
                ctx.outcome.as_str()
            };
            match bk {
                "friend" | "friendship" | "reconcile" | "reconciliation" => "social",
                _ => "bond",
            }
        }
        "tie_end" => "bond",
        "lineage_founded" | "great_power_shift" | "sect_shattered" | "sect_schism"
        | "sect_succession" => "sect",
        "dynamic_era_shift" | "ht_ascended" | "ht_fallen" => "era",
        "ruin_formed" | "ruin_deepened" => "ruin",
        "artifact_chronicle" => {
            if ctx.outcome == "looted" {
                "martial"
            } else {
                "craft"
            }
        }
        "npc_event" => {
            if SETBACK_OUTCOMES.contains(&ctx.outcome.as_str()) {
                "setback"
            } else {
                "general"
            }
        }
        "milestone_intent" => kind_theme(&ctx.kind),
        "milestone_outcome" | "milestone_complete" => {
            let oc = ctx.outcome.as_str();
            if SETBACK_OUTCOMES.contains(&oc) {
                return "setback";
            }
            let by_oc = kind_theme(oc);
            if by_oc != "general" {
                by_oc
            } else {
                kind_theme(&ctx.kind)
            }
        }
        "memory_entry" => {
            let mk = if slot("mem_kind").is_empty() {
                ctx.kind.as_str()
            } else {
                slot("mem_kind")
            };
            if mk == "sought_protege" {
                "setback"
            } else {
                kind_theme(mk)
            }
        }
        _ => "general",
    }
}

fn kind_theme(kind: &str) -> &'static str {
    match kind {
        "betrayal" | "duel_win" | "duel_loss" | "duel_defeat" | "tribulation_scar"
        | "avenged_kin" | "avenge_fallen_kin" | "great_war" | "death_duel" => "martial",
        "bond_formed" | "dao_lu_bond" | "bereavement" | "widowed" | "spouse_died"
        | "took_protege" | "take_protege" => "bond",
        "forged_art"
        | "forged_relic"
        | "relic_claim"
        | "grand_concoction"
        | "alchemy_grand_concoction"
        | "cauldron_ruined"
        | "alchemy_setback"
        | "forge_signature_art_or_relic" => "craft",
        "seclusion_insight"
        | "seclusion_trial"
        | "seclusion_breakthrough"
        | "enlightened"
        | "realm_breakthrough"
        | "ruin_pilgrimage"
        | "pilgrimage_insight"
        | "holy_pilgrimage"
        | "pilgrimage_holy_peak" => "cultivation",
        "sect_fall"
        | "founded_clan"
        | "found_branch_clan"
        | "usurped_elder"
        | "usurp_elder_seat"
        | "prestige_gain"
        | "claimed_elder_seat"
        | "claim_sect_elder_seat"
        | "sect_join"
        | "sect_defect"
        | "demoted" => "sect",
        _ => "general",
    }
}

pub(super) fn opening_theme(theme: &str) -> &str {
    match theme {
        "social" => "bond",
        "setback" => "general",
        t => t,
    }
}

/// Locale-matched fallback placeholder when `defaults[def_key]` is absent or empty.
pub(super) fn default_slot_fallback(locale: sim_data::Locale, def_key: &str) -> &'static str {
    let [en, vi, zh] = match def_key {
        "unknown_actor" => ["a wandering cultivator", "một vị tán tu", "一位散修"],
        "unknown_target" => ["a rival cultivator", "một vị đối thủ", "一位对手"],
        "unknown_companion" => ["a fellow cultivator", "một vị đạo hữu", "一位道友"],
        "unknown_relic" => ["an ancient relic", "một kiện cổ bảo", "一件古宝"],
        "unknown_lineage" => ["a rising lineage", "một mạch đạo thống", "一脉道统"],
        "unknown_sect" => ["a neighboring sect", "một phương tông môn", "一方宗门"],
        "unknown_place" => [
            "a remote mountain valley",
            "một vùng sơn cốc xa xôi",
            "一处远山幽谷",
        ],
        "unknown_title" => ["an unspoken vow", "một lời thề chưa dứt", "一诺未了"],
        "unknown_era" => ["a turning age", "một kỷ nguyên mới", "一个新纪元"],
        "unknown_trait" => ["hardened resolve", "ý chí kiên định", "坚定意志"],
        _ => ["", "", ""],
    };
    match locale {
        sim_data::Locale::Vi => vi,
        sim_data::Locale::ZhCn => zh,
        sim_data::Locale::En => en,
    }
}

/// Normalizes a raw realm slug or numeric realm index (`0..=4`) into its canonical realm ID.
pub(super) fn normalize_realm_id(raw: &str) -> &'static str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "0" | "luyen_khi" | "qi_refining" => "luyen_khi",
        "1" | "truc_co" | "foundation" | "foundation_establishment" => "truc_co",
        "2" | "ket_dan" | "core_formation" => "ket_dan",
        "3" | "nguyen_anh" | "nascent_soul" => "nguyen_anh",
        "4" | "hoa_than" | "deity_transformation" | "soul_formation" | "spirit_transformation" => {
            "hoa_than"
        }
        _ => "",
    }
}

/// Locale-matched fallback label for a canonical realm ID when `records.realms` is absent.
pub(super) fn default_realm_label(locale: sim_data::Locale, realm_id: &str) -> &'static str {
    let [en, vi, zh] = match realm_id {
        "luyen_khi" => ["Qi Refining", "Luyện Khí", "炼气"],
        "truc_co" => ["Foundation Establishment", "Trúc Cơ", "筑基"],
        "ket_dan" => ["Core Formation", "Kết Đan", "结丹"],
        "nguyen_anh" => ["Nascent Soul", "Nguyên Anh", "元婴"],
        "hoa_than" => ["Deity Transformation", "Hóa Thần", "化神"],
        _ => ["", "", ""],
    };
    match locale {
        sim_data::Locale::Vi => vi,
        sim_data::Locale::ZhCn => zh,
        sim_data::Locale::En => en,
    }
}

/// Fills missing or empty entity slots from `records.realms`, `{title} -> lineage`, and
/// `records.defaults` after Step B (`pseudo_transform`) so dynamic/default placeholders are
/// substituted in Step C (`prose_composer.gd:1217, 1851, 2106-2114`).
pub(super) fn fill_default_slots(
    ov: &sim_data::L10nOverlay,
    comp_id: &str,
    ctx: &super::prose::ProseFilterContext,
    tpl: &str,
    slots: &mut sim_core::OrdMap<String, String>,
) {
    let records = ov.entries.get("records");
    if tpl.contains("{realm}") {
        let existing = slots.get("realm").map(|v| v.trim()).unwrap_or("");
        let raw_realm = if existing.is_empty() {
            slots
                .get("realm_id")
                .filter(|v| !v.trim().is_empty())
                .or_else(|| slots.get("realm_index").filter(|v| !v.trim().is_empty()))
                .map(String::as_str)
                .unwrap_or("")
        } else {
            existing
        };
        let rid = normalize_realm_id(raw_realm);
        if !rid.is_empty() {
            let label = records
                .and_then(|r| r.get("realms"))
                .and_then(|m| m.get(rid))
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| default_realm_label(ov.resolved, rid));
            if !label.is_empty() {
                slots.insert("realm".to_owned(), label.to_owned());
            }
        }
    }
    if tpl.contains("{era}") {
        let raw_era = slots
            .get("archetype")
            .filter(|v| !v.trim().is_empty())
            .or_else(|| slots.get("era_id").filter(|v| !v.trim().is_empty()))
            .or_else(|| slots.get("era").filter(|v| !v.trim().is_empty()))
            .map(String::as_str)
            .unwrap_or(ctx.kind.as_str());
        let era_key = raw_era.trim().to_ascii_lowercase();
        if !era_key.is_empty()
            && let Some(label) = records
                .and_then(|r| r.get("eras"))
                .and_then(|m| m.get(era_key.as_str()))
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
        {
            slots.insert("era".to_owned(), label.to_owned());
        }
    }
    if tpl.contains("{title}")
        && slots.get("title").is_none_or(|v| v.trim().is_empty())
        && let Some(lineage) = slots
            .get("lineage")
            .filter(|v| !v.trim().is_empty())
            .cloned()
    {
        slots.insert("title".to_owned(), lineage);
    }
    let defaults = records
        .and_then(|r| r.get("defaults"))
        .and_then(sim_data::DataVal::as_map);
    let target_def_key = if super::prose_cause_select::is_positive_target_event(comp_id, slots, ctx)
    {
        "unknown_companion"
    } else {
        "unknown_target"
    };
    for (slot_key, def_key) in [
        ("actor", "unknown_actor"),
        ("target", target_def_key),
        ("companion", "unknown_companion"),
        ("item", "unknown_relic"),
        ("lineage", "unknown_lineage"),
        ("sect", "unknown_sect"),
        ("other_sect", "unknown_sect"),
        ("place", "unknown_place"),
        ("title", "unknown_title"),
        ("era", "unknown_era"),
        ("new_trait", "unknown_trait"),
    ] {
        let need = slots.get(slot_key).is_none_or(|v| v.trim().is_empty())
            && tpl.contains(&format!("{{{slot_key}}}"));
        if need {
            let val = defaults
                .and_then(|d| d.get(def_key))
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| default_slot_fallback(ov.resolved, def_key));
            slots.insert(slot_key.to_owned(), val.to_owned());
        }
    }
}

/// Strips unfilled `{token}`s and repairs spacing/punctuation (`prose_composer.gd:4114-4195`).
/// When `is_pseudo` is `true`, strips `{token}`s and normalizes spacing/punctuation while
/// skipping English grammar rewrites, first-letter capitalization, and trailing period insertion.
pub(super) fn sanitize_with_mode(text: &str, is_pseudo: bool) -> String {
    let mut s = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(open) = rest.find('{') {
        s.push_str(&rest[..open]);
        rest = match rest[open..].find('}') {
            Some(close) => &rest[open + close + 1..],
            None => &rest[open + 1..],
        };
    }
    s.push_str(rest);
    let mut s = s.split_whitespace().collect::<Vec<_>>().join(" ");
    for (from, to) in [
        (" ,", ","),
        (" .", "."),
        (" ;", ";"),
        (" :", ":"),
        (" !", "!"),
        (" ?", "?"),
        (" )", ")"),
        ("( ", "("),
        ("()", ""),
        (", ,", ","),
        (",,", ","),
        ("; ;", ";"),
        (";;", ";"),
        (",.", "."),
        (";.", "."),
        (":.", "."),
        ("— .", "."),
        ("—.", "."),
        ("—,", ","),
        (", —", " —"),
        ("..", "."),
        ("  ", " "),
    ] {
        while s.contains(from) {
            s = s.replace(from, to);
        }
    }
    let trimmed = s
        .trim_start_matches([' ', ',', ';', ':', '—', '-'])
        .trim_end();
    if trimmed.is_empty() {
        return String::new();
    }
    if is_pseudo {
        return trimmed.to_owned();
    }
    let mut repaired = trimmed.to_owned();
    for (from, to) in [
        ("of Ruined Abode", "of the Ruined Abode"),
        ("at Ruined Abode", "at the Ruined Abode"),
        ("near Ruined Abode", "near the Ruined Abode"),
        ("within Ruined Abode", "within the Ruined Abode"),
        ("outside Ruined Abode", "outside the Ruined Abode"),
        ("in Ruined Abode", "in the Ruined Abode"),
        ("beside Ruined Abode", "beside the Ruined Abode"),
        ("for their own", "as their own"),
    ] {
        if repaired.contains(from) {
            repaired = repaired.replace(from, to);
        }
    }
    let mut out = super::prose_overlay::uppercase_first(&repaired);
    if !out.ends_with(['.', '!', '?', '。', '！', '？']) {
        out.push('.');
    }
    out
}

/// True when `text` already contains a `"leaving "` or `"để lại "` participle clause (`prose_composer.gd:1165`).
pub(super) fn has_participle_leaving(text: &str) -> bool {
    if text.is_empty() {
        return false;
    }
    let low = text.to_lowercase();
    low.contains("leaving ") || low.contains("để lại ")
}

/// Detects a fronted participial, prepositional, or subordinate clause at the start of an EN or VI
/// core template (`prose_composer.gd:3340`, `RC2A-P2-05`) so `ProseComposer` emits at most one
/// fronted clause.
pub(super) fn core_has_fronted_clause(core_tpl: &str) -> bool {
    let s = core_tpl.trim().to_lowercase();
    let Some(comma_pos) = s.find(',') else {
        return false;
    };
    if comma_pos == 0 || s[..comma_pos].chars().count() > 96 {
        return false;
    }
    let prefix = s[..comma_pos].trim();
    let Some(w0) = prefix.split_whitespace().next() else {
        return false;
    };
    const FRONTED_LEADS: &[&str] = &[
        "after",
        "when",
        "while",
        "before",
        "once",
        "since",
        "until",
        "beaten",
        "defeated",
        "battered",
        "exhausted",
        "bled",
        "broken",
        "crushed",
        "driven",
        "outmatched",
        "outnumbered",
        "forced",
        "stunned",
        "shaken",
        "scarred",
        "wounded",
        "cornered",
        "humiliated",
        "following",
        "bearing",
        "facing",
        "having",
        "seeing",
        "hearing",
        "watching",
        "amid",
        "amidst",
        "beside",
        "beyond",
        "behind",
        "beneath",
        "with",
        "without",
        "despite",
        "unable",
        "refusing",
        "rejecting",
        "proclaiming",
        "divided",
        "abandoned",
        "besieged",
        "turning",
        "honoring",
        "emerging",
    ];
    const VI_FRONTED_LEADS: &[&str] = &[
        "khi ",
        "sau ",
        "trước ",
        "bị ",
        "giữa ",
        "với ",
        "nhằm ",
        "khước từ ",
        "từ chối ",
        "không còn ",
        "không thể ",
        "bất đồng ",
        "gạt bỏ ",
        "nghi vấn ",
        "công khai ",
        "dứt khoát ",
        "tuyên cáo ",
        "quyết không ",
        "thề ",
        "tự nhận ",
        "lấy cớ ",
        "cáo buộc ",
        "thất thế ",
        "mỏi mệt ",
        "kiệt quệ ",
        "thất bại ",
        "tuân theo ",
        "bước vào ",
        "toàn thắng ",
        "chưa có ",
        "mở ra ",
        "dưới ",
    ];
    FRONTED_LEADS.contains(&w0)
        || (w0.len() >= 5 && w0.ends_with("ing") && !prefix.contains("{actor}"))
        || VI_FRONTED_LEADS.iter().any(|lead| prefix.starts_with(lead))
}

/// Mood bank overriding the theme's codas, or `""` (`prose_composer.gd:2352-2390`).
pub(super) fn mood_of(
    comp_id: &str,
    theme: &str,
    slots: &sim_core::OrdMap<String, String>,
    ctx: &super::prose::ProseFilterContext,
) -> &'static str {
    let winner = slots
        .get("winner_sect_id")
        .map(String::as_str)
        .or(ctx.winner_sect_id.as_deref());
    if is_drawn_war_outcome(comp_id, &ctx.outcome, winner) {
        return "stalemate";
    }
    let trait_id = slots.get("trait_id").map(String::as_str).unwrap_or("");
    let introverted = INTROVERTED_TRAITS.contains(&trait_id) && !MACRO_COMP_IDS.contains(&comp_id);
    let lethal = ctx.lethal
        || super::prose_core_select::slot_truthy(slots, "lethal")
        || matches!(
            ctx.outcome.as_str(),
            "lethal" | "actor_died" | "death" | "slain"
        )
        || matches!(comp_id, "duel_lethal" | "tick_duel_kill");
    let mem_kind = slots
        .get("mem_kind")
        .map(String::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(&ctx.kind);
    let is_survival_or_victory = (comp_id == "memory_entry"
        && super::prose::is_non_bereavement_kind(mem_kind))
        || (matches!(comp_id, "milestone_outcome" | "milestone_complete")
            && super::prose::is_non_bereavement_kind(&ctx.outcome))
        || (matches!(
            comp_id,
            "milestone_intent" | "milestone_outcome" | "milestone_complete"
        ) && ctx.outcome.is_empty()
            && super::prose::is_non_bereavement_kind(&ctx.kind));
    if is_survival_or_victory && !lethal {
        return if introverted { "guarded" } else { "" };
    }
    if comp_id == "memory_entry"
        && !lethal
        && matches!(
            mem_kind,
            "duel_loss" | "duel_defeat" | "betrayal" | "mentor_betrayal"
        )
    {
        return "setback";
    }
    if matches!(comp_id, "coloc_betrayal" | "betrayal") && !lethal {
        return "setback";
    }
    if lethal
        || ctx.outcome == "annihilation"
        || ctx.is_mourning
        || (comp_id == "great_power_shift"
            && matches!(
                ctx.kind.as_str(),
                "sect_shattered" | "sect_fall" | "sect_dissolution"
            ))
        || (comp_id == "sect_succession" && ctx.kind == "sect_dissolution")
        || (comp_id == "memory_entry"
            && matches!(
                mem_kind,
                "death" | "death_duel" | "sect_fall" | "sect_shattered"
            ))
        || matches!(
            comp_id,
            "duel_lethal"
                | "tick_duel_kill"
                | "ruin_formed"
                | "sect_shattered"
                | "ht_fallen"
                | "tie_end"
        )
    {
        return "somber";
    }
    if theme == "setback"
        || SETBACK_KINDS.contains(&ctx.outcome.as_str())
        || ctx.non_fatal_betrayal
        || (ctx.kind == "betrayal" && !lethal)
    {
        "setback"
    } else if introverted {
        "guarded"
    } else {
        ""
    }
}
