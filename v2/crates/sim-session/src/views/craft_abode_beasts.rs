//! Live `BeastsDetailView` builder split from `craft_abode.rs` (`<= 780` LOC).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{BeastDto, BeastsDetailView, InsectColonyDto};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::super::{Lang, beast_loyalty, item_template_id, json_str, resolve_person_id};

/// Canonical `items_materials.json` material IDs with `resource_kind == "beast"`.
const BEAST_RESOURCE_MATERIAL_IDS: [&str; 7] = [
    "yeu_dan",
    "yeu_cot",
    "yeu_thu_bi",
    "yeu_vuong_cot",
    "hoa_hinh_yeu_dan",
    "yeu_dan_kim",
    "yeu_hon_tinh",
];

/// Builds live [`BeastsDetailView`] from owned spirit beasts and insect colonies,
/// filtering locked eggs/broods and restricting `feed_item_ids` to beast cores & matching herbs
/// (`RC5C-P1-12`).
#[must_use]
pub fn build_beasts_detail(session: &SessionState, db: &WorldDb) -> BeastsDetailView {
    build_beasts_detail_with_data(session, db, None)
}

/// Builds live [`BeastsDetailView`] resolving localized insect species names & `tier` (`RC14-5C-38`)
/// and shared canonical beast loyalty (`RC14-5C-39`).
#[must_use]
pub fn build_beasts_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> BeastsDetailView {
    build_beasts_detail_with_locale(session, db, gd, "")
}

/// Builds live [`BeastsDetailView`] honoring `locale` for localized insect species names
/// (`RC15-5C-33`, `RC16-5C-18`).
#[must_use]
pub fn build_beasts_detail_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> BeastsDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let mut beasts = Vec::new();
    let mut beast_elements: BTreeSet<String> = BTreeSet::new();
    for &bid in db.living() {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || b.owner_id.as_deref() != Some(owner_key.as_str()) {
            continue;
        }
        let is_locked = b.extras.get("reserved").and_then(Value::as_bool) == Some(true)
            || b.extras.get("consigned").and_then(Value::as_bool) == Some(true);
        if is_locked && b.hatched == Some(false) {
            continue;
        }
        if let Some(el) = b
            .extras
            .get("element")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            beast_elements.insert(el.to_ascii_lowercase());
        }
        if let Some(lc) = b
            .linh_can
            .as_ref()
            .and_then(|v| v.get("elements"))
            .and_then(Value::as_object)
        {
            for (el, val) in lc {
                if val.as_f64().unwrap_or(0.0) > 0.0 {
                    beast_elements.insert(el.to_ascii_lowercase());
                }
            }
        }
        beasts.push(BeastDto {
            entity_id: bid.to_string(),
            name: b.name.clone(),
            // Prefer typed `family_id` when `species` is absent (`RC505-P1-38`, `RC505-P1-40`).
            species: b
                .species
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| b.family_id.clone().filter(|s| !s.is_empty()))
                .or_else(|| {
                    b.extras
                        .get("family_id")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .unwrap_or_else(|| "spirit_beast".to_owned()),
            realm_index: b.realm_index as i32,
            hatched: true,
            // Align default `active_in_combat` to `true` matching `fight_companions.rs` (`RC505-P3-08`).
            active_in_combat: b.active_in_combat.unwrap_or(true),
            is_natal: b.is_natal.unwrap_or(false),
            loyalty: beast_loyalty(b),
        });
    }

    let insect_species_map = gd.and_then(|data| {
        data.creatures_linh_trung
            .config
            .get("species")
            .and_then(DataVal::as_map)
    });
    let mut colonies = Vec::new();
    if let Some(arr) = person
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
    {
        for (idx, c) in arr.iter().enumerate() {
            if c.get("reserved").and_then(Value::as_bool) == Some(true)
                || c.get("consigned").and_then(Value::as_bool) == Some(true)
            {
                continue;
            }
            let mode = json_str(Some(c), "mode").unwrap_or_else(|| {
                if c.get("dormant").and_then(Value::as_bool) == Some(true) {
                    "dormant".to_owned()
                } else {
                    "breed".to_owned()
                }
            });
            let deployed =
                if mode == "dormant" || c.get("dormant").and_then(Value::as_bool) == Some(true) {
                    false
                } else if let Some(d) = c.get("deploy_count").and_then(Value::as_i64) {
                    d > 0
                } else {
                    c.get("deployed")
                        .or_else(|| c.get("active"))
                        .and_then(Value::as_bool)
                        .unwrap_or(false)
                };
            let species = json_str(Some(c), "species_id")
                .or_else(|| json_str(Some(c), "species"))
                .or_else(|| json_str(Some(c), "family_id"))
                .unwrap_or_else(|| "spirit_insect".to_owned());
            let lang = Lang::of(locale);
            let catalog_name = insect_species_map
                .and_then(|m| m.get(&species))
                .and_then(|s| {
                    // RC16-5C-18: case-insensitive `Lang::of(locale)` supporting EN, VI, and ZH.
                    let pick =
                        |k: &str| s.get(k).and_then(DataVal::as_str).filter(|v| !v.is_empty());
                    match lang {
                        Lang::Vi => pick("name_vi").or_else(|| pick("name")),
                        Lang::Zh => pick("name_zh")
                            .or_else(|| pick("zh_name"))
                            .or_else(|| pick("name")),
                        Lang::En => pick("name_en").or_else(|| pick("name")),
                    }
                })
                .map(str::to_owned);
            let name = json_str(Some(c), "name")
                .or(catalog_name)
                .unwrap_or_else(|| format!("Swarm #{}", idx + 1));
            colonies.push(InsectColonyDto {
                colony_id: json_str(Some(c), "id").unwrap_or_else(|| format!("col_{idx}")),
                name,
                species,
                population: c
                    .get("population")
                    .or_else(|| c.get("count"))
                    .and_then(Value::as_i64)
                    .unwrap_or(10) as i32,
                mode,
                deployed,
                stone_substitute: c
                    .get("stone_substitute")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
                breed_target: c
                    .get("breed_target")
                    .and_then(Value::as_u64)
                    .map(|n| n as u32),
                realm_index: c
                    .get("tier")
                    .or_else(|| c.get("realm_index"))
                    .and_then(Value::as_i64)
                    .map(|n| n as i32),
            });
        }
    }

    let feed_item_ids = if owner_key.is_empty() {
        Vec::new()
    } else {
        // Strictly allow ONLY `resource_kind == "beast"` cores/materials and unplanted
        // matching-element herbs (NEVER non-core ore/pill fallbacks or locked/egg/brood items, `RC5C-P1-12`).
        let mut cores: Vec<String> = Vec::new();
        let mut herbs: Vec<String> = Vec::new();
        for iid in db.items_by_owner(&owner_key) {
            let Some(it) = db.items.get(*iid) else {
                continue;
            };
            if sim_world::economy::outbound::is_destroyed(it)
                || sim_world::economy::outbound::is_planted_herb(it)
                || it.reserved.unwrap_or(false)
                || it.bound.unwrap_or(false)
                || it.consigned.unwrap_or(false)
                || it.lost.unwrap_or(false)
                || it.qty.unwrap_or(1.0) <= 0.0
                || item_template_id(it) == Some("linh_thach_khoang")
                || it.id == "linh_thach_khoang"
            {
                continue;
            }
            let kind = it.kind.as_deref().unwrap_or("");
            if kind.contains("egg") || kind.contains("brood") {
                continue;
            }
            let is_beast_resource = it.extras.get("resource_kind").and_then(Value::as_str)
                == Some("beast")
                || item_template_id(it)
                    .is_some_and(|tid| BEAST_RESOURCE_MATERIAL_IDS.contains(&tid));
            if is_beast_resource {
                cores.push(it.id.clone());
            } else if kind == "herb" {
                let herb_el = it
                    .element
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_ascii_lowercase);
                let element_matches = match (beast_elements.is_empty(), herb_el.as_deref()) {
                    (false, Some(el)) => beast_elements.contains(el),
                    (false, None) => false,
                    (true, Some(_)) => true,
                    (true, None) => false,
                };
                if element_matches {
                    herbs.push(it.id.clone());
                }
            }
        }
        cores.extend(herbs);
        cores
    };

    BeastsDetailView {
        beasts,
        colonies,
        feed_item_ids,
    }
}
