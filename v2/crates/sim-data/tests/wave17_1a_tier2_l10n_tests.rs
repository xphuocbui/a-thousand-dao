//! Wave 17 Sub-Lane `1A-data-state` regression tests for `RC17-1A-02` (`IC-W17-M1-02`).

use std::path::PathBuf;

use sim_core::SimError;
use sim_data::{
    DataVal, FsAssetSource, GameData, Locale, MemoryAssetSource, REQUIRED_STEMS,
    TIER2_CORE_DOMAINS, TIER2_VI_META_DOMAINS, load_logical_stem,
};

fn real_source() -> FsAssetSource {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    FsAssetSource::new(manifest_dir.join("../../../assets/data"), None)
}

fn clone_real_base_stems() -> Result<MemoryAssetSource, String> {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    for stem in REQUIRED_STEMS {
        let (value, _, _) = load_logical_stem(&real, stem).map_err(|e| format!("{stem}: {e}"))?;
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    Ok(mem)
}

#[test]
fn game_data_load_live_assets_resolves_en_zh_vi_tier2_overlays() {
    let src = real_source();
    let gd = GameData::load(&src).expect("GameData::load on live assets/data");

    // Tier-2 l10n overlays never pollute active_file_count().
    assert_eq!(gd.active_file_count(), 88);
    assert_eq!(TIER2_CORE_DOMAINS.len(), 14);
    assert_eq!(TIER2_VI_META_DOMAINS.len(), 7);
    // 14 en + 12 existing zh_CN (meta_codex & observer_mode absent) + 7 vi = 33.
    assert_eq!(gd.l10n_overlays.loaded_domain_count(), 33);
    assert_eq!(
        gd.l10n_str("zh_CN", "crafting_diagrams", "truong_xa", "name"),
        Some("长蛇阵")
    );
    assert!(gd.l10n_overlays.has_domain(Locale::En, "meta_codex"));
    assert!(!gd.l10n_overlays.has_domain(Locale::ZhCn, "meta_codex"));
    assert!(!gd.l10n_overlays.has_domain(Locale::ZhCn, "observer_mode"));
    assert!(gd.l10n_overlays.has_domain(Locale::Vi, "meta_achievements"));
    assert!(!gd.l10n_overlays.has_domain(Locale::Vi, "events_stories"));

    // EN resolutions (including BCP-47 tags and en_PSEUDO).
    assert_eq!(
        gd.l10n_str("en", "meta_achievements", "truc_co", "name"),
        Some("Foundation Established")
    );
    assert_eq!(
        gd.l10n_str("en-US", "meta_achievements", "truc_co", "name"),
        Some("Foundation Established")
    );
    assert_eq!(
        gd.l10n_str("en_PSEUDO", "meta_achievements", "truc_co", "name"),
        Some("Foundation Established")
    );
    assert_eq!(
        gd.l10n_str("en", "events_stories", "st_a7o_03_2", "title"),
        Some("Waylaid by the Salt Kilns")
    );
    let choices = gd
        .l10n_field("en", "events_stories", "st_a7o_03_2", "choices")
        .and_then(DataVal::as_list)
        .expect("translated choices list");
    assert_eq!(choices.len(), 2);
    assert_eq!(
        choices[0].get("label").and_then(DataVal::as_str),
        Some("Draw steel, drive off the ambush, and keep the half-seal")
    );
    assert_eq!(
        gd.l10n_str("en", "quest_templates", "qt_errand_herb_delivery", "name"),
        Some("Deliver Spirit Herbs for {offerer}")
    );
    assert_eq!(
        gd.l10n_str("en", "character_attributes", "tan_tu", "name"),
        Some("Rogue Cultivator")
    );
    assert!(
        gd.l10n_record("en", "events_stories", "st_a7o_03_2")
            .is_some_and(|m| m.contains_key("choices"))
    );

    // zh_CN native + missing-domain fallback to EN.
    assert_eq!(
        gd.l10n_str("zh_CN", "ui_terms", "linh_thach", "title"),
        Some("灵石")
    );
    assert_eq!(
        gd.l10n_str("zh-Hans", "ui_terms", "linh_thach", "title"),
        Some("灵石")
    );
    assert_eq!(
        gd.l10n_str("zh_CN", "meta_codex", "recipes", "name"),
        Some("Recipes (Đan & Khí Phương)")
    );
    assert!(
        gd.l10n_record("zh", "meta_codex", "recipes")
            .is_some_and(
                |m| m.get("name").and_then(DataVal::as_str) == Some("Recipes (Đan & Khí Phương)")
            )
    );

    // vi checks vi-only overlays and NEVER falls back to English.
    assert_eq!(
        gd.l10n_str("vi", "events_stories", "st_a7o_03_2", "title"),
        None
    );
    assert_eq!(
        gd.l10n_str("vi-VN", "events_stories", "st_a7o_03_2", "title"),
        None
    );
    assert_eq!(
        gd.l10n_str("vi", "meta_achievements", "truc_co", "name"),
        Some("Trúc Cơ Thành Công")
    );
}

#[test]
fn game_data_l10n_overlays_survive_release_duplicates_and_work_on_memory_source() {
    // 1. Minimal MemoryAssetSource without any l10n/ files loads cleanly with 0 overlays.
    let base_only = clone_real_base_stems().expect("clone base stems");
    let gd_empty = GameData::load(&base_only).expect("load without l10n/");
    assert_eq!(gd_empty.l10n_overlays.loaded_domain_count(), 0);
    assert_eq!(
        gd_empty.l10n_str("en", "meta_achievements", "truc_co", "name"),
        None
    );

    // 2. MemoryAssetSource mirroring WASM Command::LoadGameDataFiles preserves overlays across
    //    release_template_library_duplicates(), plus per-field zh_CN -> en fallback.
    let mut mem = base_only.clone();
    mem.insert(
        "l10n/en/meta_achievements.json",
        br#"{
            "schema_version": 1,
            "locale": "en",
            "domain": "meta_achievements",
            "records": {
                "truc_co": {
                    "name": "Foundation Established",
                    "desc": "Reach Foundation Establishment."
                }
            }
        }"#
        .to_vec(),
    );
    mem.insert(
        "l10n/zh_CN/meta_achievements.json",
        r#"{
            "schema_version": 1,
            "locale": "zh_CN",
            "domain": "meta_achievements",
            "records": {
                "truc_co": {
                    "name": "筑基成功"
                }
            }
        }"#
        .as_bytes()
        .to_vec(),
    );
    let mut gd = GameData::load(&mem).expect("load memory bundle with l10n overlays");
    assert_eq!(gd.l10n_overlays.loaded_domain_count(), 2);
    gd.release_template_library_duplicates();
    assert!(gd.templates_released);
    assert_eq!(
        gd.l10n_str("en", "meta_achievements", "truc_co", "name"),
        Some("Foundation Established")
    );
    // Per-field zh_CN -> en fallback when zh_CN record omits `desc`.
    assert_eq!(
        gd.l10n_str("zh_CN", "meta_achievements", "truc_co", "name"),
        Some("筑基成功")
    );
    assert_eq!(
        gd.l10n_str("zh_CN", "meta_achievements", "truc_co", "desc"),
        Some("Reach Foundation Establishment.")
    );

    // 3. Present corrupt l10n JSON fails closed with Err.
    let mut bad_json = base_only.clone();
    bad_json.insert(
        "l10n/en/meta_achievements.json",
        b"{not valid json".to_vec(),
    );
    assert!(matches!(
        GameData::load(&bad_json),
        Err(SimError::Invariant { .. })
    ));

    let mut bad_locale = base_only.clone();
    bad_locale.insert(
        "l10n/en/meta_achievements.json",
        br#"{"schema_version":1,"locale":"vi","domain":"meta_achievements","records":{}}"#.to_vec(),
    );
    assert!(matches!(
        GameData::load(&bad_locale),
        Err(SimError::Invariant { .. })
    ));

    let mut bad_records = base_only;
    bad_records.insert(
        "l10n/en/meta_achievements.json",
        br#"{"schema_version":1,"locale":"en","domain":"meta_achievements","records":[]}"#.to_vec(),
    );
    assert!(matches!(
        GameData::load(&bad_records),
        Err(SimError::Invariant { .. })
    ));
}
