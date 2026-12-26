//! Great Sect Tournament host/incumbent metadata, participant claiming, and player 1v1
//! nonlethal challenge settlement (`RC4B-P1-13`, `RC4B-P2-09`, `IC-W14-M2-06`).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, SectId};
use sim_data::{EventFlagRecord, EventRecord, ItemRecord};
use sim_rules::text::ProseComposer;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_world::{
    memories::record_memory,
    sects::members::change_standing,
    tick_ctx::{ActorClaims, TickCtx},
};

use super::select::{
    claim_evergreen_actor, pick_host_sect, pick_tournament_contenders, release_evergreen_actor,
    release_evergreen_actor_db_only,
};
use super::state::{EvergreenState, load_state, save_state};
use super::{CYCLE_GRAND_GATHERING, OPEN_TOURNAMENT_UNTIL_KEY};

/// World ledger key holding host sect, venue, incumbent contender, and challenge state (`RC4B-P1-13`).
pub const OPEN_TOURNAMENT_META_KEY: &str = "open_tournament_meta";

/// Outcome of resolving a player's nonlethal 1v1 Great Sect Tournament challenge
/// (`RC4B-P1-13`, `IC-W14-M2-06`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct TournamentChallengeOutcome {
    /// True when the challenge resolved cleanly.
    pub ok: bool,
    /// Refusal reason when `ok == false`.
    pub reason: String,
    /// True when the player won the nonlethal bout.
    pub player_won: bool,
    /// Host sect ID (`"s<N>"`), if any.
    pub host_sect_id: String,
    /// Incumbent contender ID (`"p<N>"`), if any.
    pub incumbent_id: String,
    /// Winner person ID (`"p<N>"`).
    pub winner_id: String,
    /// Conserved spirit stones paid from host sect treasury / market pool (never minted).
    pub prize_lt_gained: f64,
    /// Host sect standing delta awarded.
    pub host_standing_delta: f64,
    /// Host sect contribution awarded.
    pub host_contrib_gained: f64,
    /// Tournament renown / reputation awarded.
    pub renown_gained: i64,
    /// Commemorative champion relic item ID (when `player_won == true`).
    pub prize_relic_id: String,
    /// Champion title string (when `player_won == true`).
    pub champion_title: String,
    /// Logged chronicle event ID, if any.
    pub event_id: String,
}

fn refuse_challenge(reason: &str) -> TournamentChallengeOutcome {
    TournamentChallengeOutcome {
        ok: false,
        reason: reason.to_owned(),
        ..TournamentChallengeOutcome::default()
    }
}

pub(super) struct TournamentOpenReq<'a> {
    pub(super) count: u32,
    pub(super) region_hint: &'a str,
    pub(super) forced: bool,
}

/// Opens a Great Sect Tournament, storing host sect & incumbent contender on
/// `w_world_ledgers["open_tournament_meta"]`, claiming participants cleanly in both
/// `ActorClaims` and `w_npc_arcs["actor_claims"]`, and preserving existing
/// `tournament_participants` when a tournament is already open (`RC4B-P1-13`, `RC4B-P2-09`).
pub(super) fn open_sect_tournament(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    st: &mut EvergreenState,
    req: &TournamentOpenReq<'_>,
    lrng: &mut GodotPcg32,
    ctx: &TickCtx,
) -> (String, String, Vec<PersonId>, Vec<String>) {
    let count = req.count;
    let region_hint = req.region_hint;
    let forced = req.forced;
    let expires = ctx.abs_season + 4;
    let host_sid = pick_host_sect(db, region_hint, lrng);
    let (host_sect_id, host_sect_name, venue_place_id) =
        host_sid.and_then(|sid| db.sects.get(sid)).map_or_else(
            || (String::new(), "Trung Châu".to_owned(), String::new()),
            |s| {
                (
                    s.id.clone(),
                    s.name.clone(),
                    s.hq_place_id.clone().unwrap_or_default(),
                )
            },
        );
    let venue_place_name = if !venue_place_id.is_empty() {
        crate::data_cache::parse_place_id_any(&venue_place_id)
            .and_then(|pid| db.places.get(pid))
            .map_or_else(|| host_sect_name.clone(), |pl| pl.name.clone())
    } else {
        host_sect_name.clone()
    };

    let contenders = pick_tournament_contenders(db, claims, ctx.abs_season, 3);
    let mut claimed_ids: Vec<PersonId> = Vec::new();
    for &cid in &contenders {
        if claim_evergreen_actor(db, claims, cid, expires) {
            claimed_ids.push(cid);
        }
    }
    let contender_id_strs: Vec<String> = claimed_ids.iter().map(ToString::to_string).collect();
    let (incumbent_id, incumbent_name, incumbent_realm) = claimed_ids
        .first()
        .and_then(|&pid| db.people.get(pid))
        .map_or_else(
            || (String::new(), String::new(), 0_i64),
            |p| (p.id.clone(), p.name.clone(), p.realm_index),
        );

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    let already_open = ledgers
        .get("open_tournament")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    // Preserve `tournament_participants` when `open_tournament` is already `true` (`RC4B-P2-09`).
    if !already_open {
        ledgers.shift_remove("tournament_participants");
    }
    ledgers.insert("open_tournament".to_owned(), Value::Bool(true));
    let prev_until = ledgers
        .get(OPEN_TOURNAMENT_UNTIL_KEY)
        .and_then(Value::as_i64)
        .unwrap_or(-1);
    let next_until = if already_open {
        prev_until.max(expires)
    } else {
        expires
    };
    ledgers.insert(OPEN_TOURNAMENT_UNTIL_KEY.to_owned(), json!(next_until));
    if !already_open || !ledgers.contains_key(OPEN_TOURNAMENT_META_KEY) {
        ledgers.insert(
            OPEN_TOURNAMENT_META_KEY.to_owned(),
            json!({
                "status": "announced",
                "occurrence": count,
                "cycle_index": count + 1,
                "host_sect_id": host_sect_id,
                "host_sect_name": host_sect_name,
                "place_id": venue_place_id,
                "place_name": venue_place_name,
                "incumbent_id": incumbent_id,
                "incumbent_name": incumbent_name,
                "incumbent_realm_index": incumbent_realm,
                "contender_ids": contender_id_strs,
                "opened_season": ctx.abs_season,
                "expires_season": next_until,
                "player_challenged": false,
            }),
        );
    }

    st.active_cycles.push(json!({
        "cycle_id": CYCLE_GRAND_GATHERING,
        "kind": "sect_tournament",
        "occurrence": count,
        "forced": forced,
        "host_sect_id": host_sect_id,
        "place_id": venue_place_id,
        "incumbent_id": incumbent_id,
        "contender_ids": contender_id_strs,
        "expires_season": expires,
    }));

    let (vi, en) = ProseComposer::compose_evergreen(
        &format!("tour_open:{count}"),
        "sect_tournament",
        &host_sect_name,
        ctx.year,
    );
    let places = (!venue_place_id.is_empty())
        .then_some(vec![venue_place_id])
        .unwrap_or_default();
    (vi, en, claimed_ids, places)
}

fn pay_tournament_prize_conserved(
    db: &mut WorldDb,
    player_id: PersonId,
    player_realm: i64,
    host_sect_id: &str,
    venue_place_id: &str,
) -> f64 {
    const PRIZE_CAPS: [f64; 5] = [40.0, 160.0, 600.0, 2_400.0, 9_000.0];
    let cap_v = PRIZE_CAPS[player_realm.clamp(0, 4) as usize];
    let to = if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    };
    let cause = MoneyCause::Moved("tournament_prize".to_owned());

    if !host_sect_id.is_empty()
        && let Ok(hsid) = host_sect_id.parse::<SectId>()
        && db
            .sects
            .get(hsid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        let h_bal = db.ledger.balance(&Holder::Sect(hsid)).max(0.0);
        let want = (h_bal * 0.05).min(cap_v).floor();
        if want >= 1.0
            && let Ok(got) = db.ledger.transfer(&Holder::Sect(hsid), &to, want, &cause)
            && got >= 1.0
        {
            return got;
        }
    }

    let mk_opt = crate::quests::stage_items::resolve_active_market_fallback(
        db,
        (!venue_place_id.is_empty()).then_some(venue_place_id),
    );
    if let Some(mk_s) = mk_opt {
        let mk = MarketKey(mk_s);
        let floor = db.ledger.pool_reserve_floor(&mk);
        let avail = (db.ledger.balance(&Holder::Pool(mk.clone())) - floor).max(0.0);
        let want = if avail * 0.05 >= 1.0 {
            (avail * 0.05).min(cap_v).floor()
        } else {
            avail.min(cap_v).floor()
        };
        if want >= 1.0
            && let Ok(got) =
                db.ledger
                    .transfer_above_floor(&Holder::Pool(mk), &to, want, floor, &cause)
        {
            return got;
        }
    }
    0.0
}

struct ChampionAwardCtx<'a> {
    player_id: PersonId,
    player_realm: i64,
    player_sect_id: &'a str,
    host_sect_id: &'a str,
    host_sect_name: &'a str,
    venue_place_id: &'a str,
    cycle_index: u64,
    year: i32,
}

fn award_tournament_victory(
    db: &mut WorldDb,
    ac: &ChampionAwardCtx<'_>,
) -> (i64, f64, f64, f64, String, String) {
    let renown_gained = 35_i64;
    let champion_title = format!("Grand Tournament Champion ({})", ac.host_sect_name);
    let mut host_standing_delta = 0.0_f64;
    let mut host_contrib_gained = 0.0_f64;

    if !ac.host_sect_id.is_empty()
        && let Ok(hsid) = ac.host_sect_id.parse::<SectId>()
        && db.sects.get(hsid).is_some()
    {
        host_standing_delta = if ac.player_sect_id == ac.host_sect_id {
            12.0
        } else {
            10.0
        };
        host_contrib_gained = 80.0;
        let _ = change_standing(
            db,
            hsid,
            ac.player_id,
            host_standing_delta,
            host_contrib_gained,
        );
    }

    let prize_lt_gained = pay_tournament_prize_conserved(
        db,
        ac.player_id,
        ac.player_realm,
        ac.host_sect_id,
        ac.venue_place_id,
    );

    let player_id_str = ac.player_id.to_string();
    let mut prize_relic_id = String::new();
    if let Some(iid) = ItemId::from_u32(db.alloc_id("items")) {
        let mut r_extras = OrdMap::new();
        r_extras.insert("tournament_relic".to_owned(), Value::Bool(true));
        r_extras.insert("tournament_cycle_index".to_owned(), json!(ac.cycle_index));
        r_extras.insert("tournament_year".to_owned(), json!(ac.year));
        r_extras.insert(
            "tournament_host_sect_id".to_owned(),
            Value::String(ac.host_sect_id.to_owned()),
        );
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(player_id_str.clone()),
                kind: Some("artifact".to_owned()),
                name: Some(format!("Champion Medallion — {}", ac.host_sect_name)),
                tier: Some(ac.player_realm.clamp(0, 4)),
                grade: Some((1 + ac.player_realm.clamp(0, 4) / 2).min(2)),
                qty: Some(1.0),
                value: Some(0.0),
                extras: r_extras,
                ..ItemRecord::default()
            },
        );
        prize_relic_id = iid.to_string();
    }

    if let Some(p) = db.people.get_mut(ac.player_id) {
        let mut iflags = p
            .interaction_flags
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let next_renown = iflags
            .get("tournament_renown")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + renown_gained;
        let next_wins = iflags
            .get("tournament_wins")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + 1;
        iflags.insert("tournament_renown".to_owned(), json!(next_renown));
        iflags.insert("tournament_wins".to_owned(), json!(next_wins));
        iflags.insert("tournament_champion".to_owned(), Value::Bool(true));
        iflags.insert(
            "tournament_champion_title".to_owned(),
            Value::String(champion_title.clone()),
        );
        iflags.insert("last_tournament_year".to_owned(), json!(ac.year));
        iflags.insert(
            "last_tournament_host_sect_id".to_owned(),
            Value::String(ac.host_sect_id.to_owned()),
        );
        if !prize_relic_id.is_empty() {
            iflags.insert(
                "last_tournament_relic_id".to_owned(),
                Value::String(prize_relic_id.clone()),
            );
        }
        p.interaction_flags = Some(Value::Object(iflags));

        let mut miles = p
            .player_milestones
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        miles.insert(
            "evergreen_tournament_champion".to_owned(),
            Value::Bool(true),
        );
        miles.insert(
            format!("evergreen_tournament_win_{}", ac.cycle_index),
            Value::Bool(true),
        );
        p.player_milestones = Some(Value::Object(miles));

        let cur_rep = p
            .extras
            .get("reputation")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        p.extras.insert(
            "reputation".to_owned(),
            json!(cur_rep + renown_gained as f64),
        );
        p.extras
            .insert("evergreen_champion".to_owned(), Value::Bool(true));
        p.extras
            .insert("tournament_champion".to_owned(), Value::Bool(true));
        p.extras
            .insert("tournament_renown".to_owned(), json!(next_renown));
        p.extras
            .insert("tournament_wins".to_owned(), json!(next_wins));
        p.extras.insert(
            "tournament_champion_title".to_owned(),
            Value::String(champion_title.clone()),
        );
    }

    db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_tournament_champion_player".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_tournament_champion_player".to_owned(),
        value: json!({
            "player_id": player_id_str,
            "year": ac.year,
            "host_sect_id": ac.host_sect_id,
            "title": champion_title,
        }),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    record_memory(
        db,
        ac.player_id,
        json!({ "yr": ac.year, "kind": "tournament_champion" }),
    );
    (
        renown_gained,
        host_standing_delta,
        host_contrib_gained,
        prize_lt_gained,
        prize_relic_id,
        champion_title,
    )
}

/// Resolves the player's optional nonlethal 1v1 Great Sect Tournament challenge against the
/// incumbent contender (`evergreen_world_cycles.gd:2545-2775`, `RC4B-P1-13`, `IC-W14-M2-06`).
///
/// Thin wrapper delegating `claims = None` to [`resolve_player_tournament_challenge_with_claims`].
pub fn resolve_player_tournament_challenge(
    db: &mut WorldDb,
    player_id: PersonId,
    won: bool,
    abs_season: i64,
) -> TournamentChallengeOutcome {
    resolve_player_tournament_challenge_with_claims(db, None, player_id, won, abs_season)
}

/// Claim-aware tournament challenge settlement (`IC-W15-M2-06`, `RC15-4B-P1-04`, `RC15-4B-P3-09`).
///
/// Enforces player co-location with `venue_place_id` (when non-empty), pays a strictly conserved
/// prize purse, and releases all contender/incumbent claims from BOTH persisted
/// `w_npc_arcs["actor_claims"]` and live `ActorClaims` (when `Some`).
pub fn resolve_player_tournament_challenge_with_claims(
    db: &mut WorldDb,
    mut claims: Option<&mut ActorClaims>,
    player_id: PersonId,
    won: bool,
    abs_season: i64,
) -> TournamentChallengeOutcome {
    let Some((player_alive, player_name, player_realm, player_sect_id, player_loc_id)) =
        db.people.get(player_id).map(|p| {
            (
                p.alive,
                p.name.clone(),
                p.realm_index,
                p.sect_id.clone().unwrap_or_default(),
                p.location_id.clone().unwrap_or_default(),
            )
        })
    else {
        return refuse_challenge("player_unavailable");
    };
    if !player_alive {
        return refuse_challenge("player_unavailable");
    }

    let (is_open, until_opt, meta_opt) =
        db.world
            .w_world_ledgers
            .as_ref()
            .map_or((false, None, None), |l| {
                (
                    l.get("open_tournament")
                        .and_then(Value::as_bool)
                        .unwrap_or(false),
                    l.get(OPEN_TOURNAMENT_UNTIL_KEY)
                        .or_else(|| l.get("open_tournament_expires"))
                        .and_then(Value::as_i64),
                    l.get(OPEN_TOURNAMENT_META_KEY).cloned(),
                )
            });
    if !is_open {
        return refuse_challenge("no_open_tournament");
    }
    if let Some(exp) = until_opt
        && abs_season >= exp
    {
        return refuse_challenge("window_expired");
    }
    if meta_opt.as_ref().is_some_and(|m| {
        m.get("status").and_then(Value::as_str) == Some("settled")
            || m.get("player_challenged")
                .and_then(Value::as_bool)
                .unwrap_or(false)
    }) {
        return refuse_challenge("tournament_already_settled");
    }

    let meta = meta_opt.unwrap_or_else(|| json!({}));
    let host_sect_id = meta
        .get("host_sect_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let host_sect_name = meta
        .get("host_sect_name")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map_or_else(
            || {
                host_sect_id
                    .parse::<SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .map_or_else(|| "Trung Châu".to_owned(), |s| s.name.clone())
            },
            str::to_owned,
        );
    let venue_place_id = meta
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if !venue_place_id.is_empty() && player_loc_id != venue_place_id {
        return refuse_challenge("not_at_venue");
    }
    let cycle_index = meta.get("cycle_index").and_then(Value::as_u64).unwrap_or(1);

    if !host_sect_id.is_empty()
        && let Ok(hsid) = host_sect_id.parse::<SectId>()
    {
        if !db
            .sects
            .get(hsid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
        {
            return refuse_challenge("host_sect_fallen");
        }
        let skey = format!("{host_sect_id}:{player_id}");
        if let Some(srec) = db.standing.get(&skey) {
            let expelled = srec
                .extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if expelled || srec.standing <= -30.0 {
                return refuse_challenge("hostile_to_host_sect");
            }
        }
    }

    let contender_ids: Vec<String> = meta
        .get("contender_ids")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let mut incumbent_id = meta
        .get("incumbent_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if !incumbent_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.alive)
    {
        incumbent_id = contender_ids
            .iter()
            .find(|cid| {
                cid.parse::<PersonId>()
                    .ok()
                    .and_then(|pid| db.people.get(pid))
                    .is_some_and(|p| p.alive && !p.is_player)
            })
            .cloned()
            .unwrap_or_default();
    }
    let incumbent_name = incumbent_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .map_or_else(|| incumbent_id.clone(), |p| p.name.clone());

    let year = (abs_season / 4) as i32;
    let season = abs_season.rem_euclid(4);
    let player_id_str = player_id.to_string();
    let winner_id = if won {
        player_id_str.clone()
    } else {
        incumbent_id.clone()
    };

    let (
        renown_gained,
        host_standing_delta,
        host_contrib_gained,
        prize_lt_gained,
        prize_relic_id,
        champion_title,
    ) = if won {
        award_tournament_victory(
            db,
            &ChampionAwardCtx {
                player_id,
                player_realm,
                player_sect_id: &player_sect_id,
                host_sect_id: &host_sect_id,
                host_sect_name: &host_sect_name,
                venue_place_id: &venue_place_id,
                cycle_index,
                year,
            },
        )
    } else {
        (0, 0.0, 0.0, 0.0, String::new(), String::new())
    };

    for cid_s in &contender_ids {
        if let Ok(cid) = cid_s.parse::<PersonId>() {
            if let Some(c) = claims.as_mut() {
                release_evergreen_actor(db, c, cid);
            } else {
                release_evergreen_actor_db_only(db, cid);
            }
        }
    }
    if let Ok(inc_pid) = incumbent_id.parse::<PersonId>() {
        if let Some(c) = claims {
            release_evergreen_actor(db, c, inc_pid);
        } else {
            release_evergreen_actor_db_only(db, inc_pid);
        }
    }

    let mut st = load_state(db);
    if !winner_id.is_empty() {
        st.last_champion_id = winner_id.clone();
    }
    st.active_cycles
        .retain(|c| c.get("kind").and_then(Value::as_str) != Some("sect_tournament"));
    save_state(db, &st);

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert("open_tournament".to_owned(), Value::Bool(false));
    ledgers.shift_remove("tournament_participants");
    ledgers.shift_remove(OPEN_TOURNAMENT_UNTIL_KEY);
    ledgers.shift_remove("open_tournament_expires");
    let mut settled_meta = meta.as_object().cloned().unwrap_or_default();
    settled_meta.insert("status".to_owned(), Value::String("settled".to_owned()));
    settled_meta.insert("player_challenged".to_owned(), Value::Bool(true));
    settled_meta.insert("player_won".to_owned(), Value::Bool(won));
    settled_meta.insert("winner_id".to_owned(), Value::String(winner_id.clone()));
    settled_meta.insert("settled_season".to_owned(), json!(abs_season));
    ledgers.insert(
        OPEN_TOURNAMENT_META_KEY.to_owned(),
        Value::Object(settled_meta),
    );

    let mut event_id = String::new();
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        let vi = if won {
            format!(
                "Năm {year}, tại Đại Hội Tông Môn {host_sect_name}, {player_name} hạ gục thủ lôi {incumbent_name}, đoạt danh hiệu khôi thủ!"
            )
        } else {
            format!(
                "Năm {year}, tại Đại Hội Tông Môn {host_sect_name}, {player_name} khiêu chiến bất thành, {incumbent_name} giữ vững ngôi khôi thủ."
            )
        };
        let en = if won {
            format!(
                "In year {year}, at the {host_sect_name} Great Sect Tournament, {player_name} defeated incumbent {incumbent_name} to claim the championship!"
            )
        } else {
            format!(
                "In year {year}, at the {host_sect_name} Great Sect Tournament, incumbent {incumbent_name} turned back {player_name}'s challenge."
            )
        };
        let mut tp = OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(vi));
        tp.insert("en".to_owned(), Value::String(en.clone()));
        let mut ppl = vec![Value::String(player_id_str)];
        if !incumbent_id.is_empty() {
            ppl.push(Value::String(incumbent_id.clone()));
        }
        let places = (!venue_place_id.is_empty())
            .then_some(vec![Value::String(venue_place_id)])
            .unwrap_or_default();
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season,
                event_type: Some("evergreen_sect_tournament_settled".to_owned()),
                kind: Some(CYCLE_GRAND_GATHERING.to_owned()),
                text: en,
                text_params: Some(tp),
                news: Some(true),
                people: ppl,
                places,
                data: Some(json!({
                    "cycle_id": "sect_tournament",
                    "player_challenged": true,
                    "player_won": won,
                    "nonlethal": true,
                    "host_sect_id": host_sect_id,
                    "incumbent_id": incumbent_id,
                    "winner_id": winner_id,
                    "prize_lt_gained": prize_lt_gained,
                })),
                ..EventRecord::default()
            },
        );
        event_id = eid.to_string();
    }

    TournamentChallengeOutcome {
        ok: true,
        reason: String::new(),
        player_won: won,
        host_sect_id,
        incumbent_id,
        winner_id,
        prize_lt_gained,
        host_standing_delta,
        host_contrib_gained,
        renown_gained,
        prize_relic_id,
        champion_title,
        event_id,
    }
}
