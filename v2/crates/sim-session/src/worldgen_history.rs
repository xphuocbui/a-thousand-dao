//! Authored Y1200 history, cast, beasts, ties, famous sites, hidden slots, and secrets hydration.
//!
//! Cast build application lives in [`super::worldgen_cast_builds`] so this file stays `<= 780` LOC.

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::{
    CopingTraitRecord, GainedTraitRecord, NpcTraitsRecord, SkillEntryRecord, TalentTraitRecord,
};
use sim_data::{DataVal, GameData, HistoryPersonDef, PersonRecord};
use sim_rules::dao::allocator::AllocatorConfig;
use sim_rules::dao::allocator_mastery::{NpcMasteryContext, allocate_npc_masteries_scored};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, WorldDb};
use sim_world::build_gen::{BuildGenCache, person_has_capability};
use sim_world::economy::data_val_to_json;

#[path = "worldgen_history_events.rs"]
mod worldgen_history_events;
use worldgen_history_events::{flatten_person_traits, map_authored_rank};
pub(crate) use worldgen_history_events::{
    hydrate_history_events_and_secrets, hydrate_history_ties,
};

use super::WORLD_START_YEAR;
use super::worldgen_cast_builds::{apply_cast_build, roll_thien_phu_6, starter_purse_for_realm};
use super::worldgen_npc_builds::{
    OrdinaryBuildPools, build_focus_tokens, parse_existing_masteries, root_state_of,
    strongest_element,
};
use super::worldgen_player::finalize_ordinary_npc_build;
use super::worldgen_relics::OrdinaryArtifactPools;
use super::worldgen_topo::worldgen_sites::roll_npc_linh_can_with_variants;

/// Result bundle returned by [`hydrate_authored_people_and_beasts`].
pub(crate) struct HistoryHydrationOut {
    pub(crate) cast_key_to_id: OrdMap<String, PersonId>,
    pub(crate) living_npcs: Vec<PersonId>,
    pub(crate) ht_ids: Vec<PersonId>,
    pub(crate) na_ids: Vec<PersonId>,
    pub(crate) living_by_realm: [usize; 5],
}

/// Maps an authored realm slug to canonical realm index (`0..=4`).
pub(crate) fn realm_index_from_slug(gd: &GameData, slug: &str) -> i64 {
    if let Some((idx, _, _)) = gd.realms.iter().find(|(_, _, r)| r.id == slug) {
        return idx.index() as i64;
    }
    match slug {
        "luyen_khi" => 0,
        "truc_co" => 1,
        "ket_dan" => 2,
        "nguyen_anh" => 3,
        "hoa_than" => 4,
        _ => 0,
    }
}

/// Picks a deterministic full cultivator name from `gd.world_names`.
pub(crate) fn pick_world_name(
    gd: &GameData,
    rng: &mut GodotPcg32,
    is_female: bool,
    idx: usize,
) -> String {
    let wn = &gd.world_names;
    let surname = if !wn.surnames.is_empty() {
        let i = (idx.wrapping_mul(7) + rng.rand_bounded(wn.surnames.len() as u32) as usize)
            % wn.surnames.len();
        wn.surnames[i].as_str()
    } else {
        "Lâm"
    };
    let pool = if is_female && !wn.given_female.is_empty() {
        &wn.given_female
    } else if !wn.given_male.is_empty() {
        &wn.given_male
    } else {
        &wn.given_female
    };
    let given = if !pool.is_empty() {
        let i = (idx.wrapping_mul(3) + rng.rand_bounded(pool.len() as u32) as usize) % pool.len();
        pool[i].as_str()
    } else if is_female {
        "Thanh Nhi"
    } else {
        "Minh Tâm"
    };
    format!("{surname} {given}")
}

fn resolve_trait_id(gd: &GameData, raw: &str, cat: &str) -> Option<String> {
    let needle = raw.trim().to_ascii_lowercase();
    if needle.is_empty() {
        return None;
    }
    if !cat.is_empty()
        && let Some(t) = gd.traits.get_by_key(&format!("{cat}:{needle}"))
    {
        return Some(t.id.clone());
    }
    if let Some(t) = gd.traits.get_by_key(&needle)
        && (cat.is_empty() || t.category == cat)
    {
        return Some(t.id.clone());
    }
    gd.traits.iter().find_map(|(_, _, t)| {
        let cat_ok = cat.is_empty() || t.category == cat;
        (cat_ok
            && (t.id.to_ascii_lowercase() == needle
                || t.name.to_ascii_lowercase() == needle
                || t.name_vi.to_ascii_lowercase() == needle))
            .then(|| t.id.clone())
    })
}

fn build_npc_traits_from_authored(gd: &GameData, hp: &HistoryPersonDef) -> NpcTraitsRecord {
    let mut out = NpcTraitsRecord::default();
    if let Some(items) = hp.traits.get("personality").and_then(DataVal::as_list) {
        for item in items {
            if let Some(s) = item.as_str()
                && let Some(id) = resolve_trait_id(gd, s, "personality")
                && !out.personality.contains(&id)
            {
                out.personality.push(id);
            }
        }
    }
    if let Some(s) = hp.traits.get("calling").and_then(DataVal::as_str) {
        out.calling = resolve_trait_id(gd, s, "callings");
    }
    if let Some(s) = hp.traits.get("upbringing").and_then(DataVal::as_str) {
        out.upbringing = resolve_trait_id(gd, s, "upbringing");
    }
    if let Some(s) = hp.traits.get("lifestyle").and_then(DataVal::as_str) {
        out.lifestyle = resolve_trait_id(gd, s, "lifestyle");
    }
    for (dst, key, cat) in [
        (&mut out.path, "path", "path"),
        (&mut out.health, "health", "health"),
    ] {
        if let Some(items) = hp.traits.get(key).and_then(DataVal::as_list) {
            for item in items {
                if let Some(s) = item.as_str()
                    && let Some(id) = resolve_trait_id(gd, s, cat)
                    && !dst.contains(&id)
                {
                    dst.push(id);
                }
            }
        }
    }
    if let Some(items) = hp
        .traits
        .get("fate_given")
        .or_else(|| hp.traits.get("fate"))
        .and_then(DataVal::as_list)
    {
        for item in items {
            if let Some(s) = item.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                if let Some(id) = resolve_trait_id(gd, s, "fate") {
                    if !out.fate.contains(&id) {
                        out.fate.push(id);
                    }
                } else if let Some(ret) = gd.traits_meta.retired_fates.get(&s.to_owned()) {
                    let mapped_id = ret
                        .get("id")
                        .and_then(DataVal::as_str)
                        .or_else(|| ret.as_str())
                        .unwrap_or(s);
                    let tier = ret
                        .get("tier")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1)
                        .clamp(1, 3);
                    let resolved = resolve_trait_id(gd, mapped_id, "talent")
                        .unwrap_or_else(|| mapped_id.to_owned());
                    if let Some(ex) = out.talent.iter_mut().find(|t| t.id == resolved) {
                        ex.tier = ex.tier.max(tier);
                    } else {
                        out.talent.push(TalentTraitRecord { id: resolved, tier });
                    }
                } else if !out.fate.iter().any(|x| x == s) {
                    out.fate.push(s.to_owned());
                }
            }
        }
    }
    if let Some(coping_s) = hp
        .traits
        .get("coping")
        .and_then(DataVal::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let id = resolve_trait_id(gd, coping_s, "coping").unwrap_or_else(|| coping_s.to_owned());
        out.coping = Some(CopingTraitRecord {
            id,
            expires: -1,
            refreshes: 0,
            hardened: false,
        });
    }
    if let Some(items) = hp.traits.get("talent").and_then(DataVal::as_list) {
        for item in items {
            if let Some(raw_id) = item.get("id").and_then(DataVal::as_str)
                && let Some(id) = resolve_trait_id(gd, raw_id, "talent")
            {
                let tier = item
                    .get("tier")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1)
                    .clamp(1, 3);
                if let Some(ex) = out.talent.iter_mut().find(|t| t.id == id) {
                    ex.tier = ex.tier.max(tier);
                } else {
                    out.talent.push(TalentTraitRecord { id, tier });
                }
            }
        }
    }
    if let Some(items) = hp.traits.get("gained").and_then(DataVal::as_list) {
        for item in items {
            if let Some(s) = item.as_str()
                && let Some(id) = resolve_trait_id(gd, s, "gained")
                && !out.gained.iter().any(|g| g.id == id)
            {
                out.gained.push(GainedTraitRecord {
                    id,
                    expires: -1,
                    target: String::new(),
                    authored: true,
                });
            }
        }
    }
    out
}

pub(super) fn place_str(place_cid_to_id: &OrdMap<u32, PlaceId>, cid: u32) -> Option<String> {
    place_cid_to_id.get(&cid).map(|pl| format!("l{}", pl.get()))
}

pub(super) fn insert_extra_str(extras: &mut OrdMap<String, Value>, k: &str, v: &str) {
    if !v.is_empty() {
        extras.insert(k.to_owned(), Value::String(v.to_owned()));
    }
}

/// Sect-leadership claim `(authored rank precedence, realm_index, level)` of a living `tong_chu`:
/// exact `"tong_chu"` > `"last_head"` > `"founder"` > any other mapped rank (`RC15-5B-38`).
fn leader_claim(raw_rank: &str, rec: &PersonRecord) -> Option<(u8, i64, i64)> {
    (rec.sect_rank.as_deref() == Some("tong_chu")).then(|| {
        let precedence = match raw_rank.trim() {
            "tong_chu" => 3,
            "last_head" => 2,
            "founder" => 1,
            _ => 0,
        };
        (precedence, rec.realm_index, rec.level)
    })
}

/// Read-only context for [`hydrate_authored_people_and_beasts`].
pub(crate) struct HistoryHydrateCtx<'a> {
    pub(crate) dao_graph: Option<&'a DaoDoGraph>,
    pub(crate) mastery_idx: Option<&'a MasteryIndex>,
    pub(crate) build_cache: Option<&'a BuildGenCache>,
    pub(crate) alloc_cfg: Option<&'a AllocatorConfig>,
    pub(crate) ord_pools: &'a OrdinaryBuildPools<'a>,
    pub(crate) art_pools: &'a OrdinaryArtifactPools,
    pub(crate) seed: u64,
    pub(crate) sect_key_to_id: &'a OrdMap<String, SectId>,
    pub(crate) place_cid_to_id: &'a OrdMap<u32, PlaceId>,
}

/// Hydrates all 2,014 authored people (`world_history.people`), their `cast_builds`, and 44 beasts.
pub(crate) fn hydrate_authored_people_and_beasts(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    ctx: &HistoryHydrateCtx<'_>,
    sect_members: &mut OrdMap<SectId, Vec<PersonId>>,
) -> HistoryHydrationOut {
    let HistoryHydrateCtx {
        dao_graph,
        mastery_idx,
        build_cache,
        alloc_cfg,
        ord_pools,
        art_pools,
        seed,
        sect_key_to_id,
        place_cid_to_id,
    } = *ctx;
    let mut authored_beast_counts: OrdMap<String, usize> = OrdMap::new();
    for (_, _, hb) in gd.world_history.beasts.iter() {
        let oid = hb.owner_id.trim();
        if hb.alive && !oid.is_empty() {
            let n = authored_beast_counts
                .get(&oid.to_owned())
                .copied()
                .unwrap_or(0)
                + 1;
            authored_beast_counts.insert(oid.to_owned(), n);
        }
    }
    let mut out = HistoryHydrationOut {
        cast_key_to_id: OrdMap::new(),
        living_npcs: Vec::new(),
        ht_ids: Vec::new(),
        na_ids: Vec::new(),
        living_by_realm: [0; 5],
    };
    let mut leader_claims: OrdMap<SectId, (u8, i64, i64)> = OrdMap::new();
    let start_year = if gd.world_history.start_year > 0 {
        gd.world_history.start_year
    } else {
        WORLD_START_YEAR
    };

    for (_, _, hp) in gd.world_history.people.iter() {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        // Preserve `sect_id` on dead historical figures as well (`RC05-P1-26`); roster adds only living.
        let sid_opt = sect_key_to_id.get(&hp.sect).copied();
        let home_str = hp
            .home
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .or_else(|| {
                sid_opt
                    .and_then(|sid| db.sects.get(sid))
                    .and_then(|s| s.hq_place_id.clone())
            });
        let birthplace = hp
            .birthplace
            .as_i64()
            .and_then(|c| u32::try_from(c).ok())
            .and_then(|c| place_str(place_cid_to_id, c))
            .or_else(|| home_str.clone());
        let slug = if !hp.alive && !hp.peak_realm.is_empty() {
            hp.peak_realm.as_str()
        } else {
            hp.realm.as_str()
        };
        let realm_idx = realm_index_from_slug(gd, slug);
        let stage = i64::from(hp.stage.min(3));
        let end_yr = if hp.alive {
            start_year
        } else {
            hp.died.unwrap_or(start_year)
        };
        let age = f64::from((end_yr - hp.born).max(1));
        let r_life = gd
            .realms
            .iter()
            .nth(realm_idx.clamp(0, 4) as usize)
            .map_or(120.0, |(_, _, r)| f64::from(r.lifespan.max(1)));
        let vab_opt = hp
            .extra
            .get("visual_age_band")
            .and_then(DataVal::as_str)
            .map(|s| s.trim().to_ascii_lowercase())
            .filter(|s| !s.is_empty());
        let aged_old = hp
            .extra
            .get("aged_old")
            .and_then(DataVal::as_bool)
            .unwrap_or(false)
            || vab_opt.as_deref() == Some("elderly")
            || age >= 0.92 * r_life;
        let visual_age_band = if aged_old {
            Some("elderly".to_owned())
        } else {
            vab_opt
        };
        let romance_open = hp.extra.get("romance_open").and_then(DataVal::as_bool);
        let late_spouse = hp.extra.get("late_spouse").map(data_val_to_json);
        let late_dao_lu = hp
            .extra
            .get("late_dao_lu")
            .and_then(DataVal::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(|s| Value::String(s.to_owned()));
        let role_opt = (!hp.role.is_empty()).then(|| hp.role.clone());
        let clan_opt = (!hp.clan_id.is_empty()).then(|| hp.clan_id.trim().to_ascii_lowercase());
        let mut rec = PersonRecord {
            id: pid.to_string(),
            name: hp.name.clone(),
            alive: hp.alive,
            gender: Some(if hp.sex == "F" { "female" } else { "male" }.to_owned()),
            age,
            aged_old,
            visual_age_band,
            born_year: Some(i64::from(hp.born)),
            death_year: hp.died.map(i64::from),
            realm_index: realm_idx,
            stage,
            level: sim_rules::cultivation::ladder::stage_first_level(gd, realm_idx, stage),
            level_peak: sim_rules::cultivation::ladder::stage_first_level(gd, realm_idx, stage),
            role: role_opt,
            sect_id: sid_opt.map(|s| s.to_string()),
            sect_rank: map_authored_rank(gd, &hp.rank),
            authored_rank: (!hp.rank.is_empty()).then(|| hp.rank.clone()),
            clan_id: clan_opt.clone(),
            location_id: home_str.clone(),
            home_id: home_str,
            birthplace,
            cast_key: Some(hp.key.clone()),
            created_by: Some(if hp.alive { "cast" } else { "history" }.to_owned()),
            build_source: Some(
                if gd.world_history.cast_builds.contains_key(&hp.key) {
                    "authored"
                } else {
                    "stand-in"
                }
                .to_owned(),
            ),
            power: Some(15.0 * (1.0 + 4.0 * (realm_idx as f64) + 0.3 * (stage as f64))),
            vitality: if hp.alive { 1.0 } else { 0.0 },
            marital_status: (!hp.marital_status.is_empty()).then(|| hp.marital_status.clone()),
            romance_open,
            late_spouse,
            late_dao_lu,
            npc_traits: (!hp.traits.is_empty()).then(|| build_npc_traits_from_authored(gd, hp)),
            traits: flatten_person_traits(hp),
            abode_grade: hp.alive.then_some((realm_idx + 1).min(5)),
            ..PersonRecord::default()
        };
        insert_extra_str(&mut rec.extras, "role", &hp.role);
        insert_extra_str(&mut rec.extras, "clan_id", &hp.clan_id);
        insert_extra_str(&mut rec.extras, "name_han", &hp.name_han);
        insert_extra_str(&mut rec.extras, "gloss", &hp.gloss);
        if let Some(fates) = hp.extra.get("fates") {
            rec.extras
                .insert("fates".to_owned(), data_val_to_json(fates));
        }
        let sec_txt = hp
            .extra
            .get("secret")
            .or_else(|| hp.extra.get("secrets"))
            .and_then(DataVal::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty());
        if let Some(s) = sec_txt {
            rec.secret = Some(Value::String(s.to_owned()));
            rec.secrets = Some(Value::String(s.to_owned()));
        }
        if let Some(w) = hp.extra.get("wants") {
            rec.wants = Some(data_val_to_json(w));
        }

        let had_build = gd.world_history.cast_builds.contains_key(&hp.key);
        let authored_beast_count = authored_beast_counts.get(&hp.key).copied().unwrap_or(0);
        if let Some(build) = gd.world_history.cast_builds.get(&hp.key) {
            apply_cast_build(
                &mut rec,
                super::worldgen_cast_builds::CastBuildCtx {
                    hp,
                    build,
                    gd,
                    dao_graph,
                    alloc_cfg,
                    build_cache,
                    pid,
                    sect_id: sid_opt,
                    authored_beast_count,
                    seed,
                },
                db,
            );
            if hp.alive
                && let (Some(g), Some(mi)) = (dao_graph, mastery_idx)
                && !rec.tree_nodes.is_empty()
            {
                let arch = rec.archetype.as_deref().unwrap_or("");
                let peak_realm = sim_rules::cultivation::ladder::realm_of_level(
                    gd,
                    rec.level_peak.max(1),
                )
                .max(0) as u32;
                let focus = build_focus_tokens(gd, &rec, None, Some(g));
                let has_colonies = match rec.insect_colonies.as_ref() {
                    Some(Value::Array(arr)) => !arr.is_empty(),
                    Some(Value::Object(map)) => !map.is_empty(),
                    _ => false,
                };
                let has_companions =
                    !rec.beasts.is_empty() || has_colonies || authored_beast_count > 0;
                let existing_masteries = parse_existing_masteries(rec.dao_do_masteries.as_ref());
                let picked = allocate_npc_masteries_scored(
                    g,
                    mi,
                    gd,
                    &rec.tree_nodes,
                    peak_realm,
                    &NpcMasteryContext {
                        person_id: &rec.id,
                        archetype: arch,
                        focus: &focus,
                        has_companions,
                        bonus_mastery_points: rec.bonus_mastery_points.unwrap_or(0).max(0) as u32,
                        existing_masteries: (!existing_masteries.is_empty())
                            .then_some(&existing_masteries),
                    },
                );
                if !picked.is_empty() {
                    let mut mobj = rec
                        .dao_do_masteries
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    for (cid, mid) in picked.iter() {
                        mobj.insert(cid.to_string(), Value::String(mid.clone()));
                    }
                    rec.dao_do_masteries = Some(Value::Object(mobj));
                }
            }
        } else if hp.alive {
            // Hydrate living stand-in cast absent from `cast_builds` through full ordinary pipeline (`RC14-5B-26`).
            let loc_clone = rec.location_id.clone();
            let lc = roll_npc_linh_can_with_variants(gd, db, loc_clone.as_deref(), rng);
            let dom_el = strongest_element(&root_state_of(Some(&lc)));
            rec.linh_can = Some(lc);
            let mut tp_rng = GodotPcg32::keyed_str(&format!("{seed}:cast_tp:{}", hp.key));
            rec.thien_phu = Some(roll_thien_phu_6(gd, &mut tp_rng));
            if rec.archetype.is_none() {
                rec.archetype = Some(ord_pools.roll_archetype(rng));
            }
            if rec.npc_traits.is_none() {
                rec.npc_traits = Some(ord_pools.roll_npc_traits(rng));
            }
            if rec.tree_nodes.is_empty()
                && let Some(&start_nid) = gd
                    .dao_do_map
                    .starts
                    .get(&dom_el.to_owned())
                    .or_else(|| gd.dao_do_map.starts.values().next())
            {
                rec.tree_nodes = vec![start_nid];
            }
            ord_pools.hydrate_ordinary_npc_record(art_pools, gd, db, &mut rec, seed, rng);
        }

        if hp.alive {
            let purse = starter_purse_for_realm(gd, realm_idx, rng);
            let claim = leader_claim(&hp.rank, &rec);
            db.upsert_person(pid, rec);
            if let Some(cid) = clan_opt {
                let _ = db.set_person_clan(pid, Some(cid));
            }
            if had_build {
                if let (Some(g), Some(c)) = (dao_graph, build_cache) {
                    let _ = sim_world::build_gen::generator::refresh_power_with_cache(
                        db, pid, g, gd, c,
                    );
                } else if let Some(g) = dao_graph {
                    let _ =
                        sim_world::build_gen::generator::refresh_power_with_graph(db, pid, g, gd);
                } else {
                    let _ = sim_world::build_gen::generator::refresh_power(db, pid, gd);
                }
            } else {
                finalize_ordinary_npc_build(db, pid, gd, art_pools, dao_graph, build_cache, seed);
            }
            db.ledger.seed_balance(&Holder::Npc(pid), purse);
            if let Some(sid) = sid_opt {
                if let Some(list) = sect_members.get_mut(&sid) {
                    list.push(pid);
                } else {
                    sect_members.insert(sid, vec![pid]);
                }
                // RC15-5B-38: the strongest claim wins, never the last row in table order.
                if let Some(claim) = claim
                    && leader_claims.get(&sid).is_none_or(|best| claim > *best)
                    && let Some(sect) = db.sects.get_mut(sid)
                    && sect.status.as_deref() == Some("active")
                {
                    sect.leader_id = Some(pid.to_string());
                    leader_claims.insert(sid, claim);
                }
            }
            out.living_npcs.push(pid);
            out.living_by_realm[realm_idx.clamp(0, 4) as usize] += 1;
            if realm_idx == 4 {
                out.ht_ids.push(pid);
            } else if realm_idx == 3 {
                out.na_ids.push(pid);
            }
        } else {
            rec.death_cause = hp
                .extra
                .get("cause")
                .and_then(DataVal::as_str)
                .map(str::to_owned);
            db.upsert_person(pid, rec);
            if let Some(cid) = clan_opt {
                let _ = db.set_person_clan(pid, Some(cid));
            }
        }
        out.cast_key_to_id.insert(hp.key.clone(), pid);
    }

    let nb_cfg = gd.world_generation.sections.get("npc_builds");
    let lv_base = nb_cfg
        .and_then(|c| c.get("skill_level_base")?.as_i64())
        .unwrap_or(1);
    let lv_min = nb_cfg
        .and_then(|c| c.get("skill_level_min")?.as_i64())
        .unwrap_or(1);
    let lv_max = nb_cfg
        .and_then(|c| c.get("skill_level_max")?.as_i64())
        .unwrap_or(9)
        .max(lv_min);

    for (_, _, hb) in gd.world_history.beasts.iter() {
        let is_wild = hb.owner_id.trim().is_empty();
        let owner_pid = (!is_wild)
            .then(|| out.cast_key_to_id.get(&hb.owner_id).copied())
            .flatten();
        if !is_wild && !owner_pid.is_some_and(|oid| db.people.get(oid).is_some_and(|o| o.alive)) {
            continue;
        }
        if is_wild && !hb.alive {
            continue;
        }
        let Some(bid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let loc_str = hb
            .extra
            .get("home")
            .or_else(|| hb.extra.get("location_id"))
            .and_then(DataVal::as_i64)
            .and_then(|cid| u32::try_from(cid).ok())
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .or_else(|| {
                owner_pid
                    .and_then(|o| db.people.get(o))
                    .and_then(|o| o.location_id.clone())
            });
        let realm_idx = realm_index_from_slug(gd, &hb.realm);
        let stage = i64::from(hb.stage.min(3));
        let born_yr = hb
            .extra
            .get("born")
            .and_then(DataVal::as_i64)
            .unwrap_or(i64::from(start_year - 20));
        let sex = hb.extra.get("sex").and_then(DataVal::as_str).unwrap_or("M");
        let lvl = sim_rules::cultivation::ladder::stage_first_level(gd, realm_idx, stage);
        let loyalty = if is_wild {
            0.0
        } else {
            hb.extra
                .get("loyalty")
                .and_then(DataVal::as_f64)
                .unwrap_or(50.0)
        };
        // Auto-bench extra beasts when owner holds Cap #17 (`beast_keeper.gd:136`, `RC14-5B-07`).
        let cap17_bench = !is_wild
            && owner_pid.is_some_and(|oid| {
                let Some(owner) = db.people.get(oid) else {
                    return false;
                };
                if !person_has_capability(owner, 17) {
                    return false;
                }
                owner.beasts.iter().any(|bv| {
                    bv.as_str()
                        .and_then(|bs| bs.parse::<PersonId>().ok())
                        .and_then(|b_id| db.people.get(b_id))
                        .is_some_and(|b| b.alive && b.active_in_combat == Some(true))
                })
            });
        let mut rec = PersonRecord {
            id: bid.to_string(),
            name: hb.name_hv.clone(),
            alive: hb.alive,
            is_beast: true,
            gender: Some(if sex == "F" { "female" } else { "male" }.to_owned()),
            age: (i64::from(start_year) - born_yr).max(1) as f64,
            born_year: Some(born_yr),
            realm_index: realm_idx,
            stage,
            level: lvl,
            level_peak: lvl,
            owner_id: owner_pid.map(|p| p.to_string()),
            location_id: loc_str.clone(),
            home_id: loc_str,
            family_id: hb
                .extra
                .get("family_id")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            hatched: Some(true),
            is_natal: Some(false),
            tu_vi: 0.0,
            nickname: Some(String::new()),
            portrait_path: hb
                .extra
                .get("portrait_path")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            active_in_combat: Some(!is_wild && !cap17_bench),
            loyalty: Some(loyalty),
            species: (!hb.species.is_empty()).then(|| hb.species.clone()),
            cast_key: Some(hb.key.clone()),
            created_by: Some("cast".to_owned()),
            ..PersonRecord::default()
        };
        insert_extra_str(&mut rec.extras, "species", &hb.species);
        if let Some(root) = hb.extra.get("root") {
            rec.linh_can = Some(data_val_to_json(root));
        }
        if let Some(combat) = hb.extra.get("combat") {
            rec.combat = Some(data_val_to_json(combat));
        }
        if let Some(bond) = hb.extra.get("bond")
            && let Ok(parsed) = serde_json::from_value(data_val_to_json(bond))
        {
            rec.bond = Some(parsed);
        }
        if let Some(tags) = hb.extra.get("tags").and_then(DataVal::as_list) {
            rec.tags = tags.iter().map(data_val_to_json).collect();
        }
        db.upsert_person(bid, rec);
        if hb.alive
            && let Some(oid) = owner_pid
            && let Some(owner) = db.people.get_mut(oid)
        {
            let bid_s = bid.to_string();
            if !owner
                .beasts
                .iter()
                .any(|v| v.as_str() == Some(bid_s.as_str()))
            {
                owner.beasts.push(Value::String(bid_s));
            }
            let nt_floor = (lv_base + owner.realm_index).clamp(lv_min, lv_max);
            let sk = owner.skills.get_or_insert_with(OrdMap::new);
            let cur = sk.get("ngu_thu").map_or(0, |e| e.level);
            if cur < nt_floor {
                sk.insert(
                    "ngu_thu".to_owned(),
                    SkillEntryRecord {
                        level: nt_floor,
                        xp: 0.0,
                    },
                );
            }
            if let (Some(g), Some(c)) = (dao_graph, build_cache) {
                let _ =
                    sim_world::build_gen::generator::refresh_power_with_cache(db, oid, g, gd, c);
            } else if let Some(g) = dao_graph {
                let _ = sim_world::build_gen::generator::refresh_power_with_graph(db, oid, g, gd);
            } else {
                let _ = sim_world::build_gen::generator::refresh_power(db, oid, gd);
            }
        }
    }
    out
}
