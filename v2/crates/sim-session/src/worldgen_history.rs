//! Authored Y1200 history, cast, beasts, ties, relics, secrets, and place lore hydration.
//!
//! Hydrates [`WorldDb`] directly from `gd.world_history`, `gd.named_items`, `gd.world_names`,
//! `gd.world_generation`, and `gd.place_lore` without synthetic placeholder arrays.

use std::collections::BTreeSet;

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::records_entities::{PersonTechRecord, ThienPhuRecord};
use sim_data::{
    CastBuildDef, DataVal, EventRecord, GameData, HistoryPersonDef, ItemRecord, NamedItemDef,
    PersonRecord, TieRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::economy::data_val_to_json;

use crate::worldgen::WORLD_START_YEAR;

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

/// Picks a deterministic trait ID from `gd.traits`.
pub(crate) fn pick_trait_id(gd: &GameData, rng: &mut GodotPcg32) -> Option<String> {
    let count = gd.traits.len();
    if count == 0 {
        return None;
    }
    let idx = rng.rand_bounded(count as u32) as usize;
    gd.traits.iter().nth(idx).map(|(_, _, t)| t.id.clone())
}

fn map_authored_rank(gd: &GameData, raw_rank: &str) -> Option<String> {
    let rk = raw_rank.trim();
    if rk.is_empty() {
        return None;
    }
    let m = gd
        .world_generation
        .sections
        .get(&"continent".to_owned())
        .and_then(|c| c.get("authored_rank")?.get(rk)?.as_str());
    let s = m.unwrap_or(match rk {
        "founder" | "last_head" | "tong_chu" => "tong_chu",
        "elder" | "war_marshal" | "former_officer" | "khach_khanh" | "thai_thuong"
        | "retired_head" | "truong_lao" => "truong_lao",
        "chap_su" | "chan_truyen" | "noi_mon" => "noi_mon",
        _ => "ngoai_mon",
    });
    Some(s.to_owned())
}

fn flatten_person_traits(hp: &HistoryPersonDef) -> Vec<Value> {
    let mut out = Vec::new();
    for (cat, val) in hp.traits.iter() {
        match val {
            DataVal::List(items) => {
                for item in items {
                    if let Some(s) = item.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                        out.push(Value::String(s.to_owned()));
                    } else if let Some(id) = item.get("id").and_then(DataVal::as_str) {
                        let tier = item.get("tier").and_then(DataVal::as_i64).unwrap_or(1);
                        out.push(json!({"id": id, "tier": tier, "category": cat}));
                    }
                }
            }
            DataVal::Str(s) if !s.trim().is_empty() => out.push(Value::String(s.trim().to_owned())),
            _ => {}
        }
    }
    out
}

fn apply_cast_build(rec: &mut PersonRecord, build: &CastBuildDef) {
    if let Some(root) = build.fields.get(&"root".to_owned()) {
        rec.linh_can = Some(data_val_to_json(root));
    }
    if let Some(tp) = build.fields.get(&"thien_phu".to_owned()) {
        let mut t = ThienPhuRecord::default();
        macro_rules! set_tp {
            ($f:ident, $k:literal) => {
                if let Some(v) = tp.get($k).and_then(DataVal::as_f64) {
                    t.$f = v;
                }
            };
        }
        set_tp!(can_cot, "can_cot");
        set_tp!(ngo_tinh, "ngo_tinh");
        set_tp!(than_hon, "than_hon");
        set_tp!(khi_van, "khi_van");
        set_tp!(nghi_luc, "nghi_luc");
        rec.thien_phu = Some(t);
    }
    if let Some(tree) = build
        .fields
        .get(&"tree".to_owned())
        .and_then(DataVal::as_list)
    {
        rec.tree_nodes = tree
            .iter()
            .filter_map(|v| v.as_i64().and_then(|n| u32::try_from(n).ok()))
            .collect();
    }
    if let Some(main_t) = build.fields.get(&"main".to_owned())
        && let Some(id_s) = main_t
            .get("id")
            .and_then(DataVal::as_str)
            .or_else(|| main_t.as_str())
    {
        let lv = main_t.get("layer").and_then(DataVal::as_i64).unwrap_or(1);
        rec.techniques.insert(
            id_s.to_owned(),
            PersonTechRecord {
                id: Some(id_s.to_owned()),
                level: Some(lv),
                source: Some("authored".to_owned()),
                ..PersonTechRecord::default()
            },
        );
    }
    for (src, dst) in [
        ("skills", "authored_skills"),
        ("canonical_dao", "canonical_dao"),
        ("dao_facet", "dao_facet"),
        ("ways_unlocked", "ways_unlocked"),
    ] {
        if let Some(v) = build.fields.get(&src.to_owned()) {
            rec.extras.insert(dst.to_owned(), data_val_to_json(v));
        }
    }
    if !build.archetype.is_empty() {
        rec.extras.insert(
            "archetype".to_owned(),
            Value::String(build.archetype.clone()),
        );
    }
}

fn starter_purse_for_realm(gd: &GameData, realm_idx: i64, rng: &mut GodotPcg32) -> f64 {
    let idx = realm_idx.clamp(0, 4) as usize;
    let reserve = gd
        .economy
        .sections
        .get(&"money".to_owned())
        .and_then(|m| m.get("reserve_by_realm"))
        .and_then(DataVal::as_list)
        .and_then(|arr| arr.get(idx))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| [20.0, 160.0, 1_200.0, 8_000.0, 60_000.0][idx]);
    (reserve * (0.5 + f64::from(rng.randf())) * 100.0).round() / 100.0
}

fn place_str(place_cid_to_id: &OrdMap<u32, PlaceId>, cid: u32) -> Option<String> {
    place_cid_to_id.get(&cid).map(|pl| format!("l{}", pl.get()))
}

fn insert_extra_str(extras: &mut OrdMap<String, Value>, k: &str, v: &str) {
    if !v.is_empty() {
        extras.insert(k.to_owned(), Value::String(v.to_owned()));
    }
}

/// Hydrates all 2,014 authored people (`world_history.people`), their `cast_builds`, and 44 beasts.
pub(crate) fn hydrate_authored_people_and_beasts(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    sect_members: &mut OrdMap<SectId, Vec<PersonId>>,
) -> HistoryHydrationOut {
    let mut out = HistoryHydrationOut {
        cast_key_to_id: OrdMap::new(),
        living_npcs: Vec::new(),
        ht_ids: Vec::new(),
        na_ids: Vec::new(),
        living_by_realm: [0; 5],
    };
    let start_year = if gd.world_history.start_year > 0 {
        gd.world_history.start_year
    } else {
        WORLD_START_YEAR
    };

    for (_, _, hp) in gd.world_history.people.iter() {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let sid_opt = hp
            .alive
            .then(|| sect_key_to_id.get(&hp.sect).copied())
            .flatten();
        let home_str = hp
            .home
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .or_else(|| {
                sid_opt
                    .and_then(|sid| db.sects.get(sid))
                    .and_then(|s| s.hq_place_id.clone())
            });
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
        let mut rec = PersonRecord {
            id: pid.to_string(),
            name: hp.name.clone(),
            alive: hp.alive,
            gender: Some(if hp.sex == "F" { "female" } else { "male" }.to_owned()),
            age: f64::from((end_yr - hp.born).max(1)),
            born_year: Some(i64::from(hp.born)),
            death_year: hp.died.map(i64::from),
            realm_index: realm_idx,
            stage,
            level: realm_idx * 4 + stage + 1,
            level_peak: realm_idx * 4 + stage + 1,
            sect_id: sid_opt.map(|s| s.to_string()),
            sect_rank: map_authored_rank(gd, &hp.rank),
            location_id: home_str.clone(),
            home_id: home_str,
            cast_key: Some(hp.key.clone()),
            created_by: Some(if hp.alive { "cast" } else { "history" }.to_owned()),
            power: Some(15.0 * (1.0 + 4.0 * (realm_idx as f64) + 0.3 * (stage as f64))),
            vitality: if hp.alive { 1.0 } else { 0.0 },
            marital_status: (!hp.marital_status.is_empty()).then(|| hp.marital_status.clone()),
            traits: flatten_person_traits(hp),
            memories: if hp.alive {
                vec![
                    json!({"yr": start_year - 12, "s": 0, "kind": "entered_dao"}),
                    json!({"yr": start_year - 5, "s": 2, "kind": "prestige_gain"}),
                ]
            } else {
                Vec::new()
            },
            abode_grade: hp.alive.then_some((realm_idx + 1).min(5)),
            ..PersonRecord::default()
        };
        insert_extra_str(&mut rec.extras, "role", &hp.role);
        insert_extra_str(&mut rec.extras, "clan_id", &hp.clan_id);
        insert_extra_str(&mut rec.extras, "name_han", &hp.name_han);
        insert_extra_str(&mut rec.extras, "gloss", &hp.gloss);
        if let Some(build) = gd.world_history.cast_builds.get(&hp.key) {
            apply_cast_build(&mut rec, build);
        } else if hp.alive {
            let el = ["kim", "moc", "thuy", "hoa", "tho"][rng.rand_bounded(5) as usize];
            rec.linh_can = Some(json!({"elements": {el: 60.0}, "variants": {}, "road": {}}));
        }

        if hp.alive {
            let purse = starter_purse_for_realm(gd, realm_idx, rng);
            db.upsert_person(pid, rec);
            db.ledger.seed_balance(&Holder::Npc(pid), purse);
            if let Some(sid) = sid_opt {
                if let Some(list) = sect_members.get_mut(&sid) {
                    list.push(pid);
                } else {
                    sect_members.insert(sid, vec![pid]);
                }
                if hp.rank == "tong_chu"
                    && let Some(sect) = db.sects.get_mut(sid)
                {
                    sect.leader_id = Some(pid.to_string());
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
                .get(&"cause".to_owned())
                .and_then(DataVal::as_str)
                .map(str::to_owned);
            db.upsert_person(pid, rec);
        }
        out.cast_key_to_id.insert(hp.key.clone(), pid);
    }

    for (_, _, hb) in gd.world_history.beasts.iter() {
        let Some(bid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let owner_pid = out.cast_key_to_id.get(&hb.owner_id).copied();
        let loc_str = hb
            .extra
            .get(&"location_id".to_owned())
            .and_then(DataVal::as_i64)
            .and_then(|cid| u32::try_from(cid).ok())
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .or_else(|| {
                owner_pid
                    .and_then(|o| db.people.get(o))
                    .and_then(|o| o.location_id.clone())
            });
        let realm_idx = realm_index_from_slug(gd, &hb.realm);
        let mut rec = PersonRecord {
            id: bid.to_string(),
            name: hb.name_hv.clone(),
            alive: hb.alive,
            is_beast: true,
            realm_index: realm_idx,
            stage: i64::from(hb.stage),
            level: realm_idx * 4 + i64::from(hb.stage) + 1,
            owner_id: owner_pid.map(|p| p.to_string()),
            location_id: loc_str.clone(),
            home_id: loc_str,
            hatched: Some(true),
            active_in_combat: Some(true),
            loyalty: hb
                .extra
                .get(&"loyalty".to_owned())
                .and_then(DataVal::as_f64)
                .or(Some(80.0)),
            cast_key: Some(hb.key.clone()),
            created_by: Some("cast".to_owned()),
            ..PersonRecord::default()
        };
        insert_extra_str(&mut rec.extras, "species", &hb.species);
        if let Some(root) = hb.extra.get(&"root".to_owned()) {
            rec.linh_can = Some(data_val_to_json(root));
        }
        if let Some(tags) = hb.extra.get(&"tags".to_owned()).and_then(DataVal::as_list) {
            rec.tags = tags.iter().map(data_val_to_json).collect();
        }
        db.upsert_person(bid, rec);
        if hb.alive
            && let Some(oid) = owner_pid
            && let Some(owner) = db.people.get_mut(oid)
        {
            owner.beasts.push(Value::String(bid.to_string()));
        }
    }
    out
}

/// Hydrates all 2,517 authored ties while enforcing `dao_lu` vs `su_do`/`ket_nghia`/`kin` exclusivity.
pub(crate) fn hydrate_history_ties(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
) -> usize {
    let mut inserted = 0usize;
    let abs_s = i64::from(WORLD_START_YEAR) * 4;
    for ht in &gd.world_history.ties {
        let (Some(&a), Some(&b)) = (cast_key_to_id.get(&ht.a), cast_key_to_id.get(&ht.b)) else {
            continue;
        };
        if a == b || db.tie_by_pair(a, b).is_some() {
            continue;
        }
        let Some(tid) = TieId::from_u32(db.alloc_id("ties")) else {
            continue;
        };
        let (lo, hi) = if a.get() <= b.get() { (a, b) } else { (b, a) };
        let base = TieRecord {
            id: tid.to_string(),
            a: lo.to_string(),
            b: hi.to_string(),
            ..TieRecord::default()
        };
        let rec = match ht.kind.as_str() {
            "dao_lu" | "ket_nghia" | "kin" | "master" => {
                let pin_key = if ht.kind == "master" {
                    "su_do"
                } else {
                    ht.kind.as_str()
                };
                let mut pin = Map::new();
                let val = if pin_key == "su_do" {
                    Value::String(a.to_string())
                } else {
                    Value::Bool(true)
                };
                pin.insert(pin_key.to_owned(), val);
                if pin_key == "su_do"
                    && let Some(d) = db.people.get_mut(b)
                {
                    d.master_id = Some(a.to_string());
                } else if pin_key == "dao_lu" {
                    if let Some(pa) = db.people.get_mut(a) {
                        pa.spouse_id = Some(b.to_string());
                        pa.marital_status = Some("married".to_owned());
                    }
                    if let Some(pb) = db.people.get_mut(b) {
                        pb.spouse_id = Some(a.to_string());
                        pb.marital_status = Some("married".to_owned());
                    }
                }
                TieRecord {
                    pin: Some(Value::Object(pin)),
                    ..base
                }
            }
            "feud" => TieRecord {
                feud: Some(json!({"s": ht.s.max(50), "set": abs_s, "cause": {"kind": "history"}})),
                ..base
            },
            "debt" => TieRecord {
                debt: Some(json!({"s": ht.s.max(10), "to": a.to_string(), "set": abs_s})),
                ..base
            },
            soft_kind => TieRecord {
                soft: Some(json!({
                    "kind": soft_kind, "s": i64::from(ht.s) * 70,
                    "set": abs_s, "cause": {"kind": "history"},
                })),
                ..base
            },
        };
        db.upsert_tie(tid, rec);
        inserted += 1;
    }
    inserted
}

struct NamedRelicSpec<'a> {
    tpl_id: String,
    named_key: String,
    name: String,
    owner_id: Option<String>,
    lost: bool,
    grade: i64,
    base_val: f64,
    extras: OrdMap<String, Value>,
    ndef: Option<&'a NamedItemDef>,
}

fn insert_named_relic(db: &mut WorldDb, spec: NamedRelicSpec<'_>) -> bool {
    let NamedRelicSpec {
        tpl_id,
        named_key,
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
    if let Some(n) = ndef {
        if !extras.contains_key(&"lore".to_owned()) {
            insert_extra_str(&mut extras, "lore", &n.lore);
        }
        if !extras.contains_key(&"element".to_owned()) {
            insert_extra_str(&mut extras, "element", &n.element);
        }
        if !n.modifiers.is_empty() {
            extras.insert(
                "modifiers".to_owned(),
                Value::Array(
                    n.modifiers
                        .iter()
                        .map(|m| json!({"key": m.key, "value": m.value, "scope": m.scope}))
                        .collect(),
                ),
            );
        }
        if !n.arts.is_empty() {
            extras.insert(
                "arts".to_owned(),
                Value::Array(n.arts.iter().map(data_val_to_json).collect()),
            );
        }
        if !n.wards.is_empty() {
            extras.insert(
                "wards".to_owned(),
                Value::Array(
                    n.wards
                        .iter()
                        .map(|w| {
                            let mut obj = Map::new();
                            obj.insert("id".to_owned(), Value::String(w.id.clone()));
                            obj.insert("name".to_owned(), Value::String(w.name.clone()));
                            for (k, v) in w.fields.iter() {
                                obj.insert(k.clone(), data_val_to_json(v));
                            }
                            Value::Object(obj)
                        })
                        .collect(),
                ),
            );
        }
    }
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl_id),
            owner_id,
            kind: Some("artifact".to_owned()),
            name: Some(name),
            named: Some(named_key),
            unique: Some(true),
            lost: lost.then_some(true),
            tier: Some((grade - 1).max(1)),
            grade: Some(grade),
            value: Some(base_val),
            v_q0: Some(base_val),
            qty: Some(1.0),
            extras,
            ..ItemRecord::default()
        },
    );
    true
}

/// Seeds real named relics from `gd.world_history.legendary_items` + `gd.named_items` (754).
pub(crate) fn seed_real_named_relics(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    fallback_holders: &[PersonId],
) -> usize {
    let mut created = 0usize;
    let mut by_leg: OrdMap<String, &NamedItemDef> = OrdMap::new();
    for (_, _, ndef) in gd.named_items.iter() {
        if !ndef.legendary_key.is_empty() {
            by_leg.insert(ndef.legendary_key.clone(), ndef);
        }
    }
    let mut used = BTreeSet::new();
    for (idx, (_, _, leg)) in gd.world_history.legendary_items.iter().enumerate() {
        let owner_str = cast_key_to_id
            .get(&leg.holder)
            .map(ToString::to_string)
            .or_else(|| sect_key_to_id.get(&leg.holder).map(ToString::to_string))
            .or_else(|| {
                leg.extra
                    .get(&"place".to_owned())
                    .and_then(DataVal::as_i64)
                    .and_then(|cid| u32::try_from(cid).ok())
                    .and_then(|cid| place_str(place_cid_to_id, cid))
            })
            .or_else(|| fallback_holders.get(idx).map(ToString::to_string));
        let ndef = by_leg
            .get(&leg.key)
            .copied()
            .or_else(|| gd.named_items.get_by_key(&leg.key));
        let tpl_id = if let Some(n) = ndef {
            used.insert(n.id.clone());
            n.id.clone()
        } else {
            leg.key.clone()
        };
        let grade = ndef.map_or(4, |n| i64::from(n.grade.max(3)));
        let mut extras = OrdMap::new();
        insert_extra_str(&mut extras, "lore", &leg.story);
        insert_extra_str(&mut extras, "element", &leg.element);
        insert_extra_str(&mut extras, "name_han", &leg.name_han);
        if insert_named_relic(
            db,
            NamedRelicSpec {
                tpl_id,
                named_key: leg.key.clone(),
                name: leg.name.clone(),
                owner_id: owner_str,
                lost: leg.status == "lost",
                grade,
                base_val: 4_000.0 + (grade as f64) * 1_500.0,
                extras,
                ndef,
            },
        ) {
            created += 1;
        }
    }
    for (_, _, ndef) in gd.named_items.iter() {
        if !ndef.unique || used.contains(&ndef.id) || ndef.holder.is_empty() {
            continue;
        }
        let owner = cast_key_to_id
            .get(&ndef.holder)
            .map(ToString::to_string)
            .or_else(|| sect_key_to_id.get(&ndef.holder).map(ToString::to_string));
        let Some(owner) = owner else { continue };
        let grade = i64::from(ndef.grade.max(1));
        if insert_named_relic(
            db,
            NamedRelicSpec {
                tpl_id: ndef.id.clone(),
                named_key: ndef.id.clone(),
                name: ndef.name.clone(),
                owner_id: Some(owner),
                lost: false,
                grade,
                base_val: 600.0 + (grade as f64) * 550.0,
                extras: OrdMap::new(),
                ndef: Some(ndef),
            },
        ) {
            created += 1;
        }
    }
    created
}

/// Hydrates all 1,011 authored historical events, 11 fallen sects, 28 hidden slots,
/// 80+14 tile secrets, and 14 famous sites onto `WorldDb`.
pub(crate) fn hydrate_history_events_and_secrets(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
) {
    for he in &gd.world_history.events {
        let Some(eid) = EventId::from_u32(db.alloc_id("events")) else {
            continue;
        };
        let mut people: Vec<Value> = he
            .people
            .iter()
            .filter_map(|pk| cast_key_to_id.get(pk).map(|p| json!(p.to_string())))
            .collect();
        people.extend(
            he.sects
                .iter()
                .filter_map(|sk| sect_key_to_id.get(sk).map(|s| json!(s.to_string()))),
        );
        let places = he
            .place
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .map(|p| vec![Value::String(p)])
            .unwrap_or_default();
        let text = if !he.text_en.is_empty() {
            he.text_en.clone()
        } else {
            he.text_vi.clone()
        };
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(he.year),
                season: 0,
                event_type: Some(he.kind.clone()),
                kind: Some(he.kind.clone()),
                text,
                news: Some(he.tier >= 2 || he.famous),
                people,
                places,
                data: Some(json!({
                    "history_id": he.id, "tier": he.tier, "authored": true,
                    "text_vi": he.text_vi, "text_en": he.text_en, "famous": he.famous,
                })),
                ..EventRecord::default()
            },
        );
    }

    for site in &gd.world_history.famous_sites {
        let matched = db
            .places
            .iter()
            .find(|(_, pl)| {
                pl.name == site.name
                    || pl.tile.as_ref().and_then(Value::as_array).is_some_and(|a| {
                        a.first().and_then(Value::as_i64) == Some(i64::from(site.tile[0]))
                            && a.get(1).and_then(Value::as_i64) == Some(i64::from(site.tile[1]))
                    })
            })
            .map(|(id, _)| id);
        if let Some(pl_id) = matched
            && let Some(pl) = db.places.get_mut(pl_id)
        {
            pl.famous = Some(true);
            pl.famous_site_key = Some(site.name.clone());
            pl.extras
                .insert("famous_lore".to_owned(), Value::String(site.lore.clone()));
            if site.kind == "secret_realm" {
                pl.cycle = Some(
                    site.extra
                        .get(&"cycle".to_owned())
                        .map(data_val_to_json)
                        .unwrap_or_else(
                            || json!({"every_seasons": 80, "open_seasons": 4, "rumour_lead": 4}),
                        ),
                );
            }
        }
    }

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    let fallen: Vec<Value> = gd
        .world_history
        .fallen_sects
        .iter()
        .map(|(_, _, fs)| {
            json!({
                "key": fs.key, "name": fs.name, "name_han": fs.name_han, "gloss": fs.gloss,
                "founded": fs.founded, "fell": fs.fell, "cause": fs.cause,
                "ruin_place_id": fs.ruin.and_then(|c| place_str(place_cid_to_id, c)),
                "last_head": fs.last_head,
            })
        })
        .collect();
    ledgers.insert("fallen_sects".to_owned(), Value::Array(fallen));

    let hidden: Vec<Value> = gd
        .world_history
        .hidden_slots
        .iter()
        .map(|(_, _, hs)| {
            json!({
                "slot": hs.slot, "kind": hs.kind, "name": hs.name, "name_han": hs.name_han,
                "lore": hs.lore, "hidden_h": hs.hidden_h, "owner": hs.owner,
                "regions": hs.regions, "candidates": hs.candidates, "discovered": false,
            })
        })
        .collect();
    ledgers.insert("hidden_slots".to_owned(), Value::Array(hidden));

    let mut secrets: Vec<Value> = gd
        .world_history
        .tile_secrets
        .iter()
        .map(|(_, _, ts)| {
            json!({
                "slot": ts.slot, "kind": ts.kind, "region": ts.region, "name": ts.name,
                "lore": ts.lore, "hidden_h": ts.hidden_h, "candidates": ts.candidates,
                "discovered": false,
            })
        })
        .collect();
    for (k, ts) in gd.world_history.legacy_tile_secrets.iter() {
        secrets.push(json!({
            "slot": k, "kind": ts.kind, "region": ts.region, "name": ts.name,
            "lore": ts.lore, "hidden_h": ts.hidden_h, "candidates": ts.candidates,
            "legacy": true, "discovered": false,
        }));
    }
    ledgers.insert("tile_secrets".to_owned(), Value::Array(secrets));
}
