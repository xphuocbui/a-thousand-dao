//! Wave 13 Stage S0 (`2A` `sim-rules`) mandatory P1 + P2/P3 deterministic & real-asset tests.

use std::path::PathBuf;

use sim_core::{OrdMap, SimResult};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, L10nOverlay, L10nOverlayLoader, Locale,
    NpcDialogueLinesDef, PersonRecord, WorldFlagLineDef, parse_json_strict,
};
use sim_rules::character::{self, SheetContext};
use sim_rules::crafting::{refinery, talismans};
use sim_rules::items::{sets, stats};
use sim_rules::text::{self, DialogueExtras, DialogueOverlays, DialogueRenderReq};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn load_real_gd() -> SimResult<GameData> {
    let dir = assets_data_dir();
    assert!(
        dir.is_dir(),
        "expected real assets/data at {}",
        dir.display()
    );
    let src = FsAssetSource::new(dir, None);
    GameData::load(&src)
}

fn load_prose_overlay(locale: Locale) -> SimResult<L10nOverlay> {
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    loader.load_domain(&src, locale, "prose_composer").cloned()
}

// ---------------------------------------------------------------------------
// Mandatory P1 Regression Tests (ALL 6)
// ---------------------------------------------------------------------------

/// RC602-P1-01: `items::sets::active_mod_sources` retains `artifact_attack_pct` on set bonuses.
#[test]
fn set_bonus_retains_artifact_attack_pct() {
    let gd = load_real_gd().expect("GameData::load");
    let worn = vec![
        "tb-furnace-apron".to_owned(),
        "tb-red-gold-furnace-sword".to_owned(),
    ];
    let mods = sets::active_mod_sources(&gd, &worn, false);
    let art_atk = mods
        .iter()
        .find(|m| m.stat == "artifact_attack_pct")
        .expect("tb-xich-kim-furnace must emit artifact_attack_pct");
    assert!((art_atk.value - 6.0).abs() < 1e-9);
    let khi = mods
        .iter()
        .find(|m| m.stat == "khi_huyet_pct")
        .expect("tb-xich-kim-furnace must emit khi_huyet_pct");
    assert!((khi.value - 6.0).abs() < 1e-9);

    // Individual item affixes still exclude artifact-local stats when folded into StatSheet Phase 7.
    let item = ItemRecord {
        id: "it_test_blade".to_owned(),
        kind: Some("artifact".to_owned()),
        name: Some("Test Blade".to_owned()),
        affixes: Some(
            parse_json_strict(
                br#"[{"stat":"artifact_attack_pct","value":9.0},{"stat":"khi_huyet_pct","value":5.0}]"#,
                "aff",
            )
            .expect("aff"),
        ),
        ..ItemRecord::default()
    };
    let item_lines = stats::lines(&item);
    assert!(item_lines.iter().any(|m| m.stat == "khi_huyet_pct"));
    assert!(stats::is_artifact_local("artifact_attack_pct"));
    let p = PersonRecord::default();
    let eq = vec!["it_test_blade".to_owned()];
    let sheet = character::build_with_context(
        &gd,
        &p,
        &SheetContext {
            items: &[item],
            equipped_ids: &eq,
            ..Default::default()
        },
        &[],
    );
    assert!((sheet.total("artifact_attack_pct") - 0.0).abs() < 1e-9);
    assert!((sheet.total("khi_huyet_pct") - 5.0).abs() < 1e-9);
}

/// RC602-P1-02 (`IC-16`): `req.speaker_sect` matches `sect_key` while `{sect}` uses `speaker_sect_name`.
#[test]
fn dialogue_sect_key_vs_display_name() {
    let mut dl_vi = NpcDialogueLinesDef::default();
    dl_vi.world_flag_lines.push(WorldFlagLineDef {
        id: "wfl_tuyet".to_owned(),
        verbs: vec!["greet".to_owned()],
        results: vec!["accept".to_owned()],
        requires_flags: vec!["winter_omen".to_owned()],
        forbidden_flags: Vec::new(),
        sect_keys: vec!["tuyet_van_tong".to_owned()],
        region_ids: Vec::new(),
        tones: Vec::new(),
        exclude_cast_keys: Vec::new(),
        text: "Đệ tử {sect} xin chào {player}.".to_owned(),
    });
    let flags = vec!["winter_omen".to_owned()];
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "warm",
        seniority: "peer",
        cast_key: "",
        traits: &[],
        npc_name: "Lâm Hàn",
        speaker_sect: "tuyet_van_tong",
        region_id: None,
        world_flags: &flags,
        bond_ties: &[],
        player_name: "Hàn Lập",
        place_name: "Thanh Thành",
        realm_index: 1,
        gender: "male",
        param_text: "",
        seed_key: "s1",
    };
    let extras = DialogueExtras {
        speaker_sect_name: "Tuyết Vân Tông",
        ..DialogueExtras::default()
    };
    let rendered = text::render_dialogue_with_overlay(&dl_vi, None, None, &extras, &req, "vi");
    assert_eq!(rendered.source_tier, "world_flag_lines");
    assert!(rendered.text.contains("Tuyết Vân Tông"));
    assert!(!rendered.text.contains("tuyet_van_tong"));
}

/// RC602-P1-03 (`IC-02`): `plan_refine` guards `OP_TEMPER_B`, `OP_REATTUNE_ART`, `OP_TIER_RAISE`,
/// `realm_too_low`, `unknown_base`, and `grade_cap` on empty `GameData`.
#[test]
fn plan_refine_temper_b_reattune_and_tier_raise_guards() {
    let gd = load_real_gd().expect("GameData::load");
    let base_req = refinery::RefineRequest {
        op: refinery::OP_TEMPER_B.to_owned(),
        base_id: "phi_kiem".to_owned(),
        base_value: 200.0,
        tier: 0,
        from_tier: 0,
        grade: 2,
        skill_level: 10,
        avg_rarity: 3.0,
        purse_lt: 1_000_000,
        ..Default::default()
    };
    // 1. T0 Grade 2 (`tier_ceil = 2`) -> grade_cap_reached
    let t0_g2 = refinery::plan_refine(&gd, &base_req);
    assert!(!t0_g2.ok && t0_g2.refusal_code == "grade_cap_reached");

    // 2. T2 Grade 2 with stretch-valid skill but low rarity (`grade_cap < 3`) -> grade_cap_reached
    let t2_low = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            tier: 2,
            grade: 2,
            skill_level: 3,
            avg_rarity: 0.0,
            ..base_req.clone()
        },
    );
    assert!(!t2_low.ok && t2_low.refusal_code == "grade_cap_reached");

    // 3. T2 Grade 1 with high skill -> approved and advances grade to 2 (`req.grade + 1`)
    let t2_ok = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            tier: 2,
            grade: 1,
            skill_level: 8,
            avg_rarity: 3.0,
            ..base_req.clone()
        },
    );
    assert!(t2_ok.ok, "expected approved: {}", t2_ok.refusal_reason);
    assert_eq!(t2_ok.output_item_spec.as_ref().expect("out").grade, 2);

    // 4. OP_REATTUNE_ART Grade 2 refused (`grade_too_low`), Grade 3 approved
    let re_g2 = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_REATTUNE_ART.to_owned(),
            tier: 2,
            grade: 2,
            skill_level: 8,
            ..base_req.clone()
        },
    );
    assert!(!re_g2.ok && re_g2.refusal_code == "grade_too_low");
    let re_g3 = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_REATTUNE_ART.to_owned(),
            tier: 2,
            grade: 3,
            skill_level: 8,
            ..base_req.clone()
        },
    );
    assert!(re_g3.ok, "expected approved: {}", re_g3.refusal_reason);

    // 5. OP_TIER_RAISE non-adjacent refused (`invalid_tier`)
    let tr_down = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_TIER_RAISE.to_owned(),
            from_tier: 3,
            tier: 0,
            skill_level: 10,
            ..base_req.clone()
        },
    );
    assert!(!tr_down.ok && tr_down.refusal_code == "invalid_tier");
    let tr_skip = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_TIER_RAISE.to_owned(),
            from_tier: 0,
            tier: 3,
            skill_level: 10,
            ..base_req.clone()
        },
    );
    assert!(!tr_skip.ok && tr_skip.refusal_code == "invalid_tier");

    // 6. realm_too_low and unknown_base
    let low_realm = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_CUSTOM.to_owned(),
            tier: 2,
            realm_index: Some(1),
            skill_level: 8,
            ..base_req.clone()
        },
    );
    assert!(!low_realm.ok && low_realm.refusal_code == "realm_too_low");
    let bad_base = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_CUSTOM.to_owned(),
            base_id: "nonexistent_weapon_xyz".to_owned(),
            ..base_req
        },
    );
    assert!(!bad_base.ok && bad_base.refusal_code == "unknown_base");

    // 7. Empty GameData defaults grades_max to 4
    assert_eq!(
        refinery::grade_cap(&GameData::default(), 2, 10, 3.0, 0.0),
        4
    );
}

/// RC602-P1-04 (`IC-03`): `plan_draw` enforces `pattern_required`, `realm_too_low`, Phù Bảo art
/// lookup/element mapping, and `-1` sentinel tier.
#[test]
fn plan_draw_realm_pattern_and_phu_bao_art_validation() {
    let gd = load_real_gd().expect("GameData::load");
    // 1. `suc_dia` pattern check
    let pat_no = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "suc_dia",
            tier: 2,
            realm_index: Some(4),
            known_pattern: Some(false),
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(!pat_no.ok && pat_no.refusal_code == "pattern_required");
    let pat_yes = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "suc_dia",
            tier: 2,
            realm_index: Some(4),
            known_pattern: Some(true),
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(pat_yes.ok, "expected approved: {}", pat_yes.refusal_reason);

    // 2. Scaled talisman tier > realm_index -> realm_too_low
    let scaled_id = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("tier_mode")
                .and_then(DataVal::as_str)
                .unwrap_or("scaled")
                != "fixed"
        })
        .map(|(_, k, _)| k.to_owned())
        .expect("scaled talisman");
    let low_realm = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: &scaled_id,
            tier: 3,
            realm_index: Some(1),
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(!low_realm.ok && low_realm.refusal_code == "realm_too_low");

    // 3. Phù Bảo rejects nonexistent art when combat_arts is loaded
    let bad_pb = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "fire_talisman",
            tier: 2,
            is_phu_bao: true,
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(!bad_pb.ok && bad_pb.refusal_code == "unknown_talisman");

    // 4. Real sealable fire combat art at min_realm (2) approves with element == "hoa"; -1 rejected (`RC2A-P3-06`)
    let fire_art = gd
        .combat_arts
        .iter()
        .find(|(_, _, a)| {
            a.element.eq_ignore_ascii_case("fire") && talismans::is_sealable_art(a).is_ok()
        })
        .map(|(_, k, _)| k.to_owned())
        .expect("sealable fire combat art");
    let bad_sentinel = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: &fire_art,
            tier: -1,
            realm_index: Some(2),
            known_pattern: Some(true),
            is_phu_bao: true,
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(!bad_sentinel.ok && bad_sentinel.refusal_code == "invalid_tier");
    let ok_pb = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: &fire_art,
            tier: 2,
            realm_index: Some(2),
            known_pattern: Some(true),
            is_phu_bao: true,
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(ok_pb.ok, "expected approved: {}", ok_pb.refusal_reason);
    let out = ok_pb.output_item_spec.as_ref().expect("pb out");
    assert_eq!(out.tier, 2);
    assert_eq!(out.element, "hoa");
}

/// RC602-P1-05: `en_PSEUDO` transforms the raw template BEFORE dynamic token substitution.
#[test]
fn dialogue_en_pseudo_preserves_dynamic_tokens() {
    let mut en_entries = OrdMap::new();
    en_entries.insert(
        "address_mode".to_owned(),
        DataVal::Str("vocative_en".to_owned()),
    );
    en_entries.insert(
        "person_lines".to_owned(),
        DataVal::from_json(
            &parse_json_strict(
                br#"{"han":{"greet":{"accept":["Hello {npc}, greetings from {sect} and {spouse}."]}}}"#,
                "pl",
            )
            .expect("pl"),
        ),
    );
    let ov = DialogueOverlays::from_overlays(
        Some(&L10nOverlay {
            requested: Locale::En,
            resolved: Locale::En,
            domain: "npc_dialogue_lines".to_owned(),
            entries: en_entries,
        }),
        None,
    );
    let dl_vi = NpcDialogueLinesDef::default();
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "warm",
        seniority: "peer",
        cast_key: "han",
        traits: &[],
        npc_name: "Han Li",
        speaker_sect: "azure_cloud",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Lin",
        place_name: "Jade Peak",
        realm_index: 1,
        gender: "male",
        param_text: "",
        seed_key: "p1",
    };
    let extras = DialogueExtras {
        speaker_sect_name: "Azure Cloud",
        spouse_name: "Nangong Wan",
        ..DialogueExtras::default()
    };
    let res = text::render_dialogue_localized(&dl_vi, &ov, &extras, &req, text::PSEUDO_LOCALE);
    assert!(res.text.starts_with("««") && res.text.ends_with("»»"));
    assert!(res.text.contains("Han Li"), "mangled npc: {}", res.text);
    assert!(
        res.text.contains("Azure Cloud"),
        "mangled sect: {}",
        res.text
    );
    assert!(
        res.text.contains("Nangong Wan"),
        "mangled spouse: {}",
        res.text
    );
    assert!(
        !res.text.contains("Hello"),
        "static word not pseudo-transformed"
    );
    assert!(!res.text.contains("greetings"));
    assert_eq!(
        res.text_en,
        "Hello Han Li, greetings from Azure Cloud and Nangong Wan."
    );
}

/// RC602-P1-06: Live EN & VI `prose_composer.json` renders `"tick_duel_kill"` and all 9 chronicle
/// families with zero `"[tick_duel_kill]"` leaks, zero `{tokens}`, and distinct non-default cores.
#[test]
fn prose_overlay_real_assets_tick_duel_and_nine_families() {
    let ov_en = load_prose_overlay(Locale::En).expect("en prose overlay");
    let ov_vi = load_prose_overlay(Locale::Vi).expect("vi prose overlay");

    let cases: Vec<(&str, Vec<(&str, &str)>)> = vec![
        (
            "tick_duel_kill",
            vec![("actor", "Han Li"), ("target", "Mo Juren")],
        ),
        (
            "tie_end",
            vec![
                ("actor", "Han Li"),
                ("target", "Su Mei"),
                ("tie_kind", "dao_lu"),
                ("reason", "divorced"),
            ],
        ),
        (
            "tie_end",
            vec![
                ("actor", "Han Li"),
                ("target", "Li Feiyu"),
                ("tie_kind", "sworn"),
            ],
        ),
        (
            "coloc_bond",
            vec![
                ("actor", "Han Li"),
                ("target", "Li Feiyu"),
                ("tie_kind", "ket_nghia"),
            ],
        ),
        (
            "coloc_duel",
            vec![
                ("actor", "Han Li"),
                ("target", "Wang Chan"),
                ("lethal", "true"),
            ],
        ),
        (
            "milestone_outcome",
            vec![
                ("actor", "Han Li"),
                ("kind", "alchemy_grand_concoction"),
                ("outcome", "alchemy_setback"),
            ],
        ),
        (
            "milestone_outcome",
            vec![
                ("actor", "Han Li"),
                ("sect", "Yellow Maple Valley"),
                ("outcome", "usurped"),
            ],
        ),
        (
            "sect_schism",
            vec![
                ("sect", "Seven Mysteries"),
                ("other_sect", "Blood Blade Hall"),
                ("kind", "doctrine"),
            ],
        ),
        (
            "sect_succession",
            vec![("sect", "Spirit Beast Mountain"), ("kind", "vacant")],
        ),
        (
            "sect_succession",
            vec![
                ("actor", "Elder Feng"),
                ("sect", "Spirit Beast Mountain"),
                ("kind", "coup"),
            ],
        ),
        (
            "great_power_shift",
            vec![("sect", "Azure Cloud"), ("kind", "hegemon_changed")],
        ),
        (
            "great_power_shift",
            vec![("sect", "Azure Cloud"), ("kind", "entered_top6")],
        ),
        (
            "ruin_formed",
            vec![("place", "Ruins of Starfall"), ("already_ruined", "true")],
        ),
        (
            "arc_fallback",
            vec![
                ("actor", "Han Li"),
                ("target", "Nangong Wan"),
                ("reason", "actor_possessed"),
            ],
        ),
    ];

    for (idx, (comp_id, pairs)) in cases.iter().enumerate() {
        let mut slots = OrdMap::new();
        for &(k, v) in pairs {
            slots.insert(k.to_owned(), v.to_owned());
        }
        let eid = format!("ev_w13_{idx}");
        let en = text::render_event(&eid, comp_id, &slots, "en", Some(&ov_en));
        let vi = text::render_event(&eid, comp_id, &slots, "vi", Some(&ov_vi));
        for (lang, line) in [("en", &en), ("vi", &vi)] {
            assert!(!line.is_empty(), "{comp_id} ({lang}) produced empty prose");
            assert!(
                !line.contains(&format!("[{comp_id}]")),
                "{comp_id} ({lang}) leaked bracketed id: {line}"
            );
            assert!(
                !line.contains('{') && !line.contains('}'),
                "{comp_id} ({lang}) leaked raw token: {line}"
            );
        }
    }
    // Verify distinct non-default routing between divorced vs sworn tie_end.
    let mut s_div = OrdMap::new();
    s_div.insert("actor".to_owned(), "A".to_owned());
    s_div.insert("target".to_owned(), "B".to_owned());
    s_div.insert("reason".to_owned(), "divorced".to_owned());
    let mut s_sworn = OrdMap::new();
    s_sworn.insert("actor".to_owned(), "A".to_owned());
    s_sworn.insert("target".to_owned(), "B".to_owned());
    s_sworn.insert("tie_kind".to_owned(), "sworn".to_owned());
    assert_ne!(
        text::render_event("ev_cmp", "tie_end", &s_div, "en", Some(&ov_en)),
        text::render_event("ev_cmp", "tie_end", &s_sworn, "en", Some(&ov_en))
    );
}
