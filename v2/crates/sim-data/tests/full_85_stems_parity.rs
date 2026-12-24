//! Full Wave 7A-Pre parity verification for all 85 active JSON stems in `assets/data/`.
//!
//! Confirms zero silent `_ => {}` drops, full nested story/choice/history/province/item/
//! quest/interaction/dialogue/meta payloads (never header-only), exact counts matching
//! `assets/data/*.json`, and presence of all 11 stems previously bypassed via `include_str!`.

use std::path::PathBuf;

use sim_data::{FsAssetSource, GameData, MemoryAssetSource};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

#[test]
fn all_85_active_stems_load_full_typed_payloads_with_exact_counts() {
    let source = FsAssetSource::new(assets_data_dir(), None);
    let data = GameData::load(&source).expect("load all 88 active JSON files");

    assert_eq!(data.active_file_count(), 88);

    // --- Stories & events (FULL payloads, never header-only) ---
    assert_eq!(data.stories.len(), 342);
    assert_eq!(data.story_events.len(), 1_112);
    let total_story_stages: usize = data.stories.iter().map(|(_, _, s)| s.stages.len()).sum();
    assert!(total_story_stages > 1_000, "expected full story stages");
    for (_, _, s) in data.stories.iter() {
        assert_eq!(s.stages.len(), s.stage_count as usize);
        assert!(!s.stages.is_empty(), "story '{}' missing stages", s.id);
    }
    let sample_story = data
        .stories
        .get_by_key("story_chronicle_lang_dao_03")
        .expect("sample story");
    assert!(!sample_story.stages.is_empty());
    assert_eq!(sample_story.stages[0].event_id, "st_lang_dao_1");
    assert!(!sample_story.start.is_null());
    assert!(!sample_story.scopes.is_empty());

    let total_story_choices: usize = data
        .story_events
        .iter()
        .map(|(_, _, e)| e.choices.len())
        .sum();
    assert_eq!(total_story_choices, 3_421);
    let sample_ev = data
        .story_events
        .get_by_key("st_lang_dao_1")
        .expect("sample story event");
    assert!(!sample_ev.title.is_empty());
    assert!(!sample_ev.text.is_empty());
    assert!(!sample_ev.log.is_empty());
    assert!(!sample_ev.choices[0].label.is_empty());
    assert_eq!(sample_ev.choices[0].check.check_type, "stat");
    assert_eq!(sample_ev.choices[0].check.stat, "mi_luc");
    assert_eq!(sample_ev.choices[0].check.difficulty, Some(45.0));
    assert!(!sample_ev.choices[0].success.text.is_empty());
    assert!(!sample_ev.choices[0].success.effects.is_empty());

    assert_eq!(data.events_hooks.hooks.len(), 16);
    assert_eq!(data.events_hooks.templates.len(), 915);
    let hook_choices: usize = data
        .events_hooks
        .templates
        .iter()
        .map(|(_, _, t)| t.choices.len())
        .sum();
    assert_eq!(hook_choices, 2_879);

    assert_eq!(data.events_templates.random_event_chance.len(), 3);
    assert_eq!(data.events_templates.templates.len(), 224);
    let tmpl_choices: usize = data
        .events_templates
        .templates
        .iter()
        .map(|(_, _, t)| t.choices.len())
        .sum();
    assert_eq!(tmpl_choices, 639);

    assert_eq!(data.events_cultivation.templates.len(), 1);
    assert_eq!(
        data.events_cultivation
            .templates
            .iter()
            .next()
            .expect("cultivation template")
            .2
            .choices
            .len(),
        2
    );

    assert_eq!(data.events_budgets.max_choices, 4);
    assert_eq!(data.events_budgets.min_choices, 2);
    assert_eq!(data.events_budgets.per_realm.len(), 5);
    assert_eq!(data.events_budgets.allowed_lists.len(), 11);

    assert_eq!(data.scripted_events.len(), 256);
    let swe = data
        .scripted_events
        .get_by_key("swe_dps_1204_quarry_stand")
        .expect("scripted event");
    assert_eq!(swe.year, 1204);
    assert_eq!(swe.season, 3);
    assert_eq!(swe.cast_key, "dinh_pha_son");
    assert!(!swe.branches.is_empty());
    assert!(!swe.branches[0].mutations.is_empty());

    assert_eq!(data.cast_life_events.featured_cast.len(), 246);
    assert_eq!(data.cast_life_events.timed_arrivals.len(), 16);
    assert_eq!(data.cast_life_events.courtship_arcs.len(), 12);
    assert_eq!(data.cast_life_events.scenarios.len(), 154);

    // --- World history, provinces (adjacency!), lore, names, generation, map ---
    assert_eq!(data.land_element_means.len(), 5);
    assert_eq!(data.provinces.len(), 705);
    let total_neighbours: usize = data
        .provinces
        .iter()
        .map(|(_, _, p)| p.neighbours.len())
        .sum();
    let total_passes: usize = data
        .provinces
        .iter()
        .map(|(_, _, p)| p.passes_to.len())
        .sum();
    let total_prov_places: usize = data.provinces.iter().map(|(_, _, p)| p.places.len()).sum();
    assert_eq!(total_neighbours, 3_430);
    assert_eq!(total_passes, 494);
    assert_eq!(total_prov_places, 1_490);
    let prov = data
        .provinces
        .get_by_key("prov_bang_tam")
        .expect("prov_bang_tam");
    assert!(!prov.land.is_empty());
    assert_eq!(prov.land_qi.len(), 5);
    assert!(!prov.neighbours.is_empty());
    assert!(!prov.stats.buildings.is_empty());

    assert_eq!(data.world_history.start_year, 1200);
    assert_eq!(data.world_history.people.len(), 2_014);
    assert_eq!(data.world_history.events.len(), 1_011);
    assert_eq!(data.world_history.fallen_sects.len(), 11);
    assert_eq!(data.world_history.legendary_items.len(), 34);
    assert_eq!(data.world_history.hidden_slots.len(), 28);
    assert_eq!(data.world_history.tile_secrets.len(), 80);
    assert_eq!(data.world_history.legacy_tile_secrets.len(), 14);
    assert_eq!(data.world_history.famous_sites.len(), 14);
    assert_eq!(data.world_history.cast_builds.len(), 1_851);
    assert_eq!(data.world_history.ties.len(), 2_517);
    assert_eq!(data.world_history.beasts.len(), 44);
    assert_eq!(data.world_history.depth_sects.len(), 56);
    assert_eq!(data.world_history.living_cast_by_realm.len(), 5);
    assert_eq!(data.world_history.territory.eras.len(), 6);
    assert_eq!(data.world_history.territory.wars.len(), 16);
    assert_eq!(data.world_history.territory.land_changes.len(), 37);
    let doan = data
        .world_history
        .people
        .get_by_key("doan_ngoc_hanh")
        .expect("doan_ngoc_hanh");
    assert_eq!(doan.born, 760);
    assert_eq!(doan.sect, "thien_xu");
    assert!(!doan.traits.is_empty());
    assert!(
        data.world_history
            .cast_builds
            .contains_key(&"doan_ngoc_hanh".to_owned())
    );

    assert_eq!(data.world_names.surnames.len(), 120);
    assert_eq!(data.world_names.given_male.len(), 150);
    assert_eq!(data.world_names.given_female.len(), 150);
    assert_eq!(data.world_names.sect_first.len(), 20);
    assert_eq!(data.world_names.sect_suffix.len(), 8);
    assert_eq!(data.world_names.regions.len(), 9);
    assert_eq!(data.world_names.place_words.len(), 24);
    assert_eq!(data.world_names.traits.len(), 12);

    assert_eq!(data.world_generation.place_types.len(), 20);
    assert_eq!(data.world_generation.realm_distribution.len(), 5);
    assert_eq!(data.world_generation.archetypes.len(), 7);
    assert_eq!(data.world_generation.season_names.len(), 4);
    assert!(
        data.world_generation
            .sections
            .contains_key(&"npc_builds".to_owned())
    );
    assert!(
        data.world_generation
            .sections
            .contains_key(&"history".to_owned())
    );
    assert!(
        data.world_generation
            .sections
            .contains_key(&"evergreen_cycles".to_owned())
    );

    assert_eq!(data.place_lore.len(), 1_494);
    assert!(
        data.place_lore
            .get(&"1".to_owned())
            .expect("place lore 1")
            .lore
            .len()
            > 10
    );
    assert!(!data.world_map_config.land.is_empty());
    assert!(!data.world_map_config.match_rules.is_empty());
    assert!(!data.world_map_config.climate_index.is_empty());

    // --- Items, crafting & economy ---
    assert_eq!(data.named_items.len(), 754);
    let robe = data
        .named_items
        .get_by_key("blade-edge-hiding-robe")
        .expect("named robe");
    assert_eq!(robe.modifiers.len(), 4);
    assert_eq!(robe.wards.len(), 1);

    assert_eq!(data.items_artifacts.grades.len(), 5);
    assert_eq!(data.items_artifacts.tiers.len(), 5);
    assert_eq!(data.items_artifacts.bases.len(), 32);
    assert_eq!(data.items_artifacts.affixes.len(), 24);
    assert_eq!(data.items_artifacts.affix_tier_scale.len(), 5);

    assert_eq!(data.items_cong_phap.tiers.len(), 4);
    assert_eq!(data.items_cong_phap.element_prefixes.len(), 9);
    assert_eq!(data.items_cong_phap.suffixes.len(), 6);
    assert_eq!(data.items_cong_phap.bonus_pool.len(), 11);
    assert_eq!(data.items_cong_phap.harmony.len(), 3);
    assert_eq!(data.items_cong_phap.templates.len(), 272);

    assert_eq!(data.items_herbs.herbs.len(), 28);
    let herb = data
        .items_herbs
        .herbs
        .get_by_key("ngung_khi_thao")
        .expect("ngung_khi_thao");
    assert_eq!(herb.element, "moc");
    assert!((herb.mature_years - 1.0).abs() < f64::EPSILON);

    assert_eq!(data.items_materials.len(), 25);
    assert_eq!(data.items_recipes.alchemy.len(), 13);
    assert_eq!(data.items_recipes.recipes.len(), 35);
    let recipe = data
        .items_recipes
        .recipes
        .get_by_key("tu_khi_dan")
        .expect("tu_khi_dan");
    assert_eq!(recipe.ingredients.len(), 1);
    assert_eq!(recipe.yield_count, 2);
    assert!(recipe.combat_belt.is_some());

    assert_eq!(data.items_treasures.len(), 14);
    assert_eq!(data.items_rarity.rarity_max, 6);
    assert_eq!(data.items_rarity.kind_offset.len(), 11);
    assert_eq!(data.items_rarity.pill_band_edges.len(), 5);

    // --- Quests, interactions, dialogue, agency, arcs, relationships & ages ---
    assert_eq!(data.quest_templates.len(), 225);
    let qt = data
        .quest_templates
        .get_by_key("qt_errand_herb_delivery")
        .expect("quest template");
    assert!(!qt.stages.is_empty());
    assert!(!data.quest_rules.config.is_empty());

    assert_eq!(data.npc_interactions.verbs.len(), 36);
    assert_eq!(data.npc_interactions.knobs.len(), 36);
    assert!(
        data.npc_interactions
            .knobs
            .contains_key(&"trade_bands".to_owned())
    );
    assert!(
        data.npc_interactions
            .knobs
            .contains_key(&"attitude_bands".to_owned())
    );
    assert_eq!(data.npc_interactions.allowed_conditions.len(), 22);
    assert_eq!(data.npc_interactions.allowed_effects.len(), 28);
    assert_eq!(data.npc_interactions.interaction_events.len(), 8);
    assert_eq!(data.npc_interactions.clan_ripple.len(), 3);
    assert!(
        data.npc_interactions
            .verbs
            .get_by_key("greet")
            .expect("greet")
            .always_accept
    );

    assert_eq!(data.npc_dialogue_lines.tones.len(), 8);
    assert_eq!(data.npc_dialogue_lines.tone_by_trait.len(), 37);
    assert_eq!(data.npc_dialogue_lines.address_table.len(), 12);
    assert_eq!(data.npc_dialogue_lines.supported_tokens.len(), 17);
    assert_eq!(data.npc_dialogue_lines.person_lines.len(), 569);
    assert_eq!(data.npc_dialogue_lines.lines.len(), 36);
    assert_eq!(data.npc_dialogue_lines.world_flag_lines.len(), 346);
    assert_eq!(data.npc_dialogue_lines.bond_lines.len(), 200);
    assert_eq!(data.npc_dialogue_lines.regional_rumours.len(), 254);

    assert!(!data.npc_agency.config.is_empty());
    assert_eq!(data.npc_agency.milestone_kinds.len(), 10);
    assert_eq!(data.npc_agency.ambitions.len(), 10);
    assert_eq!(data.npc_emergent_arcs.config.len(), 21);
    assert_eq!(data.npc_emergent_arcs.families.len(), 8);
    assert!(!data.npc_relationships.config.is_empty());
    assert_eq!(data.dynamic_ages.initial_era_id, "great_compact");
    assert_eq!(data.dynamic_ages.archetypes.len(), 6);
    assert!(!data.dynamic_ages.config.is_empty());

    // --- Sects, travel, session, traits, combat rules/rankings, capabilities, meta ---
    assert_eq!(data.sects_members.sect_archetypes.len(), 50);
    assert_eq!(data.sects_members.archetype_dials.len(), 10);
    assert_eq!(data.sects_members.rank_names.len(), 10);
    assert_eq!(data.sects_members.rank_titles.len(), 10);
    assert!(!data.sects_members.config.is_empty());
    assert_eq!(data.sects_teaching.cost_contribution.len(), 5);
    assert_eq!(data.sects_teaching.sects.len(), 50);
    assert_eq!(data.sects_teaching.cong_phap.len(), 50);

    assert_eq!(data.travel_rules.speed.len(), 6);
    assert!(data.travel_rules.speed.contains_key(&"flight".to_owned()));
    assert_eq!(data.travel_rules.biome_cost.len(), 17);
    assert_eq!(data.travel_rules.mode_factor.len(), 6);
    assert_eq!(data.travel_rules.hazard_per_season.len(), 4);
    assert!(!data.travel_rules.config.is_empty());

    assert_eq!(data.session_actions.sections.len(), 14);
    assert!(!data.session_advisor.config.is_empty());

    let brave = data.traits.get_by_key("personality:brave").expect("brave");
    assert!(!brave.boon.is_empty());
    assert!(!brave.cost.is_empty());
    let sword = data
        .traits
        .get_by_key("path:sword_heart")
        .expect("sword_heart");
    assert!(!sword.rows.is_empty());
    assert_eq!(data.traits_meta.opposed_v2.len(), 13);
    assert_eq!(data.traits_meta.verb_hooks.len(), 19);

    assert_eq!(data.combat_rules.power.len(), 5);
    assert!(!data.combat_rules.fighter_pools.is_empty());
    assert!(!data.combat_rules.fighter_gear.is_empty());
    assert!(!data.combat_rules.fight_engine.is_empty());
    assert!(!data.combat_rules.duel.is_empty());
    assert!(!data.combat_rules.beast.is_empty());
    assert_eq!(data.combat_rankings.anchors.len(), 5);
    assert_eq!(data.combat_rankings.ladders.len(), 5);
    assert_eq!(data.combat_rankings.ladders[0].len(), 673);
    assert_eq!(data.combat_reference_fighters.fighters.len(), 3);

    assert_eq!(data.cast_ratings.entries.len(), 1_895);
    assert_eq!(data.cast_ratings.cast_count, 1_851);
    assert_eq!(data.cast_ratings.beast_count, 44);

    assert_eq!(data.dao_do_capabilities.len(), 25);
    assert_eq!(data.meta_achievements.categories.len(), 6);
    assert_eq!(data.meta_achievements.achievements.len(), 50);
    assert_eq!(data.meta_codex.realm_karma.len(), 5);
    assert_eq!(data.meta_codex.heir_cost.len(), 5);
    assert_eq!(data.meta_codex.books.len(), 10);

    // --- Full observer_mode ---
    assert_eq!(data.observer_mode.clock.len(), 7);
    assert_eq!(data.observer_mode.ratings.len(), 7);
    assert_eq!(data.observer_mode.caps.len(), 16);
    assert_eq!(data.observer_mode.era_boundaries.len(), 6);
    assert_eq!(data.observer_mode.auto_pause_catalog.len(), 17);
    assert_eq!(data.observer_mode.presets.len(), 3);
    assert_eq!(data.observer_mode.interventions.len(), 15);
    assert_eq!(data.observer_mode.god_mode_ops.len(), 25);
    assert_eq!(data.observer_mode.story_seeds.len(), 10);
    assert_eq!(data.observer_mode.journal_milestones.len(), 10);

    // --- All 11 stems previously bypassed via include_str! in sim-world ---
    assert_eq!(data.economy.sections.len(), 19);
    assert_eq!(data.items_recipes.recipes.len(), 35);
    assert!(!data.crafting_refining.config.is_empty());
    assert!(!data.crafting_talismans.config.is_empty());
    assert_eq!(data.province_buildings.kinds.len(), 21);
    assert!(!data.cave_abode.config.is_empty());
    assert_eq!(data.map_works.works.len(), 11);
    assert_eq!(data.great_projects.constants.len(), 32);
    assert_eq!(data.great_projects.kinds.len(), 10);
    assert_eq!(data.great_projects.place_overrides.len(), 5);
    assert_eq!(data.great_projects.starting_projects.len(), 12);
    assert!(!data.map_resources.config.is_empty());
    assert_eq!(data.items_rarity.rarity_max, 6);
    assert_eq!(data.provinces_rules.provinces_version, 2);
    assert!(!data.provinces_rules.config.is_empty());

    // --- l10n & presentation stems (zero silent drops) ---
    assert_eq!(data.l10n_config.default_fallback_locale, "en");
    assert_eq!(data.l10n_config.enabled_locales.len(), 3);
    assert!(!data.presentation.audio_config.is_empty());
    assert!(!data.presentation.dao_do_edge_styles.is_empty());
    assert!(!data.presentation.dao_do_halos.is_empty());
    assert!(!data.presentation.sfx_recipes.is_empty());
    assert!(!data.presentation.tile_biome_art.is_empty());
    assert!(!data.presentation.ui_hud.is_empty());
    assert!(!data.presentation.ui_symbols.is_empty());
    assert!(!data.presentation.ui_terms.is_empty());
    assert!(!data.presentation.ui_windows.is_empty());
}

#[test]
fn unknown_stem_fails_explicitly_instead_of_silent_drop() {
    let mut mem = MemoryAssetSource::new();
    mem.insert("mystery_unregistered.json", br#"{"foo": 1}"#.to_vec());
    let err = GameData::load(&mem).expect_err("unhandled stem must error");
    assert!(err.to_string().contains("mystery_unregistered"));
}
