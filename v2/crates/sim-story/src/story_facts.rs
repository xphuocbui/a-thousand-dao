//! Narrow read-only rule facts captured beside the narrative tables.
//!
//! Tick entrypoints and the condition evaluator receive no `GameData`, so the few rule tables the
//! narrative layer has to consult (realm ladder, traits' opened hooks, Dao Way requirements, item
//! catalogues, market price bands) travel with [`crate::data_cache::CachedStoryData`].

use serde_json::{Map, Value, json};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::cultivation::ladder;

/// Number of seasons in one year (`spring`, `summer`, `autumn`, `winter`).
pub const SEASONS_PER_YEAR: i64 = 4;

/// Ways one cultivator may hold without the Avatar capstone.
const BASE_MAX_WAYS: usize = 4;

/// Hook roll parameters from `events_hooks.json["hooks"]`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct HookChance {
    /// Chance that a raised hook yields a fresh event.
    pub chance: f64,
    /// Optional cap of fresh events per season (`0` means uncapped).
    pub max_per_season: i64,
}

/// Dao Way metadata needed by conditions and awakening effects.
#[derive(Debug, Default, Clone)]
pub struct WayFact {
    /// Display name.
    pub name: String,
    /// Way category slug.
    pub category: String,
    /// Spiritual root requirement.
    pub req: DataVal,
}

/// Rule facts snapshot shared by every narrative tick.
#[derive(Debug, Default, Clone)]
pub struct StoryFacts {
    /// `GameData` holding only the rule tables listed in [`StoryFacts::from_game_data`].
    pub rules: GameData,
    /// Dao Way facts keyed by Way ID.
    pub ways: OrdMap<String, WayFact>,
    /// Cast keys with an authored `wants`.
    pub cast_wants: OrdMap<String, ()>,
    /// Cast keys with an authored `secret`.
    pub cast_secrets: OrdMap<String, ()>,
    /// Lowest price multiplier per goods kind.
    pub price_min: OrdMap<String, f64>,
    /// Highest price multiplier per goods kind.
    pub price_max: OrdMap<String, f64>,
    /// Hook roll parameters keyed by hook slug.
    pub hooks: OrdMap<String, HookChance>,
    /// `economy.json["appraisal"]["diagram_manual_base_value"]` (`[40, 200, 1200, 6000, 30000]`).
    pub diagram_manual_base_value: Vec<f64>,
}

impl StoryFacts {
    /// Captures the rule tables from `gd`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let rules = GameData {
            realms: gd.realms.clone(),
            cultivation_realms_meta: gd.cultivation_realms_meta.clone(),
            dao_constants: gd.dao_constants.clone(),
            dao_do_capabilities: gd.dao_do_capabilities.clone(),
            dao_do_map: gd.dao_do_map.clone(),
            dao_do_tree: gd.dao_do_tree.clone(),
            dao_do_masteries: gd.dao_do_masteries.clone(),
            dao_do_side_trees: gd.dao_do_side_trees.clone(),
            dao_ways: gd.dao_ways.clone(),
            character_attributes: gd.character_attributes.clone(),
            character_elements: gd.character_elements.clone(),
            character_stat_labels: gd.character_stat_labels.clone(),
            character_edges: gd.character_edges.clone(),
            traits: gd.traits.clone(),
            traits_meta: gd.traits_meta.clone(),
            world_names: gd.world_names.clone(),
            named_items: gd.named_items.clone(),
            items_artifacts: gd.items_artifacts.clone(),
            items_sets: gd.items_sets.clone(),
            items_cong_phap: gd.items_cong_phap.clone(),
            items_herbs: gd.items_herbs.clone(),
            items_materials: gd.items_materials.clone(),
            items_recipes: gd.items_recipes.clone(),
            items_treasures: gd.items_treasures.clone(),
            combat_effects: gd.combat_effects.clone(),
            combat_bases: gd.combat_bases.clone(),
            combat_items: gd.combat_items.clone(),
            crafting_diagrams: gd.crafting_diagrams.clone(),
            crafting_formations: gd.crafting_formations.clone(),
            crafting_talismans: gd.crafting_talismans.clone(),
            creatures_linh_thu: gd.creatures_linh_thu.clone(),
            creatures_linh_trung: gd.creatures_linh_trung.clone(),
            events_budgets: gd.events_budgets.clone(),
            great_projects: gd.great_projects.clone(),
            world_generation: gd.world_generation.clone(),
            ..GameData::default()
        };
        let mut ways = OrdMap::new();
        for (_, id, w) in gd.dao_ways.iter() {
            ways.insert(
                id.to_owned(),
                WayFact {
                    name: w.name.clone(),
                    category: w.category.clone(),
                    req: w.req.clone(),
                },
            );
        }
        let mut cast_wants = OrdMap::new();
        let mut cast_secrets = OrdMap::new();
        for (_, key, p) in gd.world_history.people.iter() {
            for (field, set) in [("wants", &mut cast_wants), ("secret", &mut cast_secrets)] {
                if p.extra.get(field).is_some_and(dataval_has_text) {
                    set.insert(key.to_owned(), ());
                }
            }
        }
        let classes = gd.economy.sections.get("classes").and_then(DataVal::as_map);
        let band = |key: &str| {
            let mut out = OrdMap::new();
            if let Some(m) = classes.and_then(|c| c.get(key)).and_then(DataVal::as_map) {
                for (k, v) in m.iter() {
                    if let Some(f) = v.as_f64() {
                        out.insert(k.clone(), f);
                    }
                }
            }
            out
        };
        let mut hooks = OrdMap::new();
        for (slug, cfg) in gd.events_hooks.hooks.iter() {
            hooks.insert(
                slug.clone(),
                HookChance {
                    chance: cfg.get("chance").and_then(DataVal::as_f64).unwrap_or(1.0),
                    max_per_season: cfg
                        .get("max_per_season")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0),
                },
            );
        }
        let diagram_manual_base_value = gd
            .economy
            .sections
            .get("appraisal")
            .and_then(|a| a.get("diagram_manual_base_value"))
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
            .unwrap_or_default();
        Self {
            rules,
            ways,
            cast_wants,
            cast_secrets,
            price_min: band("p_min"),
            price_max: band("p_max"),
            hooks,
            diagram_manual_base_value,
        }
    }

    /// Hook roll parameters, defaulting to an always-firing hook when unconfigured.
    #[must_use]
    pub fn hook_chance(&self, hook: &str) -> HookChance {
        self.hooks.get(hook).copied().unwrap_or(HookChance {
            chance: 1.0,
            max_per_season: 0,
        })
    }

    /// True when `person` stands at a filled bottleneck bar of the level ladder.
    #[must_use]
    pub fn at_bottleneck(&self, person: &PersonRecord) -> bool {
        person
            .extras
            .get("at_bottleneck")
            .and_then(Value::as_bool)
            .unwrap_or_else(|| ladder::at_bottleneck(person, &self.rules))
    }

    /// True when `person` reached the top level of the ladder.
    #[must_use]
    pub fn is_capped(&self, person: &PersonRecord) -> bool {
        person.level >= ladder::level_cap(&self.rules)
    }

    /// Base lifespan of `realm_index` in years.
    #[must_use]
    pub fn realm_lifespan(&self, realm_index: i64) -> f64 {
        let idx = realm_index.max(0) as usize;
        self.rules.realms.iter().nth(idx).map_or_else(
            || [100.0, 200.0, 500.0, 1000.0, 2000.0][idx.min(4)],
            |(_, _, r)| f64::from(r.lifespan),
        )
    }

    /// Localised realm display name.
    #[must_use]
    pub fn realm_name(&self, realm_index: i64) -> String {
        let idx = realm_index.max(0) as usize;
        self.rules.realms.iter().nth(idx).map_or_else(
            || ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"][idx.min(4)].to_owned(),
            |(_, _, r)| r.name.clone(),
        )
    }

    /// Years left before `person` reaches the end of their lifespan.
    #[must_use]
    pub fn lifespan_left(&self, person: &PersonRecord) -> f64 {
        (self.realm_lifespan(person.realm_index) + person.lifespan_bonus - person.age).max(0.0)
    }

    /// Resolves a realm written as an index, a numeric string, or a realm slug.
    #[must_use]
    pub fn realm_index_of(&self, raw: &Value) -> Option<i64> {
        if let Some(i) = json_i64(raw) {
            return Some(i);
        }
        let slug = raw.as_str()?.trim();
        self.rules
            .realms
            .iter()
            .position(|(_, id, _)| id == slug)
            .map(|p| p as i64)
            .or_else(|| {
                let idx = crate::data_cache::realm_slug_to_index(slug);
                (idx > 0
                    || matches!(
                        slug.to_ascii_lowercase().as_str(),
                        "luyen_khi" | "qi_refining"
                    ))
                .then_some(idx)
            })
    }

    /// True when any trait held by `person` opens `hook` (`"event:<slug>"`).
    #[must_use]
    pub fn opens_hook(&self, person: &PersonRecord, hook: &str) -> bool {
        let slug = hook.strip_prefix("event:").unwrap_or(hook);
        if slug.is_empty() {
            return false;
        }
        held_trait_ids(person).iter().any(|tid| {
            self.rules.traits.get_by_key(tid).is_some_and(|t| {
                t.opens
                    .iter()
                    .any(|o| o.strip_prefix("event:").unwrap_or(o) == slug)
            })
        })
    }

    /// Authored but not yet awakened `(way_id, facet)` of a living, Way-less NPC.
    #[must_use]
    pub fn scripted_way(&self, person: &PersonRecord) -> Option<(String, String)> {
        if !person.alive || person.is_player || person.is_beast || !ways_of(person).is_empty() {
            return None;
        }
        let text = |v: Option<&Value>| {
            v.and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        };
        if let Some(sd) = person.scripted_dao.as_ref() {
            if sd.is_null() || sd.get("awakened").and_then(Value::as_bool) == Some(true) {
                return None;
            }
            if let Some(way) = text(Some(sd)).or_else(|| text(sd.get("way_id"))) {
                return Some((way, text(sd.get("facet")).unwrap_or_default()));
            }
            return None;
        }
        None
    }

    /// True iff *The Avatar Walks* capstone is open in `phan_than` (matches `sim_rules::dao::way::has_avatar_fifth_dao`).
    #[must_use]
    pub fn has_avatar_fifth_dao(&self, person: &PersonRecord) -> bool {
        if !ways_of(person).iter().any(|w| w == "phan_than") {
            return false;
        }
        let Some(def) = self.rules.dao_ways.get_by_key("phan_than") else {
            return false;
        };
        let Some(open_arr) = person
            .way_nodes_open
            .as_ref()
            .and_then(|m| m.get("phan_than"))
            .and_then(Value::as_array)
        else {
            return false;
        };
        let graph = sim_rules::dao::way::WayGraph::from_def(def);
        open_arr.iter().any(|v| {
            v.as_u64()
                .and_then(|u| u32::try_from(u).ok())
                .or_else(|| {
                    v.as_f64()
                        .filter(|f| f.is_finite() && *f >= 0.0)
                        .map(|f| f as u32)
                })
                .is_some_and(|nid| graph.effect_of(nid) == Some("The Avatar Walks"))
        })
    }

    /// Maximum Dao Ways `person` may hold (`4` base, `5` with *The Avatar Walks* capstone).
    #[must_use]
    pub fn max_ways(&self, person: &PersonRecord) -> usize {
        if self.has_avatar_fifth_dao(person) {
            BASE_MAX_WAYS + 1
        } else {
            BASE_MAX_WAYS
        }
    }

    /// Glimpse slot key for `person`'s realm (or `"avatar"` bonus slot), or `None` when exhausted.
    #[must_use]
    pub fn glimpse_slot(&self, person: &PersonRecord) -> Option<String> {
        let need = i64::from(self.rules.dao_constants.dao_glimpse_realm_min);
        if person.realm_index < need || ways_of(person).len() >= self.max_ways(person) {
            return None;
        }
        let slot_used = |key: &str| {
            person
                .way_glimpses_used
                .as_ref()
                .and_then(|v| v.get(key))
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || person
                    .extras
                    .get(&format!("way_glimpse_used:{key}"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
        };
        let key = person.realm_index.to_string();
        if !slot_used(&key) {
            return Some(key);
        }
        if self.has_avatar_fifth_dao(person)
            && person.avatar_way_id.as_deref().is_none_or(str::is_empty)
            && !slot_used("avatar")
        {
            return Some("avatar".to_owned());
        }
        None
    }

    /// Mirrors v1 `DaoWay.can_glimpse_way`: a free slot plus at least one matching, eligible Way.
    #[must_use]
    pub fn can_glimpse_way(&self, person: &PersonRecord, way_id: &str, category: &str) -> bool {
        if !person.alive || person.is_beast || self.glimpse_slot(person).is_none() {
            return false;
        }
        let held = ways_of(person);
        let fits = |id: &str, w: &WayFact| {
            !held.iter().any(|h| h == id)
                && (category.is_empty() || w.category == category)
                && self.root_satisfies(person, &w.req)
        };
        if way_id.is_empty() {
            self.ways.iter().any(|(id, w)| fits(id, w))
        } else {
            self.ways.get(way_id).is_some_and(|w| fits(way_id, w))
        }
    }

    fn root_satisfies(&self, person: &PersonRecord, req: &DataVal) -> bool {
        let min_purity = f64::from(self.rules.dao_constants.dao_req_purity_min);
        let purity = |id: &str| {
            person.linh_can.as_ref().map_or(0.0, |lc| {
                let at = |group: &str| {
                    lc.get(group)
                        .and_then(|m| m.get(id))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                };
                at("elements").max(at("variants")) + at("road")
            })
        };
        let holds = |id: &str, need: f64| purity(id) >= need.max(min_purity) - 1e-6;
        let entries = |key: &str| -> Vec<(String, f64)> {
            req.get(key)
                .and_then(DataVal::as_map)
                .map(|m| {
                    m.iter()
                        .map(|(k, v)| (k.clone(), v.as_f64().unwrap_or(0.0)))
                        .collect()
                })
                .unwrap_or_default()
        };
        let any = entries("elements_any");
        let all_ok = ["elements", "variants", "variant"]
            .iter()
            .all(|k| entries(k).iter().all(|(id, need)| holds(id, *need)));
        let any_ok = any.is_empty() || any.iter().any(|(id, need)| holds(id, *need));
        let count_ok = req.get("elements_at_least").is_none_or(|v| {
            let count = v.get("count").and_then(DataVal::as_i64).unwrap_or(0);
            let need = v.get("purity").and_then(DataVal::as_f64).unwrap_or(0.0);
            let have = ["kim", "moc", "thuy", "hoa", "tho"]
                .iter()
                .filter(|el| holds(el, need))
                .count() as i64;
            have >= count
        });
        all_ok && any_ok && count_ok
    }

    /// Price multiplier band for goods of `kind`.
    #[must_use]
    pub fn price_band(&self, kind: &str) -> (f64, f64) {
        (
            self.price_min.get(kind).copied().unwrap_or(0.5),
            self.price_max.get(kind).copied().unwrap_or(3.0),
        )
    }

    /// Reads a number below `events_budgets.json[section][key]`.
    #[must_use]
    pub fn budget_number(&self, section: &str, key: &str, default: f64) -> f64 {
        self.rules
            .events_budgets
            .config
            .get(section)
            .and_then(|m| m.get(key))
            .and_then(DataVal::as_f64)
            .unwrap_or(default)
    }

    /// Slug lists such as `player_only_effects` from `events_budgets.json`.
    #[must_use]
    pub fn budget_list_contains(&self, key: &str, item: &str) -> bool {
        self.rules
            .events_budgets
            .allowed_lists
            .get(key)
            .is_some_and(|l| l.iter().any(|x| x == item))
            || self
                .rules
                .events_budgets
                .config
                .get(key)
                .and_then(DataVal::as_list)
                .is_some_and(|l| l.iter().any(|x| x.as_str() == Some(item)))
    }
}

fn dataval_has_text(v: &DataVal) -> bool {
    match v {
        DataVal::Null => false,
        DataVal::Str(s) => !s.trim().is_empty(),
        DataVal::List(l) => !l.is_empty(),
        DataVal::Map(m) => !m.is_empty(),
        _ => true,
    }
}

/// Reads an integer written as a JSON number or numeric string.
#[must_use]
pub fn json_i64(v: &Value) -> Option<i64> {
    v.as_i64()
        .or_else(|| v.as_f64().map(|f| f as i64))
        .or_else(|| v.as_str().and_then(|s| s.trim().parse::<i64>().ok()))
}

/// True when an optional record field carries real text or data.
#[must_use]
pub fn json_has_text(v: Option<&Value>) -> bool {
    match v {
        None | Some(Value::Null | Value::Bool(false)) => false,
        Some(Value::String(s)) => !s.trim().is_empty(),
        Some(Value::Array(a)) => !a.is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        Some(_) => true,
    }
}

/// Formats `pid` as `"p<N>"` into a stack buffer with zero heap allocation.
#[must_use]
pub fn fmt_pid_stack(pid: sim_core::PersonId, buf: &mut [u8; 16]) -> &str {
    let mut n = pid.as_u32();
    let mut pos = buf.len();
    loop {
        pos -= 1;
        buf[pos] = b'0' + (n % 10) as u8;
        n /= 10;
        if n == 0 {
            break;
        }
    }
    pos -= 1;
    buf[pos] = b'p';
    // Safety-free UTF-8 conversion: buffer contains only ASCII `b'p'` and `b'0'..=b'9'`.
    std::str::from_utf8(&buf[pos..]).unwrap_or("")
}

/// Visits every non-empty trait ID held by `person` across `traits` and `npc_traits` without allocating.
pub fn for_each_trait_id(person: &PersonRecord, mut f: impl FnMut(&str)) {
    for v in &person.traits {
        if let Some(t) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str))
            && !t.is_empty()
        {
            f(t);
        }
    }
    if let Some(nt) = person.npc_traits.as_ref() {
        for slice in [
            nt.personality.as_slice(),
            nt.fate.as_slice(),
            nt.path.as_slice(),
            nt.health.as_slice(),
            nt.calling.as_slice(),
            nt.upbringing.as_slice(),
            nt.lifestyle.as_slice(),
        ] {
            for t in slice {
                if !t.is_empty() {
                    f(t);
                }
            }
        }
        for g in &nt.gained {
            if !g.id.is_empty() {
                f(&g.id);
            }
        }
        for t in &nt.talent {
            if !t.id.is_empty() {
                f(&t.id);
            }
        }
        if let Some(c) = &nt.coping
            && !c.id.is_empty()
        {
            f(&c.id);
        }
    }
}

/// Returns `true` when `person` holds `trait_id`, with zero heap allocation.
#[must_use]
pub fn person_has_trait(person: &PersonRecord, trait_id: &str) -> bool {
    let mut found = false;
    for_each_trait_id(person, |t| {
        if !found && t == trait_id {
            found = true;
        }
    });
    found
}

/// Returns `true` when `person` holds any trait ID listed in `wanted`, with zero heap allocation.
#[must_use]
pub fn person_has_any_trait(person: &PersonRecord, wanted: &[&str]) -> bool {
    let mut found = false;
    for_each_trait_id(person, |t| {
        if !found && wanted.contains(&t) {
            found = true;
        }
    });
    found
}

/// Every trait ID held by `person`, across the flat list and the typed trait record.
#[must_use]
pub fn held_trait_ids(person: &PersonRecord) -> Vec<String> {
    let mut out = Vec::new();
    for_each_trait_id(person, |t| out.push(t.to_owned()));
    out
}

/// Unlocked Dao Way IDs in unlock order, reading both the array and the older object shape.
#[must_use]
pub fn ways_of(person: &PersonRecord) -> Vec<String> {
    match person.ways_unlocked.as_ref() {
        Some(Value::Array(a)) => a
            .iter()
            .filter_map(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
        Some(Value::Object(m)) => m
            .iter()
            .filter(|(_, v)| !matches!(v, Value::Bool(false) | Value::Null))
            .map(|(k, _)| k.clone())
            .collect(),
        _ => Vec::new(),
    }
}

/// Appends `way_id` to `person.ways_unlocked`, always storing the array shape the game reads.
///
/// Returns `false` when the Way was already unlocked or `way_id` is empty.
pub fn unlock_way(person: &mut PersonRecord, way_id: &str) -> bool {
    let mut ways = ways_of(person);
    let fresh = !way_id.is_empty() && !ways.iter().any(|w| w == way_id);
    if fresh {
        ways.push(way_id.to_owned());
    }
    if fresh || matches!(person.ways_unlocked, Some(Value::Object(_))) {
        person.ways_unlocked = Some(json!(ways));
    }
    fresh
}

/// Awakens the Way authored for `person` (v1 `try_awaken_scripted_rec`), returning its ID.
///
/// Returns `None` for the player, beasts, people without an authored Way, or people who already
/// walk one, so an awakening can never replace unlocked Ways.
pub fn awaken_scripted_way(facts: &StoryFacts, person: &mut PersonRecord) -> Option<String> {
    let (way, facet) = facts.scripted_way(person)?;
    unlock_way(person, &way);
    if person.canonical_dao.as_deref().is_none_or(str::is_empty) {
        person.canonical_dao = Some(way.clone());
    }
    if person.dao_facet.as_deref().is_none_or(str::is_empty) && !facet.is_empty() {
        person.dao_facet = Some(facet);
    }
    let mut rec: Map<String, Value> = person
        .scripted_dao
        .as_ref()
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    rec.insert("awakened".to_owned(), Value::Bool(true));
    rec.entry("way_id".to_owned())
        .or_insert_with(|| Value::String(way.clone()));
    person.scripted_dao = Some(Value::Object(rec));
    Some(way)
}

/// Resolves a person's former sect ID from typed `former_sect_id`, then `last_sect_id`,
/// falling back to `extras["former_sect_id"]` (written by `sim-world::sects::politics`).
#[must_use]
pub fn former_sect_of(p: &PersonRecord) -> Option<&str> {
    p.former_sect_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| p.last_sect_id.as_deref().filter(|s| !s.is_empty()))
        .or_else(|| {
            p.extras
                .get("former_sect_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
}

/// Derives absolute season (`year * SEASONS_PER_YEAR + season_i`) from `db.world.w_clock`,
/// mirroring `sim-session::views::resolve_clock_abs_season` (`IC-M2-04`) so live `w_clock`
/// where `season` is already absolute (`{"year": 1200, "season": 4800, "season_i": 0}` or
/// Y200 `{"season": 4808}`) is never double-counted. Returns `0` when `w_clock` is absent.
#[must_use]
pub fn abs_season_of_db(db: &sim_state::WorldDb) -> i64 {
    let Some(clock) = db.world.w_clock.as_ref() else {
        return 0;
    };
    let year = clock.get("year").and_then(json_i64).unwrap_or(0);
    let season = clock.get("season").and_then(json_i64);
    let season_i = clock.get("season_i").and_then(json_i64);
    match (season, season_i) {
        (Some(s), Some(_)) if s >= SEASONS_PER_YEAR || year <= 0 => s.max(0),
        (Some(_), Some(si)) => year * SEASONS_PER_YEAR + si.clamp(0, SEASONS_PER_YEAR - 1),
        (Some(s), None) if s >= SEASONS_PER_YEAR => s.max(0),
        (Some(s), None) => year * SEASONS_PER_YEAR + s.clamp(0, SEASONS_PER_YEAR - 1),
        (None, Some(si)) => year * SEASONS_PER_YEAR + si.clamp(0, SEASONS_PER_YEAR - 1),
        (None, None) => year * SEASONS_PER_YEAR,
    }
}

/// True when `person` is currently within `mourning_until` or `mourning_cd_until` cooldown
/// (matching `sim-world::ties::ties_pin::pin_dao_lu_checked`: takes `max` of both keys).
#[must_use]
pub fn is_in_mourning(person: &PersonRecord, abs_season: i64) -> bool {
    let mourn_until = person
        .extras
        .get("mourning_until")
        .and_then(json_i64)
        .unwrap_or(-1);
    let mourn_cd_until = person
        .extras
        .get("mourning_cd_until")
        .and_then(json_i64)
        .unwrap_or(-1);
    mourn_until.max(mourn_cd_until) > abs_season
}

/// Synchronously sets `spouse_id`, `marital_status = "married"`, and `mark_hook_dirty` on both
/// actors when enqueueing a `dao_lu` tie op, preventing same-season bigamy before `S8b` runs.
pub fn set_synchronous_dao_lu(
    db: &mut sim_state::WorldDb,
    a: sim_core::PersonId,
    b: sim_core::PersonId,
) {
    if a == b {
        return;
    }
    let a_s = a.to_string();
    let b_s = b.to_string();
    if let Some(pa) = db.people.get_mut(a) {
        pa.spouse_id = Some(b_s);
        pa.marital_status = Some("married".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.spouse_id = Some(a_s);
        pb.marital_status = Some("married".to_owned());
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

/// True when `p` displays an elderly visage (`visual_age_band == "elderly"`, `aged_old`,
/// `CANON_OLD_CAST` cast key, or `age / realm_lifespan >= 0.92`, matching v1 `query_common.gd:366-384`).
#[must_use]
pub fn is_elderly_visage(facts: &StoryFacts, p: &PersonRecord) -> bool {
    if p.aged_old
        || p.visual_age_band
            .as_deref()
            .is_some_and(|v| v.trim().eq_ignore_ascii_case("elderly"))
        || p.cast_key
            .as_deref()
            .is_some_and(|ck| crate::story_facts_cast::CANON_OLD_CAST.contains(&ck))
    {
        return true;
    }
    let lifespan = facts.realm_lifespan(p.realm_index).max(1.0);
    p.age / lifespan >= 0.92
}

/// Fortune (`khi_van`) event ceiling multiplier `c_kv = base + per_point * kv` (`event_budget.gd:10`).
#[must_use]
pub fn fortune_ceiling_mult(facts: &StoryFacts, person: Option<&PersonRecord>) -> f64 {
    let base = facts.budget_number("khi_van_ceiling", "base", 0.75);
    let per_pt = facts.budget_number("khi_van_ceiling", "per_point", 0.005);
    let kv = person
        .and_then(|p| p.thien_phu.as_ref())
        .map_or(50.0, |tp| tp.khi_van);
    (base + per_pt * kv).max(0.1)
}

pub use crate::story_facts_cast::breakthrough_main_herbs;
