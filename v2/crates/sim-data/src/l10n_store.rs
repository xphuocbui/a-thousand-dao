//! Bounded Tier-2 localization overlay store (`assets/data/l10n/{en,vi,zh_CN}/*.json`)
//! integrated into [`crate::GameData`] (`IC-W17-M1-02`).
//!
//! Loads a curated core of gameplay/UI overlay domains without inflating desktop RSS,
//! tolerating absent overlay files (for minimal test [`crate::MemoryAssetSource`] bundles)
//! while failing closed on malformed JSON or mismatched headers when a file is present.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::l10n::Locale;
use crate::load_checks::check_file_shape;
use crate::loader::{AssetSource, parse_json_strict};

/// 14 core Tier-2 overlay domains auto-loaded for `en` (and present `zh_CN`) in `GameData::load`.
pub const TIER2_CORE_DOMAINS: &[&str] = &[
    "meta_achievements",
    "meta_codex",
    "character_attributes",
    "events_stories",
    "events_hooks",
    "events_templates",
    "events_cultivation",
    "quest_templates",
    "ui_terms",
    "world_scripted_events",
    "cast_life_events",
    "observer_mode",
    "traits",
    "crafting_diagrams",
];

/// 7 tiny metadata domains also loaded for `vi` (`106 KB` total) where `l10n/vi` refines base JSON.
pub const TIER2_VI_META_DOMAINS: &[&str] = &[
    "meta_achievements",
    "meta_codex",
    "character_attributes",
    "ui_terms",
    "observer_mode",
    "traits",
    "crafting_diagrams",
];

type RecordFields = OrdMap<String, DataVal>;
type DomainRecords = OrdMap<String, RecordFields>;
type LocaleDomains = OrdMap<String, DomainRecords>;

/// Bounded in-memory store for Tier-2 `l10n/{en,vi,zh_CN}/*.json` record overlays.
#[derive(Debug, Default, Clone)]
pub struct Tier2L10nStore {
    en: LocaleDomains,
    zh_cn: LocaleDomains,
    vi: LocaleDomains,
}

impl Tier2L10nStore {
    /// Loads [`TIER2_CORE_DOMAINS`] (`en`, present `zh_CN`) and [`TIER2_VI_META_DOMAINS`]
    /// (present `vi`).
    ///
    /// Missing files (`try_exists == false` or [`SimError::NotFound`]) are skipped cleanly;
    /// present malformed files or header mismatches fail closed.
    pub fn load_core(source: &dyn AssetSource) -> SimResult<Self> {
        let mut store = Self::default();
        for &domain in TIER2_CORE_DOMAINS {
            if let Some(records) = load_domain_records(source, Locale::En, domain)? {
                store.en.insert(domain.to_owned(), records);
            }
            if let Some(records) = load_domain_records(source, Locale::ZhCn, domain)? {
                store.zh_cn.insert(domain.to_owned(), records);
            }
        }
        for &domain in TIER2_VI_META_DOMAINS {
            if let Some(records) = load_domain_records(source, Locale::Vi, domain)? {
                store.vi.insert(domain.to_owned(), records);
            }
        }
        Ok(store)
    }

    /// Resolves the full record field map (e.g. for nested `choices`, `stages`, `offer_text`).
    ///
    /// Locale rules (BCP-47 aware):
    /// - `"vi"` / `"vi-*"`: checks `vi` overlay only (`None` -> caller uses base Vietnamese `GameData`).
    /// - `"zh_CN"` / `"zh"` / `"zh-*"`: checks `zh_cn`, falling back to `en` (zero RAM duplication).
    /// - `"en"` / `"en_PSEUDO"` / `"en-*"` / default: checks `en`.
    #[must_use]
    pub fn resolve_record(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
    ) -> Option<&OrdMap<String, DataVal>> {
        match parse_locale_tag(locale) {
            Locale::Vi => self.vi.get(domain).and_then(|d| d.get(record_id)),
            Locale::ZhCn => self
                .zh_cn
                .get(domain)
                .and_then(|d| d.get(record_id))
                .or_else(|| self.en.get(domain).and_then(|d| d.get(record_id))),
            Locale::En => self.en.get(domain).and_then(|d| d.get(record_id)),
        }
    }

    /// Resolves a single field (scalar string or nested [`DataVal`] array/map) with per-field
    /// `zh_CN -> en` fallback.
    #[must_use]
    pub fn resolve_field(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
        field: &str,
    ) -> Option<&DataVal> {
        match parse_locale_tag(locale) {
            Locale::Vi => get_field(&self.vi, domain, record_id, field),
            Locale::ZhCn => get_field(&self.zh_cn, domain, record_id, field)
                .or_else(|| get_field(&self.en, domain, record_id, field)),
            Locale::En => get_field(&self.en, domain, record_id, field),
        }
    }

    /// Convenience non-empty string resolver with per-field `zh_CN -> en` fallback.
    #[must_use]
    pub fn resolve_str(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
        field: &str,
    ) -> Option<&str> {
        match parse_locale_tag(locale) {
            Locale::Vi => get_non_empty_str(&self.vi, domain, record_id, field),
            Locale::ZhCn => get_non_empty_str(&self.zh_cn, domain, record_id, field)
                .or_else(|| get_non_empty_str(&self.en, domain, record_id, field)),
            Locale::En => get_non_empty_str(&self.en, domain, record_id, field),
        }
    }

    /// Returns `true` when `domain` was loaded for the exact `locale` bucket.
    #[must_use]
    pub fn has_domain(&self, locale: Locale, domain: &str) -> bool {
        match locale {
            Locale::En => self.en.contains_key(domain),
            Locale::ZhCn => self.zh_cn.contains_key(domain),
            Locale::Vi => self.vi.contains_key(domain),
        }
    }

    /// Total number of `(locale, domain)` overlays loaded across `en`, `zh_CN`, and `vi`.
    #[must_use]
    pub fn loaded_domain_count(&self) -> usize {
        self.en.len() + self.zh_cn.len() + self.vi.len()
    }
}

fn starts_with_ci_sep(tag: &str, prefix: &str) -> bool {
    tag.len() > prefix.len()
        && tag.is_char_boundary(prefix.len())
        && tag[..prefix.len()].eq_ignore_ascii_case(prefix)
        && matches!(tag.as_bytes()[prefix.len()], b'-' | b'_')
}

fn parse_locale_tag(locale: &str) -> Locale {
    let tag = locale.trim();
    if tag.eq_ignore_ascii_case("vi") || starts_with_ci_sep(tag, "vi") {
        Locale::Vi
    } else if tag.eq_ignore_ascii_case("zh") || starts_with_ci_sep(tag, "zh") {
        Locale::ZhCn
    } else {
        Locale::En
    }
}

fn get_field<'a>(
    domains: &'a LocaleDomains,
    domain: &str,
    record_id: &str,
    field: &str,
) -> Option<&'a DataVal> {
    domains.get(domain)?.get(record_id)?.get(field)
}

fn get_non_empty_str<'a>(
    domains: &'a LocaleDomains,
    domain: &str,
    record_id: &str,
    field: &str,
) -> Option<&'a str> {
    get_field(domains, domain, record_id, field)?
        .as_str()
        .filter(|s| !s.is_empty())
}

fn load_domain_records(
    source: &dyn AssetSource,
    locale: Locale,
    domain: &str,
) -> SimResult<Option<DomainRecords>> {
    let dir = locale.dir_name();
    let path = format!("l10n/{dir}/{domain}.json");
    if !source.try_exists(&path)? {
        return Ok(None);
    }
    let bytes = match source.read_bytes(&path) {
        Ok(b) => b,
        Err(SimError::NotFound { .. }) => return Ok(None),
        Err(err) => return Err(err),
    };
    let val = parse_json_strict(&bytes, &path)?;
    check_file_shape(&format!("l10n/{dir}/{domain}"), &val)?;
    let obj = val.as_object().ok_or_else(|| SimError::Invariant {
        reason: format!("l10n overlay '{path}' must be a JSON object"),
    })?;
    if let Some(loc_val) = obj.get("locale") {
        let actual = loc_val.as_str().ok_or_else(|| SimError::Invariant {
            reason: format!("l10n overlay '{path}' header 'locale' must be a string"),
        })?;
        if actual != dir {
            return Err(SimError::Invariant {
                reason: format!(
                    "l10n overlay '{path}' header locale '{actual}' does not match '{dir}'"
                ),
            });
        }
    }
    if let Some(dom_val) = obj.get("domain") {
        let actual = dom_val.as_str().ok_or_else(|| SimError::Invariant {
            reason: format!("l10n overlay '{path}' header 'domain' must be a string"),
        })?;
        if !actual.eq_ignore_ascii_case(domain) {
            return Err(SimError::Invariant {
                reason: format!(
                    "l10n overlay '{path}' header domain '{actual}' does not match '{domain}'"
                ),
            });
        }
    }
    let records_obj = obj
        .get("records")
        .and_then(Value::as_object)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("l10n overlay '{path}' must contain a JSON object 'records'"),
        })?;

    let mut records = OrdMap::with_capacity(records_obj.len());
    for (rec_id, rec_val) in records_obj {
        let fields_obj = rec_val.as_object().ok_or_else(|| SimError::Invariant {
            reason: format!("l10n overlay '{path}' record '{rec_id}' must be a JSON object"),
        })?;
        let mut fields = OrdMap::with_capacity(fields_obj.len());
        for (fk, fv) in fields_obj {
            fields.insert(fk.clone(), DataVal::from_json(fv));
        }
        records.insert(rec_id.clone(), fields);
    }
    Ok(Some(records))
}
