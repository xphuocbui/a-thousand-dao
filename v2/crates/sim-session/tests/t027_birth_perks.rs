//! `T-027` (`RC24-016` / `RC24-017`) verification suite:
//! 1. Custom Birth (`tu_dinh`) applies `custom_talents` / `custom_purities` / `custom_variants`
//!    BEFORE `spawn_player` picks `start_node`, starting sect compatibility, and starter `cong_phap`.
//! 2. Fated (`thien_dinh`) birth rolls true deterministic seed-driven random spirit roots across seeds.
//! 3. `"balanced"` root preset matches Title copy (`Three-Element Root`: Wood / Fire / Earth).
//! 4. Mortal `Command::NewGame` seeds Turn-1 `pending_perk_offer` (Birth Destiny Perk ceremony)
//!    with explicit `resumed: false` (Wave 27F), while Observer Mode skips it cleanly.

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::Value;
use sim_api::{Command, PendingModalPayload, Reply, U64Str, ViewReq, WireRequest};
use sim_core::{GodotPcg32, PersonId, SectId};
use sim_data::{DataVal, FsAssetSource, GameData};
use sim_rules::character::linh_can::LinhCan;
use sim_session::SimHost;
use sim_session::worldgen::{WorldGenOptions, generate_world};
use sim_world::demographics::admission::{AdmissionConfig, admits_outer};

type TestRes<T = ()> = Result<T, String>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: None,
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn post_view_loc(host: &mut SimHost, view: ViewReq, locale: &str) -> TestRes<Reply> {
    let raw = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode view: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn player_id(host: &SimHost) -> TestRes<PersonId> {
    host.session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("invalid player_id '{}': {e}", host.session().player_id))
}

#[test]
fn t027_custom_birth_drives_start_node_manual_and_sect_pre_spawn() -> TestRes {
    let gd = shared_gd()?;
    let admit_cfg = AdmissionConfig::from_game_data(&gd);

    // 1. Pure Fire custom birth with Sect origin (`tong_mon`, huyen tier 1).
    let mut talents = BTreeMap::new();
    talents.insert("ngo_tinh".to_owned(), 88.0);
    talents.insert("can_cot".to_owned(), 77.0);
    talents.insert("khi_van".to_owned(), 91.0);
    let mut purities = BTreeMap::new();
    purities.insert("hoa".to_owned(), 94.0);

    let mut host = SimHost::new(2701);
    host.attach_game_data(Arc::clone(&gd));
    let rep = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(2701),
            name: "Flame Custom".to_owned(),
            origin_id: "tong_mon".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("male".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: Some(Box::new(talents)),
            custom_purities: Some(Box::new(purities)),
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(matches!(rep, Reply::WorldSummary(_)), "got {rep:?}");

    let pid = player_id(&host)?;
    let p = host.db().people.get(pid).ok_or("player missing")?;

    // Custom talents honored.
    let tp = p.thien_phu.as_ref().ok_or("thien_phu missing")?;
    assert!((tp.ngo_tinh - 88.0).abs() < 1e-6);
    assert!((tp.can_cot - 77.0).abs() < 1e-6);
    assert!((tp.khi_van - 91.0).abs() < 1e-6);

    // Custom purities honored exclusively (no leaked balanced elements).
    let elems = p
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("elements"))
        .and_then(Value::as_object)
        .ok_or("elements missing")?;
    assert_eq!(elems.len(), 1, "expected only hoa, got {elems:?}");
    assert_eq!(elems.get("hoa").and_then(Value::as_f64), Some(94.0));

    // Pre-spawn start_node matches Fire (`hoa`).
    let fire_start = *gd
        .dao_do_map
        .starts
        .get(&"hoa".to_owned())
        .ok_or("hoa start missing")?;
    assert!(
        p.tree_nodes.contains(&fire_start),
        "expected Fire start node {fire_start}, got {:?}",
        p.tree_nodes
    );

    // Starter `cong_phap` matches Fire (`hoa`) at `tong_mon` Huyền tier (tier 1).
    let main_id = p.main_tech.as_deref().ok_or("main_tech missing")?;
    let tpl = gd
        .items_cong_phap
        .templates
        .get_by_key(main_id)
        .ok_or_else(|| format!("unknown starter manual {main_id}"))?;
    assert_eq!(tpl.tech_kind, "main");
    assert_eq!(tpl.tier, 1);
    let tpl_els: Vec<&str> = tpl
        .names
        .as_list()
        .map(|l| l.iter().filter_map(DataVal::as_str).collect())
        .unwrap_or_default();
    assert_eq!(
        tpl_els,
        vec!["hoa"],
        "pure Fire custom birth must start with a pure Fire manual, got {main_id} ({tpl_els:?})"
    );

    // Starting sect is active and admits the player's custom Fire root.
    let sid: SectId = p
        .sect_id
        .as_deref()
        .ok_or("tong_mon player missing sect_id")?
        .parse()
        .map_err(|e| format!("bad sect_id: {e}"))?;
    let sect = host.db().sects.get(sid).ok_or("sect missing")?;
    assert_eq!(sect.status.as_deref(), Some("active"));
    assert!(
        admits_outer(&admit_cfg, sect, p),
        "starting sect '{}' ({:?}) must admit player's Fire root",
        sect.key,
        sect.lineage_elements
    );

    // 2. Custom Birth with derived variant (`loi` = hoa + kim) selects `loi` start node.
    let mut loi_purities = BTreeMap::new();
    loi_purities.insert("hoa".to_owned(), 80.0);
    loi_purities.insert("kim".to_owned(), 80.0);
    let mut host_loi = SimHost::new(2702);
    host_loi.attach_game_data(Arc::clone(&gd));
    let rep_loi = post_cmd(
        &mut host_loi,
        Command::NewGame {
            seed: U64Str::from_u64(2702),
            name: "Thunder Custom".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(loi_purities)),
            custom_variants: Some(Box::new(vec!["loi".to_owned()])),
            starting_sect_id: None,
        },
    )?;
    assert!(matches!(rep_loi, Reply::WorldSummary(_)));
    let p_loi = host_loi
        .db()
        .people
        .get(player_id(&host_loi)?)
        .ok_or("loi player missing")?;
    let loi_start = *gd
        .dao_do_map
        .starts
        .get(&"loi".to_owned())
        .ok_or("loi start missing")?;
    assert!(
        p_loi.tree_nodes.contains(&loi_start),
        "expected Thunder start node {loi_start}, got {:?}",
        p_loi.tree_nodes
    );
    let loi_var_p = p_loi
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("variants")?.get("loi")?.as_f64())
        .unwrap_or(0.0);
    assert!(
        (loi_var_p - 80.0).abs() < 1e-6,
        "expected recomputed loi purity 80.0, got {loi_var_p}"
    );
    let loi_main = p_loi.main_tech.as_deref().ok_or("loi main_tech missing")?;
    let loi_tpl = gd
        .items_cong_phap
        .templates
        .get_by_key(loi_main)
        .ok_or("loi tpl missing")?;
    assert_eq!(loi_tpl.tier, 0);
    let loi_tpl_els: Vec<&str> = loi_tpl
        .names
        .as_list()
        .map(|l| l.iter().filter_map(DataVal::as_str).collect())
        .unwrap_or_default();
    assert!(
        loi_tpl_els
            .iter()
            .all(|e| matches!(*e, "loi" | "hoa" | "kim")),
        "expected Thunder/Fire/Metal manual, got {loi_main} ({loi_tpl_els:?})"
    );

    // 3. Variant with no tier-0 template (`bang` on `tan_tu`) falls back to owned base element `thuy`.
    let mut ice_purities = BTreeMap::new();
    ice_purities.insert("thuy".to_owned(), 85.0);
    let mut host_ice = SimHost::new(2703);
    host_ice.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host_ice,
        Command::NewGame {
            seed: U64Str::from_u64(2703),
            name: "Ice Wanderer".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(ice_purities)),
            custom_variants: Some(Box::new(vec!["bang".to_owned()])),
            starting_sect_id: None,
        },
    )?;
    let p_ice = host_ice
        .db()
        .people
        .get(player_id(&host_ice)?)
        .ok_or("ice player missing")?;
    let ice_start = *gd
        .dao_do_map
        .starts
        .get(&"bang".to_owned())
        .ok_or("bang start missing")?;
    assert!(p_ice.tree_nodes.contains(&ice_start));
    let ice_main = p_ice.main_tech.as_deref().ok_or("ice main_tech missing")?;
    let ice_tpl = gd
        .items_cong_phap
        .templates
        .get_by_key(ice_main)
        .ok_or("ice tpl missing")?;
    let ice_els: Vec<&str> = ice_tpl
        .names
        .as_list()
        .map(|l| l.iter().filter_map(DataVal::as_str).collect())
        .unwrap_or_default();
    assert_eq!(
        ice_els,
        vec!["thuy"],
        "tan_tu Ice custom birth should fall back to owned Water Hoàng manual, got {ice_main} ({ice_els:?})"
    );
    Ok(())
}

#[test]
fn t027_fated_birth_rolls_true_deterministic_random_roots_across_seeds() -> TestRes {
    let gd = shared_gd()?;
    let mut element_sets: BTreeSet<Vec<String>> = BTreeSet::new();
    let mut purity_sigs: BTreeSet<String> = BTreeSet::new();
    let mut seed_7005_lc: Option<Value> = None;
    let mut seed_7005_hash: Option<u64> = None;

    for seed in 7001_u64..=7012 {
        let mut host = SimHost::new(seed);
        host.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut host,
            Command::NewGame {
                seed: U64Str::from_u64(seed),
                name: format!("Fated {seed}"),
                origin_id: "tan_tu".to_owned(),
                root_id: "balanced".to_owned(),
                observer_start: false,
                storyteller_preset: "standard".to_owned(),
                playthrough_mode: Some("continue".to_owned()),
                birth_mode: Some("thien_dinh".to_owned()),
                tribulation_enabled: Some(true),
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
            matches!(rep, Reply::WorldSummary(_)),
            "seed {seed}: {rep:?}"
        );
        let p = host
            .db()
            .people
            .get(player_id(&host)?)
            .ok_or("player missing")?;
        let lc = p.linh_can.as_ref().ok_or("linh_can missing")?;
        let elems = lc
            .get("elements")
            .and_then(Value::as_object)
            .ok_or("elements missing")?;
        assert!(
            (1..=5).contains(&elems.len()),
            "seed {seed} invalid element count {}",
            elems.len()
        );
        let mut keys: Vec<String> = Vec::new();
        for (k, v) in elems {
            let pur = v.as_f64().ok_or("purity not number")?;
            assert!(
                (10.0..=100.0).contains(&pur),
                "seed {seed} element {k} purity {pur} out of [10, 100]"
            );
            keys.push(k.clone());
        }
        keys.sort();
        element_sets.insert(keys);
        purity_sigs.insert(lc.to_string());

        // Start node must belong to an owned element or owned variant.
        let start_nid = *p.tree_nodes.first().ok_or("missing start_node")?;
        let start_key = gd
            .dao_do_map
            .starts
            .iter()
            .find_map(|(k, &nid)| (nid == start_nid).then_some(k.as_str()))
            .ok_or("start_node not in dao_do_map.starts")?;
        let owns_start = elems.contains_key(start_key)
            || lc
                .get("variants")
                .and_then(Value::as_object)
                .is_some_and(|vm| vm.contains_key(start_key));
        assert!(
            owns_start,
            "seed {seed}: start_node {start_nid} ({start_key}) not owned by rolled root {lc}"
        );

        if seed == 7005 {
            seed_7005_lc = Some(lc.clone());
            seed_7005_hash = Some(host.sim_hash());
        }
    }

    assert!(
        element_sets.len() >= 4,
        "Fated birth must roll varied element combinations across 12 seeds, got only {element_sets:?}"
    );
    assert!(
        purity_sigs.len() >= 10,
        "Fated birth must roll varied purities across 12 seeds, got {}",
        purity_sigs.len()
    );

    // Determinism check: replaying seed 7005 yields bit-exact identical root & sim_hash.
    let mut replay = SimHost::new(7005);
    replay.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut replay,
        Command::NewGame {
            seed: U64Str::from_u64(7005),
            name: "Fated 7005".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    let replay_lc = replay
        .db()
        .people
        .get(player_id(&replay)?)
        .and_then(|p| p.linh_can.clone());
    assert_eq!(replay_lc, seed_7005_lc);
    assert_eq!(Some(replay.sim_hash()), seed_7005_hash);
    Ok(())
}

#[test]
fn t027_balanced_root_preset_matches_title_three_element_copy() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        root_id: "balanced".to_owned(),
        birth_mode: None,
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, 2710, &opts).map_err(|e| e.to_string())?;
    let pid: PersonId = session.player_id.parse().map_err(|e| format!("{e}"))?;
    let p = db.people.get(pid).ok_or("player missing")?;
    let elems = p
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("elements"))
        .and_then(Value::as_object)
        .ok_or("elements missing")?;
    let keys: BTreeSet<&str> = elems.keys().map(String::as_str).collect();
    let expected: BTreeSet<&str> = ["moc", "hoa", "tho"].into_iter().collect();
    assert_eq!(
        keys, expected,
        "balanced preset must match Title Three-Element Root (Wood / Fire / Earth), got {elems:?}"
    );
    let moc_start = *gd
        .dao_do_map
        .starts
        .get(&"moc".to_owned())
        .ok_or("moc start missing")?;
    assert!(
        p.tree_nodes.contains(&moc_start),
        "balanced preset should start at Wood (first in cycle), got {:?}",
        p.tree_nodes
    );
    Ok(())
}

#[test]
fn t027_new_game_seeds_turn1_birth_perk_ceremony_and_skips_observer() -> TestRes {
    let gd = shared_gd()?;

    // 1. Mortal Fated (`thien_dinh`) NewGame seeds 3 deduped perks with explicit `resumed: false`.
    let mut host = SimHost::new(2720);
    host.attach_game_data(Arc::clone(&gd));
    let rep = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(2720),
            name: "Destined Seeker".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("male".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(matches!(rep, Reply::WorldSummary(_)));
    assert_eq!(host.session().pending_perk_offer.len(), 1);
    assert_eq!(host.session().pending_perk_context, "birth");

    let modal_en = post_view_loc(&mut host, ViewReq::PendingModal, "en")?;
    let modal_vi = post_view_loc(&mut host, ViewReq::PendingModal, "vi")?;
    let (en_prompt, picked_perk_id) = match modal_en {
        Reply::PendingModal(v) => {
            assert!(v.has_pending);
            match v.payload {
                PendingModalPayload::PerkPicker {
                    prompt,
                    offers,
                    resumed,
                } => {
                    assert_eq!(
                        resumed,
                        Some(false),
                        "Turn-1 ceremony must set resumed=false"
                    );
                    assert_eq!(offers.len(), 3, "Fated birth must offer 3 choices");
                    let uniq: BTreeSet<&str> = offers.iter().map(|o| o.perk_id.as_str()).collect();
                    assert_eq!(uniq.len(), 3, "Birth perk offers must be deduped");
                    assert_ne!(prompt, "birth", "Prompt must be localized, not raw slug");
                    (prompt, offers[0].perk_id.clone())
                }
                other => return Err(format!("expected PerkPicker, got {other:?}")),
            }
        }
        other => return Err(format!("expected PendingModal, got {other:?}")),
    };
    if let Reply::PendingModal(v_vi) = modal_vi
        && let PendingModalPayload::PerkPicker {
            prompt: vi_prompt, ..
        } = v_vi.payload
    {
        assert_ne!(vi_prompt, "birth");
        assert_ne!(
            vi_prompt, en_prompt,
            "EN and VI prompts should be localized"
        );
    } else {
        return Err("expected localized VI PerkPicker".to_owned());
    }

    // Committing the chosen perk clears the Turn-1 modal and attaches the perk.
    let commit = post_cmd(
        &mut host,
        Command::CommitPerk {
            perk_id: picked_perk_id.clone(),
        },
    )?;
    assert!(
        matches!(commit, Reply::ActionAck { ref action, .. } if action == "commit_perk"),
        "expected commit_perk ack, got {commit:?}"
    );
    assert!(host.session().pending_perk_offer.is_empty());
    assert!(host.session().pending_perk_context.is_empty());
    let after = post_view_loc(&mut host, ViewReq::PendingModal, "en")?;
    assert!(
        matches!(after, Reply::PendingModal(v) if !v.has_pending),
        "PendingModal should be clear after CommitPerk"
    );
    let p = host
        .db()
        .people
        .get(player_id(&host)?)
        .ok_or("player missing")?;
    assert!(
        p.perks
            .iter()
            .any(|v| v.as_str() == Some(picked_perk_id.as_str())),
        "committed perk '{picked_perk_id}' must be recorded on player: {:?}",
        p.perks
    );

    // 2. Mortal Custom Birth (`tu_dinh`) offers all 8 perks for free pick and applies birth effects.
    let mut host_custom = SimHost::new(2721);
    host_custom.attach_game_data(Arc::clone(&gd));
    let mut pur = BTreeMap::new();
    pur.insert("kim".to_owned(), 70.0);
    let _ = post_cmd(
        &mut host_custom,
        Command::NewGame {
            seed: U64Str::from_u64(2721),
            name: "Custom Free Pick".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(pur)),
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    match post_view_loc(&mut host_custom, ViewReq::PendingModal, "en")? {
        Reply::PendingModal(v) => match v.payload {
            PendingModalPayload::PerkPicker {
                offers, resumed, ..
            } => {
                assert_eq!(resumed, Some(false));
                assert_eq!(
                    offers.len(),
                    8,
                    "Custom birth should offer all 8 destiny perks"
                );
            }
            other => {
                return Err(format!(
                    "expected PerkPicker for custom birth, got {other:?}"
                ));
            }
        },
        other => return Err(format!("expected PendingModal, got {other:?}")),
    }
    let commit_pure = post_cmd(
        &mut host_custom,
        Command::CommitPerk {
            perk_id: "linh_can_thuan_tinh".to_owned(),
        },
    )?;
    assert!(matches!(commit_pure, Reply::ActionAck { .. }));
    let kim_after = host_custom
        .db()
        .people
        .get(player_id(&host_custom)?)
        .and_then(|p| p.linh_can.as_ref()?.get("elements")?.get("kim")?.as_f64())
        .unwrap_or(0.0);
    assert!(
        (kim_after - 78.0).abs() < 1e-6,
        "linh_can_thuan_tinh birth effect (+8 purity) should lift kim 70 -> 78, got {kim_after}"
    );

    // 3. Observer Mode (`observer_start: true`) must NOT seed `pending_perk_offer`.
    let mut host_obs = SimHost::new(2722);
    host_obs.attach_game_data(Arc::clone(&gd));
    let rep_obs = post_cmd(
        &mut host_obs,
        Command::NewGame {
            seed: U64Str::from_u64(2722),
            name: "Heavenly Dao".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: true,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("observer".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(matches!(rep_obs, Reply::WorldSummary(_)));
    assert!(host_obs.session().pending_perk_offer.is_empty());
    assert!(host_obs.session().pending_perk_context.is_empty());
    match post_view_loc(&mut host_obs, ViewReq::PendingModal, "en")? {
        Reply::PendingModal(v) => {
            assert!(!v.has_pending, "Observer mode must not open PerkPicker");
            assert!(matches!(v.payload, PendingModalPayload::None));
        }
        other => {
            return Err(format!(
                "expected empty PendingModal in observer, got {other:?}"
            ));
        }
    }

    Ok(())
}

#[test]
fn t027_rc_w1e_02_fated_birth_and_rebirth_ignore_custom_payloads() -> TestRes {
    let gd = shared_gd()?;
    let mut rigged_talents = BTreeMap::new();
    rigged_talents.insert("ngo_tinh".to_owned(), 100.0);
    rigged_talents.insert("can_cot".to_owned(), 100.0);
    let mut rigged_purities = BTreeMap::new();
    rigged_purities.insert("hoa".to_owned(), 100.0);
    let rigged_variants = vec!["quang".to_owned()];

    // 1. Fated (`thien_dinh`) NewGame with stray custom payloads produces bit-exact same world as clean Fated.
    let mut clean = SimHost::new(2730);
    clean.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut clean,
        Command::NewGame {
            seed: U64Str::from_u64(2730),
            name: "Fated Pure".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("male".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;

    let mut rigged = SimHost::new(2730);
    rigged.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut rigged,
        Command::NewGame {
            seed: U64Str::from_u64(2730),
            name: "Fated Pure".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("male".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: Some(Box::new(rigged_talents.clone())),
            custom_purities: Some(Box::new(rigged_purities.clone())),
            custom_variants: Some(Box::new(rigged_variants.clone())),
            starting_sect_id: None,
        },
    )?;
    assert_eq!(
        rigged.sim_hash(),
        clean.sim_hash(),
        "Fated birth must completely ignore stray custom_* payloads"
    );
    let rp = rigged
        .db()
        .people
        .get(player_id(&rigged)?)
        .ok_or("rigged player missing")?;
    assert_eq!(rp.birth_mode.as_deref(), Some("thien_dinh"));

    // 2. Omitted `birth_mode: None` with stray custom payloads also ignores custom overrides.
    let mut none_mode = SimHost::new(2731);
    none_mode.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut none_mode,
        Command::NewGame {
            seed: U64Str::from_u64(2731),
            name: "Preset Only".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: None,
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: Some(Box::new(rigged_talents.clone())),
            custom_purities: Some(Box::new(rigged_purities.clone())),
            custom_variants: Some(Box::new(rigged_variants.clone())),
            starting_sect_id: None,
        },
    )?;
    let np = none_mode
        .db()
        .people
        .get(player_id(&none_mode)?)
        .ok_or("none_mode player missing")?;
    let np_els: BTreeSet<&str> = np
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("elements")?.as_object())
        .map(|m| m.keys().map(String::as_str).collect())
        .unwrap_or_default();
    assert_eq!(
        np_els,
        ["moc", "hoa", "tho"].into_iter().collect(),
        "birth_mode=None must ignore custom_* overrides and keep preset root"
    );

    // 3. Rebirth (`Command::SucceedLife`) gates custom overrides strictly on `rebirth_birth_mode == "tu_dinh"`,
    //    and recomputes derived variants via `GameData` on `tu_dinh` rebirth.
    for (mode_str, expect_custom) in [("thien_dinh", false), ("tu_dinh", true)] {
        let mut h = SimHost::new(2732);
        h.attach_game_data(Arc::clone(&gd));
        let _ = post_cmd(
            &mut h,
            Command::NewGame {
                seed: U64Str::from_u64(2732),
                name: "Ancestor".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: "balanced".to_owned(),
                observer_start: false,
                storyteller_preset: "standard".to_owned(),
                playthrough_mode: Some("continue".to_owned()),
                birth_mode: Some("thien_dinh".to_owned()),
                tribulation_enabled: Some(true),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                custom_talents: None,
                custom_purities: None,
                custom_variants: None,
                starting_sect_id: None,
            },
        )?;
        let old_pid = player_id(&h)?;
        h.session_mut().pending_perk_offer.clear();
        h.session_mut().pending_perk_context.clear();
        h.session_mut().life_over = true;
        h.session_mut().playthrough_status = "succession".to_owned();
        h.db_mut()
            .set_person_alive(old_pid, false)
            .map_err(|e| format!("set_person_alive: {e}"))?;
        let mut rb_pur = BTreeMap::new();
        rb_pur.insert("hoa".to_owned(), 80.0);
        rb_pur.insert("kim".to_owned(), 80.0);
        let succ = post_cmd(
            &mut h,
            Command::SucceedLife {
                heir_id: None,
                inherit_abode: Some(false),
                reattune_abode: Some(false),
                priority_item_ids: None,
                extra_perks: Some(0),
                rebirth_name: Some("Reborn".to_owned()),
                rebirth_gender: Some("female".to_owned()),
                rebirth_birth_mode: Some(mode_str.to_owned()),
                rebirth_origin_id: Some("tan_tu".to_owned()),
                rebirth_custom_talents: Some(Box::new(rigged_talents.clone())),
                rebirth_custom_purities: Some(Box::new(rb_pur)),
                rebirth_custom_variants: Some(Box::new(vec!["loi".to_owned()])),
            },
        )?;
        assert!(
            matches!(succ, Reply::ActionAck { .. }),
            "{mode_str}: {succ:?}"
        );
        let reborn = h
            .db()
            .people
            .get(player_id(&h)?)
            .ok_or("reborn player missing")?;
        let loi_p = reborn
            .linh_can
            .as_ref()
            .and_then(|lc| lc.get("variants")?.get("loi")?.as_f64());
        if expect_custom {
            assert_eq!(
                loi_p,
                Some(80.0),
                "tu_dinh Rebirth must recompute derived loi purity to 80.0 via GameData"
            );
        } else {
            assert_eq!(
                loi_p, None,
                "thien_dinh Rebirth must ignore rebirth_custom_* overrides"
            );
        }
    }
    Ok(())
}

#[test]
fn t027_rc_w1e_03_validates_variants_clamps_purity_and_stamps_rolled_declined() -> TestRes {
    let gd = shared_gd()?;

    // 1. Unqualified (`bang` with `hoa` only) and unknown (`bogus`) variants are stripped;
    //    low purity `3.0` clamps to `purity_min` (`10.0`).
    let mut low_fire = BTreeMap::new();
    low_fire.insert("hoa".to_owned(), 3.0);
    let mut h1 = SimHost::new(2740);
    h1.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut h1,
        Command::NewGame {
            seed: U64Str::from_u64(2740),
            name: "Sanitized".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(low_fire)),
            custom_variants: Some(Box::new(vec!["bang".to_owned(), "bogus".to_owned()])),
            starting_sect_id: None,
        },
    )?;
    let p1 = h1.db().people.get(player_id(&h1)?).ok_or("p1 missing")?;
    let lc1 = p1.linh_can.as_ref().ok_or("lc1 missing")?;
    assert_eq!(
        lc1.get("elements")
            .and_then(|m| m.get("hoa"))
            .and_then(Value::as_f64),
        Some(10.0)
    );
    let vars1 = lc1
        .get("variants")
        .and_then(Value::as_object)
        .ok_or("vars1 missing")?;
    assert!(
        vars1.is_empty(),
        "unqualified/bogus variants must be stripped: {vars1:?}"
    );

    // 2. `hu_khong` enforces `void_max_elements = 2` (stripped for 3 elements, kept at 50.0 for 2).
    let mut three_els = BTreeMap::new();
    three_els.insert("moc".to_owned(), 50.0);
    three_els.insert("hoa".to_owned(), 50.0);
    three_els.insert("tho".to_owned(), 50.0);
    let mut h_void3 = SimHost::new(2741);
    h_void3.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut h_void3,
        Command::NewGame {
            seed: U64Str::from_u64(2741),
            name: "Void3".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(three_els)),
            custom_variants: Some(Box::new(vec!["hu_khong".to_owned()])),
            starting_sect_id: None,
        },
    )?;
    let v3 = h_void3
        .db()
        .people
        .get(player_id(&h_void3)?)
        .and_then(|p| p.linh_can.as_ref()?.get("variants")?.get("hu_khong"))
        .cloned();
    assert_eq!(v3, None, "hu_khong must be stripped when elem_count > 2");

    let mut two_els = BTreeMap::new();
    two_els.insert("moc".to_owned(), 50.0);
    two_els.insert("hoa".to_owned(), 50.0);
    let mut h_void2 = SimHost::new(2742);
    h_void2.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut h_void2,
        Command::NewGame {
            seed: U64Str::from_u64(2742),
            name: "Void2".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(two_els)),
            custom_variants: Some(Box::new(vec!["hu_khong".to_owned()])),
            starting_sect_id: None,
        },
    )?;
    let v2 = h_void2.db().people.get(player_id(&h_void2)?).and_then(|p| {
        p.linh_can
            .as_ref()?
            .get("variants")?
            .get("hu_khong")?
            .as_f64()
    });
    assert_eq!(
        v2,
        Some(50.0),
        "hu_khong with 2 elements must seed at purity_mean (50.0)"
    );

    // 3. Declined qualified variants are stamped into `rolled` and `declined`, blocking awakening.
    let mut fire_metal = BTreeMap::new();
    fire_metal.insert("hoa".to_owned(), 80.0);
    fire_metal.insert("kim".to_owned(), 80.0);
    let mut h_dec = SimHost::new(2743);
    h_dec.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut h_dec,
        Command::NewGame {
            seed: U64Str::from_u64(2743),
            name: "No Variants".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("tu_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: Some(Box::new(fire_metal)),
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    let p_dec = h_dec
        .db()
        .people
        .get(player_id(&h_dec)?)
        .ok_or("p_dec missing")?;
    let mut lc = LinhCan::from_person(p_dec);
    assert!(lc.rolled.iter().any(|s| s == "loi") && lc.rolled.iter().any(|s| s == "quang"));
    assert!(lc.declined.iter().any(|s| s == "loi") && lc.declined.iter().any(|s| s == "quang"));
    let mut rng = GodotPcg32::from_seed(999);
    for _ in 0..20 {
        let formed = lc.awakening_pass(&gd, &mut rng);
        assert!(
            !formed.iter().any(|s| s == "loi" || s == "quang"),
            "declined custom variants must never awaken later: {formed:?}"
        );
    }
    Ok(())
}

#[test]
fn t027_rc_w1e_04_custom_variants_prioritize_own_start_and_manual() -> TestRes {
    let gd = shared_gd()?;
    struct VariantStartCase<'a> {
        origin: &'a str,
        var_id: &'a str,
        base_els: &'a [(&'a str, f64)],
        exp_manual_el: &'a str,
        exp_tier: u32,
    }
    let cases = [
        VariantStartCase {
            origin: "tan_tu",
            var_id: "quang",
            base_els: &[("hoa", 80.0)],
            exp_manual_el: "quang",
            exp_tier: 0,
        },
        VariantStartCase {
            origin: "tan_tu",
            var_id: "am",
            base_els: &[("tho", 80.0), ("thuy", 80.0)],
            exp_manual_el: "am",
            exp_tier: 0,
        },
        VariantStartCase {
            origin: "tan_tu",
            var_id: "loi",
            base_els: &[("hoa", 90.0), ("kim", 60.0)],
            exp_manual_el: "loi",
            exp_tier: 0,
        },
        VariantStartCase {
            origin: "tong_mon",
            var_id: "phong",
            base_els: &[("kim", 90.0)],
            exp_manual_el: "phong",
            exp_tier: 1,
        },
    ];
    for (idx, case) in cases.iter().enumerate() {
        let VariantStartCase {
            origin,
            var_id,
            base_els,
            exp_manual_el,
            exp_tier,
        } = *case;
        let mut pur = BTreeMap::new();
        for &(el, val) in base_els {
            pur.insert(el.to_owned(), val);
        }
        let seed = 2750 + idx as u64;
        let mut host = SimHost::new(seed);
        host.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut host,
            Command::NewGame {
                seed: U64Str::from_u64(seed),
                name: format!("Var {var_id}"),
                origin_id: origin.to_owned(),
                root_id: "balanced".to_owned(),
                observer_start: false,
                storyteller_preset: "standard".to_owned(),
                playthrough_mode: Some("continue".to_owned()),
                birth_mode: Some("tu_dinh".to_owned()),
                tribulation_enabled: Some(true),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                custom_talents: None,
                custom_purities: Some(Box::new(pur)),
                custom_variants: Some(Box::new(vec![var_id.to_owned()])),
                starting_sect_id: None,
            },
        )?;
        assert!(matches!(rep, Reply::WorldSummary(_)), "{var_id}: {rep:?}");
        let p = host
            .db()
            .people
            .get(player_id(&host)?)
            .ok_or("player missing")?;
        let exp_start = *gd
            .dao_do_map
            .starts
            .get(&var_id.to_owned())
            .ok_or_else(|| format!("missing start for {var_id}"))?;
        assert!(
            p.tree_nodes.contains(&exp_start),
            "custom variant {var_id} must select start node {exp_start}, got {:?}",
            p.tree_nodes
        );
        let main_id = p.main_tech.as_deref().ok_or("main_tech missing")?;
        let tpl = gd
            .items_cong_phap
            .templates
            .get_by_key(main_id)
            .ok_or("tpl missing")?;
        assert_eq!(tpl.tier, exp_tier, "{var_id} manual tier");
        let tpl_els: Vec<&str> = tpl
            .names
            .as_list()
            .map(|l| l.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        assert!(
            tpl_els.contains(&exp_manual_el),
            "custom variant {var_id} must receive {exp_manual_el} manual, got {main_id} ({tpl_els:?})"
        );
        if var_id == "phong" {
            let phong_p = p
                .linh_can
                .as_ref()
                .and_then(|lc| lc.get("variants")?.get("phong")?.as_f64());
            assert_eq!(
                phong_p,
                Some(50.0),
                "innate phong must seed at purity_mean (50.0)"
            );
        }
    }
    Ok(())
}

#[test]
fn t027_rc_w1e_05_custom_birth_preserves_tan_tu_fortune_bonus() -> TestRes {
    let gd = shared_gd()?;
    for (idx, (raw_kv, exp_kv)) in [(45.0, 50.0), (98.0, 100.0)].into_iter().enumerate() {
        let mut talents = BTreeMap::new();
        talents.insert("khi_van".to_owned(), raw_kv);
        let mut pur = BTreeMap::new();
        pur.insert("moc".to_owned(), 60.0);
        let seed = 2760 + idx as u64;
        let mut host = SimHost::new(seed);
        host.attach_game_data(Arc::clone(&gd));
        let _ = post_cmd(
            &mut host,
            Command::NewGame {
                seed: U64Str::from_u64(seed),
                name: "Lucky Wanderer".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: "balanced".to_owned(),
                observer_start: false,
                storyteller_preset: "standard".to_owned(),
                playthrough_mode: Some("continue".to_owned()),
                birth_mode: Some("tu_dinh".to_owned()),
                tribulation_enabled: Some(true),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                custom_talents: Some(Box::new(talents)),
                custom_purities: Some(Box::new(pur)),
                custom_variants: None,
                starting_sect_id: None,
            },
        )?;
        let kv = host
            .db()
            .people
            .get(player_id(&host)?)
            .and_then(|p| p.thien_phu.as_ref())
            .map(|tp| tp.khi_van)
            .ok_or("thien_phu missing")?;
        assert!(
            (kv - exp_kv).abs() < 1e-6,
            "tan_tu +5 khi_van_bonus must apply after custom talents ({raw_kv} -> {exp_kv}), got {kv}"
        );
    }
    Ok(())
}

#[test]
fn t027_rc_w1e_07_reload_sets_resumed_true_hash_purely_and_localizes_heir_slug() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(2770);
    host.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(2770),
            name: "Reload Seeker".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;

    // Before reload: `resumed == Some(false)`.
    let picked_perk = match post_view_loc(&mut host, ViewReq::PendingModal, "en")? {
        Reply::PendingModal(v) => match v.payload {
            PendingModalPayload::PerkPicker {
                offers, resumed, ..
            } => {
                assert_eq!(
                    resumed,
                    Some(false),
                    "fresh Turn-1 modal must be resumed=false"
                );
                offers[0].perk_id.clone()
            }
            other => return Err(format!("expected PerkPicker, got {other:?}")),
        },
        other => return Err(format!("expected PendingModal, got {other:?}")),
    };
    let hash_before = host.sim_hash();

    // Save -> Load into a fresh SimHost: sim_hash must be bit-identical AND `resumed == Some(true)`.
    let b64 = match post_cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "t027_reload".to_owned(),
            label: "turn1".to_owned(),
        },
    )? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };

    let mut reloaded = SimHost::new(1);
    reloaded.attach_game_data(Arc::clone(&gd));
    let load_rep = post_cmd(&mut reloaded, Command::LoadTtd2 { base64_bytes: b64 })?;
    assert!(
        matches!(load_rep, Reply::WorldSummary(_)),
        "load: {load_rep:?}"
    );
    assert_eq!(
        reloaded.sim_hash(),
        hash_before,
        "reload resumed state must be hash-pure (ADR-0007)"
    );
    match post_view_loc(&mut reloaded, ViewReq::PendingModal, "en")? {
        Reply::PendingModal(v) => match v.payload {
            PendingModalPayload::PerkPicker { resumed, .. } => {
                assert_eq!(
                    resumed,
                    Some(true),
                    "reloaded pending perk must report resumed=true"
                );
            }
            other => return Err(format!("expected PerkPicker after load, got {other:?}")),
        },
        other => return Err(format!("expected PendingModal after load, got {other:?}")),
    }

    // Committing clears modal & transient resumed flag.
    let ack = post_cmd(
        &mut reloaded,
        Command::CommitPerk {
            perk_id: picked_perk,
        },
    )?;
    assert!(matches!(ack, Reply::ActionAck { .. }));
    match post_view_loc(&mut reloaded, ViewReq::PendingModal, "en")? {
        Reply::PendingModal(v) => assert!(!v.has_pending),
        other => return Err(format!("expected empty PendingModal, got {other:?}")),
    }

    // Legacy v1 `"heir"` context slug localizes cleanly in EN, VI, and ZH (never raw `"heir"`).
    reloaded.session_mut().pending_perk_offer = vec![serde_json::json!({
        "offer_id": "v1_heir_0",
        "root_id": reloaded.session().player_id.clone(),
        "options": ["dao_cot"],
    })];
    reloaded.session_mut().pending_perk_context = "heir".to_owned();
    let mut prompts = BTreeSet::new();
    for loc in ["en", "vi", "zh_CN"] {
        match post_view_loc(&mut reloaded, ViewReq::PendingModal, loc)? {
            Reply::PendingModal(v) => match v.payload {
                PendingModalPayload::PerkPicker { prompt, .. } => {
                    assert_ne!(
                        prompt, "heir",
                        "legacy v1 'heir' slug must localize for {loc}"
                    );
                    prompts.insert(prompt);
                }
                other => return Err(format!("expected PerkPicker for {loc}, got {other:?}")),
            },
            other => return Err(format!("expected PendingModal for {loc}, got {other:?}")),
        }
    }
    assert_eq!(
        prompts.len(),
        3,
        "EN/VI/ZH prompts for legacy 'heir' must be distinct"
    );
    Ok(())
}
