//! News & World Pulse significance filtering, importance tiers, category classification,
//! and watched-entity matching (`T-084`, v1 `query_chronicle.gd:476-545`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;

/// Returns `true` when `ev` is an unrevealed secret/hidden chronicle that MUST never appear in
/// `NewsView` or Observer Pulse (`event_engine.gd:1208-1211`, `game_query.gd:9419`, `RC16-5C-22`).
#[must_use]
pub(crate) fn is_hidden_chronicle(ev: &EventRecord) -> bool {
    let uncovered = ev
        .data
        .as_ref()
        .and_then(|d| d.get("uncovered"))
        .and_then(Value::as_bool)
        == Some(true);
    if uncovered {
        return false;
    }
    if ev.event_type.as_deref() == Some("hidden") || ev.kind.as_deref() == Some("hidden") {
        return true;
    }
    ev.data.as_ref().is_some_and(|d| {
        d.get("secret").and_then(Value::as_bool) == Some(true)
            || d.get("hidden").and_then(Value::as_bool) == Some(true)
    }) || ev.extras.get("hidden").and_then(Value::as_bool) == Some(true)
}

/// Returns `true` when `ev` is an off-screen NPC event (`validator.rs` / hydrated v1 NPC feed)
/// that must NOT be misclassified as a player `"story"` event (`RC-W4R2-01`).
fn is_offscreen_npc_event(ev: &EventRecord) -> bool {
    ev.event_type.as_deref() == Some("npc_event")
        || ev.data.as_ref().is_some_and(|d| {
            d.get("npc_event").and_then(Value::as_bool) == Some(true)
                || d.get("source").and_then(Value::as_str) == Some("npc")
        })
}

/// Returns `true` when `ev` is a divine intervention or god-mode decree event.
#[must_use]
pub(crate) fn is_divine_event(ev: &EventRecord, low: &str) -> bool {
    let data_divine = ev.data.as_ref().is_some_and(|d| {
        d.get("divine").and_then(Value::as_bool) == Some(true)
            || d.get("cause_ref")
                .and_then(Value::as_str)
                .is_some_and(|s| s.starts_with("div:"))
            || d.get("category")
                .and_then(Value::as_str)
                .is_some_and(|c| c.eq_ignore_ascii_case("divine"))
    });
    let has_divine_tok = |s: &str| {
        let sl = s.to_ascii_lowercase();
        sl.contains("divine") || sl.contains("decree") || sl.starts_with("god_")
    };
    let et_divine = ev.event_type.as_deref().is_some_and(has_divine_tok);
    let kind_divine = ev.kind.as_deref().is_some_and(has_divine_tok);
    data_divine || et_divine || kind_divine || has_divine_tok(low)
}

/// Returns `true` when `ev` is an uncovered/authored chronicle or landmark entry.
#[must_use]
pub(crate) fn is_chronicle_event(ev: &EventRecord) -> bool {
    ev.data.as_ref().is_some_and(|d| {
        d.get("uncovered").and_then(Value::as_bool) == Some(true)
            || d.get("authored").and_then(Value::as_bool) == Some(true)
            || d.get("chronicle").and_then(Value::as_bool) == Some(true)
            || d.get("tier").and_then(Value::as_str) == Some("landmark")
    })
}

/// Returns `true` when `ev` is a personal event for `player_id` (always exempt from the
/// non-personal `ev.news == true` significance filter in `NewsView`, `T-084`).
#[must_use]
pub(crate) fn is_personal_event(ev: &EventRecord, low_cat: &str, player_id: Option<&str>) -> bool {
    let involves_player = player_id.is_some_and(|pid| {
        ev.people.iter().any(|v| v.as_str() == Some(pid))
            || ev
                .data
                .as_ref()
                .and_then(|d| d.get("person_id").or_else(|| d.get("actor_id")))
                .and_then(Value::as_str)
                == Some(pid)
    });
    if involves_player {
        return true;
    }
    if is_offscreen_npc_event(ev) {
        return false;
    }
    let explicit_personal = ev
        .data
        .as_ref()
        .and_then(|d| d.get("category"))
        .and_then(Value::as_str)
        .is_some_and(|c| c.eq_ignore_ascii_case("personal"));
    let is_player_story = low_cat == "story" || low_cat.starts_with("player_");
    explicit_personal || is_player_story
}

/// Computes v1-parity chronicle importance tier (`1..=4`, where `4` = Continental Macro,
/// `3` = Major Drama, `2` = Notable Cast, `1` = Standard) for priority-ranked `run_s10_news`,
/// Pulse significance, and `NewsView` `"major"` filtering (`T-084`, `query_chronicle.gd:476-545`).
#[must_use]
pub(crate) fn event_importance_tier(ev: &EventRecord, db: Option<&WorldDb>) -> u8 {
    let ev_type = ev
        .event_type
        .as_deref()
        .or(ev.kind.as_deref())
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let kind_s = ev
        .kind
        .as_deref()
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("kind"))
                .and_then(Value::as_str)
        })
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let prose = ev.data.as_ref().and_then(|d| d.get("prose"));
    let comp_id = prose
        .and_then(|p| p.get("comp_id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let outcome = prose
        .and_then(|p| p.get("slots"))
        .and_then(|s| s.get("outcome"))
        .or_else(|| ev.data.as_ref().and_then(|d| d.get("outcome")))
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();

    const MACRO_TYPES: &[&str] = &[
        "boundary",
        "living_era",
        "scripted_era",
        "era_shift",
        "dynamic_era_shift",
        "era_dao_congress",
        "era_apex_cultivator",
        "era_spirit_vein_surge",
        "era_frontier_omen",
        "great_power_shift",
        "ruin_formed",
        "ruin_deepened",
        "sect_fall",
        "sect_fallen",
        "sect_founded",
        "sect_shattered",
        "sect_schism",
        "sect_promoted",
        "sect_promotion",
        "war_declared",
        "war_start",
        "war_ended",
        "war_end",
        "war_mega_battle",
        "sect_war",
        "sect_war_started",
        "sect_war_ended",
        "sect_war_won",
        "sect_war_failed",
        "sect_truce",
        "sect_treaty_signed",
        "peace_treaty",
        "ht_ascended",
        "ht_fallen",
        "ascension",
        "player_ascended",
        "calamity",
        "disaster",
        "beast_tide",
        "incursion",
        "great_project",
        "great_project_founded",
        "great_project_completed",
        "great_project_finished",
        "great_project_destroyed",
        "wonder_completed",
        "grand_auction",
        "city_ruined",
        "city_burned",
        "scripted_world_event",
    ];
    if MACRO_TYPES.contains(&ev_type.as_str())
        || MACRO_TYPES.contains(&kind_s.as_str())
        || MACRO_TYPES.contains(&comp_id.as_str())
    {
        return 4;
    }
    if ev.data.as_ref().is_some_and(|d| {
        d.get("world_eras")
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
            || d.get("tier").and_then(Value::as_str) == Some("landmark")
    }) {
        return 4;
    }
    let realm_i = extract_event_realm(ev, &ev_type, db);
    if realm_i >= 4 {
        return 4;
    }

    if is_divine_event(ev, &ev_type) {
        return 3;
    }
    const MAJOR_TYPES: &[&str] = &[
        "sect_leader_changed",
        "sect_succession",
        "headship",
        "elder_coup",
        "mentor_betrayal",
        "rebellion_crushed",
        "tournament_champion",
        "relic_forged",
        "relic_claimed",
        "artifact_forged",
        "artifact_claimed",
        "artifact_looted",
        "artifact_awakened",
        "artifact_shattered",
        "par_manual_relocated",
        "lineage_founded",
        "arc_climax",
        "arc_resolved",
        "coloc_betrayal",
        "betrayal",
        "duel_lethal",
        "tick_duel_kill",
        "coloc_duel_kill",
        "tribulation",
        "tribulation_success",
        "tribulation_fail",
        "tribulation_death",
    ];
    if MAJOR_TYPES.contains(&ev_type.as_str())
        || MAJOR_TYPES.contains(&kind_s.as_str())
        || matches!(
            comp_id.as_str(),
            "coloc_betrayal" | "betrayal" | "arc_resolved" | "duel_lethal"
        )
        || kind_s == "coloc_rivalry_spark"
    {
        return 3;
    }
    if matches!(comp_id.as_str(), "coloc_duel" | "duel_win" | "duel_lethal")
        || ev_type == "tick_duel"
        || ev_type.contains("duel")
    {
        let lethal = outcome == "lethal"
            || ev.data.as_ref().is_some_and(|d| {
                d.get("lethal").and_then(Value::as_bool) == Some(true)
                    || d.get("prose")
                        .and_then(|p| p.get("slots"))
                        .and_then(|s| s.get("lethal"))
                        .and_then(Value::as_bool)
                        == Some(true)
            });
        let upset = outcome == "upset"
            || ev.data.as_ref().is_some_and(|d| {
                d.get("upset").and_then(Value::as_bool) == Some(true)
                    || d.get("prose")
                        .and_then(|p| p.get("slots"))
                        .and_then(|s| s.get("upset"))
                        .and_then(Value::as_bool)
                        == Some(true)
            });
        if lethal || upset {
            return 3;
        }
    }
    if comp_id == "arc_stage" || matches!(ev_type.as_str(), "arc_stage" | "arc_stage_advance") {
        let stage = prose
            .and_then(|p| p.get("slots"))
            .and_then(|s| s.get("beat").or_else(|| s.get("stage")))
            .or_else(|| ev.data.as_ref().and_then(|d| d.get("stage")))
            .and_then(Value::as_i64)
            .unwrap_or(1);
        if stage >= 3 {
            return 3;
        }
    }
    if matches!(
        outcome.as_str(),
        "forged_art"
            | "forged_relic"
            | "usurped_elder"
            | "usurped"
            | "founded_clan"
            | "avenged_kin"
            | "claimed_elder_seat"
            | "grand_concoction"
            | "holy_pilgrimage"
    ) || realm_i >= 3
    {
        return 3;
    }

    if realm_i >= 2
        || is_chronicle_event(ev)
        || ev_type.contains("death")
        || ev_type.contains("breakthrough")
        || ev_type.contains("marriage")
        || ev_type.contains("dao_lu")
        || ev_type.contains("auction")
    {
        return 2;
    }
    1
}

fn extract_event_realm(ev: &EventRecord, ev_type: &str, db: Option<&WorldDb>) -> i64 {
    let from_data = ev.data.as_ref().and_then(|d| {
        d.get("realm_index")
            .or_else(|| d.get("new_realm"))
            .or_else(|| d.get("realm"))
            .or_else(|| d.get("text_params").and_then(|tp| tp.get("realm_index")))
            .or_else(|| {
                d.get("prose")
                    .and_then(|p| p.get("slots"))
                    .and_then(|s| s.get("realm_index"))
            })
            .and_then(Value::as_i64)
    });
    if let Some(ri) = from_data {
        return ri;
    }
    if let Some(tp) = ev.text_params.as_ref()
        && let Some(ri) = tp.get("realm_index").and_then(Value::as_i64)
    {
        return ri;
    }
    if (ev_type.contains("death") || ev_type.contains("breakthrough") || ev_type.contains("ascend"))
        && let Some(wdb) = db
        && let Some(pid_s) = ev
            .data
            .as_ref()
            .and_then(|d| d.get("a").or_else(|| d.get("person_id")))
            .and_then(Value::as_str)
            .or_else(|| ev.people.first().and_then(Value::as_str))
        && let Ok(pid) = pid_s.parse::<PersonId>()
        && let Some(p) = wdb.people.get(pid)
    {
        return p.realm_index;
    }
    -1
}

/// Returns `true` when a non-personal event qualifies for `NewsView` or Observer World Pulse
/// (`T-084`): honors explicit `ev.news == Some(true)` / `Some(false)` first, then hydrated v1
/// `data["news"]` / `data["newsworthy"]` flags, then chronicles / divine / Tier-4 macro events.
#[must_use]
pub(crate) fn is_significant_news(ev: &EventRecord, db: Option<&WorldDb>) -> bool {
    if is_hidden_chronicle(ev) {
        return false;
    }
    if let Some(explicit) = ev.news {
        return explicit;
    }
    if let Some(data) = ev.data.as_ref() {
        if let Some(dn) = data.get("news") {
            if let Some(b) = dn.as_bool() {
                return b;
            }
            if dn.as_str().is_some_and(|s| !s.trim().is_empty()) {
                return true;
            }
        }
        if let Some(nw) = data.get("newsworthy").and_then(Value::as_bool) {
            return nw;
        }
    }
    let hint = ev
        .kind
        .as_deref()
        .or(ev.event_type.as_deref())
        .unwrap_or("");
    is_chronicle_event(ev) || is_divine_event(ev, hint) || event_importance_tier(ev, db) >= 4
}

/// Normalized category token emitted on `NewsRowDto::category`.
#[must_use]
pub(crate) fn resolve_news_category(ev: &EventRecord) -> String {
    if is_divine_event(ev, ev.kind.as_deref().unwrap_or("")) {
        return "divine".to_owned();
    }
    if is_offscreen_npc_event(ev) {
        return "npc_event".to_owned();
    }
    if ev.event_type.as_deref() == Some("story")
        || ev.kind.as_deref().is_some_and(|k| {
            k.as_bytes()
                .get(..3)
                .is_some_and(|p| p.eq_ignore_ascii_case(b"st_") || p.eq_ignore_ascii_case(b"ev_"))
        })
    {
        return "story".to_owned();
    }
    ev.kind
        .clone()
        .or_else(|| ev.event_type.clone())
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("category"))
                .and_then(Value::as_str)
                .map(str::to_owned)
        })
        .unwrap_or_else(|| "world".to_owned())
}

/// Category classification flags computed once per eligible event for single-RPC `category_counts`.
#[derive(Debug, Clone, Copy)]
pub(crate) struct EventCategoryFlags {
    pub personal: bool,
    pub chronicles: bool,
    pub divine: bool,
    pub sects: bool,
    pub cast: bool,
    pub world: bool,
    pub eras: bool,
    pub major: bool,
    pub watched: bool,
    pub tier: u8,
}

#[must_use]
pub(crate) fn classify_event_flags(
    ev: &EventRecord,
    cat: &str,
    player_id: Option<&str>,
    watched_targets: Option<&OrdMap<String, String>>,
    db: &WorldDb,
) -> EventCategoryFlags {
    let low = cat.to_ascii_lowercase();
    let et_low = ev
        .event_type
        .as_deref()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let has = |tok: &str| low.contains(tok) || et_low.contains(tok);
    let tier = event_importance_tier(ev, Some(db));
    let personal = is_personal_event(ev, &low, player_id);
    let chronicles = is_chronicle_event(ev);
    let divine = is_divine_event(ev, &low);
    let data_cat = ev
        .data
        .as_ref()
        .and_then(|d| d.get("category"))
        .and_then(Value::as_str)
        .map(str::to_ascii_lowercase);
    let sects = data_cat.as_deref() == Some("sects")
        || has("sect")
        || has("war")
        || has("truce")
        || has("pact")
        || has("hegemon")
        || has("ruin")
        || has("vassal")
        || has("diploma")
        || has("treaty");
    let cast = data_cat.as_deref() == Some("cast")
        || has("duel")
        || has("breakthrough")
        || has("death")
        || has("arc")
        || has("marriage")
        || has("disciple")
        || has("tribulation")
        || has("npc")
        || has("cast")
        || has("bond")
        || has("tie_");
    let eras = data_cat.as_deref() == Some("eras")
        || has("era")
        || has("calamit")
        || has("tide")
        || has("incursion")
        || has("compact")
        || has("evergreen")
        || has("scripted_world");
    // Real v1-aligned `"world"` bucket: continental / world-level news (explicit `"world"`,
    // eras/calamities/auctions/markets/wonders/relics/tournaments/hegemony/breakthroughs, or
    // any non-personal, non-divine, non-sects, non-cast newsworthy world event).
    let world = !divine
        && !personal
        && (data_cat.as_deref() == Some("world")
            || eras
            || has("auction")
            || has("market")
            || has("trade")
            || has("econ")
            || has("relic")
            || has("wonder")
            || has("great_project")
            || has("ruin")
            || has("tournament")
            || has("hegemon")
            || has("tribulation")
            || (!sects && !cast));
    let major = tier >= 3;
    let watched = watched_targets
        .filter(|w| !w.is_empty())
        .is_some_and(|w| event_matches_watched(ev, w));
    EventCategoryFlags {
        personal,
        chronicles,
        divine,
        sects,
        cast,
        world,
        eras,
        major,
        watched,
        tier,
    }
}

/// Returns `true` when `flags` (or `cat`) matches the requested `filter` slug.
#[must_use]
pub(crate) fn flags_match_filter(flags: &EventCategoryFlags, cat: &str, filter: &str) -> bool {
    match filter {
        "all" => true,
        "personal" => flags.personal,
        "chronicles" | "chronicle" => flags.chronicles,
        "sects" | "sect" => flags.sects,
        "cast" | "people" => flags.cast,
        "divine" | "decree" => flags.divine,
        "world" => flags.world,
        "eras" | "era" | "calamity" => flags.eras,
        "major" => flags.major,
        "watched" => flags.watched,
        _ => cat.to_ascii_lowercase().contains(filter),
    }
}

/// Returns `true` when `ev` references any entity ID present in `watched_targets`.
#[must_use]
pub(crate) fn event_matches_watched(
    ev: &EventRecord,
    watched_targets: &OrdMap<String, String>,
) -> bool {
    let has = |id: &str| {
        let trimmed = id.trim();
        !trimmed.is_empty() && watched_targets.contains_key(trimmed)
    };
    if ev.people.iter().filter_map(Value::as_str).any(has) {
        return true;
    }
    if ev.places.iter().filter_map(Value::as_str).any(has) {
        return true;
    }
    if ev.place.as_ref().and_then(Value::as_str).is_some_and(has) {
        return true;
    }
    if let Some(data) = ev.data.as_ref() {
        for key in [
            "person_id",
            "actor_id",
            "target_id",
            "sect_id",
            "place_id",
            "hq_place_id",
            "attacker",
            "defender",
            "a",
            "b",
        ] {
            if data.get(key).and_then(Value::as_str).is_some_and(has) {
                return true;
            }
        }
        for arr_key in ["sects", "places", "people"] {
            if data
                .get(arr_key)
                .and_then(Value::as_array)
                .is_some_and(|arr| arr.iter().filter_map(Value::as_str).any(has))
            {
                return true;
            }
        }
    }
    false
}
