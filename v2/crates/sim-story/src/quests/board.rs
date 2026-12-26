//! Standing quest board management mirroring `quest_board.gd`.

use serde_json::Value;
use sim_core::{GodotPcg32, PersonId, PlaceId};
use sim_data::{DataVal, QuestBoardRecord};
use sim_state::WorldDb;

use crate::quests::generator::{QuestOffer, QuestOfferParams, QuestTemplate, generate_offer};
use crate::quests::service::is_active_status;

/// Default board capacity per settlement/sect hall (`quest_rules.json`).
const DEFAULT_BOARD_SIZE: usize = 3;

/// Canonical oracle `quest_rules.json["board_place_kinds"]` fallback (`RC6-04-P2-19`).
const DEFAULT_BOARD_PLACE_KINDS: &[&str] = &[
    "great_seat",
    "minor_seat",
    "sect_hall",
    "city",
    "market",
    "town",
    "thanh",
    "tran",
    "phuong_thi",
];

/// Returns `true` when `place_id` hosts a standing quest board (`quest_rules.json["board_place_kinds"]`).
#[must_use]
pub fn has_board(db: &WorldDb, place_id: &str) -> bool {
    let Some(pl_id) = parse_place_id(place_id) else {
        return false;
    };
    let Some(place) = db.places.get(pl_id) else {
        return false;
    };
    if place.bounties.unwrap_or(false)
        || place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
    {
        return true;
    }
    let Some(pk) = place.kind.as_deref().or(place.place_type.as_deref()) else {
        return false;
    };
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(list) = cached
            .quest_rules
            .config
            .get("board_place_kinds")
            .and_then(DataVal::as_list)
        && !list.is_empty()
    {
        return list.iter().any(|v| v.as_str() == Some(pk));
    }
    DEFAULT_BOARD_PLACE_KINDS.contains(&pk)
}

/// Lists all open quest offers currently posted on `place_id`'s board.
#[must_use]
pub fn list_board(db: &WorldDb, place_id: &str) -> Vec<QuestOffer> {
    let Some(rec) = db.quest_boards.get(&place_id.to_owned()) else {
        return Vec::new();
    };
    rec.slots
        .iter()
        .filter_map(|v| serde_json::from_value(v.clone()).ok())
        .collect()
}

/// Lists rumor leads posted on `place_id`'s board.
#[must_use]
pub fn list_rumor_leads(db: &WorldDb, place_id: &str) -> Vec<Value> {
    db.quest_boards
        .get(&place_id.to_owned())
        .map_or_else(Vec::new, |r| r.rumor_leads.clone())
}

/// Refreshes `place_id`'s quest board for `abs_season`, pruning stale targets, rotating 1 slot
/// every new season (`quest_board.gd:82`), passing per-board `spent_pairs` (`RC6-04-P1-20`),
/// forwarding `holder_sect` (`RC6-04-P1-22`), and posting gated Evergreen defense bounties
/// (`RC6-04-P0-05`, `RC6-04-P2-23`).
pub fn refresh_place_board(
    db: &mut WorldDb,
    place_id: &str,
    templates: &[QuestTemplate],
    applicant_realm: i64,
    seed: u64,
    abs_season: i64,
    board_size: usize,
) -> Vec<QuestOffer> {
    if !has_board(db, place_id) {
        return Vec::new();
    }
    let cap = if board_size == 0 {
        DEFAULT_BOARD_SIZE
    } else {
        board_size
    };
    let key = place_id.to_owned();
    let mut rec = db
        .quest_boards
        .get(&key)
        .cloned()
        .unwrap_or_else(|| QuestBoardRecord {
            id: key.clone(),
            place_id: key.clone(),
            last_refresh_season: -1,
            next_offer_idx: 0,
            rumor_leads: Vec::new(),
            slots: Vec::new(),
            spent_pairs: Value::Object(serde_json::Map::new()),
            extras: sim_core::OrdMap::new(),
        });

    // Preserve exact `<tpl_id>|<fact_id>` spent pairs without collapsing into template-wide bans (`RC6-04-P1-20`).
    let mut spent_pairs: Vec<String> = Vec::new();
    if let Some(spent) = rec.spent_pairs.as_object() {
        for (pair_k, active) in spent {
            if active.as_bool() == Some(true)
                && let Some((tpl_id, fact_id)) = pair_k.split_once('|')
                && !tpl_id.is_empty()
                && !fact_id.is_empty()
            {
                spent_pairs.push(pair_k.clone());
            }
        }
    }

    let mut offers: Vec<QuestOffer> = rec
        .slots
        .iter()
        .filter_map(|v| serde_json::from_value::<QuestOffer>(v.clone()).ok())
        .filter(|q| {
            offer_still_valid(db, q, abs_season)
                && !db.quests.contains_key(&q.id)
                && (q.fact_id.is_empty()
                    || !spent_pairs
                        .iter()
                        .any(|sp| sp == &format!("{}|{}", q.template_id, q.fact_id)))
        })
        .collect();

    let should_rotate = rec.last_refresh_season >= 0 && abs_season > rec.last_refresh_season;
    if should_rotate && offers.len() >= cap {
        offers.remove(0);
    }

    let mut open_tpls: Vec<String> = offers.iter().map(|q| q.template_id.clone()).collect();

    let (place_reg_opt, holder_sect) = parse_place_id(place_id)
        .and_then(|pid| db.places.get(pid))
        .map_or((None, String::new()), |pl| {
            let h = pl
                .holder
                .as_ref()
                .and_then(Value::as_str)
                .map(|s| s.strip_prefix("mk:").unwrap_or(s))
                .unwrap_or("")
                .to_owned();
            (pl.region_id.clone(), h)
        });

    // Surface canonical Evergreen defense bounty (`evergreen_beast_tide_defense`) gated by
    // per-occurrence `spent_pairs` (`RC4B-P1-01`), sized via Formula A (`RC4B-P1-03`),
    // with distinct Beast Tide vs Demonic Incursion text and `expires_season` deadline clamp.
    if let Some(ref reg_id) = place_reg_opt {
        let def_flag_name = format!("evergreen_defense_quest_region_{reg_id}");
        if crate::events::conditions::has_flag_active(db, "world", &def_flag_name, abs_season) {
            let def_flag = db
                .event_store
                .get_flag(&format!("flag:world|{def_flag_name}"));
            let def_tag = def_flag
                .and_then(|f| f.value.get("tag").and_then(Value::as_str))
                .filter(|s| !s.is_empty())
                .map_or_else(|| format!("evergreen_defense_{reg_id}"), str::to_owned);
            let crisis_kind = def_flag
                .and_then(|f| f.value.get("kind").and_then(Value::as_str))
                .unwrap_or("beast_tide");
            let is_demonic = crisis_kind == "demonic_incursion";
            let flag_expires = def_flag
                .and_then(|f| {
                    f.value
                        .get("expires_season")
                        .and_then(Value::as_i64)
                        .or(f.expires_season.filter(|&e| e >= 0))
                })
                .unwrap_or(abs_season + 4);
            let pair_canon = format!("evergreen_beast_tide_defense|{def_tag}");
            let pair_legacy = format!("evergreen_beast_tide_defense|defense:{reg_id}");
            let is_legacy_tag = def_tag == format!("evergreen_defense_{reg_id}");
            let already_spent = spent_pairs
                .iter()
                .any(|sp| sp == &pair_canon || (is_legacy_tag && sp == &pair_legacy));
            let already_open = open_tpls
                .iter()
                .any(|t| t == "evergreen_beast_tide_defense");
            let already_active_for_reg = db.quests.values().any(|q| {
                let st = q.fields.get("status").and_then(Value::as_str).unwrap_or("");
                let is_def = q
                    .fields
                    .get("evergreen_defense_quest")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
                    || q.fields.get("template_id").and_then(Value::as_str)
                        == Some("evergreen_beast_tide_defense");
                let q_reg = q
                    .fields
                    .get("crisis_region_id")
                    .and_then(Value::as_str)
                    .unwrap_or("");
                (is_active_status(st) || st == "offered") && is_def && q_reg == reg_id
            });
            let can_insert_slot =
                offers.len() < cap || should_rotate || rec.last_refresh_season < 0;
            if !already_spent && !already_open && !already_active_for_reg && can_insert_slot {
                if offers.len() >= cap {
                    offers.remove(0);
                }
                let is_vi = db
                    .world
                    .extras
                    .get("w_locale")
                    .and_then(|m| m.get("code"))
                    .and_then(Value::as_str)
                    == Some("vi");
                let reg_name = db
                    .regions
                    .iter()
                    .find(|(_, r)| r.id == *reg_id)
                    .map_or_else(|| reg_id.clone(), |(_, r)| r.name.clone());
                let place_name = parse_place_id(place_id)
                    .and_then(|pid| db.places.get(pid))
                    .map_or_else(|| place_id.to_owned(), |pl| pl.name.clone());
                let rem_s = (flag_expires - abs_season).clamp(2, 4);
                let deadline_season = (abs_season + rem_s).min(flag_expires.max(abs_season + 2));
                let deadline_span = (deadline_season - abs_season).max(1);
                let oid = rec.next_offer_idx;
                rec.next_offer_idx += 1;
                let def_stages = vec![
                    crate::quests::generator::QuestStageMeta {
                        kind: "visit".to_owned(),
                        title: if is_vi {
                            format!("Báo danh tại trạm phòng thủ {place_name}")
                        } else {
                            format!("Report to defense post at {place_name}")
                        },
                        window: Some(2),
                        place_id: place_id.to_owned(),
                        ..crate::quests::generator::QuestStageMeta::default()
                    },
                    crate::quests::generator::QuestStageMeta {
                        kind: "mission".to_owned(),
                        title: if is_demonic {
                            if is_vi {
                                format!("Trấn thủ {place_name} chống ma kiếp")
                            } else {
                                format!("Hold the Demonic Incursion defense line at {place_name}")
                            }
                        } else if is_vi {
                            format!("Trấn thủ {place_name} trước thú triều")
                        } else {
                            format!("Drive back the Beast Tide around {place_name}")
                        },
                        presence: "field".to_owned(),
                        seasons: 1,
                        window: Some(rem_s),
                        place_id: place_id.to_owned(),
                        ..crate::quests::generator::QuestStageMeta::default()
                    },
                ];
                let stage_kinds = vec!["visit".to_owned(), "mission".to_owned()];
                let (reward_stones, reward_tu_vi, budget) =
                    crate::quests::rewards::compute_formula_a_rewards_with_share(
                        "ordinary",
                        applicant_realm,
                        &def_stages,
                        &stage_kinds,
                        0,
                        1.0,
                        Some(0.40),
                    );
                let (title, objective) = if is_demonic {
                    (
                        if is_vi {
                            format!("Chống ma kiếp xâm lấn ({reg_name})")
                        } else {
                            format!("Defend Against Demonic Incursion ({reg_name})")
                        },
                        if is_vi {
                            format!("Tuần tra và trấn thủ {place_name} chống ma kiếp xâm lấn.")
                        } else {
                            format!("Patrol and defend {place_name} against the demonic incursion.")
                        },
                    )
                } else {
                    (
                        if is_vi {
                            format!("Đẩy lùi thú triều ({reg_name})")
                        } else {
                            format!("Repel Beast Tide ({reg_name})")
                        },
                        if is_vi {
                            format!("Tuần tra và trấn thủ {place_name} trước thú triều.")
                        } else {
                            format!("Patrol and defend {place_name} against the beast tide.")
                        },
                    )
                };
                offers.push(QuestOffer {
                    id: format!("q_def_{place_id}_{abs_season}_{oid}"),
                    template_id: "evergreen_beast_tide_defense".to_owned(),
                    kind: "ordinary".to_owned(),
                    source: "board".to_owned(),
                    title,
                    objective,
                    place_id: place_id.to_owned(),
                    sect_id: holder_sect.clone(),
                    reward_stones,
                    reward_tu_vi,
                    reward_standing: 6.0,
                    budget_b: budget.b,
                    deadline_span,
                    deadline_season,
                    total_stages: 2,
                    stage_kinds,
                    stages: def_stages,
                    evergreen_defense_quest: true,
                    crisis_region_id: reg_id.clone(),
                    fact_id: def_tag,
                    ..QuestOffer::default()
                });
                open_tpls.push("evergreen_beast_tide_defense".to_owned());
            }
        }
    }

    while offers.len() < cap {
        let params = QuestOfferParams {
            templates,
            source: "board",
            place_id,
            issuer_id: "",
            sect_id: &holder_sect,
            applicant_realm,
            seed,
            abs_season,
            offer_idx: rec.next_offer_idx,
            exclude_template_ids: &open_tpls,
            spent_pairs: &spent_pairs,
        };
        rec.next_offer_idx += 1;
        let Some(offer) = generate_offer(db, &params) else {
            break;
        };
        open_tpls.push(offer.template_id.clone());
        offers.push(offer);
    }

    refresh_rumor_leads(
        db,
        &mut rec,
        &RumorRefreshCtx {
            place_id,
            region_id: place_reg_opt.as_deref(),
            templates,
            applicant_realm,
            seed,
            abs_season,
            should_rotate,
        },
    );

    if rec.last_refresh_season < 0 || should_rotate {
        rec.last_refresh_season = abs_season;
    }
    rec.slots = offers
        .iter()
        .filter_map(|q| serde_json::to_value(q).ok())
        .collect();
    db.quest_boards.insert(key, rec);
    offers
}

struct RumorRefreshCtx<'a> {
    place_id: &'a str,
    region_id: Option<&'a str>,
    templates: &'a [QuestTemplate],
    applicant_realm: i64,
    seed: u64,
    abs_season: i64,
    should_rotate: bool,
}

fn rumor_lead_still_valid(db: &WorldDb, lead: &Value, abs_season: i64) -> bool {
    let exp = lead
        .get("expires_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if exp <= abs_season {
        return false;
    }
    let Some(npc_id) = lead
        .get("contact_npc_id")
        .or_else(|| lead.get("contact_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    else {
        return false;
    };
    let Some(p) = npc_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
    else {
        return false;
    };
    if !p.alive || crate::events::conditions_custom::attitude_of(p) <= -30 {
        return false;
    }
    let cpl = lead
        .get("contact_place_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or(p.location_id.as_deref());
    if let Some(pl_s) = cpl
        && parse_place_id(pl_s)
            .and_then(|id| db.places.get(id))
            .is_none_or(|pl| pl.hidden.unwrap_or(false))
    {
        return false;
    }
    true
}

fn render_major_lead_title(
    raw: &str,
    contact_name: &str,
    place_name: &str,
    sect_name: &str,
) -> String {
    let mut out = raw
        .replace("{offerer}", contact_name)
        .replace("{place}", place_name)
        .replace("{target_place}", place_name)
        .replace("{sect}", sect_name)
        .replace("{adversary}", "rival cultivator")
        .replace("{target_person}", contact_name);
    while let Some(lb) = out.find('{') {
        if let Some(rb) = out[lb + 1..].find('}') {
            out.replace_range(lb..=(lb + 1 + rb), "target");
        } else {
            break;
        }
    }
    out
}

/// Refreshes regional major rumor leads (`quest_board.gd:344-450`, `RC15-4B-P2-10`):
/// allows any living non-hostile regional patron regardless of realm, binds `template_id` and
/// `template_name` from an eligible `"major"` template, and never mixes generic world news.
fn refresh_rumor_leads(db: &WorldDb, rec: &mut QuestBoardRecord, ctx: &RumorRefreshCtx<'_>) {
    let max_major_leads =
        usize::try_from(crate::quests::service::rule_i64("board_major_rumor_leads_max", 1).max(0))
            .unwrap_or(1);
    let mut leads: Vec<Value> = rec
        .rumor_leads
        .iter()
        .filter(|l| rumor_lead_still_valid(db, l, ctx.abs_season))
        .cloned()
        .collect();
    if !leads.is_empty() && !ctx.should_rotate {
        rec.rumor_leads = leads;
        return;
    }
    while leads.len() > max_major_leads {
        leads.pop();
    }
    let cached = crate::data_cache::get_cached_story_data();
    let tpl_slice: &[QuestTemplate] = if !ctx.templates.is_empty() {
        ctx.templates
    } else if let Some(ref c) = cached {
        &c.quest_templates
    } else {
        &[]
    };
    let mut major_tpls: Vec<&QuestTemplate> = tpl_slice
        .iter()
        .filter(|t| {
            t.kind == "major"
                && t.realm_min <= ctx.applicant_realm
                && ctx.applicant_realm <= t.realm_max.max(t.realm_min)
                && t.offer_kinds.iter().any(|k| k == "person" || k == "sect")
        })
        .collect();
    major_tpls.sort_by(|a, b| a.id.cmp(&b.id));

    if leads.len() < max_major_leads
        && let Some(reg_id) = ctx.region_id
    {
        let mut cands: Vec<PersonId> = Vec::new();
        for &pid in db.living() {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if !p.alive
                || p.is_beast
                || p.is_player
                || crate::events::conditions_custom::attitude_of(p) <= -30
            {
                continue;
            }
            let Some(pl) = p
                .location_id
                .as_deref()
                .and_then(parse_place_id)
                .and_then(|id| db.places.get(id))
            else {
                continue;
            };
            if pl.hidden.unwrap_or(false) || pl.region_id.as_deref() != Some(reg_id) {
                continue;
            }
            let already_listed = leads.iter().any(|l| {
                l.get("contact_npc_id")
                    .or_else(|| l.get("contact_id"))
                    .and_then(Value::as_str)
                    == Some(p.id.as_str())
            });
            if !already_listed {
                cands.push(pid);
            }
        }
        cands.sort_by(|a, b| a.cmp_numeric(*b));
        let mut pairs: Vec<(PersonId, Option<&QuestTemplate>)> = Vec::new();
        let mut relaxed: Vec<(PersonId, Option<&QuestTemplate>)> = Vec::new();
        for &pid in &cands {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            let c_pl_kind = p
                .location_id
                .as_deref()
                .and_then(parse_place_id)
                .and_then(|id| db.places.get(id))
                .and_then(|pl| pl.kind.as_deref().or(pl.place_type.as_deref()))
                .unwrap_or("");
            let c_sid = p.sect_id.as_deref().unwrap_or("");
            let c_sect_ok = !c_sid.is_empty()
                && p.parsed_sect_id()
                    .and_then(|sid| db.sects.get(sid))
                    .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
            if major_tpls.is_empty() {
                pairs.push((pid, None));
                continue;
            }
            for &t in &major_tpls {
                let allows_person = t.offer_kinds.iter().any(|k| k == "person");
                if !allows_person && !c_sect_ok {
                    continue;
                }
                if t.requires_sect_war
                    && (!c_sect_ok || !crate::events::conditions_custom::sect_at_war(db, c_sid))
                {
                    continue;
                }
                let pk_ok = t.place_kinds.is_empty()
                    || t.place_kinds.iter().any(|k| k == "any" || k == c_pl_kind);
                if pk_ok {
                    pairs.push((pid, Some(t)));
                } else {
                    relaxed.push((pid, Some(t)));
                }
            }
        }
        let mut pool = if !pairs.is_empty() { pairs } else { relaxed };
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("rumor_lead:{}:{}", ctx.place_id, ctx.abs_season),
        );
        while leads.len() < max_major_leads && !pool.is_empty() {
            let idx = lrng.rand_bounded(pool.len() as u32) as usize;
            let (pid, tpl_opt) = pool.remove(idx);
            if let Some(p) = db.people.get(pid) {
                let c_place_id = p.location_id.as_deref().unwrap_or("");
                let c_place_name = parse_place_id(c_place_id)
                    .and_then(|id| db.places.get(id))
                    .map_or(c_place_id, |pl| pl.name.as_str());
                let sect_name = p
                    .parsed_sect_id()
                    .and_then(|sid| db.sects.get(sid))
                    .map_or("Rogue Cultivator", |s| s.name.as_str());
                let (tpl_id, tpl_name) = if let Some(t) = tpl_opt {
                    (
                        t.id.clone(),
                        render_major_lead_title(&t.title, &p.name, c_place_name, sect_name),
                    )
                } else {
                    (
                        String::new(),
                        format!("Rumors speak of {} seeking capable cultivators.", p.name),
                    )
                };
                leads.push(serde_json::json!({
                    "id": format!("lead_{}_{}", ctx.place_id, ctx.abs_season),
                    "tier": "major",
                    "kind": "major_rumor_lead",
                    "board_place_id": ctx.place_id,
                    "region_id": reg_id,
                    "contact_npc_id": p.id,
                    "contact_npc_name": p.name,
                    "contact_place_id": c_place_id,
                    "contact_place_name": c_place_name,
                    "template_id": tpl_id,
                    "template_name": tpl_name,
                    "title": tpl_name,
                    "posted_season": ctx.abs_season,
                    "expires_season": ctx.abs_season + 4,
                }));
            }
        }
    }
    rec.rumor_leads = leads;
}

/// Peeks `quest_id` on `place_id`'s board without removing it (so refused accepts keep the slot).
#[must_use]
pub fn peek_board_offer(db: &WorldDb, place_id: &str, quest_id: &str) -> Option<QuestOffer> {
    let key = place_id.to_owned();
    let rec = db.quest_boards.get(&key)?;
    rec.slots
        .iter()
        .filter_map(|v| serde_json::from_value::<QuestOffer>(v.clone()).ok())
        .find(|offer| offer.id == quest_id)
}

/// Removes and returns `quest_id` from `place_id`'s board when present.
pub fn take_from_board(db: &mut WorldDb, place_id: &str, quest_id: &str) -> Option<QuestOffer> {
    let key = place_id.to_owned();
    let rec = db.quest_boards.get_mut(&key)?;
    let mut found_idx = None;
    let mut found_offer = None;
    for (idx, val) in rec.slots.iter().enumerate() {
        if let Ok(offer) = serde_json::from_value::<QuestOffer>(val.clone())
            && offer.id == quest_id
        {
            found_idx = Some(idx);
            found_offer = Some(offer);
            break;
        }
    }
    let idx = found_idx?;
    rec.slots.remove(idx);
    found_offer
}

fn offer_still_valid(db: &WorldDb, offer: &QuestOffer, abs_season: i64) -> bool {
    if offer.deadline_season <= abs_season {
        return false;
    }
    if parse_place_id(&offer.place_id).is_none_or(|pid| db.places.get(pid).is_none()) {
        return false;
    }
    if !offer.target_id.is_empty() {
        let target_alive = offer
            .target_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .is_some_and(|p| p.alive);
        if !target_alive {
            return false;
        }
    }
    // Check per-stage places and dead non-skippable stage targets (`quest_board.gd:224-236`, `RC15-4B-P3-04`).
    for st in &offer.stages {
        if !st.place_id.is_empty()
            && parse_place_id(&st.place_id).is_none_or(|pid| db.places.get(pid).is_none())
        {
            return false;
        }
        if !st.target_id.is_empty() && st.if_target_lost != "skip" {
            let alive = st
                .target_id
                .parse::<PersonId>()
                .ok()
                .and_then(|id| db.people.get(id))
                .is_some_and(|p| p.alive);
            if !alive {
                return false;
            }
        }
    }
    true
}

fn parse_place_id(place_id: &str) -> Option<PlaceId> {
    crate::data_cache::parse_place_id_any(place_id)
}
