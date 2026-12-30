//! Wave 27R story helpers: event check-talisman consumption, GP owner-vs-visitor access toggle,
//! Succession abode re-attunement, and full Rebirth continuation.

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{DataVal, PersonRecord};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};
#[path = "story_talisman.rs"]
mod story_talisman;
pub(crate) use story_talisman::{apply_event_check_talisman, find_owned_event_check_talisman};

use sim_world::provinces::great_projects::{
    check_gp_access, compute_gp_use_fee, paying_sect, rec_owner_player_id,
};

use crate::actions::{ActionCtx, ack, err, parse_person_id, push_story_event};
use crate::lifecycle::apply_custom_birth_to_person;
use crate::worldgen::normalize_birth_mode;

/// Full options for [`super::story_life::succeed_life_cmd_full`].
#[derive(Debug, Default, Clone, Copy)]
pub struct SucceedLifeOpts<'a> {
    pub heir_id: Option<&'a str>,
    pub inherit_abode: Option<bool>,
    pub reattune_abode: Option<bool>,
    pub priority_item_ids: Option<&'a [String]>,
    pub extra_perks: Option<u32>,
    pub rebirth_name: Option<&'a str>,
    pub rebirth_gender: Option<&'a str>,
    pub rebirth_birth_mode: Option<&'a str>,
    pub rebirth_origin_id: Option<&'a str>,
    pub rebirth_custom_talents: Option<&'a BTreeMap<String, f64>>,
    pub rebirth_custom_purities: Option<&'a BTreeMap<String, f64>>,
    pub rebirth_custom_variants: Option<&'a Vec<String>>,
}

impl SucceedLifeOpts<'_> {
    /// Returns `true` when any explicit Rebirth field was submitted.
    #[must_use]
    pub fn has_rebirth_request(&self) -> bool {
        self.rebirth_name.is_some()
            || self.rebirth_gender.is_some()
            || self.rebirth_birth_mode.is_some()
            || self.rebirth_origin_id.is_some()
            || self.rebirth_custom_talents.is_some()
            || self.rebirth_custom_purities.is_some()
            || self.rebirth_custom_variants.is_some()
    }
}

/// Consumes 1 unit of the used event check talisman and clears the transient event-talisman flags.
pub(super) fn finish_event_check_talisman(
    db: &mut WorldDb,
    root_id: &str,
    consumed_iid: Option<ItemId>,
) {
    if let Some(iid) = consumed_iid {
        let qty = db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
        if qty <= 1.0 {
            let _ = db.remove_item(iid);
        } else if let Some(it) = db.items.get_mut(iid) {
            it.qty = Some(qty - 1.0);
        }
    }
    if let Some(pid) = parse_person_id(root_id)
        && let Some(p) = db.people.get_mut(pid)
    {
        p.extras.shift_remove("utility_talisman:event");
        p.extras.shift_remove("utility_talisman_item:event");
    }
}

/// Handles owner `public_access` toggle vs visitor personal pass toggle inside `GreatProjectAction`.
pub(super) fn handle_gp_access_action(
    project_id: &str,
    verb: &str,
    arg: Option<&str>,
    amount_lt: f64,
    pid: PersonId,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let p_str = pid.to_string();
    let (p_sect, p_sid, p_rank) = ctx
        .db
        .people
        .get(pid)
        .map_or((None, None, String::new()), |p| {
            (
                p.sect_id.clone(),
                p.parsed_sect_id(),
                p.sect_rank.clone().unwrap_or_default(),
            )
        });
    let is_sect_leader = matches!(
        p_rank.as_str(),
        "tong_chu" | "pho_tong_chu" | "thai_thuong" | "truong_lao"
    );
    let Some((is_owner_auth, cur_public)) =
        ctx.db
            .great_projects
            .get(&project_id.to_owned())
            .map(|rec| {
                let founder = rec_owner_player_id(rec) == Some(p_str.as_str())
                    || rec.extras.get("founder_person_id").and_then(Value::as_str)
                        == Some(p_str.as_str());
                let holder_sid = paying_sect(ctx.db, rec);
                let founder_sect_match = rec
                    .founder_sect_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .is_some_and(|fs| p_sect.as_deref().filter(|s| !s.is_empty()) == Some(fs));
                let sect_auth = is_sect_leader
                    && if let Some(h) = holder_sid {
                        Some(h) == p_sid
                    } else {
                        founder_sect_match && rec_owner_player_id(rec).is_none()
                    };
                let default_pub = rec_owner_player_id(rec).is_none();
                let pub_open = rec
                    .extras
                    .get("public_access")
                    .or_else(|| rec.extras.get("access_open"))
                    .and_then(Value::as_bool)
                    .unwrap_or(default_pub);
                (founder || sect_auth, pub_open)
            })
    else {
        return err("missing_place", "missing_place");
    };

    let explicit_bool = arg.and_then(|s| match s.trim().to_ascii_lowercase().as_str() {
        "true" | "1" | "on" | "open" => Some(true),
        "false" | "0" | "off" | "close" | "closed" => Some(false),
        _ => None,
    });
    let is_owner_mode = matches!(verb, "toggle_public_access" | "public_access")
        || (verb == "toggle_great_project_access" && arg != Some("pass") && is_owner_auth);

    if is_owner_mode {
        if !is_owner_auth {
            return err(
                "forbidden",
                "Only the founder or owning sect elder may change public access.",
            );
        }
        let next_open = explicit_bool.unwrap_or(if amount_lt > 0.0 {
            true
        } else if amount_lt < 0.0 {
            false
        } else {
            !cur_public
        });
        if let Some(rec) = ctx.db.great_projects.get_mut(&project_id.to_owned()) {
            rec.extras
                .insert("public_access".to_owned(), Value::Bool(next_open));
            rec.extras
                .insert("access_open".to_owned(), Value::Bool(next_open));
        }
        return ack(
            "great_project_action",
            format!("{project_id}: public_access={next_open}"),
        );
    }

    // Visitor personal access pass toggle (`p.gp_access_toggles[project_id]`).
    let cur_pass = ctx.db.people.get(pid).is_some_and(|p| {
        p.gp_access_toggles
            .as_ref()
            .or_else(|| p.extras.get("gp_access_toggles"))
            .and_then(Value::as_object)
            .and_then(|m| m.get(project_id))
            .is_some_and(|v| !matches!(v, Value::Null | Value::Bool(false)))
    });
    let next_pass = explicit_bool.unwrap_or(if amount_lt > 0.0 {
        true
    } else if amount_lt < 0.0 {
        false
    } else {
        !cur_pass
    });
    let abs_s = ctx.abs_season();
    let mut charged_toll = 0.0_f64;
    if next_pass && let Some(rec) = ctx.db.great_projects.get(&project_id.to_owned()).cloned() {
        // RC-W5AR5-05: delegate ALL visitor/pass access rules strictly to `check_gp_access`
        // (unblocks sect members/lords/patrons on closed monuments; refuses incomplete/unpaid).
        if let Err(reason) = check_gp_access(ctx.db, &rec, pid) {
            return err(reason, format!("Access pass refused: {reason}."));
        }
        // T-044 / RC-W5AR5-09: collect Great Project public_access toll via MoneyLedger,
        // checking both active toggle and persisted `extras["gp_access_paid"]` against OFF->ON double-billing.
        let already_paid_season = ctx.db.people.get(pid).is_some_and(|p| {
            let toggle_paid = p
                .gp_access_toggles
                .as_ref()
                .or_else(|| p.extras.get("gp_access_toggles"))
                .and_then(Value::as_object)
                .and_then(|m| m.get(project_id))
                .and_then(Value::as_i64)
                == Some(abs_s);
            let receipt_paid = p
                .extras
                .get("gp_access_paid")
                .and_then(Value::as_object)
                .and_then(|m| m.get(project_id))
                .and_then(Value::as_i64)
                == Some(abs_s);
            toggle_paid || receipt_paid
        });
        let fee = compute_gp_use_fee(ctx.db, ctx.game_data, &rec, pid) as f64;
        if fee > 0.0 && !already_paid_season {
            let payer = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&payer) + 1e-9 < fee {
                return err(
                    "insufficient_stones",
                    format!("Access toll requires {fee:.0} LT."),
                );
            }
            let cause = MoneyCause::Moved("gp_access_toll".to_owned());
            let pay_res = if let Some(h_sid) = paying_sect(ctx.db, &rec) {
                ctx.db
                    .ledger
                    .transfer(&payer, &Holder::Sect(h_sid), fee, &cause)
                    .map(|_| ())
            } else if let Some(owner_pid) = rec_owner_player_id(&rec)
                .and_then(parse_person_id)
                .filter(|&opid| opid != pid && ctx.db.people.get(opid).is_some_and(|p| p.alive))
            {
                let recipient = ctx.holder_of(owner_pid);
                ctx.db
                    .ledger
                    .transfer(&payer, &recipient, fee, &cause)
                    .map(|_| ())
            } else {
                ctx.db
                    .ledger
                    .burn(
                        &payer,
                        fee,
                        &MoneyCause::Custom("gp_access_toll".to_owned()),
                    )
                    .map(|_| ())
            };
            if let Err(e) = pay_res {
                return err("insufficient_stones", e.to_string());
            }
            charged_toll = fee;
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut toggles = p
            .gp_access_toggles
            .as_ref()
            .or_else(|| p.extras.get("gp_access_toggles"))
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        if next_pass {
            toggles.insert(project_id.to_owned(), json!(abs_s));
        } else {
            toggles.remove(project_id);
        }
        p.gp_access_toggles = (!toggles.is_empty()).then_some(Value::Object(toggles));
        p.extras.shift_remove("gp_access_toggles");
        if charged_toll > 0.0 {
            let mut paid = p
                .extras
                .get("gp_access_paid")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            paid.insert(project_id.to_owned(), json!(abs_s));
            p.extras
                .insert("gp_access_paid".to_owned(), Value::Object(paid));
        }
    }
    let msg = if charged_toll > 0.0 {
        format!("{project_id}: player_pass={next_pass} (toll={charged_toll:.0} LT)")
    } else {
        format!("{project_id}: player_pass={next_pass}")
    };
    ack("great_project_action", msg)
}

/// Computes the canonical re-attunement fee matching `views/lifecycle_extra.rs`.
#[must_use]
pub(super) fn abode_reattune_fee_lt(orig_grade: i64) -> f64 {
    if orig_grade <= 0 {
        return 0.0;
    }
    50.0 * f64::from(1_u32 << ((orig_grade - 1).clamp(0, 4) as u32))
}

/// Releases `old_pid`'s cave abode when the player declines abode inheritance (`inherit_abode == Some(false)`).
pub(super) fn release_declined_abode(db: &mut WorldDb, old_pid: PersonId) {
    let old_str = old_pid.to_string();
    let old_home = db.people.get(old_pid).and_then(|p| p.home_id.clone());
    if let Some(home_s) = old_home.as_deref()
        && let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", home_s)
        && let Some(pl) = db.places.get_mut(pl_id)
    {
        let owned = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("owner"))
            .and_then(Value::as_str)
            == Some(old_str.as_str());
        if owned {
            if let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
                && let Some(ab) = qi.get_mut("abode").and_then(Value::as_object_mut)
            {
                ab.insert("owner".to_owned(), Value::String(String::new()));
                ab.insert("grade".to_owned(), json!(0));
                ab.insert("state".to_owned(), Value::String("ruin".to_owned()));
            }
            if pl.owner_key.as_ref().and_then(Value::as_str) == Some(old_str.as_str()) {
                pl.owner_key = None;
            }
        }
    }
    if let Some(old) = db.people.get_mut(old_pid) {
        old.abode_grade = Some(0);
        old.abode_slot = None;
        old.home_id = None;
    }
}

/// Restores an inherited abode from `(orig_grade - 1)` back to `orig_grade` on the heir and place
/// after burning `fee` from the heir's settled purse.
pub(super) fn apply_reattune_full_grade(
    db: &mut WorldDb,
    next_pid: PersonId,
    orig_grade: i64,
    fee: f64,
) -> Result<i64, String> {
    let heir_holder = if db.ledger.player_id() == Some(next_pid) {
        Holder::Player
    } else {
        Holder::Npc(next_pid)
    };
    if fee > 0.0 {
        if db.ledger.balance(&heir_holder) + 1e-9 < fee {
            return Err(format!(
                "Need {fee:.0} LT to re-attune the cave abode at full grade."
            ));
        }
        db.ledger
            .burn(
                &heir_holder,
                fee,
                &MoneyCause::Custom("abode_reattune".to_owned()),
            )
            .map_err(|e| e.to_string())?;
    }
    let home_s = db.people.get(next_pid).and_then(|p| p.home_id.clone());
    if let Some(np) = db.people.get_mut(next_pid) {
        np.abode_grade = Some(orig_grade);
        np.abode_unpaid = Some(0);
        np.extras.shift_remove("abode_reattune_needed");
        np.extras.shift_remove("abode_reattune_seasons");
        np.extras
            .insert("abode_reattuned".to_owned(), Value::Bool(true));
    }
    if let Some(hs) = home_s.as_deref()
        && let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", hs)
        && let Some(pl) = db.places.get_mut(pl_id)
        && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
        && let Some(ab) = qi.get_mut("abode").and_then(Value::as_object_mut)
    {
        ab.insert("grade".to_owned(), json!(orig_grade));
    }
    Ok(orig_grade)
}

/// Executes Continue-mode Rebirth when `heir_id` is `None` and rebirth fields are provided.
pub(super) fn execute_rebirth_succession(
    old_pid: PersonId,
    opts: &SucceedLifeOpts<'_>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let extra_perk_cnt = opts.extra_perks.unwrap_or(0).min(10);
    let karma_cost = i64::from(extra_perk_cnt);
    if ctx.session.karma < karma_cost {
        return err(
            "insufficient_karma",
            format!("Need {karma_cost} Karma (have {}).", ctx.session.karma),
        );
    }
    if !crate::actions::can_alloc_table_ids(ctx.db, "people", 1) {
        return err("alloc_failed", "Could not allocate reborn character ID.");
    }
    let snap = (ctx.db.clone(), ctx.session.clone(), *ctx.observer_mode);
    let prev_killer =
        crate::ticker::helpers_state::resolve_known_killer(ctx.session, ctx.db.people.get(old_pid));
    let (prev_realm, prev_name, prev_age, prev_cause, prev_origin, prev_birth_mode) =
        ctx.db.people.get(old_pid).map_or(
            (
                0,
                String::new(),
                0.0,
                String::new(),
                "wanderer".to_owned(),
                "thien_dinh".to_owned(),
            ),
            |p| {
                (
                    p.realm_index,
                    p.name.clone(),
                    p.age,
                    p.death_cause.clone().unwrap_or_default(),
                    p.origin
                        .as_deref()
                        .or_else(|| p.extras.get("origin").and_then(Value::as_str))
                        .unwrap_or("wanderer")
                        .to_owned(),
                    p.birth_mode
                        .as_deref()
                        .filter(|s| !s.is_empty())
                        .unwrap_or("thien_dinh")
                        .to_owned(),
                )
            },
        );
    ctx.session.karma -= karma_cost;

    // RC3A-02: Finalize deferred death world effects BEFORE `release_declined_abode` (so Step 4 GP
    // unpaid & Step 5 abode `layer1` cleanup still see `old.home_id` & non-ruin abode) and BEFORE
    // `try_switch_player(Some(new_pid))` so dead `old_pid` never retains non-zero stones.
    let settle_cause = if prev_cause.is_empty() {
        "rebirth"
    } else {
        prev_cause.as_str()
    };
    crate::actions::turn_cult::settle_player_death_world_effects(
        crate::actions::turn_cult::PlayerDeathSettlement {
            db: ctx.db,
            gd: ctx.game_data,
            pid: old_pid,
            year: ctx.year,
            season: ctx.season,
            cause: settle_cause,
            killer_id: prev_killer,
            defer_for_continue_heir: false,
            ties_cfg: None,
            econ_cfg: None,
        },
    );
    let rem_p = if ctx.db.ledger.player_id() == Some(old_pid) {
        ctx.db.ledger.balance(&Holder::Player)
    } else {
        0.0
    };
    let rem_npc = ctx.db.ledger.balance(&Holder::Npc(old_pid));
    if rem_p > 0.0 || rem_npc > 0.0 {
        (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
        return err(
            "ledger_invariant",
            format!(
                "Failed to settle predecessor purse before rebirth (rem={:.2})",
                rem_p + rem_npc
            ),
        );
    }

    release_declined_abode(ctx.db, old_pid);
    if let Some(old) = ctx.db.people.get_mut(old_pid) {
        old.insect_colonies = None;
        old.equipped = None;
        old.equip_slots = None;
        old.extras
            .insert("prior_player".to_owned(), Value::Bool(true));
        for stale in [
            "sealing_job",
            "multi_job",
            "pending_project_name",
            "extra_perk_picks",
        ] {
            old.extras.shift_remove(stale);
        }
        let dyn_old: Vec<String> = old
            .extras
            .keys()
            .filter(|k| {
                k.starts_with("utility_talisman:") || k.starts_with("utility_talisman_item:")
            })
            .cloned()
            .collect();
        for k in dyn_old {
            old.extras.shift_remove(&k);
        }
    }
    ctx.db.world.extras.shift_remove("ascension_ids");
    let remove_escrow = ctx
        .db
        .world
        .extras
        .get_mut("w_succession_escrow")
        .is_some_and(|esc| {
            esc.shift_remove("ascension_heirlooms");
            esc.is_empty() || (esc.len() == 1 && esc.contains_key("id"))
        });
    if remove_escrow {
        ctx.db.world.extras.shift_remove("w_succession_escrow");
    }

    let Some(new_pid) = PersonId::from_u32(ctx.db.alloc_id("people")) else {
        (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
        return err("alloc_failed", "Could not allocate reborn character ID.");
    };

    let origin_id = opts
        .rebirth_origin_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("tan_tu")
        .to_owned();
    let birth_mode = opts
        .rebirth_birth_mode
        .and_then(normalize_birth_mode)
        .unwrap_or_else(|| "thien_dinh".to_owned());
    let gender = opts
        .rebirth_gender
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("m")
        .to_owned();
    let name = opts
        .rebirth_name
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Vô Danh")
        .to_owned();
    let start_place = ctx
        .db
        .places
        .iter()
        .find(|(_, pl)| pl.hidden != Some(true))
        .map(|(lid, _)| format!("l{}", lid.get()));
    let mut person = PersonRecord {
        id: new_pid.to_string(),
        name: name.clone(),
        alive: true,
        is_player: false,
        age: 16.0,
        realm_index: 0,
        stage: 0,
        level: 1,
        level_peak: 1,
        vitality: 1.0,
        gender: Some(gender.clone()),
        origin: Some(origin_id.clone()),
        birth_mode: Some(birth_mode.clone()),
        location_id: start_place.clone(),
        linh_can: Some(json!({
            "elements": {"kim": 45.0, "moc": 45.0, "thuy": 45.0},
            "variants": {},
            "road": {},
        })),
        thien_phu: Some(sim_data::ThienPhuRecord::default()),
        season_time_used: Some(0.0),
        extras: OrdMap::new(),
        ..PersonRecord::default()
    };
    if birth_mode == "tu_dinh" {
        apply_custom_birth_to_person(
            &mut person,
            ctx.game_data,
            opts.rebirth_custom_talents,
            opts.rebirth_custom_purities,
            opts.rebirth_custom_variants.map(Vec::as_slice),
        );
    }
    if extra_perk_cnt > 0 {
        person
            .extras
            .insert("extra_perk_picks".to_owned(), json!(extra_perk_cnt));
    }
    ctx.db.upsert_person(new_pid, person);
    if let Err(e) = ctx.db.try_switch_player(Some(new_pid)) {
        (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
        return err(
            "ledger_invariant",
            format!("Failed to switch player ledger state on rebirth: {e}"),
        );
    }
    let start_lt = match origin_id.as_str() {
        "gia_toc" => 120.0,
        "tong_mon" => 65.0,
        _ => 30.0,
    };
    if let Err(e) = ctx.db.ledger.mint(
        &Holder::Player,
        start_lt,
        &MoneyCause::Custom("rebirth_origin".to_owned()),
    ) {
        (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
        return err(
            "ledger_invariant",
            format!("Failed to mint rebirth origin stones: {e}"),
        );
    }

    ctx.session.past_ties.push(json!({
        "kind": "rebirth", "from_id": old_pid.to_string(), "from_name": prev_name,
        "to_id": new_pid.to_string(), "year": ctx.year,
        "name": prev_name, "realm": prev_realm, "age": prev_age,
        "death_cause": prev_cause, "origin": prev_origin,
    }));
    crate::codex_discovery::record_codex_knowledge_secrets_for_predecessor(
        ctx.session,
        ctx.db,
        old_pid,
    );
    *ctx.observer_mode = false;
    ctx.session.playthrough_mode = "continue".to_owned();
    ctx.session.playthrough_status = "active".to_owned();
    ctx.session.player_id = new_pid.to_string();
    crate::actions::observer::clear_deferred_continue_succession(ctx.db);
    if ctx.db.world.w_observer_state.is_some() {
        crate::lifecycle::sync_observer_session_mode(ctx.db, ctx.session, false);
    }
    ctx.session.start_realm_this_life = 0;
    ctx.session.life_over = false;
    ctx.session.is_heir_life = false;
    ctx.session.k_new_this_life = 0;
    ctx.session.recognition_used = 0;
    ctx.session.co_duyen_used.clear();
    ctx.session.season_time_used = 0.0;
    ctx.session.frontend.focus_baselines.clear();
    ctx.session.frontend.once_per_bottleneck = false;
    ctx.session.frontend.once_per_lifespan = false;
    let can_write_codex = !ctx.session.cheated
        && prev_birth_mode == "thien_dinh"
        && !crate::ticker::helpers_state::is_sandbox_authorized(ctx.session, ctx.db);
    super::story_life_baselines::reset_knowledge_for_succession(
        ctx.db,
        ctx.session,
        ctx.game_data,
        old_pid,
        new_pid,
        can_write_codex,
    );
    super::story_life_baselines::clear_stale_session_heir_baselines(ctx.session);
    crate::codex_discovery::record_codex_player_variants(ctx.session, ctx.db);
    ctx.session.epitaph.clear();
    ctx.session.last_death.clear();
    ctx.session.pending_event = Value::Null;
    ctx.session.pending_meta = Value::Null;
    ctx.session.pending_tribulation_reward = Value::Null;
    ctx.session.pending_mercy = Value::Null;
    ctx.session.pending_perk_offer.clear();
    ctx.session.pending_perk_context.clear();
    ctx.session.pending_way_glimpse = Value::Null;
    ctx.db
        .world
        .extras
        .shift_remove(&sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned());
    ctx.session.continue_generation = ctx.session.continue_generation.max(1).saturating_add(1);
    if !ctx.session.cheated
        && birth_mode == "thien_dinh"
        && !crate::ticker::helpers_state::is_sandbox_authorized(ctx.session, ctx.db)
    {
        ctx.session.fated_continue_generation = ctx
            .session
            .fated_continue_generation
            .max(1)
            .saturating_add(1);
    }

    // Roll 1 + extra_perks destiny perk offer(s) for the reborn life.
    if let Some(gd) = ctx.game_data
        && let Some(list) = gd
            .character_edges
            .sections
            .get("perks")
            .and_then(DataVal::as_list)
    {
        let mut seen_pool = std::collections::BTreeSet::new();
        let all_perks: Vec<String> = list
            .iter()
            .filter_map(|entry| entry.get("id").and_then(DataVal::as_str))
            .filter(|id| seen_pool.insert((*id).to_owned()))
            .map(str::to_owned)
            .collect();
        let offer_cnt = 1 + extra_perk_cnt as usize;
        for idx in 0..offer_cnt {
            let mut pool = all_perks.clone();
            if pool.is_empty() {
                break;
            }
            let mut picks = Vec::new();
            let want = pool.len().min(3);
            for _ in 0..want {
                let r = (ctx.rng.randf() * pool.len() as f32) as usize;
                picks.push(pool.remove(r.min(pool.len() - 1)));
            }
            ctx.session.pending_perk_offer.push(json!({
                "offer_id": format!("rebirth_{}_{}_{}", ctx.session.continue_generation, new_pid, idx),
                "root_id": new_pid.to_string(),
                "options": picks,
            }));
        }
        if !ctx.session.pending_perk_offer.is_empty() {
            ctx.session.pending_perk_context = "rebirth".to_owned();
        }
    }

    push_story_event(
        ctx,
        "rebirth",
        None,
        format!("Reborn as {name} ({new_pid}) with origin '{origin_id}'."),
        true,
        vec![Value::String(new_pid.to_string())],
        Vec::new(),
    );
    ack(
        "succeed_life",
        format!("reborn as {new_pid} (name={name}, origin={origin_id}, karma_spent={karma_cost})"),
    )
}
