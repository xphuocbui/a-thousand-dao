//! Lazy Tier-2 localization overlay loader (`assets/data/l10n/{en,vi,zh_CN}/`).
//!
//! Missing `vi` (sparse overlays) or `zh_CN` (Beta) domain overlays fall back cleanly
//! to `en` and record the resolved locale so callers can surface fallback metrics.

use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::loader::{AssetSource, parse_json_strict, strip_json_suffix_ci, validate_logical_path};

pub use crate::l10n_store::{TIER2_CORE_DOMAINS, TIER2_VI_META_DOMAINS, Tier2L10nStore};

/// Exact `traits.json["personality"]` catalogue order (`37` entries) used to keep
/// `tone_by_trait` deterministic across `serde_json` (`BTreeMap`) overlays (`IC-W15-M1-01`).
pub const CANONICAL_PERSONALITY_ORDER: &[&str; 37] = &[
    "brave",
    "cautious",
    "calm",
    "wrathful",
    "content",
    "ambitious",
    "diligent",
    "lazy",
    "forgiving",
    "vengeful",
    "generous",
    "greedy",
    "gregarious",
    "reclusive",
    "honest",
    "deceitful",
    "humble",
    "arrogant",
    "just",
    "arbitrary",
    "patient",
    "impatient",
    "temperate",
    "indulgent",
    "trusting",
    "paranoid",
    "devout",
    "pragmatic",
    "stubborn",
    "fickle",
    "compassionate",
    "callous",
    "cruel",
    "warlike",
    "peaceable",
    "loyal",
    "faithless",
];

/// Reorders a `tone_by_trait` map into canonical `traits.json["personality"]` order,
/// preserving any extra non-catalogue keys after the canonical traits (`IC-W15-M1-01`).
#[must_use]
pub fn canonicalize_tone_by_trait_map<V: Clone>(raw: OrdMap<String, V>) -> OrdMap<String, V> {
    if raw.is_empty() {
        return raw;
    }
    let mut ordered = OrdMap::with_capacity(raw.len());
    for &key in CANONICAL_PERSONALITY_ORDER {
        if let Some(val) = raw.get(key) {
            ordered.insert(key.to_owned(), val.clone());
        }
    }
    for (k, v) in raw.iter() {
        if !ordered.contains_key(k) {
            ordered.insert(k.clone(), v.clone());
        }
    }
    ordered
}

/// Supported Tier-2 localization overlay locales.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Locale {
    /// English (strict parity reference).
    En,
    /// Vietnamese (sparse domain overlays; missing domains fall back to `en`).
    Vi,
    /// Simplified Chinese (Beta; missing domain overlays fall back to `en`).
    ZhCn,
}

impl Locale {
    /// Subdirectory name under `assets/data/l10n/`.
    #[must_use]
    pub const fn dir_name(self) -> &'static str {
        match self {
            Self::En => "en",
            Self::Vi => "vi",
            Self::ZhCn => "zh_CN",
        }
    }
}

/// Loaded Tier-2 localization overlay for one logical domain.
#[derive(Debug, Clone)]
pub struct L10nOverlay {
    /// Requested locale.
    pub requested: Locale,
    /// Locale actually loaded (`En` when `Vi` or `ZhCn` falls back).
    pub resolved: Locale,
    /// Logical domain stem (without `.json`).
    pub domain: String,
    /// Parsed overlay JSON object with zero duplicate keys, stored as compact [`DataVal`].
    pub entries: OrdMap<String, DataVal>,
}

impl L10nOverlay {
    /// Returns `true` when the loader fell back from the requested locale to `en`.
    #[must_use]
    pub const fn is_fallback(&self) -> bool {
        !matches!(
            (self.requested, self.resolved),
            (Locale::En, Locale::En) | (Locale::Vi, Locale::Vi) | (Locale::ZhCn, Locale::ZhCn)
        )
    }
}

/// Lazy caching loader for Tier-2 `l10n/{en,vi,zh_CN}/*.json` overlays.
#[derive(Debug, Default)]
pub struct L10nOverlayLoader {
    cache: OrdMap<String, L10nOverlay>,
}

impl L10nOverlayLoader {
    /// Creates an empty lazy overlay cache.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Lists all available JSON domain stems under `l10n/<locale>/`.
    pub fn list_domains(source: &dyn AssetSource, locale: Locale) -> SimResult<Vec<String>> {
        let dir = format!("l10n/{}", locale.dir_name());
        let files = source.list_json_files(&dir)?;
        let mut by_low: OrdMap<String, String> = OrdMap::new();
        for name in files {
            if let Some(stem) = strip_json_suffix_ci(&name).filter(|s| !s.is_empty()) {
                let low = stem.to_ascii_lowercase();
                if !by_low.contains_key(&low) {
                    by_low.insert(low, stem.to_owned());
                }
            }
        }
        let mut out: Vec<String> = by_low.values().cloned().collect();
        out.sort();
        Ok(out)
    }

    /// Lazily loads (or returns from cache) the overlay for `(locale, domain)`.
    ///
    /// For any non-English locale (`vi` or `zh_CN`), a missing overlay falls back cleanly to
    /// [`Locale::En`]. In `sim_rules::text::DialogueOverlays::load` (`bilingual_overlay.rs`),
    /// `zh_CN` stays locale-pure (inheriting only missing `tone_by_trait` keys rather than merging
    /// English fallback prose into partial overlays).
    pub fn load_domain(
        &mut self,
        source: &dyn AssetSource,
        locale: Locale,
        domain: &str,
    ) -> SimResult<&L10nOverlay> {
        let canon_domain = domain.to_ascii_lowercase();
        let cache_key = format!("{}:{canon_domain}", locale.dir_name());
        if self.cache.get(&cache_key).is_none() {
            let overlay = fetch_overlay(source, locale, domain)?;
            self.cache.insert(cache_key.clone(), overlay);
        }
        self.cache.get(&cache_key).ok_or(SimError::NotFound {
            kind: "l10n_overlay",
            id: cache_key,
        })
    }

    /// Number of overlays currently cached in memory.
    #[must_use]
    pub fn cached_count(&self) -> usize {
        self.cache.len()
    }

    /// Evicts every cached overlay.
    pub fn clear(&mut self) {
        self.cache.clear();
    }

    /// Evicts the cached overlay for `(locale, domain)`, returning `true` if one was present.
    pub fn invalidate(&mut self, locale: Locale, domain: &str) -> bool {
        let canon_domain = domain.to_ascii_lowercase();
        let cache_key = format!("{}:{canon_domain}", locale.dir_name());
        self.cache.shift_remove(&cache_key).is_some()
    }
}

fn validate_domain(domain: &str) -> SimResult<()> {
    if domain.is_empty()
        || domain == "."
        || domain == ".."
        || domain.contains(['/', '\\', ':', '\0'])
    {
        return Err(SimError::InvalidRequest {
            reason: format!("invalid l10n domain segment '{domain}'"),
        });
    }
    validate_logical_path(domain)?;
    validate_logical_path(&format!("{domain}.json"))?;
    Ok(())
}

fn fetch_overlay(
    source: &dyn AssetSource,
    requested: Locale,
    domain: &str,
) -> SimResult<L10nOverlay> {
    validate_domain(domain)?;
    let primary_path = format!("l10n/{}/{domain}.json", requested.dir_name());
    let (resolved, path, bytes) = match source.read_bytes(&primary_path) {
        Ok(bytes) => (requested, primary_path, bytes),
        Err(SimError::NotFound { .. }) if requested != Locale::En => {
            let fallback_path = format!("l10n/{}/{domain}.json", Locale::En.dir_name());
            match source.read_bytes(&fallback_path) {
                Ok(bytes) => (Locale::En, fallback_path, bytes),
                Err(SimError::NotFound { .. }) => {
                    return Err(SimError::NotFound {
                        kind: "l10n_overlay",
                        id: primary_path,
                    });
                }
                Err(err) => return Err(err),
            }
        }
        Err(SimError::NotFound { .. }) => {
            return Err(SimError::NotFound {
                kind: "l10n_overlay",
                id: primary_path,
            });
        }
        Err(err) => return Err(err),
    };

    let val = parse_json_strict(&bytes, &path)?;
    crate::load_checks::check_file_shape(&format!("l10n/{}/{domain}", resolved.dir_name()), &val)?;
    let obj = val.as_object().ok_or_else(|| SimError::Invariant {
        reason: format!("l10n overlay '{path}' must be a JSON object"),
    })?;
    if let Some(loc_val) = obj.get("locale") {
        let actual = loc_val.as_str().ok_or_else(|| SimError::Invariant {
            reason: format!("l10n overlay '{path}' header 'locale' must be a string"),
        })?;
        if actual != resolved.dir_name() {
            return Err(SimError::Invariant {
                reason: format!(
                    "l10n overlay '{path}' header locale '{actual}' does not match '{}'",
                    resolved.dir_name()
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
    let mut entries = OrdMap::with_capacity(obj.len());
    for (k, v) in obj {
        entries.insert(k.clone(), DataVal::from_json(v));
    }
    if domain.eq_ignore_ascii_case("npc_dialogue_lines")
        && let Some(DataVal::Map(inner)) = entries.get_mut("tone_by_trait")
    {
        let prev = std::mem::take(&mut **inner);
        **inner = canonicalize_tone_by_trait_map(prev);
    }
    Ok(L10nOverlay {
        requested,
        resolved,
        domain: domain.to_owned(),
        entries,
    })
}
