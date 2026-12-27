//! Wave 16 Sub-Lane `4B` regression tests (`sim-story` Quests, Interaction, Agency,
//! Evergreen & Succession — all 1 P0, 15 P1, upgraded `[P1-Impact]` `RC16-4B-P3-02`,
//! and P2/P3 invariants + contracts `IC-W16-M2-03/04/05/07/10`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestRecord, RegionRecord, SectRecord, ThienPhuRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::agency::{
    DynamicAgesConfig, MilestoneResult, NpcArcEngine, SeasonStatsInput,
    collect_season_stats_and_ht_falls, dao_lineages,
    dynamic_ages::{
        EraScoreInput, RuinFormSpec, avg_market_price_idx,
        compute_coalition_friction_with_war_mult, evaluate_era_scores, form_ruin_with_cfg,
        resolve_ruin_delve,
    },
    milestones::{MILESTONE_CLAIM_OWNER, step_milestones_for},
    tick_annual_spring,
};
use sim_story::events::stories::TemplateLibrary;
use sim_story::evergreen::{
    OPEN_TOURNAMENT_META_KEY, record_defense_bounty_completed,
    resolve_player_tournament_challenge_with_claims, tick_s8_evergreen,
};
use sim_story::interaction::{
    HaggleQuoteReq, InteractMeta, haggle_quote, interact_npc_with_gd, is_npc_haggled_this_season,
    resolve_su_do_seniority,
};
use sim_story::quests::{
    QuestOffer, QuestStageMeta, abandon_quest, accept_quest, advance_quest_stage, ask_work,
    check_quest_deadlines, deliver_quest, mark_quest_stage_progress,
};
use sim_story::succession::{
    inherit_abode, settle_abode_reattune, settle_heir_estate, try_settle_heir_estate_ex,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

trait MustExt<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> MustExt<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.into())
    }
}
impl<T, E: std::error::Error + 'static> MustExt<T> for Result<T, E> {
    fn must(self, _msg: &str) -> Res<T> {
        self.map_err(Into::into)
    }
}

fn gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default();
        let _ = TemplateLibrary::from_game_data(&gd);
        gd
    })
}

fn pid(n: u32) -> Res<PersonId> {
    PersonId::from_u32(n).must("pid")
}
fn plid(n: u32) -> Res<PlaceId> {
    PlaceId::from_u32(n).must("plid")
}
fn sid(n: u32) -> Res<SectId> {
    SectId::from_u32(n).must("sid")
}
fn rid(n: u32) -> Res<RegionId> {
    RegionId::from_u32(n).must("rid")
}
fn iid(n: u32) -> Res<ItemId> {
    ItemId::from_u32(n).must("iid")
}
fn eid(n: u32) -> Res<EventId> {
    EventId::from_u32(n).must("eid")
}

fn mk_person(
    id: &str,
    name: &str,
    realm: i64,
    sect: Option<&str>,
    loc: Option<&str>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: name.to_owned(),
        alive: true,
        age: 26.0,
        realm_index: realm,
        stage: 1,
        level: 10 + realm * 10,
        vitality: 1.0,
        sect_id: sect.map(str::to_owned),
        location_id: loc.map(str::to_owned),
        attitude: Some(json!(10.0)),
        met_player: Some(true),
        ..PersonRecord::default()
    }
}

fn att_of(db: &WorldDb, p: PersonId) -> f64 {
    db.people
        .get(p)
        .and_then(|rec| rec.attitude.as_ref())
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

fn put_quest(db: &mut WorldDb, qid: &str, mut fields: OrdMap<String, Value>) {
    fields.insert("id".to_owned(), json!(qid));
    db.quests.insert(
        qid.to_owned(),
        QuestRecord {
            id: qid.to_owned(),
            fields,
        },
    );
}

type BaseWorld = (WorldDb, [PersonId; 4], [SectId; 2], [PlaceId; 2]);

fn base_world() -> Res<BaseWorld> {
    let mut db = WorldDb::new();
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let l1 = plid(1)?;
    let l2 = plid(2)?;
    let r1 = rid(1)?;
    let v1 = ProvinceId::from_u32(1).must("v1")?;
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned(), "l2".to_owned()],
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Đông Hải Phủ".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned(), "l2".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Vân Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("chinh".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            regions: vec!["r1".to_owned()],
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Huyết Sát Môn".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("ma".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l2".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Thành".to_owned(),
            kind: Some("sect".to_owned()),
            place_type: Some("sect".to_owned()),
            region_id: Some("r1".to_owned()),
            sect_id: Some("s1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bạch Hạc Thị".to_owned(),
            kind: Some("market".to_owned()),
            place_type: Some("market".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    let mut mk1 = OrdMap::new();
    mk1.insert("id".to_owned(), json!("mk:s1"));
    mk1.insert("sect_id".to_owned(), json!("s1"));
    mk1.insert("regions".to_owned(), json!(["r1"]));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk1,
        },
    );

    let ps = [pid(1)?, pid(2)?, pid(3)?, pid(4)?];
    let mut p1 = mk_person("p1", "Lâm Phàm", 1, Some("s1"), Some("l1"));
    p1.is_player = true;
    db.upsert_person(ps[0], p1);
    db.upsert_person(
        ps[1],
        mk_person("p2", "Trần Trưởng Lão", 2, Some("s1"), Some("l1")),
    );
    db.upsert_person(
        ps[2],
        mk_person("p3", "Lý Kẻ Địch", 1, Some("s2"), Some("l2")),
    );
    db.upsert_person(ps[3], mk_person("p4", "Tống Tán Tu", 1, None, Some("l1")));

    db.ledger.set_player_id_raw(Some(ps[0]));
    db.ledger.seed_balance(&Holder::Player, 5000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 80_000.0);
    db.ledger.seed_balance(&Holder::Npc(ps[1]), 2000.0);
    db.ledger.seed_balance(&Holder::Npc(ps[2]), 800.0);
    db.ledger.seed_balance(&Holder::Npc(ps[3]), 400.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 40_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 40_000.0);
    db.ledger.begin_season(&ps, &[s1, s2]);
    let mut ck = OrdMap::new();
    ck.insert("year".to_owned(), json!(1200));
    ck.insert("season_i".to_owned(), json!(0));
    ck.insert("season".to_owned(), json!(4800));
    db.world.w_clock = Some(ck);
    Ok((db, ps, [s1, s2], [l1, l2]))
}

#[test]
fn rc16_4b_p0_01_succeed_life_whole_stones_and_zero_dead_purse() -> Res {
    let (mut db, ps, [s1, _], _) = base_world()?;
    let (old_pid, new_pid) = (ps[0], ps[1]);
    // Seed fractional balances on BOTH outgoing player and promoted heir.
    db.ledger.seed_balance(&Holder::Player, 100.75);
    db.ledger.seed_balance(&Holder::Npc(new_pid), 50.60);
    if let Some(p) = db.people.get_mut(old_pid) {
        p.alive = false;
    }
    let total_before = db.ledger.balance(&Holder::Player)
        + db.ledger.balance(&Holder::Npc(new_pid))
        + db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())))
        + db.ledger.balance(&Holder::Sect(s1));

    let res = try_settle_heir_estate_ex(&mut db, old_pid, new_pid, false)
        .must("try_settle_heir_estate_ex")?;

    assert!(res.switch_error.is_none());
    assert_eq!(db.ledger.player_id(), Some(new_pid));
    let new_player_bal = db.ledger.balance(&Holder::Player);
    assert!(
        (new_player_bal - new_player_bal.trunc()).abs() < 1e-9,
        "promoted player balance must be exact whole stones, got {new_player_bal}"
    );
    assert!(
        db.ledger.balance(&Holder::Npc(old_pid)).abs() < 1e-9,
        "dead predecessor NPC purse must be zeroed"
    );
    let total_after = db.ledger.balance(&Holder::Player)
        + db.ledger.balance(&Holder::Npc(old_pid))
        + db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())))
        + db.ledger.balance(&Holder::Sect(s1));
    assert!(
        (total_after - total_before).abs() < 1e-6,
        "money must be strictly conserved: before={total_before}, after={total_after}"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_01_planted_breakthrough_herb_excluded_from_heir_inheritance() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (old_pid, new_pid) = (ps[0], ps[1]);
    if let Some(p) = db.people.get_mut(old_pid) {
        p.alive = false;
        p.abode_grade = Some(2);
        p.home_id = Some("l1".to_owned());
    }
    assert_eq!(inherit_abode(&mut db, old_pid, new_pid), 1);
    let i_reg = iid(10)?;
    let reg_herb = ItemRecord {
        id: "i10".to_owned(),
        owner_id: Some("p1".to_owned()),
        kind: Some("herb".to_owned()),
        template_id: Some("thanh_tam_thao".to_owned()),
        name: Some("Linh Thảo Thường".to_owned()),
        rarity: Some(2),
        plot: Some(json!(0)),
        ..ItemRecord::default()
    };
    db.upsert_item(i_reg, reg_herb);

    let i_bt = iid(11)?;
    let bt_herb = ItemRecord {
        id: "i11".to_owned(),
        owner_id: Some("p1".to_owned()),
        kind: Some("herb".to_owned()),
        template_id: Some("hoang_tinh_sam".to_owned()),
        name: Some("Hoàng Tinh Sâm".to_owned()),
        rarity: Some(3),
        plot: Some(json!(1)),
        ..ItemRecord::default()
    };
    db.upsert_item(i_bt, bt_herb);

    let res = settle_heir_estate(&mut db, old_pid, new_pid);
    assert_eq!(
        db.items.get(i_reg).and_then(|i| i.owner_id.as_deref()),
        Some("p2"),
        "regular planted herb must inherit with the abode"
    );
    let bt_after = db.items.get(i_bt).must("bt herb")?;
    assert_ne!(
        bt_after.owner_id.as_deref(),
        Some("p2"),
        "planted breakthrough herb must NEVER transfer to heir"
    );
    assert!(res.excluded_count >= 1);
    // `RC16-4B-P2-10`: un-inherited non-bound item moves to death place, lost=true, no destroyed_year.
    assert_eq!(bt_after.owner_id.as_deref(), Some("l1"));
    assert_eq!(bt_after.lost, Some(true));
    assert!(bt_after.lost_since.is_none());
    assert!(!bt_after.extras.contains_key("destroyed_year"));
    Ok(())
}

#[test]
fn rc16_4b_p1_02_inherit_abode_restores_owner_key_claimed_state_and_layer1_works() -> Res {
    let (mut db, ps, _, [l1, _]) = base_world()?;
    let (old_pid, new_pid) = (ps[0], ps[1]);
    if let Some(pl) = db.places.get_mut(l1) {
        pl.owner_key = Some(json!("p1"));
        pl.qi = Some(json!({
            "abode": { "owner_id": "p1", "grade": 2, "state": "abandoned", "works": ["beast_pen"] },
            "layer1": {
                "p1": { "works": ["spirit_field", "beast_pen"], "left": true }
            }
        }));
    }
    if let Some(p) = db.people.get_mut(old_pid) {
        p.alive = false;
        p.abode_grade = Some(2);
        p.home_id = Some("l1".to_owned());
        p.insect_colonies = Some(json!([
            { "id": "col1", "species_id": "kim_trung_a", "tier": 1, "size": 40, "count": 40 },
            { "id": "col2", "species_id": "kim_trung_b", "tier": 1, "size": 40, "count": 40 },
            { "id": "col3", "species_id": "kim_trung_c", "tier": 1, "size": 40, "count": 40 }
        ]));
    }
    if let Some(h) = db.people.get_mut(new_pid) {
        // `RC16-4B-P2-11` (`IC-W16-M2-03`): typed `capabilities` Cap #16 + `abode_works` Array.
        h.capabilities = Some(json!([16]));
        h.extras
            .insert("abode_works".to_owned(), json!(["beast_pen"]));
        // `RC16-4B-P2-09`: `than_hon = 80.0` + Cap #16 -> `1 + floor(80/40) + 2 = 5` slots.
        h.thien_phu = Some(ThienPhuRecord {
            than_hon: 80.0,
            ..ThienPhuRecord::default()
        });
    }
    assert_eq!(inherit_abode(&mut db, old_pid, new_pid), 1);
    let pl = db.places.get(l1).must("l1")?;
    assert_eq!(pl.owner_key.as_ref().and_then(Value::as_str), Some("p2"));
    let qi = pl.qi.as_ref().must("qi")?;
    assert_eq!(qi["abode"]["state"], json!("claimed"));
    assert!(qi["layer1"].get("p1").is_none());
    let l1_p2 = qi["layer1"].get("p2").must("layer1[p2]")?;
    assert!(l1_p2.get("left").is_none());
    assert_eq!(l1_p2["works"], json!(["spirit_field", "beast_pen"]));

    // `IC-W16-M2-03` (`RC16-4B-P2-11`): exported `settle_abode_reattune` clears reattune seasons.
    let mut cleared = false;
    for _ in 0..8 {
        if settle_abode_reattune(&mut db, new_pid) {
            cleared = true;
            break;
        }
    }
    assert!(cleared, "settle_abode_reattune must settle inherited abode");

    // Verify `inherit_insect_colonies` recognizes typed Cap #16 + Array `abode_works` (cap >= 3).
    let _ = settle_heir_estate(&mut db, old_pid, new_pid);
    let heir_cols = db
        .people
        .get(new_pid)
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert!(
        heir_cols >= 3,
        "typed Cap #16 + Array abode_works must inherit all 3 colonies (got {heir_cols})"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_03_ascension_escrow_clears_and_never_steals_third_party_items() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let (old_pid, new_pid, third_pid) = (ps[0], ps[1], ps[2]);
    if let Some(p) = db.people.get_mut(old_pid) {
        p.alive = false;
    }
    let i_own = iid(20)?;
    let i_other = iid(21)?;
    db.upsert_item(
        i_own,
        ItemRecord {
            id: "i20".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Linh Kiếm Cũ".to_owned()),
            rarity: Some(3),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i_other,
        ItemRecord {
            id: "i21".to_owned(),
            owner_id: Some("p3".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Bảo Vật Người Ngoài".to_owned()),
            rarity: Some(4),
            ..ItemRecord::default()
        },
    );
    let mut esc = OrdMap::new();
    esc.insert("ascension_heirlooms".to_owned(), json!(["i20", "i21"]));
    db.world
        .extras
        .insert("w_succession_escrow".to_owned(), esc);

    let _ = settle_heir_estate(&mut db, old_pid, new_pid);
    assert_eq!(
        db.items.get(i_own).and_then(|i| i.owner_id.as_deref()),
        Some("p2"),
        "old_pid's escrowed item must transfer to heir"
    );
    assert_eq!(
        db.items.get(i_other).and_then(|i| i.owner_id.as_deref()),
        Some(third_pid.to_string().as_str()),
        "third-party item in escrow must NEVER be stolen"
    );
    let escrow_empty = db
        .world
        .extras
        .get("w_succession_escrow")
        .and_then(|m| m.get("ascension_heirlooms"))
        .and_then(Value::as_array)
        .is_none_or(Vec::is_empty);
    assert!(
        escrow_empty,
        "w_succession_escrow must clear after settlement"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_04_abandon_active_quest_uses_16_season_failed_cooldown() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (p1, p2) = (ps[0], ps[1]);
    let abs_season = 4800_i64;

    let mut f1 = OrdMap::new();
    f1.insert("template_id".to_owned(), json!("q_tpl_active"));
    f1.insert("issuer_id".to_owned(), json!("p2"));
    f1.insert("player_id".to_owned(), json!("p1"));
    f1.insert("status".to_owned(), json!("active"));
    put_quest(&mut db, "q1", f1);
    let r1 = abandon_quest(&mut db, p1, "q1");
    assert!(r1.ok);
    let cd_active = db
        .world
        .extras
        .get("w_quest_meta")
        .and_then(|m| m.get("cd:p2:q_tpl_active"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(
        cd_active,
        abs_season + 16,
        "abandoning an active quest must stamp reoffer_cooldown_failed (16 seasons)"
    );

    let mut f2 = OrdMap::new();
    f2.insert("template_id".to_owned(), json!("q_tpl_offered"));
    f2.insert("issuer_id".to_owned(), json!("p2"));
    f2.insert("player_id".to_owned(), json!("p1"));
    f2.insert("status".to_owned(), json!("offered"));
    put_quest(&mut db, "q2", f2);
    let r2 = abandon_quest(&mut db, p1, "q2");
    assert!(r2.ok);
    let cd_offer = db
        .world
        .extras
        .get("w_quest_meta")
        .and_then(|m| m.get("cd:p2:q_tpl_offered"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(
        cd_offer,
        abs_season + 8,
        "abandoning an offered quest must stamp reoffer_cooldown_default (8 seasons)"
    );
    let _ = p2;
    Ok(())
}

#[test]
fn rc16_4b_p1_05_deliver_quest_skips_skipped_stages_unifies_orphan_and_runs_lapsed() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (p1, p2) = (ps[0], ps[1]);

    // (a) Stage 0 skipped, Stage 1 completed -> Stage 0 must NOT be paid.
    let mut f1 = OrdMap::new();
    f1.insert("status".to_owned(), json!("active"));
    f1.insert("issuer_id".to_owned(), json!("p2"));
    f1.insert("player_id".to_owned(), json!("p1"));
    f1.insert("place_id".to_owned(), json!("l1"));
    f1.insert("stage".to_owned(), json!(2));
    f1.insert("total_stages".to_owned(), json!(2));
    f1.insert("skipped_stages".to_owned(), json!([0]));
    f1.insert("paid_stages".to_owned(), json!([]));
    f1.insert(
        "stages".to_owned(),
        json!([
            {
                "kind": "arrive",
                "place_id": "l1",
                "done": true,
                "rewards": [{ "type": "linh_thach", "amount": 70.0 }]
            },
            {
                "kind": "deliver",
                "place_id": "l1",
                "target_id": "p2",
                "done": true,
                "rewards": [{ "type": "linh_thach", "amount": 30.0 }]
            }
        ]),
    );
    f1.insert("deadline_season".to_owned(), json!(4820));
    put_quest(&mut db, "q10", f1);
    let bal_before = db.ledger.balance(&Holder::Player);
    let r1 = deliver_quest(&mut db, p1, "q10", 4805);
    assert!(r1.ok);
    let delta1 = db.ledger.balance(&Holder::Player) - bal_before;
    assert!(
        (delta1 - 30.0).abs() < 1e-6,
        "skipped stage 0 must NOT be paid (expected 30.0, got {delta1})"
    );

    // (b) Orphaned quest with stage_pays=[40, 60] and paid_stages=[0] -> Rule 10 pays 0.5 * 60 = 30.
    let mut f2 = OrdMap::new();
    f2.insert("status".to_owned(), json!("orphaned"));
    f2.insert("issuer_id".to_owned(), json!("p2"));
    f2.insert("player_id".to_owned(), json!("p1"));
    f2.insert("stage".to_owned(), json!(2));
    f2.insert("total_stages".to_owned(), json!(2));
    f2.insert("stage_pays".to_owned(), json!([40.0, 60.0]));
    f2.insert("paid_stages".to_owned(), json!([0]));
    f2.insert("skipped_stages".to_owned(), json!([]));
    f2.insert("reward_stones".to_owned(), json!(100.0));
    put_quest(&mut db, "q11", f2);
    let bal_before2 = db.ledger.balance(&Holder::Player);
    let r2 = deliver_quest(&mut db, p1, "q11", 4805);
    assert!(r2.ok);
    let delta2 = db.ledger.balance(&Holder::Player) - bal_before2;
    assert!(
        (delta2 - 30.0).abs() < 1e-6,
        "orphaned deliver must pay Rule 10 50% of unpaid stage sum (30.0), got {delta2}"
    );

    // (c) Overdue non-orphaned quest invokes `lapsed` outcomes on offerer.
    let att_before = att_of(&db, p2);
    let mut f3 = OrdMap::new();
    f3.insert("status".to_owned(), json!("active"));
    f3.insert("issuer_id".to_owned(), json!("p2"));
    f3.insert("player_id".to_owned(), json!("p1"));
    f3.insert("deadline_season".to_owned(), json!(4801));
    f3.insert(
        "outcomes".to_owned(),
        json!([
            { "on": "lapsed", "role": "offerer", "effect": "attitude", "amount": -12.0 }
        ]),
    );
    put_quest(&mut db, "q12", f3);
    let r3 = deliver_quest(&mut db, p1, "q12", 4805);
    assert!(!r3.ok);
    assert_eq!(r3.reason, "quest_expired");
    let att_after = att_of(&db, p2);
    assert!(
        att_after < att_before,
        "overdue deliver_quest must apply lapsed outcomes (before={att_before}, after={att_after})"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_06_defeat_hold_requires_formula_b_power_ratio() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (p1, p3) = (ps[0], ps[2]);

    // (a) Equal realm (ratio == 1.0 > 0.35 for ordinary) -> holds deadline by +1.
    let mut feq = OrdMap::new();
    feq.insert("status".to_owned(), json!("active"));
    feq.insert("tier".to_owned(), json!("ordinary"));
    feq.insert("player_id".to_owned(), json!("p1"));
    feq.insert("issuer_id".to_owned(), json!("p2"));
    feq.insert("current_stage".to_owned(), json!(0));
    feq.insert("deadline_season".to_owned(), json!(4805));
    feq.insert(
        "stages".to_owned(),
        json!([{ "kind": "defeat", "target_id": "p3", "done": false }]),
    );
    put_quest(&mut db, "q20", feq);
    let _ = check_quest_deadlines(&mut db, 4805);
    let eq_rec = db.quests.get("q20").must("q20")?;
    assert_eq!(
        eq_rec.fields.get("status").and_then(Value::as_str),
        Some("active"),
        "equal-power defeat stage must hold instead of lapsing"
    );
    assert_eq!(
        eq_rec.fields.get("deadline_season").and_then(Value::as_i64),
        Some(4806)
    );

    // (b) Overwhelmingly weak adversary (Realm 4 player vs Realm 0 enemy -> ratio <= 0.35) -> NO hold!
    if let Some(p) = db.people.get_mut(p1) {
        p.realm_index = 4;
        p.level = 50;
    }
    if let Some(e) = db.people.get_mut(p3) {
        e.realm_index = 0;
        e.level = 1;
    }
    let mut fwk = OrdMap::new();
    fwk.insert("status".to_owned(), json!("active"));
    fwk.insert("tier".to_owned(), json!("ordinary"));
    fwk.insert("player_id".to_owned(), json!("p1"));
    fwk.insert("issuer_id".to_owned(), json!("p2"));
    fwk.insert("current_stage".to_owned(), json!(0));
    fwk.insert("deadline_season".to_owned(), json!(4805));
    fwk.insert(
        "stages".to_owned(),
        json!([{ "kind": "defeat", "target_id": "p3", "done": false }]),
    );
    put_quest(&mut db, "q21", fwk);
    let _ = check_quest_deadlines(&mut db, 4805);
    let wk_rec = db.quests.get("q21").must("q21")?;
    assert_eq!(
        wk_rec.fields.get("defeat_opened").and_then(|v| v.get("0")),
        Some(&json!(true)),
        "weak adversary (ratio <= fight_ratio_max) must mark defeat_opened instead of holding"
    );
    assert_eq!(
        wk_rec.fields.get("status").and_then(Value::as_str),
        Some("expired"),
        "weak adversary at deadline must expire without hold extension"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_07_su_do_seniority_reads_canonical_string_pin() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let (master, disciple) = (ps[0], ps[1]);
    if let Some(d) = db.people.get_mut(disciple) {
        d.master_id = None;
    }
    let tid = TieId::from_u32(1).must("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "su_do": "p1" })),
            ..TieRecord::default()
        },
    );
    let m_rec = db.people.get(master).must("master")?;
    let d_rec = db.people.get(disciple).must("disciple")?;
    assert_eq!(
        resolve_su_do_seniority(Some(&db), m_rec, Some(d_rec), "peer"),
        "senior"
    );
    assert_eq!(
        resolve_su_do_seniority(Some(&db), d_rec, Some(m_rec), "peer"),
        "junior"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_08_s83_never_seeds_arcs_or_resolves_milestones_for_dead_npcs() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let (p2, p3, p4) = (ps[1], ps[2], ps[3]);
    if let Some(p) = db.people.get_mut(p2) {
        p.alive = false;
        p.extras
            .insert("forced_arc_family".to_owned(), json!("blood_vendetta"));
        p.agent = Some(json!({
            "milestone": {
                "kind": "found_branch_clan",
                "primary": "founded_clan",
                "started_season": 4796,
                "finish_season": 4800,
                "is_sc": true
            }
        }));
    }
    if let Some(p) = db.people.get_mut(p3) {
        p.alive = false;
    }
    // `RC16-4B-P3-05`: invalid `forced_arc_family` on living p4 must be validated and cleared.
    if let Some(p) = db.people.get_mut(p4) {
        p.extras
            .insert("forced_arc_family".to_owned(), json!("not_a_real_family"));
    }

    let mut claims = ActorClaims::new();
    claims.upsert_from_db(p2, MILESTONE_CLAIM_OWNER, 4805);
    let mut ctx = mk_ctx(1200, 0, 42, Some(ps[0]));
    let mut engine = NpcArcEngine::new(20, 0.35);
    let arc_res = engine.tick_season(&mut db, &mut claims, &mut ctx);
    assert_eq!(
        arc_res.seeded, 0,
        "dead NPCs must never be seeded into arcs"
    );
    assert!(
        !db.people
            .get(p4)
            .must("p4")?
            .extras
            .contains_key("forced_arc_family"),
        "invalid forced_arc_family must be stripped immediately (RC16-4B-P3-05)"
    );

    let mut ms_res = MilestoneResult::default();
    step_milestones_for(&mut db, &[p2, p3], &ctx, &mut ms_res);
    assert_eq!(ms_res.resolved, 0, "dead NPC must not resolve milestone");
    assert_eq!(ms_res.started, 0, "dead NPC must not start milestone");
    Ok(())
}

#[test]
fn rc16_4b_p1_09_arc_renewal_preserves_other_subsystem_claims() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let pa = ps[1];
    let mut w_arcs = OrdMap::new();
    w_arcs.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_existing",
            "family": "prodigy_rivalry",
            "variant_id": "prodigy_rivalry_v1",
            "state": "STAGE_ACTIVE",
            "roles": { "lead_a": "p2", "lead_b": "p3" },
            "stage": 2,
            "stage_entered_season": 4799,
            "next_eligible_season": 4805
        }]),
    );
    w_arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p2": { "owner": "evergreen", "ref_id": "evergreen_tour", "until_season": 4810 }
        }),
    );
    db.world.w_npc_arcs = Some(w_arcs);

    let mut claims = ActorClaims::new();
    claims.upsert_from_db(pa, "evergreen_tour", 4810);
    let mut ctx = mk_ctx(1200, 0, 77, Some(ps[0]));
    let mut engine = NpcArcEngine::new(10, 0.35);
    let _ = engine.tick_season(&mut db, &mut claims, &mut ctx);

    assert_eq!(
        claims.owner_of_at(pa, ctx.abs_season),
        Some("evergreen_tour"),
        "in-memory evergreen claim must NOT be overwritten by arc renewal"
    );
    let persisted = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(|ac| ac.get("p2"))
        .must("persisted p2 claim")?;
    assert_eq!(persisted["owner"], json!("evergreen"));
    assert_eq!(persisted["ref_id"], json!("evergreen_tour"));
    Ok(())
}

#[test]
fn rc16_4b_p1_10_gp_demotion_transfers_regions_detaches_market_and_archives_wars() -> Res {
    let (mut db, ps, [s1, s2], _) = base_world()?;
    let r2 = rid(2)?;
    let r3 = rid(3)?;
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            name: "Tây Mạc".to_owned(),
            holder: Some(json!("s2")),
            places: vec!["l2".to_owned()],
            ..RegionRecord::default()
        },
    );
    db.regions.insert_with_id(
        r3,
        RegionRecord {
            id: "r3".to_owned(),
            name: "Nam Cương".to_owned(),
            holder: Some(json!("s2")),
            ..RegionRecord::default()
        },
    );
    if let Some(s) = db.sects.get_mut(s1) {
        s.relation = Some(json!({ "s2": "war" }));
        s.wars = Some(json!(["s2"]));
    }
    if let Some(s) = db.sects.get_mut(s2) {
        s.regions = vec!["r2".to_owned(), "r3".to_owned()];
        s.relation = Some(json!({ "s1": "war" }));
        s.wars = Some(json!(["s1"]));
    }
    // Seed 6 strong Great Sects (s1 + s3..s7) so s2 sits below rank 6 with score < 0.45 * lowest_gp.
    for i in 10..20_u32 {
        db.upsert_person(
            pid(i)?,
            mk_person(&format!("p{i}"), "Cao Thủ S1", 4, Some("s1"), Some("l1")),
        );
    }
    for gs in 3..=7_u32 {
        let gsid = sid(gs)?;
        let gsk = format!("s{gs}");
        db.sects.insert_with_id(
            gsid,
            SectRecord {
                id: gsk.clone(),
                name: format!("Đại Tông {gs}"),
                status: Some("active".to_owned()),
                kind: Some("great".to_owned()),
                alignment: Some("chinh".to_owned()),
                ..SectRecord::default()
            },
        );
        for m in 0..4_u32 {
            let mpid = pid(100 + gs * 10 + m)?;
            db.upsert_person(
                mpid,
                mk_person(
                    &format!("p{}", 100 + gs * 10 + m),
                    "Trưởng Lão",
                    4,
                    Some(&gsk),
                    Some("l1"),
                ),
            );
        }
    }
    if let Some(p) = db.people.get_mut(ps[2]) {
        p.realm_index = 0;
    }
    let mut mk2 = OrdMap::new();
    mk2.insert("id".to_owned(), json!("mk:s2"));
    mk2.insert("sect_id".to_owned(), json!("s2"));
    mk2.insert("regions".to_owned(), json!(["r2", "r3"]));
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mk2,
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 500.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s2".to_owned())), 200.0);
    let pool1_before = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));

    let mut w_wars = OrdMap::new();
    w_wars.insert(
        "wars".to_owned(),
        json!([
            { "id": "w1", "a": "s1", "d": "s2", "goal": "region", "start_year": 1201 },
            { "id": "w2", "a": "s2", "d": "s1", "goal": "hegemon", "start_year": 1202 }
        ]),
    );
    db.world.w_wars = Some(w_wars);

    let cfg = DynamicAgesConfig::default();
    let mut wl = OrdMap::new();
    wl.insert(
        "great_powers".to_owned(),
        json!({
            "streaks": { "s2": { "promote": 0, "demote": cfg.demote_sustain_years - 1 } }
        }),
    );
    db.world.w_world_ledgers = Some(wl);

    let out = tick_annual_spring(&mut db, 1205, 11, &cfg);
    assert!(out.demoted_sects.contains(&s2), "s2 must be demoted");
    let s2_rec = db.sects.get(s2).must("s2")?;
    assert_eq!(s2_rec.kind.as_deref(), Some("minor"));
    assert_eq!(s2_rec.lord_id.as_deref(), Some("s1"));
    assert!(s2_rec.regions.is_empty());
    assert_eq!(
        db.regions.get(r2).and_then(|r| r.holder.as_ref()),
        Some(&json!("s1"))
    );
    assert_eq!(
        db.regions.get(r3).and_then(|r| r.holder.as_ref()),
        Some(&json!("s1"))
    );
    assert!(
        !db.markets.contains_key("mk:s2"),
        "mk:s2 must be removed instead of leaving a ghost detached market (P0-1)"
    );
    let mk1_regs = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("regions"))
        .and_then(Value::as_array)
        .must("mk:s1 regions")?;
    assert!(
        mk1_regs.iter().any(|v| v.as_str() == Some("r2"))
            && mk1_regs.iter().any(|v| v.as_str() == Some("r3")),
        "mk:s1 must inherit demoted sect regions r2 and r3"
    );
    assert!(
        db.ledger
            .balance(&Holder::Pool(MarketKey("s2".to_owned())))
            .abs()
            < 1e-6
    );
    assert!(
        db.ledger
            .balance(&Holder::Stash(MarketKey("s2".to_owned())))
            .abs()
            < 1e-6
    );
    let pool1_after = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    assert!(
        ((pool1_after - pool1_before) - 700.0).abs() < 1e-6,
        "pool+stash (700.0) must sweep intact to s1 pool"
    );
    let active_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert_eq!(active_wars, 0, "w_wars must have 0 zombie wars touching s2");
    assert_eq!(
        db.sects
            .get(s1)
            .and_then(|s| s.relation.as_ref())
            .and_then(|r| r.get("s2")),
        Some(&json!("peace"))
    );
    let archived = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("wars"))
        .and_then(Value::as_array)
        .must("archived wars")?;
    assert_eq!(archived.len(), 2);
    assert!(
        archived
            .iter()
            .all(|w| w.get("outcome") == Some(&json!("sect_demoted")))
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_11_avg_market_price_idx_reads_classes_p() -> Res {
    let mut db = WorldDb::new();
    for (mk_id, detached, p1, p2) in [
        ("mk:s1", false, 1.4, 1.6),
        ("mk:s2", false, 1.4, 1.6),
        ("mk:s3", true, 0.5, 0.5),
    ] {
        let mut fields = OrdMap::new();
        fields.insert("detached".to_owned(), json!(detached));
        fields.insert(
            "classes".to_owned(),
            json!({ "herb1": { "p": p1 }, "ore1": { "p": p2 } }),
        );
        db.markets.insert(
            mk_id.to_owned(),
            MarketRecord {
                id: mk_id.to_owned(),
                fields,
            },
        );
    }
    let idx = avg_market_price_idx(&db);
    assert!(
        (idx - 1.5).abs() < 1e-9,
        "avg_market_price_idx must average classes[*].p across active markets (got {idx})"
    );
    let cfg = DynamicAgesConfig::default();
    let sc_hi = evaluate_era_scores(
        &EraScoreInput {
            avg_price_idx: idx,
            avg_qi_ratio: 1.0,
            living_ht: 4,
            ..EraScoreInput::default()
        },
        "",
        &cfg,
    );
    let sc_base = evaluate_era_scores(
        &EraScoreInput {
            avg_price_idx: 1.0,
            avg_qi_ratio: 1.0,
            living_ht: 4,
            ..EraScoreInput::default()
        },
        "",
        &cfg,
    );
    assert!(
        sc_hi.get("waning_qi").copied().unwrap_or(0.0)
            > sc_base.get("waning_qi").copied().unwrap_or(0.0),
        "inflated market price index must boost waning_qi score"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_12_s10b_forms_permanent_ruins_from_sect_fall_mega_battle_and_ht_fall() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let ht_pid = ps[1];
    if let Some(p) = db.people.get_mut(ht_pid) {
        p.realm_index = 4;
        p.alive = false;
        p.location_id = Some("l2".to_owned());
    }
    let mut st_rules = OrdMap::new();
    st_rules.insert("war_mult".to_owned(), json!(0.70));
    db.world.w_storyteller_rules = Some(st_rules);

    let e1 = eid(100)?;
    let e2 = eid(101)?;
    let e3 = eid(102)?;
    db.upsert_event(
        e1,
        EventRecord {
            id: "e100".to_owned(),
            year: 1210,
            season: 1,
            event_type: Some("sect_fallen".to_owned()),
            places: vec![json!("l1")],
            data: Some(json!({ "hq_place_id": "l1", "ruin_origin": "sect_fall" })),
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        e2,
        EventRecord {
            id: "e101".to_owned(),
            year: 1210,
            season: 1,
            event_type: Some("war_mega_battle".to_owned()),
            places: vec![json!("l2")],
            data: Some(json!({ "place_id": "l2", "casualties": 35 })),
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        e3,
        EventRecord {
            id: "e102".to_owned(),
            year: 1210,
            season: 1,
            event_type: Some("tick_death".to_owned()),
            people: vec![json!("p2")],
            places: vec![json!("l2")],
            ..EventRecord::default()
        },
    );

    let res = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1210,
            season: 1,
            births: 0,
            war_deaths: 35,
            agency_deaths: 0,
            season_event_ids: &[e1, e2, e3],
        },
    );
    assert!(res.event_ids.len() >= 3);
    let ruins = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .must("ruins array")?;
    let kinds: Vec<&str> = ruins
        .iter()
        .filter_map(|r| r.get("kind").and_then(Value::as_str))
        .collect();
    assert!(kinds.contains(&"sect_fall"), "missing sect_fall: {kinds:?}");
    assert!(
        kinds.contains(&"mega_battle"),
        "missing mega_battle: {kinds:?}"
    );
    assert!(kinds.contains(&"ht_fall"), "missing ht_fall: {kinds:?}");
    assert!(ruins.iter().all(|r| {
        r.get("stash_acct")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
    }));
    Ok(())
}

#[test]
fn rc16_4b_p1_13_dao_lineages_typed_fields_s10b_death_enroll_and_readonly_observer_cap() -> Res {
    let (mut db, ps, _, _) = base_world()?;
    let (founder, protege) = (ps[1], ps[3]);
    if let Some(p) = db.people.get_mut(founder) {
        p.agent = Some(json!({
            "milestone": {
                "kind": "take_protege",
                "primary": "took_protege",
                "started_season": 4796,
                "finish_season": 4800,
                "is_sc": true
            }
        }));
    }
    let ctx = mk_ctx(1200, 0, 99, Some(ps[0]));
    let mut ms_res = MilestoneResult::default();
    step_milestones_for(&mut db, &[founder], &ctx, &mut ms_res);
    assert_eq!(ms_res.resolved, 1);

    let f_rec = db.people.get(founder).must("founder")?;
    let lin_id = f_rec
        .su_mon_lineage_id
        .as_deref()
        .must("typed su_mon_lineage_id on founder")?
        .to_owned();
    assert!(
        !f_rec.extras.contains_key("su_mon_lineage_id"),
        "must not duplicate su_mon_lineage_id in extras"
    );
    let pr_rec = db.people.get(protege).must("protege")?;
    assert_eq!(
        pr_rec.su_mon_lineage_id.as_deref(),
        Some(lin_id.as_str()),
        "take_protege must enroll protege into su_mon lineage via enroll_member"
    );
    let _ = dao_lineages::add_renown(&mut db, &lin_id, 100.0);
    let bonus = dao_lineages::get_lineage_bonus(&db, db.people.get(protege).must("pr")?);
    assert!(
        bonus.cult_bonus > 0.0 && bonus.bt_bonus > 0.0,
        "get_lineage_bonus must read typed su_mon_lineage_id"
    );

    // (b) Kill founder and invoke S10b -> on_person_death automatically elects living protege as heir.
    if let Some(p) = db.people.get_mut(founder) {
        p.alive = false;
    }
    let ev_death = eid(200)?;
    db.upsert_event(
        ev_death,
        EventRecord {
            id: "e200".to_owned(),
            year: 1205,
            season: 0,
            event_type: Some("tick_death".to_owned()),
            people: vec![json!("p2")],
            ..EventRecord::default()
        },
    );
    let _ = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1205,
            season: 0,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[ev_death],
        },
    );
    let heir_after = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("dao_lineages"))
        .and_then(|m| m.get(&lin_id))
        .and_then(|x| x.get("heir_id"))
        .and_then(Value::as_str);
    assert_eq!(heir_after, Some("p4"));

    // (c) `IC-W16-M2-04`: `OBSERVER_READONLY` enforces identical cap eviction regardless of `observer_watched`.
    let build_cap_db = |watched: bool| -> Res<Vec<String>> {
        let mut d = WorldDb::new();
        let mut obs_st = OrdMap::new();
        obs_st.insert("session_mode".to_owned(), json!("OBSERVER_READONLY"));
        d.world.w_observer_state = Some(obs_st);
        for i in 1..=5_u32 {
            let id = pid(i)?;
            let mut pr = mk_person(&format!("p{i}"), &format!("Họ{i} Danh"), 1, None, None);
            pr.alive = false;
            if i == 1 && watched {
                pr.observer_watched = Some(true);
            }
            d.upsert_person(id, pr);
            let _ = dao_lineages::register_lineage(
                &mut d,
                &dao_lineages::RegisterLineageReq {
                    founder_id: id,
                    kind: dao_lineages::KIND_BLOOD,
                    lineage_name: "",
                    founded_year: 1200 + i as i32,
                    sect_id: "",
                    initial_points: 10.0,
                    emit_event: false,
                    season: 0,
                },
            );
        }
        let _ = dao_lineages::enforce_cap(&mut d, 3);
        let mut keys: Vec<String> = d
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("dao_lineages"))
            .and_then(Value::as_object)
            .map(|m| m.keys().cloned().collect())
            .unwrap_or_default();
        keys.sort();
        Ok(keys)
    };
    assert_eq!(
        build_cap_db(true)?,
        build_cap_db(false)?,
        "OBSERVER_READONLY must produce identical lineage cap eviction regardless of observer_watched"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_14_quest_artifact_and_above_cap_rewards_mint_real_stats() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let p1 = ps[0];

    let mut fa = OrdMap::new();
    fa.insert("status".to_owned(), json!("active"));
    fa.insert("kind".to_owned(), json!("legendary"));
    fa.insert("realm_index".to_owned(), json!(2));
    fa.insert("issuer_id".to_owned(), json!("p2"));
    fa.insert("player_id".to_owned(), json!("p1"));
    fa.insert("place_id".to_owned(), json!("l1"));
    fa.insert("stage".to_owned(), json!(1));
    fa.insert("total_stages".to_owned(), json!(1));
    fa.insert("deadline_season".to_owned(), json!(4820));
    fa.insert("has_rare_reward".to_owned(), json!(true));
    fa.insert(
        "rare_reward".to_owned(),
        json!({ "type": "above_cap_item", "kind": "artifact" }),
    );
    fa.insert(
        "stages".to_owned(),
        json!([{
            "kind": "deliver",
            "place_id": "l1",
            "target_id": "p2",
            "done": true,
            "rewards": [
                { "type": "linh_thach", "amount": 50.0 },
                { "type": "artifact", "value": 400.0 }
            ]
        }]),
    );
    put_quest(&mut db, "q30", fa);
    let r_art = deliver_quest(&mut db, p1, "q30", 4805);
    assert!(r_art.ok, "deliver art quest failed: {}", r_art.reason);
    let art_items: Vec<&ItemRecord> = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .filter(|it| it.kind.as_deref() == Some("artifact"))
        .collect();
    assert!(art_items.len() >= 2, "expected stage + above_cap artifacts");
    for it in &art_items {
        assert!(it.base.is_some(), "artifact must have base stats");
        let stat_sum = it.attack.unwrap_or(0.0) + it.defense.unwrap_or(0.0);
        assert!(stat_sum > 0.0, "artifact must have non-zero attack/defense");
        assert!(
            it.affixes
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty()),
            "artifact must carry rolled affixes"
        );
    }

    let mut fc = OrdMap::new();
    fc.insert("status".to_owned(), json!("active"));
    fc.insert("kind".to_owned(), json!("legendary"));
    fc.insert("realm_index".to_owned(), json!(2));
    fc.insert("issuer_id".to_owned(), json!("p2"));
    fc.insert("player_id".to_owned(), json!("p1"));
    fc.insert("place_id".to_owned(), json!("l1"));
    fc.insert("stage".to_owned(), json!(1));
    fc.insert("total_stages".to_owned(), json!(1));
    fc.insert("deadline_season".to_owned(), json!(4820));
    fc.insert("has_rare_reward".to_owned(), json!(true));
    fc.insert(
        "rare_reward".to_owned(),
        json!({ "type": "above_cap_item", "item_class": "cong_phap" }),
    );
    fc.insert(
        "stages".to_owned(),
        json!([{ "kind": "deliver", "place_id": "l1", "target_id": "p2", "done": true }]),
    );
    put_quest(&mut db, "q31", fc);
    let r_cp = deliver_quest(&mut db, p1, "q31", 4805);
    assert!(r_cp.ok);
    let cp_item = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.kind.as_deref() == Some("cong_phap"))
        .must("minted cong_phap manual")?;
    assert!(
        cp_item
            .template_id
            .as_deref()
            .is_some_and(|s| !s.is_empty()),
        "cong_phap must have real template_id"
    );
    assert!(
        cp_item.tech_id.as_deref().is_some_and(|s| !s.is_empty()),
        "cong_phap must have real tech_id"
    );
    Ok(())
}

#[test]
fn rc16_4b_p1_15_open_provoke_deducts_sect_seat_standing_and_emits_duel_payload() -> Res {
    let data = gd();
    let (mut db, ps, [s1, s2], _) = base_world()?;
    let (p1, p2, p3) = (ps[0], ps[1], ps[2]);
    let _ = sim_world::sects::members::change_standing(&mut db, s1, p1, 40.0, 0.0);
    let st_before_in = db
        .standing
        .get(&sim_world::sects::members::standing_key(s1, p1))
        .map_or(0.0, |r| r.standing);
    let att_before = att_of(&db, p2);
    let out_in = interact_npc_with_gd(
        &mut db,
        data,
        p1,
        p2,
        "provoke",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(out_in.ok, "provoke on sect seat failed: {}", out_in.reason);
    let st_after_in = db
        .standing
        .get(&sim_world::sects::members::standing_key(s1, p1))
        .map_or(0.0, |r| r.standing);
    assert!(
        ((st_after_in - st_before_in) - (-10.0)).abs() < 1e-6,
        "provoking on NPC's sect seat must deduct -10.0 standing (before={st_before_in}, after={st_after_in})"
    );
    let att_after = att_of(&db, p2);
    assert!(att_after <= att_before - 19.0);
    let flag_in = db
        .event_store
        .get_flag("flag:p1|open_provoke_p2")
        .map(|f| &f.value)
        .must("open_provoke flag")?;
    assert_eq!(flag_in["template"], json!("provoke_duel"));
    assert_eq!(flag_in["situation"], json!("foreseen"));
    assert_eq!(flag_in["mercy_choice"], json!(true));

    if let Some(p) = db.people.get_mut(p1) {
        p.location_id = Some("l2".to_owned());
    }
    let st2_before = db
        .standing
        .get(&sim_world::sects::members::standing_key(s2, p1))
        .map_or(0.0, |r| r.standing);
    let out_out = interact_npc_with_gd(
        &mut db,
        data,
        p1,
        p3,
        "provoke",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 1,
            abs_season: 4801,
            locale: "en",
        },
    );
    assert!(out_out.ok);
    let st2_after = db
        .standing
        .get(&sim_world::sects::members::standing_key(s2, p1))
        .map_or(0.0, |r| r.standing);
    assert!(
        (st2_after - st2_before).abs() < 1e-6,
        "provoking outside NPC's sect seat must NOT deduct sect standing"
    );
    Ok(())
}

#[test]
fn rc16_4b_p3_02_grand_auction_lots_have_real_stats_and_medallion_has_value_and_i18n() -> Res {
    let _ = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (p1, p2) = (ps[0], ps[1]);
    if let Some(p) = db.people.get_mut(p1) {
        p.realm_index = 4;
        p.level = 50;
    }
    if let Some(p) = db.people.get_mut(p2) {
        p.realm_index = 1;
        p.level = 10;
    }

    let mut wl = OrdMap::new();
    wl.insert(
        "forced_cycles".to_owned(),
        json!([{ "cycle_id": "grand_auction" }]),
    );
    db.world.w_world_ledgers = Some(wl);
    let mut claims = ActorClaims::new();
    let mut ctx = mk_ctx(1260, 0, 55, Some(p1));
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    let grand_items: Vec<&ItemRecord> = db
        .items
        .values()
        .filter(|it| it.extras.get("evergreen_grand_lot") == Some(&json!(true)))
        .collect();
    assert!(
        grand_items.len() >= 2,
        "expected >= 2 grand auction lots, got {}",
        grand_items.len()
    );
    let art = grand_items
        .iter()
        .find(|it| it.kind.as_deref() == Some("artifact"))
        .must("grand auction artifact")?;
    assert!(art.base.is_some());
    assert!(art.attack.unwrap_or(0.0) + art.defense.unwrap_or(0.0) > 0.0);
    assert!(
        art.affixes
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
    );
    let tr = grand_items
        .iter()
        .find(|it| it.kind.as_deref() == Some("treasure"))
        .must("grand auction treasure")?;
    assert!(tr.template_id.as_deref().is_some_and(|s| !s.is_empty()));

    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "sect_tournament" }]),
        );
    let mut ctx2 = mk_ctx(1261, 0, 56, Some(p1));
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx2);
    assert!(
        db.world
            .w_world_ledgers
            .as_ref()
            .is_some_and(|l| l.contains_key(OPEN_TOURNAMENT_META_KEY))
    );
    let ch = resolve_player_tournament_challenge_with_claims(
        &mut db,
        Some(&mut claims),
        p1,
        true,
        ctx2.abs_season,
    );
    assert!(ch.ok && ch.player_won, "expected player tournament win");
    let relic = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.extras.get("tournament_relic") == Some(&json!(true)))
        .must("champion relic")?;
    assert!(relic.value.unwrap_or(0.0) > 0.0);
    assert!(relic.name_key.is_some());
    assert!(relic.extras.contains_key("provenance_key"));
    assert!(relic.extras.contains_key("text_key"));
    Ok(())
}

#[test]
fn rc16_4b_p2_19_haggle_and_trade_boon_flag_and_quote_helper() -> Res {
    let data = gd();
    let (mut db, ps, _, _) = base_world()?;
    let (p1, p2) = (ps[0], ps[1]);
    let abs_s = 4800_i64;

    if let Some(p) = db.people.get_mut(p1) {
        p.traits = vec![json!("merchant_child")];
    }
    if let Some(p) = db.people.get_mut(p2) {
        p.attitude = Some(json!(80.0));
    }
    let out_h = interact_npc_with_gd(
        &mut db,
        data,
        p1,
        p2,
        "haggle",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: abs_s,
            locale: "en",
        },
    );
    assert!(out_h.ok, "haggle failed: {}", out_h.reason);
    let npc = db.people.get(p2).must("p2")?;
    assert!(is_npc_haggled_this_season(npc, abs_s));
    assert!(!is_npc_haggled_this_season(npc, abs_s + 1));

    let out_tr = interact_npc_with_gd(
        &mut db,
        data,
        p1,
        p2,
        "trade",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: abs_s,
            locale: "en",
        },
    );
    assert!(out_tr.ok);
    let tr_flag = db
        .event_store
        .get_flag("flag:p1|open_trade_p2")
        .map(|f| &f.value)
        .must("open_trade flag")?;
    assert_eq!(tr_flag["haggled"], json!(true));

    let q = haggle_quote(&HaggleQuoteReq {
        base_buy: 100,
        base_sell: 50,
        haggled: true,
        exempt: false,
        item_kind: "artifact",
        item_rarity: 1,
        median_rarity: 1.0,
        attitude: 80,
    })
    .must("haggle quote")?;
    assert!(q.buy < 100 && q.sell > 50 && q.sell < q.buy);
    Ok(())
}

#[test]
fn rc16_4b_p2_and_p3_targeted_invariants() -> Res {
    let data = gd();
    // (1) `RC16-4B-P3-03`: DynamicAgesConfig default sync (24.0 / 68).
    let dcfg = DynamicAgesConfig::default();
    assert!((dcfg.hegemon_overext_extra_friction - 24.0).abs() < 1e-9);
    assert_eq!(dcfg.hegemon_overext_friction_cap, 68);

    // (2) `RC16-4B-P2-04` (`no_incumbent`) & `RC16-4B-P2-12` (crisis monotonic expiry).
    let (mut db, ps, _, _) = base_world()?;
    let p1 = ps[0];
    let mut wl = OrdMap::new();
    wl.insert("open_tournament".to_owned(), json!(true));
    wl.insert(
        OPEN_TOURNAMENT_META_KEY.to_owned(),
        json!({
            "cycle_id": "t_empty",
            "host_sect_id": "s1",
            "place_id": "l1",
            "incumbent_id": "p999",
            "contender_ids": [],
            "expires_season": 4810
        }),
    );
    db.world.w_world_ledgers = Some(wl);
    let no_inc = resolve_player_tournament_challenge_with_claims(&mut db, None, p1, true, 4800);
    assert!(!no_inc.ok && no_inc.reason == "no_incumbent");

    let mut eg = OrdMap::new();
    eg.insert(
        "active_cycles".to_owned(),
        json!([
            { "kind": "beast_tide", "region_id": "r1", "expires_season": 4795 }
        ]),
    );
    db.world.extras.insert("w_evergreen_cycles".to_owned(), eg);
    let _ = record_defense_bounty_completed(&mut db, "r1", 4800);
    let exp_after = db
        .world
        .extras
        .get("w_evergreen_cycles")
        .and_then(|m| m.get("active_cycles"))
        .and_then(|a| a.get(0))
        .and_then(|c| c.get("expires_season"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(exp_after, 4795, "expired crisis must NOT be resurrected");

    // (3) `RC16-4B-P2-06` (fallen sect ask_work -> person) & `RC16-4B-P3-04` (per-stage target dead).
    if let Some(s) = db.sects.get_mut(sid(1)?) {
        s.status = Some("fallen".to_owned());
    }
    let offers = ask_work(&mut db, data, ps[1], ps[0], 5, 4800);
    assert!(offers.iter().all(|o| o.source != "sect"));

    let mut bad_offer = QuestOffer {
        template_id: "q_bad".to_owned(),
        issuer_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        deadline_season: 4820,
        ..QuestOffer::default()
    };
    bad_offer.stages.push(QuestStageMeta {
        kind: "defeat".to_owned(),
        target_id: "p999".to_owned(),
        if_target_lost: "fail".to_owned(),
        ..QuestStageMeta::default()
    });
    let acc = accept_quest(&mut db, ps[0], &bad_offer, 4800);
    assert!(!acc.ok && acc.reason == "target_dead");

    // (4) `RC16-4B-P2-05`: defeat knockout kills adversary immediately.
    let mut fk = OrdMap::new();
    fk.insert("status".to_owned(), json!("active"));
    fk.insert("player_id".to_owned(), json!("p1"));
    fk.insert("issuer_id".to_owned(), json!("p2"));
    fk.insert("target_id".to_owned(), json!("p3"));
    fk.insert("adversary_id".to_owned(), json!("p3"));
    fk.insert("stage".to_owned(), json!(0));
    fk.insert("total_stages".to_owned(), json!(2));
    fk.insert(
        "stages".to_owned(),
        json!([
            { "kind": "defeat", "target_id": "p3", "done": false },
            { "kind": "deliver", "target_id": "p2", "place_id": "l1", "done": false }
        ]),
    );
    fk.insert(
        "outcomes".to_owned(),
        json!([
            { "on": "completed", "role": "adversary", "effect": "death" }
        ]),
    );
    put_quest(&mut db, "q40", fk);
    mark_quest_stage_progress(&mut db, ps[0], "q40", 0);
    let adv = advance_quest_stage(&mut db, ps[0], "q40");
    assert!(adv.ok);
    assert!(
        !db.people.get(ps[2]).must("p3")?.alive,
        "adversary death outcome must execute at defeat knockout"
    );

    // (5) `RC16-4B-P3-01`: merged ruin stamps `salvage_bonus` and scales delve salvage cap.
    let cfg_r = DynamicAgesConfig {
        ruin_per_place_cap: 1,
        ..DynamicAgesConfig::default()
    };
    let r_a = form_ruin_with_cfg(
        &mut db,
        &RuinFormSpec {
            place_id: "l1",
            kind: "mega_battle",
            year: 1210,
            season: 0,
            source_person: None,
            divert_estate: 0.0,
        },
        &cfg_r,
    );
    let r_b = form_ruin_with_cfg(
        &mut db,
        &RuinFormSpec {
            place_id: "l1",
            kind: "mega_battle",
            year: 1211,
            season: 0,
            source_person: None,
            divert_estate: 0.0,
        },
        &cfg_r,
    );
    assert_eq!(r_a.ruin_id, r_b.ruin_id);
    let bonus = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .and_then(|a| a.first())
        .and_then(|v| v.get("salvage_bonus"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!((bonus - 0.10).abs() < 1e-6);
    let delve = resolve_ruin_delve(&mut db, "l1", ps[0], Some("s1"), 500.0, &cfg_r);
    assert!(delve.ok);
    assert!(
        (delve.from_pool - 330.0).abs() < 1e-6,
        "salvage_bonus 0.10 must scale 300.0 cap to 330.0 (got {})",
        delve.from_pool
    );

    // (6) `RC16-4B-P2-17`: coalition friction helper consistency check.
    let terms_0 = compute_coalition_friction_with_war_mult(2000.0, 1000.0, 0.30, 0, 1.0, &dcfg);
    let terms_40 = compute_coalition_friction_with_war_mult(2000.0, 1000.0, 0.30, 40, 1.0, &dcfg);
    assert!(terms_40.coalition_friction > terms_0.coalition_friction);
    Ok(())
}
