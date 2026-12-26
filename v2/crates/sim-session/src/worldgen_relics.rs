//! Legendary and unique named relic placement (no living fallback owners for lost relics).

use std::collections::BTreeSet;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{DataVal, GameData, ItemRecord, NamedItemDef, PersonRecord};
use sim_rules::crafting::refinery_affixes::roll_affixes_for_element_gd;
use sim_rules::items::slots::{EXTRA_SLOT, EquipConfig, can_equip_in_slot};
use sim_state::WorldDb;

use super::WORLD_START_YEAR;
use super::worldgen_cast_builds::{
    build_named_item_record, extra_slot_cap, is_named_item_available, is_unique_named,
};
use super::worldgen_history::insert_extra_str;
use super::worldgen_topo::worldgen_links::{
    named_item_location_meta, resolve_living_holder, resolve_lost_relic_place,
};

const DEFAULT_WILD_KINDS: &[&str] = &[
    "peak",
    "volcano",
    "gorge",
    "lake",
    "island",
    "forest",
    "mine",
    "spirit_vein",
    "beast_lair",
    "hot_spring",
    "lava_vent",
    "lightning_wood",
    "ruin",
];

struct NamedRelicSpec<'a> {
    tpl_id: String,
    name: String,
    owner_id: Option<String>,
    lost: bool,
    grade: i64,
    base_val: f64,
    extras: OrdMap<String, Value>,
    ndef: Option<&'a NamedItemDef>,
}

fn try_equip_relic(
    gd: &GameData,
    db: &mut WorldDb,
    eq_cfg: &EquipConfig,
    pid: PersonId,
    iid: ItemId,
) {
    let Some(item) = db.items.get(iid).cloned() else {
        return;
    };
    let Some(p) = db.people.get(pid) else {
        return;
    };
    if !p.alive || p.is_beast {
        return;
    }
    let iid_s = iid.to_string();
    let mut eq_arr: Vec<Value> = p
        .equipped
        .as_ref()
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if eq_arr.iter().any(|v| v.as_str() == Some(iid_s.as_str())) {
        return;
    }
    if p.realm_index == 0 {
        let nb_cfg = gd.world_generation.sections.get("npc_builds");
        let qr_cap = nb_cfg
            .and_then(|c| c.get("artifacts_base")?.as_i64())
            .unwrap_or(1)
            .min(
                nb_cfg
                    .and_then(|c| c.get("artifacts_max")?.as_i64())
                    .unwrap_or(3),
            ) as usize;
        if eq_arr.len() >= qr_cap {
            return;
        }
    }
    let mut used: OrdMap<String, u32> = OrdMap::new();
    let mut extra_used = 0i64;
    if let Some(slots) = p.equip_slots.as_ref() {
        for slot in slots.values() {
            if slot == EXTRA_SLOT {
                extra_used += 1;
            } else {
                let n = used.get(slot).copied().unwrap_or(0);
                used.insert(slot.clone(), n + 1);
            }
        }
    }
    let mut chosen: Option<&str> = None;
    for (slot, cap) in &eq_cfg.base_slots {
        if used.get(slot).copied().unwrap_or(0) < *cap && can_equip_in_slot(&item, slot, eq_cfg) {
            chosen = Some(slot.as_str());
            break;
        }
    }
    let extra_cap = extra_slot_cap(gd, p, eq_cfg);
    let slot_name = chosen
        .or_else(|| (extra_used < extra_cap).then_some(EXTRA_SLOT))
        .map(str::to_owned);
    if let Some(slot_s) = slot_name
        && let Some(pm) = db.people.get_mut(pid)
    {
        eq_arr.push(Value::String(iid_s.clone()));
        pm.equipped = Some(Value::Array(eq_arr));
        pm.equip_slots
            .get_or_insert_with(OrdMap::new)
            .insert(iid_s, slot_s);
    }
}

fn insert_named_relic(
    gd: &GameData,
    db: &mut WorldDb,
    eq_cfg: &EquipConfig,
    spec: NamedRelicSpec<'_>,
) -> bool {
    let NamedRelicSpec {
        tpl_id,
        name,
        owner_id,
        lost,
        grade,
        base_val,
        mut extras,
        ndef,
    } = spec;
    let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
        return false;
    };
    let owner_pid = owner_id.as_deref().and_then(|s| s.parse::<PersonId>().ok());
    let tier = owner_pid
        .and_then(|pid| db.people.get(pid))
        .map_or((grade - 1).clamp(0, 4), |p| p.realm_index.clamp(0, 4));
    let npc_forbidden = ndef.is_some_and(|n| n.npc_allowed == Some(false));
    let rec = if let Some(n) = ndef {
        let mut r = build_named_item_record(gd, iid, n, tier, owner_id, lost, extras);
        if r.name.as_deref().is_none_or(str::is_empty) {
            r.name = Some(name);
        }
        r
    } else {
        let element = extras
            .shift_remove("element")
            .and_then(|v| v.as_str().filter(|s| !s.is_empty()).map(str::to_owned));
        let offset = gd
            .items_artifacts
            .named
            .get("rarity_offset")
            .and_then(DataVal::as_i64)
            .unwrap_or(1);
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl_id.clone()),
            owner_id,
            kind: Some("artifact".to_owned()),
            name: Some(name),
            named: Some(tpl_id),
            unique: Some(true),
            lost: lost.then_some(true),
            element,
            tier: Some(tier),
            grade: Some(grade),
            rarity: Some((grade + offset).clamp(1, 5)),
            value: Some(base_val),
            v_q0: Some(base_val),
            qty: Some(1.0),
            extras,
            ..ItemRecord::default()
        }
    };
    db.upsert_item(iid, rec);
    if !lost
        && !npc_forbidden
        && let Some(pid) = owner_pid
    {
        try_equip_relic(gd, db, eq_cfg, pid, iid);
    }
    true
}

/// Seeds all legendary and unique named relics matching `world_builder.gd`:
/// - Held relics go ONLY to living non-beast holders.
/// - All `lost`, historical-holder, or unheld unique relics stay `lost = true` at their authored site.
pub(crate) fn seed_real_named_relics(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    _sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    all_place_ids: &[PlaceId],
    rng: &mut GodotPcg32,
) -> usize {
    let mut wild_kinds: BTreeSet<String> =
        DEFAULT_WILD_KINDS.iter().map(|s| (*s).to_owned()).collect();
    if let Some(cfg_kinds) = gd
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("wild_kinds"))
        .and_then(DataVal::as_list)
    {
        wild_kinds.clear();
        wild_kinds.insert("ruin".to_owned());
        for wk in cfg_kinds {
            if let Some(s) = wk.as_str() {
                wild_kinds.insert(s.to_owned());
            }
        }
    }
    let wild_pool: Vec<PlaceId> = db
        .places
        .iter()
        .filter(|(_, pl)| pl.kind.as_deref().is_some_and(|k| wild_kinds.contains(k)))
        .map(|(id, _)| id)
        .collect();
    let site_pool = if wild_pool.is_empty() {
        all_place_ids
    } else {
        &wild_pool
    };
    let mut slot_places: OrdMap<String, String> = OrdMap::new();
    if let Some(Value::Array(hslots)) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("hidden_slots"))
    {
        for entry in hslots {
            if let (Some(sk), Some(spid)) = (
                entry.get("slot").and_then(Value::as_str),
                entry.get("place_id").and_then(Value::as_str),
            ) && !sk.is_empty()
                && !spid.is_empty()
            {
                slot_places.insert(sk.to_owned(), spid.to_owned());
            }
        }
    }
    for (lid, pl) in db.places.iter() {
        if let Some(sk) = pl.slot.as_ref().and_then(Value::as_str)
            && !sk.is_empty()
            && !slot_places.contains_key(&sk.to_owned())
        {
            slot_places.insert(sk.to_owned(), format!("l{}", lid.get()));
        }
    }

    let holder_realm_min = gd
        .items_artifacts
        .named
        .get("holder_realm_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(2);
    let held_chance = gd
        .world_generation
        .sections
        .get("history")
        .and_then(|h| h.get("legend_held_chance"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    let mut random_holders: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people.get(pid).is_some_and(|p| {
                p.alive && !p.is_beast && p.cast_key.is_none() && p.realm_index >= holder_realm_min
            })
        })
        .collect();

    let mut created = 0usize;
    let mut by_leg: OrdMap<String, &NamedItemDef> = OrdMap::new();
    for (_, _, ndef) in gd.named_items.iter() {
        if !ndef.legendary_key.is_empty() {
            by_leg.insert(ndef.legendary_key.clone(), ndef);
        }
    }
    let eq_cfg = EquipConfig::from_game_data(gd);
    let cur_year = i64::from(WORLD_START_YEAR);
    let mut used: BTreeSet<String> = db
        .items
        .iter()
        .filter_map(|(_, it)| {
            if it.unique == Some(true) || it.named.is_some() {
                it.named.clone().or_else(|| it.template_id.clone())
            } else {
                None
            }
        })
        .collect();
    for (_, _, leg) in gd.world_history.legendary_items.iter() {
        let ndef = by_leg
            .get(&leg.key)
            .copied()
            .or_else(|| gd.named_items.get_by_key(&leg.key));
        if let Some(n) = ndef
            && !is_named_item_available(gd, db, n, cur_year)
        {
            continue;
        }
        let tpl_id = ndef.map_or_else(|| leg.key.clone(), |n| n.id.clone());
        if used.contains(&tpl_id) || used.contains(&leg.key) {
            continue;
        }
        let is_held = leg.status.eq_ignore_ascii_case("held");
        let resolved_holder = (is_held && ndef.is_none_or(|n| n.npc_allowed != Some(false)))
            .then(|| resolve_living_holder(db, cast_key_to_id, &leg.holder))
            .flatten();
        let (owner_str, is_lost) = if let Some(h) = resolved_holder {
            (Some(h), false)
        } else {
            (
                resolve_lost_relic_place(
                    db,
                    place_cid_to_id,
                    &slot_places,
                    site_pool,
                    rng,
                    &leg.extra,
                ),
                true,
            )
        };
        let grade = ndef.map_or(4, |n| i64::from(n.grade.max(3)));
        let mut extras = OrdMap::new();
        insert_extra_str(&mut extras, "lore", &leg.story);
        insert_extra_str(&mut extras, "element", &leg.element);
        insert_extra_str(&mut extras, "name_han", &leg.name_han);
        if is_lost && let Some(ref pl) = owner_str {
            extras.insert("place_id".to_owned(), Value::String(pl.clone()));
        }
        if insert_named_relic(
            gd,
            db,
            &eq_cfg,
            NamedRelicSpec {
                tpl_id: tpl_id.clone(),
                name: leg.name.clone(),
                owner_id: owner_str,
                lost: is_lost,
                grade,
                base_val: 4_000.0 + (grade as f64) * 1_500.0,
                extras,
                ndef,
            },
        ) {
            used.insert(tpl_id);
            used.insert(leg.key.clone());
            created += 1;
        }
    }
    for (_, _, ndef) in gd.named_items.iter() {
        if !is_unique_named(gd, ndef)
            || used.contains(&ndef.id)
            || (!ndef.legendary_key.is_empty() && used.contains(&ndef.legendary_key))
            || !is_named_item_available(gd, db, ndef, cur_year)
        {
            continue;
        }
        let npc_ok = ndef.npc_allowed != Some(false);
        let (owner_str, is_lost) = if npc_ok
            && let Some(h) = resolve_living_holder(db, cast_key_to_id, &ndef.holder)
        {
            (Some(h), false)
        } else if !ndef.holder.is_empty() {
            let meta = named_item_location_meta(ndef);
            let loc =
                resolve_lost_relic_place(db, place_cid_to_id, &slot_places, site_pool, rng, &meta);
            (loc, true)
        } else if npc_ok && !random_holders.is_empty() && f64::from(rng.randf()) < held_chance {
            let idx = rng.rand_bounded(random_holders.len() as u32) as usize;
            let pid = random_holders.remove(idx);
            (Some(pid.to_string()), false)
        } else {
            let meta = named_item_location_meta(ndef);
            let loc =
                resolve_lost_relic_place(db, place_cid_to_id, &slot_places, site_pool, rng, &meta);
            (loc, true)
        };
        let mut extras = OrdMap::new();
        if is_lost && let Some(ref pl) = owner_str {
            extras.insert("place_id".to_owned(), Value::String(pl.clone()));
        }
        let grade = i64::from(ndef.grade.max(1));
        if insert_named_relic(
            gd,
            db,
            &eq_cfg,
            NamedRelicSpec {
                tpl_id: ndef.id.clone(),
                name: ndef.name.clone(),
                owner_id: owner_str,
                lost: is_lost,
                grade,
                base_val: 600.0 + (grade as f64) * 550.0,
                extras,
                ndef: Some(ndef),
            },
        ) {
            used.insert(ndef.id.clone());
            created += 1;
        }
    }
    created
}

struct ArtifactBaseInfo {
    id: String,
    name: String,
    roles: Vec<String>,
    attack: f64,
    defense: f64,
    base_value: f64,
    weight: f64,
}

struct ArtifactGradeInfo {
    rank: i64,
    affixes: usize,
    power_mult: f64,
    value_mult: f64,
    weight: f64,
}

/// Precomputed artifact pools for fast ordinary/stand-in NPC gear hydration (`RC14-5B-08`, `RC14-5B-26`).
pub(crate) struct OrdinaryArtifactPools {
    bases: Vec<ArtifactBaseInfo>,
    grades: Vec<ArtifactGradeInfo>,
    tiers: Vec<(f64, f64)>,
    arch_bases: OrdMap<String, Vec<usize>>,
    combat_bases: Vec<usize>,
    artifacts_base: i64,
    artifacts_per_realm: i64,
    artifacts_max: i64,
    grade_cap_base: i64,
    grade_cap_max: i64,
    root_el_chance: f64,
    pub(crate) eq_cfg: EquipConfig,
}

impl OrdinaryArtifactPools {
    pub(crate) fn from_gd(gd: &GameData) -> Self {
        let mut bases = Vec::new();
        let mut id_to_idx: OrdMap<String, usize> = OrdMap::new();
        let mut combat_bases = Vec::new();
        for b in &gd.items_artifacts.bases {
            let Some(id) = b
                .get("id")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let name = b
                .get("name")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(id);
            let roles = b
                .get("roles")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let attack = b.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0);
            let defense = b.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0);
            let idx = bases.len();
            if attack > 0.0 || defense > 0.0 {
                combat_bases.push(idx);
            }
            id_to_idx.insert(id.to_owned(), idx);
            bases.push(ArtifactBaseInfo {
                id: id.to_owned(),
                name: name.to_owned(),
                roles,
                attack,
                defense,
                base_value: b
                    .get("base_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(15.0),
                weight: b
                    .get("weight")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(10.0)
                    .max(0.0),
            });
        }
        let mut grades: Vec<ArtifactGradeInfo> = gd
            .items_artifacts
            .grades
            .iter()
            .enumerate()
            .map(|(i, g)| ArtifactGradeInfo {
                rank: g.get("rank").and_then(DataVal::as_i64).unwrap_or(i as i64),
                affixes: g
                    .get("affixes")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(i as i64)
                    .max(0) as usize,
                power_mult: g.get("power_mult").and_then(DataVal::as_f64).unwrap_or(1.0),
                value_mult: g.get("value_mult").and_then(DataVal::as_f64).unwrap_or(1.0),
                weight: g
                    .get("weight")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(10.0)
                    .max(0.0),
            })
            .collect();
        if grades.is_empty() {
            grades.push(ArtifactGradeInfo {
                rank: 0,
                affixes: 0,
                power_mult: 1.0,
                value_mult: 1.0,
                weight: 40.0,
            });
        }
        let mut tiers: Vec<(f64, f64)> = gd
            .items_artifacts
            .tiers
            .iter()
            .map(|t| {
                (
                    t.get("power_scale")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(1.0),
                    t.get("value_scale")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(1.0),
                )
            })
            .collect();
        if tiers.is_empty() {
            tiers = vec![
                (1.0, 1.0),
                (10.0, 8.0),
                (100.0, 60.0),
                (1_000.0, 400.0),
                (10_000.0, 3_000.0),
            ];
        }
        let mut arch_bases: OrdMap<String, Vec<usize>> = OrdMap::new();
        for a in &gd.world_generation.archetypes {
            if let Some(aid) = a.get("id").and_then(DataVal::as_str)
                && let Some(list) = a.get("artifact_bases").and_then(DataVal::as_list)
            {
                let idxs: Vec<usize> = list
                    .iter()
                    .filter_map(DataVal::as_str)
                    .filter_map(|bk| id_to_idx.get(&bk.to_owned()).copied())
                    .collect();
                if !idxs.is_empty() {
                    arch_bases.insert(aid.to_owned(), idxs);
                }
            }
        }
        let nb = gd.world_generation.sections.get("npc_builds");
        let nb_i = |k: &str, fb: i64| nb.and_then(|c| c.get(k)?.as_i64()).unwrap_or(fb);
        Self {
            bases,
            grades,
            tiers,
            arch_bases,
            combat_bases,
            artifacts_base: nb_i("artifacts_base", 1),
            artifacts_per_realm: nb_i("artifacts_per_realm", 1),
            artifacts_max: nb_i("artifacts_max", 3).max(1),
            grade_cap_base: nb_i("artifact_grade_cap_base", 1),
            grade_cap_max: nb_i("artifact_grade_cap_max", 4),
            root_el_chance: nb
                .and_then(|c| c.get("artifact_root_element_chance")?.as_f64())
                .unwrap_or(0.6)
                .clamp(0.0, 1.0),
            eq_cfg: EquipConfig::from_game_data(gd),
        }
    }

    fn pick_base(&self, arch: &str, require_combat: bool, rng: &mut GodotPcg32) -> Option<usize> {
        if self.bases.is_empty() {
            return None;
        }
        if let Some(pref) = self.arch_bases.get(&arch.to_owned()) {
            let filtered: Vec<usize> = pref
                .iter()
                .copied()
                .filter(|&i| {
                    !require_combat || self.bases[i].attack > 0.0 || self.bases[i].defense > 0.0
                })
                .collect();
            if !filtered.is_empty() {
                return Some(filtered[rng.rand_bounded(filtered.len() as u32) as usize]);
            }
        }
        let cands: Vec<usize> = if require_combat && !self.combat_bases.is_empty() {
            self.combat_bases.clone()
        } else {
            (0..self.bases.len()).collect()
        };
        let total: f64 = cands.iter().map(|&i| self.bases[i].weight).sum();
        if total <= 0.0 {
            return Some(cands[rng.rand_bounded(cands.len() as u32) as usize]);
        }
        let mut roll = f64::from(rng.randf()) * total;
        for &i in &cands {
            roll -= self.bases[i].weight;
            if roll <= 0.0 {
                return Some(i);
            }
        }
        cands.last().copied()
    }

    fn pick_grade(&self, grade_cap: i64, rng: &mut GodotPcg32) -> &ArtifactGradeInfo {
        let total: f64 = self
            .grades
            .iter()
            .filter(|g| g.rank <= grade_cap)
            .map(|g| g.weight)
            .sum();
        if total > 0.0 {
            let mut roll = f64::from(rng.randf()) * total;
            for g in &self.grades {
                if g.rank <= grade_cap {
                    roll -= g.weight;
                    if roll <= 0.0 {
                        return g;
                    }
                }
            }
        }
        self.grades
            .iter()
            .rev()
            .find(|g| g.rank <= grade_cap)
            .unwrap_or(&self.grades[0])
    }

    /// Equips `1..=3` realm-scaled procedural artifacts onto `rec` matching `build_generator.gd`.
    pub(crate) fn equip_ordinary_npc_gear(
        &self,
        gd: &GameData,
        db: &mut WorldDb,
        pid: PersonId,
        rec: &mut PersonRecord,
        strongest_el: &str,
        rng: &mut GodotPcg32,
    ) {
        if self.bases.is_empty() || !rec.alive || rec.is_beast {
            return;
        }
        let r = rec.realm_index.max(0);
        let count = (self.artifacts_base + r * self.artifacts_per_realm)
            .clamp(1, self.artifacts_max) as usize;
        let tier_idx = (r as usize).min(self.tiers.len().saturating_sub(1));
        let (t_ps, t_vs) = self.tiers[tier_idx];
        let grade_cap = (self.grade_cap_base + r).clamp(0, self.grade_cap_max);
        let arch = rec.archetype.as_deref().unwrap_or("");
        let extra_cap = extra_slot_cap(gd, rec, &self.eq_cfg) as usize;
        let mut eq_arr: Vec<Value> = rec
            .equipped
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let eq_slots = rec.equip_slots.get_or_insert_with(OrdMap::new);
        let mut used_base: OrdMap<String, usize> = OrdMap::new();
        let mut extra_used = 0usize;
        for slot in eq_slots.values() {
            if slot == EXTRA_SLOT {
                extra_used += 1;
            } else {
                let n = used_base.get(slot).copied().unwrap_or(0) + 1;
                used_base.insert(slot.clone(), n);
            }
        }
        for idx in 0..count {
            let Some(b_idx) = self.pick_base(arch, r >= 2 && idx == 0, rng) else {
                continue;
            };
            let base = &self.bases[b_idx];
            let grade = self.pick_grade(grade_cap, rng);
            let el_opt = (!strongest_el.is_empty() && f64::from(rng.randf()) < self.root_el_chance)
                .then(|| strongest_el.to_owned());
            let rolled = if grade.affixes > 0 {
                roll_affixes_for_element_gd(
                    gd,
                    tier_idx,
                    &base.roles,
                    el_opt.as_deref().unwrap_or(""),
                    grade.affixes,
                    rng,
                )
            } else {
                Vec::new()
            };
            let affixes_val = (!rolled.is_empty()).then(|| {
                Value::Array(
                    rolled.iter().map(|a| json!({"id": a.id, "word": a.word, "stat": a.stat, "value": a.value, "scope": a.scope})).collect(),
                )
            });
            let scale = grade.power_mult * t_ps;
            let val = (base.base_value * grade.value_mult * t_vs + 0.5)
                .floor()
                .max(1.0);
            let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
                continue;
            };
            let iid_s = iid.to_string();
            let item = ItemRecord {
                id: iid_s.clone(),
                owner_id: Some(pid.to_string()),
                kind: Some("artifact".to_owned()),
                name: Some(base.name.clone()),
                base: Some(base.id.clone()),
                element: el_opt,
                attack: Some(base.attack * scale),
                defense: Some(base.defense * scale),
                affixes: affixes_val,
                tier: Some(tier_idx as i64),
                grade: Some(grade.rank),
                rarity: Some(grade.rank.clamp(0, 4)),
                value: Some(val),
                v_q0: Some(val),
                qty: Some(1.0),
                ..ItemRecord::default()
            };
            let slot_opt = self
                .eq_cfg
                .base_slots
                .iter()
                .find_map(|(s, cap)| {
                    (used_base.get(s).copied().unwrap_or(0) < *cap as usize
                        && can_equip_in_slot(&item, s, &self.eq_cfg))
                    .then(|| {
                        used_base.insert(s.clone(), used_base.get(s).copied().unwrap_or(0) + 1);
                        s.as_str()
                    })
                })
                .or_else(|| {
                    (extra_used < extra_cap).then(|| {
                        extra_used += 1;
                        EXTRA_SLOT
                    })
                });
            db.upsert_item(iid, item);
            if let Some(slot_name) = slot_opt {
                eq_arr.push(Value::String(iid_s.clone()));
                eq_slots.insert(iid_s, slot_name.to_owned());
            }
        }
        if !eq_arr.is_empty() {
            rec.equipped = Some(Value::Array(eq_arr));
        }
    }
}
