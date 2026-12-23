//! Lazy Tier-2 localization overlay loader (`assets/data/l10n/{en,vi,zh_CN}/`).
//!
//! Beta fallback: missing `zh_CN` domain overlays fall back cleanly to `en`
//! and record the resolved locale so callers can surface fallback metrics.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::loader::{AssetSource, parse_json_strict};

/// Supported Tier-2 localization overlay locales.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Locale {
    /// English (strict parity reference).
    En,
    /// Vietnamese (strict parity reference).
    Vi,
    /// Simplified Chinese (Beta; falls back to `en` when a domain overlay is missing).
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
    /// Locale actually loaded (`En` when `ZhCn` falls back).
    pub resolved: Locale,
    /// Logical domain stem (without `.json`).
    pub domain: String,
    /// Parsed overlay JSON object with zero duplicate keys.
    pub entries: OrdMap<String, Value>,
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
        let mut files = source.list_json_files(&dir)?;
        files.sort();
        Ok(files
            .into_iter()
            .filter_map(|name| name.strip_suffix(".json").map(str::to_owned))
            .collect())
    }

    /// Lazily loads (or returns from cache) the overlay for `(locale, domain)`.
    ///
    /// For [`Locale::ZhCn`], a missing overlay falls back cleanly to [`Locale::En`].
    pub fn load_domain(
        &mut self,
        source: &dyn AssetSource,
        locale: Locale,
        domain: &str,
    ) -> SimResult<&L10nOverlay> {
        let cache_key = format!("{}:{domain}", locale.dir_name());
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
}

fn fetch_overlay(
    source: &dyn AssetSource,
    requested: Locale,
    domain: &str,
) -> SimResult<L10nOverlay> {
    let primary_path = format!("l10n/{}/{domain}.json", requested.dir_name());
    let (resolved, path) = if source.exists(&primary_path) {
        (requested, primary_path)
    } else if requested == Locale::ZhCn {
        let fallback_path = format!("l10n/{}/{domain}.json", Locale::En.dir_name());
        if source.exists(&fallback_path) {
            (Locale::En, fallback_path)
        } else {
            return Err(SimError::NotFound {
                kind: "l10n_overlay",
                id: primary_path,
            });
        }
    } else {
        return Err(SimError::NotFound {
            kind: "l10n_overlay",
            id: primary_path,
        });
    };

    let bytes = source.read_bytes(&path)?;
    let val = parse_json_strict(&bytes, &path)?;
    let obj = val.as_object().ok_or_else(|| SimError::Invariant {
        reason: format!("l10n overlay '{path}' must be a JSON object"),
    })?;
    let mut entries = OrdMap::new();
    for (k, v) in obj {
        entries.insert(k.clone(), v.clone());
    }
    Ok(L10nOverlay {
        requested,
        resolved,
        domain: domain.to_owned(),
        entries,
    })
}
