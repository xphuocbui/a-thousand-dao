//! Unified `GameData`-derived graph/config cache (`HostGraphCache`) and `WorldDb`-scoped
//! living-beast owner index (`BeastsByOwnerIndex` / `BeastsByOwnerCache`) shared by `SimHost`,
//! views, action dispatch, and `WorldTickerRuntime` (`T-125`, `RC-054`).

use std::sync::{Arc, OnceLock};

use serde_json::Value;
use sim_api::DaoDoTopologyView;
use sim_core::{OrdMap, PersonId};
use sim_data::{GameData, PersonRecord};
use sim_rules::character::stat_sheet::HallStatDef;
use sim_rules::character::traits::{TraitEffects, effects_from_game_data as trait_effects_from_gd};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::items::EquipConfig;
use sim_state::WorldDb;
use sim_world::build_gen::BuildGenCache;

use crate::views::fight::fight_compile::CompileGraphs;
use crate::views::fight::fight_compile::fight_compile_sheet::build_hall_defs;

/// Atomic per-`GameData` bundle of derived Dao/Mastery/Way graphs and rule configs.
///
/// Replaced wholesale on `SimHost::attach_game_data`, eliminating stale `WorldTickerRuntime`
/// caches while keeping heavy structures (`DaoWayCatalog`, `BuildGenCache`, rule configs,
/// `HallStatDef`) lazily initialized via `OnceLock` even through `&self` view dispatch.
#[derive(Debug, Default)]
pub struct HostGraphCache {
    game_data: Option<Arc<GameData>>,
    dao_graph: Option<Arc<DaoDoGraph>>,
    mastery_index: Option<Arc<MasteryIndex>>,
    dao_topology: OnceLock<Option<Arc<DaoDoTopologyView>>>,
    way_catalog: OnceLock<Option<Arc<DaoWayCatalog>>>,
    build_gen: OnceLock<Option<Arc<BuildGenCache>>>,
    equip_config: OnceLock<Option<Arc<EquipConfig>>>,
    cong_phap_config: OnceLock<Option<Arc<CongPhapConfig>>>,
    trait_effects: OnceLock<Option<Arc<TraitEffects>>>,
    hall_defs: OnceLock<Option<Arc<OrdMap<String, HallStatDef>>>>,
}

impl HostGraphCache {
    /// Creates an empty cache with no attached `GameData`.
    #[must_use]
    pub fn empty() -> Self {
        Self::default()
    }

    /// Creates a cache bound to `data`, eagerly building `DaoDoGraph` and `MasteryIndex`
    /// while leaving `DaoWayCatalog`, `BuildGenCache`, and rule configs strictly lazy.
    #[must_use]
    pub fn from_game_data(data: Arc<GameData>) -> Self {
        let (dao_graph, mastery_index) = if !data.dao_do_map.nodes.is_empty()
            && let Ok(graph) = DaoDoGraph::from_map(&data.dao_do_map)
        {
            let mi = MasteryIndex::build(&graph, &data.dao_do_masteries);
            (Some(Arc::new(graph)), Some(Arc::new(mi)))
        } else {
            (None, None)
        };
        Self {
            game_data: Some(data),
            dao_graph,
            mastery_index,
            dao_topology: OnceLock::new(),
            way_catalog: OnceLock::new(),
            build_gen: OnceLock::new(),
            equip_config: OnceLock::new(),
            cong_phap_config: OnceLock::new(),
            trait_effects: OnceLock::new(),
            hall_defs: OnceLock::new(),
        }
    }

    /// Fallback constructor for standalone `WorldTickerRuntime` callers that only borrow `&GameData`.
    #[must_use]
    pub(crate) fn from_borrowed_gd(gd: &GameData) -> Self {
        let (dao_graph, mastery_index) = if !gd.dao_do_map.nodes.is_empty()
            && let Ok(graph) = DaoDoGraph::from_map(&gd.dao_do_map)
        {
            let mi = MasteryIndex::build(&graph, &gd.dao_do_masteries);
            (Some(Arc::new(graph)), Some(Arc::new(mi)))
        } else {
            (None, None)
        };
        let build_gen = OnceLock::new();
        let _ = build_gen.set(
            dao_graph
                .as_deref()
                .map(|g| Arc::new(BuildGenCache::build(gd, g))),
        );
        let equip_config = OnceLock::new();
        let _ = equip_config.set(Some(Arc::new(EquipConfig::from_game_data(gd))));
        let cong_phap_config = OnceLock::new();
        let _ = cong_phap_config.set(Some(Arc::new(CongPhapConfig::from_game_data(gd))));
        let trait_effects = OnceLock::new();
        let _ =
            trait_effects.set((!gd.traits.is_empty()).then(|| Arc::new(trait_effects_from_gd(gd))));
        let hall_defs = OnceLock::new();
        let _ = hall_defs.set(Some(Arc::new(build_hall_defs(gd))));
        Self {
            game_data: None,
            dao_graph,
            mastery_index,
            dao_topology: OnceLock::new(),
            way_catalog: OnceLock::new(),
            build_gen,
            equip_config,
            cong_phap_config,
            trait_effects,
            hall_defs,
        }
    }

    /// Returns `true` when this cache was built from an attached `Arc<GameData>`.
    #[must_use]
    pub const fn has_game_data(&self) -> bool {
        self.game_data.is_some()
    }

    /// Returns the pointer identity of the bound `GameData` (`0` when empty).
    #[must_use]
    pub fn game_data_ptr(&self) -> usize {
        self.game_data
            .as_ref()
            .map_or(0, |arc| Arc::as_ptr(arc) as usize)
    }

    /// Cached `DaoDoGraph`, if `dao_do_map` was present.
    #[must_use]
    pub fn dao_graph(&self) -> Option<&DaoDoGraph> {
        self.dao_graph.as_deref()
    }

    /// Cached `MasteryIndex`, if `dao_do_map` was present.
    #[must_use]
    pub fn mastery_index(&self) -> Option<&MasteryIndex> {
        self.mastery_index.as_deref()
    }

    /// Returns `true` once the lazy immutable [`DaoDoTopologyView`] has been materialized (`T-035`).
    #[must_use]
    pub fn dao_topology_loaded(&self) -> bool {
        self.dao_topology.get().is_some_and(Option::is_some)
    }

    /// Lazily builds and caches the immutable [`DaoDoTopologyView`] (8,066 nodes / 8,933 edges)
    /// once per attached `GameData`. Automatically invalidated when `SimHost::attach_game_data`
    /// replaces this [`HostGraphCache`] (`T-035`).
    #[must_use]
    pub fn dao_topology(&self) -> Option<Arc<DaoDoTopologyView>> {
        self.dao_topology
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                (!gd.dao_do_map.nodes.is_empty())
                    .then(|| Arc::new(crate::views::dao::build_dao_do_topology(gd)))
            })
            .as_ref()
            .map(Arc::clone)
    }

    /// Returns `true` once the lazy 301-Way `DaoWayCatalog` has been materialized.
    #[must_use]
    pub fn way_catalog_loaded(&self) -> bool {
        self.way_catalog.get().is_some_and(Option::is_some)
    }

    /// Returns the already-materialized `DaoWayCatalog` without triggering lazy construction.
    #[must_use]
    pub fn way_catalog_if_loaded(&self) -> Option<&DaoWayCatalog> {
        self.way_catalog.get().and_then(|opt| opt.as_deref())
    }

    /// Lazily initializes and returns the shared `DaoWayCatalog` (built at most once per `GameData`).
    #[must_use]
    pub fn way_catalog(&self) -> Option<&DaoWayCatalog> {
        self.way_catalog
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                (!gd.dao_ways.is_empty())
                    .then(|| Arc::new(DaoWayCatalog::from_game_data_unchecked(gd)))
            })
            .as_deref()
    }

    /// Ensures `DaoWayCatalog` is materialized using a borrowed `&GameData` fallback when needed.
    #[must_use]
    pub(crate) fn way_catalog_with_gd(&self, gd: &GameData) -> Option<&DaoWayCatalog> {
        self.way_catalog
            .get_or_init(|| {
                let src = self.game_data.as_deref().unwrap_or(gd);
                (!src.dao_ways.is_empty())
                    .then(|| Arc::new(DaoWayCatalog::from_game_data_unchecked(src)))
            })
            .as_deref()
    }

    /// Lazily materializes `DaoWayCatalog` only if already loaded or any person in `pids` has open Way nodes.
    #[must_use]
    pub(crate) fn way_catalog_for_people(
        &self,
        db: &WorldDb,
        gd: Option<&GameData>,
        pids: &[PersonId],
    ) -> Option<&DaoWayCatalog> {
        if let Some(wc) = self.way_catalog_if_loaded() {
            return Some(wc);
        }
        let needs_ways = pids.iter().any(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.way_nodes_open.is_some())
        });
        if !needs_ways {
            return None;
        }
        match gd {
            Some(data) => self.way_catalog_with_gd(data),
            None => self.way_catalog(),
        }
    }

    /// Lazily initializes and returns the shared `BuildGenCache`.
    #[must_use]
    pub fn build_gen(&self) -> Option<&BuildGenCache> {
        self.build_gen
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                let g = self.dao_graph.as_deref()?;
                Some(Arc::new(BuildGenCache::build(gd, g)))
            })
            .as_deref()
    }

    /// Lazily initializes and returns the shared `EquipConfig`.
    #[must_use]
    pub fn equip_config(&self) -> Option<&EquipConfig> {
        self.equip_config
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                Some(Arc::new(EquipConfig::from_game_data(gd)))
            })
            .as_deref()
    }

    /// Lazily initializes and returns the shared `CongPhapConfig`.
    #[must_use]
    pub fn cong_phap_config(&self) -> Option<&CongPhapConfig> {
        self.cong_phap_config
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                Some(Arc::new(CongPhapConfig::from_game_data(gd)))
            })
            .as_deref()
    }

    /// Lazily initializes and returns the shared `TraitEffects`.
    #[must_use]
    pub fn trait_effects(&self) -> Option<&TraitEffects> {
        self.trait_effects
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                (!gd.traits.is_empty()).then(|| Arc::new(trait_effects_from_gd(gd)))
            })
            .as_deref()
    }

    /// Lazily initializes and returns the shared `HallStatDef` map.
    #[must_use]
    pub fn hall_defs(&self) -> Option<&OrdMap<String, HallStatDef>> {
        self.hall_defs
            .get_or_init(|| {
                let gd = self.game_data.as_deref()?;
                Some(Arc::new(build_hall_defs(gd)))
            })
            .as_deref()
    }

    /// Assembles a [`CompileGraphs`] slice backed by this unified cache.
    #[must_use]
    pub fn compile_graphs<'a>(
        &'a self,
        load_ways: bool,
        beasts_by_owner: Option<&'a BeastsByOwnerIndex>,
    ) -> CompileGraphs<'a> {
        CompileGraphs {
            dao_graph: self.dao_graph(),
            mastery_idx: self.mastery_index(),
            way_catalog: if load_ways {
                self.way_catalog()
            } else {
                self.way_catalog_if_loaded()
            },
            equip_config: self.equip_config(),
            cong_phap_config: self.cong_phap_config(),
            trait_effects: self.trait_effects(),
            hall_defs: self.hall_defs(),
            beasts_by_owner,
        }
    }
}

/// Deterministic `owner_id -> Vec<PersonId>` index over all living owned Spirit Beasts in `WorldDb`.
#[derive(Debug, Default, Clone)]
pub struct BeastsByOwnerIndex {
    by_owner: OrdMap<String, Vec<PersonId>>,
    people_len: usize,
    living_len: usize,
}

impl BeastsByOwnerIndex {
    /// Builds the owner index in a single deterministic pass over `db.living()`.
    #[must_use]
    pub fn build(db: &WorldDb) -> Self {
        let mut by_owner: OrdMap<String, Vec<PersonId>> = OrdMap::new();
        for &bid in db.living() {
            let Some(b) = db.people.get(bid) else {
                continue;
            };
            if !b.is_beast || !b.alive {
                continue;
            }
            if let Some(owner) = b.owner_id.as_deref().filter(|s| !s.is_empty()) {
                if let Some(list) = by_owner.get_mut(owner) {
                    list.push(bid);
                } else {
                    by_owner.insert(owner.to_owned(), vec![bid]);
                }
            }
        }
        Self {
            by_owner,
            people_len: db.people.len(),
            living_len: db.living().len(),
        }
    }

    /// Returns all living owned Spirit Beast IDs for `owner_id` in deterministic `db.living()` order.
    #[must_use]
    pub fn get(&self, owner_id: &str) -> &[PersonId] {
        self.by_owner.get(owner_id).map_or(&[], Vec::as_slice)
    }

    /// Returns `true` if `db` table/living counts and every cached beast owner still match `db`.
    #[must_use]
    pub fn matches_db(&self, db: &WorldDb) -> bool {
        if self.people_len != db.people.len() || self.living_len != db.living().len() {
            return false;
        }
        self.by_owner.iter().all(|(owner, bids)| {
            bids.iter().all(|&bid| {
                db.people.get(bid).is_some_and(|b| {
                    b.alive && b.is_beast && b.owner_id.as_deref() == Some(owner.as_str())
                })
            })
        })
    }
}

/// Host-owned lazy `BeastsByOwnerIndex` invalidated on every `WorldDb` mutation or reload.
#[derive(Debug, Default)]
pub struct BeastsByOwnerCache {
    slot: OnceLock<BeastsByOwnerIndex>,
}

impl Clone for BeastsByOwnerCache {
    fn clone(&self) -> Self {
        Self::default()
    }
}

impl BeastsByOwnerCache {
    /// Drops the cached index so the next read rebuilds from current `WorldDb`.
    pub fn invalidate(&mut self) {
        self.slot = OnceLock::new();
    }

    /// Returns `true` when the index is currently materialized.
    #[must_use]
    pub fn is_built(&self) -> bool {
        self.slot.get().is_some()
    }

    /// Returns the cached index, building it lazily on first read after invalidation.
    #[must_use]
    pub fn get_or_build(&self, db: &WorldDb) -> &BeastsByOwnerIndex {
        let idx = self.slot.get_or_init(|| BeastsByOwnerIndex::build(db));
        debug_assert!(
            idx.matches_db(db),
            "BeastsByOwnerCache out of sync with WorldDb (missed invalidation)"
        );
        idx
    }
}

/// Resolves living owned Spirit Beast IDs for `person`, using the `O(1)` [`BeastsByOwnerIndex`]
/// when supplied and falling back cleanly to `db.living()` in identical deterministic order.
#[must_use]
pub(crate) fn owned_living_beasts(
    person: &PersonRecord,
    db: &WorldDb,
    beasts_by_owner: Option<&BeastsByOwnerIndex>,
) -> Vec<PersonId> {
    if let Some(idx) = beasts_by_owner {
        return idx.get(&person.id).to_vec();
    }
    db.living()
        .iter()
        .copied()
        .filter(|&bid| {
            db.people.get(bid).is_some_and(|b| {
                b.is_beast && b.alive && b.owner_id.as_deref() == Some(person.id.as_str())
            })
        })
        .collect()
}

/// Validates an optional explicit practice-fight opponent ID against `WorldDb` and returns
/// `(cleaned_id, opp_needs_ways)` or `(error_code, error_message)` (`T-125`, `RC-053`).
pub(crate) fn validate_practice_opponent<'a>(
    opponent_id: Option<&'a str>,
    player_pid: PersonId,
    db: &WorldDb,
) -> Result<(Option<&'a str>, bool), (&'static str, String)> {
    let Some(raw) = opponent_id.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok((None, false));
    };
    let Ok(opp_pid) = raw.parse::<PersonId>() else {
        return Err(("invalid_target", format!("Invalid opponent ID '{raw}'.")));
    };
    if opp_pid == player_pid {
        return Err((
            "invalid_target",
            "Cannot duel yourself in a practice fight.".to_owned(),
        ));
    }
    let Some(opp) = db.people.get(opp_pid) else {
        return Err(("not_found", format!("Opponent '{raw}' not found.")));
    };
    if !opp.alive {
        return Err(("dead_target", format!("Opponent '{raw}' is not alive.")));
    }
    if opp.cast_compacted == Some(true) || opp.compacted == Some(true) {
        return Err(("invalid_target", format!("Opponent '{raw}' is compacted.")));
    }
    Ok((Some(raw), opp.way_nodes_open.is_some()))
}

/// Returns `true` when `player` has an active non-sealing multi-season job blocking instant acts.
#[must_use]
pub(crate) fn player_has_blocking_multi_job(db: &WorldDb, pid: PersonId) -> bool {
    db.people.get(pid).is_some_and(|p| {
        p.extras
            .get("multi_job")
            .and_then(Value::as_object)
            .is_some_and(|m| {
                !m.is_empty() && m.get("kind").and_then(Value::as_str) != Some("seal_phu_bao")
            })
    })
}
