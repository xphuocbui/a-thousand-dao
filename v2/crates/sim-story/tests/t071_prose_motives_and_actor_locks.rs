//! Wave 3 `T-071` (`#33`) regression tests:
//! 1. Zero hash-invented motives in `sim-rules/src/text/prose_cause_select.rs` (grounded strictly
//!    in true recorded facts/memories/ties/items/arc families).
//! 2. `killer_id` recorded on `late_dao_lu` in `apply_widow_transition` / `npc_death` plus
//!    `slain_kin` and `slain_mentor` memories driving `avenge_fallen_kin` milestones.
//! 3. Multi-step event chain actor pinning across story stages & follow-ups (preserving `T-061`
//!    dead/missing actor cancellation without mid-chain actor swaps).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    DataVal, FsAssetSource, L10nOverlay, L10nOverlayLoader, Locale, PersonRecord, PlaceRecord,
    SectRecord,
};
use sim_rules::text;
use sim_state::{Holder, WorldDb};
use sim_story::agency::avenge::{AvengeResolution, find_avenge_target, resolve_avenge_milestone};
use sim_story::agency::milestones::{milestone_mem_already_seen, step_milestones};
use sim_story::events::binding::{
    BindRequest, bind_npc_pinned, bind_npc_tracked, load_pinned_actors,
};
use sim_story::events::gates::{EventGates, NpcSpec};
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventEngineConfig, EventTemplate, FollowupSpec,
    LiveEvent, StartStoryRequest, StoryStage, StoryTemplate, TemplateLibrary,
};
use sim_story::events::{EventEngine, resolve_choice};
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::memories::{LEGENDARY_KINDS, VALID_KINDS, normalize_memory_kind};
use sim_world::tick_ctx::TickCtx;
use sim_world::ties::{
    Families, Ties, add_pinned_checked, apply_widow_transition, pin_dao_lu_full,
};

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}

impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}

impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!())
}

fn plid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| unreachable!())
}

fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or_else(|| unreachable!())
}

fn load_en_prose_overlay() -> Res<L10nOverlay> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let root = manifest_dir
        .parent()
        .and_then(|p| p.parent())
        .and_then(|p| p.parent())
        .must("workspace root")?;
    let src = FsAssetSource::new(root.join("assets").join("data"), None);
    let mut loader = L10nOverlayLoader::default();
    loader
        .load_domain(&src, Locale::En, "prose_composer")
        .must("en prose_composer overlay")
        .cloned()
}

fn collect_all_cause_phrases(ov: &L10nOverlay, keys: &[&str]) -> Vec<String> {
    let mut out = Vec::new();
    let Some(bank) = ov
        .entries
        .get("records")
        .and_then(|r| r.get("cause_phrases"))
    else {
        return out;
    };
    for &k in keys {
        if let Some(DataVal::List(items)) = bank.get(k) {
            for item in items {
                if let Some(s) = item.as_str() {
                    let t = s.trim();
                    if !t.is_empty() {
                        out.push(t.to_ascii_lowercase());
                    }
                }
            }
        }
    }
    out
}

fn mk_person(
    db: &mut WorldDb,
    raw: u32,
    name: &str,
    realm: i64,
    sect: Option<&str>,
    is_player: bool,
) -> PersonId {
    let id = pid(raw);
    db.upsert_person(
        id,
        PersonRecord {
            id: id.to_string(),
            name: name.to_owned(),
            alive: true,
            is_player,
            age: 30.0,
            born_year: Some(1170),
            realm_index: realm,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            sect_id: sect.map(str::to_owned),
            vitality: 1.0,
            power: Some(100.0 * sim_core::gmath::pow(3.0, realm as f64)),
            ..PersonRecord::default()
        },
    );
    id
}

fn mk_base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.upsert_place(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Ha Town".to_owned(),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "azure_sect".to_owned(),
            name: "Azure Cloud Sect".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db
}

fn mk_ctx(year: i32, season: u32, seed: u64) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id: None,
        observer_only: true,
        news: Vec::new(),
    }
}

#[test]
fn t071_01_prose_never_hash_invents_motives_without_recorded_facts() -> Res {
    let ov_en = load_en_prose_overlay()?;
    let fabricated_phrases = collect_all_cause_phrases(
        &ov_en,
        &[
            "blood_feud",
            "relic_claim",
            "sect_standing",
            "broken_oath",
            "border_claim",
            "rivalry",
            "forbidden_bond",
            "war_enemy",
            "duel_honor",
            "trade_dispute",
            "betrayal_motive",
            "general",
        ],
    );
    assert!(!fabricated_phrases.is_empty());

    let ungrounded_cases: &[(&str, &[(&str, &str)])] = &[
        ("coloc_duel", &[("outcome", "victory")]),
        ("coloc_duel", &[("outcome", "lethal"), ("lethal", "true")]),
        ("duel_win", &[]),
        ("duel_spar", &[]),
        ("duel_lethal", &[("lethal", "true")]),
        ("tick_duel_kill", &[("lethal", "true")]),
        ("coloc_betrayal", &[("outcome", "betrayal")]),
        ("coloc_betrayal", &[("outcome", "grudge")]),
        ("coloc_betrayal", &[("outcome", "theft")]),
        ("betrayal", &[("outcome", "betrayal")]),
        ("arc_stage", &[("stage", "1")]),
        ("arc_climax", &[]),
        ("war_declared", &[]),
        ("war_ended", &[("outcome", "victory")]),
    ];

    for (comp_id, extra) in ungrounded_cases {
        let mut slots = OrdMap::new();
        slots.insert("actor".to_owned(), "Han Li".to_owned());
        slots.insert("target".to_owned(), "Li Feiyu".to_owned());
        slots.insert("sect".to_owned(), "Azure Cloud Sect".to_owned());
        slots.insert("other_sect".to_owned(), "Blood Blade Hall".to_owned());
        for (k, v) in *extra {
            slots.insert((*k).to_owned(), (*v).to_owned());
        }
        for i in 0..80 {
            let eid = format!("t071_ungrounded_{comp_id}_{i}");
            let rendered =
                text::render_event(&eid, comp_id, &slots, "en", Some(&ov_en)).to_ascii_lowercase();
            assert!(!rendered.is_empty(), "{eid} must render factual prose");
            for phrase in &fabricated_phrases {
                assert!(
                    !rendered.contains(phrase),
                    "hash-invented motive leaked into {eid} ({comp_id}): phrase={phrase:?}, rendered={rendered:?}"
                );
            }
        }
    }

    // Grounded facts MUST still produce exact matching cause phrases:
    let blood_phrases = collect_all_cause_phrases(&ov_en, &["blood_feud"]);
    let relic_phrases = collect_all_cause_phrases(&ov_en, &["relic_claim"]);
    let trade_phrases = collect_all_cause_phrases(&ov_en, &["trade_dispute"]);

    // 1. Slain-kin memory grounds a duel in `blood_feud`.
    let mut mem_slots = OrdMap::new();
    mem_slots.insert("actor".to_owned(), "Han Li".to_owned());
    mem_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    mem_slots.insert("mem_kind".to_owned(), "slain_kin".to_owned());
    let mem_line = text::render_event(
        "t071_grounded_kin",
        "coloc_duel",
        &mem_slots,
        "en",
        Some(&ov_en),
    )
    .to_ascii_lowercase();
    assert!(
        blood_phrases.iter().any(|p| mem_line.contains(p)),
        "slain_kin memory must ground duel in blood_feud cause: {mem_line}"
    );

    // 2. Recorded tie_kind="feud" grounds a duel in `blood_feud`.
    let mut tie_slots = OrdMap::new();
    tie_slots.insert("actor".to_owned(), "Han Li".to_owned());
    tie_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    tie_slots.insert("tie_kind".to_owned(), "feud".to_owned());
    let tie_line = text::render_event(
        "t071_grounded_feud",
        "coloc_duel",
        &tie_slots,
        "en",
        Some(&ov_en),
    )
    .to_ascii_lowercase();
    assert!(
        blood_phrases.iter().any(|p| tie_line.contains(p)),
        "feud tie must ground duel in blood_feud cause: {tie_line}"
    );

    // 3. Recorded arc family `relic_scramble` grounds `arc_stage` in `relic_claim`.
    let mut arc_slots = OrdMap::new();
    arc_slots.insert("actor".to_owned(), "Han Li".to_owned());
    arc_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    arc_slots.insert("family_id".to_owned(), "relic_scramble".to_owned());
    arc_slots.insert("stage".to_owned(), "2".to_owned());
    let arc_line = text::render_event(
        "t071_grounded_arc",
        "arc_stage",
        &arc_slots,
        "en",
        Some(&ov_en),
    )
    .to_ascii_lowercase();
    assert!(
        relic_phrases.iter().any(|p| arc_line.contains(p)),
        "relic_scramble arc must ground in relic_claim cause: {arc_line}"
    );

    // 4. Explicit factual `cause_kind="trade_dispute"` grounds betrayal in `trade_dispute`.
    let mut trade_slots = OrdMap::new();
    trade_slots.insert("actor".to_owned(), "Han Li".to_owned());
    trade_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    trade_slots.insert("outcome".to_owned(), "betrayal".to_owned());
    trade_slots.insert("cause_kind".to_owned(), "trade_dispute".to_owned());
    let trade_line = text::render_event(
        "t071_grounded_trade",
        "coloc_betrayal",
        &trade_slots,
        "en",
        Some(&ov_en),
    )
    .to_ascii_lowercase();
    assert!(
        trade_phrases.iter().any(|p| trade_line.contains(p)),
        "explicit trade_dispute cause_kind must render trade_dispute cause: {trade_line}"
    );

    // 5. Betrayal with courtship hook must NEVER render forbidden_bond phrases.
    let forb_phrases = collect_all_cause_phrases(&ov_en, &["forbidden_bond"]);
    let mut bt_court = OrdMap::new();
    bt_court.insert("actor".to_owned(), "Mo Juren".to_owned());
    bt_court.insert("target".to_owned(), "Han Li".to_owned());
    bt_court.insert("hook_kind".to_owned(), "courtship".to_owned());
    bt_court.insert("outcome".to_owned(), "betrayal".to_owned());
    let bt_line = text::render_event(
        "t071_bt_court",
        "coloc_betrayal",
        &bt_court,
        "en",
        Some(&ov_en),
    )
    .to_ascii_lowercase();
    for p in &forb_phrases {
        assert!(
            !bt_line.contains(p),
            "betrayal leaked forbidden_bond: {bt_line}"
        );
    }
    Ok(())
}

#[test]
fn t071_02_widow_transition_records_killer_id_and_emits_slain_kin_and_mentor_memories() -> Res {
    assert!(VALID_KINDS.contains(&"slain_kin"));
    assert!(VALID_KINDS.contains(&"slain_mentor"));
    assert!(LEGENDARY_KINDS.contains(&"slain_kin"));
    assert!(LEGENDARY_KINDS.contains(&"slain_mentor"));
    assert!(LEGENDARY_KINDS.contains(&"avenged_kin"));
    assert_eq!(normalize_memory_kind("kin_slain"), "slain_kin");
    assert_eq!(normalize_memory_kind("master_slain"), "slain_mentor");

    let mut db = mk_base_world();
    let victim = mk_person(&mut db, 1, "Lin Xuan", 2, Some("s1"), false);
    let spouse = mk_person(&mut db, 2, "Su Wan", 2, Some("s1"), false);
    let child = mk_person(&mut db, 3, "Lin Xiao", 1, Some("s1"), false);
    let parent = mk_person(&mut db, 4, "Lin Patriarch", 3, Some("s1"), false);
    let sworn = mk_person(&mut db, 5, "Zhao Feng", 2, Some("s1"), false);
    let disciple = mk_person(&mut db, 6, "Chen Mu", 1, Some("s1"), false);
    let killer = mk_person(&mut db, 9, "Mo Sha", 3, None, false);

    if let Some(p) = db.people.get_mut(parent) {
        p.age = 60.0;
    }
    if let Some(p) = db.people.get_mut(child) {
        p.age = 10.0;
    }

    assert!(pin_dao_lu_full(
        &mut db, victim, spouse, 4800, false, true, false
    ));
    Families::link(&mut db, victim, parent, 4800);
    Families::link(&mut db, child, victim, 4800);
    assert!(add_pinned_checked(
        &mut db,
        victim,
        sworn,
        "ket_nghia",
        4800,
        false,
        true
    ));
    assert!(Ties::set_master(&mut db, disciple, Some(victim), 4800));

    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: victim,
            year: 1205,
            season: 2,
            cause: "Lethal duel",
            cause_key: "duel",
            killer: Some(killer),
            heir: None,
            next_player_id: None,
        },
    )
    .must("npc_death")?;

    // 1. Preserve exact T-064 widow transition + record `killer_id` in `late_dao_lu`.
    let sp = db.people.get(spouse).must("spouse")?;
    assert_eq!(sp.spouse_id, None);
    assert_eq!(sp.marital_status.as_deref(), Some("widowed_open"));
    assert_eq!(
        sp.late_spouse.as_ref().and_then(Value::as_str),
        Some("Lin Xuan")
    );
    let ldl = sp.late_dao_lu.as_ref().must("late_dao_lu")?;
    assert_eq!(ldl.get("id").and_then(Value::as_str), Some("p1"));
    assert_eq!(ldl.get("killer_id").and_then(Value::as_str), Some("p9"));

    // 2. Spouse, child, parent, sworn sibling each receive `slain_kin` pointing at victim & killer.
    for kin_id in [spouse, child, parent, sworn] {
        let p = db.people.get(kin_id).must("kin")?;
        let hit = p.memories.iter().find(|m| {
            m.get("kind").and_then(Value::as_str) == Some("slain_kin")
                && m.get("victim_id").and_then(Value::as_str) == Some("p1")
                && m.get("killer_id").and_then(Value::as_str) == Some("p9")
        });
        assert!(
            hit.is_some(),
            "kin {kin_id} must receive slain_kin memory referencing p1 & p9: {:?}",
            p.memories
        );
    }

    // 3. Disciple receives `slain_mentor` pointing at victim & killer.
    let disc_p = db.people.get(disciple).must("disciple")?;
    let mentor_hit = disc_p.memories.iter().find(|m| {
        m.get("kind").and_then(Value::as_str) == Some("slain_mentor")
            && m.get("victim_id").and_then(Value::as_str) == Some("p1")
            && m.get("killer_id").and_then(Value::as_str) == Some("p9")
    });
    assert!(
        mentor_hit.is_some(),
        "disciple must receive slain_mentor memory: {:?}",
        disc_p.memories
    );

    // 4. Killer never gets slain_kin/slain_mentor for their own kill.
    let killer_p = db.people.get(killer).must("killer")?;
    assert!(!killer_p.memories.iter().any(|m| {
        matches!(
            m.get("kind").and_then(Value::as_str),
            Some("slain_kin" | "slain_mentor")
        )
    }));

    // 5. Natural death (killer: None) omits `killer_id` and emits zero slain memories.
    let nat_a = mk_person(&mut db, 20, "Old Master", 0, None, false);
    let nat_b = mk_person(&mut db, 21, "Old Wife", 0, None, false);
    assert!(pin_dao_lu_full(
        &mut db, nat_a, nat_b, 4800, false, true, false
    ));
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: nat_a,
            year: 1206,
            season: 0,
            cause: "Old age",
            cause_key: "old_age",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .must("natural death")?;
    let nat_sp = db.people.get(nat_b).must("nat_b")?;
    assert!(
        nat_sp
            .late_dao_lu
            .as_ref()
            .and_then(|v| v.get("killer_id"))
            .is_none(),
        "natural death must not invent killer_id"
    );
    assert!(!nat_sp.memories.iter().any(|m| {
        matches!(
            m.get("kind").and_then(Value::as_str),
            Some("slain_kin" | "slain_mentor")
        )
    }));

    // 6. Legacy 3-arg `apply_widow_transition` honors `extras["last_death_killer"]` (player death seam).
    let leg_dead = mk_person(&mut db, 30, "Fallen Hero", 2, None, false);
    let leg_sp = mk_person(&mut db, 31, "Hero Spouse", 2, None, false);
    assert!(pin_dao_lu_full(
        &mut db, leg_dead, leg_sp, 4800, false, true, false
    ));
    if let Some(p) = db.people.get_mut(leg_dead) {
        p.extras.insert(
            "last_death_killer".to_owned(),
            Value::String("p9".to_owned()),
        );
    }
    let updated = apply_widow_transition(&mut db, leg_dead, 1207);
    assert_eq!(updated, vec![leg_sp]);
    let lsp = db.people.get(leg_sp).must("leg_sp")?;
    assert_eq!(
        lsp.late_dao_lu
            .as_ref()
            .and_then(|v| v.get("killer_id"))
            .and_then(Value::as_str),
        Some("p9")
    );
    assert!(lsp.memories.iter().any(|m| {
        m.get("kind").and_then(Value::as_str) == Some("slain_kin")
            && m.get("killer_id").and_then(Value::as_str) == Some("p9")
    }));
    Ok(())
}

#[test]
fn t071_03_avenge_fallen_kin_gated_by_slain_memories_and_resolves_against_true_killer() -> Res {
    // 1. `milestone_mem_already_seen` checks slain_kin / slain_mentor, NOT duel_win && duel_defeat.
    let mut no_grievance = OrdMap::new();
    no_grievance.insert("duel_win".to_owned(), 1);
    assert!(milestone_mem_already_seen(
        "avenge_fallen_kin",
        &no_grievance
    ));

    let mut with_slain_mentor = OrdMap::new();
    with_slain_mentor.insert("slain_mentor".to_owned(), 1);
    assert!(!milestone_mem_already_seen(
        "avenge_fallen_kin",
        &with_slain_mentor
    ));

    with_slain_mentor.insert("avenged_kin".to_owned(), 1);
    assert!(milestone_mem_already_seen(
        "avenge_fallen_kin",
        &with_slain_mentor
    ));

    // 2. NPC with ZERO slain_kin / slain_mentor memories NEVER picks `avenge_fallen_kin`.
    let mut db = mk_base_world();
    let peaceful = mk_person(&mut db, 10, "Quiet Elder", 3, Some("s1"), false);
    if let Some(p) = db.people.get_mut(peaceful) {
        p.cast_key = Some("quiet_cast".to_owned());
        for mk in [
            "seclusion_insight",
            "alchemy_mastery",
            "holy_pilgrimage",
            "forged_relic",
            "took_protege",
            "founded_clan",
            "ruin_pilgrimage",
            "usurped_elder",
        ] {
            p.memories.push(json!({"kind": mk, "yr": 1190}));
        }
    }
    assert!(find_avenge_target(&db, peaceful).is_none());
    for s in 0..80_u32 {
        let ctx = mk_ctx(1201 + (s / 4) as i32, s % 4, 42);
        let _ = step_milestones(&mut db, &ctx);
        let ms_kind = db
            .people
            .get(peaceful)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("milestone"))
            .and_then(|m| m.get("kind"))
            .and_then(Value::as_str);
        assert_ne!(
            ms_kind,
            Some("avenge_fallen_kin"),
            "NPC without slain kin/mentor must never start avenge_fallen_kin"
        );
    }

    // 3. Disciple whose mentor was slain by `killer` launches `avenge_fallen_kin` pinned to `killer`
    //    and resolves strictly against that true killer.
    let mut db2 = mk_base_world();
    let mentor = mk_person(&mut db2, 1, "Master Bai", 3, Some("s1"), false);
    let disciple = mk_person(&mut db2, 2, "Disciple Ye", 4, Some("s1"), false);
    let killer = mk_person(&mut db2, 3, "Viper Fang", 1, None, false);
    if let Some(p) = db2.people.get_mut(disciple) {
        p.cast_key = Some("disciple_ye".to_owned());
        p.power = Some(50_000.0);
    }
    if let Some(p) = db2.people.get_mut(killer) {
        p.power = Some(200.0);
    }
    assert!(Ties::set_master(&mut db2, disciple, Some(mentor), 4800));
    let _ = npc_death(
        &mut db2,
        &DeathRequest {
            person_id: mentor,
            year: 1201,
            season: 0,
            cause: "Ambush",
            cause_key: "duel",
            killer: Some(killer),
            heir: None,
            next_player_id: None,
        },
    )
    .must("mentor killed")?;

    let tgt = find_avenge_target(&db2, disciple).must("avenge target from slain_mentor")?;
    assert_eq!(tgt.killer_id, killer);
    assert_eq!(tgt.victim_id, Some(mentor));
    assert_eq!(tgt.motive_kind, "slain_mentor");

    let mut launched_finish: Option<i64> = None;
    for s in 0..80_u32 {
        let ctx = mk_ctx(1202 + (s / 4) as i32, s % 4, 99);
        let _ = step_milestones(&mut db2, &ctx);
        if let Some(ms) = db2
            .people
            .get(disciple)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("milestone"))
        {
            assert_eq!(
                ms.get("kind").and_then(Value::as_str),
                Some("avenge_fallen_kin")
            );
            assert_eq!(
                ms.get("target_killer_id").and_then(Value::as_str),
                Some("p3")
            );
            assert_eq!(ms.get("victim_id").and_then(Value::as_str), Some("p1"));
            launched_finish = ms.get("finish_season").and_then(Value::as_i64);
            break;
        }
    }
    let finish_s = launched_finish.must("disciple must launch avenge_fallen_kin milestone")?;

    let fin_year = (finish_s / 4) as i32;
    let fin_season = finish_s.rem_euclid(4) as u32;
    let fin_ctx = mk_ctx(fin_year, fin_season, 7);
    let fin_res = step_milestones(&mut db2, &fin_ctx);
    assert_eq!(fin_res.resolved, 1);

    let dp = db2.people.get(disciple).must("disciple")?;
    let resolved_win = dp
        .memories
        .iter()
        .any(|m| m.get("kind").and_then(Value::as_str) == Some("avenged_kin"));
    let resolved_loss = dp.memories.iter().any(|m| {
        m.get("kind").and_then(Value::as_str) == Some("duel_defeat")
            && m.get("other_id").and_then(Value::as_str) == Some("p3")
    });
    assert!(
        resolved_win || resolved_loss,
        "avenge_fallen_kin must resolve against true killer p3: {:?}",
        dp.memories
    );
    if resolved_win {
        assert!(
            find_avenge_target(&db2, disciple).is_none(),
            "avenged killer must no longer trigger duplicate vengeance"
        );
        assert!(
            !fin_res.event_ids.is_empty(),
            "successful vengeance logs blood_feud news event"
        );
        let ev = db2.events.get(fin_res.event_ids[0]).must("avenge news")?;
        assert!(ev.people.iter().any(|v| v.as_str() == Some("p3")));
        assert_eq!(
            ev.data
                .as_ref()
                .and_then(|d| d.get("cause_kind"))
                .and_then(Value::as_str),
            Some("blood_feud")
        );
    }

    // 4. If the killer is already dead before resolution, `resolve_avenge_milestone` returns `TargetGone`.
    let mut db3 = mk_base_world();
    let avenger = mk_person(&mut db3, 1, "Avenger", 3, Some("s1"), false);
    let dead_killer = mk_person(&mut db3, 2, "Dead Killer", 2, None, false);
    if let Some(p) = db3.people.get_mut(dead_killer) {
        p.alive = false;
    }
    let res_gone = resolve_avenge_milestone(
        &mut db3,
        avenger,
        Some(dead_killer),
        None,
        &mk_ctx(1205, 0, 1),
    );
    assert_eq!(res_gone, AvengeResolution::TargetGone);
    assert!(db3.people.get(avenger).must("av")?.memories.is_empty());
    Ok(())
}

#[test]
fn t071_04_multi_step_story_pins_bound_actors_and_handles_dead_missing_per_t061() -> Res {
    let mut db = mk_base_world();
    let player = mk_person(&mut db, 1, "Player", 1, Some("s1"), true);
    db.ledger.set_player_id_raw(Some(player));
    db.ledger.seed_balance(&Holder::Player, 1000.0);
    for n in 2..=9_u32 {
        let mate = mk_person(&mut db, n, &format!("Sect Mate {n}"), 1, Some("s1"), false);
        db.ledger.seed_balance(&Holder::Npc(mate), 100.0);
    }
    let cameo = mk_person(&mut db, 20, "Elder Cameo", 2, None, false);
    if let Some(p) = db.people.get_mut(cameo) {
        p.cast_key = Some("ck_cameo".to_owned());
    }
    let anchor = mk_person(&mut db, 21, "Story Anchor", 2, None, false);
    if let Some(p) = db.people.get_mut(anchor) {
        p.cast_key = Some("ck_anchor".to_owned());
    }

    let mk_stage_ev =
        |id: &str, story_id: &str, npc: NpcSpec, next: Option<&str>, allow_dead: bool| {
            let effects = match next {
                Some(ns) => vec![EventEffect::AdvanceStory {
                    next_stage: ns.to_owned(),
                }],
                None => vec![EventEffect::EndStory {
                    status: "done".to_owned(),
                }],
            };
            EventTemplate {
                id: id.to_owned(),
                kind: "story".to_owned(),
                story_id: story_id.to_owned(),
                title: id.to_owned(),
                allow_dead_other: allow_dead,
                gates: EventGates {
                    npc,
                    ..EventGates::default()
                },
                choices: vec![EventChoice {
                    id: "choice_0".to_owned(),
                    label: "Continue".to_owned(),
                    on_success: ChoiceOutcome {
                        text: "ok".to_owned(),
                        effects,
                    },
                    ..EventChoice::default()
                }],
                ..EventTemplate::default()
            }
        };

    let mut lib = TemplateLibrary::default();
    lib.insert_event(mk_stage_ev(
        "ev_s1",
        "st_pin",
        NpcSpec {
            mode: "existing_sect".to_owned(),
            ..NpcSpec::default()
        },
        Some("stage_2"),
        false,
    ));
    lib.insert_event(mk_stage_ev(
        "ev_s2",
        "st_pin",
        NpcSpec {
            mode: "cast_key".to_owned(),
            cast_key: "ck_cameo".to_owned(),
            ..NpcSpec::default()
        },
        Some("stage_3"),
        false,
    ));
    lib.insert_event(mk_stage_ev(
        "ev_s3",
        "st_pin",
        NpcSpec {
            mode: "existing_sect".to_owned(),
            ..NpcSpec::default()
        },
        Some("stage_4"),
        false,
    ));
    lib.insert_event(mk_stage_ev(
        "ev_s4",
        "st_pin",
        NpcSpec {
            mode: "existing_sect".to_owned(),
            ..NpcSpec::default()
        },
        None,
        false,
    ));

    let mut scope_specs = OrdMap::new();
    scope_specs.insert(
        "other".to_owned(),
        json!({"mode": "cast_key", "key": "ck_anchor"}),
    );
    lib.insert_story(StoryTemplate {
        id: "st_pin".to_owned(),
        name: "Pinned Chain".to_owned(),
        scope_specs,
        stages: vec![
            StoryStage {
                id: "stage_1".to_owned(),
                event_id: "ev_s1".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "stage_2".to_owned(),
                event_id: "ev_s2".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "stage_3".to_owned(),
                event_id: "ev_s3".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "stage_4".to_owned(),
                event_id: "ev_s4".to_owned(),
                wait_seasons: 1,
                ..StoryStage::default()
            },
        ],
        ..StoryTemplate::default()
    });

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let start = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_pin",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(start.ok);

    let _ = engine.on_season_start(&mut db, "p1", 1200, 0, 4800);
    let ev1 = engine
        .drain_queue(&mut db, "p1", 1200, 0, 4800)
        .must("stage 1")?;
    let pinned_mate = ev1.npc_id.clone();
    assert!(
        !pinned_mate.is_empty()
            && pinned_mate != "p1"
            && pinned_mate != "p20"
            && pinned_mate != "p21"
    );
    assert_eq!(
        ev1.story_anchor_id, "p21",
        "cast_key story anchor preserved"
    );

    let mut rng = GodotPcg32::from_seed(101);
    let out1 = resolve_choice(&mut db, &mut rng, &ev1, 0, 1200, 0, 4800);
    let ev2 = engine
        .finish_player_story_resolve(&mut db, &ev1, &out1, (1200, 0, 4800), true)
        .must("stage 2 chained")?;
    assert_eq!(
        ev2.npc_id, "p20",
        "explicit cast_key cameo still binds cameo"
    );
    assert_eq!(ev2.story_anchor_id, "p21");

    let out2 = resolve_choice(&mut db, &mut rng, &ev2, 0, 1200, 0, 4800);
    let ev3 = engine
        .finish_player_story_resolve(&mut db, &ev2, &out2, (1200, 0, 4800), true)
        .must("stage 3 chained")?;
    assert_eq!(
        ev3.npc_id, pinned_mate,
        "Stage 3 MUST keep pinned sect mate {pinned_mate}, never swap mid-chain"
    );

    let out3 = resolve_choice(&mut db, &mut rng, &ev3, 0, 1200, 0, 4800);
    let _ = engine.finish_player_story_resolve(&mut db, &ev3, &out3, (1200, 0, 4800), true);
    let dead_mate_pid: PersonId = pinned_mate.parse().must("mate pid")?;
    db.people.get_mut(dead_mate_pid).must("mate")?.alive = false;

    let _ = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    let ev4 = engine.drain_queue(&mut db, "p1", 1200, 1, 4801);
    assert!(
        ev4.is_none(),
        "dead pinned actor must not be silently swapped with another living sect mate"
    );
    let srec = db
        .event_store
        .stories
        .get(&start.instance_id)
        .must("story rec")?;
    assert_eq!(
        srec.status, "failed",
        "story closes cleanly when required pinned actor dies"
    );
    assert_eq!(
        load_pinned_actors(&srec.extras)
            .get("existing_sect")
            .map(String::as_str),
        Some(pinned_mate.as_str())
    );
    Ok(())
}

#[test]
fn t071_05_binding_pins_new_role_and_followup_chains_refuse_dead_or_missing_swaps() -> Res {
    let mut db = mk_base_world();
    let player = mk_person(&mut db, 1, "Player", 1, Some("s1"), true);
    let mate_a = mk_person(&mut db, 2, "Known A", 1, Some("s1"), false);
    let mate_b = mk_person(&mut db, 3, "Known B", 1, Some("s1"), false);
    db.ledger.set_player_id_raw(Some(player));
    for p in [mate_a, mate_b] {
        if let Some(rec) = db.people.get_mut(p) {
            rec.met_player = Some(true);
        }
    }

    // 1. Named `"new"` role spawns once and pins exact actor ID across steps.
    let mut pinned = OrdMap::new();
    let mut rng = GodotPcg32::from_seed(55);
    let spec_partner = NpcSpec {
        mode: "new".to_owned(),
        name: "Lão Trịnh".to_owned(),
        archetype: "linh_thuc_su".to_owned(),
        ..NpcSpec::default()
    };
    let req = BindRequest {
        root_id: "p1",
        bound_npc: "",
        allow_dead: false,
        year: 1200,
    };
    let b1 = bind_npc_pinned(&mut db, &spec_partner, req, &mut pinned, &mut rng).must("step 1")?;
    assert!(b1.spawned.is_some());
    let b2 = bind_npc_pinned(&mut db, &spec_partner, req, &mut pinned, &mut rng).must("step 2")?;
    assert_eq!(b2.npc_id, b1.npc_id, "step 2 must reuse spawned partner");
    assert!(
        b2.spawned.is_none(),
        "step 2 must not spawn a duplicate stranger"
    );

    // 2. Killing the pinned actor fails `!allow_dead` and succeeds ONLY when `allow_dead == true`.
    let spawned_pid = b1.spawned.must("spawned pid")?;
    db.people.get_mut(spawned_pid).must("spawned")?.alive = false;
    assert!(
        bind_npc_pinned(&mut db, &spec_partner, req, &mut pinned, &mut rng).is_none(),
        "dead pinned actor must fail when allow_dead == false"
    );
    let req_dead_ok = BindRequest {
        allow_dead: true,
        ..req
    };
    let b_dead = bind_npc_pinned(&mut db, &spec_partner, req_dead_ok, &mut pinned, &mut rng)
        .must("allow_dead=true permits deceased pinned actor")?;
    assert_eq!(b_dead.npc_id, b1.npc_id);

    // 3. Removing the pinned actor from `db.people` fails even with `allow_dead == true`.
    let _ = db.remove_person(spawned_pid);
    assert!(
        bind_npc_pinned(&mut db, &spec_partner, req_dead_ok, &mut pinned, &mut rng).is_none(),
        "missing pinned actor must never swap to a stranger"
    );

    // 4. Direct `bind_npc_tracked` with non-empty `bound_npc` pins that actor and never swaps on death.
    let spec_any = NpcSpec {
        mode: "existing_any".to_owned(),
        ..NpcSpec::default()
    };
    for seed in 1..20_u64 {
        let mut r = GodotPcg32::from_seed(seed);
        let locked = bind_npc_tracked(
            &mut db,
            &spec_any,
            BindRequest {
                root_id: "p1",
                bound_npc: "p2",
                allow_dead: false,
                year: 1200,
            },
            &mut r,
        )
        .must("locked p2")?;
        assert_eq!(locked.npc_id, "p2");
    }
    db.people.get_mut(mate_a).must("p2")?.alive = false;
    assert!(
        bind_npc_tracked(
            &mut db,
            &spec_any,
            BindRequest {
                root_id: "p1",
                bound_npc: "p2",
                allow_dead: false,
                year: 1200,
            },
            &mut rng,
        )
        .is_none(),
        "dead bound_npc must not swap to living mate_b"
    );

    // 5. Follow-up chain keeps pinned actor `p3`, and cancels cleanly when `p3` dies (`T-061`).
    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_fu_step2".to_owned(),
        kind: "followup".to_owned(),
        title: "Follow-up Step 2".to_owned(),
        gates: EventGates {
            npc: spec_any,
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Ack".to_owned(),
            on_success: ChoiceOutcome {
                text: "done".to_owned(),
                effects: vec![],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let step1_live = LiveEvent {
        template_id: "ev_fu_step1".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p3".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Schedule".to_owned(),
            on_success: ChoiceOutcome {
                text: "scheduled".to_owned(),
                effects: vec![EventEffect::ScheduleFollowup {
                    spec: FollowupSpec {
                        event_id: "ev_fu_step2".to_owned(),
                        delay_seasons: 1,
                        wait_seasons: 4,
                        ..FollowupSpec::default()
                    },
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice(&mut db, &mut rng, &step1_live, 0, 1200, 0, 4800);
    assert!(out.ok);
    let fu_rec = db
        .event_store
        .followups
        .values()
        .next()
        .must("scheduled followup")?;
    assert_eq!(
        load_pinned_actors(&fu_rec.extras)
            .get("other")
            .map(String::as_str),
        Some("p3")
    );

    db.people.get_mut(mate_a).must("p2")?.alive = true;
    db.people.get_mut(mate_b).must("p3")?.alive = false;
    let (_, dead_cancelled, _) = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    assert_eq!(
        dead_cancelled, 1,
        "dead pinned followup cancelled per T-061"
    );
    assert!(engine.drain_queue(&mut db, "p1", 1200, 1, 4801).is_none());
    Ok(())
}

#[test]
fn t071_06_anonymous_new_stages_spawn_fresh_bosses_and_preserve_cast_anchor() -> Res {
    let mut db = mk_base_world();
    let player = mk_person(&mut db, 1, "Player", 2, Some("s1"), true);
    db.ledger.set_player_id_raw(Some(player));
    db.ledger.seed_balance(&Holder::Player, 1000.0);
    let anchor = mk_person(&mut db, 21, "Giang Cuu Khuc", 2, None, false);
    if let Some(p) = db.people.get_mut(anchor) {
        p.cast_key = Some("ck_anchor".to_owned());
    }

    let mk_ev = |id: &str, npc: NpcSpec, next: Option<&str>| {
        let effects = match next {
            Some(ns) => vec![EventEffect::AdvanceStory {
                next_stage: ns.to_owned(),
            }],
            None => vec![EventEffect::EndStory {
                status: "done".to_owned(),
            }],
        };
        EventTemplate {
            id: id.to_owned(),
            kind: "story".to_owned(),
            story_id: "st_a7c_like".to_owned(),
            title: id.to_owned(),
            gates: EventGates {
                npc,
                ..EventGates::default()
            },
            choices: vec![EventChoice {
                id: "choice_0".to_owned(),
                label: "Continue".to_owned(),
                on_success: ChoiceOutcome {
                    text: "ok".to_owned(),
                    effects,
                },
                ..EventChoice::default()
            }],
            ..EventTemplate::default()
        }
    };

    let mut lib = TemplateLibrary::default();
    lib.insert_event(mk_ev(
        "ev_thug",
        NpcSpec {
            mode: "new".to_owned(),
            archetype: "tan_tu".to_owned(),
            realm_offset: 0,
            ..NpcSpec::default()
        },
        Some("s2_boss"),
    ));
    lib.insert_event(mk_ev(
        "ev_boss",
        NpcSpec {
            mode: "new".to_owned(),
            archetype: "tan_tu".to_owned(),
            realm_offset: 1,
            ..NpcSpec::default()
        },
        Some("s3_anchor"),
    ));
    lib.insert_event(mk_ev(
        "ev_anchor",
        NpcSpec {
            mode: "bound".to_owned(),
            ..NpcSpec::default()
        },
        None,
    ));

    let mut scope_specs = OrdMap::new();
    scope_specs.insert(
        "other".to_owned(),
        json!({"mode": "cast_key", "key": "ck_anchor"}),
    );
    lib.insert_story(StoryTemplate {
        id: "st_a7c_like".to_owned(),
        name: "Cast Boss Chain".to_owned(),
        scope_specs,
        required_living_scopes: vec!["other".to_owned()],
        stages: vec![
            StoryStage {
                id: "s1_thug".to_owned(),
                event_id: "ev_thug".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "s2_boss".to_owned(),
                event_id: "ev_boss".to_owned(),
                wait_seasons: 1,
                ..StoryStage::default()
            },
            StoryStage {
                id: "s3_anchor".to_owned(),
                event_id: "ev_anchor".to_owned(),
                wait_seasons: 0,
                ..StoryStage::default()
            },
        ],
        ..StoryTemplate::default()
    });

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let start = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_a7c_like",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(start.ok);

    // Stage 1: spawns throwaway `tan_tu` thug at player's realm (2), never hijacking `pinned_actors`.
    let _ = engine.on_season_start(&mut db, "p1", 1200, 0, 4800);
    let ev1 = engine
        .drain_queue(&mut db, "p1", 1200, 0, 4800)
        .must("stage 1 thug")?;
    let thug_id = ev1.npc_id.clone();
    let thug_pid: PersonId = thug_id.parse().must("thug pid")?;
    assert_eq!(db.people.get(thug_pid).must("thug")?.realm_index, 2);
    assert_eq!(ev1.story_anchor_id, "p21");
    let srec1 = db
        .event_store
        .stories
        .get(&start.instance_id)
        .must("srec1")?;
    let pinned1 = load_pinned_actors(&srec1.extras);
    assert!(
        pinned1.get("other").map(String::as_str) != Some(thug_id.as_str()),
        "anonymous Stage-1 thug must never hijack pinned_actors[\"other\"]: {pinned1:?}"
    );
    assert!(
        !pinned1.contains_key("new:arch:tan_tu") && !pinned1.contains_key(""),
        "anonymous new stage must not insert empty or archetype pin keys: {pinned1:?}"
    );

    // Resolve Stage 1 -> advance to `s2_boss`, then kill the Stage-1 thug!
    let mut rng = GodotPcg32::from_seed(303);
    let out1 = resolve_choice(&mut db, &mut rng, &ev1, 0, 1200, 0, 4800);
    let _ = engine.finish_player_story_resolve(&mut db, &ev1, &out1, (1200, 0, 4800), true);
    db.set_person_alive(thug_pid, false).must("kill thug")?;

    // Advance 1 season: Stage 2 MUST spawn a fresh boss at realm 3 (`player.realm + 1`), not fail!
    let _ = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    let ev2 = engine
        .drain_queue(&mut db, "p1", 1200, 1, 4801)
        .must("stage 2 boss must spawn fresh even after Stage-1 thug died")?;
    assert_ne!(ev2.npc_id, thug_id, "Stage 2 boss must be a distinct NPC");
    let boss_pid: PersonId = ev2.npc_id.parse().must("boss pid")?;
    assert_eq!(
        db.people.get(boss_pid).must("boss")?.realm_index,
        3,
        "Stage 2 boss must honor realm_offset=1"
    );

    // Resolve Stage 2 -> zero-wait chain Stage 3 (`mode: "bound"`) MUST bind cast anchor `p21`!
    let out2 = resolve_choice(&mut db, &mut rng, &ev2, 0, 1200, 1, 4801);
    let ev3 = engine
        .finish_player_story_resolve(&mut db, &ev2, &out2, (1200, 1, 4801), true)
        .must("stage 3 bound anchor")?;
    assert_eq!(
        ev3.npc_id, "p21",
        "Stage 3 bound must bind cast anchor p21, proving pinned_actors[\"other\"] was not hijacked"
    );
    let out3 = resolve_choice(&mut db, &mut rng, &ev3, 0, 1200, 1, 4801);
    let _ = engine.finish_player_story_resolve(&mut db, &ev3, &out3, (1200, 1, 4801), true);
    let srec_end = db
        .event_store
        .stories
        .get(&start.instance_id)
        .must("srec_end")?;
    assert_eq!(srec_end.status, "done");
    Ok(())
}

#[test]
fn t071_07_avenge_fallen_kin_never_auto_resolves_against_living_player() -> Res {
    let mut db = mk_base_world();
    let player = mk_person(&mut db, 1, "Living Player", 2, Some("s1"), true);
    db.ledger.set_player_id_raw(Some(player));
    let mentor = mk_person(&mut db, 2, "Master Shen", 3, Some("s1"), false);
    let disciple = mk_person(&mut db, 3, "Vengeful Disciple", 4, Some("s1"), false);
    if let Some(p) = db.people.get_mut(disciple) {
        p.cast_key = Some("vengeful_disc".to_owned());
        p.power = Some(50_000.0);
    }
    assert!(Ties::set_master(&mut db, disciple, Some(mentor), 4800));

    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: mentor,
            year: 1201,
            season: 0,
            cause: "Duel",
            cause_key: "duel",
            killer: Some(player),
            heir: None,
            next_player_id: None,
        },
    )
    .must("mentor slain by player")?;

    // Disciple still records true `slain_mentor` memory with `killer_id == "p1"`.
    assert!(
        db.people
            .get(disciple)
            .must("disciple")?
            .memories
            .iter()
            .any(|m| {
                m.get("kind").and_then(Value::as_str) == Some("slain_mentor")
                    && m.get("killer_id").and_then(Value::as_str) == Some("p1")
            })
    );
    assert!(
        find_avenge_target(&db, disciple).is_none(),
        "living player must never be selected for off-screen avenge_fallen_kin"
    );

    // 80 seasons of milestones never start `avenge_fallen_kin`, never mutate player memories,
    // and never emit fabricated `avenged_kin` news.
    for s in 0..80_u32 {
        let ctx = mk_ctx(1202 + (s / 4) as i32, s % 4, 77);
        let _ = step_milestones(&mut db, &ctx);
        let ms_kind = db
            .people
            .get(disciple)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("milestone"))
            .and_then(|m| m.get("kind"))
            .and_then(Value::as_str);
        assert_ne!(
            ms_kind,
            Some("avenge_fallen_kin"),
            "must never launch off-screen avenge_fallen_kin against living player"
        );
    }
    assert!(
        db.people.get(player).must("player")?.memories.is_empty(),
        "living player must have zero phantom duel_defeat/duel_win memories"
    );
    assert!(
        !db.events.iter().any(|(_, ev)| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("outcome"))
                .and_then(Value::as_str)
                == Some("avenged_kin")
        }),
        "must never emit fabricated avenged_kin world news against living player"
    );

    // Direct call simulating a loaded/possessed in-flight milestone degrades cleanly to `TargetGone`.
    let res = resolve_avenge_milestone(
        &mut db,
        disciple,
        Some(player),
        Some(mentor),
        &mk_ctx(1222, 0, 7),
    );
    assert_eq!(res, AvengeResolution::TargetGone);
    assert!(db.people.get(player).must("player")?.memories.is_empty());
    let dp = db.people.get(disciple).must("disciple")?;
    assert!(
        !dp.memories
            .iter()
            .any(|m| m.get("kind").and_then(Value::as_str) == Some("avenged_kin"))
    );
    assert!(dp.memories.iter().any(|m| {
        m.get("kind").and_then(Value::as_str) == Some("slain_mentor")
            && m.get("avenged").and_then(Value::as_bool) != Some(true)
    }));

    // Companion P2 checks (`RC-W3R3-09` & `RC-W3R3-10`):
    // (a) `late_dao_lu["avenged"]` stamped `true` on victory so widow never re-avenges same killer.
    let mut db_w = mk_base_world();
    let widow = mk_person(&mut db_w, 10, "Widow Lin", 4, Some("s1"), false);
    let npc_killer = mk_person(&mut db_w, 11, "Bandit Boss", 0, None, false);
    if let Some(p) = db_w.people.get_mut(widow) {
        p.power = Some(90_000.0);
        p.late_dao_lu = Some(json!({
            "id": "p99",
            "name": "Late Husband",
            "killer_id": "p11"
        }));
    }
    if let Some(p) = db_w.people.get_mut(npc_killer) {
        p.power = Some(50.0);
    }
    assert!(find_avenge_target(&db_w, widow).is_some());
    let mut avenged_ok = false;
    for seed in 1..20_u64 {
        if matches!(
            resolve_avenge_milestone(
                &mut db_w,
                widow,
                Some(npc_killer),
                None,
                &mk_ctx(1205, 0, seed)
            ),
            AvengeResolution::Avenged { .. }
        ) {
            avenged_ok = true;
            break;
        }
    }
    assert!(
        avenged_ok,
        "strong widow should avenge against weak NPC killer"
    );
    assert_eq!(
        db_w.people
            .get(widow)
            .and_then(|p| p.late_dao_lu.as_ref())
            .and_then(|l| l.get("avenged"))
            .and_then(Value::as_bool),
        Some(true),
        "late_dao_lu must be stamped avenged=true"
    );
    assert!(
        find_avenge_target(&db_w, widow).is_none(),
        "avenged late_dao_lu must not re-trigger vengeance"
    );

    // (b) Failed vengeance milestone sets 40-season `avenge_cooldown_until` so weak survivor can run other milestones.
    let mut db_cd = mk_base_world();
    let weak_disc = mk_person(&mut db_cd, 20, "Weak Disciple", 1, Some("s1"), false);
    let strong_killer = mk_person(&mut db_cd, 21, "Strong Killer", 4, None, false);
    if let Some(p) = db_cd.people.get_mut(weak_disc) {
        p.cast_key = Some("weak_disc".to_owned());
        p.power = Some(100.0);
        p.memories.push(json!({
            "kind": "slain_mentor",
            "victim_id": "p88",
            "killer_id": "p21"
        }));
    }
    if let Some(p) = db_cd.people.get_mut(strong_killer) {
        p.power = Some(100_000.0);
    }
    let mut cd_set = None;
    for seed in 1..30_u64 {
        if let Some(p) = db_cd.people.get_mut(weak_disc) {
            p.agent = Some(json!({
                "milestone": {
                    "kind": "avenge_fallen_kin",
                    "primary": "duel_win",
                    "target_killer_id": "p21",
                    "started_season": 4800,
                    "finish_season": 4804,
                    "is_sc": true
                }
            }));
        }
        let _ = step_milestones(&mut db_cd, &mk_ctx(1201, 0, seed));
        if let Some(u) = db_cd
            .people
            .get(weak_disc)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("avenge_cooldown_until"))
            .and_then(Value::as_i64)
        {
            cd_set = Some(u);
            break;
        }
    }
    assert_eq!(
        cd_set,
        Some(4844),
        "failed avenge_fallen_kin must set 40-season avenge_cooldown_until (4804 + 40)"
    );
    Ok(())
}
