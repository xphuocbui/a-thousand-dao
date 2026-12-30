//! Wave 4A `T-048` regression tests:
//! 1. Phù Bảo ink cost tuned to `0.90 × V_appraised` (`~1.07–1.09×` total incl. materials, zero
//!    sell arbitrage, strictly ink-cut-exempt), matching live `multi_begin` escrow to the exact LT.
//! 2. Authoritative `RefiningDetailView` & `TalismanDetailView` craft/seal/venue bonus quotes
//!    (closing `RC24-001` Refining/Talisman client-math seams, incl. `refine_grade_chance` fix and
//!    Formula B alchemy `ingredients_ready`).
//! 3. Structured `CraftOutcomeDto` on `Reply::ActionAck` (custom forge, named/upgrade `safe_fail`,
//!    natal attune, alchemy, Phù Bảo `multi_step`) and `Reply::SeasonReport` (`DrawTalisman`).

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{Command, CraftOutcomeDto, Reply, TurnVerb, ViewReq, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_entities::SkillEntryRecord;
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord,
};
use sim_rules::crafting::talismans::{ink_cost_full, round_half_up};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn build_workshop_host(
    seed: u64,
    gd: Arc<GameData>,
    realm_index: i64,
    stones: f64,
) -> Result<(SimHost, PersonId), Box<dyn Error>> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let nz = NonZeroU32::MIN;
    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut().regions.insert_with_id(RegionId::new(nz), reg);
    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Đan Đỉnh Phong","region_id":"r1","kind":"town","type":"tran","market":true,"qi":{"density":1.5,"layer1":{"p1":{"earth_fire_furnace":{"level":3},"talisman_altar":{"level":3}}}}}"#,
    )?;
    host.db_mut().places.insert_with_id(PlaceId::new(nz), pl);
    let pid = PersonId::new(nz);
    let mut p: PersonRecord = serde_json::from_str(&format!(
        r#"{{"id":"p1","name":"Hàn Lập","alive":true,"is_player":true,"realm_index":{realm_index},"level":25,"level_peak":25,"age":45.0,"vitality":1.0,"location_id":"l1","home_id":"l1","thien_phu":{{"ngo_tinh":75,"can_cot":70,"than_hon":80,"khi_van":85,"dao_tam":70,"mi_luc":60,"nghi_luc":65}},"linh_can":{{"elements":{{"kim":70,"hoa":80,"thuy":60,"moc":50,"tho":40}},"variants":{{}},"road":{{}}}}}}"#
    ))?;
    let mut skills = sim_core::OrdMap::new();
    skills.insert(
        "luyen_khi".to_owned(),
        SkillEntryRecord {
            level: 5,
            xp: 120.0,
        },
    );
    skills.insert(
        "dan_dao".to_owned(),
        SkillEntryRecord { level: 5, xp: 80.0 },
    );
    skills.insert(
        "phu_luc".to_owned(),
        SkillEntryRecord { level: 6, xp: 50.0 },
    );
    p.skills = Some(skills);
    p.traits = vec![json!("calligrapher")];
    p.known_talisman_patterns = vec![
        json!("hoa_dan"),
        json!("kim_quang_thu"),
        json!("phu_bao_t2"),
        json!("phu_bao_t3"),
        json!("phu_bao_t4"),
    ];
    host.db_mut().upsert_person(pid, p);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, stones);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 200_000.0);
    host.db_mut().ledger.begin_season(&[pid], &[]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));
    Ok((host, pid))
}

fn give_item(host: &mut SimHost, rec: ItemRecord) -> Result<String, Box<dyn Error>> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc item")?;
    let id_s = iid.to_string();
    let mut r = rec;
    r.id = id_s.clone();
    r.owner_id = Some("p1".to_owned());
    host.db_mut().upsert_item(iid, r);
    Ok(id_s)
}

fn first_sealable_art(gd: &GameData) -> Result<(String, String), Box<dyn Error>> {
    for (_, key, art) in gd.combat_arts.iter() {
        if sim_rules::crafting::talismans::is_sealable_art(art).is_ok() {
            let raw = if !art.element.is_empty() {
                art.element.as_str()
            } else {
                art.fields
                    .get("element")
                    .and_then(sim_data::DataVal::as_str)
                    .unwrap_or("hoa")
            };
            let elem = sim_rules::crafting::talismans::map_engine_element(raw).to_owned();
            return Ok((key.to_owned(), elem));
        }
    }
    Err("no sealable art found in combat_arts".into())
}

fn grant_sealable_technique(
    host: &mut SimHost,
    pid: PersonId,
    art_id: &str,
) -> Result<(), Box<dyn Error>> {
    let te = serde_json::from_value(json!({
        "id": "tech_seal_test",
        "layer": 5,
        "def": {
            "id": "tech_seal_test",
            "name": "Seal Test Manual",
            "abilities": [{ "ability_id": art_id, "unlock_layer": 1.0 }]
        }
    }))?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.techniques.insert("tech_seal_test".to_owned(), te);
    }
    Ok(())
}

#[test]
fn t048_phu_bao_ink_cost_is_90pct_appraised_and_matches_live_escrow() -> Res {
    let gd = load_gd()?;
    // Verify canonical T2/T3/T4 Phù Bảo ink pricing (`phu_bao_ink_frac = 0.90`).
    let expected = [
        (
            2_usize,
            35.0_f64,
            2_100_i64,
            6_300.0_f64,
            5_670_i64,
            1_200.0_f64,
        ),
        (3_usize, 200.0, 12_000, 36_000.0, 32_400, 6_400.0),
        (4_usize, 1200.0, 72_000, 216_000.0, 194_400, 36_000.0),
    ];
    for &(tier, scale, unit_val, appraised, exp_ink, exp_v_mat) in &expected {
        assert_eq!(round_half_up(60.0 * scale), unit_val);
        let ink = ink_cost_full(&gd, unit_val, 0.0, 0, true, 3.0, 0.0);
        assert_eq!(
            ink, exp_ink,
            "tier {tier} Phù Bảo ink must be 0.90 × V_appraised"
        );
        // Ink-cut exemption: high Thủy purity, Lv.5 altar, and -30% stat MUST NOT reduce Phù Bảo ink.
        let ink_with_cuts = ink_cost_full(&gd, unit_val, 100.0, 5, true, 3.0, -30.0);
        assert_eq!(
            ink_with_cuts, exp_ink,
            "Phù Bảo ink must remain ink-cut-exempt"
        );
        // Total crafting cost (ink + structural materials) is ~1.07-1.09× appraised value,
        // safely above the 0.60× collector payout (zero sell arbitrage).
        let total_ratio = (ink as f64 + exp_v_mat) / appraised;
        assert!(
            (0.90..=1.15).contains(&total_ratio),
            "tier {tier} total/appraised ratio {total_ratio:.3} out of ~0.9-1.15 range"
        );
        assert!(
            (ink as f64) > appraised * 0.60,
            "tier {tier} ink must exceed 0.60x collector payout"
        );
    }

    // Live view quote vs live `multi_begin` escrow debit parity.
    let (mut host, pid) = build_workshop_host(48_001, Arc::clone(&gd), 2, 20_000.0)?;
    let (art_id, art_elem) = first_sealable_art(&gd)?;
    grant_sealable_technique(&mut host, pid, &art_id)?;
    let mat_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("tinh_thiet".to_owned()),
            name: Some("Tinh Thiết".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(if art_elem.is_empty() {
                "hoa".to_owned()
            } else {
                art_elem
            }),
            rarity: Some(4),
            value: Some(1_200.0),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    )?;

    let Reply::TalismanDetail(tv) = post_view(&mut host, ViewReq::TalismanDetail)? else {
        return Err("expected TalismanDetail".into());
    };
    let pb_quotes = &tv.phu_bao_quotes;
    assert_eq!(pb_quotes.len(), 3, "must emit T2..=T4 Phù Bảo tier quotes");
    let q2 = pb_quotes
        .iter()
        .find(|q| q.tier == 2)
        .ok_or("missing T2 quote")?;
    assert_eq!(q2.max_charges, 3);
    assert_eq!(q2.uses_per_fight, 1);
    assert!((q2.appraised_value_lt - 6_300.0).abs() < 1e-6);
    assert!((q2.ink_escrow_lt - 5_670.0).abs() < 1e-6);
    assert!((q2.v_mat_req - 1_200.0).abs() < 1e-6);
    assert!(q2.can_seal, "T2 Phù Bảo should be sealable: {q2:?}");

    let bal_before = host.db().ledger.balance(&Holder::Player);
    let begin_rep = post_cmd(
        &mut host,
        Command::RefiningOp {
            op: "multi_begin".to_owned(),
            item_id: None,
            recipe_id: Some("seal_phu_bao".to_owned()),
            tier: Some(3), // 1-based wire tier 3 -> tier_idx 2 (Kim Đan)
            material_ids: vec![mat_id],
            extra_key: Some(art_id),
            variant_elem: None,
            bound: None,
        },
    )?;
    assert!(
        matches!(begin_rep, Reply::ActionAck { .. }),
        "multi_begin should succeed, got {begin_rep:?}"
    );
    let debited = bal_before - host.db().ledger.balance(&Holder::Player);
    assert!(
        (debited - q2.ink_escrow_lt).abs() < 1e-6,
        "live escrow debit ({debited}) must match quoted ink_escrow_lt ({})",
        q2.ink_escrow_lt
    );
    Ok(())
}

#[test]
fn t048_refining_and_talisman_views_emit_authoritative_quotes() -> Res {
    let gd = load_gd()?;
    let (mut host, _pid) = build_workshop_host(48_002, Arc::clone(&gd), 2, 10_000.0)?;

    // 1. RefiningDetailView authoritative venue + 5 tier quotes + Formula B alchemy readiness.
    let Reply::RefiningDetail(rv_before) = post_view(&mut host, ViewReq::RefiningDetail)? else {
        return Err("expected RefiningDetail".into());
    };
    let venue = rv_before
        .venue_quote
        .as_ref()
        .ok_or("missing refining venue_quote")?;
    assert_eq!(venue.facility_kind, "home_furnace");
    assert!(venue.at_home);
    assert_eq!(venue.home_work_level, 3);
    assert!(venue.fire_fuel_cut_pct > 0.0);
    assert!((venue.kim_purity - 70.0).abs() < 1e-6);
    assert!((venue.hoa_purity - 80.0).abs() < 1e-6);
    assert_eq!(venue.skill_level, 5);
    assert!(venue.skill_next_xp > 0.0);
    assert!(venue.p_crit_pct > 0.0);

    let tier_quotes = &rv_before.forge_tier_quotes;
    assert_eq!(tier_quotes.len(), 5, "must emit T0..=T4 forge tier quotes");
    for tq in tier_quotes {
        assert!(tq.v_mat_req > 0.0);
        assert!(tq.unbound_fuel_lt > 0.0);
        assert!(tq.personal_fuel_lt > 0.0);
        let expected_savings = (tq.unbound_fuel_lt - tq.personal_fuel_lt).max(0.0);
        assert!(
            (expected_savings - tq.personal_savings_lt).abs() < 1e-6,
            "tier {} personal_savings_lt mismatch: expected {expected_savings}, got {}",
            tq.tier,
            tq.personal_savings_lt
        );
        assert_eq!(tq.grade_probs.len(), (tq.grade_cap as usize) + 1);
        let psum: f64 = tq.grade_probs.iter().sum();
        assert!(
            (psum - 1.0).abs() < 1e-3,
            "grade probs on tier {} must sum to ~1.0, got {psum}",
            tq.tier
        );
    }

    // Alchemy recipe readiness: starts false without herbs, flips true once required herbs exist.
    let (alch_id, _) = gd
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| !r.ingredients.is_empty())
        .map(|(_, k, r)| (k.to_owned(), r))
        .ok_or("no alchemy recipe with ingredients")?;
    let rec_before = rv_before
        .recipes
        .iter()
        .find(|r| r.recipe_id == alch_id)
        .ok_or("missing alchemy recipe in view")?;
    assert_eq!(rec_before.ingredients_ready, Some(false));
    assert!(rec_before.success_rate > 0.0);
    assert!(rec_before.fuel_lt.is_some());

    // Grant abundant mature herbs covering every element + main herb for `alch_id`.
    if let Some(parsed) = sim_rules::crafting::alchemy::recipe_from_gd(&gd, &alch_id) {
        for ing in &parsed.ingredients {
            match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty,
                } => {
                    give_item(
                        &mut host,
                        ItemRecord {
                            template_id: Some(herb_id.clone()),
                            name: Some(herb_id.clone()),
                            kind: Some("herb".to_owned()),
                            age: Some((*min_age + 50.0).max(50.0)),
                            qty: Some(f64::from(*qty) + 2.0),
                            value: Some(100.0),
                            ..ItemRecord::default()
                        },
                    )?;
                }
                sim_rules::crafting::alchemy::RecipeIngredient::ElementValue {
                    element, ..
                } => {
                    if let Some((_, hk, _)) = gd.items_herbs.herbs.iter().find(|(_, _, h)| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    }) {
                        give_item(
                            &mut host,
                            ItemRecord {
                                template_id: Some(hk.to_owned()),
                                name: Some(hk.to_owned()),
                                kind: Some("herb".to_owned()),
                                age: Some(200.0),
                                qty: Some(2.0),
                                value: Some(500.0),
                                ..ItemRecord::default()
                            },
                        )?;
                    }
                }
            }
        }
    }
    let Reply::RefiningDetail(rv_after) = post_view(&mut host, ViewReq::RefiningDetail)? else {
        return Err("expected RefiningDetail after herbs".into());
    };
    let rec_after = rv_after
        .recipes
        .iter()
        .find(|r| r.recipe_id == alch_id)
        .ok_or("missing alchemy recipe after herbs")?;
    assert_eq!(
        rec_after.ingredients_ready,
        Some(true),
        "alchemy ingredients_ready must flip true when Formula B herbs are owned"
    );

    // 2. TalismanDetailView authoritative venue + per-pattern draw quotes.
    let Reply::TalismanDetail(tv) = post_view(&mut host, ViewReq::TalismanDetail)? else {
        return Err("expected TalismanDetail".into());
    };
    let t_venue = tv
        .venue_quote
        .as_ref()
        .ok_or("missing talisman venue_quote")?;
    assert_eq!(t_venue.facility_kind, "home_altar");
    assert_eq!(t_venue.home_work_level, 3);
    assert!(t_venue.water_ink_cut_pct > 0.0);
    assert!(t_venue.has_calligrapher);
    assert!((t_venue.thuy_purity - 60.0).abs() < 1e-6);

    let regular_pat = tv
        .patterns
        .iter()
        .find(|p| !p.is_phu_bao && p.known)
        .ok_or("missing known regular talisman pattern")?;
    assert!(regular_pat.draw_odds_pct.is_some_and(|v| v > 0.0));
    assert!(regular_pat.ink_cost_lt.is_some_and(|v| v > 0.0));
    assert!(
        regular_pat.ink_fail_refund_lt.is_some_and(|v| v > 0.0),
        "Calligrapher should get non-zero quoted ink_fail_refund_lt"
    );
    assert!(regular_pat.v_mat_req.is_some_and(|v| v > 0.0));
    assert!(regular_pat.expected_yield.is_some_and(|v| v >= 1.0));
    assert!(regular_pat.xp_success.is_some_and(|v| v > 0.0));
    Ok(())
}

fn expect_craft_ack(reply: Reply, label: &str) -> Result<CraftOutcomeDto, Box<dyn Error>> {
    match reply {
        Reply::ActionAck {
            craft_outcome: Some(co),
            ..
        } => Ok(co),
        other => {
            Err(format!("{label}: expected ActionAck with craft_outcome, got {other:?}").into())
        }
    }
}

#[test]
fn t048_craft_outcome_dto_emitted_across_forge_upgrade_alchemy_draw_and_sealing() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = build_workshop_host(48_003, Arc::clone(&gd), 2, 50_000.0)?;

    // 1. Pre-ignition refusal returns Reply::Error (no CraftOutcomeDto).
    let bad_rep = post_cmd(
        &mut host,
        Command::RefiningOp {
            op: "custom_forge".to_owned(),
            item_id: None,
            recipe_id: Some("not_a_real_base".to_owned()),
            tier: Some(1),
            material_ids: vec![],
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    )?;
    assert!(matches!(bad_rep, Reply::Error { .. }));

    // 2. Custom forge: verify structured CraftOutcomeDto on success/crit AND cracked_billet fail.
    let mut saw_forge_ok = false;
    let mut forged_art_id: Option<String> = None;
    for attempt in 0..8 {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.0);
        }
        host.session_mut().season_time_used = 0.0;
        let mid = give_item(
            &mut host,
            ItemRecord {
                template_id: Some("tinh_thiet".to_owned()),
                name: Some("Tinh Thiết".to_owned()),
                kind: Some("material".to_owned()),
                element: Some("kim".to_owned()),
                rarity: Some(2),
                value: Some(80.0),
                qty: Some(2.0),
                ..ItemRecord::default()
            },
        )?;
        let co = expect_craft_ack(
            post_cmd(
                &mut host,
                Command::RefiningOp {
                    op: "custom_forge".to_owned(),
                    item_id: None,
                    recipe_id: Some("phi_kiem".to_owned()),
                    tier: Some(1),
                    material_ids: vec![mid],
                    extra_key: Some(format!("Thanh Kiếm {attempt}")),
                    variant_elem: None,
                    bound: Some(true),
                },
            )?,
            "custom_forge",
        )?;
        assert_eq!(co.op, "custom_forge");
        assert!(co.fuel_lt > 0.0);
        assert!(co.xp_gained > 0.0);
        assert!(co.odds_pct > 0.0);
        if co.succeeded {
            assert!(matches!(co.outcome.as_str(), "success" | "crit"));
            assert_eq!(co.qty, 1);
            assert!(co.item_id.is_some());
            assert!(!co.rolled_stats.is_empty());
            saw_forge_ok = true;
            forged_art_id = co.item_id.clone();
            break;
        } else {
            assert_eq!(co.outcome, "cracked_billet");
            assert!(!co.safe_fail);
            assert!(co.item_id.is_none());
        }
    }
    assert!(saw_forge_ok, "expected at least one custom_forge success");
    let art_id = forged_art_id.ok_or("forged artifact ID")?;

    // 3. Equip + Attune Natal -> `outcome == "natal_attuned"`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
        p.equipped = Some(json!([art_id.clone()]));
    }
    host.session_mut().season_time_used = 0.0;
    let natal_co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "attune_natal".to_owned(),
                item_id: Some(art_id.clone()),
                recipe_id: None,
                tier: None,
                material_ids: vec![],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        )?,
        "attune_natal",
    )?;
    assert_eq!(natal_co.outcome, "natal_attuned");
    assert!(natal_co.succeeded);
    assert_eq!(natal_co.item_id.as_deref(), Some(art_id.as_str()));

    // 4. Tier raise -> emits `success` or `safe_fail` (`safe_fail == !succeeded`).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let up_mat = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("tinh_thiet".to_owned()),
            name: Some("Tinh Thiết".to_owned()),
            kind: Some("material".to_owned()),
            element: Some("kim".to_owned()),
            rarity: Some(3),
            value: Some(400.0),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    )?;
    let up_co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "tier_raise".to_owned(),
                item_id: Some(art_id.clone()),
                recipe_id: None,
                tier: None,
                material_ids: vec![up_mat],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        )?,
        "tier_raise",
    )?;
    assert_eq!(up_co.op, "tier_raise");
    assert_eq!(up_co.item_id.as_deref(), Some(art_id.as_str()));
    if up_co.succeeded {
        assert_eq!(up_co.outcome, "success");
        assert!(!up_co.safe_fail);
    } else {
        assert_eq!(up_co.outcome, "safe_fail");
        assert!(up_co.safe_fail);
    }

    // 5. Alchemy craft -> emits `op == "alchemy_craft"` with skill XP & level delta.
    let alch_id = gd
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.min_level <= 5 && !r.ingredients.is_empty())
        .map(|(_, k, _)| k.to_owned())
        .ok_or("missing level <= 5 alchemy recipe")?;
    if let Some(parsed) = sim_rules::crafting::alchemy::recipe_from_gd(&gd, &alch_id) {
        for ing in &parsed.ingredients {
            match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty,
                } => {
                    give_item(
                        &mut host,
                        ItemRecord {
                            template_id: Some(herb_id.clone()),
                            name: Some(herb_id.clone()),
                            kind: Some("herb".to_owned()),
                            age: Some((*min_age + 50.0).max(50.0)),
                            qty: Some(f64::from(*qty) + 2.0),
                            value: Some(100.0),
                            ..ItemRecord::default()
                        },
                    )?;
                }
                sim_rules::crafting::alchemy::RecipeIngredient::ElementValue {
                    element, ..
                } => {
                    if let Some((_, hk, _)) = gd.items_herbs.herbs.iter().find(|(_, _, h)| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    }) {
                        give_item(
                            &mut host,
                            ItemRecord {
                                template_id: Some(hk.to_owned()),
                                name: Some(hk.to_owned()),
                                kind: Some("herb".to_owned()),
                                age: Some(200.0),
                                qty: Some(2.0),
                                value: Some(500.0),
                                ..ItemRecord::default()
                            },
                        )?;
                    }
                }
            }
        }
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let alch_co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: alch_id,
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        )?,
        "alchemy craft",
    )?;
    assert_eq!(alch_co.op, "alchemy_craft");
    assert!(alch_co.xp_gained > 0.0);
    assert!(alch_co.odds_pct > 0.0);

    // 6. Phù Bảo multi_begin + multi_step -> intermediate `stepped` + final `seal_phu_bao`.
    let (art_key, art_elem) = first_sealable_art(&gd)?;
    grant_sealable_technique(&mut host, pid, &art_key)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let pb_mat = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("tinh_thiet".to_owned()),
            name: Some("Tinh Thiết".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(if art_elem.is_empty() {
                "hoa".to_owned()
            } else {
                art_elem
            }),
            rarity: Some(4),
            value: Some(1_200.0),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    )?;
    let begin_pb = post_cmd(
        &mut host,
        Command::RefiningOp {
            op: "multi_begin".to_owned(),
            item_id: None,
            recipe_id: Some("seal_phu_bao".to_owned()),
            tier: Some(3),
            material_ids: vec![pb_mat],
            extra_key: Some(art_key),
            variant_elem: None,
            bound: None,
        },
    )?;
    assert!(
        matches!(begin_pb, Reply::ActionAck { .. }),
        "multi_begin for seal_phu_bao must succeed, got {begin_pb:?}"
    );
    let step1_co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "multi_step".to_owned(),
                item_id: None,
                recipe_id: None,
                tier: None,
                material_ids: vec![],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        )?,
        "multi_step 1/2",
    )?;
    assert_eq!(step1_co.outcome, "stepped");
    assert_eq!(step1_co.op, "seal_phu_bao");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let step2_co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "multi_step".to_owned(),
                item_id: None,
                recipe_id: None,
                tier: None,
                material_ids: vec![],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        )?,
        "multi_step 2/2",
    )?;
    assert_eq!(step2_co.op, "seal_phu_bao");
    assert!(step2_co.xp_gained > 0.0);
    assert!(step2_co.exhaustion_seasons > 0);
    if step2_co.succeeded {
        assert_eq!(step2_co.outcome, "success");
        assert!(step2_co.item_id.is_some());
        assert_eq!(step2_co.qty, 1);
        let exp_charges = gd
            .crafting_talismans
            .config
            .get("phu_bao")
            .and_then(|pb| pb.get("charges"))
            .and_then(DataVal::as_i64)
            .unwrap_or(3)
            .max(1);
        assert!(
            step2_co
                .rolled_stats
                .iter()
                .any(|s| s == &format!("Charges: {exp_charges}")),
            "Phù Bảo rolled_stats must reflect data-driven charges ({exp_charges}): {:?}",
            step2_co.rolled_stats
        );
    } else {
        assert_eq!(step2_co.outcome, "cracked_billet");
        assert!(
            step2_co.refund_lt > 0.0,
            "Calligrapher must receive structured refund_lt on failed Phù Bảo sealing"
        );
    }

    // 7. TurnVerb::DrawTalisman emits `craft_outcome` on `Reply::SeasonReport`.
    let (tal_tpl, tal_elem) = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("tier")
                .and_then(sim_data::DataVal::as_i64)
                .unwrap_or(0)
                <= 2
        })
        .map(|(_, k, t)| {
            let el = t
                .fields
                .get("element")
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("hoa")
                .to_owned();
            (k.to_owned(), el)
        })
        .ok_or("no tier <= 2 talisman template")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
        p.known_talisman_patterns.push(json!(tal_tpl.clone()));
    }
    host.session_mut().season_time_used = 0.0;
    let tal_mat = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("linh_chi".to_owned()),
            name: Some("Linh Chỉ".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(tal_elem),
            rarity: Some(4),
            value: Some(1_000.0),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    )?;
    let draw_rep = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(tal_tpl),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: Some(vec![tal_mat]),
            catalyst_id: None,
        },
    )?;
    match draw_rep {
        Reply::SeasonReport {
            craft_outcome: Some(co),
            turn_receipt: Some(tr),
            ..
        } => {
            assert_eq!(co.op, "draw_talisman");
            assert!(co.xp_gained > 0.0);
            assert!(co.fuel_lt > 0.0);
            assert_eq!(tr.verb, "draw_talisman");
            assert_eq!(tr.seasons_elapsed, 1);
        }
        other => {
            return Err(format!(
                "expected SeasonReport with craft_outcome & turn_receipt, got {other:?}"
            )
            .into());
        }
    }
    Ok(())
}

fn first_template_sealable_art(
    gd: &GameData,
    max_unlock: i64,
) -> Result<(String, String, String), Box<dyn Error>> {
    for (_, tpl_key, tpl) in gd.items_cong_phap.templates.iter() {
        for ab in &tpl.abilities {
            let Some(aid) = ab.get("ability_id").and_then(DataVal::as_str) else {
                continue;
            };
            let ul = ab
                .get("unlock_layer")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
                .round() as i64;
            if ul > max_unlock {
                continue;
            }
            let Some(art) = gd.combat_arts.get_by_key(aid) else {
                continue;
            };
            if sim_rules::crafting::talismans::is_sealable_art(art).is_ok() {
                let raw = if !art.element.is_empty() {
                    art.element.as_str()
                } else {
                    art.fields
                        .get("element")
                        .and_then(DataVal::as_str)
                        .unwrap_or("hoa")
                };
                let elem = sim_rules::crafting::talismans::map_engine_element(raw).to_owned();
                return Ok((tpl_key.to_owned(), aid.to_owned(), elem));
            }
        }
    }
    Err("no cong_phap template with sealable art found".into())
}

#[test]
fn t048_refining_venue_quote_recognizes_sect_artifact_forge() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = build_workshop_host(48_011, Arc::clone(&gd), 2, 10_000.0)?;
    let nz = NonZeroU32::MIN;
    let prov: ProvinceRecord = serde_json::from_value(json!({
        "id": "v1",
        "name": "Thanh Châu Phủ",
        "region_id": "r1",
        "buildings": {
            "artifact_forge": {
                "kind": "artifact_forge",
                "level": 3,
                "state": "active",
                "unpaid": 0,
                "ruined": false
            }
        }
    }))?;
    host.db_mut()
        .provinces
        .insert_with_id(ProvinceId::new(nz), prov);
    let sect: SectRecord = serde_json::from_value(json!({
        "id": "s1",
        "name": "Luyện Khí Tông",
        "status": "active",
        "hq_place_id": "l1"
    }))?;
    host.db_mut().sects.insert_with_id(SectId::new(nz), sect);
    if let Some(pl) = host.db_mut().places.get_mut(PlaceId::new(nz)) {
        pl.province_id = Some("v1".to_owned());
        pl.qi = Some(json!({ "density": 1.2 }));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = Some("s1".to_owned());
        p.location_id = Some("l1".to_owned());
        p.home_id = None;
    }

    let Reply::RefiningDetail(rv) = post_view(&mut host, ViewReq::RefiningDetail)? else {
        return Err("expected RefiningDetail".into());
    };
    let vq = rv.venue_quote.as_ref().ok_or("missing venue_quote")?;
    assert!(
        rv.refining_success_stat >= 9.0 - 1e-6,
        "StatSheet must include Lv.3 artifact_forge (+9.0), got {}",
        rv.refining_success_stat
    );
    assert_eq!(vq.sect_hall_level, 3);
    assert!((vq.sect_hall_success_pts - 9.0).abs() < 1e-6);
    assert_eq!(vq.facility_kind, "sect_hall");
    assert_eq!(vq.home_work_level, 0);

    // RC-W4R7-01b: `xp_fail` preserves fractional `xp_base * fail_frac` (no `.round()`).
    let fail_frac = gd
        .crafting_refining
        .config
        .get("fail_xp_fraction")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    for tq in &rv.forge_tier_quotes {
        let exp_fail = tq.xp_success * fail_frac;
        assert!(
            (tq.xp_fail - exp_fail).abs() < 1e-9,
            "tier {} xp_fail ({}) must equal exact xp_success * fail_frac ({exp_fail})",
            tq.tier,
            tq.xp_fail
        );
        // RC-W4R7-10 NIT: `grade_probs` serializes finite floats cleanly.
        let serialized = serde_json::to_string(tq)?;
        assert!(serialized.contains("\"grade_probs\":["));
    }
    Ok(())
}

#[test]
fn t048_forge_scarred_recipe_quote_matches_tier_quote_and_live_debit() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = build_workshop_host(48_012, Arc::clone(&gd), 0, 1_000.0)?;
    let nz = NonZeroU32::MIN;
    if let Some(pl) = host.db_mut().places.get_mut(PlaceId::new(nz)) {
        pl.qi = Some(json!({ "density": 1.2 }));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.traits = vec![json!("forge_scarred")];
        p.linh_can = Some(json!({
            "elements": { "kim": 40, "hoa": 0, "thuy": 0, "moc": 0, "tho": 0 },
            "variants": {},
            "road": {}
        }));
        if let Some(sk) = p.skills.as_mut() {
            sk.insert(
                "luyen_khi".to_owned(),
                SkillEntryRecord { level: 0, xp: 0.0 },
            );
        }
    }
    let mat_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("tinh_thiet".to_owned()),
            name: Some("Tinh Thiết".to_owned()),
            kind: Some("material".to_owned()),
            element: Some("kim".to_owned()),
            rarity: Some(1),
            value: Some(30.0),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    )?;

    let Reply::RefiningDetail(rv) = post_view(&mut host, ViewReq::RefiningDetail)? else {
        return Err("expected RefiningDetail".into());
    };
    let vq = rv.venue_quote.as_ref().ok_or("missing venue_quote")?;
    assert!(vq.has_forge_scarred);
    let t0_q = rv
        .forge_tier_quotes
        .iter()
        .find(|q| q.tier == 0)
        .ok_or("missing T0 quote")?;
    let phi_kiem = rv
        .recipes
        .iter()
        .find(|r| r.recipe_id == "phi_kiem")
        .ok_or("missing phi_kiem recipe")?;
    assert!(
        (t0_q.unbound_fuel_lt - 16.0).abs() < 1e-6,
        "forge_scarred T0 unbound fuel must be 16.0 LT (20 * 0.8), got {}",
        t0_q.unbound_fuel_lt
    );
    assert!(
        (phi_kiem.kiln_fee_lt - 16.0).abs() < 1e-6,
        "recipe kiln_fee_lt must apply forge_scarred discount, got {}",
        phi_kiem.kiln_fee_lt
    );
    assert_eq!(
        phi_kiem.fuel_lt,
        Some(16.0),
        "recipe fuel_lt must match tier_quote.unbound_fuel_lt (16.0)"
    );

    let bal_before = host.db().ledger.balance(&Holder::Player);
    let co = expect_craft_ack(
        post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "custom_forge".to_owned(),
                item_id: None,
                recipe_id: Some("phi_kiem".to_owned()),
                tier: Some(1),
                material_ids: vec![mat_id],
                extra_key: Some("Scarred Blade".to_owned()),
                variant_elem: None,
                bound: Some(false),
            },
        )?,
        "forge_scarred custom_forge",
    )?;
    let debited = bal_before - host.db().ledger.balance(&Holder::Player);
    assert!(
        (debited - 16.0).abs() < 1e-6,
        "live fuel debit ({debited}) must match quoted 16.0 LT"
    );
    assert!(
        (co.fuel_lt - 16.0).abs() < 1e-6,
        "CraftOutcomeDto.fuel_lt ({}) must match live debit 16.0 LT",
        co.fuel_lt
    );
    Ok(())
}

#[test]
fn t048_multi_begin_accepts_template_only_and_legacy_level_sealable_arts() -> Res {
    let gd = load_gd()?;
    // Case A: template-only technique (`def: None`, `layer: None`, `level: Some(6)`).
    let (tpl_id, tpl_art_id, tpl_elem) = first_template_sealable_art(&gd, 6)?;
    {
        let (mut host, pid) = build_workshop_host(48_013, Arc::clone(&gd), 2, 20_000.0)?;
        let te = serde_json::from_value(json!({
            "id": tpl_id,
            "level": 6
        }))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.techniques.insert(tpl_id.clone(), te);
        }
        let mat_id = give_item(
            &mut host,
            ItemRecord {
                template_id: Some("tinh_thiet".to_owned()),
                name: Some("Tinh Thiết".to_owned()),
                kind: Some("material".to_owned()),
                element: Some(if tpl_elem.is_empty() {
                    "hoa".to_owned()
                } else {
                    tpl_elem.clone()
                }),
                rarity: Some(4),
                value: Some(1_200.0),
                qty: Some(4.0),
                ..ItemRecord::default()
            },
        )?;
        let Reply::TalismanDetail(tv) = post_view(&mut host, ViewReq::TalismanDetail)? else {
            return Err("expected TalismanDetail".into());
        };
        assert!(
            tv.sealable_arts.iter().any(|a| a.id == tpl_art_id),
            "TalismanDetail must surface template-only sealable art '{tpl_art_id}'"
        );
        let q2 = tv
            .phu_bao_quotes
            .iter()
            .find(|q| q.tier == 2)
            .ok_or("missing T2 quote")?;
        assert!(q2.can_seal, "T2 Phù Bảo must report can_seal=true: {q2:?}");

        let rep = post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "multi_begin".to_owned(),
                item_id: None,
                recipe_id: Some("seal_phu_bao".to_owned()),
                tier: Some(3),
                material_ids: vec![mat_id],
                extra_key: Some(tpl_art_id.clone()),
                variant_elem: None,
                bound: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "multi_begin must accept template-only technique art '{tpl_art_id}', got {rep:?}"
        );
    }

    // Case B: inline `def` with `unlock_layer = 4.0`, `layer: None`, legacy `level: Some(6)`.
    {
        let (mut host, pid) = build_workshop_host(48_014, Arc::clone(&gd), 2, 20_000.0)?;
        let (art_id, art_elem) = first_sealable_art(&gd)?;
        let te = serde_json::from_value(json!({
            "id": "tech_legacy_lvl",
            "level": 6,
            "def": {
                "id": "tech_legacy_lvl",
                "name": "Legacy Level Manual",
                "abilities": [{ "ability_id": art_id, "unlock_layer": 4.0 }]
            }
        }))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.techniques.insert("tech_legacy_lvl".to_owned(), te);
        }
        let mat_id = give_item(
            &mut host,
            ItemRecord {
                template_id: Some("tinh_thiet".to_owned()),
                name: Some("Tinh Thiết".to_owned()),
                kind: Some("material".to_owned()),
                element: Some(if art_elem.is_empty() {
                    "hoa".to_owned()
                } else {
                    art_elem
                }),
                rarity: Some(4),
                value: Some(1_200.0),
                qty: Some(4.0),
                ..ItemRecord::default()
            },
        )?;
        let Reply::TalismanDetail(tv) = post_view(&mut host, ViewReq::TalismanDetail)? else {
            return Err("expected TalismanDetail".into());
        };
        assert!(
            tv.sealable_arts.iter().any(|a| a.id == art_id),
            "TalismanDetail must honor legacy td.level >= unlock_layer"
        );
        let rep = post_cmd(
            &mut host,
            Command::RefiningOp {
                op: "multi_begin".to_owned(),
                item_id: None,
                recipe_id: Some("seal_phu_bao".to_owned()),
                tier: Some(3),
                material_ids: vec![mat_id],
                extra_key: Some(art_id),
                variant_elem: None,
                bound: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "multi_begin must accept legacy td.level technique, got {rep:?}"
        );
    }
    Ok(())
}

#[test]
fn t048_failed_tier_raise_reports_exact_target_tier_xp_gained() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = build_workshop_host(48_015, Arc::clone(&gd), 2, 10_000.0)?;
    let nz = NonZeroU32::MIN;
    if let Some(pl) = host.db_mut().places.get_mut(PlaceId::new(nz)) {
        pl.qi = Some(json!({ "density": 1.2 }));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.traits.clear();
        p.thien_phu = Some(serde_json::from_value(json!({
            "ngo_tinh": 10, "can_cot": 40, "than_hon": 40,
            "khi_van": 10, "dao_tam": 40, "mi_luc": 40, "nghi_luc": 40
        }))?);
        p.linh_can = Some(json!({
            "elements": { "kim": 0, "hoa": 0, "thuy": 40, "moc": 40, "tho": 40 },
            "variants": {},
            "road": {}
        }));
        if let Some(sk) = p.skills.as_mut() {
            sk.insert(
                "luyen_khi".to_owned(),
                SkillEntryRecord { level: 1, xp: 0.0 },
            );
        }
    }
    let art_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("phi_kiem".to_owned()),
            base: Some("phi_kiem".to_owned()),
            name: Some("Thanh Đồng Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            element: Some("kim".to_owned()),
            tier: Some(0),
            rarity: Some(1),
            quality: Some(json!(0)),
            value: Some(60.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    )?;

    let mut saw_safe_fail = false;
    for _ in 0..20 {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.0);
            if let Some(sk) = p.skills.as_mut() {
                sk.insert(
                    "luyen_khi".to_owned(),
                    SkillEntryRecord { level: 1, xp: 0.0 },
                );
            }
        }
        host.session_mut().season_time_used = 0.0;
        let mat_id = give_item(
            &mut host,
            ItemRecord {
                template_id: Some("tinh_thiet".to_owned()),
                name: Some("Tinh Thiết".to_owned()),
                kind: Some("material".to_owned()),
                element: Some("kim".to_owned()),
                rarity: Some(2),
                value: Some(200.0),
                qty: Some(4.0),
                ..ItemRecord::default()
            },
        )?;
        let co = expect_craft_ack(
            post_cmd(
                &mut host,
                Command::RefiningOp {
                    op: "tier_raise".to_owned(),
                    item_id: Some(art_id.clone()),
                    recipe_id: None,
                    tier: None,
                    material_ids: vec![mat_id],
                    extra_key: None,
                    variant_elem: None,
                    bound: None,
                },
            )?,
            "tier_raise",
        )?;
        if !co.succeeded {
            assert_eq!(co.outcome, "safe_fail");
            assert!(co.safe_fail);
            assert_eq!(co.tier, Some(0));
            let actual_xp = host
                .db()
                .people
                .get(pid)
                .and_then(|p| p.skills.as_ref())
                .and_then(|m| m.get("luyen_khi"))
                .map_or(0.0, |s| s.xp);
            assert!(
                (actual_xp - 40.0).abs() < 1e-6,
                "failed T0->T1 tier_raise must credit target-tier T1 fail XP (40.0), got {actual_xp}"
            );
            assert!(
                (co.xp_gained - actual_xp).abs() < 1e-6,
                "CraftOutcomeDto.xp_gained ({}) must equal actual credited XP ({actual_xp})",
                co.xp_gained
            );
            saw_safe_fail = true;
            break;
        }
        // If it happened to succeed, reset artifact back to T0 and retry next RNG draw.
        if let Some(iid) = sim_state::parse_prefixed_id::<ItemId>("i", &art_id)
            && let Some(it) = host.db_mut().items.get_mut(iid)
        {
            it.tier = Some(0);
        }
    }
    assert!(
        saw_safe_fail,
        "expected at least one failed tier_raise attempt"
    );
    Ok(())
}

#[test]
fn t048_alchemy_craft_outcome_tier_zero_based_and_success_only_grade() -> Res {
    let gd = load_gd()?;
    let (alch_id, parsed) = gd
        .items_recipes
        .recipes
        .iter()
        .filter_map(|(_, k, _)| {
            sim_rules::crafting::alchemy::recipe_from_gd(&gd, k)
                .filter(|p| p.tier == 1 && !p.ingredients.is_empty())
                .map(|p| (k.to_owned(), p))
        })
        .next()
        .ok_or("no tier-1 alchemy recipe with ingredients")?;

    let grant_recipe_herbs = |host: &mut SimHost| -> Result<(), Box<dyn Error>> {
        for ing in &parsed.ingredients {
            match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty,
                } => {
                    give_item(
                        host,
                        ItemRecord {
                            template_id: Some(herb_id.clone()),
                            name: Some(herb_id.clone()),
                            kind: Some("herb".to_owned()),
                            age: Some((*min_age + 5.0).max(5.0)),
                            qty: Some(f64::from(*qty)),
                            value: Some(100.0),
                            ..ItemRecord::default()
                        },
                    )?;
                }
                sim_rules::crafting::alchemy::RecipeIngredient::ElementValue {
                    element, ..
                } => {
                    if let Some((_, hk, _)) = gd.items_herbs.herbs.iter().find(|(_, _, h)| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    }) {
                        give_item(
                            host,
                            ItemRecord {
                                template_id: Some(hk.to_owned()),
                                name: Some(hk.to_owned()),
                                kind: Some("herb".to_owned()),
                                age: Some(200.0),
                                qty: Some(2.0),
                                value: Some(500.0),
                                ..ItemRecord::default()
                            },
                        )?;
                    }
                }
            }
        }
        Ok(())
    };

    // Low-skill crafter at no furnace: observe BOTH a total fail AND a success on tier-1 recipe.
    let (mut host, pid) = build_workshop_host(48_016, Arc::clone(&gd), 0, 10_000.0)?;
    let nz = NonZeroU32::MIN;
    if let Some(pl) = host.db_mut().places.get_mut(PlaceId::new(nz)) {
        pl.qi = Some(json!({ "density": 1.0 }));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.traits.clear();
        p.thien_phu = Some(serde_json::from_value(json!({
            "ngo_tinh": 10, "can_cot": 30, "than_hon": 30,
            "khi_van": 10, "dao_tam": 30, "mi_luc": 30, "nghi_luc": 30
        }))?);
        p.linh_can = Some(json!({
            "elements": { "kim": 0, "hoa": 0, "thuy": 0, "moc": 0, "tho": 0 },
            "variants": {},
            "road": {}
        }));
        if let Some(sk) = p.skills.as_mut() {
            sk.insert("dan_dao".to_owned(), SkillEntryRecord { level: 0, xp: 0.0 });
        }
    }
    let mut saw_fail = false;
    let mut saw_ok = false;
    for _ in 0..40 {
        if saw_fail && saw_ok {
            break;
        }
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.0);
        }
        host.session_mut().season_time_used = 0.0;
        grant_recipe_herbs(&mut host)?;
        let co = expect_craft_ack(
            post_cmd(
                &mut host,
                Command::CraftAction {
                    action: "craft".to_owned(),
                    recipe_id: alch_id.clone(),
                    qty: 1,
                    target_item_id: None,
                    herb_picks: None,
                },
            )?,
            "alchemy tier-1",
        )?;
        assert_eq!(
            co.tier,
            Some(0),
            "CraftOutcomeDto.tier for 1-based tier-1 alchemy recipe must be 0-based Some(0)"
        );
        if co.succeeded {
            let g = co
                .grade
                .ok_or("succeeded alchemy CraftOutcomeDto must emit Some(grade)")?;
            assert!(
                co.rolled_stats
                    .iter()
                    .any(|s| s == &format!("Quality Q{g}")),
                "succeeded alchemy rolled_stats must list Quality Q{g}: {:?}",
                co.rolled_stats
            );
            saw_ok = true;
        } else {
            assert_eq!(
                co.grade, None,
                "failed alchemy CraftOutcomeDto must emit grade=None (never rolled quality of failed brew)"
            );
            assert!(
                !co.rolled_stats.iter().any(|s| s.starts_with("Quality Q")),
                "failed alchemy must not list Quality Q* in rolled_stats: {:?}",
                co.rolled_stats
            );
            saw_fail = true;
        }
    }
    assert!(saw_fail, "expected at least one failed alchemy attempt");
    assert!(saw_ok, "expected at least one succeeded alchemy attempt");
    Ok(())
}
