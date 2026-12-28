//! Wave 15 Sub-Lane `1A` contract & regression tests for `sim-api`
//! (`RC1A-P3-01`, `RC1A-P3-02`, `RC1A-P3-07` / `IC-W15-M1-SETTINGS`,
//! `IC-W15-M1-C02A`, `IC-W15-M1-C02C`, and `IC-W15-M4-01..06`).

use sim_core::{BreakdownOp, BreakdownStep};

use super::tests::{MiniVal, export_ts_string, from_mini, to_mini};
use crate::command::Command;
use crate::settings::{SettingsPatch, SettingsView};
use crate::view_character::ItemCardDto;
use crate::view_craft_abode::{
    AuctionDetailView, RefiningDetailView, RefiningItemDto, SealableArtDto, TalismanDetailView,
};
use crate::view_story::TieRowDto;
use crate::view_world::{GreatProjectSummaryDto, MarketShowcaseLotDto, SectView, SectWarDto};

#[test]
fn rc1a_p3_01_barter_commit_accepts_omitted_null_and_number_boot_lt() {
    // Omitted boot fields -> 0.0.
    let omitted = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("barter_commit".to_owned())),
        ("partner_id".to_owned(), MiniVal::Str("p2".to_owned())),
        ("give_item_ids".to_owned(), MiniVal::Seq(Vec::new())),
        ("take_item_ids".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    assert_eq!(
        from_mini::<Command>(omitted),
        Command::BarterCommit {
            partner_id: "p2".to_owned(),
            give_item_ids: Vec::new(),
            take_item_ids: Vec::new(),
            player_boot_lt: 0.0,
            npc_boot_lt: 0.0,
        }
    );

    // Explicit null boot fields -> 0.0 (never errors).
    let nulled = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("barter_commit".to_owned())),
        ("partner_id".to_owned(), MiniVal::Str("p2".to_owned())),
        ("give_item_ids".to_owned(), MiniVal::Seq(Vec::new())),
        ("take_item_ids".to_owned(), MiniVal::Seq(Vec::new())),
        ("player_boot_lt".to_owned(), MiniVal::Null),
        ("npc_boot_lt".to_owned(), MiniVal::Null),
    ]);
    assert_eq!(
        from_mini::<Command>(nulled),
        Command::BarterCommit {
            partner_id: "p2".to_owned(),
            give_item_ids: Vec::new(),
            take_item_ids: Vec::new(),
            player_boot_lt: 0.0,
            npc_boot_lt: 0.0,
        }
    );

    // Numeric boot fields roundtrip cleanly.
    let cmd = Command::BarterCommit {
        partner_id: "p2".to_owned(),
        give_item_ids: vec!["i1".to_owned()],
        take_item_ids: vec!["i2".to_owned()],
        player_boot_lt: 12.5,
        npc_boot_lt: 3.0,
    };
    assert_eq!(from_mini::<Command>(to_mini(&cmd)), cmd);

    let ts = export_ts_string::<Command>();
    assert!(ts.contains("player_boot_lt?: number | null"));
    assert!(ts.contains("npc_boot_lt?: number | null"));
}

#[test]
fn rc1a_p3_02_breakdown_step_wire_accepts_omitted_source_key() {
    let legacy_step = MiniVal::Map(vec![
        (
            "op".to_owned(),
            MiniVal::Map(vec![("kind".to_owned(), MiniVal::Str("add".to_owned()))]),
        ),
        ("label_key".to_owned(), MiniVal::Str("Perk".to_owned())),
        ("value".to_owned(), MiniVal::Float(15.0)),
    ]);
    let decoded: BreakdownStep = from_mini(legacy_step);
    assert_eq!(decoded.op, BreakdownOp::Add);
    assert_eq!(decoded.label_key, "Perk");
    assert_eq!(decoded.source_key, None);
    assert_eq!(decoded.value, 15.0);
    assert_eq!(from_mini::<BreakdownStep>(to_mini(&decoded)), decoded);
}

#[test]
fn ic_w15_m1_c02a_and_c02c_additive_command_fields_default_and_export() {
    // AttemptBreakthrough without burn_life defaults to None.
    let legacy_bt = MiniVal::Map(vec![
        (
            "kind".to_owned(),
            MiniVal::Str("attempt_breakthrough".to_owned()),
        ),
        ("pill_item_id".to_owned(), MiniVal::Null),
        ("use_talisman".to_owned(), MiniVal::Bool(true)),
    ]);
    assert_eq!(
        from_mini::<Command>(legacy_bt),
        Command::AttemptBreakthrough {
            pill_item_id: None,
            use_talisman: true,
            burn_life: None,
            confirm_bare: None,
        }
    );
    let with_burn = Command::AttemptBreakthrough {
        pill_item_id: Some("i9".to_owned()),
        use_talisman: false,
        burn_life: Some(true),
        confirm_bare: Some(false),
    };
    assert_eq!(from_mini::<Command>(to_mini(&with_burn)), with_burn);

    // RefiningOp without variant_elem defaults to None.
    let legacy_ref = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("refining_op".to_owned())),
        ("op".to_owned(), MiniVal::Str("custom_forge".to_owned())),
        ("item_id".to_owned(), MiniVal::Null),
        ("recipe_id".to_owned(), MiniVal::Null),
        ("tier".to_owned(), MiniVal::Null),
        ("material_ids".to_owned(), MiniVal::Seq(Vec::new())),
        ("extra_key".to_owned(), MiniVal::Null),
    ]);
    assert_eq!(
        from_mini::<Command>(legacy_ref),
        Command::RefiningOp {
            op: "custom_forge".to_owned(),
            item_id: None,
            recipe_id: None,
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
        }
    );
    let with_variant = Command::RefiningOp {
        op: "custom_forge".to_owned(),
        item_id: None,
        recipe_id: Some("r1".to_owned()),
        tier: Some(2),
        material_ids: vec!["i1".to_owned()],
        extra_key: None,
        variant_elem: Some("bang".to_owned()),
        bound: None,
    };
    assert_eq!(from_mini::<Command>(to_mini(&with_variant)), with_variant);

    let ts = export_ts_string::<Command>();
    assert!(ts.contains("burn_life?: boolean | null"));
    assert!(ts.contains("variant_elem?: string | null"));
}

#[test]
fn ic_w15_m1_settings_seven_presentation_fields_default_and_validate() {
    // Legacy SettingsView omitting the 7 new fields decodes to v1 ui_windows defaults.
    let legacy_settings = MiniVal::Map(vec![("locale".to_owned(), MiniVal::Str("vi".to_owned()))]);
    let mut s: SettingsView = from_mini(legacy_settings);
    assert_eq!(s.locale, "vi");
    assert!(s.letter_hotkeys);
    assert!(s.vsync);
    assert_eq!(s.fight_speed, 1.0);
    assert!(s.fight_auto_pace);
    assert_eq!(s.spirit_stone_format, "plain");
    assert!(s.new_player_hints);
    assert_eq!(s.quiet_season_mode, "toast");

    // Invalid patch values are ignored; valid values (including trimmed strings) apply.
    s.apply_patch(SettingsPatch {
        fight_speed: Some(3.0),
        spirit_stone_format: Some("bogus".to_owned()),
        quiet_season_mode: Some("loud".to_owned()),
        ..SettingsPatch::default()
    });
    assert_eq!(s.fight_speed, 1.0);
    assert_eq!(s.spirit_stone_format, "plain");
    assert_eq!(s.quiet_season_mode, "toast");

    s.apply_patch(SettingsPatch {
        fight_speed: Some(f64::NAN),
        ..SettingsPatch::default()
    });
    assert_eq!(s.fight_speed, 1.0);

    s.apply_patch(SettingsPatch {
        letter_hotkeys: Some(false),
        vsync: Some(false),
        fight_speed: Some(4.0),
        fight_auto_pace: Some(false),
        spirit_stone_format: Some(" graded ".to_owned()),
        new_player_hints: Some(false),
        quiet_season_mode: Some(" modal ".to_owned()),
        ..SettingsPatch::default()
    });
    assert!(!s.letter_hotkeys);
    assert!(!s.vsync);
    assert_eq!(s.fight_speed, 4.0);
    assert!(!s.fight_auto_pace);
    assert_eq!(s.spirit_stone_format, "graded");
    assert!(!s.new_player_hints);
    assert_eq!(s.quiet_season_mode, "modal");
    assert_eq!(from_mini::<SettingsView>(to_mini(&s)), s);

    let view_ts = export_ts_string::<SettingsView>();
    let patch_ts = export_ts_string::<SettingsPatch>();
    for field in [
        "letter_hotkeys",
        "vsync",
        "fight_speed",
        "fight_auto_pace",
        "spirit_stone_format",
        "new_player_hints",
        "quiet_season_mode",
    ] {
        assert!(view_ts.contains(field), "SettingsView TS missing {field}");
        assert!(patch_ts.contains(field), "SettingsPatch TS missing {field}");
    }
    assert!(!view_ts.contains("bigint") && !patch_ts.contains("bigint"));
}

#[test]
fn ic_w15_m4_01_to_06_additive_dto_fields_default_roundtrip_and_export() {
    // IC-W15-M4-01: ItemCardDto
    let legacy_item = MiniVal::Map(vec![
        ("id".to_owned(), MiniVal::Str("i1".to_owned())),
        ("name".to_owned(), MiniVal::Str("Pill".to_owned())),
        ("kind".to_owned(), MiniVal::Str("pill".to_owned())),
        ("template_id".to_owned(), MiniVal::Null),
        ("element".to_owned(), MiniVal::Null),
        ("grade".to_owned(), MiniVal::Int(1)),
        ("rarity".to_owned(), MiniVal::Int(2)),
        ("qty".to_owned(), MiniVal::Float(1.0)),
        ("value_lt".to_owned(), MiniVal::Float(50.0)),
        ("equipped".to_owned(), MiniVal::Bool(false)),
        ("equipped_slot".to_owned(), MiniVal::Null),
        ("bound".to_owned(), MiniVal::Bool(false)),
        ("controlled".to_owned(), MiniVal::Bool(true)),
        ("overflow".to_owned(), MiniVal::Bool(false)),
        ("set_id".to_owned(), MiniVal::Null),
        ("stat_labels".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut item: ItemCardDto = from_mini(legacy_item);
    assert_eq!(item.charges, None);
    assert_eq!(item.max_charges, None);
    assert_eq!(item.appraised_lt, None);
    assert!(!item.lost && !item.planted && !item.is_bt);
    assert_eq!(item.tier, None);
    item.charges = Some(2.0);
    item.max_charges = Some(3.0);
    item.appraised_lt = Some(48.0);
    item.is_bt = true;
    item.tier = Some(2);
    assert_eq!(from_mini::<ItemCardDto>(to_mini(&item)), item);

    // IC-W15-M4-02: SealableArtDto, RefiningItemDto.affix_count, Refining/TalismanDetailView.sealable_arts
    let legacy_ritem = MiniVal::Map(vec![
        ("item_id".to_owned(), MiniVal::Str("i2".to_owned())),
        ("name".to_owned(), MiniVal::Str("Blade".to_owned())),
        ("tier".to_owned(), MiniVal::Int(2)),
        ("grade".to_owned(), MiniVal::Int(2)),
        ("is_natal".to_owned(), MiniVal::Bool(false)),
    ]);
    let mut ritem: RefiningItemDto = from_mini(legacy_ritem);
    assert_eq!(ritem.affix_count, 0);
    ritem.affix_count = 3;
    assert_eq!(from_mini::<RefiningItemDto>(to_mini(&ritem)), ritem);

    let sealable = SealableArtDto {
        id: "fire-bolt".to_owned(),
        name: "Fire Bolt".to_owned(),
    };
    assert_eq!(from_mini::<SealableArtDto>(to_mini(&sealable)), sealable);

    // IC-W15-M4-03: MarketShowcaseLotDto & AuctionDetailView
    let legacy_lot = MiniVal::Map(vec![
        ("item_id".to_owned(), MiniVal::Str("i3".to_owned())),
        ("name".to_owned(), MiniVal::Str("Ring".to_owned())),
        ("kind".to_owned(), MiniVal::Str("artifact".to_owned())),
        ("grade".to_owned(), MiniVal::Int(1)),
        ("price_lt".to_owned(), MiniVal::Float(100.0)),
    ]);
    let mut lot: MarketShowcaseLotDto = from_mini(legacy_lot);
    assert_eq!(lot.place_id, None);
    assert_eq!(lot.place_name, None);
    lot.place_id = Some("l1".to_owned());
    lot.place_name = Some("Market".to_owned());
    assert_eq!(from_mini::<MarketShowcaseLotDto>(to_mini(&lot)), lot);

    let legacy_auc = MiniVal::Map(vec![
        ("active_auction_id".to_owned(), MiniVal::Null),
        ("auctions".to_owned(), MiniVal::Seq(Vec::new())),
        ("lots".to_owned(), MiniVal::Seq(Vec::new())),
        ("claim_box_count".to_owned(), MiniVal::Uint(2)),
        ("reserved_fee_lt".to_owned(), MiniVal::Float(0.0)),
        ("player_balance".to_owned(), MiniVal::Float(500.0)),
    ]);
    let mut auc: AuctionDetailView = from_mini(legacy_auc);
    assert_eq!(auc.claim_box_here_count, 0);
    assert!(auc.claim_box_place_ids.is_empty());
    auc.claim_box_here_count = 1;
    auc.claim_box_place_ids = vec!["l1".to_owned()];
    assert_eq!(from_mini::<AuctionDetailView>(to_mini(&auc)), auc);

    // IC-W15-M4-04: SectView & SectWarDto
    let legacy_war = MiniVal::Map(vec![
        ("sect_id".to_owned(), MiniVal::Str("s2".to_owned())),
        ("sect_name".to_owned(), MiniVal::Str("Rival".to_owned())),
        ("status".to_owned(), MiniVal::Str("war".to_owned())),
        ("relation_score".to_owned(), MiniVal::Float(-50.0)),
    ]);
    let mut war: SectWarDto = from_mini(legacy_war);
    assert_eq!(war.compact_breach, None);
    assert!(war.sect_kind.is_empty());
    war.compact_breach = Some(12.0);
    war.sect_kind = "minor".to_owned();
    assert_eq!(from_mini::<SectWarDto>(to_mini(&war)), war);

    // IC-W15-M4-05: GreatProjectSummaryDto
    let legacy_gp = MiniVal::Map(vec![
        ("id".to_owned(), MiniVal::Str("l9".to_owned())),
        ("kind".to_owned(), MiniVal::Str("dan_lo".to_owned())),
        ("name".to_owned(), MiniVal::Str("Kiln".to_owned())),
        ("stage".to_owned(), MiniVal::Int(1)),
        (
            "standing_state".to_owned(),
            MiniVal::Str("upkept".to_owned()),
        ),
        ("pool_lt".to_owned(), MiniVal::Float(100.0)),
        ("target_cost_lt".to_owned(), MiniVal::Float(500.0)),
    ]);
    let mut gp: GreatProjectSummaryDto = from_mini(legacy_gp);
    assert!(gp.place_id.is_empty());
    assert_eq!(gp.owner_player_id, None);
    assert_eq!(gp.founder_sect_id, None);
    gp.place_id = "l9".to_owned();
    gp.founder_sect_id = Some("s1".to_owned());
    assert_eq!(from_mini::<GreatProjectSummaryDto>(to_mini(&gp)), gp);

    // IC-W15-M4-06: TieRowDto
    let legacy_tie = MiniVal::Map(vec![
        ("tie_id".to_owned(), MiniVal::Str("t1".to_owned())),
        ("target_id".to_owned(), MiniVal::Str("p2".to_owned())),
        ("target_name".to_owned(), MiniVal::Str("Friend".to_owned())),
        ("target_realm_index".to_owned(), MiniVal::Int(1)),
        ("category".to_owned(), MiniVal::Str("soft".to_owned())),
        ("pinned".to_owned(), MiniVal::Bool(false)),
        ("label".to_owned(), MiniVal::Str("Peer".to_owned())),
        ("affinity".to_owned(), MiniVal::Float(30.0)),
        ("feud_score".to_owned(), MiniVal::Float(0.0)),
        ("debt_lt".to_owned(), MiniVal::Float(0.0)),
        ("alive".to_owned(), MiniVal::Bool(true)),
    ]);
    let mut tie: TieRowDto = from_mini(legacy_tie);
    assert_eq!(tie.target_sect_id, None);
    assert!(!tie.has_conflicting_pin);
    tie.target_sect_id = Some("s1".to_owned());
    tie.has_conflicting_pin = true;
    assert_eq!(from_mini::<TieRowDto>(to_mini(&tie)), tie);

    // TS export hygiene checks across all touched DTOs.
    for ts in [
        export_ts_string::<ItemCardDto>(),
        export_ts_string::<SealableArtDto>(),
        export_ts_string::<RefiningItemDto>(),
        export_ts_string::<RefiningDetailView>(),
        export_ts_string::<TalismanDetailView>(),
        export_ts_string::<MarketShowcaseLotDto>(),
        export_ts_string::<AuctionDetailView>(),
        export_ts_string::<SectView>(),
        export_ts_string::<SectWarDto>(),
        export_ts_string::<GreatProjectSummaryDto>(),
        export_ts_string::<TieRowDto>(),
    ] {
        assert!(!ts.contains("bigint"), "unexpected bigint in TS:\n{ts}");
        assert!(!ts.contains(": any"), "unexpected any in TS:\n{ts}");
        assert!(!ts.contains(": unknown"), "unexpected unknown in TS:\n{ts}");
    }
    assert!(
        export_ts_string::<RefiningDetailView>().contains("sealable_arts: Array<SealableArtDto>")
    );
    assert!(
        export_ts_string::<TalismanDetailView>().contains("sealable_arts: Array<SealableArtDto>")
    );
    assert!(export_ts_string::<SectView>().contains("player_contribution?: number | null"));
    assert!(export_ts_string::<SectView>().contains("player_standing?: number | null"));
}
