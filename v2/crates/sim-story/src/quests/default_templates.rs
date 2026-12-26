//! Built-in fallback quest templates extracted from `quests::generator` to keep
//! `generator.rs` well under `780` LOC (`RC504-P1-27`).

use crate::quests::generator::QuestTemplate;

/// Returns the cached `225` authored quest templates when `GameData` has been loaded,
/// falling back to minimal built-in templates (with populated `offer_kinds`) only for
/// isolated unit tests (`RC504-P1-27`).
#[must_use]
pub fn default_templates() -> Vec<QuestTemplate> {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && !cached.quest_templates.is_empty()
    {
        return cached.quest_templates.clone();
    }
    let all_sources = || vec!["board".to_owned(), "person".to_owned(), "sect".to_owned()];
    vec![
        QuestTemplate {
            id: "bounty_rogue".to_owned(),
            kind: "bounty".to_owned(),
            title: "Subdue Rogue Cultivator".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: all_sources(),
            objective: "Defeat the marked rogue cultivator.".to_owned(),
            base_reward_stones: 60.0,
            base_reward_tu_vi: 12.0,
            deadline_seasons: 12,
            total_stages: 2,
            stage_kinds: vec!["visit".to_owned(), "defeat".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "herb_gather".to_owned(),
            kind: "gather".to_owned(),
            title: "Gather Spirit Herbs".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: all_sources(),
            objective: "Deliver fresh spirit herbs to the steward.".to_owned(),
            base_reward_stones: 40.0,
            base_reward_tu_vi: 8.0,
            deadline_seasons: 8,
            total_stages: 1,
            stage_kinds: vec!["deliver".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "sect_dispatch".to_owned(),
            kind: "delivery".to_owned(),
            title: "Deliver Sealed Scroll".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: all_sources(),
            objective: "Carry the sealed scroll to the outpost.".to_owned(),
            base_reward_stones: 50.0,
            base_reward_tu_vi: 10.0,
            deadline_seasons: 10,
            total_stages: 2,
            stage_kinds: vec!["visit".to_owned(), "event".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "ruin_survey".to_owned(),
            kind: "rumor".to_owned(),
            title: "Survey Ancient Ruin".to_owned(),
            realm_min: 1,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: all_sources(),
            objective: "Investigate the ancient ruin markers.".to_owned(),
            base_reward_stones: 140.0,
            base_reward_tu_vi: 30.0,
            deadline_seasons: 16,
            total_stages: 3,
            stage_kinds: vec!["visit".to_owned(), "mission".to_owned(), "event".to_owned()],
            ..QuestTemplate::default()
        },
    ]
}
