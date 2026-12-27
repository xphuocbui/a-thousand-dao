//! Pure Tier-2 localization overlay resolver (6-step fallback, partial `zh_CN` merge,
//! single-pass `{token}` substitution, Formula F3 `en_PSEUDO`, chronicle & quest rendering).

use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, L10nOverlay, Locale};

/// Built-in deterministic QA pseudo-localization code (Formula F3).
pub const PSEUDO_LOCALE: &str = "en_PSEUDO";
/// Default expansion ratio for `en_PSEUDO` padding (`40%`).
pub const DEFAULT_PSEUDO_EXPANSION_PCT: f64 = 0.40;
/// Left delimiter for Formula F3 `en_PSEUDO`.
const PSEUDO_OPEN: &str = "««";
/// Right delimiter for Formula F3 `en_PSEUDO`.
const PSEUDO_CLOSE: &str = "»»";
/// Cyclic padding glyphs matching `loc.gd`.
const PSEUDO_PAD_CYCLE: &[char] = &['ậ', 'ệ', 'ộ', 'ự', 'đ', ' '];

/// Tier-2 localization renderer operating over pre-loaded [`L10nOverlay`]s (zero I/O, `wasm32`-clean).
#[derive(Debug, Clone)]
pub struct Tier2Renderer {
    active_locale: String,
    default_fallback: Locale,
    strict_missing: bool,
    pseudo_expansion_pct: f64,
    overlays: OrdMap<String, L10nOverlay>,
}

impl Default for Tier2Renderer {
    fn default() -> Self {
        Self::new("en", true)
    }
}

impl Tier2Renderer {
    /// Creates a new [`Tier2Renderer`] for `active_locale` (`"en"`, `"vi"`, `"zh_CN"`, or `"en_PSEUDO"`).
    #[must_use]
    pub fn new(active_locale: impl Into<String>, strict_missing: bool) -> Self {
        Self {
            active_locale: active_locale.into(),
            default_fallback: Locale::En,
            strict_missing,
            pseudo_expansion_pct: DEFAULT_PSEUDO_EXPANSION_PCT,
            overlays: OrdMap::new(),
        }
    }

    /// Switches the active locale (`"en"`, `"vi"`, `"zh_CN"`, or `"en_PSEUDO"`).
    pub fn set_locale(&mut self, locale: impl Into<String>) {
        self.active_locale = locale.into();
    }

    /// Returns the currently active locale code.
    #[must_use]
    pub fn active_locale(&self) -> &str {
        &self.active_locale
    }

    /// Toggles `strict_missing` (gates Step 5 fallback vs Step 6 `[MISSING:...]` sentinel).
    pub fn set_strict_missing(&mut self, strict: bool) {
        self.strict_missing = strict;
    }

    /// Overrides the `en_PSEUDO` expansion percentage (default `0.40`).
    pub fn set_pseudo_expansion_pct(&mut self, pct: f64) {
        self.pseudo_expansion_pct = pct.max(0.0);
    }

    /// Registers an overlay for `(locale, domain)`.
    pub fn insert_overlay(&mut self, locale: Locale, domain: &str, overlay: L10nOverlay) {
        let key = format!("{}:{domain}", locale.dir_name());
        self.overlays.insert(key, overlay);
    }

    /// Resolves a Tier-2 bulk data field strictly following Formula F1's 6-step fallback chain:
    /// 1. `Overlay[L_eff][domain][record_id][field]`
    /// 2. `base_rec[field + "_" + L_eff]`
    /// 3. `base_rec[field]` when `L_eff == base_locale`
    /// 4. `Overlay[en][domain][record_id][field]`
    /// 5. `base_rec[field]` ONLY when `!strict_missing`
    /// 6. `"[MISSING:{domain}.{record_id}.{field}]"`
    #[must_use]
    pub fn resolve_data(
        &self,
        domain: &str,
        record_id: &str,
        field: &str,
        base_rec: &OrdMap<String, String>,
        base_locale: &str,
    ) -> String {
        let is_pseudo = self.active_locale == PSEUDO_LOCALE;
        let l_eff = if is_pseudo {
            "en"
        } else {
            canonical_locale_key(&self.active_locale)
        };

        let mut hit = self.lookup_overlay_field(l_eff, domain, record_id, field);
        if hit.is_none() {
            let suffixed = format!("{field}_{l_eff}");
            hit = non_empty(base_rec.get(&suffixed).map(String::as_str));
        }
        if hit.is_none() && l_eff == base_locale {
            hit = non_empty(base_rec.get(&field.to_owned()).map(String::as_str));
        }
        let fb_dir = self.default_fallback.dir_name();
        if hit.is_none() && l_eff != fb_dir {
            hit = self.lookup_overlay_field(fb_dir, domain, record_id, field);
        }
        if hit.is_none() && !self.strict_missing {
            hit = non_empty(base_rec.get(&field.to_owned()).map(String::as_str));
        }

        match hit {
            Some(text) => {
                if is_pseudo {
                    pseudo_transform(&text, self.pseudo_expansion_pct)
                } else {
                    text
                }
            }
            None => format!("[MISSING:{domain}.{record_id}.{field}]"),
        }
    }

    /// Resolves an optional Tier-2 field returning `""` silently when absent (never `[MISSING:...]`).
    #[must_use]
    pub fn resolve_optional_data(&self, domain: &str, record_id: &str, field: &str) -> String {
        if domain.is_empty() || record_id.is_empty() || field.is_empty() {
            return String::new();
        }
        let is_pseudo = self.active_locale == PSEUDO_LOCALE;
        let l_eff = if is_pseudo {
            "en"
        } else {
            canonical_locale_key(&self.active_locale)
        };
        let fb_dir = self.default_fallback.dir_name();
        let hit = self
            .lookup_overlay_field(l_eff, domain, record_id, field)
            .or_else(|| {
                if l_eff != fb_dir {
                    self.lookup_overlay_field(fb_dir, domain, record_id, field)
                } else {
                    None
                }
            });
        match hit {
            Some(text) => {
                if is_pseudo {
                    pseudo_transform(&text, self.pseudo_expansion_pct)
                } else {
                    text
                }
            }
            None => String::new(),
        }
    }

    /// Returns a merged `npc_dialogue_lines` map with per-key fallback from `en` for partial locales (`zh_CN`).
    #[must_use]
    pub fn merged_dialogue_doc(&self) -> OrdMap<String, DataVal> {
        let is_pseudo = self.active_locale == PSEUDO_LOCALE;
        let l_eff = if is_pseudo {
            "en"
        } else {
            canonical_locale_key(&self.active_locale)
        };
        let primary = self
            .overlays
            .get(&format!("{l_eff}:npc_dialogue_lines"))
            .map(overlay_to_dataval_map)
            .unwrap_or_default();
        let fb_dir = self.default_fallback.dir_name();
        if l_eff == fb_dir {
            return primary;
        }
        let fallback = self
            .overlays
            .get(&format!("{fb_dir}:npc_dialogue_lines"))
            .map(overlay_to_dataval_map)
            .unwrap_or_default();
        if primary.is_empty() {
            return fallback;
        }
        if fallback.is_empty() {
            return primary;
        }
        merge_dialogue_overlay_doc_for_locale(&primary, &fallback, l_eff.starts_with("zh"))
    }

    /// Renders a chronicle record with 6-step fallback and single-pass `{token}` substitution.
    #[must_use]
    pub fn render_chronicle(
        &self,
        domain: &str,
        record_id: &str,
        field: &str,
        base_rec: &OrdMap<String, String>,
        params: &OrdMap<String, String>,
        base_locale: &str,
    ) -> String {
        let tpl = self.resolve_data(domain, record_id, field, base_rec, base_locale);
        if tpl.starts_with("[MISSING:") {
            tpl
        } else {
            substitute_tokens(&tpl, params)
        }
    }

    /// Renders a quest title and description pair with single-pass `{token}` substitution.
    #[must_use]
    pub fn render_quest(
        &self,
        domain: &str,
        quest_id: &str,
        base_rec: &OrdMap<String, String>,
        params: &OrdMap<String, String>,
        base_locale: &str,
    ) -> (String, String) {
        let title_tpl = self.resolve_data(domain, quest_id, "title", base_rec, base_locale);
        let body_tpl = self.resolve_data(domain, quest_id, "description", base_rec, base_locale);
        let title = if title_tpl.starts_with("[MISSING:") {
            title_tpl
        } else {
            substitute_tokens(&title_tpl, params)
        };
        let body = if body_tpl.starts_with("[MISSING:") {
            body_tpl
        } else {
            substitute_tokens(&body_tpl, params)
        };
        (title, body)
    }

    fn lookup_overlay_field(
        &self,
        locale_code: &str,
        domain: &str,
        record_id: &str,
        field: &str,
    ) -> Option<String> {
        let key = format!("{locale_code}:{domain}");
        let ov = self.overlays.get(&key)?;
        if let Some(records) = ov.entries.get("records")
            && let Some(rec) = records.get(record_id)
            && let Some(s) = rec.get(field).and_then(|v| v.as_str())
            && !s.is_empty()
        {
            return Some(s.to_owned());
        }
        ov.entries
            .get(&record_id.to_owned())
            .and_then(|rec| rec.get(field))
            .and_then(|v| v.as_str())
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    }
}

/// Normalizes locale tag aliases (`"en-US"`, `"vi-VN"`, `"zh"`, `"zh-CN"`, etc.) to the
/// canonical Tier-2 overlay keys (`"en"`, `"vi"`, `"zh_CN"`).
#[must_use]
pub fn canonical_locale_key(locale: &str) -> &str {
    let trimmed = locale.trim();
    if trimmed == PSEUDO_LOCALE {
        return PSEUDO_LOCALE;
    }
    let low = trimmed.to_ascii_lowercase();
    if low == "en" || low.starts_with("en-") || low.starts_with("en_") {
        "en"
    } else if low == "vi" || low.starts_with("vi-") || low.starts_with("vi_") {
        "vi"
    } else if low == "zh" || low.starts_with("zh-") || low.starts_with("zh_") {
        "zh_CN"
    } else {
        trimmed
    }
}

/// Single-pass non-recursive `{token}` replacer (`[A-Za-z0-9_]+`).
///
/// Parameter values containing `{other}` are emitted verbatim and never re-expanded.
#[must_use]
pub fn substitute_tokens(template: &str, params: &OrdMap<String, String>) -> String {
    if params.is_empty() || template.is_empty() || !template.contains('{') {
        return template.to_owned();
    }
    let bytes = template.as_bytes();
    let mut out = String::with_capacity(template.len());
    let mut i = 0usize;
    while i < bytes.len() {
        if bytes[i] == b'{'
            && let Some(end) = find_token_end(bytes, i + 1)
            && let Some(name) = template.get(i + 1..end)
            && !name.is_empty()
        {
            if let Some(val) = params.get(&name.to_owned()) {
                out.push_str(val);
            } else {
                out.push('{');
                out.push_str(name);
                out.push('}');
            }
            i = end + 1;
            continue;
        }
        if let Some(ch) = template[i..].chars().next() {
            out.push(ch);
            i += ch.len_utf8();
        } else {
            break;
        }
    }
    out
}

/// Deterministic BBCode-safe Formula F3 `en_PSEUDO` transform matching `loc.gd:344-386`.
///
/// - Empty strings and `[MISSING:...]` sentinels pass through untouched.
/// - Protected spans (`{token}`, `[[key]]`, `[[key|`, `]]`, `[bbcode]`) stay verbatim.
/// - Mutable ASCII vowels and `d`/`D` map to Vietnamese stress glyphs.
/// - Appends `max(1, ceil(L_mut * expansion_pct - 1e-9))` pad chars from `"ậệộựđ "` onto the final
///   mutable span and wraps the result in `««...»»`.
#[must_use]
pub fn pseudo_transform(s: &str, expansion_pct: f64) -> String {
    if s.is_empty() || s.starts_with("[MISSING:") {
        return s.to_owned();
    }
    let segments = split_protected_spans(s);
    let mut l_mut = 0usize;
    let mut last_mut_idx: Option<usize> = None;
    for (idx, seg) in segments.iter().enumerate() {
        if !seg.protected {
            l_mut += seg.text.chars().count();
            last_mut_idx = Some(idx);
        }
    }
    let pad_chars = if l_mut > 0 {
        let raw = gmath::ceil((l_mut as f64) * expansion_pct.max(0.0) - 1e-9) as usize;
        raw.max(1)
    } else {
        0
    };

    let mut out = String::with_capacity(s.len() + pad_chars * 3 + 8);
    out.push_str(PSEUDO_OPEN);
    for (idx, seg) in segments.iter().enumerate() {
        if seg.protected {
            out.push_str(&seg.text);
        } else {
            for ch in seg.text.chars() {
                out.push(stress_char(ch));
            }
            if last_mut_idx == Some(idx) {
                for p in 0..pad_chars {
                    out.push(PSEUDO_PAD_CYCLE[p % PSEUDO_PAD_CYCLE.len()]);
                }
            }
        }
    }
    out.push_str(PSEUDO_CLOSE);
    out
}

/// Per-key merge for partial `npc_dialogue_lines` overlays.
///
/// Non-empty `"relational"` or `zh_CN` overlays never receive English prose buckets or English
/// locale-specific metadata (`"vocative_en"`, English `fallback_empty`) — only locale-neutral
/// structural `tone_by_trait` (canonicalized via `IC-W15-M1-01`) is inherited.
#[must_use]
pub fn merge_dialogue_overlay_doc(
    primary: &OrdMap<String, DataVal>,
    fallback: &OrdMap<String, DataVal>,
) -> OrdMap<String, DataVal> {
    let is_zh = primary
        .get("locale")
        .and_then(DataVal::as_str)
        .is_some_and(|l| l.trim().to_ascii_lowercase().starts_with("zh"));
    merge_dialogue_overlay_doc_for_locale(primary, fallback, is_zh)
}

/// Like [`merge_dialogue_overlay_doc`], accepting an explicit `is_zh` guard so partial `zh_CN`
/// overlays stay structurally isolated even when optional `locale`/`address_mode` headers are absent.
#[must_use]
pub fn merge_dialogue_overlay_doc_for_locale(
    primary: &OrdMap<String, DataVal>,
    fallback: &OrdMap<String, DataVal>,
    is_zh: bool,
) -> OrdMap<String, DataVal> {
    let is_relational = primary.get("address_mode").and_then(DataVal::as_str) == Some("relational");
    if !primary.is_empty() && (is_relational || is_zh) {
        return merge_dialogue_structural_only(primary, fallback, is_zh);
    }
    let mut out = primary.clone();
    if out
        .get("address_mode")
        .and_then(DataVal::as_str)
        .is_none_or(str::is_empty)
        && let Some(fb_mode) = fallback.get("address_mode")
    {
        out.insert("address_mode".to_owned(), fb_mode.clone());
    }
    // Whole-row merge for `address_table` so EN `vocative*` keys never leak into ZH `relational` rows.
    if let Some(DataVal::Map(fb_addr)) = fallback.get("address_table") {
        let addr_key = "address_table".to_owned();
        match out.get(&addr_key) {
            Some(DataVal::Map(pr_addr)) => {
                let mut merged = pr_addr.clone();
                for (row_k, row_v) in fb_addr.iter() {
                    if !merged.contains_key(row_k) {
                        merged.insert(row_k.clone(), row_v.clone());
                    }
                }
                out.insert(addr_key, DataVal::Map(merged));
            }
            _ => {
                out.insert(addr_key, DataVal::Map(fb_addr.clone()));
            }
        }
    }
    for key in [
        "tone_by_trait",
        "default_tokens",
        "person_lines",
        "lines",
        "records",
    ] {
        let owned = key.to_owned();
        if let Some(DataVal::Map(fb_map)) = fallback.get(&owned) {
            match out.get(&owned) {
                Some(DataVal::Map(pr_map)) => {
                    let merged = merge_map_missing(pr_map, fb_map);
                    out.insert(owned, DataVal::Map(Box::new(merged)));
                }
                _ => {
                    out.insert(owned, DataVal::Map(fb_map.clone()));
                }
            }
        }
    }
    if let Some(DataVal::Map(tones)) = out.get("tone_by_trait").cloned() {
        out.insert(
            "tone_by_trait".to_owned(),
            DataVal::Map(Box::new(sim_data::l10n::canonicalize_tone_by_trait_map(
                *tones,
            ))),
        );
    }
    for key in ["world_flag_lines", "bond_lines", "regional_rumours"] {
        let owned = key.to_owned();
        if let Some(DataVal::List(fb_list)) = fallback.get(&owned) {
            match out.get(&owned) {
                Some(DataVal::List(pr_list)) if !pr_list.is_empty() => {
                    let mut merged = pr_list.clone();
                    for item in fb_list {
                        let id = item.get("id").and_then(DataVal::as_str);
                        let exists = id.filter(|s| !s.is_empty()).is_some_and(|want| {
                            merged
                                .iter()
                                .any(|cur| cur.get("id").and_then(DataVal::as_str) == Some(want))
                        });
                        if !exists {
                            merged.push(item.clone());
                        }
                    }
                    out.insert(owned, DataVal::List(merged));
                }
                _ => {
                    out.insert(owned, DataVal::List(fb_list.clone()));
                }
            }
        }
    }
    if out
        .get("fallback_empty")
        .and_then(DataVal::as_str)
        .is_none_or(str::is_empty)
        && let Some(fb_empty) = fallback.get("fallback_empty")
    {
        out.insert("fallback_empty".to_owned(), fb_empty.clone());
    }
    out
}

fn merge_dialogue_structural_only(
    primary: &OrdMap<String, DataVal>,
    fallback: &OrdMap<String, DataVal>,
    is_zh: bool,
) -> OrdMap<String, DataVal> {
    let mut out = primary.clone();
    let fb_mode = fallback.get("address_mode").and_then(DataVal::as_str);
    if out
        .get("address_mode")
        .and_then(DataVal::as_str)
        .is_none_or(str::is_empty)
    {
        if is_zh {
            if let Some(m) = fb_mode.filter(|m| !m.is_empty() && *m != "vocative_en") {
                out.insert("address_mode".to_owned(), DataVal::Str(m.to_owned()));
            } else {
                out.insert(
                    "address_mode".to_owned(),
                    DataVal::Str("relational".to_owned()),
                );
            }
        } else if let Some(fb_val) = fallback.get("address_mode") {
            out.insert("address_mode".to_owned(), fb_val.clone());
        }
    }
    if let Some(DataVal::Map(fb_tones)) = fallback.get("tone_by_trait") {
        let key = "tone_by_trait".to_owned();
        let merged = match out.get(&key) {
            Some(DataVal::Map(pr_tones)) => merge_map_missing(pr_tones, fb_tones),
            _ => (**fb_tones).clone(),
        };
        out.insert(
            key,
            DataVal::Map(Box::new(sim_data::l10n::canonicalize_tone_by_trait_map(
                merged,
            ))),
        );
    } else if let Some(DataVal::Map(pr_tones)) = out.get("tone_by_trait").cloned() {
        out.insert(
            "tone_by_trait".to_owned(),
            DataVal::Map(Box::new(sim_data::l10n::canonicalize_tone_by_trait_map(
                *pr_tones,
            ))),
        );
    }
    if !is_zh
        && fb_mode != Some("vocative_en")
        && out
            .get("fallback_empty")
            .and_then(DataVal::as_str)
            .is_none_or(str::is_empty)
        && let Some(fb_empty) = fallback.get("fallback_empty")
    {
        out.insert("fallback_empty".to_owned(), fb_empty.clone());
    }
    out
}

fn merge_map_missing(
    primary: &OrdMap<String, DataVal>,
    fallback: &OrdMap<String, DataVal>,
) -> OrdMap<String, DataVal> {
    let mut out = primary.clone();
    for (k, fb_v) in fallback.iter() {
        match out.get(k) {
            None => {
                out.insert(k.clone(), fb_v.clone());
            }
            Some(DataVal::Map(pr_m)) => {
                if let DataVal::Map(fb_m) = fb_v {
                    out.insert(
                        k.clone(),
                        DataVal::Map(Box::new(merge_map_missing(pr_m, fb_m))),
                    );
                }
            }
            Some(DataVal::List(pr_l)) if pr_l.is_empty() => {
                if let DataVal::List(fb_l) = fb_v
                    && !fb_l.is_empty()
                {
                    out.insert(k.clone(), DataVal::List(fb_l.clone()));
                }
            }
            Some(DataVal::Str(pr_s)) if pr_s.is_empty() => {
                if let DataVal::Str(fb_s) = fb_v
                    && !fb_s.is_empty()
                {
                    out.insert(k.clone(), DataVal::Str(fb_s.clone()));
                }
            }
            _ => {}
        }
    }
    out
}

fn overlay_to_dataval_map(ov: &L10nOverlay) -> OrdMap<String, DataVal> {
    ov.entries.clone()
}

struct Span {
    protected: bool,
    text: String,
}

fn split_protected_spans(s: &str) -> Vec<Span> {
    let bytes = s.as_bytes();
    let mut spans = Vec::new();
    let mut cursor = 0usize;
    let mut i = 0usize;

    while i < bytes.len() {
        if let Some(end) = match_protected_at(bytes, i) {
            if i > cursor {
                spans.push(Span {
                    protected: false,
                    text: s[cursor..i].to_owned(),
                });
            }
            spans.push(Span {
                protected: true,
                text: s[i..end].to_owned(),
            });
            i = end;
            cursor = end;
        } else if let Some(ch) = s[i..].chars().next() {
            i += ch.len_utf8();
        } else {
            break;
        }
    }
    if cursor < s.len() {
        spans.push(Span {
            protected: false,
            text: s[cursor..].to_owned(),
        });
    }
    spans
}

fn match_protected_at(bytes: &[u8], i: usize) -> Option<usize> {
    // 1. {token}
    if bytes[i] == b'{'
        && let Some(end) = find_token_end(bytes, i + 1)
    {
        return Some(end + 1);
    }
    // 2. [[key]] or [[key|
    if bytes[i] == b'[' && bytes.get(i + 1) == Some(&b'[') {
        let mut j = i + 2;
        while j < bytes.len()
            && bytes[j] != b'\n'
            && bytes[j] != b'['
            && bytes[j] != b']'
            && bytes[j] != b'|'
        {
            j += 1;
        }
        if j > i + 2 {
            if bytes.get(j) == Some(&b'|') {
                return Some(j + 1);
            }
            if bytes.get(j) == Some(&b']') && bytes.get(j + 1) == Some(&b']') {
                return Some(j + 2);
            }
        }
    }
    // 3. closing ]]
    if bytes[i] == b']' && bytes.get(i + 1) == Some(&b']') {
        return Some(i + 2);
    }
    // 4. [bbcode] or [/bbcode]
    if bytes[i] == b'[' {
        let mut j = i + 1;
        if bytes.get(j) == Some(&b'/') {
            j += 1;
        }
        if j < bytes.len() && bytes[j].is_ascii_alphabetic() {
            while j < bytes.len() && bytes[j] != b']' && bytes[j] != b'[' && bytes[j] != b'\n' {
                j += 1;
            }
            if bytes.get(j) == Some(&b']') {
                return Some(j + 1);
            }
        }
    }
    None
}

fn find_token_end(bytes: &[u8], start: usize) -> Option<usize> {
    let mut j = start;
    while j < bytes.len() {
        let b = bytes[j];
        if b == b'}' {
            return if j > start { Some(j) } else { None };
        }
        if !(b.is_ascii_alphanumeric() || b == b'_') {
            return None;
        }
        j += 1;
    }
    None
}

fn stress_char(ch: char) -> char {
    match ch {
        'a' => 'ậ',
        'A' => 'Ậ',
        'e' => 'ệ',
        'E' => 'Ệ',
        'i' => 'ỉ',
        'I' => 'Ỉ',
        'o' => 'ộ',
        'O' => 'Ộ',
        'u' => 'ự',
        'U' => 'Ự',
        'd' => 'đ',
        'D' => 'Đ',
        other => other,
    }
}

fn non_empty(s: Option<&str>) -> Option<String> {
    s.filter(|x| !x.is_empty()).map(str::to_owned)
}
