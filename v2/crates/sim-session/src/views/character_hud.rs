//! Lightweight `PlayerHudSummaryView` builder (`T-147`) powering HUD vitals without compiling
//! full `CharacterView` stat breakdowns, gear lists, manuals, ties, or combat preflight.

use serde_json::Value;
use sim_api::PlayerHudSummaryView;
use sim_core::PlaceId;
use sim_data::{GameData, ItemRecord};
use sim_rules::character::{SheetContext, build_with_context, khi_huyet_max, lifespan_max};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::ladder::{at_bottleneck, level_cap, level_cost, rating_power_number};
use sim_rules::cultivation::rules::cultivation_rate;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::character::build_full_character_sheet_with_graphs;
use super::fight::fight_compile::CompileGraphs;
use super::{
    canonical_sect_rank_slug, equipped_slot_map, place_name, realm_display_name, resolve_person_id,
    resolve_portrait_path_with_data, sect_name,
};

/// Builds a lightweight [`PlayerHudSummaryView`] using default uncached graphs.
#[must_use]
pub fn build_player_hud_summary(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<PlayerHudSummaryView> {
    build_player_hud_summary_with_graphs(
        requested_person_id,
        session,
        db,
        game_data,
        CompileGraphs::default(),
    )
}

/// Builds a lightweight [`PlayerHudSummaryView`] reusing caller-provided cached graphs (`T-147`).
#[must_use]
pub fn build_player_hud_summary_with_graphs(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Option<PlayerHudSummaryView> {
    build_player_hud_summary_with_graphs_for(
        requested_person_id,
        session,
        session.player_id.is_empty(),
        db,
        game_data,
        graphs,
    )
}

/// Builds a lightweight [`PlayerHudSummaryView`] enforcing Mortal FoW on non-player queries
/// and hidden/undiscovered places (`T-147`, `RC-W4R6-07`).
#[must_use]
pub fn build_player_hud_summary_with_graphs_for(
    requested_person_id: Option<&str>,
    session: &SessionState,
    is_observer: bool,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> Option<PlayerHudSummaryView> {
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    if !is_observer && !person.is_player && person.id != session.player_id {
        return None;
    }
    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);

    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(person.id.as_str())
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| super::is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let sheet = if game_data.is_some() {
        build_full_character_sheet_with_graphs(person, db, gd, &owned_items, graphs)
    } else {
        let eq_map = equipped_slot_map(person);
        let eq_ids: Vec<String> = eq_map.values().cloned().collect();
        let ctx = SheetContext {
            items: &owned_items,
            equipped_ids: &eq_ids,
            ..SheetContext::default()
        };
        build_with_context(gd, person, &ctx, &[])
    };

    let clean_loc_id = person
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let loc_hidden = !person.is_player
        && clean_loc_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| !super::is_place_visible(pl, Some(session), db, is_observer));
    let at_home = !loc_hidden
        && person
            .home_id
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .is_some_and(|hid| clean_loc_id.as_deref() == Some(hid));

    let hp_max = khi_huyet_max(person, gd, &sheet).total.max(0.0);
    let hp_ratio = person.vitality.clamp(0.0, 1.0);
    let hp_cur = (hp_max * hp_ratio).max(0.0);
    let max_life = if game_data.is_some() {
        lifespan_max(person, gd, &sheet).total
    } else {
        person.lifespan_bonus + 100.0 * (person.realm_index.max(0) + 1) as f64
    };
    let tu_vi_req = (person.level < level_cap(gd)).then(|| level_cost(gd, person.level));
    let r_idx = person.realm_index.max(0) as usize;
    let tu_vi_rate_season = game_data
        .filter(|d| d.realms.iter().nth(r_idx).is_some())
        .map(|d| {
            let (eff_density, land_match_mult) = if loc_hidden {
                (1.0, 1.0)
            } else {
                let cur_place = clean_loc_id
                    .as_deref()
                    .or_else(|| person.home_id.as_deref().filter(|s| !s.trim().is_empty()))
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                    .and_then(|lid| db.places.get(lid));
                let lm = cur_place.map_or(1.0, |pl| {
                    crate::ticker::helpers::compute_land_match_mult(person, d, pl)
                });
                let dens =
                    crate::actions::land_density::stacked_density(db, d, person, &sheet).max(0.1);
                (dens, lm)
            };
            let closed_door = person
                .extras
                .get("activity_mode")
                .and_then(Value::as_str)
                .is_some_and(|m| m == "closed_door")
                && at_home;
            let cp_cfg = graphs
                .cong_phap_config
                .cloned()
                .unwrap_or_else(|| CongPhapConfig::from_game_data(d));
            cultivation_rate(
                person,
                d,
                &sheet,
                eff_density,
                closed_door,
                land_match_mult,
                &cp_cfg,
            )
            .total
        });

    let combat_rating = db
        .ratings
        .get(&person.id)
        .filter(|r| r.state.as_deref() != Some("gone"))
        .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
        .map(|raw| game_data.map_or(raw, |d| rating_power_number(d, raw) as f64));
    let sect_rank = person
        .sect_rank
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .map(canonical_sect_rank_slug);
    let sect_contribution = person
        .sect_id
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .and_then(|sid_str| {
            let sid = sid_str.parse::<sim_core::SectId>().ok();
            sid.and_then(|s| {
                db.standing
                    .get(&sim_world::sects::members::standing_key(s, pid))
            })
            .or_else(|| db.standing.get(&format!("{pid}:{sid_str}")))
            .or_else(|| db.standing.get(&format!("{sid_str}:{pid}")))
            .map(|st| st.contribution)
        });
    let visible_loc = clean_loc_id.filter(|_| !loc_hidden);
    let can_breakthrough = person.alive && game_data.is_some_and(|d| at_bottleneck(person, d));

    Some(PlayerHudSummaryView {
        person_id: person.id.clone(),
        name: super::display_person_name(person),
        nickname: person.nickname.clone(),
        alive: person.alive,
        age: person.age,
        lifespan_max: max_life,
        realm_index: person.realm_index as i32,
        realm_name: realm_display_name(game_data, person.realm_index),
        stage: person.stage as i32,
        level: person.level as i32,
        tu_vi: person.tu_vi,
        tu_vi_req,
        tu_vi_rate_season,
        dan_doc: person.dan_doc,
        tam_ma: person.tam_ma,
        hp_ratio,
        hp_cur,
        hp_max,
        balance_lt: db.ledger.person_balance(pid),
        combat_rating,
        sect_id: person.sect_id.clone(),
        sect_name: sect_name(db, person.sect_id.as_deref()),
        sect_rank,
        sect_contribution,
        location_name: place_name(db, visible_loc.as_deref()),
        location_id: visible_loc,
        sex: person.gender.clone(),
        portrait_path: resolve_portrait_path_with_data(person, db, game_data),
        can_breakthrough,
        unspent_dao_points: Some(person.tree_points.unwrap_or(0).max(0) as u32),
        free_respec_tokens: Some(sim_rules::dao::free_respec_tokens(person)),
        ironman_one_life: Some(
            super::lifecycle::lifecycle_achievements::lifecycle_one_life::is_ironman_one_life_intact(
                person, session, db,
            ),
        ),
        storyteller_preset: Some(
            super::lifecycle::lifecycle_achievements::lifecycle_one_life::active_storyteller_preset(
                db,
            ),
        ),
    })
}
