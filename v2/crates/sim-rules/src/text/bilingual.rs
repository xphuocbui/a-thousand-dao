//! Bilingual (Vietnamese & English) deterministic prose composer and
//! `npc_dialogue_lines.json` dialogue renderer.
//!
//! Zero external RNG draws: every clause pick derives strictly from FNV-1a
//! [`keyed_index`]. Vietnamese strings are authored natively with diacritics and
//! English strings are authored natively in English (never copied across locales).

use sim_core::OrdMap;
use sim_data::{GameData, NpcDialogueLinesDef};

pub use super::bilingual_address::{
    AddressForms, AddressInput, address_row, resolve_address, resolve_address_forms,
    resolve_address_forms_with_mode_gd,
};
use super::bilingual_address::{
    flags_allow, matches_or_any, pick_regional_rumour, resolve_address_forms_with_mode_lang,
};
use super::bilingual_compose::{Lang, compose_reply_en, compose_reply_vi, tidy_line_with_mode};
pub use super::bilingual_overlay::{
    DIALOGUE_DOMAIN, DialogueOverlayMeta, DialogueOverlays, dialogue_table_from_overlay,
};
use super::prose::{ProseComposer, keyed_index};
use super::tier2::{
    DEFAULT_PSEUDO_EXPANSION_PCT, PSEUDO_LOCALE, pseudo_transform, substitute_tokens,
};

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
    /// Speaker internal sect key (`sect.key`, e.g. `"tuyet_van_tong"`) used for `sect_keys` /
    /// `regional_rumours` matching; player-facing `{sect}` text comes strictly from
    /// [`DialogueExtras::speaker_sect_name`] (or localized default token when empty).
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

/// Resolves speaker tone from `npc_dialogue_lines.json["tone_by_trait"]` in canonical
/// `traits.json["personality"]` catalogue order (`IC-W15-M1-01`, invariant to caller slice order
/// and input map order).
#[must_use]
pub fn resolve_dialogue_tone(dl: &NpcDialogueLinesDef, traits: &[String]) -> String {
    let held: Vec<String> = traits
        .iter()
        .map(|raw| raw.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty())
        .collect();
    for &trait_key in sim_data::l10n::CANONICAL_PERSONALITY_ORDER {
        if let Some(tone) = dl.tone_by_trait.get(trait_key)
            && !tone.is_empty()
            && held.iter().any(|h| h == trait_key)
        {
            return tone.clone();
        }
    }
    for (trait_key, tone) in dl.tone_by_trait.iter() {
        if !tone.is_empty() && held.iter().any(|h| h == trait_key) {
            return tone.clone();
        }
    }
    "courteous".to_owned()
}

/// One person the listener is tied to, as `bond_lines` gossip needs it.
#[derive(Debug, Clone, Copy)]
pub struct ListenerTie<'a> {
    /// The tied person's `cast_key`.
    pub cast_key: &'a str,
    /// Tie kinds between the listener and that person.
    pub kinds: &'a [String],
    /// That person's display name, for `{target}`.
    pub name: &'a str,
}

/// Optional dynamic token values, listener facts and filters for [`render_dialogue_localized`].
#[derive(Debug, Default, Clone)]
pub struct DialogueExtras<'a> {
    /// The person being talked about (e.g. `verb == "about"`): only `bond_lines` about them may play.
    pub target_cast_key: &'a str,
    /// Speaker's living spouse `cast_key` for `{result}_married:{spouse_cast_key}` person lines
    /// (kept distinct from `target_cast_key` so bond gossip is never conflated with marriage).
    pub spouse_cast_key: Option<String>,
    /// Everyone the listener is tied to. When empty, `target_cast_key` with the request's
    /// `bond_ties` stands in for one tie.
    pub listener_ties: &'a [ListenerTie<'a>],
    /// Listener gender (`"male"` / `"female"`).
    pub listener_gender: &'a str,
    /// Whether speaker and listener share a sect.
    pub same_sect: bool,
    /// Speaker age in years.
    pub speaker_age: f64,
    /// Listener age in years.
    pub listener_age: f64,
    /// Whether the speaker looks young.
    pub speaker_looks_young: bool,
    /// Stories already finished; their rumours no longer circulate.
    pub closed_story_ids: &'a [String],
    /// Speaker display sect name substituted into `{sect}` (localized default token when empty).
    pub speaker_sect_name: &'a str,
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

/// Renders a reply from the Vietnamese tables alone. The English text is then composed, not authored;
/// callers holding [`DialogueOverlays`] should use [`render_dialogue_localized`].
#[must_use]
pub fn render_dialogue_bilingual(
    dl: &NpcDialogueLinesDef,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    render_dialogue_with_overlay(dl, None, None, &DialogueExtras::default(), req, locale)
}

/// Renders a reply in `locale` from the authored Vietnamese, English and Chinese tables.
#[must_use]
pub fn render_dialogue_localized(
    dl_vi: &NpcDialogueLinesDef,
    overlays: &DialogueOverlays,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    render_dialogue_localized_gd(dl_vi, overlays, extras, req, locale, None)
}

/// Like [`render_dialogue_localized`], forwarding optional `gd` to address-form resolution so
/// high-realm self-address (`bản tọa`) resolves dynamically from `gd.realms` (`nguyen_anh`).
#[must_use]
pub fn render_dialogue_localized_gd(
    dl_vi: &NpcDialogueLinesDef,
    overlays: &DialogueOverlays,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    locale: &str,
    gd: Option<&GameData>,
) -> RenderedDialogue {
    let tables = DialogueTables {
        dl_vi,
        dl_en: overlays.en.as_ref(),
        dl_zh: overlays.zh_cn.as_ref(),
        en_meta: &overlays.en_meta,
        zh_meta: &overlays.zh_meta,
        gd,
    };
    render_dialogue_with_meta(&tables, extras, req, locale)
}

/// Renders a localized interaction reply preferring authored `en`/`zh_CN` overlays when supplied.
/// `vi` and `en` stay strictly isolated; `zh_CN` falls back to `en` only for missing specific
/// entries (`person_lines`/`bond_lines`/`world_flag_lines`) before falling back to `zh_CN` generic lines.
#[must_use]
pub fn render_dialogue_with_overlay(
    dl_vi: &NpcDialogueLinesDef,
    dl_en: Option<&NpcDialogueLinesDef>,
    dl_zh: Option<&NpcDialogueLinesDef>,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    let empty_meta = DialogueOverlayMeta::default();
    let tables = DialogueTables {
        dl_vi,
        dl_en,
        dl_zh,
        en_meta: &empty_meta,
        zh_meta: &empty_meta,
        gd: None,
    };
    render_dialogue_with_meta(&tables, extras, req, locale)
}

struct DialogueTables<'a> {
    dl_vi: &'a NpcDialogueLinesDef,
    dl_en: Option<&'a NpcDialogueLinesDef>,
    dl_zh: Option<&'a NpcDialogueLinesDef>,
    en_meta: &'a DialogueOverlayMeta,
    zh_meta: &'a DialogueOverlayMeta,
    gd: Option<&'a GameData>,
}

fn render_dialogue_with_meta(
    tables: &DialogueTables<'_>,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    locale: &str,
) -> RenderedDialogue {
    let dl_vi = tables.dl_vi;
    let dl_en = tables.dl_en;
    let dl_zh = tables.dl_zh;
    let en_meta = tables.en_meta;
    let zh_meta = tables.zh_meta;
    let tone_src = [Some(dl_vi), dl_en, dl_zh]
        .into_iter()
        .flatten()
        .find(|t| !t.tone_by_trait.is_empty())
        .unwrap_or(dl_vi);
    let tone = resolve_dialogue_tone(tone_src, req.traits);
    let empty_meta = DialogueOverlayMeta::default();
    let vi = render_from_table(
        dl_vi,
        extras,
        req,
        &tone,
        RenderOpts::new(Lang::Vi, &empty_meta, true, false, tables.gd),
    );
    let (text_vi, vi_source_tier, rumour_vi) = match vi {
        Some(r) => (r.text, r.source_tier, r.rumour),
        None => {
            let rumour = if tells_rumour(req.verb) && req.result == "accept" {
                pick_regional_rumour(dl_vi, req, extras).unwrap_or_default()
            } else {
                String::new()
            };
            (
                compose_reply_vi(req, &rumour),
                "composer".to_owned(),
                rumour,
            )
        }
    };
    let fallback_line =
        |meta: &DialogueOverlayMeta, lang: Lang, default_tpl: &str, is_pseudo: bool| {
            let raw_tpl = if meta.fallback_empty.is_empty() {
                default_tpl
            } else {
                meta.fallback_empty.as_str()
            };
            let tpl = if is_pseudo {
                pseudo_transform(raw_tpl, DEFAULT_PSEUDO_EXPANSION_PCT)
            } else {
                raw_tpl.to_owned()
            };
            let mut t = OrdMap::new();
            t.insert("npc".to_owned(), lang.name_or_default(req).to_owned());
            substitute_tokens(&tpl, &t)
        };
    let try_render = |tbl: Option<&NpcDialogueLinesDef>, lang, meta, allow_generic, is_pseudo| {
        tbl.and_then(|t| {
            render_from_table(
                t,
                extras,
                req,
                &tone,
                RenderOpts::new(lang, meta, allow_generic, is_pseudo, tables.gd),
            )
        })
    };
    let (text_en, en_source_tier) = match try_render(dl_en, Lang::En, en_meta, true, false) {
        Some(r) => (r.text, r.source_tier),
        None if dl_en.is_some() => (
            fallback_line(en_meta, Lang::En, "{npc} gives a quiet nod.", false),
            "composer".to_owned(),
        ),
        None => (
            compose_reply_en(req, &tone, !rumour_vi.is_empty()),
            "composer".to_owned(),
        ),
    };
    let loc_trimmed = locale.trim();
    let loc_low = loc_trimmed.to_ascii_lowercase();
    let (text, source_tier) = if loc_trimmed == PSEUDO_LOCALE {
        let pseudo_text = match dl_en {
            Some(_) => try_render(dl_en, Lang::En, en_meta, true, true).map_or_else(
                || fallback_line(en_meta, Lang::En, "{npc} gives a quiet nod.", true),
                |r| r.text,
            ),
            None => pseudo_transform(&text_en, DEFAULT_PSEUDO_EXPANSION_PCT),
        };
        (pseudo_text, en_source_tier)
    } else if loc_low.starts_with("vi") {
        (text_vi.clone(), vi_source_tier)
    } else if loc_low.starts_with("zh") {
        try_render(dl_zh, Lang::Zh, zh_meta, false, false)
            .or_else(|| try_render(dl_en, Lang::En, en_meta, false, false))
            .or_else(|| try_render(dl_zh, Lang::Zh, zh_meta, true, false))
            .map_or_else(
                || (text_en.clone(), en_source_tier),
                |r| (r.text, r.source_tier),
            )
    } else {
        (text_en.clone(), en_source_tier)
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

fn tells_rumour(verb: &str) -> bool {
    matches!(verb, "news" | "drink_with" | "drink_rumour")
}

struct TableReply {
    text: String,
    source_tier: String,
    rumour: String,
}

struct RenderOpts<'a> {
    lang: Lang,
    meta: &'a DialogueOverlayMeta,
    allow_generic: bool,
    is_pseudo: bool,
    gd: Option<&'a GameData>,
}

impl<'a> RenderOpts<'a> {
    const fn new(
        lang: Lang,
        meta: &'a DialogueOverlayMeta,
        allow_generic: bool,
        is_pseudo: bool,
        gd: Option<&'a GameData>,
    ) -> Self {
        Self {
            lang,
            meta,
            allow_generic,
            is_pseudo,
            gd,
        }
    }
}

fn render_from_table(
    table: &NpcDialogueLinesDef,
    extras: &DialogueExtras<'_>,
    req: &DialogueRenderReq<'_>,
    tone: &str,
    opts: RenderOpts<'_>,
) -> Option<TableReply> {
    let RenderOpts {
        lang,
        meta,
        allow_generic,
        is_pseudo,
        gd,
    } = opts;
    let rumour_opt = if tells_rumour(req.verb) && req.result == "accept" {
        pick_regional_rumour(table, req, extras)
    } else {
        None
    };
    let line = pick_template(
        table,
        req,
        tone,
        extras,
        rumour_opt.is_none(),
        allow_generic,
    )?;
    let rumour = if let Some(r) = rumour_opt {
        r
    } else if line.template.contains("{rumour}") && req.result == "accept" {
        pick_regional_rumour(table, req, extras).unwrap_or_default()
    } else {
        String::new()
    };
    let addr_input = AddressInput {
        band: req.band,
        seniority: req.seniority,
        tone,
        bond_ties: req.bond_ties,
        same_sect: extras.same_sect,
        speaker_gender: req.gender,
        listener_gender: extras.listener_gender,
        speaker_age: extras.speaker_age,
        listener_age: extras.listener_age,
        speaker_realm: req.realm_index,
        speaker_looks_young: extras.speaker_looks_young,
    };
    let mut forms =
        resolve_address_forms_with_mode_lang(table, &addr_input, &meta.address_mode, gd, lang);
    // Pre-bond `dao_lu` senior softening (`dialogue_voice.gd:364-396`); works pre- and post-pin.
    let pre_dao_lu_ties: Vec<String>;
    let effective_bond_row = if req.verb == "dao_lu" && forms.row == "dao_lu" {
        pre_dao_lu_ties = req
            .bond_ties
            .iter()
            .filter(|t| t.as_str() != "dao_lu")
            .cloned()
            .collect();
        address_row(&AddressInput {
            bond_ties: &pre_dao_lu_ties,
            ..addr_input
        })
    } else {
        forms.row.as_str()
    };
    let soften_senior_dao_lu = req.verb == "dao_lu"
        && effective_bond_row == "senior"
        && (req.result == "accept"
            || (req.result == "refuse"
                && (matches!(req.band, "friendly" | "close") || extras.speaker_looks_young)));
    if soften_senior_dao_lu {
        let peer_row = table.address_table.get("peer");
        let vocative_mode = meta.address_mode == "vocative_en"
            || (meta.address_mode.is_empty()
                && peer_row.is_some_and(|e| e.keys().any(|k| k.starts_with("vocative"))));
        let peer_default = match lang {
            Lang::Zh => "道友",
            Lang::Vi => "đạo hữu",
            Lang::En => "Đạo hữu",
        };
        if vocative_mode {
            let p_voc = peer_row
                .and_then(|e| e.get("vocative"))
                .filter(|s| !s.is_empty())
                .map_or(peer_default, String::as_str);
            forms.vocative = p_voc.to_owned();
            forms.vocative_lead = format!("{p_voc}, ");
        } else {
            let p_you = peer_row
                .and_then(|e| e.get("you"))
                .filter(|s| !s.is_empty())
                .map_or(peer_default, String::as_str);
            let s_me_default = match lang {
                Lang::Zh => "我",
                Lang::En => "I",
                Lang::Vi => "ta",
            };
            let s_me = table
                .address_table
                .get("senior")
                .and_then(|e| e.get("self"))
                .filter(|s| !s.is_empty())
                .map_or(s_me_default, String::as_str);
            forms.you = p_you.to_owned();
            forms.me = s_me.to_owned();
            forms.vocative = p_you.to_owned();
            forms.vocative_lead = format!("{}, ", super::prose_overlay::uppercase_first(p_you));
        }
    }
    let tokens = build_tokens(req, extras, &forms, line.target_name, &rumour, lang, meta);
    let text = if is_pseudo {
        let pseudo_tpl = pseudo_transform(line.template, DEFAULT_PSEUDO_EXPANSION_PCT);
        tidy_line_with_mode(&substitute_tokens(&pseudo_tpl, &tokens), true)
    } else {
        tidy_line_with_mode(&substitute_tokens(line.template, &tokens), false)
    };
    Some(TableReply {
        text,
        source_tier: line.source_tier.to_owned(),
        rumour,
    })
}

fn build_tokens(
    req: &DialogueRenderReq<'_>,
    extras: &DialogueExtras<'_>,
    forms: &AddressForms,
    target_name: &str,
    rumour: &str,
    lang: Lang,
    meta: &DialogueOverlayMeta,
) -> OrdMap<String, String> {
    let target = if req.param_text.is_empty() {
        target_name
    } else {
        req.param_text
    };
    let sect_display = extras.speaker_sect_name.trim();
    let mut t = OrdMap::new();
    for (key, value) in [
        ("npc", req.npc_name),
        ("player", req.player_name),
        ("place", req.place_name),
        ("sect", sect_display),
        ("rumour", rumour),
        ("target", target),
        ("amount", req.param_text),
        ("item", extras.item_name),
        ("history", extras.history_text),
        ("lesson", extras.lesson_text),
        ("spouse", extras.spouse_name),
        ("late_spouse", extras.late_spouse_name),
    ] {
        let value = if value.trim().is_empty() {
            meta.default_tokens
                .get(key)
                .map(String::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| lang.default_token(key))
        } else {
            value
        };
        t.insert(key.to_owned(), value.to_owned());
    }
    for (key, value) in [
        ("realm", lang.realm_label(req.realm_index)),
        ("you", forms.you.as_str()),
        ("self", forms.me.as_str()),
        ("vocative", forms.vocative.as_str()),
        ("vocative_lead", forms.vocative_lead.as_str()),
    ] {
        t.insert(key.to_owned(), value.to_owned());
    }
    t
}

struct PickedLine<'a> {
    template: &'a str,
    source_tier: &'static str,
    target_name: &'a str,
}

/// Picks the authored line for the exact `(verb, result)`. Another result's lines never stand in: an
/// "accept" line under a refusal says the opposite of what happened.
fn pick_template<'a>(
    dl: &'a NpcDialogueLinesDef,
    req: &DialogueRenderReq<'a>,
    tone: &str,
    extras: &DialogueExtras<'a>,
    rumour_empty: bool,
    allow_generic: bool,
) -> Option<PickedLine<'a>> {
    let seed_nfc = sim_core::text_norm::to_nfc(req.seed_key);
    let salt = format!("dlg:{seed_nfc}:{}:{}:{tone}", req.verb, req.result);
    let is_player_spouse = req.bond_ties.iter().any(|t| t == "dao_lu");
    let has_spouse = !is_player_spouse && !extras.spouse_name.is_empty();
    let has_late = !is_player_spouse && !extras.late_spouse_name.is_empty();
    let spouse_mode = if is_player_spouse {
        ""
    } else if has_spouse {
        "married"
    } else if has_late {
        "widowed"
    } else {
        ""
    };
    let allow_spouse_greet = req.verb == "greet"
        && req.result == "accept"
        && matches!(req.band, "warm" | "friendly" | "neutral")
        && !spouse_mode.is_empty();
    let use_spouse_greet = allow_spouse_greet
        && keyed_index(&format!("spouse_slot|{seed_nfc}|{}", req.verb), 20).is_some_and(|n| n < 7);
    // A line naming a spouse needs one to name.
    let choose = |pool: &'a [String], key: &str| -> Option<&'a str> {
        let usable: Vec<&'a str> = pool
            .iter()
            .map(String::as_str)
            .filter(|l| {
                !l.trim().is_empty()
                    && (has_spouse || !l.contains("{spouse}"))
                    && (has_late || !l.contains("{late_spouse}"))
            })
            .collect();
        keyed_index(key, usable.len()).map(|i| usable[i])
    };

    let spouse_ck = extras.spouse_cast_key.as_deref().unwrap_or("");
    // 1. Authored per-person lines (trying spouse/widowed buckets before plain `result`).
    let person_pick = if !req.cast_key.is_empty()
        && let Some(p_verb) = dl
            .person_lines
            .get(req.cast_key)
            .and_then(|by_verb| by_verb.get(req.verb))
    {
        let mut keys: Vec<String> = Vec::new();
        if spouse_mode == "married" && !spouse_ck.is_empty() {
            keys.push(format!("{}_married:{spouse_ck}", req.result));
        }
        if spouse_mode == "widowed" && (req.verb != "greet" || req.result != "accept") {
            keys.push(format!("{}_widowed", req.result));
        }
        if use_spouse_greet {
            keys.push(format!("accept_{spouse_mode}"));
        }
        keys.push(req.result.to_owned());
        keys.into_iter().find_map(|k| {
            let pool = p_verb.get(&k)?;
            let template = choose(pool, &format!("{salt}:person:{k}"))?;
            Some(PickedLine {
                template,
                source_tier: "person_lines",
                target_name: "",
            })
        })
    } else {
        None
    };

    // 50% `react_slot` coin flip on greet/news `accept` (`dialogue_voice.gd:462-498`).
    let (try_bond, try_world) = if req.result == "accept" {
        if req.verb == "greet" {
            let allow_reactive = person_pick.is_none()
                || keyed_index(&format!("react_slot|{seed_nfc}|{}", req.verb), 2) == Some(1);
            (allow_reactive, allow_reactive)
        } else if req.verb == "about" && person_pick.is_none() {
            (!extras.target_cast_key.is_empty(), false)
        } else if req.verb == "news" && rumour_empty {
            let allow_w = person_pick.is_none()
                || keyed_index(&format!("react_slot|{seed_nfc}|{}", req.verb), 2) == Some(1);
            (false, allow_w)
        } else {
            (false, false)
        }
    } else {
        (false, false)
    };

    // 2. Gossip about someone the listener is tied to, never about the speaker.
    if try_bond {
        let mut gossip: Vec<(&'a str, &'a str)> = Vec::new();
        for b in &dl.bond_lines {
            let target = b.target_cast_key.as_str();
            if b.text.trim().is_empty()
                || target.is_empty()
                || target == req.cast_key
                || (!extras.target_cast_key.is_empty() && target != extras.target_cast_key)
                || !matches_or_any(&b.verbs, req.verb)
                || !matches_or_any(&b.results, req.result)
                || !matches_or_any(&b.speaker_sect_keys, req.speaker_sect)
            {
                continue;
            }
            let shares = |kinds: &[String]| b.tie_kinds.iter().any(|k| kinds.contains(k));
            if extras.listener_ties.is_empty() {
                if target == extras.target_cast_key && shares(req.bond_ties) {
                    gossip.push((b.text.as_str(), ""));
                }
            } else if let Some(tie) = extras
                .listener_ties
                .iter()
                .find(|t| t.cast_key == target && shares(t.kinds))
            {
                gossip.push((b.text.as_str(), tie.name));
            }
        }
        if let Some(i) = keyed_index(&format!("{salt}:bond"), gossip.len()) {
            return Some(PickedLine {
                template: gossip[i].0,
                source_tier: "bond_lines",
                target_name: gossip[i].1,
            });
        }
    }

    // 3. World-flag reactive lines, never by a speaker the line excludes.
    if try_world {
        let reactive: Vec<&'a str> = dl
            .world_flag_lines
            .iter()
            .filter(|w| {
                !w.text.trim().is_empty()
                    && !w.requires_flags.is_empty()
                    && flags_allow(&w.requires_flags, &w.forbidden_flags, req.world_flags)
                    && matches_or_any(&w.verbs, req.verb)
                    && matches_or_any(&w.results, req.result)
                    && matches_or_any(&w.tones, tone)
                    && matches_or_any(&w.sect_keys, req.speaker_sect)
                    && (w.region_ids.is_empty()
                        || req.region_id.is_some_and(|rid| w.region_ids.contains(&rid)))
                    && (req.cast_key.is_empty()
                        || !w.exclude_cast_keys.iter().any(|k| k == req.cast_key))
            })
            .map(|w| w.text.as_str())
            .collect();
        if let Some(i) = keyed_index(&format!("{salt}:wfl"), reactive.len()) {
            return Some(PickedLine {
                template: reactive[i],
                source_tier: "world_flag_lines",
                target_name: "",
            });
        }
    }

    if let Some(picked) = person_pick {
        return Some(picked);
    }
    if !allow_generic {
        return None;
    }

    // 4. Generic verb × result × ([spouse_mode:tone, spouse_mode,] tone:band:seniority -> tone:band -> band -> generic).
    let by_style = dl.lines.get(req.verb)?.get(req.result)?;
    let sp_tone = format!("{spouse_mode}:{tone}");
    let full = format!("{tone}:{}:{}", req.band, req.seniority);
    let tone_band = format!("{tone}:{}", req.band);
    let mut style_cands: Vec<&str> = Vec::with_capacity(6);
    if use_spouse_greet {
        style_cands.push(sp_tone.as_str());
        style_cands.push(spouse_mode);
    }
    style_cands.extend([full.as_str(), tone_band.as_str(), req.band, "generic"]);
    style_cands
        .into_iter()
        .find_map(|style| choose(by_style.get(style)?, &format!("{salt}:{style}")))
        .map(|template| PickedLine {
            template,
            source_tier: "lines",
            target_name: "",
        })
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
