//! Action Vectors Oracle verification covering ALL 234/234 vectors across ALL 196/196 actions
//! in `action_vectors.json` plus FormationBoard contract verification.

#[path = "common/action_vectors_map.rs"]
mod action_vectors_map;

use std::collections::{BTreeMap, BTreeSet};
use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::Arc;

use action_vectors_map::{ActionVector, ActionVectorsFixture, map_vector_to_command};
use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::god_mode::GOD_MODE_OPS;
use sim_state::{Holder, ImportedSave, import_godot_json_save};

fn load_game_data() -> Result<Arc<GameData>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(GameData::load(&FsAssetSource::new(dir, None))?))
}

fn read_text(rel: &str) -> Result<String, Box<dyn std::error::Error>> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(rel);
    let mut file = std::fs::File::open(&path)?;
    let mut out = String::new();
    file.read_to_string(&mut out)?;
    Ok(out)
}

fn make_host(
    gd: &Arc<GameData>,
    base_save: &ImportedSave,
    pre_state: &str,
) -> Result<SimHost, Box<dyn std::error::Error>> {
    let mut host = SimHost::new(11);
    host.attach_game_data(gd.clone());
    let cloned = base_save.clone();
    let year = i32::try_from(cloned.session.year).unwrap_or(0);
    let season = u32::try_from(cloned.session.season.max(0)).unwrap_or(0);
    let rng_state = cloned.session.rng_state.parse::<u64>().unwrap_or(11);
    host.install_world_state(year, season, 11, rng_state, cloned.db, false);
    if let Ok(pid) = host.session().player_id.parse::<sim_core::PersonId>() {
        match pre_state {
            "mortal_base" => {
                let _ = host.db_mut().set_person_sect(pid, None);
                if let Some(p) = host.db_mut().people.get_mut(pid) {
                    p.sect_rank = None;
                    p.tu_vi = 0.0;
                    p.realm_index = 0;
                    p.stage = 0;
                    p.abode_grade = None;
                }
            }
            "mortal_hq" => {
                if let Some(s1) = sim_core::SectId::from_u32(1)
                    && let Some(hq) = host.db().sects.get(s1).and_then(|s| s.hq_place_id.clone())
                    && let Some(pl) = sim_state::parse_prefixed_id("l", &hq)
                {
                    let _ = host.db_mut().set_person_location(pid, Some(pl));
                }
            }
            "mortal_rich" => {
                let _ = host.db_mut().ledger.mint(
                    &Holder::Player,
                    100_000.0,
                    &sim_state::MoneyCause::Custom("test".to_owned()),
                );
            }
            "observer_plain" | "observer_sandbox" => {
                let _ = post_cmd(
                    &mut host,
                    Command::SetObserverMode {
                        enabled: true,
                        detach: true,
                    },
                )?;
                if pre_state == "observer_sandbox" {
                    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
                }
            }
            _ => {}
        }
    }
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn dispatch_god_vector(
    host: &mut SimHost,
    v: &ActionVector,
) -> Result<Reply, Box<dyn std::error::Error>> {
    let p = v.args.first().and_then(Value::as_object);
    let gs = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_str);
    let gf = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_f64);
    let gb = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_bool);

    let (t, s, a, txt, fl) = match v.action.as_str() {
        "grant_stones" => {
            let stale = p
                .and_then(|m| m.get("expected_state_revision"))
                .and_then(Value::as_i64)
                .filter(|&r| r < 0)
                .map(|r| format!("expected_state_revision:{r}"));
            (gs("target_id"), None, gf("amount"), stale, None)
        }
        "drain_stones" => (gs("target_id"), None, gf("amount"), None, None),
        "spawn_item" => (
            gs("target_id"),
            None,
            gf("qty"),
            gs("template_id").map(str::to_owned),
            None,
        ),
        "transfer_artifact" => (gs("target_id"), gs("item_id"), None, None, None),
        "advance_realm" => (gs("target_id"), None, gf("realm_index"), None, None),
        "grant_technique" => (
            gs("target_id"),
            None,
            None,
            gs("technique_id").map(str::to_owned),
            None,
        ),
        "restore_vitality" | "trigger_tribulation" => (gs("target_id"), None, None, None, None),
        "adjust_lifespan" => (gs("target_id"), None, gf("delta_years"), None, None),
        "edit_trait" => match gs("add_trait") {
            Some(x) => (gs("target_id"), None, None, Some(x.to_owned()), Some(true)),
            None => (
                gs("target_id"),
                None,
                None,
                gs("remove_trait").map(str::to_owned),
                Some(false),
            ),
        },
        "trigger_event" => (
            gs("target_id"),
            None,
            None,
            gs("event_id").map(str::to_owned),
            None,
        ),
        "trigger_arc" => (
            gs("target_id"),
            None,
            None,
            gs("family").or_else(|| gs("family_id")).map(str::to_owned),
            None,
        ),
        "edit_tie" => (
            gs("a_id"),
            gs("b_id"),
            gf("strength"),
            gs("tie_kind").map(str::to_owned),
            None,
        ),
        "relocate_npc" => (gs("target_id"), gs("place_id"), None, None, None),
        "force_duel" => (gs("a_id"), gs("b_id"), None, None, None),
        "trigger_world_cycle" => (
            gs("region_id"),
            None,
            None,
            gs("cycle_id").map(str::to_owned),
            None,
        ),
        "shift_land_qi" => (gs("place_id"), None, gf("qi_mult"), None, gb("reset")),
        "edit_sect_politics" => {
            let act = gs("action").unwrap_or("");
            let spec = gs("relation").map_or_else(|| act.to_owned(), |r| format!("{act}:{r}"));
            (
                gs("sect_id"),
                gs("other_sect_id").or_else(|| gs("successor_id")),
                gf("loyalty"),
                Some(spec),
                None,
            )
        }
        "edit_sect_treasury" => (gs("sect_id"), None, gf("delta_stones"), None, None),
        "set_storyteller_rules" => (None, None, None, gs("preset").map(str::to_owned), None),
        "create_cultivator" => (
            None,
            gs("place_id"),
            gf("realm_index"),
            gs("name").map(str::to_owned),
            None,
        ),
        "drop_relic_lure" => (
            gs("place_id"),
            None,
            gf("tier"),
            gs("name").map(str::to_owned),
            None,
        ),
        "found_sect" => (
            gs("founder_id"),
            gs("place_id"),
            gf("treasury"),
            gs("name").map(str::to_owned),
            None,
        ),
        "shatter_sect" => (gs("sect_id"), None, None, None, None),
        "bless_bloodline" => (
            gs("target_id"),
            None,
            None,
            gs("lineage_name").map(str::to_owned),
            None,
        ),
        _ => (None, None, None, None, None),
    };
    post_cmd(
        host,
        Command::GodModeOp {
            op: v.action.clone(),
            target_id: t.map(str::to_owned),
            secondary_id: s.map(str::to_owned),
            amount: a,
            text: txt,
            flag: fl,
            params: None,
        },
    )
}

/// Snapshot of key world/player/target fields before & after dispatching an action vector.
struct StateSnapshot {
    abs_season: i64,
    player_tu_vi: f64,
    player_age: f64,
    player_loc: Option<String>,
    player_travel_job: bool,
    player_sect: Option<String>,
    player_lt: f64,
    sandbox_mode: bool,
    observer_mode: bool,
    people_n: usize,
    items_n: usize,
    events_n: usize,
    ties_n: usize,
    p1_lt: f64,
    p1_realm: i64,
    p1_lifespan_bonus: f64,
    p1_loc: Option<String>,
    i1_owner: Option<String>,
    s1_treasury: f64,
    s1_status: Option<String>,
}

fn capture_snapshot(host: &SimHost) -> StateSnapshot {
    let db = host.db();
    let pid = host.session().player_id.parse::<sim_core::PersonId>().ok();
    let player = pid.and_then(|id| db.people.get(id));
    let p1_id = sim_core::PersonId::from_u32(1);
    let p1 = p1_id.and_then(|id| db.people.get(id));
    let i1 = sim_core::ItemId::from_u32(1).and_then(|id| db.items.get(id));
    let s1_id = sim_core::SectId::from_u32(1);
    let s1 = s1_id.and_then(|id| db.sects.get(id));
    StateSnapshot {
        abs_season: i64::from(host.year()) * 4 + i64::from(host.season()),
        player_tu_vi: player.map_or(0.0, |p| p.tu_vi),
        player_age: player.map_or(0.0, |p| p.age),
        player_loc: player.and_then(|p| p.location_id.clone()),
        player_travel_job: player.is_some_and(|p| p.extras.contains_key("travel_job")),
        player_sect: player.and_then(|p| p.sect_id.clone()),
        player_lt: db.ledger.balance(&Holder::Player),
        sandbox_mode: host.session().playthrough_mode == "sandbox",
        observer_mode: host.session().playthrough_mode == "observer"
            || host.session().player_id.is_empty(),
        people_n: db.people.len(),
        items_n: db.items.len(),
        events_n: db.events.len(),
        ties_n: db.ties.len(),
        p1_lt: p1_id.map_or(0.0, |id| db.ledger.balance(&Holder::Npc(id))),
        p1_realm: p1.map_or(0, |p| p.realm_index),
        p1_lifespan_bonus: p1.map_or(0.0, |p| p.lifespan_bonus),
        p1_loc: p1.and_then(|p| p.location_id.clone()),
        i1_owner: i1.and_then(|it| it.owner_id.clone()),
        s1_treasury: s1_id.map_or(0.0, |id| db.ledger.balance(&Holder::Sect(id))),
        s1_status: s1.and_then(|s| s.status.clone()),
    }
}

fn verify_state_deltas(
    v: &ActionVector,
    before: &StateSnapshot,
    after: &StateSnapshot,
    got_ok: bool,
) -> Result<usize, String> {
    let mut assertions = 0usize;
    if !got_ok {
        if after.abs_season != before.abs_season {
            return Err(format!(
                "rejected vector {} mutated abs_season {} -> {}",
                v.vector_id, before.abs_season, after.abs_season
            ));
        }
        if after.people_n != before.people_n {
            return Err(format!(
                "rejected vector {} mutated people_n {} -> {}",
                v.vector_id, before.people_n, after.people_n
            ));
        }
        if after.sandbox_mode != before.sandbox_mode || after.observer_mode != before.observer_mode
        {
            return Err(format!(
                "rejected vector {} mutated mode flags sandbox={}->{}, obs={}->{}",
                v.vector_id,
                before.sandbox_mode,
                after.sandbox_mode,
                before.observer_mode,
                after.observer_mode
            ));
        }
        if (after.player_lt - before.player_lt).abs() > 1e-6 {
            return Err(format!(
                "rejected vector {} mutated player_lt {} -> {}",
                v.vector_id, before.player_lt, after.player_lt
            ));
        }
        return Ok(1);
    }

    let ksd = &v.key_state_delta;
    if ksd.contains_key("season") || ksd.contains_key("year") {
        if after.abs_season <= before.abs_season {
            return Err(format!(
                "vector {} expected abs_season advance: {} -> {}",
                v.vector_id, before.abs_season, after.abs_season
            ));
        }
        assertions += 1;
    }
    if let Some(age_d) = ksd
        .get("age")
        .and_then(|x| x.get("delta"))
        .and_then(Value::as_f64)
        && age_d > 0.0
    {
        if after.player_age <= before.player_age {
            return Err(format!(
                "vector {} expected age increase: {} -> {}",
                v.vector_id, before.player_age, after.player_age
            ));
        }
        assertions += 1;
    }
    if v.vector_id == "v001_cultivate_ok" {
        if after.player_tu_vi <= before.player_tu_vi {
            return Err(format!(
                "vector {} expected tu_vi gain: {} -> {}",
                v.vector_id, before.player_tu_vi, after.player_tu_vi
            ));
        }
        assertions += 1;
    }
    if let Some(exp_loc) = ksd
        .get("loc")
        .and_then(|x| x.get("to"))
        .and_then(Value::as_str)
    {
        if after.player_loc.as_deref() != Some(exp_loc) && !after.player_travel_job {
            return Err(format!(
                "vector {} expected loc={exp_loc} or active travel_job, got {:?}",
                v.vector_id, after.player_loc
            ));
        }
        assertions += 1;
    }
    if let Some(exp_sect) = ksd
        .get("sect")
        .and_then(|x| x.get("to"))
        .and_then(Value::as_str)
    {
        if after.player_sect.as_deref() != Some(exp_sect) {
            return Err(format!(
                "vector {} expected sect={exp_sect}, got {:?}",
                v.vector_id, after.player_sect
            ));
        }
        assertions += 1;
    }
    if ksd
        .get("sandbox")
        .and_then(|x| x.get("to"))
        .and_then(Value::as_bool)
        == Some(true)
    {
        if !after.sandbox_mode {
            return Err(format!("vector {} expected sandbox_mode=true", v.vector_id));
        }
        assertions += 1;
    }
    if ksd
        .get("obs")
        .and_then(|x| x.get("to"))
        .and_then(Value::as_bool)
        == Some(true)
    {
        if !after.observer_mode {
            return Err(format!(
                "vector {} expected observer_mode=true",
                v.vector_id
            ));
        }
        assertions += 1;
    }
    let is_turn_tick = ksd.contains_key("season") || ksd.contains_key("year");
    if (is_turn_tick || v.family == "observer_god_mode")
        && let Some(ev_d) = ksd
            .get("events_n")
            .and_then(|x| x.get("delta"))
            .and_then(Value::as_f64)
    {
        if ev_d > 0.0 && after.events_n <= before.events_n {
            return Err(format!(
                "vector {} expected events_n increase: {} -> {}",
                v.vector_id, before.events_n, after.events_n
            ));
        }
        if ev_d < 0.0 && after.events_n >= before.events_n {
            return Err(format!(
                "vector {} expected events_n decrease: {} -> {}",
                v.vector_id, before.events_n, after.events_n
            ));
        }
        if ev_d.abs() > 1e-9 {
            assertions += 1;
        }
    }
    if !is_turn_tick
        && let Some(it_d) = ksd
            .get("items_n")
            .and_then(|x| x.get("delta"))
            .and_then(Value::as_f64)
    {
        if it_d > 0.0 && after.items_n <= before.items_n {
            return Err(format!(
                "vector {} expected items_n increase: {} -> {}",
                v.vector_id, before.items_n, after.items_n
            ));
        }
        if it_d < 0.0 && after.items_n >= before.items_n {
            return Err(format!(
                "vector {} expected items_n decrease: {} -> {}",
                v.vector_id, before.items_n, after.items_n
            ));
        }
        if it_d.abs() > 1e-9 {
            assertions += 1;
        }
    }
    if let Some(lt_d) = ksd
        .get("lt")
        .and_then(|x| x.get("delta"))
        .and_then(Value::as_f64)
        && lt_d < 0.0
    {
        if after.player_lt >= before.player_lt {
            return Err(format!(
                "vector {} expected player_lt decrease: {} -> {}",
                v.vector_id, before.player_lt, after.player_lt
            ));
        }
        assertions += 1;
    }
    if !is_turn_tick
        && let Some(ties_d) = ksd
            .get("ties_n")
            .and_then(|x| x.get("delta"))
            .and_then(Value::as_f64)
    {
        if ties_d < 0.0 && after.ties_n >= before.ties_n {
            return Err(format!(
                "vector {} expected ties_n decrease: {} -> {}",
                v.vector_id, before.ties_n, after.ties_n
            ));
        }
        if ties_d > 0.0 && after.ties_n <= before.ties_n {
            return Err(format!(
                "vector {} expected ties_n increase: {} -> {}",
                v.vector_id, before.ties_n, after.ties_n
            ));
        }
        if ties_d.abs() > 1e-9 {
            assertions += 1;
        }
    }
    match v.vector_id.as_str() {
        "v185_grant_stones_ok" => {
            if ((after.p1_lt - before.p1_lt) - v.money_ledger_delta).abs() > 1e-6 {
                return Err(format!(
                    "v185_grant_stones_ok expected p1_lt delta {}, got {}",
                    v.money_ledger_delta,
                    after.p1_lt - before.p1_lt
                ));
            }
            assertions += 1;
        }
        "v187_drain_stones_ok" => {
            if ((after.p1_lt - before.p1_lt) - v.money_ledger_delta).abs() > 1e-6 {
                return Err(format!(
                    "v187_drain_stones_ok expected p1_lt delta {}, got {}",
                    v.money_ledger_delta,
                    after.p1_lt - before.p1_lt
                ));
            }
            assertions += 1;
        }
        "v191_transfer_artifact_ok" => {
            if after.i1_owner.as_deref() != Some("p1000") {
                return Err(format!(
                    "v191_transfer_artifact_ok expected i1 owner p1000, got {:?}",
                    after.i1_owner
                ));
            }
            assertions += 1;
        }
        "v193_advance_realm_ok" => {
            if after.p1_realm < 3 || after.p1_realm < before.p1_realm {
                return Err(format!(
                    "v193_advance_realm_ok expected p1 realm >= 3, got {} -> {}",
                    before.p1_realm, after.p1_realm
                ));
            }
            assertions += 1;
        }
        "v199_adjust_lifespan_ok" => {
            if after.p1_lifespan_bonus <= before.p1_lifespan_bonus {
                return Err(format!(
                    "v199_adjust_lifespan_ok expected lifespan_bonus increase: {} -> {}",
                    before.p1_lifespan_bonus, after.p1_lifespan_bonus
                ));
            }
            assertions += 1;
        }
        "v211_relocate_npc_ok" => {
            if after.p1_loc.as_deref() != Some("l1") {
                return Err(format!(
                    "v211_relocate_npc_ok expected p1 loc l1, got {:?}",
                    after.p1_loc
                ));
            }
            assertions += 1;
        }
        "v221_edit_sect_treasury_ok" => {
            if ((after.s1_treasury - before.s1_treasury) - v.money_ledger_delta).abs() > 1e-6 {
                return Err(format!(
                    "v221_edit_sect_treasury_ok expected s1 treasury delta {}, got {}",
                    v.money_ledger_delta,
                    after.s1_treasury - before.s1_treasury
                ));
            }
            assertions += 1;
        }
        "v225_create_cultivator_ok" => {
            if after.people_n != before.people_n + 1 {
                return Err(format!(
                    "v225_create_cultivator_ok expected people_n + 1: {} -> {}",
                    before.people_n, after.people_n
                ));
            }
            assertions += 1;
        }
        "v227_drop_relic_lure_ok" => {
            if after.items_n <= before.items_n {
                return Err(format!(
                    "v227_drop_relic_lure_ok expected items_n increase: {} -> {}",
                    before.items_n, after.items_n
                ));
            }
            assertions += 1;
        }
        "v231_shatter_sect_ok" => {
            if after.s1_status == before.s1_status {
                return Err(format!(
                    "v231_shatter_sect_ok expected s1 status transition, remained {:?}",
                    after.s1_status
                ));
            }
            assertions += 1;
        }
        _ => {}
    }
    Ok(assertions)
}

/// What one worker saw while replaying its share of the vectors.
#[derive(Default)]
struct Tally {
    tested: usize,
    matched_n: usize,
    delta_assertions: usize,
    ui_shell_gates: usize,
    pending_hits: usize,
    max_gap: f64,
    unique_actions: BTreeSet<String>,
    by_family: BTreeMap<String, (usize, usize)>,
}

impl Tally {
    fn merge(mut self, other: Self) -> Self {
        self.tested += other.tested;
        self.matched_n += other.matched_n;
        self.delta_assertions += other.delta_assertions;
        self.ui_shell_gates += other.ui_shell_gates;
        self.pending_hits += other.pending_hits;
        self.max_gap = self.max_gap.max(other.max_gap);
        self.unique_actions.extend(other.unique_actions);
        for (family, (seen, ok)) in other.by_family {
            let e = self.by_family.entry(family).or_insert((0, 0));
            e.0 += seen;
            e.1 += ok;
        }
        self
    }
}

fn replay_vectors<'a>(
    gd: &Arc<GameData>,
    base_save: &ImportedSave,
    vectors: impl Iterator<Item = &'a ActionVector>,
    real_start_id: u32,
) -> Result<Tally, Box<dyn std::error::Error>> {
    let mut t = Tally::default();
    for vec_entry in vectors {
        t.unique_actions.insert(vec_entry.action.clone());
        let mut host = make_host(gd, base_save, &vec_entry.pre_state_id)?;
        // Vectors whose oracle fixture expects `event_waiting` require an active pending event
        // (absent from `y200_prestate.json`); inject one so `sim-session` genuinely rejects them.
        if vec_entry.error_or_reason == "event_waiting" {
            host.session_mut().pending_event =
                json!({"id": "ev_gate_test", "template_id": "ev_gate_test"});
        }
        // `v155_harvest_ref` (`harvest -1` batch harvest-all under `RC16-5A-33`) tests skipping
        // immature 0.3-year herbs; `y200_prestate.json` stores them at 1.28 years, so align age.
        if vec_entry.vector_id == "v155_harvest_ref" {
            let p_str = host.session().player_id.clone();
            let herb_ids: Vec<sim_core::ItemId> =
                host.db()
                    .items_by_owner(&p_str)
                    .iter()
                    .copied()
                    .filter(|&iid| {
                        host.db().items.get(iid).is_some_and(|it| {
                            it.kind.as_deref() == Some("herb") && it.plot.is_some()
                        })
                    })
                    .collect();
            for iid in herb_ids {
                if let Some(it) = host.db_mut().items.get_mut(iid) {
                    it.age = Some(0.3);
                }
            }
        }
        let before_snap = capture_snapshot(&host);
        let reply = if vec_entry.family == "observer_god_mode"
            && GOD_MODE_OPS.contains(&vec_entry.action.as_str())
        {
            dispatch_god_vector(&mut host, vec_entry)?
        } else {
            let cmd = map_vector_to_command(vec_entry, real_start_id)?;
            post_cmd(&mut host, cmd)?
        };
        let after_snap = capture_snapshot(&host);
        let (got_ok, err_code) = match &reply {
            Reply::Error { error } => (false, error.code.as_str()),
            _ => (true, ""),
        };
        if matches!(
            err_code,
            "wave3c_pending" | "pending_lane_4b" | "wave4_pending"
        ) {
            t.pending_hits += 1;
        }
        let gap = host.db().ledger_gap().abs();
        t.max_gap = t.max_gap.max(gap);
        assert!(
            gap < 1e-5,
            "vector {} exceeded ledger gap: {gap}",
            vec_entry.vector_id
        );
        host.db()
            .audit()
            .map_err(|e| format!("vector {} broke audit: {e}", vec_entry.vector_id))?;

        t.tested += 1;
        let entry = t
            .by_family
            .entry(vec_entry.family.clone())
            .or_insert((0, 0));
        entry.0 += 1;
        let is_ui_shell_gate = matches!(
            vec_entry.vector_id.as_str(),
            "v002_cultivate_ref" | "v004_explore_ref"
        ) && matches!(
            vec_entry.args.first().and_then(Value::as_str),
            Some("gate_blocked_menu" | "gate_blocked_window")
        );
        if is_ui_shell_gate {
            t.ui_shell_gates += 1;
            continue;
        }
        let ok_match = if vec_entry.error_or_reason == "event_waiting" {
            !got_ok && err_code == "event_waiting"
        } else if vec_entry.vector_id == "v133_toggle_great_project_access_ok" {
            // Wave 13 `RC5A-P1-09`: `toggle_great_project_access(..., false)` now enforces owner/elder auth symmetrically.
            !got_ok && err_code == "forbidden"
        } else if got_ok != vec_entry.ok {
            false
        } else if !got_ok && !vec_entry.error_or_reason.is_empty() {
            if vec_entry.family == "observer_god_mode" {
                err_code == vec_entry.error_or_reason
            } else {
                !err_code.is_empty()
            }
        } else {
            true
        };
        if ok_match {
            let checked = verify_state_deltas(vec_entry, &before_snap, &after_snap, got_ok)
                .map_err(|e| format!("state delta violation: {e}"))?;
            t.delta_assertions += checked;
            t.matched_n += 1;
            entry.1 += 1;
        } else {
            let _ = writeln!(
                std::io::stderr(),
                "[action_vectors_oracle] mismatch {}: exp={}({}) got={}({})",
                vec_entry.vector_id,
                vec_entry.ok,
                vec_entry.error_or_reason,
                got_ok,
                err_code
            );
        }
    }
    Ok(t)
}

#[test]
fn all_234_action_vectors_across_196_actions_pass_with_zero_stubs()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let base_save = import_godot_json_save(y200_json.as_bytes())?;
    let fixture_text = read_text("../../tests/sim-oracle-tests/fixtures/action_vectors.json")?;
    let fixture: ActionVectorsFixture = serde_json::from_str(&fixture_text)?;

    let real_start_id = sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map)
        .ok()
        .and_then(|g| {
            let meta = sim_rules::dao::VariantMeta::from_game_data(&gd);
            let pid = base_save
                .session
                .player_id
                .parse::<sim_core::PersonId>()
                .ok()?;
            let person = base_save.db.people.get(pid)?;
            let root = sim_session::views::extract_root_state(person);
            g.starts_for(&root, &meta)
                .into_iter()
                .next()
                .or_else(|| g.start_of.keys().next().copied())
        })
        .unwrap_or(0);

    // Every vector starts from its own copy of the pre-state, so they replay independently;
    // spread them over worker threads, one interleaved share each.
    let workers = std::thread::available_parallelism()
        .map_or(4, std::num::NonZeroUsize::get)
        .clamp(1, 8);
    let tallies = std::thread::scope(|scope| {
        let handles: Vec<_> = (0..workers)
            .map(|w| {
                let (gd, base_save, vectors) = (&gd, &base_save, &fixture.vectors);
                scope.spawn(move || {
                    let share = vectors.iter().skip(w).step_by(workers);
                    replay_vectors(gd, base_save, share, real_start_id).map_err(|e| e.to_string())
                })
            })
            .collect();
        handles
            .into_iter()
            .map(|h| h.join().map_err(|_| "replay worker panicked".to_owned())?)
            .collect::<Result<Vec<Tally>, String>>()
    })?;
    let Tally {
        tested,
        matched_n,
        delta_assertions,
        ui_shell_gates,
        pending_hits,
        max_gap,
        unique_actions,
        by_family,
    } = tallies.into_iter().fold(Tally::default(), Tally::merge);

    assert_eq!(pending_hits, 0, "found remaining pending stubs!");
    assert_eq!(tested, 234, "expected 234/234 vectors tested, got {tested}");
    assert_eq!(
        unique_actions.len(),
        196,
        "expected 196/196 actions, got {}",
        unique_actions.len()
    );
    assert_eq!(
        ui_shell_gates, 2,
        "expected exactly 2 UI-layer shell gate vectors (v002 menu, v004 window)"
    );
    assert!(
        delta_assertions >= 225,
        "expected >= 225 real state-delta & non-mutation assertions, got {delta_assertions}"
    );
    let sim_vectors = tested - ui_shell_gates;
    let _ = writeln!(
        std::io::stderr(),
        "[action_vectors_oracle] tested={tested}/234 sim_matched={matched_n}/{sim_vectors} delta_assertions={delta_assertions} ui_shell_gates={ui_shell_gates} actions={}/196 pending_stubs={pending_hits} max_gap={max_gap:.2e} families={by_family:?}",
        unique_actions.len()
    );
    assert_eq!(
        matched_n, sim_vectors,
        "expected {sim_vectors}/{sim_vectors} sim-layer matches, got {matched_n}"
    );
    Ok(())
}

#[test]
fn formation_board_two_poles_has_two_slots_and_mutual_feed_links()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let base_save = import_godot_json_save(y200_json.as_bytes())?;
    let mut host = make_host(&gd, &base_save, "mortal_base")?;
    if let Ok(pid) = host.session().player_id.parse::<sim_core::PersonId>()
        && let Some(p) = host.db_mut().people.get_mut(pid)
    {
        p.known_diagrams.push(json!("luong_nghi"));
    }
    let set_rep = post_cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "default".to_owned(),
            diagram_id: "luong_nghi".to_owned(),
        },
    )?;
    assert!(
        matches!(set_rep, Reply::ActionAck { .. }),
        "expected SetDiagram ok for luong_nghi, got {set_rep:?}"
    );
    let view_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::FormationBoard {
            person_id: None,
            preset_slot: "default".to_owned(),
        },
        locale: Some("en".to_owned()),
    })?;
    match serde_json::from_slice::<Reply>(&host.post(&view_req))? {
        Reply::FormationBoard(fb) => {
            assert_eq!(fb.active_diagram_id.as_deref(), Some("luong_nghi"));
            assert_eq!(fb.diagrams.len(), 50);
            let two_poles = fb
                .diagrams
                .iter()
                .find(|d| d.id == "luong_nghi")
                .ok_or("missing luong_nghi diagram")?;
            assert_eq!(two_poles.slot_count, 2);
            assert_eq!(fb.slots.len(), 2);
            assert_eq!(fb.slots[0].polarity, "plus");
            assert_eq!(fb.slots[1].polarity, "plus");
            assert_eq!(fb.slots[0].feeds_to, vec![1]);
            assert_eq!(fb.slots[1].feeds_to, vec![0]);
            assert!((fb.qi_reserve_share - 0.03).abs() < 1e-9);
        }
        other => panic!("expected FormationBoard, got {other:?}"),
    }
    Ok(())
}
