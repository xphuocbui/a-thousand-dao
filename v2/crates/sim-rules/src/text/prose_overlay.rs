//! Reads the live `l10n/<locale>/prose_composer.json` clause banks and assembles one sentence
//! (`prose_composer.gd:1172-1900`, without its cross-event de-duplication).
//!
//! Banks live under `records`: `grammars.{base,macro,with_place,with_sect}` plus their `_caused` forms,
//! `openings`, `codas` and `coda_leads` by theme, `loc_phrases` and `sect_phrases` by
//! `{inline, lead}`, weighted `frame_banks`, and the four `inflections_*` tables.

use sim_core::OrdMap;
use sim_data::{DataVal, L10nOverlay};

use super::prose::{
    ProseFilterContext, allowed_indices, is_non_bereavement_kind, is_private_event, keyed_index,
    pick_clause,
};
use super::prose_cause_select::{CauseResolveCtx, resolve_cause_phrase};
use super::prose_core_select::{core_from_bank_with_peer, normalize_succession_kind, strings};
use super::prose_tables::{
    COMBAT_DUEL_COMP_IDS, DECLINE_GP_SHIFT_KINDS, IMPERSONAL_MACRO_COMP_IDS, INTROVERTED_TRAITS,
    MACRO_COMP_IDS, RISE_GP_SHIFT_KINDS, RUIN_CODA_COMP_IDS, core_has_fronted_clause,
    has_participle_leaving, is_water_frame_part_excluded, mood_of, opening_theme,
    sanitize_with_mode, theme_of,
};
use super::tier2::substitute_tokens;

/// Assembles the sentence template for one event: a grammar with every clause slot filled and the
/// entity tokens (`{actor}`, `{place}`, …) still in place. `None` when the overlay has no grammars.
pub(super) fn assemble(
    ov: &L10nOverlay,
    peer_ov: Option<&L10nOverlay>,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
    peer_slots: Option<&OrdMap<String, String>>,
) -> Option<String> {
    let records = ov.entries.get("records")?;
    let peer_records = peer_ov.and_then(|p| p.entries.get("records"));
    let slot = |key: &str| slots.get(key).map(String::as_str).unwrap_or("");
    let (core, peer_core) = match slot("core") {
        "" => core_from_bank_with_peer(records, peer_records, event_id, comp_id, ctx, slots)?,
        c => (c.to_owned(), None),
    };
    let (pre_place, pre_sect) = wrap_kind(&core, "", slots, event_id, comp_id);
    let (pre_emb_place, pre_emb_sect) = item_embeds_loc(&core, "", slots, peer_slots);
    let cause = resolve_cause_phrase(
        records,
        &CauseResolveCtx {
            event_id,
            comp_id,
            ctx,
            slots,
            core_tpl: &core,
            use_place_wrap: pre_place,
            use_sect_wrap: pre_sect,
            item_embeds_place: pre_emb_place,
            item_embeds_sect: pre_emb_sect,
        },
    );
    let (raw_place, raw_sect) = if cause.is_empty() {
        (pre_place, pre_sect)
    } else {
        wrap_kind(&core, &cause, slots, event_id, comp_id)
    };
    let (emb_place, emb_sect) = item_embeds_loc(&core, &cause, slots, peer_slots);
    let (place, sect) = if emb_place || emb_sect {
        (false, false)
    } else {
        (raw_place, raw_sect)
    };
    let mut eff_ctx = ctx.clone();
    // Derive scene flags from active + peer `core` templates (`prose_composer.gd:1224-1272`).
    let core_inland = |s: &str| {
        let low = s.to_lowercase();
        low.contains("mountain gate")
            || low.contains("sơn môn")
            || low.contains("inner hall")
            || low.contains("nội điện")
            || low.contains("council hall")
            || low.contains("nghị sự")
            || low.contains("sanctum")
            || low.contains("ancestral hall")
            || low.contains("từ đường")
            || low.contains("holy peak")
            || low.contains("thánh sơn")
    };
    if matches!(
        slots.get("mem_kind").map(String::as_str),
        Some("holy_pilgrimage")
    ) || ctx.outcome == "holy_pilgrimage"
        || ctx.kind == "pilgrimage_holy_peak"
    {
        eff_ctx.sky_scene = true;
    }
    if eff_ctx.sky_scene
        || comp_id == "sect_succession"
        || core_inland(&core)
        || peer_core.as_deref().is_some_and(core_inland)
        || (slots.get("sect").is_some_and(|s| !s.is_empty()) && !core.contains("{place}"))
    {
        eff_ctx.inland_scene = true;
    }
    let is_macro = MACRO_COMP_IDS.contains(&comp_id);
    let impersonal = IMPERSONAL_MACRO_COMP_IDS.contains(&comp_id) || eff_ctx.impersonal_macro;
    let mut grammar = pick_grammar(
        records,
        event_id,
        comp_id,
        &eff_ctx,
        &GrammarNeeds {
            place,
            sect,
            caused: !cause.is_empty(),
            is_macro,
            impersonal,
        },
    )?;
    let mut core = core;
    if core_has_fronted_clause(&core) || peer_core.as_deref().is_some_and(core_has_fronted_clause) {
        let mut stripped = false;
        for fp_tok in [
            "{frame}",
            "{open}, ",
            "{open_low}, ",
            "{coda_lead}: ",
            "{inflect_cap}, ",
        ] {
            if let Some(rest) = grammar.strip_prefix(fp_tok) {
                grammar = rest.to_owned();
                stripped = true;
                break;
            }
        }
        if stripped && grammar.starts_with("{core}") {
            core = uppercase_first(&core);
        }
    }
    for semi_tok in ["; {coda}", "; {inflect}"] {
        if let Some(before) = grammar.split(semi_tok).next()
            && grammar.contains(semi_tok)
        {
            let has_dash = before.contains(" — ");
            let comma_clause = before.ends_with(", {inflect}")
                || before.ends_with(", {cause}")
                || core.contains(',');
            let suffix = &semi_tok[2..];
            let join = if comma_clause && !has_dash {
                format!(" — {suffix}")
            } else {
                format!(", {suffix}")
            };
            grammar = grammar.replace(semi_tok, &join);
        }
    }

    let theme = theme_of(comp_id, &eff_ctx, slots);
    let mood = mood_of(comp_id, theme, slots, &eff_ctx);
    let open = pick_opening(records, opening_theme(theme), event_id, comp_id, &eff_ctx);
    let peer_open =
        peer_records.map(|pr| pick_opening(pr, opening_theme(theme), event_id, comp_id, &eff_ctx));
    let coda_cat = if theme == "ruin" && !RUIN_CODA_COMP_IDS.contains(&comp_id) {
        "general"
    } else {
        theme
    };
    let filter_slot = |suffix: &str| match mood {
        "somber" => format!("somber_coda{suffix}"),
        "martial" => format!("martial_coda{suffix}"),
        "guarded" => format!("guarded_coda{suffix}"),
        "" if coda_cat == "martial" => format!("martial_coda{suffix}"),
        _ => format!("coda{suffix}"),
    };
    let req_dir = if comp_id == "great_power_shift" {
        if DECLINE_GP_SHIFT_KINDS.contains(&eff_ctx.kind.as_str()) {
            "decline"
        } else if RISE_GP_SHIFT_KINDS.contains(&eff_ctx.kind.as_str()) {
            "rise"
        } else {
            ""
        }
    } else if comp_id == "war_ended" && eff_ctx.outcome == "exhaustion" {
        "decline"
    } else {
        ""
    };
    let suppress_realm = comp_id == "sect_succession" && !core.trim_start().starts_with("{actor}");
    let inflect = if impersonal {
        String::new()
    } else {
        pick(
            inflection_pool(records, comp_id, slots, &eff_ctx, suppress_realm),
            event_id,
            comp_id,
            "inflect",
            &eff_ctx,
        )
    };
    let peer_inflect = if impersonal {
        None
    } else {
        peer_records.map(|pr| {
            pick(
                inflection_pool(pr, comp_id, slots, &eff_ctx, suppress_realm),
                event_id,
                comp_id,
                "inflect",
                &eff_ctx,
            )
        })
    };
    let frame = match frame_lead(records, event_id, comp_id, eff_ctx.inland_scene) {
        f if f.is_empty() && !open.is_empty() => format!("{open}, "),
        f => f,
    };
    let peer_frame =
        peer_records.map(
            |pr| match frame_lead(pr, event_id, comp_id, eff_ctx.inland_scene) {
                f if f.is_empty() => peer_open
                    .as_deref()
                    .filter(|o| !o.is_empty())
                    .map_or_else(String::new, |o| format!("{o}, ")),
                f => f,
            },
        );
    let body_has_leaving = has_participle_leaving(&core)
        || has_participle_leaving(&inflect)
        || has_participle_leaving(&open)
        || has_participle_leaving(&frame)
        || peer_core.as_deref().is_some_and(has_participle_leaving)
        || peer_inflect.as_deref().is_some_and(has_participle_leaving)
        || peer_open.as_deref().is_some_and(has_participle_leaving)
        || peer_frame.as_deref().is_some_and(has_participle_leaving);
    let coda = pick_directed(
        records,
        &DirectedBank {
            peer_records,
            table: "codas",
            dir_table: "coda_directions",
            mood,
            coda_cat,
            req_dir,
            body_has_leaving,
        },
        event_id,
        comp_id,
        &filter_slot(""),
        "coda",
        &eff_ctx,
    );
    let coda_lead = pick_directed(
        records,
        &DirectedBank {
            peer_records,
            table: "coda_leads",
            dir_table: "coda_lead_directions",
            mood,
            coda_cat,
            req_dir,
            body_has_leaving,
        },
        event_id,
        comp_id,
        &filter_slot("_lead"),
        "coda_lead",
        &eff_ctx,
    );
    let phrase = |table: &str, form: &str, wanted: bool, filter_name: &str, rng_salt: &str| {
        if !wanted {
            return String::new();
        }
        let pool = bank(records, table, form);
        if pool.is_empty() {
            return String::new();
        }
        let indices = allowed_indices(pool.len(), filter_name, &eff_ctx);
        keyed_index(
            &format!("prose:{event_id}:{comp_id}:{rng_salt}"),
            indices.len(),
        )
        .map(|pos| pool[indices[pos]].trim().to_owned())
        .unwrap_or_default()
    };

    let mut clauses: OrdMap<String, String> = OrdMap::new();
    for (key, value) in [
        (
            "loc_inline",
            phrase("loc_phrases", "inline", place, "loc_inline", "loc_in"),
        ),
        (
            "loc_lead",
            phrase("loc_phrases", "lead", place, "loc_lead", "loc_ld"),
        ),
        (
            "sect_inline",
            phrase("sect_phrases", "inline", sect, "sect_inline", "sec_in"),
        ),
        (
            "sect_lead",
            phrase("sect_phrases", "lead", sect, "sect_lead", "sec_ld"),
        ),
        ("open_low", lowercase_first(&open)),
        ("open", open),
        ("frame", frame),
        ("core", core),
        ("cause", cause),
        ("inflect_cap", uppercase_first(&inflect)),
        ("inflect", inflect),
        ("coda", coda),
        ("coda_lead", coda_lead),
    ] {
        clauses.insert(key.to_owned(), value);
    }
    Some(substitute_tokens(&grammar, &clauses))
}

/// Fills missing or empty entity slots from `records.realms`, `{title} -> lineage`, and
/// `records.defaults` (`prose_composer.gd:1217, 1851, 2106-2114`).
pub(super) fn fill_default_slots(
    ov: &L10nOverlay,
    comp_id: &str,
    ctx: &ProseFilterContext,
    tpl: &str,
    slots: &mut OrdMap<String, String>,
) {
    super::prose_tables::fill_default_slots(ov, comp_id, ctx, tpl, slots);
}

/// Strips unfilled `{token}`s and repairs spacing/punctuation (`prose_composer.gd:4114-4195`).
pub(super) fn sanitize(text: &str, is_pseudo: bool) -> String {
    sanitize_with_mode(text, is_pseudo)
}

struct GrammarNeeds {
    place: bool,
    sect: bool,
    caused: bool,
    is_macro: bool,
    impersonal: bool,
}

fn pick_grammar(
    records: &DataVal,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
    needs: &GrammarNeeds,
) -> Option<String> {
    let keys: &[&str] = match (needs.place, needs.sect, needs.is_macro, needs.caused) {
        (true, _, _, true) => &["with_place_caused", "with_place", "base"],
        (true, _, _, false) => &["with_place", "base"],
        (_, true, _, true) => &["with_sect_caused", "with_sect", "base"],
        (_, true, _, false) => &["with_sect", "base"],
        (_, _, true, _) => &["macro", "base"],
        (_, _, _, true) => &["base_caused", "base"],
        _ => &["base"],
    };
    let mut pool = keys
        .iter()
        .map(|k| bank(records, "grammars", k))
        .find(|p| !p.is_empty())?;
    if needs.impersonal {
        let plain: Vec<String> = pool
            .iter()
            .filter(|g| !g.contains("{inflect"))
            .cloned()
            .collect();
        if !plain.is_empty() {
            pool = plain;
        } else {
            let macro_pool = bank(records, "grammars", "macro");
            if !macro_pool.is_empty() {
                pool = macro_pool;
            }
        }
    }
    pick_clause(&pool, event_id, comp_id, "grammar", ctx).map(|c| c.text)
}

/// Returns `(embeds_place, embeds_sect)` when `{item}` appears in `core` or `cause` and either
/// active `slots` or `peer_slots` embeds `{place}` or `{sect}` inside `{item}` (`prose_composer.gd:1656-1668`).
fn item_embeds_loc(
    core: &str,
    cause: &str,
    slots: &OrdMap<String, String>,
    peer_slots: Option<&OrdMap<String, String>>,
) -> (bool, bool) {
    if !core.contains("{item}") && !cause.contains("{item}") {
        return (false, false);
    }
    let check = |s: &OrdMap<String, String>| {
        let Some(item_val) = s.get("item").filter(|v| !v.is_empty()) else {
            return (false, false);
        };
        let ep = s
            .get("place")
            .is_some_and(|p| !p.is_empty() && item_val.contains(p.as_str()));
        let es = s
            .get("sect")
            .is_some_and(|sec| !sec.is_empty() && item_val.contains(sec.as_str()));
        (ep, es)
    };
    let (ap, as_) = check(slots);
    let (pp, ps) = peer_slots.map_or((false, false), check);
    (ap || pp, as_ || ps)
}

/// Whether the sentence takes a place or a sect phrase. At most one, and none when the core or
/// cause already names one (`item_embeds_loc` suppression runs post-cause in `assemble`).
fn wrap_kind(
    core: &str,
    cause: &str,
    slots: &OrdMap<String, String>,
    event_id: &str,
    comp_id: &str,
) -> (bool, bool) {
    let names =
        |t: &str| t.contains("{place}") || t.contains("{sect}") || t.contains("{other_sect}");
    if names(core) || names(cause) {
        return (false, false);
    }
    let has = |key: &str| {
        slots
            .get(key)
            .is_some_and(|v| !v.is_empty() && !core.contains(v.as_str()))
    };
    match (has("place"), has("sect")) {
        (true, true) => {
            let place = slots.get("place") == slots.get("sect")
                || keyed_index(&format!("prose:{event_id}:{comp_id}:loc_or_sect"), 2) == Some(0);
            (place, !place)
        }
        other => other,
    }
}

fn pick_opening(
    records: &DataVal,
    open_cat: &str,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
) -> String {
    // Merge filtered themed + general pools and pick under canonical `"open"` slot (`prose_composer.gd:3517-3552`).
    let mut pool = Vec::new();
    if !open_cat.is_empty() && open_cat != "general" {
        let themed = bank(records, "openings", open_cat);
        let allowed = if open_cat == "craft" && ctx.is_alchemy {
            allowed_indices(themed.len(), "craft_open", ctx)
        } else {
            (0..themed.len()).collect()
        };
        for idx in allowed {
            pool.push(themed[idx].trim().to_owned());
        }
    }
    let general = bank(records, "openings", "general");
    for idx in allowed_indices(general.len(), "open", ctx) {
        pool.push(general[idx].trim().to_owned());
    }
    keyed_index(&format!("prose:{event_id}:{comp_id}:open"), pool.len())
        .map(|pos| pool[pos].clone())
        .unwrap_or_default()
}

fn is_wedding_event(
    comp_id: &str,
    slots: &OrdMap<String, String>,
    ctx: &ProseFilterContext,
) -> bool {
    let wedding_tok = |s: &str| matches!(s, "dao_lu" | "marriage" | "spouse" | "dao_lu_bond");
    if matches!(
        comp_id,
        "coloc_bond" | "bond_formed" | "marriage" | "dao_lu_bond"
    ) {
        let tk = slots.get("tie_kind").map(String::as_str).unwrap_or("");
        return wedding_tok(&ctx.outcome) || wedding_tok(tk) || wedding_tok(&ctx.kind);
    }
    comp_id == "memory_entry" && slots.get("mem_kind").map(String::as_str) == Some("dao_lu_bond")
}

fn inflection_pool(
    records: &DataVal,
    comp_id: &str,
    slots: &OrdMap<String, String>,
    ctx: &ProseFilterContext,
    suppress_realm: bool,
) -> Vec<String> {
    let slot = |key: &str| slots.get(key).map(String::as_str).unwrap_or("");
    if ctx.is_mourning {
        let mut pool = bank(records, "inflections_memory", "bereavement");
        let gd_arr = bank(records, "inflections_trait", "guarded_default");
        for gi in [1, 2, 4, 7] {
            if let Some(line) = gd_arr.get(gi) {
                pool.push(line.clone());
            }
        }
        return pool;
    }
    if is_wedding_event(comp_id, slots, ctx) {
        let mut pool = bank(records, "inflections_memory", "bond_formed");
        let td_arr = bank(records, "inflections_trait", "default");
        for wi in [0, 1, 4, 8, 11, 14, 20] {
            if let Some(line) = td_arr.get(wi) {
                pool.push(line.clone());
            }
        }
        return pool;
    }
    if comp_id == "sect_succession" {
        let succ_kind = normalize_succession_kind(&ctx.kind, &ctx.outcome, slot("actor"));
        let mut pool = bank(records, "inflections_motive", "serve_sect");
        pool.extend(bank(records, "inflections_motive", "legacy"));
        let td_su = bank(records, "inflections_trait", "default");
        for (si, line) in td_su.into_iter().enumerate() {
            if si != 13 {
                pool.push(line);
            }
        }
        if !suppress_realm && matches!(succ_kind, "violent" | "coup") {
            let rid = slot("realm_id");
            if !rid.is_empty() {
                pool.extend(bank(records, "inflections_realm", rid));
            }
        }
        return pool;
    }

    let mut pool = Vec::new();
    let mid = slot("motive_id");
    if !mid.is_empty() {
        pool.extend(bank(records, "inflections_motive", mid));
    }
    let tid = slot("trait_id");
    if !tid.is_empty() && !(tid == "reclusive" && COMBAT_DUEL_COMP_IDS.contains(&comp_id)) {
        pool.extend(bank(records, "inflections_trait", tid));
    }
    let rid = slot("realm_id");
    if !rid.is_empty() {
        pool.extend(bank(records, "inflections_realm", rid));
    }
    let raw_mk = slot("mem_kind");
    let mk = match raw_mk {
        "duel_defeat" if bank(records, "inflections_memory", "duel_defeat").is_empty() => {
            "duel_loss"
        }
        "dao_lu_bond" if bank(records, "inflections_memory", "dao_lu_bond").is_empty() => {
            "bond_formed"
        }
        other => other,
    };
    let suppress_bereavement = mk == "bereavement"
        && comp_id != "memory_entry"
        && (is_non_bereavement_kind(&ctx.outcome)
            || is_non_bereavement_kind(&ctx.kind)
            || matches!(ctx.outcome.as_str(), "victory" | "won" | "win" | "spar"));
    if !mk.is_empty() && !suppress_bereavement {
        pool.extend(bank(records, "inflections_memory", mk));
    }
    if pool.len() < 6 {
        let guarded = bank(records, "inflections_trait", "guarded_default");
        if INTROVERTED_TRAITS.contains(&tid) && !guarded.is_empty() {
            pool.extend(guarded);
        } else {
            pool.extend(bank(records, "inflections_motive", "default"));
            pool.extend(bank(records, "inflections_trait", "default"));
        }
    }
    pool
}

/// Weighted narrator lead ("Certain scribes noted that "). Private events skip the rumour banks.
fn frame_lead(records: &DataVal, event_id: &str, comp_id: &str, inland_scene: bool) -> String {
    let Some(banks) = records.get("frame_banks").and_then(DataVal::as_list) else {
        return String::new();
    };
    let private = comp_id == "memory_entry" || is_private_event(comp_id);
    let mut weighted: Vec<(usize, &DataVal)> = Vec::new();
    for (i, b) in banks.iter().enumerate() {
        let rumour = b
            .get("exterior_rumor")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        if private && (i == 0 || rumour) {
            continue;
        }
        let weight = b.get("weight").and_then(DataVal::as_i64).unwrap_or(1);
        for _ in 0..weight.clamp(1, 8) {
            weighted.push((i, b));
        }
    }
    let Some(&(bank_idx, chosen)) =
        keyed_index(&format!("prose:{event_id}:{comp_id}:fbank"), weighted.len())
            .and_then(|i| weighted.get(i))
    else {
        return String::new();
    };
    let mut words: Vec<String> = Vec::new();
    let parts = chosen
        .get("parts")
        .and_then(DataVal::as_list)
        .unwrap_or(&[]);
    for (i, part) in parts.iter().enumerate() {
        let raw_options = strings(Some(part));
        let options: Vec<String> = if inland_scene {
            let filt: Vec<String> = raw_options
                .iter()
                .enumerate()
                .filter(|(oi, _)| !is_water_frame_part_excluded(bank_idx, i, *oi))
                .map(|(_, s)| s.clone())
                .collect();
            if filt.is_empty() { raw_options } else { filt }
        } else {
            raw_options
        };
        if let Some(pos) = keyed_index(&format!("prose:{event_id}:{comp_id}:fp{i}"), options.len())
        {
            words.push(options[pos].trim().to_owned());
        }
    }
    words.retain(|w| !w.is_empty());
    if words.is_empty() {
        return String::new();
    }
    let join = chosen.get("join").and_then(DataVal::as_str).unwrap_or(" ");
    format!("{}{join}", words.join(" "))
}

fn bank(records: &DataVal, table: &str, key: &str) -> Vec<String> {
    strings(records.get(table).and_then(|t| t.get(key)))
}

struct DirectedBank<'a> {
    peer_records: Option<&'a DataVal>,
    table: &'a str,
    dir_table: &'a str,
    mood: &'a str,
    coda_cat: &'a str,
    req_dir: &'a str,
    body_has_leaving: bool,
}

fn select_coda_pool(records: &DataVal, table: &str, mood: &str, coda_cat: &str) -> Vec<String> {
    if !mood.is_empty() {
        let m = bank(records, table, mood);
        if !m.is_empty() {
            return m;
        }
    }
    if coda_cat == "cultivation" {
        let c = bank(records, table, "cultivation");
        if !c.is_empty() {
            return c;
        }
    }
    let mut out = Vec::new();
    if !coda_cat.is_empty() && coda_cat != "general" {
        out.extend(bank(records, table, coda_cat));
    }
    out.extend(bank(records, table, "general"));
    out
}

fn pick_directed(
    records: &DataVal,
    spec: &DirectedBank<'_>,
    event_id: &str,
    comp_id: &str,
    filter_slot_name: &str,
    pick_slot_name: &str,
    ctx: &ProseFilterContext,
) -> String {
    let pool = select_coda_pool(records, spec.table, spec.mood, spec.coda_cat);
    let peer_pool = spec
        .peer_records
        .map(|pr| select_coda_pool(pr, spec.table, spec.mood, spec.coda_cat));
    let allowed = allowed_indices(pool.len(), filter_slot_name, ctx);
    let mut candidates: Vec<(usize, &str)> = pool
        .iter()
        .enumerate()
        .filter(|(i, _)| allowed.contains(i))
        .map(|(i, s)| (i, s.as_str()))
        .collect();
    if candidates.is_empty() {
        candidates = pool
            .iter()
            .enumerate()
            .map(|(i, s)| (i, s.as_str()))
            .collect();
    }
    if !spec.req_dir.is_empty() && pool.len() > 1 {
        let dirs = select_coda_pool(records, spec.dir_table, spec.mood, spec.coda_cat);
        let want = if spec.req_dir == "decline" {
            "negative"
        } else {
            "positive"
        };
        let opp = if spec.req_dir == "decline" {
            "positive"
        } else {
            "negative"
        };
        let mut strict = Vec::new();
        let mut non_opp = Vec::new();
        for &(orig_idx, line) in &candidates {
            let tag = dirs.get(orig_idx).map(String::as_str).unwrap_or("neutral");
            if tag == want {
                strict.push((orig_idx, line));
            }
            if tag != opp {
                non_opp.push((orig_idx, line));
            }
        }
        let use_strict = spec.req_dir == "decline"
            && matches!(
                ctx.kind.as_str(),
                "top6_exit" | "exited_top6" | "sect_demoted"
            )
            && !strict.is_empty();
        if use_strict {
            candidates = strict;
        } else if !non_opp.is_empty() {
            candidates = non_opp;
        }
    }
    if spec.body_has_leaving && candidates.len() > 1 {
        let filtered: Vec<(usize, &str)> = candidates
            .iter()
            .copied()
            .filter(|&(orig_idx, line)| {
                !has_participle_leaving(line)
                    && !peer_pool
                        .as_ref()
                        .and_then(|pp| pp.get(orig_idx))
                        .is_some_and(|pl| has_participle_leaving(pl))
            })
            .collect();
        if !filtered.is_empty() {
            candidates = filtered;
        }
    }
    keyed_index(
        &format!("prose:{event_id}:{comp_id}:{pick_slot_name}"),
        candidates.len(),
    )
    .map(|pos| candidates[pos].1.trim().to_owned())
    .unwrap_or_default()
}

fn pick(
    pool: Vec<String>,
    event_id: &str,
    comp_id: &str,
    slot_name: &str,
    ctx: &ProseFilterContext,
) -> String {
    pick_clause(&pool, event_id, comp_id, slot_name, ctx)
        .map(|c| c.text)
        .unwrap_or_default()
}

pub(super) fn uppercase_first(s: &str) -> String {
    let mut chars = s.chars();
    chars.next().map_or_else(String::new, |first| {
        first.to_uppercase().chain(chars).collect()
    })
}

fn lowercase_first(s: &str) -> String {
    let mut chars = s.chars();
    chars.next().map_or_else(String::new, |first| {
        first.to_lowercase().chain(chars).collect()
    })
}
