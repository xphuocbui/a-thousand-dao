//! Authored `l10n/<locale>/npc_dialogue_lines.json` tables for the dialogue renderer.

use sim_core::{OrdMap, SimResult};
use sim_data::l10n::canonicalize_tone_by_trait_map;
use sim_data::{
    AssetSource, BondLineDef, DataVal, L10nOverlay, L10nOverlayLoader, Locale, NpcDialogueLinesDef,
    RegionalRumourDef, WorldFlagLineDef,
};

/// Logical domain of the dialogue overlays.
pub const DIALOGUE_DOMAIN: &str = "npc_dialogue_lines";

/// Per-locale metadata parsed alongside `NpcDialogueLinesDef` so `sim-data` stays lean
/// while preserving `address_mode`, `default_tokens`, and `fallback_empty`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct DialogueOverlayMeta {
    /// Addressing mode (`"vocative_en"`, `"relational"`, or `""`).
    pub address_mode: String,
    /// Authored token defaults (`"npc"`, `"place"`, `"vocative"`, etc.).
    pub default_tokens: OrdMap<String, String>,
    /// Authored fallback line when no table row matches (may contain `{npc}`).
    pub fallback_empty: String,
}

/// Loaded English and Chinese dialogue tables (`zh_cn` stores only authored Chinese entries —
/// never merged with English prose at load time; missing specific entries fall back per-request
/// to `en` during rendering). Build once beside `GameData` and pass to
/// [`super::bilingual::render_dialogue_localized`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DialogueOverlays {
    /// English tables.
    pub en: Option<NpcDialogueLinesDef>,
    /// Simplified Chinese tables (partial: missing cast/flag entries fall back per-request to `en` with `Lang::En`).
    pub zh_cn: Option<NpcDialogueLinesDef>,
    /// Metadata parsed from `en` overlay.
    pub en_meta: DialogueOverlayMeta,
    /// Metadata parsed from `zh_CN` overlay.
    pub zh_meta: DialogueOverlayMeta,
}

impl DialogueOverlays {
    /// Loads both locales through `loader` without merging EN prose into partial `zh_CN`.
    /// Only missing `tone_by_trait` keys are inherited into `zh_cn`.
    /// A locale whose file is absent stays `None`.
    ///
    /// # Errors
    ///
    /// Returns the loader's error when a present overlay cannot be read or parsed.
    pub fn load(source: &dyn AssetSource, loader: &mut L10nOverlayLoader) -> SimResult<Self> {
        let en_path = format!("l10n/{}/{DIALOGUE_DOMAIN}.json", Locale::En.dir_name());
        let en_doc = if source.try_exists(&en_path)? {
            let ov = loader.load_domain(source, Locale::En, DIALOGUE_DOMAIN)?;
            Some(overlay_to_doc(ov))
        } else {
            None
        };
        let zh_path = format!("l10n/{}/{DIALOGUE_DOMAIN}.json", Locale::ZhCn.dir_name());
        let (zh_cn, zh_meta) = if source.try_exists(&zh_path)? {
            let ov = loader.load_domain(source, Locale::ZhCn, DIALOGUE_DOMAIN)?;
            if ov.is_fallback() {
                (None, DialogueOverlayMeta::default())
            } else {
                let zh_doc = overlay_to_doc(ov);
                let mut table = dialogue_table_from_doc(&zh_doc);
                if let Some(en_d) = en_doc.as_ref() {
                    inherit_missing_tones(&mut table, en_d);
                }
                (Some(table), overlay_meta_from_doc(&zh_doc))
            }
        } else {
            (None, DialogueOverlayMeta::default())
        };
        let en_meta = en_doc
            .as_ref()
            .map(overlay_meta_from_doc)
            .unwrap_or_default();
        Ok(Self {
            en: en_doc.as_ref().map(dialogue_table_from_doc),
            zh_cn,
            en_meta,
            zh_meta,
        })
    }

    /// Builds the tables from overlays already in memory without merging EN prose into `zh_CN`.
    #[must_use]
    pub fn from_overlays(en: Option<&L10nOverlay>, zh_cn: Option<&L10nOverlay>) -> Self {
        let en_doc = en.map(overlay_to_doc);
        let (zh_table, zh_meta) = zh_cn
            .filter(|ov| !ov.is_fallback())
            .map(|ov| {
                let zh_doc = overlay_to_doc(ov);
                let mut table = dialogue_table_from_doc(&zh_doc);
                if let Some(en_d) = en_doc.as_ref() {
                    inherit_missing_tones(&mut table, en_d);
                }
                (Some(table), overlay_meta_from_doc(&zh_doc))
            })
            .unwrap_or((None, DialogueOverlayMeta::default()));
        let en_meta = en_doc
            .as_ref()
            .map(overlay_meta_from_doc)
            .unwrap_or_default();
        Self {
            en: en_doc.as_ref().map(dialogue_table_from_doc),
            zh_cn: zh_table,
            en_meta,
            zh_meta,
        }
    }
}

fn inherit_missing_tones(target: &mut NpcDialogueLinesDef, en_doc: &OrdMap<String, DataVal>) {
    if let Some(DataVal::Map(en_tones)) = en_doc.get("tone_by_trait") {
        for (k, v) in en_tones.iter() {
            if !target.tone_by_trait.contains_key(k)
                && let Some(s) = v.as_str()
            {
                target.tone_by_trait.insert(k.clone(), s.to_owned());
            }
        }
    }
    let raw = std::mem::take(&mut target.tone_by_trait);
    target.tone_by_trait = canonicalize_tone_by_trait_map(raw);
}

fn overlay_meta_from_doc(doc: &OrdMap<String, DataVal>) -> DialogueOverlayMeta {
    DialogueOverlayMeta {
        address_mode: doc
            .get("address_mode")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        default_tokens: str_map(doc.get("default_tokens")),
        fallback_empty: doc
            .get("fallback_empty")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
    }
}

fn overlay_to_doc(ov: &L10nOverlay) -> OrdMap<String, DataVal> {
    ov.entries.iter().fold(OrdMap::new(), |mut acc, (k, v)| {
        if k != "records" {
            acc.insert(k.clone(), v.clone());
        }
        acc
    })
}

/// Parses one `npc_dialogue_lines` overlay into the typed table the renderer reads.
#[must_use]
pub fn dialogue_table_from_overlay(ov: &L10nOverlay) -> NpcDialogueLinesDef {
    let doc = overlay_to_doc(ov);
    dialogue_table_from_doc(&doc)
}

fn dialogue_table_from_doc(doc: &OrdMap<String, DataVal>) -> NpcDialogueLinesDef {
    let list = |key: &str| doc.get(key).and_then(DataVal::as_list).unwrap_or(&[]);
    NpcDialogueLinesDef {
        tones: Vec::new(),
        tone_by_trait: canonicalize_tone_by_trait_map(str_map(doc.get("tone_by_trait"))),
        address_table: map_of(doc.get("address_table"), str_map),
        supported_tokens: Vec::new(),
        person_lines: nested_lines(doc.get("person_lines")),
        lines: nested_lines(doc.get("lines")),
        world_flag_lines: list("world_flag_lines")
            .iter()
            .map(|w| WorldFlagLineDef {
                id: text(w, "id"),
                verbs: strs(w.get("verbs")),
                results: strs(w.get("results")),
                requires_flags: strs(w.get("requires_flags")),
                forbidden_flags: strs(w.get("forbidden_flags")),
                sect_keys: strs(w.get("sect_keys")),
                region_ids: w
                    .get("region_ids")
                    .and_then(DataVal::as_list)
                    .unwrap_or(&[])
                    .iter()
                    .filter_map(as_u32)
                    .collect(),
                tones: strs(w.get("tones")),
                exclude_cast_keys: strs(w.get("exclude_cast_keys")),
                text: text(w, "text"),
            })
            .collect(),
        bond_lines: list("bond_lines")
            .iter()
            .map(|b| BondLineDef {
                id: text(b, "id"),
                target_cast_key: text(b, "target_cast_key"),
                tie_kinds: strs(b.get("tie_kinds")),
                speaker_sect_keys: strs(b.get("speaker_sect_keys")),
                verbs: strs(b.get("verbs")),
                results: strs(b.get("results")),
                text: text(b, "text"),
            })
            .collect(),
        regional_rumours: list("regional_rumours")
            .iter()
            .map(|r| RegionalRumourDef {
                id: text(r, "id"),
                region_id: r.get("region_id").and_then(as_u32).unwrap_or(0),
                sect_key: text(r, "sect_key"),
                place_cid: r.get("place_cid").and_then(as_u32),
                story_id: text(r, "story_id"),
                requires_flags: strs(r.get("requires_flags")),
                forbidden_flags: strs(r.get("forbidden_flags")),
                text: text(r, "text"),
            })
            .collect(),
    }
}

fn as_u32(v: &DataVal) -> Option<u32> {
    v.as_i64().and_then(|n| u32::try_from(n).ok())
}

fn text(v: &DataVal, key: &str) -> String {
    v.get(key)
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned()
}

fn strs(v: Option<&DataVal>) -> Vec<String> {
    v.and_then(DataVal::as_list)
        .unwrap_or(&[])
        .iter()
        .filter_map(DataVal::as_str)
        .map(str::to_owned)
        .collect()
}

fn map_of<T>(v: Option<&DataVal>, f: impl Fn(Option<&DataVal>) -> T) -> OrdMap<String, T> {
    let mut out = OrdMap::new();
    if let Some(map) = v.and_then(DataVal::as_map) {
        for (k, inner) in map.iter() {
            out.insert(k.clone(), f(Some(inner)));
        }
    }
    out
}

fn str_map(v: Option<&DataVal>) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    if let Some(map) = v.and_then(DataVal::as_map) {
        for (k, inner) in map.iter() {
            if let Some(s) = inner.as_str() {
                out.insert(k.clone(), s.to_owned());
            }
        }
    }
    out
}

type LineTable = OrdMap<String, OrdMap<String, OrdMap<String, Vec<String>>>>;

fn nested_lines(v: Option<&DataVal>) -> LineTable {
    map_of(v, |a| map_of(a, |b| map_of(b, strs)))
}
