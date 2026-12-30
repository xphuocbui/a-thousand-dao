//! Wave 4A Lane 5 Regression Suite — `T-075`, `T-078`, `T-079`:
//! - `T-075`: God Mode `edit_tie` strength & explicit refusal causes, ascended `hoa_than`
//!   removed from active #1 rankings & mortal decrees, starting-manual `equipped` lock DTO
//!   sync, and Y200 `CensusMortal` / Deity rank normalization.
//! - `T-078`: Curated 3–4 continental `opening_flashpoints` on Observer Turn-1 & Y200 load
//!   with real entity/place IDs and Mortal FoW suppression.
//! - `T-079`: Observer Journal immutable stamped `unlocked_year`, enriched Spotlights beyond
//!   bare `"alive"`, Watchlist Dramas cap (`watched_drama_count <= 16` vs `active_drama_count`),
//!   and zero `#99` hegemony rank sentinels.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{IdKey, PersonId, PlaceId, SectId};
use sim_data::{AssetSource, FsAssetSource, GameData};
use sim_session::SimHost;
use sim_state::parse_prefixed_id;
use sim_world::ties::soft_s;

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn load_y200_via_import() -> TestRes<SimHost> {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw = String::from_utf8(FsAssetSource::new(dir, None).read_bytes("y200_prestate.json")?)?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(shared_gd()?);
    let reply = post_cmd(&mut host, Command::ImportGodotJson { json: raw })?;
    assert!(matches!(reply, Reply::WorldSummary(_)), "import: {reply:?}");
    Ok(host)
}

fn new_game_host(seed: u64, observer_start: bool, origin_id: &str) -> TestRes<SimHost> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    let reply = post_cmd(
        &mut host,
        Command::NewGame {
            seed: sim_api::U64Str::from_u64(seed),
            name: "ObserverTester".to_owned(),
            origin_id: origin_id.to_owned(),
            root_id: "balanced".to_owned(),
            observer_start,
            storyteller_preset: if observer_start {
                "sandbox".to_owned()
            } else {
                "standard".to_owned()
            },
            playthrough_mode: None,
            birth_mode: None,
            tribulation_enabled: None,
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(
        matches!(reply, Reply::WorldSummary(_)),
        "new_game: {reply:?}"
    );
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn query_view(host: &mut SimHost, view: ViewReq, locale: &str) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn god_op(
    host: &mut SimHost,
    op: &str,
    target_id: Option<String>,
    secondary_id: Option<String>,
    amount: Option<f64>,
    text: Option<&str>,
    flag: Option<bool>,
) -> TestRes<Reply> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: op.to_owned(),
            target_id,
            secondary_id,
            amount,
            text: text.map(str::to_owned),
            flag,
            params: None,
        },
    )
}

fn assert_err_code(reply: Reply, expected_code: &str, ctx: &str) -> TestRes {
    match reply {
        Reply::Error { error } => {
            assert_eq!(
                error.code, expected_code,
                "{ctx}: expected '{expected_code}', got '{}' ({})",
                error.code, error.message
            );
            Ok(())
        }
        other => Err(format!("{ctx}: expected error '{expected_code}', got {other:?}").into()),
    }
}

fn pick_unpaired_adults(host: &SimHost, n: usize) -> Vec<PersonId> {
    let me = host.db().ledger.player_id();
    let mut out = Vec::new();
    for &pid in host.db().living() {
        if Some(pid) == me {
            continue;
        }
        let Some(p) = host.db().people.get(pid) else {
            continue;
        };
        if p.is_beast
            || p.age < 25.0
            || p.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
            || matches!(
                p.marital_status.as_deref(),
                Some("married" | "vowed" | "vowed_widow" | "solitary")
            )
            || host.db().ties_by_person(pid).len() >= 3
        {
            continue;
        }
        let sect_celibate = p
            .parsed_sect_id()
            .and_then(|sid| host.db().sects.get(sid))
            .and_then(|s| s.marriage_policy.as_ref()?.as_str())
            .is_some_and(|pol| pol.to_ascii_lowercase().contains("celibate"));
        if sect_celibate {
            continue;
        }
        if out
            .iter()
            .all(|&prev| host.db().tie_by_pair(prev, pid).is_none())
        {
            out.push(pid);
            if out.len() >= n {
                break;
            }
        }
    }
    out
}

/// `T-075` (Part A1): `op_edit_tie` honors `amount` exactly (both up and down, across soft,
/// pinned, and feud ties) and returns explicit refusal causes instead of silent clamping/ignoring.
#[test]
fn t075_edit_tie_honors_amount_and_explicit_refusal_causes() -> TestRes {
    let mut host = load_y200_via_import()?;
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    let pair = pick_unpaired_adults(&host, 4);
    assert!(
        pair.len() >= 4,
        "need 4 eligible adults, got {}",
        pair.len()
    );
    let (a, b, c, d) = (pair[0], pair[1], pair[2], pair[3]);
    let (a_s, b_s, c_s, d_s) = (a.to_string(), b.to_string(), c.to_string(), d.to_string());
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());

    // 1. Out-of-range amounts are refused explicitly (never silently clamped).
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(a_s.clone()),
            Some(b_s.clone()),
            Some(0.0),
            Some("friend"),
            None,
        )?,
        "amount_out_of_range",
        "friend amount=0",
    )?;
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(a_s.clone()),
            Some(b_s.clone()),
            Some(150.0),
            Some("friend"),
            None,
        )?,
        "amount_out_of_range",
        "friend amount=150",
    )?;
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(a_s.clone()),
            Some(b_s.clone()),
            Some(-10.0),
            Some("dao_lu"),
            None,
        )?,
        "amount_out_of_range",
        "dao_lu negative amount",
    )?;
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(a_s.clone()),
            Some(b_s.clone()),
            Some(-120.0),
            Some("feud"),
            None,
        )?,
        "amount_out_of_range",
        "feud amount=-120",
    )?;

    // 2. Soft `friend` sets exact strength 80 AND lowers cleanly to 25 (no floor-only lock-in).
    let r1 = god_op(
        &mut host,
        "edit_tie",
        Some(a_s.clone()),
        Some(b_s.clone()),
        Some(80.0),
        Some("friend"),
        None,
    )?;
    assert!(matches!(r1, Reply::ActionAck { .. }), "friend 80: {r1:?}");
    let tid = host.db().tie_by_pair(a, b).ok_or("missing friend tie")?;
    let rec = host.db().ties.get(tid).ok_or("missing tie rec")?;
    let tcfg = sim_world::ties::TiesConfig::default();
    assert_eq!(
        soft_s(&tcfg, rec, a, abs_s),
        8_000,
        "friend strength must be 80"
    );

    let r2 = god_op(
        &mut host,
        "edit_tie",
        Some(a_s.clone()),
        Some(b_s.clone()),
        Some(25.0),
        Some("friend"),
        None,
    )?;
    assert!(matches!(r2, Reply::ActionAck { .. }), "friend 25: {r2:?}");
    let rec2 = host.db().ties.get(tid).ok_or("missing tie rec2")?;
    assert_eq!(
        soft_s(&tcfg, rec2, a, abs_s),
        2_500,
        "friend strength must drop to 25"
    );

    // 3. Pinned `dao_lu` with amount=85 reflects blended affinity 85.0 on CharacterView.
    let r_dl = god_op(
        &mut host,
        "edit_tie",
        Some(a_s.clone()),
        Some(b_s.clone()),
        Some(85.0),
        Some("dao_lu"),
        None,
    )?;
    assert!(
        matches!(r_dl, Reply::ActionAck { .. }),
        "dao_lu 85: {r_dl:?}"
    );
    match query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(a_s.clone()),
        },
        "en",
    )? {
        Reply::CharacterDetail(cv) => {
            let tie_row = cv
                .ties
                .iter()
                .find(|t| t.target_id == b_s)
                .ok_or("missing dao_lu tie row")?;
            assert_eq!(tie_row.relation, "dao_lu");
            assert!(
                (tie_row.score - 85.0).abs() < 1e-3,
                "expected dao_lu score=85.0, got {}",
                tie_row.score
            );
        }
        other => return Err(format!("expected Character, got {other:?}").into()),
    }

    // 4. Explicit pinned refusal causes: already_married, underage, celibacy_vow, mourning_cooldown.
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(a_s.clone()),
            Some(c_s.clone()),
            Some(50.0),
            Some("dao_lu"),
            None,
        )?,
        "already_married",
        "already married a",
    )?;
    if let Some(p) = host.db_mut().people.get_mut(c) {
        p.age = 15.0;
    }
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(c_s.clone()),
            Some(d_s.clone()),
            Some(50.0),
            Some("dao_lu"),
            None,
        )?,
        "underage",
        "underage c",
    )?;
    if let Some(p) = host.db_mut().people.get_mut(c) {
        p.age = 30.0;
        p.marital_status = Some("vowed".to_owned());
    }
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(c_s.clone()),
            Some(d_s.clone()),
            Some(50.0),
            Some("dao_lu"),
            None,
        )?,
        "celibacy_vow",
        "celibate c",
    )?;
    if let Some(p) = host.db_mut().people.get_mut(c) {
        p.marital_status = None;
        p.extras
            .insert("mourning_until".to_owned(), json!(abs_s + 20));
    }
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(c_s.clone()),
            Some(d_s.clone()),
            Some(50.0),
            Some("dao_lu"),
            None,
        )?,
        "mourning_cooldown",
        "mourning c",
    )?;

    // 5. `feud` with amount=-80 reflects -80.0 blended affinity and blocks soft `enmity` explicitly.
    let r_feud = god_op(
        &mut host,
        "edit_tie",
        Some(c_s.clone()),
        Some(d_s.clone()),
        Some(-80.0),
        Some("feud"),
        None,
    )?;
    assert!(
        matches!(r_feud, Reply::ActionAck { .. }),
        "feud -80: {r_feud:?}"
    );
    match query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some(c_s.clone()),
        },
        "en",
    )? {
        Reply::CharacterDetail(cv) => {
            let tie_row = cv
                .ties
                .iter()
                .find(|t| t.target_id == d_s)
                .ok_or("missing feud tie row")?;
            assert_eq!(tie_row.relation, "feud");
            assert!(
                (tie_row.score - (-80.0)).abs() < 1e-3,
                "expected feud score=-80.0, got {}",
                tie_row.score
            );
        }
        other => return Err(format!("expected Character, got {other:?}").into()),
    }
    assert_err_code(
        god_op(
            &mut host,
            "edit_tie",
            Some(c_s),
            Some(d_s),
            Some(60.0),
            Some("enmity"),
            None,
        )?,
        "feud_blocks_enmity",
        "enmity while feud active",
    )?;
    Ok(())
}

/// `T-075` (Part A2): Surviving `hoa_than_to_ascension` clears the ascended immortal from active
/// #1 rankings (`ratings.state == "gone"`) and refuses subsequent mortal duels/arcs/tribulations.
#[test]
fn t075_ascended_hoa_than_cleared_from_active_rankings_and_mortal_ops() -> TestRes {
    let mut host = load_y200_via_import()?;
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));

    // Find current #1 ranked Realm-4 cultivator.
    let top_pid_s = match query_view(
        &mut host,
        ViewReq::Rankings {
            realm_filter: None,
            offset: 0,
            limit: 10,
            query: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
            location_filter: None,
            subject_id: None,
        },
        "en",
    )? {
        Reply::Rankings(rv) => {
            let top = rv.rows.first().ok_or("empty rankings")?;
            assert_eq!(top.rank, 1);
            top.person_id.clone()
        }
        other => return Err(format!("expected Rankings, got {other:?}").into()),
    };
    let top_pid: PersonId = top_pid_s.parse()?;

    // Ensure target is Realm 4 Stage 3 Lv 110 and strong enough to survive ascension tribulation.
    if let Some(p) = host.db_mut().people.get_mut(top_pid) {
        p.realm_index = 4;
        p.stage = 3;
        p.level = 110;
        p.vitality = 1.0;
    }

    // Trigger ascension tribulation; boost attributes so survival is 100% deterministic (never vacuous).
    if let Some(p) = host.db_mut().people.get_mut(top_pid) {
        p.thien_phu = Some(sim_data::ThienPhuRecord {
            ngo_tinh: 80.0,
            can_cot: 80.0,
            than_hon: 80.0,
            khi_van: 80.0,
            dao_tam: 80.0,
            mi_luc: 50.0,
            nghi_luc: 80.0,
        });
    }
    let trib = god_op(
        &mut host,
        "trigger_tribulation",
        Some(top_pid_s.clone()),
        None,
        None,
        None,
        None,
    )?;
    match &trib {
        Reply::ActionAck { message, .. } => {
            assert!(
                message.contains("ascended"),
                "expected unconditional ascension survival, got: {message}"
            );
        }
        other => return Err(format!("expected ActionAck, got {other:?}").into()),
    }
    let p_after = host.db().people.get(top_pid).ok_or("missing top_pid")?;
    assert_eq!(
        p_after.extras.get("ascended").and_then(Value::as_bool),
        Some(true),
        "surviving realm-4 tribulation must set ascended=true"
    );
    assert!(
        !p_after.alive,
        "ascended immortal must depart the mortal realm (alive=false)"
    );
    assert_eq!(p_after.stage, 3, "ascension must preserve stage");
    assert_eq!(
        host.db()
            .ratings
            .get(&top_pid_s)
            .and_then(|r| r.state.as_deref()),
        Some("gone"),
        "ascended immortal rating must be marked gone"
    );
    // Active rankings must no longer list the ascended immortal.
    match query_view(
        &mut host,
        ViewReq::Rankings {
            realm_filter: None,
            offset: 0,
            limit: 50,
            query: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
            location_filter: None,
            subject_id: None,
        },
        "en",
    )? {
        Reply::Rankings(rv) => {
            assert!(
                rv.rows.iter().all(|r| r.person_id != top_pid_s),
                "ascended immortal {top_pid_s} must not remain in active rankings"
            );
        }
        other => return Err(format!("expected Rankings, got {other:?}").into()),
    }
    // Further mortal decrees against the ascended immortal are refused explicitly.
    assert_err_code(
        god_op(
            &mut host,
            "trigger_tribulation",
            Some(top_pid_s.clone()),
            None,
            None,
            None,
            None,
        )?,
        "already_ascended",
        "re-tribulate ascended",
    )?;
    let other_npc = pick_unpaired_adults(&host, 1)[0].to_string();
    assert_err_code(
        god_op(
            &mut host,
            "force_duel",
            Some(top_pid_s.clone()),
            Some(other_npc.clone()),
            None,
            None,
            None,
        )?,
        "already_ascended",
        "force_duel ascended",
    )?;
    assert_err_code(
        god_op(
            &mut host,
            "trigger_arc",
            Some(top_pid_s),
            Some(other_npc),
            None,
            Some("blood_vendetta"),
            None,
        )?,
        "already_ascended",
        "trigger_arc ascended",
    )?;
    Ok(())
}

/// `T-075` (Part A3): Starting `cong_phap` manual is locked (`equipped: true`,
/// `equipped_slot: Some("manual")`, `fence_eligible: false`, `consign_eligible: false`) even when
/// `ItemRecord.tech_id` is `None`, AND Y200 import strips `CensusMortal_*` and Deity junior ranks.
#[test]
fn t075_starting_manual_equipped_lock_and_y200_sanitization() -> TestRes {
    for origin in ["tan_tu", "tong_mon", "gia_toc"] {
        let mut host = new_game_host(4075, false, origin)?;
        let inv = match query_view(
            &mut host,
            ViewReq::Inventory {
                filter: None,
                category: Some("manual".to_owned()),
                offset: 0,
                limit: 50,
            },
            "en",
        )? {
            Reply::Inventory(v) => v,
            other => return Err(format!("expected Inventory, got {other:?}").into()),
        };
        let starter = inv
            .items
            .iter()
            .find(|it| it.kind.eq_ignore_ascii_case("cong_phap"))
            .ok_or_else(|| format!("missing starting cong_phap manual for origin '{origin}'"))?;
        assert!(
            starter.equipped,
            "starting manual {} for origin '{origin}' must have equipped=true",
            starter.id
        );
        assert_eq!(
            starter.equipped_slot.as_deref(),
            Some("manual"),
            "starting manual must report equipped_slot='manual'"
        );
        assert!(
            !starter.fence_eligible && !starter.consign_eligible,
            "equipped starting manual must not be fence/consign eligible"
        );
    }

    // Y200 view sanitization (`RC-W4R4-02`): raw WorldDb stays unmutated, while views never leak
    // `CensusMortal_*`, and all living Realm-4 sect members in Y200 hold senior ranks.
    let mut host = load_y200_via_import()?;
    match query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p5267".to_owned()),
        },
        "en",
    )? {
        Reply::CharacterDetail(cv) => {
            assert!(
                !cv.name.to_ascii_lowercase().starts_with("censusmortal"),
                "CharacterDetail leaked CensusMortal placeholder name '{}'",
                cv.name
            );
        }
        other => return Err(format!("expected CharacterDetail, got {other:?}").into()),
    }
    for (_, p) in host.db().people.iter() {
        if p.alive
            && !p.is_beast
            && p.realm_index >= 4
            && p.sect_id.as_deref().is_some_and(|s| !s.is_empty())
        {
            let rk = p.sect_rank.as_deref().unwrap_or("");
            assert!(
                !matches!(rk, "" | "tap_dich" | "ngoai_mon" | "noi_mon"),
                "Deity {} ({}) has junior sect rank '{rk}'",
                p.id,
                p.name
            );
        }
    }
    Ok(())
}

/// `T-078`: Observer Turn-1 and Y200 load emit 3–4 curated high-signal `opening_flashpoints`
/// referencing real entities/places in `WorldDb`, localized cleanly, and hidden in Mortal mode.
#[test]
fn t078_curated_opening_flashpoints_turn1_y200_and_mortal_fow() -> TestRes {
    // 1. Fresh Observer Turn-1 world (Y1200).
    let mut obs_host = new_game_host(4078, true, "tan_tu")?;
    let dash_en = match query_view(&mut obs_host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard, got {other:?}").into()),
    };
    let fps = dash_en
        .opening_flashpoints
        .as_ref()
        .ok_or("missing opening_flashpoints on Turn-1 ObserverDashboard")?;
    assert!(
        (3..=4).contains(&fps.len()),
        "expected 3..=4 opening_flashpoints on Turn-1, got {}",
        fps.len()
    );
    for fp in fps {
        assert!(!fp.id.is_empty() && !fp.title.is_empty() && !fp.summary.is_empty());
        assert!(
            matches!(
                fp.kind.as_str(),
                "border_dispute" | "prodigy_breakthrough" | "contested_relic" | "brewing_schism"
            ),
            "unexpected flashpoint kind '{}'",
            fp.kind
        );
        match fp.primary_kind.as_str() {
            "person" => {
                let pid: PersonId = fp.primary_id.parse()?;
                assert!(
                    obs_host.db().people.get(pid).is_some(),
                    "missing person {}",
                    fp.primary_id
                );
            }
            "sect" => {
                let sid: SectId = fp.primary_id.parse()?;
                assert!(
                    obs_host.db().sects.get(sid).is_some(),
                    "missing sect {}",
                    fp.primary_id
                );
            }
            "place" => {
                let lid =
                    parse_prefixed_id::<PlaceId>("l", &fp.primary_id).ok_or("bad place id")?;
                assert!(
                    obs_host.db().places.get(lid).is_some(),
                    "missing place {}",
                    fp.primary_id
                );
            }
            other => return Err(format!("bad primary_kind '{other}'").into()),
        }
        if let Some(ref pl) = fp.place_id {
            let lid = parse_prefixed_id::<PlaceId>("l", pl).ok_or("bad fp.place_id")?;
            assert!(
                obs_host.db().places.get(lid).is_some(),
                "missing fp.place_id {pl}"
            );
        }
        for pid_s in &fp.person_ids {
            let pid: PersonId = pid_s.parse()?;
            assert!(
                obs_host.db().people.get(pid).is_some(),
                "missing person_id {pid_s}"
            );
        }
    }

    // Verify Vietnamese localization differs from English titles.
    let dash_vi = match query_view(&mut obs_host, ViewReq::ObserverDashboard, "vi")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard vi, got {other:?}").into()),
    };
    let fps_vi = dash_vi
        .opening_flashpoints
        .as_ref()
        .ok_or("missing vi fps")?;
    assert_eq!(fps_vi.len(), fps.len());
    assert_ne!(
        fps_vi[0].title, fps[0].title,
        "Vietnamese flashpoint title must localize"
    );

    // 2. Imported Y200 Observer load emits 4 flashpoints with zero CensusMortal leaks.
    let mut y200_host = load_y200_via_import()?;
    assert!(matches!(
        post_cmd(
            &mut y200_host,
            Command::SetObserverMode {
                enabled: true,
                detach: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let y200_dash = match query_view(&mut y200_host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected Y200 ObserverDashboard, got {other:?}").into()),
    };
    let y200_fps = y200_dash
        .opening_flashpoints
        .as_ref()
        .ok_or("missing Y200 fps")?;
    assert_eq!(
        y200_fps.len(),
        4,
        "Y200 world should produce all 4 opening flashpoints"
    );
    for fp in y200_fps {
        assert!(!fp.title.contains("CensusMortal") && !fp.summary.contains("CensusMortal"));
    }

    // 3. Mortal mode suppresses opening_flashpoints (FoW guard).
    let mut mortal_host = new_game_host(4078, false, "tan_tu")?;
    let mortal_dash = match query_view(&mut mortal_host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected Mortal ObserverDashboard, got {other:?}").into()),
    };
    assert!(
        mortal_dash
            .opening_flashpoints
            .as_deref()
            .unwrap_or(&[])
            .is_empty(),
        "Mortal mode must not expose continental opening_flashpoints"
    );
    Ok(())
}

/// `T-079`: Journal milestones freeze true `unlocked_year` across advancing years, Spotlights
/// emit rich metadata instead of bare `"alive"`, Watchlist Dramas cap reports `watched <= 16`
/// separately from total continent arcs, and `WorldLegendsView` emits zero `#99` sentinels.
#[test]
fn t079_journal_stamped_years_enriched_spotlights_and_dramas_cap() -> TestRes {
    let mut host = load_y200_via_import()?;
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::SetObserverMode {
                enabled: true,
                detach: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let unlock_year = host.year();
    let unlock_season = host.season();

    // Unlock milestones at `unlock_year`.
    let place_id = host
        .db()
        .places
        .iter()
        .next()
        .map(|(lid, _)| format!("l{}", lid.get()))
        .ok_or("no place")?;
    assert!(matches!(
        god_op(
            &mut host,
            "shift_land_qi",
            Some(place_id),
            None,
            Some(1.5),
            None,
            Some(false)
        )?,
        Reply::ActionAck { .. }
    ));

    // Watch a living cultivator so Spotlights are populated.
    let watched_pid = pick_unpaired_adults(&host, 1)[0];
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: watched_pid.to_string(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));

    // Advance 5 seasons (> 1 year) and verify milestone `unlocked_year` stays frozen at `unlock_year`.
    for _ in 0..5 {
        host.step_with_observer(true, "observer", None);
    }
    assert!(
        host.year() > unlock_year,
        "world year must advance past unlock_year"
    );

    let dash = match query_view(&mut host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard, got {other:?}").into()),
    };

    // 1. Journal stamped years stay frozen on first unlock.
    let entries = dash
        .milestone_entries
        .as_ref()
        .ok_or("missing milestone_entries")?;
    for ms_id in ["first_divine_intervention", "shifted_dragon_vein"] {
        assert!(dash.milestones.iter().any(|m| m == ms_id));
        let entry = entries
            .iter()
            .find(|e| e.id == ms_id)
            .ok_or_else(|| format!("missing milestone_entry '{ms_id}'"))?;
        assert_eq!(
            entry.unlocked_year,
            Some(unlock_year),
            "milestone '{ms_id}' year must stay frozen at {unlock_year}, not tick to {}",
            dash.year
        );
        assert_eq!(entry.unlocked_season, Some(unlock_season));
    }

    // 2. Spotlights are enriched beyond bare `"alive"`.
    let w_entry = dash
        .watched
        .iter()
        .find(|w| w.target_id == watched_pid.to_string())
        .ok_or("watched cultivator missing from dashboard")?;
    assert_ne!(
        w_entry.detail, "alive",
        "Spotlight detail must not be bare 'alive'"
    );
    assert_ne!(
        w_entry.detail, "fallen",
        "Spotlight detail must not be bare 'fallen'"
    );
    assert!(
        w_entry.realm_index.is_some(),
        "Spotlight must carry realm_index"
    );
    assert!(w_entry.age.is_some(), "Spotlight must carry age");
    assert!(!w_entry.label.contains("CensusMortal"));

    // 3. Watchlist Dramas cap fixes `70/16` mismatch and scrubs raw `(STAGE_ACTIVE)`.
    assert_eq!(dash.watched_drama_cap, Some(16));
    assert_eq!(
        dash.watched_drama_count,
        Some(0),
        "unwatched continent dramas must not count toward 16 watched drama cap"
    );
    assert!(
        dash.active_drama_count > 0,
        "Y200 should have active continent dramas"
    );
    for arc in &dash.arcs {
        assert_eq!(arc.watched, Some(false));
        assert!(arc.family.is_some());
        assert!(arc.stage.is_some_and(|s| (1..=4).contains(&s)));
        assert!(
            !arc.subtitle.contains("STAGE_ACTIVE"),
            "arc subtitle leaked raw STAGE_ACTIVE: {}",
            arc.subtitle
        );
    }

    // Watching 2 specific arcs increments `watched_drama_count` to 2 (<= 16).
    let two_arcs: Vec<String> = dash.arcs.iter().take(2).map(|a| a.id.clone()).collect();
    for arc_id in &two_arcs {
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::ObserverWatch {
                    watch_kind: "arc".to_owned(),
                    target_id: arc_id.clone(),
                    watched: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
    }
    let dash2 = match query_view(&mut host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard 2, got {other:?}").into()),
    };
    assert_eq!(dash2.watched_drama_count, Some(two_arcs.len() as u32));
    assert!(dash2.watched_drama_count.unwrap_or(99) <= 16);
    for arc_id in &two_arcs {
        let row = dash2
            .arcs
            .iter()
            .find(|a| a.id == *arc_id)
            .ok_or("watched arc missing")?;
        assert_eq!(row.watched, Some(true));
    }

    // 4. WorldLegendsView great_powers has dense 1..=N ranks (zero `#99` sentinel).
    let legends = match query_view(&mut host, ViewReq::WorldLegends, "en")? {
        Reply::WorldLegends(v) => v,
        other => return Err(format!("expected WorldLegends, got {other:?}").into()),
    };
    let mut expected_rank = 0_i32;
    for gp in &legends.great_powers {
        assert_ne!(
            gp.hegemony_rank, 99,
            "great_power {} leaked #99 sentinel",
            gp.sect_id
        );
        if gp.status != "fallen" && gp.fell_year.is_none() {
            expected_rank += 1;
            assert_eq!(gp.hegemony_rank, expected_rank);
        } else {
            assert_eq!(gp.hegemony_rank, 0);
        }
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Mandatory 1:1 P0/P1 Regression Tests (`RC-W4R4-01` .. `RC-W4R4-09`)
// ---------------------------------------------------------------------------

/// `RC-W4R4-01` (`P0`): `ReplaySpectatorFight` (`milestone_records`) and `op_set_watch_star`
/// (`"id"` + `"watchlist_stars"`) preserve bit-identical `sim_hash` across `SaveSnapshot -> LoadTtd2`
/// and subsequent seasonal ticks.
#[test]
fn rc_w4r4_01_replay_spectator_fight_and_watch_star_preserve_sim_hash_across_ttd2_roundtrip()
-> TestRes {
    // Part A: `y200_prestate.json` starts with `w_observer_state == None`; setting a watch star
    // materializes `"id": "w_observer_state"` + `"watchlist_stars"`, which must NOT perturb `sim_hash`.
    let mut host_a = load_y200_via_import()?;
    let host_b = load_y200_via_import()?;
    assert!(host_a.db().world.w_observer_state.is_none());
    let star_reply = post_cmd(
        &mut host_a,
        Command::WorldMiscOp {
            op: "set_watch_star".to_owned(),
            target_id: Some("p1".to_owned()),
            aux_id: Some("2".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert!(matches!(star_reply, Reply::ActionAck { .. }));
    let snap_b64 = match post_cmd(&mut host_a, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}").into()),
    };
    let mut reloaded_a = SimHost::new(2026);
    reloaded_a.attach_game_data(shared_gd()?);
    assert!(matches!(
        post_cmd(
            &mut reloaded_a,
            Command::LoadTtd2 {
                base64_bytes: snap_b64,
            }
        )?,
        Reply::WorldSummary(_)
    ));
    assert_eq!(
        reloaded_a.sim_hash(),
        host_b.sim_hash(),
        "materializing w_observer_state (`id` + `watchlist_stars`) must not perturb sim_hash after TTD2 reload"
    );

    // Part B: `ReplaySpectatorFight` stamps `spectated_duel` in `milestone_records`; TTD2 reload
    // and next-season tick must remain bit-identical to an untouched twin host.
    let mut obs_a = new_game_host(4401, true, "tan_tu")?;
    let mut obs_b = new_game_host(4401, true, "tan_tu")?;
    let pair = pick_unpaired_adults(&obs_a, 2);
    let (p1_s, p2_s) = (pair[0].to_string(), pair[1].to_string());
    let desc = json!({
        "replay_id": "rep_r4_01",
        "a_id": p1_s,
        "b_id": p2_s,
        "seed": 4401,
    });
    for h in [&mut obs_a, &mut obs_b] {
        let obs = h
            .db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(Default::default);
        obs.insert("replay_descriptors".to_owned(), json!([desc.clone()]));
    }
    let replay_id = "rep_r4_01".to_owned();
    let h0 = obs_a.sim_hash();
    assert_eq!(h0, obs_b.sim_hash());
    let rep = post_cmd(&mut obs_a, Command::ReplaySpectatorFight { replay_id })?;
    assert!(matches!(rep, Reply::FightPlayback(_)), "replay: {rep:?}");
    assert!(
        obs_a
            .db()
            .world
            .w_observer_state
            .as_ref()
            .and_then(|o| o.get("milestone_records"))
            .and_then(|m| m.get("spectated_duel"))
            .is_some(),
        "ReplaySpectatorFight must stamp spectated_duel in milestone_records"
    );
    let b64 = match post_cmd(&mut obs_a, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}").into()),
    };
    let mut obs_reloaded = SimHost::new(4401);
    obs_reloaded.attach_game_data(shared_gd()?);
    assert!(matches!(
        post_cmd(&mut obs_reloaded, Command::LoadTtd2 { base64_bytes: b64 })?,
        Reply::WorldSummary(_)
    ));
    assert_eq!(
        obs_reloaded.sim_hash(),
        h0,
        "ReplaySpectatorFight milestone_records must not diverge sim_hash on TTD2 roundtrip"
    );
    assert!(matches!(
        post_cmd(
            &mut obs_reloaded,
            Command::PassSeason {
                observer_only: true
            }
        )?,
        Reply::SeasonReport { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut obs_b,
            Command::PassSeason {
                observer_only: true
            }
        )?,
        Reply::SeasonReport { .. }
    ));
    assert_eq!(
        obs_reloaded.sim_hash(),
        obs_b.sim_hash(),
        "twin observer hosts must stay bit-identical after next season"
    );
    Ok(())
}

/// `RC-W4R4-02` (`P0`): `import_godot_json_bytes` is strictly mutation-free over
/// `sim_state::import_godot_json_save` (zero `WorldDb` name/rank overwrites), while read-only
/// views project `CensusMortal_*` cleanly without leaking placeholders.
#[test]
fn rc_w4r4_02_import_godot_json_is_pure_and_census_name_sanitized_in_views_only() -> TestRes {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw_bytes = FsAssetSource::new(dir, None).read_bytes("y200_prestate.json")?;
    let raw_import = sim_state::import_godot_json_save(&raw_bytes)?;
    let p5267: PersonId = "p5267".parse()?;
    let raw_name = raw_import
        .db
        .people
        .get(p5267)
        .ok_or("missing p5267 in raw import")?
        .name
        .clone();
    assert_eq!(raw_name, "CensusMortal_11");

    let mut host = SimHost::new(2026);
    host.attach_game_data(shared_gd()?);
    host.import_godot_json_bytes(&raw_bytes)?;
    assert_eq!(
        host.db().people.get(p5267).map(|p| p.name.as_str()),
        Some("CensusMortal_11"),
        "import_godot_json_bytes must preserve raw PersonRecord.name"
    );

    // Mutated Godot JSON copy with a Realm-4 player at `ngoai_mon` and a Realm-3 `retired_head`
    // elder with `sect_rank: null`: loader must NEVER overwrite either `sect_rank`.
    let mut parsed: Value = serde_json::from_slice(&raw_bytes)?;
    let mut checked_elder = String::new();
    if let Some(people) = parsed
        .get_mut("db")
        .and_then(|d| d.get_mut("tables"))
        .and_then(|t| t.get_mut("people"))
        .and_then(Value::as_object_mut)
    {
        if let Some(pl) = people.get_mut("p5267").and_then(Value::as_object_mut) {
            pl.insert("realm_index".to_owned(), json!(4));
            pl.insert("sect_id".to_owned(), json!("s1"));
            pl.insert("sect_rank".to_owned(), json!("ngoai_mon"));
        }
        for (pid_k, pv) in people.iter_mut() {
            let Some(obj) = pv.as_object_mut() else {
                continue;
            };
            if pid_k != "p5267"
                && obj.get("alive").and_then(Value::as_bool) == Some(true)
                && obj.get("realm_index").and_then(Value::as_i64) == Some(3)
                && obj
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
            {
                obj.insert("sect_rank".to_owned(), Value::Null);
                obj.insert("authored_rank".to_owned(), json!("retired_head"));
                checked_elder = pid_k.clone();
                break;
            }
        }
    }
    assert!(!checked_elder.is_empty(), "need a Realm-3 elder to test");
    let custom_bytes = serde_json::to_vec(&parsed)?;
    let mut host_custom = SimHost::new(2026);
    host_custom.attach_game_data(shared_gd()?);
    host_custom.import_godot_json_bytes(&custom_bytes)?;
    assert_eq!(
        host_custom
            .db()
            .people
            .get(p5267)
            .and_then(|p| p.sect_rank.as_deref()),
        Some("ngoai_mon"),
        "import loader must never overwrite player sect_rank"
    );
    let elder_pid: PersonId = checked_elder.parse()?;
    assert_eq!(
        host_custom
            .db()
            .people
            .get(elder_pid)
            .and_then(|p| p.sect_rank.as_deref()),
        None,
        "import loader must never overwrite authored_rank-only elder sect_rank"
    );

    // Read-only views must project `p5267` cleanly with zero `"CensusMortal"` strings.
    let cv = match query_view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p5267".to_owned()),
        },
        "en",
    )? {
        Reply::CharacterDetail(v) => v,
        other => return Err(format!("expected CharacterDetail, got {other:?}").into()),
    };
    assert!(
        !cv.name.contains("CensusMortal"),
        "CharacterDetail: {}",
        cv.name
    );
    let hud = match query_view(
        &mut host,
        ViewReq::PlayerHudSummary {
            person_id: Some("p5267".to_owned()),
        },
        "en",
    )? {
        Reply::PlayerHudSummary(v) => v,
        other => return Err(format!("expected PlayerHudSummary, got {other:?}").into()),
    };
    assert!(
        !hud.name.contains("CensusMortal"),
        "PlayerHudSummary: {}",
        hud.name
    );
    let place = match query_view(
        &mut host,
        ViewReq::PlaceDetail {
            place_id: "l51".to_owned(),
        },
        "en",
    )? {
        Reply::PlaceDetail(v) => v,
        other => return Err(format!("expected PlaceDetail, got {other:?}").into()),
    };
    assert!(
        place
            .residents_sample
            .iter()
            .all(|n| !n.contains("CensusMortal")),
        "PlaceDetail(l51) residents_sample leaked CensusMortal: {:?}",
        place.residents_sample
    );
    assert!(
        place
            .residents
            .iter()
            .all(|r| !r.name.contains("CensusMortal")),
        "PlaceDetail(l51) residents leaked CensusMortal"
    );
    let finder = match query_view(
        &mut host,
        ViewReq::CharacterFinder {
            query: "p5267".to_owned(),
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 10,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
        },
        "en",
    )? {
        Reply::CharacterFinder(v) => v,
        other => return Err(format!("expected CharacterFinder, got {other:?}").into()),
    };
    let finder_row = finder
        .rows
        .iter()
        .find(|r| r.person_id == "p5267")
        .ok_or("missing p5267 in CharacterFinder(query='p5267')")?;
    assert!(
        !finder_row.name.contains("CensusMortal"),
        "CharacterFinder leaked CensusMortal: {}",
        finder_row.name
    );
    let ranks = match query_view(
        &mut host,
        ViewReq::Rankings {
            realm_filter: None,
            offset: 0,
            limit: 10,
            query: Some("p5267".to_owned()),
            sort_by: None,
            sort_dir: None,
            known_only: None,
            location_filter: None,
            subject_id: Some("p5267".to_owned()),
        },
        "en",
    )? {
        Reply::Rankings(v) => v,
        other => return Err(format!("expected Rankings, got {other:?}").into()),
    };
    if let Some(r_row) = ranks.rows.iter().find(|r| r.person_id == "p5267") {
        assert!(
            !r_row.name.contains("CensusMortal"),
            "Rankings leaked CensusMortal: {}",
            r_row.name
        );
    }
    if let Some(sub_row) = ranks.subject_row.as_ref() {
        assert!(
            !sub_row.name.contains("CensusMortal"),
            "Rankings subject_row leaked CensusMortal: {}",
            sub_row.name
        );
    }
    let title = match query_view(&mut host, ViewReq::TitleState, "en")? {
        Reply::TitleState(v) => v,
        other => return Err(format!("expected TitleState, got {other:?}").into()),
    };
    assert!(
        title
            .active_player_name
            .as_deref()
            .is_none_or(|n| !n.contains("CensusMortal")),
        "TitleState leaked CensusMortal: {:?}",
        title.active_player_name
    );
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: "p5267".to_owned(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let dash = match query_view(&mut host, ViewReq::ObserverDashboard, "en")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard, got {other:?}").into()),
    };
    let wp = dash
        .watched
        .iter()
        .find(|w| w.target_id == "p5267")
        .ok_or("missing watched p5267")?;
    assert!(
        !wp.label.contains("CensusMortal"),
        "ObserverDashboard watched label leaked CensusMortal: {}",
        wp.label
    );
    Ok(())
}

/// `RC-W4R4-03` (`P1`): `op_edit_tie` rejects pinned `amount < pin_w` & feud `0` / `< 60`, keeps
/// directed `feud` asymmetric without `"rival"` leak or decay, honors `soft_reserve` capacity, and
/// preserves locked oracle vector `v209_edit_tie_ok` (`edit_tie(p1, p1000, friend, None)` -> `"no room"`).
#[test]
fn rc_w4r4_03_edit_tie_pinned_floor_feud_asymmetry_and_soft_reserve_capacity() -> TestRes {
    let mut host = new_game_host(4403, true, "tan_tu")?;
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    let adults = pick_unpaired_adults(&host, 10);
    assert!(adults.len() >= 10);
    let (a, b, c, d) = (adults[0], adults[1], adults[2], adults[3]);
    let (a_s, b_s, c_s, d_s) = (a.to_string(), b.to_string(), c.to_string(), d.to_string());

    // (a) Pinned bonds reject amounts below their pin weight instead of silently flooring.
    for (kind, bad_amt) in [("dao_lu", 20.0), ("ket_nghia", 20.0), ("su_do", 10.0)] {
        assert_err_code(
            god_op(
                &mut host,
                "edit_tie",
                Some(a_s.clone()),
                Some(b_s.clone()),
                Some(bad_amt),
                Some(kind),
                None,
            )?,
            "amount_out_of_range",
            kind,
        )?;
    }

    // (b) Feud rejects 0.0 and |amount| < 60.0.
    for bad_feud in [0.0, -30.0, 30.0] {
        assert_err_code(
            god_op(
                &mut host,
                "edit_tie",
                Some(c_s.clone()),
                Some(d_s.clone()),
                Some(bad_feud),
                Some("feud"),
                None,
            )?,
            "amount_out_of_range",
            "feud out of range",
        )?;
    }

    // (c) Directed feud(-80.0): `c -> d` is -80.0, `d -> c` has NO symmetric rival leak (`soft == None`),
    // and score stays -80.0 after advancing 4 seasons (no decay).
    assert!(matches!(
        god_op(
            &mut host,
            "edit_tie",
            Some(c_s.clone()),
            Some(d_s.clone()),
            Some(-80.0),
            Some("feud"),
            None,
        )?,
        Reply::ActionAck { .. }
    ));
    let tid_cd = host.db().tie_by_pair(c, d).ok_or("missing feud tie")?;
    assert!(
        host.db()
            .ties
            .get(tid_cd)
            .ok_or("missing tid_cd")?
            .soft
            .is_none(),
        "feud must NOT leak a soft rival onto the tie record"
    );
    let tcfg = sim_world::ties::TiesConfig::default();
    let abs_s0 = i64::from(host.year()) * 4 + i64::from(host.season());
    assert!(
        (sim_world::ties::tie_value(&tcfg, host.db(), c, d, abs_s0) - (-80.0)).abs() < 1e-3,
        "directed c->d feud must be -80.0"
    );
    assert!(
        sim_world::ties::tie_value(&tcfg, host.db(), d, c, abs_s0).abs() < 1e-3,
        "reverse d->c must be 0.0 (no rival leak)"
    );
    for _ in 0..4 {
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::PassSeason {
                    observer_only: true
                }
            )?,
            Reply::SeasonReport { .. }
        ));
    }
    let abs_s1 = i64::from(host.year()) * 4 + i64::from(host.season());
    assert!(
        (sim_world::ties::tie_value(&tcfg, host.db(), c, d, abs_s1) - (-80.0)).abs() < 1e-3,
        "directed feud intensity must NOT decay across 4 seasons"
    );

    // (d) Soft-reserve capacity: ordinary NPC (cap=6, soft_reserve=2) with 5 pinned + 1 soft tie
    // (`ties_by_person().len() == 6 == cap`, `soft_limit = max(2, 6 - 5) = 2`) still has 1 free
    // soft-reserve slot, so `edit_tie(npc, peer, "friend", Some(60.0))` must SUCCEED.
    let npc = adults[4];
    let peer = adults[5];
    let npc_s = npc.to_string();
    let peer_s = peer.to_string();
    if let Some(p) = host.db_mut().people.get_mut(npc) {
        p.realm_index = 0;
        p.sect_rank = None;
        p.authored_rank = None;
        p.cast_key = None;
        p.is_player = false;
    }
    let cur_tids: Vec<_> = host.db().ties_by_person(npc).to_vec();
    for tid in cur_tids {
        sim_world::ties::end_record(host.db_mut(), tid, "test_reset", abs_s1);
    }
    // Pin 5 ties + 1 soft tie (total 6 == cap, soft_limit == 2 -> 1 free soft slot).
    for &other in &adults[6..10] {
        assert!(sim_world::ties::add_pinned(
            host.db_mut(),
            npc,
            other,
            "ket_nghia",
            abs_s1
        ));
    }
    let extra_pin = pick_unpaired_adults(&host, 12)
        .into_iter()
        .find(|&p| p != npc && p != peer && !adults[6..10].contains(&p))
        .ok_or("extra pin")?;
    assert!(sim_world::ties::add_pinned(
        host.db_mut(),
        npc,
        extra_pin,
        "kin",
        abs_s1
    ));
    let extra_soft = pick_unpaired_adults(&host, 14)
        .into_iter()
        .find(|&p| p != npc && p != peer && p != extra_pin && !adults[6..10].contains(&p))
        .ok_or("extra soft")?;
    sim_world::ties::write_soft(
        &tcfg,
        host.db_mut(),
        &sim_world::ties::SoftWrite {
            holder: npc,
            other: extra_soft,
            kind: "friend".to_owned(),
            delta_units: 80,
            season: abs_s1,
            outside_cap: false,
            deed: true,
            floor: true,
            cause: json!({"kind": "test"}),
        },
    );
    assert_eq!(host.db().ties_by_person(npc).len(), 6);
    let r_soft = god_op(
        &mut host,
        "edit_tie",
        Some(npc_s),
        Some(peer_s),
        Some(60.0),
        Some("friend"),
        None,
    )?;
    assert!(
        matches!(r_soft, Reply::ActionAck { .. }),
        "soft_reserve slot must allow edit_tie friend: {r_soft:?}"
    );

    // (e) Locked oracle parity (`v209_edit_tie_ok`): `edit_tie(p1, p1000, friend, None)` on Y200 -> `"no room"`.
    let mut y200 = load_y200_via_import()?;
    assert!(matches!(
        post_cmd(&mut y200, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert_err_code(
        god_op(
            &mut y200,
            "edit_tie",
            Some("p1".to_owned()),
            Some("p1000".to_owned()),
            None,
            Some("friend"),
            None,
        )?,
        "no room",
        "v209_edit_tie_ok parity",
    )?;
    Ok(())
}

/// `RC-W4R4-04` (`P1`): Ascended `hoa_than` (both rated and previously unrated) departs cleanly
/// (`alive = false`, `stage` preserved, `db.audit().is_ok()`, `ledger_gap < 1e-5`, `"gone"` rating
/// persists across 4 live-rated seasons), and ALL mortal god ops + `PossessNpc` return `already_ascended`.
#[test]
fn rc_w4r4_04_ascended_hoa_than_excluded_from_ticker_ratings_god_ops_and_possess() -> TestRes {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw = FsAssetSource::new(dir, None).read_bytes("y200_prestate.json")?;
    let save = sim_state::import_godot_json_save(&raw)?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(shared_gd()?);
    let year = i32::try_from(save.session.year).unwrap_or(1400);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(2026);
    let mut db = save.db;
    db.try_switch_player(None)?;
    host.install_world_state(year, season, 2026, rng_state, db, true);
    host.session_mut().player_id.clear();
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    let target_pid = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&pid| {
            host.db()
                .people
                .get(pid)
                .is_some_and(|p| !p.is_beast && !p.is_player && p.realm_index >= 4)
        })
        .ok_or("missing Realm-4 NPC in y200")?;
    let target_s = target_pid.to_string();
    host.db_mut().ratings.shift_remove(&target_s);
    if let Some(p) = host.db_mut().people.get_mut(target_pid) {
        p.realm_index = 4;
        p.stage = 3;
        p.level = 110;
        p.vitality = 1.0;
        p.thien_phu = Some(sim_data::ThienPhuRecord {
            ngo_tinh: 80.0,
            can_cot: 80.0,
            than_hon: 80.0,
            khi_van: 80.0,
            dao_tam: 80.0,
            mi_luc: 50.0,
            nghi_luc: 80.0,
        });
    }

    let pre_asc_eid = host.db().events.next_id();
    let trib = god_op(
        &mut host,
        "trigger_tribulation",
        Some(target_s.clone()),
        None,
        None,
        None,
        None,
    )?;
    match &trib {
        Reply::ActionAck { message, .. } => {
            assert!(
                message.contains("ascended"),
                "expected ascension: {message}"
            );
        }
        other => return Err(format!("expected ActionAck, got {other:?}").into()),
    }
    // P2-1: Ascension must NOT emit a bogus `tick_death` headline ("from mortal wounds").
    for raw_eid in pre_asc_eid..host.db().events.next_id() {
        if let Some(eid) = sim_core::EventId::from_u32(raw_eid)
            && let Some(ev) = host.db().events.get(eid)
        {
            assert_ne!(
                ev.event_type.as_deref(),
                Some("tick_death"),
                "ascension must not emit bogus tick_death event: {:?}",
                ev.text
            );
        }
    }
    let p_after = host.db().people.get(target_pid).ok_or("missing target")?;
    assert_eq!(
        p_after.extras.get("ascended").and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(p_after.stage, 3);
    assert!(!p_after.alive);
    let age_at_asc = p_after.age;
    assert!(!host.db().living().contains(&target_pid));
    assert!(
        host.db().audit().is_ok(),
        "WorldDb audit failed: {:?}",
        host.db().audit()
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);
    let gone_rec = host
        .db()
        .ratings
        .get(&target_s)
        .ok_or("missing gone rating stub")?;
    assert_eq!(gone_rec.state.as_deref(), Some("gone"));
    assert_eq!(gone_rec.id, target_s);
    // P2-2: Watched ascended memorial localizes cleanly in VI & ZH.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: target_s.clone(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let dash_vi = match query_view(&mut host, ViewReq::ObserverDashboard, "vi")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard vi, got {other:?}").into()),
    };
    let mem_vi = dash_vi
        .memorials
        .iter()
        .find(|m| m.id == target_s)
        .ok_or("missing ascended memorial in VI")?;
    assert_eq!(mem_vi.subtitle, "Phi Thăng");
    let dash_zh = match query_view(&mut host, ViewReq::ObserverDashboard, "zh_CN")? {
        Reply::ObserverDashboard(v) => v,
        other => return Err(format!("expected ObserverDashboard zh, got {other:?}").into()),
    };
    let mem_zh = dash_zh
        .memorials
        .iter()
        .find(|m| m.id == target_s)
        .ok_or("missing ascended memorial in ZH")?;
    assert_eq!(mem_zh.subtitle, "飞升");

    // Advance 4 seasons: rating must stay `"gone"`, rankings omit them, age never advances.
    for _ in 0..4 {
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::PassSeason {
                    observer_only: true
                }
            )?,
            Reply::SeasonReport { .. }
        ));
    }
    assert_eq!(
        host.db()
            .ratings
            .get(&target_s)
            .and_then(|r| r.state.as_deref()),
        Some("gone")
    );
    assert!(
        (host.db().people.get(target_pid).ok_or("missing")?.age - age_at_asc).abs() < 1e-6,
        "ascended immortal age must not tick forward"
    );

    // Every mortal god_op + PossessNpc must return `already_ascended` (NEVER `dead_person`!).
    let peer_s = pick_unpaired_adults(&host, 1)[0].to_string();
    let any_place = host
        .db()
        .places
        .iter()
        .next()
        .ok_or("no place")?
        .1
        .id
        .clone();
    for (op, sec, amt, txt) in [
        ("grant_stones", None, Some(100.0), None),
        ("advance_realm", None, None, None),
        ("edit_trait", None, None, Some("kind")),
        ("edit_tie", Some(peer_s.clone()), Some(50.0), Some("friend")),
        ("relocate_npc", None, None, Some(any_place.as_str())),
        ("force_duel", Some(peer_s.clone()), None, None),
        ("trigger_arc", Some(peer_s), None, Some("blood_vendetta")),
        ("trigger_tribulation", None, None, None),
        (
            "found_sect",
            Some(any_place.clone()),
            None,
            Some("Ascended Hall"),
        ),
        ("bless_bloodline", None, None, None),
    ] {
        assert_err_code(
            god_op(&mut host, op, Some(target_s.clone()), sec, amt, txt, None)?,
            "already_ascended",
            op,
        )?;
    }
    assert_err_code(
        post_cmd(
            &mut host,
            Command::PossessNpc {
                person_id: target_s,
            },
        )?,
        "already_ascended",
        "PossessNpc ascended",
    )?;
    Ok(())
}

/// `RC-W4R4-05` (`P1`): Authoritative `sim-world::economy::outbound` blocks the equipped starting
/// manual across ALL outbound channels (market sell, pawn, auction consign, barter) while allowing
/// duplicate copies of the same technique manual to be sold cleanly.
#[test]
fn rc_w4r4_05_starting_manual_blocked_by_authoritative_outbound_channels_and_duplicates_sellable()
-> TestRes {
    for origin in ["tan_tu", "tong_mon", "gia_toc"] {
        let mut host = new_game_host(4405, false, origin)?;
        let pid: PersonId = host.session().player_id.parse()?;
        // Relocate player to an open market place so market/pawn/auction access checks pass.
        let (mk_id, mk_lid, mk_place) = host
            .db()
            .places
            .iter()
            .find_map(|(lid, pl)| {
                let mk = sim_world::economy::world_economy::market_of_region(
                    host.db(),
                    pl.region_id.as_deref()?,
                );
                if !mk.starts_with("mk:") {
                    return None;
                }
                let ok = sim_world::economy::market_ops::market_access_check(
                    host.db(),
                    &pl.id,
                    host.db().people.get(pid).and_then(|p| p.sect_id.as_deref()),
                )
                .ok;
                ok.then(|| (mk, lid, pl.id.clone()))
            })
            .ok_or("no open market place")?;
        let _ = host.db_mut().set_person_location(pid, Some(mk_lid));
        let main_tech = host
            .db()
            .people
            .get(pid)
            .and_then(|p| p.main_tech.clone())
            .ok_or("missing main_tech")?;
        let starter_iid = host
            .db()
            .items_by_owner(&pid.to_string())
            .iter()
            .copied()
            .find(|&iid| {
                host.db().items.get(iid).is_some_and(|it| {
                    matches!(it.kind.as_deref(), Some("cong_phap" | "manual"))
                        && it.tech_id.is_none()
                        && it.template_id.as_deref() == Some(main_tech.as_str())
                })
            })
            .ok_or_else(|| format!("missing starting manual for {origin}"))?;
        let starter_s = starter_iid.to_string();

        // Both market (`require_market=true`) and barter (`require_market=false`) outbound gates block it.
        assert_eq!(
            sim_world::economy::outbound::validate_outbound_item(
                host.db(),
                pid,
                &mk_place,
                starter_iid,
                true
            ),
            Err("equipped_item".to_owned())
        );
        assert_eq!(
            sim_world::economy::outbound::validate_outbound_item(
                host.db(),
                pid,
                &mk_place,
                starter_iid,
                false
            ),
            Err("equipped_item".to_owned())
        );
        // Live wire commands (PawnItem + MarketTrade sell) refuse and keep item owned by player.
        let pawn = post_cmd(
            &mut host,
            Command::PawnItem {
                market_id: mk_id.clone(),
                item_id: starter_s.clone(),
            },
        )?;
        assert!(
            matches!(pawn, Reply::Error { .. }),
            "pawn must refuse: {pawn:?}"
        );
        let sell = post_cmd(
            &mut host,
            Command::MarketTrade {
                market_id: mk_id,
                good_id: starter_s.clone(),
                side: "sell".to_owned(),
                qty: 1,
            },
        )?;
        assert!(
            matches!(sell, Reply::Error { .. }),
            "sell must refuse: {sell:?}"
        );
        assert_eq!(
            host.db()
                .items
                .get(starter_iid)
                .and_then(|it| it.owner_id.as_deref()),
            Some(pid.to_string().as_str())
        );

        // Spawning a second duplicate copy with the same `template_id` must stay sellable!
        let mut dup = host.db().items.get(starter_iid).ok_or("starter")?.clone();
        let dup_iid = sim_core::ItemId::from_u32(host.db().items.next_id()).ok_or("alloc dup")?;
        dup.id = dup_iid.to_string();
        dup.bound = Some(false);
        host.db_mut().upsert_item(dup_iid, dup);
        assert_eq!(
            sim_world::economy::outbound::validate_outbound_item(
                host.db(),
                pid,
                &mk_place,
                dup_iid,
                false
            ),
            Ok(()),
            "duplicate manual copy must remain sellable while equipped starting manual stays locked"
        );
    }
    Ok(())
}

/// `RC-W4R4-06` (`P1`): `collect_opening_flashpoints` validates every emitted entity ID, rejects
/// self-disputes (`sa == sb`), never attributes dead/player relics to `origin_market`, reads
/// object-form arc roles (`{"pid": ...}`), and suppresses flashpoints when `observer_mode == false`
/// even with `session == None`.
#[test]
fn rc_w4r4_06_flashpoints_validate_ids_relic_ownership_and_mortal_fow_without_session() -> TestRes {
    use sim_data::{ItemRecord, PersonRecord, PlaceRecord, SectRecord};
    let mut db = sim_state::WorldDb::new();

    // 1. Places + two active sects + self-dispute persisted flashpoint + dangling lord vassal.
    let l1 = parse_prefixed_id::<PlaceId>("l", "l1").ok_or("l1")?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Azure Peak".to_owned(),
            ..PlaceRecord::default()
        },
    );
    let s1: SectId = "s1".parse()?;
    let s2: SectId = "s2".parse()?;
    let s3: SectId = "s3".parse()?;
    db.sects.insert(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Cloud Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            leader_id: Some("p9999".to_owned()), // dangling leader
            ..SectRecord::default()
        },
    );
    db.sects.insert(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Iron Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Dangling Vassal".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            lord_id: Some("s8888".to_owned()), // dangling lord
            loyalty: Some(10.0),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    let mut wars = sim_core::OrdMap::new();
    wars.insert(
        "opening_flashpoints".to_owned(),
        json!([{"kind": "border_dispute", "sect_ids": ["s1", "s1"], "escalated": true}]),
    );
    db.world.w_wars = Some(wars);

    // 2. Prodigy with dangling `sect_id`, dead relic holder, and arc lead with object-form role.
    let p10: PersonId = "p10".parse()?;
    let p11: PersonId = "p11".parse()?;
    db.upsert_person(
        p10,
        PersonRecord {
            id: "p10".to_owned(),
            name: "Lin Qing".to_owned(),
            alive: true,
            age: 40.0,
            realm_index: 3,
            level: 65,
            sect_id: Some("s9999".to_owned()), // dangling sect_id
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p11,
        PersonRecord {
            id: "p11".to_owned(),
            name: "Fallen Sage".to_owned(),
            alive: false,
            age: 200.0,
            realm_index: 4,
            ..PersonRecord::default()
        },
    );
    // Grade-3 relic owned by DEAD p11 with `origin_market: "l1"` must NOT emit as place `"l1"`.
    let i1 = sim_core::ItemId::from_u32(db.items.next_id()).ok_or("i1")?;
    db.upsert_item(
        i1,
        ItemRecord {
            id: i1.to_string(),
            name: Some("Dead Relic".to_owned()),
            grade: Some(3),
            owner_id: Some("p11".to_owned()),
            origin_market: Some("l1".to_owned()),
            ..ItemRecord::default()
        },
    );
    // Active arc with object-form role `{"pid": "p10"}`.
    let mut arcs = sim_core::OrdMap::new();
    arcs.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_obj_1",
            "family": "sect_schism",
            "stage": 2,
            "state": "STAGE_ACTIVE",
            "roles": { "lead_a": { "pid": "p10" } }
        }]),
    );
    db.world.w_npc_arcs = Some(arcs);

    // Observer mode emits validated flashpoints:
    let obs_dash = sim_session::views::observer_god::build_observer_dashboard(
        &sim_session::views::observer_god::ObserverDashboardParams {
            year: 1200,
            season: 0,
            observer_mode: true,
            sandbox_enabled: true,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &sim_core::OrdMap::new(),
            pinned_replays: &[],
            db: &db,
        },
    );
    let fps = obs_dash.opening_flashpoints.unwrap_or_default();
    let border = fps
        .iter()
        .find(|f| f.kind == "border_dispute")
        .ok_or("missing border_dispute")?;
    assert_ne!(
        Some(border.primary_id.as_str()),
        border.secondary_id.as_deref(),
        "self-dispute s1 vs s1 must be rejected"
    );
    assert!(
        fps.iter().all(|f| f.kind != "contested_relic"),
        "dead-owned relic must NOT be attributed to origin_market l1"
    );
    let schism = fps
        .iter()
        .find(|f| f.kind == "brewing_schism")
        .ok_or("object-form arc role must emit brewing_schism")?;
    assert_eq!(schism.primary_id, "p10");
    for fp in &fps {
        if let Some(ref sid) = fp.sect_id {
            let parsed: SectId = sid.parse()?;
            assert!(db.sects.get(parsed).is_some(), "dangling sect_id {sid}");
        }
        for sid in &fp.sect_ids {
            let parsed: SectId = sid.parse()?;
            assert!(db.sects.get(parsed).is_some(), "dangling sect_ids {sid}");
        }
    }

    // Mortal mode (`observer_mode: false`, `session: None`) must suppress ALL flashpoints!
    let mortal_dash = sim_session::views::observer_god::build_observer_dashboard(
        &sim_session::views::observer_god::ObserverDashboardParams {
            year: 1200,
            season: 0,
            observer_mode: false,
            sandbox_enabled: false,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &sim_core::OrdMap::new(),
            pinned_replays: &[],
            db: &db,
        },
    );
    assert!(
        mortal_dash
            .opening_flashpoints
            .unwrap_or_default()
            .is_empty(),
        "observer_mode=false with session=None must still suppress opening_flashpoints"
    );
    Ok(())
}

/// `RC-W4R4-09`: `ObserverDashboardView.watched_drama_cap` reads `gd.observer_mode.caps["watchlist_arcs"]`
/// dynamically instead of hardcoding `16`.
#[test]
fn rc_w4r4_09_watchlist_arcs_cap_reads_gamedata_config() -> TestRes {
    let mut gd = (*shared_gd()?).clone();
    gd.observer_mode
        .caps
        .insert("watchlist_arcs".to_owned(), sim_data::DataVal::Int(24));
    let db = sim_state::WorldDb::new();
    let dash = sim_session::views::observer_god::build_observer_dashboard_with_gd(
        &sim_session::views::observer_god::ObserverDashboardParams {
            year: 1200,
            season: 0,
            observer_mode: true,
            sandbox_enabled: false,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &sim_core::OrdMap::new(),
            pinned_replays: &[],
            db: &db,
        },
        None,
        Some(&gd),
    );
    assert_eq!(dash.watched_drama_cap, Some(24));
    Ok(())
}
