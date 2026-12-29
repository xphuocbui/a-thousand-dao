//! Item grant, build-piece grant, breakthrough pill/herb resolution, and realm budget helpers
//! extracted from `events::effects_apply`.

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_state::WorldDb;

use crate::data_cache::{get_cached_story_data, realm_budget_value};
use crate::events::effects_artifact::{
    AuthoredArtifactSpec, CataloguePick, build_authored_artifact_item, grant_diagram_manual,
    is_named_unique, pick_catalogue_id, resolve_item_meta,
};

/// Computes `tu_vi_pct_max * stage_total_cost(person, rules)` matching v1 `EventBudget`.
pub(super) fn tu_vi_budget_amount(
    db: &WorldDb,
    gd: Option<&GameData>,
    root_pid: PersonId,
    realm: i64,
    frac: f64,
) -> f64 {
    let pct_max = lookup_budget(gd, realm, "tu_vi_pct_max");
    let cached = get_cached_story_data();
    let rules = gd
        .or_else(|| cached.as_deref().map(|c| &c.facts.rules))
        .unwrap_or(&EMPTY_GD);
    let stage = db.people.get(root_pid).map_or(0, |p| p.stage);
    let stage_cost = sim_rules::cultivation::ladder::stage_total_cost(rules, realm, stage);
    let base = if stage_cost > 0.0 {
        stage_cost * pct_max
    } else {
        40.0 * (1.0 + realm.max(0) as f64 * 2.5)
    };
    if frac.abs() < 1e-9 {
        return 0.0;
    }
    let c_kv = if frac > 0.0 {
        let facts = cached.as_deref().map(|c| &c.facts);
        let person = db.people.get(root_pid);
        facts.map_or(1.0, |f| crate::story_facts::fortune_ceiling_mult(f, person))
    } else {
        1.0
    };
    let gain = base * frac * c_kv;
    if frac > 0.0 {
        gain.max(1.0)
    } else {
        gain.min(-1.0)
    }
}

static EMPTY_GD: std::sync::LazyLock<GameData> = std::sync::LazyLock::new(GameData::default);

pub(crate) fn lookup_budget(gd: Option<&GameData>, realm: i64, key: &str) -> f64 {
    if let Some(data) = gd {
        return realm_budget_value(&data.events_budgets, realm, key);
    }
    if let Some(cached) = get_cached_story_data() {
        return realm_budget_value(&cached.events_budgets, realm, key);
    }
    realm_budget_value(&sim_data::EventsBudgetsDef::default(), realm, key)
}

/// Resolves the next realm's breakthrough pill recipe ID and name (`cultivation_realms.json`).
pub(super) fn resolve_next_breakthrough_recipe(
    gd: Option<&GameData>,
    realm: i64,
) -> Option<(String, String)> {
    let cached = get_cached_story_data();
    let data = gd.or_else(|| cached.as_deref().map(|c| &c.facts.rules))?;
    let next = usize::try_from(realm + 1).ok()?;
    let tag = data
        .realms
        .iter()
        .nth(next)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|r| r.get("item_tag"))
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())?;
    let rec = data
        .items_recipes
        .recipes
        .iter()
        .map(|(_, _, r)| r)
        .find(|r| r.effect.get("tag").and_then(DataVal::as_str) == Some(tag) || r.id == tag)?;
    Some((rec.id.clone(), rec.name.clone()))
}

/// Resolves a missing breakthrough herb `(herb_id, target_age)` for the next realm's pill
/// (`RC6-04-P1-08` / oracle `event_resolver.gd:2288-2323`):
/// - Main herbs: `age = (min_age + 1.0).max(1.0)`
/// - Elemental value herbs: steps from `mature_years` up to `500.0` until `herb_value_gd >= need`.
pub(super) fn resolve_plan_herb(
    db: &WorldDb,
    gd: Option<&GameData>,
    owner: PersonId,
    realm: i64,
) -> Option<(String, f64)> {
    const PLAN_HERB_AGE_SEARCH_CAP: f64 = 500.0;
    let cached = get_cached_story_data();
    let data = gd.or_else(|| cached.as_deref().map(|c| &c.facts.rules))?;
    let next = usize::try_from(realm + 1).ok()?;
    let tag = data
        .realms
        .iter()
        .nth(next)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|r| r.get("item_tag"))
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())?;
    let rec = data
        .items_recipes
        .recipes
        .iter()
        .map(|(_, _, r)| r)
        .find(|r| r.effect.get("tag").and_then(DataVal::as_str) == Some(tag) || r.id == tag)?;

    let owner_s = owner.to_string();
    let owned: Vec<(&str, f64, f64)> = db
        .items_by_owner(&owner_s)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| it.kind.as_deref() == Some("herb") && !it.lost.unwrap_or(false))
        .filter_map(|it| {
            let key = it
                .template_id
                .as_deref()
                .or_else(|| it.template.as_ref().and_then(Value::as_str))?;
            let qty = it.qty.unwrap_or(1.0);
            (qty > 0.0).then_some((key, it.age.unwrap_or(0.0), qty))
        })
        .collect();

    for ing in &rec.ingredients {
        if ing.extra.contains_key("herb") {
            let Some(want_herb) = ing
                .extra
                .get("herb")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let min_age = ing
                .extra
                .get("min_age")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let need_qty = ing
                .extra
                .get("qty")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
                .max(1.0);
            let held_qty: f64 = owned
                .iter()
                .filter(|(h, age, _)| *h == want_herb && *age + 1e-9 >= min_age)
                .map(|(_, _, q)| *q)
                .sum();
            if held_qty + 1e-6 < need_qty {
                return Some((want_herb.to_owned(), (min_age + 1.0).max(1.0)));
            }
        } else {
            let el = ing.element.as_str();
            if el.is_empty() {
                continue;
            }
            let held_val: f64 = owned
                .iter()
                .filter(|(h, _, _)| {
                    data.items_herbs
                        .herbs
                        .get_by_key(h)
                        .is_some_and(|d| d.element == el || d.elements.iter().any(|e| e == el))
                })
                .map(|(h, age, qty)| {
                    sim_rules::crafting::herbs::herb_value_gd(data, h, *age).unwrap_or(0.0) * *qty
                })
                .sum();
            if held_val + 1e-9 < ing.value {
                let herb_id = (!ing.usual.is_empty())
                    .then(|| ing.usual.clone())
                    .or_else(|| lowest_herb_for_element(data, el))?;
                let need_val = (ing.value - held_val).max(0.0);
                let mature = data
                    .items_herbs
                    .herbs
                    .get_by_key(&herb_id)
                    .map_or(10.0, |d| d.mature_years.max(1.0));
                let mut target_age = mature.min(PLAN_HERB_AGE_SEARCH_CAP);
                let mut cur = target_age.ceil() as i64;
                let cap_i = PLAN_HERB_AGE_SEARCH_CAP as i64;
                while cur <= cap_i {
                    let cand = cur as f64;
                    let val = sim_rules::crafting::herbs::herb_value_gd(data, &herb_id, cand)
                        .unwrap_or(0.0);
                    target_age = cand;
                    if val + 1e-9 >= need_val {
                        break;
                    }
                    cur += 1;
                }
                return Some((herb_id, target_age));
            }
        }
    }
    None
}

fn lowest_herb_for_element(data: &GameData, element: &str) -> Option<String> {
    let mut best: Option<(u32, f64, String)> = None;
    for (_, key, def) in data.items_herbs.herbs.iter() {
        let matches = def.element == element || def.elements.iter().any(|e| e == element);
        if !matches || key.is_empty() {
            continue;
        }
        let score = (def.rarity, def.base_value);
        if best.as_ref().is_none_or(|(r, bv, _)| score < (*r, *bv)) {
            best = Some((def.rarity, def.base_value, key.to_owned()));
        }
    }
    best.map(|(_, _, k)| k)
}

pub(super) fn per_realm_i64(
    budgets: &sim_data::EventsBudgetsDef,
    realm: i64,
    key: &str,
    fallback: [i64; 5],
) -> i64 {
    let slug = crate::data_cache::realm_index_to_slug(realm);
    let r_num = realm.clamp(0, 4).to_string();
    let rmap = budgets
        .per_realm
        .get(&slug.to_owned())
        .or_else(|| budgets.per_realm.get(&r_num));
    if let Some(val) = rmap.and_then(|m| m.get(key)).and_then(DataVal::as_i64) {
        return val;
    }
    fallback[realm.clamp(0, 4) as usize]
}

fn budget_default_offset(budgets: &sim_data::EventsBudgetsDef, key: &str, default: i64) -> i64 {
    budgets
        .config
        .get(key)
        .and_then(DataVal::as_i64)
        .unwrap_or(default)
}

/// Grants a real catalogue item honoring per-kind `events_budgets.json` realm caps & offsets,
/// herb `element` filtering, `herb_age_max`, `treasure` allowlists, and `talisman` qty clamp
/// (`RC6-04-P1-13`).
pub(super) fn grant_event_item(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner: PersonId,
    kind: &str,
    payload: &Value,
    realm: i64,
) -> Option<ItemId> {
    let cached = get_cached_story_data();
    let data = gd.or_else(|| cached.as_deref().map(|c| &c.facts.rules));
    if matches!(kind, "diagram" | "diagram_manual") {
        return grant_diagram_manual(db, data, rng, owner, payload, realm);
    }
    let default_budgets = sim_data::EventsBudgetsDef::default();
    let budgets = gd
        .map(|d| &d.events_budgets)
        .or_else(|| cached.as_deref().map(|c| &c.events_budgets))
        .unwrap_or(&default_budgets);

    let mut template_id = payload
        .get("recipe")
        .or_else(|| payload.get("herb"))
        .or_else(|| payload.get("material"))
        .or_else(|| payload.get("talisman"))
        .or_else(|| payload.get("treasure"))
        .or_else(|| payload.get("family_id"))
        .or_else(|| payload.get("species_id"))
        .or_else(|| payload.get("item"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let element_filter = payload
        .get("element")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());

    let art_cap = per_realm_i64(budgets, realm, "artifact_grade_max", [2, 3, 4, 4, 4]).clamp(1, 4);
    let art_def_off = budget_default_offset(budgets, "default_artifact_grade_offset", -1);
    let cp_cap = per_realm_i64(budgets, realm, "cong_phap_tier_max", [1, 2, 3, 3, 3]).clamp(1, 5);
    let cp_def_off = budget_default_offset(budgets, "default_cong_phap_tier_offset", -1);
    let herb_rar_cap =
        per_realm_i64(budgets, realm, "herb_rarity_max", [3, 4, 5, 5, 5]).clamp(1, 6);
    let herb_age_cap =
        per_realm_i64(budgets, realm, "herb_age_max", [40, 120, 400, 1000, 3000]).max(1) as f64;
    let mat_rar_cap =
        per_realm_i64(budgets, realm, "material_rarity_max", [2, 3, 4, 4, 4]).clamp(1, 6);
    let egg_rar_cap =
        per_realm_i64(budgets, realm, "beast_egg_rarity_max", [2, 3, 4, 5, 5]).clamp(1, 6);
    let brood_tier_cap =
        per_realm_i64(budgets, realm, "insect_brood_tier_max", [0, 1, 2, 3, 4]).clamp(0, 5);
    let pill_price_cap = per_realm_i64(
        budgets,
        realm,
        "pill_price_max",
        [150, 1500, 8000, 60000, 400000],
    ) as f64;

    let g_default = art_cap + art_def_off;
    let grade = payload
        .get("grade")
        .and_then(Value::as_i64)
        .unwrap_or_else(|| {
            g_default
                + payload
                    .get("grade_offset")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
        })
        .clamp(0, art_cap);
    if matches!(kind, "beast_egg" | "insect_brood") {
        return crate::events::effects_creatures::grant_creature_event_item(
            db,
            data,
            rng,
            owner,
            kind,
            payload,
            (egg_rar_cap, brood_tier_cap),
        );
    }
    if kind == "artifact" {
        let explicit_named = payload
            .get("named")
            .or_else(|| payload.get("named_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                (!template_id.is_empty()
                    && data.is_some_and(|d| d.named_items.get_by_key(&template_id).is_some()))
                .then_some(template_id.as_str())
            });
        let explicit_base = payload
            .get("base")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                (explicit_named.is_none() && !template_id.is_empty())
                    .then_some(template_id.as_str())
            });
        let art_tier = payload
            .get("tier")
            .and_then(Value::as_i64)
            .unwrap_or(realm)
            .clamp(0, 4);
        let iid = build_authored_artifact_item(
            db,
            data,
            rng,
            owner,
            &AuthoredArtifactSpec {
                named: explicit_named,
                base: explicit_base,
                element: element_filter,
                grade: Some(grade),
                tier: Some(art_tier),
                name_en: payload.get("name_en").and_then(Value::as_str),
                name_vi: payload.get("name_vi").and_then(Value::as_str),
                authored_scripted: false,
                require_valid_base: false,
            },
            realm,
        )?;
        if let Some(way_id) = payload
            .get("way_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            && let Some(it) = db.items.get_mut(iid)
        {
            it.extras
                .insert("way_id".to_owned(), Value::String(way_id.to_owned()));
        }
        return Some(iid);
    }
    let mut tier = match kind {
        "cong_phap" => {
            let t_default = cp_cap + cp_def_off;
            payload
                .get("tier")
                .and_then(Value::as_i64)
                .unwrap_or_else(|| {
                    t_default
                        + payload
                            .get("tier_offset")
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                })
                .clamp(0, cp_cap)
        }
        "talisman" => payload
            .get("tier")
            .and_then(Value::as_i64)
            .or_else(|| {
                payload
                    .get("tier_offset")
                    .and_then(Value::as_i64)
                    .map(|off| realm + off)
            })
            .unwrap_or(realm)
            .clamp(0, 4),
        _ => payload
            .get("tier")
            .and_then(Value::as_i64)
            .or_else(|| {
                payload
                    .get("tier_offset")
                    .and_then(Value::as_i64)
                    .map(|off| (grade + off).clamp(1, 5))
            })
            .unwrap_or_else(|| grade.clamp(1, 5)),
    };
    let kind_rar_cap = match kind {
        "herb" => herb_rar_cap,
        "material" => mat_rar_cap,
        "beast_egg" => egg_rar_cap,
        _ => art_cap.clamp(1, 5),
    };
    let rarity = payload
        .get("rarity")
        .or_else(|| payload.get("rarity_max"))
        .and_then(Value::as_i64)
        .map(|r| r.clamp(1, kind_rar_cap))
        .unwrap_or(kind_rar_cap);

    // Realm-budget treasure allowlists & pill price caps apply strictly to random/procedural
    // picks (`template_id.is_empty()`), matching oracle `event_resolver.gd:2319-2330` (`RC17-4A-06`).
    if template_id.is_empty() {
        if kind == "treasure" {
            let allowed =
                crate::events::effects_creatures::allowed_treasures_for_realm(budgets, data, realm);
            if allowed.is_empty() {
                return None;
            }
            template_id = allowed[rng.rand_bounded(allowed.len() as u32) as usize].clone();
        } else if let Some(d) = data {
            let pick_opt = pick_catalogue_id(
                d,
                &CataloguePick {
                    kind,
                    max_rarity: rarity,
                    max_tier: tier,
                    max_pill_price: pill_price_cap,
                    element: element_filter,
                },
                rng,
            );
            if matches!(
                kind,
                "herb" | "material" | "pill" | "cong_phap" | "talisman"
            ) && pick_opt.is_none()
            {
                return None;
            }
            template_id = pick_opt.unwrap_or_default();
        }
    }
    if template_id.is_empty() {
        template_id = kind.to_owned();
    }
    if kind == "talisman"
        && let Some(tdef) =
            data.and_then(|d| d.crafting_talismans.talismans.get_by_key(&template_id))
        && tdef.fields.get("tier_mode").and_then(DataVal::as_str) == Some("fixed")
        && let Some(ft) = tdef.fields.get("fixed_tier").and_then(DataVal::as_i64)
    {
        tier = ft.clamp(0, 4);
    }
    let mut named_id: Option<String> = None;
    let mut is_unique: Option<bool> = None;
    if let Some(d) = data
        && let Some(ndef) = d.named_items.get_by_key(&template_id)
    {
        let uniq = is_named_unique(d, ndef);
        if uniq {
            let already_exists = db.items_by_named().iter().any(|&iid| {
                db.items
                    .get(iid)
                    .is_some_and(|it| it.named.as_deref() == Some(ndef.id.as_str()))
            });
            if already_exists {
                return None;
            }
        }
        named_id = Some(ndef.id.clone());
        is_unique = Some(uniq);
    }
    let (name, val) = resolve_item_meta(data, kind, &template_id, realm);
    let raw = db.alloc_id("items");
    let iid = ItemId::from_raw(raw)?;
    let mut qty = payload
        .get("qty")
        .or_else(|| payload.get("amount"))
        .and_then(Value::as_f64)
        .filter(|q| q.is_finite() && *q > 0.0)
        .unwrap_or(1.0);
    if kind == "talisman" {
        qty = qty.clamp(1.0, 2.0);
    }
    let element = element_filter.map(str::to_owned).or_else(|| {
        if kind == "herb" {
            data.and_then(|d| d.items_herbs.herbs.get_by_key(&template_id))
                .map(|h| h.element.clone())
                .filter(|s| !s.is_empty())
        } else {
            None
        }
    });
    let bypass_age_cap = payload
        .get("bypass_age_cap")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let quality = if kind == "pill" {
        payload
            .get("quality")
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64)))
            .map(|q| Value::Number(q.clamp(0, 3).into()))
    } else {
        None
    };
    let age = payload
        .get("age")
        .and_then(Value::as_f64)
        .or_else(|| {
            let arr = payload.get("age_range").and_then(Value::as_array)?;
            let lo = arr.first().and_then(Value::as_f64).unwrap_or(1.0);
            let hi = arr.get(1).and_then(Value::as_f64).unwrap_or(lo).max(lo);
            Some((lo + f64::from(rng.randf()) * (hi - lo)).round().max(1.0))
        })
        .or_else(|| (kind == "herb").then_some(5.0))
        .map(|a| {
            if kind == "herb" && !bypass_age_cap {
                a.min(herb_age_cap).max(1.0)
            } else {
                a.max(1.0)
            }
        });
    let mut extras = sim_core::OrdMap::new();
    if let Some(way_id) = payload
        .get("way_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        extras.insert("way_id".to_owned(), Value::String(way_id.to_owned()));
    }
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_string()),
            kind: Some(kind.to_owned()),
            template_id: Some(template_id),
            name: Some(name),
            element,
            age,
            grade: Some(grade),
            quality,
            rarity: Some(rarity),
            tier: Some(tier),
            qty: Some(qty),
            value: Some(val),
            named: named_id,
            unique: is_unique,
            extras,
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

/// Grants a concrete build-matched item (`named`/`set_piece`/`cong_phap`/`diagram_manual`) for `build_piece`.
pub(super) fn grant_build_piece(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner: PersonId,
    payload: &Value,
    realm: i64,
) -> Option<ItemId> {
    let slot = payload
        .get("pool")
        .or_else(|| payload.get("kind"))
        .or_else(|| payload.get("slot"))
        .and_then(Value::as_str)
        .unwrap_or("artifact");
    let kind = match slot {
        "cong_phap" | "manual" => "cong_phap",
        "diagram" | "diagram_manual" => "diagram_manual",
        _ => "artifact",
    };
    let mut item_payload = payload.clone();
    if item_payload.get("item").is_none()
        && let Some(id) = payload
            .get("named_id")
            .or_else(|| payload.get("tech_id"))
            .or_else(|| payload.get("id"))
        && let Some(obj) = item_payload.as_object_mut()
    {
        obj.insert("item".to_owned(), id.clone());
    }
    let cached_story = get_cached_story_data();
    let resolved_gd = gd.or_else(|| cached_story.as_deref().map(|c| &c.facts.rules));
    if matches!(slot, "named" | "set_piece") && item_payload.get("item").is_none() {
        let Some(d) = resolved_gd else {
            return grant_event_item(db, gd, rng, owner, "cong_phap", &item_payload, realm);
        };
        let default_budgets = sim_data::EventsBudgetsDef::default();
        let budgets = gd
            .map(|x| &x.events_budgets)
            .or_else(|| cached_story.as_deref().map(|c| &c.events_budgets))
            .unwrap_or(&default_budgets);
        let rar_off = payload
            .get("rarity_offset")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let art_cap = per_realm_i64(budgets, realm, "artifact_grade_max", [2, 3, 4, 4, 4]);
        let grade_cap = (art_cap + rar_off).clamp(1, 4);
        let grade_floor = (grade_cap - 1).clamp(1, grade_cap);
        let tag_bias = payload
            .get("tag_bias")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let owner_s = owner.to_string();
        let mut owned_named: sim_core::OrdMap<String, ()> = sim_core::OrdMap::new();
        for &iid in db.items_by_owner(&owner_s) {
            if let Some(nid) = db
                .items
                .get(iid)
                .and_then(|it| it.named.as_deref())
                .filter(|s| !s.is_empty())
            {
                owned_named.insert(nid.to_owned(), ());
            }
        }
        let mut world_named: sim_core::OrdMap<String, ()> = sim_core::OrdMap::new();
        for &iid in db.items_by_named() {
            if let Some(nid) = db
                .items
                .get(iid)
                .and_then(|it| it.named.as_deref())
                .filter(|s| !s.is_empty())
            {
                world_named.insert(nid.to_owned(), ());
            }
        }
        let mut piece_to_set: sim_core::OrdMap<&str, &str> = sim_core::OrdMap::new();
        let mut owned_sets: sim_core::OrdMap<&str, ()> = sim_core::OrdMap::new();
        let mut set_scopes: sim_core::OrdMap<&str, Vec<String>> = sim_core::OrdMap::new();
        for (_, sid, set_def) in d.items_sets.sets.iter() {
            let mut scopes = Vec::new();
            for b in &set_def.bonuses {
                for m in &b.mods {
                    for sc in &m.scope {
                        let s = sc.trim().to_ascii_lowercase();
                        if !s.is_empty() && !scopes.contains(&s) {
                            scopes.push(s);
                        }
                    }
                }
            }
            set_scopes.insert(sid, scopes);
            for pid in &set_def.pieces {
                piece_to_set.insert(pid.as_str(), sid);
                if owned_named.contains_key(pid) {
                    owned_sets.insert(sid, ());
                }
            }
        }
        let mut sig_tags: sim_core::OrdMap<String, ()> = sim_core::OrdMap::new();
        if tag_bias
            && let Some(p) = db.people.get(owner)
            && let Some(lc) = p.linh_can.as_ref()
        {
            for grp in ["elements", "variants"] {
                if let Some(obj) = lc.get(grp).and_then(Value::as_object) {
                    for (k, v) in obj {
                        if v.as_f64().is_some_and(|x| x > 0.0) {
                            sig_tags.insert(k.trim().to_ascii_lowercase(), ());
                        }
                    }
                }
            }
        }
        let mut primary: Vec<(&str, f64)> = Vec::new();
        let mut fallback: Vec<(&str, f64)> = Vec::new();
        for (_, k, n) in d.named_items.iter() {
            if owned_named.contains_key(&n.id)
                || i64::from(n.grade) > grade_cap
                || (is_named_unique(d, n) && world_named.contains_key(&n.id))
            {
                continue;
            }
            let set_id = piece_to_set.get(n.id.as_str()).copied();
            if slot == "set_piece" && set_id.is_none() {
                continue;
            }
            let mut w = 1.0 + 0.25 * f64::from(n.grade.saturating_sub(1));
            if let Some(sid) = set_id
                && owned_sets.contains_key(sid)
            {
                w *= 3.0;
            }
            if tag_bias && !sig_tags.is_empty() {
                let mut overlap = 0usize;
                for raw in [&n.element, &n.family, &n.base] {
                    let s = raw.trim().to_ascii_lowercase();
                    if !s.is_empty() && sig_tags.contains_key(&s) {
                        overlap += 1;
                    }
                }
                for m in &n.modifiers {
                    if m.scope
                        .iter()
                        .any(|sc| sig_tags.contains_key(&sc.trim().to_ascii_lowercase()))
                    {
                        overlap += 1;
                    }
                }
                if let Some(sid) = set_id
                    && let Some(scs) = set_scopes.get(sid)
                    && scs.iter().any(|s| sig_tags.contains_key(s))
                {
                    overlap += 1;
                }
                if overlap > 0 {
                    w *= 1.0 + 2.5 * (overlap as f64);
                }
            }
            if i64::from(n.grade) >= grade_floor {
                primary.push((k, w));
            } else {
                fallback.push((k, w));
            }
        }
        let mut chosen_pool = if !primary.is_empty() {
            primary
        } else {
            fallback
        };
        if chosen_pool.is_empty() {
            return grant_event_item(db, gd, rng, owner, "cong_phap", &item_payload, realm);
        }
        chosen_pool.sort_by(|a, b| a.0.cmp(b.0));
        let weights: Vec<f64> = chosen_pool.iter().map(|(_, w)| *w).collect();
        let idx = crate::events::gates::weighted_index(&weights, f64::from(rng.randf()))?;
        if let Some(obj) = item_payload.as_object_mut() {
            obj.insert(
                "item".to_owned(),
                Value::String(chosen_pool[idx].0.to_owned()),
            );
        }
    }
    grant_event_item(db, gd, rng, owner, kind, &item_payload, realm)
}
