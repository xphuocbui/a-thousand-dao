//! Pure read-only Stage-2A mirror-fight Tier-2 barter appraisal (`market_eval.gd` / `market_barter.gd`).
//!
//! Runs `N_MIRROR = 6` deterministic side-swapped mirror duels on immutable Clone A vs. Clone B
//! builds without mutating live `WorldDb`, `host.rng`, or `sim_hash`.

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::{BarterAppraisalView, BarterAppraisedItemDto};
use sim_combat::ranking::{fnv1a_32_update, run_mirrors_batch_arc};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::items::slots::{EXTRA_SLOT, EquipConfig, can_equip_in_slot};
use sim_state::{Holder, WorldDb, parse_prefixed_id};
use sim_world::economy::barter::{
    BarterEvalOptions, appraise_barter_with_overrides, barter_partner_attitude, current_abs_season,
    npc_barter_items, post_barter_capacity,
};
use sim_world::economy::economy_config;
use sim_world::economy::market_eval::{
    NpcWtpOptions, cargo_capacity, cargo_weight, compute_npc_wtp_with_eval, evaluate_npc_item_fit,
    is_item_unique, is_non_fungible, item_weight_unit, npc_cash_max, npc_surplus_ask, v_appraised,
};
use sim_world::economy::outbound::{is_forbidden_manual_here, validate_outbound_item};

use crate::SimHost;
use crate::views::fight::fight_compile::{
    CompileGraphs, build_full_sheet, compile_person_profile_with_env_for_ranking,
    get_or_compile_combat_env_arc,
};
use crate::views::{equipped_slot_map, extract_root_state, resolve_person_id};

const N_MIRROR: usize = 6;
const FNV1A_32_OFFSET: u32 = 2_166_136_261;

/// Per-item Stage-2A mirror-duel evaluation summary shared between appraisal and barter commit.
#[derive(Debug, Clone, PartialEq)]
pub struct MirrorItemEval {
    pub item_id: String,
    pub g_eval: f64,
    pub fit_raw: f64,
    pub wins_b: u32,
    pub wins_a: u32,
    pub draws: u32,
    pub n_mirror: u32,
    pub mean_hp_margin: f64,
    pub used_proxy: bool,
    pub target_slot: Option<String>,
    pub displaced_id: Option<String>,
}

impl MirrorItemEval {
    fn plain(
        item_id: String, g_eval: f64, fit_raw: f64, used_proxy: bool,
        target_slot: Option<String>, displaced_id: Option<String>,
    ) -> Self {
        Self {
            item_id, g_eval: clean_f64(g_eval), fit_raw: clean_f64(fit_raw),
            wins_b: 0, wins_a: 0, draws: 0, n_mirror: 0, mean_hp_margin: 0.0,
            used_proxy, target_slot, displaced_id,
        }
    }

    fn proxy(id: String, fit_raw: f64, slot: Option<String>, disp: Option<String>) -> Self {
        let g = if fit_raw >= 0.0 { (fit_raw * 0.50).clamp(0.0, 0.70) } else { 0.0 };
        Self::plain(id, g, fit_raw, true, slot, disp)
    }
}

fn clean_f64(v: f64) -> f64 {
    if !v.is_finite() || v == 0.0 { 0.0 } else { v }
}

fn attitude_band(att: i64) -> &'static str {
    match att {
        i64::MIN..=-40 => "hostile",
        -39..=-15 => "cold",
        -14..=9 => "neutral",
        10..=29 => "warm",
        30..=59 => "friendly",
        _ => "devoted",
    }
}

fn set_id_of_named<'a>(gd: &'a GameData, named: &str) -> Option<&'a str> {
    if named.is_empty() { return None; }
    gd.items_sets.sets.iter()
        .find(|(_, _, s)| s.pieces.iter().any(|p| p == named))
        .map(|(_, _, s)| s.id.as_str())
}

fn artifact_stage1_fit_raw(
    db: &WorldDb,
    gd: Option<&GameData>,
    npc: &PersonRecord,
    item: &ItemRecord,
) -> f64 {
    let root = extract_root_state(npc);
    let el = item.element.as_deref().unwrap_or("").trim();
    let em: f64 = if el.is_empty() {
        0.5
    } else if root.elements.get(el).copied().unwrap_or(0.0) > 0.0 {
        1.0
    } else {
        0.0
    };
    let set_gain: f64 = gd
        .and_then(|d| {
            let named = item.named.as_deref()?;
            let sid = set_id_of_named(d, named)?;
            let worn = equipped_slot_map(npc).values().any(|eid| {
                parse_prefixed_id::<ItemId>("i", eid)
                    .and_then(|iid| db.items.get(iid))
                    .and_then(|it| it.named.as_deref())
                    .is_some_and(|wn| wn != named && set_id_of_named(d, wn) == Some(sid))
            });
            Some(if worn { 1.0 } else { 0.0 })
        })
        .unwrap_or(0.0);
    let (_, base_fit) = evaluate_npc_item_fit(db, npc, item);
    (0.50 * em + 0.40 * set_gain).max(base_fit.max(0.0)).clamp(0.0, 1.40)
}

fn pick_artifact_slot_target(
    db: &WorldDb,
    gd: &GameData,
    npc: &PersonRecord,
    item: &ItemRecord,
    graphs: CompileGraphs<'_>,
) -> Option<(String, Option<String>)> {
    if item.tier.unwrap_or(0).max(0) > npc.realm_index.max(0) {
        return None;
    }
    let eq_cfg = EquipConfig::from_game_data(gd);
    let sheet = build_full_sheet(npc, db, gd, graphs);
    let ctrl = sheet.cached_control()?;
    let mut base_counts: OrdMap<String, u32> = OrdMap::new();
    for eid in &ctrl.base_used {
        if let Some(sl) = ctrl.slot_of.get(eid) {
            base_counts.insert(sl.clone(), base_counts.get(sl).copied().unwrap_or(0) + 1);
        }
    }
    for (slot_name, cap) in &eq_cfg.base_slots {
        if base_counts.get(slot_name).copied().unwrap_or(0) < *cap
            && can_equip_in_slot(item, slot_name, &eq_cfg)
        {
            return Some((slot_name.clone(), None));
        }
    }
    let usable_extra = if sheet.has_flag("single_artifact") { ctrl.limit.min(1) } else { ctrl.limit };
    if (ctrl.extra.len() as i64) < usable_extra {
        return Some((EXTRA_SLOT.to_owned(), None));
    }

    let mut set_pieces: OrdMap<String, Vec<String>> = OrdMap::new();
    for eid in &ctrl.used {
        if let Some(it) = parse_prefixed_id::<ItemId>("i", eid).and_then(|id| db.items.get(id))
            && let Some(n) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(sid) = set_id_of_named(gd, n)
        {
            let mut list = set_pieces.get(sid).cloned().unwrap_or_default();
            if !list.iter().any(|x| x == n) {
                list.push(n.to_owned());
                set_pieces.insert(sid.to_owned(), list);
            }
        }
    }
    let nat_id = npc.natal_item_id.as_deref().unwrap_or("");
    let (mut unprot, mut prot) = (Vec::new(), Vec::new());
    for eid in &ctrl.used {
        let Some(eq_it) = parse_prefixed_id::<ItemId>("i", eid).and_then(|id| db.items.get(id))
        else { continue; };
        let sl = ctrl.slot_of.get(eid).map(String::as_str).unwrap_or(EXTRA_SLOT);
        if !can_equip_in_slot(item, sl, &eq_cfg) {
            continue;
        }
        let is_set = eq_it.named.as_deref().and_then(|n| set_id_of_named(gd, n))
            .and_then(|sid| set_pieces.get(sid)).is_some_and(|v| v.len() >= 2);
        let row = (v_appraised(eq_it), eid.clone(), sl.to_owned(), eq_it);
        if (!nat_id.is_empty() && eid == nat_id) || is_item_unique(eq_it) || is_set {
            prot.push(row);
        } else {
            unprot.push(row);
        }
    }
    let cmp = |a: &(i64, String, String, &ItemRecord), b: &(i64, String, String, &ItemRecord)| {
        a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1))
    };
    unprot.sort_by(cmp);
    prot.sort_by(cmp);
    let chosen = unprot.first().or_else(|| {
        prot.first().filter(|w| item.tier.unwrap_or(0) > w.3.tier.unwrap_or(0) || is_item_unique(item))
    })?;
    if chosen.3.tier.unwrap_or(0) > item.tier.unwrap_or(0)
        && chosen.3.grade.unwrap_or(0) >= item.grade.unwrap_or(0)
    {
        return None;
    }
    Some((chosen.2.clone(), Some(chosen.1.clone())))
}

fn build_clone_b_state(
    db: &WorldDb,
    npc_pid: PersonId,
    npc: &PersonRecord,
    cand_iid: ItemId,
    cand_item: &ItemRecord,
    slot_swap: (&str, Option<&str>),
    beasts_by_owner: Option<&crate::host_graph_cache::BeastsByOwnerIndex>,
) -> (PersonRecord, WorldDb) {
    let (target_slot, displaced_id) = slot_swap;
    let mut npc_b = npc.clone();
    if let Some(disp) = displaced_id
        && npc_b.natal_item_id.as_deref() == Some(disp)
    {
        npc_b.natal_item_id = None;
        npc_b.natal_seasons = None;
        npc_b.natal_base_seasons = None;
        npc_b.natal_anchor_season = None;
        npc_b.natal_paused = None;
    }
    let mut eq_ids: Vec<String> = Vec::new();
    let mut pins: OrdMap<String, String> = npc.equip_slots.clone().unwrap_or_default();
    for (slot_key, iid) in equipped_slot_map(npc).iter() {
        if displaced_id == Some(iid.as_str()) {
            pins.shift_remove(iid);
            continue;
        }
        if !eq_ids.iter().any(|x| x == iid) { eq_ids.push(iid.clone()); }
        if !pins.contains_key(iid) {
            let base = slot_key.split(':').next().unwrap_or(slot_key);
            if !base.is_empty() { pins.insert(iid.clone(), base.to_owned()); }
        }
    }
    if !eq_ids.iter().any(|x| x == &cand_item.id) { eq_ids.push(cand_item.id.clone()); }
    pins.insert(cand_item.id.clone(), target_slot.to_owned());
    npc_b.equipped = Some(Value::Array(eq_ids.into_iter().map(Value::String).collect()));
    npc_b.equip_slots = Some(pins);

    let mut db_b = WorldDb::new();
    db_b.world.w_clock = db.world.w_clock.clone();
    db_b.upsert_person(npc_pid, npc_b.clone());
    db_b.ledger.seed_balance(&Holder::Npc(npc_pid), db.ledger.person_balance(npc_pid));
    for &iid in db.items_by_owner(&npc.id) {
        if let Some(it) = db.items.get(iid) { db_b.upsert_item(iid, it.clone()); }
    }
    let mut cand = cand_item.clone();
    cand.owner_id = Some(npc.id.clone());
    cand.bound = Some(false);
    cand.reserved = Some(false);
    cand.consigned = Some(false);
    cand.lost = Some(false);
    cand.qty = Some(1.0);
    db_b.upsert_item(cand_iid, cand);

    for bid in crate::host_graph_cache::owned_living_beasts(npc, db, beasts_by_owner) {
        if let Some(b) = db.people.get(bid) {
            db_b.upsert_person(bid, b.clone());
        }
    }
    if let Some(sid) = npc.parsed_sect_id()
        && let Some(sect) = db.sects.get(sid)
    {
        db_b.upsert_sect(sid, sect.clone());
        if let Some(hq_pid) = sect.hq_place_id.as_deref().and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            && let Some(hq) = db.places.get(hq_pid)
        {
            db_b.upsert_place(hq_pid, hq.clone());
            if let Some(pid) = hq.province_id.as_deref().and_then(|s| parse_prefixed_id::<ProvinceId>("v", s))
                && let Some(prov) = db.provinces.get(pid)
            {
                db_b.provinces.insert_with_id(pid, prov.clone());
            }
        }
    }
    if let Some(home_pid) = npc.home_id.as_deref().and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        && let Some(home) = db.places.get(home_pid)
    {
        db_b.upsert_place(home_pid, home.clone());
    }
    (npc_b, db_b)
}

fn mirror_seed(seed: u64, npc_id: &str, item_id: &str, duel_idx: usize) -> u64 {
    let mut h = FNV1A_32_OFFSET;
    fnv1a_32_update(&mut h, format!("mkt_eval:{seed}:{npc_id}:{item_id}:{duel_idx}").as_bytes());
    u64::from(h)
}

/// Inputs for [`compute_mirror_eval_overrides_with_graphs`] (keeps arg count `<= 7`).
#[derive(Debug, Clone, Copy)]
pub struct MirrorEvalInput<'a> {
    pub seed: u64,
    pub player_id: Option<PersonId>,
    pub partner_id: &'a str,
    pub give_item_ids: &'a [String],
    pub take_item_ids: &'a [String],
}

fn prevalidate_mirror_barter(db: &WorldDb, pid: PersonId, nid: PersonId, give: &[String], take: &[String]) -> bool {
    if give.is_empty() || pid == nid { return false; }
    let (Some(player), Some(npc)) = (db.people.get(pid), db.people.get(nid)) else { return false; };
    if !player.alive || !npc.alive || npc.is_beast || npc.is_player
        || player.location_id != npc.location_id || barter_partner_attitude(npc) < 10
    { return false; }
    let place = player.location_id.as_deref().unwrap_or("");
    let mut seen = Vec::with_capacity(give.len());
    for raw in give {
        let Some(iid) = parse_prefixed_id::<ItemId>("i", raw.trim()) else { return false; };
        if seen.contains(&iid) { return false; }
        seen.push(iid);
        let Some(it) = db.items.get(iid) else { return false; };
        if validate_outbound_item(db, pid, place, iid, false).is_err()
            || it.shelf_protected == Some(true) || is_forbidden_manual_here(db, it, place)
            || !is_non_fungible(it)
        { return false; }
    }
    if !take.is_empty() {
        let catalog = npc_barter_items(db, nid);
        let mut seen_t = Vec::with_capacity(take.len());
        for raw in take {
            let Some(iid) = parse_prefixed_id::<ItemId>("i", raw.trim()) else { return false; };
            if seen_t.contains(&iid) || !catalog.iter().any(|e| e.item_id == iid && !e.locked) { return false; }
            seen_t.push(iid);
        }
    }
    true
}

/// Computes Stage-2A mirror-duel `(g_eval, fit_raw)` overrides (thin wrapper with default graphs).
#[must_use]
pub fn compute_mirror_eval_overrides(
    db: &WorldDb, game_data: Option<&GameData>, seed: u64, partner_id: &str, give_item_ids: &[String],
) -> (BTreeMap<String, (f64, f64)>, Vec<MirrorItemEval>, u32) {
    compute_mirror_eval_overrides_with_graphs(
        db, game_data, CompileGraphs::default(),
        MirrorEvalInput { seed, player_id: None, partner_id, give_item_ids, take_item_ids: &[] },
    )
}

/// Cached-graph Stage-2A mirror-duel override computation with cheap upfront barter pre-validation.
#[must_use]
pub fn compute_mirror_eval_overrides_with_graphs(
    db: &WorldDb, game_data: Option<&GameData>, graphs: CompileGraphs<'_>, input: MirrorEvalInput<'_>,
) -> (BTreeMap<String, (f64, f64)>, Vec<MirrorItemEval>, u32) {
    let (mut overrides, mut evals, mut total_fights) = (BTreeMap::new(), Vec::with_capacity(input.give_item_ids.len()), 0_u32);
    let Ok(npc_pid) = input.partner_id.trim().parse::<PersonId>() else { return (overrides, evals, 0); };
    let Some(player_pid) = input.player_id
        .or_else(|| db.ledger.player_id())
        .or_else(|| db.people.iter().find(|(_, p)| p.is_player).map(|(id, _)| id))
    else { return (overrides, evals, 0); };
    if !prevalidate_mirror_barter(db, player_pid, npc_pid, input.give_item_ids, input.take_item_ids) {
        return (overrides, evals, 0);
    }
    let Some(npc) = db.people.get(npc_pid) else { return (overrides, evals, 0); };
    let combat_env = game_data.and_then(|gd| get_or_compile_combat_env_arc(gd).ok());
    let mut cached_prof_a = None;

    for raw_id in input.give_item_ids {
        let Some(iid) = parse_prefixed_id::<ItemId>("i", raw_id.trim()) else { continue; };
        let Some(item) = db.items.get(iid) else { continue; };
        if overrides.contains_key(&item.id) { continue; }
        let ev = if item.kind.as_deref() != Some("artifact") {
            let (g, f) = evaluate_npc_item_fit(db, npc, item);
            MirrorItemEval::plain(item.id.clone(), g, f, false, None, None)
        } else if item.tier.unwrap_or(0).max(0) > npc.realm_index.max(0) {
            MirrorItemEval::plain(item.id.clone(), 0.0, -1.0, false, None, None)
        } else {
            let fit_raw = artifact_stage1_fit_raw(db, game_data, npc, item);
            match (game_data, combat_env.as_ref()) {
                (Some(gd), Some((k, lib))) => {
                    let Some((slot, disp)) = pick_artifact_slot_target(db, gd, npc, item, graphs)
                    else {
                        let ev = MirrorItemEval::plain(item.id.clone(), 0.0, -1.0, false, None, None);
                        overrides.insert(ev.item_id.clone(), (ev.g_eval, ev.fit_raw));
                        evals.push(ev);
                        continue;
                    };
                    if cached_prof_a.is_none() {
                        cached_prof_a = compile_person_profile_with_env_for_ranking(
                            npc, db, gd, k, lib, graphs, true,
                        ).ok();
                    }
                    let (npc_b, db_b) = build_clone_b_state(
                        db,
                        npc_pid,
                        npc,
                        iid,
                        item,
                        (&slot, disp.as_deref()),
                        graphs.beasts_by_owner,
                    );
                    let graphs_b = CompileGraphs {
                        beasts_by_owner: None,
                        ..graphs
                    };
                    let prof_b = cached_prof_a.as_ref().and_then(|_| {
                        compile_person_profile_with_env_for_ranking(
                            &npc_b, &db_b, gd, k, lib, graphs_b, true,
                        )
                        .ok()
                    });
                    if let (Some(prof_a), Some(prof_b)) = (cached_prof_a.as_ref(), prof_b) {
                        let mut seeds = [0_u64; N_MIRROR];
                        for (i, s) in seeds.iter_mut().enumerate() {
                            *s = mirror_seed(input.seed, &npc.id, &item.id, i);
                        }
                        let swaps = [false, true, false, true, false, true];
                        let outs = run_mirrors_batch_arc(
                            k, &[prof_a.clone(), prof_b], &[0; N_MIRROR], &[1; N_MIRROR], &seeds, &swaps,
                        );
                        let (mut wb, mut wa, mut dr, mut hp_sum) = (0_u32, 0_u32, 0_u32, 0.0_f64);
                        for o in &outs {
                            match o.win_code { 1 => wb += 1, 0 => wa += 1, 2 => dr += 1, _ => continue }
                            hp_sum += o.b_hp_frac.clamp(0.0, 1.0) - o.a_hp_frac.clamp(0.0, 1.0);
                        }
                        let n_f = N_MIRROR as f64;
                        let margin = clean_f64(hp_sum / n_f);
                        let g_eval = clean_f64(
                            ((f64::from(wb) - f64::from(wa)) / n_f + 0.25 * margin).clamp(-1.0, 1.0),
                        );
                        total_fights = total_fights.saturating_add(N_MIRROR as u32);
                        MirrorItemEval {
                            item_id: item.id.clone(), g_eval, fit_raw: clean_f64(fit_raw),
                            wins_b: wb, wins_a: wa, draws: dr, n_mirror: N_MIRROR as u32,
                            mean_hp_margin: margin, used_proxy: false,
                            target_slot: Some(slot), displaced_id: disp,
                        }
                    } else {
                        MirrorItemEval::proxy(item.id.clone(), fit_raw, Some(slot), disp)
                    }
                }
                _ => MirrorItemEval::proxy(item.id.clone(), fit_raw, None, None),
            }
        };
        overrides.insert(ev.item_id.clone(), (ev.g_eval, ev.fit_raw));
        evals.push(ev);
    }
    (overrides, evals, total_fights)
}

fn invalid_appraisal(host: &SimHost, partner_id: &str, reason: &str, msg: &str) -> BarterAppraisalView {
    BarterAppraisalView {
        valid: false, reason: reason.to_owned(), message: msg.to_owned(),
        partner_id: partner_id.to_owned(), partner_name: String::new(), attitude: 0,
        band: "neutral".to_owned(), v_npc_received: 0.0, v_npc_ask_total: 0.0,
        balance_delta: 0.0, cash_max: 0.0, npc_boot_max: 0.0,
        player_boot_max: clean_f64(host.db.ledger.balance(&Holder::Player).floor().max(0.0)),
        will_accept_no_boot: false, cargo_ok: true, post_cargo_weight: 0, post_cargo_capacity: 0,
        mirror_fights_run: 0, from_cache: false, warnings: Vec::new(),
        player_items: Vec::new(), npc_items: Vec::new(),
    }
}

/// Builds the live read-only [`BarterAppraisalView`] backed by Stage-2A mirror-fight duels.
#[must_use]
pub fn build_barter_appraisal(
    host: &SimHost,
    partner_id: &str,
    give_item_ids: &[String],
    take_item_ids: &[String],
) -> BarterAppraisalView {
    let Some(player_pid) = resolve_person_id(None, &host.session, &host.db) else {
        return invalid_appraisal(host, partner_id, "no_player", "No active player character.");
    };
    let Some(player) = host.db.people.get(player_pid) else {
        return invalid_appraisal(host, partner_id, "no_player", "No active player character.");
    };
    let Ok(npc_pid) = partner_id.trim().parse::<PersonId>() else {
        return invalid_appraisal(host, partner_id, "invalid_npc", "Unknown barter partner.");
    };
    let Some(npc) = host.db.people.get(npc_pid) else {
        return invalid_appraisal(host, partner_id, "invalid_npc", "Unknown barter partner.");
    };
    let parse_ids = |raw: &[String]| -> Option<Vec<ItemId>> {
        raw.iter().map(|s| parse_prefixed_id::<ItemId>("i", s.trim())).collect()
    };
    let (Some(give_iids), Some(take_iids)) = (parse_ids(give_item_ids), parse_ids(take_item_ids)) else {
        return invalid_appraisal(host, partner_id, "invalid_item", "Invalid item ID.");
    };

    let graphs = host.cached_compile_graphs_for(Some(&npc.id));
    let (overrides, mirror_evals, mirror_fights_run) = compute_mirror_eval_overrides_with_graphs(
        &host.db, host.game_data.as_deref(), graphs,
        MirrorEvalInput { seed: host.seed, player_id: Some(player_pid), partner_id, give_item_ids, take_item_ids },
    );
    let host_abs = i64::from(host.year) * 4 + i64::from(host.season);
    let s_abs = current_abs_season(&host.db, Some(host_abs));
    let appraisal = appraise_barter_with_overrides(
        &host.db,
        player_pid,
        npc_pid,
        &give_iids,
        &take_iids,
        BarterEvalOptions {
            eval_overrides: Some(&overrides),
            host_abs_season: Some(host_abs),
        },
    );
    let att = barter_partner_attitude(npc);
    let place_id = player.location_id.as_deref().unwrap_or("");
    let eval_by_id: BTreeMap<&str, &MirrorItemEval> =
        mirror_evals.iter().map(|ev| (ev.item_id.as_str(), ev)).collect();

    let mut warnings = Vec::new();
    let mut player_rows = Vec::with_capacity(give_iids.len());
    for &iid in &give_iids {
        let Some(it) = host.db.items.get(iid) else { continue; };
        let ev = eval_by_id.get(it.id.as_str()).copied();
        let wtp = compute_npc_wtp_with_eval(
            &host.db, npc, it,
            NpcWtpOptions { s_abs, eval_override: overrides.get(&it.id).copied(), ..NpcWtpOptions::default() },
        );
        if player.natal_item_id.as_deref() == Some(it.id.as_str())
            && !warnings.iter().any(|w| w == "natal_treasure")
        {
            warnings.push("natal_treasure".to_owned());
        }
        if it.kind.as_deref() == Some("cong_phap")
            && let Some(owner) = it.extras.get("sect_owner_id").and_then(Value::as_str).filter(|s| !s.is_empty())
            && npc.sect_id.as_deref() != Some(owner)
            && !is_forbidden_manual_here(&host.db, it, place_id)
            && !warnings.iter().any(|w| w == "forbidden_leak")
        {
            warnings.push("forbidden_leak".to_owned());
        }
        let target_slot = ev.and_then(|e| e.target_slot.clone());
        player_rows.push(BarterAppraisedItemDto {
            item_id: it.id.clone(), item_name: it.name.clone().unwrap_or_else(|| it.id.clone()),
            kind: it.kind.clone().unwrap_or_default(), v_appraised: wtp.v_appraised as f64,
            evaluated_lt: wtp.v_npc as f64, multiplier: clean_f64(wtp.wtp_mult),
            g_eval: clean_f64(ev.map_or(0.0, |e| e.g_eval)),
            fit_raw: clean_f64(ev.map_or(0.0, |e| e.fit_raw)),
            is_upgrade: wtp.is_upgrade,
            will_equip: wtp.is_upgrade && it.kind.as_deref() == Some("artifact") && target_slot.is_some(),
            wins_b: ev.map_or(0, |e| e.wins_b), wins_a: ev.map_or(0, |e| e.wins_a),
            draws: ev.map_or(0, |e| e.draws), n_mirror: ev.map_or(0, |e| e.n_mirror),
            mean_hp_margin: clean_f64(ev.map_or(0.0, |e| e.mean_hp_margin)),
            used_proxy: ev.is_some_and(|e| e.used_proxy), target_slot,
            displaced_id: ev.and_then(|e| e.displaced_id.clone()),
            provenance_cap: wtp.provenance_cap.map(str::to_owned),
        });
    }

    let catalog = npc_barter_items(&host.db, npc_pid);
    let ask_mult = clean_f64(economy_config().appraisal.ask_mult);
    let npc_rows: Vec<BarterAppraisedItemDto> = take_iids.iter().filter_map(|&iid| {
        let it = host.db.items.get(iid)?;
        let (v_app, v_ask) = catalog.iter().find(|e| e.item_id == iid)
            .map_or_else(|| (v_appraised(it), npc_surplus_ask(it)), |e| (e.v_appraised, e.v_ask));
        Some(BarterAppraisedItemDto {
            item_id: it.id.clone(), item_name: it.name.clone().unwrap_or_else(|| it.id.clone()),
            kind: it.kind.clone().unwrap_or_default(), v_appraised: v_app as f64,
            evaluated_lt: v_ask as f64, multiplier: ask_mult,
            g_eval: 0.0, fit_raw: 0.0, is_upgrade: false, will_equip: false,
            wins_b: 0, wins_a: 0, draws: 0, n_mirror: 0, mean_hp_margin: 0.0,
            used_proxy: false, target_slot: None, displaced_id: None, provenance_cap: None,
        })
    }).collect();

    let out_wt: i64 = give_iids.iter().filter_map(|&id| host.db.items.get(id)).map(item_weight_unit).sum();
    let in_wt: i64 = take_iids.iter().filter_map(|&id| host.db.items.get(id)).map(item_weight_unit).sum();
    let cur_cap = cargo_capacity(&host.db, player_pid);
    let post_cap = post_barter_capacity(&host.db, player_pid, &give_iids, &take_iids);
    let post_wt = cargo_weight(&host.db, player_pid).saturating_add(in_wt).saturating_sub(out_wt);
    let cargo_ok = !(post_wt > post_cap && !(in_wt == 0 && post_cap >= cur_cap));
    let (v_recv, v_ask) = (appraisal.v_npc_received as f64, appraisal.v_npc_ask as f64);
    let will_accept_no_boot = appraisal.ok && appraisal.v_npc_received >= appraisal.v_npc_ask;
    let message = if !appraisal.ok { format!("Cannot barter: {}", appraisal.reason) }
        else if will_accept_no_boot { "Fair exchange".to_owned() }
        else { "Additional value needed".to_owned() };

    BarterAppraisalView {
        valid: appraisal.ok, reason: appraisal.reason, message,
        partner_id: npc.id.clone(), partner_name: npc.name.clone(),
        attitude: att.clamp(-100, 100) as i32, band: attitude_band(att).to_owned(),
        v_npc_received: v_recv, v_npc_ask_total: v_ask, balance_delta: clean_f64(v_recv - v_ask),
        cash_max: npc_cash_max(&host.db, npc) as f64, npc_boot_max: appraisal.npc_boot_max as f64,
        player_boot_max: clean_f64(host.db.ledger.balance(&Holder::Player).floor().max(0.0)),
        will_accept_no_boot, cargo_ok,
        post_cargo_weight: post_wt.clamp(0, i64::from(i32::MAX)) as i32,
        post_cargo_capacity: post_cap.clamp(0, i64::from(i32::MAX)) as i32,
        mirror_fights_run, from_cache: false, warnings,
        player_items: player_rows, npc_items: npc_rows,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_core::IdKey;
    use sim_data::PlaceRecord;

    fn make_barter_host() -> (SimHost, PersonId, PersonId) {
        let mut host = SimHost::new(42);
        let (pid, nid) = (PersonId::from_raw(1).expect("p"), PersonId::from_raw(2).expect("n"));
        host.session.player_id = pid.to_string();
        host.db.upsert_person(pid, PersonRecord {
            id: pid.to_string(), name: "Han Li".to_owned(), alive: true, is_player: true,
            location_id: Some("l1".to_owned()), realm_index: 2, natal_item_id: Some("i10".to_owned()),
            equipped: Some(Value::Array(Vec::new())), ..PersonRecord::default()
        });
        host.db.upsert_person(nid, PersonRecord {
            id: nid.to_string(), name: "Elder Wang".to_owned(), alive: true,
            location_id: Some("l1".to_owned()), realm_index: 2,
            attitude: Some(serde_json::json!(35)), ..PersonRecord::default()
        });
        host.db.ledger.seed_balance(&Holder::Player, 500.0);
        host.db.ledger.seed_balance(&Holder::Npc(nid), 500.0);
        (host, pid, nid)
    }

    #[test]
    fn appraisal_is_deterministic_read_only_and_emits_warnings() {
        let (mut host, pid, nid) = make_barter_host();
        let (p_iid, n_iid) = (ItemId::from_raw(10).expect("i10"), ItemId::from_raw(11).expect("i11"));
        host.db.upsert_item(p_iid, ItemRecord {
            id: p_iid.to_string(), owner_id: Some(pid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Cyan Blade".to_owned()), tier: Some(2), grade: Some(3), value: Some(220.0),
            qty: Some(1.0), ..ItemRecord::default()
        });
        host.db.upsert_item(n_iid, ItemRecord {
            id: n_iid.to_string(), owner_id: Some(nid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Bronze Mirror".to_owned()), tier: Some(2), grade: Some(3), value: Some(180.0),
            qty: Some(1.0), ..ItemRecord::default()
        });
        let (hash0, rng0) = (host.sim_hash(), host.rng.state());
        let v1 = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &["i11".to_owned()]);
        let v2 = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &["i11".to_owned()]);
        assert_eq!(v1, v2);
        assert_eq!((host.sim_hash(), host.rng.state()), (hash0, rng0));
        assert!(v1.valid && v1.band == "friendly");
        assert!(v1.warnings.contains(&"natal_treasure".to_owned()));
        assert!(v1.player_items[0].used_proxy && v1.mirror_fights_run == 0);
    }

    #[test]
    fn a6_abs_season_unified_with_w_clock_year_200_and_auction_bought_0() {
        let (mut host, pid, nid) = make_barter_host();
        let mut clock = OrdMap::new();
        clock.insert("year".to_owned(), serde_json::json!(200));
        clock.insert("season".to_owned(), serde_json::json!(2));
        clock.insert("season_i".to_owned(), serde_json::json!(2));
        host.db.world.w_clock = Some(clock);
        let p_iid = ItemId::from_raw(10).expect("i10");
        let n_iid = ItemId::from_raw(11).expect("i11");
        host.db.upsert_item(p_iid, ItemRecord {
            id: p_iid.to_string(), owner_id: Some(pid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Auction Sword".to_owned()), tier: Some(2), grade: Some(4), value: Some(300.0),
            qty: Some(1.0), auction_bought_s: Some(0), ..ItemRecord::default()
        });
        host.db.upsert_item(n_iid, ItemRecord {
            id: n_iid.to_string(), owner_id: Some(nid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Jade Bell".to_owned()), tier: Some(2), grade: Some(3), value: Some(180.0),
            qty: Some(1.0), ..ItemRecord::default()
        });
        let view = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &["i11".to_owned()]);
        assert!(view.valid, "view invalid: {}", view.reason);
        let row_sum: f64 = view.player_items.iter().map(|r| r.evaluated_lt).sum();
        assert_eq!(row_sum, view.v_npc_received);
        assert_eq!(view.player_items[0].provenance_cap, None);
    }

    #[test]
    fn a7_forbidden_leak_polarity_matches_territory_and_sect_membership() {
        let (mut host, pid, nid) = make_barter_host();
        let l1 = PlaceId::from_raw(1).expect("l1");
        host.db.upsert_place(l1, PlaceRecord {
            id: l1.to_string(), name: "Sect Peak".to_owned(), sect_id: Some("s99".to_owned()),
            ..PlaceRecord::default()
        });
        let m_iid = ItemId::from_raw(12).expect("i12");
        let n_iid = ItemId::from_raw(11).expect("i11");
        let mut manual = ItemRecord {
            id: m_iid.to_string(), owner_id: Some(pid.to_string()), kind: Some("cong_phap".to_owned()),
            name: Some("Secret Sutra".to_owned()), tier: Some(2), grade: Some(3), value: Some(250.0),
            qty: Some(1.0), ..ItemRecord::default()
        };
        manual.extras.insert("sect_owner_id".to_owned(), Value::String("s99".to_owned()));
        host.db.upsert_item(m_iid, manual);
        host.db.upsert_item(n_iid, ItemRecord {
            id: n_iid.to_string(), owner_id: Some(nid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Jade Bell".to_owned()), tier: Some(2), grade: Some(3), value: Some(180.0),
            qty: Some(1.0), ..ItemRecord::default()
        });

        // Inside owner territory -> blocked, must NOT emit forbidden_leak.
        let inside = build_barter_appraisal(&host, &nid.to_string(), &["i12".to_owned()], &["i11".to_owned()]);
        assert!(!inside.valid && inside.reason == "forbidden_sect_manual");
        assert!(!inside.warnings.contains(&"forbidden_leak".to_owned()));

        // Outside owner territory -> to non-member -> MUST emit forbidden_leak.
        host.db.upsert_place(l1, PlaceRecord {
            id: l1.to_string(), name: "Neutral Town".to_owned(), sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        });
        let outside_non_member = build_barter_appraisal(&host, &nid.to_string(), &["i12".to_owned()], &["i11".to_owned()]);
        assert!(outside_non_member.valid);
        assert!(outside_non_member.warnings.contains(&"forbidden_leak".to_owned()));

        // Outside owner territory -> to owner sect member -> must NOT emit forbidden_leak.
        if let Some(npc) = host.db.people.get_mut(nid) { npc.sect_id = Some("s99".to_owned()); }
        let outside_member = build_barter_appraisal(&host, &nid.to_string(), &["i12".to_owned()], &["i11".to_owned()]);
        assert!(outside_member.valid);
        assert!(!outside_member.warnings.contains(&"forbidden_leak".to_owned()));
    }

    #[test]
    fn a13_provenance_cap_omitted_when_wtp_not_clamped_and_clone_b_clears_natal() {
        let (mut host, pid, nid) = make_barter_host();
        host.year = 10;
        host.season = 2; // abs_season = 42
        let p_iid = ItemId::from_raw(10).expect("i10");
        let n_iid = ItemId::from_raw(11).expect("i11");
        // Tier 5 artifact > NPC realm 2 => fodder (wtp_mult = 0.55 <= 0.80) despite recent auction_bought_s.
        host.db.upsert_item(p_iid, ItemRecord {
            id: p_iid.to_string(), owner_id: Some(pid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Too-High Blade".to_owned()), tier: Some(5), grade: Some(3), value: Some(200.0),
            qty: Some(1.0), auction_bought_s: Some(41), ..ItemRecord::default()
        });
        host.db.upsert_item(n_iid, ItemRecord {
            id: n_iid.to_string(), owner_id: Some(nid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Jade Bell".to_owned()), tier: Some(2), grade: Some(3), value: Some(180.0),
            qty: Some(1.0), ..ItemRecord::default()
        });
        let view = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &["i11".to_owned()]);
        assert!(view.valid);
        assert!(view.player_items[0].multiplier <= economy_config().appraisal.auction_resale_barter_cap);
        assert_eq!(view.player_items[0].provenance_cap, None);

        // Displacing NPC natal treasure clears natal_item_id and natal counters on Clone B.
        if let Some(npc) = host.db.people.get_mut(nid) {
            npc.natal_item_id = Some("i11".to_owned());
            npc.natal_seasons = Some(12.0);
            npc.natal_base_seasons = Some(8);
            npc.natal_anchor_season = Some(30);
            npc.natal_paused = Some(true);
        }
        let npc = host.db.people.get(nid).expect("npc");
        let cand = host.db.items.get(p_iid).expect("cand");
        let (npc_b, _) = build_clone_b_state(&host.db, nid, npc, p_iid, cand, ("weapon", Some("i11")), None);
        assert_eq!(npc_b.natal_item_id, None);
        assert_eq!((npc_b.natal_seasons, npc_b.natal_base_seasons, npc_b.natal_anchor_season, npc_b.natal_paused), (None, None, None, None));
    }

    #[test]
    fn a_maj_2_prevalidation_skips_mirror_fights_on_invalid_barter() {
        let (mut host, pid, nid) = make_barter_host();
        host.game_data = Some(crate::views::world_map_w13_tests::shared_game_data());
        let p_iid = ItemId::from_raw(10).expect("i10");
        host.db.upsert_item(p_iid, ItemRecord {
            id: p_iid.to_string(), owner_id: Some(pid.to_string()), kind: Some("artifact".to_owned()),
            name: Some("Cyan Blade".to_owned()), tier: Some(2), grade: Some(3), value: Some(220.0),
            qty: Some(1.0), ..ItemRecord::default()
        });
        if let Some(npc) = host.db.people.get_mut(nid) { npc.attitude = Some(serde_json::json!(5)); }
        let low_att = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &[]);
        assert!(!low_att.valid && low_att.reason == "attitude_too_low" && low_att.mirror_fights_run == 0);

        if let Some(npc) = host.db.people.get_mut(nid) {
            npc.attitude = Some(serde_json::json!(35));
            npc.location_id = Some("l2".to_owned());
        }
        let not_coloc = build_barter_appraisal(&host, &nid.to_string(), &["i10".to_owned()], &[]);
        assert!(!not_coloc.valid && not_coloc.reason == "not_colocated" && not_coloc.mirror_fights_run == 0);
    }
}
