//! Unit regression tests for `turn_cult*` Wave 13 Sub-Lane `5A` fixes.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation_rules::{sanctuary_bonus_rest_pulses, step_for_realm};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::records_entities::SkillEntryRecord;
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_rules::character::rules::lifespan_max;
use sim_rules::cultivation::attempt::{
    AttemptOptions, burn_cost, guard_success, q_desperate, q_retry, resolve_attempt,
};
use sim_rules::cultivation::rules::{breakthrough_chance, failure_insight, gate_factor};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

use super::turn_cult_death::{
    PlayerDeathSettlement, end_player_life, settle_player_death_world_effects,
};
use super::turn_cult_items::apply_real_pill_effect;
use super::turn_cult_trib::run_tribulation_step;
use super::{
    attempt_breakthrough, choose_tribulation_reward, learn_manual, meditate_heart_demon,
    tinh_that_pavilion_quote, use_item,
};
use crate::actions::ActionCtx;
use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet};

fn gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GD.get_or_init(|| {
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    })
    .clone()
}

fn dec<T: DeserializeOwned>(v: Value) -> Result<T, String> {
    serde_json::from_value(v).map_err(|e| e.to_string())
}

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("p{n}"))
}
fn iid(n: u32) -> Result<ItemId, String> {
    ItemId::from_u32(n).ok_or_else(|| format!("i{n}"))
}
fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("l{n}"))
}
fn sid(n: u32) -> Result<SectId, String> {
    SectId::from_u32(n).ok_or_else(|| format!("s{n}"))
}

fn ok_ack(r: Reply) {
    assert!(matches!(r, Reply::ActionAck { .. }), "expected ack: {r:?}");
}

fn ok_err(r: Reply, code: &str) {
    assert!(
        matches!(r, Reply::Error { ref error } if error.code == code),
        "expected {code}: {r:?}"
    );
}

struct H {
    db: WorldDb,
    session: SessionState,
    rng: GodotPcg32,
    obs: bool,
    preset: String,
    ov: BTreeMap<String, String>,
    watched: OrdMap<String, String>,
    pinned: Vec<String>,
    dp: String,
    seed: u64,
}

impl H {
    fn new(seed: u64) -> Self {
        Self {
            db: WorldDb::new(),
            session: SessionState::default(),
            rng: GodotPcg32::from_seed(seed),
            obs: false,
            preset: "standard".to_owned(),
            ov: BTreeMap::new(),
            watched: OrdMap::new(),
            pinned: Vec::new(),
            dp: "default".to_owned(),
            seed,
        }
    }

    fn ctx<'a>(&'a mut self, g: Option<&'a GameData>) -> ActionCtx<'a> {
        ActionCtx {
            year: 1200,
            season: 0,
            seed: self.seed,
            locale: "en",
            rng: &mut self.rng,
            session: &mut self.session,
            db: &mut self.db,
            game_data: g,
            template_lib: None,
            dao_graph: None,
            mastery_idx: None,
            way_catalog: None,
            observer_mode: &mut self.obs,
            storyteller_preset: &mut self.preset,
            storyteller_overrides: &mut self.ov,
            watched_targets: &mut self.watched,
            pinned_replays: &mut self.pinned,
            active_diagram_preset: &mut self.dp,
            known_replay_ids: Vec::new(),
            claims: None,
        }
    }

    fn mint(&mut self, h: Holder, amt: f64) {
        if amt > 0.0 {
            let _ = self
                .db
                .ledger
                .mint(&h, amt, &MoneyCause::Custom("t".into()));
        }
    }

    fn bal(&self, h: Holder) -> f64 {
        self.db.ledger.balance(&h)
    }

    fn p(&self, id: PersonId) -> Result<&PersonRecord, String> {
        self.db
            .people
            .get(id)
            .ok_or_else(|| format!("missing {id}"))
    }

    fn log(&self, id: PersonId, i: usize) -> f64 {
        self.db
            .people
            .get(id)
            .and_then(|p| p.attempt_log.get(i)?.as_f64())
            .unwrap_or(-1.0)
    }

    fn bind(&mut self, id: PersonId, p: PersonRecord, lt: f64) {
        self.db.upsert_person(id, p);
        self.db.ledger.set_player_id_raw(Some(id));
        self.session.player_id = id.to_string();
        self.mint(Holder::Player, lt);
    }

    fn put_item(&mut self, n: u32, v: Value) -> Result<ItemId, String> {
        let id = iid(n)?;
        let mut r: ItemRecord = dec(v)?;
        r.id = id.to_string();
        self.db.upsert_item(id, r);
        Ok(id)
    }

    fn bt(&mut self, g: &GameData, pill: Option<ItemId>, tal: bool) -> Reply {
        let s = pill.map(|i| i.to_string());
        attempt_breakthrough(s.as_deref(), tal, &mut self.ctx(Some(g)))
    }

    fn learn(&mut self, g: &GameData, it: ItemId) -> Reply {
        learn_manual(&it.to_string(), &mut self.ctx(Some(g)))
    }

    fn chance(&self, p: &PersonRecord, g: &GameData, tal: bool, pp: f64) -> f64 {
        let sh = build_full_sheet(p, &self.db, g, CompileGraphs::default());
        breakthrough_chance(p, g, &sh, 1, tal, pp)
            .total
            .clamp(0.0, 1.0)
    }

    fn add_pav(&mut self, s1: SectId, l1: PlaceId, rf: i64, d: f64, lt: f64) -> Result<(), String> {
        let (ss, ls) = (s1.to_string(), l1.to_string());
        self.db.upsert_sect(
            s1,
            dec(json!({"id": ss, "key": "pav", "name": "Pav", "status": "active"}))?,
        );
        self.db
            .upsert_place(l1, dec(json!({"id": ls, "sect_id": ss, "density": d}))?);
        let gp = dec(
            json!({"id": ls, "place_id": ls, "kind": "tinh_that", "founder_sect_id": ss, "stage": 2, "refinement": rf, "standing_state": "intact"}),
        )?;
        self.db.great_projects.insert(ls, gp);
        self.mint(Holder::Sect(s1), lt);
        Ok(())
    }
}

fn bt_person(n: u32, realm: i64, g: &GameData) -> Result<(PersonId, PersonRecord), String> {
    let hi = sim_rules::cultivation::ladder::band(g, realm)[1];
    let tv = sim_rules::cultivation::ladder::bar_cost(g, realm) + 100.0;
    let id = pid(n)?;
    let p = dec(json!({
        "id": id.to_string(), "name": format!("P{n}"), "alive": true, "is_player": true,
        "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
        "tu_vi": tv, "vitality": 1.0, "birth_mode": "thien_dinh",
        "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
        "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0, "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
    }))?;
    Ok((id, p))
}

fn pill_tag(g: &GameData, realm: i64) -> Result<String, String> {
    g.realms
        .iter()
        .nth((realm + 1) as usize)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref()?.get("item_tag")?.as_str())
        .map(str::to_owned)
        .ok_or_else(|| "missing item_tag".to_owned())
}

fn seed_roll(fail: bool, th: f64) -> u64 {
    (1_u64..5000)
        .find(|&s| {
            let r = f64::from(GodotPcg32::from_seed(s).randf());
            (fail && r >= th + 0.02) || (!fail && r < th - 0.02)
        })
        .unwrap_or(1)
}

#[test]
fn breakthrough_pha_canh_single_apply_consume_and_clear() -> Result<(), String> {
    let g = gd()?;
    let tag = pill_tag(&g, 0)?;
    let (p1, mut p) = bt_person(1, 0, &g)?;
    p.extras
        .insert("utility_talisman:breakthrough".into(), Value::Bool(true));
    p.extras
        .insert("utility_talisman_item:breakthrough".into(), json!("i2"));

    let mut h = H::new(1);
    h.bind(p1, p.clone(), 0.0);
    let pill = h.put_item(
        1,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag, "qty": 5.0, "quality": 1}),
    )?;
    let tal = h.put_item(2, json!({"owner_id": "p1", "kind": "talisman", "template_id": "pha_canh", "qty": 2.0, "is_phu_bao": false}))?;
    let (exp_s, exp_0) = (h.chance(&p, &g, true, 0.0), h.chance(&p, &g, false, 0.0));
    assert!(exp_s > exp_0 + 0.04);

    h.rng = GodotPcg32::from_seed(seed_roll(true, exp_s));
    ok_ack(h.bt(&g, Some(pill), true));
    let pa = h.p(p1)?;
    assert!((h.log(p1, 0) - exp_s).abs() < 1e-9 && pa.talisman_used == Some(true));
    assert!(!pa.extras.contains_key("utility_talisman:breakthrough"));
    assert!(!pa.extras.contains_key("utility_talisman_item:breakthrough"));
    assert_eq!(h.db.items.get(tal).and_then(|i| i.qty), Some(1.0));

    // Latch blocks 2nd consumption & bonus.
    let exp_l = h.chance(&pa.clone(), &g, false, 0.0);
    if let Some(pm) = h.db.people.get_mut(p1) {
        pm.tu_vi += 1000.0;
    }
    h.rng = GodotPcg32::from_seed(seed_roll(true, exp_l));
    ok_ack(h.bt(&g, Some(pill), true));
    assert!((h.log(p1, 1) - exp_l).abs() < 1e-9);
    assert_eq!(h.db.items.get(tal).and_then(|i| i.qty), Some(1.0));

    // Unowned armed talisman grants 0 bonus and clears armed flags.
    let (p2, mut r2) = bt_person(2, 0, &g)?;
    r2.extras
        .insert("utility_talisman:breakthrough".into(), Value::Bool(true));
    r2.extras
        .insert("utility_talisman_item:breakthrough".into(), json!("i11"));
    let mut h3 = H::new(seed_roll(true, exp_0));
    h3.bind(p2, r2, 0.0);
    let pill2 = h3.put_item(
        10,
        json!({"owner_id": "p2", "kind": "pill", "template_id": tag, "qty": 2.0, "quality": 1}),
    )?;
    let unowned = h3.put_item(11, json!({"owner_id": "p99", "kind": "talisman", "template_id": "pha_canh", "qty": 3.0, "is_phu_bao": false}))?;
    ok_ack(h3.bt(&g, Some(pill2), false));
    assert!((h3.log(p2, 0) - exp_0).abs() < 1e-9);
    assert!(
        !h3.p(p2)?
            .extras
            .contains_key("utility_talisman:breakthrough")
    );
    assert_eq!(h3.db.items.get(unowned).and_then(|i| i.qty), Some(3.0));
    Ok(())
}

#[test]
fn end_player_life_and_detach_settle_purse_and_world_state() -> Result<(), String> {
    let g = gd()?;
    let (s1, l1, p1, p2, beast) = (sid(1)?, lid(1)?, pid(1)?, pid(2)?, pid(3)?);
    let mut h = H::new(77);
    h.session.playthrough_mode = "continue".into();
    h.session.k_new_this_life = 12;

    h.db.upsert_place(l1, dec(json!({
        "id": "l1", "kind": "abode", "hidden": false, "owner_key": "p1",
        "qi": {"abode": {"owner": "p1", "grade": 2, "state": "open", "unpaid": 1, "pending": 2, "dormant": ["spirit_grove"]},
               "layer1": {"p1": {"spirit_grove": {"level": 2}}}}
    }))?);
    h.db.upsert_sect(
        s1,
        dec(json!({"id": "s1", "status": "active", "leader_id": "p1", "members": ["p1", "p2"]}))?,
    );
    h.db.upsert_person(p2, dec(json!({"id": "p2", "name": "P2", "alive": true, "age": 30.0, "realm_index": 2, "level": 35, "vitality": 1.0, "sect_id": "s1", "sect_rank": "truong_lao", "location_id": "l1"}))?);
    h.db.upsert_person(beast, dec(json!({"id": "p3", "name": "B", "alive": true, "is_beast": true, "owner_id": "p1", "active_in_combat": true}))?);
    if let Some(tid) = TieId::from_u32(1) {
        h.db.upsert_tie(
            tid,
            dec(json!({"id": "t1", "a": "p1", "b": "p2", "pin": {"su_do": "p1"}}))?,
        );
    }
    h.db.great_projects.insert("l1".into(), dec(json!({"id": "l1", "place_id": "l1", "kind": "dan_lo", "owner_player_id": "p1", "stage": 2, "standing_state": "intact"}))?);
    let player: PersonRecord = dec(json!({
        "id": "p1", "name": "P1", "alive": true, "is_player": true, "age": 25.0, "realm_index": 2,
        "level": 40, "level_peak": 40, "vitality": 1.0, "birth_mode": "thien_dinh",
        "sect_id": "s1", "sect_rank": "tong_chu", "location_id": "l1", "home_id": "l1",
        "beasts": ["p3"], "gp_access_toggles": {"l1": true}, "sealing_job": {"kind": "seal_phu_bao"}
    }))?;
    h.bind(p1, player, 500.0);
    h.db.rebuild_indices();

    end_player_life(
        &mut h.ctx(Some(&g)),
        p1,
        "trib_death".into(),
        None,
        "player_tribulation_failed",
        false,
    );
    assert!(h.session.life_over && h.session.karma > 0 && h.bal(Holder::Player) > 0.0);
    let p1r = h.p(p1)?;
    assert!(!p1r.alive && p1r.sealing_job.is_none());
    assert_eq!(p1r.last_sect_id.as_deref(), Some("s1"));
    assert_eq!(p1r.last_sect_rank.as_deref(), Some("tong_chu"));
    assert_eq!(
        h.db.sects.get(s1).and_then(|s| s.leader_id.as_deref()),
        Some("p2")
    );
    let gp_up =
        h.db.great_projects
            .get("l1")
            .and_then(|x| x.pending_upkeep.as_ref()?.as_i64());
    assert_eq!(gp_up, Some(-1));
    assert!(
        p1r.gp_access_toggles
            .as_ref()
            .and_then(Value::as_object)
            .is_none_or(|m| !m.contains_key("l1"))
    );
    assert_eq!(
        p1r.extras.get("_death_ties_flushed"),
        Some(&Value::Bool(true))
    );

    for _ in 0..2 {
        settle_player_death_world_effects(PlayerDeathSettlement {
            db: &mut h.db,
            gd: Some(&g),
            pid: p1,
            year: 1200,
            season: 0,
            cause: "trib_death",
            killer_id: None,
            defer_for_continue_heir: false,
            ties_cfg: None,
            econ_cfg: None,
        });
        h.db.switch_player(None);
    }
    assert_eq!(h.bal(Holder::Player), 0.0);
    assert_eq!(h.bal(Holder::Npc(p1)), 0.0);
    assert!(h.p(p1)?.beasts.is_empty());
    let ba = h.p(beast)?;
    assert!(ba.owner_id.is_none() && ba.active_in_combat == Some(false));
    let pla = h.db.places.get(l1).ok_or("place")?;
    let qi = pla.qi.as_ref().ok_or("qi")?;
    assert!(pla.owner_key.is_none() && qi["abode"]["state"].as_str() == Some("ruin"));
    assert_eq!(
        qi["layer1"]["p1"]["spirit_grove"]["left"].as_bool(),
        Some(true)
    );
    Ok(())
}

#[test]
fn meditate_heart_demon_uses_config_and_leaves_heart_demon_used_untouched() -> Result<(), String> {
    let mut g = (*gd()?).clone();
    g.session_actions.sections.insert(
        "meditate_heart_demon".into(),
        DataVal::from_json(&json!({"base_reduction": 12.0, "max_reduction": 18.0})),
    );
    let (p1, l1) = (pid(1)?, lid(1)?);
    let mut h = H::new(11);
    h.db.upsert_place(l1, dec(json!({"id": "l1", "kind": "abode", "qi": {"abode": {"owner": "p1", "grade": 3, "state": "open"}}}))?);
    h.bind(p1, dec(json!({"id": "p1", "name": "P1", "alive": true, "is_player": true, "age": 25.0, "vitality": 1.0, "location_id": "l1", "home_id": "l1", "tam_ma": 40.0, "heart_demon_used": 5.0, "thien_phu": {"dao_tam": 60.0}}))?, 0.0);
    ok_ack(meditate_heart_demon(&mut h.ctx(Some(&g))));
    let pa = h.p(p1)?;
    assert_eq!(pa.heart_demon_used, Some(json!(5.0)));
    assert!(((40.0 - pa.tam_ma) - 15.0).abs() < 0.2);
    Ok(())
}

#[test]
fn breakthrough_caps_22_and_23_wired_and_mutually_exclusive() -> Result<(), String> {
    let g = gd()?;
    let tag = pill_tag(&g, 0)?;
    // Part A: Cap #22 lifts odds via `q_desperate`, latches `"22"`, and excludes Cap #23.
    let (p1, mut rec1) = bt_person(1, 0, &g)?;
    rec1.capabilities = Some(json!([22, 23]));
    let mut h1 = H::new(1);
    h1.bind(p1, rec1.clone(), 0.0);
    let pill1 = h1.put_item(
        1,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag, "qty": 3.0, "quality": 1}),
    )?;
    let sh1 = build_full_sheet(&rec1, &h1.db, &g, CompileGraphs::default());
    let age_a = (lifespan_max(&rec1, &g, &sh1).total - 2.0).max(1.0);
    if let Some(pm) = h1.db.people.get_mut(p1) {
        pm.age = age_a;
    }
    let rec1_a = h1.p(p1)?.clone();
    let base_q = h1.chance(&rec1_a, &g, false, 0.0);
    let exp22 = q_desperate(&g, base_q, 0.0, guard_success(&rec1_a, &g, 3, base_q)).clamp(0.0, 1.0);
    assert!(exp22 > base_q + 1e-4);
    h1.rng = GodotPcg32::from_seed(seed_roll(true, exp22));
    ok_ack(h1.bt(&g, Some(pill1), false));
    let pa1 = h1.p(p1)?;
    assert_eq!(pa1.attempt_log.len(), 1);
    assert!((h1.log(p1, 0) - exp22).abs() < 1e-9 && (pa1.age - age_a).abs() < 1e-9);
    assert_eq!(
        pa1.cap_used.as_ref().and_then(|v| v["22"].as_bool()),
        Some(true)
    );
    assert!(pa1.cap_used.as_ref().and_then(|v| v.get("23")).is_none());

    // Part B: Cap #23 burns lifespan on failed pill breakthrough when opted in (`RC14-5A-18`) and retries via `q_retry`.
    let (p2, mut rec2) = bt_person(2, 0, &g)?;
    rec2.capabilities = Some(json!([23]));
    rec2.age = 20.0;
    rec2.extras
        .insert("burn_life_retry".into(), Value::Bool(true));
    let mut h2 = H::new(1);
    h2.bind(p2, rec2.clone(), 0.0);
    let pill2 = h2.put_item(
        2,
        json!({"owner_id": "p2", "kind": "pill", "template_id": tag, "qty": 3.0, "quality": 1}),
    )?;
    let (burn, q0) = (burn_cost(&rec2, &g), h2.chance(&rec2, &g, false, 0.0));
    let fail2_seed = (1_u64..30_000)
        .find(|&s| {
            let mut r = GodotPcg32::from_seed(s);
            let (a, b, c) = (
                f64::from(r.randf()),
                f64::from(r.randf()),
                f64::from(r.randf()),
            );
            a > 0.94 && b > 0.94 && c > 0.94
        })
        .unwrap_or(1);
    let mut sim = rec2;
    let sh_sim = build_full_sheet(&sim, &h2.db, &g, CompileGraphs::default());
    let mut sim_rng = GodotPcg32::from_seed(fail2_seed);
    let opts = AttemptOptions {
        is_pill: true,
        pill_rank: 1,
        ..AttemptOptions::default()
    };
    let _ = resolve_attempt(&mut sim, &g, &sh_sim, &mut sim_rng, q0, &opts);
    sim.age += burn;
    let q_af = h2.chance(&sim, &g, false, 0.0);
    let ins = failure_insight(&g, 1);
    let sg = guard_success(&sim, &g, 2, q_af);
    let exp_retry = q_retry(&g, q_af, ins, sg, gate_factor(&g, 0)).clamp(0.0, 1.0);

    h2.rng = GodotPcg32::from_seed(fail2_seed);
    ok_ack(h2.bt(&g, Some(pill2), false));
    let pa2 = h2.p(p2)?;
    assert_eq!(
        pa2.cap_used.as_ref().and_then(|v| v["23"].as_bool()),
        Some(true)
    );
    assert!((pa2.age - (20.0 + burn)).abs() < 1e-6 && pa2.attempt_log.len() == 2);
    assert!((h2.log(p2, 1) - exp_retry).abs() < 1e-9);
    Ok(())
}

#[test]
fn tribulation_phu_bao_latch_unslot_stock_cap_and_sanctuary_pulses() -> Result<(), String> {
    let g = gd()?;
    let step = step_for_realm(&g, 2).ok_or("step")?;
    let (p1, s1, l1) = (pid(1)?, sid(1)?, lid(1)?);
    let off_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| t.category == "fight_prep" && t.use_kind == "prep_offense")
        .map(|(_, k, _)| k.to_owned())
        .ok_or("prep_offense")?;
    let art = g
        .combat_arts
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("art")?;

    let mut h = H::new(42);
    h.add_pav(s1, l1, 2, 3.0, 0.0)?;
    let pb_id = h.put_item(10, json!({"owner_id": "p1", "kind": "talisman", "qty": 1.0, "is_phu_bao": true, "tier": 2, "charges": 1.0, "max_charges": 3.0, "default_guard": "always", "sealed_art_id": art, "sealed_element": "kim"}))?;
    let off_id = h.put_item(11, json!({"owner_id": "p1", "kind": "talisman", "template_id": off_tpl, "qty": 1.0, "is_phu_bao": false, "tier": 2}))?;

    let (_, mut player) = bt_person(1, 2, &g)?;
    player.location_id = Some("l1".into());
    player.tribulation_buffs = Some(
        json!([{"step_id": "t", "source": "t", "label": "t", "mods": [{"stat": "talisman_stock", "value": 2.0}]}]),
    );
    player
        .extras
        .insert("phu_bao_safety_latch".into(), Value::Bool(false));
    player
        .extras
        .insert("phu_bao_blind_auto_arm".into(), Value::Bool(false));
    player.slotted_phu_bao =
        Some(json!({"item_id": "i10", "blind_auto_arm": false, "guard_spec": ["always"]}));
    player.diagram = Some(dec(
        json!({"id": "truong_xa", "level": 1, "lay": true, "offense_talisman": "i11", "placement": [art]}),
    )?);
    h.bind(p1, player.clone(), 0.0);
    h.db.rebuild_indices();

    let pav = tinh_that_pavilion_quote(&g, &h.db, &player, "l1");
    assert!(pav.active && pav.fee_lt > 0.0 && pav.holding_sect == Some(s1));

    // Unfunded outsider gets NO free sanctuary mitigation.
    let mut hb = H::new(42);
    hb.db = h.db.clone();
    hb.session = h.session.clone();
    let _ = run_tribulation_step(p1, &player, &step, &g, true, None, &mut hb.ctx(Some(&g)))
        .map_err(|(c, m)| format!("{c}: {m}"))?;
    let rb = hb
        .p(p1)?
        .extras
        .get("last_tribulation_result")
        .ok_or("rb")?;
    assert_eq!(rb["sanctuary_prep_mult"].as_f64(), Some(1.0));
    assert_eq!(rb["bonus_rest_pulses"].as_u64(), Some(0));

    // Funded outsider pays pavilion fee + laid formation fuel, gets pulses, stock_cap, null replay_fight_id, clears prep, burns+unslots PB.
    h.session.playthrough_mode = "continue".into();
    let fund = pav.fee_lt + 500.0;
    h.mint(Holder::Player, fund);
    let _ = run_tribulation_step(p1, &player, &step, &g, true, None, &mut h.ctx(Some(&g)))
        .map_err(|(c, m)| format!("{c}: {m}"))?;
    let diag_def = g
        .crafting_diagrams
        .diagrams
        .get_by_key("truong_xa")
        .ok_or("truong_xa")?;
    let eff_lv = crate::views::fight::fight_compile::fight_compile_extra::diagram_level_eff(
        &g, &player, 1, diag_def,
    );
    let open_n = crate::views::fight::fight_compile::fight_compile_extra::diagram_open_node_count(
        diag_def, eff_lv,
    );
    let lay_fuel = crate::views::fight::fight_compile::fight_compile_extra::diagram_fuel_cost(
        &g,
        open_n,
        diag_def.grade,
        eff_lv,
        player.realm_index,
    );
    assert!((h.bal(Holder::Sect(s1)) - pav.fee_lt).abs() < 1e-6);
    assert!((h.bal(Holder::Player) - (fund - pav.fee_lt - lay_fuel)).abs() < 1e-6);
    let pa = h.p(p1)?;
    let sum = pa.extras.get("last_tribulation_result").ok_or("sum")?;
    let sc = g
        .tribulation_rules
        .config
        .get("sanctuary_rest_pulse_scale")
        .and_then(DataVal::as_f64)
        .unwrap_or(step.sanctuary_rest_pulse_scale);
    let exp_p = sanctuary_bonus_rest_pulses((1.0 + (1.0 - pav.backlash_mult)).clamp(1.0, 1.5), sc);
    let exp_cap = sim_rules::crafting::talismans::fight_stock_cap(None, &g) + 2;
    assert!(exp_p > 0 && sum["bonus_rest_pulses"].as_u64() == Some(exp_p as u64));
    assert_eq!(sum["fight_stock_cap"].as_i64(), Some(exp_cap));
    assert!(sum["replay_fight_id"].is_null() && h.db.items.get(off_id).is_none());
    assert_eq!(
        pa.diagram
            .as_ref()
            .and_then(|d| d.offense_talisman.as_deref()),
        None
    );
    assert!(h.db.items.get(pb_id).is_none() && pa.slotted_phu_bao.is_none());
    Ok(())
}

#[test]
fn learn_diagram_enforces_realm_skill_and_reads_typed_adapted_copy() -> Result<(), String> {
    let g = gd()?;
    let diag = g
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, _, d)| d.realm_min > 0 && d.skill_min > 0)
        .map(|(_, _, d)| d.clone())
        .ok_or("diag")?;
    let g4 = g
        .named_items
        .iter()
        .find(|(_, _, n)| !n.unique && n.grade >= 4)
        .map(|(_, k, _)| k.to_owned())
        .ok_or("g4")?;
    let cp = g
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("cp")?;
    let p1 = pid(1)?;
    let mut h = H::new(5);
    h.bind(p1, dec(json!({"id": "p1", "name": "P1", "alive": true, "is_player": true, "age": 25.0, "realm_index": 0, "level": 1, "level_peak": 1, "vitality": 1.0, "birth_mode": "thien_dinh"}))?, 0.0);

    let d_it = h.put_item(1, json!({"owner_id": "p1", "kind": "diagram_manual", "qty": 1.0, "diagram_id": diag.id, "lost": true}))?;
    ok_err(h.learn(&g, d_it), "not_owned");
    if let Some(it) = h.db.items.get_mut(d_it) {
        it.lost = Some(false);
    }
    ok_err(h.learn(&g, d_it), "realm_too_low");
    if let Some(pm) = h.db.people.get_mut(p1) {
        pm.realm_index = i64::from(diag.realm_min);
    }
    ok_err(h.learn(&g, d_it), "skill_too_low");
    if let Some(pm) = h.db.people.get_mut(p1) {
        pm.skills.get_or_insert_with(OrdMap::new).insert(
            "tran_phap".into(),
            SkillEntryRecord {
                level: i64::from(diag.skill_min),
                xp: 0.0,
            },
        );
    }
    ok_ack(h.learn(&g, d_it));
    assert!(
        h.p(p1)?
            .known_diagrams
            .iter()
            .any(|v| v.as_str() == Some(diag.id.as_str()))
    );

    let bp = h.put_item(
        2,
        json!({"owner_id": "p1", "kind": "artifact_blueprint", "template_id": g4, "qty": 1.0}),
    )?;
    ok_err(h.learn(&g, bp), "not_craftable");

    let cp_it = h.put_item(3, json!({"owner_id": "p1", "kind": "cong_phap", "qty": 1.0, "tech_id": cp, "adapted_copy": true}))?;
    ok_ack(h.learn(&g, cp_it));
    let tech = h.p(p1)?.techniques.get(&cp).ok_or("tech")?;
    assert_eq!(tech.adapted_copy, Some(true));
    assert_eq!(tech.def.as_ref().map(|d| d.adapted_copy), Some(true));

    // Verify `"way"` reward (`RC5A-P1-02`), retired `"unseal_item"` (`IC-05`), and `0.1` fallback (`RC5A-P3-02`).
    let wid = g
        .dao_ways
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("way")?;
    if let Some(pm) = h.db.people.get_mut(p1) {
        pm.extras
            .insert("pending_breakthrough_followup".into(), json!("succeeded"));
    }
    h.session.pending_tribulation_reward = json!({"step_id": "ket_dan_to_nguyen_anh", "choices": [{"reward_id": "w0", "kind": "way", "template": wid, "way_id": wid, "label": "Way", "qty": 1}]});
    ok_ack(choose_tribulation_reward("w0", &mut h.ctx(Some(&g))));
    assert_eq!(
        h.session.pending_way_glimpse["offers"][0].as_str(),
        Some(wid.as_str())
    );
    assert_eq!(
        h.p(p1)?.extras.get("pending_breakthrough_followup"),
        Some(&json!("succeeded"))
    );

    if let Some((_, uid, _)) = g
        .items_treasures
        .iter()
        .find(|(_, _, t)| t.effect.get("type").and_then(DataVal::as_str) == Some("unseal_item"))
    {
        let u_id = h.put_item(
            4,
            json!({"owner_id": "p1", "kind": "treasure", "template_id": uid, "qty": 1.0}),
        )?;
        ok_err(
            use_item(&u_id.to_string(), None, &mut h.ctx(Some(&g))),
            "unseal_requires_target",
        );
    }
    if let Some((_, rid, _)) = g.items_recipes.recipes.iter().find(|(_, _, r)| {
        r.effect.get("type").and_then(DataVal::as_str) == Some("tu_vi")
            && r.effect.get("realm_scale").and_then(DataVal::as_str) == Some("luyen_khi")
    }) {
        let mut g2 = (*g).clone();
        g2.session_actions.sections.shift_remove("pill");
        let pit: ItemRecord = dec(
            json!({"id": "i90", "owner_id": "p1", "kind": "pill", "template_id": rid, "qty": 1.0, "quality": 0}),
        )?;
        if let Some(pm) = h.db.people.get_mut(p1) {
            pm.realm_index = 2;
            pm.dan_doc = 0.0;
        }
        let msg = apply_real_pill_effect(p1, &pit, rid, &g2, &mut h.ctx(Some(&g2)))
            .map_err(|(c, m)| format!("{c}: {m}"))?;
        assert!(msg.contains("x0.10"), "got {msg}");
    }
    Ok(())
}

#[test]
fn breakthrough_pavilion_fee_pays_sect_and_refunds_on_rollback() -> Result<(), String> {
    let g = gd()?;
    let (p1, s1, l1) = (pid(1)?, sid(1)?, lid(1)?);
    let (tag0, tag2) = (pill_tag(&g, 0)?, pill_tag(&g, 2)?);

    // Part A: Outsider breakthrough pays `pavilion_fee` into holding sect treasury (not burned).
    let (_, mut pa) = bt_person(1, 0, &g)?;
    pa.location_id = Some("l1".into());
    let mut ha = H::new(10);
    ha.add_pav(s1, l1, 1, 2.0, 100.0)?;
    ha.bind(p1, pa.clone(), 200.0);
    let pill_a = ha.put_item(
        1,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag0, "qty": 2.0, "quality": 1}),
    )?;
    let pav = tinh_that_pavilion_quote(&g, &ha.db, &pa, "l1");
    assert!(pav.active && pav.fee_lt > 0.0 && pav.holding_sect == Some(s1));
    ok_ack(ha.bt(&g, Some(pill_a), false));
    assert!((ha.bal(Holder::Player) - (200.0 - pav.fee_lt)).abs() < 1e-6);
    assert!((ha.bal(Holder::Sect(s1)) - (100.0 + pav.fee_lt)).abs() < 1e-6);

    // Part B: Tribulation compile error (`Cap #16 + Cap #17`) rolls back pill, talisman, person, AND refunds pavilion_fee.
    let (_, mut pb) = bt_person(1, 2, &g)?;
    pb.location_id = Some("l1".into());
    pb.capabilities = Some(json!([16, 17]));
    let mut hb = H::new(1);
    hb.add_pav(s1, l1, 1, 5.0, 100.0)?;
    hb.bind(p1, pb.clone(), 200.0);
    let pill_b = hb.put_item(
        2,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag2, "qty": 1.0, "quality": 1}),
    )?;
    let tal_b = hb.put_item(3, json!({"owner_id": "p1", "kind": "talisman", "template_id": "pha_canh", "qty": 1.0, "is_phu_bao": false}))?;
    hb.session.tribulation_enabled = true;
    let ch_b = hb.chance(&pb, &g, true, pav.tinh_that_pp);
    hb.rng = GodotPcg32::from_seed(seed_roll(false, ch_b));

    ok_err(hb.bt(&g, Some(pill_b), true), "tribulation_compile_failed");
    assert!((hb.bal(Holder::Player) - 200.0).abs() < 1e-6);
    assert!((hb.bal(Holder::Sect(s1)) - 100.0).abs() < 1e-6);
    assert!(hb.db.items.get(pill_b).is_some() && hb.db.items.get(tal_b).is_some());
    assert_eq!(hb.p(p1)?.talisman_used, None);
    Ok(())
}
