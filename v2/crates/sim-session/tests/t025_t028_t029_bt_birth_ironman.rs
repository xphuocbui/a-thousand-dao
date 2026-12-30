//! Integration & wire-contract tests for Wave 6A Lane 4 (`T-025`, `T-028`, `T-029`):
//! - `T-025`: Post-suppression Breakthrough Readiness Gauge & escalating `failure_insight` cracking.
//! - `T-028`: Explicit `starting_sect_id` pick, expanded roots, & server-sourced `ORIGIN_RICH_META`.
//! - `T-029`: One-Life Ironman seal, scar & duel win-streak ledger, realm-gap duel omens,
//!   Fated-compatible Turbulent/Cataclysmic presets, and early One-Life Codex/Karma milestones.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    BreakthroughQuoteDto, CharacterView, CodexStateView, Command, FightPlaybackView, Reply,
    SettingsPatch, TitleStateView, U64Str, ViewReq, WireRequest,
};
use sim_core::{ItemId, PersonId};
use sim_data::{FsAssetSource, GameData, ItemRecord};
use sim_rules::cultivation::rules::{
    breakthrough_chance, failure_insight, failure_insight_cap_pp, failure_insight_next_step_pp,
    gate_factor,
};
use sim_session::SimHost;
use sim_session::views::fight::{CompileGraphs, build_full_sheet};
use sim_story::events::live_event_to_pending_json;
use sim_story::events::pulse::store_pending_event;
use sim_story::events::stories::{ChoiceOutcome, EventCheck, EventChoice, EventEffect, LiveEvent};

static REAL_GD: OnceLock<Arc<GameData>> = OnceLock::new();

fn real_gd() -> Result<Arc<GameData>, String> {
    if let Some(gd) = REAL_GD.get() {
        return Ok(Arc::clone(gd));
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded = GameData::load(&FsAssetSource::new(dir.clone(), None))
        .map_err(|e| format!("load GameData from {}: {e}", dir.display()))?;
    let arc = Arc::new(loaded);
    let _ = REAL_GD.set(Arc::clone(&arc));
    Ok(arc)
}

fn new_game_cmd(
    seed: u64,
    origin_id: &str,
    root_id: &str,
    storyteller_preset: &str,
    playthrough_mode: Option<&str>,
    birth_mode: Option<&str>,
    starting_sect_id: Option<&str>,
) -> Command {
    Command::NewGame {
        seed: U64Str::from_u64(seed),
        name: "Test Cultivator".to_owned(),
        origin_id: origin_id.to_owned(),
        root_id: root_id.to_owned(),
        observer_start: false,
        storyteller_preset: storyteller_preset.to_owned(),
        playthrough_mode: playthrough_mode.map(str::to_owned),
        birth_mode: birth_mode.map(str::to_owned),
        tribulation_enabled: Some(true),
        gender: Some("male".to_owned()),
        fighter_preset: None,
        portrait_key: None,
        custom_talents: None,
        custom_purities: None,
        custom_variants: None,
        starting_sect_id: starting_sect_id.map(str::to_owned),
    }
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, String> {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: None,
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn query_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, String> {
    let raw = serde_json::to_vec(&WireRequest::View { view, locale: None })
        .map_err(|e| format!("encode view: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn player_pid(host: &SimHost) -> Result<PersonId, String> {
    host.session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("invalid player_id: {e}"))
}

#[test]
fn t025_escalating_cracking_macro_calibration_and_readiness_gauge() -> Result<(), String> {
    let gd = real_gd()?;

    // 1. Verify persistent escalating bottleneck cracking schedule from `cultivation_realms.json`.
    let cap = failure_insight_cap_pp(&gd);
    assert!((cap - 36.0).abs() < 1e-6, "expected 36pp cap, got {cap}");
    let expected_pp = [0.0, 3.0, 8.0, 15.0, 24.0, 35.0, 36.0, 36.0];
    for (fails, &exp) in expected_pp.iter().enumerate() {
        let got = failure_insight(&gd, fails as i64) * 100.0;
        assert!(
            (got - exp).abs() < 1e-6,
            "fails={fails}: expected {exp}pp, got {got}pp"
        );
    }
    let expected_next = [3.0, 5.0, 7.0, 9.0, 11.0, 1.0, 0.0];
    for (fails, &exp) in expected_next.iter().enumerate() {
        let got = failure_insight_next_step_pp(&gd, fails as i64);
        assert!(
            (got - exp).abs() < 1e-6,
            "next step at fails={fails}: expected {exp}pp, got {got}pp"
        );
    }

    // 2. Verify macro crossing rates stay strictly within `canh-gioi.md` target windows across all 4 gates.
    let gate_windows = [
        (0usize, 0.0625_f64, 0.16..=0.35, 0.45..=0.75),
        (1usize, 0.0500_f64, 0.15..=0.35, 0.45..=0.75),
        (2usize, 0.0500_f64, 0.03..=0.14, 0.15..=0.35),
        (3usize, 0.0500_f64, 0.02..=0.10, 0.10..=0.25),
    ];
    let binom = [1.0_f64, 3.0, 3.0, 1.0];
    let p_brew = 0.65_f64;
    for (gate_idx, extras, no_edge_win, edge_win) in gate_windows {
        let gf = gate_factor(&gd, gate_idx as i64);
        let p_pill = gd
            .realms
            .iter()
            .nth(gate_idx + 1)
            .and_then(|(_, _, r)| r.entry_requirement.as_ref())
            .and_then(|er| er.get("pill_chance")?.as_f64())
            .ok_or("missing pill_chance")?;
        let calc_s = |perk: f64, gift: usize| -> f64 {
            let mut fail_total = 0.0_f64;
            for (x, &c) in binom.iter().enumerate() {
                let px = c
                    * sim_core::gmath::pow(p_brew, x as f64)
                    * sim_core::gmath::pow(1.0 - p_brew, (3 - x) as f64);
                let mut prod = 1.0_f64;
                for j in 0..(gift + x) {
                    let q = ((p_pill + extras + perk + failure_insight(&gd, j as i64)) * gf)
                        .clamp(0.01, 0.95);
                    prod *= 1.0 - q;
                }
                fail_total += px * prod;
            }
            1.0 - fail_total
        };
        let s_no_edge = calc_s(0.0, 0);
        let s_edge = calc_s(0.12, 1);
        assert!(
            no_edge_win.contains(&s_no_edge),
            "gate {gate_idx} no-edge S={s_no_edge:.4} outside {no_edge_win:?}"
        );
        assert!(
            edge_win.contains(&s_edge),
            "gate {gate_idx} edge S={s_edge:.4} outside {edge_win:?}"
        );
    }

    // 3. Live CharacterDetail BreakthroughQuoteDto readiness gauge & escalating cracking at CF->NS (`gate_factor = 0.32`).
    let mut host = SimHost::new(202501);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            202501,
            "tan_tu",
            "balanced",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    let pid = player_pid(&host)?;
    let bar_cf = sim_rules::cultivation::ladder::bar_cost(&gd, 2);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.level = 80;
        p.stage = 3;
        p.tu_vi = bar_cf;
        p.tam_ma = 40.0; // Fails CF->NS tam_ma_max <= 20 condition.
        p.failed_pills = 0;
    }

    // Unprepared bare state (condition unmet, no pill).
    let Reply::CharacterDetail(cv_unprep) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (unprepared)".into());
    };
    let q_unprep = cv_unprep
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (unprepared)")?;
    assert!(!q_unprep.is_pill);
    assert_eq!(q_unprep.readiness_band.as_deref(), Some("unprepared"));
    assert!(q_unprep.readiness_score_pct.unwrap_or(99.0) < 35.0);
    assert!((q_unprep.gate_factor.unwrap_or(0.0) - 0.32).abs() < 1e-6);
    assert_eq!(q_unprep.failed_pill_attempts, Some(0));
    assert!((q_unprep.cracking_bonus_pp.unwrap_or(-1.0) - 0.0).abs() < 1e-6);

    // Prepare exam: clear heart demon, add grade-3 Hoa Anh Dan pill, verify readiness rises.
    let pill_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc pill")?;
    host.db_mut().upsert_item(
        pill_id,
        ItemRecord {
            id: pill_id.to_string(),
            template_id: Some("hoa_anh_dan".to_owned()),
            name: Some("Hóa Anh Đan".to_owned()),
            kind: Some("pill".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(3.0),
            quality: Some(json!(3)),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tam_ma = 5.0;
    }

    let mut prev_chance = 0.0_f64;
    let mut prev_cracking_eff = -1.0_f64;
    for fails in 0..=4_i64 {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.failed_pills = fails;
        }
        let Reply::CharacterDetail(cv) = query_view(
            &mut host,
            ViewReq::CharacterDetail {
                person_id: Some(pid.to_string()),
            },
        )?
        else {
            return Err("expected CharacterDetail".into());
        };
        let q = cv.breakthrough_quote.as_deref().ok_or("missing quote")?;
        assert!(q.is_pill);
        assert_eq!(q.failed_pill_attempts, Some(fails as u32));
        let crack_pp = q.cracking_bonus_pp.ok_or("cracking_bonus_pp")?;
        let crack_eff = q.cracking_effective_pp.ok_or("cracking_effective_pp")?;
        assert!((crack_eff - crack_pp * 0.32).abs() < 1e-6);
        assert!(
            crack_eff > prev_cracking_eff,
            "post-suppression cracking must strictly increase on fails={fails}"
        );
        assert!(
            q.chance_pct > prev_chance,
            "post-suppression chance_pct must strictly increase on fails={fails}"
        );
        let score = q.readiness_score_pct.ok_or("readiness_score_pct")?;
        assert!((60.0..=100.0).contains(&score));
        assert!(matches!(
            q.readiness_band.as_deref(),
            Some("prepared" | "primed")
        ));
        assert!(q.post_suppression_base_pp.is_some_and(f64::is_finite));
        assert!(q.post_suppression_extras_pp.is_some_and(f64::is_finite));
        assert!(q.post_suppression_perk_pp.is_some_and(f64::is_finite));

        // Verify exact match against `sim_rules::breakthrough_chance`.
        let p_snap = host.db().people.get(pid).ok_or("player missing")?;
        let sh = build_full_sheet(p_snap, host.db(), &gd, CompileGraphs::default());
        let expected_pct = breakthrough_chance(p_snap, &gd, &sh, 3, false, 0.0).total * 100.0;
        assert!((q.chance_pct - expected_pct).abs() < 1e-6);

        // Wire round-trip & backward compatibility check.
        let serialized = serde_json::to_value(q).map_err(|e| e.to_string())?;
        let roundtrip: BreakthroughQuoteDto =
            serde_json::from_value(serialized).map_err(|e| e.to_string())?;
        assert_eq!(&roundtrip, q);

        prev_cracking_eff = crack_eff;
        prev_chance = q.chance_pct;
    }
    Ok(())
}

#[test]
fn t028_starting_sect_pick_expanded_roots_and_server_origin_rich_meta() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(202801);
    host.attach_game_data(Arc::clone(&gd));

    // 1. Query TitleStateView and verify server-sourced ORIGIN_RICH_META + starting_sects + roots.
    let Reply::TitleState(title) = query_view(&mut host, ViewReq::TitleState)? else {
        return Err("expected TitleState".into());
    };
    assert_eq!(title.origins.len(), 3);
    let tan_tu = title
        .origins
        .iter()
        .find(|o| o.origin_id == "tan_tu")
        .ok_or("tan_tu missing")?;
    let tong_mon = title
        .origins
        .iter()
        .find(|o| o.origin_id == "tong_mon")
        .ok_or("tong_mon missing")?;
    let gia_toc = title
        .origins
        .iter()
        .find(|o| o.origin_id == "gia_toc")
        .ok_or("gia_toc missing")?;

    assert_eq!(tan_tu.start_stones, Some(30.0));
    assert_eq!(tan_tu.khi_van_bonus, Some(5.0));
    assert_eq!(tan_tu.joins_sect, Some(false));
    assert_eq!(tan_tu.cong_phap_tier.as_deref(), Some("hoang"));
    assert_eq!(tan_tu.starting_herbs.as_ref().map(Vec::len), Some(1));
    assert_eq!(tan_tu.starting_talismans_qty, Some(2));
    assert!(
        tan_tu
            .bullets
            .as_ref()
            .is_some_and(|b| b.iter().any(|l| l.contains("Cave Abode")))
    );

    assert_eq!(tong_mon.start_stones, Some(65.0));
    assert_eq!(tong_mon.stipend_per_year, Some(18.0));
    assert_eq!(tong_mon.joins_sect, Some(true));
    assert_eq!(tong_mon.cong_phap_tier.as_deref(), Some("huyen"));
    assert!(
        tong_mon
            .cong_phap_tier_label
            .as_deref()
            .is_some_and(|s| s.contains("Mystic"))
    );

    assert_eq!(gia_toc.start_stones, Some(120.0));
    assert_eq!(gia_toc.has_clan_family, Some(true));
    assert_eq!(gia_toc.starting_herbs.as_ref().map(Vec::len), Some(2));

    // Expanded root options (>= 10 single/dual/multi presets) with curve multipliers.
    assert!(
        title.roots.len() >= 10,
        "expected >= 10 root presets, got {}",
        title.roots.len()
    );
    let single_fire = title
        .roots
        .iter()
        .find(|r| r.root_id == "single_fire")
        .ok_or("single_fire root missing")?;
    assert_eq!(single_fire.element_count, Some(1));
    assert_eq!(single_fire.early_speed_mult, Some(1.0));
    assert_eq!(single_fire.late_speed_mult, Some(1.0));
    let dual_fw = title
        .roots
        .iter()
        .find(|r| r.root_id == "dual_fire_wood")
        .ok_or("dual_fire_wood root missing")?;
    assert_eq!(dual_fw.element_count, Some(2));
    assert_eq!(dual_fw.early_speed_mult, Some(0.6));
    assert_eq!(dual_fw.late_speed_mult, Some(4.0));

    // Starting sect catalog populated from `gd.sects`.
    let sects = title
        .starting_sects
        .as_ref()
        .ok_or("starting_sects missing")?;
    assert_eq!(sects.len(), gd.sects.len());
    let chosen_sect = sects
        .iter()
        .find(|s| s.kind == "minor")
        .or_else(|| sects.first())
        .ok_or("no starting sects")?;
    let chosen_key = chosen_sect.sect_key.clone();

    // Wire round-trip on TitleStateView.
    let title_rt: TitleStateView =
        serde_json::from_value(serde_json::to_value(&title).map_err(|e| e.to_string())?)
            .map_err(|e| e.to_string())?;
    assert_eq!(title_rt, title);

    // 2. Reject bogus starting_sect_id for `tong_mon`.
    let bad_reply = post_cmd(
        &mut host,
        new_game_cmd(
            202802,
            "tong_mon",
            "dual_fire_wood",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            Some("nonexistent_sect_xyz"),
        ),
    )?;
    match bad_reply {
        Reply::Error { error } => assert_eq!(error.code, "unknown_starting_sect"),
        other => {
            return Err(format!(
                "expected unknown_starting_sect error, got {other:?}"
            ));
        }
    }

    // 3. Explicit starting_sect_id for `tong_mon` joins THAT exact sect, spawns at its HQ,
    //    and matches ORIGIN_RICH_META (65 LT, Mystic G1 manual, 1 planted herb, 2 talismans).
    let ok_reply = post_cmd(
        &mut host,
        new_game_cmd(
            202803,
            "tong_mon",
            "dual_fire_wood",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            Some(&chosen_key),
        ),
    )?;
    assert!(
        matches!(ok_reply, Reply::WorldSummary(_)),
        "expected WorldSummary, got {ok_reply:?}"
    );
    let pid = player_pid(&host)?;
    let p = host.db().people.get(pid).ok_or("player missing")?;
    let joined_sid = p
        .sect_id
        .as_deref()
        .ok_or("tong_mon player must have sect_id")?
        .parse::<sim_core::SectId>()
        .map_err(|e| e.to_string())?;
    let sect_rec = host.db().sects.get(joined_sid).ok_or("sect missing")?;
    assert_eq!(sect_rec.key, chosen_key);
    assert!(sect_rec.members.contains(&p.id));
    if let Some(ref hq) = sect_rec.hq_place_id {
        assert_eq!(p.location_id.as_deref(), Some(hq.as_str()));
    }
    assert!((host.db().ledger.person_balance(pid) - 65.0).abs() < 1e-6);
    let owned: Vec<&ItemRecord> = host
        .db()
        .items_by_owner(&p.id)
        .iter()
        .filter_map(|&iid| host.db().items.get(iid))
        .collect();
    let manual = owned
        .iter()
        .find(|it| it.kind.as_deref() == Some("cong_phap"))
        .ok_or("missing starting manual")?;
    assert_eq!(manual.tier, Some(1));
    assert_eq!(manual.grade, Some(1));
    let herbs: Vec<_> = owned
        .iter()
        .filter(|it| it.kind.as_deref() == Some("herb"))
        .collect();
    assert_eq!(herbs.len(), 1);
    assert!(herbs[0].plot.is_some());

    // 4. Stale starting_sect_id on `tan_tu` is ignored cleanly, and `single_fire` root resolves.
    let tt_reply = post_cmd(
        &mut host,
        new_game_cmd(
            202804,
            "tan_tu",
            "single_fire",
            "standard",
            Some("continue"),
            Some("tu_dinh"),
            Some(&chosen_key),
        ),
    )?;
    assert!(matches!(tt_reply, Reply::WorldSummary(_)));
    let tt_pid = player_pid(&host)?;
    let tt_p = host
        .db()
        .people
        .get(tt_pid)
        .ok_or("tan_tu player missing")?;
    assert!(tt_p.sect_id.is_none(), "tan_tu must remain sectless");
    assert!((host.db().ledger.person_balance(tt_pid) - 30.0).abs() < 1e-6);
    let lc_els = tt_p
        .linh_can
        .as_ref()
        .and_then(|v| v.get("elements"))
        .and_then(Value::as_object)
        .ok_or("linh_can elements missing")?;
    assert!(lc_els.contains_key("hoa"));
    Ok(())
}

#[test]
fn t029_ironman_seal_scars_streaks_omens_presets_and_early_milestones() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(202901);
    host.attach_game_data(Arc::clone(&gd));

    // 1. Verify Turbulent & Cataclysmic presets advertise `fated_compatible == true` on TitleStateView.
    let Reply::TitleState(title) = query_view(&mut host, ViewReq::TitleState)? else {
        return Err("expected TitleState".into());
    };
    for pid_slug in [
        "standard",
        "peaceful_dao",
        "turbulent_jianghu",
        "cataclysmic_chaos",
    ] {
        let pr = title
            .storyteller_presets
            .iter()
            .find(|p| p.preset_id == pid_slug)
            .ok_or_else(|| format!("missing preset {pid_slug}"))?;
        assert_eq!(pr.fated_compatible, Some(true));
        assert!(pr.mortality_mult.is_some_and(f64::is_finite));
        assert!(pr.war_mult.is_some_and(f64::is_finite));
    }

    // 2. Start Fated One-Life Ironman in `"cataclysmic"` (alias -> `"cataclysmic_chaos"`).
    let res = post_cmd(
        &mut host,
        new_game_cmd(
            202902,
            "tan_tu",
            "balanced",
            "cataclysmic",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    assert!(matches!(res, Reply::WorldSummary(_)));
    let pid = player_pid(&host)?;
    assert_eq!(host.session().playthrough_mode, "one_life");
    assert!(!host.session().cheated);
    assert_eq!(
        host.db()
            .world
            .w_storyteller_rules
            .as_ref()
            .and_then(|m| m.get("preset"))
            .and_then(Value::as_str),
        Some("cataclysmic_chaos")
    );

    // Verify Fated/Achievement/One-Life eligibility preserved & HUD + CharacterView Ironman seals active.
    let Reply::CodexState(codex0) = query_view(&mut host, ViewReq::CodexState)? else {
        return Err("expected CodexState".into());
    };
    let elig0 = codex0.eligibility.as_ref().ok_or("missing eligibility")?;
    assert!(elig0.can_earn_normal);
    assert!(elig0.can_earn_one_life);
    assert!(elig0.can_earn_tribulation);
    let ol0 = codex0
        .one_life_milestones
        .as_ref()
        .ok_or("missing one_life_milestones")?;
    assert_eq!(ol0.len(), 6);
    assert!(
        ol0.iter().all(|m| !m.unlocked),
        "fresh Y1200 age-16 run should start with 0 unlocked One-Life milestones"
    );

    let Reply::PlayerHudSummary(hud) = query_view(
        &mut host,
        ViewReq::PlayerHudSummary {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected PlayerHudSummary".into());
    };
    assert_eq!(hud.ironman_one_life, Some(true));
    assert_eq!(hud.storyteller_preset.as_deref(), Some("cataclysmic_chaos"));

    // 3. Verify Scar & Duel Win-Streak Ledger on CharacterView.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.insert("win_streak".to_owned(), json!(3.0));
        p.extras.insert("best_win_streak".to_owned(), json!(4.0));
        p.extras.insert("duel_wins".to_owned(), json!(5.0));
        p.extras.insert("duel_losses".to_owned(), json!(1.0));
        p.extras.insert(
            "scars".to_owned(),
            json!([
                {
                    "id": "duel_narrow_escape",
                    "label": "Bloodied Victor's Scar",
                    "year": 1205,
                    "source_name": "Elder Rival",
                    "severity": "grave"
                }
            ]),
        );
        p.age = 27.0;
        p.realm_index = 1;
    }
    let Reply::CharacterDetail(cv) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail".into());
    };
    assert_eq!(cv.ironman_one_life, Some(true));
    assert_eq!(cv.duel_win_streak, Some(3));
    assert_eq!(cv.duel_best_streak, Some(4));
    assert_eq!(cv.duel_wins, Some(5));
    assert_eq!(cv.duel_losses, Some(1));
    let scars = cv.scars.as_ref().ok_or("missing scars")?;
    assert_eq!(scars.len(), 1);
    assert_eq!(scars[0].id, "duel_narrow_escape");
    assert_eq!(scars[0].source_name.as_deref(), Some("Elder Rival"));

    // Wire round-trip on CharacterView.
    let cv_rt: CharacterView =
        serde_json::from_value(serde_json::to_value(&cv).map_err(|e| e.to_string())?)
            .map_err(|e| e.to_string())?;
    assert_eq!(cv_rt.ironman_one_life, Some(true));
    assert_eq!(cv_rt.duel_best_streak, Some(4));

    // 4. Verify Realm-Gap Duel Omen on BOTH CharacterInteractDto AND FightPlaybackView.
    // Find a living Nascent Soul or Deity Transformation NPC (`realm_index >= 3`, gap >= +2).
    let high_npc = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| {
            id != pid
                && host
                    .db()
                    .people
                    .get(id)
                    .is_some_and(|o| !o.is_beast && o.realm_index >= 4)
        })
        .ok_or("missing realm-4 NPC for omen test")?;
    let Reply::CharacterDetail(npc_cv) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(high_npc.to_string()),
        },
    )?
    else {
        return Err("expected NPC CharacterDetail".into());
    };
    let omen_interact = npc_cv
        .interact
        .as_deref()
        .and_then(|i| i.realm_gap_omen.as_ref())
        .ok_or("missing realm_gap_omen on CharacterInteractDto")?;
    assert_eq!(omen_interact.realm_gap, 3);
    assert_eq!(omen_interact.severity, "mortal_omen");
    assert!(omen_interact.ironman_lethal);
    assert!(!omen_interact.headline.is_empty());

    host.session_mut().pending_perk_offer.clear();
    let fight_reply = post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: Some(high_npc.to_string()),
            seed: U64Str::from_u64(777),
            opponent_tier: None,
            exclude_consumables: Some(true),
        },
    )?;
    let Reply::FightPlayback(pb) = fight_reply else {
        return Err(format!("expected FightPlayback, got {fight_reply:?}"));
    };
    let omen_fight = pb
        .realm_gap_omen
        .as_ref()
        .ok_or("missing realm_gap_omen on FightPlaybackView")?;
    assert_eq!(omen_fight.realm_gap, 3);
    assert_eq!(omen_fight.severity, "mortal_omen");
    assert!(
        !omen_fight.ironman_lethal,
        "zero-stakes RunPracticeFight must never claim ironman_lethal=true (RC-W6AR4-03)"
    );
    let pb_rt: FightPlaybackView =
        serde_json::from_value(serde_json::to_value(&pb).map_err(|e| e.to_string())?)
            .map_err(|e| e.to_string())?;
    assert_eq!(pb_rt.realm_gap_omen, pb.realm_gap_omen);

    // 5. Verify all 6 early One-Life milestones unlock and credit Karma cleanly.
    let Reply::CodexState(codex1) = query_view(&mut host, ViewReq::CodexState)? else {
        return Err("expected CodexState (unlocked)".into());
    };
    let ol1 = codex1
        .one_life_milestones
        .as_ref()
        .ok_or("missing one_life_milestones")?;
    assert_eq!(ol1.len(), 6);
    assert!(
        ol1.iter().all(|m| m.unlocked),
        "all 6 One-Life milestones should be unlocked: {ol1:?}"
    );
    let codex_rt: CodexStateView =
        serde_json::from_value(serde_json::to_value(&codex1).map_err(|e| e.to_string())?)
            .map_err(|e| e.to_string())?;
    assert_eq!(codex_rt.one_life_milestones, codex1.one_life_milestones);

    // Advance 1 season at lifespan ceiling -> real One-Life old-age death runs
    // `check_and_unlock_achievements` + `credit_player_death_karma_checked`, crediting all 6
    // One-Life milestones (`1+1+1+2+1+2 = 8` Karma) alongside base death Karma, then EndPlaythrough.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.age = 500.0;
    }
    let karma_before = host.session().karma;
    let adv_reply = post_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )?;
    assert!(
        !matches!(adv_reply, Reply::Error { .. }),
        "Advance old-age death failed: {adv_reply:?}"
    );
    assert!(
        host.session().life_over,
        "expected life_over after lifespan death"
    );
    let earned_ol_ids: Vec<&str> = host
        .session()
        .last_death
        .get("one_life_milestones_earned")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    assert_eq!(
        earned_ol_ids.len(),
        6,
        "all 6 One-Life milestones must credit on death: {earned_ol_ids:?}"
    );
    assert!(
        host.session().karma >= karma_before + 8,
        "expected at least +8 milestone Karma, got {} -> {}",
        karma_before,
        host.session().karma
    );
    let end_reply = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;
    assert!(
        !matches!(end_reply, Reply::Error { .. }),
        "EndPlaythrough failed: {end_reply:?}"
    );

    // Start a fresh New Game -> unlocked One-Life milestones carry over in CodexStateView.
    let ng2 = post_cmd(
        &mut host,
        new_game_cmd(
            202903,
            "tan_tu",
            "balanced",
            "turbulent_jianghu",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    assert!(matches!(ng2, Reply::WorldSummary(_)));
    let Reply::CodexState(codex2) = query_view(&mut host, ViewReq::CodexState)? else {
        return Err("expected CodexState after NewGame".into());
    };
    let ol2 = codex2
        .one_life_milestones
        .as_ref()
        .ok_or("missing one_life_milestones after carryover")?;
    assert!(
        ol2.iter().all(|m| m.unlocked),
        "unlocked One-Life milestones must carry over cleanly across New Game"
    );

    // Custom birth (`tu_dinh`) must NOT unlock One-Life milestones live in a fresh host.
    let mut custom_host = SimHost::new(202904);
    custom_host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut custom_host,
        new_game_cmd(
            202904,
            "tan_tu",
            "balanced",
            "turbulent_jianghu",
            Some("one_life"),
            Some("tu_dinh"),
            None,
        ),
    )?;
    let cpid = player_pid(&custom_host)?;
    if let Some(p) = custom_host.db_mut().people.get_mut(cpid) {
        p.age = 30.0;
        p.realm_index = 1;
        p.extras.insert("duel_wins".to_owned(), json!(5.0));
    }
    let Reply::CodexState(codex_custom) = query_view(&mut custom_host, ViewReq::CodexState)? else {
        return Err("expected CodexState (custom)".into());
    };
    assert!(
        codex_custom
            .one_life_milestones
            .as_ref()
            .is_some_and(|rows| rows.iter().all(|m| !m.unlocked)),
        "tu_dinh custom birth must never unlock Fated One-Life milestones"
    );
    Ok(())
}

/// `RC-W6AR4-01`: Cap #23 at `failed_pills == 3 -> 4` on `gate == 1.0` (QR->FE) produces `q_retry == 0.0`.
/// Quote must hide `burn_life_available`, live `AttemptBreakthrough { burn_life: true }` must NOT burn
/// lifespan or mark `"23"` used, and at `failed_pills == 4` (step `0.01`) `burn_life_available` re-enables.
#[test]
fn t025_cap23_zero_retry_at_failed_pills_3_skips_burn_and_hides_offer() -> Result<(), String> {
    let gd = real_gd()?;
    let bar_qr = sim_rules::cultivation::ladder::bar_cost(&gd, 0);

    // Find a seed where the initial pill attempt fails (`failed_pills` advances 3 -> 4).
    let mut chosen_seed = None;
    for seed in 250_000_u64..250_080_u64 {
        let mut probe = SimHost::new(seed);
        probe.attach_game_data(Arc::clone(&gd));
        let _ = post_cmd(
            &mut probe,
            new_game_cmd(
                seed,
                "tan_tu",
                "balanced",
                "standard",
                Some("continue"),
                Some("thien_dinh"),
                None,
            ),
        )?;
        probe.session_mut().pending_perk_offer.clear();
        let pid = player_pid(&probe)?;
        if let Some(p) = probe.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 10;
            p.stage = 3;
            p.tu_vi = bar_qr;
            p.age = 20.0;
            p.tam_ma = 0.0;
            p.failed_pills = 3;
            p.capabilities = Some(json!([23]));
        }
        let pill_id = ItemId::from_u32(probe.db_mut().alloc_id("items")).ok_or("alloc pill")?;
        probe.db_mut().upsert_item(
            pill_id,
            ItemRecord {
                id: pill_id.to_string(),
                template_id: Some("truc_co_dan".to_owned()),
                name: Some("Trúc Cơ Đan".to_owned()),
                kind: Some("pill".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(3.0),
                quality: Some(json!(1)),
                ..ItemRecord::default()
            },
        );
        let _ = post_cmd(
            &mut probe,
            Command::AttemptBreakthrough {
                pill_item_id: Some(pill_id.to_string()),
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: None,
            },
        )?;
        if probe
            .db()
            .people
            .get(pid)
            .is_some_and(|p| p.realm_index == 0 && p.failed_pills == 4)
        {
            chosen_seed = Some(seed);
            break;
        }
    }
    let seed = chosen_seed.ok_or("failed to find deterministic failing QR->FE seed")?;

    let mut host = SimHost::new(seed);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            seed,
            "tan_tu",
            "balanced",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    let pid = player_pid(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.level = 10;
        p.stage = 3;
        p.tu_vi = bar_qr;
        p.age = 20.0;
        p.tam_ma = 0.0;
        p.failed_pills = 3;
        p.capabilities = Some(json!([23]));
    }
    let pill_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc pill")?;
    host.db_mut().upsert_item(
        pill_id,
        ItemRecord {
            id: pill_id.to_string(),
            template_id: Some("truc_co_dan".to_owned()),
            name: Some("Trúc Cơ Đan".to_owned()),
            kind: Some("pill".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(3.0),
            quality: Some(json!(1)),
            ..ItemRecord::default()
        },
    );

    // 1. At failed_pills == 3 (retry insight == 0.24 -> next step 0.11 > delta_max 0.10): hidden!
    let Reply::CharacterDetail(cv3) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (fails=3)".into());
    };
    let q3 = cv3.breakthrough_quote.as_deref().ok_or("missing quote 3")?;
    assert!(!q3.burn_life_available);
    assert!((q3.retry_chance_pct - 0.0).abs() < 1e-9);
    assert!((q3.combined_chance_pct - q3.chance_pct).abs() < 1e-9);
    let stat_burn = cv3
        .stats
        .iter()
        .find(|s| s.key == "burn_life_available")
        .map(|s| s.total)
        .unwrap_or(-1.0);
    assert!((stat_burn - 0.0).abs() < 1e-9);

    // 2. Execute live AttemptBreakthrough with burn_life=true: first roll fails, retry skipped!
    let rep = post_cmd(
        &mut host,
        Command::AttemptBreakthrough {
            pill_item_id: Some(pill_id.to_string()),
            use_talisman: false,
            burn_life: Some(true),
            confirm_bare: None,
        },
    )?;
    assert!(!matches!(rep, Reply::Error { .. }), "bt failed: {rep:?}");
    let p_after = host.db().people.get(pid).ok_or("player missing")?;
    assert!(
        p_after.age < 21.0,
        "must not burn lifespan (expected ~20.25 after 1-season followup, got {})",
        p_after.age
    );
    assert_eq!(
        p_after
            .cap_used
            .as_ref()
            .and_then(|v| v.get("23"))
            .and_then(Value::as_bool),
        None,
        "must not mark Cap #23 used"
    );
    assert_eq!(p_after.failed_pills, 4, "must not execute 0% second roll");

    // 3. At failed_pills == 4 (retry insight == 0.35 -> next step 0.01 < 0.10): re-enabled!
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tu_vi = bar_qr;
        p.tam_ma = 0.0;
    }
    let Reply::CharacterDetail(cv4) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (fails=4)".into());
    };
    let q4 = cv4.breakthrough_quote.as_deref().ok_or("missing quote 4")?;
    assert!(q4.burn_life_available);
    assert!(q4.retry_chance_pct > 0.0);
    assert!(q4.combined_chance_pct > q4.chance_pct);
    Ok(())
}

/// `RC-W6AR4-07`: Readiness `+6.0` requires an owned `pha_canh` talisman, grade-4 pill preview
/// matches live execution, and live breakthrough success resets `failed_pills == 0`.
#[test]
fn t025_readiness_talisman_ownership_grade4_pill_and_success_resets_failed_pills()
-> Result<(), String> {
    let gd = real_gd()?;
    let bar_qr = sim_rules::cultivation::ladder::bar_cost(&gd, 0);
    let mut host = SimHost::new(250701);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            250701,
            "tan_tu",
            "balanced",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    let pid = player_pid(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.level = 10;
        p.stage = 3;
        p.tu_vi = bar_qr;
        p.tam_ma = 0.0;
        p.failed_pills = 4;
    }
    // Remove any starter talismans and add a grade-4 (quality = 4) Trúc Cơ Đan.
    let old_items: Vec<ItemId> = host.db().items_by_owner(&pid.to_string()).to_vec();
    for iid in old_items {
        if host
            .db()
            .items
            .get(iid)
            .is_some_and(|it| it.kind.as_deref() == Some("talisman"))
        {
            host.db_mut().items.remove(iid);
        }
    }
    let pill_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc pill")?;
    host.db_mut().upsert_item(
        pill_id,
        ItemRecord {
            id: pill_id.to_string(),
            template_id: Some("truc_co_dan".to_owned()),
            name: Some("Trúc Cơ Đan".to_owned()),
            kind: Some("pill".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(2.0),
            quality: Some(json!(4)),
            ..ItemRecord::default()
        },
    );

    let Reply::CharacterDetail(cv_no_tal) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (no talisman)".into());
    };
    let q_no_tal = cv_no_tal
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (no talisman)")?;
    // Verify grade-4 pill preview matches `sim_rules::breakthrough_chance(..., pill_rank = 4)`.
    let p_snap = host.db().people.get(pid).ok_or("player missing")?;
    let sh = build_full_sheet(p_snap, host.db(), &gd, CompileGraphs::default());
    let expected_g4 = breakthrough_chance(p_snap, &gd, &sh, 4, false, 0.0).total * 100.0;
    let expected_g3 = breakthrough_chance(p_snap, &gd, &sh, 3, false, 0.0).total * 100.0;
    assert!(
        (q_no_tal.chance_pct - expected_g4).abs() < 1e-6 && expected_g4 > expected_g3,
        "grade-4 pill preview ({}) must match live grade-4 ({expected_g4}) > grade-3 ({expected_g3})",
        q_no_tal.chance_pct
    );

    // Now grant an owned `pha_canh` talisman: readiness_score_pct must increase by exact +6.0.
    let tal_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc talisman")?;
    host.db_mut().upsert_item(
        tal_id,
        ItemRecord {
            id: tal_id.to_string(),
            template_id: Some("pha_canh".to_owned()),
            name: Some("Phá Cảnh Phù".to_owned()),
            kind: Some("talisman".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let Reply::CharacterDetail(cv_tal) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (with talisman)".into());
    };
    let q_tal = cv_tal
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (with talisman)")?;
    let score_no_tal = q_no_tal.readiness_score_pct.ok_or("score no tal")?;
    let score_tal = q_tal.readiness_score_pct.ok_or("score tal")?;
    assert!(
        (score_tal - score_no_tal - 6.0).abs() < 1e-6,
        "owning pha_canh talisman must add exact +6.0 readiness ({score_no_tal} -> {score_tal})"
    );

    // Find a seed where live AttemptBreakthrough succeeds and assert `failed_pills` resets to 0.
    let mut succeeded = false;
    for seed in 250_710_u64..250_740_u64 {
        let mut h = SimHost::new(seed);
        h.attach_game_data(Arc::clone(&gd));
        let _ = post_cmd(
            &mut h,
            new_game_cmd(
                seed,
                "tan_tu",
                "balanced",
                "standard",
                Some("continue"),
                Some("thien_dinh"),
                None,
            ),
        )?;
        h.session_mut().pending_perk_offer.clear();
        let pp = player_pid(&h)?;
        if let Some(p) = h.db_mut().people.get_mut(pp) {
            p.realm_index = 0;
            p.level = 10;
            p.stage = 3;
            p.tu_vi = bar_qr;
            p.tam_ma = 0.0;
            p.failed_pills = 5;
        }
        let pid_item = ItemId::from_u32(h.db_mut().alloc_id("items")).ok_or("alloc pill")?;
        h.db_mut().upsert_item(
            pid_item,
            ItemRecord {
                id: pid_item.to_string(),
                template_id: Some("truc_co_dan".to_owned()),
                name: Some("Trúc Cơ Đan".to_owned()),
                kind: Some("pill".to_owned()),
                owner_id: Some(pp.to_string()),
                qty: Some(1.0),
                quality: Some(json!(4)),
                ..ItemRecord::default()
            },
        );
        let _ = post_cmd(
            &mut h,
            Command::AttemptBreakthrough {
                pill_item_id: Some(pid_item.to_string()),
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: None,
            },
        )?;
        if let Some(p) = h.db().people.get(pp)
            && p.realm_index == 1
        {
            assert_eq!(p.failed_pills, 0, "success must reset failed_pills to 0");
            succeeded = true;
            break;
        }
    }
    assert!(succeeded, "expected breakthrough success across 30 seeds");
    Ok(())
}

/// `RC-W6AR4-06`: `"S1"` & `"s01"` join `s1` deterministically, `"s+1"`/`"s0"` return
/// `unknown_starting_sect`, and `None`/`Some("auto")`/`Some("random")` share identical `sim_hash` & `sect_id`.
#[test]
fn t028_starting_sect_id_normalization_and_auto_random_determinism() -> Result<(), String> {
    let gd = real_gd()?;
    for good in ["s1", "S1", "s01"] {
        let mut h = SimHost::new(280601);
        h.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut h,
            new_game_cmd(
                280601,
                "tong_mon",
                "balanced",
                "standard",
                Some("continue"),
                Some("thien_dinh"),
                Some(good),
            ),
        )?;
        assert!(matches!(rep, Reply::WorldSummary(_)), "{good} got {rep:?}");
        let pid = player_pid(&h)?;
        let sect_id = h
            .db()
            .people
            .get(pid)
            .and_then(|p| p.sect_id.as_deref())
            .ok_or("missing sect_id")?;
        assert_eq!(sect_id, "s1", "input {good} must resolve to s1");
    }

    for bad in ["s+1", "s0", "S-1"] {
        let mut h = SimHost::new(280602);
        h.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut h,
            new_game_cmd(
                280602,
                "tong_mon",
                "balanced",
                "standard",
                Some("continue"),
                Some("thien_dinh"),
                Some(bad),
            ),
        )?;
        match rep {
            Reply::Error { error } => assert_eq!(error.code, "unknown_starting_sect"),
            other => {
                return Err(format!(
                    "{bad} expected unknown_starting_sect, got {other:?}"
                ));
            }
        }
    }

    let mut hashes = Vec::new();
    let mut sects = Vec::new();
    for opt in [None, Some("auto"), Some("random")] {
        let mut h = SimHost::new(280603);
        h.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut h,
            new_game_cmd(
                280603,
                "tong_mon",
                "balanced",
                "standard",
                Some("continue"),
                Some("thien_dinh"),
                opt,
            ),
        )?;
        assert!(matches!(rep, Reply::WorldSummary(_)));
        let pid = player_pid(&h)?;
        hashes.push(h.sim_hash());
        sects.push(
            h.db()
                .people
                .get(pid)
                .and_then(|p| p.sect_id.clone())
                .ok_or("sect_id missing")?,
        );
    }
    assert_eq!(hashes[0], hashes[1]);
    assert_eq!(hashes[0], hashes[2]);
    assert_eq!(sects[0], sects[1]);
    assert_eq!(sects[0], sects[2]);
    Ok(())
}

/// `RC-W6AR4-02`: A Turn-1 fatal event duel must NOT retain `"duel_defeat_wound"` or unlock
/// `"ol_scarred_survivor"`, while a pre-existing scar DOES persist and unlock `"ol_scarred_survivor"`.
#[test]
fn t029_fatal_event_duel_does_not_unlock_scarred_survivor() -> Result<(), String> {
    let gd = real_gd()?;
    for pre_scarred in [false, true] {
        let mut host = SimHost::new(290201);
        host.attach_game_data(Arc::clone(&gd));
        let _ = post_cmd(
            &mut host,
            new_game_cmd(
                290201,
                "tan_tu",
                "balanced",
                "turbulent_jianghu",
                Some("one_life"),
                Some("thien_dinh"),
                None,
            ),
        )?;
        host.session_mut().pending_perk_offer.clear();
        let pid = player_pid(&host)?;
        let boss = host
            .db()
            .living()
            .iter()
            .copied()
            .find(|&id| {
                id != pid
                    && host
                        .db()
                        .people
                        .get(id)
                        .is_some_and(|o| !o.is_beast && o.realm_index >= 4)
            })
            .ok_or("missing realm-4 boss")?;
        if pre_scarred && let Some(p) = host.db_mut().people.get_mut(pid) {
            p.extras.insert(
                "scars".to_owned(),
                json!([{
                    "id": "qi_deviation",
                    "label": "Qi Deviation Backlash",
                    "year": 1200,
                    "source_name": null,
                    "severity": "grave"
                }]),
            );
        }
        let live = LiveEvent {
            template_id: "ev_t029_fatal_duel".to_owned(),
            source: "pulse".to_owned(),
            title: "Fatal Ambush".to_owned(),
            text: "A Deity Transformation master strikes.".to_owned(),
            root_id: pid.to_string(),
            npc_id: boss.to_string(),
            choices: vec![EventChoice {
                id: "stand".to_owned(),
                label: "Stand and fight".to_owned(),
                check: EventCheck::Combat {
                    enemy_id: boss.to_string(),
                    base_prob: 0.01,
                    situation: "foreseen".to_owned(),
                    mercy_allowed: false,
                    no_heal: true,
                },
                on_success: ChoiceOutcome::default(),
                on_failure: ChoiceOutcome {
                    text: "You fall in battle.".to_owned(),
                    effects: vec![EventEffect::Custom {
                        effect_type: "khi_huyet_loss_pct".to_owned(),
                        payload: json!({ "pct": 100.0 }),
                    }],
                },
                tags: vec!["combat".to_owned()],
                ..EventChoice::default()
            }],
            ..LiveEvent::default()
        };
        store_pending_event(host.db_mut(), &live);
        host.session_mut().pending_event = live_event_to_pending_json(&live);
        let rep = post_cmd(
            &mut host,
            Command::ResolveEventChoice {
                event_id: "ev_t029_fatal_duel".to_owned(),
                choice_id: "stand".to_owned(),
                use_check_talisman: None,
                prep_preset: Some("foreseen".to_owned()),
            },
        )?;
        assert!(
            !matches!(rep, Reply::Error { .. }),
            "resolve failed: {rep:?}"
        );
        assert!(host.session().life_over, "fatal duel must end life");
        let earned: Vec<&str> = host
            .session()
            .last_death
            .get("one_life_milestones_earned")
            .and_then(Value::as_array)
            .map(|a| a.iter().filter_map(Value::as_str).collect())
            .unwrap_or_default();
        let scars = host
            .db()
            .people
            .get(pid)
            .and_then(|p| p.extras.get("scars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if !pre_scarred {
            assert!(
                scars.is_empty(),
                "fatal event duel must pop trailing defeat wound scar: {scars:?}"
            );
            assert!(
                !earned.contains(&"ol_scarred_survivor"),
                "Turn-1 death without surviving must NOT unlock ol_scarred_survivor: {earned:?}"
            );
        } else {
            assert_eq!(scars.len(), 1);
            assert_eq!(
                scars[0].get("id").and_then(Value::as_str),
                Some("qi_deviation")
            );
            assert!(
                earned.contains(&"ol_scarred_survivor"),
                "pre-existing scar must still unlock ol_scarred_survivor: {earned:?}"
            );
        }
    }
    Ok(())
}

/// `RC-W6AR4-03`: Verify `ironman_lethal` stakes & Vietnamese localization across
/// `RunPracticeFight` (false), friendly `spar` (false), and real `provoke_duel` (true).
#[test]
fn t029_playback_ironman_lethal_stakes_and_locale_accuracy() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(290301);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290301,
            "tan_tu",
            "balanced",
            "turbulent_jianghu",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    let _ = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: SettingsPatch {
                locale: Some("vi".to_owned()),
                ..SettingsPatch::default()
            },
        },
    )?;
    let pid = player_pid(&host)?;
    let player_loc = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .ok_or("player location missing")?;
    let npcs: Vec<PersonId> = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&id| {
            id != pid
                && host
                    .db()
                    .people
                    .get(id)
                    .is_some_and(|o| !o.is_beast && o.realm_index >= 1)
        })
        .take(2)
        .collect();
    let (npc, npc_duel) = (
        *npcs.first().ok_or("missing realm>=1 NPC 1")?,
        *npcs.get(1).ok_or("missing realm>=1 NPC 2")?,
    );
    for target in [npc, npc_duel] {
        if let Some(o) = host.db_mut().people.get_mut(target) {
            o.location_id = Some(player_loc.clone());
            o.realm_index = 1; // +1 realm over QR player.
            o.met_player = Some(true);
            o.attitude = Some(json!(80.0));
        }
    }

    // 1. RunPracticeFight: zero-stakes (`ironman_lethal == false`) and Vietnamese headline.
    let Reply::FightPlayback(pb_prac) = post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: Some(npc.to_string()),
            seed: U64Str::from_u64(3031),
            opponent_tier: None,
            exclude_consumables: Some(true),
        },
    )?
    else {
        return Err("expected FightPlayback (practice)".into());
    };
    let o_prac = pb_prac
        .realm_gap_omen
        .as_ref()
        .ok_or("missing practice omen")?;
    assert!(!o_prac.ironman_lethal);
    assert!(
        o_prac.headline.contains("Cảnh Giác")
            || o_prac.headline.contains("Hiểm Triệu")
            || o_prac.headline.contains("Hung Hiểm")
            || o_prac.headline.contains("Hung Triệu"),
        "expected Vietnamese practice omen, got '{}'",
        o_prac.headline
    );

    // 2. Friendly spar (`spar_*`): non-lethal (`ironman_lethal == false`) and Vietnamese headline.
    let spar_rep = post_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: npc.to_string(),
            verb: "spar".to_owned(),
            note: None,
        },
    )?;
    assert!(
        !matches!(spar_rep, Reply::Error { .. }),
        "spar failed: {spar_rep:?}"
    );
    let Reply::FightPlayback(pb_spar) =
        query_view(&mut host, ViewReq::FightPlayback { fight_id: None })?
    else {
        return Err("expected FightPlayback (spar)".into());
    };
    assert!(
        pb_spar.fight_id.starts_with("spar_"),
        "got {} (spar_rep={spar_rep:?})",
        pb_spar.fight_id
    );
    let o_spar = pb_spar.realm_gap_omen.as_ref().ok_or("missing spar omen")?;
    assert!(!o_spar.ironman_lethal);

    // 3. Real live duel (`provoke_duel_*`): lethal (`ironman_lethal == true`), +1 realm escalates
    //    to `"perilous"`, and headline is localized in Vietnamese (`"Độc Mệnh"`).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    sim_story::events::pulse::clear_pending_event(host.db_mut());
    host.session_mut().pending_event = Value::Null;
    let prov_rep = post_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: npc_duel.to_string(),
            verb: "provoke".to_owned(),
            note: None,
        },
    )?;
    assert!(
        !matches!(prov_rep, Reply::Error { .. }),
        "provoke failed: {prov_rep:?}"
    );
    let Reply::FightPlayback(pb_duel) =
        query_view(&mut host, ViewReq::FightPlayback { fight_id: None })?
    else {
        return Err("expected FightPlayback (provoke_duel)".into());
    };
    assert!(
        pb_duel.fight_id.starts_with("provoke_duel_"),
        "got {}",
        pb_duel.fight_id
    );
    let o_duel = pb_duel.realm_gap_omen.as_ref().ok_or("missing duel omen")?;
    assert!(
        o_duel.ironman_lethal,
        "live duel in One-Life must set ironman_lethal=true"
    );
    assert_eq!(o_duel.severity, "perilous");
    assert!(
        o_duel.headline.contains("Độc Mệnh"),
        "expected Vietnamese One-Life omen, got '{}'",
        o_duel.headline
    );
    Ok(())
}

/// `RC-W6AR4-04`: Full `One-Life #1 -> One-Life #2 (0 double-credit, bank preserved) -> Continue #1
/// (redeems 8 Karma, spendable in SucceedLife!) -> Continue #2 (0 Karma)` E2E flow.
#[test]
fn t029_one_life_karma_persists_to_continue_without_double_crediting() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(290401);
    host.attach_game_data(Arc::clone(&gd));

    // One-Life #1: unlock all 6 milestones and die of old age.
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290401,
            "tan_tu",
            "balanced",
            "cataclysmic_chaos",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    let pid1 = player_pid(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid1) {
        p.realm_index = 1;
        p.age = 500.0;
        p.extras.insert("duel_wins".to_owned(), json!(4.0));
        p.extras.insert("best_win_streak".to_owned(), json!(3.0));
        p.extras.insert(
            "scars".to_owned(),
            json!([{"id": "qi_deviation", "label": "Scar", "year": 1205, "severity": "grave"}]),
        );
    }
    let _ = post_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )?;
    assert!(host.session().life_over);
    assert!(host.session().karma >= 8);
    assert_eq!(
        host.session()
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64),
        Some(8)
    );
    let _ = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;

    // One-Life #2: bank preserved at 8, second death earns 0 duplicate milestone Karma.
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290402,
            "tan_tu",
            "balanced",
            "cataclysmic_chaos",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    assert_eq!(
        host.session()
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64),
        Some(8),
        "intermediate One-Life run must preserve one_life_karma_bank"
    );
    let pid2 = player_pid(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid2) {
        p.realm_index = 1;
        p.age = 500.0;
        p.extras.insert("duel_wins".to_owned(), json!(4.0));
        p.extras.insert("best_win_streak".to_owned(), json!(3.0));
        p.extras.insert(
            "scars".to_owned(),
            json!([{"id": "qi_deviation", "label": "Scar", "year": 1205, "severity": "grave"}]),
        );
    }
    let _ = post_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )?;
    assert!(
        host.session()
            .last_death
            .get("one_life_milestones_earned")
            .is_none(),
        "second One-Life death must NOT double-credit already unlocked milestones"
    );
    assert_eq!(
        host.session()
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64),
        Some(8)
    );
    let _ = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;

    // Continue #1 (clean Fated): redeems full 8 Karma, bank zeroes to 0, spendable in SucceedLife!
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290403,
            "tan_tu",
            "balanced",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    assert_eq!(host.session().karma, 8);
    assert_eq!(
        host.session()
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64),
        Some(0)
    );
    let Reply::CodexState(codex_c1) = query_view(&mut host, ViewReq::CodexState)? else {
        return Err("expected CodexState (continue #1)".into());
    };
    assert_eq!(codex_c1.karma_total, Some(8));
    // Die and spend banked Karma on extra_perks in SucceedLife (rebirth)!
    let pid3 = player_pid(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid3) {
        p.age = 500.0;
    }
    let _ = post_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )?;
    let karma_before_spend = host.session().karma;
    let succ = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(2),
            rebirth_name: Some("Reborn Cultivator".to_owned()),
            rebirth_gender: Some("male".to_owned()),
            rebirth_birth_mode: Some("thien_dinh".to_owned()),
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    assert!(
        !matches!(succ, Reply::Error { .. }),
        "SucceedLife failed: {succ:?}"
    );
    assert!(
        host.session().karma < karma_before_spend,
        "redeemed Karma must be spendable in SucceedLife ({karma_before_spend} -> {})",
        host.session().karma
    );

    // Continue #2: bank already redeemed -> starts with 0 Karma (strictly 1x payout).
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290404,
            "tan_tu",
            "balanced",
            "standard",
            Some("continue"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    assert_eq!(
        host.session().karma,
        0,
        "second Continue must receive 0 Karma"
    );
    Ok(())
}

/// `RC-W6AR4-05`: `NewGame { storyteller_preset: "custom", ... }` returns `WorldSummary` while
/// tainting `cheated`, `ironman_one_life`, and `CodexStateView.eligibility` (even if `cheated` is cleared).
#[test]
fn t029_custom_storyteller_preset_taints_fated_and_ironman() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(290501);
    host.attach_game_data(Arc::clone(&gd));
    let rep = post_cmd(
        &mut host,
        new_game_cmd(
            290501,
            "tan_tu",
            "balanced",
            "custom",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    assert!(
        matches!(rep, Reply::WorldSummary(_)),
        "custom preset must return WorldSummary"
    );
    assert!(host.session().cheated);
    let pid = player_pid(&host)?;

    for clear_cheated in [false, true] {
        if clear_cheated {
            host.session_mut().cheated = false;
        }
        let Reply::PlayerHudSummary(hud) = query_view(
            &mut host,
            ViewReq::PlayerHudSummary {
                person_id: Some(pid.to_string()),
            },
        )?
        else {
            return Err("expected PlayerHudSummary".into());
        };
        assert_eq!(hud.ironman_one_life, Some(false));
        let Reply::CharacterDetail(cv) = query_view(
            &mut host,
            ViewReq::CharacterDetail {
                person_id: Some(pid.to_string()),
            },
        )?
        else {
            return Err("expected CharacterDetail".into());
        };
        assert_eq!(cv.ironman_one_life, Some(false));
        let Reply::CodexState(codex) = query_view(&mut host, ViewReq::CodexState)? else {
            return Err("expected CodexState".into());
        };
        let elig = codex.eligibility.as_ref().ok_or("missing eligibility")?;
        assert!(!elig.can_earn_normal);
        assert!(!elig.can_earn_one_life);
        assert!(!elig.can_earn_tribulation);
        assert!(elig.reasons.iter().any(|r| r == "storyteller_tainted"));
    }
    Ok(())
}

/// `R4-P2-03`: Full `TTD2` round-trip (`sim_hash` invariance + persistence of scars, streaks,
/// milestones, karma bank, and `failed_pills`) + friendly spar/practice vs real duel isolation.
#[test]
fn t029_ttd2_roundtrip_and_spar_vs_real_duel_isolation() -> Result<(), String> {
    let gd = real_gd()?;
    let mut host = SimHost::new(290801);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        new_game_cmd(
            290801,
            "tan_tu",
            "balanced",
            "turbulent_jianghu",
            Some("one_life"),
            Some("thien_dinh"),
            None,
        ),
    )?;
    host.session_mut().pending_perk_offer.clear();
    let pid = player_pid(&host)?;
    let loc = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .ok_or("missing location")?;
    let npcs: Vec<PersonId> = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&id| id != pid && host.db().people.get(id).is_some_and(|o| !o.is_beast))
        .take(2)
        .collect();
    let (npc, npc_duel) = (
        *npcs.first().ok_or("missing npc 1")?,
        *npcs.get(1).ok_or("missing npc 2")?,
    );
    for target in [npc, npc_duel] {
        if let Some(o) = host.db_mut().people.get_mut(target) {
            o.location_id = Some(loc.clone());
            o.realm_index = 0;
            o.met_player = Some(true);
            o.attitude = Some(json!(80.0));
        }
    }

    // 1. Practice fight & friendly spar MUST NOT mutate duel_wins/duel_losses/win_streak/scars.
    let _ = post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: Some(npc.to_string()),
            seed: U64Str::from_u64(8081),
            opponent_tier: None,
            exclude_consumables: Some(true),
        },
    )?;
    let spar_rep = post_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: npc.to_string(),
            verb: "spar".to_owned(),
            note: None,
        },
    )?;
    assert!(
        !matches!(spar_rep, Reply::Error { .. }),
        "spar failed: {spar_rep:?}"
    );
    let Reply::CharacterDetail(cv_pre) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (post-spar)".into());
    };
    assert_eq!(cv_pre.duel_wins, Some(0));
    assert_eq!(cv_pre.duel_losses, Some(0));
    assert_eq!(cv_pre.duel_win_streak, Some(0));
    assert!(cv_pre.scars.as_deref().is_none_or(<[_]>::is_empty));

    // 2. Real `provoke` duel MUST update either duel_wins or duel_losses (+ scar on loss).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
        p.failed_pills = 3;
    }
    host.session_mut().season_time_used = 0.0;
    let prov_rep = post_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: npc_duel.to_string(),
            verb: "provoke".to_owned(),
            note: None,
        },
    )?;
    assert!(
        !matches!(prov_rep, Reply::Error { .. }),
        "provoke failed: {prov_rep:?}"
    );
    let Reply::CharacterDetail(cv_post) = query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (post-duel)".into());
    };
    assert_eq!(
        cv_post.duel_wins.unwrap_or(0) + cv_post.duel_losses.unwrap_or(0),
        1,
        "real provoke_duel must record win or loss"
    );

    // 3. TTD2 snapshot round-trip preserves exact sim_hash + all T-025/T-029 fields!
    host.session_mut().knowledge.insert(
        "one_life_milestones_unlocked".to_owned(),
        json!(["ol_first_blood"]),
    );
    host.session_mut()
        .knowledge
        .insert("one_life_karma_bank".to_owned(), json!(5));
    let hash_before = host.sim_hash();
    let Reply::SaveSnapshot { ttd2_base64, .. } = post_cmd(&mut host, Command::SaveSnapshot)?
    else {
        return Err("expected SaveSnapshot".into());
    };
    let mut host2 = SimHost::new(999_999);
    host2.attach_game_data(Arc::clone(&gd));
    let load_rep = post_cmd(
        &mut host2,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    )?;
    assert!(
        !matches!(load_rep, Reply::Error { .. }),
        "LoadTtd2 failed: {load_rep:?}"
    );
    assert_eq!(
        host2.sim_hash(),
        hash_before,
        "TTD2 round-trip must preserve sim_hash"
    );
    assert_eq!(host2.db().people.get(pid).map(|p| p.failed_pills), Some(3));
    assert_eq!(
        host2
            .session()
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64),
        Some(5)
    );
    let Reply::CharacterDetail(cv_rt) = query_view(
        &mut host2,
        ViewReq::CharacterDetail {
            person_id: Some(pid.to_string()),
        },
    )?
    else {
        return Err("expected CharacterDetail (post-load)".into());
    };
    assert_eq!(cv_rt.duel_wins, cv_post.duel_wins);
    assert_eq!(cv_rt.duel_losses, cv_post.duel_losses);
    assert_eq!(cv_rt.duel_win_streak, cv_post.duel_win_streak);
    assert_eq!(cv_rt.duel_best_streak, cv_post.duel_best_streak);
    assert_eq!(cv_rt.scars, cv_post.scars);
    assert_eq!(cv_rt.ironman_one_life, Some(true));
    Ok(())
}
