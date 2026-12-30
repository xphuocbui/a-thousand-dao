//! Typed searchable catalog builder for `GodModeStateView.catalog` (`T-077`).
//!
//! Populates active sects, visible places, regions, item templates, techniques, traits,
//! localized arc/tie/cycle/politics/relation choices, event templates, and transferable
//! owned items (global + per-person map for `transfer_artifact`).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_api::{GodModeCatalogDto, GodModeOptionDto, GodModeOwnedItemDto};
use sim_core::PersonId;
use sim_data::{GameData, ItemRecord};
use sim_state::WorldDb;

use crate::god_mode::display::{
    arc_family_label, cycle_label, item_label, sect_action_label, sect_relation_label,
    tie_kind_label, trait_label,
};
use crate::god_mode::{
    VALID_CYCLE_IDS, VALID_SECT_POLITICS_ACTIONS, VALID_SECT_RELATIONS, VALID_TIE_KINDS,
};
use crate::views::{Lang, display_person_name};

const CANONICAL_ARC_FAMILIES: &[&str] = &[
    "blood_vendetta",
    "forbidden_bond",
    "relic_scramble",
    "mentor_betrayal",
    "prodigy_rivalry",
    "sect_schism",
    "fallen_sect_revival",
    "hermit_inheritance",
];

const GLOBAL_TRANSFERABLE_CAP: usize = 250;
const MAX_OWNED_ITEM_OWNERS: usize = 64;
const PER_OWNER_ITEM_CAP: usize = 4;

fn is_transferable_item(it: &ItemRecord) -> bool {
    if it
        .extras
        .get("destroyed_year")
        .is_some_and(|v| !v.is_null())
    {
        return false;
    }
    if it.lost == Some(true) || it.consigned == Some(true) || it.reserved == Some(true) {
        return false;
    }
    if crate::ticker::helpers::herb_growth::parse_plot_index(it.plot.as_ref()).is_some() {
        return false;
    }
    it.qty.unwrap_or(1.0) > 0.0
}

fn is_locked_in_sealing_job(owner: &sim_data::PersonRecord, item_id: &str) -> bool {
    owner
        .extras
        .get("sealing_job")
        .and_then(Value::as_object)
        .is_some_and(|job| {
            job.get("item_id").and_then(Value::as_str) == Some(item_id)
                || job.get("blank_item_id").and_then(Value::as_str) == Some(item_id)
        })
}

fn is_notable_transfer_kind(it: &ItemRecord) -> bool {
    it.unique == Some(true)
        || it.named.as_deref().is_some_and(|s| !s.is_empty())
        || it.is_phu_bao == Some(true)
        || matches!(
            it.kind.as_deref(),
            Some(
                "artifact"
                    | "phu_bao"
                    | "cong_phap"
                    | "treasure"
                    | "diagram_manual"
                    | "storage"
                    | "egg"
            )
        )
}

/// Builds the full typed [`GodModeCatalogDto`] for `GodModeStateView` (`T-077`).
#[must_use]
pub(super) fn build_god_mode_catalog(
    db: Option<&WorldDb>,
    gd: Option<&GameData>,
    locale: &str,
) -> GodModeCatalogDto {
    let lang = Lang::of(locale);
    let mut catalog = GodModeCatalogDto {
        arc_families: CANONICAL_ARC_FAMILIES
            .iter()
            .map(|&id| GodModeOptionDto {
                id: id.to_owned(),
                label: arc_family_label(id, lang),
                category: Some("arc".to_owned()),
                tier: None,
            })
            .collect(),
        tie_kinds: VALID_TIE_KINDS
            .iter()
            .map(|&id| GodModeOptionDto {
                id: id.to_owned(),
                label: tie_kind_label(id, lang),
                category: Some("tie".to_owned()),
                tier: None,
            })
            .collect(),
        world_cycles: VALID_CYCLE_IDS
            .iter()
            .map(|&id| GodModeOptionDto {
                id: id.to_owned(),
                label: cycle_label(id, lang),
                category: Some("cycle".to_owned()),
                tier: None,
            })
            .collect(),
        sect_politics_actions: VALID_SECT_POLITICS_ACTIONS
            .iter()
            .map(|&id| GodModeOptionDto {
                id: id.to_owned(),
                label: sect_action_label(id, lang),
                category: Some("politics".to_owned()),
                tier: None,
            })
            .collect(),
        sect_relations: VALID_SECT_RELATIONS
            .iter()
            .map(|&id| GodModeOptionDto {
                id: id.to_owned(),
                label: sect_relation_label(id, lang),
                category: Some("relation".to_owned()),
                tier: None,
            })
            .collect(),
        ..GodModeCatalogDto::default()
    };

    if let Some(world) = db {
        populate_world_entities(&mut catalog, world, gd);
    }
    if let Some(data) = gd {
        populate_game_data_catalogs(&mut catalog, data, lang);
    }
    catalog
}

#[derive(Debug, Default, Clone, Copy)]
struct OwnerRankMeta {
    is_player: bool,
    divine_touched: bool,
    watched: bool,
    has_unique: bool,
    max_tier: i32,
    realm_index: i64,
}

fn populate_world_entities(catalog: &mut GodModeCatalogDto, db: &WorldDb, gd: Option<&GameData>) {
    // 1. Active sects sorted by great-first, then display name, then sect_id.
    let mut sects: Vec<(bool, GodModeOptionDto)> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref().unwrap_or("active") == "active" && s.fell_year.is_none()
        })
        .map(|(sid, s)| {
            let is_great = s.kind.as_deref() == Some("great");
            (
                is_great,
                GodModeOptionDto {
                    id: sid.to_string(),
                    label: s.name.clone(),
                    category: s.kind.clone().or_else(|| Some("minor".to_owned())),
                    tier: s.hegemony_rank.map(|r| r as i32),
                },
            )
        })
        .collect();
    sects.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| a.1.label.cmp(&b.1.label))
            .then_with(|| a.1.id.cmp(&b.1.id))
    });
    catalog.sects = sects.into_iter().map(|(_, dto)| dto).collect();

    // 2. Visible places sorted by famous/market-first, then display name, then place_id.
    let mut places: Vec<(bool, bool, GodModeOptionDto)> = db
        .places
        .iter()
        .filter(|(_, pl)| pl.hidden != Some(true) && !pl.name.trim().is_empty())
        .map(|(lid, pl)| {
            (
                pl.famous == Some(true),
                pl.market == Some(true),
                GodModeOptionDto {
                    id: lid.to_string(),
                    label: pl.name.clone(),
                    category: pl.kind.clone(),
                    tier: None,
                },
            )
        })
        .collect();
    places.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| a.2.label.cmp(&b.2.label))
            .then_with(|| a.2.id.cmp(&b.2.id))
    });
    catalog.places = places.into_iter().map(|(_, _, dto)| dto).collect();

    // 3. Regions sorted by name, then region_id.
    let mut regions: Vec<GodModeOptionDto> = db
        .regions
        .iter()
        .map(|(rid, r)| GodModeOptionDto {
            id: rid.to_string(),
            label: r.name.clone(),
            category: Some("region".to_owned()),
            tier: None,
        })
        .collect();
    regions.sort_by(|a, b| a.label.cmp(&b.label).then_with(|| a.id.cmp(&b.id)));
    catalog.regions = regions;

    // 4. Transferable owned items (bounded top-64 priority owners + global top list for `transfer_artifact`).
    let mut per_owner: BTreeMap<String, Vec<GodModeOwnedItemDto>> = BTreeMap::new();
    let mut owner_rank_meta: BTreeMap<String, OwnerRankMeta> = BTreeMap::new();
    let mut global_ranked: Vec<(bool, bool, i32, i32, GodModeOwnedItemDto)> = Vec::new();
    for (iid, it) in db.items.iter() {
        if !is_transferable_item(it) {
            continue;
        }
        let owner_pid = it
            .owner_id
            .as_deref()
            .and_then(|s| s.trim().parse::<PersonId>().ok());
        let Some(opid) = owner_pid else {
            continue;
        };
        let Some(owner) = db.people.get(opid) else {
            continue;
        };
        if !owner.alive || owner.is_beast {
            continue;
        }
        let item_id_s = iid.to_string();
        if is_locked_in_sealing_job(owner, &item_id_s) {
            continue;
        }
        let divine_touched =
            owner.extras.get("divine_touched").and_then(Value::as_bool) == Some(true);
        let watched = owner.observer_watched == Some(true);
        let owner_priority = owner.is_player || watched || divine_touched;
        let notable = is_notable_transfer_kind(it);
        if !owner_priority && !notable {
            continue;
        }
        let owner_id = opid.to_string();
        let owner_name = display_person_name(owner);
        let tier = it.tier.or(it.grade).unwrap_or(0).clamp(0, 5) as i32;
        let rarity = it.rarity.unwrap_or(1).clamp(1, 5) as i32;
        let unique = it.unique == Some(true) || it.named.as_deref().is_some_and(|s| !s.is_empty());
        let dto = GodModeOwnedItemDto {
            item_id: item_id_s,
            name: item_label(db, gd, iid),
            kind: it.kind.clone().unwrap_or_else(|| "item".to_owned()),
            tier,
            rarity,
            owner_id: Some(owner_id.clone()),
            owner_name: Some(owner_name),
            unique,
        };
        let meta = owner_rank_meta
            .entry(owner_id.clone())
            .or_insert(OwnerRankMeta {
                is_player: owner.is_player,
                divine_touched,
                watched,
                has_unique: false,
                max_tier: 0,
                realm_index: owner.realm_index,
            });
        meta.has_unique |= unique;
        meta.max_tier = meta.max_tier.max(tier);
        per_owner.entry(owner_id).or_default().push(dto.clone());
        if notable || owner_priority {
            global_ranked.push((owner_priority, unique, tier, rarity, dto));
        }
    }
    let mut ranked_owners: Vec<(String, OwnerRankMeta)> = owner_rank_meta.into_iter().collect();
    ranked_owners.sort_by(|a, b| {
        b.1.is_player
            .cmp(&a.1.is_player)
            .then_with(|| b.1.divine_touched.cmp(&a.1.divine_touched))
            .then_with(|| b.1.watched.cmp(&a.1.watched))
            .then_with(|| b.1.has_unique.cmp(&a.1.has_unique))
            .then_with(|| b.1.max_tier.cmp(&a.1.max_tier))
            .then_with(|| b.1.realm_index.cmp(&a.1.realm_index))
            .then_with(|| a.0.cmp(&b.0))
    });
    let mut bounded_per_owner: BTreeMap<String, Vec<GodModeOwnedItemDto>> = BTreeMap::new();
    for (oid, _) in ranked_owners.into_iter().take(MAX_OWNED_ITEM_OWNERS) {
        if let Some(mut items) = per_owner.remove(&oid) {
            items.sort_by(|a, b| {
                b.unique
                    .cmp(&a.unique)
                    .then_with(|| b.tier.cmp(&a.tier))
                    .then_with(|| b.rarity.cmp(&a.rarity))
                    .then_with(|| a.item_id.cmp(&b.item_id))
            });
            items.truncate(PER_OWNER_ITEM_CAP);
            bounded_per_owner.insert(oid, items);
        }
    }
    global_ranked.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.cmp(&a.2))
            .then_with(|| b.3.cmp(&a.3))
            .then_with(|| a.4.item_id.cmp(&b.4.item_id))
    });
    catalog.transferable_items = global_ranked
        .into_iter()
        .take(GLOBAL_TRANSFERABLE_CAP)
        .map(|(_, _, _, _, dto)| dto)
        .collect();
    catalog.owned_items_by_person = bounded_per_owner;
}

fn populate_game_data_catalogs(catalog: &mut GodModeCatalogDto, gd: &GameData, lang: Lang) {
    let mut seen_tpl: BTreeSet<String> = BTreeSet::new();
    let mut push_tpl = |id: &str, label: &str, cat: &str, tier: Option<i32>| {
        let clean = id.trim();
        if clean.is_empty() || !seen_tpl.insert(clean.to_owned()) {
            return;
        }
        let disp = if label.trim().is_empty() {
            clean.to_owned()
        } else {
            label.trim().to_owned()
        };
        catalog.item_templates.push(GodModeOptionDto {
            id: clean.to_owned(),
            label: disp,
            category: Some(cat.to_owned()),
            tier,
        });
    };

    for (_, k, d) in gd.named_items.iter() {
        push_tpl(k, &d.name, "named", Some(d.grade as i32));
    }
    for (_, k, d) in gd.combat_items.iter() {
        push_tpl(k, &d.name, "artifact", None);
    }
    for (_, k, d) in gd.items_recipes.recipes.iter() {
        push_tpl(
            k,
            &d.name,
            "pill",
            Some(((d.min_level as i32) / 2).clamp(0, 4)),
        );
    }
    for (_, k, d) in gd.items_herbs.herbs.iter() {
        push_tpl(k, &d.name, "herb", Some(d.rarity as i32));
    }
    for (_, k, d) in gd.items_materials.iter() {
        push_tpl(k, &d.name, "material", Some(d.rarity as i32));
    }
    for (_, k, d) in gd.items_treasures.iter() {
        push_tpl(k, &d.name, "treasure", Some(d.rarity as i32));
    }
    for (_, k, d) in gd.crafting_talismans.talismans.iter() {
        let nm = if d.name.trim().is_empty() {
            d.name_en.as_str()
        } else {
            d.name.as_str()
        };
        push_tpl(k, nm, "talisman", None);
    }
    for (_, k, d) in gd.crafting_diagrams.diagrams.iter() {
        push_tpl(k, &d.name, "diagram", Some(d.grade as i32));
    }
    for (_, k, d) in gd.items_cong_phap.templates.iter() {
        push_tpl(k, &d.name, "cong_phap", Some(d.tier as i32));
        catalog.techniques.push(GodModeOptionDto {
            id: k.to_owned(),
            label: d.name.clone(),
            category: Some(d.tech_kind.clone()),
            tier: Some(d.tier as i32),
        });
    }
    catalog.techniques.sort_by(|a, b| {
        a.tier
            .cmp(&b.tier)
            .then_with(|| a.label.cmp(&b.label))
            .then_with(|| a.id.cmp(&b.id))
    });

    for (_, _, td) in gd.traits.iter() {
        if td.id.starts_with("__") || td.id.trim().is_empty() {
            continue;
        }
        catalog.traits.push(GodModeOptionDto {
            id: td.id.clone(),
            label: trait_label(Some(gd), &td.id, lang),
            category: Some(td.category.clone()),
            tier: None,
        });
    }
    catalog.traits.sort_by(|a, b| {
        a.category
            .cmp(&b.category)
            .then_with(|| a.label.cmp(&b.label))
            .then_with(|| a.id.cmp(&b.id))
    });

    let mut seen_ev: BTreeSet<String> = BTreeSet::new();
    for (_, k, ev) in gd.events_templates.templates.iter() {
        if !seen_ev.insert(k.to_owned()) {
            continue;
        }
        let lbl = if ev.title.trim().is_empty() {
            k.to_owned()
        } else {
            ev.title.trim().to_owned()
        };
        catalog.event_templates.push(GodModeOptionDto {
            id: k.to_owned(),
            label: lbl,
            category: Some("event".to_owned()),
            tier: None,
        });
    }
    catalog
        .event_templates
        .sort_by(|a, b| a.label.cmp(&b.label).then_with(|| a.id.cmp(&b.id)));
}
