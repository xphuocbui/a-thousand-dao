//! Wave 15 Sub-Lane 4B regression tests — Quests & Interaction (`RC15-4B-P0-02`, `P1-02..03`,
//! `P1-05..08`, `P1-10`, `P1-12..14`, `P2-04..08`, `P2-10`, `P2-13..16`, `P3-01`, `P3-04..07`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::*;
use sim_data::*;
use sim_rules::text::{AddressInput, address_row};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::interaction::*;
use sim_story::quests::stages::*;
use sim_story::quests::*;

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default();
        let _ = TemplateLibrary::from_game_data(&gd);
        gd
    })
}

struct Fix {
    db: WorldDb,
    p: [PersonId; 4],
    s: [SectId; 2],
}

impl Fix {
    fn new() -> Res<Self> {
        let mut db = WorldDb::new();
        let s = [
            SectId::from_u32(1).ok_or("s")?,
            SectId::from_u32(2).ok_or("s")?,
        ];
        let p = [
            PersonId::from_u32(1).ok_or("p")?,
            PersonId::from_u32(2).ok_or("p")?,
            PersonId::from_u32(3).ok_or("p")?,
            PersonId::from_u32(4).ok_or("p")?,
        ];
        let rg = r#"{"id":"r1","name":"Đông Hải","holder":"s1"}"#;
        db.regions
            .insert_with_id(RegionId::from_u32(1).ok_or("r")?, serde_json::from_str(rg)?);
        let pv = r#"{"id":"v1","name":"Đông Hải Phủ","region_id":"r1","places":["l1","l2"]}"#;
        db.provinces.insert_with_id(
            ProvinceId::from_u32(1).ok_or("v")?,
            serde_json::from_str(pv)?,
        );
        for (i, raw) in [
            r#"{"id":"s1","name":"Thanh Vân","status":"active","kind":"great","alignment":"chinh","region_id":"r1","hq_place_id":"l1"}"#,
            r#"{"id":"s2","name":"Huyết Sát","status":"active","kind":"great","alignment":"ma","region_id":"r1","hq_place_id":"l1"}"#,
        ].into_iter().enumerate() {
            db.sects.insert_with_id(s[i], serde_json::from_str(raw)?);
        }
        for (i, raw) in [
            r#"{"id":"l1","name":"Thanh Vân Thành","kind":"town","place_type":"town","region_id":"r1","holder":"s1","open":true,"hidden":false}"#,
            r#"{"id":"l2","name":"Bạch Hạc","kind":"market","place_type":"market","region_id":"r1","holder":"s1","open":true,"hidden":false}"#,
        ].into_iter().enumerate() {
            db.upsert_place(PlaceId::from_u32(i as u32 + 1).ok_or("l")?, serde_json::from_str(raw)?);
        }
        db.markets
            .insert("mk:s1".into(), serde_json::from_str(r#"{"id":"mk:s1"}"#)?);
        for (i, raw) in [
            r#"{"id":"p1","name":"Lâm Phàm","alive":true,"is_player":true,"age":26,"realm_index":1,"stage":1,"level":11,"vitality":1.0,"sect_id":"s1","location_id":"l1","attitude":0,"met_player":true}"#,
            r#"{"id":"p2","name":"Trần Trưởng Lão","alive":true,"age":26,"realm_index":2,"stage":1,"level":11,"vitality":1.0,"sect_id":"s1","location_id":"l1","attitude":20,"met_player":true}"#,
            r#"{"id":"p3","name":"Lý Kẻ Địch","alive":true,"age":26,"realm_index":1,"stage":1,"level":11,"vitality":1.0,"sect_id":"s2","location_id":"l1","attitude":5,"met_player":true}"#,
            r#"{"id":"p4","name":"Tống Tán Tu","alive":true,"age":26,"realm_index":1,"stage":1,"level":11,"vitality":1.0,"location_id":"l1","attitude":10,"met_player":true}"#,
        ].into_iter().enumerate() {
            db.upsert_person(p[i], serde_json::from_str(raw)?);
        }
        db.ledger.set_player_id_raw(Some(p[0]));
        db.ledger.seed_balance(&Holder::Player, 5e3);
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey("s1".into())), 8e4);
        for (i, a) in [(1, 2e3), (2, 800.0), (3, 400.0)] {
            db.ledger.seed_balance(&Holder::Npc(p[i]), a);
        }
        for sid in s {
            db.ledger.seed_balance(&Holder::Sect(sid), 4e4);
        }
        db.ledger.begin_season(&p, &s);
        let ck = r#"{"year":1200,"season_i":0,"season":4800}"#;
        db.world.w_clock = Some(serde_json::from_str(ck)?);
        Ok(Self { db, p, s })
    }

    fn p(&self, i: usize) -> Res<&PersonRecord> {
        Ok(self.db.people.get(self.p[i]).ok_or("p")?)
    }
    fn pm(&mut self, i: usize) -> Res<&mut PersonRecord> {
        Ok(self.db.people.get_mut(self.p[i]).ok_or("p")?)
    }
    fn qi(&self, id: &str, k: &str) -> Option<i64> {
        self.db.quests.get(id)?.fields.get(k)?.as_i64()
    }
    fn acc(&mut self, o: &QuestOffer) {
        assert!(accept_quest(&mut self.db, self.p[0], o, 4800).ok);
    }
    fn acc_r(&mut self, o: &QuestOffer) -> String {
        accept_quest(&mut self.db, self.p[0], o, 4800).reason
    }
    fn mv(&mut self, i: usize, pl: u32) {
        let _ = self
            .db
            .set_person_location(self.p[i], PlaceId::from_u32(pl));
    }
    fn qm(&self, k: &str) -> Option<&Value> {
        self.db.world.extras.get("w_quest_meta")?.get(k)
    }
    fn rec(&mut self, s: i64) -> QuestOrphanReport {
        reconcile_quest_orphaning(&mut self.db, s)
    }
    fn dl(&mut self, s: i64) -> QuestDeadlineReport {
        check_quest_deadlines(&mut self.db, s)
    }

    fn kill(&mut self, i: usize, est: Option<f64>) -> Res {
        let mut rec = self.p(i)?.clone();
        rec.alive = false;
        if let Some(e) = est {
            rec.estate_at_death = Some(json!(e));
        }
        self.db.upsert_person(self.p[i], rec);
        Ok(())
    }

    fn iv(&mut self, n: usize, v: &str, s: i64, param: Option<&str>) -> InteractionOutcome {
        let m = InteractMeta {
            param,
            year: (s / 4) as i32,
            season: s.rem_euclid(4) as u32,
            abs_season: s,
            locale: "en",
        };
        interact_npc_with_gd(&mut self.db, gd(), self.p[0], self.p[n], v, &m)
    }

    fn off(
        &self,
        t: &QuestTemplate,
        s: (&str, &str, &str),
        n: i64,
        ex: &[String],
        fk: Option<&str>,
    ) -> Option<QuestOffer> {
        let p = QuestOfferParams {
            templates: std::slice::from_ref(t),
            source: s.0,
            place_id: "l1",
            issuer_id: s.1,
            sect_id: s.2,
            applicant_realm: 1,
            seed: 500 + n as u64,
            abs_season: 4800,
            offer_idx: n,
            exclude_template_ids: ex,
            spent_pairs: &[],
        };
        generate_offer_with_fact_kind(&self.db, &p, fk)
    }

    fn mk(&self, id: &str, k: &str, s: &str, st: Vec<QuestStageMeta>, n: i64) -> Res<QuestOffer> {
        let iss = if s == "board" { "" } else { "p2" };
        let t = tpl(id, k, s, st);
        Ok(self.off(&t, (s, iss, "s1"), n, &[], None).ok_or(id)?)
    }

    fn tie(&mut self, raw: u32, b: &str, pin: Option<Value>, debt: Option<Value>) -> Res<TieId> {
        let tid = TieId::from_u32(raw).ok_or("tid")?;
        let j = json!({"id": format!("t{raw}"), "a": "p1", "b": b});
        let mut t: TieRecord = serde_json::from_value(j)?;
        (t.pin, t.debt) = (pin, debt);
        self.db.upsert_tie(tid, t);
        Ok(tid)
    }

    fn pill(&mut self, season: Option<i64>) -> Res<ItemId> {
        let iid = ItemId::from_raw(self.db.alloc_id("items")).ok_or("iid")?;
        let j = json!({"id": iid.to_string(), "owner_id": "p1", "kind": "pill", "qty": 1.0});
        let mut it: ItemRecord = serde_json::from_value(j)?;
        if let Some(s) = season {
            it.extras.insert("crafted_season".into(), json!(s));
            it.extras.insert("crafted_by".into(), json!("p1"));
        }
        self.db.upsert_item(iid, it);
        Ok(iid)
    }

    fn deliv(&mut self, o: &QuestOffer) -> f64 {
        self.acc(o);
        mark_quest_stage_progress(&mut self.db, self.p[0], &o.id, 0);
        assert!(advance_quest_stage(&mut self.db, self.p[0], &o.id).ok);
        let r = deliver_quest(&mut self.db, self.p[0], &o.id, 4800);
        assert!(r.ok && r.status == "completed", "{r:?}");
        r.stones_paid
    }
}

fn stg(k: &str, sec: u32, lost: &str) -> QuestStageMeta {
    let mut s = QuestStageMeta::default();
    (s.kind, s.seasons) = (k.into(), sec);
    if !lost.is_empty() {
        (s.target_slot, s.if_target_lost) = ("target_person".into(), lost.into());
    }
    s
}

fn m1() -> Vec<QuestStageMeta> {
    vec![stg("mission", 1, "")]
}

fn d1(l: &str) -> Vec<QuestStageMeta> {
    vec![stg("defeat", 0, l)]
}

fn tpl(id: &str, kind: &str, src: &str, st: Vec<QuestStageMeta>) -> QuestTemplate {
    let mut t = QuestTemplate::default();
    (t.id, t.kind, t.title, t.realm_max, t.weight) = (id.into(), kind.into(), id.into(), 4, 1.0);
    t.offer_kinds = vec![src.into()];
    t.total_stages = st.len().max(1) as u32;
    t.stage_kinds = st.iter().map(|s| s.kind.clone()).collect();
    t.stages = st;
    t
}

fn oe(on: &str, role: &str, eff: &str, amt: Option<f64>, sh: Option<f64>) -> QuestOutcomeEntry {
    QuestOutcomeEntry {
        on: on.into(),
        role: role.into(),
        effect: eff.into(),
        amount: amt,
        amount_share: sh,
        resolved_amount: None,
    }
}

#[test]
fn rc15_4b_p0_02_quest_orphan_lifecycle_rule5_rule10_acqs54_acqs94() -> Res {
    let mut w = Fix::new()?;
    let mut o_cur = w.mk("qt_a94", "ordinary", "person", d1("orphan"), 0)?;
    (o_cur.target_id, o_cur.stages[0].target_id) = ("p3".into(), "p3".into());
    w.acc(&o_cur);
    let mut o_r5 = w.mk("qt_r5", "ordinary", "person", d1("skip"), 1)?;
    (o_r5.target_id, o_r5.stages[0].target_id) = ("p3".into(), "p3".into());
    w.acc(&o_r5);
    let st3 = vec![stg("visit", 0, ""), stg("defeat", 0, "orphan")];
    let mut o_fut = w.mk("qt_r10", "ordinary", "person", st3, 2)?;
    (o_fut.target_id, o_fut.stages[1].target_id) = ("p3".into(), "p3".into());
    o_fut.stage_pays = vec![100.0, 200.0];
    w.acc(&o_fut);
    w.kill(2, None)?;
    let rep = w.rec(4801);
    assert!(rep.dropped_ids.contains(&o_cur.id) && rep.orphaned_ids.contains(&o_fut.id));
    assert!(rep.dropped_ids.contains(&o_r5.id) && !rep.skipped_stage_ids.contains(&o_r5.id));
    let adv = advance_quest_stage(&mut w.db, w.p[0], &o_fut.id);
    assert!(adv.ok && adv.status == "completed" && (adv.stones_paid - 150.0).abs() < 1e-6);
    let pk = Holder::Pool(MarketKey("s1".into()));
    let pool0 = w.db.ledger.balance(&pk);
    let o_ins = w
        .off(
            &tpl("qt_a54", "errand", "person", m1()),
            ("person", "p4", ""),
            3,
            &[],
            None,
        )
        .ok_or("ins")?;
    assert!(accept_quest(&mut w.db, w.p[0], &o_ins, 4801).ok);
    w.kill(3, Some(0.0))?;
    assert!(w.rec(4802).dropped_ids.contains(&o_ins.id));
    assert!((w.db.ledger.balance(&pk) - pool0).abs() < 1e-6 && w.db.audit().is_ok());
    assert!(w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc15_4b_p1_02_spirit_beasts_rejected_from_all_npc_interactions() -> Res {
    let mut w = Fix::new()?;
    w.pm(2)?.is_beast = true;
    let bal0 = w.db.ledger.balance(&Holder::Player);
    for (v, p) in [
        ("greet", None),
        ("gift", Some("50")),
        ("help", Some("loan")),
        ("brotherhood", None),
        ("trade_curio", None),
    ] {
        assert_eq!(w.iv(2, v, 4800, p).reason, "target_is_beast");
    }
    let m = InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };
    let r = interact_npc_with_locale(&mut w.db, w.p[0], w.p[2], &InteractionVerb::Greet, &m);
    assert_eq!(r.reason, "target_is_beast");
    assert!((w.db.ledger.balance(&Holder::Player) - bal0).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc15_4b_p1_03_sworn_favour_owed_gate_and_synthetic_call_favour() -> Res {
    let mut w = Fix::new()?;
    let tid = w.tie(1, "p2", Some(json!({"ket_nghia": true})), None)?;
    assert!(call_sworn_sibling_help(&mut w.db, w.p[0], w.p[1], 4800, 50.0).ok);
    assert_eq!(
        w.db.ties.get(tid).and_then(|t| t.favour.as_ref()?.as_str()),
        Some("p1")
    );
    let blk = call_sworn_sibling_help(&mut w.db, w.p[0], w.p[1], 4804, 50.0);
    assert_eq!(blk.reason, "favour_owed");
    assert!(w.iv(1, "repay", 4804, None).ok);
    assert!(call_sworn_sibling_help(&mut w.db, w.p[0], w.p[1], 4804, 50.0).ok);
    let d = json!({"debtor": "p3", "creditor": "p1", "s": 3000, "set": 4800});
    let tid2 = w.tie(2, "p3", None, Some(d))?;
    let cf_d = w.iv(2, "call_favour", 4805, Some("debt:stones"));
    assert!(cf_d.ok && cf_d.stones_moved > 0.0);
    assert!(w.db.ties.get(tid2).and_then(|t| t.debt.as_ref()).is_none());
    w.pm(3)?.interaction_flags = Some(json!({"spared_by": true}));
    assert!(w.iv(3, "call_favour", 4805, Some("spared:insight")).ok);
    assert!(
        w.p(3)?
            .interaction_flags
            .as_ref()
            .and_then(|m| m.get("spared_by"))
            .is_none()
    );
    assert!(w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc15_4b_p1_05_quest_stage_item_share_payout_and_no_raw_tu_vi() -> Res {
    let mut w = Fix::new()?;
    let st = vec![
        stg("mission", 1, ""),
        stg("mission", 1, ""),
        stg("mission", 1, ""),
    ];
    let o = w.mk("qt_it3", "ordinary", "board", st, 0)?;
    assert!(o.budget_b > 0.0 && o.stage_pays.len() == 3);
    w.acc(&o);
    let hi = sim_rules::cultivation::ladder::band(gd(), 1)[1];
    let m1 = w.pm(0)?;
    (m1.level, m1.stage, m1.tu_vi) = (hi, 3, 1_000_000.0);
    let n0 = w.db.items_by_owner("p1").len();
    let mut cash = 0.0;
    for s in 0..3_u32 {
        mark_quest_stage_progress(&mut w.db, w.p[0], &o.id, s);
        let adv = advance_quest_stage(&mut w.db, w.p[0], &o.id);
        assert!(adv.ok);
        cash += adv.stones_paid;
    }
    let del = deliver_quest(&mut w.db, w.p[0], &o.id, 4800);
    assert!(del.ok && del.status == "completed");
    cash += del.stones_paid;
    let items: Vec<_> =
        w.db.items_by_owner("p1")
            .iter()
            .skip(n0)
            .filter_map(|&i| w.db.items.get(i))
            .collect();
    let has_mat = items.iter().any(|i| i.kind.as_deref() == Some("material"));
    let has_art = items.iter().any(|i| i.kind.as_deref() == Some("artifact"));
    let isum: f64 = items.iter().filter_map(|i| i.value).sum();
    assert!(has_mat && has_art && cash <= (0.20 * o.budget_b + 1e-6).floor() + 1e-6);
    assert!(((cash + isum) - o.budget_b).abs() <= 2.0);
    let p1 = w.p(0)?;
    assert!(p1.tu_vi < 1_000_000.0 && p1.extras.get("at_bottleneck") == Some(&json!(true)));
    assert!(w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc15_4b_p1_06_quest_outcomes_runner_and_war_quest_warscore_shift() -> Res {
    let _ = gd();
    let mut w = Fix::new()?;
    let mut t = tpl("qt_out_all", "major", "person", m1());
    t.outcomes = vec![
        oe("completed", "offerer", "wealth", None, Some(0.25)),
        oe("completed", "adversary_sect", "standing", Some(-8.0), None),
        oe("completed", "offerer", "injury", Some(0.20), None),
        oe("completed", "adversary", "death", None, None),
    ];
    let mut o = w
        .off(&t, ("person", "p2", "s1"), 0, &[], None)
        .ok_or("off")?;
    (o.target_id, o.adversary_sect_id, o.outcomes) = ("p3".into(), "s2".into(), t.outcomes.clone());
    let bal0 = w.db.ledger.balance(&Holder::Npc(w.p[1]));
    let paid = w.deliv(&o);
    assert!(w.db.ledger.balance(&Holder::Npc(w.p[1])) > bal0 - paid);
    let s2_k = sim_world::sects::members::standing_key(w.s[1], w.p[0]);
    assert!((w.db.standing.get(&s2_k).map_or(0.0, |r| r.standing) + 8.0).abs() < 1e-6);
    assert!((w.p(1)?.vitality - 0.80).abs() < 1e-6 && !w.p(2)?.alive);
    assert!(w.db.ledger_gap().abs() < 1e-5);

    let mut tf = tpl(
        "qt_out_fail",
        "ordinary",
        "person",
        vec![stg("mission", 1, ""), stg("mission", 1, "")],
    );
    tf.outcomes = vec![oe("failed", "offerer", "injury", Some(0.15), None)];
    let of = w
        .off(&tf, ("person", "p2", "s1"), 1, &[], None)
        .ok_or("of")?;
    w.acc(&of);
    mark_quest_stage_progress(&mut w.db, w.p[0], &of.id, 0);
    assert!(advance_quest_stage(&mut w.db, w.p[0], &of.id).ok);
    assert!(abandon_quest(&mut w.db, w.p[0], &of.id).ok);
    assert!((w.p(1)?.vitality - 0.65).abs() < 1e-6);

    let wj = r#"{"wars":[{"id":"w1","a":"s1","d":"s2","status":"active","ws":0,"goal":{"threshold":30}}]}"#;
    w.db.world.w_wars = Some(serde_json::from_str(wj)?);
    let mut ow = w.mk("qt_p3_war_vanguard_skirmish", "ordinary", "sect", m1(), 2)?;
    ow.adversary_sect_id = "s2".into();
    let _ = w.deliv(&ow);
    let ws =
        w.db.world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars")?.get(0)?.get("ws")?.as_i64());
    assert_eq!(ws, Some(5));
    Ok(())
}

#[test]
fn rc15_4b_p1_07_season_end_defeat_hold_and_auto_reach_craft() -> Res {
    let mut w = Fix::new()?;
    let mut o_def = w.mk("qt_def_hold", "ordinary", "person", d1("orphan"), 0)?;
    (o_def.deadline_span, o_def.deadline_season) = (2, 4802);
    w.acc(&o_def);
    for s in 4802..=4805 {
        assert!(!w.dl(s).expired_ids.contains(&o_def.id));
        assert_eq!(w.qi(&o_def.id, "deadline_season"), Some(s + 1));
    }
    assert!(w.dl(4806).expired_ids.contains(&o_def.id));
    let mut sr = stg("reach", 0, "");
    sr.target_level = 10;
    let o_r = w.mk("qt_r", "errand", "board", vec![sr], 1)?;
    let mut sc = stg("craft", 0, "");
    sc.item_class = "pill".into();
    let o_c = w.mk("qt_c", "errand", "board", vec![sc], 2)?;
    w.acc(&o_r);
    w.acc(&o_c);
    let _ = w.pill(Some(4800))?;
    let _ = w.dl(4801);
    assert_eq!(w.qi(&o_r.id, "stage"), Some(1));
    assert_eq!(w.qi(&o_c.id, "stage"), Some(1));
    Ok(())
}

#[test]
fn rc15_4b_p1_08_cold_master_addresses_disciple_as_master_not_disciple() -> Res {
    let mut w = Fix::new()?;
    let m2 = w.pm(1)?;
    (m2.realm_index, m2.attitude) = (3, Some(json!(-20)));
    w.pm(0)?.master_id = Some("p2".into());
    let _ = w.tie(1, "p2", Some(json!({"su_do": true})), None)?;
    let vp = resolve_voice_profile(-20, 3, 1);
    assert!(vp.band == "cold" && vp.seniority == "senior");
    let ties = ["su_do".to_owned()];
    let inp = AddressInput {
        band: &vp.band,
        seniority: &vp.seniority,
        bond_ties: &ties,
        ..Default::default()
    };
    assert_eq!(address_row(&inp), "master_to_disciple");
    let speaker = w.p(1)?;
    let req = BilingualLineInput {
        db: &w.db,
        dl: &gd().npc_dialogue_lines,
        speaker,
        listener_id: Some(w.p[0]),
        listener_name: "Lâm Phàm",
        listener_realm: 1,
        verb: "greet",
        result: "accept",
        attitude: -20,
        bond_ties: &ties,
        target_cast_key: "",
        param_text: "",
        seed_key: "cold_master",
        locale: "vi",
    };
    let txt = select_dialogue_line_bilingual(&req).text_vi.to_lowercase();
    assert!(!txt.contains("sư phụ"));
    Ok(())
}

#[test]
fn rc15_4b_p1_10_first_meeting_initializes_formula_f3_att0() -> Res {
    let mut w = Fix::new()?;
    w.pm(0)?.traits.push(json!("calm"));
    for (idx, tr, s_idx, st) in [(1, "calm", 0, 40.0), (2, "wrathful", 1, -60.0)] {
        let m = w.pm(idx)?;
        (m.met_player, m.attitude, m.last_talk_season) = (Some(false), Some(json!(0)), None);
        m.traits.push(json!(tr));
        let _ = sim_world::sects::members::change_standing(&mut w.db, w.s[s_idx], w.p[0], st, 0.0);
    }
    let g_pos = w.iv(1, "greet", 4800, None);
    let g_neg = w.iv(2, "greet", 4800, None);
    assert!(g_pos.ok && g_pos.attitude_delta == 0 && g_pos.new_attitude > 0);
    assert!(g_neg.ok && g_neg.attitude_delta == 0 && g_neg.new_attitude < 0);
    assert!(g_neg.new_attitude >= -29);
    Ok(())
}

#[test]
fn rc15_4b_p1_12_quest_generator_enforces_cooldown_target_and_adversary_att_cap() -> Res {
    let mut w = Fix::new()?;
    let t_cd = tpl("qt_on_cd", "errand", "person", m1());
    assert!(
        w.off(&t_cd, ("person", "p2", "s1"), 0, &["qt_on_cd".into()], None)
            .is_none()
    );
    w.pm(2)?.attitude = Some(json!(50));
    w.pm(3)?.spouse_id = Some("p1".into());
    let t_def = tpl(
        "qt_def_only",
        "ordinary",
        "person",
        vec![stg("defeat", 0, "orphan")],
    );
    assert!(
        w.off(&t_def, ("person", "p2", "s1"), 1, &[], None)
            .is_none()
    );
    w.pm(2)?.attitude = Some(json!(25));
    let o = w
        .off(&t_def, ("person", "p2", "s1"), 2, &[], None)
        .ok_or("p3")?;
    assert_eq!(o.target_id, "p3");
    Ok(())
}

#[test]
fn rc15_4b_p1_13_failed_bond_verb_never_mutates_tam_ma() -> Res {
    let mut w = Fix::new()?;
    let tid = w.tie(1, "p2", None, None)?;
    w.db.ties.get_mut(tid).ok_or("t")?.feud = Some(json!({"cause": "duel"}));
    let m1 = w.pm(0)?;
    (m1.tam_ma, m1.heart_demon_used) = (4.0, Some(json!(0.0)));
    m1.traits.extend([json!("faithless"), json!("callous")]);
    w.pm(1)?.attitude = Some(json!(95));
    assert_eq!(w.iv(1, "dao_lu", 4800, None).reason, "dao_lu_ineligible");
    let hd = w.p(0)?.heart_demon_used.as_ref().and_then(Value::as_f64);
    assert!((w.p(0)?.tam_ma - 4.0).abs() < 1e-9 && hd == Some(0.0));
    w.db.ties.get_mut(tid).ok_or("t")?.feud = None;
    assert!(w.iv(1, "dao_lu", 4800, None).ok && w.p(0)?.tam_ma > 4.0);
    Ok(())
}

#[test]
fn rc15_4b_p1_14_separate_dao_lu_preserves_independent_shared_home() -> Res {
    let mut w = Fix::new()?;
    for (i, sp) in [(0, "p2"), (1, "p1")] {
        let p = w.pm(i)?;
        (p.spouse_id, p.home_id) = (Some(sp.into()), Some("l1".into()));
    }
    assert!(separate_dao_lu(&mut w.db, w.p[0], w.p[1]).ok);
    assert_eq!(w.p(0)?.home_id.as_deref(), Some("l1"));
    assert_eq!(w.p(1)?.home_id.as_deref(), Some("l1"));
    (w.pm(0)?.home_id, w.pm(1)?.home_id) = (None, None);
    assert!(co_reside_dao_lu(&mut w.db, w.p[0], w.p[1], 1200, 0).ok);
    assert_eq!(w.p(1)?.home_id.as_deref(), Some("l1"));
    w.mv(0, 2);
    assert!(separate_dao_lu(&mut w.db, w.p[0], w.p[1]).ok && w.p(1)?.home_id.is_none());
    Ok(())
}

#[test]
fn rc15_4b_quests_p2_p3_sweep() -> Res {
    let mut w = Fix::new()?;
    let templates = templates_from_game_data(gd());
    // P2-04: 8-season reoffer_cooldown_default.
    let mut o_exp = w.mk("qt_p2_04", "errand", "person", m1(), 0)?;
    (o_exp.deadline_span, o_exp.deadline_season) = (2, 4802);
    w.acc(&o_exp);
    let _ = w.dl(4802);
    assert_eq!(w.qm("cd:p2:qt_p2_04").and_then(Value::as_i64), Some(4810));
    // P2-10: rumor_leads binds template_id/template_name & excludes generic news.
    let ev: EventRecord =
        serde_json::from_str(r#"{"id":"e99","year":1200,"text":"News","news":true}"#)?;
    w.db.upsert_event(EventId::from_u32(99).ok_or("e99")?, ev);
    let _ = refresh_place_board(&mut w.db, "l1", &templates, 4, 77, 4800, 1);
    let leads = list_rumor_leads(&w.db, "l1");
    assert!(!leads.is_empty());
    for l in &leads {
        let tid = l.get("template_id").and_then(Value::as_str).unwrap_or("");
        let tnm = l.get("template_name").and_then(Value::as_str).unwrap_or("");
        assert!(l.get("event_id").is_none() && !tid.is_empty() && !tnm.is_empty());
    }
    // P2-13: on_item_crafted with abs_season = -1 stamps eff_season from w_clock.
    let mut sc = stg("craft", 0, "");
    sc.item_class = "pill".into();
    let o_cr = w.mk("qt_p2_13", "errand", "board", vec![sc], 1)?;
    w.acc(&o_cr);
    let iid = w.pill(None)?;
    assert!(on_item_crafted(&mut w.db, w.p[0], iid, -1).contains(&o_cr.id));
    let cs =
        w.db.items
            .get(iid)
            .and_then(|i| i.extras.get("crafted_season")?.as_i64());
    assert_eq!(cs, Some(4800));
    // P2-14, P2-15, P3-01, P3-06: s_plan=0 => B=0; fact_kinds filter; spent_facts.
    let mut t_sp = tpl("qt_p2_15", "errand", "person", vec![stg("visit", 0, "")]);
    t_sp.fact_kinds = vec!["trade".into()];
    assert!(
        w.off(&t_sp, ("person", "p2", "s1"), 2, &[], Some("war"))
            .is_none()
    );
    let o_sp = w
        .off(&t_sp, ("person", "p2", "s1"), 3, &[], None)
        .ok_or("sp")?;
    assert!(o_sp.budget_b.abs() < 1e-9);
    let mut o_nb = w.mk("qt_p2_04", "errand", "person", m1(), 4)?;
    o_nb.fact_id = "fact_u1".into();
    let _ = w.deliv(&o_nb);
    assert_eq!(
        w.qm("spent_facts").and_then(|s| s.get("qt_p2_04|fact_u1")),
        Some(&json!(true))
    );
    assert_eq!(
        w.qm("spent_facts_order"),
        Some(&json!(["qt_p2_04|fact_u1"]))
    );
    // Re-delivering same (tpl_id, fact_id) under a fresh quest id must keep Bool(true)
    // and not duplicate spent_facts_order.
    let mut o_nb2 = o_nb.clone();
    o_nb2.id = format!("{}_dup", o_nb.id);
    let _ = w.deliv(&o_nb2);
    assert_eq!(
        w.qm("spent_facts_order"),
        Some(&json!(["qt_p2_04|fact_u1"]))
    );
    let _ = ask_work(&mut w.db, gd(), w.p[0], w.p[1], 9, 4800);
    // P2-16: accept_quest enforces issuer co-location + active sect for source == "sect".
    w.db.quests.clear();
    let o_sec = w.mk("qt_p2_16", "errand", "sect", m1(), 5)?;
    w.mv(1, 2);
    assert_eq!(w.acc_r(&o_sec), "not_same_place");
    w.mv(1, 1);
    w.db.sects.get_mut(w.s[0]).ok_or("s1")?.status = Some("fallen".into());
    assert_eq!(w.acc_r(&o_sec), "sect_inactive");
    w.db.sects.get_mut(w.s[0]).ok_or("s1")?.status = Some("active".into());
    // P3-04: offered quest with dead non-skippable per-stage target withdraws on reconcile.
    let qj = r#"{"status":"offered","source":"person","issuer_id":"p2","stages":[{"kind":"defeat","target_id":"p3","if_target_lost":"orphan"}]}"#;
    let q_off = QuestRecord {
        id: "q_off_dead".into(),
        fields: serde_json::from_str(qj)?,
    };
    w.db.quests.insert("q_off_dead".into(), q_off);
    w.kill(2, None)?;
    assert!(w.rec(4801).withdrawn_ids.contains(&"q_off_dead".to_owned()));
    // P3-05: trigger_stage_event materializes authored template; on_event_resolved checks place.
    let lib = TemplateLibrary::from_game_data(gd());
    let ev_id = lib.events.keys().next().cloned().unwrap_or_default();
    let mut se = stg("event", 0, "");
    (se.event_id, se.place_id) = (ev_id.clone(), "l1".into());
    let o_ev = w.mk("qt_p3_05", "errand", "board", vec![se], 6)?;
    w.acc(&o_ev);
    let trig = trigger_stage_event(&mut w.db, w.p[0], &o_ev.id, 4800);
    let tid_ev = trig
        .pending_event
        .as_ref()
        .and_then(|v| v.get("template_id")?.as_str());
    assert_eq!(tid_ev, Some(ev_id.as_str()));
    w.mv(0, 2);
    assert!(
        on_event_resolved_with_story(&mut w.db, w.p[0], Some(&o_ev.id), Some(&ev_id)).is_empty()
    );
    w.mv(0, 1);
    let res = on_event_resolved_with_story(&mut w.db, w.p[0], Some(&o_ev.id), Some(&ev_id));
    assert!(res.contains(&o_ev.id));
    Ok(())
}

#[test]
fn rc15_4b_interaction_p2_p3_sweep() -> Res {
    let mut w = Fix::new()?;
    // P2-05: repay synchronously clears tie.debt -> 2nd same-season repay refuses.
    let d = json!({"debtor": "p1", "creditor": "p2", "s": 3000, "set": 4800});
    let tid = w.tie(1, "p2", None, Some(d))?;
    assert!(w.iv(1, "repay", 4800, None).ok);
    assert!(w.db.ties.get(tid).and_then(|t| t.debt.as_ref()).is_none());
    assert_eq!(w.iv(1, "repay", 4800, None).reason, "no_open_obligation");
    // P2-06 + P3-07: pending event blocks timed verbs; k_ch scales +att; clan_ripple; tempt soft +15.
    let pe: OrdMap<String, Value> = serde_json::from_str(r#"{"template_id":"ev_p"}"#)?;
    w.db.world.extras.insert("pending_event".into(), pe);
    assert_eq!(
        w.iv(1, "spar", 4800, None).reason,
        "pending_event_blocks_timed_verb"
    );
    w.db.world.extras.shift_remove("pending_event");
    let m1 = w.pm(0)?;
    m1.thien_phu = Some(serde_json::from_str(r#"{"mi_luc":20}"#)?);
    m1.traits.push(json!("demonic_path"));
    let m2 = w.pm(1)?;
    (m2.clan_id, m2.attitude) = (Some("tran".into()), Some(json!(40)));
    w.pm(3)?.clan_id = Some("tran".into());
    let p4_att0 = w
        .p(3)?
        .attitude
        .as_ref()
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let t_out = w.iv(1, "tempt", 4800, None);
    let p4_att1 = w
        .p(3)?
        .attitude
        .as_ref()
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert!(t_out.ok && t_out.attitude_delta == 7 && p4_att1 > p4_att0);
    let ops =
        w.db.world
            .w_tie_queue
            .as_ref()
            .and_then(|m| m.get("queue")?.as_array());
    assert!(ops.is_some_and(|a| {
        a.iter()
            .any(|o| o.get("payload").unwrap_or(o).get("delta") == Some(&json!(15)))
    }));
    // P2-07: copy_manual respects 0-indexed def.tier == 0 even for realm-3 NPC.
    let m3 = w.pm(2)?;
    (m3.realm_index, m3.attitude) = (3, Some(json!(85)));
    let tr: PersonTechRecord =
        serde_json::from_str(r#"{"id":"custom_t0","def":{"name":"Zero","tier":0}}"#)?;
    m3.techniques.insert("custom_t0".into(), tr);
    assert!(w.iv(2, "teach", 4800, Some("manual:custom_t0")).ok);
    let has_t0 =
        w.db.items_by_owner("p1")
            .iter()
            .filter_map(|&id| w.db.items.get(id))
            .any(|i| i.tech_id.as_deref() == Some("custom_t0") && i.tier == Some(0));
    assert!(has_t0);
    // P2-08: pull_unseen_news matches ev.data["sect_id"].
    let ev77: EventRecord = serde_json::from_str(
        r#"{"id":"e77","year":1200,"news":false,"text":"Thanh Vân Tông opens secret scripture hall.","data":{"sect_id":"s1"}}"#,
    )?;
    w.db.upsert_event(EventId::from_u32(77).ok_or("e77")?, ev77);
    w.pm(1)?.traits.push(json!("chronicler"));
    let news = w.iv(1, "news", 4801, None);
    assert!(
        news.ok
            && news
                .line
                .is_some_and(|l| l.text_en.contains("secret scripture hall"))
    );
    Ok(())
}
